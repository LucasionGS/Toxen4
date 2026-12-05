import "../sync/sync_api.dart";
import "friends_api.dart";
import "server_client.dart";
import "server_socket.dart";

/// Everything that talks to the Toxen server, created once in
/// `bootstrap.dart` and reached through `ToxenScope.of(context).server`.
///
/// Widgets use [friends], [client] (for billing) and [socket]; only the sync
/// engine uses [sync].
final class ServerServices {
  /// Creates the bundle.
  const ServerServices({
    required this.client,
    required this.sync,
    required this.friends,
    required this.socket,
  });

  /// The HTTP client every call goes through.
  final ServerClient client;

  /// The sync v2 routes.
  final SyncApi sync;

  /// The friends routes.
  final FriendsApi friends;

  /// The realtime connection.
  final ServerSocket socket;
}
