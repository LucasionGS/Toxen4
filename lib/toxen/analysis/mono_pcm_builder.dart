import "dart:math" as math;
import "dart:typed_data";

/// Collects 16-bit PCM chunks into mono float samples at a lower rate, for
/// the analysis.
///
/// Channels are averaged, and every [factor] frames are averaged into one
/// sample (a crude low-pass, enough for onsets and loudness), so 44100 Hz
/// stereo becomes 11025 Hz mono. Chunks may end in the middle of a frame.
final class MonoPcmBuilder {
  /// Creates a builder for [channels] interleaved channels at [sourceRate]
  /// Hz that keeps about [targetRate] samples a second (never fewer).
  MonoPcmBuilder({
    required this.channels,
    required this.sourceRate,
    int targetRate = 11025,
    this.maxLength,
  }) : factor = math.max(1, sourceRate ~/ targetRate) {
    if (channels < 1 || sourceRate < 1) {
      throw ArgumentError("The audio needs at least one channel and a rate.");
    }
  }

  /// Interleaved channels of the PCM fed to [addPcm16].
  final int channels;

  /// Frames a second of the PCM fed to [addPcm16].
  final int sourceRate;

  /// Source frames averaged into one sample.
  final int factor;

  /// The most audio kept, or null for no limit. Later audio is ignored.
  final Duration? maxLength;

  var _samples = Float32List(1 << 16);
  var _length = 0;
  final _carry = <int>[];
  var _sum = 0.0;
  var _summed = 0;

  /// Samples a second of [finish]'s result.
  int get sampleRate => sourceRate ~/ factor;

  /// Samples collected so far.
  int get length => _length;

  /// How much audio has been collected so far.
  Duration get collected =>
      Duration(microseconds: (_length * 1000000 / sampleRate).round());

  /// Whether [maxLength] is collected, so more audio is ignored.
  bool get isFull {
    final limit = maxLength;
    if (limit == null) return false;
    return _length >= limit.inMicroseconds * sampleRate ~/ 1000000;
  }

  /// Feeds [bytes]: little-endian signed 16-bit samples, [channels]
  /// interleaved.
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
      _addFrames(ByteData.sublistView(Uint8List.fromList(_carry)), 0, 1);
      _carry.clear();
      start = missing;
    }
    final frames = (bytes.length - start) ~/ frameBytes;
    _addFrames(ByteData.sublistView(bytes), start, frames);
    final rest = start + frames * frameBytes;
    if (rest < bytes.length) _carry.addAll(bytes.sublist(rest));
  }

  /// The collected samples, -1 to 1. The builder is empty afterwards.
  Float32List finish() {
    final out = Float32List.sublistView(_samples, 0, _length);
    _samples = Float32List(1 << 16);
    _length = 0;
    _carry.clear();
    _sum = 0;
    _summed = 0;
    return Float32List.fromList(out);
  }

  void _addFrames(ByteData data, int offset, int frames) {
    final scale = 1 / (32768 * channels);
    var position = offset;
    for (var f = 0; f < frames; f++) {
      var frame = 0;
      for (var c = 0; c < channels; c++) {
        frame += data.getInt16(position, Endian.little);
        position += 2;
      }
      _sum += frame * scale;
      if (++_summed < factor) continue;
      if (isFull) return;
      if (_length == _samples.length) {
        _samples = Float32List(_samples.length * 2)..setAll(0, _samples);
      }
      _samples[_length++] = _sum / factor;
      _sum = 0;
      _summed = 0;
    }
  }
}
