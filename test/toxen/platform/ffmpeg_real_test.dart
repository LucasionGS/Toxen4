import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/import/online_media_importer.dart";
import "package:toxen/toxen/platform/process_media_tools.dart";

/// Runs the real ffmpeg on a sine wave made here, never on the network or
/// the audio device. Skipped when ffmpeg isn't installed.
void main() {
  late Directory root;
  late ProcessMediaTools tools;
  late String ffmpegPath;

  setUpAll(() async {
    final found = await Process.run("which", ["ffmpeg"]);
    ffmpegPath = found.exitCode == 0 ? (found.stdout as String).trim() : "";
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp("ffmpeg_real_test");
    tools = ProcessMediaTools(
      tempFolder: p.join(root.path, "temp"),
      toolsFolder: p.join(root.path, "tools"),
    );
    await tools.findFfmpeg();
  });

  tearDown(() => root.delete(recursive: true));

  test(
    "trims and converts a generated sine wave",
    () async {
      final sine = p.join(root.path, "sine.wav");
      final made = await Process.run(ffmpegPath, [
        "-hide_banner",
        "-y",
        "-f",
        "lavfi",
        "-i",
        "sine=frequency=440:duration=6",
        sine,
      ]);
      expect(made.exitCode, 0);

      expect(
        (await tools.probeDuration(sine))!.inMilliseconds,
        closeTo(6000, 100),
      );

      final trimmed = p.join(root.path, "trimmed.sine.wav");
      final fractions = <double>[];
      await tools.trim(
        sine,
        trimmed,
        start: const Duration(seconds: 1),
        end: const Duration(seconds: 3),
        onProgress: fractions.add,
      );
      expect(
        (await tools.probeDuration(trimmed))!.inMilliseconds,
        closeTo(2000, 100),
      );
      expect(fractions.last, 1);

      final mp3 = p.join(root.path, "sine.mp3");
      await tools.convert(trimmed, mp3);
      expect(await File(mp3).length(), greaterThan(0));
      expect(
        (await tools.probeDuration(mp3))!.inMilliseconds,
        closeTo(2000, 150),
      );
      expect(
        root.listSync(recursive: true).map((entity) => entity.path),
        isNot(contains(contains(".tmp-"))),
      );
    },
    skip: Process.runSync("which", ["ffmpeg"]).exitCode != 0
        ? "no ffmpeg"
        : false,
  );

  test("splits video titles like Toxen3", () {
    expect(OnlineMediaImporter.splitTitle("Artist - Song"), (
      title: "Song",
      artist: "Artist",
    ));
    expect(OnlineMediaImporter.splitTitle("Artist – Song"), (
      title: "Song",
      artist: "Artist",
    ));
    expect(OnlineMediaImporter.splitTitle("Just a title"), (
      title: "Just a title",
      artist: null,
    ));
  });
}
