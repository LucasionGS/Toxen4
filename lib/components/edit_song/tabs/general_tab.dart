import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_list_input.dart";
import "../edit_song_session.dart";
import "../song_text_field.dart";

/// Edit Song > General: artist, title, album and the other metadata (Toxen3
/// `EditSong.tsx`; ED-03). Hidden while editing a playlist's settings.
class EditSongGeneralTab extends StatelessWidget {
  /// Creates the tab for [session].
  const EditSongGeneralTab({super.key, required this.session});

  /// The song being edited.
  final EditSongSession session;

  @override
  Widget build(BuildContext context) {
    final song = session.song;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        _text("Artist", "user", song.artist, (value) => song.artist = value),
        _text("Title", "heading", song.title, (value) => song.title = value),
        ToxenListInput(
          label: "Co-Artists",
          values: song.coArtists,
          onChanged: (list) =>
              session.editSong((song) => song.coArtists = list, save: true),
        ),
        _text("Album", "disc", song.album, (value) => song.album = value),
        _text(
          "Genre",
          "guitar-pick",
          song.genre,
          (value) => song.genre = value,
        ),
        _text("Source", "link", song.source, (value) => song.source = value),
        _text("URL", "link", song.url, (value) => song.url = value),
        _text(
          "Language",
          "language",
          song.language,
          (value) => song.language = value,
        ),
        SongTextField(
          key: ValueKey("year-${song.uid}"),
          label: "Release Year",
          icon: "calendar",
          initialValue: song.year == null ? "" : "${song.year}",
          isNumber: true,
          onChanged: (value) => session.editSong(
            (song) => song.year = value.isEmpty ? null : int.tryParse(value),
          ),
          onCommit: session.commit,
        ),
        ToxenListInput(
          label: "Tags",
          values: song.tags,
          onChanged: (list) =>
              session.editSong((song) => song.tags = list, save: true),
        ),
      ],
    );
  }

  /// A text field of the song. An empty text clears the field, so
  /// `info.json` doesn't keep an empty string.
  Widget _text(
    String label,
    String icon,
    String? value,
    void Function(String? value) assign,
  ) {
    return SongTextField(
      key: ValueKey("$label-${session.song.uid}"),
      label: label,
      icon: icon,
      initialValue: value ?? "",
      onChanged: (text) =>
          session.editSong((song) => assign(text.isEmpty ? null : text)),
      onCommit: session.commit,
    );
  }
}
