import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/subtitle_editor/subtitle_cue_row.dart";
import "package:toxen/components/subtitle_editor/subtitle_editor_controller.dart";
import "package:toxen/components/subtitle_editor/subtitle_editor_host.dart";
import "package:toxen/components/subtitle_editor/subtitle_editor_toolbar.dart";
import "package:toxen/components/subtitle_editor/subtitle_timestamp_input.dart";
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
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";

import "../../fakes/fake_audio_engine.dart";

/// A platform with only what the shell scope reads.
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

class _FakeHost implements SubtitleEditorHost {
  final _changes = ValueNotifier<int>(0);

  @override
  Duration position = Duration.zero;

  @override
  bool isPlaying = false;

  @override
  Listenable get positionChanges => _changes;

  @override
  Future<void> seek(Duration target) async => position = target;

  @override
  Future<void> pause() async => isPlaying = false;

  @override
  void showTrack(SubtitleTrack track) {}

  @override
  Future<void> reloadSubtitles() async {}

  @override
  void resetPlaybackRate() {}

  @override
  Future<void> saveSong(Song song) async {}
}

const _srt =
    "1\n00:00:01,000 --> 00:00:03,000\nFirst\n\n"
    "2\n00:00:04,000 --> 00:00:06,000\nSecond\n\n";

void main() {
  late Directory temp;
  late ToxenServices services;
  late SubtitleEditorController editor;
  late _FakeHost host;
  var copies = 0;
  var cuts = 0;
  var pastes = 0;
  var generates = 0;
  var exits = 0;

  setUp(() async {
    await Settings.load(MemoryFolderAccess());
    final platform = _TestPlatform();
    services = ToxenServices.create(
      platform: platform,
      importer: Toxen3Importer(platform),
      player: MusicPlayerController(
        engine: FakeAudioEngine(),
        mediaTools: const NoMediaTools(),
      ),
    );
    services.shell.isIdleDetectionEnabled = false;
    temp = Directory.systemTemp.createTempSync("toxen_subtitle_layout");
    final library = p.join(temp.path, "library");
    Directory(p.join(library, "Song")).createSync(recursive: true);
    File(p.join(library, "Song", "lyrics.srt")).writeAsStringSync(_srt);
    final song = Song(
      uid: "u",
      paths: SongPaths(dirname: "Song", subtitles: "lyrics.srt"),
    )..storage = LocalSongStorage(library);
    host = _FakeHost()..position = const Duration(seconds: 5);
    editor = SubtitleEditorController(
      song: song,
      host: host,
      previewDelay: Duration.zero,
    );
    await editor.start();
    copies = cuts = pastes = generates = exits = 0;
  });

  tearDown(() {
    editor.dispose();
    temp.deleteSync(recursive: true);
  });

  Future<void> pumpToolbar(
    WidgetTester tester, {
    required Size size,
    required bool isMobile,
    bool withGenerate = true,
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
              child: Material(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: SubtitleEditorToolbar(
                      controller: editor,
                      songName: "Song",
                      playbackRate: 1,
                      onPlaybackRateChanged: (_) {},
                      onSave: () {},
                      onExit: () => exits++,
                      onCopy: () => copies++,
                      onCut: () => cuts++,
                      onPaste: () => pastes++,
                      onGenerate: withGenerate ? () => generates++ : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  Finder iconButton(String icon) => find.byWidgetPredicate(
    (widget) => widget is ToxenIconButton && widget.icon == icon,
  );

  /// Opens the "more" button and settles the sheet or menu.
  Future<void> openMore(WidgetTester tester) async {
    await tester.tap(iconButton("dots-vertical"));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  group("toolbar on a phone", () {
    const phone = Size(412, 915);

    testWidgets("fits 412 px with only the primary actions", (tester) async {
      await pumpToolbar(tester, size: phone, isMobile: true);
      expect(tester.takeException(), isNull);
      expect(find.text("Save"), findsOneWidget);
      expect(find.text("Add cue"), findsOneWidget);
      expect(iconButton("arrow-back-up"), findsOneWidget);
      expect(iconButton("arrow-forward-up"), findsOneWidget);
      expect(iconButton("player-play"), findsOneWidget);
      expect(iconButton("dots-vertical"), findsOneWidget);
      // Everything else lives in the overflow
      expect(iconButton("copy"), findsNothing);
      expect(iconButton("scissors"), findsNothing);
      expect(iconButton("clipboard"), findsNothing);
      expect(iconButton("player-skip-back"), findsNothing);
      expect(find.text("Global style"), findsNothing);
      expect(find.text("Generate"), findsNothing);
      final toolbar = tester.getRect(find.byType(SubtitleEditorToolbar));
      expect(toolbar.right, lessThanOrEqualTo(phone.width));
    });

    testWidgets("keeps every visible control within the screen and 44 dp", (
      tester,
    ) async {
      await pumpToolbar(tester, size: phone, isMobile: true);
      for (final icon in [
        "arrow-back-up",
        "arrow-forward-up",
        "dots-vertical",
        "door-exit",
      ]) {
        final rect = tester.getRect(iconButton(icon));
        expect(rect.width, greaterThanOrEqualTo(44), reason: icon);
        expect(rect.height, greaterThanOrEqualTo(44), reason: icon);
        expect(rect.right, lessThanOrEqualTo(phone.width), reason: icon);
      }
      final save = tester.getRect(find.text("Save"));
      final addCue = tester.getRect(find.text("Add cue"));
      expect(addCue.right, lessThanOrEqualTo(phone.width));
      expect(save.left, greaterThanOrEqualTo(0));
    });

    testWidgets("the sheet runs the callbacks of the hidden actions", (
      tester,
    ) async {
      await pumpToolbar(tester, size: phone, isMobile: true);
      editor.selectCue(editor.cues.first.uid);
      await tester.pump();

      await openMore(tester);
      expect(find.text("Copy selection"), findsOneWidget);
      await tester.tap(find.text("Copy selection"));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(copies, 1);

      await openMore(tester);
      await tester.tap(find.text("Cut selection"));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(cuts, 1);

      await openMore(tester);
      await tester.tap(find.text("Generate subtitles"));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(generates, 1);

      await openMore(tester);
      await tester.tap(find.text("Add style change"));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(editor.styleEvents, hasLength(1));

      await openMore(tester);
      expect(host.position, const Duration(seconds: 5));
      await tester.tap(find.text("Go to start"));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(host.position, Duration.zero);

      final timeline = editor.timelineVisible;
      await openMore(tester);
      await tester.tap(find.text(timeline ? "Hide timeline" : "Show timeline"));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(editor.timelineVisible, !timeline);
    });

    testWidgets("the sheet disables clipboard actions that can't run", (
      tester,
    ) async {
      await pumpToolbar(tester, size: phone, isMobile: true);
      await openMore(tester);
      await tester.tap(find.text("Paste at playhead"));
      await tester.pump(const Duration(seconds: 1));
      expect(pastes, 0);
      // The sheet stays open on a disabled action
      expect(find.text("Paste at playhead"), findsOneWidget);
    });

    testWidgets("the sheet picks the format in a second sheet", (tester) async {
      await pumpToolbar(tester, size: phone, isMobile: true);
      expect(editor.format, SubtitleFormat.srt);
      await openMore(tester);
      await tester.tap(find.text("Format: .srt"));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.tap(find.text(".vtt (WebVTT)"));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(editor.format, SubtitleFormat.vtt);
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets("the global style opens as a panel under the bar", (
      tester,
    ) async {
      await pumpToolbar(tester, size: phone, isMobile: true);
      await openMore(tester);
      await tester.tap(find.text("Global style"));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(tester.takeException(), isNull);
      expect(find.text("Font size (px)"), findsWidgets);
      final panel = tester.getRect(find.text("Font size (px)").first);
      expect(panel.right, lessThanOrEqualTo(phone.width));
    });
  });

  group("toolbar on desktop", () {
    testWidgets("keeps every control in the bar when it is wide", (
      tester,
    ) async {
      await pumpToolbar(tester, size: const Size(1280, 768), isMobile: false);
      expect(tester.takeException(), isNull);
      expect(iconButton("copy"), findsOneWidget);
      expect(iconButton("scissors"), findsOneWidget);
      expect(iconButton("clipboard"), findsOneWidget);
      expect(find.text("Add style"), findsOneWidget);
      expect(find.text("Global style"), findsOneWidget);
      expect(find.text("Generate"), findsOneWidget);
      expect(iconButton("dots-vertical"), findsNothing);
      // The closed format select is short, not cut off
      expect(find.text(".srt"), findsOneWidget);
    });

    testWidgets("moves the secondary controls into a menu when narrow", (
      tester,
    ) async {
      await pumpToolbar(tester, size: const Size(600, 600), isMobile: false);
      expect(tester.takeException(), isNull);
      expect(iconButton("copy"), findsNothing);
      expect(find.text("Save"), findsOneWidget);
      editor.selectCue(editor.cues.first.uid);
      await tester.pump();

      await openMore(tester);
      expect(find.text(".vtt (WebVTT)"), findsOneWidget);
      await tester.tap(find.text("Copy selection"));
      await tester.pump(const Duration(seconds: 1));
      expect(copies, 1);

      await openMore(tester);
      await tester.tap(find.text(".lrc (Lyrics)"));
      await tester.pump(const Duration(seconds: 1));
      expect(editor.format, SubtitleFormat.lrc);
      await tester.pump(const Duration(milliseconds: 10));
    });
  });

  group("cue row", () {
    Future<void> pumpRow(
      WidgetTester tester, {
      required bool isMobile,
      required Size size,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cue = editor.cues.first;
      await tester.pumpWidget(
        MaterialApp(
          home: ToxenThemeScope(
            child: ToxenLayoutScope(
              isMobile: isMobile,
              child: Material(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: size.width - 32,
                    child: SubtitleCueRow(
                      controller: editor,
                      cue: cue,
                      isActive: false,
                      isSelected: false,
                      isOverlapping: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets("has 44 dp targets that fit a phone", (tester) async {
      await pumpRow(tester, isMobile: true, size: const Size(412, 915));
      expect(tester.takeException(), isNull);
      final buttons = tester
          .widgetList<ToxenIconButton>(find.byType(ToxenIconButton))
          .toList();
      expect(buttons, hasLength(6));
      for (final button in buttons) {
        expect(button.size, greaterThanOrEqualTo(44), reason: button.icon);
      }
      final rows = [
        for (final button in buttons) tester.getRect(find.byWidget(button)),
      ];
      for (final rect in rows) {
        expect(rect.right, lessThanOrEqualTo(412));
      }
      // Delete is the last button, set apart from the style toggle
      final style = tester.getRect(iconButton("palette"));
      final delete = tester.getRect(iconButton("trash"));
      expect(delete.left - style.right, greaterThanOrEqualTo(44));
    });

    testWidgets("keeps compact 28 px buttons with tooltips on desktop", (
      tester,
    ) async {
      await pumpRow(tester, isMobile: false, size: const Size(480, 600));
      expect(tester.takeException(), isNull);
      final buttons = tester
          .widgetList<ToxenIconButton>(find.byType(ToxenIconButton))
          .toList();
      expect(buttons, hasLength(6));
      for (final button in buttons) {
        expect(button.size, greaterThanOrEqualTo(28), reason: button.icon);
        expect(button.tooltip, isNotNull, reason: button.icon);
      }
    });

    testWidgets("opens the style options on a phone without overflow", (
      tester,
    ) async {
      await pumpRow(tester, isMobile: true, size: const Size(412, 915));
      await tester.tap(iconButton("palette"));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.text("Bold"), findsOneWidget);
      expect(find.text("Italic"), findsOneWidget);
    });

    testWidgets(
      "labels the set-to-playhead buttons with arrows, not brackets",
      (tester) async {
        await pumpRow(tester, isMobile: true, size: const Size(412, 915));
        expect(iconButton("arrow-right-bar"), findsOneWidget);
        expect(iconButton("arrow-left-bar"), findsOneWidget);
        expect(iconButton("brackets-contain-start"), findsNothing);
      },
    );

    testWidgets("time fields are taller with bigger text on a phone", (
      tester,
    ) async {
      await pumpRow(tester, isMobile: true, size: const Size(412, 915));
      final fields = find.byType(SubtitleTimestampInput);
      expect(fields, findsNWidgets(2));
      for (final field in fields.evaluate()) {
        final rect = tester.getRect(find.byWidget(field.widget));
        expect(rect.height, greaterThanOrEqualTo(44));
        expect(rect.width, greaterThan(SubtitleTimestampInput.defaultWidth));
      }
      final text = tester.widgetList<EditableText>(
        find.descendant(of: fields, matching: find.byType(EditableText)),
      );
      for (final field in text) {
        expect(field.style.fontSize, greaterThanOrEqualTo(14));
        expect(field.keyboardType, TextInputType.datetime);
      }
    });

    testWidgets("a tapped time field selects its text on a phone", (
      tester,
    ) async {
      await pumpRow(tester, isMobile: true, size: const Size(412, 915));
      await tester.tap(find.byType(SubtitleTimestampInput).first);
      await tester.pump();
      final field = tester.widget<EditableText>(
        find
            .descendant(
              of: find.byType(SubtitleTimestampInput).first,
              matching: find.byType(EditableText),
            )
            .first,
      );
      expect(field.controller.selection.isCollapsed, isFalse);
      expect(field.controller.selection.start, 0);
    });
  });
}
