import "package:material_ui/material_ui.dart";

import "../../../edit_song/background_file_selector.dart";
import "../../../edit_song/background_file_source.dart";
import "../argument_editor.dart";

/// A `selectImage` argument: a thumbnail of the chosen file and
/// `BackgroundFileSelector` over [source], which lists the song folder's
/// images with a thumbnail on each row and can add files too. Choosing "No
/// background" removes the argument.
class ImageArgumentEditor extends StatelessWidget {
  /// Creates the editor.
  const ImageArgumentEditor(this.field, {super.key, required this.source});

  final ArgumentField field;

  /// The song folder's images.
  final BackgroundFileSource source;

  @override
  Widget build(BuildContext context) {
    return BackgroundFileSelector(
      source: source,
      value: field.isMixed || field.value is! String
          ? null
          : field.value as String,
      label: field.isMixed ? "${field.label} (Mixed)" : field.label,
      description: field.argument.description,
      onChanged: field.onChanged,
    );
  }
}
