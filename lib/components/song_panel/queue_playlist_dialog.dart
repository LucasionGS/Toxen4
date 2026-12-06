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
  final form = _QueuePlaylistForm(songs);
  return showToxenModal<void>(
    context,
    title: "Create playlist from queue",
    builder: (context) => _NameForm(form: form),
    footerBuilder: (context) => ListenableBuilder(
      listenable: form,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          ToxenButton(
            label: "Cancel",
            variant: ToxenButtonVariant.outline,
            onPressed: form.isBusy ? null : () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 8),
          ToxenButton(
            label: "Create",
            variant: ToxenButtonVariant.filled,
            onPressed: form.isBusy ? null : () => form.create(context),
          ),
        ],
      ),
    ),
  );
}

/// The name field's state, shared by the body and the modal footer.
/// [_NameForm] disposes it with the modal.
class _QueuePlaylistForm extends ChangeNotifier {
  _QueuePlaylistForm(this.songs);

  final List<Song> songs;
  final name = TextEditingController(text: "Queue");
  String? error;
  bool isBusy = false;

  Future<void> create(BuildContext context) async {
    final playlistName = name.text.trim();
    if (playlistName.isEmpty) {
      error = "Give the playlist a name.";
      notifyListeners();
      return;
    }
    final navigator = Navigator.of(context);
    error = null;
    isBusy = true;
    notifyListeners();
    try {
      await Playlists.createFromSongs(playlistName, songs);
      Notify.log(
        "Created the playlist \"$playlistName\" with ${songs.length} "
        "song${songs.length == 1 ? "" : "s"}.",
        expiresIn: const Duration(seconds: 3),
      );
      navigator.pop();
    } on ToxenException catch (exception) {
      error = exception.message;
      isBusy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }
}

class _NameForm extends StatefulWidget {
  const _NameForm({required this.form});

  final _QueuePlaylistForm form;

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
  @override
  void dispose() {
    widget.form.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    return ListenableBuilder(
      listenable: form,
      builder: (context, _) => ToxenTextInput(
        controller: form.name,
        label: "Playlist name",
        description: "The ${form.songs.length} queued songs, in queue order.",
        error: form.error,
        autofocus: true,
        enabled: !form.isBusy,
        onSubmitted: (_) => form.create(context),
      ),
    );
  }
}
