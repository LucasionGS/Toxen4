import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/admin/admin_access_listenable.dart";
import "package:toxen/components/sidepanel/sidepanel_sections.dart";
import "package:toxen/toxen/platform/secret_store.dart";
import "package:toxen/toxen/server/account.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";

import "../../fakes/fake_admin_server.dart";

const _server = "https://fake.example.test/api";

Future<void> _signIn(List<String> roles) async {
  final fake = FakeAdminServer();
  final client = ServerClient(
    transport: fake,
    readServer: () => _server,
    readToken: () => Account.token,
    readDeviceId: () => "device-1",
    clientId: ServerConfig.clientId("0.0.0-test"),
  );
  final secrets = MemorySecretStore();
  await secrets.write(
    Account.sessionKey,
    jsonEncode({
      "token": "user-token",
      "server": _server,
      "user": {
        "id": 1,
        "name": "Mira",
        "email": "mira@example.test",
        "roles": roles,
      },
    }),
  );
  await Account.init(client: client, secrets: secrets);
}

List<String> _ids() => [
  for (final section in visibleSidepanelSections) section.id,
];

void main() {
  tearDown(Account.reset);

  test("the Admin section is hidden from signed-out accounts", () {
    expect(AdminAccessListenable.instance.value, isFalse);
    expect(sidepanelSection("admin"), isNull);
    expect(_ids(), isNot(contains("admin")));
  });

  test("the Admin section is hidden from accounts without the role", () async {
    await _signIn(const ["beta"]);
    expect(Account.isLoggedIn, isTrue);
    expect(AdminAccessListenable.instance.value, isFalse);
    expect(_ids(), contains("friends"));
    expect(_ids(), isNot(contains("admin")));
  });

  test("an admin sees the section until they log out", () async {
    await _signIn(const ["admin"]);
    expect(AdminAccessListenable.instance.value, isTrue);
    expect(_ids(), contains("admin"));
    expect(sidepanelSection("admin")?.title, "Admin");

    var changes = 0;
    AdminAccessListenable.instance.addListener(() => changes++);
    await Account.logout();
    expect(changes, 1);
    expect(AdminAccessListenable.instance.value, isFalse);
    expect(_ids(), isNot(contains("admin")));
  });
}
