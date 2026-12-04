import "package:file_picker/file_picker.dart";

import "../audio/audio_engine.dart";
import "audio_file_picker.dart";

/// [AudioFilePicker] over the `file_picker` package, used on every platform.
///
/// A file with a path is played in place. A file without one, such as an
/// Android content URI or a web upload, is read into memory.
final class SystemAudioFilePicker implements AudioFilePicker {
  /// Creates a picker that uses the system's file dialog.
  const SystemAudioFilePicker();

  @override
  Future<AudioSource?> pickAudio() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.audio);
      if (file == null) return null;
      final path = file.path;
      if (path != null) return AudioSource.file(path);
      return AudioSource.bytes(file.name, await file.readAsBytes());
    } on Exception catch (error) {
      throw AudioEngineException("Could not pick a file ($error).");
    }
  }
}
