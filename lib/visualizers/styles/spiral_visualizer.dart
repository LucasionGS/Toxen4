import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Rotating spiral of bars.
///
/// Port of Toxen3 `Spiral.ts` (`VIS-33`), id `spiral`.
final class SpiralVisualizer implements VisualizerStyle {
  /// Creates the style.
  const SpiralVisualizer();

  @override
  String get id => "spiral";

  @override
  String get name => "Spiral";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    RangeStyleOption(
      name: "Rotation Speed",
      key: "rotationSpeed",
      defaultValue: 0.4,
      min: 0,
      max: 5,
      step: 0.01,
    ),
    SelectStyleOption(
      name: "Rotation Direction",
      key: "rotationDirection",
      defaultValue: "clockwise",
      choices: [
        (label: "Clockwise", value: "clockwise"),
        (label: "Counter-Clockwise", value: "counter-clockwise"),
      ],
    ),
  ];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P10 Path styles. Port `Spiral.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
