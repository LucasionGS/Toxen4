import "dart:convert";

import "package:flutter/foundation.dart";

import "../../../toxen/platform/folder_access.dart";
import "waveform_source.dart";

/// What a cached waveform was made from. The cache is valid while all of it
/// still matches the file.
final class WaveformMedia {
  /// Creates the identity of a media file.
  const WaveformMedia({
    required this.path,
    required this.sizeBytes,
    required this.modifiedMs,
  });

  /// Absolute path of the media file.
  final String path;

  /// The file's length in bytes.
  final int sizeBytes;

  /// The file's modification time, in milliseconds since the epoch.
  final int modifiedMs;
}

/// Keeps made [WaveformPeaks] in the app's data folder, so the editor opens
/// a song's waveform at once the next time.
///
/// One file per media path, `waveforms/<hash>.peaks`: a 48 byte header
/// (magic, version, size, modified time, `msPerPeak`, count) and then the
/// peaks as little-endian Float32. A file whose header doesn't match the
/// media, or whose length is off, counts as missing and is replaced by the
/// next [write].
final class WaveformCache {
  /// Creates a cache in [folder] (the app data folder).
  const WaveformCache(this.folder);

  /// Where the files go.
  final FolderAccess folder;

  static const _magic = "TXWF";
  static const _version = 1;
  static const _headerBytes = 48;

  /// The file name of [path]'s cache, relative to [folder].
  static String fileFor(String path) => "waveforms/${_hash(path)}.peaks";

  // Two FNV-1a passes, the second over the path reversed, so a collision
  // needs both 32 bit hashes to match. The header has to match the file too.
  static String _hash(String path) {
    final units = utf8.encode(path);
    return "${_fnv(units)}${_fnv(units.reversed)}";
  }

  static String _fnv(Iterable<int> units) {
    var hash = 0x811c9dc5;
    for (final unit in units) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, "0");
  }

  /// The peaks cached for [media] at [msPerPeak], or null when there are
  /// none or they are out of date or damaged. Never throws.
  Future<WaveformPeaks?> read(WaveformMedia media, double msPerPeak) async {
    try {
      final bytes = await folder.readBytes(fileFor(media.path));
      if (bytes == null || bytes.length < _headerBytes) return null;
      final header = ByteData.sublistView(bytes, 0, _headerBytes);
      if (utf8.decode(bytes.sublist(0, 4), allowMalformed: true) != _magic) {
        return null;
      }
      if (header.getUint32(4, Endian.little) != _version) return null;
      if (header.getFloat64(8, Endian.little) != media.sizeBytes) return null;
      if (header.getFloat64(16, Endian.little) != media.modifiedMs) return null;
      if (header.getFloat64(24, Endian.little) != msPerPeak) return null;
      final count = header.getUint32(32, Endian.little);
      if (count == 0 || bytes.length != _headerBytes + count * 4) return null;
      // A copy, so the Float32 view is aligned whatever the buffer's offset
      final body = Uint8List.fromList(bytes.sublist(_headerBytes));
      return WaveformPeaks(
        msPerPeak: msPerPeak,
        peaks: body.buffer.asFloat32List(0, count),
      );
    } on Object catch (error) {
      debugPrint("[Waveform] Unreadable cache for ${media.path}: $error");
      return null;
    }
  }

  /// Stores [peaks] for [media]. A failure is logged and ignored: the
  /// waveform just isn't cached.
  Future<void> write(WaveformMedia media, WaveformPeaks peaks) async {
    try {
      final count = peaks.peaks.length;
      final bytes = Uint8List(_headerBytes + count * 4);
      bytes.setRange(0, 4, utf8.encode(_magic));
      final header = ByteData.sublistView(bytes, 0, _headerBytes);
      header.setUint32(4, _version, Endian.little);
      header.setFloat64(8, media.sizeBytes.toDouble(), Endian.little);
      header.setFloat64(16, media.modifiedMs.toDouble(), Endian.little);
      header.setFloat64(24, peaks.msPerPeak, Endian.little);
      header.setUint32(32, count, Endian.little);
      bytes.setRange(
        _headerBytes,
        bytes.length,
        peaks.peaks.buffer.asUint8List(peaks.peaks.offsetInBytes, count * 4),
      );
      await folder.writeBytes(fileFor(media.path), bytes);
    } on Object catch (error) {
      debugPrint("[Waveform] Couldn't cache ${media.path}: $error");
    }
  }
}
