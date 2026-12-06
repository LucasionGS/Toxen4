import "package:flutter/gestures.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/bootstrap.dart" show configureSettingsResolver;
import "package:toxen/components/background/background_scene.dart";
import "package:toxen/components/background/background_stack.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/storyboard_editor/layouts/storyboard_preview.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/settings_resolver.dart";

import "../mobile/mobile_player_harness.dart";

void main() {
  late ToxenServices services;

  setUp(() async {
    services = await createTestServices(SpyPlayer());
    services.shell.closePanel();
  });

  Future<void> pumpStack(WidgetTester tester, {required bool isInteractive}) {
    return tester.pumpWidget(
      testApp(
        services,
        BackgroundStack(
          scene: services.background,
          isInteractive: isInteractive,
        ),
      ),
    );
  }

  Future<void> rightClick(WidgetTester tester) async {
    await tester.tapAt(
      tester.getCenter(find.byType(BackgroundStack)),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
  }

  testWidgets("a right click opens the closed panel", (tester) async {
    await pumpStack(tester, isInteractive: true);
    await rightClick(tester);
    expect(services.shell.isPanelOpen, isTrue);
  });

  testWidgets("without interaction, clicks do nothing", (tester) async {
    await pumpStack(tester, isInteractive: false);
    await rightClick(tester);
    expect(services.shell.isPanelOpen, isFalse);
    final detector = tester.widget<GestureDetector>(
      find
          .descendant(
            of: find.byType(BackgroundStack),
            matching: find.byType(GestureDetector),
          )
          .first,
    );
    expect(detector.onTap, isNull);
    expect(detector.onSecondaryTap, isNull);
  });

  testWidgets("the storyboard editor's preview ignores clicks", (tester) async {
    await tester.pumpWidget(testApp(services, const StoryboardPreview()));
    final stack = tester.widget<BackgroundStack>(find.byType(BackgroundStack));
    expect(stack.isInteractive, isFalse);
    await rightClick(tester);
    expect(services.shell.isPanelOpen, isFalse);
  });

  group("idle frames", () {
    setUp(() async {
      services = await createTestServices(
        SpyPlayer(playing: testSong("a")),
        isDesktop: true,
      );
      Settings.set(SettingKeys.lowPerformanceMode, false);
      services.shell.closePanel();
      configureSettingsResolver(
        player: services.player,
        storyboard: services.storyboard.overrides,
      );
    });

    tearDown(() {
      SettingsResolver.configure(const SettingsResolverEnvironment());
    });

    // Steps the frames a settling scene needs, and a few more
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < BackgroundScene.settleFrames + 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    testWidgets("a paused scene with nothing moving stops drawing", (
      tester,
    ) async {
      await pumpStack(tester, isInteractive: true);
      await settle(tester);
      expect(services.background.isSettled, isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets("a settings change draws again", (tester) async {
      await pumpStack(tester, isInteractive: true);
      await settle(tester);
      Settings.set(SettingKeys.visualizerStyle, "circle");
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 16));
      expect(services.background.isSettled, isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets("a style that moves on its own keeps drawing while paused", (
      tester,
    ) async {
      Settings.set(SettingKeys.visualizerStyle, "orb");
      await pumpStack(tester, isInteractive: true);
      await settle(tester);
      expect(services.background.isSettled, isFalse);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
