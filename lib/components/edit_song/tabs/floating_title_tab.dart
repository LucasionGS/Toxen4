import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_color_input.dart";
import "../edit_song_session.dart";
import "../reset_row.dart";
import "../screen_position_selector.dart";
import "../song_text_field.dart";

/// Edit Song > Floating Title: the text drawn over the visualizer, its
/// position and look (Toxen3 `EditSong.tsx`; ED-09).
///
/// Toxen3 swapped the help lines of "Floating Title" and "Underline"; each
/// has its own here.
class EditSongFloatingTitleTab extends StatelessWidget {
  /// Creates the tab for [session].
  const EditSongFloatingTitleTab({super.key, required this.session});

  /// The song, or the song's settings for a playlist, being edited.
  final EditSongSession session;

  static const _defaultOutline = "#ffffff";

  @override
  Widget build(BuildContext context) {
    final settings = session.settingsIfAny;
    final outline = settings?.floatingTitleOutlineColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        ToxenCheckbox(
          value: settings?.floatingTitle ?? false,
          label: "Floating Title",
          help: "Enables the floating title for this song.",
          onChanged: (value) => session.edit((s) => s.floatingTitle = value),
        ),
        SongTextField(
          key: ValueKey("floating-title-text-${session.song.uid}"),
          label: "Floating Title: Text",
          icon: "typography",
          hint: "<Default>",
          description:
              "Set the text for the floating title. (Defaults to song "
              "title, if empty)",
          initialValue: settings?.floatingTitleText ?? "",
          onChanged: (value) => session.edit(
            (s) => s.floatingTitleText = value.isEmpty ? null : value,
            save: false,
          ),
          onCommit: session.commit,
        ),
        ToxenCheckbox(
          value: settings?.useFloatingTitleSubtitles ?? false,
          label: "Floating Title: Use Subtitles",
          help:
              "Use the subtitles if selected, as the text for the floating "
              "title. This overrides the text field.",
          onChanged: (value) =>
              session.edit((s) => s.useFloatingTitleSubtitles = value),
        ),
        ToxenCheckbox(
          value: settings?.floatingTitleUnderline ?? false,
          label: "Floating Title: Underline",
          help: "Gives the floating title an underline.",
          onChanged: (value) =>
              session.edit((s) => s.floatingTitleUnderline = value),
        ),
        ScreenPositionSelector(
          label: "Floating Title: Position",
          description: "Set the position of the floating title.",
          value: settings?.floatingTitlePosition ?? "",
          deselectable: true,
          showText: true,
          onChanged: (value) => session.edit(
            (s) => s.floatingTitlePosition = value.isEmpty ? null : value,
          ),
        ),
        ToxenCheckbox(
          value: settings?.floatingTitleReactive ?? false,
          label: "Floating Title: Reactive",
          help: "Enables the floating title to react to the music.",
          onChanged: (value) =>
              session.edit((s) => s.floatingTitleReactive = value),
        ),
        ToxenCheckbox(
          value: settings?.floatingTitleOverrideVisualizer ?? false,
          label: "Floating Title: Override Visualizer",
          help:
              "Enables the floating title to override the visualizer if "
              "necessary. Otherwise its just placed on top.",
          onChanged: (value) =>
              session.edit((s) => s.floatingTitleOverrideVisualizer = value),
        ),
        ResetRow(
          canReset: outline != null,
          tooltip: "Use the default color",
          onReset: () =>
              session.edit((s) => s.floatingTitleOutlineColor = null),
          child: ToxenColorInput(
            label: "Floating Title: Outline Color",
            description: "Set the outline color for the floating title text.",
            value:
                parseToxenHexColor(outline ?? _defaultOutline) ??
                const Color(0xFFFFFFFF),
            onChanged: (value) => session.edit(
              (s) => s.floatingTitleOutlineColor = toxenColorToHex(value),
              debounced: true,
            ),
          ),
        ),
      ],
    );
  }
}
