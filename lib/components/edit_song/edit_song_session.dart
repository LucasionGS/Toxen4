import "dart:async";

import "package:flutter/foundation.dart";

import "../../toxen/playlist.dart";
import "../../toxen/settings_resolver.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// One song being edited, at one level of the override hierarchy: the song
/// itself, or the song's settings for one playlist (`ED-11`).
///
/// Controls read the values through [settings], [song] and [pathOf] and
/// change them through [edit], [editSong] and [setPath]. A change that is
/// saved at once ([save]) goes to `SongLibrary.saveSong`; a text field
/// changes the song while typing and saves on blur or Enter, and whatever is
/// still unsaved is saved by [flush] when the song or the panel changes
/// (`ED-02`). While the library is read-only nothing is saved and the panel
/// shows a notice instead of editable controls.
class EditSongSession extends ChangeNotifier {
  /// Edits [song], or its settings for [playlist].
  EditSongSession(this.song, {this.playlist});

  /// The edited song.
  final Song song;

  /// The playlist whose song settings are edited, or null = the song itself.
  final Playlist? playlist;

  static const _debounceDelay = Duration(milliseconds: 600);

  bool _isDirty = false;
  bool _isDisposed = false;
  Timer? _debounce;

  /// Whether the settings of a playlist are edited.
  bool get isPlaylistMode => playlist != null;

  /// Whether the library accepts changes (`SongLibrary.isReadOnly` is the
  /// Toxen3 import gate).
  bool get isEditable => !SongLibrary.isReadOnly;

  /// The overrides at the edited level. At playlist level the entry is made
  /// on first use and left out of `info.json` while it is empty.
  SongSettings get settings {
    final playlist = this.playlist;
    if (playlist == null) return song.settings;
    return song.playlistSettings.putIfAbsent(playlist.id, SongSettings.new);
  }

  /// The overrides at the edited level without creating an entry.
  SongSettings? get settingsIfAny {
    final playlist = this.playlist;
    return playlist == null
        ? song.settings
        : song.playlistSettings[playlist.id];
  }

  /// The stored value of path [key] (`media`, `background`, `subtitles`,
  /// `storyboard`) at the edited level, or null.
  String? pathOf(String key) =>
      playlist == null ? song.paths[key] : settingsIfAny?.paths?[key];

  /// Whether a change is waiting to be saved.
  bool get hasUnsavedChanges => _isDirty;

  /// Changes the overrides at the edited level. With [save] the song is
  /// saved at once, otherwise on the next [commit] or [flush].
  ///
  /// With [debounced] the save waits until the changes stop for a moment, for
  /// a colour picker that reports every drag step.
  void edit(
    void Function(SongSettings settings) apply, {
    bool save = true,
    bool debounced = false,
  }) {
    apply(settings);
    _changed(save, debounced);
  }

  /// Changes a field of the song itself (artist, title, tags…).
  void editSong(void Function(Song song) apply, {bool save = false}) {
    apply(song);
    _changed(save, false);
  }

  /// Sets path [key] at the edited level to [value] (null = unset).
  void setPath(String key, String? value, {bool save = true}) {
    final playlist = this.playlist;
    final path = value == null || value.isEmpty ? null : value;
    if (playlist == null) {
      _setPath(song.paths, key, path);
    } else {
      final level = settings;
      final paths = level.paths ?? SongPaths();
      _setPath(paths, key, path);
      level.paths = paths.isEmpty ? null : paths;
    }
    _changed(save, false);
  }

  static void _setPath(SongPaths paths, String key, String? value) {
    switch (key) {
      case "media":
        paths.media = value;
      case "background":
        paths.background = value;
      case "subtitles":
        paths.subtitles = value;
      case "storyboard":
        paths.storyboard = value;
    }
  }

  void _changed(bool save, bool debounced) {
    _isDirty = true;
    if (!_isDisposed) notifyListeners();
    SongLibrary.markEdited(song);
    if (debounced) {
      _debounce?.cancel();
      _debounce = Timer(_debounceDelay, () => unawaited(commit()));
    } else if (save) {
      unawaited(commit());
    }
  }

  /// What the level above gives for [key]: the global setting or default
  /// when editing the song, the song's own value when editing a playlist.
  T inheritedValue<T>(ResolverKey<T> key) => SettingsResolver.resolve(
    key,
    SettingsResolverContext(song: isPlaylistMode ? song : null),
  );

  /// What the level above gives for option [key] of visualizer style
  /// [style].
  Object? inheritedStyleOption(String style, String key) =>
      SettingsResolver.explainVisualizerOption(
        style,
        key,
        SettingsResolverContext(song: isPlaylistMode ? song : null),
      ).value;

  /// Saves the song if it changed. A failed save is shown as a toast and the
  /// song stays changed in memory.
  Future<void> commit() async {
    _debounce?.cancel();
    if (!_isDirty) return;
    if (!isEditable) return;
    _isDirty = false;
    try {
      await SongLibrary.saveSong(song);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  /// Saves what is unsaved before the song or the panel goes away.
  Future<void> flush() => commit();

  @override
  void dispose() {
    _isDisposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
