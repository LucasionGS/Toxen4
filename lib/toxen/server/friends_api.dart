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
  Future<FriendsList> list() async {
    final answer = await client.sendJson("GET", client.v1("/friends"));
    return FriendsList.fromJson(answer.object);
  }

  /// `POST /friends/request {email}`.
  Future<Friendship> sendRequest(String email) async {
    final answer = await client.sendJson(
      "POST",
      client.v1("/friends/request"),
      json: {"email": email},
    );
    return Friendship.fromJson(answer.object);
  }

  /// `PUT /friends/:id/accept`.
  Future<Friendship> accept(int friendshipId) async {
    final answer = await client.sendJson(
      "PUT",
      client.v1("/friends/$friendshipId/accept"),
    );
    return Friendship.fromJson(answer.object);
  }

  /// `PUT /friends/:id/decline`.
  Future<void> decline(int friendshipId) async {
    await client.sendJson("PUT", client.v1("/friends/$friendshipId/decline"));
  }

  /// `DELETE /friends/:userId`.
  Future<void> remove(int friendUserId) async {
    await client.sendJson("DELETE", client.v1("/friends/$friendUserId"));
  }
}
