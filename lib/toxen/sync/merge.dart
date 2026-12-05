/// Three-way merge of one song (Toxen3 `Merge.ts`, `SYNC-09`): base B (last
/// synced), local L, remote R.
///
/// Pure: no I/O and nothing time-dependent except the `now` passed in, so
/// `test/toxen/sync/merge_test.dart` runs Toxen3's whole table. Port it
/// rule for rule; Toxen3 and Toxen4 must reach the same plan for the same
/// input, or two devices fight over a song.
///
/// Files, per path:
/// | B -> L   | B -> R            | Result |
/// |----------|-------------------|--------|
/// | same     | same              | nothing |
/// | changed  | same              | push L |
/// | same     | changed           | pull R |
/// | changed  | changed, L = R    | base only |
/// | changed  | changed, L != R   | conflict: newest wins (local mtime vs remote receivedAt, ties to the larger hash), loser kept as `conflictCopyPath` on both sides |
/// | deleted  | same              | push delete |
/// | same     | deleted           | delete local |
/// | deleted  | changed (or the reverse) | the modification wins |
/// | new      | new, different    | conflict (same rule) |
///
/// Info: per field against the base; one side changed takes that side;
/// both changed takes the newer `infoUpdatedAt` (ties: larger
/// `canonicalJson`) and records a conflict. [deepMergeFields] merge one key
/// deeper. [ignoredInfoFields] are never merged.
library;

import "merge_types.dart";
import "sync_v2.dart";

export "merge_types.dart";

/// Info fields merged per sub-key.
const deepMergeFields = {"playlistSettings", "visualizerStyleOptions"};

/// Info fields never merged or pushed.
const ignoredInfoFields = {"files", "hash"};

/// Text between a file's name and the stamp of its conflict copy.
const conflictMarker = ".conflict-";

/// Longest relative path the server accepts.
const pathMaxLength = SyncV2.pathMaxLength;

/// Unreviewed conflicts are dropped after this.
const conflictTtl = Duration(days: 30);

/// Extensions (lower case, with the dot) shown as a line diff.
const textExtensions = {
  ".srt",
  ".vtt",
  ".lrc",
  ".tst",
  ".ass",
  ".ssa",
  ".tsb",
  ".yaml",
  ".yml",
  ".json",
  ".txt",
  ".md",
};

/// Extensions shown as thumbnails.
const imageExtensions = {
  ".jpg",
  ".jpeg",
  ".jfif",
  ".png",
  ".gif",
  ".webp",
  ".avif",
  ".bmp",
  ".svg",
};

/// Extensions shown with a preview player (Toxen3's list, not
/// `media_formats.dart`, so both apps classify alike).
const mediaExtensions = {
  // Audio
  ".mp3", ".flac", ".ogg", ".wav", ".aac", ".m4a", ".opus", ".wma", ".aiff",
  ".aif", ".ape", ".mka", ".wv", ".tta", ".ac3", ".dts", ".mpc", ".amr",
  ".gsm", ".ra", ".au", ".snd",
  // Video
  ".mp4", ".webm", ".mov", ".mkv", ".avi", ".wmv", ".flv", ".ts", ".m2ts",
  ".mts", ".vob",
};

/// Merges file sets per the table. [base] `null` = first sync, merged
/// against an empty base.
FilesMergeResult mergeFiles(
  BaseFiles? base,
  FileVersions local,
  FileVersions remote,
  DateTime now,
) {
  // TODO(builder): port Merge.mergeFiles (decide, pickNewer, copies).
  throw UnimplementedError();
}

/// The name of a conflict copy of [path]: `<stem>.conflict-YYYYMMDD-HHmm`
/// + extension, `-2`, `-3`… when [taken] has it (case-insensitive), cut to
/// [pathMaxLength]. The stamp uses [now]'s own zone.
///
/// Examples: `subtitles.srt` -> `subtitles.conflict-20261107-1432.srt`,
/// `.background` -> `.background.conflict-20261107-1432`.
String conflictCopyPath(String path, DateTime now, Set<String> taken) {
  // TODO(builder): port Merge.conflictCopyPath, splitPath, formatStamp.
  throw UnimplementedError();
}

/// How the conflict view shows [path].
ConflictFileKind conflictFileKind(String path) {
  // TODO(builder): port Merge.fileKind.
  throw UnimplementedError();
}

/// A server manifest as merge input (`receivedAt` as `mtimeMs`). A
/// tombstone has no files.
FileVersions remoteVersions(TrackManifest manifest) {
  // TODO(builder): port Merge.remoteVersions.
  throw UnimplementedError();
}

/// Merges info per field. [base] `null` = first sync.
InfoMergeResult mergeInfo(
  SongInfo? base,
  SongInfo local,
  int localUpdatedAt,
  SongInfo remote,
  int remoteUpdatedAt,
) {
  // TODO(builder): port Merge.mergeInfo / mergeRecord / mergeSlot; "missing"
  // is containsKey, never null.
  throw UnimplementedError();
}

/// A copy of [info] without [ignoredInfoFields].
SongInfo stripInfo(SongInfo info) {
  // TODO(builder): port Merge.stripInfo.
  throw UnimplementedError();
}

/// Plans a whole song, including the song-level cases (see [SongOutcome]).
SyncPlan planSong(PlanInput input) {
  // TODO(builder): port Merge.planSong, hasChangedSince, buildConflictRecord.
  throw UnimplementedError();
}

/// The commit for [plan], or `null` when there's nothing to commit
/// ([SongOutcome.tombstone] uses a delete instead).
CommitRequest? toCommitRequest(SyncPlan plan) {
  // TODO(builder): port Merge.toCommitRequest.
  throw UnimplementedError();
}
