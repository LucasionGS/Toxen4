import "dart:async";
import "dart:io";
import "dart:typed_data";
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

/// A 1×1 GIF that loops forever between red and blue, 20 ms per frame.
Uint8List _gif() {
  // Index 0 = red, 1 = blue; each frame is LZW clear, the index, end
  List<int> frame(int index) => [
    ...[0x21, 0xF9, 0x04, 0x00, 0x02, 0x00, 0x00, 0x00], // 20 ms
    ...[0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0x00],
    ...[0x02, 0x02, 4 | (index << 3) | (1 << 6), 0x01, 0x00],
  ];
  return Uint8List.fromList([
    ..."GIF89a".codeUnits,
    ...[1, 0, 1, 0, 0x80, 0, 0],
    ...[0xFF, 0, 0, 0, 0, 0xFF],
    ...[0x21, 0xFF, 0x0B, ..."NETSCAPE2.0".codeUnits, 3, 1, 0, 0, 0],
    ...frame(0),
    ...frame(1),
    0x3B,
  ]);
}

/// The red channel of the top left pixel of [image].
Future<int> _red(ui.Image image) async {
  final data = await image.toByteData();
  return data!.getUint8(0);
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

  test("an animated GIF background plays while it is listened to", () async {
    final folder = Directory(p.join(temp.path, "A"))..createSync();
    File(p.join(folder.path, "bg.gif")).writeAsBytesSync(_gif());
    final song = Song(
      uid: "song-a",
      paths: SongPaths(dirname: "A"),
    )..storage = LocalSongStorage(temp.path);
    song.hash = "first";
    final images = SceneImages(ToxenPlatformIo());

    final background = (await images.loadBackground(
      SongBackgroundSource(song, "bg.gif"),
    ))!;
    expect(background.isAnimated, isTrue);
    final first = background.image;
    expect(await _red(first), 0xFF);

    // Nothing listens, so it stays on the first frame
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(identical(background.image, first), isTrue);

    final changed = Completer<void>();
    void onFrame() {
      if (!changed.isCompleted) changed.complete();
    }

    background.addListener(onFrame);
    await changed.future.timeout(const Duration(seconds: 5));
    background.removeListener(onFrame);
    expect(first.debugDisposed, isTrue);
    expect(await _red(background.image), 0x00);

    final last = background.image;
    background.dispose();
    expect(last.debugDisposed, isTrue);
    images.dispose();
  });

  test("a still background is not animated", () async {
    final folder = Directory(p.join(temp.path, "A"))..createSync();
    File(p.join(folder.path, "cover.png"))
        .writeAsBytesSync(await _png(const ui.Color(0xFFFF0000)));
    final song = Song(
      uid: "song-a",
      paths: SongPaths(dirname: "A"),
    )..storage = LocalSongStorage(temp.path);
    final images = SceneImages(ToxenPlatformIo());

    final background = (await images.loadBackground(
      SongBackgroundSource(song, "cover.png"),
    ))!;
    expect(background.isAnimated, isFalse);
    background.dispose();
    images.dispose();
  });
}
