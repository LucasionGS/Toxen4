import "package:flutter/foundation.dart";

import "../../toxen/playlist.dart";

/// The playlist page of the phone layout that is open.
@immutable
class PlaylistPageTarget {
  /// Targets [playlist], or the whole library ("All Tracks") for `null`.
  const PlaylistPageTarget(this.playlist);

  /// The playlist, or `null` for "All Tracks".
  final Playlist? playlist;
}

/// Which page the phone's Playlist section shows: the grid of playlists
/// (nothing open) or one playlist's songs.
///
/// Static so the parity screens and the tests can open a page before the
/// section exists, as `Playlists.active` is. The section closes the page
/// when it goes away, so a reopened Playlist tab starts on the grid.
abstract final class PhonePlaylistPages {
  /// The open page, or `null` while the grid shows.
  static final ValueNotifier<PlaylistPageTarget?> current = ValueNotifier(null);

  /// Opens the page of [playlist], or of the whole library for `null`.
  static void open(Playlist? playlist) =>
      current.value = PlaylistPageTarget(playlist);

  /// Goes back to the grid.
  static void close() => current.value = null;
}
