import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/sync/merge_types.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "conflict_choices.dart";
import "conflict_sections.dart";
import "conflict_source.dart";
import "conflict_values.dart";

/// Opens the sync conflicts review (Toxen3 `openSyncConflictModal`). With a
/// [uid] it shows only that song's conflicts, otherwise every open one.
///
/// The notification toast of a new conflict calls this from its "Review"
/// action.
Future<void> showSyncConflicts(BuildContext context, {String? uid}) {
  return showToxenModal<void>(
    context,
    title: "Review sync conflicts",
    size: ToxenModalSize.xl,
    builder: (context) =>
        SyncConflictModal(uid: uid, onClose: () => Navigator.of(context).pop()),
  );
}

/// Reviews auto-resolved sync conflicts and changes the outcome (`SYNC-10`).
/// Applies the choices with `SyncEngine.resolveConflict`, through [source].
class SyncConflictModal extends StatefulWidget {
  /// Creates the modal body. [source] defaults to the running app's engine.
  const SyncConflictModal({
    super.key,
    this.uid,
    required this.onClose,
    this.source = const SyncEngineConflictSource(),
  });

  /// Show only this song's conflicts. Default is every open conflict.
  final String? uid;

  /// Called by the Close buttons.
  final VoidCallback onClose;

  /// Where conflicts, file contents and the resolve call come from.
  final ConflictSource source;

  @override
  State<SyncConflictModal> createState() => _SyncConflictModalState();
}

class _SyncConflictModalState extends State<SyncConflictModal> {
  StreamSubscription<List<ConflictRecord>>? _subscription;
  late List<ConflictRecord> _records = widget.source.conflicts(uid: widget.uid);
  final _done = <String>{};

  @override
  void initState() {
    super.initState();
    _subscription = widget.source.changes.listen((_) {
      if (!mounted) return;
      setState(() => _records = widget.source.conflicts(uid: widget.uid));
    });
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final open = [
      for (final record in _records)
        if (!_done.contains(record.id)) record,
    ];
    final close = ToxenButton(
      label: "Close",
      variant: ToxenButtonVariant.outline,
      onPressed: widget.onClose,
    );
    if (open.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            "There are no sync conflicts to review.",
            style: context.toxenText.body,
          ),
          const SizedBox(height: 16),
          close,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          "Both this device and the cloud changed these at the same time. "
          "Toxen kept the newest version of each and saved the other as a "
          "copy. Change what to keep, or leave it as it is.",
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: 14,
            height: 1.45,
          ),
        ),
        for (final record in open) ...[
          const SizedBox(height: 20),
          _ConflictCard(
            key: ValueKey(record.id),
            record: record,
            source: widget.source,
            onResolved: () => setState(() => _done.add(record.id)),
          ),
        ],
        const SizedBox(height: 20),
        Align(alignment: Alignment.centerRight, child: close),
      ],
    );
  }
}

/// One conflict record: its sections and the button that applies the choices.
class _ConflictCard extends StatefulWidget {
  const _ConflictCard({
    super.key,
    required this.record,
    required this.source,
    required this.onResolved,
  });

  final ConflictRecord record;
  final ConflictSource source;
  final VoidCallback onResolved;

  @override
  State<_ConflictCard> createState() => _ConflictCardState();
}

class _ConflictCardState extends State<_ConflictCard> {
  late ChoiceMap _choices = defaultChoices(widget.record);
  var _isApplying = false;

  bool get _changed => choicesChanged(widget.record, _choices);

  Future<void> _apply() async {
    final record = widget.record;
    final changed = _changed;
    setState(() => _isApplying = true);
    try {
      await widget.source.resolve(record.id, _choices.values.toList());
      if (!mounted) return;
      widget.onResolved();
      Notify.log(
        changed
            ? "Applied your choices for ${record.songName}."
            : "Marked ${record.songName} as reviewed.",
        expiresIn: const Duration(seconds: 3),
      );
    } on Object catch (error) {
      if (mounted) setState(() => _isApplying = false);
      final reason = error is ToxenException ? error.message : "$error";
      Notify.error(
        "Couldn't apply your choices for ${record.songName}: $reason",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final record = widget.record;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceBg,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
        border: Border.all(color: colors.borderSecondary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  record.songName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.toxenText.body.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                formatAgo(record.createdAt),
                style: TextStyle(color: colors.textSecondary, fontSize: 12),
              ),
            ],
          ),
          for (var i = 0; i < record.items.length; i++) ...[
            if (i == 0)
              const SizedBox(height: 10)
            else ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: colors.borderSecondary),
              const SizedBox(height: 10),
            ],
            ConflictSectionView(
              record: record,
              item: record.items[i],
              choices: _choices,
              source: widget.source,
              onChoose: (choice) => setState(
                () => _choices = {..._choices, choiceKey(choice): choice},
              ),
            ),
          ],
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: ToxenButton(
              icon: "check",
              label: _isApplying
                  ? "Applying…"
                  : (_changed ? "Apply my choices" : "Looks good"),
              onPressed: _isApplying ? null : _apply,
            ),
          ),
        ],
      ),
    );
  }
}
