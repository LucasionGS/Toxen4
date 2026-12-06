import "dart:async";
import "dart:collection";

import "package:flutter/foundation.dart";

import "change_signal.dart";
import "import/txz_package.dart";
import "library_index.dart";
import "media_formats.dart";
import "platform/picked_file.dart";
import "playlist_settings_keys.dart";
import "playlists.dart";
import "result.dart";
import "song.dart";
import "storage/song_info_builder.dart";
import "storage/song_storage.dart";
import "toxen_exception.dart";

/// The loaded songs of the library (Toxen3 `SongLibrary`).
///
/// Static manager: [load] runs at startup from `bootstrap.dart` and again
/// when the library folder changes. Loading lists the storage, builds the uid
/// index (duplicate uids get new ones), loads [Playlists], moves Toxen3's
/// name-keyed playlist settings to playlist ids, and saves every song whose
/// info was repaired (`B-08`, `B-11`). Songs without media are kept and
/// flagged (`LIB-06`, `docs/PLAN.md` §6.2). Loads run one at a time.
///
/// A library opened read-only (Toxen3's library before the Toxen3 import is
/// applied or skipped, see `Toxen3ImportGate`) is never written: repairs stay
/// in memory and [saveSong] keeps changes in memory only.
///
/// Never shows UI: problems go out on [events], and the UI notifies
/// (`NTF-07`).
abstract final class SongLibrary {
  /// Typed events. Subscribe with `SongLibrary.events.loaded.listen(...)`.
  static final events = SongLibraryEvents._();

  /// How many repaired infos [load] saves at the same time.
  static const saveConcurrency = 24;

  /// Notifies when [songs] changes: load, import, delete, sort.
  static Listenable get listenable => _signal;
  static final _signal = ChangeSignal();

  /// Notifies when a song is edited in place (Edit Song), as the edit is
  /// made and before it is saved, so what shows the song (the background,
  /// the visualizer) follows at once. [listenable] doesn't, as the list of
  /// songs stays the same.
  static Listenable get edits => _edits;
  static final _edits = ChangeSignal();

  /// Tells [edits] listeners that [song]'s info changed in memory.
  static void markEdited(Song song) => _edits.notify();

  /// Progress of the running [load] as song folders read and the total, or
  /// `null` while no load runs or before the first folder is read. Every
  /// load reports here, whoever started it, so the shell's loading screen
  /// follows reloads after an import or a library folder change.
  static ValueListenable<LibraryLoadProgress?> get loadProgress =>
      _loadProgress;
  static final _loadProgress = ValueNotifier<LibraryLoadProgress?>(null);

  static List<Song> _songs = [];
  static Map<String, Song> _byUid = {};
  static SongStorage? _storage;
  static SongStorage? _cloud;
  static Future<void> _cloudRefresh = Future.value();
  static SongStorage? _defaultCloud;
  static bool _isLoaded = false;
  static bool _isComplete = true;
  static SongSort _sortOrder = SongSort.artist;
  static LibraryLoadReport? _lastReport;
  static final _addedAt = <String, DateTime>{};

  // Completes when the running load ends, or `null` when none runs.
  static Future<void>? _running;

  /// Every loaded song, in [sortOrder]. Includes songs flagged
  /// [Song.isMissingMedia].
  static List<Song> get songs => UnmodifiableListView(_songs);

  /// The storage the songs were loaded from, or `null` before [load].
  static SongStorage? get storage => _storage;

  /// Whether [load] completed at least once.
  static bool get isLoaded => _isLoaded;

  /// Whether the last [load] read every folder.
  static bool get isComplete => _isComplete;

  /// Whether the library is open read-only, so nothing is written to it.
  static bool get isReadOnly => _storage?.isReadOnly ?? false;

  /// The report of the last [load], or `null` before the first. The UI shows
  /// it when it starts listening after the startup load (`NTF-07`).
  static LibraryLoadReport? get lastReport => _lastReport;

  /// The order of [songs]. Artist by default (`LIB-10`).
  static SongSort get sortOrder => _sortOrder;

  /// The song with [uid], or `null`.
  static Song? getSong(String uid) => _byUid[uid];

  /// Loads the library from [storage], replacing the loaded songs.
  ///
  /// [onProgress] gets folders read and the total, for the loading screen.
  /// With [persistRepairs] false, or a read-only [storage], nothing is
  /// written. A load waits for the one running before it, so two loads never
  /// save repairs at the same time. Throws a [SongStorageException] when the
  /// library folder can't be listed; single unreadable folders are reported
  /// instead.
  ///
  /// With a [cloud] storage, the cloud's songs join the library
  /// (`SYNC-01`): a song in both places is [SongLocation.both], and one only
  /// there is added with that storage and [SongLocation.cloudOnly]. [cloud]
  /// is remembered for [refreshCloud]. Without one, the storage set with
  /// [setDefaultCloud] is used, so every reload keeps the cloud's songs.
  static Future<LibraryLoadReport> load(
    SongStorage storage, {
    void Function(int done, int total)? onProgress,
    bool persistRepairs = true,
    SongStorage? cloud,
  }) async {
    while (true) {
      final running = _running;
      if (running == null) break;
      await running;
    }
    final done = Completer<void>();
    _running = done.future;
    try {
      return await _load(
        storage,
        onProgress: (read, total) {
          _loadProgress.value = (done: read, total: total);
          onProgress?.call(read, total);
        },
        persist: persistRepairs && !storage.isReadOnly,
        cloud: cloud ?? _defaultCloud,
      );
    } finally {
      _loadProgress.value = null;
      _running = null;
      done.complete();
    }
  }

  static Future<LibraryLoadReport> _load(
    SongStorage storage, {
    required void Function(int done, int total)? onProgress,
    required bool persist,
    required SongStorage? cloud,
  }) async {
    final listing = await storage.listSongs(onProgress: onProgress);
    final index = buildLibraryIndex(
      listing.songs,
      newUid: (taken) => Song.generateUid(taken: taken),
    );

    final skipped = [...listing.skipped];
    final songs = <Song>[];
    final listedOf = <Song, ListedSong>{};
    for (final listed in index.byUid.values) {
      try {
        final song = Song.fromJson(listed.info);
        song.storage = storage;
        songs.add(song);
        listedOf[song] = listed;
      } on ToxenException catch (error) {
        skipped.add(SkippedSongFolder(listed.folderName, error.message));
      }
    }

    final playlistsProblem = await _loadPlaylists(storage, persist: persist);
    var playlistsChanged = false;
    for (final change in index.reassigned) {
      if (Playlists.addAlias(change.oldUid, change.newUid)) {
        playlistsChanged = true;
      }
    }

    final repaired = <Song>[];
    final playlistKeys = Playlists.keys;
    for (final song in songs) {
      var changed = listedOf[song]!.repairs.isNotEmpty;
      if (_matchPlaylistSettings(song, playlistKeys)) changed = true;
      if (changed) repaired.add(song);
    }

    final saveFailures = <SkippedSongFolder>[];
    if (persist) {
      await _mapLimit(repaired, saveConcurrency, (song) async {
        try {
          await storage.saveInfo(song);
        } on SongStorageException catch (error) {
          saveFailures.add(
            SkippedSongFolder(song.paths.dirname ?? song.uid, error.message),
          );
        }
      });
      if (playlistsChanged && playlistsProblem == null) {
        try {
          await Playlists.save();
        } on SongStorageException catch (error) {
          saveFailures.add(
            SkippedSongFolder(Playlists.fileName, error.message),
          );
        }
      }
    }

    _cloud = cloud;
    final cloudOnly = _joinCloud(songs, await _listCloud(cloud));
    songs.addAll(cloudOnly);

    _storage = storage;
    _songs = _sorted(songs, _sortOrder);
    _byUid = {for (final song in songs) song.uid: song};
    _isLoaded = true;
    _isComplete = skipped.isEmpty;
    _signal.notify();

    final report = LibraryLoadReport(
      songCount: songs.length,
      skipped: skipped,
      missingMedia: [
        for (final song in _songs)
          if (song.isMissingMedia) song,
      ],
      reassigned: index.reassigned,
      repairedCount: repaired.length,
      saveFailures: saveFailures,
      playlistsProblem: playlistsProblem,
    );
    _lastReport = report;
    events._loaded.add(report);
    return report;
  }

  /// The songs [cloud] lists, by uid, as cloud-only songs. A listing that
  /// can't be read lists nothing; a song whose info can't be read is
  /// skipped alone.
  static Future<Map<String, Song>> _listCloud(SongStorage? cloud) async {
    final cloudSongs = <String, Song>{};
    if (cloud == null) return cloudSongs;
    final SongListing listing;
    try {
      listing = await cloud.listSongs();
    } on ToxenException {
      return cloudSongs;
    }
    for (final listed in listing.songs) {
      try {
        final song = Song.fromJson(listed.info)
          ..storage = cloud
          ..location = SongLocation.cloudOnly;
        cloudSongs[song.uid] = song;
      } catch (error) {
        debugPrint(
          "Skipped the cloud song \"${listed.folderName}\", its info can't be "
          "read. $error",
        );
      }
    }
    return cloudSongs;
  }

  /// Sets the [Song.location] of the device songs in [local] from
  /// [cloudSongs] and returns the songs only the cloud has, ready to add.
  /// Songs [local] has win over a cloud song with the same uid.
  static List<Song> _joinCloud(List<Song> local, Map<String, Song> cloudSongs) {
    final onDevice = <String>{};
    for (final song in local) {
      onDevice.add(song.uid);
      song.location = cloudSongs.containsKey(song.uid)
          ? SongLocation.both
          : SongLocation.localOnly;
    }
    return [
      for (final song in cloudSongs.values)
        if (!onDevice.contains(song.uid)) song,
    ];
  }

  /// Joins the cloud's songs again, after `SyncEngine` changed the
  /// manifests: songs deleted from the cloud leave the library, new ones
  /// join it, and every song's [Song.location] is updated. Device songs keep
  /// their identity; cloud-only songs are replaced by fresh ones. Does
  /// nothing without a [load] that was given a cloud storage. Refreshes run
  /// one at a time, and each joins the songs as they are once the listing
  /// is read, so songs added or replaced meanwhile stay.
  static Future<void> refreshCloud() {
    final next = _cloudRefresh
        .catchError((Object _) {})
        .then((_) => _refreshCloudNow());
    _cloudRefresh = next;
    return next;
  }

  static Future<void> _refreshCloudNow() async {
    final cloud = _cloud;
    if (cloud == null || !_isLoaded) return;
    final cloudSongs = await _listCloud(cloud);
    // A load replaced the library while the listing was read
    if (!identical(cloud, _cloud) || !_isLoaded) return;
    final local = [
      for (final song in _songs)
        if (song.location.local) song,
    ];
    final cloudOnly = _joinCloud(local, cloudSongs);
    final previous = _byUid;
    _songs = _sorted([...local, ...cloudOnly], _sortOrder);
    _byUid = {for (final song in _songs) song.uid: song};
    for (final uid in previous.keys) {
      if (!_byUid.containsKey(uid)) _addedAt.remove(uid);
    }
    _signal.notify();
    for (final entry in previous.entries) {
      final current = _byUid[entry.key];
      if (!identical(current, entry.value)) {
        events._replaced.add(SongReplacement(entry.value, current));
      }
    }
  }

  /// Sets the cloud storage [load] joins when it isn't given one, or
  /// `null` for none. `bootstrap.dart` sets it once sync is configured.
  static void setDefaultCloud(SongStorage? cloud) {
    _defaultCloud = cloud;
  }

  /// Adds [song], whose folder and `info.json` are already in its storage,
  /// without reading the library again (provider songs). A song without a
  /// storage gets the library's. Returns the library's song: [song], or the
  /// one already loaded with the same uid.
  ///
  /// Throws a [SongStorageException] before the library loaded.
  static Song addSong(Song song) {
    final storage = _storage;
    if (storage == null) {
      throw const SongStorageException(
        "The library hasn't loaded yet, so the song can't be added.",
      );
    }
    final existing = _byUid[song.uid];
    if (existing != null) return existing;
    song.storage ??= storage;
    if (song.storage?.kind == SongStorageKind.cloud) {
      song.location = SongLocation.cloudOnly;
    }
    _matchPlaylistSettings(song, Playlists.keys);
    _songs = _sorted([..._songs, song], _sortOrder);
    _byUid = {..._byUid, song.uid: song};
    _addedAt[song.uid] = DateTime.now();
    _signal.notify();
    return song;
  }

  /// Takes in the device copy of the song [uid] that sync wrote: the folder
  /// [dirname] with [info] as its `info.json`. A song already on this device
  /// is updated in place ([Song.updateFrom]), so everything holding it sees
  /// the new info; a song that was only in the cloud is replaced by a
  /// device song. Call [refreshCloud] afterwards to update the locations.
  /// Does nothing before the library loaded or when [info] can't be read
  /// as a song.
  static void putDeviceCopy(
    String uid,
    Map<String, Object?> info, {
    required String dirname,
  }) {
    final storage = _storage;
    if (storage == null) return;
    final storedPaths = info["paths"];
    final Song parsed;
    try {
      parsed = Song.fromJson({
        ...info,
        "uid": uid,
        "paths": {
          if (storedPaths is Map<String, Object?>) ...storedPaths,
          "dirname": dirname,
        },
      });
    } on ToxenException catch (error) {
      debugPrint("Sync wrote \"$dirname\", but it isn't a song: $error");
      return;
    }
    parsed.storage = storage;
    _matchPlaylistSettings(parsed, Playlists.keys);

    final existing = _byUid[uid];
    if (existing != null && existing.location.local) {
      existing.updateFrom(parsed);
      _signal.notify();
      return;
    }
    parsed.location = SongLocation.localOnly;
    _replace(uid, existing, parsed);
    _addedAt[uid] = DateTime.now();
  }

  /// Takes the device song [uid] out of [songs] after sync deleted its
  /// folder. With [cloudInfo], the `info.json` of the copy still in the
  /// cloud, it stays as a cloud-only song; without, it leaves the library
  /// until the next [refreshCloud] lists it. Cloud-only songs are left
  /// alone.
  static void dropDeviceCopy(String uid, {Map<String, Object?>? cloudInfo}) {
    final existing = _byUid[uid];
    if (existing == null || !existing.location.local) return;
    final cloud = _cloud;
    Song? cloudSong;
    if (cloudInfo != null && cloud != null) {
      try {
        cloudSong = Song.fromJson({...cloudInfo, "uid": uid})
          ..storage = cloud
          ..location = SongLocation.cloudOnly;
      } catch (error) {
        debugPrint("The cloud copy of $uid can't be read as a song. $error");
      }
    }
    if (cloudSong == null) _addedAt.remove(uid);
    _replace(uid, existing, cloudSong);
  }

  /// Puts [song] in the place of [previous] (the song [uid], or `null` for
  /// none), or takes [previous] out when [song] is `null`, and tells the
  /// holders of [previous] on [SongLibraryEvents.replaced].
  static void _replace(String uid, Song? previous, Song? song) {
    _songs = _sorted([
      for (final listed in _songs)
        if (listed.uid != uid) listed,
      ?song,
    ], _sortOrder);
    final byUid = {..._byUid}..remove(uid);
    if (song != null) byUid[uid] = song;
    _byUid = byUid;
    _signal.notify();
    if (previous != null) events._replaced.add(SongReplacement(previous, song));
  }

  /// Moves [song]'s Toxen3 name-keyed playlist settings that name one of
  /// [playlistKeys] to [Song.playlistSettings]. Returns whether anything
  /// moved, so the song's info should be saved.
  static bool _matchPlaylistSettings(
    Song song,
    List<PlaylistKey> playlistKeys,
  ) {
    if (song.unmatchedPlaylistSettings.isEmpty) return false;
    final split = splitPlaylistSettings(
      song.unmatchedPlaylistSettings,
      playlistKeys,
    );
    for (final entry in split.byId.entries) {
      song.playlistSettings[entry.key] = SongSettings.fromJson(
        entry.value,
        isPlaylistLevel: true,
      );
    }
    song.unmatchedPlaylistSettings
      ..clear()
      ..addAll(split.unmatched);
    return split.changed;
  }

  /// Loads the playlists and returns the problem message when the file
  /// couldn't be read.
  static Future<String?> _loadPlaylists(
    SongStorage storage, {
    required bool persist,
  }) async {
    try {
      await Playlists.load(storage, persist: persist);
      return null;
    } on SongStorageException catch (error) {
      return error.message;
    }
  }

  /// Re-sorts [songs] by [sort] and notifies. [SongSort.dateAdded] uses the
  /// dates read so far; use [sortBy] to read them first.
  static void sort(SongSort sort) {
    _sortOrder = sort;
    _songs = _sorted(_songs, sort);
    _signal.notify();
  }

  /// Like [sort], but first reads when each song was added if [sort] is
  /// [SongSort.dateAdded] and the dates aren't known yet.
  static Future<void> sortBy(SongSort sort) async {
    if (sort == SongSort.dateAdded) await _readAddedDates();
    SongLibrary.sort(sort);
  }

  /// When [song] was added to the library, or `null` when it isn't known:
  /// the modified time of its media file, or of its oldest file, read by
  /// [sortBy]; the import time for songs imported in this run.
  static DateTime? addedAt(Song song) => _addedAt[song.uid];

  static Future<void> _readAddedDates() async {
    final storage = _storage;
    if (storage == null) return;
    final unknown = [
      for (final song in _songs)
        if (!_addedAt.containsKey(song.uid)) song,
    ];
    await _mapLimit(unknown, saveConcurrency, (song) async {
      try {
        final files = await (song.storage ?? storage).list(song);
        if (files.isEmpty) return;
        final media = song.paths.media;
        var oldest = files.first.modified;
        for (final file in files) {
          if (file.relPath == media) {
            oldest = file.modified;
            break;
          }
          if (file.modified.isBefore(oldest)) oldest = file.modified;
        }
        _addedAt[song.uid] = oldest;
      } on ToxenException {
        // Songs whose files can't be listed sort last
      }
    });
  }

  /// Deletes [song]'s folder from the library and removes it from [songs]
  /// (`LIB-18`, local scope). Playlists keep its uid (`PL-08`).
  ///
  /// Throws a [SongStorageException] when the library is read-only
  /// ([isReadOnly]), when [song] isn't one of the loaded songs, or when the
  /// folder can't be removed. Only the song's own folder inside the library
  /// folder is ever deleted; the storage refuses any other path.
  static Future<void> delete(Song song) async {
    final storage = _storage;
    if (storage == null || !identical(_byUid[song.uid], song)) {
      throw SongStorageException(
        "\"${song.displayName}\" isn't part of the loaded library, so it "
        "wasn't deleted. Reload the library and try again.",
      );
    }
    if (song.location.local && storage.isReadOnly) {
      throw const SongStorageException(
        "The library is open read-only until the Toxen3 import is done or "
        "skipped, so songs can't be deleted yet. Import from Toxen3 or skip "
        "the import first.",
      );
    }
    // A song only in the cloud has no folder here: deleting it tombstones it
    // on the server through its own storage
    await (song.location.local ? storage : (song.storage ?? storage))
        .deleteSong(song);
    _songs = [
      for (final other in _songs)
        if (!identical(other, song)) other,
    ];
    _byUid = {..._byUid}..remove(song.uid);
    _addedAt.remove(song.uid);
    _signal.notify();
  }

  /// Imports media [files] as new songs (`LIB-08`, `IMP-02`, `WEB-02`): one
  /// new folder per file, the file copied in, the info built from its name
  /// (`LIB-07`). Files from a folder or a drop count the same as files
  /// chosen on their own, so a folder's subfolders don't group anything (as in
  /// Toxen3 web). Unsupported files fail on their own.
  static Future<List<Result<Song>>> importMedia(List<PickedFile> files) async {
    final results = <Result<Song>>[];
    for (final file in files) {
      results.add(await _importFile(file));
    }
    if (results.any((result) => result.isSuccess)) _signal.notify();
    return results;
  }

  /// Imports the song package (`.txz`) [file] as a new song (`IMP-05`): the
  /// package's files are extracted into a new folder with a new uid. A
  /// package that can't be read, or has an entry outside the song's folder,
  /// fails on its own and adds nothing.
  static Future<Result<Song>> importPackage(PickedFile file) async {
    final storage = _storage;
    if (storage == null) {
      return const Failure(
        "The library hasn't loaded yet, so nothing can be imported.",
      );
    }
    try {
      final song = await TxzPackage.import(
        await file.readBytes(),
        packageName: file.name,
        storage: storage,
        takenUids: _byUid.keys.toSet(),
      );
      _songs = _sorted([..._songs, song], _sortOrder);
      _byUid = {..._byUid, song.uid: song};
      _addedAt[song.uid] = DateTime.now();
      _signal.notify();
      events._imported.add(song);
      return Success(song);
    } on ToxenException catch (error) {
      return Failure("Couldn't import ${file.name}: ${error.message}");
    } on Exception catch (error) {
      return Failure("Couldn't import ${file.name} ($error).");
    } on OutOfMemoryError {
      return Failure(
        "Couldn't import ${file.name}: it is too big to load into memory "
        "here. Close other tabs or apps and try again.",
      );
    }
  }

  static Future<Result<Song>> _importFile(PickedFile file) async {
    final fileName = file.name;
    if (!MediaKind.of(fileName).isMedia) {
      return Failure("$fileName isn't a supported audio or video file.");
    }
    final storage = _storage;
    if (storage == null) {
      return const Failure(
        "The library hasn't loaded yet, so nothing can be imported.",
      );
    }

    final ext = extensionOf(fileName);
    final String folderName;
    try {
      folderName = await storage.createSongFolder(
        fileName.substring(0, fileName.length - ext.length),
      );
    } on ToxenException catch (error) {
      return Failure(error.message);
    }

    final uid = Song.generateUid(taken: _byUid.keys.toSet());
    final draft = Song(
      uid: uid,
      paths: SongPaths(dirname: folderName),
    );
    try {
      final storedName = sanitizeFileName(fileName);
      await storage.writeFile(draft, storedName, await file.toWriteData());
      final files = await storage.list(draft);
      final info = buildSongInfo(
        uid: uid,
        folderName: folderName,
        fileNames: [
          for (final file in files)
            if (!file.relPath.contains("/")) file.relPath,
        ],
      );
      final song = Song.fromJson(info)..storage = storage;
      await storage.saveInfo(song);
      _songs = _sorted([..._songs, song], _sortOrder);
      _byUid = {..._byUid, song.uid: song};
      _addedAt[song.uid] = DateTime.now();
      events._imported.add(song);
      return Success(song);
    } on ToxenException catch (error) {
      await storage.deleteSong(draft).catchError((Object _) {});
      return Failure("Couldn't import $fileName: ${error.message}");
    } on Exception catch (error) {
      await storage.deleteSong(draft).catchError((Object _) {});
      return Failure("Couldn't import $fileName ($error).");
    } on OutOfMemoryError {
      await storage.deleteSong(draft).catchError((Object _) {});
      return Failure(
        "Couldn't import $fileName: it is too big to load into memory here. "
        "Close other tabs or apps and try again, or use a smaller file.",
      );
    }
  }

  /// Saves [song]'s info through its storage. Throws a
  /// [SongStorageException] when it can't be written, or when [song] is no
  /// longer one of the loaded songs (deleted, or replaced by a reload), so a
  /// late save never brings a deleted song's folder back.
  ///
  /// While the library is read-only ([isReadOnly]) nothing is written and
  /// nothing is thrown: the change stays in memory until the next [load].
  /// This covers cached values such as the measured `duration` (`PB-19`);
  /// a UI that edits songs checks [isReadOnly] first.
  static Future<void> saveSong(Song song) async {
    final storage = song.storage;
    if (storage == null) {
      throw SongStorageException(
        "The song \"${song.uid}\" isn't part of a library, so it can't be "
        "saved.",
      );
    }
    if (storage.isReadOnly) return;
    if (!identical(_byUid[song.uid], song)) {
      throw SongStorageException(
        "\"${song.displayName}\" is no longer in the library (deleted or "
        "reloaded), so its changes weren't saved.",
      );
    }
    await storage.saveInfo(song);
    events._saved.add(song);
  }

  /// [songs] ordered by [sort], keeping the given order of equal songs.
  static List<Song> _sorted(List<Song> songs, SongSort sort) {
    final order = {for (var i = 0; i < songs.length; i++) songs[i]: i};
    return [...songs]..sort((a, b) {
      final compared = sort == SongSort.dateAdded
          ? Song.compareByDateAdded(a, b, addedAt)
          : Song.compare(a, b, sort);
      return compared != 0 ? compared : order[a]!.compareTo(order[b]!);
    });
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
}

/// The songs of [songs] that match [query] (`LIB-11`).
///
/// The query is split on spaces and underscores, and every term must be a
/// case-insensitive part of the artist, title, language, co-artists, source,
/// genre or tags of the song. Album and year aren't searched, as in Toxen3.
/// A blank query matches every song. The order of [songs] is kept.
List<Song> searchSongs(Iterable<Song> songs, String query) {
  final terms = query
      .toLowerCase()
      .replaceAll("_", " ")
      .split(" ")
      .where((term) => term.isNotEmpty)
      .toList();
  if (terms.isEmpty) return songs.toList();
  return [
    for (final song in songs)
      if (_matchesTerms(song, terms)) song,
  ];
}

bool _matchesTerms(Song song, List<String> terms) {
  final haystack = [
    song.artist ?? "",
    song.title ?? "",
    song.language ?? "",
    ...song.coArtists,
    song.source ?? "",
    song.genre ?? "",
    ...song.tags,
  ].join(" ").replaceAll("_", " ").toLowerCase();
  return terms.every(haystack.contains);
}

/// What a [SongLibrary.load] found.
final class LibraryLoadReport {
  /// Creates a report.
  const LibraryLoadReport({
    required this.songCount,
    required this.skipped,
    required this.missingMedia,
    required this.reassigned,
    required this.repairedCount,
    this.saveFailures = const [],
    this.playlistsProblem,
  });

  /// Number of songs loaded, including ones without media.
  final int songCount;

  /// Folders that couldn't be read (`LIB-05`).
  final List<SkippedSongFolder> skipped;

  /// Songs without media or provider (`LIB-06`).
  final List<Song> missingMedia;

  /// Songs that got a new uid because another folder had theirs.
  final List<UidReassignment> reassigned;

  /// Number of songs whose `info.json` was repaired (and saved, unless the
  /// load didn't persist).
  final int repairedCount;

  /// Repairs that couldn't be saved, by folder name (or `playlists.json`),
  /// with the reason. Empty when everything was saved.
  final List<SkippedSongFolder> saveFailures;

  /// Why `playlists.json` couldn't be read, or `null` when it loaded. The
  /// playlists stay empty and aren't overwritten until the file is fixed.
  final String? playlistsProblem;
}

/// Song folders read by a running [SongLibrary.load], and how many there are.
typedef LibraryLoadProgress = ({int done, int total});

/// Typed events of [SongLibrary].
final class SongLibraryEvents {
  SongLibraryEvents._();

  // Library loaded
  final _loaded = StreamController<LibraryLoadReport>.broadcast();

  /// A [SongLibrary.load] finished. The UI shows the skipped and
  /// missing-media notices from the report (`NTF-07`).
  Stream<LibraryLoadReport> get loaded => _loaded.stream;

  // Song saved
  final _saved = StreamController<Song>.broadcast();

  /// A song's info was saved.
  Stream<Song> get saved => _saved.stream;

  // Song imported
  final _imported = StreamController<Song>.broadcast();

  /// A new song came in from a media file or a package. Sync offers it for
  /// upload (`SYNC-04`).
  Stream<Song> get imported => _imported.stream;

  // Song replaced or removed (synchronous, so holders swap before the next
  // frame)
  final _replaced = StreamController<SongReplacement>.broadcast(sync: true);

  /// The library's [Song] object of a uid was replaced by another one, or
  /// left the library, without a [SongLibrary.load]: sync downloaded or
  /// removed a copy, or the cloud listing changed. Whatever holds songs by
  /// object (the play queue, the current song) swaps them by uid.
  Stream<SongReplacement> get replaced => _replaced.stream;
}

/// One [SongLibraryEvents.replaced] event.
@immutable
final class SongReplacement {
  /// Creates the event.
  const SongReplacement(this.previous, this.song);

  /// The object the library held before.
  final Song previous;

  /// The object the library holds now, or `null` when the song left it.
  final Song? song;

  /// The song's uid.
  String get uid => previous.uid;
}
