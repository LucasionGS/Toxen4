import "dart:typed_data";
import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";

/// Builds the stream for an image whose bytes come from [readBytes]: the
/// shared part of `SongFileImage`, `FolderFileImage` and `ThumbnailImage`.
///
/// [decode] is the [ImageProvider.loadImage] callback. Errors thrown by
/// [readBytes] or the decoder reach the `Image` widget's `errorBuilder`.
ImageStreamCompleter loadBytesImage({
  required Future<Uint8List> Function() readBytes,
  required ImageDecoderCallback decode,
  required double scale,
  required String label,
}) {
  return MultiFrameImageStreamCompleter(
    codec: _decode(readBytes, decode),
    scale: scale,
    debugLabel: label,
  );
}

Future<ui.Codec> _decode(
  Future<Uint8List> Function() readBytes,
  ImageDecoderCallback decode,
) async {
  final bytes = await readBytes();
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  return decode(buffer);
}
