import "dart:typed_data";

import "../audio/audio_engine.dart";
import "../platform/folder_access.dart";
import "../song.dart";
import "../toxen_exception.dart";
import "../video/video_source.dart";
import "song_info_repair.dart";

export "../video/video_source.dart";

/// Where songs' files live and how to reach them (Toxen3 `SongStorage.ts`).
///
/// Implementations: [LocalSongStorage] (a library folder, native), later an
/// OPFS storage (web) and a cloud storage. Paths are relative to the song
/// folder with `/` separators; a path that leaves the folder throws.
///
/// Listing never writes: repairs Toxen3 would write back on load are applied
/// in memory and reported, and [SongLibrary] decides whether to save them.
/// A storage opened read-only throws a [SongStorageException] on every write.
abstract interface class SongStorage {
  /// Name of a song's info file. Never part of [list].
  static const infoFile = "info.json";

  /// Which kind of storage this is.
  SongStorageKind get kind;

  /// Absolute path of the library folder, or `null` for storages without
  /// one.
  String? get libraryPath;

  /// Whether every write throws.
  bool get isReadOnly;

  /// Local writes, deletes and info saves, for sync and UI refreshes.
  Stream<SongStorageChange> get changes;

  //#region Per song

  /// Where [relPath] of [song] lives: an absolute path for local songs. With
  /// no [relPath], the song folder itself. `null` when the song has no
  /// folder.
  String? fileLocation(Song song, [String? relPath]);

  /// A source the audio engine can load for [relPath] of [song]: a file path
  /// on native, bytes on web. `null` when the file doesn't exist.
  Future<AudioSource?> audioSource(Song song, String relPath);

  /// A source the video player can open for [relPath] of [song] (`PB-16`):
  /// the file path on native, a `blob:` URL of the stored file on web, which
  /// the caller frees with [VideoSource.release]. `null` when the file
  /// doesn't exist.
  Future<VideoSource?> videoSource(Song song, String relPath);

  /// The text of [relPath] (subtitles, storyboards), or `null` when it
  /// doesn't exist.
  Future<String?> readText(Song song, String relPath);

  /// The bytes of [relPath], or `null` when it doesn't exist.
  Future<Uint8List?> readBytes(Song song, String relPath);

  /// A path on disk that other programs can read [relPath] from, such as the
  /// OS media controls showing the background as artwork: [fileLocation] for
  /// local songs, the download cache for cloud songs (downloading the file
  /// first when it isn't cached). `null` when the file doesn't exist or this
  /// storage has no files on disk (web).
  Future<String?> readableFile(Song song, String relPath);

  /// A key for the current content of [relPath] that is known without
  /// reading the file (the cloud manifest's sha256), or `null` when the
  /// storage has none. Storages whose reads cost a download return one, so
  /// what callers derive from the file, such as a song row thumbnail, can be
  /// kept on disk under it and is never downloaded again.
  String? previewKey(Song song, String relPath);

  /// An encoded image of [relPath] for a preview of at least [size], or
  /// `null` when the file doesn't exist. Callers decode whatever comes back
  /// and scale it down themselves.
  ///
  /// This is the seam for smaller renditions: [FullFilePreviews] and the
  /// cloud return the whole file today, and a storage that can serve a small
  /// variant or another format (a server-made preview, say) returns that
  /// instead, with no change to its callers. [isWanted] is asked before a
  /// queued download starts; when it says no, the request is dropped with a
  /// [PreviewDroppedException] instead of being downloaded.
  Future<Uint8List?> readPreview(
    Song song,
    String relPath,
    PreviewSize size, {
    bool Function()? isWanted,
  });

  /// Creates or replaces [relPath]. Text and bytes are written atomically;
  /// [SongWriteData.diskFile] is copied and [SongWriteData.webFile] streamed
  /// in, on the platforms that take them. Emits on [changes].
  Future<void> writeFile(Song song, String relPath, SongWriteData data);

  /// Deletes [relPath]. A missing file isn't an error. Emits on [changes].
  Future<void> deleteFile(Song song, String relPath);

  /// Every file of [song] except `info.json` and anything under a `.toxen`
  /// folder.
  Future<List<SongFileEntry>> list(Song song);

  /// Writes `song.toJson(...)` as the song's `info.json` (compact JSON),
  /// renewing [Song.hash] first. Emits on [changes].
  ///
  /// Throws a [SongStorageException] when it can't be written.
  Future<void> saveInfo(Song song);

  /// Creates a new song folder named after [preferredName], adding ` (n)` on
  /// a clash (`LIB-08`), and returns its folder name.
  Future<String> createSongFolder(String preferredName);

  /// Deletes the song's folder and everything in it. Emits on [changes].
  Future<void> deleteSong(Song song);

  //#endregion

  //#region Library

  /// Reads every song folder (`LIB-03`): non-dot direct subfolders, several
  /// at a time, each `info.json` parsed with a BOM removed and repaired in
  /// memory (`docs/toxen3-data.md` §2.3). Never writes.
  ///
  /// [onProgress] gets the number of folders read and the total, after each
  /// folder or batch of folders the storage reads together. A folder
  /// that can't be read is reported in [SongListing.skipped], never fails the
  /// listing (`LIB-05`). Throws a [SongStorageException] when the library
  /// folder itself can't be listed.
  Future<SongListing> listSongs({
    void Function(int done, int total)? onProgress,
  });

  /// The text of a library-level file such as `playlists.json` or
  /// `.toxen/sync.json`, or `null` when it doesn't exist.
  Future<String?> readLibraryText(String relPath);

  /// Replaces a library-level file atomically.
  Future<void> writeLibraryText(String relPath, String text);

  /// The library folder itself, for library-level files that aren't songs
  /// (`.playlistBackgrounds/`). Read-only when [isReadOnly].
  FolderAccess get libraryFolder;

  //#endregion
}

/// The preview renditions [SongStorage.readPreview] is asked for. A new
/// size or format of preview starts as a value here.
enum PreviewSize {
  /// A song row's background thumbnail, covering 160x90.
  rowThumbnail(160, 90),

  /// A song's square cover (the song grid, the players), the background
  /// centre-cropped to 384x384: a grid tile of about 170 logical pixels is
  /// 340 to 510 device pixels on 2x to 3x screens, so 384 is sharp on most
  /// of them at 576 KB decoded, where 512 would cost 1 MB a tile.
  cover(384, 384),

  /// The big cover of the Now playing screen: about 380 logical pixels on
  /// a phone, 1140 device pixels at 3x, and more on a tablet. Only the
  /// playing song's is made, whose background is downloaded anyway.
  heroCover(1024, 1024);

  const PreviewSize(this.width, this.height);

  /// Smallest width the preview is shown at, px.
  final int width;

  /// Smallest height the preview is shown at, px.
  final int height;
}

/// [SongStorage.readPreview] dropped a request whose image was no longer
/// wanted (its song row scrolled away) before it was downloaded.
class PreviewDroppedException extends SongStorageException {
  /// Creates the exception for [relPath].
  PreviewDroppedException(String relPath)
    : super("The preview of \"$relPath\" isn't needed any more.");
}

/// The previews of a storage whose files are cheap to read: the whole file,
/// with no [previewKey]. Mixed into the local and browser storages.
mixin FullFilePreviews {
  /// See [SongStorage.readBytes].
  Future<Uint8List?> readBytes(Song song, String relPath);

  /// See [SongStorage.previewKey]. Always `null`: the file itself is at hand.
  String? previewKey(Song song, String relPath) => null;

  /// See [SongStorage.readPreview]. The whole file.
  Future<Uint8List?> readPreview(
    Song song,
    String relPath,
    PreviewSize size, {
    bool Function()? isWanted,
  }) => readBytes(song, relPath);
}

/// Where a song's files are stored.
enum SongStorageKind {
  /// A folder in the library directory.
  local("local"),

  /// The server.
  cloud("cloud"),

  /// Web only: stored in the browser on this device.
  device("device");

  const SongStorageKind(this.json);

  /// The value written to `info.json` and sent to the server.
  final String json;
}

/// What [SongStorage.writeFile] accepts.
sealed class SongWriteData {
  const SongWriteData();

  /// UTF-8 text.
  const factory SongWriteData.text(String text) = SongWriteText;

  /// Raw bytes.
  const factory SongWriteData.bytes(Uint8List bytes) = SongWriteBytes;

  /// A file already on disk, copied without reading it into memory. Native
  /// only.
  const factory SongWriteData.diskFile(String path) = SongWriteDiskFile;

  /// A file the browser handed over, streamed into storage without reading
  /// it into memory. Web only: [blob] is opaque to shared code, and storages
  /// that can't stream it call [read] for the bytes.
  const factory SongWriteData.webFile(
    Object blob, {
    required Future<Uint8List> Function() read,
  }) = SongWriteWebFile;
}

/// Text for [SongStorage.writeFile].
final class SongWriteText extends SongWriteData {
  /// Wraps [text].
  const SongWriteText(this.text);

  /// The text to write.
  final String text;
}

/// Bytes for [SongStorage.writeFile].
final class SongWriteBytes extends SongWriteData {
  /// Wraps [bytes].
  const SongWriteBytes(this.bytes);

  /// The bytes to write.
  final Uint8List bytes;
}

/// A disk file for [SongStorage.writeFile].
final class SongWriteDiskFile extends SongWriteData {
  /// Wraps the absolute [path].
  const SongWriteDiskFile(this.path);

  /// Absolute path of the file to copy.
  final String path;
}

/// A browser file for [SongStorage.writeFile]. Only the web storage takes
/// it.
final class SongWriteWebFile extends SongWriteData {
  /// Wraps the web storage's [blob] handle, with [read] as the fallback.
  const SongWriteWebFile(this.blob, {required this.read});

  /// The browser's file, as the web storage wraps it.
  final Object blob;

  /// Reads the whole file, for storages that can't stream [blob].
  final Future<Uint8List> Function() read;
}

/// One file of a song, from [SongStorage.list].
final class SongFileEntry {
  /// Creates an entry.
  const SongFileEntry({
    required this.relPath,
    required this.sizeBytes,
    required this.modified,
  });

  /// Path relative to the song folder, `/` separators.
  final String relPath;

  /// File size. `0` when unknown.
  final int sizeBytes;

  /// Last modification time.
  final DateTime modified;
}

/// The result of [SongStorage.listSongs].
final class SongListing {
  /// Creates a listing.
  const SongListing({required this.songs, required this.skipped});

  /// Every readable song folder, with its repaired info.
  final List<ListedSong> songs;

  /// Folders that couldn't be read.
  final List<SkippedSongFolder> skipped;
}

/// One song folder as listed, before it becomes a [Song].
final class ListedSong {
  /// Creates a listed song.
  const ListedSong({
    required this.folderName,
    required this.info,
    required this.repairs,
    required this.fileNames,
  });

  /// Name of the song folder in the library.
  final String folderName;

  /// The `info.json` object with [repairs] applied.
  final Map<String, Object?> info;

  /// What was repaired in memory. Non-empty means `info.json` differs from
  /// the file and should be saved.
  final List<SongInfoRepair> repairs;

  /// Relative paths of the folder's files, for the missing-media check and
  /// the import report.
  final List<String> fileNames;
}

/// A song folder [SongStorage.listSongs] couldn't read.
final class SkippedSongFolder {
  /// Creates a skipped entry.
  const SkippedSongFolder(this.folderName, this.reason);

  /// Name of the folder.
  final String folderName;

  /// Why it was skipped, as a sentence.
  final String reason;
}

/// A change made through a [SongStorage].
final class SongStorageChange {
  /// Creates a change event.
  const SongStorageChange(this.uid, this.action, {this.relPath});

  /// The song that changed.
  final String uid;

  /// What happened.
  final SongStorageAction action;

  /// The file, or `null` for info saves and whole-song deletes.
  final String? relPath;
}

/// Kinds of [SongStorageChange].
enum SongStorageAction {
  /// A file was written.
  write,

  /// A file was deleted.
  delete,

  /// `info.json` was saved.
  info,

  /// The whole song was deleted.
  songDeleted,
}
