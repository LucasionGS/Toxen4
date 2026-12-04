import "package:flutter_test/flutter_test.dart";
import "package:toxen/helpers/markdown_lite.dart";

void main() {
  group("inline", () {
    test("plain text stays one span", () {
      expect(MarkdownLite.parseInline("Just text."), [
        const MdSpan("Just text."),
      ]);
    });

    test("bold, italic and code", () {
      expect(MarkdownLite.parseInline("a **b** *c* `d` e"), [
        const MdSpan("a "),
        const MdSpan("b", isBold: true),
        const MdSpan(" "),
        const MdSpan("c", isItalic: true),
        const MdSpan(" "),
        const MdSpan("d", isCode: true),
        const MdSpan(" e"),
      ]);
    });

    test("code keeps its markers literal", () {
      expect(MarkdownLite.parseInline("`a **b** *c*`"), [
        const MdSpan("a **b** *c*", isCode: true),
      ]);
    });

    test("links keep their label as text and the url", () {
      expect(MarkdownLite.parseInline("See [the **repo**](https://x.dev/a)."), [
        const MdSpan("See "),
        const MdSpan("the ", url: "https://x.dev/a"),
        const MdSpan("repo", isBold: true, url: "https://x.dev/a"),
        const MdSpan("."),
      ]);
    });

    test("unmatched markers stay as text", () {
      expect(MarkdownLite.parseInline("2 * 3 and **open"), [
        const MdSpan("2 * 3 and **open"),
      ]);
    });

    test("a backslash escapes a marker", () {
      expect(MarkdownLite.parseInline(r"\*not italic\*"), [
        const MdSpan("*not italic*"),
      ]);
    });
  });

  group("blocks", () {
    test("headings and paragraphs", () {
      final blocks = MarkdownLite.parse(
        "# Title\n\nFirst line\nsecond line\n\n### Small\n",
      );
      expect(blocks, hasLength(3));
      expect((blocks[0] as MdHeading).level, 1);
      expect(
        (blocks[1] as MdParagraph).spans.single.text,
        "First line second line",
      );
      expect((blocks[2] as MdHeading).level, 3);
    });

    test("html comments are dropped", () {
      final blocks = MarkdownLite.parse(
        "<!-- VERSION: 1.0.0 -->\n## One\n<!--\nhidden\n-->\ntext",
      );
      expect(blocks, hasLength(2));
      expect(blocks[0], isA<MdHeading>());
      expect(blocks[1], isA<MdParagraph>());
    });

    test("nested bullet lists", () {
      final blocks = MarkdownLite.parse(
        "- one\n  - nested a\n  - nested b\n- two\n  wrapped\n\nafter",
      );
      expect(blocks, hasLength(2));
      final list = blocks[0] as MdList;
      expect(list.items, hasLength(2));
      expect(list.items[0].children.single.items, hasLength(2));
      expect(list.items[1].spans.single.text, "two wrapped");
    });

    test("numbered lists", () {
      final list = MarkdownLite.parse("1. a\n2. b")[0] as MdList;
      expect(list.isOrdered, isTrue);
      expect(list.items, hasLength(2));
    });

    test("a rule and CRLF line endings", () {
      final blocks = MarkdownLite.parse("a\r\n\r\n---\r\n\r\nb");
      expect(blocks, hasLength(3));
      expect(blocks[1], isA<MdRule>());
    });

    test("empty input has no blocks", () {
      expect(MarkdownLite.parse(""), isEmpty);
    });
  });
}
