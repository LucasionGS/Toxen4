import "package:toxen/toxen/server/server_transport.dart";

import "../../test/fakes/fake_admin_server.dart";

/// Sends the `/v3/admin` requests to a [FakeAdminServer] and the rest to
/// [other] (the fake sync server), so the account screens and the admin
/// screens share one server bundle.
///
/// The admin fake takes one bearer token; the login token of the other
/// server is swapped for it, so whoever signed in on [other] is the admin.
final class RoutedTransport implements ServerTransport {
  /// Creates the router.
  RoutedTransport({required this.other, required this.admin});

  /// Answers everything but the admin routes.
  final ServerTransport other;

  /// Answers the admin routes.
  final FakeAdminServer admin;

  @override
  Future<ServerResponse> send(ServerRequest request) {
    if (!request.uri.path.startsWith(FakeAdminServer.prefix)) {
      return other.send(request);
    }
    return admin.send(
      ServerRequest(
        request.method,
        request.uri,
        headers: {
          ...request.headers,
          "Authorization": "Bearer ${admin.userToken}",
        },
        body: request.body,
        abort: request.abort,
      ),
    );
  }

  @override
  void close() {
    other.close();
    admin.close();
  }
}
