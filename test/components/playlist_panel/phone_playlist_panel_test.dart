import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/images/song_cover.dart";
import "package:toxen/components/mobile/mobile_back_scope.dart";
import "package:toxen/components/mobile/mobile_ui_controller.dart";
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/components/playlist_panel/phone_playlist_pages.dart";
import "package:toxen/components/playlist_panel/playlist_card.dart";
import "package:toxen/components/playlist_panel/playlist_mosaic.dart";
import "package:toxen/components/playlist_panel/playlist_page.dart";
import "package:toxen/components/playlist_panel/playlist_panel.dart";
import "package:toxen/components/playlist_panel/playlist_tile.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/song_panel/song_element.dart";
import "package:toxen/components/song_panel/song_selection.dart";
import "package:toxen/components/song_panel/song_tile.dart";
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
import "package:toxen/toxen/playlists.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";

import "../../fakes/fake_audio_engine.dart";

/// A phone without a window: only what the panel reads is real.
class _TestPlatform implements ToxenPlatform {
  final _appData = MemoryFolderAccess();

  @override
  bool get isDesktop => false;

  @override
  bool get isMobile => true;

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
  late LocalSongStorage storage;
  late ToxenServices services;
  late MobileUiController ui;

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync("toxen_phone_playlists_test");
    final library = p.join(temp.path, "library");
    for (var i = 0; i < 6; i++) {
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
    storage = LocalSongStorage(library);
    await SongLibrary.load(storage);
  });

  tearDownAll(() => temp.deleteSync(recursive: true));

  Future<void> writePlaylists() async {
    final entries = <Map<String, Object?>>[
      {"id": "pAlpha", "name": "Alpha", "songList": <String>[]},
      {
        "id": "pBeta",
        "name": "Beta",
        "songList": ["song-04"],
      },
      {
        "id": "pGamma",
        "name": "Gamma",
        "songList": ["song-01", "song-02", "song-03", "song-05", "song-00"],
      },
      {
        "id": "pDelta",
        "name": "Delta",
        "songList": ["song-02", "song-03"],
      },
    ];
    File(p.join(temp.path, "library", "playlists.json"))
        .writeAsStringSync(jsonEncode(entries));
    await Playlists.load(storage);
  }

  setUp(() async {
    await writePlaylists();
    Playlists.setActive(null);
    PhonePlaylistPages.close();
    Notify.dismissAll();
    SongSelection.shared.clear();
    await Settings.load(MemoryFolderAccess());
    final platform = _TestPlatform();
    services = ToxenServices.create(
      platform: platform,
      player: MusicPlayerController(
        engine: FakeAudioEngine(),
        mediaTools: const NoMediaTools(),
      ),
      importer: Toxen3Importer(platform),
    );
    services.shell.isIdleDetectionEnabled = false;
    ui = MobileUiController.of(services.shell);
  });

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// The Playlist section alone, in the phone or the desktop layout.
  Future<void> pumpPanel(
    WidgetTester tester, {
    bool isMobile = true,
    Size size = const Size(412, 915),
    bool isPadded = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    services.shell.openSection("playlist");
    await tester.pumpWidget(
      MaterialApp(
        home: ToxenScope(
          services: services,
          child: ToxenThemeScope(
            child: ToxenLayoutScope(
              isMobile: isMobile,
              child: MobileBackScope(
                ui: ui,
                shell: services.shell,
                // A different parent, as after a rotation, makes a new panel
                child: Material(
                  child: isPadded
                      ? const Padding(
                          padding: EdgeInsets.zero,
                          child: PlaylistPanel(),
                        )
                      : const PlaylistPanel(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await frames(tester);
  }

  Finder tileOf(String name) => find.byWidgetPredicate(
    (widget) =>
        widget is PlaylistTile &&
        (widget.playlist?.name ?? "All Tracks") == name,
  );

  Finder iconButton(String icon) => find.byWidgetPredicate(
    (widget) => widget is ToxenIconButton && widget.icon == icon,
  );

  /// Lets a playlists.json write finish: its steps complete in real time,
  /// and each one's continuation runs on the next pump.
  Future<void> finishFileWrites(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
  }

  Future<void> openPage(WidgetTester tester, String name) async {
    await tester.tap(tileOf(name));
    await frames(tester);
  }

  group("the tiles", () {
    testWidgets("list All Tracks first, then the playlists by name", (
      tester,
    ) async {
      await pumpPanel(tester);
      final names = [
        for (final tile in tester.widgetList<PlaylistTile>(
          find.byType(PlaylistTile),
        ))
          tile.playlist?.name ?? "All Tracks",
      ];
      expect(names, ["All Tracks", "Alpha", "Beta", "Delta", "Gamma"]);
      expect(find.byType(PlaylistCard), findsNothing);
      expect(find.text("New playlist"), findsOneWidget);
    });

    testWidgets("show the song count under the name", (tester) async {
      await pumpPanel(tester);
      expect(
        find.descendant(
          of: tileOf("All Tracks"),
          matching: find.text("6 songs"),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tileOf("Beta"), matching: find.text("1 song")),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tileOf("Alpha"), matching: find.text("0 songs")),
        findsOneWidget,
      );
    });

    testWidgets("make a mosaic of up to four covers", (tester) async {
      await pumpPanel(tester);
      int covers(String name) => find
          .descendant(of: tileOf(name), matching: find.byType(SongCover))
          .evaluate()
          .length;
      // No song: a placeholder with an icon, no covers
      expect(covers("Alpha"), 0);
      // One song: its cover whole
      expect(covers("Beta"), 1);
      // Two songs: two covers and two free cells
      expect(covers("Delta"), 2);
      // Five songs: only the first four
      expect(covers("Gamma"), 4);
      expect(covers("All Tracks"), 4);
    });

    testWidgets("mark the active playlist", (tester) async {
      Playlists.setActive(Playlists.byId("pGamma"));
      await pumpPanel(tester);
      const mark = ValueKey("active-mark");
      expect(find.byKey(mark), findsOneWidget);
      expect(
        find.descendant(of: tileOf("Gamma"), matching: find.byKey(mark)),
        findsOneWidget,
      );
      Playlists.setActive(null);
      await tester.pump();
      expect(
        find.descendant(of: tileOf("All Tracks"), matching: find.byKey(mark)),
        findsOneWidget,
      );
      expect(find.byKey(mark), findsOneWidget);
    });

    testWidgets("keep the desktop's cards on the desktop layout", (
      tester,
    ) async {
      await pumpPanel(tester, isMobile: false, size: const Size(1280, 768));
      expect(find.byType(PlaylistTile), findsNothing);
      expect(find.byType(PlaylistCard), findsWidgets);
    });

    testWidgets("New playlist asks for a name, creates it and opens it", (
      tester,
    ) async {
      await pumpPanel(tester);
      await tester.tap(find.text("New playlist"));
      await frames(tester);
      await tester.enterText(find.byType(EditableText), "Zeta");
      await tester.pump();
      await tester.tap(find.text("Create"));
      await finishFileWrites(tester);
      await frames(tester);
      expect(Playlists.all.map((p) => p.name), contains("Zeta"));
      final page = tester.widget<PlaylistPage>(find.byType(PlaylistPage));
      expect(page.playlist?.name, "Zeta");
    });
  });

  group("the page", () {
    testWidgets("opens on a tap with the name, count and buttons", (
      tester,
    ) async {
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      expect(find.byType(PlaylistPage), findsOneWidget);
      expect(find.text("Gamma"), findsOneWidget);
      expect(find.text("5 songs"), findsOneWidget);
      expect(find.text("Play"), findsOneWidget);
      expect(find.text("Shuffle"), findsOneWidget);
      expect(iconButton("arrow-left"), findsOneWidget);
      expect(iconButton("dots-vertical"), findsOneWidget);
      expect(find.byType(PlaylistMosaic), findsOneWidget);
    });

    testWidgets("lists the songs in playlist order, as a grid", (tester) async {
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      expect(find.byType(SongElement), findsNothing);
      expect(find.text("Title 01"), findsOneWidget);
    });

    testWidgets("lists the songs as rows when the view is the list", (
      tester,
    ) async {
      Settings.set(SettingKeys.songView, "list");
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      expect(find.byType(SongTile), findsNothing);
      expect(find.byType(SongElement), findsNWidgets(5));
    });

    testWidgets("the back arrow returns to the grid", (tester) async {
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      await tester.tap(iconButton("arrow-left"));
      await frames(tester);
      expect(find.byType(PlaylistPage), findsNothing);
      expect(find.byType(PlaylistTile), findsWidgets);
      expect(PhonePlaylistPages.current.value, isNull);
    });

    testWidgets("Android back closes the page first, then the panel", (
      tester,
    ) async {
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      expect(ui.hasBackTarget, isTrue);

      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(find.byType(PlaylistPage), findsNothing);
      expect(services.shell.isPanelOpen, isTrue);

      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(services.shell.isPanelOpen, isFalse);
    });

    testWidgets("closing the panel leaves no page behind", (tester) async {
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      services.shell.closePanel();
      await tester.pumpWidget(const SizedBox());
      await frames(tester);
      expect(PhonePlaylistPages.current.value, isNull);
      expect(ui.hasBackTarget, isFalse);
    });

    testWidgets("a panel rebuilt in place of the old one keeps the page", (
      tester,
    ) async {
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      await pumpPanel(tester, isPadded: true);
      expect(tester.takeException(), isNull);
      expect(find.byType(PlaylistPage), findsOneWidget);
      expect(ui.hasBackTarget, isTrue);

      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(find.byType(PlaylistPage), findsNothing);
    });

    testWidgets("Play makes the playlist active and plays its first song", (
      tester,
    ) async {
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      await tester.runAsync(() async {
        await tester.tap(find.text("Play"));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(Playlists.active?.name, "Gamma");
      expect(services.player.current?.uid, "song-01");
    });

    testWidgets("Shuffle turns shuffle on and plays a song of the playlist", (
      tester,
    ) async {
      await pumpPanel(tester);
      await openPage(tester, "Delta");
      await tester.runAsync(() async {
        await tester.tap(find.text("Shuffle"));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(Playlists.active?.name, "Delta");
      expect(services.player.shuffle, isTrue);
      expect(["song-02", "song-03"], contains(services.player.current?.uid));
    });

    testWidgets("tapping a song plays it within the playlist", (tester) async {
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      await tester.runAsync(() async {
        await tester.tap(find.text("Title 03"));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(services.player.current?.uid, "song-03");
      expect(Playlists.active?.name, "Gamma");
      expect(services.player.playableSongs.map((s) => s.uid), [
        "song-01",
        "song-02",
        "song-03",
        "song-05",
        "song-00",
      ]);
    });

    testWidgets("an empty playlist disables Play and Shuffle", (tester) async {
      await pumpPanel(tester);
      await openPage(tester, "Alpha");
      expect(find.textContaining("has no songs yet"), findsOneWidget);
      await tester.tap(find.text("Play"));
      await tester.pump();
      expect(services.player.current, isNull);
      expect(Playlists.active, isNull);
    });

    testWidgets("the menu has Rename, Delete and Set as active", (
      tester,
    ) async {
      await pumpPanel(tester);
      await openPage(tester, "Gamma");
      await tester.tap(iconButton("dots-vertical"));
      await frames(tester);
      for (final label in [
        "Play",
        "Shuffle",
        "Set as active",
        "Rename",
        "Delete",
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      await tester.tap(find.text("Set as active"));
      await frames(tester);
      expect(Playlists.active?.name, "Gamma");
    });

    testWidgets("deleting the playlist from its menu closes the page", (
      tester,
    ) async {
      await pumpPanel(tester);
      await openPage(tester, "Delta");
      await tester.tap(iconButton("dots-vertical"));
      await frames(tester);
      await tester.tap(find.text("Delete"));
      await frames(tester);
      await tester.tap(find.text("Delete").last);
      await frames(tester);
      await finishFileWrites(tester);
      // Lets the "Removed playlist" toast expire
      await tester.pump(const Duration(seconds: 4));
      expect(Playlists.byId("pDelta"), isNull);
      expect(find.byType(PlaylistPage), findsNothing);
    });
  });

  group("the long-press sheet", () {
    testWidgets("offers Play, Shuffle, Rename, Delete and Set as active", (
      tester,
    ) async {
      await pumpPanel(tester);
      await tester.longPress(tileOf("Gamma"));
      await frames(tester);
      for (final label in [
        "Play",
        "Shuffle",
        "Rename",
        "Delete",
        "Set as active",
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets("Set as active marks the tile", (tester) async {
      await pumpPanel(tester);
      await tester.longPress(tileOf("Beta"));
      await frames(tester);
      await tester.tap(find.text("Set as active"));
      await frames(tester);
      expect(Playlists.active?.name, "Beta");
      expect(
        find.descendant(
          of: tileOf("Beta"),
          matching: find.byKey(const ValueKey("active-mark")),
        ),
        findsOneWidget,
      );
    });

    testWidgets("Play plays the playlist", (tester) async {
      await pumpPanel(tester);
      await tester.longPress(tileOf("Beta"));
      await frames(tester);
      // The sheet closes first, then the song loads in real time
      await tester.tap(find.text("Play"));
      await frames(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(services.player.current?.uid, "song-04");
      expect(Playlists.active?.name, "Beta");
    });

    testWidgets("All Tracks can't be renamed or deleted", (tester) async {
      await pumpPanel(tester);
      await tester.longPress(tileOf("All Tracks"));
      await frames(tester);
      expect(find.text("Play"), findsOneWidget);
      expect(find.text("Rename"), findsNothing);
      expect(find.text("Delete"), findsNothing);
    });
  });
}
