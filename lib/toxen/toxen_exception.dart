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

/// A Toxen3 import, a song package or a theme file couldn't be planned,
/// read or applied.
class ImportException extends ToxenException {
  /// Creates an import exception.
  const ImportException(super.message, {super.cause});
}

/// An online lyrics lookup failed: offline, a timeout, an error answer from
/// the lyrics service or an answer Toxen can't read.
class LyricsLookupException extends ToxenException {
  /// Creates a lyrics lookup exception.
  const LyricsLookupException(super.message, {super.cause});
}

/// A feature was called on a platform that doesn't have it.
class UnsupportedPlatformException extends ToxenException {
  /// Creates an exception for a feature the platform lacks.
  const UnsupportedPlatformException(super.message);
}

/// A request to the Toxen server failed in a way the caller didn't expect:
/// offline, a 5xx, a 401, or an answer that isn't JSON.
///
/// Expected refusals (stale base, quota, missing blobs) are not thrown; the
/// sync API returns them as a `SyncRefused` result.
class ServerException extends ToxenException {
  /// Creates a server exception.
  const ServerException(
    super.message, {
    this.status = 0,
    this.code,
    this.retryAfter,
    super.cause,
  });

  /// HTTP status, or `0` when no response arrived (offline, DNS, TLS, or a
  /// CORS refusal on the web, which the browser doesn't tell apart).
  final int status;

  /// The server's error `code` (`SyncErrorCode.json` on v2 routes), or
  /// `null`.
  final String? code;

  /// How long the server asked to wait (`Retry-After` / `RateLimit-Reset`),
  /// or `null`.
  final Duration? retryAfter;

  /// Whether retrying later can help: offline, 429 or a 5xx.
  bool get isTransient => status == 0 || status == 429 || status >= 500;

  /// Whether the session is no longer valid.
  bool get isUnauthorized => status == 401;
}

/// Cloud sync couldn't do what was asked.
class SyncException extends ToxenException {
  /// Creates a sync exception.
  const SyncException(super.message, {super.cause});
}

/// Thrown by `SyncEngine.removeDownload` when the local copy has changes the
/// cloud doesn't have yet.
class UnsyncedChangesException extends SyncException {
  /// Creates the exception for the song called [songName].
  UnsyncedChangesException(String songName)
    : super(
        "\"$songName\" has changes on this device that aren't in the cloud "
        "yet. Sync it first, or remove the download anyway to lose them.",
      );
}

/// Discord isn't running or stopped accepting the rich presence.
class DiscordException extends ToxenException {
  /// Creates a Discord exception.
  const DiscordException(super.message, {super.cause});
}

/// A Philips Hue bridge refused a request, or the entertainment stream
/// failed.
class HueException extends ToxenException {
  /// Creates a Hue exception.
  const HueException(super.message, {super.cause});
}
