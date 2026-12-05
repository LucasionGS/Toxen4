import "dart:typed_data";

/// Reads and writes files in one folder: the app data folder, a Toxen3 data
/// folder being imported, or (on web) a `localStorage` namespace.
///
/// Paths are relative to the folder with `/` separators. A path that would
/// leave the folder (`..`, absolute) throws. Domain code such as [Settings],
/// [Statistics] and [Toxen3Importer] uses this instead of `dart:io`.
///
/// A folder opened with `readOnly: true` throws a [SongStorageException] on
/// every write, which is how the Toxen3 data folder is protected during an
/// import.
abstract interface class FolderAccess {
  /// Absolute path of the folder, or a label such as `localStorage:toxen4.`
  /// on web. Shown in reports and errors.
  String get path;

  /// Whether every write throws.
  bool get isReadOnly;

  /// Whether a file exists at [relPath].
  Future<bool> exists(String relPath);

  /// The text of [relPath] as UTF-8 with a leading BOM removed, or `null`
  /// when the file doesn't exist.
  Future<String?> readText(String relPath);

  /// The bytes of [relPath], or `null` when the file doesn't exist.
  Future<Uint8List?> readBytes(String relPath);

  /// Names of the entries directly inside [relPath] (`""` = the folder
  /// itself), in no particular order. Empty when it doesn't exist.
  Future<List<FolderEntry>> list(String relPath);

  /// Replaces [relPath] with [text] atomically: a temp file next to it, then
  /// a rename. Writes to the same path run one after another (`DSK-17`).
  /// Creates missing parent folders.
  Future<void> writeText(String relPath, String text);

  /// Replaces [relPath] with [bytes] atomically, like [writeText].
  Future<void> writeBytes(String relPath, Uint8List bytes);

  /// Copies [relPath] to [targetRelPath] in the same folder, replacing it.
  /// Used to keep `settings.json.corrupt` copies.
  Future<void> copy(String relPath, String targetRelPath);

  /// Deletes the file at [relPath]. A file that doesn't exist is not an
  /// error. Throws a [SongStorageException] when the folder is read-only.
  Future<void> delete(String relPath);
}

/// One entry of [FolderAccess.list].
final class FolderEntry {
  /// Creates an entry.
  const FolderEntry(this.name, {required this.isDirectory});

  /// The entry's name, without a path.
  final String name;

  /// Whether the entry is a folder. Symlinked folders report `false` and are
  /// skipped by callers, as in Toxen3.
  final bool isDirectory;
}
