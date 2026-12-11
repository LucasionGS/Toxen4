import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

import "../../toxen/music_player_controller.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/storage/song_storage.dart";
import "../../toxen/storyboard/live/live_pad.dart";
import "../../toxen/storyboard/live/live_pad_layout.dart";
import "../../toxen/storyboard/live/live_storyboard.dart";
import "../../toxen/storyboard/live/live_take.dart";
import "../../toxen/storyboard/storyboard.dart";
import "../../toxen/storyboard/storyboard_runtime.dart";
import "../../toxen/storyboard/storyboard_writer.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// Live mode: whether the pad grid is up, the pads from the `livePads`
/// setting, the keys that fire them and saving a recorded take into the
/// song's storyboard. The pads' events live in [live]
/// (`StoryboardRuntime.live`).
///
/// `ShortcutsHost` hands it key events first while Live mode is on, so the
/// pads' keys fire pads instead of shortcuts; other keys go on as before.
class LivePadsController extends ChangeNotifier {
  /// Creates the controller for [player]'s songs and [storyboard]'s Live
  /// layer.
  LivePadsController({required this.player, required this.storyboard}) {
    _startedSubscription = player.events.started.listen(_onSongStarted);
    _layoutSetting.addListener(notifyListeners);
  }

  /// The player whose song a take is recorded against.
  final MusicPlayerController player;

  /// The runtime that plays the pads and reloads after a save.
  final StoryboardRuntime storyboard;

  late final StreamSubscription<Song> _startedSubscription;
  final _layoutSetting = Settings.listenableFor(const [SettingKeys.livePads]);
  final Map<PhysicalKeyboardKey, LivePad> _heldKeys = {};
  bool _isOn = false;
  bool _isEditing = false;
  bool _isSaving = false;
  Song? _takeSong;
  Object? _layoutSource;
  LivePadLayout _layout = LivePadLayout.defaults;

  /// The pads' events and the take.
  LiveStoryboard get live => storyboard.live;

  /// Whether Live mode is on: the grid shows and pad keys fire pads.
  bool get isOn => _isOn;

  /// Whether a take is being saved.
  bool get isSaving => _isSaving;

  /// The song the current take belongs to, or null without one.
  Song? get takeSong => _takeSong;

  /// The pads, from the `livePads` setting or the built-in layout.
  LivePadLayout get layout {
    final stored = Settings.get(SettingKeys.livePads);
    if (!identical(stored, _layoutSource)) {
      _layoutSource = stored;
      _layout = stored.isEmpty
          ? LivePadLayout.defaults
          : LivePadLayout.fromJson(stored);
    }
    return _layout;
  }

  /// Stores [layout] in the settings; the built-in layout is stored as
  /// empty.
  void setLayout(LivePadLayout layout) {
    final json = layout.toJson();
    final isDefault = storyboardValuesEqual(
      json,
      LivePadLayout.defaults.toJson(),
    );
    Settings.set(
      SettingKeys.livePads,
      isDefault ? const <String, Object?>{} : json,
    );
    Settings.scheduleSave();
  }

  /// Turns Live mode on or off.
  void toggle() => _isOn ? close() : open();

  /// Shows the grid.
  void open() {
    if (_isOn) return;
    _isOn = true;
    notifyListeners();
  }

  /// Hides the grid, releases held pads and stops a recording. A take
  /// waits for Save or Discard next time.
  void close() {
    if (!_isOn) return;
    _isOn = false;
    _releaseKeys();
    live.releaseAll();
    if (live.isRecording) live.stopRecording();
    notifyListeners();
  }

  /// Pauses the pad keys while the pad editor is open, so a key pressed to
  /// assign it doesn't fire a pad.
  set isEditing(bool editing) {
    if (_isEditing == editing) return;
    _isEditing = editing;
    if (editing) _releaseKeys();
  }

  //#region Keys

  /// Handles a key event before the shortcuts. Returns whether it fired or
  /// released a pad (or was a pad key's repeat), so the shortcuts skip it.
  ///
  /// [canFire] is false when a key press must not fire a pad, such as while
  /// a text field has focus; releases are always handled.
  bool handleKeyEvent(KeyEvent event, {required bool canFire}) {
    if (event is KeyUpEvent) {
      final pad = _heldKeys.remove(event.physicalKey);
      if (pad == null) return false;
      live.padUp(pad);
      return true;
    }
    if (!_isOn || _isEditing) return false;
    if (event is KeyRepeatEvent) {
      return _heldKeys.containsKey(event.physicalKey);
    }
    if (event is! KeyDownEvent || !canFire) return false;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return false;
    }
    final label = keyLabel(event.logicalKey);
    final pad = label == null ? null : layout.padForKey(label);
    if (pad == null) return false;
    _heldKeys[event.physicalKey] = pad;
    live.padDown(pad);
    return true;
  }

  /// The label a pad stores for [key] (`Q`, `Space`, `F1`), or null for a
  /// key a pad can't take: modifiers, Escape and Tab.
  static String? keyLabel(LogicalKeyboardKey key) {
    if (_unassignable.contains(key)) return null;
    if (key == LogicalKeyboardKey.space) return "Space";
    final label = key.keyLabel;
    if (label.trim().isEmpty) return null;
    return LivePad.normalizeKey(label);
  }

  static final _unassignable = <LogicalKeyboardKey>{
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.tab,
    LogicalKeyboardKey.shift,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.control,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.alt,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.meta,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.capsLock,
    LogicalKeyboardKey.fn,
  };

  void _releaseKeys() {
    for (final pad in _heldKeys.values) {
      live.padUp(pad);
    }
    _heldKeys.clear();
  }

  //#endregion

  //#region Recording

  /// Why a recording can't start now, as a sentence, or null when it can.
  String? get recordBlocker {
    if (player.current == null) return "Play a song to record a take.";
    if (!player.isPlaying) return "Recording needs the song to play.";
    return null;
  }

  /// Starts a take on the playing song. Does nothing when [recordBlocker]
  /// says why not.
  void startRecording() {
    final song = player.current;
    if (recordBlocker != null || song == null) return;
    _takeSong = song;
    live.startRecording();
    notifyListeners();
  }

  /// Stops the take; it waits for [saveTake] or [discardTake].
  void stopRecording() {
    live.stopRecording();
    if (!live.hasTake) _takeSong = null;
    notifyListeners();
  }

  /// Forgets the take.
  void discardTake() {
    live.discardTake();
    _takeSong = null;
    notifyListeners();
  }

  /// Adds the take to its song's storyboard file, creating the file when
  /// the song has none, and reloads the storyboard. Tells the user how it
  /// went; the take stays when saving failed.
  Future<void> saveTake() async {
    final song = _takeSong;
    final take = live.stopRecording();
    if (song == null || take.isEmpty || _isSaving) return;
    if (SongLibrary.isReadOnly) {
      Notify.error(
        "The library is read-only until the Toxen3 import is applied or "
        "skipped, so the take can't be saved yet.",
      );
      return;
    }
    final storage = song.storage;
    if (storage == null) {
      Notify.error("Failed to save the take: the song isn't in a library.");
      return;
    }
    _isSaving = true;
    notifyListeners();
    try {
      final current = song.paths.storyboard;
      final hasFile = current != null && current.isNotEmpty;
      final path = hasFile ? current : defaultStoryboardFile;
      final text = hasFile ? await storage.readText(song, path) : null;
      final existing = text == null || text.trim().isEmpty
          ? null
          : parseStoryboard(text, validateFields: false);
      final merged = mergeLiveTake(existing, take);
      await storage.writeFile(
        song,
        path,
        SongWriteText(serializeStoryboard(merged)),
      );
      if (!hasFile) {
        song.paths.storyboard = path;
        await SongLibrary.saveSong(song);
      }
      live.discardTake();
      _takeSong = null;
      Notify.log(
        "Saved ${_events(take.length)} to the storyboard",
        expiresIn: const Duration(seconds: 3),
      );
      if (identical(player.current, song)) await storyboard.reload();
    } on StoryboardParseException catch (error) {
      Notify.error(
        "The take wasn't saved: the song's storyboard can't be read "
        "(${error.message}). Fix or remove the file and save again.",
      );
    } on ToxenException catch (error) {
      Notify.error("Failed to save the take: ${error.message}");
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  static String _events(int count) => count == 1 ? "1 event" : "$count events";

  void _onSongStarted(Song song) {
    if (!live.isRecording || identical(song, _takeSong)) return;
    stopRecording();
    Notify.log(
      "The song changed, so the recording stopped. Save or discard the take "
      "of ${_takeSong?.displayName ?? "the last song"}.",
      expiresIn: const Duration(seconds: 4),
    );
  }

  //#endregion

  @override
  void dispose() {
    unawaited(_startedSubscription.cancel());
    _layoutSetting.removeListener(notifyListeners);
    super.dispose();
  }
}
