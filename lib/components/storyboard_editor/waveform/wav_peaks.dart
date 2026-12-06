import "dart:io";
import "dart:typed_data";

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
    final length = file.lengthSync();
    final header = _findData(file, length);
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

typedef _WavHeader = ({
  int channels,
  int sampleRate,
  int dataStart,
  int dataBytes,
});

// Walks the RIFF chunks for `fmt ` and `data`.
_WavHeader _findData(RandomAccessFile file, int length) {
  file.setPositionSync(0);
  final riff = file.readSync(12);
  if (riff.length < 12 || String.fromCharCodes(riff.sublist(0, 4)) != "RIFF") {
    throw const FormatException("Not a WAV file.");
  }
  if (String.fromCharCodes(riff.sublist(8, 12)) != "WAVE") {
    throw const FormatException("Not a WAV file.");
  }
  int? channels;
  int? sampleRate;
  var position = 12;
  while (position + 8 <= length) {
    file.setPositionSync(position);
    final head = ByteData.sublistView(file.readSync(8));
    final id = String.fromCharCodes(
      head.buffer.asUint8List(head.offsetInBytes, 4),
    );
    final size = head.getUint32(4, Endian.little);
    final body = position + 8;
    if (id == "fmt ") {
      final fmt = ByteData.sublistView(file.readSync(16));
      final format = fmt.getUint16(0, Endian.little);
      channels = fmt.getUint16(2, Endian.little);
      sampleRate = fmt.getUint32(4, Endian.little);
      final bits = fmt.getUint16(14, Endian.little);
      // 0xFFFE is WAVE_FORMAT_EXTENSIBLE, which the decoder never writes
      // with anything but PCM
      if ((format != 1 && format != 0xfffe) || bits != 16) {
        throw const FormatException("The WAV file isn't 16-bit PCM.");
      }
    } else if (id == "data") {
      if (channels == null || sampleRate == null) {
        throw const FormatException("The WAV file has no format chunk.");
      }
      if (channels < 1 || sampleRate < 1) {
        throw const FormatException("The WAV file has no audio format.");
      }
      // A streamed file can leave the size at 0 or 0xFFFFFFFF
      final available = length - body;
      final bytes = size == 0 || size > available ? available : size;
      return (
        channels: channels,
        sampleRate: sampleRate,
        dataStart: body,
        dataBytes: bytes,
      );
    }
    position = body + size + (size.isOdd ? 1 : 0);
  }
  throw const FormatException("The WAV file has no audio data.");
}
