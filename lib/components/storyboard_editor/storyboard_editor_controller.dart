import "dart:async";

import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";

import "../../toxen/analysis/song_analyzer.dart";
import "../../toxen/interaction_mode.dart";
import "../../toxen/song.dart";
import "../shell/toxen_scope.dart";
import "storyboard_editor_host.dart";
import "storyboard_editor_session.dart";
import "waveform/waveform_source_factory.dart";

/// Wires one storyboard editor into the app (Toxen3 `setMode(
/// "StoryboardEditor")`; `SB-24`): the shell mode, the player's editor
/// lock, the song's playback and the runtime reload on leaving.
///
/// It holds no editing logic. The [session] has that, over a
/// [PlayerStoryboardEditorHost], and the layouts take the session. [open]
/// makes one, plays the song, loads its storyboard and shows the editor, and
/// [close] puts everything back.
class StoryboardEditorController {
  StoryboardEditorController._(this.services, this.song, SongAnalyzer? analyzer)
    : host = PlayerStoryboardEditorHost(services, song) {
    session = StoryboardEditorSession(
      host: host,
      waveform: createWaveformSource(
        mediaTools: services.platform.mediaTools,
        appData: services.platform.appData,
      ),
      analyzer: analyzer ?? SongAnalyzer(services.platform.songPcm),
    );
  }

  /// The editor that is open, or null. The shell shows the editor while set.
  static final active = ValueNotifier<StoryboardEditorController?>(null);

  final ToxenServices services;

  /// The song whose storyboard is edited (Toxen3 `Toxen.editingSong`).
  final Song song;

  /// The player, runtime and files, as the editor sees them.
  final PlayerStoryboardEditorHost host;

  /// The editor's state and the work per frame.
  late final StoryboardEditorSession session;

  bool _isClosed = false;

  /// Enters the editor mode for [song]: hides the sidepanel, plays the song
  /// and loads its storyboard without validation, so half-written files
  /// open. Does nothing when another editor is open (the shell shows why).
  ///
  /// [analyzer] replaces the one over the platform's decoder, which the
  /// parity screens use to analyse a synthesised song.
  static Future<void> open(
    ToxenServices services,
    Song song, {
    SongAnalyzer? analyzer,
  }) async {
    if (active.value != null) return;
    if (!services.shell.setMode(InteractionMode.storyboardEditor)) return;
    services.player.editorLock = (
      song: song,
      // Toxen3 `CURRENTLY_EDITING_SONG`
      message:
          "You are currently editing a song. Please save or cancel your "
          "changes.",
    );
    final controller = StoryboardEditorController._(services, song, analyzer);
    active.value = controller;
    await services.player.playSong(song);
    await controller.session.load();
  }

  /// Leaves the editor: resets the playback speed, goes back to the player
  /// mode and reloads the storyboard from its file, so unsaved edits stop
  /// playing. The entry widget asks about unsaved changes before calling
  /// this.
  void close() {
    if (_isClosed) return;
    _isClosed = true;
    if (identical(active.value, this)) active.value = null;
    services.player.playbackRate = 1;
    services.player.editorLock = null;
    services.shell.setMode(InteractionMode.player);
    unawaited(services.storyboard.reload());
    // The editor's ticker still runs until the screen is gone, so the
    // session outlives the frame that removes it
    SchedulerBinding.instance.addPostFrameCallback((_) => session.dispose());
  }
}
