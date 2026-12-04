import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Filled polygon wave mirrored around the centre line.
///
/// Port of Toxen3 `PulseWave.ts` (`VIS-25`), id `pulsewave`.
final class PulseWaveVisualizer implements VisualizerStyle {
  /// Creates the style.
  const PulseWaveVisualizer();

  @override
  String get id => "pulsewave";

  @override
  String get name => "Pulse Wave";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P9 Bar styles. Port `PulseWave.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
