import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/subtitles/subtitle_timestamp.dart";

void main() {
  group("formatEditorTimestamp", () {
    test("shows minutes, seconds and milliseconds", () {
      expect(formatEditorTimestamp(Duration.zero), "00:00.000");
      expect(
        formatEditorTimestamp(const Duration(minutes: 1, milliseconds: 250)),
        "01:00.250",
      );
    });

    test("adds hours from one hour on", () {
      expect(
        formatEditorTimestamp(const Duration(hours: 1, seconds: 5)),
        "01:00:05.000",
      );
    });

    test("shows a negative time as zero", () {
      expect(formatEditorTimestamp(const Duration(seconds: -3)), "00:00.000");
    });
  });

  group("parseEditorTimestamp", () {
    test("reads what it writes", () {
      for (final time in const [
        Duration.zero,
        Duration(minutes: 3, seconds: 7, milliseconds: 9),
        Duration(hours: 2, minutes: 1, seconds: 1, milliseconds: 1),
      ]) {
        expect(parseEditorTimestamp(formatEditorTimestamp(time)), time);
      }
    });

    test("accepts seconds only, minutes and seconds, and short fractions", () {
      expect(parseEditorTimestamp("5"), const Duration(seconds: 5));
      expect(
        parseEditorTimestamp("1:05"),
        const Duration(minutes: 1, seconds: 5),
      );
      expect(
        parseEditorTimestamp(" 2.5 "),
        const Duration(seconds: 2, milliseconds: 500),
      );
      expect(
        parseEditorTimestamp("0:01.123456"),
        const Duration(seconds: 1, milliseconds: 123),
      );
    });

    test("rejects text that isn't a time", () {
      for (final text in ["", "abc", "1:", ":5", "1.2.3", "-4", "1::2"]) {
        expect(parseEditorTimestamp(text), isNull, reason: text);
      }
    });
  });
}
