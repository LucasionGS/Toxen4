import "dart:async";

import "package:flutter/foundation.dart";

import "components/about/app_version.dart";
import "toxen/platform/sub_folder_access.dart";
import "toxen/platform/toxen_platform.dart";
import "toxen/server/account.dart";
import "toxen/server/admin_api.dart";
import "toxen/server/friends_api.dart";
import "toxen/server/http_server_transport.dart";
import "toxen/server/server_client.dart";
import "toxen/server/server_config.dart";
import "toxen/server/server_services.dart";
import "toxen/server/server_socket.dart";
import "toxen/server/server_transport.dart";
import "toxen/server/socket_io_server_socket.dart";
import "toxen/server/user.dart";
import "toxen/settings.dart";
import "toxen/song.dart";
import "toxen/song_library.dart";
import "toxen/storage/cloud_song_storage.dart";
import "toxen/storage/storage_selector.dart";
import "toxen/storage/syncable_song_storage.dart";
import "toxen/sync/http_sync_api.dart";
import "toxen/sync/sync_engine.dart";
import "toxen/sync/sync_state.dart";
import "toxen/sync/synced_items.dart";
import "toxen/toxen3_import_gate.dart";

/// Wires the account, the server connection and cloud sync into the app
/// (`docs/phase7-sync.md` §4). Created once by `bootstrap.dart`, which runs
/// [configure] before the library loads and [start] after it.
///
/// Signed out, sync is idle: the engine is disabled, the socket is closed
/// and the library has no cloud songs. Logging in starts all of it, logging
/// out stops it again. Every lifecycle change runs one at a time.
final class CloudSync {
  /// Creates the wiring around [services]. Nothing runs before [configure].
  CloudSync({required this.platform, required this.services});

  /// How often the server is probed while sync is offline, so queued jobs
  /// retry as soon as it answers again.
  static const reachabilityInterval = Duration(seconds: 30);

  /// How long startup waits for the stored session before it goes on. The
  /// keychain answers locally, but a Secret Service that never answers
  /// mustn't hold up the first frame; a late answer still signs in.
  static const sessionRestoreTimeout = Duration(seconds: 3);

  /// What the platform offers: app data folder and the secret store.
  final ToxenPlatform platform;

  /// The server client, sync and friends routes and the socket.
  final ServerServices services;

  final _subscriptions = <StreamSubscription<Object?>>[];
  Future<void> _chain = Future.value();
  Timer? _reachability;
  bool _probing = false;
  bool _refreshScheduled = false;
  // start ran, so library reloads and account changes may (re)start sync
  bool _started = false;
  // stop ran: lifecycle steps queued after it do nothing
  bool _stopping = false;
  // The library storage the engine was started on
  SyncableSongStorage? _engineStorage;
  CloudSongStorage? _cloud;
  // What the socket was last connected with
  ({String server, String token, String deviceId})? _socketSession;

  /// Creates the server bundle: an HTTP client that reads the server from
  /// the `remoteServer` setting ([ServerConfig.resolve]; with [dev] and
  /// nothing set, [ServerConfig.devServer]), the token from [Account] and the device id
  /// from `machine.json`. [transport] and [socket] default to the real
  /// ones.
  static ServerServices createServices({
    ServerTransport? transport,
    ServerSocket? socket,
    bool dev = false,
  }) {
    final client = ServerClient(
      transport: transport ?? HttpServerTransport(),
      readServer: () => ServerConfig.resolve(
        Settings.isLoaded ? Settings.get(SettingKeys.remoteServer) : null,
        dev: dev,
      ),
      readToken: () => Account.token,
      readDeviceId: () =>
          SyncState.isMachineLoaded ? SyncState.machine.deviceId : null,
      clientId: ServerConfig.clientId(appVersion),
    );
    return ServerServices(
      client: client,
      sync: HttpSyncApi(client),
      friends: FriendsApi(client),
      admin: AdminApi(client, accountChanges: Account.events.changed),
      socket: socket ?? SocketIoServerSocket(),
    );
  }

  //#region Lifecycle

  /// The startup step before the library loads: reads `machine.json`,
  /// configures the storages, the engine and the synced items, and
  /// restores the stored session (waiting at most
  /// [sessionRestoreTimeout]). Returns the step's detail line.
  Future<String> configure() async {
    await SyncState.loadMachine(platform.appData);

    final cloud = _cloud = CloudSongStorage(
      api: services.sync,
      cache: SubFolderAccess(platform.appData, "cache/cloud"),
    );
    StorageSelector.configure(library: () => SongLibrary.storage, cloud: cloud);
    SongLibrary.setDefaultCloud(cloud);

    SyncEngine.configure(
      api: services.sync,
      library: _LibraryAdapter(this),
      readServer: () => services.client.server,
    );
    final items = SyncedItems(
      api: services.sync,
      libraryState: () => SyncState.data,
      machine: () => SyncState.machine,
      userId: () => Account.user?.id,
      server: () => services.client.server,
      canSync: () => SyncEngine.canSyncItems,
      saveLibraryState: SyncState.save,
      saveMachine: SyncState.saveMachine,
    );
    items.install();
    SyncEngine.setItemHandler(items);

    _subscriptions.addAll([
      Account.events.changed.listen(_onAccountChanged),
      SyncEngine.events.song.listen(_onSongChanged),
      SongLibrary.events.loaded.listen((_) => _onLibraryLoaded()),
      services.socket.syncChanged.listen(SyncEngine.handleRemoteEvent),
      services.socket.connected.listen((reconnected) {
        if (reconnected) SyncEngine.handleReconnect();
      }),
    ]);

    final restore = Account.init(
      client: services.client,
      secrets: platform.secrets,
    );
    var restored = true;
    await restore.timeout(
      sessionRestoreTimeout,
      onTimeout: () => restored = false,
    );
    if (!restored) {
      // A late answer signs in like a login would
      unawaited(
        restore.then((_) => _onAccountChanged(Account.user)).catchError((
          Object error,
        ) {
          debugPrint("Cloud sync: couldn't restore the session. $error");
        }),
      );
      return "the stored session is still loading, ${services.client.server}";
    }
    final user = Account.user;
    final persistence = Account.isSessionPersistent
        ? ""
        : " (session not persistent)";
    return user == null
        ? "signed out, sync idle"
        : "signed in as ${user.name}$persistence, ${services.client.server}";
  }

  /// The startup step after the library loaded: loads `sync.json` for the
  /// signed-in account, joins its cloud songs, then starts the engine and
  /// the socket in the background. While the Toxen3 import holds the
  /// library read-only, sync waits for the writable reload. Returns the
  /// step's detail line.
  Future<String> start() async {
    _started = true;
    _reachability ??= Timer.periodic(
      reachabilityInterval,
      (_) => unawaited(_probe()),
    );
    if (Toxen3ImportGate.isHeld || SongLibrary.isReadOnly) {
      return "waiting for the Toxen3 import";
    }
    final storage = _libraryStorage;
    if (storage == null) return "no library, sync idle";
    if (!Account.isLoggedIn) {
      _serial(_startEngine);
      return "signed out, sync idle";
    }
    // The engine's view of the library (_LibraryAdapter) is this storage
    _engineStorage = storage;
    await SyncEngine.prepare();
    await SongLibrary.refreshCloud();
    final cloudOnly = SongLibrary.songs
        .where((song) => !song.location.local)
        .length;
    _serial(_startEngine);
    return "$cloudOnly cloud-only songs, syncing in the background";
  }

  /// Stops the engine and flushes `sync.json` and `machine.json` (app
  /// exit), then closes the socket. The account stays as it is.
  Future<void> stop() async {
    _stopping = true;
    _reachability?.cancel();
    _reachability = null;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    // Abort first: a lifecycle step may be waiting in the engine's start
    // (`GET /v2/me`, the startup pass), which only ends when aborted
    await SyncEngine.stop();
    await _chain;
    // A step that ran meanwhile may have started it again
    await SyncEngine.stop();
    // The engine skips its flush when it wasn't running, but state may
    // still have changed (uploads marked while sync was disabled)
    await SyncState.flush();
    services.socket.disconnect();
  }

  //#endregion

  //#region Wiring

  static SyncableSongStorage? get _libraryStorage {
    final storage = SongLibrary.storage;
    return storage is SyncableSongStorage ? storage : null;
  }

  /// Runs [step] after every lifecycle change before it. A failure is
  /// logged and doesn't block the next one.
  void _serial(Future<void> Function() step) {
    _chain = _chain.then((_) => _stopping ? null : step()).catchError((
      Object error,
    ) {
      debugPrint("Cloud sync: $error");
    });
  }

  /// Starts the engine on the loaded library (it disables itself while
  /// signed out) and connects the socket.
  Future<void> _startEngine() async {
    final storage = _libraryStorage;
    if (storage == null || SongLibrary.isReadOnly || _stopping) return;
    _engineStorage = storage;
    await SyncEngine.init();
    _updateSocket();
  }

  void _onAccountChanged(User? user) {
    // Downloads of the old account's files stop now, not when they finish.
    _cloud?.cancelDownloads();
    // Signed out, the socket closes now, whatever the steps below do
    if (!Account.isLoggedIn) _updateSocket();
    _serial(() async {
      try {
        if (_started && _engineStorage == null) {
          // Sync never started: the library was held or missing
          await _startEngine();
        } else {
          await SyncEngine.handleAccountChanged();
        }
        await SongLibrary.refreshCloud();
      } finally {
        if (!_stopping) _updateSocket();
      }
    });
  }

  /// A reload replaced the library storage (folder change, the writable
  /// reload after the Toxen3 import, a manual reload): the engine restarts
  /// on the new one, so it listens to the right storage's changes. Until it
  /// has, [_LibraryAdapter] shows the engine no library, so nothing on the
  /// new one is read against the old one's `sync.json`.
  void _onLibraryLoaded() {
    if (!_started) return;
    final storage = _libraryStorage;
    if (identical(storage, _engineStorage)) return;
    _serial(() async {
      await SyncEngine.stop();
      _engineStorage = null;
      if (storage == null ||
          SongLibrary.isReadOnly ||
          !identical(storage, _libraryStorage)) {
        return;
      }
      _engineStorage = storage;
      await SyncEngine.prepare();
      await SongLibrary.refreshCloud();
      await _startEngine();
    });
  }

  /// Keeps the library in step with what sync did to a song: the device
  /// copy sync wrote or deleted, and (coalesced) the cloud listing.
  void _onSongChanged(SyncSongChange change) {
    final local = change.local;
    if (local != null) {
      SongLibrary.putDeviceCopy(change.uid, local.info, dirname: local.dirname);
    } else {
      final remote = change.remote;
      SongLibrary.dropDeviceCopy(
        change.uid,
        cloudInfo: remote == null || remote.deleted
            ? null
            : CloudSongStorage.toSongInfo(remote),
      );
    }
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    Timer.run(() {
      _refreshScheduled = false;
      unawaited(
        SongLibrary.refreshCloud().catchError((Object error) {
          debugPrint("Cloud sync: couldn't list the cloud songs. $error");
        }),
      );
    });
  }

  /// Connects the socket while signed in and disconnects it otherwise. A
  /// socket opened for another session (token, server or device) is
  /// replaced.
  void _updateSocket() {
    final socket = services.socket;
    final token = Account.token;
    if (token == null || !SyncState.isMachineLoaded) {
      socket.disconnect();
      _socketSession = null;
      return;
    }
    final session = (
      server: services.client.server,
      token: token,
      deviceId: SyncState.machine.deviceId,
    );
    if (socket.isConnected && session == _socketSession) return;
    if (socket.isConnected) socket.disconnect();
    _socketSession = session;
    socket.connect(
      server: session.server,
      token: session.token,
      deviceId: session.deviceId,
    );
  }

  /// While sync is offline, asks the server whether it is back
  /// (`GET /v2/me`) and lets the engine retry when it is.
  Future<void> _probe() async {
    if (_probing || !SyncEngine.isRunning) return;
    if (SyncEngine.summary.state != SyncEngineState.offline) return;
    _probing = true;
    try {
      await services.sync.me().timeout(const Duration(seconds: 10));
      SyncEngine.handleOnline();
    } catch (error) {
      // Still offline; the next probe tries again
    } finally {
      _probing = false;
    }
  }

  //#endregion
}

/// [SongLibrary] as the engine sees it. While the library's storage isn't
/// the one the engine was started on (a reload replaced it and the engine
/// hasn't restarted yet), the engine sees no local library and an
/// incomplete one, so it never reads the new folder against the old
/// `sync.json` and deletes nothing from the cloud.
final class _LibraryAdapter implements SyncEngineLibrary {
  const _LibraryAdapter(this._owner);

  final CloudSync _owner;

  bool get _isEngineStorage {
    final storage = CloudSync._libraryStorage;
    return storage != null && identical(storage, _owner._engineStorage);
  }

  @override
  List<Song> get songs => SongLibrary.songs;

  @override
  Song? song(String uid) => SongLibrary.getSong(uid);

  @override
  bool get isComplete => SongLibrary.isComplete && _isEngineStorage;

  @override
  SyncableSongStorage? get localStorage =>
      _isEngineStorage ? CloudSync._libraryStorage : null;

  @override
  bool hasLocalCopy(Song song) => song.location.local;
}
