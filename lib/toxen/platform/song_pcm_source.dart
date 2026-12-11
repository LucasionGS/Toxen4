import "dart:typed_data";

import "tool_process.dart";

/// Decodes a song's media file to mono samples for the audio analysis
/// (`SongAnalyzer`).
///
/// `IoSongPcmSource` on platforms with files (ffmpeg on desktop, the Rust
/// decoder on mobile), [NoSongPcmSource] on the web. UI checks
/// [isAvailable] before offering anything that needs it.
abstract interface class SongPcmSource {
  /// Samples a second the analysis asks for: enough for onsets up to about
  /// 5 kHz, and cheap to analyse.
  static const defaultSampleRate = 11025;

  /// The most audio decoded from one file; the rest of a longer file is
  /// left out.
  static const defaultMaxLength = Duration(minutes: 30);

  /// Whether [decode] can work on this platform.
  bool get isAvailable;

  /// Decodes the first audio track of the media file at [path] to mono
  /// samples at about [sampleRate] Hz, at most [maxLength] of it.
  ///
  /// [expectedLength] is the song's length when known; [onProgress] then
  /// gets the fraction decoded, from 0 to 1. Throws a `MediaToolsException`
  /// whose message says why the file can't be decoded, and
  /// `MediaToolsCancelled` after [cancel].
  Future<SongPcm> decode(
    String path, {
    int sampleRate = defaultSampleRate,
    Duration maxLength = defaultMaxLength,
    Duration? expectedLength,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  });
}

/// Mono audio from [SongPcmSource.decode].
final class SongPcm {
  /// Creates audio of [samples] at [sampleRate] Hz.
  const SongPcm(this.samples, this.sampleRate);

  /// Samples, -1 to 1.
  final Float32List samples;

  /// Samples a second.
  final int sampleRate;

  /// The length of the audio.
  Duration get duration =>
      Duration(microseconds: (samples.length * 1000000 / sampleRate).round());
}
