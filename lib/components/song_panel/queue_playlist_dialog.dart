import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../toxen/playlists.dart";
import "../../toxen/song.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// Asks for a name, then saves [songs] as a new playlist in their order
/// (`P-05`, "Create playlist from queue").
Future<void> showQueuePlaylistDialog(BuildContext context, List<Song> songs) {
  return showToxenModal<void>(
    context,
    title: "Create playlist from queue",
    builder: (context) => _NameForm(songs: songs),
  );
}

class _NameForm extends StatefulWidget {
  const _NameForm({required this.songs});

  final List<Song> songs;

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
  final _name = TextEditingController(text: "Queue");
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = "Give the playlist a name.");
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await Playlists.createFromSongs(name, widget.songs);
      Notify.log(
        "Created the playlist \"$name\" with ${widget.songs.length} "
        "song${widget.songs.length == 1 ? "" : "s"}.",
        expiresIn: const Duration(seconds: 3),
      );
      if (mounted) Navigator.of(context).pop();
    } on ToxenException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToxenTextInput(
          controller: _name,
          label: "Playlist name",
          description:
              "The ${widget.songs.length} queued songs, in queue order.",
          error: _error,
          autofocus: true,
          enabled: !_busy,
          onSubmitted: (_) => _create(),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ToxenButton(
              label: "Cancel",
              variant: ToxenButtonVariant.outline,
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            ToxenButton(
              label: "Create",
              variant: ToxenButtonVariant.filled,
              onPressed: _busy ? null : _create,
            ),
          ],
        ),
      ],
    );
  }
}
