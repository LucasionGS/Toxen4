import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/settings_panel/tabs/hue_tab.dart";
import "package:toxen/toxen/integrations/hue/hue_manager.dart";
import "package:toxen/toxen/settings.dart";

import "../../toxen/integrations/hue/hue_fakes.dart";

void main() {
  Future<void> pumpTab(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: HueTab())),
      ),
    );
    await tester.pump();
  }

  tearDown(() {
    HueManager.instance = null;
    Settings.replaceAll({});
  });

  testWidgets("explains that the web app can't stream", (tester) async {
    await pumpTab(tester);
    expect(find.textContaining("needs the desktop app"), findsOneWidget);
    expect(find.text("Enable Hue light sync"), findsNothing);
  });

  testWidgets("shows pairing, the area list and the sync options", (
    tester,
  ) async {
    Settings.replaceAll({
      "hueBridgeIp": bridgeIp,
      "hueUsername": "user-key",
      "hueClientkey": "00112233445566778899AABBCCDDEEFF",
      "hueEntertainmentAreaId": areaId,
    });
    final transport = FakeHueTransport();
    HueManager.instance = HueManager(
      transport: transport,
      isPlaying: () => false,
      songTime: () => Duration.zero,
      audioLevels: () => null,
      visualizerColor: () => "#ffffff",
      isRainbow: () => false,
    );
    await pumpTab(tester);
    await tester.pump();

    expect(find.text("Enable Hue light sync"), findsOneWidget);
    expect(find.text("DISABLED"), findsOneWidget);
    expect(find.text("Registered with bridge at $bridgeIp"), findsOneWidget);
    expect(find.text("Re-register"), findsOneWidget);
    expect(find.text("Entertainment area"), findsOneWidget);
    expect(find.text("Living room (3 channels)"), findsOneWidget);
    expect(find.text("Rainbow spread across lights"), findsOneWidget);
    expect(
      transport.requests.single,
      "GET https://$bridgeIp/clip/v2/resource/entertainment_configuration",
    );
    await HueManager.instance!.dispose();
  });
}
