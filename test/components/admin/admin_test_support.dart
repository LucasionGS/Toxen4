import "package:toxen/toxen/server/admin_api.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";

import "../../fakes/fake_admin_server.dart";

/// A fake admin server with [userCount] users and an API over it.
///
/// [clock] is read by the server and the API, so a test moves time forward by
/// changing what it returns.
(FakeAdminServer, AdminApi) adminFixture({
  int userCount = 3,
  DateTime Function()? clock,
}) {
  final fake = FakeAdminServer(clock: clock);
  fake.addUser(id: 1, username: "Mira", roles: const ["admin"], premium: true);
  for (var id = 2; id <= userCount; id++) {
    fake.addUser(id: id, username: "User $id", trackCount: id);
  }
  final client = ServerClient(
    transport: fake,
    readServer: () => "https://fake.example.test/api",
    readToken: () => fake.userToken,
    readDeviceId: () => "device-1",
    clientId: ServerConfig.clientId("0.0.0-test"),
  );
  return (fake, AdminApi(client, clock: clock));
}
