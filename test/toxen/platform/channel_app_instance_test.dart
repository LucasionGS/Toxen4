import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/channel_app_instance.dart";
import "package:toxen/toxen/platform/deep_link_handler.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(ChannelAppInstance.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Sends `forwardArguments` the way the runner does after a second launch.
  Future<void> forward(Object? arguments) async {
    final message = const StandardMethodCodec().encodeMethodCall(
      MethodCall("forwardArguments", arguments),
    );
    await messenger.handlePlatformMessage(channel.name, message, (_) {});
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test("reads the launch arguments, keeping only strings", () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return ["toxen://open", 12, "", "/music/a.mp3"];
    });
    final instance = ChannelAppInstance();
    expect(await instance.launchArguments(), ["toxen://open", "/music/a.mp3"]);
    expect(calls, ["getLaunchArguments"]);
  });

  test("has no launch arguments when the runner has no channel", () async {
    // No mock handler: the call fails with MissingPluginException
    expect(await ChannelAppInstance().launchArguments(), isEmpty);
  });

  test("has no launch arguments when the runner fails", () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: "broken");
    });
    expect(await ChannelAppInstance().launchArguments(), isEmpty);
  });

  test("delivers forwarded launches to the deep link handler", () async {
    messenger.setMockMethodCallHandler(channel, (call) async => <String>[]);
    final handler = DeepLinkHandler(ChannelAppInstance());
    await handler.start();

    var premiums = 0;
    final files = <List<String>>[];
    handler.onPremium = () => premiums++;
    handler.onFiles = files.add;

    await forward(["toxen://premium"]);
    await forward(["/music/b.ogg"]);
    await forward("not a list");
    await forward([42]);
    await pumpEventQueue();

    expect(premiums, 1);
    expect(files, [
      ["/music/b.ogg"],
    ]);
    await handler.dispose();
  });
}
