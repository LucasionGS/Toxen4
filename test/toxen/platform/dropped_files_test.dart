import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/dropped_files.dart";

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync("toxen_drop_files"));

  tearDown(() => temp.deleteSync(recursive: true));

  File write(String relative, [String content = "x"]) =>
      File(p.join(temp.path, relative))
        ..createSync(recursive: true)
        ..writeAsStringSync(content);

  test("a dropped file keeps its own name", () async {
    final file = write("Song.mp3", "audio");

    final files = await expandDroppedPaths([file.path]);

    expect(files, hasLength(1));
    expect(files.single.name, "Song.mp3");
    expect(files.single.relativePath, "Song.mp3");
    expect(files.single.path, file.path);
    expect(String.fromCharCodes(await files.single.readBytes()), "audio");
  });

  test(
    "a dropped folder becomes its files, sorted, with relative paths",
    () async {
      write("Album/CD2/01.mp3");
      write("Album/CD1/02.mp3");
      write("Album/CD1/01.mp3");
      write("Album/cover.jpg");
      write("Album/.hidden/skipped.mp3");
      write("Album/.DS_Store");

      final files = await expandDroppedPaths([p.join(temp.path, "Album")]);

      expect(files.map((file) => file.relativePath), [
        "Album/CD1/01.mp3",
        "Album/CD1/02.mp3",
        "Album/CD2/01.mp3",
        "Album/cover.jpg",
      ]);
      expect(files.first.name, "01.mp3");
    },
  );

  test("missing paths are skipped and the rest of the drop stays", () async {
    final file = write("Real.mp3");

    final files = await expandDroppedPaths([
      p.join(temp.path, "Gone.mp3"),
      file.path,
    ]);

    expect(files.map((file) => file.name), ["Real.mp3"]);
  });

  test("a file that disappears reads as a ToxenException", () async {
    final file = write("Soon gone.mp3");
    final files = await expandDroppedPaths([file.path]);
    file.deleteSync();

    expect(files.single.readBytes(), throwsA(isA<Exception>()));
  });
}
