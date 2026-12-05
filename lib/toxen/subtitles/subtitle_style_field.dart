import "subtitle_track.dart";

/// One option of a [SubtitleStyle], for editors that change a style field by
/// field (Toxen3 `SubtitleOptions` keys).
enum SubtitleStyleField {
  /// [SubtitleStyle.color].
  color,

  /// [SubtitleStyle.font].
  font,

  /// [SubtitleStyle.fontSize].
  fontSize,

  /// [SubtitleStyle.outlineColor].
  outlineColor,

  /// [SubtitleStyle.verticalPosition].
  verticalPosition,

  /// [SubtitleStyle.bold].
  bold,

  /// [SubtitleStyle.italic].
  italic,
}

/// Reading and replacing one [SubtitleStyleField] of a [SubtitleStyle].
extension SubtitleStyleFields on SubtitleStyle {
  /// The value of [field]: a `String`, `double` or `bool`, or `null` when it
  /// is unset.
  Object? valueOf(SubtitleStyleField field) {
    return switch (field) {
      SubtitleStyleField.color => color,
      SubtitleStyleField.font => font,
      SubtitleStyleField.fontSize => fontSize,
      SubtitleStyleField.outlineColor => outlineColor,
      SubtitleStyleField.verticalPosition => verticalPosition,
      SubtitleStyleField.bold => bold,
      SubtitleStyleField.italic => italic,
    };
  }

  /// This style with [field] set to [value], or unset when [value] is `null`
  /// (or an empty string). A [value] of the wrong type unsets it too.
  SubtitleStyle withField(SubtitleStyleField field, Object? value) {
    final text = value is String && value.isNotEmpty ? value : null;
    final number = value is num ? value.toDouble() : null;
    final flag = value is bool ? value : null;
    return SubtitleStyle(
      color: field == SubtitleStyleField.color ? text : color,
      font: field == SubtitleStyleField.font ? text : font,
      fontSize: field == SubtitleStyleField.fontSize ? number : fontSize,
      bold: field == SubtitleStyleField.bold ? flag : bold,
      italic: field == SubtitleStyleField.italic ? flag : italic,
      outlineColor: field == SubtitleStyleField.outlineColor
          ? text
          : outlineColor,
      verticalPosition: field == SubtitleStyleField.verticalPosition
          ? number
          : verticalPosition,
    );
  }
}
