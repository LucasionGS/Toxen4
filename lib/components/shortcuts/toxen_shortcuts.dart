import "package:flutter/widgets.dart";

import "../shell/toxen_scope.dart";

/// One app-wide keyboard shortcut (Toxen3 `app.tsx` menu accelerators and
/// `toxen/Shortcuts.ts`, `KEY-*`).
///
/// `ShortcutsHost` (P6, `shortcuts_host.dart`) turns [toxenShortcuts] into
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
/// in-app media keys of `KEY-17`. Hue (`KEY-03`, `04`) joins in Phase 7;
/// `KEY-13` and `KEY-16` are dropped.
final List<ToxenShortcut> toxenShortcuts = [
  // TODO(builder): P6 Window & shortcuts. One entry per row, actions
  // through `services.shell`, `services.player`, `services.platform.window`,
  // `Themes.load`, `services.storyboard.reload`.
];
