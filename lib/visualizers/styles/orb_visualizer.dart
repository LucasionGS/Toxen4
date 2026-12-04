import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Mirrored radial bars around a growing, turning circle, with an optional
/// opaque centre and centre image.
///
/// Port of Toxen3 `Orb.ts` (`VIS-27`), id `orb`.
final class OrbVisualizer implements VisualizerStyle {
  /// Creates the style.
  const OrbVisualizer();

  @override
  String get id => "orb";

  @override
  String get name => "Orb";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    CommonStyleOptions.opaque,
    SongImageStyleOption(name: "Center Image", key: "orbImage"),
  ];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P11 Image styles. Port `Orb.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
