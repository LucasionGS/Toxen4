/// Writes plain Dart values as YAML the way js-yaml 5's `dump` does with its
/// default options, so a `.tsb` saved by Toxen4 has the same bytes as one
/// Toxen3 saves (`StoryboardParser.save`, `SB-01`).
///
/// A port of js-yaml's presenter (`src/ast/presenter.ts`) and the implicit
/// tags of its `DUMP_SCHEMA` for the values a storyboard holds: maps with
/// string keys, lists, strings, numbers, booleans and null. Defaults: indent
/// 2, line width 80, single quotes, block collections, no anchors.
/// `test/toxen/storyboard/yaml_dump_test.dart` compares it with js-yaml's
/// output.
library;

/// Dumps [value] as one YAML document ending in a newline. Map keys are
/// written with `toString`, as JavaScript object keys are strings.
///
/// Throws an [ArgumentError] for a value that isn't a map, list, string,
/// number, boolean or null.
String dumpYaml(Object? value) {
  // js-yaml's `...` end marker follows only scalars loaded with a block
  // style, which plain values never have
  return "${_writeNode(0, value, block: true, compact: true)}\n";
}

/// Writes a number as JavaScript's `Number.prototype.toString` does, with
/// js-yaml's float fix-ups (`1.e+21`, `-0.0`, `.nan`, `.inf`).
String dumpYamlNumber(num value) {
  if (value is int) return "$value";
  final number = value.toDouble();
  if (number.isNaN) return ".nan";
  if (number == double.infinity) return ".inf";
  if (number == double.negativeInfinity) return "-.inf";
  if (number == 0 && number.isNegative) return "-0.0";
  var text = number.toString();
  // Dart writes integral doubles below 1e21 as "30.0"; JavaScript as "30"
  if (text.endsWith(".0")) text = text.substring(0, text.length - 2);
  final exponent = RegExp(r"^[-+]?[0-9]+e").firstMatch(text);
  if (exponent != null) text = text.replaceFirst("e", ".e");
  return text;
}

//#region Nodes

const _indent = 2;
const _lineWidth = 80;

String _writeNode(
  int level,
  Object? node, {
  bool block = false,
  bool compact = false,
  bool isKey = false,
}) {
  if (node is Map) {
    if (block && node.isNotEmpty) {
      return _writeBlockMapping(level, node, compact);
    }
    return _writeFlowMapping(level, node);
  }
  if (node is List) {
    if (block && node.isNotEmpty) {
      return _writeBlockSequence(level, node, compact);
    }
    return _writeFlowSequence(level, node);
  }
  if (node == null) return "null";
  if (node is bool) return node ? "true" : "false";
  if (node is num) return dumpYamlNumber(node);
  if (node is String) return _writeString(level, node, isKey, block);
  throw ArgumentError.value(node, "node", "Can't be written as YAML");
}

String _writeFlowSequence(int level, List<Object?> node) {
  final items = [for (final item in node) _writeNode(level, item)];
  return "[${items.join(", ")}]";
}

String _writeFlowMapping(int level, Map<Object?, Object?> node) {
  final pairs = <String>[];
  node.forEach((key, value) {
    final keyText = _writeNode(level, "$key", isKey: true);
    final explicit = keyText.length > 1024;
    final valueText = _writeNode(level, value);
    pairs.add(
      "${explicit ? "? " : ""}$keyText:${valueText.isEmpty ? "" : " "}"
      "$valueText",
    );
  });
  return "{${pairs.join(", ")}}";
}

String _writeBlockSequence(int level, List<Object?> node, bool compact) {
  final result = StringBuffer();
  for (final item in node) {
    final text = _writeNode(level + 1, item, block: true, compact: true);
    if (!compact || result.isNotEmpty) result.write(_nextLine(level));
    result.write(text.isEmpty || text.startsWith("\n") ? "-" : "- ");
    result.write(text);
  }
  return result.toString();
}

String _writeBlockMapping(int level, Map<Object?, Object?> node, bool compact) {
  final result = StringBuffer();
  node.forEach((rawKey, value) {
    final key = "$rawKey";
    final pair = StringBuffer();
    if (!compact || result.isNotEmpty) pair.write(_nextLine(level));
    final keyText = _writeNode(
      level + 1,
      key,
      block: true,
      compact: true,
      isKey: true,
    );
    final explicit = key.contains("\n") || keyText.length > 1024;
    if (explicit) pair.write(keyText.startsWith("\n") ? "?" : "? ");
    pair.write(keyText);
    if (explicit) pair.write(_nextLine(level));
    final valueText = _writeNode(
      level + 1,
      value,
      block: true,
      compact: explicit,
    );
    pair.write(valueText.isEmpty || valueText.startsWith("\n") ? ":" : ": ");
    pair.write(valueText);
    result.write(pair);
  });
  return result.toString();
}

String _nextLine(int level) => "\n${" " * (_indent * level)}";

//#endregion

//#region Scalars

enum _Style { plain, single, literal, folded, double }

final class _Layout {
  const _Layout(this.indent, this.blockIndent, this.lineWidth);

  final int indent;
  final int blockIndent;
  final int lineWidth;
}

_Layout _layout(int level) {
  final indent = _indent * (level < 1 ? 1 : level);
  final width = _lineWidth - indent;
  return _Layout(
    indent,
    level == 0 ? _indent + 1 : _indent,
    width > 40 ? width : 40,
  );
}

String _writeString(int level, String string, bool isKey, bool inBlock) {
  final layout = _layout(level);
  final _Style style;
  if (string.isEmpty) {
    // The empty string resolves to null, so it is always quoted
    style = _Style.single;
  } else {
    final chosen = _chooseStyle(string, layout, isKey || !inBlock);
    style = chosen == _Style.plain && _resolvesToNonString(string)
        ? _Style.single
        : chosen;
  }
  return _render(string, style, layout);
}

_Style _chooseStyle(String string, _Layout layout, bool singleLineOnly) {
  final lineWidth = layout.lineWidth;
  var hasLineBreak = false;
  var hasFoldableLine = false;
  var previousLineBreak = -1;
  var prev = -1;
  var plain =
      !_startsWithDocumentSeparator(string) &&
      _isPlainSafeAtStart(string) &&
      _isPlainSafeLast(_codePointBefore(string, string.length));
  var i = 0;
  while (i < string.length) {
    final char = _codePointAt(string, i);
    if (!singleLineOnly && char == _lineFeed) {
      hasLineBreak = true;
      hasFoldableLine =
          hasFoldableLine ||
          (i - previousLineBreak - 1 > lineWidth &&
              !_isMoreIndented(string, previousLineBreak + 1));
      previousLineBreak = i;
    } else if (!_isPrintable(char)) {
      return _Style.double;
    }
    plain = plain && _isPlainSafe(char, prev);
    prev = char;
    i += char >= 0x10000 ? 2 : 1;
  }
  if (!singleLineOnly) {
    hasFoldableLine =
        hasFoldableLine ||
        (i - previousLineBreak - 1 > lineWidth &&
            !_isMoreIndented(string, previousLineBreak + 1));
  }
  if (!hasLineBreak && !hasFoldableLine) {
    return plain ? _Style.plain : _Style.single;
  }
  return hasFoldableLine ? _Style.folded : _Style.literal;
}

String _render(String string, _Style style, _Layout layout) {
  switch (style) {
    case _Style.plain:
      return _encodeFlowBreaks(string, layout.indent);
    case _Style.single:
      return "'${_encodeFlowBreaks(string, layout.indent).replaceAll("'", "''")}'";
    case _Style.literal:
      return "|${_blockHeader(string, layout.blockIndent)}"
          "${_dropEndingNewline(_indentString(string, layout.indent))}";
    case _Style.folded:
      return ">${_blockHeader(string, layout.blockIndent)}"
          "${_dropEndingNewline(_indentString(_foldBlock(string, layout.lineWidth), layout.indent))}";
    case _Style.double:
      return "\"${_escape(string)}\"";
  }
}

String _blockHeader(String string, int indentPerLevel) {
  final indicator = RegExp(r"^\n* ").hasMatch(string) ? "$indentPerLevel" : "";
  final clip = string.endsWith("\n");
  final keep =
      clip &&
      ((string.length >= 2 && string[string.length - 2] == "\n") ||
          string == "\n");
  return "$indicator${keep ? "+" : (clip ? "" : "-")}\n";
}

String _encodeFlowBreaks(String string, int indent) {
  final first = string.indexOf("\n");
  if (first == -1) return string;
  final pad = " " * indent;
  final result = StringBuffer(string.substring(0, first));
  for (final match in RegExp(r"(\n+)([^\n]*)").allMatches(string, first)) {
    result
      ..write("\n" * (match.group(1)!.length + 1))
      ..write(pad)
      ..write(match.group(2));
  }
  return result.toString();
}

String _indentString(String string, int spaces) {
  final pad = " " * spaces;
  final result = StringBuffer();
  var position = 0;
  while (position < string.length) {
    final next = string.indexOf("\n", position);
    final String line;
    if (next == -1) {
      line = string.substring(position);
      position = string.length;
    } else {
      line = string.substring(position, next + 1);
      position = next + 1;
    }
    if (line.isNotEmpty && line != "\n") result.write(pad);
    result.write(line);
  }
  return result.toString();
}

String _dropEndingNewline(String string) =>
    string.endsWith("\n") ? string.substring(0, string.length - 1) : string;

bool _isMoreIndented(String string, int index) {
  if (index < 0 || index >= string.length) return false;
  final char = string[index];
  return char == " " || char == "\t";
}

String _foldBlock(String string, int width) {
  var nextLineFeed = string.indexOf("\n");
  if (nextLineFeed == -1) nextLineFeed = string.length;
  final result = StringBuffer(
    _foldLine(string.substring(0, nextLineFeed), width),
  );
  var prevMoreIndented = string.startsWith("\n") || _isMoreIndented(string, 0);
  for (final match in RegExp(
    r"(\n+)([^\n]*)",
  ).allMatches(string, nextLineFeed)) {
    final prefix = match.group(1)!;
    final line = match.group(2)!;
    final moreIndented = line.isNotEmpty && _isMoreIndented(line, 0);
    result
      ..write(prefix)
      ..write(!prevMoreIndented && !moreIndented && line.isNotEmpty ? "\n" : "")
      ..write(_foldLine(line, width));
    prevMoreIndented = moreIndented;
  }
  return result.toString();
}

String _foldLine(String line, int width) {
  if (line.isEmpty || _isMoreIndented(line, 0)) return line;
  var start = 0;
  var curr = 0;
  final result = StringBuffer();
  for (final match in RegExp(r" [^ \t]").allMatches(line)) {
    final next = match.start;
    if (next - start > width) {
      final end = curr > start ? curr : next;
      result
        ..write("\n")
        ..write(line.substring(start, end));
      start = end + 1;
    }
    curr = next;
  }
  result.write("\n");
  if (line.length - start > width && curr > start) {
    result
      ..write(line.substring(start, curr))
      ..write("\n")
      ..write(line.substring(curr + 1));
  } else {
    result.write(line.substring(start));
  }
  return result.toString().substring(1);
}

const _escapes = {
  0x00: r"\0",
  0x07: r"\a",
  0x08: r"\b",
  0x09: r"\t",
  0x0A: r"\n",
  0x0B: r"\v",
  0x0C: r"\f",
  0x0D: r"\r",
  0x1B: r"\e",
  0x22: r'\"',
  0x5C: r"\\",
  0x85: r"\N",
  0xA0: r"\_",
  0x2028: r"\L",
  0x2029: r"\P",
};

String _escape(String string) {
  final result = StringBuffer();
  var i = 0;
  while (i < string.length) {
    final char = _codePointAt(string, i);
    final width = char >= 0x10000 ? 2 : 1;
    final escape = _escapes[char];
    if (escape != null) {
      result.write(escape);
    } else if (_isPrintable(char)) {
      result.write(string.substring(i, i + width));
    } else {
      final hex = char.toRadixString(16).toUpperCase();
      final isByte = char <= 0xFF;
      result.write(
        "\\${isByte ? "x" : "u"}${hex.padLeft(isByte ? 2 : 4, "0")}",
      );
    }
    i += width;
  }
  return result.toString();
}

//#endregion

//#region Characters

const _tab = 0x09;
const _lineFeed = 0x0A;
const _carriageReturn = 0x0D;
const _space = 0x20;
const _bom = 0xFEFF;

int _codePointAt(String string, int index) {
  final first = string.codeUnitAt(index);
  if (first >= 0xD800 && first <= 0xDBFF && index + 1 < string.length) {
    final second = string.codeUnitAt(index + 1);
    if (second >= 0xDC00 && second <= 0xDFFF) {
      return (first - 0xD800) * 0x400 + second - 0xDC00 + 0x10000;
    }
  }
  return first;
}

/// js-yaml reads the last character with `codePointAt(length - 1)`, which
/// gives the lone low surrogate of a pair.
int _codePointBefore(String string, int end) => _codePointAt(string, end - 1);

bool _isWhitespace(int c) => c == _space || c == _tab;

bool _isPrintable(int c) =>
    (c >= 0x20 && c <= 0x7E) ||
    (c >= 0xA1 && c <= 0xD7FF && c != 0x2028 && c != 0x2029) ||
    (c >= 0xE000 && c <= 0xFFFD && c != _bom) ||
    (c >= 0x10000 && c <= 0x10FFFF);

bool _isNsCharOrWhitespace(int c) =>
    _isPrintable(c) && c != _bom && c != _carriageReturn && c != _lineFeed;

/// Inside a block: flow indicators are allowed, `#` only after a non-space
/// and `:` only before a non-space.
bool _isPlainSafe(int c, int prev) {
  final isNsCharOrWhitespace = _isNsCharOrWhitespace(c);
  final isNsChar = isNsCharOrWhitespace && !_isWhitespace(c);
  return (isNsCharOrWhitespace &&
          c != 0x23 && // #
          !(prev == 0x3A && !isNsChar)) || // :
      (_isNsCharOrWhitespace(prev) && !_isWhitespace(prev) && c == 0x23) ||
      (prev == 0x3A && isNsChar);
}

bool _isPlainSafeFirst(int c) =>
    _isPrintable(c) &&
    c != _bom &&
    !_isWhitespace(c) &&
    !"-?:,[]{}#&*!|=>'\"%@`".codeUnits.contains(c);

bool _isPlainSafeAtStart(String string) {
  final first = _codePointAt(string, 0);
  if (_isPlainSafeFirst(first)) return true;
  if (string.length > 1 && (first == 0x2D || first == 0x3F || first == 0x3A)) {
    final second = _codePointAt(string, 1);
    return !_isWhitespace(second) && _isPlainSafe(second, first);
  }
  return false;
}

bool _isPlainSafeLast(int c) => !_isWhitespace(c) && c != 0x3A;

bool _startsWithDocumentSeparator(String string) {
  if (string.length < 3) return false;
  final marker = string.codeUnitAt(0);
  if ((marker != 0x2D && marker != 0x2E) ||
      string.codeUnitAt(1) != marker ||
      string.codeUnitAt(2) != marker) {
    return false;
  }
  if (string.length == 3) return true;
  final following = string.codeUnitAt(3);
  return _isWhitespace(following) ||
      following == _carriageReturn ||
      following == _lineFeed;
}

//#endregion

//#region Implicit tags

/// Whether a plain [string] would load as something other than a string
/// under js-yaml's `DUMP_SCHEMA` (YAML 1.1 plus the core schema), so it must
/// be quoted.
bool _resolvesToNonString(String string) =>
    _nullValues.contains(string) ||
    _boolValues.contains(string) ||
    string == "<<" ||
    _isInt(string) ||
    _isFloat(string) ||
    _isTimestamp(string);

const _nullValues = {"", "~", "null", "Null", "NULL"};

const _boolValues = {
  "true", "True", "TRUE", "y", "Y", "yes", "Yes", "YES", "on", "On", "ON", //
  "false", "False", "FALSE", "n", "N", "no", "No", "NO", "off", "Off", "OFF",
};

final _yaml11Int = RegExp(
  r"^(?:[-+]?0b[0-1_]+|[-+]?0[0-7_]+|[-+]?0x[0-9a-fA-F_]+|"
  r"[-+]?[0-9][0-9_]*(?::[0-5]?[0-9])+|[-+]?(?:0|[1-9][0-9_]*))$",
);
final _coreInt = RegExp(r"^(?:0o[0-7]+|0x[0-9a-fA-F]+|[-+]?[0-9]+)$");
final _yaml11Float = RegExp(
  r"^(?:[-+]?(?:(?:[0-9][0-9_]*)?\.[0-9_]*)(?:[eE][-+][0-9]+)?|"
  r"[-+]?[0-9][0-9_]*(?::[0-5]?[0-9])+\.[0-9_]*|[-+]?\.(?:inf|Inf|INF)|"
  r"\.(?:nan|NaN|NAN))$",
);
final _coreFloat = RegExp(
  r"^(?:[-+]?[0-9]+(?:\.[0-9]*)?(?:[eE][-+]?[0-9]+)?|"
  r"[-+]?\.[0-9]+(?:[eE][-+]?[0-9]+)?|[-+]?\.(?:inf|Inf|INF)|"
  r"\.(?:nan|NaN|NAN))$",
);
final _floatSpecial = RegExp(r"^(?:[-+]?\.(?:inf|Inf|INF)|\.(?:nan|NaN|NAN))$");
final _date = RegExp(r"^([0-9]{4})-([0-9]{2})-([0-9]{2})$");
final _timestamp = RegExp(
  r"^([0-9]{4})-([0-9][0-9]?)-([0-9][0-9]?)(?:[Tt]|[ \t]+)"
  r"([0-9][0-9]?):([0-9][0-9]):([0-9][0-9])(?:\.([0-9]*))?"
  r"(?:[ \t]*(Z|([-+])([0-9][0-9]?)(?::([0-9][0-9]))?))?$",
);

/// Strips one leading sign.
String _unsigned(String value) =>
    value.startsWith("-") || value.startsWith("+") ? value.substring(1) : value;

final _floatPrefix = RegExp(r"^([0-9]*)(?:\.([0-9]*))?(?:[eE]([-+]?[0-9]+))?");

/// Whether JavaScript's `parseFloat` of [value] is a finite number: js-yaml
/// resolves a matching number only then.
bool _parsesFinite(String value) {
  final match = _floatPrefix.firstMatch(value);
  if (match == null) return false;
  final whole = match.group(1) ?? "";
  final fraction = match.group(2) ?? "";
  if (whole.isEmpty && fraction.isEmpty) return false;
  final number = double.tryParse(
    "${whole.isEmpty ? "0" : whole}.${fraction.isEmpty ? "0" : fraction}"
    "e${match.group(3) ?? "0"}",
  );
  return number != null && number.isFinite;
}

bool _isInt(String string) {
  if (_yaml11Int.hasMatch(string)) {
    final value = _unsigned(string.replaceAll("_", ""));
    if (value.startsWith("0b") ||
        value.startsWith("0x") ||
        value.contains(":") ||
        (value != "0" && value.startsWith("0")) ||
        _parsesFinite(value)) {
      return true;
    }
  }
  if (_coreInt.hasMatch(string)) {
    final value = _unsigned(string);
    return value.startsWith("0o") ||
        value.startsWith("0x") ||
        _parsesFinite(value);
  }
  return false;
}

bool _isFloat(String string) {
  if (_floatSpecial.hasMatch(string)) return true;
  if (_yaml11Float.hasMatch(string)) {
    final value = _unsigned(string.toLowerCase().replaceAll("_", ""));
    if (value.contains(":") || _parsesFinite(value)) return true;
  }
  return _coreFloat.hasMatch(string) &&
      _parsesFinite(_unsigned(string.toLowerCase()));
}

bool _isTimestamp(String string) {
  final date = _date.firstMatch(string);
  final match = date ?? _timestamp.firstMatch(string);
  if (match == null) return false;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final utc = DateTime.utc(year, month, day);
  if (utc.year != year || utc.month != month || utc.day != day) return false;
  if (date != null) return true;
  final hour = int.parse(match.group(4)!);
  final minute = int.parse(match.group(5)!);
  final second = int.parse(match.group(6)!);
  if (hour > 23 || minute > 59 || second > 59) return false;
  final offsetHour = match.group(10);
  if (offsetHour != null && int.parse(offsetHour) > 23) return false;
  final offsetMinute = match.group(11);
  return offsetMinute == null || int.parse(offsetMinute) <= 59;
}

//#endregion
