import "package:flutter/foundation.dart";

import "../music_player_controller.dart";
import "subtitle_track.dart";

/// The subtitles of the playing song and the cue showing now (Toxen3
/// `SubtitlesController.ts`, `SUB-05`, `SUB-06`).
///
/// Loads `song.paths.subtitles` through `song.storage` when
/// [MusicPlayerController.events] reports a started song, and clears on
/// a song without subtitles. The background scene calls [tick] once per
/// frame; [current] changes only when the cue does, so the overlay rebuilds
/// rarely.
class SubtitlesController extends ChangeNotifier {
  /// Creates the controller for [player]. Call [init] once.
  SubtitlesController(this.player);

  /// The player whose songs this follows.
  final MusicPlayerController player;

  /// The cue on screen, or null. Already offset by the song's
  /// `subtitleDelay`.
  final current = ValueNotifier<SubtitleCue?>(null);

  SubtitleTrack? _track;

  /// The loaded track, or null.
  SubtitleTrack? get track => _track;

  /// Starts following [player].
  void init() {
    // TODO(builder): P7 Subtitles. Listen to `player.events.started`.
  }

  /// Replaces the track, for the subtitle editor's live preview (Phase 7)
  /// and tests.
  void setTrack(SubtitleTrack? track) {
    _track = track;
    current.value = null;
    notifyListeners();
  }

  /// Updates [current] for [position] (binary search, `subtitleDelay`
  /// applied first).
  void tick(Duration position) {
    // TODO(builder): P7 Subtitles.
  }

  /// Reloads the current song's subtitles (after editing the song).
  Future<void> reload() async {
    // TODO(builder): P7 Subtitles.
  }

  @override
  void dispose() {
    current.dispose();
    super.dispose();
  }
}
