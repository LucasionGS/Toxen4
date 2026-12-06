import "dart:async";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/waveform/decoded_waveform_source.dart";
import "package:toxen/components/storyboard_editor/waveform/waveform_cache.dart";
import "package:toxen/components/storyboard_editor/waveform/waveform_source.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/song.dart";

class _FakeDecoder implements WaveformDecoder {
  WaveformMedia? media = const WaveformMedia(
    path: "/music/a.mp3",
    sizeBytes: 100,
    modifiedMs: 1000,
  );
  Object? locateError;
  Object? decodeError;
  Completer<void>? gate;
  var decodes = 0;

  @override
  Future<WaveformMedia?> locate(Song song) async {
    if (locateError != null) throw locateError!;
    return media;
  }

  @override
  Future<WaveformPeaks?> decode(
    WaveformMedia media, {
    double msPerPeak = 10,
  }) async {
    decodes++;
    await gate?.future;
    if (decodeError != null) throw decodeError!;
    return WaveformPeaks(
      msPerPeak: msPerPeak,
      peaks: Float32List.fromList([0.5, 1]),
    );
  }
}

class _BrokenFolder implements FolderAccess {
  @override
  Future<Uint8List?> readBytes(String relPath) =>
      throw StateError("disk on fire");

  @override
  Future<void> writeBytes(String relPath, Uint8List bytes) =>
      throw StateError("disk on fire");

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError("disk on fire");
}

void main() {
  final song = Song(uid: "s");

  group("DecodedWaveformSource", () {
    test("decodes, then serves the next call from the cache", () async {
      final decoder = _FakeDecoder();
      final folder = MemoryFolderAccess();
      final source = DecodedWaveformSource(
        decoder: decoder,
        cache: WaveformCache(folder),
      );
      final first = await source.peaksFor(song);
      expect(first!.peaks, [0.5, 1.0]);
      expect(decoder.decodes, 1);
      expect(folder.files, hasLength(1));
      final second = await source.peaksFor(song);
      expect(second!.peaks, [0.5, 1.0]);
      expect(decoder.decodes, 1);
    });

    test("decodes again when the file's size or time changed", () async {
      final decoder = _FakeDecoder();
      final source = DecodedWaveformSource(
        decoder: decoder,
        cache: WaveformCache(MemoryFolderAccess()),
      );
      await source.peaksFor(song);
      decoder.media = const WaveformMedia(
        path: "/music/a.mp3",
        sizeBytes: 100,
        modifiedMs: 2000,
      );
      await source.peaksFor(song);
      expect(decoder.decodes, 2);
      decoder.media = const WaveformMedia(
        path: "/music/a.mp3",
        sizeBytes: 101,
        modifiedMs: 2000,
      );
      await source.peaksFor(song);
      expect(decoder.decodes, 3);
      await source.peaksFor(song);
      expect(decoder.decodes, 3);
    });

    test("decodes once for two asks at the same time", () async {
      final decoder = _FakeDecoder()..gate = Completer<void>();
      final source = DecodedWaveformSource(decoder: decoder);
      final a = source.peaksFor(song);
      final b = source.peaksFor(song);
      await Future<void>.delayed(Duration.zero);
      decoder.gate!.complete();
      expect(await a, isNotNull);
      expect(await b, isNotNull);
      expect(decoder.decodes, 1);
    });

    test("is null when the song has no file", () async {
      final decoder = _FakeDecoder()..media = null;
      final source = DecodedWaveformSource(decoder: decoder);
      expect(await source.peaksFor(song), isNull);
      expect(decoder.decodes, 0);
    });

    test("is null, and doesn't throw, when decoding fails", () async {
      final decoder = _FakeDecoder()..decodeError = Exception("no codec");
      final folder = MemoryFolderAccess();
      final source = DecodedWaveformSource(
        decoder: decoder,
        cache: WaveformCache(folder),
      );
      expect(await source.peaksFor(song), isNull);
      expect(folder.files, isEmpty);
      // A later try decodes again instead of remembering the failure
      decoder.decodeError = null;
      expect(await source.peaksFor(song), isNotNull);
    });

    test("is null, and doesn't throw, when the file can't be read", () async {
      final decoder = _FakeDecoder()..locateError = StateError("gone");
      final source = DecodedWaveformSource(decoder: decoder);
      expect(await source.peaksFor(song), isNull);
    });

    test("still gives peaks when the cache is broken", () async {
      final decoder = _FakeDecoder();
      final source = DecodedWaveformSource(
        decoder: decoder,
        cache: WaveformCache(_BrokenFolder()),
      );
      expect(await source.peaksFor(song), isNotNull);
      expect(decoder.decodes, 1);
    });
  });
}
