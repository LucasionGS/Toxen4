import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/mobile/hero_player.dart";
import "package:toxen/components/mobile/mini_player.dart";
import "package:toxen/components/mobile/mobile_more_sheet.dart";
import "package:toxen/components/mobile/mobile_ui_controller.dart";
import "package:toxen/components/music_controls/progress_bar.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/theme/kit/toxen_interactive.dart";
import "package:toxen/theme/kit/toxen_press_focus.dart";
import "package:toxen/toxen/settings.dart";

import "../../theme/kit_harness.dart";
import "mobile_player_harness.dart";

void main() {
  late SpyPlayer player;
  late ToxenServices services;
  late List<Object?> haptics;

  setUpAll(loadRoboto);

  setUp(() async {
    player = SpyPlayer(playing: testSong("now", title: "Playing now"));
    services = await createTestServices(player);
  });

  // Records the haptic calls; the rest of the platform channel answers null
  Future<void> pumpPhone(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(412, 915),
  }) async {
    haptics = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == "HapticFeedback.vibrate") {
          haptics.add(call.arguments);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(services, child));
    await tester.pump(const Duration(milliseconds: 500));
  }

  const selection = "HapticFeedbackType.selectionClick";

  // A drag of [offset] in small steps that stops before the release, so it
  // ends with no speed
  Future<TestGesture> slowDrag(
    WidgetTester tester,
    Offset from,
    Offset offset,
  ) async {
    final gesture = await tester.startGesture(from);
    const steps = 20;
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(offset / steps.toDouble());
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    return gesture;
  }

  Finder interactive(String label) => find.byWidgetPredicate(
    (widget) => widget is ToxenInteractive && widget.semanticsLabel == label,
  );

  ToxenPressEffect pressEffectOf(WidgetTester tester, String label) {
    return tester.widget<ToxenPressEffect>(
      find
          .descendant(
            of: interactive(label),
            matching: find.byType(ToxenPressEffect),
          )
          .first,
    );
  }

  group("press feedback", () {
    testWidgets("the Now playing buttons react to a press", (tester) async {
      await pumpPhone(tester, HeroPlayer(isOpen: true, onClose: () {}));
      for (final label in [
        "Shuffle",
        "Previous",
        "Play",
        "Next",
        "Repeat",
        "Close the player",
        "Song actions",
        "Queue",
      ]) {
        expect(pressEffectOf(tester, label).pressed, isFalse, reason: label);
        final gesture = await tester.startGesture(
          tester.getCenter(interactive(label)),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(pressEffectOf(tester, label).pressed, isTrue, reason: label);
        await gesture.cancel();
        await tester.pump(const Duration(milliseconds: 200));
      }
    });

    testWidgets("the mini player and its buttons react to a press", (
      tester,
    ) async {
      await pumpPhone(
        tester,
        Align(
          alignment: Alignment.bottomCenter,
          child: MiniPlayer(player: player, onOpen: () {}),
        ),
      );
      for (final label in ["Now playing", "Play", "Next"]) {
        final gesture = await tester.startGesture(
          tester.getCenter(interactive(label)),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(pressEffectOf(tester, label).pressed, isTrue, reason: label);
        await gesture.cancel();
        await tester.pump(const Duration(milliseconds: 200));
      }
    });
  });

  group("haptics", () {
    testWidgets("the transport and the mode switch tick", (tester) async {
      await pumpPhone(tester, HeroPlayer(isOpen: true, onClose: () {}));
      for (final label in ["Shuffle", "Previous", "Next", "Repeat"]) {
        haptics.clear();
        await tester.tap(find.bySemanticsLabel(label));
        await tester.pump();
        expect(haptics, [selection], reason: label);
      }
      haptics.clear();
      await tester.tap(find.text("Visualizer"));
      await tester.pump();
      expect(haptics, [selection]);
      expect(Settings.get(SettingKeys.nowPlayingMode), "visualizer");
      // Lets the settings save run
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group("visualizer heading", () {
    testWidgets("puts the title over the artist, shadowed", (tester) async {
      Settings.set(SettingKeys.nowPlayingMode, "visualizer");
      await pumpPhone(tester, HeroPlayer(isOpen: true, onClose: () {}));
      final title = find.text("Playing now");
      final artist = find.text("Artist");
      expect(
        tester.getTopLeft(title).dy,
        lessThan(tester.getTopLeft(artist).dy),
      );
      expect(tester.widget<Text>(title).style?.shadows, isNotEmpty);
      expect(tester.widget<Text>(artist).style?.shadows, isNotEmpty);
    });
  });

  group("hero swipe", () {
    var closed = 0;

    Future<void> pumpHero(WidgetTester tester) async {
      closed = 0;
      await pumpPhone(
        tester,
        HeroPlayer(isOpen: true, onClose: () => closed++),
      );
    }

    double heroTop(WidgetTester tester) =>
        tester.getTopLeft(find.byType(NowPlayingView)).dy;

    testWidgets("a slow drag follows the finger and springs back", (
      tester,
    ) async {
      await pumpHero(tester);
      final gesture = await slowDrag(
        tester,
        tester.getCenter(find.text("Cover")),
        const Offset(0, 150),
      );
      expect(heroTop(tester), closeTo(150 - kDragSlopDefault, 6));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(heroTop(tester), 0);
      expect(closed, 0);
    });

    testWidgets("a slow drag past a third of the screen closes", (
      tester,
    ) async {
      await pumpHero(tester);
      final gesture = await slowDrag(
        tester,
        tester.getCenter(find.text("Cover")),
        const Offset(0, 420),
      );
      await gesture.up();
      await tester.pump();
      expect(closed, 1);
    });

    testWidgets("under reduced motion the player stays put while dragged", (
      tester,
    ) async {
      Settings.set(SettingKeys.lowPerformanceMode, true);
      await pumpHero(tester);
      final gesture = await slowDrag(
        tester,
        tester.getCenter(find.text("Cover")),
        const Offset(0, 420),
      );
      expect(heroTop(tester), 0);
      await gesture.up();
      await tester.pump();
      expect(closed, 1);
    });
  });

  group("mini player swipe up", () {
    testWidgets("pulls the player up and opens it past a third", (
      tester,
    ) async {
      var opened = 0;
      await pumpPhone(
        tester,
        Stack(
          children: [
            Positioned.fill(child: HeroPlayer(isOpen: false, onClose: () {})),
            Align(
              alignment: Alignment.bottomCenter,
              child: MiniPlayer(player: player, onOpen: () => opened++),
            ),
          ],
        ),
      );
      expect(find.byType(NowPlayingView), findsNothing);
      var gesture = await slowDrag(
        tester,
        tester.getCenter(find.text("Playing now")),
        const Offset(0, -200),
      );
      expect(
        tester.getTopLeft(find.byType(NowPlayingView)).dy,
        closeTo(915 - 200 + kDragSlopDefault, 6),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(opened, 0);
      expect(find.byType(NowPlayingView), findsNothing);

      gesture = await slowDrag(
        tester,
        tester.getCenter(find.text("Playing now")),
        const Offset(0, -420),
      );
      await gesture.up();
      await tester.pump();
      expect(opened, 1);
    });
  });

  group("mini player swipe up, song gone", () {
    testWidgets("a song that goes away mid-swipe lets the player fall back", (
      tester,
    ) async {
      var opened = 0;
      await pumpPhone(
        tester,
        Stack(
          children: [
            Positioned.fill(child: HeroPlayer(isOpen: false, onClose: () {})),
            Align(
              alignment: Alignment.bottomCenter,
              child: MiniPlayer(player: player, onOpen: () => opened++),
            ),
          ],
        ),
      );
      final gesture = await slowDrag(
        tester,
        tester.getCenter(find.text("Playing now")),
        const Offset(0, -420),
      );
      player.playing = null;
      await gesture.up();
      await tester.pumpAndSettle();
      expect(opened, 0);
      expect(find.byType(NowPlayingView), findsNothing);
    });
  });

  group("More sheet", () {
    testWidgets("follows a slow drag, springs back, and closes past 35 %", (
      tester,
    ) async {
      final ui = MobileUiController.of(services.shell);
      await pumpPhone(tester, const MobileMoreSheet());
      ui.openSheet();
      await tester.pumpAndSettle();
      final sheet = find
          .descendant(
            of: find.byType(FractionalTranslation),
            matching: find.byType(DecoratedBox),
          )
          .first;
      final top = tester.getTopLeft(sheet).dy;
      final height = tester.getSize(sheet).height;

      var gesture = await slowDrag(
        tester,
        tester.getTopLeft(sheet) + const Offset(200, 8),
        const Offset(0, 60),
      );
      expect(tester.getTopLeft(sheet).dy, closeTo(top + 60, 2));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(sheet).dy, top);
      expect(ui.isSheetOpen, isTrue);

      gesture = await slowDrag(
        tester,
        tester.getTopLeft(sheet) + const Offset(200, 8),
        Offset(0, height * 0.6),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(ui.isSheetOpen, isFalse);
    });
  });

  group("seek bar", () {
    testWidgets("is slim at rest, grows and shows the time while dragged", (
      tester,
    ) async {
      final position = ValueNotifier(Duration.zero);
      addTearDown(position.dispose);
      var starts = 0;
      final seeks = <Duration>[];
      await pumpPhone(
        tester,
        Center(
          child: SizedBox(
            width: 400,
            height: ProgressBar.touchHeight,
            child: ProgressBar(
              position: position,
              duration: const Duration(minutes: 4),
              onSeek: (target) async => seeks.add(target),
              onDragStart: () => starts++,
              isTouch: true,
            ),
          ),
        ),
      );
      final bar = find.byType(ProgressBar);
      final track = find
          .descendant(of: bar, matching: find.byType(AnimatedContainer))
          .first;
      expect(tester.getSize(bar).height, ProgressBar.touchHeight);
      expect(tester.getSize(track).height, ProgressBar.touchRestHeight);
      expect(find.text("02:00"), findsNothing);

      // The track is 380 px wide (95 %) and starts 10 px in
      final left = tester.getTopLeft(bar).dx + 10;
      final gesture = await tester.startGesture(
        Offset(left + 95, tester.getTopLeft(bar).dy + 30),
      );
      await tester.pump();
      await gesture.moveTo(Offset(left + 190, tester.getTopLeft(bar).dy + 12));
      await tester.pump(const Duration(milliseconds: 300));
      expect(starts, 1);
      expect(seeks.last, const Duration(minutes: 2));
      expect(tester.getSize(track).height, ProgressBar.touchDragHeight);
      expect(find.text("02:00"), findsOneWidget);
      // The bubble stands over the knob
      expect(tester.getCenter(find.text("02:00")).dx, closeTo(left + 190, 1));

      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getSize(track).height, ProgressBar.touchRestHeight);
      expect(find.text("02:00"), findsNothing);
    });
  });

  group("landscape mini player", () {
    testWidgets("is lower and keeps its progress", (tester) async {
      await pumpPhone(
        tester,
        Builder(
          builder: (context) => Align(
            alignment: Alignment.bottomCenter,
            child: MiniPlayer(
              player: player,
              onOpen: () {},
              compact: MiniPlayer.prefersCompact(context),
            ),
          ),
        ),
        size: const Size(915, 412),
      );
      // The top border is drawn inside the reserved height
      expect(tester.getSize(find.byType(MiniPlayer)).height, 51);
      expect(find.text("Playing now"), findsOneWidget);
      expect(find.bySemanticsLabel("Play"), findsOneWidget);
    });

    testWidgets("an upright phone keeps the full bar", (tester) async {
      await pumpPhone(
        tester,
        Builder(
          builder: (context) => Align(
            alignment: Alignment.bottomCenter,
            child: MiniPlayer(
              player: player,
              onOpen: () {},
              compact: MiniPlayer.prefersCompact(context),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(MiniPlayer)).height, 63);
    });
  });

  group("large system text", () {
    setUp(() {
      final binding = TestWidgetsFlutterBinding.instance;
      binding.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(binding.platformDispatcher.clearTextScaleFactorTestValue);
    });

    testWidgets("the mini player keeps its height without overflowing", (
      tester,
    ) async {
      await pumpPhone(
        tester,
        Align(
          alignment: Alignment.bottomCenter,
          child: MiniPlayer(player: player, onOpen: () {}),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(MiniPlayer)).height, 63);
    });

    testWidgets("the compact mini player doesn't overflow", (tester) async {
      await pumpPhone(
        tester,
        Align(
          alignment: Alignment.bottomCenter,
          child: MiniPlayer(player: player, onOpen: () {}, compact: true),
        ),
        size: const Size(915, 412),
      );
      expect(tester.takeException(), isNull);
    });

    for (final mode in ["cover", "visualizer", "lyrics"]) {
      for (final size in const [Size(412, 915), Size(915, 412)]) {
        testWidgets("Now playing in $mode mode doesn't overflow at $size", (
          tester,
        ) async {
          Settings.set(SettingKeys.nowPlayingMode, mode);
          await pumpPhone(
            tester,
            HeroPlayer(isOpen: true, onClose: () {}),
            size: size,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
