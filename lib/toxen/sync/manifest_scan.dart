/// The file side of a merge (Toxen3 `Manifest.ts`): scanning a song folder
/// through a [SyncableSongStorage], with hashes reused while size and
/// modification time match the cache.
library;

import "../song.dart";
import "../storage/syncable_song_storage.dart";
import "merge.dart";
import "sync_state_types.dart";
import "sync_v2.dart";

/// Suffixes of temp files that are never synced (downloads in progress and
/// atomic writes).
const tempSuffixes = [".toxen-part", ".tmp"];

/// Files hashed at the same time by [scanLocal].
const hashConcurrency = 2;

// Example: `subtitles.srt.tmp-k3j9x0a2`, the temp name of an atomic write
final _atomicTempPattern = RegExp(r"\.tmp-[a-z0-9]+$", caseSensitive: false);

const _forbiddenSegments = {
  "",
  ".",
  "..",
  "__proto__",
  "constructor",
  "prototype",
};

/// Whether [relPath] takes part in sync: valid per the v2 path rules, not
/// reserved (`info.json`, `.toxen/`), not a temp file.
bool isSyncablePath(String relPath) {
  if (relPath.isEmpty || relPath.length > SyncV2.pathMaxLength) return false;
  if (relPath.contains("\\") || relPath.contains("\u0000")) return false;
  if (relPath.split("/").any(_forbiddenSegments.contains)) return false;
  final lower = relPath.toLowerCase();
  if (SyncV2.reservedPaths.contains(lower)) return false;
  if (SyncV2.reservedPrefixes.any(lower.startsWith)) return false;
  if (tempSuffixes.any(lower.endsWith)) return false;
  return !_atomicTempPattern.hasMatch(relPath);
}

/// [info] as the server keeps it: without `files`, `hash` and
/// `paths.dirname`, which names this device's folder (Toxen3
/// `CloudSongStorage.toCloudInfo`).
SongInfo toCloudInfo(Map<String, Object?> info) {
  final stripped = stripInfo(info);
  final paths = stripped["paths"];
  if (paths is Map && paths.containsKey("dirname")) {
    stripped["paths"] = {
      for (final entry in paths.entries)
        if (entry.key != "dirname") "${entry.key}": entry.value,
    };
  }
  return stripped;
}

/// What [scanLocal] found.
final class ScanResult {
  /// Creates a result.
  const ScanResult({
    required this.files,
    required this.hashCache,
    required this.hashed,
  });

  /// The syncable files by path.
  final FileVersions files;

  /// The cache to store back into `SongSyncState.hashCache`, without the
  /// entries of vanished files.
  final Map<String, HashCacheEntry> hashCache;

  /// How many files had to be hashed again.
  final int hashed;
}

/// Scans the folder of [song]. Files whose size and modification time
/// match [hashCache] reuse the cached hash; the others are hashed (streamed
/// by the storage, [hashConcurrency] at a time). Skips `info.json`, reserved
/// paths and temp files.
///
/// Throws a `SongStorageException` when the folder can't be listed or a
/// file can't be hashed.
Future<ScanResult> scanLocal(
  SyncableSongStorage storage,
  Song song,
  Map<String, HashCacheEntry> hashCache,
) async {
  final entries = [
    for (final entry in await storage.list(song))
      if (isSyncablePath(entry.relPath)) entry,
  ];
  final files = <String, FileVersion>{};
  final cache = <String, HashCacheEntry>{};
  final toHash = <({String relPath, int size, int mtimeMs})>[];

  for (final entry in entries) {
    final mtimeMs = entry.modified.millisecondsSinceEpoch;
    final cached = hashCache[entry.relPath];
    if (cached != null &&
        cached.size == entry.sizeBytes &&
        cached.mtimeMs == mtimeMs) {
      files[entry.relPath] = FileVersion(
        sha256: cached.sha256,
        size: cached.size,
        mtimeMs: cached.mtimeMs,
      );
      cache[entry.relPath] = cached;
    } else {
      toHash.add((
        relPath: entry.relPath,
        size: entry.sizeBytes,
        mtimeMs: mtimeMs,
      ));
    }
  }

  var next = 0;
  Future<void> worker() async {
    while (next < toHash.length) {
      final file = toHash[next++];
      final sha = await storage.hashFile(song, file.relPath);
      files[file.relPath] = FileVersion(
        sha256: sha,
        size: file.size,
        mtimeMs: file.mtimeMs,
      );
      cache[file.relPath] = HashCacheEntry(
        size: file.size,
        mtimeMs: file.mtimeMs,
        sha256: sha,
      );
    }
  }

  final workers = toHash.length < hashConcurrency
      ? toHash.length
      : hashConcurrency;
  await Future.wait([for (var i = 0; i < workers; i++) worker()]);
  return ScanResult(files: files, hashCache: cache, hashed: toHash.length);
}

/// A quick check without hashing: did a file's size or modification time
/// change, or a file appear or vanish, since [hashCache]? Finds songs that
/// changed while the app was closed. A folder that can't be listed counts
/// as changed.
Future<bool> hasLocalChanges(
  SyncableSongStorage storage,
  Song song,
  Map<String, HashCacheEntry> hashCache,
) async {
  final List<String> paths;
  final Map<String, ({int size, int mtimeMs})> stats;
  try {
    final entries = [
      for (final entry in await storage.list(song))
        if (isSyncablePath(entry.relPath)) entry,
    ];
    paths = [for (final entry in entries) entry.relPath];
    stats = {
      for (final entry in entries)
        entry.relPath: (
          size: entry.sizeBytes,
          mtimeMs: entry.modified.millisecondsSinceEpoch,
        ),
    };
  } catch (_) {
    return true;
  }
  if (paths.length != hashCache.length) return true;
  for (final path in paths) {
    final cached = hashCache[path];
    final stat = stats[path]!;
    if (cached == null ||
        cached.size != stat.size ||
        cached.mtimeMs != stat.mtimeMs) {
      return true;
    }
  }
  return false;
}
