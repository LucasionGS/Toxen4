import "package:material_ui/material_ui.dart";

import "../account/account_dialog.dart";

/// Opens the account dialog of the app bar's user button (Toxen3
/// `AppBar.tsx` `UserManage`): the login form while signed out, the account
/// otherwise.
Future<void> showUserDialog(BuildContext context) => showAccountDialog(context);
