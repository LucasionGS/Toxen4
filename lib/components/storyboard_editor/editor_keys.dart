import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "model/editor_actions.dart";
import "model/editor_viewport.dart";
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
/// | Ctrl+A, Esc | select all; Esc cancels a drag, stops drawing a path, or clears the selection |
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
    // Playback
    EditorShortcut("Space", "Play / pause"),
    EditorShortcut(
      "← / →",
      "Nudge the selection by a grid step, or move the playhead",
    ),
    EditorShortcut("Shift + ← / →", "The same by one beat"),
    EditorShortcut("Alt + ← / →", "The same by 1 ms"),
    EditorShortcut("Home / End", "Go to the start / to the last event's end"),
    EditorShortcut("T", "Tap tempo"),
    EditorShortcut("Numpad 1-9", "Record corner pulses"),
    // Editing
    EditorShortcut("Delete", "Delete the selection"),
    EditorShortcut("Ctrl+C / X / V", "Copy / cut / paste at the playhead"),
    EditorShortcut("Ctrl+D", "Duplicate"),
    EditorShortcut("Ctrl+A", "Select all"),
    EditorShortcut(
      "Esc",
      "Cancel a drag, stop drawing a path, or clear the selection",
    ),
    EditorShortcut("Ctrl+Z", "Undo"),
    EditorShortcut("Ctrl+Shift+Z / Ctrl+Y", "Redo"),
    EditorShortcut("Ctrl+S", "Save"),
    // View
    EditorShortcut("+ / −", "Zoom in / out"),
    EditorShortcut("F", "Follow the playhead"),
    EditorShortcut("?", "Show this list"),
    // Mouse
    EditorShortcut("Click", "Select a clip"),
    EditorShortcut("Shift / Ctrl + click", "Add to the selection"),
    EditorShortcut("Drag empty space", "Select with a box"),
    EditorShortcut("Drag a clip", "Move it"),
    EditorShortcut("Drag a clip's edge", "Resize it"),
    EditorShortcut("Alt + drag", "Duplicate while dragging"),
    EditorShortcut("Hold Shift while dragging", "Skip snapping"),
    EditorShortcut("Double-click a lane", "Add an event there"),
    EditorShortcut("Right-click", "Menu"),
    EditorShortcut("Click the ruler", "Move the playhead"),
    EditorShortcut("Wheel", "Scroll the timeline"),
    EditorShortcut("Ctrl + wheel", "Zoom at the pointer"),
    EditorShortcut("Shift + wheel", "Scroll the lanes"),
  ];

  /// The touch gesture rows of the shortcut sheet.
  static const touchShortcuts = <EditorShortcut>[
    EditorShortcut("Tap a clip", "Select it and open the inspector"),
    EditorShortcut("Tap empty space", "Clear the selection"),
    EditorShortcut("Drag empty space", "Scroll the timeline"),
    EditorShortcut("Pinch", "Zoom"),
    EditorShortcut("Long-press a clip, then drag", "Pick it up and move it"),
    EditorShortcut("Drag a selected clip's handle", "Resize it"),
    EditorShortcut("Long-press empty space", "Add or paste here"),
    EditorShortcut("Tap or drag the ruler", "Move the playhead"),
    EditorShortcut("+ button", "Add an event at the playhead"),
  ];

  // Numpad keys by position, as Toxen3 reads `e.code`, so Num Lock off works
  static final _numpad = {
    PhysicalKeyboardKey.numpad1: 1,
    PhysicalKeyboardKey.numpad2: 2,
    PhysicalKeyboardKey.numpad3: 3,
    PhysicalKeyboardKey.numpad4: 4,
    PhysicalKeyboardKey.numpad5: 5,
    PhysicalKeyboardKey.numpad6: 6,
    PhysicalKeyboardKey.numpad7: 7,
    PhysicalKeyboardKey.numpad8: 8,
    PhysicalKeyboardKey.numpad9: 9,
  };

  /// Whether a text field has the focus, so typing isn't an editor key.
  static bool get isTyping {
    final context = FocusManager.instance.primaryFocus?.context;
    return context?.findAncestorStateOfType<EditableTextState>() != null;
  }

  /// Handles [event]. Returns `KeyEventResult.handled` when it was an
  /// editor key.
  KeyEventResult handle(KeyEvent event) {
    if (isTyping) return KeyEventResult.ignored;
    final digit = _numpad[event.physicalKey];
    if (digit != null) {
      if (event is KeyUpEvent) {
        session.numpadUp(digit);
      } else {
        session.numpadDown(digit);
      }
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final isCtrl = keyboard.isControlPressed || keyboard.isMetaPressed;
    final isShift = keyboard.isShiftPressed;
    final isAlt = keyboard.isAltPressed;
    final isRepeat = event is KeyRepeatEvent;
    final state = session.state;
    final host = session.host;
    final key = event.logicalKey;
    if (isCtrl) {
      switch (key) {
        case LogicalKeyboardKey.keyC:
          state.copySelection();
        case LogicalKeyboardKey.keyX:
          state.cutSelection();
        case LogicalKeyboardKey.keyV:
          state.pasteAt(host.position);
        case LogicalKeyboardKey.keyD:
          if (!isRepeat) state.duplicateSelection();
        case LogicalKeyboardKey.keyA:
          state.selectAll();
        case LogicalKeyboardKey.keyZ:
          isShift ? state.redo() : state.undo();
        case LogicalKeyboardKey.keyY:
          state.redo();
        case LogicalKeyboardKey.keyS:
          if (!isRepeat) unawaited(session.save());
        default:
          return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    switch (key) {
      case LogicalKeyboardKey.space:
        if (!isRepeat) unawaited(session.togglePlay());
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace:
        state.deleteSelection();
      case LogicalKeyboardKey.escape:
        if (state.isGestureActive) {
          state.cancelGesture();
        } else if (state.drawingPath != null) {
          state.setDrawingPath(null);
        } else {
          state.clearSelection();
        }
      case LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowRight:
        final steps = key == LogicalKeyboardKey.arrowLeft ? -1 : 1;
        final unit = isAlt
            ? NudgeUnit.millisecond
            : isShift
            ? NudgeUnit.beat
            : NudgeUnit.step;
        if (state.selection.isEmpty) {
          _movePlayhead(steps, unit);
        } else {
          state.nudgeSelection(steps, unit: unit);
        }
      case LogicalKeyboardKey.home:
        unawaited(session.seek(Duration.zero));
      case LogicalKeyboardKey.end:
        final end = state.document.end;
        unawaited(session.seek(end > Duration.zero ? end : host.duration));
      case LogicalKeyboardKey.equal || LogicalKeyboardKey.numpadAdd:
        state.viewport.zoomBy(1 / EditorViewport.zoomStep);
      case LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract:
        state.viewport.zoomBy(EditorViewport.zoomStep);
      case LogicalKeyboardKey.keyF:
        if (!isRepeat) {
          state.viewport.isFollowing = !state.viewport.isFollowing;
        }
      case LogicalKeyboardKey.keyT:
        if (!isRepeat) session.tempo.tap();
      default:
        if (event.character == "?") {
          if (!isRepeat) onShowShortcuts();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // The playhead one grid step, beat or millisecond away
  void _movePlayhead(int steps, NudgeUnit unit) {
    final grid = session.state.grid;
    final stepMs = switch (unit) {
      NudgeUnit.step => grid.stepMs,
      NudgeUnit.beat => grid.beatMs,
      NudgeUnit.millisecond => 1.0,
    };
    final delta = Duration(microseconds: (stepMs * steps * 1000).round());
    unawaited(session.seek(session.host.position + delta));
  }
}
