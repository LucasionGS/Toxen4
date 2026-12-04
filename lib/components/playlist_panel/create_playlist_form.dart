import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/playlists.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// The "Create New Playlist" card of the playlist panel (`PL-03`): a name
/// field that flags a name that already exists, Cancel and Create Playlist.
class CreatePlaylistForm extends StatefulWidget {
  /// Creates the form; [onClose] is called after Cancel and after a playlist
  /// was created.
  const CreatePlaylistForm({super.key, required this.onClose});

  /// Closes the form.
  final VoidCallback onClose;

  @override
  State<CreatePlaylistForm> createState() => _CreatePlaylistFormState();
}

class _CreatePlaylistFormState extends State<CreatePlaylistForm> {
  static const _addedDuration = Duration(seconds: 3);

  final _controller = TextEditingController();
  bool _isCreating = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _name => _controller.text.trim();

  // Only a name that was typed can be a duplicate; an empty field just
  // disables Create
  String? get _error => _name.isNotEmpty && Playlists.isNameTaken(_name)
      ? "This name already exists"
      : null;

  bool get _canCreate => _name.isNotEmpty && _error == null && !_isCreating;

  Future<void> _create() async {
    if (!_canCreate) return;
    final name = _name;
    setState(() => _isCreating = true);
    try {
      await Playlists.create(name);
      Notify.log("Added playlist: $name", expiresIn: _addedDuration);
      widget.onClose();
    } on ToxenException catch (error) {
      Notify.error(error.message);
      if (mounted) setState(() => _isCreating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryBg,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        border: Border.all(color: colors.borderPrimary),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              "Create New Playlist",
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 16),
            ToxenTextInput(
              controller: _controller,
              label: "Playlist name",
              hint: "Enter playlist name...",
              error: _error,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _create(),
              onCancel: widget.onClose,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ToxenButton(
                  label: "Cancel",
                  variant: ToxenButtonVariant.light,
                  onPressed: _isCreating ? null : widget.onClose,
                ),
                const SizedBox(width: 8),
                ToxenButton(
                  label: _isCreating ? "Creating..." : "Create Playlist",
                  variant: ToxenButtonVariant.filled,
                  onPressed: _canCreate ? _create : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
