import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/android_update_platform.dart";
import "package:toxen/toxen/platform/update_platform.dart";
import "package:toxen/toxen/toxen_exception.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(AndroidUpdatePlatform.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory folder;
  late List<MethodCall> calls;
  // What the fake activity answers to installPackage, or throws
  late Object? installAnswer;
  late bool metered;

  setUp(() {
    folder = Directory.systemTemp.createTempSync("toxen-android-update-");
    calls = [];
    installAnswer = true;
    metered = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case "updateFolder":
          return folder.path;
        case "isMeteredNetwork":
          return metered;
        case "installPackage":
          final answer = installAnswer;
          if (answer is PlatformException) throw answer;
          return answer;
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  });

  /// A platform whose downloads write [body] and report [hash].
  AndroidUpdatePlatform platform({
    String body = "apk",
    String hash = "abc123",
    List<Uri>? requested,
  }) => AndroidUpdatePlatform(
    downloader: (url, file, {onProgress}) async {
      requested?.add(url);
      await file.writeAsString(body);
      onProgress?.call(body.length, body.length);
      return hash;
    },
  );

  test("is the Android APK kind, on by default", () {
    final updates = AndroidUpdatePlatform();
    expect(updates.isSupported, isTrue);
    expect(updates.autoUpdateByDefault, isTrue);
    expect(updates.installKind, UpdateInstallKind.androidApk);
    expect(updates.installKind!.asksBeforeInstall, isTrue);
    expect(
      UpdateInstallKind.androidApk.assetName("4.0.0-alpha.3"),
      "toxen4-4.0.0-alpha.3-android.apk",
    );
  });

  group("download", () {
    test("saves into the activity's update folder", () async {
      final requested = <Uri>[];
      final url = Uri.parse(
        "https://github.com/o/r/releases/download/v1/a.apk",
      );
      final download = await platform(requested: requested)
          .download(url, "toxen4-4.0.0-alpha.3-android.apk");
      expect(requested, [url]);
      expect(download.path, "${folder.path}/toxen4-4.0.0-alpha.3-android.apk");
      expect(download.sha256, "abc123");
      expect(File(download.path).readAsStringSync(), "apk");
    });

    test("removes earlier downloads first", () async {
      final old = File("${folder.path}/toxen4-4.0.0-alpha.1-android.apk")
        ..writeAsStringSync("old");
      await platform().download(Uri.parse("https://github.com/x"), "new.apk");
      expect(old.existsSync(), isFalse);
      expect(folder.listSync(), hasLength(1));
    });

    test("keeps the file inside the folder whatever the name says", () async {
      final download = await platform().download(
        Uri.parse("https://github.com/x"),
        "../../escape.apk",
      );
      expect(download.path, "${folder.path}/escape.apk");
    });

    test("a missing channel is a ToxenException", () async {
      messenger.setMockMethodCallHandler(channel, null);
      await expectLater(
        platform().download(Uri.parse("https://github.com/x"), "a.apk"),
        throwsA(isA<ToxenException>()),
      );
    });
  });

  group("cachedDownload", () {
    test("hashes a file an earlier run left behind", () async {
      File("${folder.path}/a.apk").writeAsStringSync("apk");
      final cached = await platform().cachedDownload("a.apk");
      expect(cached?.path, "${folder.path}/a.apk");
      // SHA-256 of "apk"
      expect(
        cached?.sha256,
        "dd37c2d7274f7ea982cb83390c36918fee9ce8889073c44b68cdc00bdb8c3e04",
      );
    });

    test("is null without a file", () async {
      expect(await platform().cachedDownload("a.apk"), isNull);
    });
  });

  group("install", () {
    Future<DownloadedUpdate> downloaded() =>
        platform().download(Uri.parse("https://github.com/x"), "a.apk");

    test("hands the file to the activity", () async {
      final download = await downloaded();
      await AndroidUpdatePlatform().install(download);
      final call = calls.last;
      expect(call.method, "installPackage");
      expect(call.arguments, {"path": download.path});
    });

    test("explains when Toxen may not install apps", () async {
      installAnswer = false;
      final download = await downloaded();
      await expectLater(
        AndroidUpdatePlatform().install(download),
        throwsA(
          isA<ToxenException>().having(
            (error) => error.message,
            "message",
            contains("Install unknown apps"),
          ),
        ),
      );
    });

    test("turns the activity's error into a ToxenException", () async {
      installAnswer = PlatformException(
        code: "noInstaller",
        message: "no installer",
      );
      final download = await downloaded();
      await expectLater(
        AndroidUpdatePlatform().install(download),
        throwsA(
          isA<ToxenException>().having(
            (error) => error.message,
            "message",
            contains("no installer"),
          ),
        ),
      );
    });

    test("a file that is gone isn't sent", () async {
      final download = await downloaded();
      File(download.path).deleteSync();
      await expectLater(
        AndroidUpdatePlatform().install(download),
        throwsA(isA<ToxenException>()),
      );
      expect(calls.where((call) => call.method == "installPackage"), isEmpty);
    });

    test("discard deletes the file and ignores one that is gone", () async {
      final download = await downloaded();
      await AndroidUpdatePlatform().discard(download);
      expect(File(download.path).existsSync(), isFalse);
      await AndroidUpdatePlatform().discard(download);
    });
  });

  group("isMeteredNetwork", () {
    test("asks the activity", () async {
      metered = true;
      expect(await AndroidUpdatePlatform().isMeteredNetwork(), isTrue);
      metered = false;
      expect(await AndroidUpdatePlatform().isMeteredNetwork(), isFalse);
    });

    test("is false without the channel", () async {
      messenger.setMockMethodCallHandler(channel, null);
      expect(await AndroidUpdatePlatform().isMeteredNetwork(), isFalse);
    });
  });
}
