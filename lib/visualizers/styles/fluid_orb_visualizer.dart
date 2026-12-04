import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Smooth closed blob mirrored and clipped as one shape, turning at a set
/// speed.
///
/// Port of Toxen3 `FluidOrb.ts` (`VIS-28`), id `fluidorb`.
final class FluidOrbVisualizer implements VisualizerStyle {
  /// Creates the style.
  const FluidOrbVisualizer();

  @override
  String get id => "fluidorb";

  @override
  String get name => "Fluid Orb";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    RangeStyleOption(
      name: "Rotation Speed",
      key: "speed",
      defaultValue: 1,
      min: 0,
      max: 5,
      step: 0.1,
    ),
    CommonStyleOptions.opaque,
    SongImageStyleOption(name: "Center Image", key: "orbImage"),
  ];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P11 Image styles. Port `FluidOrb.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
