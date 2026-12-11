import "dart:collection";
import "dart:convert";

import "package:flutter/foundation.dart";

import "package:path/path.dart" as p;

import "change_signal.dart";
import "platform/folder_access.dart";
import "playlist.dart";
import "playlist_settings_keys.dart";
import "song.dart";
import "song_library.dart";
import "storage/song_storage.dart";
import "toxen_exception.dart";

/// The playlists of the library and the active one (Toxen3 `Playlist`
/// statics).
///
/// Static manager. [load] is called by [SongLibrary.load], after the songs,
/// and reads `<library>/playlists.json` through the [SongStorage]. Desktop
/// only for now; web playlists come from the server.
abstract final class Playlists {
  /// File name of the playlists, in the library folder.
  static const fileName = "playlists.json";

  /// Library file with what only Toxen4 knows about the playlists: the ids of
  /// the hand-ordered ones (`{"handOrdered": [id, ...]}`).
  ///
  /// Toxen3 rewrites `playlists.json` from the keys it knows, which drops
  /// anything added there, and sync carries a fixed set of fields. A separate
  /// file in `.toxen/` survives both; Toxen3 never opens it. Without it a
  /// playlist reads as not hand-ordered, so the next add re-sorts it by artist
  /// as Toxen3 does.
  static const orderFileName = ".toxen/playlist-order.json";

  /// Notifies when a playlist is added, removed, renamed or changed, and
  /// when [active] changes.
  static Listenable get listenable => _signal;
  static final _signal = ChangeSignal();

  static List<Playlist> _all = [];
  static Playlist? _active;
  static SongStorage? _storage;

  // Whether the last load failed, which blocks saving so a file Toxen
  // couldn't read isn't replaced by an empty one.
  static String? _loadFailure;

  /// Every playlist, sorted by name as Toxen3 does on load.
  static List<Playlist> get all => UnmodifiableListView(_all);

  /// The playlist the song list and playback are restricted to (`PL-05`),
  /// or `null` for the whole library. Not persisted across restarts, but
  /// kept across library reloads by id.
  static Playlist? get active => _active;

  /// Sets [active] and notifies.
  static void setActive(Playlist? playlist) {
    if (identical(_active, playlist)) return;
    _active = playlist;
    _signal.notify();
  }

  /// Ids and names of [all], for key migration and `info.json` mirrors.
  static List<PlaylistKey> get keys => [
    for (final playlist in _all) (id: playlist.id, name: playlist.name),
  ];

  /// The playlist with [id], or `null`.
  static Playlist? byId(String id) {
    for (final playlist in _all) {
      if (playlist.id == id) return playlist;
    }
    return null;
  }

  /// The playlist a stored id points at, such as the `importPlaylist`
  /// setting: `null` for a `null` id and for one whose playlist no longer
  /// exists.
  static Playlist? resolve(String? id) => id == null ? null : byId(id);

  /// Loads `playlists.json` from [storage], replacing [all].
  ///
  /// Uids of songs that aren't loaded are always kept and written back, as
  /// Toxen3's `_missingSongUids` does (`PL-08`): they may be cloud-only
  /// songs, songs in a folder that couldn't be read, or songs Toxen3 knows
  /// and Toxen4 doesn't yet. [songsOf] skips them. A missing file means no
  /// playlists. When loading filled in missing data and [persist] is true,
  /// the file is saved. Throws a [SongStorageException] when the file exists
  /// but isn't a JSON array of playlists; saving then throws too, until the
  /// next successful load.
  static Future<void> load(SongStorage storage, {bool persist = true}) async {
    _storage = storage;
    final text = await storage.readLibraryText(fileName);
    final playlists = <Playlist>[];
    try {
      if (text != null && text.trim().isNotEmpty) {
        final decoded = jsonDecode(text);
        if (decoded is! List<Object?>) {
          throw const FormatException("The file isn't a JSON array.");
        }
        for (final entry in decoded) {
          if (entry is! Map<String, Object?>) {
            throw const FormatException("An entry isn't a JSON object.");
          }
          playlists.add(Playlist.fromJson(entry));
        }
      }
    } on FormatException catch (error) {
      _failLoad(error.message);
    } on ToxenException catch (error) {
      _failLoad(error.message);
    }
    _loadFailure = null;

    await _loadOrder(storage, playlists);
    _sortByName(playlists);
    _all = playlists;
    final activeId = _active?.id;
    _active = activeId == null ? null : byId(activeId);
    _signal.notify();

    if (persist && playlists.any((playlist) => playlist.needsSave)) {
      await save();
    }
  }

  // A missing or unreadable order file means no playlist is hand-ordered; it
  // is only rewritten when the user orders a playlist.
  static Future<void> _loadOrder(
    SongStorage storage,
    List<Playlist> playlists,
  ) async {
    try {
      final text = await storage.readLibraryText(orderFileName);
      if (text == null || text.trim().isEmpty) return;
      final decoded = jsonDecode(text);
      final ids = decoded is Map<String, Object?>
          ? decoded["handOrdered"]
          : null;
      if (ids is! List<Object?>) return;
      final handOrdered = ids.whereType<String>().toSet();
      for (final playlist in playlists) {
        playlist.isHandOrdered = handOrdered.contains(playlist.id);
      }
    } on FormatException catch (error) {
      debugPrint("Unable to read $orderFileName. ${error.message}");
    } on ToxenException catch (error) {
      debugPrint("Unable to read $orderFileName. ${error.message}");
    }
  }

  // Writes the ids of the hand-ordered playlists that still exist
  static Future<void> _saveOrder() async {
    final storage = _storage;
    if (storage == null) return;
    final ids = [
      for (final playlist in _all)
        if (playlist.isHandOrdered) playlist.id,
    ];
    await storage.writeLibraryText(
      orderFileName,
      const JsonEncoder.withIndent("  ").convert({"handOrdered": ids}),
    );
  }

  static Never _failLoad(String reason) {
    final message =
        "Couldn't read $fileName ($reason). Fix or remove the file in the "
        "library folder; Toxen won't overwrite it until it loads.";
    _loadFailure = message;
    throw SongStorageException(message);
  }

  /// Writes [all] to `playlists.json` (2-space JSON array, atomic).
  ///
  /// Throws a [SongStorageException] when the last load failed or the file
  /// can't be written.
  static Future<void> save() async {
    final storage = _storage;
    if (storage == null) {
      throw const SongStorageException(
        "The playlists can't be saved before the library has loaded.",
      );
    }
    final failure = _loadFailure;
    if (failure != null) throw SongStorageException(failure);
    final json = const JsonEncoder.withIndent("  ")
        .convert([for (final playlist in _all) playlist.toJson()]);
    await storage.writeLibraryText(fileName, json);
    for (final playlist in _all) {
      playlist.needsSave = false;
    }
  }

  /// Whether the last [load] failed, so [all] can't be trusted to hold what
  /// the user has (sync never reads it as "deleted everything").
  static bool get hasLoadFailure => _loadFailure != null;

  /// Adds the [added] playlists and removes the [removed] ones as sync
  /// pulled them, then saves once. Playlists that were edited in place
  /// ([all] already holds them) are only re-sorted and notified.
  static Future<void> applySynced({
    List<Playlist> added = const [],
    List<Playlist> removed = const [],
  }) async {
    _checkWritable();
    _all = [
      for (final playlist in _all)
        if (!removed.any((other) => identical(other, playlist))) playlist,
      ...added,
    ];
    _sortByName(_all);
    if (_active != null && !_all.contains(_active)) _active = null;
    _signal.notify();
    await save();
  }

  /// Throws a [SongStorageException] before anything changes in memory when
  /// the library is open read-only, so a change that can't be saved isn't
  /// shown as made.
  static void _checkWritable() {
    if (!(_storage?.isReadOnly ?? false)) return;
    throw const SongStorageException(
      "The library is open read-only until the Toxen3 import is done or "
      "skipped, so playlists can't be changed yet. Import from Toxen3 or "
      "skip the import first.",
    );
  }

  /// Creates, adds and saves a playlist named [name].
  static Future<Playlist> create(String name) async {
    _checkWritable();
    final playlist = Playlist(id: Playlist.generateId(), name: name);
    _all = [..._all, playlist];
    _sortByName(_all);
    _signal.notify();
    await save();
    return playlist;
  }

  /// Creates, adds and saves a playlist named [name] holding [songs] in the
  /// given order, without repeats (`P-05`, "Create playlist from queue").
  static Future<Playlist> createFromSongs(
    String name,
    Iterable<Song> songs,
  ) async {
    _checkWritable();
    final uids = <String>{for (final song in songs) song.uid};
    final playlist = Playlist(
      id: Playlist.generateId(),
      name: name,
      songList: uids.toList(),
    );
    _all = [..._all, playlist];
    _sortByName(_all);
    _signal.notify();
    await save();
    return playlist;
  }

  /// Removes [playlist] and saves. Clears [active] if it was active.
  static Future<void> delete(Playlist playlist) async {
    _checkWritable();
    _all = [
      for (final other in _all)
        if (!identical(other, playlist)) other,
    ];
    if (identical(_active, playlist)) _active = null;
    _signal.notify();
    await save();
    if (playlist.isHandOrdered) await _saveOrder();
  }

  /// Folder of the playlist backgrounds, relative to the library folder.
  static const backgroundFolder = ".playlistBackgrounds";

  /// The folder to copy playlist backgrounds into and read them from: the
  /// library root of the open library, or `null` before one is loaded. Works
  /// on every platform, because it is the storage's own folder.
  static FolderAccess? get libraryFolder => SongLibrary.storage?.libraryFolder;

  /// The bytes of the playlist background [name] (the `background` of a
  /// playlist), or `null` when the file is missing.
  ///
  /// A plain name is read from `.playlistBackgrounds/` of [library]. An
  /// absolute path, as older playlists have, is read through [openFolder] on
  /// the folder holding it, except on the web, where there is no such file
  /// and it counts as missing. [isWeb] overrides the platform, for tests.
  static Future<Uint8List?> readBackground(
    String name, {
    required FolderAccess? library,
    required FolderAccess Function(String path) openFolder,
    bool? isWeb,
  }) async {
    try {
      if (p.isAbsolute(name)) {
        if (isWeb ?? kIsWeb) return null;
        return await openFolder(p.dirname(name)).readBytes(p.basename(name));
      }
      return await library?.readBytes("$backgroundFolder/$name");
    } on ToxenException {
      return null;
    }
  }

  /// Whether the library is open read-only, so no playlist can be changed.
  static bool get isReadOnly => _storage?.isReadOnly ?? false;

  /// Whether a playlist other than [except] is named [name] (compared after
  /// trimming). With [ignoreCase], `Chill` and `chill` are the same name.
  static bool isNameTaken(
    String name, {
    Playlist? except,
    bool ignoreCase = false,
  }) {
    final wanted = _fold(name.trim(), ignoreCase);
    for (final playlist in _all) {
      if (identical(playlist, except)) continue;
      if (_fold(playlist.name, ignoreCase) == wanted) return true;
    }
    return false;
  }

  /// The reason [name] can't name a playlist, or `null` when it can (`PL-03`).
  /// [except] is the playlist being renamed.
  static String? nameError(String name, {Playlist? except}) {
    if (name.trim().isEmpty) return "Playlist name cannot be empty";
    if (isNameTaken(name, except: except)) return "This name already exists";
    return null;
  }

  static String _fold(String name, bool ignoreCase) =>
      ignoreCase ? name.toLowerCase() : name;

  /// Renames [playlist] to the trimmed [name], keeps [all] sorted and saves
  /// (`PL-04`). Throws a [ToxenException] when [name] is empty or another
  /// playlist has it, and a [SongStorageException] when the library is
  /// read-only or the file can't be written.
  static Future<void> rename(Playlist playlist, String name) async {
    final error = nameError(name, except: playlist);
    if (error != null) throw ToxenException("$error.");
    _checkWritable();
    playlist.name = name.trim();
    _sortByName(_all);
    _touch(playlist);
    await save();
  }

  /// Copies [bytes] into `.playlistBackgrounds/` of [library] under a new
  /// random name ending in [extension] (with its dot), makes it the
  /// background of [playlist] and saves (`PL-06`). The file the playlist used
  /// before stays on disk, because [FolderAccess] can't delete. Throws a
  /// [SongStorageException] when the library is read-only or a write fails.
  static Future<void> setBackgroundImage(
    Playlist playlist, {
    required FolderAccess library,
    required Uint8List bytes,
    required String extension,
  }) async {
    _checkWritable();
    String fileName;
    do {
      fileName = "${Playlist.generateId()}${extension.toLowerCase()}";
    } while (await library.exists("$backgroundFolder/$fileName"));
    await library.writeBytes("$backgroundFolder/$fileName", bytes);
    playlist.background = fileName;
    _touch(playlist);
    await save();
  }

  /// Removes the background of [playlist] and saves. The image file stays in
  /// `.playlistBackgrounds/`.
  static Future<void> clearBackground(Playlist playlist) async {
    if (playlist.background == null) return;
    _checkWritable();
    playlist.background = null;
    _touch(playlist);
    await save();
  }

  /// Sets whether the background of [playlist] shows for its songs and saves.
  static Future<void> setApplyBackground(Playlist playlist, bool apply) async {
    if (playlist.applyBackground == apply) return;
    _checkWritable();
    playlist.applyBackground = apply;
    _touch(playlist);
    await save();
  }

  /// Adds [song] to [playlist] if it isn't in it, re-sorts the playlist by
  /// artist as Toxen3 does (`Playlist.tsx:276-282`) unless the user ordered
  /// it by hand, and saves.
  static Future<void> addSong(Playlist playlist, Song song) =>
      addSongs(playlist, [song]);

  /// Adds the [songs] that aren't in [playlist] yet, re-sorts it by artist
  /// and saves once. Does nothing when every song is already in it.
  ///
  /// A playlist that [Playlist.isHandOrdered] keeps its order: the new songs
  /// go to the end, in the order given.
  static Future<void> addSongs(Playlist playlist, Iterable<Song> songs) async {
    final added = [
      for (final song in songs)
        if (!playlist.contains(song.uid)) song,
    ];
    if (added.isEmpty) return;
    _checkWritable();
    final seen = <String>{};
    for (final song in added) {
      if (seen.add(song.uid)) playlist.songList.add(song.uid);
    }
    if (playlist.isHandOrdered) {
      _touch(playlist);
      await save();
      return;
    }
    final loaded = <Song>[];
    final unloaded = <String>[];
    for (final uid in playlist.songList) {
      final known = SongLibrary.getSong(uid);
      if (known == null) {
        unloaded.add(uid);
      } else {
        loaded.add(known);
      }
    }
    final order = {for (var i = 0; i < loaded.length; i++) loaded[i]: i};
    loaded.sort((a, b) {
      final byArtist = Song.compare(a, b, SongSort.artist);
      return byArtist != 0 ? byArtist : order[a]!.compareTo(order[b]!);
    });
    playlist.songList
      ..clear()
      ..addAll([for (final known in loaded) known.uid, ...unloaded]);
    _touch(playlist);
    await save();
  }

  /// Moves the loaded song at [from] to [to] in [playlist], saves and marks
  /// the playlist as hand-ordered (`TODO-10`).
  ///
  /// Both indices count the loaded songs, as [songsOf] lists them, and [to] is
  /// the index the song has afterwards. Uids that aren't loaded keep their
  /// position in `songList`; the loaded songs are re-laid around them. Does
  /// nothing when [from] equals [to]. Throws a [RangeError] for an index
  /// outside the loaded songs and a [SongStorageException] when the library
  /// is read-only or a file can't be written.
  static Future<void> moveSong(Playlist playlist, int from, int to) async {
    final slots = [
      for (var i = 0; i < playlist.songList.length; i++)
        if (SongLibrary.getSong(playlist.songList[i]) != null) i,
    ];
    RangeError.checkValidIndex(from, slots, "from");
    RangeError.checkValidIndex(to, slots, "to");
    if (from == to) return;
    _checkWritable();
    final loaded = [for (final slot in slots) playlist.songList[slot]];
    loaded.insert(to, loaded.removeAt(from));
    for (var i = 0; i < slots.length; i++) {
      playlist.songList[slots[i]] = loaded[i];
    }
    final isFirstMove = !playlist.isHandOrdered;
    playlist.isHandOrdered = true;
    _touch(playlist);
    if (isFirstMove) await _saveOrder();
    await save();
  }

  /// Removes [song] from [playlist] and saves.
  static Future<void> removeSong(Playlist playlist, Song song) =>
      removeSongs(playlist, [song]);

  /// Removes the [songs] that are in [playlist] and saves once.
  static Future<void> removeSongs(
    Playlist playlist,
    Iterable<Song> songs,
  ) async {
    final uids = {
      for (final song in songs)
        if (playlist.contains(song.uid)) song.uid,
    };
    if (uids.isEmpty) return;
    _checkWritable();
    playlist.songList.removeWhere(uids.contains);
    _touch(playlist);
    await save();
  }

  /// Adds [newUid] next to [oldUid] in every playlist that has [oldUid]
  /// (duplicate-uid policy). Returns whether anything changed; the caller
  /// saves.
  static bool addAlias(String oldUid, String newUid) {
    var changed = false;
    for (final playlist in _all) {
      final index = playlist.songList.indexOf(oldUid);
      if (index < 0 || playlist.contains(newUid)) continue;
      playlist.songList.insert(index + 1, newUid);
      playlist.needsSave = true;
      changed = true;
    }
    if (changed) _signal.notify();
    return changed;
  }

  /// The loaded songs of [playlist] in its order (`PL-10`), resolved with
  /// [lookup]. Uids that aren't loaded are skipped.
  static List<Song> songsOf(
    Playlist playlist,
    Song? Function(String uid) lookup,
  ) {
    return [for (final uid in playlist.songList) ?lookup(uid)];
  }

  static void _touch(Playlist playlist) {
    playlist.lastModified = DateTime.now();
    _signal.notify();
  }

  /// Sorts by name, case-insensitively and keeping the file order of equal
  /// names.
  static void _sortByName(List<Playlist> playlists) {
    final order = {for (var i = 0; i < playlists.length; i++) playlists[i]: i};
    playlists.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : order[a]!.compareTo(order[b]!);
    });
  }
}
