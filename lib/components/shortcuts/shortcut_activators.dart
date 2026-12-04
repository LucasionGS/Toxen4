import "package:flutter/services.dart";
import "package:flutter/widgets.dart";

import "toxen_shortcuts.dart";

/// Turns a registry [activator] into the one the platform uses: Ctrl becomes
/// Cmd on macOS (`isMac`), and held keys don't repeat the action.
SingleActivator platformActivator(
  SingleActivator activator, {
  required bool isMac,
}) {
  return SingleActivator(
    activator.trigger,
    control: activator.control && !isMac,
    meta: activator.meta || (activator.control && isMac),
    shift: activator.shift,
    alt: activator.alt,
    includeRepeats: false,
  );
}

/// The text shown for [activator] in the app menu (`NAV-12`): `Ctrl+Shift+T`,
/// `Esc`, `Space`, `F11`. On macOS Ctrl reads `Cmd`.
String activatorLabel(SingleActivator activator, {required bool isMac}) {
  final platform = platformActivator(activator, isMac: isMac);
  final key = platform.trigger;
  final String keyName;
  if (key == LogicalKeyboardKey.escape) {
    keyName = "Esc";
  } else if (key == LogicalKeyboardKey.space) {
    keyName = "Space";
  } else {
    keyName = key.keyLabel.isEmpty ? key.debugName ?? "?" : key.keyLabel;
  }
  return [
    if (platform.control) "Ctrl",
    if (platform.meta) isMac ? "Cmd" : "Meta",
    if (platform.alt) "Alt",
    if (platform.shift) "Shift",
    keyName,
  ].join("+");
}

/// The label of the first activator of [shortcut], for a menu row.
String shortcutLabelText(ToxenShortcut shortcut, {required bool isMac}) =>
    activatorLabel(shortcut.activators.first, isMac: isMac);

/// Pairs of shortcut ids that share a key combination, once Ctrl is mapped
/// for the platform. An empty list means every combination is unique.
///
/// Flutter matches modifiers exactly, so Ctrl+F and Ctrl+Shift+F don't
/// conflict; two entries with the same key and the same modifiers do.
List<(String, String)> findShortcutConflicts(
  Iterable<ToxenShortcut> shortcuts, {
  required bool isMac,
}) {
  final owners = <String, String>{};
  final conflicts = <(String, String)>[];
  for (final shortcut in shortcuts) {
    for (final activator in shortcut.activators) {
      final platform = platformActivator(activator, isMac: isMac);
      final signature = [
        platform.trigger.keyId,
        platform.control,
        platform.meta,
        platform.shift,
        platform.alt,
      ].join(":");
      final owner = owners[signature];
      if (owner != null && owner != shortcut.id) {
        conflicts.add((owner, shortcut.id));
      } else {
        owners[signature] = shortcut.id;
      }
    }
  }
  return conflicts;
}
