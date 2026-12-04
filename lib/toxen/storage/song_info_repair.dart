/// The repairs Toxen3 makes to a song's `info.json` while loading
/// (`LocalSongStorage._loadFolder`, `docs/toxen3-data.md` §2.3), applied in
/// memory. Pure: no I/O, so it is tested directly and shared by every
/// storage.
library;

/// One change [repairSongInfo] made.
enum SongInfoRepair {
  /// `info.json` was missing or unreadable and was rebuilt from the folder's
  /// files, with a new uid.
  rebuilt,

  /// `info.json` had no uid and got a new one (`B-11`: saved, so it stays).
  uidAdded,

  /// `paths` was missing or not an object.
  pathsAdded,

  /// `paths.dirname` didn't match the folder name.
  dirnameCorrected,

  /// `paths.media` was empty and the first audio file was picked.
  mediaPicked,
}

/// Repairs the parsed `info.json` of the folder [folderName] in place and
/// returns what changed.
///
/// [info] is `null` when the file is missing or isn't a JSON object; the info
/// is then rebuilt with `buildSongInfo` from [fileNames] (top-level files
/// only, in directory order) and [newUid]. [audioFiles] are every audio file
/// in the folder, recursively, in directory order, for the media pick.
/// Returns the repaired info and the repairs.
({Map<String, Object?> info, List<SongInfoRepair> repairs}) repairSongInfo(
  Map<String, Object?>? info, {
  required String folderName,
  required List<String> fileNames,
  required List<String> audioFiles,
  required String Function() newUid,
}) {
  // TODO(builder): port _loadFolder steps 1-4 plus the B-11 uid fix.
  throw UnimplementedError();
}
