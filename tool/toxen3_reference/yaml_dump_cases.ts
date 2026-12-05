/**
 * Records what js-yaml's `dump` (the one Toxen3's `StoryboardParser.save` uses) writes for a set of values, into
 * `test/toxen/storyboard/yaml_dump_cases.json`. `test/toxen/storyboard/yaml_dump_test.dart` checks that Toxen4's
 * `dumpYaml` writes the same bytes.
 *
 * Run from the repository root:
 * `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/yaml_dump_cases.ts`
 */
import { repoPath, toxen3Path } from "./common.ts";

const yaml = await import(`${toxen3Path()}/node_modules/js-yaml/dist/js-yaml.mjs`);

/** Values written as a whole document. Only JSON values, so the Dart side reads the same input. */
const documents: Record<string, unknown> = {
  "toxen3 editor save": {
    bpm: 128,
    bpmOffset: 1234.5,
    version: 1,
    author: "Invented Author",
    storyboard: [
      { start: 0, end: 0.5, component: "cornerPulseSingle", data: { color: [255, 255, 255, 255], intensity: 1, pos_topLeft: true }, once: false },
      { start: 3, end: 4, component: "visualizerColor", data: {}, once: true },
      { start: 12.345, end: 20, component: "visualizerColor", data: { color: [255, 0, 128, 255] }, once: false },
      { start: 46.298667, end: 60.928, component: "pulse", data: { color: [255, 255, 255, 255], intensity: 0.5, beatScale: "1/1" }, once: false },
    ],
  },
  "new storyboard": { bpm: 120, bpmOffset: 0, storyboard: [] },
  "no bpm": { storyboard: [{ start: 0, end: 73, component: "visualizerIntensity", data: { intensity: 1.2 }, once: false }] },
  "variables": { variables: { accent: "#00ff7f", fast: 2 }, storyboard: [{ start: 0, end: 5, component: "visualizerColor", data: { color: "$accent" } }] },
  "nested lists": { a: [[1, 2], [3], []], b: [{ x: 1, y: [1, 2] }, {}], c: {} },
  "text event": {
    storyboard: [{
      start: 0, end: 1, component: "text",
      data: { text: "Hello, world: it's \"quoted\" #1", font: "Arial", fontSize: 48, x: 960, y: 540 },
    }],
  },
};

/** Strings written as the value of key `v`, covering quoting and block styles. */
const strings = [
  "", " ", "a", "yes", "No", "on", "OFF", "y", "n", "true", "False", "null", "~", "NULL", "<<",
  "1", "-1", "+1", "01", "0o17", "0x1F", "0b101", "1_000", "1:30", "0:30", "1:02:03.5", "12.5", ".5", "1.", ".", "1e3",
  "1e999", "1.5e+3", ".inf", "-.Inf", ".NaN", "nan", "inf", "2024-01-01", "2024-13-01", "2024-1-1 10:00:00",
  "2024-01-01T10:00:00Z", "2024-02-30", "1/1", "1/8", "#ff0000", "a #b", "a#b", "a: b", "a:b", "a:", ":a", "-a", "- a",
  "?a", "? a", "-", "--", "---", "--- a", "...", "@at", "`tick", "'single'", "\"double\"", "it's", "%p", "!bang", "&amp",
  "*star", "|pipe", ">gt", "=eq", "{brace}", "[bracket]", "a,b", "a[b]", "a{b}", "trailing ", " leading", "tab\there",
  "multi\nline", "multi\nline\n", "ends\n\n", "\n", "\nstarts", " indented\nline", "line\r\nwindows", "bell\u0007",
  "nbsp x", "café", "emoji \u{1F3B5}", "bom﻿", "ls x",
  "word ".repeat(30).trim(),
  "x".repeat(100),
  "a fairly long line of storyboard text that goes past the eighty column limit for sure\nand a second line",
  "short\n" + "long ".repeat(25) + "end",
  "  more indented\nfollowed by text that is long enough to need folding when the width runs out at eighty",
  "$accent", "$$literal", "storyboard.tsb", "My Song - Artist (Remix) [2024]",
];

/** Numbers written as the value of key `v`, given as JavaScript source so the Dart side parses the same double. */
const numbers = [
  "0", "-0", "1", "-1", "30", "12.5", "0.1", "0.30000000000000004", "1e-7", "1.5e-7", "0.000001", "1e21", "1.5e21",
  "123456789012345680000", "1e20", "12.345", "46.298667", "409.643914", "1234.5", "60000", "0.25", "2.5e-10",
  "9007199254740993", "-12.75", "1e300", "5e-324",
];

const cases = {
  generator: `js-yaml ${(await import(`${toxen3Path()}/node_modules/js-yaml/package.json`, { with: { type: "json" } })).default.version}`,
  documents: Object.entries(documents).map(([name, value]) => ({ name, value, yaml: yaml.dump(value) })),
  strings: strings.map((value) => ({ value, yaml: yaml.dump({ v: value }) })),
  numbers: numbers.map((source) => ({ source, yaml: yaml.dump({ v: Number(source) }) })),
};

const out = repoPath("test/toxen/storyboard/yaml_dump_cases.json");
await Deno.writeTextFile(out, JSON.stringify(cases, null, 2) + "\n");
console.log(`Wrote ${cases.documents.length + cases.strings.length + cases.numbers.length} cases to ${out}`);
