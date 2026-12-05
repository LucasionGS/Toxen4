import "dart:math";
import "dart:typed_data";

/// A small baseline JPEG encoder (JFIF, YCbCr 4:2:0, the standard Huffman
/// tables), for images the app keeps on disk, such as song covers.
///
/// The engine can only encode PNG, which is lossless and so 5 to 10 times
/// larger for a photo. This runs anywhere Dart does (web included) and has
/// no state, so it can run in another isolate (`compute`).
final class JpegEncoder {
  JpegEncoder._();

  /// Encodes [rgba], [width]x[height] pixels of 4 bytes each, as a JPEG.
  /// Alpha is ignored, so premultiplied pixels come out as if over black.
  /// [quality] is 1 (smallest) to 100 (best), scaled as libjpeg does.
  ///
  /// Throws an [ArgumentError] when the sizes don't match [rgba].
  static Uint8List encodeRgba(
    Uint8List rgba,
    int width,
    int height, {
    int quality = 80,
  }) {
    if (width < 1 || height < 1 || width > 65535 || height > 65535) {
      throw ArgumentError(
        "A JPEG is 1 to 65535 pixels wide and high, not "
        "${width}x$height.",
      );
    }
    if (rgba.length < width * height * 4) {
      throw ArgumentError(
        "${rgba.length} bytes can't hold ${width}x$height "
        "RGBA pixels.",
      );
    }
    return _Encoder(rgba, width, height, quality.clamp(1, 100)).encode();
  }

  //#region Tables

  /// Position in a block, row by row, of each coefficient in zigzag order.
  static const _zigzag = [
    0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, //
    12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28,
    35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51,
    58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63,
  ];

  // The example tables of the JPEG standard (Annex K), row by row
  static const _lumaQuant = [
    16, 11, 10, 16, 24, 40, 51, 61, //
    12, 12, 14, 19, 26, 58, 60, 55,
    14, 13, 16, 24, 40, 57, 69, 56,
    14, 17, 22, 29, 51, 87, 80, 62,
    18, 22, 37, 56, 68, 109, 103, 77,
    24, 35, 55, 64, 81, 104, 113, 92,
    49, 64, 78, 87, 103, 121, 120, 101,
    72, 92, 95, 98, 112, 100, 103, 99,
  ];

  static const _chromaQuant = [
    17, 18, 24, 47, 99, 99, 99, 99, //
    18, 21, 26, 66, 99, 99, 99, 99,
    24, 26, 56, 99, 99, 99, 99, 99,
    47, 66, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
  ];

  // Huffman tables (Annex K.3): code counts per length 1 to 16, then values
  static const _lumaDcCounts = [0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0];
  static const _lumaDcValues = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
  static const _chromaDcCounts = [
    0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, //
  ];
  static const _chromaDcValues = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
  static const _lumaAcCounts = [
    0, 2, 1, 3, 3, 2, 4, 3, 5, 5, 4, 4, 0, 0, 1, 0x7d, //
  ];
  static const _lumaAcValues = [
    0x01, 0x02, 0x03, 0x00, 0x04, 0x11, 0x05, 0x12, 0x21, 0x31, 0x41, 0x06, //
    0x13, 0x51, 0x61, 0x07, 0x22, 0x71, 0x14, 0x32, 0x81, 0x91, 0xa1, 0x08,
    0x23, 0x42, 0xb1, 0xc1, 0x15, 0x52, 0xd1, 0xf0, 0x24, 0x33, 0x62, 0x72,
    0x82, 0x09, 0x0a, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x25, 0x26, 0x27, 0x28,
    0x29, 0x2a, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3a, 0x43, 0x44, 0x45,
    0x46, 0x47, 0x48, 0x49, 0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59,
    0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69, 0x6a, 0x73, 0x74, 0x75,
    0x76, 0x77, 0x78, 0x79, 0x7a, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89,
    0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9a, 0xa2, 0xa3,
    0xa4, 0xa5, 0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6,
    0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, 0xc4, 0xc5, 0xc6, 0xc7, 0xc8, 0xc9,
    0xca, 0xd2, 0xd3, 0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda, 0xe1, 0xe2,
    0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea, 0xf1, 0xf2, 0xf3, 0xf4,
    0xf5, 0xf6, 0xf7, 0xf8, 0xf9, 0xfa,
  ];
  static const _chromaAcCounts = [
    0, 2, 1, 2, 4, 4, 3, 4, 7, 5, 4, 4, 0, 1, 2, 0x77, //
  ];
  static const _chromaAcValues = [
    0x00, 0x01, 0x02, 0x03, 0x11, 0x04, 0x05, 0x21, 0x31, 0x06, 0x12, 0x41, //
    0x51, 0x07, 0x61, 0x71, 0x13, 0x22, 0x32, 0x81, 0x08, 0x14, 0x42, 0x91,
    0xa1, 0xb1, 0xc1, 0x09, 0x23, 0x33, 0x52, 0xf0, 0x15, 0x62, 0x72, 0xd1,
    0x0a, 0x16, 0x24, 0x34, 0xe1, 0x25, 0xf1, 0x17, 0x18, 0x19, 0x1a, 0x26,
    0x27, 0x28, 0x29, 0x2a, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3a, 0x43, 0x44,
    0x45, 0x46, 0x47, 0x48, 0x49, 0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58,
    0x59, 0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69, 0x6a, 0x73, 0x74,
    0x75, 0x76, 0x77, 0x78, 0x79, 0x7a, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87,
    0x88, 0x89, 0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9a,
    0xa2, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4,
    0xb5, 0xb6, 0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, 0xc4, 0xc5, 0xc6, 0xc7,
    0xc8, 0xc9, 0xca, 0xd2, 0xd3, 0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda,
    0xe2, 0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea, 0xf2, 0xf3, 0xf4,
    0xf5, 0xf6, 0xf7, 0xf8, 0xf9, 0xfa,
  ];

  /// `C(u) / 2 * cos((2x + 1) * u * pi / 16)` at `u * 8 + x`, the 1D DCT.
  static final _cosines = Float64List.fromList([
    for (var u = 0; u < 8; u++)
      for (var x = 0; x < 8; x++)
        (u == 0 ? sqrt1_2 : 1.0) / 2 * cos((2 * x + 1) * u * pi / 16),
  ]);

  //#endregion
}

/// One encoding run: the scaled tables, the bit writer and the output.
final class _Encoder {
  _Encoder(this._rgba, this._width, this._height, int quality)
    : _lumaQuant = _scaled(JpegEncoder._lumaQuant, quality),
      _chromaQuant = _scaled(JpegEncoder._chromaQuant, quality);

  final Uint8List _rgba;
  final int _width;
  final int _height;
  final Uint8List _lumaQuant;
  final Uint8List _chromaQuant;
  final _lumaDc = _HuffmanTable(
    JpegEncoder._lumaDcCounts,
    JpegEncoder._lumaDcValues,
  );
  final _lumaAc = _HuffmanTable(
    JpegEncoder._lumaAcCounts,
    JpegEncoder._lumaAcValues,
  );
  final _chromaDc = _HuffmanTable(
    JpegEncoder._chromaDcCounts,
    JpegEncoder._chromaDcValues,
  );
  final _chromaAc = _HuffmanTable(
    JpegEncoder._chromaAcCounts,
    JpegEncoder._chromaAcValues,
  );

  late Uint8List _out = Uint8List(4096 + _width * _height ~/ 2);
  var _length = 0;
  var _bits = 0;
  var _bitCount = 0;

  // Per block scratch space
  final _samples = Float64List(64);
  final _rows = Float64List(64);
  final _coefficients = Int32List(64);
  // One MCU's planes: 16x16 luma, and chroma averaged to 8x8
  final _y = Float64List(256);
  final _cb = Float64List(64);
  final _cr = Float64List(64);

  /// The libjpeg quality scaling of [base]: 50 keeps it, higher divides it.
  static Uint8List _scaled(List<int> base, int quality) {
    final scale = quality < 50 ? 5000 ~/ quality : 200 - quality * 2;
    return Uint8List.fromList([
      for (final value in base) ((value * scale + 50) ~/ 100).clamp(1, 255),
    ]);
  }

  Uint8List encode() {
    _writeHeaders();
    var lumaDc = 0;
    var cbDc = 0;
    var crDc = 0;
    for (var top = 0; top < _height; top += 16) {
      for (var left = 0; left < _width; left += 16) {
        _readMcu(left, top);
        for (final (dx, dy) in const [(0, 0), (8, 0), (0, 8), (8, 8)]) {
          for (var i = 0; i < 64; i++) {
            _samples[i] = _y[(dy + (i >> 3)) * 16 + dx + (i & 7)];
          }
          lumaDc = _writeBlock(lumaDc, _lumaQuant, _lumaDc, _lumaAc);
        }
        _samples.setAll(0, _cb);
        cbDc = _writeBlock(cbDc, _chromaQuant, _chromaDc, _chromaAc);
        _samples.setAll(0, _cr);
        crDc = _writeBlock(crDc, _chromaQuant, _chromaDc, _chromaAc);
      }
    }
    // Pad the last byte with 1 bits, as the standard asks
    if (_bitCount > 0) _writeBits(0x7F, 8 - _bitCount);
    _writeMarker(0xD9);
    return Uint8List.sublistView(_out, 0, _length);
  }

  /// Converts the 16x16 pixels at [left], [top] to level-shifted YCbCr, with
  /// edge pixels repeated past the image's right and bottom.
  void _readMcu(int left, int top) {
    _cb.fillRange(0, 64, 0);
    _cr.fillRange(0, 64, 0);
    for (var row = 0; row < 16; row++) {
      final y = min(top + row, _height - 1);
      for (var column = 0; column < 16; column++) {
        final x = min(left + column, _width - 1);
        final offset = (y * _width + x) * 4;
        final r = _rgba[offset];
        final g = _rgba[offset + 1];
        final b = _rgba[offset + 2];
        _y[row * 16 + column] = 0.299 * r + 0.587 * g + 0.114 * b - 128;
        final chroma = (row >> 1) * 8 + (column >> 1);
        _cb[chroma] += -0.168736 * r - 0.331264 * g + 0.5 * b;
        _cr[chroma] += 0.5 * r - 0.418688 * g - 0.081312 * b;
      }
    }
    // The +128 of Cb and Cr cancels against the level shift
    for (var i = 0; i < 64; i++) {
      _cb[i] /= 4;
      _cr[i] /= 4;
    }
  }

  /// Transforms, quantises and writes the block in [_samples]. Returns its
  /// DC coefficient, the next block's [previousDc].
  int _writeBlock(
    int previousDc,
    Uint8List quant,
    _HuffmanTable dcTable,
    _HuffmanTable acTable,
  ) {
    final cosines = JpegEncoder._cosines;
    // Rows first, then columns: F = C * f * C^T
    for (var y = 0; y < 8; y++) {
      for (var u = 0; u < 8; u++) {
        var sum = 0.0;
        for (var x = 0; x < 8; x++) {
          sum += cosines[u * 8 + x] * _samples[y * 8 + x];
        }
        _rows[y * 8 + u] = sum;
      }
    }
    for (var u = 0; u < 8; u++) {
      for (var v = 0; v < 8; v++) {
        var sum = 0.0;
        for (var y = 0; y < 8; y++) {
          sum += cosines[v * 8 + y] * _rows[y * 8 + u];
        }
        final index = v * 8 + u;
        _coefficients[index] = (sum / quant[index]).round();
      }
    }

    final zigzag = JpegEncoder._zigzag;
    final dc = _coefficients[0];
    _writeValue(dcTable, 0, dc - previousDc);
    var zeros = 0;
    for (var k = 1; k < 64; k++) {
      final value = _coefficients[zigzag[k]];
      if (value == 0) {
        zeros++;
        continue;
      }
      while (zeros > 15) {
        _writeCode(acTable, 0xF0);
        zeros -= 16;
      }
      _writeValue(acTable, zeros, value);
      zeros = 0;
    }
    if (zeros > 0) _writeCode(acTable, 0x00);
    return dc;
  }

  /// Writes the code of `(run << 4) | size` and then [value] in `size` bits,
  /// negative values as their one's complement.
  void _writeValue(_HuffmanTable table, int run, int value) {
    final magnitude = value.abs();
    final size = magnitude == 0 ? 0 : magnitude.bitLength;
    _writeCode(table, (run << 4) | size);
    if (size > 0) _writeBits(value < 0 ? value + (1 << size) - 1 : value, size);
  }

  void _writeCode(_HuffmanTable table, int symbol) =>
      _writeBits(table.codes[symbol], table.lengths[symbol]);

  /// Appends the low [count] bits of [value], stuffing a 0 after every 0xFF
  /// byte so it isn't read as a marker.
  void _writeBits(int value, int count) {
    _bits = (_bits << count) | (value & ((1 << count) - 1));
    _bitCount += count;
    while (_bitCount >= 8) {
      _bitCount -= 8;
      final byte = (_bits >> _bitCount) & 0xFF;
      _writeByte(byte);
      if (byte == 0xFF) _writeByte(0);
    }
    _bits &= (1 << _bitCount) - 1;
  }

  void _writeByte(int byte) {
    if (_length == _out.length) {
      _out = Uint8List(_out.length * 2)..setRange(0, _length, _out);
    }
    _out[_length++] = byte;
  }

  void _writeWord(int word) {
    _writeByte(word >> 8);
    _writeByte(word & 0xFF);
  }

  void _writeMarker(int marker) {
    _writeByte(0xFF);
    _writeByte(marker);
  }

  void _writeHeaders() {
    _writeMarker(0xD8);

    // APP0: JFIF 1.1, no density, no thumbnail
    _writeMarker(0xE0);
    _writeWord(16);
    for (final byte in "JFIF".codeUnits) {
      _writeByte(byte);
    }
    for (final byte in const [0, 1, 1, 0, 0, 1, 0, 1, 0, 0]) {
      _writeByte(byte);
    }

    // DQT: both tables, in zigzag order
    _writeMarker(0xDB);
    _writeWord(2 + 2 * 65);
    for (final (id, table) in [(0, _lumaQuant), (1, _chromaQuant)]) {
      _writeByte(id);
      for (final index in JpegEncoder._zigzag) {
        _writeByte(table[index]);
      }
    }

    // SOF0: 8 bit, Y sampled 2x2, Cb and Cr 1x1
    _writeMarker(0xC0);
    _writeWord(17);
    _writeByte(8);
    _writeWord(_height);
    _writeWord(_width);
    _writeByte(3);
    for (final (id, sampling, table) in const [
      (1, 0x22, 0),
      (2, 0x11, 1),
      (3, 0x11, 1),
    ]) {
      _writeByte(id);
      _writeByte(sampling);
      _writeByte(table);
    }

    // DHT: DC and AC tables of luma (0) and chroma (1)
    _writeMarker(0xC4);
    final tables = [
      (0x00, JpegEncoder._lumaDcCounts, JpegEncoder._lumaDcValues),
      (0x10, JpegEncoder._lumaAcCounts, JpegEncoder._lumaAcValues),
      (0x01, JpegEncoder._chromaDcCounts, JpegEncoder._chromaDcValues),
      (0x11, JpegEncoder._chromaAcCounts, JpegEncoder._chromaAcValues),
    ];
    var length = 2;
    for (final (_, _, values) in tables) {
      length += 17 + values.length;
    }
    _writeWord(length);
    for (final (id, counts, values) in tables) {
      _writeByte(id);
      counts.forEach(_writeByte);
      values.forEach(_writeByte);
    }

    // SOS: the three components, full spectrum, no approximation
    _writeMarker(0xDA);
    _writeWord(12);
    _writeByte(3);
    for (final (id, tables) in const [(1, 0x00), (2, 0x11), (3, 0x11)]) {
      _writeByte(id);
      _writeByte(tables);
    }
    _writeByte(0);
    _writeByte(63);
    _writeByte(0);
  }
}

/// The canonical codes of a Huffman table, by symbol.
final class _HuffmanTable {
  _HuffmanTable(List<int> counts, List<int> values) {
    var code = 0;
    var next = 0;
    for (var length = 1; length <= 16; length++) {
      for (var i = 0; i < counts[length - 1]; i++) {
        final symbol = values[next++];
        codes[symbol] = code++;
        lengths[symbol] = length;
      }
      code <<= 1;
    }
  }

  final codes = Int32List(256);
  final lengths = Uint8List(256);
}
