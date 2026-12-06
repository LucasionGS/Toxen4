import "dart:math" as math;
import "dart:typed_data";

import "../../../toxen/song.dart";

/// A song's loudness over time, reduced to one peak per [msPerPeak], for the
/// waveform track under the ruler.
final class WaveformPeaks {
  /// Creates peaks. Each value in [peaks] is the largest absolute sample in
  /// its slot, from 0 to 1.
  const WaveformPeaks({required this.msPerPeak, required this.peaks});

  /// How much song time one peak covers.
  final double msPerPeak;

  final Float32List peaks;

  /// The song length the peaks cover.
  double get durationMs => peaks.length * msPerPeak;

  /// The largest peak between [startMs] and [endMs], or 0 outside the song.
  double maxIn(double startMs, double endMs) {
    if (peaks.isEmpty || endMs <= 0 || startMs >= durationMs) return 0;
    final first = math.max(0, (startMs / msPerPeak).floor());
    final last = math.min(peaks.length - 1, (endMs / msPerPeak).ceil());
    var max = 0.0;
    for (var i = first; i <= last; i++) {
      if (peaks[i] > max) max = peaks[i];
    }
    return max;
  }
}

/// Where the editor gets a song's [WaveformPeaks].
///
/// Until a decoder exists, the editor uses [NoWaveformSource] and hides the
/// track. A real source decodes once (ffmpeg on desktop, the Rust decoder
/// on mobile), caches the peaks in the app data, and plugs in by being
/// passed to `StoryboardEditorSession`. The timeline needs no change.
abstract interface class WaveformSource {
  /// The peaks of [song]'s media, or null when they can't be made. The
  /// track is hidden then. Must not throw.
  Future<WaveformPeaks?> peaksFor(Song song);
}

/// A [WaveformSource] with no peaks, which hides the waveform track.
final class NoWaveformSource implements WaveformSource {
  /// Creates the source.
  const NoWaveformSource();

  @override
  Future<WaveformPeaks?> peaksFor(Song song) async => null;
}
