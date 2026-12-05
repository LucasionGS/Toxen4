import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_controller.dart";

import "../parity_screen.dart";

/// Setups of the storyboard editor screens, by screen id.
///
/// Each opens the editor on the playing fixture song, as Edit song's "Edit
/// storyboard" does. The fixture's media is a `.wav`, so the editor opens
/// with its "Storyboard Warning", which the screens past it continue
/// through.
final Map<String, ParitySetUp> storyboardEditorScreens = {
  "j-storyboard-editor": (context) async {
    await _openEditor(context, keepWarning: false);
  },
  "x-storyboard-warning": (context) async {
    await _openEditor(context, keepWarning: true);
  },
  // Clicking the middle of the first event (the text) opens Edit Event
  "x-event-dialog": (context) async {
    await _openEditor(context, keepWarning: false);
    StoryboardEditorController.active.value?.onEditEvent?.call(0, isNew: false);
    await context.settle();
  },
  "m-storyboard-editor": (context) async {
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
  for (var i = 0; i < 50 && !(controller?.isLoaded ?? true); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  await context.settle();
  // Continue only closes the modal
  if (!keepWarning) navigator.pop();
  await context.settle();
}
