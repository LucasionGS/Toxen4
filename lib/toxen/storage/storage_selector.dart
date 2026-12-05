import "../song.dart";
import "cloud_song_storage.dart";
import "song_storage.dart";

/// The one place that decides which storage a song uses (Toxen3
/// `StorageSelector`), for the unified library (`SYNC-01`).
///
/// A song with a copy on this device ([SongLocation.local]) uses the library
/// storage: the library folder on desktop, device storage in the browser.
/// Web device songs sync like desktop folders, so there is no mirrored
/// storage. A cloud-only song uses [CloudSongStorage]. Library-level work
/// (listing, importing) always goes to the library storage, so imports land
/// on the device and sync up from there.
///
/// Static manager: `bootstrap.dart` calls [configure] once, and again when
/// the library storage changes.
abstract final class StorageSelector {
  static SongStorage? Function() _library = () => null;
  static CloudSongStorage? _cloud;

  /// Sets where the library storage and the cloud storage come from.
  /// [library] is read on every call, so a library folder change is followed
  /// without configuring again; it returns `null` before a library is open.
  static void configure({
    required SongStorage? Function() library,
    required CloudSongStorage cloud,
  }) {
    _library = library;
    _cloud = cloud;
  }

  /// The cloud storage. Throws a [StateError] before [configure].
  static CloudSongStorage get cloud {
    final cloud = _cloud;
    if (cloud == null) {
      throw StateError("StorageSelector.configure hasn't been called yet.");
    }
    return cloud;
  }

  /// The storage of an existing [song]: the library storage while a copy is
  /// on this device, else the cloud.
  static SongStorage forSong(Song song) {
    if (!song.location.local) return cloud;
    return _library() ?? cloud;
  }

  /// The storage for library-level work: listing, counting, importing new
  /// songs. `null` before a library is open.
  static SongStorage? forLibrary() => _library();

  /// Whether [song] plays from a copy on this device: the library folder on
  /// desktop, device storage in the browser.
  static bool isOnDevice(Song song) {
    final kind = forSong(song).kind;
    return kind == SongStorageKind.local || kind == SongStorageKind.device;
  }

  /// Whether [song] is in a library folder, for the desktop-only per-song
  /// features (trim, convert, open in the file explorer).
  static bool isLocal(Song song) => forSong(song).kind == SongStorageKind.local;
}
