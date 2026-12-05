import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/server/account.dart";
import "../../toxen/sync/sync_engine.dart";

/// The Settings > Sync status sentence of an engine state (Toxen3
/// `SyncSettings.tsx` `STATE_TEXT`).
String syncStateText(SyncEngineState state) => switch (state) {
  SyncEngineState.disabled => "Sync is off",
  SyncEngineState.idle => "Up to date",
  SyncEngineState.syncing => "Syncing…",
  SyncEngineState.offline =>
    "Offline. Changes will sync when you're back online.",
  SyncEngineState.error => "Some songs couldn't be synced",
};

/// A one-line sync status for the song panel's header: state, waiting
/// changes and conflicts. It shows only while signed in and sync runs.
class SyncSummaryLine extends StatelessWidget {
  /// Creates the line. With [summary] it shows that summary and doesn't
  /// listen to the engine (parity screens and tests).
  const SyncSummaryLine({super.key, this.summary, this.signedIn});

  /// A fixed summary instead of the engine's.
  final SyncSummary? summary;

  /// A fixed signed-in flag instead of the account's.
  final bool? signedIn;

  @override
  Widget build(BuildContext context) {
    if (summary != null) return _Line(summary: summary!);
    return ListenableBuilder(
      listenable: Listenable.merge([Account.listenable, SyncEngine.listenable]),
      builder: (context, _) {
        if (!(signedIn ?? Account.isLoggedIn)) return const SizedBox.shrink();
        final current = SyncEngine.summary;
        if (current.state == SyncEngineState.disabled) {
          return const SizedBox.shrink();
        }
        return _Line(summary: current);
      },
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.summary});

  final SyncSummary summary;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final state = summary.state;
    final icon = switch (state) {
      SyncEngineState.syncing => "refresh",
      SyncEngineState.offline => "cloud-pause",
      SyncEngineState.error => "alert-circle",
      _ => "cloud-check",
    };
    final color = switch (state) {
      SyncEngineState.error => colors.errorColor,
      SyncEngineState.idle => colors.successColor,
      SyncEngineState.syncing => colors.accentColor,
      _ => colors.textMuted,
    };
    final parts = [
      state == SyncEngineState.offline ? "Offline" : syncStateText(state),
      if (summary.pending > 0)
        "${summary.pending} ${summary.pending == 1 ? "change" : "changes"} waiting",
      if (summary.conflicts > 0)
        "${summary.conflicts} ${summary.conflicts == 1 ? "conflict" : "conflicts"}",
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          ToxenIcon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              parts.join(" · "),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
