import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storyboard/yaml_dump.dart";

/// Cases recorded from js-yaml 5.3.0 (Toxen3's `dump`) by
/// `tool/toxen3_reference/yaml_dump_cases.ts`.
Map<String, Object?> _loadCases() {
  final file = File("test/toxen/storyboard/yaml_dump_cases.json");
  return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
}

void main() {
  final cases = _loadCases();

  group("dumpYaml matches js-yaml", () {
    for (final entry
        in (cases["documents"] as List).cast<Map<String, Object?>>()) {
      test("document: ${entry["name"]}", () {
        expect(dumpYaml(entry["value"]), entry["yaml"]);
      });
    }

    test("strings", () {
      for (final entry
          in (cases["strings"] as List).cast<Map<String, Object?>>()) {
        expect(
          dumpYaml({"v": entry["value"]}),
          entry["yaml"],
          reason: jsonEncode(entry["value"]),
        );
      }
    });

    test("numbers", () {
      for (final entry
          in (cases["numbers"] as List).cast<Map<String, Object?>>()) {
        final source = entry["source"] as String;
        expect(
          dumpYaml({"v": double.parse(source)}),
          entry["yaml"],
          reason: source,
        );
      }
    });
  });

  test("integral doubles are written as JavaScript integers", () {
    expect(dumpYaml({"v": 30.0}), "v: 30\n");
    expect(dumpYaml({"v": 255}), "v: 255\n");
    expect(dumpYaml(<String, Object?>{}), "{}\n");
  });
}
