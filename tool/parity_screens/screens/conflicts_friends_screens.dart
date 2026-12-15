import "dart:async";
import "dart:typed_data";

import "package:toxen/cloud_sync.dart";
import "package:toxen/components/sync_conflicts/conflict_source.dart";
import "package:toxen/components/sync_conflicts/sync_conflict_modal.dart";
import "package:toxen/theme/kit/toxen_modal.dart";
import "package:toxen/toxen/platform/secret_store.dart";
import "package:toxen/toxen/server/account.dart";
import "package:toxen/toxen/server/friends.dart";
import "package:toxen/toxen/server/friends_api.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_services.dart";
import "package:toxen/toxen/sync/merge_types.dart";

import "../../../test/fakes/fake_admin_server.dart";
import "../../../test/fakes/fake_server_socket.dart";
import "../../../test/fakes/fake_sync_server.dart";
import "../parity_screen.dart";
import "../routed_transport.dart";

/// The in-memory server and socket of the screen being captured, so the
/// account, sync and friends screens never reach a real server. The runner
/// builds the services' server bundle from [createServices].
final class ParityCloud {
  ParityCloud._() {
    socket = FakeServerSocket(fake);
    services = CloudSync.createServices(
      transport: RoutedTransport(other: fake, admin: admin),
      socket: socket,
    );
  }

  /// The cloud of the screen being captured.
  static ParityCloud? current;

  /// Makes a fresh cloud and its server bundle.
  static ServerServices createServices() {
    current?.fake.close();
    final cloud = ParityCloud._();
    current = cloud;
    return cloud.services;
  }

  /// The fake server.
  final fake = FakeSyncServer();

  /// The fake admin routes (`/api/v3/admin`), signed in as whoever logs in
  /// on [fake].
  final admin = FakeAdminServer();

  /// The fake socket, connected to [fake].
  late final FakeServerSocket socket;

  /// The bundle the app talks to.
  late final ServerServices services;
}

/// Setups of the sync conflicts modal and the Friends panel, by screen id.
final Map<String, ParitySetUp> conflictsFriendsScreens = {
  "x-sync-conflicts": (context) async {
    final name =
        context.services.player.current?.displayName ?? "Glass Orchard";
    unawaited(
      showToxenModal<void>(
        context.context,
        title: "Review sync conflicts",
        size: ToxenModalSize.xl,
        builder: (modal) =>
            SyncConflictModal(source: _FixtureConflicts(_record(name))),
        footerBuilder: (modal) => const SyncConflictsFooter(),
      ),
    );
    await context.settle();
  },
  "x-friends": (context) async {
    final cloud = ParityCloud.current!;
    final fake = cloud.fake;
    final client = cloud.services.client;
    await Account.init(client: client, secrets: MemorySecretStore());

    fake.addUser(email: "mira@example.test", name: "Mira");
    final friends = {
      "rowan@example.test": "Rowan",
      "ines@example.test": "Ines",
      "tobias@example.test": "Tobias",
    };
    for (final entry in friends.entries) {
      fake.addUser(email: entry.key, name: entry.value);
    }
    fake.addUser(email: "elio@example.test", name: "Elio");

    FriendsApi apiOf(String email) => FriendsApi(
      ServerClient(
        transport: fake,
        readServer: () => client.server,
        readToken: () => fake.tokenFor(email),
        readDeviceId: () => "device-1",
        clientId: "toxen4-parity",
      ),
    );

    for (final email in friends.keys) {
      final request = await apiOf(email).sendRequest("mira@example.test");
      await apiOf("mira@example.test").accept(request.id);
    }
    await apiOf("elio@example.test").sendRequest("mira@example.test");

    final result = await Account.login("mira@example.test", "password");
    if (!result.isSuccess) {
      throw StateError("The parity account didn't sign in.");
    }
    cloud.socket.connect(
      server: client.server,
      token: Account.token!,
      deviceId: "device-1",
    );
    cloud.socket.emitPresences([
      FriendPresence(
        userId: fake.idOf("rowan@example.test")!,
        online: true,
        nowPlaying: const NowPlaying(
          artist: "Quill & Cog",
          title: "Glass Orchard",
        ),
      ),
      FriendPresence(userId: fake.idOf("ines@example.test")!, online: true),
      FriendPresence(userId: fake.idOf("tobias@example.test")!, online: false),
    ]);
    context.services.shell.openSection("friends");
    await context.settle();
  },
};

ConflictRecord _record(String songName) => ConflictRecord(
  id: "parity-conflict",
  uid: "pGlassOrchard004",
  songName: songName,
  createdAt: DateTime.now().millisecondsSinceEpoch - 5 * 60 * 1000,
  items: const [
    InfoConflict([
      InfoFieldConflict(
        field: "backgroundDim",
        winner: MergeSide.remote,
        hasLocal: true,
        local: 40,
        hasRemote: true,
        remote: 70,
      ),
      InfoFieldConflict(
        field: "visualizerPulseBackground",
        winner: MergeSide.local,
        hasLocal: true,
        local: true,
        hasRemote: true,
        remote: false,
      ),
      InfoFieldConflict(
        field: "year",
        winner: MergeSide.local,
        hasLocal: true,
        local: 2021,
        hasRemote: false,
      ),
    ]),
    FileConflict(
      kind: ConflictFileKind.text,
      path: "lyrics.srt",
      copyPath: "lyrics.conflict.srt",
      winner: MergeSide.local,
      local: FileVersion(sha256: "a", size: 214, mtimeMs: 1767225600000),
      remote: FileVersion(sha256: "b", size: 230, mtimeMs: 1767225000000),
    ),
  ],
);

/// A conflict record with fixture file contents and no engine.
final class _FixtureConflicts implements ConflictSource {
  _FixtureConflicts(this.record);

  final ConflictRecord record;

  static const _local = [
    "1",
    "00:00:12,000 --> 00:00:15,500",
    "Under the glass orchard",
    "",
    "2",
    "00:00:16,000 --> 00:00:19,000",
    "The lanterns burn slow",
    "",
    "3",
    "00:00:20,000 --> 00:00:24,000",
    "Hold on to the light",
  ];

  static const _remote = [
    "1",
    "00:00:12,000 --> 00:00:15,500",
    "Under the glass orchard",
    "",
    "2",
    "00:00:16,000 --> 00:00:19,000",
    "The lanterns burn low",
    "",
    "3",
    "00:00:20,000 --> 00:00:24,000",
    "Hold on to the light",
    "",
    "4",
    "00:00:25,000 --> 00:00:28,000",
    "Until the morning",
  ];

  @override
  List<ConflictRecord> conflicts({String? uid}) => [record];

  @override
  Stream<List<ConflictRecord>> get changes => const Stream.empty();

  @override
  Future<void> resolve(String id, List<ConflictChoice> choices) async {}

  @override
  Future<String?> readText(String uid, String path) async =>
      (path == "lyrics.srt" ? _local : _remote).join("\n");

  @override
  Future<Uint8List?> readBytes(String uid, String path) async => null;
}
