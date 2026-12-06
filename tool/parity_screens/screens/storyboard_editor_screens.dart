import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_controller.dart";

import "../parity_screen.dart";

/// Setups of the storyboard editor screens, by screen id.
///
/// Each opens the editor on the playing fixture song, as Edit song's "Edit
/// storyboard" does. The fixture's media is a `.wav`, so the editor opens
/// with its "Storyboard Warning", which the screens past it continue
/// through. The layout follows the screen's size: the desktop and tablet
/// screens get the wide layout and the phone screens the phone one.
final Map<String, ParitySetUp> storyboardEditorScreens = {
  "j-storyboard-editor": (context) async {
    await _openEditor(context, keepWarning: false);
  },
  "x-storyboard-warning": (context) async {
    await _openEditor(context, keepWarning: true);
  },
  // The first event selected, so the inspector shows its fields
  "x-storyboard-inspector": (context) async {
    await _openEditor(context, keepWarning: false);
    await _selectFirstEvent(context);
  },
  "m-storyboard-editor": (context) async {
    await _openEditor(context, keepWarning: false);
  },
  // Selecting a clip opens the inspector sheet at peek
  "m-storyboard-inspector": (context) async {
    await _openEditor(context, keepWarning: false);
    await _selectFirstEvent(context);
  },
  // A phone on its side gets the landscape layout: a preview strip and the
  // inspector as a side sheet
  "l-storyboard-editor": (context) async {
    await _openEditor(context, keepWarning: false);
  },
  "t-storyboard-editor": (context) async {
    await _openEditor(context, keepWarning: false);
  },
};

/// Opens the editor on the playing song and waits for its storyboard, then
/// presses Continue on the warning unless [keepWarning].
Future<void> _openEditor(
  ParityContext context, {
  required bool keepWarning,
}) async {
  final services = context.services;
  final navigator = Navigator.of(context.context);
  final song = services.player.current;
  if (song == null) {
    throw StateError("The storyboard editor screens need a playing song.");
  }
  // The screens share one app: the previous screen's modal and editor (of
  // services that are gone) are still mounted
  navigator.popUntil((route) => route.isFirst);
  StoryboardEditorController.active.value = null;
  await StoryboardEditorController.open(services, song);
  final controller = StoryboardEditorController.active.value;
  for (var i = 0; i < 50 && !(controller?.session.isLoaded ?? true); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  await context.settle();
  // Continue only closes the modal
  if (!keepWarning) navigator.pop();
  await context.settle();
}

/// Selects the storyboard's first event, as a click on it does.
Future<void> _selectFirstEvent(ParityContext context) async {
  final state = StoryboardEditorController.active.value?.session.state;
  if (state == null || state.document.events.isEmpty) {
    throw StateError("The storyboard editor screens need a first event.");
  }
  state.select(EditorSelection.only(state.document.events.first.id));
  await context.settle();
}
