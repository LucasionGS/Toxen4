import "package:flutter/foundation.dart";

import "../../toxen/change_signal.dart";
import "../../toxen/interaction_mode.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../shell/toxen_scope.dart";

/// The song the Edit Song section edits when the user picked one, for
/// instance from a song's context menu (Toxen3 `Toxen.editSong(song)`).
///
/// Without a target the section edits the playing song, so Ctrl+E needs no
/// call here. The section clears the target when it closes, and the target
/// is cleared when its song leaves the library (deleted, or replaced by a
/// reload), so nothing edits or saves a song that is gone.
abstract final class EditSongTarget {
  /// The section id in `sidepanelSections`.
  static const sectionId = "editSong";

  static final _signal = ChangeSignal();
  static Song? _song;

  /// Notifies when the target changes.
  static Listenable get listenable => _signal;

  /// The chosen song, or null = the playing song.
  static Song? get song => _song;

  /// Opens the Edit Song section on [song]. Outside the player mode the
  /// shell refuses with its mode error and the target stays as it was.
  static void open(ToxenServices services, Song song) {
    if (services.shell.mode == InteractionMode.player) {
      if (_song == null) SongLibrary.listenable.addListener(_onLibraryChanged);
      _song = song;
      _signal.notify();
    }
    services.shell.openSection(sectionId);
  }

  /// Forgets the chosen song, so the section follows the playing song.
  static void clear() {
    if (_song == null) return;
    _song = null;
    SongLibrary.listenable.removeListener(_onLibraryChanged);
    _signal.notify();
  }

  static void _onLibraryChanged() {
    final song = _song;
    if (song != null && !identical(SongLibrary.getSong(song.uid), song)) {
      clear();
    }
  }
}
