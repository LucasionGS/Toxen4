import "dart:typed_data";

/// One channel's colour in a frame, 8 bits per component.
typedef HueChannelColor = ({int channelId, int red, int green, int blue});

/// Encodes HueStream v2 messages, the Entertainment API's binary frames, in
/// Toxen3's byte layout (`HueAPI.ts` `HueDTLSClient.sendChannels`):
///
/// | Bytes | Field |
/// |---|---|
/// | 0-8 | `HueStream` |
/// | 9-10 | version 2.0 |
/// | 11 | sequence |
/// | 12-13 | reserved |
/// | 14 | colour space, 0 = RGB |
/// | 15 | reserved |
/// | 16-51 | entertainment configuration id, 36 ASCII bytes |
/// | 52… | 7 bytes per channel: id, then R, G, B as 16-bit big endian |
///
/// The buffer is built once and reused; each [encode] rewrites the sequence
/// and the channels.
final class HueStreamFrame {
  /// Creates an encoder for the entertainment area [areaId].
  HueStreamFrame(this.areaId);

  /// The entertainment configuration id written into the header.
  final String areaId;

  static const headerSize = 52;
  static const sequenceOffset = 11;
  static const bytesPerChannel = 7;

  Uint8List? _buffer;
  int _capacity = 0;
  int _sequence = 0;

  /// Encodes [channels] with the next sequence number (wrapping at 255).
  /// The returned view is only valid until the next call.
  Uint8List encode(List<HueChannelColor> channels) {
    final buffer = _bufferFor(channels.length);
    _sequence = (_sequence + 1) & 0xff;
    buffer[sequenceOffset] = _sequence;

    var offset = headerSize;
    for (final channel in channels) {
      buffer[offset] = channel.channelId & 0xff;
      // 8 bits to 16: (v << 8) | v maps 255 to 0xffff exactly
      _writeComponent(buffer, offset + 1, channel.red);
      _writeComponent(buffer, offset + 3, channel.green);
      _writeComponent(buffer, offset + 5, channel.blue);
      offset += bytesPerChannel;
    }
    return Uint8List.sublistView(buffer, 0, offset);
  }

  static void _writeComponent(Uint8List buffer, int offset, int value) {
    final byte = value & 0xff;
    buffer[offset] = byte;
    buffer[offset + 1] = byte;
  }

  Uint8List _bufferFor(int channelCount) {
    final existing = _buffer;
    if (existing != null && _capacity >= channelCount) return existing;
    final buffer = Uint8List(headerSize + channelCount * bytesPerChannel);
    buffer.setRange(0, 9, "HueStream".codeUnits);
    buffer[9] = 0x02; // Version 2.0
    buffer[10] = 0x00;
    buffer[14] = 0x00; // RGB
    final id = areaId.codeUnits;
    for (var i = 0; i < 36; i++) {
      buffer[16 + i] = i < id.length ? id[i] & 0xff : 0;
    }
    _buffer = buffer;
    _capacity = channelCount;
    return buffer;
  }
}
