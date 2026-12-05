import "dart:async";
import "dart:convert";

import "package:flutter/foundation.dart";
import "package:http/http.dart" as http;

import "platform/update_platform.dart";
import "semver.dart";
import "settings.dart";
import "toxen_exception.dart";

/// A published release of Toxen4 on GitHub.
final class UpdateRelease {
  /// Creates a release.
  const UpdateRelease({
    required this.version,
    required this.page,
    required this.assets,
    this.isPrerelease = false,
  });

  /// Reads one entry of the GitHub releases API. Returns `null` for a draft
  /// or a tag that isn't `v<semver>`.
  static UpdateRelease? tryParse(Map<String, Object?> json) {
    if (json["draft"] == true) return null;
    final tag = json["tag_name"];
    final page = json["html_url"];
    if (tag is! String || page is! String) return null;
    final version = SemVer.tryParse(tag);
    if (version == null) return null;
    final assets = <String, Uri>{};
    final list = json["assets"];
    if (list is List) {
      for (final asset in list) {
        if (asset is! Map<String, Object?>) continue;
        final name = asset["name"];
        final url = asset["browser_download_url"];
        if (name is! String || url is! String) continue;
        final uri = Uri.tryParse(url);
        if (uri != null) assets[name] = uri;
      }
    }
    return UpdateRelease(
      version: version,
      page: Uri.parse(page),
      assets: assets,
      // A release marked as one is a prerelease even without a `-` in the
      // tag; the version stays the tag's own, since the asset names use it
      isPrerelease: json["prerelease"] == true || version.isPreRelease,
    );
  }

  /// The release's version, taken from its tag.
  final SemVer version;

  /// Whether the release is a prerelease: its version has a prerelease part,
  /// or GitHub flags it as one.
  final bool isPrerelease;

  /// The release's page on GitHub.
  final Uri page;

  /// The download address of each asset, by file name.
  final Map<String, Uri> assets;
}

/// A progress message the user can see while an update downloads.
abstract interface class UpdateProgress {
  /// Changes the [message] and the [progress] (0 to 1) that are given.
  void update({String? message, double? progress});

  /// Removes the message.
  void close();
}

/// A message the user can see, which the [Updater] can take away again.
abstract interface class UpdateNotice {
  /// Removes the message. Does nothing when it is already gone.
  void close();
}

/// How the [Updater] talks to the user. `NotifyUpdateNotifier` shows toasts.
abstract interface class UpdateNotifier {
  /// Shows that an update is being downloaded and installed.
  UpdateProgress showProgress(String message);

  /// Says that [release] is available, with a way to open its page. Used
  /// when the update isn't installed by itself.
  void showAvailable({
    required UpdateRelease release,
    required String currentVersion,
    required VoidCallback open,
  });

  /// Says that [release] is downloaded and checked, with a way to [install]
  /// it. Used where the system asks before installing (Android), so the user
  /// starts it; [install] may be called again after a failed or cancelled
  /// try. The returned [UpdateNotice] lets the updater remove the message
  /// when a newer download replaces the file it offers.
  UpdateNotice showReady({
    required UpdateRelease release,
    required String currentVersion,
    required VoidCallback install,
  });

  /// Shows that an update failed, and why.
  void showError(String message);
}

/// Checks GitHub for a newer Toxen4 and installs it, or tells the user
/// (`DIST-01`, `NTF-08`).
///
/// [start] checks once and then every [checkInterval]. A newer release is
/// installed by the platform when the `autoUpdate` setting (default: on for
/// Windows, macOS and Android) is on and this install can replace itself;
/// the download is checked against the release's `SHA256SUMS` first, and a
/// mismatch installs nothing. Otherwise a toast says an update is available
/// and links to the release. Dev and debug builds never check.
///
/// Where the system asks before installing ([UpdateInstallKind.asksBeforeInstall],
/// Android), the update downloads quietly and [UpdateNotifier.showReady]
/// offers it; on a metered connection nothing downloads by itself and the
/// "available" toast is shown instead, once per version.
class Updater {
  /// Creates the updater.
  ///
  /// [currentVersion] is `appVersion`. [requestExit] closes the app so the
  /// helper started by [UpdatePlatform.install] can replace its files, and
  /// [openUrl] opens the release page. [isAutoUpdateEnabled] defaults to the
  /// `autoUpdate` setting.
  Updater({
    required this.platform,
    required this.currentVersion,
    required this.client,
    required this.requestExit,
    required this.openUrl,
    required this.notifier,
    this.isDebugBuild = false,
    bool Function()? isAutoUpdateEnabled,
    this.interval = checkInterval,
    Uri? releasesUrl,
  }) : isAutoUpdateEnabled =
           isAutoUpdateEnabled ?? (() => autoUpdateEnabled(platform)),
       releasesUrl = releasesUrl ?? defaultReleasesUrl;

  /// How often [start] checks.
  static const checkInterval = Duration(hours: 6);

  /// The GitHub repository the releases come from.
  static const repository = "LucasionGS/Toxen4";

  /// The releases API of [repository].
  static final defaultReleasesUrl = Uri.parse(
    "https://api.github.com/repos/$repository/releases?per_page=30",
  );

  /// The release asset with the SHA-256 of every other asset.
  static const checksumsAsset = "SHA256SUMS";

  /// Whether the `autoUpdate` setting is on for [platform], where `null`
  /// means the platform's default.
  static bool autoUpdateEnabled(UpdatePlatform platform) =>
      Settings.get(SettingKeys.autoUpdate) ?? platform.autoUpdateByDefault;

  /// What can download and install here.
  final UpdatePlatform platform;

  /// The running version (`4.0.0-alpha.0`).
  final String currentVersion;

  /// Makes the requests to GitHub.
  final http.Client client;

  /// Closes the app after an update is prepared.
  final Future<void> Function() requestExit;

  /// Opens a release page.
  final Future<void> Function(Uri url) openUrl;

  /// Tells the user what is going on.
  final UpdateNotifier notifier;

  /// Whether this is a debug build (`flutter run`), which never updates.
  final bool isDebugBuild;

  /// Whether the user wants updates installed by themselves.
  final bool Function() isAutoUpdateEnabled;

  /// The time between two checks.
  final Duration interval;

  /// The releases API to ask.
  final Uri releasesUrl;

  Timer? _timer;
  bool _isChecking = false;
  SemVer? _handled;
  // The version the metered-connection notice was shown for
  SemVer? _announced;
  // The "ready" message for the file in the download folder, if still shown
  UpdateNotice? _ready;

  /// Whether this build checks at all: a platform that updates itself
  /// (desktop, Android), a release build and a version that isn't `-dev`.
  bool get isActive {
    if (!platform.isSupported || isDebugBuild) return false;
    final current = SemVer.tryParse(currentVersion);
    return current != null && !current.preRelease.contains("dev");
  }

  /// Checks now in the background and then every [interval] until [dispose].
  void start() {
    if (!isActive || _timer != null) return;
    unawaited(checkNow());
    _timer = Timer.periodic(interval, (_) => unawaited(checkNow()));
  }

  /// Stops the timer.
  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  /// Looks for a newer release and installs it or shows the notice. A check
  /// that fails (offline, rate limited) is only logged. Does nothing while
  /// another check runs, and shows each version once.
  Future<void> checkNow() async {
    if (!isActive || _isChecking) return;
    _isChecking = true;
    try {
      final release = await _latest();
      if (release == null || release.version == _handled) return;
      _handled = release.version;
      await _apply(release);
    } on Object catch (error) {
      debugPrint("Update check failed: $error");
    } finally {
      _isChecking = false;
    }
  }

  /// The newest release that is newer than the running version. Prereleases
  /// count only when the running version is one too.
  Future<UpdateRelease?> _latest() async {
    final current = SemVer.tryParse(currentVersion)!;
    final response = await client
        .get(releasesUrl, headers: _headers)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw ToxenException(
        "GitHub answered the update check with status ${response.statusCode}.",
      );
    }
    final list = jsonDecode(utf8.decode(response.bodyBytes));
    if (list is! List) return null;
    UpdateRelease? best;
    for (final entry in list) {
      if (entry is! Map<String, Object?>) continue;
      final release = UpdateRelease.tryParse(entry);
      if (release == null) continue;
      if (release.isPrerelease && !current.isPreRelease) continue;
      if (!(release.version > current)) continue;
      if (best == null || release.version > best.version) best = release;
    }
    return best;
  }

  Map<String, String> get _headers => {
    "Accept": "application/vnd.github+json",
    "User-Agent": "Toxen4/$currentVersion",
  };

  Future<void> _apply(UpdateRelease release) async {
    final kind = platform.installKind;
    final version = release.version.toString();
    final asset = kind == null ? null : release.assets[kind.assetName(version)];
    final sums = release.assets[checksumsAsset];
    if (kind == null ||
        asset == null ||
        sums == null ||
        !isAutoUpdateEnabled() ||
        !_isGithubDownload(asset) ||
        !_isGithubDownload(sums)) {
      _showNotice(release);
      return;
    }
    if (kind.asksBeforeInstall) {
      await _downloadAndOffer(release, kind, asset, sums);
    } else {
      await _selfUpdate(release, kind, asset, sums);
    }
  }

  /// Only files GitHub serves over https are downloaded and run.
  static bool _isGithubDownload(Uri url) =>
      url.scheme == "https" && url.host == "github.com";

  Future<void> _selfUpdate(
    UpdateRelease release,
    UpdateInstallKind kind,
    Uri asset,
    Uri sums,
  ) async {
    final version = release.version.toString();
    final fileName = kind.assetName(version);
    final toast = notifier.showProgress("Downloading Toxen $version...");
    DownloadedUpdate? download;
    try {
      final expected = await _expectedHash(sums, fileName);
      download = await platform.download(
        asset,
        fileName,
        onProgress: (received, total) {
          if (total != null && total > 0) {
            toast.update(progress: received / total);
          }
        },
      );
      _checkHash(download, expected);
      toast.update(message: "Installing Toxen $version...", progress: 1);
      await platform.install(download);
    } on ToxenException catch (error) {
      toast.close();
      if (download != null) await platform.discard(download);
      notifier.showError(error.message);
      _showNotice(release);
      return;
    } on Object catch (error) {
      toast.close();
      if (download != null) await platform.discard(download);
      notifier.showError("The update couldn't be installed ($error).");
      _showNotice(release);
      return;
    }
    toast.update(message: "Restarting Toxen...");
    await requestExit();
  }

  /// Downloads and checks the update without a progress toast, then offers
  /// it. The app keeps running: the system installer stops it once the user
  /// confirms.
  Future<void> _downloadAndOffer(
    UpdateRelease release,
    UpdateInstallKind kind,
    Uri asset,
    Uri sums,
  ) async {
    if (await platform.isMeteredNetwork()) {
      // An APK is tens of megabytes: no download on mobile data, but a later
      // check on another connection may still download this version
      _handled = null;
      if (_announced != release.version) {
        _announced = release.version;
        _showNotice(release);
      }
      return;
    }
    final fileName = kind.assetName(release.version.toString());
    DownloadedUpdate? download;
    try {
      final expected = await _expectedHash(sums, fileName);
      // A verified download an earlier run left behind (the app restarted
      // before the install, say) is offered again instead of fetched again
      final cached = await platform.cachedDownload(fileName);
      if (cached != null && cached.sha256.toLowerCase() == expected) {
        download = cached;
      } else {
        // Downloading replaces the file an earlier "ready" message offers
        _ready?.close();
        _ready = null;
        download = await platform.download(asset, fileName);
        _checkHash(download, expected);
      }
    } on Object catch (error) {
      if (download != null) await platform.discard(download);
      notifier.showError(
        error is ToxenException
            ? error.message
            : "The update couldn't be downloaded ($error).",
      );
      _showNotice(release);
      return;
    }
    final ready = download;
    _ready?.close();
    _ready = notifier.showReady(
      release: release,
      currentVersion: currentVersion,
      install: () => unawaited(_installReady(ready)),
    );
  }

  /// Hands [download] to the system installer. A failure only shows why, so
  /// the user can fix it (allow installing apps) and press Install again.
  Future<void> _installReady(DownloadedUpdate download) async {
    try {
      await platform.install(download);
    } on ToxenException catch (error) {
      notifier.showError(error.message);
    } on Object catch (error) {
      notifier.showError("The update couldn't be opened ($error).");
    }
  }

  /// Throws when [download] doesn't have the [expected] SHA-256.
  static void _checkHash(DownloadedUpdate download, String expected) {
    if (download.sha256.toLowerCase() == expected) return;
    throw const ToxenException(
      "The downloaded update doesn't match its checksum, so it wasn't "
      "installed.",
    );
  }

  /// The SHA-256 [fileName] must have, from the release's checksum file.
  Future<String> _expectedHash(Uri sums, String fileName) async {
    final response = await client
        .get(sums, headers: _headers)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw ToxenException(
        "The release's checksum file answered with status "
        "${response.statusCode}, so the update wasn't downloaded.",
      );
    }
    final hash = parseChecksums(utf8.decode(response.bodyBytes))[fileName];
    if (hash == null) {
      throw ToxenException(
        "The release's checksum file has no entry for $fileName, so the "
        "update wasn't downloaded.",
      );
    }
    return hash;
  }

  /// Reads `sha256sum` output (`<hash>  <name>` or `<hash> *<name>`) into a
  /// map from file name to lower-case hash.
  static Map<String, String> parseChecksums(String text) {
    final result = <String, String>{};
    final line = RegExp(r"^([0-9a-fA-F]{64})\s+\*?(.+?)\s*$");
    for (final entry in const LineSplitter().convert(text)) {
      final match = line.firstMatch(entry);
      if (match == null) continue;
      result[match.group(2)!] = match.group(1)!.toLowerCase();
    }
    return result;
  }

  void _showNotice(UpdateRelease release) => notifier.showAvailable(
    release: release,
    currentVersion: currentVersion,
    open: () => unawaited(openUrl(release.page)),
  );
}
