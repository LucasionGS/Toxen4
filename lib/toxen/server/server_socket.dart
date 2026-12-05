import "../sync/sync_v2.dart";
import "friends.dart";

/// The realtime connection to the Toxen server (Toxen3 `FriendSocket`):
/// friend presence, friend requests and sync change notifications.
///
/// `SocketIoServerSocket` is the real one. Tests use `FakeServerSocket`,
/// headless runs against `tool/fake_server/` use [NoServerSocket] (the sync
/// engine polls instead).
///
/// Streams are broadcast and survive [disconnect] and the next [connect].
abstract interface class ServerSocket {
  /// Whether the socket is connected right now.
  bool get isConnected;

  /// Opens the socket for [token] on [server] (the v1 base URL, `/api` is
  /// dropped). A second call while connected or reconnecting does nothing.
  void connect({
    required String server,
    required String token,
    required String deviceId,
  });

  /// Closes the socket and forgets the presences (logout).
  void disconnect();

  /// Tells friends what is playing. `null` clears it. Ignored while not
  /// connected.
  void sendNowPlaying(NowPlaying? nowPlaying);

  /// The last known presence of every friend.
  List<FriendPresence> get presences;

  /// The last known presence of the friend with [userId].
  FriendPresence? presenceOf(int userId);

  /// The whole list arrived (`friends_presence`, after connecting).
  Stream<List<FriendPresence>> get presencesReplaced;

  /// One friend came online, went offline or changed what they play.
  Stream<FriendPresence> get presenceChanged;

  /// Someone sent this account a friend request.
  Stream<Friendship> get friendRequest;

  /// Someone accepted this account's friend request.
  Stream<Friendship> get friendAccepted;

  /// A track, playlist, theme or the settings changed on the server.
  Stream<SyncChangedEvent> get syncChanged;

  /// The socket connected. `true` for a reconnect, `false` for the first
  /// connection since [connect].
  Stream<bool> get connected;
}

/// A [ServerSocket] that never connects.
final class NoServerSocket implements ServerSocket {
  /// Creates the socket.
  const NoServerSocket();

  @override
  bool get isConnected => false;

  @override
  void connect({
    required String server,
    required String token,
    required String deviceId,
  }) {}

  @override
  void disconnect() {}

  @override
  void sendNowPlaying(NowPlaying? nowPlaying) {}

  @override
  List<FriendPresence> get presences => const [];

  @override
  FriendPresence? presenceOf(int userId) => null;

  @override
  Stream<List<FriendPresence>> get presencesReplaced => const Stream.empty();

  @override
  Stream<FriendPresence> get presenceChanged => const Stream.empty();

  @override
  Stream<Friendship> get friendRequest => const Stream.empty();

  @override
  Stream<Friendship> get friendAccepted => const Stream.empty();

  @override
  Stream<SyncChangedEvent> get syncChanged => const Stream.empty();

  @override
  Stream<bool> get connected => const Stream.empty();
}
