import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/app_instance.dart";
import "package:toxen/toxen/platform/deep_link_handler.dart";

/// An instance whose launch and forwarded arguments the test controls.
class _FakeInstance implements AppInstance {
  _FakeInstance([this.launch = const []]);

  final List<String> launch;
  final forwarded = StreamController<List<String>>.broadcast();

  @override
  Future<List<String>> launchArguments() async => launch;

  @override
  Stream<List<String>> get forwardedArguments => forwarded.stream;
}

void main() {
  group("parse", () {
    test("recognizes open and premium, ignoring query and fragment", () {
      expect(DeepLinkHandler.parse("toxen://open"), DeepLinkAction.open);
      expect(
        DeepLinkHandler.parse("toxen://open?song=12&from=site"),
        DeepLinkAction.open,
      );
      expect(DeepLinkHandler.parse("toxen://open#x"), DeepLinkAction.open);
      expect(DeepLinkHandler.parse("toxen://premium"), DeepLinkAction.premium);
      expect(
        DeepLinkHandler.parse("toxen://premium?session=abc"),
        DeepLinkAction.premium,
      );
    });

    test("is case-insensitive and trims surrounding slashes", () {
      expect(DeepLinkHandler.parse("TOXEN://OPEN"), DeepLinkAction.open);
      expect(DeepLinkHandler.parse("toxen:///open/"), DeepLinkAction.open);
      expect(DeepLinkHandler.parse("Toxen://Premium/"), DeepLinkAction.premium);
    });

    test("rejects unknown, malformed and oversized links", () {
      expect(DeepLinkHandler.parse("toxen://"), isNull);
      expect(DeepLinkHandler.parse("toxen://open/extra"), isNull);
      expect(DeepLinkHandler.parse("toxen://premium/1"), isNull);
      expect(DeepLinkHandler.parse("toxen://unknown"), isNull);
      // Extensions are dropped for now (DL-04)
      expect(DeepLinkHandler.parse("toxen://extension/12"), isNull);
      expect(DeepLinkHandler.parse("https://toxen.net/open"), isNull);
      expect(DeepLinkHandler.parse("toxen:open"), isNull);
      final long = "toxen://open?${"a" * DeepLinkHandler.maxLength}";
      expect(DeepLinkHandler.parse(long), isNull);
    });
  });

  group("routing", () {
    test("queues premium links until the account UI is ready", () async {
      final instance = _FakeInstance(["toxen://premium"]);
      final handler = DeepLinkHandler(instance);
      await handler.start();

      var premiums = 0;
      handler.onPremium = () => premiums++;
      expect(premiums, 1);

      handler.handle("toxen://premium?x=1");
      expect(premiums, 2);
      handler.handle("toxen://open");
      handler.handle("toxen://nope");
      expect(premiums, 2);
      await handler.dispose();
    });

    test("routes forwarded launches: links and file paths", () async {
      final instance = _FakeInstance();
      final handler = DeepLinkHandler(instance);
      await handler.start();

      instance.forwarded.add(["/music/song.mp3", "--flag", "/music/other.ogg"]);
      instance.forwarded.add(["toxen://premium"]);
      await pumpEventQueue();

      final files = <List<String>>[];
      handler.onFiles = files.add;
      expect(files, [
        ["/music/song.mp3", "/music/other.ogg"],
      ]);

      var premiums = 0;
      handler.onPremium = () async => premiums++;
      expect(premiums, 1);

      instance.forwarded.add(["/music/third.flac"]);
      await pumpEventQueue();
      expect(files.last, ["/music/third.flac"]);

      await handler.dispose();
      instance.forwarded.add(["toxen://premium"]);
      await pumpEventQueue();
      expect(premiums, 1);
    });

    test("ignores file arguments in a launch that carries a link", () async {
      final handler = DeepLinkHandler(_FakeInstance());
      final files = <List<String>>[];
      handler.onFiles = files.add;
      var premiums = 0;
      handler.onPremium = () => premiums++;

      handler.handleArguments(["toxen://premium", "/etc/passwd"]);
      expect(premiums, 1);
      expect(files, isEmpty);

      handler.handleArguments(["/music/a.mp3"]);
      expect(files, [
        ["/music/a.mp3"],
      ]);
    });

    test("a failing premium callback doesn't stop later links", () async {
      final handler = DeepLinkHandler(_FakeInstance());
      var calls = 0;
      handler.onPremium = () async {
        calls++;
        throw StateError("account unavailable");
      };
      handler.handle("toxen://premium");
      handler.handle("toxen://premium");
      await pumpEventQueue();
      expect(calls, 2);
    });
  });
}
