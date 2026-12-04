import "package:flutter/painting.dart";

import "../../toxen/subtitles/subtitle_markup.dart";
import "../../toxen/subtitles/subtitle_track.dart";
import "css_color.dart";

/// Defaults of a cue and the sizes the overlay is laid out with (Toxen3
/// `Subtitles.scss`, `SubtitlesController.ts:84-96`, design §4.21).
abstract final class SubtitleDefaults {
  /// Font size of a cue without `fontSize`, px.
  static const fontSize = 24.0;

  /// Font size forced in the mini-player, px.
  static const miniplayerFontSize = 16.0;

  /// Line height of the app's body text, which cue lines inherit.
  static const lineHeight = 1.55;

  /// Blur of the glow behind the text (`text-shadow: 0 0 10px`), px.
  static const glowBlur = 10.0;

  /// Colour of the text when the cue sets none.
  static const color = Color(0xFFFFFFFF);

  /// Colour of the glow when the cue sets no `outlineColor`.
  static const glowColor = Color(0xFF000000);

  /// The family drawn for Toxen3's default, Arial.
  static const family = "Roboto";
}

/// The text of [cue] as spans, styled by [style] (the cue's resolved style,
/// `SubtitleTrack.styleOf`), with the inline tags of the text applied.
///
/// With [miniplayer] every run is drawn at 16 px, as Toxen3's `!important`
/// rule does.
TextSpan buildSubtitleSpan(
  SubtitleCue cue,
  SubtitleStyle style, {
  bool miniplayer = false,
}) {
  final base = subtitleBaseStyle(style, miniplayer: miniplayer);
  return TextSpan(
    style: base,
    children: [
      for (final run in parseSubtitleMarkup(cue.text))
        TextSpan(text: run.text, style: _runStyle(run, miniplayer)),
    ],
  );
}

/// The style every run of a cue inherits: colour, font, size, weight, italic
/// and the glow from [style], with Toxen3's defaults for what is `null`.
TextStyle subtitleBaseStyle(SubtitleStyle style, {bool miniplayer = false}) {
  final color = parseSubtitleColor(style.color ?? "") ?? SubtitleDefaults.color;
  final glow =
      parseSubtitleColor(style.outlineColor ?? "") ??
      SubtitleDefaults.glowColor;
  final families = _families(style.font);
  return TextStyle(
    color: color,
    fontFamily: families.first,
    fontFamilyFallback: [...families.skip(1), SubtitleDefaults.family],
    fontSize: miniplayer
        ? SubtitleDefaults.miniplayerFontSize
        : style.fontSize ?? SubtitleDefaults.fontSize,
    fontWeight: style.bold == true ? FontWeight.w700 : FontWeight.w400,
    fontStyle: style.italic == true ? FontStyle.italic : FontStyle.normal,
    height: SubtitleDefaults.lineHeight,
    decoration: TextDecoration.none,
    shadows: [Shadow(color: glow, blurRadius: SubtitleDefaults.glowBlur)],
  );
}

TextStyle _runStyle(SubtitleRun run, bool miniplayer) {
  final color = run.color == null ? null : parseSubtitleColor(run.color!);
  final families = run.font == null ? null : _families(run.font);
  final fontSize = run.fontSize;
  return TextStyle(
    color: color,
    fontFamily: families?.first,
    fontFamilyFallback: families == null
        ? null
        : [...families.skip(1), SubtitleDefaults.family],
    fontSize: miniplayer || fontSize == null ? null : fontSize,
    fontWeight: run.bold ? FontWeight.w700 : null,
    fontStyle: run.italic ? FontStyle.italic : null,
    decoration: TextDecoration.combine([
      if (run.underline) TextDecoration.underline,
      if (run.strikethrough) TextDecoration.lineThrough,
    ]),
  );
}

/// The families of a CSS `font-family` list, quotes removed. Arial, Toxen3's
/// default, and no font at all are drawn with Roboto.
List<String> _families(String? font) {
  final names = [
    for (final name in (font ?? "").split(","))
      name.trim().replaceAll(RegExp("^[\"']|[\"']\$"), ""),
  ].where((name) => name.isNotEmpty).toList();
  if (names.isEmpty) return const [SubtitleDefaults.family];
  return [
    for (final name in names)
      name.toLowerCase() == "arial" ? SubtitleDefaults.family : name,
  ];
}
