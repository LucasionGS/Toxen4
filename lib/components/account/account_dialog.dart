import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/server/account.dart";
import "../../toxen/server/user.dart";
import "../sync/sync_format.dart";
import "login_form.dart";

/// Opens the account dialog of the app bar's user button (Toxen3
/// `AppBar.tsx` `UserManage`, `ACC-02`, `ACC-05`, `ACC-06`): the login form
/// under "Not logged in", or the account's name, premium status and storage
/// with Refresh and Logout.
///
/// The dialog closes by itself after a successful login and after a logout.
Future<void> showAccountDialog(BuildContext context) {
  final user = Account.user;
  return showToxenModal<void>(
    context,
    title: user?.name ?? "Not logged in",
    builder: (dialogContext) => AccountDialogBody(
      user: user,
      onClose: () => Navigator.of(dialogContext).pop(),
    ),
    // The login form carries its own button; the account only has these
    footerBuilder: user == null
        ? null
        : (dialogContext) => Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ToxenButton(
                label: "Logout",
                variant: ToxenButtonVariant.danger,
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  Account.logout();
                },
              ),
              const SizedBox(width: 8),
              ToxenButton(
                label: "Refresh",
                variant: ToxenButtonVariant.outline,
                onPressed: () => Account.refresh(),
              ),
            ],
          ),
  );
}

/// The content of the account dialog for [user] (`null` = signed out).
class AccountDialogBody extends StatelessWidget {
  /// Creates the body. [onClose] closes the dialog.
  const AccountDialogBody({super.key, this.user, required this.onClose});

  /// The signed-in account.
  final User? user;

  /// Closes the dialog, after a successful login.
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final account = user;
    if (account == null) return LoginForm(onSuccess: onClose);
    final text = context.toxenText;
    final colors = context.toxenColors;
    final expire = account.premiumExpire;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: text.body,
            children: [
              TextSpan(
                text: "Premium Status",
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const TextSpan(text: ": "),
              if (account.premium) ...[
                const TextSpan(text: "Expires "),
                TextSpan(
                  text: expire == null ? "Never" : formatDateString(expire),
                  style: text.code,
                ),
              ] else
                const TextSpan(text: "No premium"),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          formatQuotaUsage(account.storageUsed, account.storageQuota),
          style: text.body,
        ),
      ],
    );
  }
}
