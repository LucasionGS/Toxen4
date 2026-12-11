import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_text_styles.dart";
import "edit_song_session.dart";
import "lyrics_finder_modal.dart";

/// Edit Song > Files & Media: "Find lyrics online". Opens the lyrics finder,
/// which saves synced lyrics from LRCLIB as the song's subtitle file.
class LyricsFinderButton extends StatelessWidget {
  /// Creates the button for the song of [session].
  const LyricsFinderButton({super.key, required this.session});

  /// The song being edited.
  final EditSongSession session;

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        ToxenButton(
          label: "Find lyrics online",
          icon: "search",
          variant: ToxenButtonVariant.light,
          expand: true,
          onPressed: () =>
              unawaited(showLyricsFinder(context, session: session)),
        ),
        Text(
          "Searches LRCLIB for synced lyrics by artist and title and saves "
          "the one you pick as the song's subtitle file.",
          style: text.help,
        ),
      ],
    );
  }
}
