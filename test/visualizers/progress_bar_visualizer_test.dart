import "dart:typed_data";
import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/visualizers/styles/progress_bar_visualizer.dart";
import "package:toxen/visualizers/vertex_batch.dart";
import "package:toxen/visualizers/visualizer_frame.dart";

/// Draws the style into a 1000×600 image with a full spectrum and returns
/// its RGBA bytes.
Future<ByteData> _draw(void Function(VisualizerFrame frame) setUp) async {
  final frame = VisualizerFrame()
    ..spectrum = Uint8List.fromList(List.filled(16, 255))
    ..len = 16
    ..vWidth = 1000
    ..vHeight = 600
    ..opacity = 1
    ..progressBarTop = 500;
  setUp(frame);
  final recorder = PictureRecorder();
  frame.ctx.begin(Canvas(recorder));
  const ProgressBarVisualizer().draw(frame);
  frame.ctx.end();
  final image = await recorder.endRecording().toImage(1000, 600);
  final data = await image.toByteData();
  image.dispose();
  return data!;
}

/// Whether any pixel in the row just above the bar, between [from] and
/// [to], is drawn.
bool _hasBars(ByteData data, int from, int to) {
  const y = 495;
  for (var x = from; x < to; x++) {
    if (data.getUint8((y * 1000 + x) * 4 + 3) > 0) return true;
  }
  return false;
}

void main() {
  setUpAll(VertexBatch.prepare);

  test("a centred bar spans the width beside its left edge", () async {
    final data = await _draw((frame) => frame.progressBarLeft = 100);
    expect(_hasBars(data, 100, 200), isTrue);
    expect(_hasBars(data, 800, 900), isTrue);
    expect(_hasBars(data, 0, 90), isFalse);
  });

  test("a bar beside an open panel draws over its own width", () async {
    final data = await _draw(
      (frame) => frame
        ..progressBarLeft = 600
        ..progressBarWidth = 380,
    );
    expect(_hasBars(data, 600, 980), isTrue);
    expect(_hasBars(data, 0, 595), isFalse);
    expect(_hasBars(data, 985, 1000), isFalse);
  });
}
