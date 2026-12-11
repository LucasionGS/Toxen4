import "dart:async";

import "package:toxen/components/changes/change_notes.dart";
import "package:toxen/components/whats_new/whats_new_modal.dart";

import "../parity_screen.dart";

/// Setups of the screens of the Import, About and Changes sections and What's
/// New, by screen id.
///
/// The change notes come from the copy bundled with the app, so a screen
/// never depends on the network.
final Map<String, ParitySetUp> sectionsScreens = {
  "d-import": (context) async {
    context.services.shell.openSection("importSong");
    await context.settle();
  },
  "x-import-playlist": (context) async {
    context.services.shell.openSection("importSong");
    await context.settle();
  },
  "d-about": (context) async {
    context.services.shell.openSection("stats");
    await context.settle();
  },
  "d-changes": (context) async {
    ChangeNotes.offlineOnly = true;
    context.services.shell.openSection("changelogs");
    await context.settle();
  },
  "x-whats-new": (context) async {
    ChangeNotes.offlineOnly = true;
    unawaited(showWhatsNewIfNeeded(context.context));
    await context.settle();
  },
};
