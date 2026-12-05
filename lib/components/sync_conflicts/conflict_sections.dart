import "dart:typed_data";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_segmented.dart";
import "../../theme/kit/toxen_tooltip.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/sync/merge_types.dart";
import "../helpers/line_diff.dart";
import "conflict_choices.dart";
import "conflict_source.dart";
import "conflict_values.dart";

/// Largest text file shown as a diff. Unit is in characters.
const _maxDiffChars = 400000;

/// Height the diff body grows to before it scrolls.
const _diffMaxHeight = 280.0;

/// Width below which the info table stacks each field instead of a row.
const _tableMinWidth = 560.0;

String _sideLabel(MergeSide side) =>
    side == MergeSide.local ? "This device" : "Cloud";

/// One conflicting item of a record: the info table, or a file with the
/// view that fits its kind (Toxen3 `ConflictSection`).
class ConflictSectionView extends StatelessWidget {
  /// Creates the section.
  const ConflictSectionView({
    super.key,
    required this.record,
    required this.item,
    required this.choices,
    required this.onChoose,
    required this.source,
  });

  /// The record the item belongs to.
  final ConflictRecord record;

  /// The item to show.
  final ConflictItem item;

  /// The current choice for every item and field of the record.
  final ChoiceMap choices;

  /// Called with the new choice when the user changes one.
  final ValueChanged<ConflictChoice> onChoose;

  /// Where the file contents come from.
  final ConflictSource source;

  @override
  Widget build(BuildContext context) => switch (item) {
    final InfoConflict info => _InfoSection(
      item: info,
      choices: choices,
      onChoose: onChoose,
    ),
    final FileConflict file => _FileSection(
      record: record,
      item: file,
      choices: choices,
      onChoose: onChoose,
      source: source,
    ),
  };
}

//#region Info fields

class _InfoSection extends StatelessWidget {
  const _InfoSection({
    required this.item,
    required this.choices,
    required this.onChoose,
  });

  final InfoConflict item;
  final ChoiceMap choices;
  final ValueChanged<ConflictChoice> onChoose;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Song settings",
          style: context.toxenText.body.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final isTable = constraints.maxWidth >= _tableMinWidth;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isTable) _tableHead(colors),
                for (final field in item.fields)
                  _InfoRow(
                    field: field,
                    keep: _keepOf(field),
                    isTable: isTable,
                    onChoose: (side) => onChoose(InfoChoice(field.field, side)),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  MergeSide _keepOf(InfoFieldConflict field) {
    final choice = choices["info:${field.field}"];
    return choice is InfoChoice ? choice.keep : field.winner;
  }

  Widget _tableHead(ToxenColors colors) {
    final style = TextStyle(
      color: colors.textSecondary,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text("Setting", style: style)),
          Expanded(flex: 3, child: Text("This device", style: style)),
          Expanded(flex: 3, child: Text("Cloud", style: style)),
          SizedBox(
            width: _keepWidth,
            child: Text("Keep", style: style),
          ),
        ],
      ),
    );
  }

  static const _keepWidth = 200.0;
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.field,
    required this.keep,
    required this.isTable,
    required this.onChoose,
  });

  final InfoFieldConflict field;
  final MergeSide keep;
  final bool isTable;
  final ValueChanged<MergeSide> onChoose;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final local = _ValueCell(
      field: field.field,
      value: field.local,
      isPresent: field.hasLocal,
      isWinner: field.winner == MergeSide.local,
    );
    final remote = _ValueCell(
      field: field.field,
      value: field.remote,
      isPresent: field.hasRemote,
      isWinner: field.winner == MergeSide.remote,
    );
    final choice = ToxenSegmented<MergeSide>(
      segments: [
        for (final side in MergeSide.values)
          ToxenSegment(value: side, label: _sideLabel(side)),
      ],
      value: keep,
      onChanged: onChoose,
    );
    final label = Text(
      fieldLabel(field.field),
      style: context.toxenText.body.copyWith(fontSize: 14),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.borderSecondary)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: isTable
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 3, child: label),
                  Expanded(flex: 3, child: local),
                  Expanded(flex: 3, child: remote),
                  SizedBox(
                    width: _InfoSection._keepWidth,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: choice,
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label,
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(child: local),
                      Expanded(child: remote),
                    ],
                  ),
                  const SizedBox(height: 6),
                  choice,
                ],
              ),
      ),
    );
  }
}

/// One side's value of a field, with the kept side marked in the accent
/// colour.
class _ValueCell extends StatelessWidget {
  const _ValueCell({
    required this.field,
    required this.value,
    required this.isPresent,
    required this.isWinner,
  });

  final String field;
  final Object? value;
  final bool isPresent;
  final bool isWinner;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final described = describeValue(field, value, isPresent: isPresent);
    final isLong = described.text.length > maxValueLength;
    final shown = isLong
        ? "${described.text.substring(0, maxValueLength)}…"
        : described.text;
    final swatchColor = described.color;
    Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (swatchColor != null) ...[
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: swatchColor,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: colors.borderPrimary),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            shown,
            style: TextStyle(
              color: described.isMuted ? colors.textMuted : colors.textPrimary,
              fontSize: 13,
              fontStyle: described.isMuted ? FontStyle.italic : null,
              fontFamily: swatchColor == null ? null : "monospace",
            ),
          ),
        ),
      ],
    );
    if (isLong) {
      content = ToxenTooltip(message: described.text, child: content);
    }
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isWinner ? colors.accentColor.withValues(alpha: 0.12) : null,
        border: isWinner
            ? Border(left: BorderSide(color: colors.accentColor, width: 3))
            : null,
      ),
      child: Align(alignment: Alignment.centerLeft, child: content),
    );
  }
}

//#endregion

//#region Files

/// Where each side's version lives inside the song: the winner stays at
/// `path`, the loser is kept at `copyPath`.
Map<MergeSide, String> _versionPaths(FileConflict item) => {
  MergeSide.local: item.winner == MergeSide.local ? item.path : item.copyPath,
  MergeSide.remote: item.winner == MergeSide.remote ? item.path : item.copyPath,
};

class _FileSection extends StatelessWidget {
  const _FileSection({
    required this.record,
    required this.item,
    required this.choices,
    required this.onChoose,
    required this.source,
  });

  final ConflictRecord record;
  final FileConflict item;
  final ChoiceMap choices;
  final ValueChanged<ConflictChoice> onChoose;
  final ConflictSource source;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final choice = choices["file:${item.path}"];
    final keep = choice is FileChoice
        ? choice.keep
        : FileKeep.values.byName(item.winner.json);
    final paths = _versionPaths(item);
    final name = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            item.path,
            overflow: TextOverflow.ellipsis,
            style: context.toxenText.body.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        ToxenBadge(
          item.kind == ConflictFileKind.other ? "file" : item.kind.json,
          color: colors.infoColor,
        ),
      ],
    );
    final segmented = ToxenSegmented<FileKeep>(
      segments: const [
        ToxenSegment(value: FileKeep.local, label: "Keep this device"),
        ToxenSegment(value: FileKeep.remote, label: "Keep cloud"),
        ToxenSegment(value: FileKeep.both, label: "Keep both"),
      ],
      value: keep,
      onChanged: (value) => onChoose(FileChoice(item.path, value)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < _tableMinWidth) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [name, const SizedBox(height: 6), segmented],
              );
            }
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: name),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: segmented,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        switch (item.kind) {
          ConflictFileKind.text => _TextDiff(
            uid: record.uid,
            item: item,
            paths: paths,
            source: source,
          ),
          ConflictFileKind.image => _ImageCompare(
            uid: record.uid,
            item: item,
            paths: paths,
            source: source,
          ),
          ConflictFileKind.media || ConflictFileKind.other => _VersionFacts(
            item: item,
            paths: paths,
            showName: item.kind == ConflictFileKind.media,
          ),
        },
      ],
    );
  }
}

/// A bordered card for one side of a comparison; the kept side is tinted.
class _SideCard extends StatelessWidget {
  const _SideCard({
    required this.side,
    required this.item,
    required this.child,
  });

  final MergeSide side;
  final FileConflict item;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final isWinner = item.winner == side;
    final version = side == MergeSide.local ? item.local : item.remote;
    final muted = TextStyle(color: colors.textSecondary, fontSize: 12);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        color: isWinner ? colors.accentColor.withValues(alpha: 0.08) : null,
        border: Border.all(
          color: isWinner ? colors.accentColor : colors.borderSecondary,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(
                "${_sideLabel(side)}${isWinner ? " (kept)" : ""}",
                style: muted,
              ),
              Text(
                "${formatBytes(version.size)} · ${formatDateTime(version.mtimeMs)}",
                style: muted,
              ),
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

/// Both sides as two cards of equal width.
Widget _sideBySide(Widget local, Widget remote) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Expanded(child: local),
    const SizedBox(width: 10),
    Expanded(child: remote),
  ],
);

class _VersionFacts extends StatelessWidget {
  const _VersionFacts({
    required this.item,
    required this.paths,
    required this.showName,
  });

  final FileConflict item;
  final Map<MergeSide, String> paths;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    Widget card(MergeSide side) {
      final path = paths[side]!;
      return _SideCard(
        side: side,
        item: item,
        child: Text(
          showName ? path.split("/").last : "",
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: colors.textPrimary, fontSize: 13),
        ),
      );
    }

    return _sideBySide(card(MergeSide.local), card(MergeSide.remote));
  }
}

//#endregion

//#region Text

class _TextDiff extends StatefulWidget {
  const _TextDiff({
    required this.uid,
    required this.item,
    required this.paths,
    required this.source,
  });

  final String uid;
  final FileConflict item;
  final Map<MergeSide, String> paths;
  final ConflictSource source;

  @override
  State<_TextDiff> createState() => _TextDiffState();
}

class _TextDiffState extends State<_TextDiff> {
  late final Future<List<DiffRow>> _rows = _load();

  Future<List<DiffRow>> _load() async {
    final local = await widget.source.readText(
      widget.uid,
      widget.paths[MergeSide.local]!,
    );
    final remote = await widget.source.readText(
      widget.uid,
      widget.paths[MergeSide.remote]!,
    );
    if (local == null && remote == null) {
      throw StateError(
        "This song isn't in your library, so its files can't be previewed.",
      );
    }
    if ((local?.length ?? 0) > _maxDiffChars ||
        (remote?.length ?? 0) > _maxDiffChars) {
      throw StateError("This file is too large to compare here.");
    }
    return LineDiff.diffLines(
      LineDiff.splitLines(local ?? ""),
      LineDiff.splitLines(remote ?? ""),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final dim = TextStyle(color: colors.textSecondary, fontSize: 13);
    return FutureBuilder<List<DiffRow>>(
      future: _rows,
      builder: (context, snapshot) {
        final error = snapshot.error;
        if (error != null) {
          final message = error is StateError
              ? error.message
              : "Couldn't read the files: $error";
          return Text(message, style: dim);
        }
        final rows = snapshot.data;
        if (rows == null) {
          return const SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          );
        }
        if (rows.isEmpty) return Text("Both versions are empty.", style: dim);
        return _DiffTable(item: widget.item, rows: rows);
      },
    );
  }
}

class _DiffTable extends StatelessWidget {
  const _DiffTable({required this.item, required this.rows});

  final FileConflict item;
  final List<DiffRow> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    String head(MergeSide side) =>
        "${_sideLabel(side)}${item.winner == side ? " (kept)" : ""}";
    final headStyle = TextStyle(
      color: colors.textSecondary,
      fontSize: 12,
      fontFamily: "monospace",
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        border: Border.all(color: colors.borderSecondary),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm - 1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: colors.tertiaryBg,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const SizedBox(width: _numWidth),
                    Expanded(
                      child: Text(head(MergeSide.local), style: headStyle),
                    ),
                    const SizedBox(width: _numWidth),
                    Expanded(
                      child: Text(head(MergeSide.remote), style: headStyle),
                    ),
                  ],
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _diffMaxHeight),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: rows.length,
                itemBuilder: (context, index) => _DiffRowView(row: rows[index]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _numWidth = 40.0;
}

class _DiffRowView extends StatelessWidget {
  const _DiffRowView({required this.row});

  final DiffRow row;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final empty = colors.textPrimary.withValues(alpha: 0.05);
    final tint = switch (row.type) {
      DiffRowType.same => null,
      DiffRowType.changed => colors.warningColor.withValues(alpha: 0.16),
      DiffRowType.leftOnly => colors.errorColor.withValues(alpha: 0.16),
      DiffRowType.rightOnly => colors.successColor.withValues(alpha: 0.16),
    };
    Widget number(int? line) => SizedBox(
      width: _DiffTable._numWidth,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          line?.toString() ?? "",
          textAlign: TextAlign.right,
          style: TextStyle(
            color: colors.textMuted,
            fontSize: 12,
            fontFamily: "monospace",
          ),
        ),
      ),
    );
    Widget text(String? line) => Expanded(
      child: ColoredBox(
        color: line == null ? empty : (tint ?? const Color(0x00000000)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            line ?? "",
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 12,
              fontFamily: "monospace",
            ),
          ),
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          number(row.leftLine),
          text(row.left),
          number(row.rightLine),
          text(row.right),
        ],
      ),
    );
  }
}

//#endregion

//#region Images

class _ImageCompare extends StatefulWidget {
  const _ImageCompare({
    required this.uid,
    required this.item,
    required this.paths,
    required this.source,
  });

  final String uid;
  final FileConflict item;
  final Map<MergeSide, String> paths;
  final ConflictSource source;

  @override
  State<_ImageCompare> createState() => _ImageCompareState();
}

class _ImageCompareState extends State<_ImageCompare> {
  late final _futures = {
    for (final side in MergeSide.values)
      side: widget.source.readBytes(widget.uid, widget.paths[side]!),
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    Widget card(MergeSide side) => _SideCard(
      side: side,
      item: widget.item,
      child: FutureBuilder<Uint8List?>(
        future: _futures[side],
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes == null) {
            return Text(
              snapshot.connectionState == ConnectionState.done
                  ? "No preview."
                  : "Loading…",
              style: TextStyle(color: colors.textSecondary, fontSize: 13),
            );
          }
          return ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.tertiaryBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stack) => Text(
                  "No preview.",
                  style: TextStyle(color: colors.textSecondary, fontSize: 13),
                ),
              ),
            ),
          );
        },
      ),
    );
    return _sideBySide(card(MergeSide.local), card(MergeSide.remote));
  }
}

//#endregion
