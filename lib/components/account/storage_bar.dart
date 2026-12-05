import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_menu.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/server/billing.dart";
import "../../toxen/server/storage_tier.dart";
import "../sync/sync_format.dart";

/// The tiers above [quota] that Upgrade offers (`ACC-07`, `ACC-08`).
List<StorageTier> upgradeTiers(int quota) => [
  for (final tier in StorageTier.values)
    if (tier.quotaBytes > quota) tier,
];

/// The cloud storage meter of Settings > Sync (`ACC-07`; Toxen3
/// `SyncSettings.tsx` `SyncStorage`): a bar, "X of Y used", an Upgrade menu
/// from [upgradeThreshold] of the quota on, and a warning when the cloud is
/// over its limit.
class StorageBar extends StatelessWidget {
  /// Creates the bar.
  const StorageBar({
    super.key,
    required this.used,
    required this.quota,
    this.readOnly = false,
    this.upgrading = false,
    this.onUpgrade,
  });

  /// Bytes in use.
  final int used;

  /// Bytes allowed. A bar with no quota draws nothing.
  final int quota;

  /// Whether the cloud is over its limit and uploads are blocked.
  final bool readOnly;

  /// Whether a checkout is opening; the Upgrade button waits.
  final bool upgrading;

  /// Called with the tier the user picked from Upgrade; without it the
  /// button isn't shown.
  final ValueChanged<StorageTier>? onUpgrade;

  @override
  Widget build(BuildContext context) {
    if (quota <= 0) return const SizedBox.shrink();
    final colors = context.toxenColors;
    final share = used / quota;
    final barColor = share >= 1
        ? colors.errorColor
        : share >= upgradeThreshold
        ? colors.warningColor
        : colors.accentColor;
    final tiers = upgradeTiers(quota);
    final onUpgrade = this.onUpgrade;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Cloud storage", style: context.toxenText.h3),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 10,
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: colors.surfaceBg)),
                FractionallySizedBox(
                  widthFactor: share.clamp(0.0, 1.0),
                  child: ColoredBox(color: barColor),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                "${formatBytes(used)} of ${formatBytes(quota)} used",
                style: TextStyle(color: colors.textPrimary, fontSize: 14),
              ),
            ),
            if (onUpgrade != null &&
                share >= upgradeThreshold &&
                tiers.isNotEmpty)
              ToxenMenu(
                entries: [
                  for (final tier in tiers)
                    ToxenMenuItem(
                      label: "${tier.label} (${formatBytes(tier.quotaBytes)})",
                      onPressed: () => onUpgrade(tier),
                    ),
                ],
                builder: (context, controller) => ToxenButton(
                  label: "Upgrade",
                  icon: "arrow-up-circle",
                  compact: true,
                  onPressed: upgrading
                      ? null
                      : () => controller.isOpen
                            ? controller.close()
                            : controller.open(),
                ),
              ),
          ],
        ),
        if (readOnly) ...[
          const SizedBox(height: 8),
          const ToxenAlert(
            kind: ToxenAlertKind.warning,
            message:
                "Your cloud storage is over its limit. You can still play "
                "and download your songs, but nothing new can be uploaded "
                "until you free up space or upgrade.",
          ),
        ],
      ],
    );
  }
}
