/// Base of every exception Toxen throws on purpose.
///
/// [message] is a sentence that can be shown to the user as is and says how
/// to fix the problem.
class ToxenException implements Exception {
  /// Creates an exception with a user-facing [message].
  const ToxenException(this.message, {this.cause});

  /// A readable sentence describing the problem and its fix.
  final String message;

  /// The lower-level error this one wraps, if any.
  final Object? cause;

  @override
  String toString() => message;
}

/// A song's files, or a library-level file such as `playlists.json`, couldn't
/// be read or written.
class SongStorageException extends ToxenException {
  /// Creates a storage exception.
  const SongStorageException(super.message, {super.cause});
}

/// A song's `info.json` is missing required data or has the wrong shape.
class SongValidationException extends ToxenException {
  /// Creates a validation exception.
  const SongValidationException(super.message, {super.cause});
}

/// `settings.json` couldn't be loaded or saved.
class SettingsException extends ToxenException {
  /// Creates a settings exception.
  const SettingsException(super.message, {super.cause});
}

/// An external tool such as ffmpeg is missing or failed.
class MediaToolsException extends ToxenException {
  /// Creates a media tools exception.
  const MediaToolsException(super.message, {super.cause});
}

/// A Toxen3 import couldn't be planned or applied.
class ImportException extends ToxenException {
  /// Creates an import exception.
  const ImportException(super.message, {super.cause});
}

/// A feature was called on a platform that doesn't have it.
class UnsupportedPlatformException extends ToxenException {
  /// Creates an exception for a feature the platform lacks.
  const UnsupportedPlatformException(super.message);
}
