/// A piece of cue text with one set of inline formatting.
///
/// A line break is a run whose [text] is `"\n"`.
final class SubtitleRun {
  /// Creates a run.
  const SubtitleRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.color,
    this.font,
    this.fontSize,
  });

  /// The characters, with entities decoded.
  final String text;

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikethrough;

  /// CSS colour from a `<span style>` or `<font color>`, or `null` = the cue's.
  final String? color;

  /// CSS font family list, or `null` = the cue's.
  final String? font;

  /// Size in px from a `<span style>`, or `null` = the cue's.
  final double? fontSize;
}

// Example: `<span style="color: #ffd166">`, `</b>`, `<br />`
final _tag = RegExp(r"<(/?)([a-zA-Z][a-zA-Z0-9]*)([^<>]*?)(/?)>");
final _attribute = RegExp(
  r"""([a-zA-Z][\w-]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))""",
);
final _entity = RegExp(r"&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);");

const _namedEntities = {
  "amp": "&",
  "lt": "<",
  "gt": ">",
  "quot": '"',
  "apos": "'",
  "nbsp": " ",
};

/// Splits cue text into formatted runs, the way Toxen3 shows it as HTML.
///
/// Understands `<b>`, `<strong>`, `<i>`, `<em>`, `<u>`, `<s>`, `<strike>`,
/// `<del>`, `<br>`, `<font color face>` and `<span style>` (`color`,
/// `font-family`, `font-size` in px, `font-style`, `font-weight`,
/// `text-decoration`). Other tags are dropped and keep their content; a raw
/// line feed (VTT lines) is a line break; a closing tag with no opener is
/// ignored.
List<SubtitleRun> parseSubtitleMarkup(String text) {
  final runs = <SubtitleRun>[];
  final open = <({String tag, _Format format})>[];

  _Format current() {
    var format = const _Format();
    for (final entry in open) {
      format = format.merge(entry.format);
    }
    return format;
  }

  void addText(String raw) {
    if (raw.isEmpty) return;
    final format = current();
    final parts = _decode(raw).split("\n");
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) runs.add(const SubtitleRun("\n"));
      if (parts[i].isNotEmpty) runs.add(format.toRun(parts[i]));
    }
  }

  var position = 0;
  for (final match in _tag.allMatches(text)) {
    addText(text.substring(position, match.start));
    position = match.end;
    final isClosing = match.group(1) == "/";
    final name = match.group(2)!.toLowerCase();
    if (name == "br") {
      if (!isClosing) runs.add(const SubtitleRun("\n"));
    } else if (isClosing) {
      final index = open.lastIndexWhere((entry) => entry.tag == name);
      if (index >= 0) open.removeRange(index, open.length);
    } else if (match.group(4) != "/") {
      open.add((tag: name, format: _formatOf(name, match.group(3) ?? "")));
    }
  }
  addText(text.substring(position));
  return runs;
}

/// A change of formatting a tag makes.
final class _Format {
  const _Format({
    this.bold,
    this.italic,
    this.underline,
    this.strikethrough,
    this.color,
    this.font,
    this.fontSize,
  });

  final bool? bold;
  final bool? italic;
  final bool? underline;
  final bool? strikethrough;
  final String? color;
  final String? font;
  final double? fontSize;

  _Format merge(_Format other) {
    return _Format(
      bold: other.bold ?? bold,
      italic: other.italic ?? italic,
      underline: other.underline ?? underline,
      strikethrough: other.strikethrough ?? strikethrough,
      color: other.color ?? color,
      font: other.font ?? font,
      fontSize: other.fontSize ?? fontSize,
    );
  }

  SubtitleRun toRun(String text) {
    return SubtitleRun(
      text,
      bold: bold ?? false,
      italic: italic ?? false,
      underline: underline ?? false,
      strikethrough: strikethrough ?? false,
      color: color,
      font: font,
      fontSize: fontSize,
    );
  }
}

_Format _formatOf(String tag, String attributes) {
  switch (tag) {
    case "b" || "strong":
      return const _Format(bold: true);
    case "i" || "em":
      return const _Format(italic: true);
    case "u":
      return const _Format(underline: true);
    case "s" || "strike" || "del":
      return const _Format(strikethrough: true);
    case "font":
      final values = _attributesOf(attributes);
      return _Format(color: values["color"], font: values["face"]);
    case "span":
      return _formatOfStyle(_attributesOf(attributes)["style"] ?? "");
    default:
      return const _Format();
  }
}

_Format _formatOfStyle(String style) {
  final declarations = <String, String>{};
  for (final declaration in style.split(";")) {
    final colon = declaration.indexOf(":");
    if (colon < 0) continue;
    declarations[declaration.substring(0, colon).trim().toLowerCase()] =
        declaration.substring(colon + 1).trim();
  }
  final weight = declarations["font-weight"]?.toLowerCase();
  final decoration = declarations["text-decoration"]?.toLowerCase() ?? "";
  final size = RegExp(r"^(\d+(?:\.\d+)?)px$")
      .firstMatch(declarations["font-size"] ?? "");
  return _Format(
    color: declarations["color"],
    font: declarations["font-family"],
    fontSize: size == null ? null : double.parse(size.group(1)!),
    italic: switch (declarations["font-style"]?.toLowerCase()) {
      "italic" || "oblique" => true,
      "normal" => false,
      _ => null,
    },
    bold: weight == null
        ? null
        : weight == "bold" ||
              weight == "bolder" ||
              (int.tryParse(weight) ?? 0) >= 600,
    underline: decoration.contains("underline") ? true : null,
    strikethrough: decoration.contains("line-through") ? true : null,
  );
}

Map<String, String> _attributesOf(String attributes) {
  return {
    for (final match in _attribute.allMatches(attributes))
      match.group(1)!.toLowerCase():
          match.group(2) ?? match.group(3) ?? match.group(4) ?? "",
  };
}

String _decode(String text) {
  return text.replaceAllMapped(_entity, (match) {
    final body = match.group(1)!;
    int? code;
    if (body.startsWith("#x")) {
      code = int.tryParse(body.substring(2), radix: 16);
    } else if (body.startsWith("#")) {
      code = int.tryParse(body.substring(1));
    } else {
      return _namedEntities[body] ?? match.group(0)!;
    }
    if (code == null || code <= 0 || code > 0x10FFFF) return match.group(0)!;
    return String.fromCharCode(code);
  });
}
