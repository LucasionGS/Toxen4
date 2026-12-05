import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../toxen/interaction_mode.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/storage/song_storage.dart";
import "../../toxen/storyboard/storyboard.dart";
import "../../toxen/storyboard/storyboard_components.dart";
import "../../toxen/storyboard/storyboard_writer.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "bpm_tapper.dart";
import "numpad_pulses.dart";
import "storyboard_history.dart";
import "timeline_geometry.dart";

/// The storyboard editor's state (Toxen3 `StoryboardEditor.tsx` module
/// state and `storyboardRenderer`; `SB-24` to `SB-29`).
///
/// One exists while the editor mode is on: [open] makes it, plays the song,
/// loads its storyboard and shows the editor, [close] puts everything back.
/// The timeline works as Toxen3's does: pointer input only records the
/// position and the buttons held, and [onFrame] runs the press, hold and
/// release logic once per frame against the song time, so a held edge or a
/// moved event follows the playhead while the song plays. Every change goes
/// to the [StoryboardRuntime] at once, so the background previews it.
class StoryboardEditorController extends ChangeNotifier {
  StoryboardEditorController._(this.services, this.song);

  /// The editor that is open, or null. The shell shows the editor while set.
  static final active = ValueNotifier<StoryboardEditorController?>(null);

  final ToxenServices services;

  /// The song whose storyboard is edited (Toxen3 `Toxen.editingSong`).
  final Song song;

  final history = StoryboardHistory();

  /// The BPM finder's taps (`SB-30`).
  final tapper = BpmTapper();

  /// Bumps every frame, for the timeline painter's `repaint`.
  final frame = ValueNotifier<int>(0);

  /// Asks the editor screen to open the event dialog for the event at an
  /// index of [events]; `isNew` for one just drawn. Set by the screen.
  void Function(int index, {required bool isNew})? onEditEvent;

  Storyboard _storyboard = const Storyboard(events: []);
  List<StoryboardEvent> _events = [];
  bool _isLoaded = false;
  bool _isClosed = false;
  bool _needsPublish = false;
  double _zoom = 1;

  TimelineGeometry? _geometry;
  Offset? _pointer;
  bool _left = false;
  bool _right = false;
  bool _middle = false;
  bool _leftFrame = false;
  bool _rightFrame = false;
  bool _middleFrame = false;
  double? _selectStartX;
  double? _selectEndX;
  int? _selected;
  TimelineEdge? _selectedEdge;
  _Move? _move;
  final Map<int, int> _numpadEvents = {};
  final Set<_Button> _releaseAfterFrame = {};
  Timer? _tapReset;

  //#region Opening and closing

  /// Enters the editor mode for [song] (Toxen3 `setMode("StoryboardEditor")`
  /// and `start`): hides the sidepanel, plays the song and loads its
  /// storyboard without validation, so half-written files open. Does nothing
  /// when another editor is open (the shell shows why).
  static Future<void> open(ToxenServices services, Song song) async {
    if (active.value != null) return;
    if (!services.shell.setMode(InteractionMode.storyboardEditor)) return;
    services.player.editorLock = (
      song: song,
      // Toxen3 `CURRENTLY_EDITING_SONG`
      message:
          "You are currently editing a song. Please save or cancel your "
          "changes.",
    );
    final controller = StoryboardEditorController._(services, song);
    active.value = controller;
    await services.player.playSong(song);
    await controller._load();
  }

  /// Leaves the editor (the Stop button): resets the playback speed, goes
  /// back to the player mode and reloads the storyboard from its file, so
  /// unsaved edits stop playing.
  void close() {
    if (_isClosed) return;
    _isClosed = true;
    if (identical(active.value, this)) active.value = null;
    services.player.playbackRate = 1;
    services.player.editorLock = null;
    services.shell.setMode(InteractionMode.player);
    unawaited(services.storyboard.reload());
    dispose();
  }

  Future<void> _load() async {
    final path = song.paths.storyboard;
    final storage = song.storage;
    Storyboard? loaded;
    if (path != null && path.isNotEmpty && storage != null) {
      try {
        final text = await storage.readText(song, path);
        if (text == null) {
          Notify.error("Storyboard file \"$path\" not found.");
        } else {
          loaded = parseStoryboard(text, validateFields: false);
        }
      } on ToxenException catch (error) {
        Notify.error("Failed to load storyboard: ${error.message}");
      }
    }
    if (_isClosed) return;
    _storyboard = loaded ?? const Storyboard(events: []);
    _events = List.of(_storyboard.events);
    _isLoaded = true;
    history.reset(_events);
    _publish();
    notifyListeners();
  }

  //#endregion

  //#region State

  /// Whether the storyboard file has been read.
  bool get isLoaded => _isLoaded;

  /// The events in storage order: sorted by start after loading, a dialog
  /// or an undo, with new ones appended until then (as Toxen3).
  List<StoryboardEvent> get events => List.unmodifiable(_events);

  /// The tempo of the beat grid and of `pulse` events by default.
  double get bpm => _storyboard.bpm;

  /// Where the first beat is.
  Duration get bpmOffset => _storyboard.bpmOffset;

  /// Canvas pixels per millisecond (Toxen3 `currentZoom`), 0.1 to 10.
  double get zoom => _zoom;

  /// Playback speed, 0.5 to 2 (`PB-20`); reset to 1 by [close].
  double get speed => services.player.playbackRate;

  /// The layout of the last frame, or null before the first.
  TimelineGeometry? get geometry => _geometry;

  /// The pointer in canvas space, or null when it is outside.
  Offset? get pointer => _pointer;

  /// The drag-to-create selection in canvas x, or null.
  (double, double)? get selection {
    final start = _selectStartX;
    if (start == null || _selected != null) return null;
    return (start, _selectEndX ?? _pointer?.dx ?? start);
  }

  /// The storyboard as it would be saved, events sorted by start.
  Storyboard get storyboard => _storyboard.copyWith(events: _sorted(_events));

  /// Whether timing may be off because the media isn't Ogg, so the editor
  /// warns first (Toxen3 `start`).
  bool get needsOggWarning =>
      song.provider == null &&
      !(song.paths.media?.toLowerCase().endsWith(".ogg") ?? false);

  set bpm(double value) {
    if (!value.isFinite || value <= 0 || value == bpm) return;
    _storyboard = _storyboard.copyWith(bpm: value);
    _changed();
  }

  set bpmOffset(Duration value) {
    if (value == bpmOffset) return;
    _storyboard = _storyboard.copyWith(bpmOffset: value);
    _changed();
  }

  set speed(double value) {
    services.player.playbackRate = value;
    notifyListeners();
  }

  /// Sets the zoom, kept within the limits.
  set zoom(double value) {
    _zoom = value.clamp(TimelineGeometry.minZoom, TimelineGeometry.maxZoom);
    notifyListeners();
  }

  /// The song position now.
  Duration get songTime => services.player.engine.position;

  //#endregion

  //#region Editing

  /// Replaces the event at [index], as the event dialog does. Call
  /// [commitDialog] when the dialog closes.
  void updateEvent(int index, StoryboardEvent event) {
    if (index < 0 || index >= _events.length) return;
    _events[index] = event;
    _needsPublish = true;
    notifyListeners();
  }

  /// Appends a copy of the event at [index] ("+ Duplicate").
  void duplicateEvent(int index) {
    if (index < 0 || index >= _events.length) return;
    final event = _events[index];
    _events.add(
      StoryboardEvent(
        start: event.start,
        end: event.end,
        component: event.component,
        data: _deepCopy(event.data) as Map<String, Object?>,
        once: event.once,
      ),
    );
    _snapshot();
  }

  /// Removes the event at [index].
  void deleteEvent(int index) {
    if (index < 0 || index >= _events.length) return;
    _events.removeAt(index);
    _clearPointerTargets();
    _numpadEvents.clear();
    _snapshot();
  }

  /// After the event dialog closes: sorts the events and takes an undo
  /// snapshot (Toxen3 `setStoryboard` + `snapshot` on close).
  void commitDialog() {
    _events = _sorted(_events);
    _clearPointerTargets();
    _numpadEvents.clear();
    _snapshot();
  }

  /// Undoes the last change (Ctrl+Z).
  void undo() => _restore(history.undo());

  /// Redoes the last undone change (Ctrl+Shift+Z, Ctrl+Y).
  void redo() => _restore(history.redo());

  /// Deletes the event being resized, else the one under the pointer
  /// (Delete, Backspace).
  void deleteSelectedOrHovered() {
    final index = _selected ?? _hovered()?.index;
    if (index == null) return;
    deleteEvent(index);
  }

  /// Writes the storyboard to the song's storyboard file, or to
  /// `storyboard.tsb` made the song's storyboard when it has none (Toxen3
  /// `StoryboardParser.save`).
  Future<void> save() async {
    if (SongLibrary.isReadOnly) {
      Notify.error(
        "The library is read-only until the Toxen3 import is applied or "
        "skipped, so the storyboard can't be saved yet.",
      );
      return;
    }
    final storage = song.storage;
    if (storage == null) {
      Notify.error(
        "Failed to save storyboard: the song isn't part of a library.",
      );
      return;
    }
    final current = song.paths.storyboard;
    final path = current == null || current.isEmpty
        ? defaultStoryboardFile
        : current;
    try {
      await storage.writeFile(
        song,
        path,
        SongWriteText(serializeStoryboard(storyboard)),
      );
      if (current != path) {
        song.paths.storyboard = path;
        await SongLibrary.saveSong(song);
      }
      Notify.log("Storyboard saved", expiresIn: const Duration(seconds: 2));
    } on ToxenException catch (error) {
      Notify.error("Failed to save storyboard: ${error.message}");
    }
  }

  /// Converts the song's media to an Ogg file next to it and makes that the
  /// song's media (Toxen3 "Convert to .OGG"). The player keeps the loaded
  /// file until the song is played again. Returns whether it worked; a
  /// failure is shown as an error.
  Future<bool> convertToOgg() async {
    final storage = song.storage;
    final media = song.paths.media;
    final input = media == null ? null : storage?.fileLocation(song, media);
    if (storage == null || media == null || input == null) {
      Notify.error("Failed to convert: the song has no local media file.");
      return false;
    }
    final dot = media.lastIndexOf(".");
    final slash = media.lastIndexOf("/");
    final target = "${dot > slash ? media.substring(0, dot) : media}.ogg";
    final output = storage.fileLocation(song, target);
    if (output == null) {
      Notify.error("Failed to convert: the song's folder isn't on disk.");
      return false;
    }
    try {
      await services.platform.mediaTools.convertToOgg(input, output);
      song.paths.media = target;
      await SongLibrary.saveSong(song);
      return true;
    } on ToxenException catch (error) {
      Notify.error("Failed to convert to .OGG: ${error.message}");
      return false;
    }
  }

  /// Pauses and moves to the BPM offset ("Goto Start").
  Future<void> gotoStart() async {
    await services.player.pause();
    await services.player.seek(bpmOffset);
  }

  /// Moves to the next quarter beat ("Snap to Beat").
  Future<void> snapToBeat() async {
    final next = nextQuarterBeat(
      songTime.inMicroseconds / 1000,
      bpm,
      bpmOffset.inMicroseconds / 1000,
    );
    await services.player.seek(Duration(microseconds: (next * 1000).round()));
  }

  //#endregion

  //#region BPM finder

  /// Taps the tempo (the Tap button, T): at the song time while the song
  /// plays, else at the wall clock. The taps are cleared 10 s after the
  /// last one.
  void tapTempo() {
    final position = songTime;
    tapper.tap(
      services.player.isPlaying && position > Duration.zero
          ? position.inMicroseconds / 1000
          : DateTime.now().millisecondsSinceEpoch.toDouble(),
    );
    _tapReset?.cancel();
    _tapReset = Timer(BpmTapper.resetAfter, clearTaps);
    notifyListeners();
  }

  /// Forgets the taps.
  void clearTaps() {
    _tapReset?.cancel();
    _tapReset = null;
    tapper.clear();
    if (!_isClosed) notifyListeners();
  }

  //#endregion

  //#region Keyboard

  /// Starts or extends the numpad [digit]'s Corner Pulse (`SB-27`): the first
  /// press adds it at the song time, repeats move its end.
  void numpadDown(int digit) {
    final time = songTime;
    final index = _numpadEvents[digit];
    if (index == null) {
      _events.add(numpadPulse(digit, time));
      _numpadEvents[digit] = _events.length - 1;
    } else if (index < _events.length) {
      _events[index] = _events[index].copyWith(end: time);
    }
    _changed();
  }

  /// Ends the numpad [digit]'s Corner Pulse at the song time.
  void numpadUp(int digit) {
    final index = _numpadEvents.remove(digit);
    if (index == null || index >= _events.length) return;
    _events[index] = _events[index].copyWith(end: songTime);
    _snapshot();
  }

  //#endregion

  //#region Pointer

  /// Records the pointer at canvas [position] with the buttons held; the
  /// next [onFrame] acts on it.
  void pointerUpdate(
    Offset? position, {
    bool? left,
    bool? right,
    bool? middle,
  }) {
    _pointer = position ?? _pointer;
    _left = left ?? _left;
    _right = right ?? _right;
    _middle = middle ?? _middle;
  }

  /// Presses a button at canvas [position] for one frame: a touch tap or
  /// long press standing in for a click (left unless [right] or [middle]).
  void pointerTap(Offset position, {bool right = false, bool middle = false}) {
    final button = right
        ? _Button.right
        : (middle ? _Button.middle : _Button.left);
    pointerUpdate(
      position,
      left: button == _Button.left ? true : null,
      right: button == _Button.right ? true : null,
      middle: button == _Button.middle ? true : null,
    );
    _releaseAfterFrame.add(button);
  }

  /// Lets go of every button without creating or moving anything, as when a
  /// second finger turns a drag into a pinch.
  void pointerCancel() {
    _clearPointerTargets();
    _left = false;
    _right = false;
    _middle = false;
    _leftFrame = false;
    _rightFrame = false;
    _middleFrame = false;
    _releaseAfterFrame.clear();
  }

  /// Forgets the pointer when it leaves the canvas.
  void pointerExit() {
    if (!_left && !_right && !_middle) _pointer = null;
  }

  /// A wheel step: zoom, or scrub 0.2 s at zoom 1 with Ctrl
  /// (`scrollEventHandler`).
  void wheel(double deltaY, {required bool scrub}) {
    if (scrub) {
      final step = Duration(microseconds: (200000 / _zoom).round());
      final target = deltaY > 0 ? songTime + step : songTime - step;
      unawaited(
        services.player.seek(target.isNegative ? Duration.zero : target),
      );
      return;
    }
    zoom = wheelZoom(_zoom, deltaY);
  }

  /// Lays out this frame and runs the pointer logic. Called once per frame
  /// by the editor screen.
  void onFrame() {
    if (_isClosed) return;
    final geometry = TimelineGeometry(
      songTimeMs: songTime.inMicroseconds / 1000,
      bpm: bpm,
      bpmOffsetMs: bpmOffset.inMicroseconds / 1000,
      zoom: _zoom,
      events: _events,
    );
    _geometry = geometry;
    if (_isLoaded) _runPointer(geometry);
    if (_needsPublish) _publish();
    frame.value++;
  }

  void _runPointer(TimelineGeometry geometry) {
    final pointer = _pointer ?? Offset.zero;
    final snapped = geometry.snap(pointer.dx);

    // Left: select or create, resize by an edge, open an event
    if (_left) {
      _selectEndX = snapped;
      final selected = _selected;
      if (selected != null && selected < _events.length) {
        final event = _events[selected];
        final time = _duration(geometry.timeAt(snapped));
        if (_selectedEdge == TimelineEdge.start && time < event.end) {
          _setEvent(selected, event.copyWith(start: time));
        } else if (_selectedEdge == TimelineEdge.end && time > event.start) {
          _setEvent(selected, event.copyWith(end: time));
        }
      }
    }
    if (_left && !_leftFrame) {
      _leftFrame = true;
      _leftPressed(geometry, pointer, snapped);
    }
    if (!_left && _leftFrame) {
      _leftFrame = false;
      _leftReleased(geometry);
    }

    // Right: set the time
    if (_right && !_rightFrame) {
      _rightFrame = true;
      final time = geometry.timeAt(pointer.dx);
      unawaited(services.player.seek(_duration(time < 0 ? 0 : time)));
    }
    if (!_right && _rightFrame) _rightFrame = false;

    // Middle: move an event, snapped to the beat
    final move = _move;
    if (_middle && move != null && move.index < _events.length) {
      final start = _duration(geometry.timeAt(snapped - move.grabOffset));
      _setEvent(
        move.index,
        _events[move.index].copyWith(start: start, end: start + move.length),
      );
    }
    if (_middle && !_middleFrame) {
      _middleFrame = true;
      final box = geometry.hitTest(pointer.dx, pointer.dy);
      _move = box == null
          ? null
          : _Move(
              box.index,
              snapped - box.startX,
              box.event.end - box.event.start,
            );
    }
    if (!_middle && _middleFrame) {
      _middleFrame = false;
      if (_move != null) _snapshot();
      _move = null;
    }

    for (final button in _releaseAfterFrame) {
      switch (button) {
        case _Button.left:
          _left = false;
        case _Button.right:
          _right = false;
        case _Button.middle:
          _middle = false;
      }
    }
    _releaseAfterFrame.clear();
  }

  void _leftPressed(TimelineGeometry geometry, Offset pointer, double snapped) {
    final box = geometry.hitTest(pointer.dx, pointer.dy);
    if (box == null) {
      _selectStartX = snapped;
      _selected = null;
      _selectedEdge = null;
      return;
    }
    final edge = geometry.edgeAt(box, pointer.dx);
    if (edge != null) {
      _selected = box.index;
      _selectedEdge = edge;
    } else {
      onEditEvent?.call(box.index, isNew: false);
    }
    unawaited(services.player.pause());
  }

  void _leftReleased(TimelineGeometry geometry) {
    if (_selected != null) _snapshot();
    final start = _selectStartX;
    final end = _selectEndX;
    _clearPointerTargets();
    if (start != null &&
        end != null &&
        (start - end).abs() > 10 &&
        start < end) {
      _events.add(
        StoryboardEvent(
          start: _duration(geometry.timeAt(start)),
          end: _duration(geometry.timeAt(end)),
          component: storyboardComponents.first.id,
          data: const {},
        ),
      );
      _snapshot();
      onEditEvent?.call(_events.length - 1, isNew: true);
    }
  }

  TimelineEventBox? _hovered() {
    final pointer = _pointer;
    if (pointer == null) return null;
    return _geometry?.hitTest(pointer.dx, pointer.dy);
  }

  void _clearPointerTargets() {
    _selectStartX = null;
    _selectEndX = null;
    _selected = null;
    _selectedEdge = null;
    _move = null;
  }

  //#endregion

  void _setEvent(int index, StoryboardEvent event) {
    final old = _events[index];
    if (old.start == event.start && old.end == event.end) return;
    _events[index] = event;
    _needsPublish = true;
  }

  void _changed() {
    _publish();
    notifyListeners();
  }

  void _snapshot() {
    history.snapshot(_events);
    _changed();
  }

  void _restore(List<StoryboardEvent>? events) {
    if (events == null) return;
    _events = _sorted(events);
    _clearPointerTargets();
    _numpadEvents.clear();
    _changed();
  }

  /// Hands the edited storyboard to the runtime so the background shows it.
  void _publish() {
    _needsPublish = false;
    if (!_isLoaded || _isClosed) return;
    services.storyboard.setStoryboard(storyboard);
  }

  @override
  void dispose() {
    _tapReset?.cancel();
    frame.dispose();
    super.dispose();
  }
}

enum _Button { left, right, middle }

/// An event being moved with the middle button.
final class _Move {
  const _Move(this.index, this.grabOffset, this.length);

  final int index;

  /// Canvas x from the event's start to where it was grabbed.
  final double grabOffset;

  final Duration length;
}

Duration _duration(double ms) => Duration(microseconds: (ms * 1000).round());

/// [events] sorted by start, keeping the order of equal starts.
List<StoryboardEvent> _sorted(List<StoryboardEvent> events) {
  final order = List.generate(events.length, (i) => i)
    ..sort((a, b) {
      final byStart = events[a].start.compareTo(events[b].start);
      return byStart != 0 ? byStart : a.compareTo(b);
    });
  return [for (final i in order) events[i]];
}

Object? _deepCopy(Object? value) {
  if (value is Map) {
    return <String, Object?>{
      for (final entry in value.entries) "${entry.key}": _deepCopy(entry.value),
    };
  }
  if (value is List) return [for (final item in value) _deepCopy(item)];
  return value;
}
