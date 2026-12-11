import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_text_input.dart";
import "../../../toxen/media_formats.dart";
import "../../../toxen/settings.dart";
import "../../shell/toxen_scope.dart";
import "../../storyboard_editor/storyboard_editor_controller.dart";
import "../background_file_selector.dart";
import "../background_file_source.dart";
import "../edit_song_session.dart";
import "../lyrics_finder_button.dart";
import "../song_file_select.dart";
import "../song_text_field.dart";
import "../whisper_button.dart";

/// Edit Song > Files & Media: media, background, subtitle and storyboard
/// files, and the subtitle offset (Toxen3 `EditSong.tsx`; ED-04, ED-05,
/// ED-14).
///
/// While editing a playlist's settings only the background is shown: it is
/// the only file a playlist can override. Provider songs are Phase 7, so
/// their provider fields are read-only here. Desktop with the advanced UI
/// also shows Whisper transcription (`ED-06`).
class EditSongFilesMediaTab extends StatelessWidget {
  /// Creates the tab for [session].
  const EditSongFilesMediaTab({super.key, required this.session});

  /// The song being edited.
  final EditSongSession session;

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final song = session.song;
    final isPlaying = identical(services.player.current, song);
    final provider = song.provider;
    final providerId = provider?["id"];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        if (!session.isPlaylistMode) ...[
          if (providerId != null) ...[
            ToxenTextInput(
              key: ValueKey("provider-${song.uid}"),
              label: "Provider",
              leadingIcon: "plug",
              initialValue: "$providerId",
              enabled: false,
            ),
            ToxenTextInput(
              key: ValueKey("provider-track-${song.uid}"),
              label: "Provider Track",
              leadingIcon: "link",
              initialValue: "${provider?["url"] ?? provider?["trackId"] ?? ""}",
              enabled: false,
            ),
          ] else
            SongFileSelect(
              key: ValueKey("media-${song.uid}"),
              song: song,
              label: "Media File",
              icon: "file-music",
              accepts: (path) => MediaKind.of(path).isMedia,
              value: session.pathOf("media"),
              onChanged: (file) {
                if (file == null) return;
                session.setPath("media", file);
                if (isPlaying) {
                  services.player.playSong(song, addToHistory: false);
                }
              },
            ),
        ],
        BackgroundFileSelector(
          source: SongImageSource(song),
          label: "Background file",
          value: session.pathOf("background"),
          onChanged: (file) => session.setPath("background", file),
        ),
        if (!session.isPlaylistMode) ...[
          SongFileSelect(
            key: ValueKey("subtitles-${song.uid}"),
            song: song,
            label: "Subtitle file",
            icon: "badge-cc",
            allowEmpty: true,
            accepts: (path) => MediaKind.of(path) == MediaKind.subtitles,
            value: session.pathOf("subtitles"),
            onChanged: (file) {
              session.setPath("subtitles", file);
              if (isPlaying) services.subtitles.reload();
            },
          ),
          SongTextField(
            key: ValueKey("subtitle-delay-${song.uid}"),
            label: "Subtitle Offset (ms)",
            icon: "clock",
            description:
                "Delays the subtitles relative to the music. Negative shows "
                "them earlier.",
            initialValue: "${song.settings.subtitleDelay?.inMilliseconds ?? 0}",
            isNumber: true,
            allowNegative: true,
            onChanged: (value) {
              final milliseconds = int.tryParse(value) ?? 0;
              session.editSong(
                (song) => song.settings.subtitleDelay = milliseconds == 0
                    ? null
                    : Duration(milliseconds: milliseconds),
              );
            },
            onCommit: session.commit,
          ),
          LyricsFinderButton(
            key: ValueKey("lyrics-finder-${song.uid}"),
            session: session,
          ),
          if (services.platform.isDesktop &&
              Settings.get(SettingKeys.showAdvancedSettings))
            WhisperButton(
              key: ValueKey("whisper-${song.uid}"),
              session: session,
            ),
          SongFileSelect(
            key: ValueKey("storyboard-${song.uid}"),
            song: song,
            label: "Storyboard file",
            icon: "movie",
            allowEmpty: true,
            accepts: (path) => MediaKind.of(path) == MediaKind.storyboard,
            value: session.pathOf("storyboard"),
            onChanged: (file) {
              session.setPath("storyboard", file);
              if (isPlaying) services.storyboard.reload();
            },
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: ToxenButton(
              label: "Edit storyboard",
              onPressed: () => StoryboardEditorController.open(services, song),
            ),
          ),
        ],
      ],
    );
  }
}
