import "dart:async";

import "package:flutter/foundation.dart";

import "../../theme/toxen_metrics.dart";
import "../../toxen/interaction_mode.dart";
import "../notifications/notify.dart";

/// UI state of the app shell: interaction mode, sidepanel and idle (Toxen3
/// `Toxen` statics, `Sidepanel` state, `app.tsx` inactivity timer).
///
/// Instance controller in `ToxenServices`. Shortcuts, the app bar, the
/// background and the mobile shell all drive the panel through this, never
/// through widget state. Section ids are `SidepanelSection.id`s.
class ShellController extends ChangeNotifier {
  /// Creates the controller and starts the idle timer.
  ShellController() {
    _idleTimer = Timer.periodic(_idleTick, (_) => _tickIdle());
  }

  /// Section shown at start and after leaving an editor mode.
  static const defaultSection = "songPanel";

  /// Section of the theme editor mode.
  static const themeEditorSection = "themeEditor";

  static const _idleTick = Duration(seconds: 1);
  static const _modeErrorDuration = Duration(seconds: 5);

  InteractionMode _mode = InteractionMode.player;
  bool _isPanelOpen = false; // closed at start (NAV-02)
  String _section = defaultSection;
  int _sectionGeneration = 0;
  final _scrollOffsets = <String, double>{};

  late final Timer _idleTimer;
  // Seconds until idle; -1 = idle already (`app.tsx:186-211`)
  int _idleCountdown = ToxenMetrics.idleTimeout.inSeconds;
  bool _isIdleDetectionEnabled = true;

  /// Whether the UI is idle (3 s without pointer movement, `NAV-15`).
  /// Separate so idle changes don't rebuild the whole shell.
  final isIdle = ValueNotifier<bool>(false);

  /// Ticks when a "show the playing track" or "focus search" request is
  /// made, for the song panel to act on (`KEY-01`, `KEY-02`).
  final requests = ValueNotifier<ShellRequest?>(null);

  /// What the loading screen shows, or `null` while it is hidden
  /// (`NAV-16`).
  final loading = ValueNotifier<ShellLoading?>(null);

  /// How far the desktop sidepanel is open, 0-1 along its slide curve, as
  /// the panel draws it in this frame. The desktop shell lays the music
  /// controls out beside it. Separate so the slide doesn't rebuild the shell.
  final panelOpenFraction = ValueNotifier<double>(0);

  /// The sidepanel's width while its edge is dragged; null = the saved
  /// `panelWidth`.
  final panelDragWidth = ValueNotifier<double?>(null);

  InteractionMode get mode => _mode;
  bool get isPanelOpen => _isPanelOpen;

  /// Whether the whole sidepanel is hidden: the storyboard and subtitle
  /// editor modes (`Sidepanel.tsx:88-91`).
  bool get isPanelHidden =>
      _mode == InteractionMode.storyboardEditor ||
      _mode == InteractionMode.subtitlesEditor;

  /// Id of the section shown in the panel.
  String get section => _section;

  /// Changes when [reloadSection] asks for the section to be rebuilt; the
  /// panel keys the section's content with it.
  int get sectionGeneration => _sectionGeneration;

  //#region Panel

  /// Opens [section] (opening the panel). Outside the player mode it is
  /// refused with the mode's error toast and the panel opens on the current
  /// section, as Toxen3 `Sidepanel.tsx:261-277`.
  ///
  /// With [closeIfActive] (the mobile tab bar), opening the section that is
  /// already open closes the panel instead.
  void openSection(String section, {bool closeIfActive = false}) {
    if (_mode != InteractionMode.player) {
      _sendModeError(_mode);
      _setPanelOpen(true);
      return;
    }
    if (closeIfActive && _isPanelOpen && _section == section) {
      _setPanelOpen(false);
      return;
    }
    if (_section == section && _isPanelOpen) return;
    _section = section;
    _isPanelOpen = true;
    notifyListeners();
  }

  /// Opens or closes the panel (Esc, `KEY-05`).
  void togglePanel() => _setPanelOpen(!_isPanelOpen);

  /// Opens the panel on the current section.
  void openPanel() => _setPanelOpen(true);

  /// Closes the panel.
  void closePanel() => _setPanelOpen(false);

  /// Rebuilds the open section from scratch, as after an import or a login
  /// (Toxen3 `Toxen.reloadSection`).
  void reloadSection() {
    _sectionGeneration++;
    notifyListeners();
  }

  /// The scroll offset [section] had when it was last shown, 0 at first
  /// (`NAV-09`).
  double scrollOffsetOf(String section) => _scrollOffsets[section] ?? 0;

  /// Remembers [offset] as [section]'s scroll offset. Doesn't notify.
  void rememberScrollOffset(String section, double offset) {
    _scrollOffsets[section] = offset;
  }

  void _setPanelOpen(bool open) {
    if (_isPanelOpen == open) return;
    _isPanelOpen = open;
    notifyListeners();
  }

  //#endregion

  //#region Modes

  /// Switches mode (`NAV-10`, Toxen3 `ToxenApp.setMode`): the player mode
  /// shows Music, the theme editor shows its section, the storyboard and
  /// subtitle editors hide the panel. Returns false, with the current
  /// mode's error toast, when another editor is open.
  bool setMode(InteractionMode mode) {
    if (mode != _mode &&
        mode != InteractionMode.player &&
        _mode != InteractionMode.player) {
      _sendModeError(_mode);
      return false;
    }
    _mode = mode;
    switch (mode) {
      case InteractionMode.player:
        _section = defaultSection;
      case InteractionMode.themeEditor:
        _section = themeEditorSection;
        _isPanelOpen = true;
      case InteractionMode.storyboardEditor:
      case InteractionMode.subtitlesEditor:
        break;
    }
    notifyListeners();
    return true;
  }

  /// Toxen3 `Toxen.sendModeError`: why [mode] blocks the action.
  void _sendModeError(InteractionMode mode) {
    final message = switch (mode) {
      InteractionMode.storyboardEditor =>
        "You are currently editing a storyboard. Please save or cancel your "
            "changes.",
      InteractionMode.subtitlesEditor =>
        "You are currently editing subtitles. Please save or cancel your "
            "changes.",
      InteractionMode.themeEditor =>
        "You are currently editing a theme. Please save or cancel your "
            "changes.",
      InteractionMode.player =>
        "You are not in player mode. Please switch to player mode to perform "
            "this action.",
    };
    Notify.error(message, expiresIn: _modeErrorDuration);
  }

  //#endregion

  //#region Idle

  /// Whether pointer inactivity makes the UI idle. On by default; the parity
  /// screenshots turn it off so the real-time timer can't change a capture.
  bool get isIdleDetectionEnabled => _isIdleDetectionEnabled;
  set isIdleDetectionEnabled(bool enabled) {
    _isIdleDetectionEnabled = enabled;
    _idleCountdown = ToxenMetrics.idleTimeout.inSeconds;
  }

  /// Marks pointer activity, resetting the idle timer.
  void markActive() {
    _idleCountdown = ToxenMetrics.idleTimeout.inSeconds;
    isIdle.value = false;
  }

  /// Makes the UI idle now, as after 3 s without pointer movement.
  void markIdle() {
    _idleCountdown = -1;
    isIdle.value = true;
  }

  void _tickIdle() {
    if (!_isIdleDetectionEnabled) return;
    if (_idleCountdown > 0) {
      _idleCountdown--;
    } else if (_idleCountdown == 0) {
      markIdle();
    }
  }

  //#endregion

  //#region Loading screen

  /// Shows the loading screen with [state].
  void showLoading(ShellLoading state) => loading.value = state;

  /// Shows library load progress: [done] of [total] song folders read. Fits
  /// `SongLibrary.load`'s `onProgress`.
  void showLibraryProgress(int done, int total) {
    showLoading(ShellLoading.library(done: done, total: total));
  }

  /// Hides the loading screen.
  void hideLoading() => loading.value = null;

  //#endregion

  /// Asks the song panel to do [request].
  void request(ShellRequest request) {
    requests.value = null;
    requests.value = request;
  }

  @override
  void dispose() {
    _idleTimer.cancel();
    isIdle.dispose();
    requests.dispose();
    loading.dispose();
    panelOpenFraction.dispose();
    panelDragWidth.dispose();
    super.dispose();
  }
}

/// One-off requests to a section.
enum ShellRequest {
  /// Focus the song search with its text selected (`KEY-01`).
  focusSearch,

  /// Scroll the song list to the playing song (`KEY-02`, `LIB-23`).
  showPlayingSong,
}

/// What the loading screen shows (Toxen3 `LoadingScreenController`
/// content): a message, optionally with progress and the pulsing logo.
@immutable
final class ShellLoading {
  /// Creates a loading state showing [message].
  const ShellLoading({
    required this.message,
    this.done,
    this.total,
    this.showLogo = false,
  });

  /// Library load progress: "Loading songs..." and [done]/[total]
  /// (`ToxenApp.tsx:531-552`).
  const ShellLoading.library({required int done, required int total})
    : this(message: "Loading songs...", done: done, total: total);

  /// A streamed or converted song getting ready: the pulsing logo and
  /// "Buffering..." (`MusicPlayerController.tsx:741-746`).
  const ShellLoading.buffering()
    : this(message: "Buffering...", showLogo: true);

  /// Text of the first line.
  final String message;

  /// Steps done; with [total], drawn as `done/total` and a progress bar.
  final int? done;

  /// Steps in all; `null` = no progress shown.
  final int? total;

  /// Whether the pulsing logo shows before [message].
  final bool showLogo;

  @override
  bool operator ==(Object other) =>
      other is ShellLoading &&
      other.message == message &&
      other.done == done &&
      other.total == total &&
      other.showLogo == showLogo;

  @override
  int get hashCode => Object.hash(message, done, total, showLogo);
}
