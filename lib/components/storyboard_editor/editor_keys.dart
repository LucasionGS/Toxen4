import "package:material_ui/material_ui.dart";

import "storyboard_editor_session.dart";

/// One row of the shortcut sheet.
final class EditorShortcut {
  /// Creates a row.
  const EditorShortcut(this.keys, this.action);

  /// The keys or gesture as shown ("Ctrl+D", "Long-press clip").
  final String keys;

  /// What it does ("Duplicate").
  final String action;
}

/// The editor's keyboard. The entry widget's `Focus.onKeyEvent` calls it
/// before the app shortcuts, and it ignores keys while a text field has
/// focus.
///
/// | key | action |
/// |---|---|
/// | Space | play/pause |
/// | Del, Backspace | delete selection |
/// | Ctrl+C / X / V / D | copy / cut / paste at playhead / duplicate |
/// | Ctrl+A, Esc | select all, cancel drag or clear selection |
/// | Ctrl+Z, Ctrl+Shift+Z, Ctrl+Y | undo, redo |
/// | Ctrl+S | save |
/// | ← / → (Shift: beat, Alt: 1 ms) | nudge selection, or move the playhead by a step with nothing selected |
/// | Home / End | seek to the start / to the last event's end |
/// | + / − | zoom in / out |
/// | F | toggle follow playhead |
/// | T | tap tempo |
/// | Numpad 1-9 (by physical key) | corner pulses (`SB-27`) |
/// | ? | shortcut sheet |
///
/// [mouseShortcuts] and [touchShortcuts] are what the sheet lists. Keep
/// them in step with [handle].
final class EditorKeys {
  /// Creates the handler for [session]. [onShowShortcuts] opens the sheet.
  EditorKeys(this.session, {required this.onShowShortcuts});

  final StoryboardEditorSession session;
  final VoidCallback onShowShortcuts;

  /// The keyboard and mouse rows of the shortcut sheet.
  static const mouseShortcuts = <EditorShortcut>[
    // TODO(builder)
  ];

  /// The touch gesture rows of the shortcut sheet.
  static const touchShortcuts = <EditorShortcut>[
    // TODO(builder)
  ];

  /// Handles [event]. Returns `KeyEventResult.handled` when it was an
  /// editor key.
  KeyEventResult handle(KeyEvent event) {
    // TODO(builder): today's _EditorScreenState._onKey, extended
    return KeyEventResult.ignored;
  }
}
