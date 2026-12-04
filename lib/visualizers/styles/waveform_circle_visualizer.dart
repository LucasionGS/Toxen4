import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Smoothed circular waveform band around a base circle.
///
/// Port of Toxen3 `WaveformCircle.ts` (`VIS-29`), id `waveformcircle`.
final class WaveformCircleVisualizer implements VisualizerStyle {
  /// Creates the style.
  const WaveformCircleVisualizer();

  @override
  String get id => "waveformcircle";

  @override
  String get name => "Waveform Circle";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    RangeStyleOption(
      name: "Smoothing",
      key: "smoothing",
      defaultValue: 0.7,
      min: 0,
      max: 1,
      step: 0.1,
    ),
    RangeStyleOption(
      name: "Thickness",
      key: "thickness",
      defaultValue: 3,
      min: 1,
      max: 10,
      step: 0.5,
    ),
    SongImageStyleOption(name: "Center Image", key: "centerImage"),
  ];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P11 Image styles. Port `WaveformCircle.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
