import "package:flutter/foundation.dart";

import "../music_player_controller.dart";
import "storyboard.dart";
import "storyboard_overlay.dart";

/// Runs the playing song's storyboard frame by frame (Toxen3
/// `StoryboardParser.onFrame`, `SB-03`).
///
/// Loads `song.paths.storyboard` when [MusicPlayerController.events]
/// reports a started song. Each frame the background scene calls [onFrame];
/// active components write their values into [overrides] (read by
/// `SettingsResolverContext.storyboard`, wired in `bootstrap.dart`) and
/// add draw commands to [overlays]. A seek resets the active events.
///
/// Extension point: a component is a `StoryboardComponent` (declared by P8
/// in `storyboard_component.dart`) listed in `storyboard_components.dart`.
class StoryboardRuntime extends ChangeNotifier {
  /// Creates the runtime for [player]. Call [init] once.
  StoryboardRuntime(this.player);

  /// The player whose songs this follows.
  final MusicPlayerController player;

  final Map<String, Object?> _overrides = {};
  final List<StoryboardOverlay> _overlays = [];
  Storyboard? _storyboard;

  /// The loaded storyboard, or null.
  Storyboard? get storyboard => _storyboard;

  /// Setting overrides of this frame, keyed like Toxen3's `Storyboard.data`
  /// (`visualizerColor`, `backgroundDim`, `background`…). Empty without a
  /// storyboard.
  Map<String, Object?> get overrides => _overrides;

  /// Draw commands of this frame, in event order.
  List<StoryboardOverlay> get overlays => _overlays;

  /// Starts following [player].
  void init() {
    // TODO(builder): P8 Storyboard. Listen to `player.events.started`.
  }

  /// Replaces the storyboard (tests, Phase 7 editor) and resets state.
  void setStoryboard(Storyboard? storyboard) {
    _storyboard = storyboard;
    _overrides.clear();
    _overlays.clear();
    notifyListeners();
  }

  /// Advances to [songTime]: runs active events, refreshes [overrides] and
  /// [overlays]. Skipped in low performance mode by the caller.
  void onFrame(Duration songTime) {
    // TODO(builder): P8 Storyboard. Detect seeks (time going back or
    // jumping) and reset active events.
  }

  /// Reloads the current song's storyboard (`SB-23`, Ctrl+Shift+S).
  Future<void> reload() async {
    // TODO(builder): P8 Storyboard.
  }
}
