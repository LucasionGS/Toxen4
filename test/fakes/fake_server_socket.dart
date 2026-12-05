import "dart:async";

import "package:toxen/toxen/server/friends.dart";
import "package:toxen/toxen/server/server_socket.dart";
import "package:toxen/toxen/sync/sync_v2.dart";

import "fake_sync_server.dart";

/// A [ServerSocket] wired to a [FakeSyncServer]: the server's
/// `track:changed` and friend events reach the sockets of the account that
/// connected with a token of the fake server, synchronously.
///
/// Presence is driven by hand with [emitPresences] and [emitPresence].
final class FakeServerSocket implements ServerSocket {
  /// Creates a socket for [server].
  FakeServerSocket(this.server);

  /// The server whose events this socket receives.
  final FakeSyncServer server;

  /// What [sendNowPlaying] sent, oldest first (`null` clears).
  final sentNowPlaying = <NowPlaying?>[];

  StreamSubscription<FakeServerEvent>? _subscription;
  var _connectedBefore = false;
  var _isConnected = false;
  final _presences = <int, FriendPresence>{};

  final _replaced = StreamController<List<FriendPresence>>.broadcast();
  final _changed = StreamController<FriendPresence>.broadcast();
  final _request = StreamController<Friendship>.broadcast();
  final _accepted = StreamController<Friendship>.broadcast();
  final _sync = StreamController<SyncChangedEvent>.broadcast(sync: true);
  final _connected = StreamController<bool>.broadcast(sync: true);

  @override
  bool get isConnected => _isConnected;

  @override
  void connect({
    required String server,
    required String token,
    required String deviceId,
  }) {
    if (_isConnected) return;
    final userId = this.server.userIdOf(token);
    if (userId == null) return;
    _subscription = this.server.events
        .where((event) => event.userId == userId)
        .listen(_onEvent);
    _isConnected = true;
    _connected.add(_connectedBefore);
    _connectedBefore = true;
  }

  @override
  void disconnect() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _isConnected = false;
    _presences.clear();
  }

  /// Drops the connection and connects again: [connected] emits `true`.
  void simulateReconnect({
    required String server,
    required String token,
    required String deviceId,
  }) {
    disconnect();
    connect(server: server, token: token, deviceId: deviceId);
  }

  /// Delivers a `friends_presence` list.
  void emitPresences(List<FriendPresence> presences) {
    for (final presence in presences) {
      _presences[presence.userId] = presence;
    }
    _replaced.add(presences);
  }

  /// Delivers one `friend_presence`.
  void emitPresence(FriendPresence presence) {
    _presences[presence.userId] = presence;
    _changed.add(presence);
  }

  void _onEvent(FakeServerEvent event) {
    switch (event.name) {
      case "friend_request":
        _request.add(Friendship.fromJson(event.payload));
      case "friend_accepted":
        _accepted.add(Friendship.fromJson(event.payload));
      default:
        final isSync = SyncSocketEvent.values.any(
          (known) => known.json == event.name,
        );
        if (!isSync) return;
        final payload = event.payload;
        _sync.add(
          SyncChangedEvent(
            kind: payload["kind"]! as String,
            id: (payload["uid"] ?? payload["id"]) as String?,
            rev: (payload["rev"]! as num).toInt(),
            deleted: payload["deleted"] == true,
            origin: payload["origin"] as String?,
          ),
        );
    }
  }

  @override
  void sendNowPlaying(NowPlaying? nowPlaying) {
    if (_isConnected) sentNowPlaying.add(nowPlaying);
  }

  @override
  List<FriendPresence> get presences => _presences.values.toList();

  @override
  FriendPresence? presenceOf(int userId) => _presences[userId];

  @override
  Stream<List<FriendPresence>> get presencesReplaced => _replaced.stream;

  @override
  Stream<FriendPresence> get presenceChanged => _changed.stream;

  @override
  Stream<Friendship> get friendRequest => _request.stream;

  @override
  Stream<Friendship> get friendAccepted => _accepted.stream;

  @override
  Stream<SyncChangedEvent> get syncChanged => _sync.stream;

  @override
  Stream<bool> get connected => _connected.stream;
}
