import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Radial bars mirrored left and right, zero bins dropped, no rotation.
///
/// Port of Toxen3 `MirroredSingularity.ts` (`VIS-23`), id `mirroredsingularity`.
final class MirroredSingularityVisualizer implements VisualizerStyle {
  /// Creates the style.
  const MirroredSingularityVisualizer();

  @override
  String get id => "mirroredsingularity";

  @override
  String get name => "Mirrored Singularity";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P9 Bar styles. Port `MirroredSingularity.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
