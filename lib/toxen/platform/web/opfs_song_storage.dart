import "dart:async";
import "dart:convert";
import "dart:math";
import "dart:typed_data";

import "package:crypto/crypto.dart" as crypto;

import "../../audio/audio_engine.dart";
import "../../media_formats.dart";
import "../../playlists.dart";
import "../../song.dart";
import "../../storage/song_info_builder.dart";
import "../../storage/song_info_repair.dart";
import "../../storage/song_storage.dart";
import "../../storage/syncable_song_storage.dart";
import "../../storage/utf8_text.dart";
import "../../toxen_exception.dart";
import "../folder_access.dart";
import "opfs_folder_access.dart";
import "opfs_tree.dart";

/// [SongStorage] for the web build: the song library in the browser (Toxen3
/// `DeviceSongStorage` over `DeviceFs`).
///
/// The tree is the OPFS `library/` folder, or memory where OPFS can't be
/// used. The layout is the same as a desktop library: one folder per song
/// holding its `info.json` and media, `playlists.json` and `.toxen/` at the
/// top. Files are found through the song's `paths`, and `paths.dirname`
/// names its folder. Songs are [SongStorageKind.device]; their audio is read
/// into memory for the engine, and they have no file location.
///
/// Like [LocalSongStorage], an `info.json` that exists but isn't a JSON
/// object is rebuilt in memory when listed, and the first [saveInfo] keeps
/// the original as `info.json.corrupt`.
final class OpfsSongStorage
    with FullFilePreviews
    implements SyncableSongStorage {
  /// Opens the library in [tree], reported as [libraryPath]. With
  /// [isReadOnly], every write throws a [SongStorageException]. [newUid]
  /// makes the uid of an info that has none; it defaults to
  /// [Song.generateUid].
  OpfsSongStorage(
    this._tree, {
    required this.libraryPath,
    this.isReadOnly = false,
    String Function()? newUid,
  }) : _newUid = newUid ?? (() => Song.generateUid());

  /// How many song folders [listSongs] reads at the same time.
  static const listConcurrency = 24;

  /// Folder inside a song or library folder that Toxen3 and sync ignore.
  static const _toxenFolder = ".toxen";

  // Size of the chunks openRead streams, in bytes
  static const _readChunk = 1 << 20;

  final OpfsTree _tree;
  final String Function() _newUid;
  final _changes = StreamController<SongStorageChange>.broadcast();

  @override
  final String libraryPath;

  @override
  final bool isReadOnly;

  @override
  late final FolderAccess libraryFolder = OpfsFolderAccess(
    _tree,
    path: libraryPath,
    isReadOnly: isReadOnly,
  );

  // Song folders whose info.json was damaged when last listed, and the
  // running backup copy of each
  final _damagedInfoFolders = <String>{};
  final _damagedInfoCopies = <String, Future<void>>{};

  // createSongFolder checks a name and then creates it, so two calls must not
  // interleave
  Future<void> _folderCreation = Future<void>.value();

  // Song folders created by this page, per tree label. An empty one may be
  // an import still writing, so listSongs only removes empty folders from
  // earlier visits
  static final _createdFolders = <String>{};

  String _folderKey(String folder) => "${_tree.label}/$folder";

  @override
  SongStorageKind get kind => SongStorageKind.device;

  @override
  Stream<SongStorageChange> get changes => _changes.stream;

  //#region Paths

  List<String> _songDir(Song song) {
    final dirname = song.paths.dirname;
    if (dirname == null || dirname.isEmpty) {
      throw SongStorageException(
        "The song \"${song.uid}\" has no folder. Set \"paths.dirname\" before "
        "reading or writing its files.",
      );
    }
    final segments = splitRelPath(dirname, "the library", allowRoot: true);
    if (segments.isEmpty) {
      throw SongStorageException(
        "The folder \"$dirname\" of the song \"${song.uid}\" is not inside the "
        "library. Its \"paths.dirname\" must be the name of a folder in the "
        "library.",
      );
    }
    return segments;
  }

  List<String> _filePath(Song song, String relPath) => [
    ..._songDir(song),
    ...splitRelPath(relPath, "the folder of \"${song.uid}\""),
  ];

  void _checkWritable(String what) {
    if (!isReadOnly) return;
    throw SongStorageException(
      "The library is opened read-only, so Toxen didn't write $what.",
    );
  }

  //#endregion

  //#region Per song

  /// Always `null`: songs in the browser have no path other apps could open.
  @override
  String? fileLocation(Song song, [String? relPath]) => null;

  /// Always `null`: OPFS files have no path other programs can read.
  @override
  Future<String?> readableFile(Song song, String relPath) async => null;

  @override
  Future<AudioSource?> audioSource(Song song, String relPath) async {
    final path = _filePath(song, relPath);
    final bytes = await _tree.readBytes(path);
    return bytes == null ? null : AudioSource.bytes(path.last, bytes);
  }

  @override
  Future<VideoSource?> videoSource(Song song, String relPath) =>
      _tree.videoSource(_filePath(song, relPath));

  @override
  Future<String?> readText(Song song, String relPath) async {
    final bytes = await _tree.readBytes(_filePath(song, relPath));
    return bytes == null ? null : decodeUtf8WithoutBom(bytes);
  }

  @override
  Future<Uint8List?> readBytes(Song song, String relPath) =>
      _tree.readBytes(_filePath(song, relPath));

  @override
  Future<void> writeFile(Song song, String relPath, SongWriteData data) async {
    final dir = _songDir(song);
    final target = _filePath(song, relPath);
    _checkWritable("\"$relPath\"");
    if (data is SongWriteDiskFile) {
      throw SongStorageException(
        "The web app can't copy files from disk into the song "
        "\"${song.displayName}\". Add the file through the file picker or by "
        "dropping it on the window.",
      );
    }
    // Subfolders inside the song are made as needed, but never the song's
    // own folder: a song deleted meanwhile must not come back as a folder
    // holding only this file. The check gives the clearer message;
    // existingParents keeps a delete between it and the write safe.
    if (!await _tree.isDirectory(dir)) {
      throw SongStorageException(
        "The folder of \"${song.displayName}\" no longer exists, so "
        "\"$relPath\" wasn't saved.",
      );
    }
    switch (data) {
      case SongWriteText(:final text):
        await _tree.writeBytes(
          target,
          utf8.encode(text),
          existingParents: dir.length,
        );
      case SongWriteBytes(:final bytes):
        await _tree.writeBytes(target, bytes, existingParents: dir.length);
      case SongWriteWebFile(:final blob, :final read):
        await _tree.writeBlob(
          target,
          blob,
          readBytes: read,
          existingParents: dir.length,
        );
      case SongWriteDiskFile():
        break;
    }
    _changes.add(
      SongStorageChange(song.uid, SongStorageAction.write, relPath: relPath),
    );
  }

  @override
  Future<void> deleteFile(Song song, String relPath) async {
    final target = _filePath(song, relPath);
    _checkWritable("\"$relPath\"");
    await _tree.delete(target);
    _changes.add(
      SongStorageChange(song.uid, SongStorageAction.delete, relPath: relPath),
    );
  }

  @override
  Future<List<SongFileEntry>> list(Song song) async {
    final files = await _walk(_songDir(song), withStats: true);
    return [
      for (final file in files)
        if (file.relPath != SongStorage.infoFile)
          SongFileEntry(
            relPath: file.relPath,
            sizeBytes: file.sizeBytes,
            modified: file.modified ?? DateTime.fromMillisecondsSinceEpoch(0),
          ),
    ];
  }

  //#region Sync

  @override
  Future<Map<String, Object?>?> readInfoJson(Song song) async {
    final bytes = await _tree.readBytes([
      ..._songDir(song),
      SongStorage.infoFile,
    ]);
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
    final dir = _songDir(song);
    _checkWritable("the info of \"${song.uid}\"");
    if (!await _tree.isDirectory(dir)) {
      throw SongStorageException(
        "The folder of \"${song.displayName}\" no longer exists, so its info "
        "wasn't saved.",
      );
    }
    await _tree.writeBytes(
      [...dir, SongStorage.infoFile],
      utf8.encode(jsonEncode(info)),
      createParents: false,
    );
    _changes.add(SongStorageChange(song.uid, SongStorageAction.info));
  }

  /// Reads the whole file to hash it: the browser tree has no streaming
  /// read, so a very large file is held in memory while it is hashed.
  @override
  Future<String> hashFile(Song song, String relPath) async {
    final bytes = await _tree.readBytes(_filePath(song, relPath));
    if (bytes == null) {
      throw SongStorageException(
        "\"$relPath\" of \"${song.displayName}\" doesn't exist, so it can't "
        "be hashed.",
      );
    }
    return crypto.sha256.convert(bytes).toString();
  }

  @override
  Future<SongFileStream> openRead(Song song, String relPath) async {
    final path = _filePath(song, relPath);
    final name = path.last;
    final entries = await _tree.list(
      path.sublist(0, path.length - 1),
      withStats: true,
    );
    final entry = entries
        .where((entry) => !entry.isDirectory && entry.name == name)
        .firstOrNull;
    if (entry == null) {
      throw SongStorageException(
        "\"$relPath\" of \"${song.displayName}\" doesn't exist, so it can't "
        "be read.",
      );
    }
    return SongFileStream(length: entry.sizeBytes, open: () => _chunks(path));
  }

  Stream<List<int>> _chunks(List<String> path) async* {
    final bytes = await _tree.readBytes(path);
    if (bytes == null) {
      throw SongStorageException(
        "\"${path.join("/")}\" was deleted while it was being read.",
      );
    }
    for (var start = 0; start < bytes.length; start += _readChunk) {
      yield Uint8List.sublistView(
        bytes,
        start,
        min(start + _readChunk, bytes.length),
      );
    }
  }

  /// The browser tree writes a whole file at once, so [data] is collected in
  /// memory, checked, then written atomically.
  @override
  Future<void> writeVerified(
    Song song,
    String relPath,
    Stream<List<int>> data, {
    required String sha256,
  }) async {
    final dir = _songDir(song);
    final target = _filePath(song, relPath);
    _checkWritable("\"$relPath\"");
    final builder = BytesBuilder(copy: false);
    await for (final chunk in data) {
      builder.add(chunk);
    }
    final bytes = builder.takeBytes();
    final actual = crypto.sha256.convert(bytes).toString();
    if (actual != sha256) {
      throw SongStorageException(
        "The downloaded \"$relPath\" doesn't match the hash the server "
        "listed (got ${actual.substring(0, 12)}, expected "
        "${sha256.substring(0, 12)}), so it wasn't saved. Try syncing again.",
      );
    }
    if (!await _tree.isDirectory(dir)) {
      throw SongStorageException(
        "The folder of \"${song.displayName}\" no longer exists, so "
        "\"$relPath\" wasn't saved.",
      );
    }
    await _tree.writeBytes(target, bytes, existingParents: dir.length);
    _changes.add(
      SongStorageChange(song.uid, SongStorageAction.write, relPath: relPath),
    );
  }

  @override
  Future<void> moveFile(Song song, String from, String to) async {
    final dir = _songDir(song);
    final source = _filePath(song, from);
    final target = _filePath(song, to);
    _checkWritable("\"$to\"");
    final bytes = await _tree.readBytes(source);
    if (bytes == null) {
      throw SongStorageException(
        "\"$from\" of \"${song.displayName}\" doesn't exist, so it can't be "
        "moved to \"$to\".",
      );
    }
    await _tree.writeBytes(target, bytes, existingParents: dir.length);
    await _tree.delete(source);
    _changes
      ..add(
        SongStorageChange(song.uid, SongStorageAction.delete, relPath: from),
      )
      ..add(SongStorageChange(song.uid, SongStorageAction.write, relPath: to));
  }

  //#endregion

  @override
  Future<void> saveInfo(Song song) async {
    final dir = _songDir(song);
    final target = [...dir, SongStorage.infoFile];
    _checkWritable("the info of \"${song.uid}\"");
    final dirname = song.paths.dirname;
    if (dirname != null && _damagedInfoFolders.contains(dirname)) {
      await _keepDamagedInfo(dirname, target);
    }
    // Never creates the folder: a song deleted while a save was pending
    // must not come back as a folder holding only info.json
    if (!await _tree.isDirectory(dir)) {
      throw SongStorageException(
        "The folder of \"${song.displayName}\" no longer exists, so its info "
        "wasn't saved.",
      );
    }
    song.hash = Song.randomHash();
    final json = song.toJson(playlists: Playlists.keys);
    await _tree.writeBytes(
      target,
      utf8.encode(jsonEncode(json)),
      createParents: false,
    );
    _changes.add(SongStorageChange(song.uid, SongStorageAction.info));
  }

  /// Copies the damaged `info.json` of [dirname] at [target] to
  /// `info.json.corrupt`, once, before it is replaced. Throws a
  /// [SongStorageException] when the copy fails, so the original stays.
  Future<void> _keepDamagedInfo(String dirname, List<String> target) async {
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

  Future<void> _copyDamagedInfo(List<String> target) async {
    final bytes = await _tree.readBytes(target);
    if (bytes == null) return;
    final copy = [
      ...target.sublist(0, target.length - 1),
      "${SongStorage.infoFile}.corrupt",
    ];
    try {
      await _tree.writeBytes(copy, bytes, createParents: false);
    } on SongStorageException catch (error) {
      throw SongStorageException(
        "\"${target.join("/")}\" isn't valid JSON, and Toxen couldn't keep a "
        "copy of it as ${SongStorage.infoFile}.corrupt, so it wasn't "
        "replaced: ${error.message}",
        cause: error,
      );
    }
  }

  @override
  Future<String> createSongFolder(String preferredName) async {
    _checkWritable("a new song folder");
    final name = sanitizeFileName(preferredName);
    final created = _folderCreation.catchError((Object _) {}).then((_) async {
      var increment = 0;
      while (true) {
        final candidate = increment == 0 ? name : "$name ($increment)";
        final path = [candidate];
        // createDirectory answers false when the folder appeared since the
        // check, so the folder returned is always a new one
        if (!await _tree.isFile(path) && await _tree.createDirectory(path)) {
          _createdFolders.add(_folderKey(candidate));
          return candidate;
        }
        increment++;
      }
    });
    _folderCreation = created;
    return await created;
  }

  @override
  Future<void> deleteSong(Song song) async {
    final dir = _songDir(song);
    _checkWritable("the deletion of \"${song.uid}\"");
    await _tree.delete(dir, recursive: true);
    _changes.add(SongStorageChange(song.uid, SongStorageAction.songDeleted));
  }

  //#endregion

  //#region Library

  /// Reads every song folder like [LocalSongStorage.listSongs]. A library
  /// that doesn't exist yet (nothing added in this browser) is empty.
  ///
  /// Folders without any file aren't songs and are left out; the only
  /// writes are cleanups of what interrupted imports leave: empty folders
  /// (see [_removeIfEmpty]) and the tree's stale swap files.
  @override
  Future<SongListing> listSongs({
    void Function(int done, int total)? onProgress,
  }) async {
    final folders = [
      for (final entry in await _tree.list(const []))
        if (entry.isDirectory && !entry.name.startsWith(".")) entry.name,
    ];

    var done = 0;
    final listed = <ListedSong>[];
    final skipped = <SkippedSongFolder>[];
    final damaged = <String>{};
    await _mapLimit(folders, listConcurrency, (folder) async {
      try {
        final song = await _loadFolder(folder, damaged);
        if (song != null) listed.add(song);
      } on SongStorageException catch (error) {
        skipped.add(SkippedSongFolder(folder, error.message));
      }
      onProgress?.call(++done, folders.length);
    });
    _damagedInfoFolders
      ..clear()
      ..addAll(damaged);
    return SongListing(songs: listed, skipped: skipped);
  }

  /// Reads and repairs the info of one song folder, in memory. Adds [folder]
  /// to [damaged] when its `info.json` exists but isn't a JSON object.
  ///
  /// Returns `null` for a folder without any file, which an import cut short
  /// leaves behind: it isn't a song. A completely empty one from an earlier
  /// visit is removed.
  Future<ListedSong?> _loadFolder(String folder, Set<String> damaged) async {
    final read = await _readInfo([folder, SongStorage.infoFile]);
    if (read.isDamaged) damaged.add(folder);
    final found = await _walk([folder], withStats: false);
    if (found.isEmpty) {
      await _removeIfEmpty(folder);
      return null;
    }
    final files = [
      for (final file in found)
        if (file.relPath != SongStorage.infoFile) file.relPath,
    ];
    final repaired = repairSongInfo(
      read.info,
      folderName: folder,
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
      folderName: folder,
      info: repaired.info,
      repairs: repaired.repairs,
      fileNames: files,
    );
  }

  /// Deletes the song folder [folder] when nothing at all is in it, unless
  /// the library is read-only or this page created the folder (an import
  /// may be about to write into it). Failures are ignored: the folder is
  /// skipped either way.
  Future<void> _removeIfEmpty(String folder) async {
    if (isReadOnly || _createdFolders.contains(_folderKey(folder))) return;
    try {
      if ((await _tree.list([folder])).isNotEmpty) return;
      await _tree.delete([folder]);
    } on SongStorageException {
      // Something was added meanwhile, or the browser refused
    }
  }

  /// The parsed `info.json` at [path], or a `null` info when it is missing
  /// or isn't a JSON object; `isDamaged` tells the two apart.
  Future<({Map<String, Object?>? info, bool isDamaged})> _readInfo(
    List<String> path,
  ) async {
    final bytes = await _tree.readBytes(path);
    if (bytes == null) return (info: null, isDamaged: false);
    Object? parsed;
    try {
      parsed = jsonDecode(decodeUtf8WithoutBom(bytes));
    } on FormatException {
      parsed = null;
    }
    return parsed is Map<String, Object?>
        ? (info: parsed, isDamaged: false)
        : (info: null, isDamaged: true);
  }

  @override
  Future<String?> readLibraryText(String relPath) async {
    final bytes = await _tree.readBytes(splitRelPath(relPath, "the library"));
    return bytes == null ? null : decodeUtf8WithoutBom(bytes);
  }

  @override
  Future<void> writeLibraryText(String relPath, String text) async {
    final target = splitRelPath(relPath, "the library");
    _checkWritable("\"$relPath\"");
    await _tree.writeBytes(target, utf8.encode(text));
  }

  //#endregion

  //#region Helpers

  /// Every file under [dir], skipping `.toxen` folders at any depth. Returns
  /// nothing when [dir] doesn't exist.
  Future<List<_FoundFile>> _walk(
    List<String> dir, {
    required bool withStats,
  }) async {
    final found = <_FoundFile>[];
    Future<void> visit(List<String> current, String prefix) async {
      for (final entry in await _tree.list(current, withStats: withStats)) {
        if (entry.isDirectory) {
          if (entry.name != _toxenFolder) {
            await visit([...current, entry.name], "$prefix${entry.name}/");
          }
          continue;
        }
        found.add(
          _FoundFile(
            relPath: "$prefix${entry.name}",
            sizeBytes: entry.sizeBytes,
            modified: entry.modified,
          ),
        );
      }
    }

    await visit(dir, "");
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

class _FoundFile {
  const _FoundFile({
    required this.relPath,
    required this.sizeBytes,
    required this.modified,
  });

  final String relPath;
  final int sizeBytes;
  final DateTime? modified;
}
