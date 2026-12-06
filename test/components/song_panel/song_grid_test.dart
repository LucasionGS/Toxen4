import "dart:convert";
import "dart:io";

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/song_panel/show_playing_button.dart";
import "package:toxen/components/song_panel/song_element.dart";
import "package:toxen/components/song_panel/song_equalizer.dart";
import "package:toxen/components/song_panel/song_grid_delegate.dart";
import "package:toxen/components/song_panel/song_panel.dart";
import "package:toxen/components/song_panel/song_selection.dart";
import "package:toxen/components/song_panel/song_tile.dart";
import "package:toxen/components/song_panel/song_view_mode.dart";
import "package:toxen/theme/kit/toxen_button.dart";
import "package:toxen/theme/kit/toxen_icon_button.dart";
import "package:toxen/theme/toxen_layout_scope.dart";
import "package:toxen/theme/toxen_theme_scope.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/platform/window_controller.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";

import "../../fakes/fake_audio_engine.dart";

/// A phone, or with [isDesktop] a desktop without a window: only what the
/// song panel reads is real.
class _TestPlatform implements ToxenPlatform {
  _TestPlatform({this.isDesktop = false});

  final _appData = MemoryFolderAccess();

  @override
  final bool isDesktop;

  @override
  bool get isMobile => !isDesktop;

  @override
  bool get isWeb => false;

  @override
  final WindowController window = NoWindowController();

  @override
  FolderAccess get appData => _appData;

  @override
  bool get canOpenFileManager => false;

  @override
  MediaTools get mediaTools => const NoMediaTools();

  @override
  Stream<List<PickedFile>> get fileDrops => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory temp;
  late ToxenServices services;
  var isDesktop = false;

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync("toxen_song_grid_test");
    final library = p.join(temp.path, "library");
    for (var i = 0; i < 60; i++) {
      final name = i.toString().padLeft(2, "0");
      final folder = Directory(p.join(library, "Song $name"))
        ..createSync(recursive: true);
      File(p.join(folder.path, "info.json")).writeAsStringSync(
        jsonEncode({
          "uid": "song-$name",
          "artist": "Artist $name",
          "title": "Title $name",
          "paths": {"dirname": "Song $name", "media": "a.mp3"},
        }),
      );
      File(p.join(folder.path, "a.mp3")).writeAsStringSync("x");
    }
    await SongLibrary.load(LocalSongStorage(library));
  });

  tearDownAll(() => temp.deleteSync(recursive: true));

  Future<void> createServices({bool isDesktop = false}) async {
    await Settings.load(MemoryFolderAccess());
    final platform = _TestPlatform(isDesktop: isDesktop);
    services = ToxenServices.create(
      platform: platform,
      player: MusicPlayerController(
        engine: FakeAudioEngine(),
        mediaTools: const NoMediaTools(),
      ),
      importer: Toxen3Importer(platform),
    );
    services.shell.isIdleDetectionEnabled = false;
    SongSelection.shared.clear();
  }

  setUp(() => createServices(isDesktop: isDesktop));

  /// Runs the frames an animation or a menu needs: the first builds it, the
  /// second starts its clock, the third finishes it.
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// The song panel alone, in the phone or the desktop layout.
  Future<void> pumpPanel(
    WidgetTester tester, {
    required bool isMobile,
    Size size = const Size(412, 915),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ToxenScope(
          services: services,
          child: ToxenThemeScope(
            child: ToxenLayoutScope(
              isMobile: isMobile,
              child: const Material(child: SongPanel()),
            ),
          ),
        ),
      ),
    );
    await frames(tester);
  }

  /// Plays [uid]. The panel learns of it in a frame and updates the
  /// floating button after it, so two pumps.
  Future<void> play(WidgetTester tester, String uid) async {
    await tester.runAsync(() async {
      await services.player.playSong(SongLibrary.getSong(uid)!);
    });
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder tileOf(String uid) => find.byWidgetPredicate(
    (widget) => widget is SongTile && widget.song.uid == uid,
  );

  Finder iconButton(String icon) => find.byWidgetPredicate(
    (widget) => widget is ToxenIconButton && widget.icon == icon,
  );

  group("SongViewMode", () {
    test("parses the saved value and falls back to automatic", () {
      expect(SongViewMode.parse("grid"), SongViewMode.grid);
      expect(SongViewMode.parse("list"), SongViewMode.list);
      expect(SongViewMode.parse("nonsense"), SongViewMode.auto);
      expect(SongViewMode.parse(null), SongViewMode.auto);
    });

    test("automatic follows the layout, the others don't", () {
      expect(SongViewMode.auto.resolveGrid(isMobileLayout: true), isTrue);
      expect(SongViewMode.auto.resolveGrid(isMobileLayout: false), isFalse);
      expect(SongViewMode.list.resolveGrid(isMobileLayout: true), isFalse);
      expect(SongViewMode.grid.resolveGrid(isMobileLayout: false), isTrue);
    });

    test("the default setting is automatic", () {
      expect(SongViewMode.current, SongViewMode.auto);
    });
  });

  group("SongGridDelegate", () {
    const delegate = SongGridDelegate();

    test("shows two columns on a 412 dp phone", () {
      const width = 412.0 - 32;
      expect(delegate.columnsFor(width), 2);
      expect(delegate.tileWidthFor(width), lessThan(190));
    });

    test("adds columns as the panel widens, never none", () {
      expect(delegate.columnsFor(100), 1);
      expect(delegate.columnsFor(560), 3);
      expect(delegate.columnsFor(760), 4);
    });

    test("puts tiles of a row at the same offset", () {
      const width = 380.0;
      final row = delegate.tileHeightFor(width) + delegate.spacing;
      expect(delegate.scrollOffsetOf(0, width), 0);
      expect(delegate.scrollOffsetOf(1, width), 0);
      expect(delegate.scrollOffsetOf(2, width), closeTo(row, 1e-9));
      expect(delegate.scrollOffsetOf(5, width), closeTo(row * 2, 1e-9));
    });
  });

  group("the panel", () {
    testWidgets("shows a grid on the phone layout by default", (tester) async {
      await pumpPanel(tester, isMobile: true);
      expect(find.byType(SongTile), findsWidgets);
      expect(find.byType(SongElement), findsNothing);
      expect(find.text("Title 00"), findsOneWidget);
    });

    testWidgets("the list is available on the phone layout", (tester) async {
      Settings.set(SettingKeys.songView, "list");
      await pumpPanel(tester, isMobile: true);
      expect(find.byType(SongElement), findsWidgets);
      expect(find.byType(SongTile), findsNothing);
    });

    testWidgets("only the visible tiles are built", (tester) async {
      await pumpPanel(tester, isMobile: true);
      expect(find.byType(SongTile).evaluate().length, lessThan(30));
    });

    testWidgets("tapping a tile plays the song", (tester) async {
      await pumpPanel(tester, isMobile: true);
      await tester.runAsync(() async {
        await tester.tap(tileOf("song-03"));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(services.player.current?.uid, "song-03");
    });

    testWidgets("long-pressing a tile opens the song actions sheet", (
      tester,
    ) async {
      await pumpPanel(tester, isMobile: true);
      await tester.longPress(tileOf("song-02"));
      await frames(tester);
      expect(find.text("Edit info"), findsOneWidget);
      expect(find.text("Artist 02 - Title 02"), findsOneWidget);
    });

    testWidgets("a long press taps lightly before the sheet opens", (
      tester,
    ) async {
      final haptics = <Object?>[];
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
      await pumpPanel(tester, isMobile: true);
      await tester.longPress(tileOf("song-02"));
      await frames(tester);
      expect(haptics, contains("HapticFeedbackType.lightImpact"));
      expect(find.text("Edit info"), findsOneWidget);
    });

    testWidgets("the playing tile shows the equalizer and the others don't", (
      tester,
    ) async {
      await pumpPanel(tester, isMobile: true);
      expect(find.byType(SongEqualizer), findsNothing);
      await play(tester, "song-01");
      expect(
        find.descendant(
          of: tileOf("song-01"),
          matching: find.byType(SongEqualizer),
        ),
        findsOneWidget,
      );
      expect(find.byType(SongEqualizer), findsOneWidget);
    });

    testWidgets("Ctrl+tap selects a tile instead of playing it", (
      tester,
    ) async {
      await pumpPanel(tester, isMobile: true);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.tap(tileOf("song-04"));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(
        SongSelection.shared.contains(SongLibrary.getSong("song-04")!),
        isTrue,
      );
      expect(services.player.current, isNull);
    });
  });

  group("the phone header", () {
    testWidgets("has a full-width search, sort, view and more buttons", (
      tester,
    ) async {
      await pumpPanel(tester, isMobile: true);
      expect(find.text("Search..."), findsOneWidget);
      expect(iconButton("arrows-sort"), findsOneWidget);
      expect(iconButton("list"), findsOneWidget);
      expect(iconButton("dots-vertical"), findsOneWidget);
      for (final icon in ["arrows-sort", "list", "dots-vertical"]) {
        final size = tester.getSize(iconButton(icon));
        expect(size.shortestSide, greaterThanOrEqualTo(44), reason: icon);
      }
      // The desktop buttons stay out of the phone header
      expect(find.text("Change Playlist"), findsNothing);
      expect(find.text("Reload Library"), findsNothing);
    });

    testWidgets("the view button switches to the list and back", (
      tester,
    ) async {
      await pumpPanel(tester, isMobile: true);
      await tester.tap(iconButton("list"));
      await tester.pump(const Duration(milliseconds: 500));
      expect(SongViewMode.current, SongViewMode.list);
      expect(find.byType(SongElement), findsWidgets);
      expect(find.byType(SongTile), findsNothing);

      await tester.tap(iconButton("layout-grid"));
      await tester.pump(const Duration(milliseconds: 500));
      expect(SongViewMode.current, SongViewMode.grid);
      expect(find.byType(SongTile), findsWidgets);
    });

    testWidgets("the sort button opens a sheet with the orders", (
      tester,
    ) async {
      await pumpPanel(tester, isMobile: true);
      await tester.tap(iconButton("arrows-sort"));
      await frames(tester);
      expect(find.text("Sort by"), findsOneWidget);
      for (final order in SongSort.values) {
        expect(find.text(order.label), findsOneWidget, reason: order.label);
      }
    });

    testWidgets("the more button offers Change Playlist and Reload Library", (
      tester,
    ) async {
      await pumpPanel(tester, isMobile: true);
      await tester.tap(iconButton("dots-vertical"));
      await frames(tester);
      expect(find.text("Change Playlist"), findsOneWidget);
      expect(find.text("Reload Library"), findsOneWidget);
    });

    testWidgets("Change Playlist opens the playlist section", (tester) async {
      await pumpPanel(tester, isMobile: true);
      await tester.tap(iconButton("dots-vertical"));
      await frames(tester);
      await tester.tap(find.text("Change Playlist"));
      await frames(tester);
      expect(services.shell.section, "playlist");
    });
  });

  group("show playing track", () {
    bool isShown(WidgetTester tester) => tester
        .widget<ShowPlayingButton>(find.byType(ShowPlayingButton))
        .visible
        .value;

    testWidgets(
      "shows while the playing song is off screen and scrolls to it",
      (tester) async {
        await pumpPanel(tester, isMobile: true);
        expect(isShown(tester), isFalse);
        await play(tester, "song-00");
        // The song is in view
        expect(isShown(tester), isFalse);

        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -4000),
        );
        await frames(tester);
        expect(tileOf("song-00"), findsNothing);
        expect(isShown(tester), isTrue);

        await tester.tap(find.byType(ShowPlayingButton));
        await frames(tester);
        expect(tileOf("song-00"), findsOneWidget);
        expect(isShown(tester), isFalse);
      },
    );

    testWidgets("scrolls to a tile far down the grid", (tester) async {
      await pumpPanel(tester, isMobile: true);
      await play(tester, "song-58");
      expect(isShown(tester), isTrue);
      await tester.tap(find.byType(ShowPlayingButton));
      await frames(tester);
      expect(tileOf("song-58"), findsOneWidget);
      expect(isShown(tester), isFalse);
    });
  });

  group("on desktop", () {
    setUpAll(() => isDesktop = true);
    tearDownAll(() => isDesktop = false);

    testWidgets("shows the list on desktop by default", (tester) async {
      await pumpPanel(tester, isMobile: false, size: const Size(480, 900));
      expect(find.byType(SongElement), findsWidgets);
      expect(find.byType(SongTile), findsNothing);
    });

    testWidgets("the grid is available on desktop", (tester) async {
      Settings.set(SettingKeys.songView, "grid");
      await pumpPanel(tester, isMobile: false, size: const Size(480, 900));
      expect(find.byType(SongTile), findsWidgets);
      expect(find.byType(SongElement), findsNothing);
    });

    testWidgets("grabbing the list with the mouse scrolls it", (tester) async {
      await pumpPanel(tester, isMobile: false, size: const Size(480, 900));
      final list = find.byType(CustomScrollView);
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      expect(position.pixels, 0);

      final mouse = await tester.startGesture(
        tester.getCenter(list),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 10; i++) {
        await mouse.moveBy(const Offset(0, -30));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await mouse.up();
      await frames(tester);
      expect(position.pixels, greaterThan(250));
    });

    testWidgets("the mouse doesn't grab the list with Drag To Scroll off", (
      tester,
    ) async {
      Settings.set(SettingKeys.dragToScroll, false);
      await pumpPanel(tester, isMobile: false, size: const Size(480, 900));
      final list = find.byType(CustomScrollView);
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;

      final mouse = await tester.startGesture(
        tester.getCenter(list),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 10; i++) {
        await mouse.moveBy(const Offset(0, -30));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await mouse.up();
      await frames(tester);
      expect(position.pixels, 0);
    });

    testWidgets("right-clicking a tile opens the menu on desktop", (
      tester,
    ) async {
      Settings.set(SettingKeys.songView, "grid");
      await pumpPanel(tester, isMobile: false, size: const Size(480, 900));
      await tester.tap(tileOf("song-01"), buttons: kSecondaryButton);
      await frames(tester);
      expect(find.text("Edit info"), findsOneWidget);
    });

    testWidgets("the desktop header keeps its buttons and adds the view one", (
      tester,
    ) async {
      await pumpPanel(tester, isMobile: false, size: const Size(480, 900));
      expect(find.text("Change Playlist"), findsOneWidget);
      expect(find.text("Reload Library"), findsOneWidget);
      expect(find.text("Show playing track"), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is ToxenButton && widget.icon == "layout-grid",
        ),
        findsOneWidget,
      );
      expect(iconButton("arrows-sort"), findsNothing);
    });
  });
}
