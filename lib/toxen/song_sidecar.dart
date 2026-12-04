/// Toxen4-only data of one song, kept next to `info.json`.
///
/// Toxen3 drops unknown `info.json` keys when it saves a song, so fields that
/// only Toxen4 knows live here. The file is `<song folder>/.toxen/toxen4.json`:
/// Toxen3 skips `.toxen` folders when it lists a song's files and when it
/// syncs (`DesktopController.listFilesRecursive`, `SyncApi.RESERVED_PREFIXES`),
/// so the sidecar is neither picked as media nor uploaded by Toxen3.
///
/// It is only written once a song has Toxen4-only data.
class SongSidecar {
  /// Creates an empty sidecar.
  SongSidecar();

  /// Parses `toxen4.json`.
  ///
  /// Throws a [SongValidationException] when [json] has a newer
  /// `formatVersion` than [formatVersion].
  factory SongSidecar.fromJson(Map<String, Object?> json) {
    // TODO(builder): read formatVersion and keep the other keys in [data].
    throw UnimplementedError();
  }

  /// Path of the sidecar relative to the song folder.
  static const relPath = ".toxen/toxen4.json";

  /// Version of the sidecar format this build writes.
  static const formatVersion = 1;

  /// Toxen4-only fields, keyed by name.
  final Map<String, Object?> data = {};

  /// The sidecar as JSON, including `formatVersion`.
  Map<String, Object?> toJson() => {"formatVersion": formatVersion, ...data};
}
