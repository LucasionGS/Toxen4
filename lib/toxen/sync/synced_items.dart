import "dart:async";
import "dart:convert";

import "package:crypto/crypto.dart" as crypto;
import "package:flutter/foundation.dart";

import "../playlist.dart";
import "../playlists.dart";
import "../server/server_transport.dart";
import "../settings.dart";
import "../song_library.dart";
import "../theme/theme_model.dart";
import "../theme/themes.dart";
import "../toxen_exception.dart";
import "item_merge.dart";
import "json_equality.dart";
import "sync_api.dart";
import "sync_engine_types.dart";
import "sync_state.dart";
import "sync_v2.dart";

/// Syncs everything on the changelog next to tracks (Toxen3 `SyncedItems`,
/// `SYNC-11`, `SYNC-12`), as the item handler of `SyncEngine`:
///
/// - Playlists: per playlist, three-way against the base in `sync.json`
///   ([mergePlaylist]). `playlists.json` stays the local copy; backgrounds
///   travel as `playlist_background` assets.
/// - Settings: the keys flagged [SettingKey.isSynced], per key, the newest
///   `updatedAt` wins. Incoming values apply live.
/// - Themes: the whole theme with its images as blobs; the newer side wins
///   when both changed. A theme deleted on one side is never deleted on the
///   other (Toxen3 doesn't either).
///
/// Settings and themes only sync while this device's
/// [MachineSettings.syncSettings] is on. Extensions aren't synced.
///
/// App layer: it touches playlists, settings and themes, so `bootstrap.dart`
/// passes it to `SyncEngine.configure` instead of the engine importing it.
/// Runs are serialised; local changes are pushed [debounce] after they
/// settle.
class SyncedItems implements SyncItemHandler {
  /// Creates the handler.
  ///
  /// [libraryState] and [machine] are the loaded `SyncState.data` and
  /// `SyncState.machine`; [saveLibraryState] and [saveMachine] persist them.
  /// [canSync] is false while the engine can't sync items (signed out,
  /// offline setup, server without v2). [isLibraryComplete] says whether the
  /// song library loaded fully, so an emptied playlist while it didn't is
  /// read as a loading problem and not as an edit.
  SyncedItems({
    required this.api,
    required this.libraryState,
    required this.machine,
    required this.userId,
    required this.server,
    required this.canSync,
    required this.saveLibraryState,
    required this.saveMachine,
    bool Function()? isLibraryComplete,
    DateTime Function()? clock,
    this.debounce = const Duration(seconds: 2),
  }) : isLibraryComplete =
           isLibraryComplete ??
           (() =>
               SongLibrary.isLoaded &&
               SongLibrary.isComplete &&
               SongLibrary.songs.isNotEmpty),
       _clock = clock ?? DateTime.now;

  /// Re-plans after a stale base before giving up until the next run.
  static const maxAttempts = 3;

  /// The sync routes.
  final SyncApi api;

  /// The loaded library sync state (`SyncState.data`).
  final SyncStateData Function() libraryState;

  /// The loaded machine settings (`SyncState.machine`).
  final MachineSettings Function() machine;

  /// The signed-in account's id, or `null`.
  final int? Function() userId;

  /// The server the account is on.
  final String Function() server;

  /// Whether items may sync now.
  final bool Function() canSync;

  /// Schedules a write of the library state (`SyncState.save`).
  final void Function() saveLibraryState;

  /// Writes the machine file (`SyncState.saveMachine`).
  final Future<void> Function() saveMachine;

  /// Whether the song library loaded fully.
  final bool Function() isLibraryComplete;

  /// Wait after the last local change before pushing it.
  final Duration debounce;

  final DateTime Function() _clock;
  final _timers = <_Kind, Timer>{};
  final _listeners = <(Listenable, VoidCallback)>[];
  StreamSubscription<String>? _settingsSubscription;
  Future<void> _chain = Future<void>.value();
  // True while sync writes playlists and themes it pulled, so the change
  // hooks don't push them straight back
  bool _applying = false;

  // Settings values sync wrote and whose change event hasn't arrived yet
  final _appliedValues = <String, Object?>{};

  //#region Hooks

  /// Hooks the local change points: a changed playlist, synced setting or
  /// theme is pushed [debounce] after it settles. Call once.
  void install() {
    if (_settingsSubscription != null) return;
    _listen(Playlists.listenable, () => _schedule(_Kind.playlists));
    _listen(Themes.listenable, () => _schedule(_Kind.themes));
    _settingsSubscription = Settings.events.changed.listen(_onSettingChanged);
  }

  void _listen(Listenable listenable, VoidCallback callback) {
    listenable.addListener(callback);
    _listeners.add((listenable, callback));
  }

  /// Stops the timers and the change hooks.
  @override
  void stop() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    for (final (listenable, callback) in _listeners) {
      listenable.removeListener(callback);
    }
    _listeners.clear();
    unawaited(_settingsSubscription?.cancel());
    _settingsSubscription = null;
  }

  // The events of Settings arrive after the change, so a value sync wrote
  // is recognised by what it wrote, not by a flag
  void _onSettingChanged(String key) {
    if (!_syncedKeys.contains(key)) return;
    if (_appliedValues.containsKey(key) &&
        jsonEquals(Settings.raw(key), _appliedValues[key])) {
      _appliedValues.remove(key);
      return;
    }
    _appliedValues.remove(key);
    final times = _times()..[key] = _clock().millisecondsSinceEpoch;
    Settings.setRaw(SettingKeys.settingsUpdatedAt.name, times);
    _schedule(_Kind.settings);
  }

  void _schedule(_Kind kind) {
    if (_applying || userId() == null) return;
    _timers[kind]?.cancel();
    _timers[kind] = Timer(debounce, () {
      _timers.remove(kind);
      unawaited(_run([kind]).catchError((Object _) {}));
    });
  }

  //#endregion

  //#region Run

  /// Syncs every kind of item. Throws the first failure after the others
  /// ran.
  @override
  Future<void> syncAll() => _run(_Kind.values);

  /// Runs [kinds] one after another, after every earlier run. Settings run
  /// after themes, so a synced theme choice finds its theme.
  Future<void> _run(List<_Kind> kinds) {
    final run = _chain.catchError((Object _) {}).then((_) async {
      if (!canSync() || userId() == null) return;
      _resetItemsForAccount();
      Object? failure;
      for (final kind in kinds) {
        if (kind != _Kind.playlists && !machine().syncSettings) continue;
        try {
          switch (kind) {
            case _Kind.playlists:
              await _syncPlaylists();
            case _Kind.themes:
              await _syncThemes();
            case _Kind.settings:
              await _syncSettings();
          }
        } on Object catch (error) {
          failure ??= error;
        }
      }
      saveLibraryState();
      await saveMachine();
      if (failure != null) throw failure;
    });
    _chain = run.catchError((Object _) {});
    return run;
  }

  /// The machine's item state belongs to one account; start over for
  /// another one.
  void _resetItemsForAccount() {
    final items = machine().items;
    if (items.userId == userId() && items.server == server()) return;
    machine().items = MachineItems(userId: userId(), server: server());
  }

  //#endregion

  //#region Store

  /// Remembers the manifests of [changes] (a `changes?since` page) as the
  /// remote side of each item. With [fullResync], the page was the complete
  /// listing, so live items it didn't mention were deleted there.
  @override
  void store(List<SyncChange> changes, {bool fullResync = false}) {
    _resetItemsForAccount();
    final items = machine().items;
    final seenPlaylists = <String>{};
    final seenThemes = <String>{};
    for (final change in changes) {
      switch (change) {
        case PlaylistChange(:final manifest):
          seenPlaylists.add(manifest.id);
          final state = libraryState().playlists.putIfAbsent(
            manifest.id,
            PlaylistSyncState.new,
          );
          if (state.remote == null || state.remote!.rev <= manifest.rev) {
            state.remote = manifest;
          }
        case SettingsChange(:final manifest):
          if (items.settings == null || items.settings!.rev <= manifest.rev) {
            items.settings = manifest;
          }
        case ThemeChange(:final manifest):
          seenThemes.add(manifest.id);
          final state = items.themes.putIfAbsent(
            manifest.id,
            ThemeSyncState.new,
          );
          if (state.remote == null || state.remote!.rev <= manifest.rev) {
            state.remote = manifest;
          }
        default:
          break; // A kind this client doesn't sync
      }
    }
    if (fullResync) {
      final now = _clock().millisecondsSinceEpoch;
      for (final entry in libraryState().playlists.entries) {
        final remote = entry.value.remote;
        if (remote != null &&
            !remote.deleted &&
            !seenPlaylists.contains(entry.key)) {
          entry.value.remote = PlaylistManifest(
            id: remote.id,
            rev: remote.rev,
            name: remote.name,
            songs: remote.songs,
            background: remote.background,
            applyBackground: remote.applyBackground,
            songBackground: remote.songBackground,
            position: remote.position,
            updatedAt: remote.updatedAt,
            deleted: true,
            deletedAt: now,
          );
        }
      }
      for (final entry in items.themes.entries) {
        final remote = entry.value.remote;
        if (remote != null &&
            !remote.deleted &&
            !seenThemes.contains(entry.key)) {
          entry.value.remote = ThemeManifest(
            id: remote.id,
            rev: remote.rev,
            data: remote.data,
            updatedAt: remote.updatedAt,
            files: const {},
            deleted: true,
            deletedAt: now,
          );
        }
      }
    }
    saveLibraryState();
    unawaited(saveMachine().catchError((Object _) {}));
  }

  //#endregion

  //#region Playlists

  Future<void> _syncPlaylists() async {
    // A failed load must never read as "the user deleted these playlists"
    final trustLocal = !Playlists.hasLoadFailure;
    final libraryComplete = isLibraryComplete();
    final states = libraryState().playlists;
    final ids = {
      for (final playlist in Playlists.all) playlist.id,
      ...states.keys,
    };
    final assets = _AssetCache(api);
    final changes = _PlaylistChanges();

    for (final id in ids) {
      for (var attempt = 0; attempt < maxAttempts; attempt++) {
        try {
          await _syncPlaylist(id, trustLocal, libraryComplete, assets, changes);
          break;
        } on _StaleItem {
          // Plan again against the manifest that was just stored
        }
      }
    }

    if (!changes.isEmpty) {
      _applying = true;
      try {
        await Playlists.applySynced(
          added: changes.added,
          removed: changes.removed,
        );
      } finally {
        _applying = false;
      }
    }
  }

  Future<void> _syncPlaylist(
    String id,
    bool trustLocal,
    bool libraryComplete,
    _AssetCache assets,
    _PlaylistChanges changes,
  ) async {
    final states = libraryState().playlists;
    final state = states.putIfAbsent(id, PlaylistSyncState.new);
    final playlist = Playlists.byId(id);
    final local = playlist == null ? null : _versionOf(playlist);
    final remoteManifest = state.remote != null && !state.remote!.deleted
        ? state.remote
        : null;
    final remote = remoteManifest == null
        ? null
        : _versionOfManifest(remoteManifest);
    final base = state.base;

    // An emptied playlist while the library is incomplete is a loading
    // problem, not an edit
    if (local != null &&
        local.songs.isEmpty &&
        (base?.songs.length ?? remote?.songs.length ?? 0) > 0 &&
        (!libraryComplete || !trustLocal)) {
      return;
    }

    if (local != null && remote == null) {
      if (base != null &&
          state.remote != null &&
          state.remote!.deleted &&
          !playlistChanged(base, local)) {
        // Deleted on another device, unchanged here
        changes.removed.add(playlist!);
        states.remove(id);
        return;
      }
      // New here, or edited here after another device deleted it (the edit
      // wins)
      await _pushPlaylist(
        id,
        local,
        state.remote != null && !state.remote!.deleted
            ? state.remote!.rev
            : null,
        assets,
      );
      return;
    }

    if (local == null && remote != null) {
      if (base != null && trustLocal && state.baseRev == remoteManifest!.rev) {
        // Deleted here, unchanged there
        final result = await api.deletePlaylist(
          id,
          baseRev: remoteManifest.rev,
        );
        if (result case SyncRefused(:final refusal)) {
          if (refusal is StaleBaseRefusal<PlaylistManifest>) {
            state.remote = refusal.current ?? state.remote;
            throw const _StaleItem();
          }
          throw SyncException(refusal.message);
        }
        states.remove(id);
        return;
      }
      // New there, changed there after it was deleted here (the change
      // wins), or lost by a failed local load
      await _pullPlaylistAssets(remote, assets);
      changes.added.add(_playlistFrom(id, remote));
      _storePlaylistBase(state, remote, remoteManifest!.rev);
      return;
    }

    if (local == null || remote == null) {
      states.remove(id);
      return;
    }

    final result = mergePlaylist(base, local, remote);
    var rev = remoteManifest!.rev;
    if (result.push) {
      rev = await _pushPlaylist(id, result.merged, remoteManifest.rev, assets);
    }
    if (result.pull) {
      await _pullPlaylistAssets(result.merged, assets);
      _apply(playlist!, result.merged);
      changes.edited = true;
    }
    _storePlaylistBase(state, result.merged, rev);
  }

  Future<int> _pushPlaylist(
    String id,
    PlaylistVersion version,
    int? baseRev,
    _AssetCache assets,
  ) async {
    await _pushPlaylistAssets(version, assets);
    final position = Playlists.all.indexWhere((playlist) => playlist.id == id);
    final request = PlaylistCommitRequest(
      baseRev: baseRev,
      name: version.name,
      songs: [
        for (final uid in version.songs)
          if (uid.isNotEmpty) uid,
      ],
      background: version.background,
      applyBackground: version.applyBackground,
      songBackground: version.songBackground,
      position: position < 0 ? 0 : position,
      updatedAt: version.updatedAt == 0
          ? _clock().millisecondsSinceEpoch
          : version.updatedAt,
    );
    final state = libraryState().playlists.putIfAbsent(
      id,
      PlaylistSyncState.new,
    );
    final result = await api.commitPlaylist(id, request);
    switch (result) {
      case SyncRefused(:final refusal):
        if (refusal is StaleBaseRefusal<PlaylistManifest>) {
          final current = refusal.current;
          state.remote =
              current ??
              (state.remote == null ? null : _tombstoneOf(state.remote!));
          throw const _StaleItem();
        }
        throw SyncException(refusal.message);
      case SyncOk(:final value):
        state.remote = value.manifest;
        _storePlaylistBase(state, version, value.rev);
        return value.rev;
    }
  }

  PlaylistManifest _tombstoneOf(PlaylistManifest manifest) => PlaylistManifest(
    id: manifest.id,
    rev: manifest.rev,
    name: manifest.name,
    songs: manifest.songs,
    background: manifest.background,
    applyBackground: manifest.applyBackground,
    songBackground: manifest.songBackground,
    position: manifest.position,
    updatedAt: manifest.updatedAt,
    deleted: true,
    deletedAt: _clock().millisecondsSinceEpoch,
  );

  void _storePlaylistBase(
    PlaylistSyncState state,
    PlaylistVersion version,
    int rev,
  ) {
    state.base = PlaylistVersion(
      name: version.name,
      songs: [...version.songs],
      background: version.background,
      applyBackground: version.applyBackground,
      songBackground: {...version.songBackground},
      updatedAt: version.updatedAt,
    );
    state.baseRev = rev;
    saveLibraryState();
  }

  /// The playlist as sync sees it. A background that is an absolute path
  /// (older files) isn't a synced asset and counts as none.
  PlaylistVersion _versionOf(Playlist playlist) => PlaylistVersion(
    name: playlist.name,
    songs: [...playlist.songList],
    background: _isAssetName(playlist.background) ? playlist.background : null,
    applyBackground: playlist.applyBackground,
    songBackground: {
      for (final entry in playlist.songBackground.entries)
        if (_isAssetName(entry.value)) entry.key: entry.value,
    },
    updatedAt: playlist.lastModified.millisecondsSinceEpoch,
  );

  PlaylistVersion _versionOfManifest(PlaylistManifest manifest) =>
      PlaylistVersion(
        name: manifest.name,
        songs: [...manifest.songs],
        background: manifest.background,
        applyBackground: manifest.applyBackground,
        songBackground: {...manifest.songBackground},
        updatedAt: manifest.updatedAt,
      );

  Playlist _playlistFrom(String id, PlaylistVersion version) => Playlist(
    id: id,
    name: version.name,
    songList: [...version.songs],
    background: version.background,
    applyBackground: version.applyBackground,
    songBackground: {...version.songBackground},
    lastModified: DateTime.fromMillisecondsSinceEpoch(version.updatedAt),
  );

  void _apply(Playlist playlist, PlaylistVersion version) {
    playlist
      ..name = version.name
      ..background = version.background
      ..applyBackground = version.applyBackground
      ..lastModified = DateTime.fromMillisecondsSinceEpoch(version.updatedAt);
    playlist.songList
      ..clear()
      ..addAll(version.songs);
    playlist.songBackground
      ..clear()
      ..addAll(version.songBackground);
  }

  bool _isAssetName(String? name) =>
      name != null &&
      name.isNotEmpty &&
      !name.contains("/") &&
      !name.contains("\\") &&
      name.length <= SyncV2.assetNameMaxLength;

  /// Background file names a playlist version references.
  Set<String> _backgroundNames(PlaylistVersion version) => {
    if (version.background != null) version.background!,
    ...version.songBackground.values,
  };

  /// Uploads the backgrounds the server doesn't have under that name and
  /// content.
  Future<void> _pushPlaylistAssets(
    PlaylistVersion version,
    _AssetCache assets,
  ) async {
    final names = _backgroundNames(version);
    final folder = Playlists.libraryFolder;
    if (names.isEmpty || folder == null) return;
    final remote = await assets.get();
    for (final name in names) {
      final bytes = await folder.readBytes(
        "${Playlists.backgroundFolder}/$name",
      );
      if (bytes == null) continue;
      final sha256 = crypto.sha256.convert(bytes).toString();
      if (remote[name]?.sha256 == sha256) continue;
      if ((await api.missingBlobs([sha256])).isNotEmpty) {
        final upload = await api.putBlob(
          sha256,
          ServerStreamBody(() => Stream.value(bytes), length: bytes.length),
        );
        if (upload case SyncRefused(:final refusal)) {
          throw SyncException(refusal.message);
        }
      }
      final put = await api.putAsset(
        AssetKind.playlistBackground,
        name,
        sha256,
      );
      switch (put) {
        case SyncRefused(:final refusal):
          throw SyncException(refusal.message);
        case SyncOk(:final value):
          remote[name] = value;
      }
    }
  }

  /// Downloads the backgrounds the version references that aren't here or
  /// differ.
  Future<void> _pullPlaylistAssets(
    PlaylistVersion version,
    _AssetCache assets,
  ) async {
    final names = _backgroundNames(version);
    final folder = Playlists.libraryFolder;
    if (names.isEmpty || folder == null || folder.isReadOnly) return;
    final remote = await assets.get();
    for (final name in names) {
      final entry = remote[name];
      if (entry == null) continue;
      final path = "${Playlists.backgroundFolder}/$name";
      final existing = await folder.readBytes(path);
      if (existing != null &&
          crypto.sha256.convert(existing).toString() == entry.sha256) {
        continue;
      }
      final bytes = await _readVerified(
        () => api.openAsset(AssetKind.playlistBackground, name),
        entry.sha256,
        name,
      );
      await folder.writeBytes(path, bytes);
    }
  }

  //#endregion

  //#region Settings

  static final Set<String> _syncedKeys = {
    for (final key in SettingKeys.all)
      if (key.isSynced) key.name,
  };

  Map<String, Object?> _times() {
    final stored = Settings.raw(SettingKeys.settingsUpdatedAt.name);
    return stored is Map ? Map<String, Object?>.of(stored.cast()) : {};
  }

  Map<String, int> _timesAsInts() => {
    for (final entry in _times().entries)
      if (entry.value is num) entry.key: (entry.value! as num).toInt(),
  };

  void _writeTimes(Map<String, int> times) =>
      Settings.setRaw(SettingKeys.settingsUpdatedAt.name, {...times});

  Future<void> _syncSettings() async {
    final items = machine().items;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final remote = items.settings;
      final times = _timesAsInts();
      final plan = planSettings(
        _syncedKeys,
        {
          for (final key in _syncedKeys)
            if (Settings.data.containsKey(key)) key: Settings.data[key],
        },
        times,
        remote?.values ?? const {},
      );

      for (final entry in plan.adopt.entries) {
        times[entry.key] = entry.value;
      }
      if (plan.pull.isNotEmpty) {
        for (final entry in plan.pull.entries) {
          _appliedValues[entry.key] = entry.value.value;
          Settings.setRaw(entry.key, entry.value.value);
          times[entry.key] = entry.value.updatedAt;
        }
        if (plan.pull.containsKey(SettingKeys.theme.name)) {
          Themes.applySetting();
        }
      }

      // A value over the server's cap would refuse the whole patch: keep it
      // local
      final push = {
        for (final entry in plan.push.entries)
          if (utf8.encode(jsonEncode(entry.value.value)).length <=
              SyncV2.settingValueMaxBytes)
            entry.key: entry.value,
      };
      if (push.isEmpty) {
        if (plan.adopt.isNotEmpty || plan.pull.isNotEmpty) {
          _writeTimes(times);
          await Settings.save();
        }
        return;
      }

      final result = await api.commitSettings(
        SettingsCommitRequest(baseRev: remote?.rev, values: push),
      );
      switch (result) {
        case SyncOk(:final value):
          items.settings = value.manifest;
          for (final entry in push.entries) {
            times[entry.key] = entry.value.updatedAt;
          }
          _writeTimes(times);
          await Settings.save();
          return;
        case SyncRefused(:final refusal):
          if (refusal is! StaleBaseRefusal<SettingsManifest>) {
            throw SyncException(refusal.message);
          }
          // The pulled values and adopted times are kept before planning
          // again against the newer manifest
          _writeTimes(times);
          final current = refusal.current;
          if (current != null) items.settings = current;
      }
    }
  }

  //#endregion

  //#region Themes

  /// Theme fields that name image files.
  static const _imageFields = ["backgroundImage", "sidepanelImage"];

  Future<void> _syncThemes() async {
    final items = machine().items;
    final local = {for (final theme in Themes.all) theme.name: theme};
    var changed = false;
    for (final id in {...local.keys, ...items.themes.keys}) {
      if (!_isValidThemeId(id)) continue;
      for (var attempt = 0; attempt < maxAttempts; attempt++) {
        try {
          if (await _syncTheme(id, local[id])) changed = true;
          break;
        } on _StaleItem {
          // Plan again against the manifest that was just stored
        }
      }
    }
    // The selected theme may be one that just arrived, or one that changed
    if (changed) Themes.applySetting();
  }

  bool _isValidThemeId(String id) =>
      id.isNotEmpty &&
      id.length <= SyncV2.themeIdMaxLength &&
      !id.contains(RegExp(r"[/\\\x00]")) &&
      id != "." &&
      id != ".." &&
      !const ["__proto__", "constructor", "prototype"].contains(id);

  /// Syncs one theme. Returns whether a local theme was written.
  Future<bool> _syncTheme(String id, ThemeModel? theme) async {
    final state = machine().items.themes.putIfAbsent(id, ThemeSyncState.new);
    final remote = state.remote != null && !state.remote!.deleted
        ? state.remote
        : null;
    final local = theme == null ? null : await _readTheme(theme);
    final localChanged = local != null && local.hash != state.baseHash;
    final remoteChanged = remote != null && remote.rev != state.baseRev;

    if (local != null &&
        (remote == null ||
            (localChanged &&
                (!remoteChanged || local.updatedAt >= remote.updatedAt)))) {
      // Deleted elsewhere, untouched here: keep it, but don't revive it
      if (!localChanged && state.remote != null && state.remote!.deleted) {
        return false;
      }
      await _pushTheme(id, local, state);
      return false;
    }
    if (remote != null && (local == null || remoteChanged)) {
      await _writeTheme(remote);
      final written = Themes.all.where((theme) => theme.name == id).firstOrNull;
      state
        ..baseRev = remote.rev
        ..baseHash = written == null ? null : (await _readTheme(written)).hash;
      return true;
    }
    return false;
  }

  /// A local theme as the server keeps it: `data` with the image fields
  /// naming files, plus those files' bytes and hashes.
  Future<_LocalTheme> _readTheme(ThemeModel theme) async {
    final data = theme.toJson()
      ..remove("name")
      ..remove("backgroundImage")
      ..remove("sidepanelImage");
    final files = <String, _ThemeFile>{};
    for (final field in _imageFields) {
      final value = field == "backgroundImage"
          ? theme.backgroundImage
          : theme.sidepanelImage;
      if (value == null || value.isEmpty) continue;
      final bytes = await Themes.readImage(theme, value);
      if (bytes == null) continue;
      final name = value.startsWith("data:")
          ? "${field == "backgroundImage" ? "background" : "sidepanel"}"
                ".${_extensionOfDataUrl(value)}"
          : value;
      files[name] = _ThemeFile(bytes, crypto.sha256.convert(bytes).toString());
      data[field] = name;
    }
    final hash = canonicalJson({
      "data": data,
      "files": {
        for (final entry in files.entries) entry.key: entry.value.sha256,
      },
    });
    return _LocalTheme(
      data: data,
      files: files,
      hash: hash,
      updatedAt: _clock().millisecondsSinceEpoch,
    );
  }

  String _extensionOfDataUrl(String url) {
    final mime = UriData.parse(url).mimeType;
    final extension = mime.contains("/") ? mime.split("/")[1] : "png";
    final clean = extension.replaceAll(RegExp(r"[^a-zA-Z0-9]"), "");
    return clean.isEmpty ? "png" : clean;
  }

  Future<void> _pushTheme(
    String id,
    _LocalTheme local,
    ThemeSyncState state,
  ) async {
    final missing = (await api.missingBlobs([
      for (final file in local.files.values) file.sha256,
    ])).toSet();
    for (final file in local.files.values) {
      if (!missing.contains(file.sha256)) continue;
      final bytes = file.bytes;
      final upload = await api.putBlob(
        file.sha256,
        ServerStreamBody(() => Stream.value(bytes), length: bytes.length),
      );
      if (upload case SyncRefused(:final refusal)) {
        throw SyncException(refusal.message);
      }
    }
    final remote = state.remote != null && !state.remote!.deleted
        ? state.remote
        : null;
    final result = await api.commitTheme(
      id,
      ThemeCommitRequest(
        baseRev: remote?.rev,
        data: local.data,
        updatedAt: local.updatedAt,
        files: {
          for (final entry in local.files.entries)
            entry.key: SyncFileEntry(
              sha256: entry.value.sha256,
              size: entry.value.bytes.length,
            ),
        },
      ),
    );
    switch (result) {
      case SyncRefused(:final refusal):
        if (refusal is StaleBaseRefusal<ThemeManifest>) {
          state.remote = refusal.current ?? state.remote;
          throw const _StaleItem();
        }
        throw SyncException(refusal.message);
      case SyncOk(:final value):
        state
          ..remote = value.manifest
          ..baseRev = value.rev
          ..baseHash = local.hash;
    }
  }

  /// Writes a theme from the server into the themes folder, with its images.
  Future<void> _writeTheme(ThemeManifest manifest) async {
    final ThemeModel theme;
    try {
      theme = ThemeModel.fromJson({...manifest.data, "name": manifest.id});
    } on Object catch (error) {
      throw SyncException(
        "The theme \"${manifest.id}\" from the cloud couldn't be read "
        "($error), so it wasn't applied.",
        cause: error,
      );
    }
    final images = <String, Uint8List>{};
    for (final name in {theme.backgroundImage, theme.sidepanelImage}) {
      final entry = name == null ? null : manifest.files[name];
      if (name == null || entry == null) continue;
      images[name] = await _readVerified(
        () => api.openThemeFile(manifest.id, name),
        entry.sha256,
        name,
      );
    }
    _applying = true;
    try {
      await Themes.save(theme, images: images);
    } finally {
      _applying = false;
    }
  }

  //#endregion

  /// Reads a response body and checks it hashes to [sha256].
  Future<Uint8List> _readVerified(
    Future<ServerResponse> Function() open,
    String sha256,
    String name,
  ) async {
    final ServerResponse response;
    try {
      response = await open();
    } on ServerException catch (error) {
      throw SyncException(
        "Downloading \"$name\" failed: ${error.message}",
        cause: error,
      );
    }
    final bytes = await response.readBytes();
    if (crypto.sha256.convert(bytes).toString() != sha256) {
      throw SyncException(
        "The downloaded \"$name\" doesn't match what the server listed, so "
        "it wasn't kept. It is tried again on the next sync.",
      );
    }
    return bytes;
  }
}

enum _Kind { playlists, themes, settings }

/// The plan was made against a rev that is no longer current: the newer
/// manifest is stored, plan again.
final class _StaleItem implements Exception {
  const _StaleItem();
}

/// The playlist changes of one run, applied locally and saved once.
final class _PlaylistChanges {
  final added = <Playlist>[];
  final removed = <Playlist>[];
  bool edited = false;

  bool get isEmpty => added.isEmpty && removed.isEmpty && !edited;
}

/// `GET /assets/playlist_background`, fetched once per run when a playlist
/// needs it.
final class _AssetCache {
  _AssetCache(this._api);

  final SyncApi _api;
  Future<Map<String, AssetEntry>>? _assets;

  Future<Map<String, AssetEntry>> get() => _assets ??= _api
      .listAssets(AssetKind.playlistBackground)
      .then((list) => {for (final asset in list) asset.name: asset});
}

final class _ThemeFile {
  const _ThemeFile(this.bytes, this.sha256);

  final Uint8List bytes;
  final String sha256;
}

final class _LocalTheme {
  const _LocalTheme({
    required this.data,
    required this.files,
    required this.hash,
    required this.updatedAt,
  });

  final Map<String, Object?> data;
  final Map<String, _ThemeFile> files;
  final String hash;
  final int updatedAt;
}
