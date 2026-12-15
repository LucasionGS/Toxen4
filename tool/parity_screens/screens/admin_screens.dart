import "dart:async";

import "package:toxen/components/admin/admin_controller.dart";
import "package:toxen/components/admin/admin_section.dart";
import "package:toxen/components/admin/admin_user_dialog.dart";
import "package:toxen/toxen/platform/secret_store.dart";
import "package:toxen/toxen/server/account.dart";
import "package:toxen/toxen/server/admin_types.dart";

import "../../../test/fakes/fake_admin_server.dart";
import "../parity_screen.dart";
import "conflicts_friends_screens.dart";

/// Setups of the admin section (P6c), by screen id. There is no Toxen3 side:
/// the section is new in Toxen4. The fake admin server holds invented data.
final Map<String, ParitySetUp> adminScreens = {
  "x-admin-locked": (context) async => _open(context, null),
  "x-admin-dashboard": (context) async => _open(context, AdminPage.dashboard),
  "x-admin-users": (context) async => _open(context, AdminPage.users),
  "x-admin-user-dialog": (context) async {
    await _open(context, AdminPage.users);
    await _openUserDialog(context);
  },
  "x-admin-extensions": (context) async => _open(context, AdminPage.extensions),
  "x-admin-audit": (context) async => _open(context, AdminPage.audit),
  "m-admin-locked": (context) async => _open(context, null),
  "m-admin-dashboard": (context) async => _open(context, AdminPage.dashboard),
  "m-admin-users": (context) async => _open(context, AdminPage.users),
  "m-admin-user-dialog": (context) async {
    await _open(context, AdminPage.users);
    await _openUserDialog(context);
  },
  "m-admin-extensions": (context) async => _open(context, AdminPage.extensions),
  "m-admin-audit": (context) async => _open(context, AdminPage.audit),
};

/// Signs in as an admin, fills the fake admin server, unlocks it for [page]
/// (`null` = leave it locked) and opens the section.
Future<void> _open(ParityContext context, AdminPage? page) async {
  final cloud = ParityCloud.current!;
  final client = cloud.services.client;
  await Account.init(client: client, secrets: MemorySecretStore());
  cloud.fake.addUser(
    email: "mira@example.test",
    name: "Mira",
    roles: const ["admin"],
  );
  final result = await Account.login("mira@example.test", "password");
  if (!result.isSuccess) throw StateError("The parity admin didn't sign in.");
  _fill(cloud.admin);
  final admin = cloud.services.admin;
  if (page != null) await admin.openSession(cloud.admin.password);
  AdminSection.startPage = page ?? AdminPage.dashboard;
  context.services.shell.openSection("admin");
  await context.settle();
}

Future<void> _openUserDialog(ParityContext context) async {
  final cloud = ParityCloud.current!;
  final user = AdminUser.fromJson(cloud.admin.users[2]);
  unawaited(
    showAdminUserDialog(
      context.context,
      api: cloud.services.admin,
      user: user,
      selfId: 1,
      onChanged: (_) {},
      onDeleted: () {},
    ),
  );
  await context.settle();
}

const _gib = 1 << 30;

void _fill(FakeAdminServer admin) {
  final names = [
    ("Mira", "admin", true),
    ("Rowan Hale", null, true),
    ("Ines Varga", null, false),
    ("Tobias Lind", null, false),
    ("Elio Marsh", null, true),
    ("Sasha Quill", null, false),
    ("Noor Aziz", null, false),
    ("Jonas Berg", null, false),
    ("Lena Moreau", null, true),
    ("Pia Okafor", null, false),
    ("Dario Costa", null, false),
    ("Yuki Tanabe", null, false),
  ];
  admin.users.clear();
  for (final (index, entry) in names.indexed) {
    final (name, role, premium) = entry;
    admin.addUser(
      id: index + 1,
      username: name,
      email: "${name.toLowerCase().replaceAll(" ", ".")}@example.test",
      roles: [?role],
      premium: premium,
      trackCount: 12 + index * 17,
      usedStorage: (210 + index * 63) * 1024 * 1024,
      storageQuota: premium ? 10 * _gib : _gib,
      subscription: premium
          ? {
              "plan": "premium",
              "tier": "basic",
              "active": true,
              "expiresAt": "2027-02-01T00:00:00.000Z",
              "paddle": null,
            }
          : null,
    );
  }
  admin.stats = {
    "totalUsers": 1284,
    "premiumUsers": 212,
    "onlineUsers": 37,
    "totalTracks": 48210,
    "totalStorageBytes": 412 * _gib,
    "pendingExtensions": 2,
    "approvedExtensions": 19,
    "diskTotalBytes": 1000 * _gib,
    "diskFreeBytes": 463 * _gib,
    "generatedAt": "2026-12-15T12:00:00.000Z",
  };
  admin.extensions.clear();
  admin.addExtension(
    id: 1,
    name: "Neon Equaliser",
    version: "1.2.0",
    authorName: "Rowan Hale",
    description: "Adds a neon equaliser overlay with five colour palettes.",
  );
  admin.addExtension(
    id: 2,
    name: "Lyrics Karaoke",
    version: "0.9.1",
    authorName: "Ines Varga",
    description: "Highlights each lyric line while it is sung.",
  );
  admin.addExtension(
    id: 3,
    name: "Calm Rain",
    version: "2.0.0",
    status: "approved",
    authorName: "Elio Marsh",
    description: "Rain ambience under the music.",
    downloads: 1840,
  );
  admin.addExtension(
    id: 4,
    name: "Loud Mixer",
    version: "1.0.0",
    status: "rejected",
    authorName: "Tobias Lind",
    description: "A mixer that ignores the volume setting.",
    rejectionReason: "It overrides the user's volume.",
  );
  admin.audit.clear();
  admin
    ..addAudit(
      action: "session.open",
      actorName: "Mira",
      at: "2026-12-15T11:58:00.000Z",
    )
    ..addAudit(
      action: "extension.approve",
      actorName: "Mira",
      target: "store_extension:3",
      at: "2026-12-14T20:12:00.000Z",
    )
    ..addAudit(
      action: "user.premium.grant",
      actorName: "Mira",
      target: "user:5",
      detail: {"days": 365, "tier": "basic"},
      at: "2026-12-14T19:40:00.000Z",
    )
    ..addAudit(
      action: "extension.reject",
      actorName: "Mira",
      target: "store_extension:4",
      detail: {"reason": "It overrides the user's volume."},
      at: "2026-12-13T16:05:00.000Z",
    )
    ..addAudit(
      action: "user.quota",
      actorName: "Mira",
      target: "user:9",
      detail: {"quotaGb": 25},
      at: "2026-12-12T09:30:00.000Z",
    )
    ..addAudit(
      action: "user.roles",
      actorName: "Mira",
      target: "user:2",
      detail: {
        "roles": ["beta"],
      },
      at: "2026-12-11T14:20:00.000Z",
    );
}
