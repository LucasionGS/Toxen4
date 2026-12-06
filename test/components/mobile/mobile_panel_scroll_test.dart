import "dart:convert";
import "dart:io";
import "dart:math" as math;

import "package:flutter/gestures.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/mobile/mini_player.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/components/sidepanel/sidepanel_content.dart";
import "package:toxen/components/sidepanel/sidepanel_sections.dart";
import "package:toxen/theme/toxen_theme_scope.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/platform/window_controller.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";

import "../../fakes/fake_audio_engine.dart";

/// A phone, or with [isDesktop] a desktop without a window: only what the
/// shell and the sections read is real.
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
  bool get canPickFolders => true;

  @override
  bool get canOpenFileManager => false;

  @override
  bool get canPickFolderFiles => false;

  @override
  String? get defaultLibraryFolder => null;

  @override
  String? get nativeLibraryUnavailableReason => null;

  @override
  Stream<List<PickedFile>> get fileDrops => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The sections opened from elsewhere (the song menu, the theme editor
/// mode); the rest come from `visibleSidepanelSections`.
const _hiddenSections = ["subtitleEditor", "editSong", "themeEditor"];

void main() {
  late Directory temp;
  late ToxenServices services;

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync("toxen_panel_scroll_test");
    final library = p.join(temp.path, "library");
    for (var i = 0; i < 40; i++) {
      final folder = Directory(p.join(library, "Song $i"))
        ..createSync(recursive: true);
      File(p.join(folder.path, "info.json")).writeAsStringSync(
        jsonEncode({
          "uid": "song-$i",
          "artist": "Artist $i",
          "title": "Title $i",
          "paths": {"dirname": "Song $i", "media": "a.mp3"},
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
  }

  setUp(createServices);

  Future<void> pumpShell(
    WidgetTester tester, {
    required Size size,
    ShellLayout layout = ShellLayout.mobile,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ToxenRoot(services: services, layout: layout));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> open(WidgetTester tester, String section) async {
    services.shell.openSection(section);
    // The second frame ends the switch from the last section
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  /// The section's vertical scroll position. Fails when the section has
  /// none filling the panel, as then its overflow can't be reached.
  ScrollPosition panelPosition(WidgetTester tester) {
    final content = tester.getRect(find.byType(SidepanelContent));
    final scrollables = find
        .descendant(
          of: find.byType(SidepanelContent),
          matching: find.byType(Scrollable),
        )
        .evaluate()
        .map((element) => (element as StatefulElement).state)
        .cast<ScrollableState>()
        .where((state) => state.widget.axisDirection == AxisDirection.down);
    expect(scrollables, isNotEmpty, reason: "no vertical scroll view");
    final position = scrollables.first.position;
    expect(position.viewportDimension, content.height);
    return position;
  }

  Future<void> touchDrag(WidgetTester tester, double dy) async {
    await tester.timedDragFrom(
      tester.getCenter(find.byType(SidepanelContent)),
      Offset(0, dy),
      const Duration(milliseconds: 300),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets(
    "every section is one scroll view a touch drag scrolls on a short phone",
    (tester) async {
      await pumpShell(tester, size: const Size(390, 480));
      final ids = [
        for (final section in visibleSidepanelSections) section.id,
        ..._hiddenSections,
      ];
      for (final id in ids) {
        await open(tester, id);
        expect(tester.takeException(), isNull, reason: id);
        final position = panelPosition(tester);
        if (position.maxScrollExtent == 0) continue;
        await touchDrag(tester, -120);
        // A section that overflows by a few pixels only scrolls that far
        expect(
          position.pixels,
          greaterThan(math.min(50, position.maxScrollExtent - 1)),
          reason: id,
        );
        await touchDrag(tester, 400);
        expect(position.pixels, 0, reason: id);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets("Settings scrolls by touch on a phone and keeps its offset", (
    tester,
  ) async {
    await pumpShell(tester, size: const Size(390, 600));
    await open(tester, "settings");
    final position = panelPosition(tester);
    expect(position.maxScrollExtent, greaterThan(100));
    await touchDrag(tester, -200);
    final offset = position.pixels;
    expect(offset, greaterThan(100));

    services.shell.closePanel();
    await tester.pump(const Duration(seconds: 1));
    await open(tester, "settings");
    expect(panelPosition(tester).pixels, offset);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets("the song list scrolls by touch with the mini player showing", (
    tester,
  ) async {
    await pumpShell(tester, size: const Size(390, 844));
    await tester.runAsync(
      () => services.player.playSong(SongLibrary.songs.first),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MiniPlayer), findsOneWidget);

    await tester.tap(find.text("Music").last);
    await tester.pump(const Duration(seconds: 1));
    expect(services.shell.section, "songPanel");
    final position = panelPosition(tester);
    expect(position.maxScrollExtent, greaterThan(500));
    await touchDrag(tester, -300);
    expect(position.pixels, greaterThan(200));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  group("desktop", () {
    setUp(() => createServices(isDesktop: true));

    testWidgets("Settings drag-scrolls with the mouse", (tester) async {
      Settings.set(SettingKeys.settingsTab, "visuals");
      tester.view.physicalSize = const Size(480, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // The panel content alone: the desktop strip's labels overflow in the
      // test font
      await tester.pumpWidget(
        MaterialApp(
          home: ToxenScope(
            services: services,
            child: ToxenThemeScope(
              child: Material(
                child: SidepanelContent(
                  section: sidepanelSection("settings")!,
                  animate: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final position = panelPosition(tester);
      expect(position.maxScrollExtent, greaterThan(100));
      final mouse = await tester.startGesture(
        tester.getCenter(find.byType(SidepanelContent)),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        await mouse.moveBy(const Offset(0, -15));
      }
      await mouse.up();
      await tester.pump(const Duration(seconds: 2));
      expect(position.pixels, greaterThan(100));
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  });
}
