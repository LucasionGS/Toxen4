import "styles/bottom_visualizer.dart";
import "styles/singularity_visualizer.dart";
import "styles/waveform_visualizer.dart";
import "visualizer_style.dart";

/// The built-in visualizer styles in Toxen3's picker order, mirroring its
/// `registry.ts`.
final List<VisualizerStyle> builtInVisualizers = [
  const BottomVisualizer(),
  const SingularityVisualizer(),
  WaveformVisualizer(),
];

final Map<String, VisualizerStyle> _visualizersById = {
  for (final style in builtInVisualizers) style.id: style,
};

/// The style drawn when the configured id is unknown.
///
/// Toxen3 falls back to `progressbar` (the `default:` arm of its original
/// switch). That style is not ported yet, so this is `bottom` until it is.
final VisualizerStyle fallbackVisualizer = _visualizersById["bottom"]!;

/// Returns the built-in style with [id], or null if there is none.
VisualizerStyle? builtInVisualizer(String id) => _visualizersById[id];

/// Returns the built-in style with [id], or [fallbackVisualizer] if there is
/// none.
VisualizerStyle resolveVisualizer(String id) =>
    _visualizersById[id] ?? fallbackVisualizer;
