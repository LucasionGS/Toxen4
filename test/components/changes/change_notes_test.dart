import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/changes/change_notes.dart";

void main() {
  group("ChangeNotes.withoutTitle", () {
    test("drops a leading level 1 heading", () {
      expect(
        ChangeNotes.withoutTitle("# Change logs\n\nIntro\n\n## 1.0.0\n"),
        "Intro\n\n## 1.0.0\n",
      );
    });

    test("handles Windows line endings", () {
      expect(ChangeNotes.withoutTitle("# Change logs\r\n\r\nIntro"), "Intro");
    });

    test("keeps notes that don't start with a heading", () {
      const notes = "Intro\n\n# Later heading\n";
      expect(ChangeNotes.withoutTitle(notes), notes);
    });

    test("keeps a level 2 heading", () {
      const notes = "## 1.0.0\n\nText";
      expect(ChangeNotes.withoutTitle(notes), notes);
    });

    test("leaves nothing for a title alone", () {
      expect(ChangeNotes.withoutTitle("# Change logs"), "");
    });
  });
}
