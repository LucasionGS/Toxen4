import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/edit_song/background_file_source.dart";
import "package:toxen/components/storyboard_editor/model/editor_actions.dart";
import "package:toxen/components/storyboard_editor/model/editor_clipboard.dart";
import "package:toxen/components/storyboard_editor/model/editor_commands.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/model/editor_state.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_host.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_session.dart";
import "package:toxen/components/storyboard_editor/waveform/waveform_source.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "model/model_fixtures.dart";

class _FakeHost implements StoryboardEditorHost {
  final _changes = ValueNotifier<int>(0);

  /// What `loadStoryboard` gives.
  Storyboard? loaded;

  /// When set, `loadStoryboard` throws it, as for a broken file.
  ToxenException? loadError;

  /// The storyboards `showStoryboard` was given.
  final shown = <Storyboard>[];

  /// The storyboards `saveStoryboard` was given.
  final saved = <Storyboard>[];

  /// Whether the next saves work.
  bool saveWorks = true;

  /// When set, a save waits for it.
  Completer<void>? saveGate;

  final seeks = <Duration>[];
  int plays = 0;
  int pauses = 0;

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
  }

  @override
  Future<void> play() async {
    plays++;
    isPlaying = true;
  }

  @override
  Future<void> pause() async {
    pauses++;
    isPlaying = false;
  }

  @override
  void showStoryboard(Storyboard storyboard) => shown.add(storyboard);

  @override
  Future<Storyboard?> loadStoryboard() async {
    final error = loadError;
    if (error != null) throw error;
    return loaded;
  }

  @override
  Future<bool> saveStoryboard(Storyboard storyboard) async {
    saved.add(storyboard);
    await saveGate?.future;
    return saveWorks;
  }

  @override
  bool get needsOggWarning => false;

  @override
  bool get canConvertToOgg => false;

  @override
  Future<bool> convertToOgg() async => false;

  @override
  BackgroundFileSource get imageSource => SongImageSource(song);
}

class _FakeWaveform implements WaveformSource {
  _FakeWaveform(this.peaks);

  final WaveformPeaks? peaks;

  @override
  Future<WaveformPeaks?> peaksFor(Song song) async => peaks;
}

StoryboardEditorSession _session(_FakeHost host, {WaveformSource? waveform}) {
  return StoryboardEditorSession(
    host: host,
    state: EditorState(clipboard: EditorClipboard()),
    waveform: waveform ?? const NoWaveformSource(),
  );
}

void main() {
  late _FakeHost host;
  late StoryboardEditorSession session;

  setUp(() {
    host = _FakeHost()
      ..loaded = Storyboard(
        bpm: 100,
        events: [
          ev(1000, 2000),
          ev(3000, 4000, component: "pulse"),
        ],
      );
    session = _session(host);
  });

  tearDown(() => session.dispose());

  group("load", () {
    test("reads the storyboard into the state and shows it", () async {
      expect(session.isLoaded, isFalse);
      var notified = 0;
      session.addListener(() => notified++);
      await session.load();
      expect(session.isLoaded, isTrue);
      expect(notified, greaterThan(0));
      expect(session.state.document.events, hasLength(2));
      expect(session.state.document.bpm, 100);
      expect(session.state.isDirty, isFalse);
      expect(host.shown, hasLength(1));
      expect(host.shown.single.events, hasLength(2));
    });

    test("tells the viewport how long the song is", () async {
      session.state.viewport.setExtent(
        width: 1000,
        height: 100,
        contentHeight: 100,
      );
      host.duration = const Duration(seconds: 30);
      await session.load();
      session.state.viewport.scrollTo(1e9);
      // 30 s, with the end at 90 % of the 10 s wide view
      expect(session.state.viewport.scrollMs, 21000);
    });

    test("a song without a storyboard opens empty", () async {
      host.loaded = null;
      await session.load();
      expect(session.isLoaded, isTrue);
      expect(session.state.document.events, isEmpty);
      expect(session.state.isDirty, isFalse);
    });

    test("a file that can't be read opens empty with the error", () async {
      host.loadError = const StoryboardParseException("Line 3 is broken.");
      await session.load();
      expect(session.isLoaded, isTrue);
      expect(session.loadError, "Line 3 is broken.");
      expect(session.state.document.events, isEmpty);
      host.loadError = null;
      await session.load();
      expect(session.loadError, isNull);
    });

    test("loads the waveform peaks", () async {
      final peaks = WaveformPeaks(msPerPeak: 10, peaks: Float32List(4));
      final withPeaks = _session(host, waveform: _FakeWaveform(peaks));
      addTearDown(withPeaks.dispose);
      expect(withPeaks.peaks, isNull);
      await withPeaks.load();
      await pumpEventQueue();
      expect(withPeaks.peaks, same(peaks));
      await session.load();
      await pumpEventQueue();
      expect(session.peaks, isNull);
    });

    test("a session disposed while loading is left alone", () async {
      final other = _session(host);
      final loading = other.load();
      other.dispose();
      await loading;
      expect(host.shown, isEmpty);
    });
  });

  group("save", () {
    setUp(() async {
      await session.load();
      host.shown.clear();
    });

    test("saves the document and marks it clean", () async {
      session.state.execute(MoveEvents({idAt(session.state, 0)}, ms(500)));
      expect(session.state.isDirty, isTrue);
      expect(await session.save(), isTrue);
      expect(host.saved, hasLength(1));
      expect(host.saved.single.events.first.start, ms(1500));
      expect(session.state.isDirty, isFalse);
      expect(session.isSaving, isFalse);
    });

    test("an untouched document keeps each event's source", () async {
      final parsed = parseStoryboard(
        "bpm: 90\nstoryboard:\n  - start: 0:01\n    end: 0:02\n"
        "    component: text\n    data:\n      text: Hi\n",
        validateFields: false,
      );
      host.loaded = parsed;
      await session.load();
      await session.save();
      expect(host.saved.single.source, same(parsed.source));
      expect(host.saved.single.events.single, same(parsed.events.single));
    });

    test("a failed save stays dirty", () async {
      host.saveWorks = false;
      session.state.execute(MoveEvents({idAt(session.state, 0)}, ms(500)));
      expect(await session.save(), isFalse);
      expect(session.state.isDirty, isTrue);
      expect(session.isSaving, isFalse);
    });

    test("isSaving is true while saving, and a second save waits for "
        "it", () async {
      host.saveGate = Completer<void>();
      final first = session.save();
      expect(session.isSaving, isTrue);
      final second = session.save();
      host.saveGate!.complete();
      expect(await first, isTrue);
      expect(await second, isTrue, reason: "the running save's outcome");
      expect(session.isSaving, isFalse);
      expect(host.saved, hasLength(1));
      // The next save is a new one
      host.saveGate = null;
      expect(await session.save(), isTrue);
      expect(host.saved, hasLength(2));
    });

    test("a second save shares a failure too", () async {
      host.saveGate = Completer<void>();
      host.saveWorks = false;
      final first = session.save();
      final second = session.save();
      host.saveGate!.complete();
      expect(await first, isFalse);
      expect(await second, isFalse);
    });

    test("edits made while saving stay unsaved", () async {
      host.saveGate = Completer<void>();
      session.state.execute(MoveEvents({idAt(session.state, 0)}, ms(500)));
      final saving = session.save();
      session.state.execute(MoveEvents({idAt(session.state, 0)}, ms(500)));
      host.saveGate!.complete();
      await saving;
      expect(session.state.isDirty, isTrue);
      session.state.undo();
      expect(session.state.isDirty, isFalse);
    });

    group("after a failed load", () {
      setUp(() async {
        host.loadError = const ToxenException("Not a storyboard.");
        await session.load();
        session.state.addEventAt("text", const Duration(seconds: 1));
      });

      test("saving without anyone to ask is refused", () async {
        expect(await session.save(), isFalse);
        expect(host.saved, isEmpty);
        expect(session.state.isDirty, isTrue);
      });

      test("saving asks first, and a no keeps the file", () async {
        var asked = 0;
        session.confirmOverwrite = () async {
          asked++;
          return false;
        };
        expect(await session.save(), isFalse);
        expect(asked, 1);
        expect(host.saved, isEmpty);
        expect(session.loadError, isNotNull);
      });

      test("a yes saves, and later saves don't ask again", () async {
        var asked = 0;
        session.confirmOverwrite = () async {
          asked++;
          return true;
        };
        expect(await session.save(), isTrue);
        expect(host.saved, hasLength(1));
        expect(session.loadError, isNull);
        session.state.addEventAt("text", const Duration(seconds: 9));
        expect(await session.save(), isTrue);
        expect(asked, 1);
        expect(host.saved, hasLength(2));
      });
    });

    test("can't save before the file was read", () async {
      final fresh = _session(host);
      addTearDown(fresh.dispose);
      expect(await fresh.save(), isFalse);
      expect(host.saved, isEmpty);
    });
  });

  group("onFrame", () {
    setUp(() async {
      await session.load();
      host.shown.clear();
      session.state.viewport.setExtent(
        width: 1000,
        height: 100,
        contentHeight: 100,
      );
    });

    test("publishes nothing while the document is unchanged", () {
      session.onFrame();
      session.onFrame();
      expect(host.shown, isEmpty);
    });

    test("publishes once per frame however many edits came", () {
      final id = idAt(session.state, 0);
      session.state.execute(MoveEvents({id}, ms(10)));
      session.state.execute(MoveEvents({id}, ms(10)));
      session.state.execute(SetArgument({id}, "x", 1));
      expect(host.shown, isEmpty);
      session.onFrame();
      expect(host.shown, hasLength(1));
      expect(host.shown.single.events.first.data["x"], 1);
      session.onFrame();
      expect(host.shown, hasLength(1));
    });

    test("shows a drag as it goes, once per frame", () {
      final id = idAt(session.state, 0);
      session.state.beginGesture();
      session.state.updateGesture(MoveEvents({id}, ms(100)));
      session.state.updateGesture(MoveEvents({id}, ms(200)));
      session.onFrame();
      expect(host.shown.single.events.first.start, ms(1200));
      session.state.updateGesture(MoveEvents({id}, ms(300)));
      session.onFrame();
      expect(host.shown, hasLength(2));
      session.state.cancelGesture();
      session.onFrame();
      expect(host.shown.last.events.first.start, ms(1000));
    });

    test("undo is published too", () {
      session.state.execute(MoveEvents({idAt(session.state, 0)}, ms(10)));
      session.onFrame();
      session.state.undo();
      session.onFrame();
      expect(host.shown, hasLength(2));
      expect(host.shown.last.events.first.start, ms(1000));
    });

    test("every frame bumps the frame counter while playing", () {
      host.isPlaying = true;
      final start = session.frame.value;
      session.onFrame();
      session.onFrame();
      expect(session.frame.value, start + 2);
    });

    test("paused, idle frames leave the frame counter alone", () {
      session.onFrame();
      final start = session.frame.value;
      for (var i = 0; i < 5; i++) {
        session.onFrame();
      }
      expect(session.frame.value, start);
      // A seek moves the playhead
      host.position = const Duration(seconds: 7);
      session.onFrame();
      expect(session.frame.value, start + 1);
      session.onFrame();
      expect(session.frame.value, start + 1);
      // So does an edit
      session.state.execute(MoveEvents({idAt(session.state, 0)}, ms(10)));
      session.onFrame();
      expect(session.frame.value, start + 2);
      session.onFrame();
      expect(session.frame.value, start + 2);
    });

    test("follows the playhead only while playing", () {
      host.position = const Duration(seconds: 20);
      session.onFrame();
      expect(session.state.viewport.scrollMs, 0);
      host.isPlaying = true;
      session.onFrame();
      // 30 % of the 10 s view is before the playhead
      expect(session.state.viewport.scrollMs, 17000);
    });

    test("stops following once the user scrolls", () {
      host.isPlaying = true;
      host.position = const Duration(seconds: 20);
      session.state.viewport.scrollByPx(5);
      session.onFrame();
      expect(session.state.viewport.scrollMs, 50);
    });
  });

  group("numpad", () {
    setUp(() async {
      await session.load();
    });

    test("the first press adds a corner pulse at the playhead", () {
      host.position = const Duration(seconds: 5);
      session.state.select(EditorSelection.only(idAt(session.state, 0)));
      session.numpadDown(7);
      final events = session.state.document.events;
      expect(events, hasLength(3));
      final pulse = events.firstWhere(
        (e) => e.component == "cornerPulseSingle",
      );
      expect(pulse.event.start, const Duration(seconds: 5));
      expect(pulse.event.data["pos_topLeft"], isTrue);
      // The selection stays
      expect(session.state.selection.ids, {events.first.id});
      expect(session.state.history.undoLabel, "Corner pulse");
    });

    test("repeats and the release move its end to the playhead", () {
      host.position = const Duration(seconds: 5);
      session.numpadDown(7);
      host.position = const Duration(milliseconds: 5400);
      session.numpadDown(7);
      host.position = const Duration(milliseconds: 5800);
      session.numpadDown(7);
      var pulse = session.state.document.events.firstWhere(
        (e) => e.component == "cornerPulseSingle",
      );
      expect(pulse.event.end, ms(5800));
      host.position = const Duration(seconds: 6);
      session.numpadUp(7);
      pulse = session.state.document.byId(pulse.id)!;
      expect(pulse.event.end, const Duration(seconds: 6));
      expect(session.state.document.events, hasLength(3));
    });

    test("a press, its repeats and the release are one undo step", () {
      host.position = const Duration(seconds: 5);
      session.numpadDown(7);
      for (var i = 1; i <= 5; i++) {
        host.position = Duration(milliseconds: 5000 + i * 100);
        session.numpadDown(7);
      }
      host.position = const Duration(seconds: 6);
      session.numpadUp(7);
      expect(session.state.history.undoLabel, "Corner pulse");
      session.state.undo();
      expect(session.state.document.events, hasLength(2));
      expect(session.state.history.canUndo, isFalse);
      session.state.redo();
      final pulse = session.state.document.events.firstWhere(
        (e) => e.component == "cornerPulseSingle",
      );
      expect(pulse.event.end, const Duration(seconds: 6));
    });

    test("a tap without repeats is one undo step", () {
      host.position = const Duration(seconds: 5);
      session.numpadDown(7);
      host.position = const Duration(milliseconds: 5200);
      session.numpadUp(7);
      session.state.undo();
      expect(session.state.document.events, hasLength(2));
      expect(session.state.history.canUndo, isFalse);
    });

    test("digits held together are one undo step, the next hold another", () {
      host.position = const Duration(seconds: 5);
      session.numpadDown(7);
      session.numpadDown(9);
      session.numpadDown(7);
      session.numpadDown(9);
      session.numpadUp(7);
      session.numpadUp(9);
      host.position = const Duration(seconds: 8);
      session.numpadDown(1);
      session.numpadUp(1);
      expect(session.state.document.events, hasLength(5));
      session.state.undo();
      expect(session.state.document.events, hasLength(4));
      session.state.undo();
      expect(session.state.document.events, hasLength(2));
    });

    test("a second press after the release adds another pulse", () {
      host.position = const Duration(seconds: 5);
      session.numpadDown(7);
      session.numpadUp(7);
      host.position = const Duration(seconds: 8);
      session.numpadDown(7);
      expect(
        session.state.document.events.where(
          (e) => e.component == "cornerPulseSingle",
        ),
        hasLength(2),
      );
    });

    test("several digits can be held at once", () {
      host.position = const Duration(seconds: 5);
      session.numpadDown(7);
      host.position = const Duration(milliseconds: 5100);
      session.numpadDown(9);
      host.position = const Duration(milliseconds: 5500);
      session.numpadUp(7);
      host.position = const Duration(milliseconds: 5900);
      session.numpadUp(9);
      final pulses = session.state.document.events
          .where((e) => e.component == "cornerPulseSingle")
          .toList();
      expect(pulses, hasLength(2));
      final byCorner = {
        for (final p in pulses)
          if (p.event.data.containsKey("pos_topLeft"))
            "left": p
          else
            "right": p,
      };
      expect(byCorner["left"]!.event.end, ms(5500));
      expect(byCorner["right"]!.event.start, ms(5100));
      expect(byCorner["right"]!.event.end, ms(5900));
    });

    test(
      "a release without a press and a key that isn't a digit do nothing",
      () {
        session.numpadUp(3);
        session.numpadDown(0);
        expect(session.state.document.events, hasLength(2));
        expect(session.state.history.canUndo, isFalse);
      },
    );

    test("a pulse that was undone is left alone by its repeats", () {
      host.position = const Duration(seconds: 5);
      session.numpadDown(7);
      session.state.undo();
      host.position = const Duration(seconds: 6);
      session.numpadDown(7);
      session.numpadUp(7);
      expect(session.state.document.events, hasLength(2));
    });
  });

  group("transport", () {
    setUp(() async {
      await session.load();
      session.state.viewport.setExtent(
        width: 1000,
        height: 100,
        contentHeight: 100,
      );
    });

    test("seek moves the playhead and brings the time into view", () async {
      await session.seek(const Duration(seconds: 60));
      expect(host.seeks, [const Duration(seconds: 60)]);
      expect(session.state.viewport.xOf(60000), inInclusiveRange(0, 1000));
    });

    test("seek stays within the song", () async {
      await session.seek(const Duration(seconds: -4));
      await session.seek(const Duration(hours: 2));
      expect(host.seeks, [Duration.zero, const Duration(minutes: 3)]);
    });

    test("togglePlay plays, then pauses", () async {
      await session.togglePlay();
      expect(host.isPlaying, isTrue);
      await session.togglePlay();
      expect(host.isPlaying, isFalse);
      expect((host.plays, host.pauses), (1, 1));
    });
  });

  test("editing actions work through the session's state", () async {
    await session.load();
    session.state.selectAll();
    session.state.duplicateSelection();
    expect(session.state.document.events, hasLength(4));
    session.onFrame();
    expect(host.shown.last.events, hasLength(4));
  });
}
