import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/waveform/waveform_cache.dart";
import "package:toxen/components/storyboard_editor/waveform/waveform_source.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";

const _media = WaveformMedia(
  path: "/music/a.mp3",
  sizeBytes: 123456,
  modifiedMs: 1700000000123,
);

WaveformPeaks _peaks() => WaveformPeaks(
  msPerPeak: 10,
  peaks: Float32List.fromList([0, 0.25, 1, 0.5]),
);

void main() {
  group("WaveformCache", () {
    test("round trips the peaks", () async {
      final folder = MemoryFolderAccess();
      final cache = WaveformCache(folder);
      await cache.write(_media, _peaks());
      expect(folder.files.keys.single, WaveformCache.fileFor(_media.path));
      final read = await cache.read(_media, 10);
      expect(read, isNotNull);
      expect(read!.msPerPeak, 10);
      expect(read.peaks, _peaks().peaks);
    });

    test("reads nothing when there is no file", () async {
      expect(
        await WaveformCache(MemoryFolderAccess()).read(_media, 10),
        isNull,
      );
    });

    test(
      "is invalid once the size, modified time or slot length change",
      () async {
        final cache = WaveformCache(MemoryFolderAccess());
        await cache.write(_media, _peaks());
        expect(
          await cache.read(
            const WaveformMedia(
              path: "/music/a.mp3",
              sizeBytes: 123457,
              modifiedMs: 1700000000123,
            ),
            10,
          ),
          isNull,
        );
        expect(
          await cache.read(
            const WaveformMedia(
              path: "/music/a.mp3",
              sizeBytes: 123456,
              modifiedMs: 1700000000124,
            ),
            10,
          ),
          isNull,
        );
        expect(await cache.read(_media, 20), isNull);
        expect(await cache.read(_media, 10), isNotNull);
      },
    );

    test("keeps one file per path and replaces it", () async {
      final folder = MemoryFolderAccess();
      final cache = WaveformCache(folder);
      const changed = WaveformMedia(
        path: "/music/a.mp3",
        sizeBytes: 9,
        modifiedMs: 5,
      );
      await cache.write(_media, _peaks());
      await cache.write(
        changed,
        WaveformPeaks(msPerPeak: 10, peaks: Float32List.fromList([1])),
      );
      expect(folder.files, hasLength(1));
      expect(await cache.read(_media, 10), isNull);
      expect((await cache.read(changed, 10))!.peaks, [1.0]);
    });

    test("gives different files to different paths", () {
      expect(
        WaveformCache.fileFor("/music/a.mp3"),
        isNot(WaveformCache.fileFor("/music/b.mp3")),
      );
    });

    test("treats a truncated or foreign file as missing", () async {
      final folder = MemoryFolderAccess();
      final cache = WaveformCache(folder);
      await cache.write(_media, _peaks());
      final key = WaveformCache.fileFor(_media.path);
      final good = folder.files[key]!;
      folder.files[key] = Uint8List.sublistView(good, 0, good.length - 2);
      expect(await cache.read(_media, 10), isNull);
      folder.files[key] = Uint8List.fromList(List.filled(80, 7));
      expect(await cache.read(_media, 10), isNull);
      folder.files[key] = Uint8List(3);
      expect(await cache.read(_media, 10), isNull);
    });
  });
}
