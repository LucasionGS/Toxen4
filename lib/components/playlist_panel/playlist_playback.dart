import "../../toxen/music_player_controller.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";

/// The songs of [playlist] that are loaded, in its order; the whole library
/// for `null` ("All Tracks").
List<Song> songsOfPlaylist(Playlist? playlist) => playlist == null
    ? SongLibrary.songs
    : Playlists.songsOf(playlist, SongLibrary.getSong);

/// Makes [playlist] (or the whole library for `null`) the one playback
/// stays in, then plays.
///
/// Next, Previous and shuffle choose from the active playlist, so playing
/// from a playlist page has to activate it, or the next song would come
/// from somewhere else. With [shuffle] the player's shuffle turns on and a
/// random song of the playlist starts; otherwise [start], or the first song,
/// plays.
Future<void> playFromPlaylist(
  MusicPlayerController player,
  Playlist? playlist, {
  Song? start,
  bool shuffle = false,
}) async {
  final songs = songsOfPlaylist(playlist);
  if (songs.isEmpty) return;
  Playlists.setActive(playlist);
  // A search made in the Music section would otherwise still narrow Next
  player.searchResults = null;
  if (shuffle) {
    player.shuffle = true;
    return player.playRandom();
  }
  return player.playSong(start ?? songs.first);
}
