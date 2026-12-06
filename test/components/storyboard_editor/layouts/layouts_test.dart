import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/edit_song/background_file_source.dart";
import "package:toxen/components/storyboard_editor/editor_keys.dart";
import "package:toxen/components/storyboard_editor/layouts/desktop_editor_layout.dart";
import "package:toxen/components/storyboard_editor/layouts/editor_dialogs.dart";
import "package:toxen/components/storyboard_editor/layouts/editor_panels.dart";
import "package:toxen/components/storyboard_editor/layouts/mobile_editor_layout.dart";
import "package:toxen/components/storyboard_editor/model/editor_actions.dart";
import "package:toxen/components/storyboard_editor/model/editor_clipboard.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/model/editor_state.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_host.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_session.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_view.dart";
import "package:toxen/theme/toxen_layout_scope.dart";
import "package:toxen/theme/toxen_theme_scope.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

import "../model/model_fixtures.dart";

class _FakeHost implements StoryboardEditorHost {
  final _changes = ValueNotifier<int>(0);

  Storyboard? loaded;
  final saved = <Storyboard>[];
  final seeks = <Duration>[];
  int plays = 0;
  int pauses = 0;
  bool canConvert = false;

  @override
  final Song song = Song(uid: "test-song");

  @override
  Duration position = Duration.zero;

  @override
  Duration duration = const Duration(minutes: 3);

  @override
  bool isPlaying = false;

  @override
  Listenable get playbackChanges => _changes;

  @override
  double playbackRate = 1;

  @override
  Future<void> seek(Duration target) async {
    seeks.add(target);
    position = target;
    _changes.value++;
  }

  @override
  Future<void> play() async {
    plays++;
    isPlaying = true;
    _changes.value++;
  }

  @override
  Future<void> pause() async {
    pauses++;
    isPlaying = false;
    _changes.value++;
  }

  @override
  void showStoryboard(Storyboard storyboard) {}

  @override
  Future<Storyboard?> loadStoryboard() async => loaded;

  @override
  Future<bool> saveStoryboard(Storyboard storyboard) async {
    saved.add(storyboard);
    return true;
  }

  @override
  bool get needsOggWarning => false;

  @override
  bool get canConvertToOgg => canConvert;

  @override
  Future<bool> convertToOgg() async => false;

  @override
  BackgroundFileSource get imageSource => SongImageSource(song);
}

const _timelineKey = ValueKey("stand-in-timeline");
const _inspectorKey = ValueKey("stand-in-inspector");
const _fieldKey = ValueKey("stand-in-field");

late _FakeHost _host;
late StoryboardEditorSession _session;
int _exits = 0;

Future<void> _pumpEditor(
  WidgetTester tester, {
  required Size size,
  bool isMobile = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _host = _FakeHost()
    ..loaded = Storyboard(
      bpm: 120,
      events: [
        ev(1000, 2000),
        ev(3000, 4000, component: "pulse"),
      ],
    );
  _session = StoryboardEditorSession(
    host: _host,
    state: EditorState(clipboard: EditorClipboard()),
  );
  addTearDown(() async {
    // The screen's ticker stops with the screen, before the session goes
    await tester.pumpWidget(const SizedBox());
    _session.dispose();
  });
  await tester.runAsync(_session.load);
  _exits = 0;
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, navigator) => ToxenThemeScope(
        child: ToxenLayoutScope(isMobile: isMobile, child: navigator!),
      ),
      home: Material(
        child: StoryboardEditorScreen(
          session: _session,
          onExit: () => _exits++,
          preview: const ColoredBox(color: Color(0xFF123456)),
          timelineBuilder: (context, onOpenInspector) =>
              const SizedBox.expand(key: _timelineKey),
          inspectorBuilder: (context) => const SizedBox.expand(
            key: _inspectorKey,
            child: TextField(key: _fieldKey),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  LogicalKeyboardKey? modifier,
  LogicalKeyboardKey? second,
}) async {
  if (modifier != null) await tester.sendKeyDownEvent(modifier);
  if (second != null) await tester.sendKeyDownEvent(second);
  await tester.sendKeyEvent(key);
  if (second != null) await tester.sendKeyUpEvent(second);
  if (modifier != null) await tester.sendKeyUpEvent(modifier);
  await tester.pump();
}

void main() {
  group("layout choice", () {
    testWidgets("a wide window builds the desktop layout", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      expect(find.byType(DesktopEditorLayout), findsOneWidget);
      expect(find.byType(MobileEditorLayout), findsNothing);
      expect(find.byKey(_timelineKey), findsOneWidget);
      expect(find.byKey(_inspectorKey), findsOneWidget);
      expect(
        tester.getSize(find.byKey(_inspectorKey)).width,
        DesktopEditorLayout.inspectorWidth,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets("a tablet builds the desktop layout with touch", (
      tester,
    ) async {
      await _pumpEditor(tester, size: const Size(1280, 800), isMobile: true);
      expect(find.byType(DesktopEditorLayout), findsOneWidget);
      final layout = tester.widget<DesktopEditorLayout>(
        find.byType(DesktopEditorLayout),
      );
      expect(layout.input, TimelineInput.touch);
      expect(tester.takeException(), isNull);
    });

    testWidgets("a phone builds the portrait layout", (tester) async {
      await _pumpEditor(tester, size: const Size(412, 915), isMobile: true);
      final layout = tester.widget<MobileEditorLayout>(
        find.byType(MobileEditorLayout),
      );
      expect(layout.isLandscape, isFalse);
      expect(find.byKey(const ValueKey("add-event-button")), findsOneWidget);
      // The preview takes about a third of the height
      final preview = tester.getSize(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color.toARGB32() == 0xFF123456,
        ),
      );
      expect(preview.height, closeTo(915 * 0.35 - 16 - 26, 30));
      expect(tester.takeException(), isNull);
    });

    testWidgets("a phone on its side builds the landscape layout", (
      tester,
    ) async {
      await _pumpEditor(tester, size: const Size(780, 400), isMobile: true);
      final layout = tester.widget<MobileEditorLayout>(
        find.byType(MobileEditorLayout),
      );
      expect(layout.isLandscape, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group("keys", () {
    testWidgets("Ctrl+Z and Ctrl+Shift+Z undo and redo", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      final state = _session.state;
      state.addEventAt("text", const Duration(seconds: 5));
      expect(state.document.events, hasLength(3));
      await _press(
        tester,
        LogicalKeyboardKey.keyZ,
        modifier: LogicalKeyboardKey.controlLeft,
      );
      expect(state.document.events, hasLength(2));
      await _press(
        tester,
        LogicalKeyboardKey.keyZ,
        modifier: LogicalKeyboardKey.controlLeft,
        second: LogicalKeyboardKey.shiftLeft,
      );
      expect(state.document.events, hasLength(3));
      await _press(
        tester,
        LogicalKeyboardKey.keyZ,
        modifier: LogicalKeyboardKey.controlLeft,
      );
      await _press(
        tester,
        LogicalKeyboardKey.keyY,
        modifier: LogicalKeyboardKey.controlLeft,
      );
      expect(state.document.events, hasLength(3));
    });

    testWidgets("Delete removes the selection", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      final state = _session.state;
      state.select(EditorSelection.only(idAt(state, 0)));
      await _press(tester, LogicalKeyboardKey.delete);
      expect(state.document.events, hasLength(1));
      expect(state.selection.isEmpty, isTrue);
    });

    testWidgets("Space plays and pauses", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await _press(tester, LogicalKeyboardKey.space);
      expect(_host.plays, 1);
      await _press(tester, LogicalKeyboardKey.space);
      expect(_host.pauses, 1);
    });

    testWidgets("keys are ignored while a text field has focus", (
      tester,
    ) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await tester.tap(find.byKey(_fieldKey));
      await tester.pump();
      await _press(tester, LogicalKeyboardKey.space);
      expect(_host.plays, 0);
    });

    testWidgets("arrows nudge the selection by a grid step", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      final state = _session.state;
      state.select(EditorSelection.only(idAt(state, 0)));
      await _press(tester, LogicalKeyboardKey.arrowRight);
      // 120 BPM in 4/4 with quarter steps: 500 ms
      expect(state.document.events.first.event.start, ms(1500));
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      expect(state.document.events.first.event.start, ms(1000));
    });

    testWidgets("arrows move the playhead with nothing selected", (
      tester,
    ) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(_host.seeks.last, ms(500));
    });

    testWidgets("Ctrl+A selects all and Escape clears", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await _press(
        tester,
        LogicalKeyboardKey.keyA,
        modifier: LogicalKeyboardKey.controlLeft,
      );
      expect(_session.state.selection.length, 2);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(_session.state.selection.isEmpty, isTrue);
    });

    testWidgets("Ctrl+S saves", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await _press(
        tester,
        LogicalKeyboardKey.keyS,
        modifier: LogicalKeyboardKey.controlLeft,
      );
      await tester.pump();
      expect(_host.saved, hasLength(1));
    });

    testWidgets("? shows the shortcut sheet", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.slash, character: "?");
      await tester.sendKeyUpEvent(LogicalKeyboardKey.slash);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text("Keyboard and mouse"), findsOneWidget);
      expect(find.text(EditorKeys.mouseShortcuts.first.action), findsOneWidget);
    });
  });

  group("closing", () {
    testWidgets("a clean editor closes at once", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await tester.tap(find.byTooltip("Close"));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_exits, 1);
      expect(find.text("Unsaved changes"), findsNothing);
    });

    testWidgets("unsaved changes ask first", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      _session.state.addEventAt("text", const Duration(seconds: 5));
      await tester.pump();
      expect(find.byKey(const ValueKey("unsaved-dot")), findsOneWidget);
      await tester.tap(find.byTooltip("Close"));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text("Unsaved changes"), findsWidgets);
      expect(_exits, 0);
      // Cancel stays
      await tester.tap(find.text("Cancel"));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_exits, 0);
      // Discard leaves without saving
      await tester.tap(find.byTooltip("Close"));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text("Discard"));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_exits, 1);
      expect(_host.saved, isEmpty);
    });

    testWidgets("Save in the question saves, then leaves", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      _session.state.addEventAt("text", const Duration(seconds: 5));
      await tester.pump();
      await tester.tap(find.byTooltip("Close"));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text("Save").last);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_host.saved, hasLength(1));
      expect(_exits, 1);
    });

    testWidgets("the phone app bar's back asks first too", (tester) async {
      await _pumpEditor(tester, size: const Size(412, 915), isMobile: true);
      _session.state.addEventAt("text", const Duration(seconds: 5));
      await tester.pump();
      await tester.tap(find.byTooltip("Close"));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text("Unsaved changes"), findsWidgets);
      expect(_exits, 0);
    });
  });

  group("panels", () {
    testWidgets("the inspector sheet opens on selection and closes when it "
        "is cleared", (tester) async {
      await _pumpEditor(tester, size: const Size(412, 915), isMobile: true);
      final surface = find.descendant(
        of: find.byType(InspectorSheet),
        matching: find.byType(ClipRRect),
      );
      expect(tester.getSize(surface).height, 0);
      _session.state.select(EditorSelection.only(idAt(_session.state, 0)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.getSize(surface).height,
        closeTo(915 * InspectorSheet.peekFraction, 1),
      );
      // The add button makes way for it
      expect(find.byKey(const ValueKey("add-event-button")), findsNothing);
      _session.state.clearSelection();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getSize(surface).height, 0);
    });

    testWidgets("dragging the grip expands the sheet", (tester) async {
      await _pumpEditor(tester, size: const Size(412, 915), isMobile: true);
      _session.state.select(EditorSelection.only(idAt(_session.state, 0)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.fling(
        find.byKey(const ValueKey("inspector-grip")),
        const Offset(0, -300),
        1500,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final surface = find.descendant(
        of: find.byType(InspectorSheet),
        matching: find.byType(ClipRRect),
      );
      expect(
        tester.getSize(surface).height,
        closeTo(915 * InspectorSheet.expandedFraction, 1),
      );
    });

    testWidgets("the dock's handle resizes it", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      final before = tester.getSize(find.byKey(_timelineKey)).height;
      await tester.drag(
        find.byKey(const ValueKey("dock-handle")),
        const Offset(0, -60),
      );
      await tester.pump();
      expect(
        tester.getSize(find.byKey(_timelineKey)).height,
        greaterThan(before + 30),
      );
      // It can't shrink below the minimum
      await tester.drag(
        find.byKey(const ValueKey("dock-handle")),
        const Offset(0, 900),
      );
      await tester.pump();
      expect(
        tester.getSize(find.byKey(_timelineKey)).height,
        lessThan(TimelineDock.minHeight),
      );
    });
  });

  group("transport", () {
    testWidgets("the play button toggles playback", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await tester.tap(find.byTooltip("Play (Space)"));
      await tester.pump();
      expect(_host.plays, 1);
      expect(find.byTooltip("Pause (Space)"), findsOneWidget);
    });

    testWidgets("the speed menu sets the playback rate", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await tester.tap(find.text("1x"));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text("1.5x"));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_host.playbackRate, 1.5);
    });

    testWidgets("next and previous jump between event starts", (tester) async {
      await _pumpEditor(tester, size: const Size(1280, 800));
      await tester.tap(find.byTooltip("Next event"));
      await tester.pump();
      expect(_host.seeks.last, ms(1000));
      await tester.tap(find.byTooltip("Next event"));
      await tester.pump();
      expect(_host.seeks.last, ms(3000));
      await tester.tap(find.byTooltip("Previous event (Home: start)"));
      await tester.pump();
      expect(_host.seeks.last, ms(1000));
    });
  });

  group("dialogs", () {
    testWidgets("the touch sheet lists the gestures", (tester) async {
      await _pumpEditor(tester, size: const Size(412, 915), isMobile: true);
      unawaitedShow(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text("Gestures"), findsOneWidget);
      expect(find.text("Pinch"), findsOneWidget);
    });
  });
}

void unawaitedShow(WidgetTester tester) {
  showShortcutSheet(
    tester.element(find.byType(StoryboardEditorScreen)),
    isTouch: true,
  );
}
