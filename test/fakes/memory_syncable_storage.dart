import "dart:async";
import "dart:convert";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:toxen/toxen/audio/audio_engine.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/storage/syncable_song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// A [SyncableSongStorage] in memory, for engine tests: one library whose
/// files live in a [MemoryFolderAccess] (song folders and `.toxen/`), with
/// modification times from [clock], one tick later per write.
final class MemorySyncableStorage
    with FullFilePreviews
    implements SyncableSongStorage {
  /// Creates an empty library.
  MemorySyncableStorage({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final _changes = StreamController<SongStorageChange>.broadcast();
  final _modified = <String, DateTime>{};
  final _folders = <String>{};
  var _tick = 0;

  /// Every file, keyed by `<folder>/<relPath>`.
  final folder = MemoryFolderAccess(path: "memory:library");

  //#region Test helpers

  /// Puts a song folder in place without emitting changes (a library as it
  /// was on disk before the app started).
  void seedSong(
    String dirname,
    Map<String, Object?> info,
    Map<String, List<int>> files,
  ) {
    _folders.add(dirname);
    _put("$dirname/${SongStorage.infoFile}", utf8.encode(jsonEncode(info)));
    for (final file in files.entries) {
      _put("$dirname/${file.key}", file.value);
    }
  }

  /// The bytes of [relPath] in [dirname], or `null`.
  Uint8List? fileOf(String dirname, String relPath) =>
      folder.files["$dirname/$relPath"];

  /// The parsed `info.json` of [dirname], or `null`.
  Map<String, Object?>? infoOf(String dirname) {
    final bytes = folder.files["$dirname/${SongStorage.infoFile}"];
    if (bytes == null) return null;
    return jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
  }

  /// Names of the song folders.
  Set<String> get folders => {..._folders};

  //#endregion

  void _put(String path, List<int> bytes) {
    folder.files[path] = Uint8List.fromList(bytes);
    _modified[path] = _clock().add(Duration(seconds: ++_tick));
  }

  String _dir(Song song) {
    final dirname = song.paths.dirname;
    if (dirname == null || dirname.isEmpty) {
      throw SongStorageException("The song ${song.uid} has no folder.");
    }
    return dirname;
  }

  String _path(Song song, String relPath) => "${_dir(song)}/$relPath";

  void _emit(Song song, SongStorageAction action, [String? relPath]) {
    _changes.add(SongStorageChange(song.uid, action, relPath: relPath));
  }

  @override
  SongStorageKind get kind => SongStorageKind.local;

  @override
  String? get libraryPath => "memory:library";

  @override
  bool get isReadOnly => false;

  @override
  Stream<SongStorageChange> get changes => _changes.stream;

  @override
  MemoryFolderAccess get libraryFolder => folder;

  @override
  String? fileLocation(Song song, [String? relPath]) => relPath == null
      ? "memory:${_dir(song)}"
      : "memory:${_path(song, relPath)}";

  @override
  Future<String?> readableFile(Song song, String relPath) async => null;

  @override
  Future<AudioSource?> audioSource(Song song, String relPath) async => null;

  @override
  Future<VideoSource?> videoSource(Song song, String relPath) async => null;

  @override
  Future<String?> readText(Song song, String relPath) =>
      folder.readText(_path(song, relPath));

  @override
  Future<Uint8List?> readBytes(Song song, String relPath) =>
      folder.readBytes(_path(song, relPath));

  @override
  Future<void> writeFile(Song song, String relPath, SongWriteData data) async {
    final bytes = switch (data) {
      SongWriteText(:final text) => utf8.encode(text),
      SongWriteBytes(:final bytes) => bytes,
      _ => throw const SongStorageException(
        "The memory storage takes text and bytes only.",
      ),
    };
    _folders.add(_dir(song));
    _put(_path(song, relPath), bytes);
    _emit(song, SongStorageAction.write, relPath);
  }

  @override
  Future<void> deleteFile(Song song, String relPath) async {
    final path = _path(song, relPath);
    folder.files.remove(path);
    _modified.remove(path);
    _emit(song, SongStorageAction.delete, relPath);
  }

  @override
  Future<List<SongFileEntry>> list(Song song) async {
    final prefix = "${_dir(song)}/";
    return [
      for (final entry in folder.files.entries)
        if (entry.key.startsWith(prefix) &&
            entry.key != "$prefix${SongStorage.infoFile}" &&
            !entry.key.substring(prefix.length).startsWith(".toxen/"))
          SongFileEntry(
            relPath: entry.key.substring(prefix.length),
            sizeBytes: entry.value.length,
            modified: _modified[entry.key]!,
          ),
    ];
  }

  @override
  Future<void> saveInfo(Song song) => writeInfoJson(song, song.toJson());

  @override
  Future<String> createSongFolder(String preferredName) async {
    var name = preferredName;
    for (var n = 2; _isTaken(name); n++) {
      name = "$preferredName ($n)";
    }
    _folders.add(name);
    return name;
  }

  bool _isTaken(String name) =>
      _folders.contains(name) ||
      folder.files.keys.any((path) => path.startsWith("$name/"));

  @override
  Future<void> deleteSong(Song song) async {
    final dirname = _dir(song);
    folder.files.removeWhere((path, _) => path.startsWith("$dirname/"));
    _modified.removeWhere((path, _) => path.startsWith("$dirname/"));
    _folders.remove(dirname);
    _emit(song, SongStorageAction.songDeleted);
  }

  @override
  Future<SongListing> listSongs({
    void Function(int done, int total)? onProgress,
  }) async {
    final songs = <ListedSong>[];
    for (final dirname in _folders) {
      final info = infoOf(dirname);
      if (info == null) continue;
      final prefix = "$dirname/";
      songs.add(
        ListedSong(
          folderName: dirname,
          info: info,
          repairs: const [],
          fileNames: [
            for (final path in folder.files.keys)
              if (path.startsWith(prefix) &&
                  path != "$prefix${SongStorage.infoFile}")
                path.substring(prefix.length),
          ],
        ),
      );
    }
    return SongListing(songs: songs, skipped: const []);
  }

  @override
  Future<String?> readLibraryText(String relPath) => folder.readText(relPath);

  @override
  Future<void> writeLibraryText(String relPath, String text) async {
    if (failLibraryWrites) {
      throw SongStorageException("Unable to write $relPath (test).");
    }
    await folder.writeText(relPath, text);
  }

  /// While `true`, [writeLibraryText] throws, like a read-only library.
  bool failLibraryWrites = false;

  @override
  Future<Map<String, Object?>?> readInfoJson(Song song) async {
    final bytes = folder.files[_path(song, SongStorage.infoFile)];
    if (bytes == null) return null;
    final json = jsonDecode(utf8.decode(bytes));
    return json is Map<String, Object?> ? json : null;
  }

  @override
  Future<void> writeInfoJson(Song song, Map<String, Object?> info) async {
    _folders.add(_dir(song));
    _put(_path(song, SongStorage.infoFile), utf8.encode(jsonEncode(info)));
    _emit(song, SongStorageAction.info);
  }

  @override
  Future<String> hashFile(Song song, String relPath) async {
    final bytes = folder.files[_path(song, relPath)];
    if (bytes == null) {
      throw SongStorageException("$relPath of ${song.uid} doesn't exist.");
    }
    return sha256.convert(bytes).toString();
  }

  @override
  Future<SongFileStream> openRead(Song song, String relPath) async {
    final bytes = folder.files[_path(song, relPath)];
    if (bytes == null) {
      throw SongStorageException("$relPath of ${song.uid} doesn't exist.");
    }
    return SongFileStream(
      length: bytes.length,
      open: () => Stream.value(bytes),
    );
  }

  @override
  Future<void> writeVerified(
    Song song,
    String relPath,
    Stream<List<int>> data, {
    required String sha256,
  }) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in data) {
      builder.add(chunk);
    }
    final bytes = builder.takeBytes();
    final actual = _sha(bytes);
    if (actual != sha256) {
      throw SongStorageException(
        "$relPath of ${song.uid} hashed to $actual, expected $sha256.",
      );
    }
    _folders.add(_dir(song));
    _put(_path(song, relPath), bytes);
    _emit(song, SongStorageAction.write, relPath);
  }

  @override
  Future<void> moveFile(Song song, String from, String to) async {
    final source = _path(song, from);
    final bytes = folder.files.remove(source);
    final modified = _modified.remove(source);
    if (bytes == null) {
      throw SongStorageException("$from of ${song.uid} doesn't exist.");
    }
    final target = _path(song, to);
    folder.files[target] = bytes;
    _modified[target] = modified ?? _clock();
    _emit(song, SongStorageAction.delete, from);
    _emit(song, SongStorageAction.write, to);
  }

  static String _sha(List<int> bytes) => sha256.convert(bytes).toString();
}
