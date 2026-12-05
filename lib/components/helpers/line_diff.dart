/// Line diff for the sync conflict review (Toxen3 `SyncConflicts/lineDiff.ts`).
///
/// A small LCS implementation, so no diff package is needed. Pure Dart.
library;

/// How a [DiffRow] differs between the two sides.
enum DiffRowType {
  /// Both sides have the same line.
  same,

  /// Both sides have a line here and they differ.
  changed,

  /// Only the left side has a line here.
  leftOnly,

  /// Only the right side has a line here.
  rightOnly,
}

/// One row of the side by side view. A `null` side has no line here.
final class DiffRow {
  /// Creates a row.
  const DiffRow({
    required this.type,
    required this.left,
    required this.right,
    required this.leftLine,
    required this.rightLine,
  });

  /// How the sides differ.
  final DiffRowType type;

  /// The left line, `null` when the left side has none here.
  final String? left;

  /// The right line, `null` when the right side has none here.
  final String? right;

  /// 1-based line number on the left, `null` where it has no line.
  final int? leftLine;

  /// 1-based line number on the right, `null` where it has no line.
  final int? rightLine;

  @override
  String toString() => "$type $leftLine:$left | $rightLine:$right";
}

enum _OpType { equal, remove, add }

final class _Op {
  const _Op(this.type, this.text);

  final _OpType type;
  final String text;
}

/// Line diffing: [splitLines] then [diffLines].
abstract final class LineDiff {
  /// Largest `rows * columns` the LCS table may reach after trimming the
  /// common start and end. Above it the changed middle is shown as one
  /// removed block and one added block. Unit is in cells.
  static const maxCells = 4000000;

  /// Splits [text] into lines, treating `\r\n` and `\n` the same. A trailing
  /// newline doesn't add an empty line.
  static List<String> splitLines(String text) {
    if (text.isEmpty) return const [];
    final lines = text.split(RegExp(r"\r?\n"));
    if (lines.last.isEmpty) lines.removeLast();
    return lines;
  }

  /// Diffs two line lists into aligned rows. A removed block followed by an
  /// added block is paired up as [DiffRowType.changed] rows.
  static List<DiffRow> diffLines(List<String> left, List<String> right) {
    final ops = _computeOps(left, right);
    final rows = <DiffRow>[];
    var leftLine = 0;
    var rightLine = 0;
    var i = 0;
    while (i < ops.length) {
      final op = ops[i];
      if (op.type == _OpType.equal) {
        rows.add(
          DiffRow(
            type: DiffRowType.same,
            left: op.text,
            right: op.text,
            leftLine: ++leftLine,
            rightLine: ++rightLine,
          ),
        );
        i++;
        continue;
      }
      final removed = <String>[];
      final added = <String>[];
      while (i < ops.length && ops[i].type == _OpType.remove) {
        removed.add(ops[i++].text);
      }
      while (i < ops.length && ops[i].type == _OpType.add) {
        added.add(ops[i++].text);
      }
      final paired = removed.length < added.length
          ? removed.length
          : added.length;
      for (var k = 0; k < paired; k++) {
        rows.add(
          DiffRow(
            type: DiffRowType.changed,
            left: removed[k],
            right: added[k],
            leftLine: ++leftLine,
            rightLine: ++rightLine,
          ),
        );
      }
      for (var k = paired; k < removed.length; k++) {
        rows.add(
          DiffRow(
            type: DiffRowType.leftOnly,
            left: removed[k],
            right: null,
            leftLine: ++leftLine,
            rightLine: null,
          ),
        );
      }
      for (var k = paired; k < added.length; k++) {
        rows.add(
          DiffRow(
            type: DiffRowType.rightOnly,
            left: null,
            right: added[k],
            leftLine: null,
            rightLine: ++rightLine,
          ),
        );
      }
    }
    return rows;
  }

  static List<_Op> _computeOps(List<String> a, List<String> b) {
    var start = 0;
    while (start < a.length && start < b.length && a[start] == b[start]) {
      start++;
    }
    var endA = a.length;
    var endB = b.length;
    while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
      endA--;
      endB--;
    }
    return [
      for (var i = 0; i < start; i++) _Op(_OpType.equal, a[i]),
      ..._diffMiddle(a.sublist(start, endA), b.sublist(start, endB)),
      for (var i = endA; i < a.length; i++) _Op(_OpType.equal, a[i]),
    ];
  }

  static List<_Op> _diffMiddle(List<String> a, List<String> b) {
    if (a.isEmpty) return [for (final text in b) _Op(_OpType.add, text)];
    if (b.isEmpty) return [for (final text in a) _Op(_OpType.remove, text)];
    if ((a.length + 1) * (b.length + 1) > maxCells) {
      return [
        for (final text in a) _Op(_OpType.remove, text),
        for (final text in b) _Op(_OpType.add, text),
      ];
    }

    // lcs[i][j] = length of the LCS of a[i..] and b[j..], flattened
    final width = b.length + 1;
    final lcs = List<int>.filled((a.length + 1) * width, 0);
    for (var i = a.length - 1; i >= 0; i--) {
      for (var j = b.length - 1; j >= 0; j--) {
        if (a[i] == b[j]) {
          lcs[i * width + j] = lcs[(i + 1) * width + j + 1] + 1;
        } else {
          final down = lcs[(i + 1) * width + j];
          final right = lcs[i * width + j + 1];
          lcs[i * width + j] = down > right ? down : right;
        }
      }
    }

    final ops = <_Op>[];
    var i = 0;
    var j = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        ops.add(_Op(_OpType.equal, a[i]));
        i++;
        j++;
      } else if (lcs[(i + 1) * width + j] >= lcs[i * width + j + 1]) {
        ops.add(_Op(_OpType.remove, a[i++]));
      } else {
        ops.add(_Op(_OpType.add, b[j++]));
      }
    }
    while (i < a.length) {
      ops.add(_Op(_OpType.remove, a[i++]));
    }
    while (j < b.length) {
      ops.add(_Op(_OpType.add, b[j++]));
    }
    return ops;
  }
}
