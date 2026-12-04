import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/music_controls/time_format.dart";

void main() {
  test("short times are mm:ss", () {
    expect(formatTimestamp(Duration.zero), "00:00");
    expect(formatTimestamp(const Duration(seconds: 81)), "01:21");
    expect(formatTimestamp(const Duration(minutes: 59, seconds: 59)), "59:59");
  });

  test("an hour or more adds hh:", () {
    expect(formatTimestamp(const Duration(hours: 1)), "01:00:00");
    expect(
      formatTimestamp(const Duration(hours: 12, minutes: 3, seconds: 4)),
      "12:03:04",
    );
  });

  test("milliseconds follow the seconds after a dot", () {
    expect(
      formatTimestamp(
        const Duration(seconds: 81, milliseconds: 5),
        showMs: true,
      ),
      "01:21.005",
    );
    expect(
      formatTimestamp(
        const Duration(hours: 1, minutes: 1, seconds: 5, milliseconds: 250),
        showMs: true,
      ),
      "01:01:05.250",
    );
  });

  test("a negative time reads as zero", () {
    expect(formatTimestamp(const Duration(seconds: -4)), "00:00");
  });
}
