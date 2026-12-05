import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/helpers/line_diff.dart";

String _summary(List<DiffRow> rows) => [
  for (final row in rows)
    "${row.type.name}:${row.left ?? "-"}|${row.right ?? "-"}",
].join(" ");

void main() {
  group("splitLines", () {
    test("splits LF and CRLF the same", () {
      expect(LineDiff.splitLines("a\r\nb\nc"), ["a", "b", "c"]);
    });

    test("a trailing newline adds no empty line", () {
      expect(LineDiff.splitLines("a\nb\n"), ["a", "b"]);
    });

    test("empty text has no lines, a blank line stays", () {
      expect(LineDiff.splitLines(""), isEmpty);
      expect(LineDiff.splitLines("\n\n"), ["", ""]);
    });
  });

  group("diffLines", () {
    test("identical lists are all same rows with numbers", () {
      final rows = LineDiff.diffLines(["a", "b"], ["a", "b"]);
      expect(_summary(rows), "same:a|a same:b|b");
      expect(rows.last.leftLine, 2);
      expect(rows.last.rightLine, 2);
    });

    test("an empty side is all one-sided", () {
      expect(
        _summary(LineDiff.diffLines(["a", "b"], [])),
        "leftOnly:a|- leftOnly:b|-",
      );
      expect(_summary(LineDiff.diffLines([], ["x"])), "rightOnly:-|x");
      expect(LineDiff.diffLines([], []), isEmpty);
    });

    test("a replaced line is a changed row", () {
      final rows = LineDiff.diffLines(["a", "b", "c"], ["a", "B", "c"]);
      expect(_summary(rows), "same:a|a changed:b|B same:c|c");
    });

    test("an uneven block pairs what it can", () {
      final rows = LineDiff.diffLines(["a", "x", "y", "z"], ["a", "q"]);
      expect(_summary(rows), "same:a|a changed:x|q leftOnly:y|- leftOnly:z|-");
      expect(rows[2].leftLine, 3);
      expect(rows[2].rightLine, isNull);
    });

    test("an inserted line keeps later numbers aligned", () {
      final rows = LineDiff.diffLines(["a", "c"], ["a", "b", "c"]);
      expect(_summary(rows), "same:a|a rightOnly:-|b same:c|c");
      expect(rows.last.leftLine, 2);
      expect(rows.last.rightLine, 3);
    });

    test("finds the longest common subsequence in the middle", () {
      final rows = LineDiff.diffLines(
        ["1", "a", "b", "c", "d", "2"],
        ["1", "b", "d", "e", "2"],
      );
      final same = [
        for (final row in rows)
          if (row.type == DiffRowType.same) row.left,
      ];
      expect(same, ["1", "b", "d", "2"]);
    });

    test("rebuilding either side from the rows gives the input", () {
      final left = ["k", "a", "b", "b", "c", "x", "end"];
      final right = ["k", "b", "c", "c", "y", "z", "end"];
      final rows = LineDiff.diffLines(left, right);
      expect([for (final row in rows) ?row.left], left);
      expect([for (final row in rows) ?row.right], right);
    });

    test("a huge changed middle falls back to two blocks", () {
      final left = List.generate(2500, (i) => "l$i");
      final right = List.generate(2500, (i) => "r$i");
      final rows = LineDiff.diffLines(left, right);
      expect(rows, hasLength(2500));
      expect(rows.every((row) => row.type == DiffRowType.changed), isTrue);
    });
  });
}
