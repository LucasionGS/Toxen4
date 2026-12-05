import "dart:typed_data";

import "package:file_picker/file_picker.dart";

import "../toxen_exception.dart";

/// Shows the system save dialog (a download on the web) and writes [bytes]
/// to the place the user chose, through `file_picker`. Shared by the native
/// and web platforms.
///
/// Returns where the file was saved, or `null` when the user cancelled or
/// the browser downloaded it without saying where. Throws a [ToxenException]
/// when the dialog can't open or the file can't be written.
Future<Uri?> showSaveFileDialog({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
  String? title,
}) async {
  try {
    return await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      dialogTitle: title,
    );
  } on Exception catch (error) {
    throw ToxenException(
      "Couldn't save $fileName ($error). Check that the folder is writable "
      "and the disk isn't full.",
      cause: error,
    );
  }
}
