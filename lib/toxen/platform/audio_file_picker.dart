import "../audio/audio_engine.dart";

/// Lets the user choose an audio file.
///
/// Implementations are chosen in `bootstrap.dart`, so widgets never touch the
/// platform's file dialogs.
abstract interface class AudioFilePicker {
  /// Opens the system file dialog and returns the chosen file as a source, or
  /// `null` when the user cancels.
  ///
  /// Throws an [AudioEngineException] when the chosen file can't be read.
  Future<AudioSource?> pickAudio();
}
