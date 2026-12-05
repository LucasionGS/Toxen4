import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/server/account.dart";
import "../../toxen/server/billing.dart";
import "../../toxen/server/storage_tier.dart";
import "../../toxen/server/user.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "../sync/sync_format.dart";

/// The premium status of [user] (`ACC-06`; Toxen3 Account tab): the expiry
/// and the remote library quota for a premium account, or "You are not a
/// premium user." With [tier] (from the sync summary) the plan is named too.
class PremiumSection extends StatelessWidget {
  /// Creates the section.
  const PremiumSection({super.key, required this.user, this.tier});

  /// The signed-in account.
  final User user;

  /// The storage tier the server reports, if sync has asked.
  final StorageTier? tier;

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final colors = context.toxenColors;
    final expire = user.premiumExpire;
    final bold = TextStyle(
      color: colors.textPrimary,
      fontWeight: FontWeight.w700,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Premium status", style: text.h2),
        const SizedBox(height: 8),
        if (user.premium) ...[
          Text.rich(
            TextSpan(
              style: text.body,
              children: [
                const TextSpan(text: "Expires "),
                TextSpan(
                  text: expire == null ? "Never" : formatDateString(expire),
                  style: text.code,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              style: text.body,
              children: [
                const TextSpan(text: "Remote Library Quota: "),
                TextSpan(
                  text: formatQuotaUsage(user.storageUsed, user.storageQuota),
                  style: bold,
                ),
              ],
            ),
          ),
        ] else
          Text("You are not a premium user.", style: text.body),
        if (tier != null) ...[
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              style: text.body,
              children: [
                const TextSpan(text: "Cloud plan: "),
                TextSpan(text: tier!.label, style: bold),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Opens the checkout for [tier] in the browser (`ACC-08`), then watches
/// the account until its storage changes and says so. Failures are error
/// toasts.
Future<void> startUpgradeCheckout(
  BuildContext context,
  StorageTier tier,
) async {
  final services = ToxenScope.of(context);
  try {
    final uri = await createCheckout(services.server.client, tier);
    await services.platform.openExternalUrl(uri);
    Notify.log(
      "Finish the payment in your browser. Your storage updates here when "
      "it's done.",
      expiresIn: const Duration(seconds: 8),
    );
    unawaited(_UpgradeWatcher.start());
  } on ToxenException catch (error) {
    Notify.error(error.message);
  }
}

/// Polls the account after a checkout opened, until the quota or the
/// premium state changes (the return link is `DL-05`, Phase 8).
abstract final class _UpgradeWatcher {
  static const interval = Duration(seconds: 5);
  static const limit = Duration(minutes: 10);
  static var _running = false;

  static Future<void> start() async {
    if (_running) return;
    _running = true;
    try {
      final before = Account.user;
      if (before == null) return;
      final deadline = DateTime.now().add(limit);
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(interval);
        final user = await Account.refresh();
        if (user == null || user.id != before.id) return;
        if (user.storageQuota != before.storageQuota ||
            user.premium != before.premium) {
          Notify.log(
            "Your storage was upgraded to ${formatBytes(user.storageQuota)}.",
            expiresIn: const Duration(seconds: 8),
          );
          return;
        }
      }
    } finally {
      _running = false;
    }
  }
}
