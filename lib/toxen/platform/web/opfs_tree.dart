import "dart:typed_data";

import "../../toxen_exception.dart";
import "../../video/video_source.dart";

/// A tree of folders and files that the web storage works on: a folder in
/// the origin private file system ([OpfsDirectoryTree]), or memory where
/// OPFS can't be used ([OpfsMemoryTree]).
///
/// Paths are lists of segments from the tree's root, already checked by
/// [splitRelPath]. Reads of missing files return `null` and listings of
/// missing folders are empty; only real failures throw, always as a
/// [SongStorageException].
abstract interface class OpfsTree {
  /// A label for reports and errors, such as `opfs:library`.
  String get label;

  /// The bytes of the file at [path], or `null` when there is no file there.
  Future<Uint8List?> readBytes(List<String> path);

  /// A `blob:` URL of the file at [path] for the video player (`PB-16`),
  /// or `null` when there is no file there or this tree can't make one.
  Future<VideoSource?> videoSource(List<String> path);

  /// Whether a file (not a folder) exists at [path].
  Future<bool> isFile(List<String> path);

  /// Whether a folder exists at [path]. The root (`[]`) exists once anything
  /// was written, and always in OPFS.
  Future<bool> isDirectory(List<String> path);

  /// The entries directly inside the folder at [path], in no particular
  /// order. Empty when the folder doesn't exist. With [withStats], files
  /// carry their size and modification time.
  Future<List<OpfsEntry>> list(List<String> path, {bool withStats = false});

  /// Replaces the file at [path] with [bytes] atomically: a reader sees the
  /// old content or the new, never a mix. Writes to the same path run one
  /// after another in call order (`DSK-17`).
  ///
  /// Missing parent folders are created unless [createParents] is false, in
  /// which case a missing parent throws a [SongStorageException]. The first
  /// [existingParents] folders of [path] are never created: when one is
  /// missing (a song folder deleted meanwhile), the write throws instead.
  Future<void> writeBytes(
    List<String> path,
    Uint8List bytes, {
    bool createParents = true,
    int existingParents = 0,
  });

  /// Replaces the file at [path] with the browser `Blob` (or `File`) [blob]
  /// like [writeBytes], streaming it in without reading it into memory where
  /// the tree can. Trees that can't take a `Blob` (memory) write the bytes
  /// [readBytes] returns.
  Future<void> writeBlob(
    List<String> path,
    Object blob, {
    required Future<Uint8List> Function() readBytes,
    bool createParents = true,
    int existingParents = 0,
  });

  /// Creates the folder at [path] and its parents. Returns `false` when a
  /// folder was already there, so of two callers creating the same folder
  /// only one sees `true`.
  ///
  /// Throws a [SongStorageException] when a file has that name.
  Future<bool> createDirectory(List<String> path);

  /// Deletes the file or folder at [path]; a folder only with [recursive].
  /// Something missing is not an error. A recursive delete waits for the
  /// pending writes inside the folder, and writes started meanwhile wait for
  /// it.
  Future<void> delete(List<String> path, {bool recursive = false});
}

/// One entry of [OpfsTree.list].
final class OpfsEntry {
  /// Creates an entry.
  const OpfsEntry(
    this.name, {
    required this.isDirectory,
    this.sizeBytes = 0,
    this.modified,
  });

  /// The entry's name, without a path.
  final String name;

  /// Whether the entry is a folder.
  final bool isDirectory;

  /// File size, `0` for folders and when not asked for.
  final int sizeBytes;

  /// Last modification time, `null` for folders and when not asked for.
  final DateTime? modified;
}

/// Splits [relPath] into path segments for an [OpfsTree], dropping empty and
/// `.` segments and accepting `\` as a separator.
///
/// Throws a [SongStorageException] naming [where] when the path is absolute,
/// leaves the folder (`..`), or is empty and [allowRoot] is false.
List<String> splitRelPath(
  String relPath,
  String where, {
  bool allowRoot = false,
}) {
  if (relPath.startsWith("/") || relPath.startsWith("\\")) {
    throw SongStorageException(
      "The path \"$relPath\" is absolute. Use a path relative to $where.",
    );
  }
  final segments = <String>[];
  for (final segment in relPath.replaceAll("\\", "/").split("/")) {
    if (segment.isEmpty || segment == ".") continue;
    if (segment == "..") {
      throw SongStorageException(
        "The path \"$relPath\" leaves $where. Use a path inside it.",
      );
    }
    segments.add(segment);
  }
  if (segments.isEmpty && !allowRoot) {
    throw SongStorageException("The path is empty. Name a file in $where.");
  }
  return segments;
}

/// [OpfsTree] kept in memory: the fallback when the browser has no usable
/// OPFS (Firefox private windows, insecure origins), and the tree pure tests
/// run [OpfsSongStorage] on. Behaves like OPFS: folders exist on their own,
/// and writing a file into a missing folder creates it.
final class OpfsMemoryTree implements OpfsTree {
  /// Creates an empty tree labelled [label].
  OpfsMemoryTree({this.label = "memory:", this.videoFromBytes});

  @override
  final String label;

  /// Makes a video source of a file's bytes (a `blob:` URL), set by the web
  /// storage; null = [videoSource] always returns `null`.
  final VideoSource Function(Uint8List bytes, String name)? videoFromBytes;

  // Keys are segments joined with "/"; "" is the root
  final _directories = <String>{""};
  final _files = <String, _MemoryFile>{};

  @override
  Future<Uint8List?> readBytes(List<String> path) async {
    final file = _files[path.join("/")];
    return file == null ? null : Uint8List.fromList(file.bytes);
  }

  @override
  Future<VideoSource?> videoSource(List<String> path) async {
    final file = _files[path.join("/")];
    final factory = videoFromBytes;
    if (file == null || factory == null || path.isEmpty) return null;
    return factory(file.bytes, path.last);
  }

  @override
  Future<bool> isFile(List<String> path) async =>
      _files.containsKey(path.join("/"));

  @override
  Future<bool> isDirectory(List<String> path) async =>
      _directories.contains(path.join("/"));

  @override
  Future<List<OpfsEntry>> list(
    List<String> path, {
    bool withStats = false,
  }) async {
    final folder = path.join("/");
    if (!_directories.contains(folder)) return const [];
    final prefix = folder.isEmpty ? "" : "$folder/";
    bool isChild(String key) =>
        key.length > prefix.length &&
        key.startsWith(prefix) &&
        !key.substring(prefix.length).contains("/");
    return [
      for (final key in _directories)
        if (isChild(key))
          OpfsEntry(key.substring(prefix.length), isDirectory: true),
      for (final entry in _files.entries)
        if (isChild(entry.key))
          OpfsEntry(
            entry.key.substring(prefix.length),
            isDirectory: false,
            sizeBytes: withStats ? entry.value.bytes.length : 0,
            modified: withStats ? entry.value.modified : null,
          ),
    ];
  }

  @override
  Future<void> writeBytes(
    List<String> path,
    Uint8List bytes, {
    bool createParents = true,
    int existingParents = 0,
  }) async {
    final key = path.join("/");
    final parent = path.sublist(0, path.length - 1);
    if (_directories.contains(key)) {
      throw SongStorageException(
        "Couldn't write \"$key\" in $label: a folder has that name.",
      );
    }
    final kept = path.sublist(0, existingParents.clamp(0, parent.length));
    if (!_directories.contains(kept.join("/"))) {
      throw SongStorageException(
        "Couldn't write \"$key\" in $label: its folder doesn't exist.",
      );
    }
    if (!_directories.contains(parent.join("/"))) {
      if (!createParents) {
        throw SongStorageException(
          "Couldn't write \"$key\" in $label: its folder doesn't exist.",
        );
      }
      _addDirectories(parent);
    }
    _files[key] = _MemoryFile(Uint8List.fromList(bytes), DateTime.now());
  }

  @override
  Future<void> writeBlob(
    List<String> path,
    Object blob, {
    required Future<Uint8List> Function() readBytes,
    bool createParents = true,
    int existingParents = 0,
  }) async => writeBytes(
    path,
    await readBytes(),
    createParents: createParents,
    existingParents: existingParents,
  );

  @override
  Future<bool> createDirectory(List<String> path) async {
    final key = path.join("/");
    if (_files.containsKey(key)) {
      throw SongStorageException(
        "Couldn't create the folder \"$key\" in $label: a file has that name.",
      );
    }
    if (_directories.contains(key)) return false;
    _addDirectories(path);
    return true;
  }

  @override
  Future<void> delete(List<String> path, {bool recursive = false}) async {
    final key = path.join("/");
    if (_files.remove(key) != null) return;
    if (!_directories.contains(key) || key.isEmpty) return;
    final prefix = "$key/";
    final hasChildren =
        _files.keys.any((name) => name.startsWith(prefix)) ||
        _directories.any((name) => name.startsWith(prefix));
    if (hasChildren && !recursive) {
      throw SongStorageException(
        "Couldn't delete the folder \"$key\" in $label: it isn't empty.",
      );
    }
    _files.removeWhere((name, _) => name.startsWith(prefix));
    _directories.removeWhere((name) => name == key || name.startsWith(prefix));
  }

  void _addDirectories(List<String> path) {
    for (var i = 1; i <= path.length; i++) {
      final key = path.sublist(0, i).join("/");
      if (_files.containsKey(key)) {
        throw SongStorageException(
          "Couldn't create the folder \"$key\" in $label: a file has that "
          "name.",
        );
      }
      _directories.add(key);
    }
  }
}

class _MemoryFile {
  const _MemoryFile(this.bytes, this.modified);

  final Uint8List bytes;
  final DateTime modified;
}
