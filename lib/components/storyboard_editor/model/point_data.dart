import "../../../toxen/storyboard/storyboard_values.dart";

/// Pure helpers for the `point` and `path` argument values (`[x, y]` and
/// `[[x, y], ...]`) that the inspector editors and the preview handles share.
abstract final class PointData {
  /// How many decimals a stored coordinate keeps. [roundFraction] assumes 3.
  static const decimals = 3;

  /// [value] limited to `0..1`.
  static double clampFraction(double value) {
    if (value.isNaN) return 0;
    return value.clamp(0.0, 1.0);
  }

  /// [value] limited to `0..1` and rounded to [decimals], as it is stored.
  static double roundFraction(double value) {
    const scale = 1000.0;
    return (clampFraction(value) * scale).roundToDouble() / scale;
  }

  /// [point] clamped to the background and rounded to [decimals].
  static StoryboardPoint normalize(StoryboardPoint point) =>
      (x: roundFraction(point.x), y: roundFraction(point.y));

  /// The points of a `path` value. Entries that aren't `[x, y]` are skipped.
  /// A value that isn't a list gives null, so callers can tell "unset" from
  /// "empty".
  static List<StoryboardPoint>? tryPath(Object? value) {
    if (value is! List) return null;
    return [for (final entry in value) ?tryStoryboardPoint(entry)];
  }

  /// [points] as `.tsb` data, `[[x, y], ...]`.
  static List<List<double>> pathData(List<StoryboardPoint> points) => [
    for (final point in points) storyboardPointData(point),
  ];

  /// [points] with [point] added at the end.
  static List<StoryboardPoint> appended(
    List<StoryboardPoint> points,
    StoryboardPoint point,
  ) => [...points, point];

  /// [points] without the one at [index]. An index out of range changes
  /// nothing.
  static List<StoryboardPoint> removedAt(
    List<StoryboardPoint> points,
    int index,
  ) {
    if (index < 0 || index >= points.length) return points;
    return [...points]..removeAt(index);
  }

  /// [points] with the one at [index] replaced by [point].
  static List<StoryboardPoint> replacedAt(
    List<StoryboardPoint> points,
    int index,
    StoryboardPoint point,
  ) {
    if (index < 0 || index >= points.length) return points;
    return [...points]..[index] = point;
  }

  /// [value] shown in a field: [decimals] decimals without trailing zeros.
  static String format(double value) {
    return value
        .toStringAsFixed(decimals)
        .replaceFirst(RegExp(r"0+$"), "")
        .replaceFirst(RegExp(r"\.$"), "");
  }
}
