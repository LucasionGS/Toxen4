import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/platform/media_tools.dart";
import "../../toxen/subtitles/whisper_subtitles.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "edit_song_session.dart";

/// Edit Song > Files & Media: "Generate Subtitles with Whisper" (`ED-06`,
/// `SUB-17`). Transcribes the song's media and makes the SRT file the
/// song's subtitles, as Toxen3 did. Shown on desktop with the advanced UI.
class WhisperButton extends StatefulWidget {
  /// Creates the button for the song of [session].
  const WhisperButton({super.key, required this.session});

  /// The song being edited.
  final EditSongSession session;

  @override
  State<WhisperButton> createState() => _WhisperButtonState();
}

class _WhisperButtonState extends State<WhisperButton> {
  ToolCancelToken? _cancel;

  @override
  void dispose() {
    _cancel?.cancel();
    super.dispose();
  }

  Future<void> _generate() async {
    final services = ToxenScope.of(context);
    final song = widget.session.song;
    final cancel = ToolCancelToken();
    setState(() => _cancel = cancel);
    final toast = Notify.notify(
      title: "Whisper",
      message:
          "Transcribing with Whisper... This may take a while depending on "
          "the audio length.",
      expiresIn: null,
      disableClose: true,
      progress: 0,
    );
    try {
      final srt = await WhisperSubtitles.transcribe(
        song,
        services.platform.mediaTools,
        onProgress: (fraction) => toast.update(progress: fraction),
        cancel: cancel,
      );
      final name = await WhisperSubtitles.write(song, srt);
      widget.session.setPath("subtitles", name);
      if (identical(services.player.current, song)) {
        await services.subtitles.reload();
      }
      Notify.log(
        "Transcription completed! Generated: $name",
        expiresIn: const Duration(seconds: 3),
      );
    } on MediaToolsCancelled {
      // The user stopped it.
    } on ToxenException catch (error) {
      Notify.error("Whisper transcription failed: ${error.message}");
    } finally {
      toast.close();
      _cancel = null;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final isRunning = _cancel != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        ToxenButton(
          label: isRunning
              ? "Cancel transcription"
              : "Generate Subtitles with Whisper",
          icon: "microphone",
          variant: ToxenButtonVariant.light,
          expand: true,
          onPressed: isRunning ? _cancel?.cancel : () => unawaited(_generate()),
        ),
        Text(
          "Requires OpenAI Whisper installed globally (`pip install "
          "openai-whisper`). Creates an SRT file with an automatic "
          "transcription. This may take a while depending on the audio "
          "length, and it will likely be incorrect, so use the Subtitle "
          "Editor to fix it.",
          style: text.help,
        ),
      ],
    );
  }
}
