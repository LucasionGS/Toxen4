import "dart:async";

import "package:toxen/components/account/account_dialog.dart";
import "package:toxen/toxen/platform/secret_store.dart";
import "package:toxen/toxen/server/account.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";
import "package:toxen/toxen/server/storage_tier.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/song_location.dart";

import "../../../test/fakes/fake_sync_server.dart";
import "../parity_screen.dart";
import "settings_screens.dart";

/// Setups of the accounts and sync screens (`ACC-*`, `SYNC-02`, `SYNC-17`),
/// by screen id.
///
/// The signed-in screens log in to an in-memory [FakeSyncServer] with an
/// invented account, so nothing leaves the process. Sync never starts here,
/// so the Sync tab reads "Sync is off", as Toxen3 does for a stored user
/// whose engine hasn't started.
final Map<String, ParitySetUp> accountSyncScreens = {
  "n-login-modal": (context) async {
    await showAccountDialogFor(context);
  },
  "n-account-tab": (context) async {
    await _signIn();
    await openSettingsScreen(context, "account");
  },
  "n-sync-tab": (context) async {
    await _signIn();
    await openSettingsScreen(context, "sync");
  },
  // Paper Satellites and Lantern Season are in both places, Glass Orchard
  // only in the cloud
  "n-music-sync-badges": (context) async {
    await _signIn();
    _locate("pPaperSatell0002", SongLocation.both);
    _locate("pGlassOrchard004", SongLocation.cloudOnly);
    _locate("pLanternSeason07", SongLocation.both);
    await SongLibrary.sortBy(SongLibrary.sortOrder);
    context.services.shell.openSection("songPanel");
    await context.settle();
  },
};

/// Opens the account dialog of the app bar's user button.
Future<void> showAccountDialogFor(ParityContext context) async {
  unawaited(showAccountDialog(context.context));
  await context.settle();
}

void _locate(String uid, SongLocation location) {
  final song = SongLibrary.getSong(uid);
  if (song != null) song.location = location;
}

/// Signs in to a fake server, once.
Future<void> _signIn() async {
  if (Account.isLoggedIn) return;
  const email = "demo@example.invalid";
  final server = FakeSyncServer()
    ..addUser(
      email: email,
      name: "Demo Listener",
      password: "demo-password",
      tier: StorageTier.basic,
    );
  final client = ServerClient(
    transport: server,
    readServer: () => "http://fake.invalid/api",
    readToken: () => Account.token,
    readDeviceId: () => null,
    clientId: ServerConfig.clientId("0.0.0-parity"),
  );
  await Account.init(client: client, secrets: MemorySecretStore());
  await Account.login(email, "demo-password");
}
