import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Vertical double helix whose strands and rungs pulse with the bins.
///
/// Port of Toxen3 `DNA.ts` (`VIS-31`), id `dna`.
final class DnaVisualizer implements VisualizerStyle {
  /// Creates the style.
  const DnaVisualizer();

  @override
  String get id => "dna";

  @override
  String get name => "DNA";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    RangeStyleOption(
      name: "Width",
      key: "size",
      defaultValue: 0,
      min: 0,
      max: 500,
      step: 1,
    ),
  ];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P10 Path styles. Port `DNA.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
