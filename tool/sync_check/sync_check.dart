// Headless round trip of accounts and cloud sync in the real app: starts it
// through `bootstrap()` and `ToxenApp` like `lib/main.dart`, against
// `tool/fake_server` (see `run.sh`), then logs in as the seeded user, waits
// for the fixture songs to upload, edits a title on this device and on the
// "server" (another device's commit through the fake server's admin route),
// and checks that each side got the other's change. Prints a PASS/FAIL table
// and exits 1 when anything failed.
//
// Build: flutter build linux -t tool/sync_check/sync_check.dart
// Run:   tool/sync_check/run.sh (builds, starts the fake server, makes the
//        scratch home and the fixture library, runs this under Xvfb with the
//        silent ALSA device and a private D-Bus session)
//
// The fake server has no socket, so this harness hands bootstrap a socket of
// its own and sends the `track:changed` event the real server would send
// after the other device's commit. Refuses to run unless HOME is inside
// build/.
import "dart:async";
import "dart:convert";
import "dart:io";

import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:toxen/bootstrap.dart";
import "package:toxen/toxen/server/account.dart";
import "package:toxen/toxen/server/friends.dart";
import "package:toxen/toxen/server/server_socket.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/sync/sync_engine.dart";
import "package:toxen/toxen/sync/sync_v2.dart";
import "package:toxen/toxen_app.dart";

/// The fixture songs `run.sh` writes.
const _songA = "SyncCheckSongA01";
const _songB = "SyncCheckSongB02";

/// The seeded fake server account.
const _email = "alice@example.test";
const _password = "password";

const _localTitle = "Edited on this device";
const _remoteTitle = "Edited on another device";
const _otherDevice = "sync-check-other-device";

final _results = <({String name, bool passed, String detail})>[];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final home = Platform.environment["HOME"] ?? "";
  if (!p.isWithin(p.absolute("build"), home)) {
    stderr.writeln("Refusing to run: HOME ($home) must be inside build/.");
    exit(2);
  }

  final socket = _CheckSocket();
  final StartupResult startup;
  try {
    startup = await bootstrap(socket: socket);
  } catch (error) {
    stderr.writeln("Startup failed: $error");
    exit(1);
  }
  if (startup.platform.isDesktop) await startup.platform.window.init();
  runApp(ToxenApp(startup: startup));

  try {
    await _drive(startup, socket);
  } catch (error, stack) {
    _report("harness", false, "$error\n$stack");
  }
  try {
    await startup.cloudSync.stop().timeout(const Duration(seconds: 5));
  } catch (error) {
    _report("stop", false, "$error");
  }
  _printTable();
  await stdout.flush();
  exit(_results.every((result) => result.passed) ? 0 : 1);
}

Future<void> _drive(StartupResult startup, _CheckSocket socket) async {
  for (final step in startup.steps) {
    if (step.name == "Sync" || step.name == "Cloud" || step.name == "Library") {
      _report(
        "startup ${step.name}",
        step.isSuccess,
        step.error ?? step.detail ?? "",
      );
    }
  }
  _report(
    "signed out at start",
    !Account.isLoggedIn && !SyncEngine.isRunning,
    "engine running: ${SyncEngine.isRunning}",
  );

  final server = startup.server.client.server;
  final admin = Uri.parse(server.replaceFirst(RegExp(r"/api$"), "/admin/"));

  // Log in
  final login = await Account.login(_email, _password);
  _report("login", login.isSuccess, login.isSuccess ? _email : "$login");
  if (!login.isSuccess) return;
  final running = await _waitFor(
    () async => SyncEngine.isRunning && socket.isConnected,
    const Duration(seconds: 15),
  );
  _report(
    "sync starts on login",
    running,
    "engine running: ${SyncEngine.isRunning}, socket: ${socket.isConnected}",
  );

  // Device songs only go to the cloud when the user uploads them (Toxen3
  // "Upload to cloud"): one waits for the upload, one is queued
  try {
    await SyncEngine.uploadToCloud(SongLibrary.getSong(_songA)!);
    _report("upload to cloud", true, _songA);
  } catch (error) {
    _report("upload to cloud", false, "$_songA: $error");
  }
  SyncEngine.markForUpload(_songB);
  final uploaded = await _waitFor(() async {
    for (final uid in [_songA, _songB]) {
      if (SyncEngine.statusOf(uid).status != SyncStatus.synced) return false;
      if (await _track(admin, uid) == null) return false;
    }
    return true;
  }, const Duration(seconds: 90));
  _report(
    "both songs uploaded",
    uploaded,
    [
      for (final uid in [_songA, _songB])
        "$uid ${SyncEngine.statusOf(uid).status.name}",
    ].join(", "),
  );
  if (!uploaded) return;

  // A title edited here reaches the server
  final songA = SongLibrary.getSong(_songA)!;
  songA.title = _localTitle;
  await SongLibrary.saveSong(songA);
  String? serverTitle;
  final pushed = await _waitFor(() async {
    final info = (await _track(admin, _songA))?["info"];
    serverTitle = info is Map ? "${info["title"]}" : null;
    return serverTitle == _localTitle;
  }, const Duration(seconds: 45));
  _report("local edit pushed", pushed, "server title: \"$serverTitle\"");

  // A title edited on another device reaches this one
  final songB = SongLibrary.getSong(_songB)!;
  final track = await _track(admin, _songB);
  final info = track?["info"];
  final commit = await _post(admin.resolve("commit-as"), {
    "device": _otherDevice,
    "email": _email,
    "uid": _songB,
    "info": {if (info is Map) ...info, "title": _remoteTitle},
  });
  final rev = commit.body is Map ? (commit.body! as Map)["rev"] : null;
  _report(
    "other device commits",
    commit.status == 200 && rev is int,
    "HTTP ${commit.status}, rev $rev",
  );
  if (rev is! int) return;
  socket.emit(
    SyncChangedEvent(
      kind: "track",
      id: _songB,
      rev: rev,
      deleted: false,
      origin: _otherDevice,
    ),
  );
  String? diskTitle;
  final pulled = await _waitFor(() async {
    final current = SongLibrary.getSong(_songB);
    final file = File(
      p.join(
        Settings.get(SettingKeys.libraryDirectory)!,
        songB.paths.dirname!,
        "info.json",
      ),
    );
    final stored = jsonDecode(await file.readAsString());
    diskTitle = stored is Map ? "${stored["title"]}" : null;
    return current?.title == _remoteTitle && diskTitle == _remoteTitle;
  }, const Duration(seconds: 45));
  _report(
    "server edit pulled",
    pulled,
    "library title: \"${SongLibrary.getSong(_songB)?.title}\", "
        "info.json title: \"$diskTitle\"",
  );
  _report(
    "song updated in place",
    identical(SongLibrary.getSong(_songB), songB),
    "same Song object after the pull",
  );

  // Logging out stops sync
  await Account.logout();
  final stopped = await _waitFor(
    () async => !SyncEngine.isRunning && !socket.isConnected,
    const Duration(seconds: 15),
  );
  _report(
    "sync stops on logout",
    stopped,
    "engine running: ${SyncEngine.isRunning}, socket: ${socket.isConnected}",
  );
}

//#region Helpers

void _report(String name, bool passed, String detail) {
  _results.add((name: name, passed: passed, detail: detail));
  stdout.writeln("[sync_check] ${passed ? "PASS" : "FAIL"} $name: $detail");
}

void _printTable() {
  final width = _results.fold(
    5,
    (width, result) => result.name.length > width ? result.name.length : width,
  );
  stdout.writeln("[sync_check]");
  stdout.writeln("[sync_check] ${"Check".padRight(width)}  Result  Detail");
  for (final result in _results) {
    stdout.writeln(
      "[sync_check] ${result.name.padRight(width)}  "
      "${(result.passed ? "PASS" : "FAIL").padRight(6)}  "
      "${result.detail.split("\n").first}",
    );
  }
  final failed = _results.where((result) => !result.passed).length;
  stdout.writeln(
    "[sync_check] ${failed == 0 ? "All ${_results.length} checks passed." : "$failed of ${_results.length} checks failed."}",
  );
}

/// Polls [test] every 200 ms until it holds or [timeout] passes.
Future<bool> _waitFor(Future<bool> Function() test, Duration timeout) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    try {
      if (await test()) return true;
    } on Exception {
      // Not there yet
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  return false;
}

/// The fake server's manifest of the track [uid], or `null`.
Future<Map<String, Object?>?> _track(Uri admin, String uid) async {
  final answer = await _request(
    "GET",
    admin
        .resolve("track")
        .replace(queryParameters: {"email": _email, "uid": uid}),
  );
  final body = answer.body;
  return answer.status == 200 && body is Map<String, Object?> ? body : null;
}

Future<({int status, Object? body})> _post(Uri uri, Object? json) =>
    _request("POST", uri, json: json);

Future<({int status, Object? body})> _request(
  String method,
  Uri uri, {
  Object? json,
}) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, uri);
    if (json != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(json));
    }
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    return (
      status: response.statusCode,
      body: text.isEmpty ? null : jsonDecode(text),
    );
  } finally {
    client.close();
  }
}

//#endregion

/// The realtime connection the fake server doesn't have: connects at once
/// and passes on the sync events the harness sends with [emit].
final class _CheckSocket implements ServerSocket {
  final _sync = StreamController<SyncChangedEvent>.broadcast();
  final _connected = StreamController<bool>.broadcast();
  bool _isConnected = false;

  /// Sends [event] as if the server had pushed it.
  void emit(SyncChangedEvent event) => _sync.add(event);

  @override
  bool get isConnected => _isConnected;

  @override
  void connect({
    required String server,
    required String token,
    required String deviceId,
  }) {
    if (_isConnected) return;
    _isConnected = true;
    _connected.add(false);
  }

  @override
  void disconnect() {
    _isConnected = false;
  }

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
  Stream<SyncChangedEvent> get syncChanged => _sync.stream;

  @override
  Stream<bool> get connected => _connected.stream;
}
