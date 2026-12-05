import "dart:async";
import "dart:ui";

import "package:flutter/foundation.dart";
import "package:window_manager/window_manager.dart";

import "../settings.dart";
import "../toxen_exception.dart";
import "window_controller.dart";

/// [WindowController] for Linux, Windows and macOS over `window_manager`'s
/// native `Window` API (Toxen3 `ToxenApp.toggleFullscreen`,
/// `toggleMiniplayer` and the resize saving in `app.tsx`).
///
/// The state flags ([isFullscreen], [isMiniplayer], [isMaximized]) are kept
/// by this class, so the UI follows them even before [init] ran or when the
/// native window can't be reached: parity runs and tests use the controller
/// this way and no native call is made. [init] is the only place that loads
/// the native library, and a failure there is logged and leaves the
/// controller logical-only.
final class DesktopWindowController extends ChangeNotifier
    implements WindowController {
  /// Creates the controller. It doesn't touch the native window until
  /// [init] runs.
  DesktopWindowController();

  /// Size of the mini-player (`NAV-14`): 300 px wide, 16:9.
  static const miniplayerSize = Size(300, 168);

  /// Size of the window when no size is restored.
  static const defaultSize = Size(1280, 768);

  /// Quiet time after the last resize before the size is saved.
  static const sizeSaveDelay = Duration(seconds: 1);

  /// Time the window manager gets to apply an un-maximize or a fullscreen
  /// change before the next geometry call.
  static const _settleDelay = Duration(milliseconds: 100);

  Window? _window;
  ListenerId? _listenerId;
  Timer? _saveTimer;

  bool _isFullscreen = false;
  bool _isMiniplayer = false;
  bool _isMaximized = false;
  bool _isHidden = false;

  // What the mini-player replaced, put back when it ends
  Rect? _boundsBeforeMiniplayer;
  Size? _minimumSizeBeforeMiniplayer;
  bool _wasMaximizedBeforeMiniplayer = false;

  @override
  bool get isAvailable => true;

  @override
  bool get isFullscreen => _isFullscreen;

  @override
  bool get isMiniplayer => _isMiniplayer;

  @override
  bool get isMaximized => _isMaximized;

  @override
  Future<void> init() async {
    if (_window != null) return;
    try {
      final window = WindowManager.instance.getCurrent();
      if (window == null) {
        debugPrint(
          "The native window isn't available, so the window buttons "
          "do nothing.",
        );
        return;
      }
      window.setFrameless(true);
      _applyStartSize(window);
      _listenerId = window.addListener(_onWindowEvent);
      _window = window;
      _syncState(window);
    } on Object catch (error) {
      debugPrint(
        "Toxen couldn't set up the window ($error). The window "
        "buttons do nothing.",
      );
    }
  }

  /// Restores the saved size (`SET-11`), or opens at the default size.
  void _applyStartSize(Window window) {
    final width = Settings.get(SettingKeys.windowWidth);
    final height = Settings.get(SettingKeys.windowHeight);
    if (Settings.get(SettingKeys.restoreWindowSize) &&
        width != null &&
        height != null &&
        width > 0 &&
        height > 0) {
      window.setSize(Size(width, height).toNative(), false);
      return;
    }
    window.setSize(defaultSize.toNative(), false);
    window.center();
  }

  void _onWindowEvent(WindowEvent event) {
    switch (event) {
      case WindowMaximizedEvent() ||
          WindowRestoredEvent() ||
          WindowEnteredFullScreenEvent() ||
          WindowExitedFullScreenEvent():
        final window = _window;
        if (window != null) _syncState(window);
      case WindowResizedEvent():
        _saveTimer?.cancel();
        _saveTimer = Timer(sizeSaveDelay, () => unawaited(saveSize()));
      default:
        break;
    }
  }

  /// Reads the maximized and fullscreen state the user may have changed
  /// through the window manager.
  void _syncState(Window window) {
    final maximized = !_isMiniplayer && window.isMaximized;
    final fullscreen = window.isFullScreen;
    if (maximized == _isMaximized && fullscreen == _isFullscreen) return;
    _isMaximized = maximized;
    _isFullscreen = fullscreen;
    notifyListeners();
  }

  @override
  bool get isVisible => !_isHidden;

  @override
  Future<void> toggleVisibility() async {
    final window = _window;
    if (window == null) return;
    if (_isHidden) {
      window.show();
      if (window.isMinimized) window.restore();
      window.focus();
    } else {
      window.hide();
    }
    _isHidden = !_isHidden;
    notifyListeners();
  }

  @override
  Future<void> minimize() async => _window?.minimize();

  @override
  Future<void> toggleMaximize() async {
    if (_isMiniplayer || _isFullscreen) return;
    final window = _window;
    if (_isMaximized) {
      window?.unmaximize();
    } else {
      window?.maximize();
    }
    _isMaximized = !_isMaximized;
    notifyListeners();
  }

  @override
  Future<void> close() async {
    await saveSize();
    _window?.close();
  }

  @override
  Future<void> toggleFullscreen() async {
    final enter = !_isFullscreen;
    if (enter && _isMiniplayer) await toggleMiniplayer();
    _isFullscreen = enter;
    _window?.isFullScreen = enter;
    notifyListeners();
  }

  @override
  Future<void> toggleMiniplayer() async {
    final enter = !_isMiniplayer;
    if (enter && _isFullscreen) {
      _isFullscreen = false;
      _window?.isFullScreen = false;
      if (_window != null) await Future<void>.delayed(_settleDelay);
    }
    final window = _window;
    if (window == null) {
      _isMiniplayer = enter;
      notifyListeners();
      return;
    }
    if (enter) {
      await _enterMiniplayer(window);
    } else {
      await _leaveMiniplayer(window);
    }
    notifyListeners();
  }

  Future<void> _enterMiniplayer(Window window) async {
    _wasMaximizedBeforeMiniplayer = window.isMaximized;
    if (_wasMaximizedBeforeMiniplayer) {
      window.unmaximize();
      await Future<void>.delayed(_settleDelay);
    }
    _boundsBeforeMiniplayer = window.bounds.toRect();
    _minimumSizeBeforeMiniplayer = window.minimumSize.toSize();
    _isMiniplayer = true;
    _isMaximized = false;

    window.isMaximizable = false;
    window.isAlwaysOnTop = true;
    window.minimumSize = miniplayerSize.toNative();
    window.setSize(miniplayerSize.toNative(), false);
    final corner = _miniplayerCorner();
    if (corner != null) window.position = corner.toNative();
  }

  Future<void> _leaveMiniplayer(Window window) async {
    _isMiniplayer = false;
    window.isAlwaysOnTop = false;
    window.isMaximizable = true;
    final minimum = _minimumSizeBeforeMiniplayer;
    if (minimum != null) window.minimumSize = minimum.toNative();
    final bounds = _boundsBeforeMiniplayer;
    if (bounds != null) window.bounds = bounds.toNative();
    if (_wasMaximizedBeforeMiniplayer) {
      _wasMaximizedBeforeMiniplayer = false;
      await Future<void>.delayed(_settleDelay);
      window.maximize();
      _isMaximized = true;
    }
  }

  /// Top-left of the mini-player in the bottom-right corner of the display
  /// the app is on, or `null` when the display isn't known.
  ///
  /// The corner is the display's, not its work area, as the display's work
  /// area isn't part of `window_manager`'s API; a taskbar can cover part of
  /// the mini-player.
  Offset? _miniplayerCorner() {
    final display = PlatformDispatcher.instance.views.firstOrNull?.display;
    if (display == null) return null;
    final size = display.size / display.devicePixelRatio;
    return Offset(
      size.width - miniplayerSize.width,
      size.height - miniplayerSize.height,
    );
  }

  @override
  Future<void> startDragging() async => _window?.startDragging();

  @override
  Future<void> saveSize() async {
    _saveTimer?.cancel();
    final window = _window;
    if (window == null || !Settings.isLoaded) return;
    if (!Settings.get(SettingKeys.restoreWindowSize)) return;
    if (_isFullscreen || _isMiniplayer || _isMaximized) return;
    final size = window.size.toSize();
    if (size.width <= 0 || size.height <= 0) return;
    Settings.set(SettingKeys.windowWidth, size.width);
    Settings.set(SettingKeys.windowHeight, size.height);
    try {
      await Settings.save();
    } on SettingsException catch (error) {
      debugPrint(error.message);
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    final id = _listenerId;
    if (id != null) _window?.removeListener(id);
    super.dispose();
  }
}
