import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/apple_links.dart";
import "package:toxen/toxen/platform/deep_link_handler.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<void> deliver(MethodChannel channel, Object? arguments) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall("open", arguments)),
          (_) {},
        );
  }

  test("does nothing off Apple platforms", () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final links = AppleLinks();
    await links.start();
    expect(AppleLinks.isSupported, isFalse);
    expect(await links.shareFiles(["/a.txz"]), isFalse);
    links.dispose();
  });

  test("splits what the native side opens into links and files", () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    const channel = MethodChannel("test/apple_links");
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return null;
        });
    final links = AppleLinks(channel: channel);
    final seenLinks = <Uri>[];
    final seenFiles = <List<String>>[];
    links.links.listen(seenLinks.add);
    links.openedFiles.listen(seenFiles.add);

    await links.start();
    await links.start();
    expect(calls, ["ready"]);

    await deliver(channel, {
      "links": ["toxen://open?song=1", ""],
      "files": ["/tmp/a.mp3", "/tmp/b.txz"],
    });
    await deliver(channel, "not a map");
    await Future<void>.delayed(Duration.zero);

    expect(seenLinks, [Uri.parse("toxen://open?song=1")]);
    expect(seenFiles, [
      ["/tmp/a.mp3", "/tmp/b.txz"],
    ]);
    links.dispose();
  });

  test("hands Apple links to the deep link handler", () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    const channel = MethodChannel("test/apple_app_instance");
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
    final links = AppleLinks(channel: channel);
    final handler = DeepLinkHandler(AppleAppInstance(links));
    var premium = 0;
    handler.onPremium = () => premium++;

    await handler.start();
    await links.start();
    await deliver(channel, {
      "links": ["toxen://premium"],
    });
    await Future<void>.delayed(Duration.zero);

    expect(premium, 1);
    await handler.dispose();
    links.dispose();
  });

  test(
    "queues a file that launched the app until the shell is ready",
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      const channel = MethodChannel("test/apple_launch_file");
      final links = AppleLinks(channel: channel);
      // The native side flushes while ready is invoked, before anyone listens
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == "ready") {
              await deliver(channel, {
                "files": ["/tmp/launch.mp3"],
                "links": ["toxen://premium"],
              });
            }
            return null;
          });
      await links.start();
      await Future<void>.delayed(Duration.zero);

      final handler = DeepLinkHandler(AppleAppInstance(links));
      await handler.start();
      await Future<void>.delayed(Duration.zero);

      final files = <List<String>>[];
      handler.onFiles = files.add;
      expect(files, [
        ["/tmp/launch.mp3"],
      ]);

      await deliver(channel, {
        "files": ["/tmp/later.mp3"],
      });
      await Future<void>.delayed(Duration.zero);
      expect(files.last, ["/tmp/later.mp3"]);

      await handler.dispose();
      links.dispose();
    },
  );
}
