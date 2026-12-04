import "package:flutter/scheduler.dart";
import "package:flutter/widgets.dart";

import "visualizer_input.dart";
import "visualizer_layer.dart";

/// Draws the visualizer style in [settings] over its whole area, pulling the
/// spectrum from [input] every frame.
///
/// Per-frame data never goes through widget state: a ticker repaints the
/// painter, which reads [input] itself.
class VisualizerView extends StatefulWidget {
  /// Creates a view that reads [input] and draws with [settings].
  const VisualizerView({
    super.key,
    required this.input,
    required this.settings,
  });

  /// Where the spectrum and song time come from.
  final VisualizerInput input;

  /// Style and look of the visualizer.
  final VisualizerSettings settings;

  @override
  State<VisualizerView> createState() => _VisualizerViewState();
}

class _VisualizerViewState extends State<VisualizerView>
    with SingleTickerProviderStateMixin {
  final _clock = _VisualizerClock();
  final _layer = VisualizerLayer();
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_clock.tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _VisualizerPainter(
          clock: _clock,
          layer: _layer,
          input: widget.input,
          settings: widget.settings,
        ),
      ),
    );
  }
}

/// The ticker's elapsed time, which repaints the painter on every tick.
class _VisualizerClock extends ChangeNotifier {
  double timeMs = 0;

  void tick(Duration elapsed) {
    timeMs = elapsed.inMicroseconds / Duration.microsecondsPerMillisecond;
    notifyListeners();
  }
}

class _VisualizerPainter extends CustomPainter {
  _VisualizerPainter({
    required this.clock,
    required this.layer,
    required this.input,
    required this.settings,
  }) : super(repaint: clock);

  final _VisualizerClock clock;
  final VisualizerLayer layer;
  final VisualizerInput input;
  final VisualizerSettings settings;

  @override
  void paint(Canvas canvas, Size size) {
    layer.render(canvas, size, input, settings, timeMs: clock.timeMs);
  }

  @override
  bool shouldRepaint(_VisualizerPainter oldDelegate) =>
      !identical(oldDelegate.input, input) ||
      !identical(oldDelegate.settings, settings);

  @override
  bool? hitTest(Offset position) => false;
}
