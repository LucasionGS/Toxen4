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
  final form = _NewPlaylistForm();
  return showToxenModal<Playlist>(
    context,
    title: "New Playlist",
    builder: (dialogContext) => _NewPlaylistBody(form: form),
    footerBuilder: (dialogContext) => ListenableBuilder(
      listenable: form,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          ToxenButton(
            label: "Cancel",
            variant: ToxenButtonVariant.outline,
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 8),
          ToxenButton(
            label: "Create",
            variant: ToxenButtonVariant.filled,
            onPressed: form.canCreate ? () => form.create(context) : null,
          ),
        ],
      ),
    ),
  );
}

/// The name field's state, shared by the body and the modal footer.
/// [_NewPlaylistBody] disposes it with the modal.
class _NewPlaylistForm extends ChangeNotifier {
  _NewPlaylistForm() {
    controller.addListener(notifyListeners);
  }

  static const _addedDuration = Duration(seconds: 3);

  final controller = TextEditingController();
  bool _isCreating = false;

  String get name => controller.text.trim();

  // Only a typed name can be a duplicate; an empty field just disables Create
  String? get error => name.isNotEmpty && Playlists.isNameTaken(name)
      ? "This name already exists"
      : null;

  bool get canCreate => name.isNotEmpty && error == null && !_isCreating;

  Future<void> create(BuildContext context) async {
    if (!canCreate) return;
    final navigator = Navigator.of(context);
    _isCreating = true;
    notifyListeners();
    try {
      final playlist = await Playlists.create(name);
      Notify.log("Added playlist: ${playlist.name}", expiresIn: _addedDuration);
      navigator.pop(playlist);
    } on ToxenException catch (exception) {
      Notify.error(exception.message);
      _isCreating = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

class _NewPlaylistBody extends StatefulWidget {
  const _NewPlaylistBody({required this.form});

  final _NewPlaylistForm form;

  @override
  State<_NewPlaylistBody> createState() => _NewPlaylistBodyState();
}

class _NewPlaylistBodyState extends State<_NewPlaylistBody> {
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
        controller: form.controller,
        label: "Playlist name",
        hint: "Enter playlist name...",
        error: form.error,
        autofocus: true,
        onSubmitted: (_) => form.create(context),
      ),
    );
  }
}
