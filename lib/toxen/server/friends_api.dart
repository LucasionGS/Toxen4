import "friends.dart";
import "server_client.dart";

/// The v1 friends routes (`FRN-01`–`FRN-04`). Every call needs a session
/// and throws a `ServerException` whose message is the server's `error`
/// text, ready for `Notify.error`.
final class FriendsApi {
  /// Creates the API over [client].
  const FriendsApi(this.client);

  /// Sends the requests.
  final ServerClient client;

  /// `GET /friends`.
  Future<FriendsList> list() {
    // TODO(builder): sendJson GET.
    throw UnimplementedError();
  }

  /// `POST /friends/request {email}`.
  Future<Friendship> sendRequest(String email) {
    // TODO(builder): sendJson POST.
    throw UnimplementedError();
  }

  /// `PUT /friends/:id/accept`.
  Future<Friendship> accept(int friendshipId) {
    // TODO(builder): sendJson PUT.
    throw UnimplementedError();
  }

  /// `PUT /friends/:id/decline`.
  Future<void> decline(int friendshipId) {
    // TODO(builder): sendJson PUT.
    throw UnimplementedError();
  }

  /// `DELETE /friends/:userId`.
  Future<void> remove(int friendUserId) {
    // TODO(builder): sendJson DELETE.
    throw UnimplementedError();
  }
}
