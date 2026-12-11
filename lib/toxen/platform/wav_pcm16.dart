import "dart:io";
import "dart:typed_data";

/// Where the samples of a 16-bit PCM WAV file are: [channels] interleaved
/// at [sampleRate], [dataBytes] bytes from byte [dataStart].
typedef WavPcm16Layout = ({
  int channels,
  int sampleRate,
  int dataStart,
  int dataBytes,
});

/// Walks the RIFF chunks of the open WAV [file] for its `fmt ` and `data`
/// chunks. The Rust decoder (`PcmDecoder`) writes such files.
///
/// Throws a [FormatException] when it isn't a 16-bit PCM WAV, and a
/// [FileSystemException] when it can't be read.
WavPcm16Layout readWavPcm16Layout(RandomAccessFile file) {
  final length = file.lengthSync();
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
