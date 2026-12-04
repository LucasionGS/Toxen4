import "package:toxen/toxen/interaction_mode.dart";

import "../parity_screen.dart";

/// Setups of the screens of Edit song and the theme editor, by screen id.
///
/// Both open through the shell: the song section edits the playing fixture
/// song, and the theme editor mode shows the editor over a new theme.
final Map<String, ParitySetUp> editSongScreens = {
  "d-edit-song": (context) async {
    context.services.shell.openSection("editSong");
    await context.settle();
  },
  "l-theme-editor": (context) async {
    context.services.shell.setMode(InteractionMode.themeEditor);
    await context.settle();
  },
};
