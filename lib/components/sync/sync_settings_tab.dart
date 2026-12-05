import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/server/account.dart";
import "../../toxen/server/storage_tier.dart";
import "../../toxen/settings.dart";
import "../../toxen/sync/merge_types.dart";
import "../../toxen/sync/sync_engine.dart";
import "../../toxen/toxen_exception.dart";
import "../account/premium_section.dart";
import "../account/storage_bar.dart";
import "../notifications/notify.dart";
import "../settings_panel/settings_page.dart";
import "../shell/toxen_scope.dart";
import "sync_format.dart";
import "sync_review.dart";
import "sync_summary_line.dart";

/// How many things in [record] the user can review (Toxen3
/// `countConflictItems`): every field of an info conflict, every file.
int countConflictItems(ConflictRecord record) {
  var total = 0;
  for (final item in record.items) {
    total += item is InfoConflict ? item.fields.length : 1;
  }
  return total;
}

/// What Settings > Sync shows, read from the engine or given for a preview.
@immutable
final class SyncSettingsView {
  /// Creates a view.
  const SyncSettingsView({
    required this.signedIn,
    required this.summary,
    required this.autoSync,
    required this.autoDownload,
    required this.syncSettings,
    required this.conflicts,
    required this.isDesktop,
    this.fallbackUsed,
    this.fallbackQuota,
  });

  /// Whether an account is signed in.
  final bool signedIn;

  /// The engine's summary.
  final SyncSummary summary;

  /// The auto-sync switch: the engine's while it runs, the saved setting
  /// otherwise.
  final bool autoSync;

  /// This device's "download new cloud songs" setting.
  final bool autoDownload;

  /// This device's "sync settings and themes" setting.
  final bool syncSettings;

  /// The unresolved conflicts.
  final List<ConflictRecord> conflicts;

  /// Whether this device keeps a library folder: only then does the download
  /// setting apply.
  final bool isDesktop;

  /// The account's storage use, until the engine has asked the server.
  final int? fallbackUsed;

  /// The account's quota, until the engine has asked the server.
  final int? fallbackQuota;
}

/// Settings > Sync (`SYNC-17`; Toxen3 `Sync/SyncSettings.tsx`): auto-sync,
/// the per-device switches, the status with Sync now, cloud storage with
/// Upgrade, and the unresolved conflicts.
///
/// Signed out it points to the Account tab. With [preview] the tab shows that
/// view and its switches change nothing (parity screens).
class SyncSettingsTab extends StatefulWidget {
  /// Creates the tab.
  const SyncSettingsTab({super.key, this.preview});

  /// A fixed view instead of the engine's.
  final SyncSettingsView? preview;

  @override
  State<SyncSettingsTab> createState() => _SyncSettingsTabState();
}

class _SyncSettingsTabState extends State<SyncSettingsTab> {
  var _isSyncing = false;
  var _isUpgrading = false;

  SyncSettingsView _read(BuildContext context) {
    final preview = widget.preview;
    if (preview != null) return preview;
    final user = Account.user;
    return SyncSettingsView(
      signedIn: user != null,
      summary: SyncEngine.summary,
      autoSync: SyncEngine.summary.state == SyncEngineState.disabled
          ? Settings.get(SettingKeys.autoSync)
          : SyncEngine.summary.autoSync,
      autoDownload: _safe(() => SyncEngine.autoDownload, false),
      syncSettings: _safe(() => SyncEngine.syncSettings, true),
      conflicts: SyncEngine.conflicts(),
      isDesktop: ToxenScope.of(context).platform.isDesktop,
      fallbackUsed: user?.storageUsed,
      fallbackQuota: user?.storageQuota,
    );
  }

  // The machine settings throw until `machine.json` is loaded
  static T _safe<T>(T Function() read, T fallback) {
    try {
      return read();
    } on Object {
      return fallback;
    }
  }

  void _fail(Object error) {
    final message = error is ToxenException ? error.message : "$error";
    Notify.error("Couldn't save the setting: $message");
  }

  Future<void> _setAutoSync(bool enabled) async {
    try {
      await SyncEngine.setAutoSync(enabled);
    } on Exception catch (error) {
      _fail(error);
    }
    if (mounted) setState(() {});
  }

  void _setAutoDownload(bool enabled) {
    try {
      SyncEngine.setAutoDownload(enabled);
    } on Exception catch (error) {
      _fail(error);
    }
    setState(() {});
  }

  void _setSyncSettings(bool enabled) {
    try {
      SyncEngine.setSyncSettings(enabled);
    } on Exception catch (error) {
      _fail(error);
    }
    setState(() {});
  }

  Future<void> _syncNow() async {
    setState(() => _isSyncing = true);
    try {
      await SyncEngine.syncNow();
    } on Exception catch (error) {
      final message = error is ToxenException ? error.message : "$error";
      Notify.error("Sync failed: $message");
    }
    if (mounted) setState(() => _isSyncing = false);
  }

  Future<void> _upgrade(BuildContext context, StorageTier tier) async {
    setState(() => _isUpgrading = true);
    await startUpgradeCheckout(context, tier);
    if (mounted) setState(() => _isUpgrading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.preview != null) return _page(context, widget.preview!);
    return ListenableBuilder(
      listenable: Listenable.merge([Account.listenable, SyncEngine.listenable]),
      builder: (context, _) => _page(context, _read(context)),
    );
  }

  Widget _page(BuildContext context, SyncSettingsView view) {
    if (!view.signedIn) {
      return const SettingsPage(
        title: "Sync",
        children: [
          ToxenAlert(
            kind: ToxenAlertKind.info,
            message:
                "Log in from the Account tab to keep your library in the "
                "cloud and on all your devices.",
          ),
        ],
      );
    }
    final summary = view.summary;
    final used = summary.storageUsed ?? view.fallbackUsed;
    final quota = summary.storageQuota ?? view.fallbackQuota;
    return SettingsPage(
      title: "Sync",
      children: [
        _Toggles(
          view: view,
          onAutoSync: _setAutoSync,
          onAutoDownload: _setAutoDownload,
          onSyncSettings: _setSyncSettings,
        ),
        _Status(
          summary: summary,
          isBusy: _isSyncing || summary.state == SyncEngineState.syncing,
          onSyncNow: view.summary.state == SyncEngineState.disabled
              ? null
              : _syncNow,
        ),
        if (used != null && quota != null && quota > 0)
          StorageBar(
            used: used,
            quota: quota,
            readOnly: summary.readOnly,
            upgrading: _isUpgrading,
            onUpgrade: (tier) => unawaited(_upgrade(context, tier)),
          ),
        _ConflictList(records: view.conflicts),
      ],
    );
  }
}

class _Toggles extends StatelessWidget {
  const _Toggles({
    required this.view,
    required this.onAutoSync,
    required this.onAutoDownload,
    required this.onSyncSettings,
  });

  final SyncSettingsView view;
  final ValueChanged<bool> onAutoSync;
  final ValueChanged<bool> onAutoDownload;
  final ValueChanged<bool> onSyncSettings;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ToxenCheckbox(
          value: view.autoSync,
          onChanged: onAutoSync,
          label: "Auto-sync",
          help:
              "Keeps your library up to date in the cloud and on your other "
              "devices in the background.",
        ),
        if (view.isDesktop) ...[
          const SizedBox(height: 12),
          ToxenCheckbox(
            value: view.autoDownload,
            onChanged: onAutoDownload,
            label: "Automatically download new cloud songs on this device",
            help:
                "This setting only applies to this device. Leave it off to "
                "keep new songs in the cloud until you choose to download "
                "them. Songs you made available offline always stay "
                "downloaded.",
          ),
        ],
        const SizedBox(height: 12),
        ToxenCheckbox(
          value: view.syncSettings,
          onChanged: onSyncSettings,
          label: "Sync settings, themes and extensions between devices",
          help:
              "Your look, visualizer, effects, custom themes and installed "
              "extensions follow you to your other devices. This setting "
              "only applies to this device: turn it off to keep this "
              "device's setup to itself.",
        ),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({
    required this.summary,
    required this.isBusy,
    required this.onSyncNow,
  });

  final SyncSummary summary;
  final bool isBusy;
  final VoidCallback? onSyncNow;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final muted = TextStyle(color: colors.textMuted, fontSize: 12);
    final reason = summary.disabledReason;
    final lastSync = summary.lastSyncAt;
    final pending = summary.pending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Status", style: context.toxenText.h3),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    syncStateText(summary.state),
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (reason != null) Text(reason, style: muted),
                  Text(
                    "Last sync: ${lastSync == null ? "never" : formatAgo(lastSync)}",
                    style: muted,
                  ),
                  Text(
                    pending == 0
                        ? "Nothing waiting to sync"
                        : "$pending ${pending == 1 ? "change" : "changes"} waiting",
                    style: muted,
                  ),
                  if (summary.errors > 0)
                    Text(
                      "${summary.errors} ${summary.errors == 1 ? "song" : "songs"} failed. Toxen will try again automatically.",
                      style: TextStyle(color: colors.errorColor, fontSize: 12),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ToxenButton(
              label: isBusy ? "Syncing…" : "Sync now",
              icon: "refresh",
              compact: true,
              onPressed: isBusy ? null : onSyncNow,
            ),
          ],
        ),
      ],
    );
  }
}

class _ConflictList extends StatelessWidget {
  const _ConflictList({required this.records});

  final List<ConflictRecord> records;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final canReview = SyncReview.isAvailable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Unresolved conflicts", style: context.toxenText.h3),
        const SizedBox(height: 6),
        if (records.isEmpty)
          Text(
            "No conflicts. Nothing needs your attention.",
            style: TextStyle(color: colors.textMuted, fontSize: 14),
          )
        else ...[
          for (final record in records) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.borderSecondary),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            record.songName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            "${countConflictItems(record)} "
                            "${countConflictItems(record) == 1 ? "conflict" : "conflicts"}"
                            " · ${formatAgo(record.createdAt)}",
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (canReview)
                      ToxenButton(
                        label: "Review",
                        variant: ToxenButtonVariant.light,
                        compact: true,
                        onPressed: () =>
                            SyncReview.open?.call(context, uid: record.uid),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (records.length > 1 && canReview)
            ToxenButton(
              label: "Review all",
              variant: ToxenButtonVariant.outline,
              compact: true,
              onPressed: () => SyncReview.open?.call(context),
            ),
        ],
      ],
    );
  }
}
