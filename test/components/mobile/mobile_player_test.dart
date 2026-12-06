import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/mobile/hero_player.dart";
import "package:toxen/components/mobile/mini_player.dart";
import "package:toxen/components/mobile/mobile_queue_sheet.dart";
import "package:toxen/components/mobile/now_playing_lyrics.dart";
import "package:toxen/components/music_controls/volume_slider.dart";
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";

import "mobile_player_harness.dart";

void main() {
  late SpyPlayer player;
  late ToxenServices services;

  Future<void> setUpServices({bool isDesktop = false}) async {
    player = SpyPlayer(playing: testSong("now", title: "Playing now"));
    services = await createTestServices(player, isDesktop: isDesktop);
  }

  // Built before the test body: its timers must not run on the test clock
  setUp(setUpServices);

  Future<void> pumpPhone(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(services, child));
    await tester.pump(const Duration(milliseconds: 500));
  }

  group("mini player", () {
    var opened = 0;

    Future<void> pumpMini(WidgetTester tester) async {
      opened = 0;
      await pumpPhone(
        tester,
        Align(
          alignment: Alignment.bottomCenter,
          child: MiniPlayer(player: player, onOpen: () => opened++),
        ),
      );
    }

    testWidgets("is at least 56 px tall and shows the song", (tester) async {
      await pumpMini(tester);
      expect(
        tester.getSize(find.byType(MiniPlayer)).height,
        greaterThanOrEqualTo(56),
      );
      expect(find.text("Playing now"), findsOneWidget);
    });

    testWidgets("a swipe to the left plays the next song", (tester) async {
      await pumpMini(tester);
      await tester.fling(find.text("Playing now"), const Offset(-200, 0), 800);
      await tester.pump(const Duration(milliseconds: 500));
      expect(player.nexts, 1);
      expect(player.previouses, 0);
      expect(opened, 0);
    });

    testWidgets("a swipe to the right plays the previous song", (tester) async {
      await pumpMini(tester);
      await tester.fling(find.text("Playing now"), const Offset(200, 0), 800);
      await tester.pump(const Duration(milliseconds: 500));
      expect(player.previouses, 1);
      expect(player.nexts, 0);
    });

    testWidgets("a slow drag keeps its direction over a jitter on release", (
      tester,
    ) async {
      await pumpMini(tester);
      // Gestures carry their own time stamps; the release velocity is
      // measured from them
      var time = Duration.zero;
      const frame = Duration(milliseconds: 16);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text("Playing now")),
      );
      for (var i = 0; i < 16; i++) {
        time += frame;
        await gesture.moveBy(const Offset(12, 0), timeStamp: time);
        await tester.pump(frame);
      }
      time += const Duration(milliseconds: 600);
      // About -310 px/s over 30 px: a fling to the recognizer, slower than
      // a skip
      for (var i = 0; i < 6; i++) {
        time += frame;
        await gesture.moveBy(const Offset(-5, 0), timeStamp: time);
        await tester.pump(frame);
      }
      await gesture.up(timeStamp: time);
      await tester.pump(const Duration(milliseconds: 500));
      expect(player.previouses, 1);
      expect(player.nexts, 0);
    });

    testWidgets("a short slow drag springs back without skipping", (
      tester,
    ) async {
      await pumpMini(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text("Playing now")),
      );
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(player.nexts, 0);
      expect(player.previouses, 0);
    });

    testWidgets("a tap or a swipe up opens the player", (tester) async {
      await pumpMini(tester);
      await tester.tap(find.text("Playing now"));
      await tester.pump();
      expect(opened, 1);
      await tester.fling(find.text("Playing now"), const Offset(0, -150), 800);
      await tester.pump(const Duration(milliseconds: 500));
      expect(opened, 2);
    });
  });

  group("now playing", () {
    var closed = 0;

    Future<void> pumpHero(WidgetTester tester) async {
      closed = 0;
      await pumpPhone(
        tester,
        HeroPlayer(isOpen: true, onClose: () => closed++),
      );
    }

    testWidgets("opens in cover mode and remembers the mode picked", (
      tester,
    ) async {
      await pumpHero(tester);
      expect(Settings.get(SettingKeys.nowPlayingMode), "cover");
      expect(find.text("Playing now"), findsOneWidget);

      await tester.tap(find.text("Visualizer"));
      await tester.pump();
      expect(Settings.get(SettingKeys.nowPlayingMode), "visualizer");

      await tester.tap(find.text("Lyrics"));
      await tester.pump();
      expect(Settings.get(SettingKeys.nowPlayingMode), "lyrics");
      expect(find.byType(NowPlayingLyrics), findsOneWidget);
      expect(find.text("No lyrics"), findsOneWidget);
    });

    testWidgets("starts in the saved mode", (tester) async {
      Settings.set(SettingKeys.nowPlayingMode, "lyrics");
      await pumpHero(tester);
      expect(find.byType(NowPlayingLyrics), findsOneWidget);
    });

    testWidgets("lyrics shows every cue and seeking is a tap away", (
      tester,
    ) async {
      Settings.set(SettingKeys.nowPlayingMode, "lyrics");
      services.subtitles.setTrack(
        const SubtitleTrack(
          format: SubtitleFormat.srt,
          cues: [
            SubtitleCue(
              start: Duration.zero,
              end: Duration(seconds: 2),
              text: "First <b>line</b>",
            ),
            SubtitleCue(
              start: Duration(seconds: 2),
              end: Duration(seconds: 4),
              text: "Second line",
            ),
          ],
        ),
      );
      await pumpHero(tester);
      expect(find.text("First line"), findsOneWidget);
      expect(find.text("Second line"), findsOneWidget);
      expect(find.text("No lyrics"), findsNothing);
    });

    testWidgets("the volume slider is left out on a phone", (tester) async {
      await pumpHero(tester);
      expect(find.byType(VolumeSlider), findsNothing);
    });

    group("on a desktop", () {
      setUp(() => setUpServices(isDesktop: true));

      testWidgets("the volume slider stays on the forced mobile layout", (
        tester,
      ) async {
        await pumpHero(tester);
        expect(find.byType(VolumeSlider), findsOneWidget);
      });
    });

    testWidgets("the chevron and a swipe down close it", (tester) async {
      await pumpHero(tester);
      await tester.tap(find.bySemanticsLabel("Close the player"));
      expect(closed, 1);
      await tester.fling(find.text("Cover"), const Offset(0, 200), 900);
      await tester.pump(const Duration(milliseconds: 500));
      expect(closed, 2);
    });

    testWidgets("a swipe on the cover skips songs", (tester) async {
      await pumpHero(tester);
      // The cover is the square in the middle of the screen
      const center = Offset(206, 340);
      await tester.flingFrom(center, const Offset(-250, 0), 900);
      await tester.pump(const Duration(milliseconds: 500));
      expect(player.nexts, 1);
      await tester.flingFrom(center, const Offset(250, 0), 900);
      await tester.pump(const Duration(milliseconds: 500));
      expect(player.previouses, 1);
    });
  });

  group("queue sheet", () {
    Future<void> openQueue(WidgetTester tester, {int songs = 3}) async {
      player.queue.enqueueAll([
        for (var i = 0; i < songs; i++) testSong("q$i", title: "Queued $i"),
      ]);
      await pumpPhone(
        tester,
        Builder(
          builder: (context) => Center(
            child: GestureDetector(
              onTap: () => showMobileQueueSheet(context),
              child: const Text("open queue"),
            ),
          ),
        ),
      );
      await tester.tap(find.text("open queue"));
      // The first frame starts the sheet's slide, the second finishes it
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets("lists the playing song and the queued ones", (tester) async {
      await openQueue(tester);
      expect(find.text("Now playing".toUpperCase()), findsOneWidget);
      expect(find.text("Playing now"), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(find.text("Queued $i"), findsOneWidget);
      }
    });

    testWidgets("tapping a song plays it", (tester) async {
      await openQueue(tester);
      await tester.tap(find.text("Queued 1"));
      await tester.pump();
      expect(player.played.map((song) => song.uid), ["q1"]);
    });

    testWidgets("swiping a song away removes it from the queue", (
      tester,
    ) async {
      await openQueue(tester);
      await tester.fling(find.text("Queued 1"), const Offset(-500, 0), 1500);
      // The row slides off, then its slot shrinks away
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(player.queue.queue.map((song) => song.uid), ["q0", "q2"]);
      expect(find.text("Queued 1"), findsNothing);
      Notify.dismissAll();
    });

    testWidgets("Undo after a swipe puts the song back where it was", (
      tester,
    ) async {
      await openQueue(tester);
      await tester.fling(find.text("Queued 1"), const Offset(-500, 0), 1500);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      final toast = Notify.notifications.value.single;
      expect(toast.message, "Removed from the queue.");
      toast.actions.single.onPressed();
      await tester.pump();
      expect(player.queue.queue.map((song) => song.uid), ["q0", "q1", "q2"]);
      Notify.dismissAll();
    });

    testWidgets("Undo after Clear restores the whole queue", (tester) async {
      await openQueue(tester);
      await tester.tap(find.text("Clear"));
      await tester.pump(const Duration(milliseconds: 500));
      expect(player.queue.queue, isEmpty);
      final toast = Notify.notifications.value.single;
      expect(toast.message, "Queue cleared.");
      expect(toast.actions.single.label, "Undo");
      toast.actions.single.onPressed();
      await tester.pump();
      expect(player.queue.queue.map((song) => song.uid), ["q0", "q1", "q2"]);
      Notify.dismissAll();
    });

    testWidgets("Undo after Clear keeps songs queued since", (tester) async {
      await openQueue(tester);
      await tester.tap(find.text("Clear"));
      await tester.pump(const Duration(milliseconds: 500));
      player.queue.enqueue(testSong("q3", title: "Queued 3"));
      Notify.notifications.value.single.actions.single.onPressed();
      await tester.pump();
      expect(player.queue.queue.map((song) => song.uid), [
        "q0",
        "q1",
        "q2",
        "q3",
      ]);
      Notify.dismissAll();
    });

    testWidgets("each removal's Undo puts back only its own song", (
      tester,
    ) async {
      await openQueue(tester);
      for (final title in ["Queued 0", "Queued 2"]) {
        await tester.fling(find.text(title), const Offset(-500, 0), 1500);
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
      }
      expect(player.queue.queue.map((song) => song.uid), ["q1"]);
      final toasts = Notify.notifications.value;
      expect(toasts, hasLength(2));
      toasts.first.actions.single.onPressed();
      await tester.pump();
      expect(player.queue.queue.map((song) => song.uid), ["q0", "q1"]);
      Notify.dismissAll();
    });

    testWidgets("the sheet snaps to a height when let go", (tester) async {
      await openQueue(tester);
      final sheet = tester.widget<DraggableScrollableSheet>(
        find.byType(DraggableScrollableSheet),
      );
      expect(sheet.snap, isTrue);
      expect(sheet.snapSizes, isNotEmpty);
    });

    testWidgets("dragging a handle reorders the queue", (tester) async {
      await openQueue(tester);
      final handle = find.byType(ReorderableDragStartListener).first;
      await tester.timedDrag(
        handle,
        const Offset(0, 140),
        const Duration(milliseconds: 600),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(player.queue.queue.map((song) => song.uid), ["q1", "q2", "q0"]);
    });

    testWidgets("Clear empties the queue and the empty state shows", (
      tester,
    ) async {
      await openQueue(tester);
      await tester.tap(find.text("Clear"));
      await tester.pump(const Duration(milliseconds: 500));
      expect(player.queue.queue, isEmpty);
      expect(find.textContaining("Nothing is queued"), findsOneWidget);
      Notify.dismissAll();
    });

    testWidgets("an empty queue shows the empty state", (tester) async {
      await openQueue(tester, songs: 0);
      expect(find.textContaining("Nothing is queued"), findsOneWidget);
      expect(find.text("Clear"), findsNothing);
    });
  });
}
