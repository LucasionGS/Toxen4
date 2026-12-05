import "dart:async";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/painting.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/images/thumbnail_cache.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/song.dart";

import "../../fakes/fake_preview_storage.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group("ThumbnailCache stale files", () {
    test("deletes the song's older thumbnails only", () async {
      final bytes = Uint8List.fromList([1]);
      final folder = MemoryFolderAccess(
        files: {
          "cache/thumbnails/abc-1111.png": bytes,
          "cache/thumbnails/abc-2222.png": bytes,
          "cache/thumbnails/abc-def-3333.png": bytes,
          "cache/thumbnails/xyz-1111.png": bytes,
          "settings.json": bytes,
        },
      );
      await ThumbnailCache.deleteStale(folder, "abc-2222.png");
      expect(folder.files.keys.toSet(), {
        "cache/thumbnails/abc-2222.png",
        "cache/thumbnails/abc-def-3333.png",
        "cache/thumbnails/xyz-1111.png",
        "settings.json",
      });
    });
  });

  group("ThumbnailCache with a cloud-like storage", () {
    late Uint8List background;
    late FakePreviewStorage storage;
    late MemoryFolderAccess appData;
    late DateTime now;

    Song song(String uid) => Song.fromJson({
      "uid": uid,
      "paths": {"background": "bg.png"},
    });

    ThumbnailCache newCache() =>
        ThumbnailCache.standalone(appData, clock: () => now);

    /// Resolves [provider] as a row does, listening until it has an image or
    /// an error.
    Future<ImageInfo> resolve(ImageProvider provider) {
      final done = Completer<ImageInfo>();
      final stream = provider.resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          stream.removeListener(listener);
          done.complete(info);
        },
        onError: (error, stack) {
          stream.removeListener(listener);
          done.completeError(error, stack);
        },
      );
      stream.addListener(listener);
      return done.future;
    }

    List<String> thumbnailFiles() => appData.files.keys
        .where((path) => path.startsWith("${ThumbnailCache.folder}/"))
        .toList();

    setUpAll(() async {
      background = await _png(1920, 1080);
    });

    setUp(() {
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      storage = FakePreviewStorage();
      appData = MemoryFolderAccess();
      now = DateTime.utc(2026, 12, 5);
      for (final uid in ["song0001", "song0002", "song0003"]) {
        storage.files["$uid/bg.png"] = background;
        storage.keys["$uid/bg.png"] = "a" * 64;
      }
    });

    test("downloads a background once, then reads the kept thumbnail on "
        "later starts", () async {
      final rows = [song("song0001"), song("song0002"), song("song0003")];
      final first = newCache();
      for (final row in rows) {
        final info = await resolve(first.thumbnail(row, storage: storage)!);
        expect(info.image.width, greaterThanOrEqualTo(160));
        expect(info.image.height, greaterThanOrEqualTo(90));
        expect(info.image.width, lessThan(1920), reason: "decoded small");
        info.dispose();
      }
      await pumpEventQueue();
      expect(storage.reads, hasLength(3));
      expect(storage.bytesRead, 3 * background.length);
      expect(thumbnailFiles(), hasLength(3));
      expect(
        thumbnailFiles(),
        contains("${ThumbnailCache.folder}/song0001-${"a" * 64}.png"),
        reason: "kept under the manifest's sha256 with the setting off",
      );
      final kept =
          appData.files["${ThumbnailCache.folder}/song0001-${"a" * 64}.png"]!;
      expect(kept.length, lessThan(background.length ~/ 10));

      // The next start: a new cache and an empty image cache
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      final second = newCache();
      for (final row in rows) {
        (await resolve(second.thumbnail(row, storage: storage)!)).dispose();
      }
      expect(storage.reads, hasLength(3), reason: "nothing downloaded again");
    });

    test(
      "a changed sha256 makes a new thumbnail and deletes the old one",
      () async {
        final row = song("song0001");
        final cache = newCache();
        (await resolve(cache.thumbnail(row, storage: storage)!)).dispose();
        await pumpEventQueue();
        expect(thumbnailFiles(), [
          "${ThumbnailCache.folder}/song0001-${"a" * 64}.png",
        ]);

        storage.keys["song0001/bg.png"] = "b" * 64;
        PaintingBinding.instance.imageCache.clear();
        (await resolve(cache.thumbnail(row, storage: storage)!)).dispose();
        await pumpEventQueue();
        expect(storage.reads, hasLength(2));
        expect(thumbnailFiles(), [
          "${ThumbnailCache.folder}/song0001-${"b" * 64}.png",
        ]);
      },
    );

    test("a storage without preview keys keeps nothing while the setting is "
        "off", () async {
      storage.keys.clear();
      final cache = newCache();
      (await resolve(cache.thumbnail(song("song0001"), storage: storage)!))
          .dispose();
      await pumpEventQueue();
      expect(thumbnailFiles(), isEmpty);
    });

    test("offline leaves the row without a thumbnail and retries only after "
        "the delay", () async {
      storage.offline = true;
      final row = song("song0001");
      final cache = newCache();
      await expectLater(
        resolve(cache.thumbnail(row, storage: storage)!),
        throwsA(anything),
      );
      expect(storage.reads, hasLength(1));

      // Asked again at once (the row scrolled back in): no new attempt
      await expectLater(
        resolve(cache.thumbnail(row, storage: storage)!),
        throwsA(anything),
      );
      expect(storage.reads, hasLength(1));

      storage.offline = false;
      now = now.add(ThumbnailCache.retryDelay);
      (await resolve(cache.thumbnail(row, storage: storage)!)).dispose();
      expect(storage.reads, hasLength(2));
    });

    test(
      "the retry delay doubles with each failure up to the maximum",
      () async {
        storage.offline = true;
        final row = song("song0001");
        final cache = newCache();
        var delay = ThumbnailCache.retryDelay;
        for (var attempt = 1; attempt <= 8; attempt++) {
          await expectLater(
            resolve(cache.thumbnail(row, storage: storage)!),
            throwsA(anything),
          );
          expect(storage.reads, hasLength(attempt));
          now = now.add(delay - const Duration(seconds: 1));
          await expectLater(
            resolve(cache.thumbnail(row, storage: storage)!),
            throwsA(anything),
          );
          expect(storage.reads, hasLength(attempt), reason: "still waiting");
          now = now.add(const Duration(seconds: 1));
          delay *= 2;
          if (delay > ThumbnailCache.maxRetryDelay) {
            delay = ThumbnailCache.maxRetryDelay;
          }
        }
      },
    );

    test("a row that scrolled away no longer wants its thumbnail", () async {
      storage.gate = Completer();
      final cache = newCache();
      final stream = cache
          .thumbnail(song("song0001"), storage: storage)!
          .resolve(ImageConfiguration.empty);
      final row = ImageStreamListener((info, _) => info.dispose());
      stream.addListener(row);
      await pumpEventQueue();
      final isWanted = storage.wanted.single!;
      expect(isWanted(), isTrue);

      stream.removeListener(row);
      expect(isWanted(), isFalse, reason: "only the image cache listens");

      // Scrolled back in before the download started: wanted again
      stream.addListener(row);
      expect(isWanted(), isTrue);
      stream.removeListener(row);
      storage.gate!.complete();
      await pumpEventQueue();
      expect(storage.bytesRead, 0, reason: "dropped, not downloaded");

      // Dropped isn't failed: the row coming back loads at once
      storage.gate = null;
      final provider = cache.thumbnail(song("song0001"), storage: storage)!;
      (await resolve(provider)).dispose();
      expect(storage.reads, hasLength(2));
      expect(storage.bytesRead, background.length);
    });

    test("rows built and scrolled past in a list only fetch what is still "
        "on screen", () async {
      storage.gate = Completer();
      final cache = newCache();
      final rows = <ImageStream, ImageStreamListener>{};
      for (final uid in ["song0001", "song0002", "song0003"]) {
        final stream = cache
            .thumbnail(song(uid), storage: storage)!
            .resolve(ImageConfiguration.empty);
        final listener = ImageStreamListener((info, _) => info.dispose());
        stream.addListener(listener);
        rows[stream] = listener;
      }
      await pumpEventQueue();
      // The first two rows scroll away before the downloads start
      for (final entry in rows.entries.take(2)) {
        entry.key.removeListener(entry.value);
      }
      storage.gate!.complete();
      await pumpEventQueue();
      expect(storage.bytesRead, background.length);
      rows.entries.last.key.removeListener(rows.entries.last.value);
    });
  });
}

/// A [width]x[height] PNG with some content.
Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF3366AA),
  );
  canvas.drawCircle(
    ui.Offset(width / 2, height / 2),
    height / 3,
    ui.Paint()..color = const ui.Color(0xFFEECC22),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
