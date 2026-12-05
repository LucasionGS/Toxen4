import "package:flutter/foundation.dart";

import "../../toxen/music_player_controller.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/subtitles/subtitle_track.dart";
import "../../toxen/subtitles/subtitles_controller.dart";

/// What `SubtitleEditorController` needs from the rest of the app: the
/// playhead, the running subtitles and the song's info file.
///
/// Separate from the controller so the editing logic runs without a player.
abstract interface class SubtitleEditorHost {
  /// The playback position of the song being edited, read when asked.
  Duration get position;

  /// Whether the song is playing, not paused.
  bool get isPlaying;

  /// Notifies a few times a second while the position moves, for widgets
  /// that show the playing cue. Per-frame drawing reads [position] instead.
  Listenable get positionChanges;

  /// Moves playback to [target], clamped to the song.
  Future<void> seek(Duration target);

  /// Pauses playback, as dragging on the timeline does.
  Future<void> pause();

  /// Shows [track] as the running subtitles (`SUB-15`).
  void showTrack(SubtitleTrack track);

  /// Loads the song's subtitle file again, replacing what [showTrack] showed.
  Future<void> reloadSubtitles();

  /// Plays at normal speed again, after the editor slowed playback down.
  void resetPlaybackRate();

  /// Writes [song]'s `info.json`.
  Future<void> saveSong(Song song);
}

/// The [SubtitleEditorHost] of the running app: the music player and the
/// subtitles controller.
class PlayerSubtitleEditorHost implements SubtitleEditorHost {
  /// Creates the host for [player] and [subtitles].
  PlayerSubtitleEditorHost({required this.player, required this.subtitles});

  /// The player of the edited song.
  final MusicPlayerController player;

  /// The subtitles the preview replaces.
  final SubtitlesController subtitles;

  @override
  Duration get position => player.engine.position;

  @override
  bool get isPlaying => player.isPlaying;

  @override
  Listenable get positionChanges => player.position;

  @override
  Future<void> seek(Duration target) {
    final length = player.duration;
    var clamped = target.isNegative ? Duration.zero : target;
    if (length > Duration.zero && clamped > length) clamped = length;
    return player.seek(clamped);
  }

  @override
  Future<void> pause() => player.pause();

  @override
  void showTrack(SubtitleTrack track) => subtitles.setTrack(track);

  @override
  Future<void> reloadSubtitles() => subtitles.reload();

  @override
  void resetPlaybackRate() => player.playbackRate = 1;

  @override
  Future<void> saveSong(Song song) => SongLibrary.saveSong(song);
}
