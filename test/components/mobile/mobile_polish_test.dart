import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/mobile/hero_player.dart";
import "package:toxen/components/mobile/mini_player.dart";
import "package:toxen/components/mobile/mobile_queue_sheet.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/toxen/settings.dart";

import "mobile_player_harness.dart";

void main() {
  late SpyPlayer player;
  late ToxenServices services;
  late List<Object?> haptics;

  Future<void> setUpServices({bool isDesktop = false}) async {
    player = SpyPlayer(playing: testSong("now", title: "Playing now"));
    services = await createTestServices(player, isDesktop: isDesktop);
  }

  setUp(setUpServices);

  // Records the haptic calls; the rest of the platform channel answers null
  Future<void> pumpPhone(WidgetTester tester, Widget child) async {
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
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(services, child));
    await tester.pump(const Duration(milliseconds: 500));
  }

  const selection = "HapticFeedbackType.selectionClick";
  const light = "HapticFeedbackType.lightImpact";

  Widget mini() => Align(
    alignment: Alignment.bottomCenter,
    child: MiniPlayer(player: player, onOpen: () {}),
  );

  group("haptics", () {
    testWidgets("play/pause in the mini player taps lightly", (tester) async {
      await pumpPhone(tester, mini());
      await tester.tap(find.bySemanticsLabel("Play"));
      await tester.pump();
      expect(haptics, [light]);
    });

    testWidgets("a swipe that skips ticks, one that springs back doesn't", (
      tester,
    ) async {
      await pumpPhone(tester, mini());
      await tester.timedDrag(
        find.text("Playing now"),
        const Offset(-20, 0),
        const Duration(milliseconds: 600),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(haptics, isEmpty);

      await tester.fling(find.text("Playing now"), const Offset(-200, 0), 800);
      await tester.pump(const Duration(milliseconds: 500));
      expect(player.nexts, 1);
      expect(haptics, [selection]);
    });

    testWidgets("play/pause in Now playing taps lightly", (tester) async {
      await pumpPhone(tester, HeroPlayer(isOpen: true, onClose: () {}));
      await tester.tap(find.bySemanticsLabel("Play").last);
      await tester.pump();
      expect(haptics, [light]);
    });

    testWidgets("a queue reorder ticks on the drop", (tester) async {
      player.queue.enqueueAll([
        for (var i = 0; i < 3; i++) testSong("q$i", title: "Queued $i"),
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
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.timedDrag(
        find.byType(ReorderableDragStartListener).first,
        const Offset(0, 140),
        const Duration(milliseconds: 600),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(player.queue.queue.map((song) => song.uid), ["q1", "q2", "q0"]);
      expect(haptics, contains(selection));
    });

    group("on a desktop", () {
      setUp(() => setUpServices(isDesktop: true));

      testWidgets("nothing buzzes on the forced mobile layout", (tester) async {
        await pumpPhone(tester, mini());
        await tester.tap(find.bySemanticsLabel("Play"));
        await tester.fling(
          find.text("Playing now"),
          const Offset(-200, 0),
          800,
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(player.nexts, 1);
        expect(haptics, isEmpty);
      });
    });
  });

  group("queue sheet, Then", () {
    Future<void> openQueue(WidgetTester tester) async {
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
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    // A search is the source Next reads ahead of the library
    void searchFor(List<String> uids) {
      player.searchResults = [
        for (final uid in uids)
          uid == "now" ? player.playing! : testSong(uid, title: "Song $uid"),
      ];
    }

    testWidgets("lists what plays after the queue, read-only", (tester) async {
      searchFor(["a", "now", "b", "c"]);
      await openQueue(tester);
      expect(find.text("THEN"), findsOneWidget);
      final b = tester.getTopLeft(find.text("Song b"));
      final c = tester.getTopLeft(find.text("Song c"));
      final a = tester.getTopLeft(find.text("Song a"));
      expect(b.dy, lessThan(c.dy));
      expect(c.dy, lessThan(a.dy), reason: "it wraps round to the top");

      await tester.tap(find.text("Song b"));
      await tester.pump();
      expect(player.played, isEmpty, reason: "the rows don't play");
    });

    testWidgets("follows on from the last queued song", (tester) async {
      searchFor(["a", "now", "b", "c"]);
      player.queue.enqueue(testSong("b", title: "Song b"));
      await openQueue(tester);
      final then = tester.getTopLeft(find.text("THEN")).dy;
      final rows = [
        for (final title in ["Song c", "Song a"])
          tester.getTopLeft(find.text(title)).dy,
      ];
      expect(rows.every((dy) => dy > then), isTrue);
      expect(rows.first, lessThan(rows.last));
    });

    testWidgets("is capped", (tester) async {
      searchFor(["now", for (var i = 0; i < 30; i++) "s$i"]);
      expect(
        player.autoPlayAfterQueue(limit: MobileQueueSheet.thenLimit),
        hasLength(MobileQueueSheet.thenLimit),
      );
      await openQueue(tester);
      expect(find.text("THEN"), findsOneWidget);
    });

    testWidgets("says shuffle instead of guessing without smart shuffle", (
      tester,
    ) async {
      searchFor(["a", "now", "b"]);
      Settings.set(SettingKeys.shuffle, true);
      Settings.set(SettingKeys.smartShuffle, false);
      await openQueue(tester);
      expect(find.textContaining("Shuffle is on"), findsOneWidget);
      expect(find.text("Song b"), findsNothing);
    });

    testWidgets("lists the shuffled order with smart shuffle", (tester) async {
      searchFor(["a", "now", "b"]);
      Settings.set(SettingKeys.shuffle, true);
      Settings.set(SettingKeys.smartShuffle, true);
      await openQueue(tester);
      expect(find.textContaining("shuffled order"), findsOneWidget);
      expect(find.text("Song a"), findsOneWidget);
      expect(find.text("Song b"), findsOneWidget);
    });
  });

  group("Now playing song menu", () {
    testWidgets("⋮ opens the playing song's actions", (tester) async {
      var closed = 0;
      await pumpPhone(
        tester,
        HeroPlayer(isOpen: true, onClose: () => closed++),
      );
      await tester.tap(find.bySemanticsLabel("Song actions"));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text("Edit info"), findsOneWidget);
      expect(find.text("Add to queue"), findsOneWidget);

      await tester.tap(find.text("Add to queue"));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(player.queue.isQueued(player.playing!), isTrue);
      expect(closed, 0, reason: "only actions that open a panel close it");
    });

    testWidgets("Edit info closes the player for its panel", (tester) async {
      var closed = 0;
      await pumpPhone(
        tester,
        HeroPlayer(isOpen: true, onClose: () => closed++),
      );
      await tester.tap(find.bySemanticsLabel("Song actions"));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text("Edit info"));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(closed, 1);
      expect(services.shell.isPanelOpen, isTrue);
    });
  });
}
