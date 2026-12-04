import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/settings_resolver.dart";
import "../../visualizers/visualizer_input.dart";
import "../../visualizers/visualizer_view.dart";
import "engine_visualizer_input.dart";

/// FFT size when the setting names none.
const _defaultFftSize = 1024;

/// The visualizer behind the panels, set up from [SettingsResolver] for the
/// current song and active playlist (style, colour, rainbow, glow,
/// intensity, FFT size).
///
/// Rebuilds its [VisualizerSettings] when [player], `Settings.listenable` or
/// `Playlists.listenable` notify; the spectrum itself is read per frame by
/// the visualizer, not through widget state.
class VisualizerBackground extends StatefulWidget {
  /// Creates the background for [player].
  const VisualizerBackground({super.key, required this.player});

  /// The player whose engine feeds the visualizer.
  final MusicPlayerController player;

  @override
  State<VisualizerBackground> createState() => _VisualizerBackgroundState();
}

class _VisualizerBackgroundState extends State<VisualizerBackground> {
  late final EngineVisualizerInput _input;
  late final Listenable _changes;

  @override
  void initState() {
    super.initState();
    _input = EngineVisualizerInput(widget.player.engine);
    _changes = Listenable.merge([
      widget.player,
      Settings.listenable,
      Playlists.listenable,
    ]);
  }

  VisualizerSettings _settings() {
    final values = SettingsResolver.snapshot();
    final fftExponent = Settings.get(SettingKeys.fftSize);
    return VisualizerSettings(
      styleId: values[ResolverKeys.visualizerStyle.name] as String,
      color: _parseColor(values[ResolverKeys.visualizerColor.name] as String),
      isRainbow: values[ResolverKeys.visualizerRainbowMode.name] as bool,
      isGlow: values[ResolverKeys.visualizerGlow.name] as bool,
      intensity: (values[ResolverKeys.visualizerIntensity.name] as num)
          .toDouble(),
      fftSize: fftExponent == null ? _defaultFftSize : 1 << (fftExponent + 4),
      volume: widget.player.volume,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) =>
          VisualizerView(input: _input, settings: _settings()),
    );
  }
}

/// Reads `#rgb` and `#rrggbb`; anything else is the accent colour.
Color _parseColor(String hex) {
  var digits = hex.startsWith("#") ? hex.substring(1) : hex;
  if (digits.length == 3) {
    digits = digits.split("").map((digit) => digit + digit).join();
  }
  final value = digits.length == 6 ? int.tryParse(digits, radix: 16) : null;
  return value == null ? ToxenColors.accent : Color(0xFF000000 | value);
}
