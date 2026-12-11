import "dart:async";

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";

import "../../toxen/integrations/hue/hue_manager.dart";
import "../../toxen/interaction_mode.dart";
import "../../toxen/theme/themes.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/shell_controller.dart";
import "../shell/toxen_scope.dart";

/// One app-wide keyboard shortcut (Toxen3 `app.tsx` menu accelerators and
/// `toxen/Shortcuts.ts`, `KEY-*`).
///
/// `ShortcutsHost` (`shortcuts_host.dart`) turns [toxenShortcuts] into
/// Flutter `Shortcuts`/`Actions` above the shell. Keys typed into a text
/// field never trigger an [ignoresTextInput] shortcut (Space, Esc).
///
/// Extension point: a new shortcut is a [ToxenShortcut] in
/// [toxenShortcuts]. Editors (Phase 7) add their own `Shortcuts` in their
/// focus scope, which wins over these (Ctrl+S, `KEY-09`).
final class ToxenShortcut {
  /// Creates a shortcut.
  const ToxenShortcut({
    required this.id,
    required this.label,
    required this.activators,
    required this.run,
    this.isAvailable = _always,
    this.ignoresTextInput = false,
  });

  /// Parity row, `KEY-05`.
  final String id;

  /// Shown in the app menu (`NAV-12`): "Toggle Menu".
  final String label;

  /// Key combinations, Ctrl on Linux and Windows (Cmd on macOS added by the
  /// host).
  final List<SingleActivator> activators;

  /// Does the action.
  final void Function(ToxenServices services) run;

  /// Whether it exists on this platform (desktop-only ones, `KEY-14`).
  final bool Function(ToxenServices services) isAvailable;

  /// Whether a focused text field swallows it.
  final bool ignoresTextInput;

  static bool _always(ToxenServices services) => true;
}

/// Every Phase 4 shortcut: `KEY-01`, `02`, `05`-`12`, `14`, `15` and the
/// in-app media keys of `KEY-17`, plus Hue (`KEY-03`, `04`) where Hue
/// streams. `KEY-13` and `KEY-16` are dropped.
final List<ToxenShortcut> toxenShortcuts = [
  // Track list
  ToxenShortcut(
    id: "KEY-01",
    label: "Search the track list",
    activators: [const SingleActivator(LogicalKeyboardKey.keyF, control: true)],
    run: (services) =>
        _showSongPanel(services, request: ShellRequest.focusSearch),
  ),
  ToxenShortcut(
    id: "KEY-02",
    label: "Scroll to the playing track",
    activators: [
      const SingleActivator(
        LogicalKeyboardKey.keyF,
        control: true,
        shift: true,
      ),
    ],
    run: (services) =>
        _showSongPanel(services, request: ShellRequest.showPlayingSong),
  ),

  // Philips Hue
  ToxenShortcut(
    id: "KEY-03",
    label: "Toggle Philips Hue sync",
    activators: [const SingleActivator(LogicalKeyboardKey.keyH, control: true)],
    isAvailable: _hasHue,
    run: (services) {
      final hue = HueManager.instance;
      if (hue == null) return;
      Notify.log(
        "Hue sync ${hue.toggleSync() ? "enabled" : "disabled"}",
        expiresIn: const Duration(seconds: 2),
      );
    },
  ),
  ToxenShortcut(
    id: "KEY-04-up",
    label: "Hue brightness +10%",
    activators: [
      const SingleActivator(
        LogicalKeyboardKey.arrowUp,
        control: true,
        shift: true,
      ),
    ],
    isAvailable: _hasHue,
    run: (services) => _nudgeHueBrightness(10),
  ),
  ToxenShortcut(
    id: "KEY-04-down",
    label: "Hue brightness -10%",
    activators: [
      const SingleActivator(
        LogicalKeyboardKey.arrowDown,
        control: true,
        shift: true,
      ),
    ],
    isAvailable: _hasHue,
    run: (services) => _nudgeHueBrightness(-10),
  ),

  // Application menu
  ToxenShortcut(
    id: "KEY-05",
    label: "Toggle Menu",
    activators: [const SingleActivator(LogicalKeyboardKey.escape)],
    ignoresTextInput: true,
    isAvailable: _hasPhysicalKeyboardPlatform,
    run: (services) {
      services.shell.togglePanel();
      _dropFocus();
    },
  ),
  ToxenShortcut(
    id: "KEY-07",
    label: "Open Music",
    activators: [const SingleActivator(LogicalKeyboardKey.keyM, control: true)],
    isAvailable: _isDesktop,
    run: (services) => _openSection(services, "songPanel"),
  ),
  ToxenShortcut(
    id: "KEY-08",
    label: "Open Playlists",
    activators: [const SingleActivator(LogicalKeyboardKey.keyP, control: true)],
    isAvailable: _isDesktop,
    run: (services) => _openSection(services, "playlist"),
  ),
  ToxenShortcut(
    id: "KEY-09",
    label: "Open Settings",
    activators: [const SingleActivator(LogicalKeyboardKey.keyS, control: true)],
    isAvailable: _isDesktop,
    run: (services) => _openSection(services, "settings"),
  ),
  ToxenShortcut(
    id: "KEY-10",
    label: "Edit current song",
    activators: [const SingleActivator(LogicalKeyboardKey.keyE, control: true)],
    isAvailable: _isDesktop,
    run: _editCurrentSong,
  ),
  ToxenShortcut(
    id: "KEY-06",
    label: "Toggle pause",
    activators: [const SingleActivator(LogicalKeyboardKey.space)],
    ignoresTextInput: true,
    isAvailable: _hasPhysicalKeyboardPlatform,
    run: (services) => unawaited(services.player.toggle()),
  ),
  ToxenShortcut(
    id: "KEY-11",
    label: "Reload Theme",
    activators: [
      const SingleActivator(
        LogicalKeyboardKey.keyT,
        control: true,
        shift: true,
      ),
    ],
    isAvailable: _isDesktop,
    run: (services) => _reload(
      what: "Themes",
      reload: () => Themes.load(services.platform.appData),
    ),
  ),
  ToxenShortcut(
    id: "KEY-12",
    label: "Reload Storyboard",
    activators: [
      const SingleActivator(
        LogicalKeyboardKey.keyS,
        control: true,
        shift: true,
      ),
    ],
    isAvailable: _isDesktop,
    run: (services) =>
        _reload(what: "Storyboard", reload: services.storyboard.reload),
  ),

  // Window
  ToxenShortcut(
    id: "KEY-14",
    label: "Full screen",
    activators: [const SingleActivator(LogicalKeyboardKey.f11)],
    isAvailable: _hasWindow,
    run: (services) => unawaited(services.platform.window.toggleFullscreen()),
  ),
  ToxenShortcut(
    id: "KEY-15",
    label: "Toggle Miniplayer",
    activators: [const SingleActivator(LogicalKeyboardKey.f11, control: true)],
    isAvailable: _hasWindow,
    run: (services) => unawaited(services.platform.window.toggleMiniplayer()),
  ),

  // Media keys while the window is focused
  ToxenShortcut(
    id: "KEY-17-play-pause",
    label: "Play or pause",
    activators: [const SingleActivator(LogicalKeyboardKey.mediaPlayPause)],
    run: (services) => unawaited(services.player.toggle()),
  ),
  ToxenShortcut(
    id: "KEY-17-next",
    label: "Next song",
    activators: [const SingleActivator(LogicalKeyboardKey.mediaTrackNext)],
    run: (services) => unawaited(services.player.playNext()),
  ),
  ToxenShortcut(
    id: "KEY-17-previous",
    label: "Previous song",
    activators: [const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious)],
    run: (services) => unawaited(services.player.playPrev()),
  ),

  // Live pads
  ToxenShortcut(
    id: "LIVE-01",
    label: "Toggle Live pads",
    activators: [const SingleActivator(LogicalKeyboardKey.keyL, control: true)],
    isAvailable: (services) =>
        services.shell.mode == InteractionMode.player &&
        !services.platform.window.isMiniplayer,
    run: (services) => services.livePads.toggle(),
  ),
];

/// The registry entry with [id], or `null`.
ToxenShortcut? toxenShortcutById(String id) {
  for (final shortcut in toxenShortcuts) {
    if (shortcut.id == id) return shortcut;
  }
  return null;
}

bool _isDesktop(ToxenServices services) => services.platform.isDesktop;

/// Whether this platform streams to Hue (no web, as in Toxen3).
bool _hasHue(ToxenServices services) => HueManager.instance != null;

void _nudgeHueBrightness(double delta) {
  final brightness = HueManager.instance?.nudgeBrightness(delta);
  if (brightness == null) return;
  Notify.log(
    "Hue brightness: $brightness%",
    expiresIn: const Duration(milliseconds: 1500),
  );
}

// Esc and Space exist where a keyboard is the main input (B-15 adds web)
bool _hasPhysicalKeyboardPlatform(ToxenServices services) =>
    services.platform.isDesktop || services.platform.isWeb;

bool _hasWindow(ToxenServices services) => services.platform.window.isAvailable;

/// Takes focus off a text field or button, as Toxen3 blurs the active
/// element after a menu shortcut.
void _dropFocus() => FocusManager.instance.primaryFocus?.unfocus();

/// Opens [section] when the player is in its normal mode (`NAV-10`).
void _openSection(ToxenServices services, String section) {
  if (services.shell.mode != InteractionMode.player) return;
  services.shell.openSection(section);
  _dropFocus();
}

/// Opens the track list, then asks it to act once it is on screen
/// (`KEY-01`, `KEY-02`).
void _showSongPanel(ToxenServices services, {required ShellRequest request}) {
  if (services.shell.mode != InteractionMode.player) return;
  services.shell.openSection("songPanel");
  // A section that wasn't open mounts on the next frame
  WidgetsBinding.instance
    ..addPostFrameCallback((_) => services.shell.request(request))
    ..ensureVisualUpdate();
}

void _editCurrentSong(ToxenServices services) {
  if (services.shell.mode != InteractionMode.player) return;
  if (services.player.current == null) {
    Notify.warn("No song is playing. Play a song to edit it.");
    return;
  }
  _openSection(services, "editSong");
}

/// Runs [reload] and tells the user, as Toxen3's "reloaded" toast does
/// (`expiresIn: 1000`).
void _reload({required String what, required Future<void> Function() reload}) {
  unawaited(() async {
    try {
      await reload();
      Notify.log("$what reloaded", expiresIn: const Duration(seconds: 1));
    } on Exception catch (error) {
      final reason = error is ToxenException ? error.message : "$error";
      Notify.error("Couldn't reload ${what.toLowerCase()}: $reason");
    }
  }());
}
