import "dart:async";

import "package:flutter/foundation.dart";
import "package:socket_io_client/socket_io_client.dart" as io;

import "../sync/sync_v2.dart";
import "friends.dart";
import "server_socket.dart";

/// [ServerSocket] over `socket_io_client` (Engine.IO 4, socket.io 4.x).
///
/// Connects to the server root (the v1 URL without `/api`) with
/// `auth: {token}` as Toxen3 does. Reconnects never give up, because sync
/// relies on the socket to hear about changes from other devices, with a
/// slow backoff so a server that is down isn't hammered. The web build uses
/// the websocket transport only (the polling transport needs more CORS
/// headers, `docs/phase7-sync.md` §6).
final class SocketIoServerSocket implements ServerSocket {
  /// Creates a disconnected socket.
  SocketIoServerSocket();

  /// Longest wait between two reconnect attempts.
  static const _reconnectionDelayMax = 60 * 1000;

  io.Socket? _socket;
  final _presences = <int, FriendPresence>{};

  final _replaced = StreamController<List<FriendPresence>>.broadcast();
  final _changed = StreamController<FriendPresence>.broadcast();
  final _request = StreamController<Friendship>.broadcast();
  final _accepted = StreamController<Friendship>.broadcast();
  final _sync = StreamController<SyncChangedEvent>.broadcast();
  final _connected = StreamController<bool>.broadcast();

  @override
  bool get isConnected => _socket?.connected ?? false;

  @override
  void connect({
    required String server,
    required String token,
    required String deviceId,
  }) {
    if (_socket?.active ?? false) return;
    _socket?.dispose();
    final root = server.replaceFirst(RegExp(r"/api/?$"), "");
    final socket = io.io(
      root,
      io.OptionBuilder()
          .setAuth({"token": token})
          .setTransports(kIsWeb ? ["websocket"] : ["websocket", "polling"])
          .setReconnectionDelayMax(_reconnectionDelayMax)
          .disableAutoConnect()
          .enableForceNew()
          .build(),
    );
    _socket = socket;
    var connectedBefore = false;
    socket.onConnect((_) {
      debugPrint("ServerSocket: connected");
      _connected.add(connectedBefore);
      connectedBefore = true;
    });
    socket.onDisconnect((_) => debugPrint("ServerSocket: disconnected"));
    socket.onConnectError(
      (error) => debugPrint("ServerSocket: connection error: $error"),
    );
    for (final event in SyncSocketEvent.values) {
      socket.on(event.json, (data) {
        _guard(event.json, data, (map) {
          _sync.add(SyncChangedEvent.fromJson(map));
        });
      });
    }
    socket.on("friends_presence", (data) {
      if (data is! List) return;
      final list = <FriendPresence>[];
      for (final entry in data) {
        if (entry is! Map<String, Object?>) continue;
        try {
          final presence = FriendPresence.fromJson(entry);
          _presences[presence.userId] = presence;
          list.add(presence);
        } catch (error) {
          debugPrint("ServerSocket: bad friends_presence entry: $error");
        }
      }
      _replaced.add(list);
    });
    socket.on("friend_presence", (data) {
      _guard("friend_presence", data, (map) {
        final presence = FriendPresence.fromJson(map);
        _presences[presence.userId] = presence;
        _changed.add(presence);
      });
    });
    socket.on("friend_request", (data) {
      _guard("friend_request", data, (map) {
        _request.add(Friendship.fromJson(map));
      });
    });
    socket.on("friend_accepted", (data) {
      _guard("friend_accepted", data, (map) {
        _accepted.add(Friendship.fromJson(map));
      });
    });
    socket.connect();
  }

  /// Runs [handle] on [data] when it is a JSON object, and logs instead of
  /// throwing into the socket's event loop when it isn't what Toxen expects.
  void _guard(
    String event,
    Object? data,
    void Function(Map<String, Object?> map) handle,
  ) {
    if (data is! Map<String, Object?>) return;
    try {
      handle(data);
    } catch (error) {
      debugPrint("ServerSocket: bad $event payload: $error");
    }
  }

  @override
  void disconnect() {
    _socket?.dispose();
    _socket = null;
    _presences.clear();
  }

  @override
  void sendNowPlaying(NowPlaying? nowPlaying) {
    final socket = _socket;
    if (socket == null || !socket.connected) return;
    socket.emit("now_playing", nowPlaying?.toJson());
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
