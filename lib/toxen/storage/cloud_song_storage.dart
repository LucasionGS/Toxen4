// The constructor's named parameters can't be private, so the fields are
// assigned from them by hand.
// ignore_for_file: prefer_initializing_formals

import "dart:async";
import "dart:convert";
import "dart:typed_data";

import "package:crypto/crypto.dart" as crypto;
import "package:flutter/foundation.dart";

import "../audio/audio_engine.dart";
import "../platform/folder_access.dart";
import "../server/server_transport.dart";
import "../song.dart";
import "../sync/merge.dart";
import "../sync/sync_api.dart";
import "../sync/sync_state.dart";
import "../sync/sync_v2.dart";
import "../toxen_exception.dart";
import "song_info_repair.dart";
import "song_storage.dart";

/// A cloud song's audio or file being downloaded into the cache, for the
/// buffering overlay (`PB-17`).
typedef CloudDownload = ({String uid, String relPath, int received, int total});

/// [SongStorage] over the server's `/v2` API (Toxen3 `CloudSongStorage`).
///
/// Holds the songs that exist only in the cloud. Their metadata is the live
/// manifests in [SyncState] (`SyncEngine` keeps them current), so
/// [listSongs] never waits for the network. Files are read through
/// `openTrackFile`. Audio is downloaded into [cache] as
/// `<uid>/<sha256><extension>` and played from there, with the progress on
/// [downloadProgress]; there is no URL streaming. A song that is downloaded
/// is on this device too and uses the local storage instead (see
/// `StorageSelector`), so the writes here are for cloud-only songs: a file
/// or an info edit is uploaded and committed against the manifest's rev,
/// merged again on a stale base.
///
/// Must not import `SyncEngine`: it talks to [SyncApi] and keeps the
/// manifests it sees in [SyncState].
final class CloudSongStorage implements SongStorage {
  /// Creates the storage. [cache] is the folder downloads are kept in
  /// (`cache/cloud/` in app data). [state] and [saveState] default to
  /// [SyncState]; [isWeb] defaults to the build's platform and decides
  /// whether audio is handed to the engine as bytes or as a file.
  CloudSongStorage({
    required SyncApi api,
    required FolderAccess cache,
    SyncStateData Function()? state,
    void Function()? saveState,
    DateTime Function()? clock,
    bool? isWeb,
  }) : _api = api,
       _cache = cache,
       _state = state ?? (() => SyncState.data),
       _saveState = saveState ?? SyncState.save,
       _clock = clock ?? DateTime.now,
       _isWeb = isWeb ?? kIsWeb;

  /// Commit attempts for one write before a stale base is reported.
  static const maxCommitAttempts = 3;

  final SyncApi _api;
  final FolderAccess _cache;
  final SyncStateData Function() _state;
  final void Function() _saveState;
  final DateTime Function() _clock;
  final bool _isWeb;
  final _changes = StreamController<SongStorageChange>.broadcast();
  final _downloads = <String, Future<String>>{};
  final _progress = ValueNotifier<CloudDownload?>(null);

  @override
  SongStorageKind get kind => SongStorageKind.cloud;

  @override
  String? get libraryPath => null;

  @override
  bool get isReadOnly => false;

  @override
  Stream<SongStorageChange> get changes => _changes.stream;

  /// The download in progress, or `null`. The last started download wins when
  /// several run.
  ValueListenable<CloudDownload?> get downloadProgress => _progress;

  @override
  late final FolderAccess libraryFolder = const _NoLibraryFolder();

  //#region Manifests

  /// The latest live manifest of [uid], or `null` when the cloud has none
  /// (never seen, or deleted).
  TrackManifest? manifestOf(String uid) {
    final remote = _state().songs[uid]?.remote;
    return remote == null || remote.deleted ? null : remote;
  }

  /// Remembers [manifest] unless the stored one is newer.
  void _remember(TrackManifest manifest) {
    final song = _state().songs.putIfAbsent(manifest.uid, SongSyncState.new);
    final current = song.remote;
    if (current != null && current.rev > manifest.rev) return;
    song.remote = manifest;
    _saveState();
  }

  /// The info the server keeps for [info]: without the fields that stay on
  /// the device (`stripInfo`) and without `paths.dirname`, which names this
  /// device's folder.
  static SongInfo toCloudInfo(SongInfo info) {
    final stripped = stripInfo(info);
    final paths = stripped["paths"];
    if (paths is Map<String, Object?> && paths.containsKey("dirname")) {
      stripped["paths"] = {...paths}..remove("dirname");
    }
    return stripped;
  }

  /// [manifest] as an `info.json` object for the library: its `uid`, `paths`
  /// always present with `dirname` set to the uid, and the rev as the
  /// cache-busting `hash`.
  static SongInfo toSongInfo(TrackManifest manifest) {
    final info = <String, Object?>{
      ...manifest.info,
      "uid": manifest.uid,
      "hash": "r${manifest.rev}",
    };
    final paths = info["paths"];
    info["paths"] = {
      "media": null,
      "background": null,
      "subtitles": null,
      "storyboard": null,
      if (paths is Map<String, Object?>) ...paths,
      "dirname": manifest.uid,
    };
    return info;
  }

  //#endregion

  //#region Per song

  /// Always `null`: cloud songs have no path other apps could open.
  @override
  String? fileLocation(Song song, [String? relPath]) => null;

  @override
  Future<AudioSource?> audioSource(Song song, String relPath) async {
    final entry = manifestOf(song.uid)?.files[relPath];
    if (entry == null) return null;
    final cached = await _download(song.uid, relPath, entry);
    if (_isWeb) {
      final bytes = await _cache.readBytes(cached);
      if (bytes == null) return null;
      return AudioSource.bytes(relPath.split("/").last, bytes);
    }
    return AudioSource.file("${_cache.path}/$cached");
  }

  /// Downloads the video into the cache and returns its cached file. On the
  /// web, cloud-only videos aren't shown yet (`null`): the cache there has no
  /// `blob:` URL to hand to the player.
  @override
  Future<VideoSource?> videoSource(Song song, String relPath) async {
    if (_isWeb) return null;
    final entry = manifestOf(song.uid)?.files[relPath];
    if (entry == null) return null;
    final cached = await _download(song.uid, relPath, entry);
    return VideoSource("${_cache.path}/$cached");
  }

  /// Downloads [relPath] into the cache unless it is there, and returns its
  /// path in the cache. Concurrent calls for the same content share one
  /// download. Throws a [SongStorageException] when the download fails or
  /// doesn't match the manifest's hash.
  Future<String> _download(
    String uid,
    String relPath,
    ManifestFileEntry entry,
  ) {
    final dot = relPath.lastIndexOf(".");
    final extension = dot > relPath.lastIndexOf("/") && dot >= 0
        ? relPath.substring(dot)
        : "";
    final cached = "$uid/${entry.sha256}$extension";
    return _downloads.putIfAbsent(cached, () async {
      try {
        if (await _cache.exists(cached)) return cached;
        final bytes = await _fetch(uid, relPath, entry.size);
        if (bytes == null) {
          throw SongStorageException(
            "\"$relPath\" is no longer in the cloud, so it can't be played.",
          );
        }
        final actual = crypto.sha256.convert(bytes).toString();
        if (actual != entry.sha256) {
          throw SongStorageException(
            "The downloaded \"$relPath\" doesn't match what the server "
            "listed, so it wasn't kept. Try again.",
          );
        }
        await _pruneCache(uid, keep: cached);
        await _cache.writeBytes(cached, bytes);
        return cached;
      } finally {
        _progress.value = null;
        unawaited(_downloads.remove(cached));
      }
    });
  }

  /// Deletes what an older revision of [uid] left in the cache.
  Future<void> _pruneCache(String uid, {required String keep}) async {
    try {
      for (final entry in await _cache.list(uid)) {
        final path = "$uid/${entry.name}";
        if (!entry.isDirectory && path != keep) await _cache.delete(path);
      }
    } on Object {
      // A cache that can't be tidied only costs disk space
    }
  }

  /// Reads the body of [relPath] with progress, or `null` on a 404.
  Future<Uint8List?> _fetch(String uid, String relPath, int? size) async {
    final ServerResponse response;
    try {
      response = await _api.openTrackFile(uid, relPath);
    } on ServerException catch (error) {
      if (error.status == 404) return null;
      throw SongStorageException(
        "Couldn't download \"$relPath\" from the cloud: ${error.message}",
        cause: error,
      );
    }
    final total = response.contentLength ?? size ?? 0;
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in response.body) {
        builder.add(chunk);
        _progress.value = (
          uid: uid,
          relPath: relPath,
          received: builder.length,
          total: total,
        );
      }
    } on ServerException catch (error) {
      throw SongStorageException(
        "Downloading \"$relPath\" from the cloud stopped: ${error.message}",
        cause: error,
      );
    }
    return builder.takeBytes();
  }

  @override
  Future<String?> readText(Song song, String relPath) async {
    final bytes = await readBytes(song, relPath);
    return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
  }

  @override
  Future<Uint8List?> readBytes(Song song, String relPath) async {
    final entry = manifestOf(song.uid)?.files[relPath];
    if (entry == null) return null;
    return _fetch(song.uid, relPath, entry.size);
  }

  @override
  Future<void> writeFile(Song song, String relPath, SongWriteData data) async {
    _requireSyncablePath(relPath);
    final bytes = switch (data) {
      SongWriteText(:final text) => Uint8List.fromList(utf8.encode(text)),
      SongWriteBytes(:final bytes) => bytes,
      SongWriteWebFile(:final read) => await read(),
      SongWriteDiskFile() => throw const SongStorageException(
        "A file on disk can't be added to a song that is only in the cloud. "
        "Download the song first.",
      ),
    };
    final sha256 = crypto.sha256.convert(bytes).toString();
    await _upload(sha256, bytes);
    await _commit(
      song,
      (_) => _Change(
        files: {relPath: SyncFileEntry(sha256: sha256, size: bytes.length)},
      ),
    );
    _changes.add(
      SongStorageChange(song.uid, SongStorageAction.write, relPath: relPath),
    );
  }

  @override
  Future<void> deleteFile(Song song, String relPath) async {
    await _commit(song, (manifest) {
      if (manifest == null || !manifest.files.containsKey(relPath)) return null;
      return _Change(deletes: [relPath]);
    });
    _changes.add(
      SongStorageChange(song.uid, SongStorageAction.delete, relPath: relPath),
    );
  }

  @override
  Future<List<SongFileEntry>> list(Song song) async {
    final manifest = manifestOf(song.uid);
    if (manifest == null) return const [];
    return [
      for (final entry in manifest.files.entries)
        SongFileEntry(
          relPath: entry.key,
          sizeBytes: entry.value.size,
          modified: DateTime.fromMillisecondsSinceEpoch(entry.value.receivedAt),
        ),
    ];
  }

  /// Commits `song.toJson()` as the song's info. On a stale base the info is
  /// merged per field against the version this device last saw, so an edit
  /// of another field on another device is kept.
  @override
  Future<void> saveInfo(Song song) async {
    final ours = toCloudInfo(song.toJson());
    final now = _clock().millisecondsSinceEpoch;
    final seen = manifestOf(song.uid);
    await _commit(song, (current) {
      var info = ours;
      var updatedAt = now;
      if (current != null && seen != null && current.rev != seen.rev) {
        final merged = mergeInfo(
          toCloudInfo(seen.info),
          ours,
          now,
          toCloudInfo(current.info),
          current.infoUpdatedAt,
        );
        info = merged.merged;
        updatedAt = merged.infoUpdatedAt;
      }
      return _Change(info: info, infoUpdatedAt: updatedAt);
    });
    _changes.add(SongStorageChange(song.uid, SongStorageAction.info));
  }

  @override
  Future<String> createSongFolder(String preferredName) async {
    throw const SongStorageException(
      "Songs in the cloud have no folders. Add the song on this device and "
      "upload it.",
    );
  }

  /// Tombstones the track. A change another device made meanwhile doesn't
  /// stop it: the user asked for the delete.
  @override
  Future<void> deleteSong(Song song) async {
    var baseRev = manifestOf(song.uid)?.rev;
    for (var attempt = 0; attempt < maxCommitAttempts; attempt++) {
      final result = await _call(
        () => _api.deleteTrack(song.uid, baseRev: baseRev),
      );
      switch (result) {
        case SyncOk(:final value):
          final previous = _state().songs[song.uid]?.remote;
          if (previous != null) {
            _remember(
              TrackManifest(
                uid: previous.uid,
                rev: value.rev,
                info: previous.info,
                infoUpdatedAt: previous.infoUpdatedAt,
                files: const {},
                deleted: true,
                deletedAt: _clock().millisecondsSinceEpoch,
              ),
            );
          }
          _changes.add(
            SongStorageChange(song.uid, SongStorageAction.songDeleted),
          );
          return;
        case SyncRefused(:final refusal):
          if (refusal is! StaleBaseRefusal<TrackManifest>) {
            throw SongStorageException(refusal.message);
          }
          final current = refusal.current;
          if (current == null || current.deleted) return;
          _remember(current);
          baseRev = current.rev;
      }
    }
    throw SongStorageException(
      "Deleting \"${song.displayName}\" from the cloud kept conflicting with "
      "changes from another device. Try again.",
    );
  }

  //#endregion

  //#region Library

  /// The live tracks of the cloud as [SyncState] holds them: nothing is
  /// requested. Each song's folder is its uid.
  @override
  Future<SongListing> listSongs({
    void Function(int done, int total)? onProgress,
  }) async {
    final manifests = [
      for (final song in _state().songs.values)
        if (song.remote != null && !song.remote!.deleted) song.remote!,
    ];
    final songs = [
      for (final manifest in manifests)
        ListedSong(
          folderName: manifest.uid,
          info: toSongInfo(manifest),
          repairs: const <SongInfoRepair>[],
          fileNames: manifest.files.keys.toList(),
        ),
    ];
    onProgress?.call(songs.length, songs.length);
    return SongListing(songs: songs, skipped: const []);
  }

  @override
  Future<String?> readLibraryText(String relPath) async => null;

  @override
  Future<void> writeLibraryText(String relPath, String text) async {
    throw const SongStorageException(
      "The cloud has no library files. Library files live on this device.",
    );
  }

  //#endregion

  //#region Commits

  /// Commits what [build] makes from the song's current manifest, building it
  /// again from the server's manifest on a stale base. [build] returns
  /// `null` when there is nothing to commit.
  Future<void> _commit(
    Song song,
    _Change? Function(TrackManifest? manifest) build,
  ) async {
    var manifest = manifestOf(song.uid);
    for (var attempt = 0; attempt < maxCommitAttempts; attempt++) {
      final change = build(manifest);
      if (change == null) return;
      final request = CommitRequest(
        baseRev: manifest?.rev,
        info: change.info,
        infoUpdatedAt: change.infoUpdatedAt,
        files: change.files,
        deletes: change.deletes,
      );
      final result = await _call(() => _api.commit(song.uid, request));
      switch (result) {
        case SyncOk(:final value):
          _remember(value.manifest);
          return;
        case SyncRefused(:final refusal):
          switch (refusal) {
            case StaleBaseRefusal<TrackManifest>(:final current):
              if (current != null) _remember(current);
              manifest = current == null || current.deleted ? null : current;
            case QuotaRefusal():
              throw SongStorageException(
                "Your cloud storage is full "
                "(${_formatBytes(refusal.storageUsed)} of "
                "${_formatBytes(refusal.storageQuota)}). Free up space or "
                "upgrade to save this change.",
              );
            case MissingBlobsRefusal():
              throw const SongStorageException(
                "The server lost an uploaded file before it was saved. Try "
                "again.",
              );
            default:
              throw SongStorageException(refusal.message);
          }
      }
    }
    throw SongStorageException(
      "Saving \"${song.displayName}\" kept conflicting with changes from "
      "another device. Try again.",
    );
  }

  /// Uploads [bytes] under [sha256] unless the server already has them.
  Future<void> _upload(String sha256, Uint8List bytes) async {
    if (await _call(() => _api.headBlob(sha256)) != null) return;
    final result = await _call(
      () => _api.putBlob(
        sha256,
        ServerStreamBody(() => Stream.value(bytes), length: bytes.length),
      ),
    );
    if (result case SyncRefused(:final refusal)) {
      if (refusal is QuotaRefusal) {
        throw SongStorageException(
          "Your cloud storage is full "
          "(${_formatBytes(refusal.storageUsed)} of "
          "${_formatBytes(refusal.storageQuota)}). Free up space or upgrade "
          "to upload this file.",
        );
      }
      throw SongStorageException(
        "Uploading the file failed: ${refusal.message}",
      );
    }
  }

  /// Runs an API call, turning a [ServerException] into a
  /// [SongStorageException] a caller can show.
  Future<T> _call<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ServerException catch (error) {
      throw SongStorageException(
        "Couldn't reach the cloud: ${error.message}",
        cause: error,
      );
    }
  }

  void _requireSyncablePath(String relPath) {
    final lower = relPath.toLowerCase();
    final segments = relPath.split("/");
    final isUnsafe =
        relPath.isEmpty ||
        relPath.length > SyncV2.pathMaxLength ||
        relPath.contains("\\") ||
        segments.any(
          (segment) =>
              segment.isEmpty ||
              segment == "." ||
              segment == ".." ||
              segment == "__proto__" ||
              segment == "constructor" ||
              segment == "prototype",
        ) ||
        SyncV2.reservedPaths.contains(lower) ||
        SyncV2.reservedPrefixes.any(lower.startsWith);
    if (!isUnsafe) return;
    throw SongStorageException(
      "\"$relPath\" can't be stored in the cloud. Use a relative path with "
      "\"/\" separators, at most ${SyncV2.pathMaxLength} characters.",
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes >= 1 << 30) return "${(bytes / (1 << 30)).toStringAsFixed(1)} GB";
    if (bytes >= 1 << 20) return "${(bytes / (1 << 20)).toStringAsFixed(1)} MB";
    return "${(bytes / 1024).round()} KB";
  }

  //#endregion
}

/// What one commit changes.
final class _Change {
  const _Change({this.info, this.infoUpdatedAt, this.files, this.deletes});

  final SongInfo? info;
  final int? infoUpdatedAt;
  final SyncFileMap? files;
  final List<String>? deletes;
}

/// The library folder of a storage that has none: every read is empty and
/// every write throws.
final class _NoLibraryFolder implements FolderAccess {
  const _NoLibraryFolder();

  @override
  String get path => "";

  @override
  bool get isReadOnly => true;

  @override
  Future<bool> exists(String relPath) async => false;

  @override
  Future<String?> readText(String relPath) async => null;

  @override
  Future<Uint8List?> readBytes(String relPath) async => null;

  @override
  Future<List<FolderEntry>> list(String relPath) async => const [];

  Never _fail() => throw const SongStorageException(
    "The cloud has no library folder. Library files live on this device.",
  );

  @override
  Future<void> writeText(String relPath, String text) async => _fail();

  @override
  Future<void> writeBytes(String relPath, Uint8List bytes) async => _fail();

  @override
  Future<void> copy(String relPath, String targetRelPath) async => _fail();

  @override
  Future<void> delete(String relPath) async => _fail();
}
