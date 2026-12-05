import "dart:convert";
import "dart:typed_data";

import "package:archive/archive.dart";

import "../media_formats.dart";
import "../song.dart";
import "../storage/song_info_builder.dart";
import "../storage/song_info_repair.dart";
import "../storage/song_storage.dart";
import "../storage/utf8_text.dart";
import "../toxen_exception.dart";
import "archive_paths.dart";

/// A song package (`.txz`, `IMP-05`, `IMP-06`): a zip of a song's folder with
/// its `info.json` (Toxen3 `exportSongPackage` and `importTxzPackage`).
///
/// Works on bytes and a [SongStorage], so it never touches the file system
/// itself. A package is held in memory while it is built or read, which
/// limits how big a song can be packaged.
abstract final class TxzPackage {
  /// The file extension of a song package, with the dot.
  static const fileExtension = ".txz";

  /// The most uncompressed data a package may declare: 4 GB.
  static const maxUncompressedBytes = 4 * 1024 * 1024 * 1024;

  /// The most entries a package may hold.
  static const maxEntries = 20000;

  /// Folders the package reader leaves out: Toxen4's own data of the song it
  /// was exported from (`SongSidecar`), which doesn't belong to the new song.
  static const _skippedFolder = ".toxen/";

  /// Packs [song]'s `info.json` and every file of its folder into a package.
  ///
  /// Media and images are stored without compression, because they are
  /// compressed already. Throws a [SongStorageException] when a file can't be
  /// read.
  static Future<Uint8List> export(Song song, SongStorage storage) async {
    final archive = Archive();
    final info =
        await storage.readBytes(song, SongStorage.infoFile) ??
        Uint8List.fromList(utf8.encode(jsonEncode(song.toJson())));
    archive.add(ArchiveFile.bytes(SongStorage.infoFile, info));
    for (final entry in await storage.list(song)) {
      final bytes = await storage.readBytes(song, entry.relPath);
      if (bytes == null) continue; // Deleted while the package was built
      archive.add(
        _isCompressed(entry.relPath)
            ? ArchiveFile.noCompress(entry.relPath, bytes.length, bytes)
            : ArchiveFile.bytes(entry.relPath, bytes),
      );
    }
    return ZipEncoder().encodeBytes(archive);
  }

  /// Extracts the package [bytes] as a new song into [storage] and returns
  /// it, already saved.
  ///
  /// The song gets a new uid that isn't in [takenUids] and a fresh hash, and
  /// its folder is named after the package's artist and title (or
  /// [packageName] without its extension), with ` (n)` added on a clash. A
  /// package without an `info.json`, or with one that can't be read, gets an
  /// info built from its files. The `playlistSettings` of the package are
  /// dropped, since they name playlists of another library.
  ///
  /// Throws an [ImportException] when [bytes] isn't a package or an entry
  /// would be extracted outside the song's folder (zip-slip); nothing is
  /// written in that case. A failure while writing removes the new folder.
  static Future<Song> import(
    Uint8List bytes, {
    required String packageName,
    required SongStorage storage,
    required Set<String> takenUids,
  }) async {
    final entries = _readEntries(bytes, packageName);
    final infoEntry = _findInfo(entries);
    final root = infoEntry == null
        ? _commonFolder(entries)
        : _parentOf(infoEntry.path);
    final files = <_Entry>[
      for (final entry in entries)
        if (!identical(entry, infoEntry))
          if (_relativeTo(entry, root) case final relative?)
            if (!relative.path.startsWith(_skippedFolder)) relative,
    ];
    if (files.isEmpty) {
      throw ImportException(
        "$packageName holds no song files. Choose a package that was "
        "exported from Toxen.",
      );
    }

    final info = infoEntry == null ? null : _parseInfo(infoEntry.file);
    final folder = await storage.createSongFolder(
      sanitizeFileName(_preferredFolderName(info, packageName)),
    );
    final uid = Song.generateUid(taken: takenUids);
    final draft = Song(
      uid: uid,
      paths: SongPaths(dirname: folder),
    );
    try {
      for (final entry in files) {
        await storage.writeFile(
          draft,
          entry.path,
          SongWriteData.bytes(entry.file.readBytes() ?? Uint8List(0)),
        );
      }
      final repaired = repairSongInfo(
        info == null ? null : (info..["uid"] = uid),
        folderName: folder,
        fileNames: [
          for (final entry in files)
            if (!entry.path.contains("/")) entry.path,
        ],
        audioFiles: [
          for (final entry in files)
            if (MediaKind.of(entry.path) == MediaKind.audio) entry.path,
        ],
        newUid: () => uid,
      ).info..remove("playlistSettings");
      final song = Song.fromJson(repaired)..storage = storage;
      await storage.saveInfo(song);
      return song;
    } on Object {
      await storage.deleteSong(draft).catchError((Object _) {});
      rethrow;
    }
  }

  /// Decodes [bytes] and checks every entry name before any is used.
  static List<_Entry> _readEntries(Uint8List bytes, String packageName) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, throwOnError: true);
    } on Object catch (error) {
      throw ImportException(
        "$packageName isn't a song package Toxen can read ($error). Choose a "
        "package that was exported from Toxen.",
        cause: error,
      );
    }
    checkArchiveSize(
      archive,
      maxBytes: maxUncompressedBytes,
      maxEntries: maxEntries,
      what: "a song package",
    );
    final entries = <_Entry>[];
    for (final file in archive) {
      final path = safeArchivePath(file.name);
      if (path == null || !file.isFile) continue;
      entries.add(_Entry(path, file));
    }
    return entries;
  }

  /// The `info.json` closest to the top of the package, found by name
  /// anywhere in it as Toxen3 does.
  static _Entry? _findInfo(List<_Entry> entries) {
    _Entry? found;
    for (final entry in entries) {
      if (entry.path.split("/").last != SongStorage.infoFile) continue;
      if (found == null || entry.depth < found.depth) found = entry;
    }
    return found;
  }

  /// The folder every entry is inside of when the package was made by
  /// zipping the song folder itself, else `""`.
  static String _commonFolder(List<_Entry> entries) {
    if (entries.isEmpty || entries.any((entry) => entry.depth < 2)) return "";
    final first = entries.first.path.split("/").first;
    final isShared = entries.every((entry) => entry.path.startsWith("$first/"));
    return isShared ? first : "";
  }

  static String _parentOf(String path) {
    final slash = path.lastIndexOf("/");
    return slash < 0 ? "" : path.substring(0, slash);
  }

  /// [entry] with [root] removed from its path, or `null` when it is outside
  /// of [root].
  static _Entry? _relativeTo(_Entry entry, String root) {
    if (root.isEmpty) return entry;
    final prefix = "$root/";
    if (!entry.path.startsWith(prefix)) return null;
    return _Entry(entry.path.substring(prefix.length), entry.file);
  }

  static Map<String, Object?>? _parseInfo(ArchiveFile file) {
    try {
      final decoded = jsonDecode(
        decodeUtf8WithoutBom(file.readBytes() ?? Uint8List(0)),
      );
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static String _preferredFolderName(
    Map<String, Object?>? info,
    String packageName,
  ) {
    final artist = info?["artist"];
    final title = info?["title"];
    if (title is String && title.trim().isNotEmpty) {
      return artist is String && artist.trim().isNotEmpty
          ? "${artist.trim()} - ${title.trim()}"
          : title.trim();
    }
    final extension = extensionOf(packageName);
    return packageName.substring(0, packageName.length - extension.length);
  }

  static bool _isCompressed(String path) => switch (MediaKind.of(path)) {
    MediaKind.audio || MediaKind.video || MediaKind.image => true,
    _ => false,
  };
}

/// One file of a package: its safe relative path and the archive's entry.
final class _Entry {
  const _Entry(this.path, this.file);

  final String path;
  final ArchiveFile file;

  int get depth => path.split("/").length;
}
