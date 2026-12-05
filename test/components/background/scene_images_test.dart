import "dart:io";
import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/background/scene_images.dart";
import "package:toxen/toxen/backgrounds.dart";
import "package:toxen/toxen/platform/toxen_platform_io.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";

/// A 2×2 PNG drawn in [color].
Future<List<int>> _png(ui.Color color) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(color, ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(2, 2);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync("toxen_scene_test"));
  tearDown(() => temp.deleteSync(recursive: true));

  test("a saved song keeps one image per file and frees the old one", () async {
    final folder = Directory(p.join(temp.path, "A"))..createSync();
    File(p.join(folder.path, "cover.png"))
        .writeAsBytesSync(await _png(const ui.Color(0xFFFF0000)));
    final song = Song(
      uid: "song-a",
      paths: SongPaths(dirname: "A"),
    )..storage = LocalSongStorage(temp.path);
    song.hash = "first";
    final images = SceneImages(ToxenPlatformIo());

    final first = await images.loadBackground(
      SongBackgroundSource(song, "cover.png"),
    );
    expect(first, isNotNull);
    first!.dispose();
    for (final hash in ["second", "third"]) {
      final before = images.songImage(song, "cover.png")!;
      song.hash = hash;
      // The old image stays visible while the file is read again
      expect(identical(images.songImage(song, "cover.png"), before), isTrue);
      final again = await images.loadBackground(
        SongBackgroundSource(song, "cover.png"),
      );
      again!.dispose();
      expect(before.debugDisposed, isTrue);
      expect(images.songImageCount, 1);
    }

    final current = images.songImage(song, "cover.png")!;
    expect(current.debugDisposed, isFalse);

    images.dispose();
    expect(current.debugDisposed, isTrue);
  });
}
