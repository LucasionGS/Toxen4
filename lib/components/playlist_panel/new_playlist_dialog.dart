import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// Asks for a name and creates an empty playlist ("New Playlist"), for the
/// phone layout, where the desktop panel's inline form doesn't fit. Completes
/// with the new playlist, or `null` when cancelled.
Future<Playlist?> showNewPlaylist(BuildContext context) {
  return showToxenModal<Playlist>(
    context,
    title: "New Playlist",
    builder: (dialogContext) => const _NewPlaylistForm(),
  );
}

// The buttons sit in the body rather than the modal footer so they share the
// field's controller, which the form owns and disposes with the dialog
class _NewPlaylistForm extends StatefulWidget {
  const _NewPlaylistForm();

  @override
  State<_NewPlaylistForm> createState() => _NewPlaylistFormState();
}

class _NewPlaylistFormState extends State<_NewPlaylistForm> {
  static const _addedDuration = Duration(seconds: 3);

  final _controller = TextEditingController();
  bool _isCreating = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _name => _controller.text.trim();

  // Only a typed name can be a duplicate; an empty field just disables Create
  String? get _error => _name.isNotEmpty && Playlists.isNameTaken(_name)
      ? "This name already exists"
      : null;

  bool get _canCreate => _name.isNotEmpty && _error == null && !_isCreating;

  Future<void> _create() async {
    if (!_canCreate) return;
    setState(() => _isCreating = true);
    try {
      final playlist = await Playlists.create(_name);
      Notify.log("Added playlist: ${playlist.name}", expiresIn: _addedDuration);
      if (mounted) Navigator.of(context).pop(playlist);
    } on ToxenException catch (error) {
      Notify.error(error.message);
      if (mounted) setState(() => _isCreating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToxenTextInput(
          controller: _controller,
          label: "Playlist name",
          hint: "Enter playlist name...",
          error: _error,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _create(),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ToxenButton(
              label: "Cancel",
              variant: ToxenButtonVariant.light,
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            ToxenButton(
              label: "Create",
              onPressed: _canCreate ? _create : null,
            ),
          ],
        ),
      ],
    );
  }
}
