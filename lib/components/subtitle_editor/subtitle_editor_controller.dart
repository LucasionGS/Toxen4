import "dart:async";

import "package:flutter/foundation.dart";

import "../../toxen/song.dart";
import "../../toxen/storage/song_storage.dart";
import "../../toxen/subtitles/subtitle_draft.dart";
import "../../toxen/subtitles/subtitle_style_field.dart";
import "../../toxen/subtitles/subtitle_track.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "subtitle_editor_host.dart";

/// The working copy of a song's subtitles in the fullscreen editor: cue and
/// style edits, selection, undo and redo, the cue clipboard, the live
/// preview and saving (Toxen3 `SubtitleEditorController.ts`; `SUB-10`-`SUB-16`).
///
/// The data is a [SubtitleDraft]; every edit swaps in a new one and the undo
/// history is a list of them. Edits that come in a stream (typing, dragging)
/// pass `commit: false` and are recorded as one history step after
/// [snapshotDelay] without further edits, or when [snapshot] is called.
/// The preview replaces the running subtitles after [previewDelay].
///
/// Call [start] once; [dispose] puts the song's saved subtitles back.
class SubtitleEditorController extends ChangeNotifier {
  /// Creates a controller editing [song]'s subtitles. [timelineVisible] is
  /// the starting state of the timeline (hidden on phones).
  SubtitleEditorController({
    required this.song,
    required this.host,
    this.previewDelay = const Duration(milliseconds: 150),
    this.snapshotDelay = const Duration(milliseconds: 500),
    this.timelineVisible = true,
  });

  /// Length of a cue added at the playhead or after another cue.
  static const defaultCueLength = Duration(seconds: 2);

  /// The shortest a cue gets by dragging its edges or setting its end.
  static const minCueLength = Duration(milliseconds: 100);

  /// How many undo steps are kept.
  static const maxHistory = 50;

  /// Name of the file a song without subtitles gets.
  static const newFileName = "subtitles.tst";

  /// The song being edited.
  final Song song;

  /// The player and subtitles the editor works with.
  final SubtitleEditorHost host;

  /// How long after an edit the preview is replaced.
  final Duration previewDelay;

  /// How long without edits before a stream of edits becomes an undo step.
  final Duration snapshotDelay;

  /// Whether the timeline shows.
  bool timelineVisible;

  /// Whether the cue list scrolls along with playback.
  bool followPlayback = true;

  /// Why parts of the opened file are missing, one sentence each. Saving
  /// drops them.
  List<String> loadWarnings = const [];

  SubtitleDraft _draft = const SubtitleDraft();
  SubtitleDraft _saved = const SubtitleDraft();
  SubtitleFormat _format = SubtitleFormat.tst;
  String _fileName = newFileName;
  String _savedFileName = newFileName;
  bool _isDirty = false;
  bool _isStarted = false;
  bool _isDisposed = false;
  List<int> _selected = const [];
  List<_ClipboardCue> _clipboard = const [];
  final _undo = <SubtitleDraft>[];
  final _redo = <SubtitleDraft>[];
  Timer? _previewTimer;
  Timer? _snapshotTimer;

  //#region State

  /// Whether [start] has finished.
  bool get isStarted => _isStarted;

  /// The cues, sorted by start.
  List<DraftCue> get cues => _draft.cues;

  /// The TST style changes, sorted by time.
  List<DraftStyleEvent> get styleEvents => _draft.styleEvents;

  /// The file-wide style.
  SubtitleStyle get globalStyle => _draft.globalStyle;

  /// The format the file is saved in.
  SubtitleFormat get format => _format;

  /// The song-relative name of the file that [save] writes.
  String get fileName => _fileName;

  /// Whether there are changes that aren't saved.
  bool get isDirty => _isDirty;

  /// The selected cue uids, the most recently selected last.
  List<int> get selectedUids => _selected;

  /// The cue that edits like a single selection, or null.
  int? get primarySelectedUid => _selected.isEmpty ? null : _selected.last;

  /// How many cues the clipboard holds.
  int get clipboardSize => _clipboard.length;

  /// The playback position.
  Duration get playhead => host.position;

  /// The cue with [uid], or null.
  DraftCue? cueOf(int uid) => _draft.cueOf(uid);

  /// The style change with [uid], or null.
  DraftStyleEvent? styleEventOf(int uid) => _draft.styleEventOf(uid);

  /// The cue showing at [position], or null.
  DraftCue? cueAt(Duration position) => _draft.cueAt(position);

  /// The uids of cues that overlap another cue.
  Set<int> get overlappingUids => _draft.overlappingUids;

  /// Whether [uid] is selected.
  bool isSelected(int uid) => _selected.contains(uid);

  /// Whether [undo] does something.
  bool get canUndo => _undo.length > 1;

  /// Whether [redo] does something.
  bool get canRedo => _redo.isNotEmpty;

  /// What saving loses in the chosen [format], empty when nothing (`SUB-14`).
  List<String> get saveWarnings => _draft.warningsFor(_format);

  /// The draft as a track in the chosen [format].
  SubtitleTrack toTrack() => _draft.toTrack(_format);

  //#endregion

  //#region Opening

  /// Reads the song's subtitle file into the draft and starts the preview.
  ///
  /// A song without subtitles, or with a file of another kind, starts with
  /// an empty `.tst`. A file that can't be read or parsed is reported and
  /// the editor starts empty.
  Future<void> start() async {
    if (_isStarted) return;
    final path = song.paths.subtitles;
    final fileFormat = path == null ? null : SubtitleFormat.fromPath(path);
    if (path != null && fileFormat != null) {
      await _open(path, fileFormat);
    }
    if (_isDisposed) return;
    _saved = _draft;
    _savedFileName = _fileName;
    _undo
      ..clear()
      ..add(_draft);
    _redo.clear();
    _isStarted = true;
    applyPreview();
    notifyListeners();
  }

  Future<void> _open(String path, SubtitleFormat fileFormat) async {
    String? text;
    try {
      text = await song.storage?.readText(song, path);
    } on Object catch (error) {
      Notify.error("Failed to read the subtitles: $error");
      return;
    }
    if (text == null) return;
    try {
      final track = parseSubtitles(text, fileFormat);
      _draft = SubtitleDraft.fromTrack(track);
      _format = fileFormat;
      _fileName = path;
      loadWarnings = track.warnings;
    } on ToxenException catch (error) {
      Notify.error("Failed to parse subtitles: ${error.message}");
    }
  }

  //#endregion

  //#region Selection

  /// Selects [uid]. With [additive] it is added to or removed from the
  /// selection; `null` clears the selection.
  void selectCue(int? uid, {bool additive = false}) {
    if (uid == null) return clearSelection();
    if (cueOf(uid) == null) return;
    if (additive) {
      _selected = _selected.contains(uid)
          ? _selected.where((other) => other != uid).toList()
          : [..._selected, uid];
    } else {
      if (_selected.length == 1 && _selected.first == uid) return;
      _selected = [uid];
    }
    notifyListeners();
  }

  /// Makes [uids] the selection.
  void selectMany(List<int> uids) {
    if (listEquals(uids, _selected)) return;
    _selected = List.unmodifiable(uids);
    notifyListeners();
  }

  /// Selects every cue.
  void selectAll() => selectMany([for (final cue in cues) cue.uid]);

  /// Clears the selection.
  void clearSelection() {
    if (_selected.isEmpty) return;
    _selected = const [];
    notifyListeners();
  }

  /// Sets whether the cue list follows playback.
  void setFollowPlayback(bool value) {
    followPlayback = value;
    notifyListeners();
  }

  /// Shows or hides the timeline.
  void toggleTimeline() {
    timelineVisible = !timelineVisible;
    notifyListeners();
  }

  //#endregion

  //#region Cues

  /// Adds a cue starting at the playhead and selects it.
  DraftCue addCueAtPlayhead() {
    final start = playhead;
    return addCue(start, start + defaultCueLength);
  }

  /// Adds an empty cue from [start] to [end] and selects it.
  DraftCue addCue(Duration start, Duration end) {
    final cue = DraftCue(uid: _draft.nextUid, start: start, end: end, text: "");
    _selected = [cue.uid];
    _setDraft(_draft.copyWith(cues: [..._draft.cues, cue]), commit: true);
    return cue;
  }

  /// Adds a cue right after the cue [uid].
  DraftCue? insertAfter(int uid) {
    final cue = cueOf(uid);
    if (cue == null) return null;
    return addCue(cue.end, cue.end + defaultCueLength);
  }

  /// Deletes the cue [uid].
  void removeCue(int uid) {
    if (cueOf(uid) == null) return;
    _selected = _selected.where((other) => other != uid).toList();
    _setDraft(
      _draft.copyWith(
        cues: _draft.cues.where((cue) => cue.uid != uid).toList(),
      ),
      commit: true,
    );
  }

  /// Deletes the selected cues.
  void removeSelectedCues() {
    if (_selected.isEmpty) return;
    final selected = _selected.toSet();
    _selected = const [];
    _setDraft(
      _draft.copyWith(
        cues: _draft.cues.where((cue) => !selected.contains(cue.uid)).toList(),
      ),
      commit: true,
    );
  }

  /// Changes the times or the text of the cue [uid]. With [commit] the edit
  /// is an undo step at once; without, it joins the running stream of edits.
  void updateCue(
    int uid, {
    Duration? start,
    Duration? end,
    String? text,
    bool commit = false,
  }) {
    final cue = cueOf(uid);
    if (cue == null) return;
    final changed = cue.copyWith(start: start, end: end, text: text);
    if (changed == cue) return;
    _setDraft(_draft.copyWith(cues: _replaceCue(changed)), commit: commit);
  }

  /// Moves several cues at once, as a drag of the selection does. See
  /// [updateCue] for [commit].
  void setCueTimes(
    List<({int uid, Duration start, Duration end})> times, {
    bool commit = false,
  }) {
    final byUid = {for (final time in times) time.uid: time};
    var changed = false;
    final cues = <DraftCue>[];
    for (final cue in _draft.cues) {
      final time = byUid[cue.uid];
      if (time == null) {
        cues.add(cue);
        continue;
      }
      changed = changed || time.start != cue.start || time.end != cue.end;
      cues.add(cue.copyWith(start: time.start, end: time.end));
    }
    if (!changed) return;
    _setDraft(_draft.copyWith(cues: cues), commit: commit);
  }

  /// Sets or clears one option of the cue [uid]. [value] is a `String`,
  /// `double` or `bool`; null clears it.
  void setCueStyle(int uid, SubtitleStyleField field, Object? value) {
    final cue = cueOf(uid);
    if (cue == null) return;
    final changed = cue.copyWith(style: cue.style.withField(field, value));
    if (changed == cue) return;
    _setDraft(_draft.copyWith(cues: _replaceCue(changed)));
  }

  /// Moves the start of the cue [uid] to the playhead, keeping its end when
  /// that is later.
  void setStartToPlayhead(int uid) {
    final cue = cueOf(uid);
    if (cue == null) return;
    final start = playhead;
    final end = cue.end > start ? cue.end : start + defaultCueLength;
    updateCue(uid, start: start, end: end, commit: true);
  }

  /// Moves the end of the cue [uid] to the playhead, at least [minCueLength]
  /// after its start.
  void setEndToPlayhead(int uid) {
    final cue = cueOf(uid);
    if (cue == null) return;
    final earliest = cue.start + minCueLength;
    final end = playhead > earliest ? playhead : earliest;
    updateCue(uid, end: end, commit: true);
  }

  /// Seeks to the start of the cue [uid].
  Future<void> seekToCue(int uid) async {
    final cue = cueOf(uid);
    if (cue == null) return;
    await host.seek(cue.start);
  }

  List<DraftCue> _replaceCue(DraftCue changed) {
    return [
      for (final cue in _draft.cues)
        if (cue.uid == changed.uid) changed else cue,
    ];
  }

  //#endregion

  //#region Clipboard

  /// Copies the selected cues. Returns how many.
  int copySelection() {
    final selected = cues.where((cue) => isSelected(cue.uid)).toList();
    if (selected.isEmpty) return 0;
    final base = selected
        .map((cue) => cue.start)
        .reduce((a, b) => a < b ? a : b);
    _clipboard = [
      for (final cue in selected)
        _ClipboardCue(
          offset: cue.start - base,
          length: cue.length,
          text: cue.text,
          style: cue.style,
        ),
    ];
    notifyListeners();
    return _clipboard.length;
  }

  /// Copies and deletes the selected cues. Returns how many.
  int cutSelection() {
    final count = copySelection();
    if (count > 0) removeSelectedCues();
    return count;
  }

  /// Adds the copied cues with the first one at the playhead and selects
  /// them. Returns how many.
  int pasteAtPlayhead() {
    if (_clipboard.isEmpty) return 0;
    final base = playhead;
    var uid = _draft.nextUid;
    final pasted = [
      for (final item in _clipboard)
        DraftCue(
          uid: uid++,
          start: base + item.offset,
          end: base + item.offset + item.length,
          text: item.text,
          style: item.style,
        ),
    ];
    _selected = [for (final cue in pasted) cue.uid];
    _setDraft(_draft.copyWith(cues: [..._draft.cues, ...pasted]), commit: true);
    return pasted.length;
  }

  //#endregion

  //#region Style changes

  /// Adds a style change at the playhead.
  DraftStyleEvent addStyleEventAtPlayhead() {
    final event = DraftStyleEvent(uid: _draft.nextUid, time: playhead);
    _setDraft(
      _draft.copyWith(styleEvents: [..._draft.styleEvents, event]),
      commit: true,
    );
    return event;
  }

  /// Deletes the style change [uid].
  void removeStyleEvent(int uid) {
    if (styleEventOf(uid) == null) return;
    _setDraft(
      _draft.copyWith(
        styleEvents: _draft.styleEvents
            .where((event) => event.uid != uid)
            .toList(),
      ),
      commit: true,
    );
  }

  /// Moves the style change [uid] or sets its `@reset`. See [updateCue] for
  /// [commit].
  void updateStyleEvent(
    int uid, {
    Duration? time,
    bool? reset,
    bool commit = false,
  }) {
    final event = styleEventOf(uid);
    if (event == null) return;
    final changed = event.copyWith(time: time, reset: reset);
    if (changed == event) return;
    _setDraft(
      _draft.copyWith(styleEvents: _replaceStyleEvent(changed)),
      commit: commit,
    );
  }

  /// Sets or clears one option of the style change [uid].
  void setStyleEventStyle(int uid, SubtitleStyleField field, Object? value) {
    final event = styleEventOf(uid);
    if (event == null) return;
    final changed = event.copyWith(style: event.style.withField(field, value));
    if (changed == event) return;
    _setDraft(_draft.copyWith(styleEvents: _replaceStyleEvent(changed)));
  }

  /// Sets or clears one option of the file-wide style.
  void setGlobalStyle(SubtitleStyleField field, Object? value) {
    final style = _draft.globalStyle.withField(field, value);
    if (style == _draft.globalStyle) return;
    _setDraft(_draft.copyWith(globalStyle: style));
  }

  List<DraftStyleEvent> _replaceStyleEvent(DraftStyleEvent changed) {
    return [
      for (final event in _draft.styleEvents)
        if (event.uid == changed.uid) changed else event,
    ];
  }

  //#endregion

  //#region Format

  /// Chooses the format to save in and renames the file to match. The draft
  /// is kept; what the format can't store is dropped when saving.
  void setFormat(SubtitleFormat format) {
    if (_format == format) return;
    _format = format;
    final dot = _fileName.lastIndexOf(".");
    final slash = _fileName.lastIndexOf("/");
    final stem = dot > slash ? _fileName.substring(0, dot) : _fileName;
    _fileName = "$stem.${format.extension}";
    _changed();
  }

  //#endregion

  //#region History

  /// Records the current draft as an undo step, when it differs from the
  /// last one.
  void snapshot() {
    _snapshotTimer?.cancel();
    _snapshotTimer = null;
    if (_undo.isNotEmpty && _undo.last == _draft) return;
    _undo.add(_draft);
    if (_undo.length > maxHistory) _undo.removeAt(0);
    _redo.clear();
    notifyListeners();
  }

  /// Goes back one step.
  void undo() {
    snapshot();
    if (_undo.length <= 1) return;
    _redo.add(_undo.removeLast());
    _restore(_undo.last);
  }

  /// Goes forward one step after an [undo].
  void redo() {
    if (_redo.isEmpty) return;
    final next = _redo.removeLast();
    _undo.add(next);
    _restore(next);
  }

  void _restore(SubtitleDraft draft) {
    _draft = draft;
    _selected = _selected.where((uid) => cueOf(uid) != null).toList();
    _changed();
  }

  void _scheduleSnapshot() {
    _snapshotTimer?.cancel();
    _snapshotTimer = Timer(snapshotDelay, snapshot);
  }

  //#endregion

  //#region Preview and save

  /// Shows the draft as the running subtitles now (`SUB-15`).
  void applyPreview() {
    _previewTimer?.cancel();
    _previewTimer = null;
    if (!_isStarted || _isDisposed) return;
    host.showTrack(toTrack());
  }

  /// Replaces every cue with the ones in [srt], generated subtitles from
  /// Whisper (`SUB-17`). The file becomes an SRT file, named like the one
  /// before, and the change can be undone. Throws a [ToxenException] when
  /// [srt] can't be parsed.
  void replaceWithSrt(String srt) {
    final track = parseSubtitles(srt, SubtitleFormat.srt);
    if (_format != SubtitleFormat.srt) {
      final dot = _fileName.lastIndexOf(".");
      final stem = dot > 0 ? _fileName.substring(0, dot) : _fileName;
      _fileName = "$stem.srt";
      _format = SubtitleFormat.srt;
    }
    _selected = const [];
    loadWarnings = track.warnings;
    _setDraft(SubtitleDraft.fromTrack(track), commit: true);
  }

  void _schedulePreview() {
    _previewTimer?.cancel();
    _previewTimer = Timer(previewDelay, applyPreview);
  }

  /// Writes the draft to [fileName] in the chosen [format] through the
  /// song's storage, makes it the song's subtitle file and reloads the
  /// running subtitles (`SUB-14`). Returns whether it was saved; a failure
  /// is shown as a notification.
  ///
  /// The caller asks about [saveWarnings] first. A file the song had under
  /// another name is kept.
  Future<bool> save() async {
    final storage = song.storage;
    if (storage == null) {
      Notify.error("This song isn't part of a library, so it can't be saved.");
      return false;
    }
    try {
      final text = writeSubtitles(toTrack(), _format);
      final previous = song.paths.subtitles;
      await storage.writeFile(song, _fileName, SongWriteData.text(text));
      if (previous != _fileName) {
        song.paths.subtitles = _fileName;
        try {
          await host.saveSong(song);
        } on Object {
          song.paths.subtitles = previous;
          rethrow;
        }
      }
      await host.reloadSubtitles();
      _saved = _draft;
      _savedFileName = _fileName;
      _changed();
      if (previous != null && previous != _fileName) {
        Notify.log(
          "Subtitles saved as $_fileName. The old file $previous was kept.",
          expiresIn: const Duration(seconds: 5),
        );
      } else {
        Notify.log("Subtitles saved.", expiresIn: const Duration(seconds: 2));
      }
      return true;
    } on ToxenException catch (error) {
      Notify.error("Failed to save subtitles: ${error.message}");
      return false;
    } on Object catch (error) {
      Notify.error("Failed to save subtitles: $error");
      return false;
    }
  }

  //#endregion

  void _setDraft(SubtitleDraft draft, {bool commit = false}) {
    _draft = draft;
    _changed();
    if (commit) {
      snapshot();
    } else {
      _scheduleSnapshot();
    }
  }

  /// Updates [isDirty], schedules the preview and notifies.
  void _changed() {
    _isDirty = _draft != _saved || _fileName != _savedFileName;
    _schedulePreview();
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _previewTimer?.cancel();
    _snapshotTimer?.cancel();
    if (_isStarted) {
      // Not now: this runs while the tree unmounts, and the player and the
      // subtitles notify their listeners
      scheduleMicrotask(() {
        host.resetPlaybackRate();
        unawaited(host.reloadSubtitles());
      });
    }
    super.dispose();
  }
}

/// A cue on the clipboard: relative to the first copied cue.
final class _ClipboardCue {
  const _ClipboardCue({
    required this.offset,
    required this.length,
    required this.text,
    required this.style,
  });

  final Duration offset;
  final Duration length;
  final String text;
  final SubtitleStyle style;
}
