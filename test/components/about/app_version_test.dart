import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/about/app_version.dart";
import "package:toxen/components/changes/change_notes.dart";
import "package:yaml/yaml.dart";

void main() {
  final pubspec = loadYaml(File("pubspec.yaml").readAsStringSync()) as YamlMap;

  test("appVersion matches pubspec.yaml", () {
    expect((pubspec["version"] as String).split("+").first, appVersion);
  });

  test("the listed dependencies match pubspec.yaml", () {
    Map<String, String> versionsOf(String key) => {
      for (final entry in (pubspec[key] as YamlMap).entries)
        if (entry.value is String) entry.key as String: entry.value as String,
    };
    expect(appDependencies, versionsOf("dependencies"));
    expect(appDevDependencies, versionsOf("dev_dependencies"));
  });

  test("the bundled change notes equal the repository copy", () {
    expect(
      File(changeNotesAsset).readAsStringSync(),
      File("changenotes.md").readAsStringSync(),
    );
  });

  test("the change notes have a section for this version", () {
    final text = File("changenotes.md").readAsStringSync();
    expect(ChangeNotes.sectionOf(text, appVersion), isNotNull);
  });

  group("sectionOf", () {
    const notes =
        "# Logs\n<!-- UPCOMING: 2.0.0 -->\n## 2.0.0\nsoon\n"
        "<!-- VERSION: 1.1.0 -->\n## 1.1.0\nnew\n"
        "<!-- VERSION: 1.0.0 -->\n## 1.0.0\nold\n";

    test("returns the text up to the next marker", () {
      expect(ChangeNotes.sectionOf(notes, "1.1.0"), "## 1.1.0\nnew");
    });

    test("returns the last section to the end", () {
      expect(ChangeNotes.sectionOf(notes, "1.0.0"), "## 1.0.0\nold");
    });

    test("returns null for an unknown or only upcoming version", () {
      expect(ChangeNotes.sectionOf(notes, "9.9.9"), isNull);
      expect(ChangeNotes.sectionOf(notes, "2.0.0"), isNull);
    });
  });
}
