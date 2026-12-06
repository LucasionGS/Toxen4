import "dart:math" as math;
import "dart:typed_data";

import "waveform_source.dart";

/// Reduces 16-bit PCM to [WaveformPeaks], a chunk at a time, so a decoder
/// can stream the audio through it without holding it in memory.
///
/// Each slot of [msPerPeak] keeps the largest absolute sample in it, over
/// all channels. [finish] scales the whole track so its loudest slot is 1.
final class PeakReducer {
  /// Creates a reducer for audio at [sampleRate] frames a second with
  /// [channels] interleaved channels. Frames past [maxPeaks] slots are
  /// dropped.
  PeakReducer({
    required this.sampleRate,
    this.channels = 1,
    this.msPerPeak = 10,
    this.maxPeaks = defaultMaxPeaks,
  }) : assert(sampleRate > 0),
       assert(channels > 0),
       assert(msPerPeak > 0),
       _framesPerPeak = sampleRate * msPerPeak / 1000;

  /// The slots of a 2 hour track at 10 ms. Longer audio is cut off here.
  static const defaultMaxPeaks = 720000;

  /// Frames a second.
  final int sampleRate;

  /// Interleaved channels in the audio fed to [addPcm16].
  final int channels;

  /// How much song time one peak covers.
  final double msPerPeak;

  /// The most slots to keep.
  final int maxPeaks;

  final double _framesPerPeak;
  var _peaks = Int32List(4096);
  var _slots = 0;
  var _frame = 0;

  /// Bytes of a frame that the last chunk ended in the middle of.
  final _carry = <int>[];

  /// Whether [maxPeaks] slots are full, so more audio is ignored.
  bool get isFull => _frame >= _maxFrames;

  int get _maxFrames => (maxPeaks * _framesPerPeak).ceil();

  /// Feeds [bytes], little-endian signed 16-bit samples with [channels]
  /// interleaved. A frame split across two calls is joined.
  void addPcm16(Uint8List bytes) {
    if (isFull || bytes.isEmpty) return;
    final frameBytes = channels * 2;
    var start = 0;
    if (_carry.isNotEmpty) {
      final missing = frameBytes - _carry.length;
      if (bytes.length < missing) {
        _carry.addAll(bytes);
        return;
      }
      _carry.addAll(bytes.sublist(0, missing));
      _addFrames(Uint8List.fromList(_carry), 0, 1);
      _carry.clear();
      start = missing;
    }
    final frames = (bytes.length - start) ~/ frameBytes;
    _addFrames(bytes, start, frames);
    final used = start + frames * frameBytes;
    if (used < bytes.length) _carry.addAll(bytes.sublist(used));
  }

  void _addFrames(Uint8List bytes, int start, int frames) {
    final data = ByteData.sublistView(bytes);
    final maxFrames = _maxFrames;
    var offset = start;
    for (var i = 0; i < frames && _frame < maxFrames; i++) {
      var loudest = 0;
      for (var c = 0; c < channels; c++) {
        final sample = data.getInt16(offset, Endian.little);
        offset += 2;
        final magnitude = sample < 0 ? -sample : sample;
        if (magnitude > loudest) loudest = magnitude;
      }
      final slot = (_frame / _framesPerPeak).floor();
      if (slot >= _peaks.length) _grow(slot + 1);
      if (loudest > _peaks[slot]) _peaks[slot] = loudest;
      if (slot >= _slots) _slots = slot + 1;
      _frame++;
    }
  }

  void _grow(int needed) {
    final grown = Int32List(math.max(needed, _peaks.length * 2));
    grown.setRange(0, _peaks.length, _peaks);
    _peaks = grown;
  }

  /// The peaks of everything fed so far, or null when it was silent or
  /// empty. The reducer can't be fed after this.
  WaveformPeaks? finish() {
    var loudest = 0;
    for (var i = 0; i < _slots; i++) {
      if (_peaks[i] > loudest) loudest = _peaks[i];
    }
    if (loudest == 0) return null;
    final result = Float32List(_slots);
    for (var i = 0; i < _slots; i++) {
      result[i] = _peaks[i] / loudest;
    }
    return WaveformPeaks(msPerPeak: msPerPeak, peaks: result);
  }
}
