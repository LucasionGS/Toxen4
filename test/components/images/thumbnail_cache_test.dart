import "dart:async";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/painting.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/images/thumbnail_cache.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "../../fakes/fake_preview_storage.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

        // A sync changed the background: the image cache still holds the
        // old thumbnail, but the new provider is another image
        final old = cache.thumbnail(row, storage: storage)!;
        storage.keys["song0001/bg.png"] = "b" * 64;
        final changed = cache.thumbnail(row, storage: storage)!;
        expect(changed, isNot(old));
        expect(PaintingBinding.instance.imageCache.containsKey(old), isTrue);
        (await resolve(changed)).dispose();
        await pumpEventQueue();
        expect(storage.reads, hasLength(2));
        expect(thumbnailFiles(), [
          "${ThumbnailCache.folder}/song0001-${"b" * 64}.png",
        ]);
      },
    );

    test("a storage without preview keys gives equal providers until "
        "invalidated", () async {
      storage.keys.clear();
      final cache = newCache();
      final row = song("song0001");
      final first = cache.thumbnail(row, storage: storage)!;
      expect(cache.thumbnail(row, storage: storage), first);
      expect(cache.thumbnail(row, storage: storage).hashCode, first.hashCode);
      cache.invalidate(row);
      expect(cache.thumbnail(row, storage: storage), isNot(first));
    });

    test("writing many thumbnails lists the folder once and deletes only "
        "the written songs' older files", () async {
      final small = await _png(320, 180);
      const count = 40;
      final rows = [
        for (var i = 0; i < count; i++)
          song("many${i.toString().padLeft(4, "0")}"),
      ];
      for (final row in rows) {
        storage.files["${row.uid}/bg.png"] = small;
        storage.keys["${row.uid}/bg.png"] = "c" * 64;
      }
      final old = Uint8List.fromList([1]);
      const folderPath = ThumbnailCache.folder;
      appData.files.addAll({
        "$folderPath/many0000-1111.png": old,
        "$folderPath/many0000-2222.png": old,
        "$folderPath/many0001-1111.png": old,
        // Another song whose uid starts with a written one's
        "$folderPath/many0000-def-3333.png": old,
        "$folderPath/other-1111.png": old,
        "$folderPath/notes.txt": old,
        "settings.json": old,
      });
      final folder = _CountingFolder(appData);
      final cache = ThumbnailCache.standalone(folder, clock: () => now);
      for (final row in rows) {
        (await resolve(cache.thumbnail(row, storage: storage)!)).dispose();
      }
      await pumpEventQueue();
      // Before the index each write listed the folder: 40 for 40 writes
      expect(folder.listings, {folderPath: 1});
      expect(appData.files.keys.toSet(), {
        for (final row in rows) "$folderPath/${row.uid}-${"c" * 64}.png",
        "$folderPath/many0000-def-3333.png",
        "$folderPath/other-1111.png",
        "$folderPath/notes.txt",
        "settings.json",
      });

      // A later change of one background still finds the written file
      storage.keys["many0002/bg.png"] = "d" * 64;
      (await resolve(cache.thumbnail(rows[2], storage: storage)!)).dispose();
      await pumpEventQueue();
      expect(
        thumbnailFiles(),
        contains("$folderPath/many0002-${"d" * 64}.png"),
      );
      expect(
        thumbnailFiles(),
        isNot(contains("$folderPath/many0002-${"c" * 64}.png")),
      );
      expect(folder.listings, {folderPath: 1});
    });

    test("a failed listing is tried again at the next write", () async {
      final folder = _CountingFolder(appData)..failListing = true;
      final cache = ThumbnailCache.standalone(folder, clock: () => now);
      appData.files["${ThumbnailCache.folder}/song0001-1111.png"] =
          Uint8List.fromList([1]);
      (await resolve(cache.thumbnail(song("song0002"), storage: storage)!))
          .dispose();
      await pumpEventQueue();
      folder.failListing = false;
      (await resolve(cache.thumbnail(song("song0001"), storage: storage)!))
          .dispose();
      await pumpEventQueue();
      expect(folder.listings, {ThumbnailCache.folder: 2});
      expect(thumbnailFiles().toSet(), {
        "${ThumbnailCache.folder}/song0001-${"a" * 64}.png",
        "${ThumbnailCache.folder}/song0002-${"a" * 64}.png",
      });
    });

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

    test("an older load that ends after the image cache was cleared doesn't "
        "evict the newer one", () async {
      storage.gate = Completer();
      final cache = newCache();
      final row = song("song0001");
      final stream = cache
          .thumbnail(row, storage: storage)!
          .resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener((info, _) => info.dispose());
      stream.addListener(listener);
      await pumpEventQueue();
      // The row scrolls away and the phone runs low on memory
      stream.removeListener(listener);
      PaintingBinding.instance.imageCache.clear();

      // The row comes back: a second load of the same key
      final provider = cache.thumbnail(row, storage: storage)!;
      final newer = resolve(provider);
      await pumpEventQueue();
      expect(storage.reads, hasLength(2));
      storage.gate!.complete();
      (await newer).dispose();
      await pumpEventQueue();
      expect(storage.bytesRead, background.length, reason: "the old dropped");
      expect(
        PaintingBinding.instance.imageCache.containsKey(provider),
        isTrue,
        reason: "the dropped load didn't evict the newer image",
      );
    });

    test("a failure doesn't hold a new storage back", () async {
      storage.offline = true;
      final row = song("song0001");
      final cache = newCache();
      await expectLater(
        resolve(cache.thumbnail(row, storage: storage)!),
        throwsA(anything),
      );
      // Logged in again: a new storage with the same songs
      final next = FakePreviewStorage()
        ..files.addAll(storage.files)
        ..keys.addAll(storage.keys);
      (await resolve(cache.thumbnail(row, storage: next)!)).dispose();
      expect(next.reads, hasLength(1));
    });

    test("failures long past their retry time are forgotten", () async {
      storage.offline = true;
      final cache = newCache();
      for (final uid in ["song0001", "song0002"]) {
        await expectLater(
          resolve(cache.thumbnail(song(uid), storage: storage)!),
          throwsA(anything),
        );
      }
      expect(cache.failureCount, 2);
      now = now.add(ThumbnailCache.maxRetryDelay * 2);
      await expectLater(
        resolve(cache.thumbnail(song("song0003"), storage: storage)!),
        throwsA(anything),
      );
      expect(cache.failureCount, 1);
    });
  });
}

/// A [MemoryFolderAccess] that counts how often each folder is listed.
final class _CountingFolder implements FolderAccess {
  _CountingFolder(this.inner);

  final MemoryFolderAccess inner;

  /// How many times each folder was listed.
  final listings = <String, int>{};

  /// Whether [list] throws as an unreadable folder does.
  var failListing = false;

  @override
  Future<List<FolderEntry>> list(String relPath) async {
    listings[relPath] = (listings[relPath] ?? 0) + 1;
    if (failListing) {
      throw SongStorageException("Can't list $relPath: unreadable.");
    }
    return inner.list(relPath);
  }

  @override
  String get path => inner.path;

  @override
  bool get isReadOnly => inner.isReadOnly;

  @override
  Future<bool> exists(String relPath) => inner.exists(relPath);

  @override
  Future<String?> readText(String relPath) => inner.readText(relPath);

  @override
  Future<Uint8List?> readBytes(String relPath) => inner.readBytes(relPath);

  @override
  Future<void> writeText(String relPath, String text) =>
      inner.writeText(relPath, text);

  @override
  Future<void> writeBytes(String relPath, Uint8List bytes) =>
      inner.writeBytes(relPath, bytes);

  @override
  Future<void> copy(String relPath, String targetRelPath) =>
      inner.copy(relPath, targetRelPath);

  @override
  Future<void> delete(String relPath) => inner.delete(relPath);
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
