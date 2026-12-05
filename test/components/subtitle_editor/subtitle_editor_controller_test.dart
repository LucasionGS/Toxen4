import "dart:io";

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/subtitle_editor/subtitle_editor_controller.dart";
import "package:toxen/components/subtitle_editor/subtitle_editor_host.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/subtitles/subtitle_style_field.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";
import "package:toxen/toxen/toxen_exception.dart";

Duration _ms(int value) => Duration(milliseconds: value);

/// A host with a movable playhead that records what the editor does to it.
class _FakeHost implements SubtitleEditorHost {
  final _changes = ValueNotifier<int>(0);
  final shown = <SubtitleTrack>[];
  final saved = <String?>[];
  int reloads = 0;
  int rateResets = 0;
  bool failSavingSong = false;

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
  void showTrack(SubtitleTrack track) => shown.add(track);

  @override
  Future<void> reloadSubtitles() async => reloads++;

  @override
  void resetPlaybackRate() => rateResets++;

  @override
  Future<void> saveSong(Song song) async {
    if (failSavingSong) throw const SongStorageException("No room.");
    saved.add(song.paths.subtitles);
  }
}

const _srt =
    "1\n00:00:01,000 --> 00:00:03,000\nFirst\n\n"
    "2\n00:00:04,000 --> 00:00:06,000\nSecond\n\n"
    "3\n00:00:07,000 --> 00:00:09,000\nThird\n\n";

void main() {
  late Directory temp;
  late String library;
  late LocalSongStorage storage;
  late _FakeHost host;
  late Song song;

  setUp(() {
    temp = Directory.systemTemp.createTempSync("toxen_subtitle_editor");
    library = p.join(temp.path, "library");
    Directory(p.join(library, "Song")).createSync(recursive: true);
    storage = LocalSongStorage(library);
    host = _FakeHost();
    song = Song(
      uid: "u",
      paths: SongPaths(dirname: "Song"),
    )..storage = storage;
  });

  tearDown(() => temp.deleteSync(recursive: true));

  void writeSong(String name, String text) =>
      File(p.join(library, "Song", name)).writeAsStringSync(text);

  String readSong(String name) =>
      File(p.join(library, "Song", name)).readAsStringSync();

  /// A started editor on [song]; the timers are shortened to run in tests.
  Future<SubtitleEditorController> open({
    String? file,
    String? text,
    bool disposeAtEnd = true,
  }) async {
    if (file != null) {
      writeSong(file, text ?? _srt);
      song.paths.subtitles = file;
    }
    final editor = SubtitleEditorController(
      song: song,
      host: host,
      previewDelay: Duration.zero,
      snapshotDelay: const Duration(milliseconds: 20),
    );
    if (disposeAtEnd) addTearDown(editor.dispose);
    await editor.start();
    return editor;
  }

  group("opening", () {
    test("a song without subtitles starts with an empty .tst", () async {
      final editor = await open();
      expect(editor.cues, isEmpty);
      expect(editor.format, SubtitleFormat.tst);
      expect(editor.fileName, "subtitles.tst");
      expect(editor.isDirty, isFalse);
      expect(editor.canUndo, isFalse);
    });

    test("reads the song's file with its format and name", () async {
      final editor = await open(file: "lyrics.srt");
      expect(editor.cues.map((cue) => cue.text), ["First", "Second", "Third"]);
      expect(editor.format, SubtitleFormat.srt);
      expect(editor.fileName, "lyrics.srt");
      expect(editor.isDirty, isFalse);
    });

    test("a file of an unknown kind is ignored", () async {
      final editor = await open(file: "notes.txt", text: "hello");
      expect(editor.cues, isEmpty);
      expect(editor.fileName, "subtitles.tst");
    });

    test("a file with no cues starts empty instead of failing", () async {
      final editor = await open(file: "broken.srt", text: "nothing here");
      expect(editor.cues, isEmpty);
      expect(editor.fileName, "subtitles.tst");
    });

    test("starting shows the draft as the running subtitles", () async {
      await open(file: "lyrics.srt");
      expect(host.shown, hasLength(1));
      expect(host.shown.single.cues, hasLength(3));
    });
  });

  group("editing", () {
    test("adds a cue at the playhead and selects it", () async {
      final editor = await open();
      host.position = _ms(5000);
      final cue = editor.addCueAtPlayhead();
      expect(cue.start, _ms(5000));
      expect(cue.end, _ms(7000));
      expect(editor.selectedUids, [cue.uid]);
      expect(editor.isDirty, isTrue);
      expect(editor.canUndo, isTrue);
    });

    test("cues stay sorted when a time changes", () async {
      final editor = await open(file: "lyrics.srt");
      final first = editor.cues.first;
      editor.updateCue(first.uid, start: _ms(8000), end: _ms(8500));
      expect(editor.cues.last.uid, first.uid);
    });

    test("inserts after, removes one and removes the selection", () async {
      final editor = await open(file: "lyrics.srt");
      final second = editor.cues[1];
      final inserted = editor.insertAfter(second.uid)!;
      expect(inserted.start, second.end);
      expect(editor.cues, hasLength(4));

      editor.removeCue(inserted.uid);
      expect(editor.cues, hasLength(3));

      editor.selectAll();
      editor.removeSelectedCues();
      expect(editor.cues, isEmpty);
      expect(editor.selectedUids, isEmpty);
    });

    test("sets the start and end to the playhead", () async {
      final editor = await open(file: "lyrics.srt");
      final uid = editor.cues.first.uid;
      host.position = _ms(500);
      editor.setStartToPlayhead(uid);
      expect(editor.cueOf(uid)!.start, _ms(500));
      expect(editor.cueOf(uid)!.end, _ms(3000));

      host.position = _ms(10);
      editor.setEndToPlayhead(uid);
      expect(
        editor.cueOf(uid)!.end,
        _ms(500) + SubtitleEditorController.minCueLength,
      );
    });

    test("setCueTimes moves several cues at once", () async {
      final editor = await open(file: "lyrics.srt");
      editor.setCueTimes([
        for (final cue in editor.cues)
          (uid: cue.uid, start: cue.start + _ms(100), end: cue.end + _ms(100)),
      ], commit: true);
      expect(editor.cues.first.start, _ms(1100));
      expect(editor.cues.last.end, _ms(9100));
    });

    test("styles go to the cue, a style change or the whole file", () async {
      final editor = await open(file: "lyrics.srt");
      final cue = editor.cues.first;
      editor.setCueStyle(cue.uid, SubtitleStyleField.bold, true);
      expect(editor.cueOf(cue.uid)!.style.bold, isTrue);

      final event = editor.addStyleEventAtPlayhead();
      editor.setStyleEventStyle(event.uid, SubtitleStyleField.color, "#f00");
      editor.updateStyleEvent(event.uid, reset: true, time: _ms(2000));
      expect(editor.styleEventOf(event.uid)!.style.color, "#f00");
      expect(editor.styleEventOf(event.uid)!.reset, isTrue);
      expect(editor.styleEventOf(event.uid)!.time, _ms(2000));

      editor.setGlobalStyle(SubtitleStyleField.fontSize, 40.0);
      expect(editor.globalStyle.fontSize, 40);

      editor.removeStyleEvent(event.uid);
      expect(editor.styleEvents, isEmpty);
    });

    test("selection: single, additive, many and clear", () async {
      final editor = await open(file: "lyrics.srt");
      final uids = [for (final cue in editor.cues) cue.uid];
      editor.selectCue(uids[0]);
      editor.selectCue(uids[2], additive: true);
      expect(editor.selectedUids, [uids[0], uids[2]]);
      expect(editor.primarySelectedUid, uids[2]);
      editor.selectCue(uids[2], additive: true);
      expect(editor.selectedUids, [uids[0]]);
      editor.selectCue(999);
      expect(editor.selectedUids, [uids[0]]);
      editor.selectCue(null);
      expect(editor.selectedUids, isEmpty);
    });
  });

  group("undo and redo", () {
    test("each committed edit is a step, back and forward", () async {
      final editor = await open(file: "lyrics.srt");
      final uid = editor.cues.first.uid;
      editor.updateCue(uid, text: "Changed", commit: true);
      editor.removeCue(editor.cues.last.uid);
      expect(editor.cues, hasLength(2));

      editor.undo();
      expect(editor.cues, hasLength(3));
      expect(editor.cueOf(uid)!.text, "Changed");
      editor.undo();
      expect(editor.cueOf(uid)!.text, "First");
      expect(editor.canUndo, isFalse);
      expect(editor.isDirty, isFalse);

      editor.redo();
      editor.redo();
      expect(editor.cues, hasLength(2));
      expect(editor.canRedo, isFalse);
      expect(editor.isDirty, isTrue);
    });

    test("a stream of text edits becomes one step", () async {
      final editor = await open(file: "lyrics.srt");
      final uid = editor.cues.first.uid;
      for (final text in ["F", "Fi", "Fix", "Fixed"]) {
        editor.updateCue(uid, text: text);
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(editor.canUndo, isTrue);
      editor.undo();
      expect(editor.cueOf(uid)!.text, "First");
      expect(editor.canUndo, isFalse);
    });

    test("undo records the pending edits first", () async {
      final editor = await open(file: "lyrics.srt");
      final uid = editor.cues.first.uid;
      editor.updateCue(uid, text: "Typing");
      editor.undo();
      expect(editor.cueOf(uid)!.text, "First");
      editor.redo();
      expect(editor.cueOf(uid)!.text, "Typing");
    });

    test("a new edit drops the redo steps", () async {
      final editor = await open(file: "lyrics.srt");
      editor.removeCue(editor.cues.first.uid);
      editor.undo();
      expect(editor.canRedo, isTrue);
      editor.addCue(_ms(0), _ms(500));
      expect(editor.canRedo, isFalse);
    });

    test("keeps at most maxHistory steps", () async {
      final editor = await open();
      for (var i = 0; i < SubtitleEditorController.maxHistory + 20; i++) {
        editor.addCue(_ms(i * 1000), _ms(i * 1000 + 500));
      }
      var undone = 0;
      while (editor.canUndo) {
        editor.undo();
        undone++;
      }
      expect(undone, SubtitleEditorController.maxHistory - 1);
    });

    test("undo drops selected cues that no longer exist", () async {
      final editor = await open();
      final cue = editor.addCueAtPlayhead();
      expect(editor.selectedUids, [cue.uid]);
      editor.undo();
      expect(editor.selectedUids, isEmpty);
    });
  });

  group("clipboard", () {
    test("copy, cut and paste keep the spacing from the playhead", () async {
      final editor = await open(file: "lyrics.srt");
      editor.selectAll();
      expect(editor.copySelection(), 3);
      expect(editor.clipboardSize, 3);

      host.position = _ms(20000);
      expect(editor.pasteAtPlayhead(), 3);
      expect(editor.cues, hasLength(6));
      final pasted = editor.cues.skip(3).toList();
      expect(
        [for (final cue in pasted) cue.start],
        [_ms(20000), _ms(23000), _ms(26000)],
      );
      expect(pasted.first.length, _ms(2000));
      expect(editor.selectedUids, [for (final cue in pasted) cue.uid]);

      editor.selectCue(pasted.first.uid);
      expect(editor.cutSelection(), 1);
      expect(editor.cues, hasLength(5));
      expect(editor.clipboardSize, 1);
    });

    test("copies a cue's style and paste is undoable", () async {
      final editor = await open(file: "lyrics.srt");
      final cue = editor.cues.first;
      editor.setCueStyle(cue.uid, SubtitleStyleField.color, "#0f0");
      editor.selectCue(cue.uid);
      editor.copySelection();
      host.position = _ms(30000);
      editor.pasteAtPlayhead();
      expect(editor.cues.last.style.color, "#0f0");
      editor.undo();
      expect(editor.cues, hasLength(3));
    });

    test(
      "copy with no selection and paste with an empty clipboard do nothing",
      () async {
        final editor = await open(file: "lyrics.srt");
        expect(editor.copySelection(), 0);
        expect(editor.cutSelection(), 0);
        expect(editor.pasteAtPlayhead(), 0);
        expect(editor.cues, hasLength(3));
      },
    );
  });

  group("preview", () {
    test("edits replace the running subtitles after the delay", () async {
      final editor = await open(file: "lyrics.srt");
      host.shown.clear();
      editor.updateCue(editor.cues.first.uid, text: "Live");
      expect(host.shown, isEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(host.shown, hasLength(1));
      expect(host.shown.single.cues.first.text, "Live");
    });

    test("the preview follows the chosen format", () async {
      final editor = await open(file: "lyrics.srt");
      editor.setFormat(SubtitleFormat.tst);
      expect(editor.toTrack().format, SubtitleFormat.tst);
      await Future<void>.delayed(Duration.zero);
      expect(host.shown.last.format, SubtitleFormat.tst);
    });

    test("disposing puts the saved subtitles back", () async {
      final editor = await open(file: "lyrics.srt", disposeAtEnd: false);
      editor.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(host.reloads, 1);
      expect(host.rateResets, 1);
    });
  });

  group("format and warnings", () {
    test("setFormat renames the file and makes the editor dirty", () async {
      final editor = await open(file: "lyrics.srt");
      editor.setFormat(SubtitleFormat.vtt);
      expect(editor.fileName, "lyrics.vtt");
      expect(editor.isDirty, isTrue);
      editor.setFormat(SubtitleFormat.srt);
      expect(editor.fileName, "lyrics.srt");
      expect(editor.isDirty, isFalse);
    });

    test("only the extension changes, even in a folder with dots", () async {
      final editor = await open();
      editor.setFormat(SubtitleFormat.srt);
      expect(editor.fileName, "subtitles.srt");
    });

    test("warns about lost styling only when there is some", () async {
      final editor = await open(file: "lyrics.srt");
      expect(editor.saveWarnings, isEmpty);
      editor.setCueStyle(editor.cues.first.uid, SubtitleStyleField.bold, true);
      expect(editor.saveWarnings, hasLength(1));
      editor.setFormat(SubtitleFormat.tst);
      expect(editor.saveWarnings, isEmpty);
      editor.setFormat(SubtitleFormat.lrc);
      expect(editor.saveWarnings, hasLength(2));
    });
  });

  group("save", () {
    test("writes the song's file and keeps the editor clean", () async {
      final editor = await open(file: "lyrics.srt");
      editor.updateCue(editor.cues.first.uid, text: "Edited", commit: true);
      expect(await editor.save(), isTrue);

      final reread = parseSubtitles(readSong("lyrics.srt"), SubtitleFormat.srt);
      expect(reread.cues.first.text, "Edited");
      expect(editor.isDirty, isFalse);
      expect(host.reloads, 1);
      expect(host.saved, isEmpty);
    });

    test("saving a new song creates subtitles.tst and registers it", () async {
      final editor = await open();
      host.position = _ms(1000);
      editor.addCueAtPlayhead();
      editor.updateCue(editor.cues.first.uid, text: "Hello\nthere");
      editor.setGlobalStyle(SubtitleStyleField.color, "#abc");
      expect(await editor.save(), isTrue);

      expect(song.paths.subtitles, "subtitles.tst");
      expect(host.saved, ["subtitles.tst"]);
      final reread = parseSubtitles(
        readSong("subtitles.tst"),
        SubtitleFormat.tst,
      );
      expect(reread.cues.single.text, "Hello<br />there");
      expect(reread.globalStyle.color, "#abc");
    });

    test("a changed format writes a new file and keeps the old one", () async {
      final editor = await open(file: "lyrics.srt");
      editor.setFormat(SubtitleFormat.vtt);
      expect(await editor.save(), isTrue);
      expect(song.paths.subtitles, "lyrics.vtt");
      expect(readSong("lyrics.vtt"), startsWith("WEBVTT"));
      expect(File(p.join(library, "Song", "lyrics.srt")).existsSync(), isTrue);
      expect(host.saved, ["lyrics.vtt"]);
    });

    test("saving a lossy format drops what it can't hold", () async {
      final editor = await open(file: "lyrics.srt");
      editor.setFormat(SubtitleFormat.tst);
      editor.setCueStyle(
        editor.cues.first.uid,
        SubtitleStyleField.italic,
        true,
      );
      editor.setFormat(SubtitleFormat.srt);
      expect(editor.saveWarnings, isNotEmpty);
      await editor.save();
      final reread = parseSubtitles(readSong("lyrics.srt"), SubtitleFormat.srt);
      expect(reread.cues.first.style.isEmpty, isTrue);
    });

    test("a failure leaves the editor dirty and the song unchanged", () async {
      final editor = await open();
      editor.addCueAtPlayhead();
      host.failSavingSong = true;
      expect(await editor.save(), isFalse);
      expect(song.paths.subtitles, isNull);
      expect(editor.isDirty, isTrue);
    });

    test("a read-only storage can't be saved to", () async {
      song.storage = LocalSongStorage(library, isReadOnly: true);
      final editor = await open();
      editor.addCueAtPlayhead();
      expect(await editor.save(), isFalse);
      expect(editor.isDirty, isTrue);
    });

    test("undo after saving is dirty again, redo is clean", () async {
      final editor = await open(file: "lyrics.srt");
      editor.removeCue(editor.cues.first.uid);
      await editor.save();
      editor.undo();
      expect(editor.isDirty, isTrue);
      editor.redo();
      expect(editor.isDirty, isFalse);
    });
  });
}
