import "../../storage/song_storage.dart";
import "../folder_access.dart";
import "../picked_file.dart";

/// Browser storage for the web build: app data and the song library in the
/// origin private file system (OPFS), with an in-memory fallback where OPFS
/// is missing (private windows in some browsers).
///
/// Phase 6 contract. Implemented by the web storage parcel.
abstract final class WebStorage {
  /// The library location the web build stores in settings. There is only
  /// one library on web.
  static const libraryFolder = "opfs:library";

  /// Whether data survives a reload: `false` until [openAppData] found OPFS,
  /// and when it fell back to memory.
  static bool get isPersistent => throw UnimplementedError();

  /// Opens the app data folder (`settings.json`, `stats.json`, themes,
  /// thumbnails). Never throws: falls back to memory when OPFS can't be used.
  static Future<FolderAccess> openAppData() => throw UnimplementedError();

  /// Opens the song library at [path] (always [libraryFolder] on web).
  static SongStorage openLibrary(String path, {bool readOnly = false}) =>
      throw UnimplementedError();

  /// `navigator.storage.estimate()` and `persisted()`, or `null` when the
  /// browser has no storage manager.
  static Future<DeviceStorageInfo?> info() => throw UnimplementedError();

  /// `navigator.storage.persist()`. Returns whether storage is persistent.
  static Future<bool> persist() => throw UnimplementedError();
}
