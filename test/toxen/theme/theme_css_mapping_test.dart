import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/theme/theme_css_mapping.dart";

void main() {
  group("mapCssVariables", () {
    test("maps hex, rgb(), rgba() and hsl() values", () {
      final result = mapCssVariables("""
        :root {
          --accent-color: #3b82f6;
          --primary-bg: rgb(10, 20, 30);
          --secondary-bg: rgba(40 50 60 / 50%);
          --tertiary-bg: #abc;
          --text-primary: hsl(0, 100%, 50%);
        }
      """);
      expect(result.styles["accentColor"], (r: 59, g: 130, b: 246));
      expect(result.styles["primaryBg"], (r: 10, g: 20, b: 30));
      expect(result.styles["secondaryBg"], (r: 40, g: 50, b: 60));
      expect(result.styles["tertiaryBg"], (r: 170, g: 187, b: 204));
      expect(result.styles["textPrimary"], (r: 255, g: 0, b: 0));
      expect(result.dropped, isEmpty);
    });

    test("ignores the alpha of #rrggbbaa", () {
      final result = mapCssVariables(":root{--border-primary:#b6ffba26}");
      expect(result.styles["borderPrimary"], (r: 182, g: 255, b: 186));
    });

    test("reads :root, html and body, with comments and !important", () {
      final result = mapCssVariables("""
        /* my theme */
        html, body { --info-color: #00f !important; }
        body { --error-color: #f00; /* red */ }
      """);
      expect(result.styles["infoColor"], (r: 0, g: 0, b: 255));
      expect(result.styles["errorColor"], (r: 255, g: 0, b: 0));
    });

    test("later declarations win", () {
      final result = mapCssVariables(
        ":root { --accent-color: #111111; } :root { --accent-color: #222222; }",
      );
      expect(result.styles["accentColor"], (r: 34, g: 34, b: 34));
    });

    test("resolves var() against earlier values and defaults", () {
      final result = mapCssVariables("""
        :root {
          --accent-color: #112233;
          --border-focus: var(--accent-color);
          --player-playing: var(--text-muted);
        }
      """);
      expect(result.styles["borderFocus"], (r: 17, g: 34, b: 51));
      expect(result.styles["playerPlaying"], (r: 167, g: 167, b: 167));
    });

    test("reports derived variables as dropped", () {
      final result = mapCssVariables("""
        :root {
          --accent-color: #112233;
          --accent-color-rgb: 17, 34, 51;
          --accent-color-dim: rgba(17, 34, 51, 0.15);
          --primary-bg-rgb: 1, 2, 3;
        }
      """);
      expect(result.styles.keys, ["accentColor"]);
      expect(result.dropped, [
        "--accent-color-rgb: 17, 34, 51 (derived from --accent-color)",
        "--accent-color-dim: rgba(17, 34, 51, 0.15) (derived from --accent-color)",
        "--primary-bg-rgb: 1, 2, 3 (derived)",
      ]);
    });

    test("reports other rules, properties and bad values", () {
      final result = mapCssVariables("""
        @import url("x.css");
        :root { --my-own: 4px; color: red; --text-muted: banana }
        .sidepanel { background: red; }
        @media (max-width: 600px) { :root { --accent-color: #fff } }
        :root { --success-color: #0f0 }
      """);
      expect(result.styles.keys, ["successColor"]);
      expect(result.dropped, [
        '@import url("x.css")',
        "--my-own: 4px",
        "color: red",
        "--text-muted: banana (not a colour Toxen understands)",
        ".sidepanel { background: red; }",
        "@media (max-width: 600px) { :root { --accent-color: #fff } }",
      ]);
    });

    test("keeps semicolons inside url() and strings", () {
      final result = mapCssVariables(
        ":root { background: url(data:image/png;base64,AAAA); "
        '--accent-color: #010203; content: "a;b" }',
      );
      expect(result.styles["accentColor"], (r: 1, g: 2, b: 3));
      expect(result.dropped, [
        "background: url(data:image/png;base64,AAAA)",
        'content: "a;b"',
      ]);
    });

    test("an empty or comment-only sheet maps nothing", () {
      expect(mapCssVariables("").styles, isEmpty);
      final result = mapCssVariables("/* nothing */");
      expect(result.styles, isEmpty);
      expect(result.dropped, isEmpty);
    });
  });

  group("parseCssColor", () {
    test("parses the forms themes use", () {
      expect(parseCssColor("#B6FFBA"), (r: 182, g: 255, b: 186));
      expect(parseCssColor("rgb(182,255,186)"), (r: 182, g: 255, b: 186));
      expect(parseCssColor("182, 255, 186"), (r: 182, g: 255, b: 186));
      expect(parseCssColor("rgb(100% 0% 50%)"), (r: 255, g: 0, b: 128));
    });

    test("rejects what isn't a colour", () {
      expect(parseCssColor("red"), isNull);
      expect(parseCssColor("#12"), isNull);
      expect(parseCssColor("rgb(1, 2)"), isNull);
      expect(parseCssColor("1, 2, 3, 4"), isNull);
    });

    test("formats #rrggbb", () {
      expect(formatThemeHex((r: 1, g: 171, b: 255)), "#01abff");
    });
  });
}
