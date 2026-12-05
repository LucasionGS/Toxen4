import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/server/account.dart";
import "../../toxen/server/storage_tier.dart";
import "../../toxen/server/user.dart";
import "../../toxen/sync/sync_engine.dart";
import "../settings_panel/settings_page.dart";
import "login_form.dart";
import "premium_section.dart";

/// Settings > Account (`ACC-02`, `ACC-05`, `ACC-06`; Toxen3 Account tab):
/// the login form while signed out, or a Log out button, the account's name
/// and its premium status.
///
/// With [user] the tab shows that account and doesn't listen to [Account]
/// (parity screens and tests).
class AccountSection extends StatelessWidget {
  /// Creates the tab.
  const AccountSection({super.key, this.user, this.isPersistent});

  /// A fixed account instead of the signed-in one.
  final User? user;

  /// A fixed answer to "does the session survive a restart", instead of
  /// [Account.isSessionPersistent].
  final bool? isPersistent;

  @override
  Widget build(BuildContext context) {
    final fixed = user;
    if (fixed != null) return _content(context, fixed);
    return ListenableBuilder(
      listenable: Account.listenable,
      builder: (context, _) {
        final current = Account.user;
        if (current == null) return const SettingsPage(children: [LoginForm()]);
        return _content(context, current);
      },
    );
  }

  Widget _content(BuildContext context, User account) {
    final persistent = isPersistent ?? Account.isSessionPersistent;
    return SettingsPage(
      children: [
        Row(
          children: [
            ToxenButton(
              label: "Log out",
              icon: "door-exit",
              onPressed: () => Account.logout(),
            ),
            const SizedBox(width: 8),
            ToxenButton(
              label: "Refresh",
              icon: "refresh",
              variant: ToxenButtonVariant.outline,
              onPressed: () => Account.refresh(),
            ),
          ],
        ),
        Text(account.name, style: context.toxenText.h2),
        PremiumSection(user: account, tier: _tier()),
        if (!persistent)
          const ToxenAlert(
            kind: ToxenAlertKind.info,
            message:
                "You'll need to log in again after restarting. This device "
                "has no keychain to keep your login in.",
          ),
      ],
    );
  }

  /// The tier of a running engine, or `null` while sync is off or the
  /// account is fixed.
  StorageTier? _tier() => user == null ? SyncEngine.summary.tier : null;
}
