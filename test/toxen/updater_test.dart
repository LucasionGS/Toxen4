import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:http/http.dart" as http;
import "package:http/testing.dart";
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/components/notifications/update_notifier.dart";
import "package:toxen/toxen/platform/update_platform.dart";
import "package:toxen/toxen/toxen_exception.dart";
import "package:toxen/toxen/updater.dart";

const _hash =
    "a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90";
const _otherHash =
    "0000000000000000000000000000000000000000000000000000000000000000";

/// An [UpdatePlatform] that records what the updater asks of it.
final class _FakePlatform implements UpdatePlatform {
  _FakePlatform({
    this.isSupported = true,
    this.installKind = UpdateInstallKind.windowsInstaller,
    this.downloadHash = _hash,
  });

  @override
  final bool isSupported;

  @override
  final UpdateInstallKind? installKind;

  final String downloadHash;

  @override
  bool get autoUpdateByDefault => true;

  final downloads = <Uri>[];
  final installs = <DownloadedUpdate>[];
  final discarded = <DownloadedUpdate>[];

  @override
  Future<DownloadedUpdate> download(
    Uri url,
    String fileName, {
    void Function(int received, int? total)? onProgress,
  }) async {
    downloads.add(url);
    onProgress?.call(5, 10);
    return DownloadedUpdate(path: "/tmp/$fileName", sha256: downloadHash);
  }

  /// What [install] throws after recording the call, if anything.
  Object? installError;

  @override
  Future<void> install(DownloadedUpdate update) async {
    installs.add(update);
    if (installError case final error?) throw error;
  }

  @override
  Future<void> discard(DownloadedUpdate update) async => discarded.add(update);

  /// What [cachedDownload] answers: a file an earlier run left behind.
  DownloadedUpdate? cached;

  @override
  Future<DownloadedUpdate?> cachedDownload(String fileName) async => cached;

  /// What [isMeteredNetwork] answers.
  bool isMetered = false;

  @override
  Future<bool> isMeteredNetwork() async => isMetered;
}

const _base = "https://github.com/LucasionGS/Toxen4/releases/download";

Map<String, Object?> _release(
  String version, {
  bool prerelease = false,
  bool draft = false,
}) => {
  "tag_name": "v$version",
  "prerelease": prerelease,
  "draft": draft,
  "html_url": "https://github.com/LucasionGS/Toxen4/releases/tag/v$version",
  "assets": [
    for (final name in [
      "toxen4-$version-windows-x64-setup.exe",
      "toxen4-$version-macos.zip",
      "toxen4-$version-linux-x64.tar.gz",
      "toxen4-$version-android.apk",
      "SHA256SUMS",
    ])
      {"name": name, "browser_download_url": "$_base/v$version/$name"},
  ],
};

/// Answers the releases API with [releases] and every `SHA256SUMS` with a
/// checksum of [_hash] for each asset of [sumsFor]. Counts what is asked.
final class _FakeGithub {
  _FakeGithub(this.releases, {this.sumsFor = const []});

  final List<Map<String, Object?>> releases;
  final List<String> sumsFor;
  final requests = <Uri>[];

  http.Client get client => MockClient((request) async {
    requests.add(request.url);
    if (request.url.path.endsWith("/releases")) {
      return http.Response(jsonEncode(releases), 200);
    }
    if (request.url.path.endsWith("SHA256SUMS")) {
      return http.Response(
        "${[for (final name in sumsFor) "$_hash  $name"].join("\n")}\n",
        200,
      );
    }
    return http.Response("not found", 404);
  });

  int get apiRequests =>
      requests.where((url) => url.path.endsWith("/releases")).length;
}

Updater _updater({
  required _FakeGithub github,
  _FakePlatform? platform,
  String version = "4.0.0",
  bool isAuto = true,
  bool isDebugBuild = false,
  List<Uri>? opened,
  List<String>? exits,
}) => Updater(
  platform: platform ?? _FakePlatform(),
  currentVersion: version,
  client: github.client,
  isDebugBuild: isDebugBuild,
  isAutoUpdateEnabled: () => isAuto,
  requestExit: () async => exits?.add("exit"),
  openUrl: (url) async => opened?.add(url),
  notifier: const NotifyUpdateNotifier(),
);

List<ToxenNotification> get _toasts => Notify.notifications.value;

void main() {
  setUp(Notify.dismissAll);
  tearDown(Notify.dismissAll);

  group("which builds check", () {
    test("a dev version, a debug build and an unsupported platform don't", () {
      final github = _FakeGithub([]);
      expect(_updater(github: github).isActive, isTrue);
      expect(_updater(github: github, version: "4.0.0-dev").isActive, isFalse);
      expect(
        _updater(github: github, version: "4.1.0-dev.3").isActive,
        isFalse,
      );
      expect(_updater(github: github, isDebugBuild: true).isActive, isFalse);
      expect(
        _updater(
          github: github,
          platform: _FakePlatform(isSupported: false),
        ).isActive,
        isFalse,
      );
    });

    test("an inactive updater never asks GitHub", () async {
      final github = _FakeGithub([_release("9.0.0")]);
      await _updater(github: github, isDebugBuild: true).checkNow();
      expect(github.requests, isEmpty);
      expect(_toasts, isEmpty);
    });
  });

  group("which release counts", () {
    test("nothing is shown when the running version is the newest", () async {
      final github = _FakeGithub([_release("4.0.0"), _release("3.9.0")]);
      await _updater(github: github, isAuto: false).checkNow();
      expect(_toasts, isEmpty);
    });

    test("a newer release shows the notice with the newest version", () async {
      final github = _FakeGithub([
        _release("4.0.1"),
        _release("4.2.0"),
        _release("4.1.0"),
      ]);
      await _updater(github: github, isAuto: false).checkNow();
      expect(_toasts, hasLength(1));
      expect(_toasts.single.title, "Update available");
      expect(_toasts.single.message, contains("Toxen 4.2.0"));
    });

    test("prereleases and drafts are skipped from a stable version", () async {
      final github = _FakeGithub([
        _release("4.1.0-beta.1", prerelease: true),
        _release("4.2.0", prerelease: true),
        _release("4.3.0", draft: true),
      ]);
      await _updater(github: github, isAuto: false).checkNow();
      expect(_toasts, isEmpty);
    });

    test("a flagged release with a plain tag is still a prerelease", () async {
      final github = _FakeGithub([_release("4.2.0", prerelease: true)]);
      await _updater(github: github, isAuto: false).checkNow();
      expect(_toasts, isEmpty);
    });

    test("prereleases count from a prerelease version", () async {
      final github = _FakeGithub([
        _release("4.0.0-alpha.1", prerelease: true),
        _release("4.0.0-alpha.0", prerelease: true),
      ]);
      await _updater(
        github: github,
        version: "4.0.0-alpha.0",
        isAuto: false,
      ).checkNow();
      expect(_toasts.single.message, contains("Toxen 4.0.0-alpha.1"));
    });

    test("a failed request shows nothing", () async {
      final updater = Updater(
        platform: _FakePlatform(),
        currentVersion: "4.0.0",
        client: MockClient((_) async => http.Response("rate limited", 403)),
        requestExit: () async {},
        openUrl: (_) async {},
        notifier: const NotifyUpdateNotifier(),
        isAutoUpdateEnabled: () => false,
      );
      await updater.checkNow();
      expect(_toasts, isEmpty);
    });
  });

  group("the notice", () {
    test("is shown with a link when auto update is off", () async {
      final github = _FakeGithub(
        [_release("4.1.0")],
        sumsFor: ["toxen4-4.1.0-windows-x64-setup.exe"],
      );
      final platform = _FakePlatform();
      final opened = <Uri>[];
      await _updater(
        github: github,
        platform: platform,
        isAuto: false,
        opened: opened,
      ).checkNow();

      expect(platform.downloads, isEmpty);
      expect(_toasts.single.title, "Update available");
      _toasts.single.actions.single.onPressed();
      expect(opened.single.toString(), endsWith("/releases/tag/v4.1.0"));
    });

    test("is shown for installs that can't replace themselves", () async {
      final github = _FakeGithub(
        [_release("4.1.0")],
        sumsFor: ["toxen4-4.1.0-linux-x64.tar.gz"],
      );
      final platform = _FakePlatform(installKind: null);
      await _updater(github: github, platform: platform).checkNow();
      expect(platform.downloads, isEmpty);
      expect(_toasts.single.title, "Update available");
    });

    test("is shown when the release has no file for this install", () async {
      final release = _release("4.1.0");
      (release["assets"]! as List).removeWhere(
        (asset) => (asset as Map)["name"] == "SHA256SUMS",
      );
      final platform = _FakePlatform();
      await _updater(
        github: _FakeGithub([release]),
        platform: platform,
      ).checkNow();
      expect(platform.downloads, isEmpty);
      expect(_toasts.single.title, "Update available");
    });

    test("is shown once per version", () async {
      final updater = _updater(
        github: _FakeGithub([_release("4.1.0")]),
        isAuto: false,
      );
      await updater.checkNow();
      Notify.dismissAll();
      await updater.checkNow();
      expect(_toasts, isEmpty);
    });
  });

  group("self-update", () {
    const asset = "toxen4-4.1.0-windows-x64-setup.exe";

    test("installs a download whose checksum matches and exits", () async {
      final github = _FakeGithub([_release("4.1.0")], sumsFor: [asset]);
      final platform = _FakePlatform();
      final exits = <String>[];
      await _updater(
        github: github,
        platform: platform,
        exits: exits,
      ).checkNow();

      expect(platform.downloads.single.toString(), "$_base/v4.1.0/$asset");
      expect(platform.installs.single.path, endsWith(asset));
      expect(platform.discarded, isEmpty);
      expect(exits, ["exit"]);
    });

    test("keeps the tag's version for a flagged plain-tag release", () async {
      final github = _FakeGithub(
        [_release("4.1.0", prerelease: true)],
        sumsFor: [asset],
      );
      final platform = _FakePlatform();
      await _updater(
        github: github,
        platform: platform,
        version: "4.0.0-alpha.0",
      ).checkNow();

      expect(platform.downloads.single.toString(), "$_base/v4.1.0/$asset");
    });

    test("refuses a download whose checksum doesn't match", () async {
      final github = _FakeGithub([_release("4.1.0")], sumsFor: [asset]);
      final platform = _FakePlatform(downloadHash: _otherHash);
      final exits = <String>[];
      await _updater(
        github: github,
        platform: platform,
        exits: exits,
      ).checkNow();

      expect(platform.installs, isEmpty);
      expect(exits, isEmpty);
      expect(platform.discarded.single.sha256, _otherHash);
      expect(
        _toasts.map((toast) => toast.title),
        containsAll(["Error", "Update available"]),
      );
      expect(
        _toasts.firstWhere((toast) => toast.title == "Error").message,
        contains("checksum"),
      );
    });

    test("refuses a file the checksum list doesn't name", () async {
      final github = _FakeGithub([_release("4.1.0")], sumsFor: ["other.zip"]);
      final platform = _FakePlatform();
      await _updater(github: github, platform: platform).checkNow();
      expect(platform.downloads, isEmpty);
      expect(platform.installs, isEmpty);
      expect(_toasts.map((toast) => toast.title), contains("Error"));
    });

    test("compares hashes whatever their letter case", () async {
      final github = _FakeGithub([_release("4.1.0")], sumsFor: [asset]);
      final platform = _FakePlatform(downloadHash: _hash.toUpperCase());
      await _updater(github: github, platform: platform).checkNow();
      expect(platform.installs, hasLength(1));
    });

    test("only downloads from github.com over https", () async {
      final release = _release("4.1.0");
      for (final entry in release["assets"]! as List) {
        (entry as Map<String, Object?>)["browser_download_url"] =
            "http://evil.example/${entry["name"]}";
      }
      final platform = _FakePlatform();
      await _updater(
        github: _FakeGithub([release]),
        platform: platform,
      ).checkNow();
      expect(platform.downloads, isEmpty);
      expect(_toasts.single.title, "Update available");
    });
  });

  group("the alpha channel", () {
    test(
      "an alpha build takes the newest alpha, numbers compared as numbers",
      () async {
        final github = _FakeGithub([
          _release("4.0.0-alpha.9", prerelease: true),
          _release("4.0.0-alpha.10", prerelease: true),
          _release("4.0.0-alpha.2", prerelease: true),
          _release("3.9.0"),
        ]);
        await _updater(
          github: github,
          version: "4.0.0-alpha.3",
          isAuto: false,
        ).checkNow();
        expect(_toasts.single.message, contains("Toxen 4.0.0-alpha.10"));
      },
    );

    test(
      "an alpha build moves on to a release and the next base's alphas",
      () async {
        final github = _FakeGithub([
          _release("4.0.0-alpha.12", prerelease: true),
          _release("4.0.0"),
          _release("4.0.1-alpha.1", prerelease: true),
        ]);
        await _updater(
          github: github,
          version: "4.0.0-alpha.11",
          isAuto: false,
        ).checkNow();
        expect(_toasts.single.message, contains("Toxen 4.0.1-alpha.1"));
      },
    );

    test("a released build ignores alphas, even of the next version", () async {
      final github = _FakeGithub([
        _release("4.0.1-alpha.1", prerelease: true),
        _release("4.0.0"),
      ]);
      await _updater(github: github, isAuto: false).checkNow();
      expect(_toasts, isEmpty);
    });
  });

  group("install after confirming (Android)", () {
    const asset = "toxen4-4.0.0-alpha.8-android.apk";
    _FakeGithub github() => _FakeGithub(
      [_release("4.0.0-alpha.8", prerelease: true)],
      sumsFor: [asset],
    );
    _FakePlatform android() =>
        _FakePlatform(installKind: UpdateInstallKind.androidApk);

    test("downloads quietly and offers the install without exiting", () async {
      final platform = android();
      final exits = <String>[];
      await _updater(
        github: github(),
        platform: platform,
        version: "4.0.0-alpha.7",
        exits: exits,
      ).checkNow();

      expect(
        platform.downloads.single.toString(),
        "$_base/v4.0.0-alpha.8/$asset",
      );
      expect(platform.installs, isEmpty);
      expect(_toasts.single.title, "Update ready");
      expect(_toasts.single.message, contains("Toxen 4.0.0-alpha.8"));
      expect(_toasts.single.actions.single.closesToast, isFalse);

      _toasts.single.actions.single.onPressed();
      await pumpEventQueue();
      expect(platform.installs.single.path, endsWith(asset));
      expect(exits, isEmpty);
    });

    test("a newer download replaces the older ready toast", () async {
      final github = _FakeGithub(
        [_release("4.0.0-alpha.8", prerelease: true)],
        sumsFor: [asset, "toxen4-4.0.0-alpha.9-android.apk"],
      );
      final platform = android();
      final updater = _updater(
        github: github,
        platform: platform,
        version: "4.0.0-alpha.7",
      );
      await updater.checkNow();
      expect(_toasts.single.message, contains("Toxen 4.0.0-alpha.8"));

      github.releases
        ..clear()
        ..add(_release("4.0.0-alpha.9", prerelease: true));
      await updater.checkNow();
      expect(platform.downloads, hasLength(2));
      expect(_toasts.single.title, "Update ready");
      expect(_toasts.single.message, contains("Toxen 4.0.0-alpha.9"));
    });

    test("a verified download from an earlier run is offered again", () async {
      final platform = android()
        ..cached = const DownloadedUpdate(path: "/cache/$asset", sha256: _hash);
      await _updater(
        github: github(),
        platform: platform,
        version: "4.0.0-alpha.7",
      ).checkNow();
      expect(platform.downloads, isEmpty);
      expect(_toasts.single.title, "Update ready");

      _toasts.single.actions.single.onPressed();
      await pumpEventQueue();
      expect(platform.installs.single.path, "/cache/$asset");
    });

    test(
      "an earlier download that doesn't match is downloaded again",
      () async {
        final platform = android()
          ..cached = const DownloadedUpdate(
            path: "/cache/$asset",
            sha256: _otherHash,
          );
        await _updater(
          github: github(),
          platform: platform,
          version: "4.0.0-alpha.7",
        ).checkNow();
        expect(platform.downloads, hasLength(1));
        expect(_toasts.single.title, "Update ready");
      },
    );

    test("a refused install says why and can be tried again", () async {
      final platform = android()
        ..installError = const ToxenException("Not allowed to install.");
      await _updater(
        github: github(),
        platform: platform,
        version: "4.0.0-alpha.7",
      ).checkNow();
      final ready = _toasts.single;
      ready.actions.single.onPressed();
      await pumpEventQueue();
      expect(
        _toasts.map((toast) => toast.message),
        contains("Not allowed to install."),
      );
      expect(platform.discarded, isEmpty);

      platform.installError = null;
      ready.actions.single.onPressed();
      await pumpEventQueue();
      expect(platform.installs, hasLength(2));
    });

    test("a checksum mismatch offers nothing and discards the file", () async {
      final platform = _FakePlatform(
        installKind: UpdateInstallKind.androidApk,
        downloadHash: _otherHash,
      );
      await _updater(
        github: github(),
        platform: platform,
        version: "4.0.0-alpha.7",
      ).checkNow();
      expect(platform.discarded, hasLength(1));
      expect(
        _toasts.map((toast) => toast.title),
        isNot(contains("Update ready")),
      );
      expect(_toasts.map((toast) => toast.title), contains("Update available"));
    });

    test(
      "mobile data only shows the notice once, and downloads later",
      () async {
        final platform = android()..isMetered = true;
        final updater = _updater(
          github: github(),
          platform: platform,
          version: "4.0.0-alpha.7",
        );
        await updater.checkNow();
        expect(platform.downloads, isEmpty);
        expect(_toasts.single.title, "Update available");

        Notify.dismissAll();
        await updater.checkNow();
        expect(_toasts, isEmpty);

        platform.isMetered = false;
        await updater.checkNow();
        expect(platform.downloads, hasLength(1));
        expect(_toasts.single.title, "Update ready");
      },
    );

    test("auto update off only shows the notice", () async {
      final platform = android();
      await _updater(
        github: github(),
        platform: platform,
        version: "4.0.0-alpha.7",
        isAuto: false,
      ).checkNow();
      expect(platform.downloads, isEmpty);
      expect(_toasts.single.title, "Update available");
    });
  });

  group("parseChecksums", () {
    test("reads text and binary mode lines", () {
      final sums = Updater.parseChecksums(
        "${_hash.toUpperCase()}  a.zip\n$_otherHash *b c.exe\nnot a line\n",
      );
      expect(sums, {"a.zip": _hash, "b c.exe": _otherHash});
    });
  });

  group("the 6 hour timer", () {
    testWidgets("checks at start and then every 6 hours", (tester) async {
      final github = _FakeGithub([_release("4.0.0")]);
      final updater = _updater(github: github, isAuto: false)..start();
      await tester.pump();
      expect(github.apiRequests, 1);

      await tester.pump(const Duration(hours: 5, minutes: 59));
      expect(github.apiRequests, 1);

      await tester.pump(const Duration(minutes: 1));
      expect(github.apiRequests, 2);

      await tester.pump(const Duration(hours: 6));
      expect(github.apiRequests, 3);

      updater.dispose();
      await tester.pump(const Duration(hours: 12));
      expect(github.apiRequests, 3);
    });

    testWidgets("a build that doesn't check starts no timer", (tester) async {
      final github = _FakeGithub([_release("9.0.0")]);
      final updater = _updater(github: github, version: "4.0.0-dev")..start();
      await tester.pump(const Duration(hours: 13));
      expect(github.requests, isEmpty);
      updater.dispose();
    });
  });
}
