import "dart:io";

import "../../../toxen/platform/wav_pcm16.dart";
import "peak_reducer.dart";
import "waveform_source.dart";

/// How many bytes of a WAV file are read at once.
const _readChunkBytes = 256 * 1024;

/// Reduces the 16-bit PCM WAV file at [path] to peaks of [msPerPeak], reading
/// it in chunks. Runs on the calling isolate, so callers pass it to
/// `Isolate.run`.
///
/// Returns null when the file has no sound. Throws a [FormatException] when
/// it isn't a 16-bit PCM WAV (the Rust decoder writes those), and a
/// [FileSystemException] when it can't be read.
WaveformPeaks? reduceWavFile(
  String path, {
  double msPerPeak = 10,
  int maxPeaks = PeakReducer.defaultMaxPeaks,
}) {
  final file = File(path).openSync();
  try {
    final header = readWavPcm16Layout(file);
    final reducer = PeakReducer(
      sampleRate: header.sampleRate,
      channels: header.channels,
      msPerPeak: msPerPeak,
      maxPeaks: maxPeaks,
    );
    var remaining = header.dataBytes;
    file.setPositionSync(header.dataStart);
    while (remaining > 0 && !reducer.isFull) {
      final chunk = file.readSync(
        remaining < _readChunkBytes ? remaining : _readChunkBytes,
      );
      if (chunk.isEmpty) break;
      reducer.addPcm16(chunk);
      remaining -= chunk.length;
    }
    return reducer.finish();
  } finally {
    file.closeSync();
  }
}
