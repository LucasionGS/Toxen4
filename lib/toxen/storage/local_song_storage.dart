import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:isolate";
import "dart:math" as math;
import "dart:typed_data";

import "package:crypto/crypto.dart" as crypto;
import "package:path/path.dart" as p;

import "../audio/audio_engine.dart";
import "../media_formats.dart";
import "../platform/folder_access.dart";
import "../platform/io_folder_access.dart";
import "../playlists.dart";
import "../song.dart";
import "../toxen_exception.dart";
import "atomic_file_writer.dart";
import "song_info_builder.dart";
import "song_info_repair.dart";
import "song_storage.dart";
import "syncable_song_storage.dart";
import "utf8_text.dart";
import "verified_file_writer_io.dart";

/// [SongStorage] over a library folder on disk (Toxen3 `LocalSongStorage`).
///
/// Native only: created by `ToxenPlatformIo.openLibrary`, never imported by
/// shared code. One folder per song, any name; files are found through the
/// song's `paths`, and `paths.dirname` names its folder. Toxen3 may share the
/// same folder, so writes keep `info.json` Toxen3-compatible and never rename
/// or move song folders (`docs/PLAN.md` §6.3).
///
/// An `info.json` that exists but isn't a JSON object is rebuilt in memory
/// when listed. The first [saveInfo] of that song copies the original to
/// `info.json.corrupt` before replacing it, as `Settings` does for
/// `settings.json`; a read-only storage never copies or writes.
final class LocalSongStorage
    with FullFilePreviews
    implements SyncableSongStorage {
  /// Opens the library at [libraryPath]. With [isReadOnly], every write
  /// throws a [SongStorageException]. [newUid] makes the uid of an info that
  /// has none; it defaults to [Song.generateUid].
  LocalSongStorage(
    this.libraryPath, {
    this.isReadOnly = false,
    String Function()? newUid,
  }) : _root = p.normalize(p.absolute(libraryPath)),
       _newUid = newUid ?? (() => Song.generateUid());

  /// How many song folders one background isolate of [listSongs] reads.
  static const scanChunkSize = 250;

  /// How many background isolates [listSongs] runs at the same time.
  static const scanIsolates = 4;

  /// Folder inside a song or library folder that Toxen3 and sync ignore.
  static const _toxenFolder = ".toxen";

  /// Suffix of the temp file [writeVerified] downloads into. Never listed.
  static const partSuffix = ".toxen-part";

  @override
  final String libraryPath;

  @override
  final bool isReadOnly;

  @override
  late final FolderAccess libraryFolder = IoFolderAccess(
    libraryPath,
    isReadOnly: isReadOnly,
  );

  final String _root;
  final String Function() _newUid;
  final _changes = StreamController<SongStorageChange>.broadcast();

  // Song folders whose info.json was damaged when last listed, and the
  // running backup copy of each
  final _damagedInfoFolders = <String>{};
  final _damagedInfoCopies = <String, Future<void>>{};

  @override
  SongStorageKind get kind => SongStorageKind.local;

  @override
  Stream<SongStorageChange> get changes => _changes.stream;

  //#region Paths

  /// Absolute path of the song folder named [dirname]. Throws when it isn't
  /// strictly inside the library.
  String _folderPath(String dirname, String uid) {
    final dir = p.normalize(p.join(_root, dirname));
    if (dir == _root || !p.isWithin(_root, dir)) {
      throw SongStorageException(
        "The folder \"$dirname\" of the song \"$uid\" is not inside the "
        "library folder. Its \"paths.dirname\" must be the name of a folder in "
        "the library.",
      );
    }
    return dir;
  }

  String _songDir(Song song) {
    final dirname = song.paths.dirname;
    if (dirname == null || dirname.isEmpty) {
      throw SongStorageException(
        "The song \"${song.uid}\" has no folder. Set \"paths.dirname\" before "
        "reading or writing its files.",
      );
    }
    return _folderPath(dirname, song.uid);
  }

  String _filePath(Song song, String relPath) {
    final dir = _songDir(song);
    final full = p.normalize(p.join(dir, relPath));
    if (!p.isWithin(dir, full)) {
      throw SongStorageException(
        "\"$relPath\" is not a file inside the folder of \"${song.uid}\". Use "
        "a path relative to the song folder.",
      );
    }
    return full;
  }

  String _libraryFilePath(String relPath) {
    final full = p.normalize(p.join(_root, relPath));
    if (!p.isWithin(_root, full)) {
      throw SongStorageException(
        "\"$relPath\" is not inside the library folder. Use a path relative "
        "to the library.",
      );
    }
    return full;
  }

  void _checkWritable(String what) {
    if (!isReadOnly) return;
    throw SongStorageException(
      "The library is opened read-only, so Toxen didn't write $what.",
    );
  }

  //#endregion

  //#region Per song

  /// The location of [relPath] of [song], or `null` when the song has no
  /// folder or the path would leave it.
  @override
  Future<String?> readableFile(Song song, String relPath) async =>
      fileLocation(song, relPath);

  @override
  String? fileLocation(Song song, [String? relPath]) {
    final dirname = song.paths.dirname;
    if (dirname == null || dirname.isEmpty) return null;
    try {
      final dir = _folderPath(dirname, song.uid);
      if (relPath == null || relPath.isEmpty) return dir;
      return _filePath(song, relPath);
    } on SongStorageException {
      return null;
    }
  }

  @override
  Future<AudioSource?> audioSource(Song song, String relPath) async {
    final path = _filePath(song, relPath);
    return await File(path).exists() ? AudioSource.file(path) : null;
  }

  @override
  Future<VideoSource?> videoSource(Song song, String relPath) async {
    final path = _filePath(song, relPath);
    return await File(path).exists() ? VideoSource(path) : null;
  }

  @override
  Future<String?> readText(Song song, String relPath) async {
    final bytes = await _readOrNull(_filePath(song, relPath));
    return bytes == null ? null : decodeUtf8WithoutBom(bytes);
  }

  @override
  Future<Uint8List?> readBytes(Song song, String relPath) =>
      _readOrNull(_filePath(song, relPath));

  @override
  Future<void> writeFile(Song song, String relPath, SongWriteData data) async {
    final target = _filePath(song, relPath);
    _checkWritable("\"$relPath\"");
    // Subfolders inside the song are made as needed, but never the song's
    // own folder: a song deleted meanwhile must not come back as a folder
    // holding only this file
    if (!await Directory(_songDir(song)).exists()) {
      throw SongStorageException(
        "The folder of \"${song.displayName}\" no longer exists, so "
        "\"$relPath\" wasn't saved.",
      );
    }
    switch (data) {
      case SongWriteText(:final text):
        await AtomicFileWriter.write(target, utf8.encode(text));
      case SongWriteBytes(:final bytes):
        await AtomicFileWriter.write(target, bytes);
      case SongWriteDiskFile(:final path):
        if (p.equals(p.absolute(path), target)) break;
        await AtomicFileWriter.copy(path, target);
      case SongWriteWebFile():
        throw SongStorageException(
          "\"$relPath\" is a file from the browser, which only the web app "
          "can store. Add it as bytes or as a file on disk instead.",
        );
    }
    _changes.add(
      SongStorageChange(song.uid, SongStorageAction.write, relPath: relPath),
    );
  }

  @override
  Future<void> deleteFile(Song song, String relPath) async {
    final target = _filePath(song, relPath);
    _checkWritable("\"$relPath\"");
    try {
      await File(target).delete();
    } on PathNotFoundException {
      // A missing file counts as deleted
    } on FileSystemException catch (error) {
      throw SongStorageException(
        "Couldn't delete \"$target\" "
        "(${error.osError?.message ?? error.message}).",
        cause: error,
      );
    }
    _changes.add(
      SongStorageChange(song.uid, SongStorageAction.delete, relPath: relPath),
    );
  }

  @override
  Future<List<SongFileEntry>> list(Song song) async {
    final dir = _songDir(song);
    final files = await _walk(dir, withStats: true);
    return [
      for (final file in files)
        if (file.relPath != SongStorage.infoFile)
          SongFileEntry(
            relPath: file.relPath,
            sizeBytes: file.sizeBytes,
            modified: file.modified,
          ),
    ];
  }

  //#region Sync

  @override
  Future<Map<String, Object?>?> readInfoJson(Song song) async {
    final path = p.join(_songDir(song), SongStorage.infoFile);
    final bytes = await _readOrNull(path);
    if (bytes == null) return null;
    Object? parsed;
    try {
      parsed = jsonDecode(decodeUtf8WithoutBom(bytes));
    } on FormatException {
      parsed = null;
    }
    if (parsed is! Map<String, Object?>) {
      throw SongStorageException(
        "The info.json of \"${song.uid}\" isn't a JSON object, so it can't be "
        "synced. Fix or delete the file and reload the library.",
      );
    }
    return parsed;
  }

  @override
  Future<void> writeInfoJson(Song song, Map<String, Object?> info) async {
    final target = p.join(_songDir(song), SongStorage.infoFile);
    _checkWritable("the info of \"${song.uid}\"");
    if (!await Directory(p.dirname(target)).exists()) {
      throw SongStorageException(
        "The folder of \"${song.displayName}\" no longer exists, so its info "
        "wasn't saved.",
      );
    }
    await AtomicFileWriter.write(
      target,
      utf8.encode(jsonEncode(info)),
      createFolders: false,
    );
    _changes.add(SongStorageChange(song.uid, SongStorageAction.info));
  }

  @override
  Future<String> hashFile(Song song, String relPath) async {
    final path = _filePath(song, relPath);
    final result = await Isolate.run(() => _hashPath(path));
    final hash = result.hash;
    if (hash == null) {
      throw SongStorageException(
        "Couldn't read \"$path\" (${result.error}). Check that the file "
        "exists and Toxen can read it.",
      );
    }
    return hash;
  }

  @override
  Future<SongFileStream> openRead(Song song, String relPath) async {
    final path = _filePath(song, relPath);
    try {
      final length = await File(path).length();
      return SongFileStream(length: length, open: () => File(path).openRead());
    } on FileSystemException catch (error) {
      throw SongStorageException(
        "Couldn't read \"$path\" (${error.osError?.message ?? error.message}). "
        "Check that the file exists and Toxen can read it.",
        cause: error,
      );
    }
  }

  @override
  Future<void> writeVerified(
    Song song,
    String relPath,
    Stream<List<int>> data, {
    required String sha256,
  }) async {
    final target = _filePath(song, relPath);
    _checkWritable("\"$relPath\"");
    if (!await Directory(_songDir(song)).exists()) {
      throw SongStorageException(
        "The folder of \"${song.displayName}\" no longer exists, so "
        "\"$relPath\" wasn't saved.",
      );
    }
    final temp = "$target$partSuffix";
    try {
      // Written chunk by chunk with backpressure, renamed only on a match
      final actual = await writeStreamVerified(
        target,
        data,
        sha256: sha256,
        tempPath: temp,
      );
      if (actual != sha256) {
        throw SongStorageException(
          "The downloaded \"$relPath\" doesn't match the hash the server "
          "listed (got ${actual.substring(0, 12)}, expected "
          "${sha256.substring(0, 12)}), so it wasn't saved. Try syncing again.",
        );
      }
    } on FileSystemException catch (error) {
      await _deleteQuietly(temp);
      throw SongStorageException(
        "Couldn't write \"$target\" (${error.osError?.message ?? error.message})."
        " Check that Toxen can write to the folder and the disk isn't full.",
        cause: error,
      );
    } catch (_) {
      await _deleteQuietly(temp);
      rethrow;
    }
    _changes.add(
      SongStorageChange(song.uid, SongStorageAction.write, relPath: relPath),
    );
  }

  @override
  Future<void> moveFile(Song song, String from, String to) async {
    final source = _filePath(song, from);
    final target = _filePath(song, to);
    _checkWritable("\"$to\"");
    try {
      await Directory(p.dirname(target)).create(recursive: true);
      await File(source).rename(target);
    } on FileSystemException catch (error) {
      throw SongStorageException(
        "Couldn't move \"$from\" to \"$to\" "
        "(${error.osError?.message ?? error.message}).",
        cause: error,
      );
    }
    _changes
      ..add(
        SongStorageChange(song.uid, SongStorageAction.delete, relPath: from),
      )
      ..add(SongStorageChange(song.uid, SongStorageAction.write, relPath: to));
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // A temp file that is already gone needs no cleanup
    }
  }

  //#endregion

  @override
  Future<void> saveInfo(Song song) async {
    final target = p.join(_songDir(song), SongStorage.infoFile);
    _checkWritable("the info of \"${song.uid}\"");
    final dirname = song.paths.dirname;
    if (dirname != null && _damagedInfoFolders.contains(dirname)) {
      await _keepDamagedInfo(dirname, target);
    }
    // Never creates the folder: a song deleted while a save was pending
    // must not come back as a folder holding only info.json
    if (!await Directory(p.dirname(target)).exists()) {
      throw SongStorageException(
        "The folder of \"${song.displayName}\" no longer exists, so its info "
        "wasn't saved.",
      );
    }
    song.hash = Song.randomHash();
    final json = song.toJson(playlists: Playlists.keys);
    await AtomicFileWriter.write(
      target,
      utf8.encode(jsonEncode(json)),
      createFolders: false,
    );
    _changes.add(SongStorageChange(song.uid, SongStorageAction.info));
  }

  /// Copies the damaged `info.json` of [dirname] at [target] to
  /// `info.json.corrupt`, once, before it is replaced. Throws a
  /// [SongStorageException] when the copy fails, so the original stays.
  Future<void> _keepDamagedInfo(String dirname, String target) async {
    final copy = _damagedInfoCopies.putIfAbsent(
      dirname,
      () => _copyDamagedInfo(target),
    );
    try {
      await copy;
      _damagedInfoFolders.remove(dirname);
    } finally {
      _damagedInfoCopies.removeWhere((folder, _) => folder == dirname);
    }
  }

  Future<void> _copyDamagedInfo(String target) async {
    if (!await File(target).exists()) return;
    try {
      await AtomicFileWriter.copy(target, "$target.corrupt");
    } on SongStorageException catch (error) {
      throw SongStorageException(
        "\"$target\" isn't valid JSON, and Toxen couldn't keep a copy of it "
        "as ${SongStorage.infoFile}.corrupt, so it wasn't replaced: "
        "${error.message}",
        cause: error,
      );
    }
  }

  @override
  Future<String> createSongFolder(String preferredName) async {
    _checkWritable("a new song folder");
    final name = sanitizeFileName(preferredName);
    try {
      await Directory(_root).create(recursive: true);
      var increment = 0;
      while (true) {
        final candidate = increment == 0 ? name : "$name ($increment)";
        final path = p.join(_root, candidate);
        if (await FileSystemEntity.type(path, followLinks: false) ==
            FileSystemEntityType.notFound) {
          await Directory(path).create();
          return candidate;
        }
        increment++;
      }
    } on FileSystemException catch (error) {
      throw SongStorageException(
        "Couldn't create a folder for \"$preferredName\" in the library "
        "(${error.osError?.message ?? error.message}). Check that Toxen can "
        "write to the library folder.",
        cause: error,
      );
    }
  }

  @override
  Future<void> deleteSong(Song song) async {
    final dir = _songDir(song);
    _checkWritable("the deletion of \"${song.uid}\"");
    try {
      await _deleteTree(dir);
    } on FileSystemException {
      try {
        await _deleteTree(dir);
      } on FileSystemException catch (error) {
        throw SongStorageException(
          "Couldn't delete the folder \"$dir\" "
          "(${error.osError?.message ?? error.message}). Close any program "
          "using its files and try again.",
          cause: error,
        );
      }
    }
    _changes.add(SongStorageChange(song.uid, SongStorageAction.songDeleted));
  }

  Future<void> _deleteTree(String dir) async {
    final directory = Directory(dir);
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  //#endregion

  //#region Library

  /// Reads every song folder in background isolates with blocking file
  /// calls. On desktop each awaited file call returns through the UI
  /// thread's main loop, which made a 2000-song library take most of a
  /// second; a few isolates read it in tens of milliseconds.
  @override
  Future<SongListing> listSongs({
    void Function(int done, int total)? onProgress,
  }) async {
    final root = _root;
    final names = await _listSongFoldersInIsolate(root);
    final folders = names.folders;
    if (folders == null) {
      throw SongStorageException(
        "Couldn't read the library folder \"$_root\" (${names.error}). "
        "Check that it exists and Toxen can read it, or choose another "
        "library folder.",
      );
    }

    final chunks = [
      for (var i = 0; i < folders.length; i += scanChunkSize)
        folders.sublist(i, math.min(i + scanChunkSize, folders.length)),
    ];
    final scanned = List<List<_ScannedFolder>>.filled(chunks.length, const []);
    var done = 0;
    await _mapLimit([for (var i = 0; i < chunks.length; i++) i], scanIsolates, (
      index,
    ) async {
      final chunk = chunks[index];
      scanned[index] = await _scanSongFoldersInIsolate(root, chunk);
      done += chunk.length;
      onProgress?.call(done, folders.length);
    });

    // In folder order, as the folders were listed
    final listed = <ListedSong>[];
    final skipped = <SkippedSongFolder>[];
    final damaged = <String>{};
    for (final folder in scanned.expand((chunk) => chunk)) {
      final error = folder.error;
      if (error != null) {
        skipped.add(SkippedSongFolder(folder.name, error));
        continue;
      }
      if (folder.isDamaged) damaged.add(folder.name);
      listed.add(_listedSong(folder));
    }
    _damagedInfoFolders
      ..clear()
      ..addAll(damaged);
    return SongListing(songs: listed, skipped: skipped);
  }

  /// Repairs the info of one scanned song folder, in memory.
  ListedSong _listedSong(_ScannedFolder folder) {
    final files = folder.files;
    final repaired = repairSongInfo(
      folder.info,
      folderName: folder.name,
      fileNames: [
        for (final name in files)
          if (!name.contains("/")) name,
      ],
      audioFiles: [
        for (final name in files)
          if (MediaKind.of(name) == MediaKind.audio) name,
      ],
      newUid: _newUid,
    );
    return ListedSong(
      folderName: folder.name,
      info: repaired.info,
      repairs: repaired.repairs,
      fileNames: files,
    );
  }

  /// The song folders in [root]: its folders that aren't symlinks or hidden.
  /// Runs in an isolate; returns the reason instead of throwing when [root]
  /// can't be listed.
  static ({List<String>? folders, String? error}) _songFolderNames(
    String root,
  ) {
    try {
      return (
        folders: [
          for (final entity in Directory(root).listSync(followLinks: false))
            if (entity is Directory && !p.basename(entity.path).startsWith("."))
              p.basename(entity.path),
        ],
        error: null,
      );
    } on FileSystemException catch (error) {
      return (folders: null, error: error.osError?.message ?? error.message);
    }
  }

  /// Reads the `info.json` and the file list of each of [folders] in [root].
  /// Runs in an isolate, so it uses blocking calls.
  static List<_ScannedFolder> _scanSongFolders(
    String root,
    List<String> folders,
  ) => [for (final folder in folders) _scanSongFolder(root, folder)];

  static _ScannedFolder _scanSongFolder(String root, String folder) {
    final dir = p.join(root, folder);
    final infoPath = p.join(dir, SongStorage.infoFile);
    Uint8List? bytes;
    try {
      bytes = File(infoPath).readAsBytesSync();
    } on PathNotFoundException {
      bytes = null;
    } on FileSystemException catch (error) {
      return _ScannedFolder.failed(
        folder,
        "Couldn't read \"$infoPath\" "
        "(${error.osError?.message ?? error.message}). "
        "Check that Toxen can read it.",
      );
    }
    Object? parsed;
    if (bytes != null) {
      try {
        parsed = jsonDecode(decodeUtf8WithoutBom(bytes));
      } on FormatException {
        parsed = null;
      }
    }
    final List<String> files;
    try {
      files = [
        for (final file in _walkSync(dir))
          if (file != SongStorage.infoFile) file,
      ];
    } on FileSystemException catch (error) {
      return _ScannedFolder.failed(
        folder,
        "Couldn't read the folder (${error.osError?.message ?? error.message}).",
      );
    }
    final info = parsed is Map<String, Object?> ? parsed : null;
    return _ScannedFolder(
      name: folder,
      info: info,
      isDamaged: bytes != null && info == null,
      files: files,
    );
  }

  /// The relative paths of every file under [dir], as [_walk] lists them
  /// without stats, with blocking calls for [listSongs]' isolates.
  static List<String> _walkSync(String dir) {
    final found = <String>[];
    void visit(String current) {
      for (final entity in Directory(current).listSync(followLinks: false)) {
        if (entity is Directory) {
          if (p.basename(entity.path) != _toxenFolder) visit(entity.path);
          continue;
        }
        if (entity.path.endsWith(partSuffix)) continue;
        if (entity is Link &&
            FileStat.statSync(entity.path).type != FileSystemEntityType.file) {
          continue;
        }
        found.add(p.posix.joinAll(p.split(p.relative(entity.path, from: dir))));
      }
    }

    try {
      visit(dir);
    } on PathNotFoundException {
      if (!Directory(dir).existsSync()) return const [];
      rethrow;
    }
    return found;
  }

  @override
  Future<String?> readLibraryText(String relPath) async {
    final bytes = await _readOrNull(_libraryFilePath(relPath));
    return bytes == null ? null : decodeUtf8WithoutBom(bytes);
  }

  @override
  Future<void> writeLibraryText(String relPath, String text) async {
    final target = _libraryFilePath(relPath);
    _checkWritable("\"$relPath\"");
    await AtomicFileWriter.write(target, utf8.encode(text));
  }

  //#endregion

  //#region Helpers

  /// The bytes of the file at [path], or `null` when it doesn't exist.
  Future<Uint8List?> _readOrNull(String path) async {
    try {
      return await File(path).readAsBytes();
    } on PathNotFoundException {
      return null;
    } on FileSystemException catch (error) {
      throw SongStorageException(
        "Couldn't read \"$path\" (${error.osError?.message ?? error.message}). "
        "Check that Toxen can read it.",
        cause: error,
      );
    }
  }

  /// Every file under [dir], in directory order, skipping `.toxen` folders at
  /// any depth and symlinked folders. Symlinks to files are followed.
  /// Returns nothing when [dir] doesn't exist.
  Future<List<_FoundFile>> _walk(String dir, {required bool withStats}) async {
    final found = <_FoundFile>[];
    Future<void> visit(String current) async {
      await for (final entity in Directory(current).list(followLinks: false)) {
        if (entity is Directory) {
          if (p.basename(entity.path) != _toxenFolder) await visit(entity.path);
          continue;
        }
        if (entity.path.endsWith(partSuffix)) continue;
        FileStat? stat;
        if (entity is Link) {
          stat = await FileStat.stat(entity.path);
          if (stat.type != FileSystemEntityType.file) continue;
        } else if (withStats) {
          stat = await entity.stat();
        }
        found.add(
          _FoundFile(
            relPath: p.posix.joinAll(
              p.split(p.relative(entity.path, from: dir)),
            ),
            sizeBytes: stat?.size ?? 0,
            modified: stat?.modified ?? DateTime.fromMillisecondsSinceEpoch(0),
          ),
        );
      }
    }

    try {
      await visit(dir);
    } on PathNotFoundException {
      if (!await Directory(dir).exists()) return const [];
      rethrow;
    }
    return found;
  }

  /// Runs [action] on every item with at most [limit] running at once.
  static Future<void> _mapLimit<T>(
    List<T> items,
    int limit,
    Future<void> Function(T item) action,
  ) async {
    var next = 0;
    Future<void> worker() async {
      while (next < items.length) {
        await action(items[next++]);
      }
    }

    await Future.wait([
      for (var i = 0; i < limit && i < items.length; i++) worker(),
    ]);
  }

  //#endregion
}

/// The sha256 of the file at [path], streamed, as lower-case hex. Runs in an
/// isolate through [LocalSongStorage.hashFile].
Future<({String? hash, String? error})> _hashPath(String path) async {
  try {
    final digest = await crypto.sha256.bind(File(path).openRead()).first;
    return (hash: digest.toString(), error: null);
  } on FileSystemException catch (error) {
    return (hash: null, error: error.osError?.message ?? error.message);
  }
}

// The isolates start from these functions, so their closures hold only the
// arguments, never the state of the caller

Future<({List<String>? folders, String? error})> _listSongFoldersInIsolate(
  String root,
) => Isolate.run(() => LocalSongStorage._songFolderNames(root));

Future<List<_ScannedFolder>> _scanSongFoldersInIsolate(
  String root,
  List<String> folders,
) => Isolate.run(() => LocalSongStorage._scanSongFolders(root, folders));

/// What [LocalSongStorage.listSongs] read from one song folder in its
/// background isolate: the parsed info and the file list, or why the folder
/// couldn't be read.
class _ScannedFolder {
  const _ScannedFolder({
    required this.name,
    required this.info,
    required this.isDamaged,
    required this.files,
  }) : error = null;

  const _ScannedFolder.failed(this.name, String this.error)
    : info = null,
      isDamaged = false,
      files = const [];

  /// The folder's name in the library.
  final String name;

  /// The parsed `info.json`, or `null` when it is missing or isn't a JSON
  /// object.
  final Map<String, Object?>? info;

  /// Whether `info.json` exists but isn't a JSON object.
  final bool isDamaged;

  /// Relative paths of the folder's files, without `info.json`.
  final List<String> files;

  /// Why the folder couldn't be read, or `null` when it was.
  final String? error;
}

class _FoundFile {
  const _FoundFile({
    required this.relPath,
    required this.sizeBytes,
    required this.modified,
  });

  final String relPath;
  final int sizeBytes;
  final DateTime modified;
}
