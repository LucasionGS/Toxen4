import "package:material_ui/material_ui.dart";

import "../../../edit_song/background_file_source.dart";
import "../argument_editor.dart";

/// A `selectImage` argument: a thumbnail of the chosen file and
/// `BackgroundFileSelector` over [source], which can add files too.
class ImageArgumentEditor extends StatelessWidget {
  /// Creates the editor.
  const ImageArgumentEditor(this.field, {super.key, required this.source});

  final ArgumentField field;

  /// The song folder's images.
  final BackgroundFileSource source;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
