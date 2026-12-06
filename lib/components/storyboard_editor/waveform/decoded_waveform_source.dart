import "dart:async";

import "package:flutter/foundation.dart";

import "../../../toxen/song.dart";
import "waveform_cache.dart";
import "waveform_source.dart";

/// Reads a song's media file and turns its audio into [WaveformPeaks]. The
/// platform provides it: ffmpeg or the Rust decoder (`waveform_decoder_io`).
abstract interface class WaveformDecoder {
  /// The media file of [song], or null when it has none on disk. Throws
  /// when the file can't be read.
  Future<WaveformMedia?> locate(Song song);

  /// Decodes [media] to peaks of [msPerPeak], or null when it has no sound.
  /// Throws, with a message that says why, when it can't be decoded.
  Future<WaveformPeaks?> decode(WaveformMedia media, {double msPerPeak = 10});
}

/// A [WaveformSource] that decodes the song once with a [WaveformDecoder] and
/// keeps the peaks in a [WaveformCache], so the next open is a small read.
///
/// It never throws: a song with no file, a failed decode or a broken cache
/// gives null (or a fresh decode), and the reason goes to the log.
final class DecodedWaveformSource implements WaveformSource {
  /// Creates a source that decodes with [decoder] and, when given, caches in
  /// [cache].
  DecodedWaveformSource({
    required this.decoder,
    this.cache,
    this.msPerPeak = 10,
  });

  /// Reads and decodes the media.
  final WaveformDecoder decoder;

  /// Where made peaks are kept, or null to decode every time.
  final WaveformCache? cache;

  /// How much song time one peak covers.
  final double msPerPeak;

  /// Decodes running now, by the identity of the file, so asking twice for
  /// one song decodes once.
  final _running = <String, Future<WaveformPeaks?>>{};

  @override
  Future<WaveformPeaks?> peaksFor(Song song) async {
    try {
      final media = await decoder.locate(song);
      if (media == null) return null;
      final key = "${media.path}|${media.sizeBytes}|${media.modifiedMs}";
      final running = _running[key];
      if (running != null) return await running;
      final started = _make(media);
      _running[key] = started;
      try {
        return await started;
      } finally {
        unawaited(_running.remove(key));
      }
    } on Object catch (error) {
      debugPrint("[Waveform] No waveform for ${song.displayName}: $error");
      return null;
    }
  }

  Future<WaveformPeaks?> _make(WaveformMedia media) async {
    final cached = await cache?.read(media, msPerPeak);
    if (cached != null) return cached;
    final peaks = await decoder.decode(media, msPerPeak: msPerPeak);
    if (peaks != null) await cache?.write(media, peaks);
    return peaks;
  }
}
