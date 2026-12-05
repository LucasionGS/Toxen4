import "package:toxen/toxen/interaction_mode.dart";

import "../parity_screen.dart";

/// Setups of the subtitle editor screens, by screen id.
///
/// The shell's mode switch mounts the editor, which reads the playing
/// fixture song's subtitles itself.
final Map<String, ParitySetUp> subtitleEditorScreens = {
  "k-subtitle-editor": _openEditor,
  "k-subtitle-editor-empty": _openEditor,
  "m-subtitle-editor": _openEditor,
};

Future<void> _openEditor(ParityContext context) async {
  final services = context.services;
  services.shell.setMode(InteractionMode.subtitlesEditor);
  await context.settle();
  // No background scene ticks the subtitles in these screens, so the cue of
  // the live preview is looked up for the frozen position by hand
  services.subtitles.tick(services.player.position.value);
  await context.settle();
}
