import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_color_input.dart";
import "../../../toxen/settings_resolver.dart";
import "../background_file_selector.dart";
import "../background_file_source.dart";
import "../edit_song_session.dart";
import "../number_choice_select.dart";
import "../reset_row.dart";
import "../tri_state_select.dart";

/// Edit Song > Effects: star rush and rainfall (Toxen3 `EditSong.tsx`;
/// ED-08).
class EditSongEffectsTab extends StatelessWidget {
  /// Creates the tab for [session].
  const EditSongEffectsTab({super.key, required this.session});

  /// The song, or the song's settings for a playlist, being edited.
  final EditSongSession session;

  static const _starIntensities = <(double, String)>[
    (0.25, "Very Low (0.25x)"),
    (0.5, "Low (0.5x)"),
    (0.75, "Reduced (0.75x)"),
    (1, "Normal (1x)"),
    (1.25, "High (1.25x)"),
    (1.5, "Very High (1.5x)"),
    (2, "Maximum (2x)"),
  ];

  static const _frequencies = <(double, String)>[
    (0.25, "Very Low (0.25x)"),
    (0.5, "Low (0.5x)"),
    (1, "Normal (1x)"),
    (2, "High (2x)"),
    (3, "Very High (3x)"),
    (5, "Maximum (5x)"),
  ];

  static const _speeds = <(double, String)>[
    (0.25, "Very Slow (0.25x)"),
    (0.5, "Slow (0.5x)"),
    (1, "Normal (1x)"),
    (2, "Fast (2x)"),
    (3, "Very Fast (3x)"),
    (5, "Maximum (5x)"),
  ];

  static const _scales = <(double, String)>[
    (0.25, "Very Small (0.25x)"),
    (0.5, "Small (0.5x)"),
    (1, "Normal (1x)"),
    (2, "Large (2x)"),
    (3, "Very Large (3x)"),
    (5, "Maximum (5x)"),
  ];

  @override
  Widget build(BuildContext context) {
    final settings = session.settingsIfAny;
    final color = settings?.rainfallColor;
    final inheritedColor = session.inheritedValue<String>(
      ResolverKeys.rainfallColor,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        TriStateSelect(
          label: "Star Rush Effect",
          description:
              "Enables a particle effect where white stars/snow shoot "
              "outward from the center, accelerating as they move.",
          icon: "star",
          value: settings?.starRushEffect,
          onChanged: (value) => session.edit((s) => s.starRushEffect = value),
        ),
        NumberChoiceSelect(
          label: "Star Rush Intensity",
          description:
              "Controls the intensity of the star rush effect for this song.",
          icon: "gauge",
          choices: _starIntensities,
          value: settings?.starRushIntensity,
          onChanged: (value) =>
              session.edit((s) => s.starRushIntensity = value),
        ),
        TriStateSelect(
          label: "Rainfall Effect",
          description:
              "Enables a particle effect where rain drops fall from the top "
              "of the screen.",
          icon: "star",
          value: settings?.rainfallEffect,
          onChanged: (value) => session.edit((s) => s.rainfallEffect = value),
        ),
        NumberChoiceSelect(
          label: "Rainfall Frequency",
          description:
              "Controls how frequently rain drops spawn for this song.",
          icon: "gauge",
          choices: _frequencies,
          value: settings?.rainfallFrequency,
          onChanged: (value) =>
              session.edit((s) => s.rainfallFrequency = value),
        ),
        NumberChoiceSelect(
          label: "Rainfall Speed",
          description: "Controls how fast the rain drops fall for this song.",
          icon: "gauge",
          choices: _speeds,
          value: settings?.rainfallSpeed,
          onChanged: (value) => session.edit((s) => s.rainfallSpeed = value),
        ),
        BackgroundFileSelector(
          source: SongImageSource(session.song),
          label: "Rainfall Custom Image",
          description:
              "Optionally use a custom image for each rain drop instead of "
              "the default streak.",
          value: settings?.rainfallImage,
          onChanged: (file) => session.edit(
            (s) => s.rainfallImage = file == null || file.isEmpty ? null : file,
          ),
        ),
        NumberChoiceSelect(
          label: "Rainfall Image Scale",
          description:
              "Scale multiplier for the custom rainfall image. Only applies "
              "when a custom image is set.",
          icon: "gauge",
          choices: _scales,
          value: settings?.rainfallImageScale,
          onChanged: (value) =>
              session.edit((s) => s.rainfallImageScale = value),
        ),
        ResetRow(
          canReset: color != null,
          tooltip: "Use the color from settings",
          onReset: () => session.edit((s) => s.rainfallColor = null),
          child: ToxenColorInput(
            label: "Rainfall Color",
            description:
                "Color of the rain drops for this song. Without one the "
                "color from settings is used.",
            value:
                parseToxenHexColor(color ?? inheritedColor) ??
                const Color(0xFFFFFFFF),
            onChanged: (value) => session.edit(
              (s) => s.rainfallColor = toxenColorToHex(value),
              debounced: true,
            ),
          ),
        ),
      ],
    );
  }
}
