import "dart:math";

import "theme_model.dart";
import "theme_style_template.dart";

/// What [mapCssVariables] found in a block of CSS.
final class CssMappingResult {
  /// Creates a result.
  const CssMappingResult({required this.styles, required this.dropped});

  /// The colour of each `ThemeStyleTemplate` key a `--variable` declaration
  /// set.
  final Map<String, ThemeColorValue> styles;

  /// Everything that wasn't mapped, one readable line per rule or
  /// declaration, for the import report.
  final List<String> dropped;
}

/// Maps the CSS variable declarations of a Toxen3 `customCSS` / `custom.css`
/// to theme style keys (`docs/PLAN.md` §4.2, `THM-02`).
///
/// Only declarations inside `:root`, `html` and `body` rules count. A value
/// may be `#rgb`, `#rrggbb`, `#rrggbbaa`, `rgb(...)`, `rgba(...)`, `hsl(...)`
/// or `var(--other)`; the alpha is dropped because Toxen fixes it per
/// field. Derived variables (`--accent-color-rgb`, `--accent-color-dim`,
/// `--primary-bg-rgb` …), unknown variables, ordinary properties and every
/// other rule go to [CssMappingResult.dropped]. Later declarations win, as
/// in CSS.
CssMappingResult mapCssVariables(String css) {
  final styles = <String, ThemeColorValue>{};
  final dropped = <String>[];
  final variables = <String, ThemeColorValue>{};

  for (final rule in _splitRules(_stripComments(css))) {
    if (!rule.hasBody) {
      dropped.add(_oneLine(rule.prelude));
      continue;
    }
    if (!_isRootSelector(rule.prelude)) {
      dropped.add("${_oneLine(rule.prelude)} { ${_clip(rule.body)} }");
      continue;
    }
    for (final declaration in _splitDeclarations(rule.body)) {
      _mapDeclaration(declaration, styles, variables, dropped);
    }
  }
  return CssMappingResult(styles: styles, dropped: dropped);
}

/// Parses a CSS colour (`#b6ffba`, `rgb(182 255 186 / 50%)`, `hsl(…)`, or a
/// bare `r, g, b`) to its opaque RGB, or `null` when it isn't one.
ThemeColorValue? parseCssColor(String value) {
  var text = value.trim().toLowerCase();
  text = text.replaceAll(RegExp(r"\s*!important$"), "");
  if (text.startsWith("#")) return _parseHex(text.substring(1));
  final function = RegExp(r"^(rgba?|hsla?)\((.*)\)$").firstMatch(text);
  if (function != null) {
    final arguments = _splitArguments(function.group(2)!);
    return function.group(1)!.startsWith("rgb")
        ? _rgbFromArguments(arguments)
        : _hslFromArguments(arguments);
  }
  return _rgbFromArguments(_splitArguments(text), allowBare: true);
}

/// `#rrggbb` for [color].
String formatThemeHex(ThemeColorValue color) {
  String channel(int value) => value.toRadixString(16).padLeft(2, "0");
  return "#${channel(color.r)}${channel(color.g)}${channel(color.b)}";
}

//#region Rules

final class _Rule {
  const _Rule(this.prelude, this.body, {required this.hasBody});

  final String prelude;
  final String body;
  final bool hasBody;
}

String _stripComments(String css) =>
    css.replaceAll(RegExp(r"/\*.*?\*/", dotAll: true), "");

/// Splits [css] into top-level rules. A statement without a body
/// (`@import "x";`) has `hasBody` false.
List<_Rule> _splitRules(String css) {
  final rules = <_Rule>[];
  var start = 0;
  var depth = 0;
  var bodyStart = 0;
  String? quote;
  for (var i = 0; i < css.length; i++) {
    final char = css[i];
    if (quote != null) {
      if (char == "\\") {
        i++;
      } else if (char == quote) {
        quote = null;
      }
      continue;
    }
    if (char == '"' || char == "'") {
      quote = char;
    } else if (char == "{") {
      if (depth == 0) bodyStart = i + 1;
      depth++;
    } else if (char == "}" && depth > 0) {
      depth--;
      if (depth == 0) {
        rules.add(
          _Rule(
            css.substring(start, bodyStart - 1).trim(),
            css.substring(bodyStart, i).trim(),
            hasBody: true,
          ),
        );
        start = i + 1;
      }
    } else if (char == ";" && depth == 0) {
      final statement = css.substring(start, i).trim();
      if (statement.isNotEmpty) {
        rules.add(_Rule(statement, "", hasBody: false));
      }
      start = i + 1;
    }
  }
  final rest = css.substring(start).trim();
  if (rest.isNotEmpty) rules.add(_Rule(rest, "", hasBody: false));
  return rules;
}

bool _isRootSelector(String selector) {
  if (selector.startsWith("@")) return false;
  const roots = {":root", "html", "body", "html:root"};
  return selector
      .split(",")
      .map((part) => part.trim().toLowerCase())
      .every(roots.contains);
}

/// Splits a rule body at `;`, ignoring semicolons in quotes and parentheses
/// (`url(data:image/png;base64,…)`).
List<String> _splitDeclarations(String body) {
  final parts = <String>[];
  var start = 0;
  var depth = 0;
  String? quote;
  for (var i = 0; i < body.length; i++) {
    final char = body[i];
    if (quote != null) {
      if (char == "\\") {
        i++;
      } else if (char == quote) {
        quote = null;
      }
    } else if (char == '"' || char == "'") {
      quote = char;
    } else if (char == "(") {
      depth++;
    } else if (char == ")") {
      depth = max(0, depth - 1);
    } else if (char == ";" && depth == 0) {
      parts.add(body.substring(start, i));
      start = i + 1;
    }
  }
  parts.add(body.substring(start));
  return [
    for (final part in parts)
      if (part.trim().isNotEmpty) part.trim(),
  ];
}

//#endregion

//#region Declarations

void _mapDeclaration(
  String declaration,
  Map<String, ThemeColorValue> styles,
  Map<String, ThemeColorValue> variables,
  List<String> dropped,
) {
  final colon = declaration.indexOf(":");
  if (colon < 0) {
    dropped.add(_oneLine(declaration));
    return;
  }
  final property = declaration.substring(0, colon).trim();
  final value = declaration.substring(colon + 1).trim();
  final line = "$property: ${_oneLine(value)}";
  if (!property.startsWith("--")) {
    dropped.add(line);
    return;
  }
  final field = ThemeStyleTemplate.byCssVariable(property);
  if (field == null) {
    final note = _derivedNote(property);
    dropped.add(note == null ? line : "$line ($note)");
    return;
  }
  if (field.isDerived) {
    dropped.add("$line (derived from --accent-color)");
    return;
  }
  final color = parseCssColor(_resolveVariables(value, variables));
  if (color == null) {
    dropped.add("$line (not a colour Toxen understands)");
    return;
  }
  styles[field.key] = color;
  variables[property] = color;
}

/// Replaces `var(--name)` and `var(--name, fallback)` in [value] with the
/// colour mapped earlier, or the field's default.
String _resolveVariables(String value, Map<String, ThemeColorValue> variables) {
  return value.replaceAllMapped(
    RegExp(r"var\(\s*(--[\w-]+)\s*(?:,\s*([^)]*))?\)"),
    (match) {
      final name = match.group(1)!;
      final known =
          variables[name] ??
          ThemeStyleTemplate.byCssVariable(name)?.defaultValue;
      if (known != null) return formatThemeHex(known);
      return match.group(2)?.trim() ?? match.group(0)!;
    },
  );
}

String? _derivedNote(String property) {
  const derived = {
    "--accent-color-dim",
    "--accent-color-hover",
    "--accent-color-active",
  };
  if (derived.contains(property)) return "derived from --accent-color";
  if (property == "--primary-bg-rgb" || property == "--text-primary-rgb") {
    return "derived";
  }
  return null;
}

//#endregion

//#region Colours

ThemeColorValue? _parseHex(String digits) {
  if (!RegExp(r"^[0-9a-f]+$").hasMatch(digits)) return null;
  switch (digits.length) {
    case 3:
    case 4:
      int channel(int index) => int.parse(digits[index] * 2, radix: 16);
      return (r: channel(0), g: channel(1), b: channel(2));
    case 6:
    case 8:
      int channel(int index) =>
          int.parse(digits.substring(index * 2, index * 2 + 2), radix: 16);
      return (r: channel(0), g: channel(1), b: channel(2));
    default:
      return null;
  }
}

/// The arguments of `rgb(1, 2, 3, 0.5)` or `rgb(1 2 3 / 50%)` without the
/// alpha.
List<String> _splitArguments(String text) {
  final withoutAlpha = text.split("/").first;
  return withoutAlpha
      .split(RegExp(r"[\s,]+"))
      .where((part) => part.isNotEmpty)
      .toList();
}

ThemeColorValue? _rgbFromArguments(
  List<String> arguments, {
  bool allowBare = false,
}) {
  if (arguments.length < 3 || arguments.length > 4) return null;
  if (allowBare && arguments.length != 3) return null;
  final channels = <int>[];
  for (final argument in arguments.take(3)) {
    final percent = argument.endsWith("%");
    final number = double.tryParse(
      percent ? argument.substring(0, argument.length - 1) : argument,
    );
    if (number == null) return null;
    channels.add((percent ? number * 255 / 100 : number).round().clamp(0, 255));
  }
  return (r: channels[0], g: channels[1], b: channels[2]);
}

ThemeColorValue? _hslFromArguments(List<String> arguments) {
  if (arguments.length < 3 || arguments.length > 4) return null;
  final hue = double.tryParse(arguments[0].replaceAll("deg", ""));
  final saturation = _percent(arguments[1]);
  final lightness = _percent(arguments[2]);
  if (hue == null || saturation == null || lightness == null) return null;
  final chroma = (1 - (2 * lightness - 1).abs()) * saturation;
  final sector = (((hue % 360) + 360) % 360) / 60;
  final second = chroma * (1 - (sector % 2 - 1).abs());
  final (red, green, blue) = switch (sector.floor()) {
    0 => (chroma, second, 0.0),
    1 => (second, chroma, 0.0),
    2 => (0.0, chroma, second),
    3 => (0.0, second, chroma),
    4 => (second, 0.0, chroma),
    _ => (chroma, 0.0, second),
  };
  final match = lightness - chroma / 2;
  int channel(double value) => ((value + match) * 255).round().clamp(0, 255);
  return (r: channel(red), g: channel(green), b: channel(blue));
}

double? _percent(String text) {
  if (!text.endsWith("%")) return null;
  final number = double.tryParse(text.substring(0, text.length - 1));
  return number == null ? null : (number / 100).clamp(0.0, 1.0);
}

//#endregion

String _oneLine(String text) => text.replaceAll(RegExp(r"\s+"), " ").trim();

String _clip(String text) {
  final line = _oneLine(text);
  return line.length <= 60 ? line : "${line.substring(0, 57)}...";
}
