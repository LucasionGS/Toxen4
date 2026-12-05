import "dart:async";

import "media_session_bridge.dart";
import "platform/tray.dart";
import "platform/window_controller.dart";

/// Puts Toxen in the system tray (`DSK-23`, PLAN P-12): show/hide, play/pause,
/// next, previous and quit. The labels follow the player and the window.
final class TrayBridge {
  /// Creates the bridge. Nothing shows until [start].
  TrayBridge({required this.tray, required this.player, required this.window});

  /// Menu item names, for [Tray.setLabel].
  static const showHideItem = "showHide";
  static const playPauseItem = "playPause";

  /// Text of the icon when no song plays.
  static const appName = "Toxen";

  /// The tray icon.
  final Tray tray;

  /// The player the menu controls.
  final MediaSessionPlayer player;

  /// The window the menu shows and hides.
  final WindowController window;

  bool _isStarted = false;
  bool? _shownPlaying;
  bool? _shownVisible;
  String? _shownTooltip;

  /// Shows the icon. Returns whether it was created; without a tray it does
  /// nothing.
  bool start() {
    if (_isStarted || !tray.isAvailable) return _isStarted;
    _shownPlaying = player.isPlaying;
    _shownVisible = window.isVisible;
    _shownTooltip = _tooltip();
    final shown = tray.show(
      tooltip: _shownTooltip!,
      items: [
        TrayMenuItem(showHideItem, _showHideLabel(), _toggleWindow),
        const TrayMenuItem.separator(),
        TrayMenuItem(playPauseItem, _playPauseLabel(), _send(player.toggle)),
        TrayMenuItem("next", "Next", _send(player.playNext)),
        TrayMenuItem("previous", "Previous", _send(player.playPrev)),
        const TrayMenuItem.separator(),
        TrayMenuItem("quit", "Quit", _send(window.close)),
      ],
      onActivate: _toggleWindow,
    );
    if (!shown) return false;
    _isStarted = true;
    player.addListener(_refresh);
    return true;
  }

  /// Removes the icon and stops following the player.
  void dispose() {
    if (!_isStarted) return;
    _isStarted = false;
    player.removeListener(_refresh);
    tray.dispose();
  }

  void Function() _send(Future<void> Function() action) =>
      () => unawaited(action());

  void _toggleWindow() {
    unawaited(window.toggleVisibility().then((_) => _refresh()));
  }

  String _showHideLabel() => window.isVisible ? "Hide Toxen" : "Show Toxen";

  String _playPauseLabel() => player.isPlaying ? "Pause" : "Play";

  String _tooltip() => player.current?.displayName ?? appName;

  /// Updates the labels and tooltip that changed.
  void _refresh() {
    if (!_isStarted) return;
    final playing = player.isPlaying;
    if (playing != _shownPlaying) {
      _shownPlaying = playing;
      tray.setLabel(playPauseItem, _playPauseLabel());
    }
    final visible = window.isVisible;
    if (visible != _shownVisible) {
      _shownVisible = visible;
      tray.setLabel(showHideItem, _showHideLabel());
    }
    final tooltip = _tooltip();
    if (tooltip != _shownTooltip) {
      _shownTooltip = tooltip;
      tray.setTooltip(tooltip);
    }
  }
}
