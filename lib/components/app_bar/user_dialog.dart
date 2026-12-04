import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_text_styles.dart";

/// Opens the account dialog of the app bar's user button (Toxen3
/// `AppBar.tsx` `UserManage`).
///
/// Accounts arrive in Phase 7, so this only shows "Not logged in" with a
/// line saying so.
Future<void> showUserDialog(BuildContext context) {
  return showToxenModal<void>(
    context,
    title: "Not logged in",
    builder: (context) => Text(
      "Signing in to a Toxen account isn't available in this version yet.",
      style: context.toxenText.paragraph,
    ),
  );
}
