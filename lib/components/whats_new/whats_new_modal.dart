import "package:material_ui/material_ui.dart";

import "../../helpers/markdown_lite.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../toxen/settings.dart";
import "../../toxen/toxen_exception.dart";
import "../about/app_version.dart";
import "../changes/change_notes.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";

/// Height of the notes inside the modal; they scroll when longer.
const _notesHeight = 500.0;

/// Shows the What's New modal when this version's notes haven't been shown
/// yet (`NTF-04`, `SET-73`): the version's section of the change notes, then
/// stores [appVersion] in `lastShownChangeNotesVersion` once the modal closes.
///
/// Uses the online notes and falls back to the bundled copy, which always has
/// this version's section. Does nothing when the version was already shown,
/// when no section exists, or when the notes can't be read; none of these is
/// an error for the user. Completes when the modal closes.
Future<void> showWhatsNewIfNeeded(BuildContext context) async {
  if (Settings.get(SettingKeys.lastShownChangeNotesVersion) == appVersion) {
    return;
  }
  final platform = ToxenScope.of(context).platform;
  String? section;
  try {
    final notes = await ChangeNotes.load(platform);
    section = ChangeNotes.sectionOf(notes.text, appVersion);
    if (section == null && !notes.isBundled) {
      section = ChangeNotes.sectionOf(
        await ChangeNotes.loadBundled(),
        appVersion,
      );
    }
  } on ToxenException catch (error) {
    Notify.warn(error.message);
    return;
  }
  if (section == null || !context.mounted) return;
  final text = section;
  await showToxenModal<void>(
    context,
    title: "What's new in v$appVersion",
    size: ToxenModalSize.xl,
    builder: (context) => SizedBox(
      height: _notesHeight,
      child: SingleChildScrollView(child: MarkdownLiteView.fromText(text)),
    ),
    footerBuilder: (context) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ToxenButton(
          label: "Got it",
          variant: ToxenButtonVariant.filled,
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
  Settings.set(SettingKeys.lastShownChangeNotesVersion, appVersion);
  Settings.scheduleSave();
}
