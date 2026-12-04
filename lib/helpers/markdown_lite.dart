import "package:material_ui/material_ui.dart";

import "../theme/toxen_colors.dart";
import "../theme/toxen_text_styles.dart";

//#region Nodes

/// A run of text with one style, from [MarkdownLite.parseInline].
@immutable
final class MdSpan {
  /// Creates a span.
  const MdSpan(
    this.text, {
    this.isBold = false,
    this.isItalic = false,
    this.isCode = false,
    this.url,
  });

  /// The text, without markers.
  final String text;

  /// Whether it was wrapped in `**`.
  final bool isBold;

  /// Whether it was wrapped in `*`.
  final bool isItalic;

  /// Whether it was wrapped in backticks.
  final bool isCode;

  /// The target of a `[label](url)` link, or `null`. Links are drawn as
  /// styled text; they don't open anything.
  final String? url;

  /// Whether the span is a link.
  bool get isLink => url != null;

  @override
  bool operator ==(Object other) =>
      other is MdSpan &&
      other.text == text &&
      other.isBold == isBold &&
      other.isItalic == isItalic &&
      other.isCode == isCode &&
      other.url == url;

  @override
  int get hashCode => Object.hash(text, isBold, isItalic, isCode, url);

  @override
  String toString() => "MdSpan($text)";
}

/// A block of a parsed document.
sealed class MdBlock {
  /// Creates a block.
  const MdBlock();
}

/// A `#` to `######` heading.
final class MdHeading extends MdBlock {
  /// Creates a heading of [level] (1 to 6).
  const MdHeading(this.level, this.spans);

  /// 1 to 6.
  final int level;

  /// The heading's text.
  final List<MdSpan> spans;
}

/// A paragraph: consecutive text lines joined with spaces.
final class MdParagraph extends MdBlock {
  /// Creates a paragraph.
  const MdParagraph(this.spans);

  /// The paragraph's text.
  final List<MdSpan> spans;
}

/// A bullet or numbered list, possibly nested.
final class MdList extends MdBlock {
  /// Creates a list of [items].
  const MdList(this.items, {this.isOrdered = false});

  /// The items of this level.
  final List<MdListItem> items;

  /// Whether the items are numbered (`1.`) instead of bulleted.
  final bool isOrdered;
}

/// One item of an [MdList], with the lists nested under it.
final class MdListItem {
  /// Creates an item.
  const MdListItem(this.spans, [this.children = const []]);

  /// The item's text.
  final List<MdSpan> spans;

  /// Lists nested under the item.
  final List<MdList> children;
}

/// A horizontal rule (`---`).
final class MdRule extends MdBlock {
  /// Creates a rule.
  const MdRule();
}

//#endregion

/// A small markdown parser, enough for `changenotes.md` (`NAV-18`): headings,
/// paragraphs, bullet and numbered lists with nesting, `**bold**`,
/// `*italic*`, `` `code` `` and `[links](url)` as text. HTML comments are
/// dropped. Anything else is plain text.
abstract final class MarkdownLite {
  static final _heading = RegExp(r"^(#{1,6})\s+(.*?)\s*#*\s*$");
  static final _listItem = RegExp(r"^(\s*)([-*+]|\d+[.)])\s+(.*)$");
  static final _rule = RegExp(r"^\s*([-*_])(\s*\1){2,}\s*$");
  static final _commentLine = RegExp(r"^\s*<!--.*-->\s*$");

  /// Parses [markdown] into blocks.
  static List<MdBlock> parse(String markdown) {
    final lines = markdown.replaceAll("\r\n", "\n").split("\n");
    final blocks = <MdBlock>[];
    final paragraph = <String>[];
    var isInComment = false;

    void flushParagraph() {
      if (paragraph.isEmpty) return;
      blocks.add(MdParagraph(parseInline(paragraph.join(" "))));
      paragraph.clear();
    }

    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (isInComment) {
        if (line.contains("-->")) isInComment = false;
        i++;
        continue;
      }
      if (_commentLine.hasMatch(line)) {
        i++;
        continue;
      }
      if (line.trimLeft().startsWith("<!--")) {
        isInComment = true;
        i++;
        continue;
      }
      if (line.trim().isEmpty) {
        flushParagraph();
        i++;
        continue;
      }
      final heading = _heading.firstMatch(line);
      if (heading != null) {
        flushParagraph();
        blocks.add(
          MdHeading(heading.group(1)!.length, parseInline(heading.group(2)!)),
        );
        i++;
        continue;
      }
      if (_rule.hasMatch(line)) {
        flushParagraph();
        blocks.add(const MdRule());
        i++;
        continue;
      }
      if (_listItem.hasMatch(line)) {
        flushParagraph();
        i = _parseList(lines, i, blocks);
        continue;
      }
      paragraph.add(line.trim());
      i++;
    }
    flushParagraph();
    return blocks;
  }

  /// Parses the list that starts at [start], adds it to [blocks] and returns
  /// the index of the first line after it.
  static int _parseList(List<String> lines, int start, List<MdBlock> blocks) {
    // Each open level: its indent, the items so far and the nested lists of
    // its last item.
    final levels = <_ListLevel>[];
    var i = start;
    while (i < lines.length) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        // A blank line continues the list when the next line is an item.
        var next = i + 1;
        while (next < lines.length && lines[next].trim().isEmpty) {
          next++;
        }
        if (next < lines.length && _listItem.hasMatch(lines[next])) {
          i = next;
          continue;
        }
        break;
      }
      final match = _listItem.firstMatch(line);
      if (match == null) {
        if (_heading.hasMatch(line) || !line.startsWith(" ")) break;
        // An indented continuation of the last item's text.
        final last = levels.last.items.last;
        last.text = "${last.text} ${line.trim()}";
        i++;
        continue;
      }
      final indent = match.group(1)!.replaceAll("\t", "    ").length;
      final isOrdered = RegExp(r"\d").hasMatch(match.group(2)!);
      while (levels.length > 1 && indent < levels.last.indent) {
        _closeLevel(levels);
      }
      if (levels.isEmpty || indent > levels.last.indent) {
        levels.add(_ListLevel(indent, isOrdered));
      }
      levels.last.items.add(_PendingItem(match.group(3)!.trim()));
      i++;
    }
    while (levels.length > 1) {
      _closeLevel(levels);
    }
    final root = levels.first;
    blocks.add(root.build());
    return i;
  }

  static void _closeLevel(List<_ListLevel> levels) {
    final closed = levels.removeLast();
    levels.last.items.last.children.add(closed.build());
  }

  /// Parses the inline markup of one line of text.
  static List<MdSpan> parseInline(String text) {
    final spans = <MdSpan>[];
    _inline(text, spans, false, false, null);
    return spans;
  }

  static void _inline(
    String text,
    List<MdSpan> out,
    bool isBold,
    bool isItalic,
    String? url,
  ) {
    final plain = StringBuffer();

    void flush() {
      if (plain.isEmpty) return;
      out.add(
        MdSpan(plain.toString(), isBold: isBold, isItalic: isItalic, url: url),
      );
      plain.clear();
    }

    var i = 0;
    while (i < text.length) {
      final char = text[i];
      if (char == "\\" && i + 1 < text.length) {
        plain.write(text[i + 1]);
        i += 2;
        continue;
      }
      if (char == "`") {
        final end = text.indexOf("`", i + 1);
        if (end > i + 1) {
          flush();
          out.add(
            MdSpan(
              text.substring(i + 1, end),
              isBold: isBold,
              isItalic: isItalic,
              isCode: true,
              url: url,
            ),
          );
          i = end + 1;
          continue;
        }
      }
      if (char == "[" && url == null) {
        final labelEnd = text.indexOf("](", i + 1);
        final urlEnd = labelEnd < 0 ? -1 : text.indexOf(")", labelEnd + 2);
        if (labelEnd > i && urlEnd > labelEnd) {
          flush();
          _inline(
            text.substring(i + 1, labelEnd),
            out,
            isBold,
            isItalic,
            text.substring(labelEnd + 2, urlEnd).trim(),
          );
          i = urlEnd + 1;
          continue;
        }
      }
      if (char == "*" && text.startsWith("**", i)) {
        final end = text.indexOf("**", i + 2);
        if (end > i + 2) {
          flush();
          _inline(text.substring(i + 2, end), out, true, isItalic, url);
          i = end + 2;
          continue;
        }
      }
      if (char == "*" && i + 1 < text.length && text[i + 1] != " ") {
        final end = _singleStarEnd(text, i + 1);
        if (end > i + 1) {
          flush();
          _inline(text.substring(i + 1, end), out, isBold, true, url);
          i = end + 1;
          continue;
        }
      }
      plain.write(char);
      i++;
    }
    flush();
  }

  /// The index of the `*` that closes an italic run opened before [from], or
  /// -1. A `**` pair inside the run doesn't close it.
  static int _singleStarEnd(String text, int from) {
    var i = from;
    while (i < text.length) {
      if (text[i] == "*") {
        if (text.startsWith("**", i)) {
          i += 2;
          continue;
        }
        return text[i - 1] == " " ? -1 : i;
      }
      i++;
    }
    return -1;
  }
}

final class _PendingItem {
  _PendingItem(this.text);

  String text;
  final List<MdList> children = [];
}

final class _ListLevel {
  _ListLevel(this.indent, this.isOrdered);

  final int indent;
  final bool isOrdered;
  final List<_PendingItem> items = [];

  MdList build() => MdList([
    for (final item in items)
      MdListItem(MarkdownLite.parseInline(item.text), item.children),
  ], isOrdered: isOrdered);
}

/// Draws parsed markdown in Toxen's panel type scale: headings as `h1` to
/// `h6`, paragraphs as `p`, inline code as `code`, links in the accent
/// colour.
class MarkdownLiteView extends StatelessWidget {
  /// Shows [blocks].
  const MarkdownLiteView({super.key, required this.blocks});

  /// Parses [markdown] and shows it.
  MarkdownLiteView.fromText(String markdown, {Key? key})
    : this(key: key, blocks: MarkdownLite.parse(markdown));

  /// What to draw.
  final List<MdBlock> blocks;

  static const _indentPerLevel = 20.0;
  static const _blockGap = 12.0;
  static const _listGap = 4.0;

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final colors = context.toxenColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final block in blocks) _block(block, text, colors)],
    );
  }

  Widget _block(MdBlock block, ToxenTextStyles text, ToxenColors colors) {
    switch (block) {
      case MdHeading(:final level, :final spans):
        final style = switch (level) {
          1 => text.h1,
          2 => text.h2,
          3 => text.h3,
          4 => text.h4,
          5 => text.h5,
          _ => text.h6,
        };
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text.rich(_rich(spans, style, text, colors)),
        );
      case MdParagraph(:final spans):
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text.rich(_rich(spans, text.paragraph, text, colors)),
        );
      case MdList():
        return Padding(
          padding: const EdgeInsets.only(bottom: _blockGap),
          child: _list(block, 0, text, colors),
        );
      case MdRule():
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Divider(height: 1, color: colors.borderPrimary),
        );
    }
  }

  Widget _list(
    MdList list,
    int depth,
    ToxenTextStyles text,
    ToxenColors colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < list.items.length; i++)
          Padding(
            padding: EdgeInsets.only(
              left: depth == 0 ? 0 : _indentPerLevel,
              bottom: _listGap,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: list.isOrdered ? 28 : 20,
                      child: Text(
                        list.isOrdered ? "${i + 1}." : "•",
                        style: text.paragraph,
                      ),
                    ),
                    Expanded(
                      child: Text.rich(
                        _rich(
                          list.items[i].spans,
                          text.paragraph,
                          text,
                          colors,
                        ),
                      ),
                    ),
                  ],
                ),
                for (final child in list.items[i].children)
                  _list(child, depth + 1, text, colors),
              ],
            ),
          ),
      ],
    );
  }

  TextSpan _rich(
    List<MdSpan> spans,
    TextStyle base,
    ToxenTextStyles text,
    ToxenColors colors,
  ) {
    return TextSpan(
      style: base,
      children: [
        for (final span in spans)
          TextSpan(
            text: span.text,
            style: span.isCode
                ? text.code.copyWith(
                    color: colors.accentColor,
                    backgroundColor: colors.surfaceBg,
                  )
                : TextStyle(
                    fontWeight: span.isBold ? FontWeight.w700 : null,
                    fontStyle: span.isItalic ? FontStyle.italic : null,
                    color: span.isLink
                        ? colors.accentColor
                        : span.isBold
                        ? colors.textPrimary
                        : null,
                    decoration: span.isLink ? TextDecoration.underline : null,
                    decorationColor: colors.accentColor,
                  ),
          ),
      ],
    );
  }
}
