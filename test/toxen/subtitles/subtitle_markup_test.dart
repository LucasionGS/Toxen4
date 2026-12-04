import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/subtitles/subtitle_markup.dart";

void main() {
  test("plain text is one run", () {
    final runs = parseSubtitleMarkup("Hello world");
    expect(runs.single.text, "Hello world");
    expect(runs.single.bold, isFalse);
  });

  test("br tags and raw line feeds are line breaks", () {
    final runs = parseSubtitleMarkup("a<br />b<BR>c\nd");
    expect(runs.map((run) => run.text), ["a", "\n", "b", "\n", "c", "\n", "d"]);
  });

  test("nested b, i and u combine and close in order", () {
    final runs = parseSubtitleMarkup("<b>one <i>two</i></b> <u>three</u>");
    expect(runs[0].text, "one ");
    expect(runs[0].bold, isTrue);
    expect(runs[0].italic, isFalse);
    expect(runs[1].text, "two");
    expect(runs[1].bold && runs[1].italic, isTrue);
    expect(runs[2].text, " ");
    expect(runs[2].bold, isFalse);
    expect(runs[3].underline, isTrue);
  });

  test("span style and font tags set colour, family and size", () {
    final runs = parseSubtitleMarkup(
      '<span style="color: #ffd166; font-family: Georgia; font-size: 40px; '
      'font-style: italic; font-weight: 700">gold</span>'
      "<font color='red' face=\"Mono\">red</font>",
    );
    expect(runs[0].color, "#ffd166");
    expect(runs[0].font, "Georgia");
    expect(runs[0].fontSize, 40);
    expect(runs[0].italic, isTrue);
    expect(runs[0].bold, isTrue);
    expect(runs[1].color, "red");
    expect(runs[1].font, "Mono");
  });

  test("unknown tags are dropped and keep their content", () {
    final runs = parseSubtitleMarkup("<div>kept</div> and <x-y>this</x-y>");
    expect(runs.map((run) => run.text).join(), "kept and this");
  });

  test("a stray closing tag is ignored and a lone < stays text", () {
    final runs = parseSubtitleMarkup("a </b>b < c");
    expect(runs.map((run) => run.text).join(), "a b < c");
    expect(runs.every((run) => !run.bold), isTrue);
  });

  test("decodes entities", () {
    final runs = parseSubtitleMarkup(
      "Tom &amp; Jerry &lt;3 &#65;&#x42; &bogus;",
    );
    expect(runs.single.text, "Tom & Jerry <3 AB &bogus;");
  });
}
