import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/android_storage_access.dart";
import "package:toxen/toxen/toxen_exception.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group("treeUriToPath", () {
    String? convert(String uri, [Map<String, String> roots = const {}]) =>
        AndroidStorageAccess.treeUriToPath(Uri.parse(uri), volumeRoots: roots);

    const external = "content://com.android.externalstorage.documents/tree";

    test("maps a folder in the phone's storage", () {
      expect(convert("$external/primary%3AMusic"), "/storage/emulated/0/Music");
    });

    test("decodes nested folders and spaces", () {
      expect(
        convert("$external/primary%3AMusic%2FMy%20Songs"),
        "/storage/emulated/0/Music/My Songs",
      );
    });

    test("maps the storage root itself", () {
      expect(convert("$external/primary%3A"), "/storage/emulated/0");
    });

    test("uses the primary root the activity reports", () {
      expect(
        convert("$external/primary%3AMusic", {
          "primary": "/storage/emulated/10",
        }),
        "/storage/emulated/10/Music",
      );
    });

    test("maps an SD card folder under /storage", () {
      expect(
        convert("$external/1A2B-3C4D%3AMusic"),
        "/storage/1A2B-3C4D/Music",
      );
    });

    test("uses an SD card root the activity reports", () {
      expect(
        convert("$external/1A2B-3C4D%3AMusic", {
          "1A2B-3C4D": "/mnt/media_rw/1A2B-3C4D",
        }),
        "/mnt/media_rw/1A2B-3C4D/Music",
      );
    });

    test("maps the Documents shortcut", () {
      expect(
        convert("$external/home%3AToxen"),
        "/storage/emulated/0/Documents/Toxen",
      );
    });

    test("ignores the document part after the tree", () {
      expect(
        convert("$external/primary%3AMusic/document/primary%3AMusic%2Fa"),
        "/storage/emulated/0/Music",
      );
    });

    test("maps the Download folder", () {
      expect(
        convert(
          "content://com.android.providers.downloads.documents/tree/downloads",
        ),
        "/storage/emulated/0/Download",
      );
      expect(
        convert(
          "content://com.android.providers.downloads.documents/tree/"
          "raw%3A%2Fstorage%2Femulated%2F0%2FDownload%2FMusic",
        ),
        "/storage/emulated/0/Download/Music",
      );
    });

    test("keeps file URIs as their path", () {
      expect(convert("file:///home/user/Music"), "/home/user/Music");
    });

    test("refuses folders it can't map to a path", () {
      // Google Drive, a numbered download and a malformed ID
      expect(
        convert(
          "content://com.google.android.apps.docs.storage/tree/"
          "acc%3D1%3Bdoc%3Dencoded%3Dabc",
        ),
        isNull,
      );
      expect(
        convert(
          "content://com.android.providers.downloads.documents/tree/msf%3A42",
        ),
        isNull,
      );
      expect(convert("$external/Music"), isNull);
      expect(
        convert("content://com.android.externalstorage.documents/root"),
        isNull,
      );
      expect(convert("https://example.com/tree/primary%3AMusic"), isNull);
    });

    test("refuses an ID that climbs out of its volume", () {
      expect(convert("$external/primary%3A..%2F..%2Fdata"), isNull);
    });
  });

  group("channel", () {
    const channel = MethodChannel(AndroidStorageAccess.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test("doesn't ask when access is already allowed", () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return true;
      });
      await AndroidStorageAccess().ensureAllFilesAccess();
      expect(calls, ["hasAllFilesAccess"]);
    });

    test("asks, and accepts when the user allows it", () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == "requestAllFilesAccess";
      });
      await AndroidStorageAccess().ensureAllFilesAccess();
      expect(calls, ["hasAllFilesAccess", "requestAllFilesAccess"]);
    });

    test("explains how to allow it when the user refuses", () async {
      messenger.setMockMethodCallHandler(channel, (call) async => false);
      expect(
        AndroidStorageAccess().ensureAllFilesAccess(),
        throwsA(
          isA<ToxenException>().having(
            (error) => error.message,
            "message",
            contains("All files access"),
          ),
        ),
      );
    });

    test("fails clearly without the channel", () async {
      expect(
        AndroidStorageAccess().ensureAllFilesAccess(),
        throwsA(isA<ToxenException>()),
      );
    });

    test("reads the storage volumes", () async {
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => {"primary": "/storage/emulated/0"},
      );
      expect(await AndroidStorageAccess().storageVolumes(), {
        "primary": "/storage/emulated/0",
      });
    });

    test("has no storage volumes without the channel", () async {
      expect(await AndroidStorageAccess().storageVolumes(), isEmpty);
    });
  });
}
