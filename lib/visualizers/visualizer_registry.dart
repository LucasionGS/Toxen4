import "styles/bottom_visualizer.dart";
import "styles/center_visualizer.dart";
import "styles/clock_visualizer.dart";
import "styles/dna_visualizer.dart";
import "styles/fluid_orb_visualizer.dart";
import "styles/heart_visualizer.dart";
import "styles/jellyfish_visualizer.dart";
import "styles/mirrored_singularity_visualizer.dart";
import "styles/mirrored_singularity_with_logo_visualizer.dart";
import "styles/none_visualizer.dart";
import "styles/orb_visualizer.dart";
import "styles/progress_bar_visualizer.dart";
import "styles/pulse_wave_visualizer.dart";
import "styles/rings_visualizer.dart";
import "styles/sides_visualizer.dart";
import "styles/singularity_visualizer.dart";
import "styles/singularity_with_logo_visualizer.dart";
import "styles/spiral_visualizer.dart";
import "styles/top_and_bottom_visualizer.dart";
import "styles/top_visualizer.dart";
import "styles/waveform_circle_visualizer.dart";
import "styles/waveform_visualizer.dart";
import "visualizer_style.dart";
import "visualizer_style_option.dart";

/// The built-in visualizer styles in Toxen3's picker order (its
/// `VisualizerStyle` enum, `Settings.ts:643-666`), None first.
///
/// Extension point: a new style is added here and nowhere else.
final List<VisualizerStyle> builtInVisualizers = [
  const NoneVisualizer(),
  const ProgressBarVisualizer(),
  const BottomVisualizer(),
  const TopVisualizer(),
  const TopAndBottomVisualizer(),
  const SidesVisualizer(),
  const CenterVisualizer(),
  const SingularityVisualizer(),
  const SingularityWithLogoVisualizer(),
  const MirroredSingularityVisualizer(),
  const MirroredSingularityWithLogoVisualizer(),
  const PulseWaveVisualizer(),
  WaveformVisualizer(),
  const OrbVisualizer(),
  const WaveformCircleVisualizer(),
  const HeartVisualizer(),
  const DnaVisualizer(),
  const RingsVisualizer(),
  const SpiralVisualizer(),
  const ClockVisualizer(),
  const JellyfishVisualizer(),
  const FluidOrbVisualizer(),
];

final Map<String, VisualizerStyle> _visualizersById = {
  for (final style in builtInVisualizers) style.id: style,
};

/// Prefix of extension style ids. Extensions are dropped for now (PLAN
/// §2.7); such an id draws [extensionFallbackVisualizer] and stays stored.
const extensionStylePrefix = "ext:";

/// The style drawn when the configured id is unknown: Toxen3's `progressbar`
/// (the `default:` arm of its original switch, `registry.ts`).
final VisualizerStyle fallbackVisualizer = _visualizersById["progressbar"]!;

/// The style drawn for an `ext:` id while extensions are dropped (PLAN
/// §2.7).
final VisualizerStyle extensionFallbackVisualizer = _visualizersById["bottom"]!;

/// Returns the built-in style with [id], or null if there is none.
VisualizerStyle? builtInVisualizer(String id) => _visualizersById[id];

/// Returns the built-in style with [id], [extensionFallbackVisualizer] for an
/// `ext:` id, or [fallbackVisualizer].
VisualizerStyle resolveVisualizer(String id) {
  final style = _visualizersById[id];
  if (style != null) return style;
  if (id.startsWith(extensionStylePrefix)) return extensionFallbackVisualizer;
  return fallbackVisualizer;
}

/// The declared default of option [key] of style [styleId], or null. Handed
/// to `SettingsResolverEnvironment.optionDefault` in `bootstrap.dart`.
Object? visualizerOptionDefault(String styleId, String key) {
  final style = _visualizersById[styleId];
  if (style == null) return null;
  for (final VisualizerStyleOption option in style.options) {
    if (option.key == key) return option.defaultValue;
  }
  return null;
}
