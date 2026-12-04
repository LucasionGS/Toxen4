import "../toxen_exception.dart";

/// A subtitle file has no usable cue at all (`SUB-01`-`SUB-04`).
///
/// Files with a few bad cues don't throw: the parsers skip what they can't
/// read and list it in `SubtitleTrack.warnings`.
class SubtitleParseException extends ToxenException {
  /// Creates an exception for the problem near [line].
  const SubtitleParseException(super.message, {this.line, super.cause});

  /// 1-based line of the first content that couldn't be read, or `null`.
  final int? line;
}
