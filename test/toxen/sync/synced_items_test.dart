import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/playlists.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/sync/http_sync_api.dart";
import "package:toxen/toxen/sync/sync_state.dart";
import "package:toxen/toxen/sync/sync_v2.dart";
import "package:toxen/toxen/sync/synced_items.dart";
import "package:toxen/toxen/theme/theme_model.dart";
import "package:toxen/toxen/theme/themes.dart";

import "../../fakes/fake_sync_server.dart";

const _email = "items@example.test";
const _server = "https://fake.example.test/api";

void main() {
  late Directory temp;
  late FakeSyncServer fake;
  late HttpSyncApi api;
  late SyncStateData library;
  late MachineSettings machine;
  late SyncedItems items;
  var now = 1700000000000;

  Future<void> openApp(String name) async {
    final appData = Directory(p.join(temp.path, name))..createSync();
    await Settings.load(IoFolderAccess(appData.path));
    await Themes.load(IoFolderAccess(appData.path));
  }

  SyncedItems newItems({Duration debounce = const Duration(hours: 1)}) =>
      SyncedItems(
        api: api,
        libraryState: () => library,
        machine: () => machine,
        userId: () => 1,
        server: () => _server,
        canSync: () => true,
        saveLibraryState: () {},
        saveMachine: () async {},
        isLibraryComplete: () => true,
        clock: () => DateTime.fromMillisecondsSinceEpoch(now),
        debounce: debounce,
      );

  void newDevice() {
    library = SyncStateData(userId: 1, server: _server);
    machine = MachineSettings(
      deviceId: "laptop",
      items: MachineItems(userId: 1, server: _server),
    );
    items = newItems();
  }

  /// Pulls the whole changelog into the items' remote side, as the engine
  /// does before it asks them to sync.
  Future<void> pull() async {
    final page = await api.changes(since: 0);
    items.store(page.changes, fullResync: true);
  }

  Future<void> sync() async {
    await pull();
    await items.syncAll();
  }

  Future<List<SyncChange>> serverChanges() async =>
      (await api.changes(since: 0)).changes;

  PlaylistManifest remotePlaylist(List<SyncChange> changes, String id) =>
      changes
          .whereType<PlaylistChange>()
          .firstWhere((c) => c.manifest.id == id)
          .manifest;

  Future<void> otherDevicePlaylist(
    String id,
    String name,
    List<String> songs, {
    int? baseRev,
  }) async {
    final reply = await fake.callAs(
      "toxen3",
      email: _email,
      method: "POST",
      path: "/v2/playlists/$id/commit",
      json: PlaylistCommitRequest(
        baseRev: baseRev,
        name: name,
        songs: songs,
        background: null,
        applyBackground: false,
        songBackground: const {},
        position: 0,
        updatedAt: now += 1000,
      ).toJson(),
    );
    expect(reply.status, 200, reason: "${reply.json}");
  }

  setUp(() async {
    temp = Directory.systemTemp.createTempSync("toxen_synced_items");
    fake = FakeSyncServer();
    fake.addUser(email: _email);
    final token = fake.tokenFor(_email);
    api = HttpSyncApi(
      ServerClient(
        transport: fake,
        readServer: () => _server,
        readToken: () => token,
        readDeviceId: () => "laptop",
        clientId: ServerConfig.clientId("0.0.0-test"),
      ),
    );
    await openApp("app");
    final libraryDir = Directory(p.join(temp.path, "library"))..createSync();
    await SongLibrary.load(LocalSongStorage(libraryDir.path));
    newDevice();
  });

  tearDown(() {
    items.stop();
    temp.deleteSync(recursive: true);
  });

  group("playlists", () {
    test("a playlist added on both sides is kept on both", () async {
      final local = await Playlists.create("Local");
      local.songList.add("localsong");
      await Playlists.save();
      await otherDevicePlaylist("remoteplaylist001", "Remote", ["remotesong"]);

      await sync();

      expect(Playlists.all.map((playlist) => playlist.name), [
        "Local",
        "Remote",
      ]);
      expect(Playlists.byId("remoteplaylist001")!.songList, ["remotesong"]);
      final saved = jsonDecode(
        File(p.join(temp.path, "library", "playlists.json")).readAsStringSync(),
      ) as List;
      expect(saved.map((entry) => (entry as Map)["name"]), ["Local", "Remote"]);
      final changes = await serverChanges();
      final pushed = remotePlaylist(changes, local.id);
      expect(pushed.name, "Local");
      expect(pushed.songs, ["localsong"]);
      expect(library.playlists[local.id]!.base!.name, "Local");
      expect(library.playlists["remoteplaylist001"]!.baseRev, isNotNull);

      // Nothing changed since: a second run commits nothing
      final commits = fake.requests.where((r) => r.method == "POST").length;
      await sync();
      expect(fake.requests.where((r) => r.method == "POST").length, commits);
    });

    test("songs added to one playlist on both sides are merged", () async {
      final playlist = await Playlists.create("Mix");
      playlist.songList.addAll(["one", "two"]);
      await Playlists.save();
      await sync();

      playlist.songList.add("local");
      playlist.lastModified = DateTime.fromMillisecondsSinceEpoch(now += 1000);
      await Playlists.save();
      final base = remotePlaylist(await serverChanges(), playlist.id);
      await otherDevicePlaylist(playlist.id, "Mix", [
        "one",
        "two",
        "remote",
      ], baseRev: base.rev);

      await sync();

      expect(playlist.songList, containsAll(["one", "two", "local", "remote"]));
      expect(playlist.songList, hasLength(4));
      final pushed = remotePlaylist(await serverChanges(), playlist.id);
      expect(pushed.songs, unorderedEquals(playlist.songList));
    });

    test("a playlist deleted on another device and untouched here is "
        "removed", () async {
      final playlist = await Playlists.create("Gone soon");
      playlist.songList.add("song");
      await Playlists.save();
      await sync();
      final base = remotePlaylist(await serverChanges(), playlist.id);

      final reply = await fake.callAs(
        "toxen3",
        email: _email,
        method: "DELETE",
        path: "/v2/playlists/${playlist.id}?baseRev=${base.rev}",
      );
      expect(reply.status, 200);

      await sync();

      expect(Playlists.byId(playlist.id), isNull);
      expect(library.playlists.containsKey(playlist.id), isFalse);
    });

    test("a playlist deleted here is deleted on the server", () async {
      final playlist = await Playlists.create("Delete me");
      playlist.songList.add("song");
      await Playlists.save();
      await sync();

      await Playlists.delete(playlist);
      await sync();

      final remote = remotePlaylist(await serverChanges(), playlist.id);
      expect(remote.deleted, isTrue);
    });

    test(
      "an emptied playlist while the library is incomplete isn't pushed",
      () async {
        final playlist = await Playlists.create("Songs");
        playlist.songList.addAll(["a", "b"]);
        await Playlists.save();
        await sync();

        items = SyncedItems(
          api: api,
          libraryState: () => library,
          machine: () => machine,
          userId: () => 1,
          server: () => _server,
          canSync: () => true,
          saveLibraryState: () {},
          saveMachine: () async {},
          isLibraryComplete: () => false,
        );
        playlist.songList.clear();
        playlist.lastModified = DateTime.fromMillisecondsSinceEpoch(
          now += 1000,
        );
        await sync();

        expect(remotePlaylist(await serverChanges(), playlist.id).songs, [
          "a",
          "b",
        ]);
      },
    );

    test("backgrounds travel as assets both ways", () async {
      final folder = Playlists.libraryFolder!;
      final image = Uint8List.fromList(List.generate(300, (i) => i % 251));
      await folder.writeBytes("${Playlists.backgroundFolder}/art.png", image);
      final playlist = await Playlists.create("Pretty");
      playlist
        ..background = "art.png"
        ..applyBackground = true
        ..songList.add("song");
      await Playlists.save();
      await sync();

      final assets = await api.listAssets(AssetKind.playlistBackground);
      expect(assets.single.name, "art.png");
      expect(assets.single.size, image.length);

      // A new device with an empty library folder pulls the playlist and
      // its background
      await folder.delete("${Playlists.backgroundFolder}/art.png");
      await Playlists.delete(playlist);
      newDevice();
      await sync();
      final pulled = Playlists.byId(playlist.id)!;
      expect(pulled.background, "art.png");
      expect(
        await folder.readBytes("${Playlists.backgroundFolder}/art.png"),
        image,
      );
    });
  });

  group("settings", () {
    const key = SettingKeys.backgroundDim;

    Future<void> otherDeviceSetting(
      num value,
      int updatedAt, {
      int? baseRev,
    }) async {
      final reply = await fake.callAs(
        "toxen3",
        email: _email,
        method: "POST",
        path: "/v2/settings/commit",
        json: SettingsCommitRequest(
          baseRev: baseRev,
          values: {key.name: SettingEntry(value, updatedAt)},
        ).toJson(),
      );
      expect(reply.status, 200, reason: "${reply.json}");
    }

    SettingsManifest manifest(List<SyncChange> changes) =>
        changes.whereType<SettingsChange>().last.manifest;

    test("the newer remote value is applied and its time adopted", () async {
      Settings.setRaw(key.name, 10);
      Settings.setRaw(SettingKeys.settingsUpdatedAt.name, {key.name: 1000});
      await otherDeviceSetting(80, 2000);

      await sync();

      expect(Settings.get(key), 80);
      expect(Settings.raw(SettingKeys.settingsUpdatedAt.name), {
        key.name: 2000,
      });
      expect(
        jsonDecode(
          File(p.join(temp.path, "app", "settings.json")).readAsStringSync(),
        )["backgroundDim"],
        80,
      );
    });

    test("the newer local value is pushed", () async {
      Settings.setRaw(key.name, 30);
      Settings.setRaw(SettingKeys.settingsUpdatedAt.name, {key.name: 5000});
      await otherDeviceSetting(80, 2000);

      await sync();

      expect(Settings.get(key), 30);
      final remote = manifest(await serverChanges());
      expect(remote.values[key.name]!.value, 30);
      expect(remote.values[key.name]!.updatedAt, 5000);
    });

    test("a stale settings commit is planned again against the newer "
        "manifest", () async {
      Settings.setRaw(key.name, 30);
      Settings.setRaw(SettingKeys.settingsUpdatedAt.name, {key.name: 5000});
      await pull(); // sees no settings yet
      await otherDeviceSetting(80, 2000); // the other device commits first

      await items.syncAll();

      expect(manifest(await serverChanges()).values[key.name]!.value, 30);
    });

    test("only synced keys travel", () async {
      expect(SettingKeys.volume.isSynced, isFalse);
      Settings.setRaw(SettingKeys.volume.name, 7);
      Settings.setRaw(key.name, 30);
      Settings.setRaw(SettingKeys.settingsUpdatedAt.name, {key.name: 5000});
      await sync();
      final values = manifest(await serverChanges()).values;
      expect(values.keys, [key.name]);
    });

    test("nothing syncs while the device's settings sync is off", () async {
      machine.syncSettings = false;
      Settings.setRaw(key.name, 30);
      Settings.setRaw(SettingKeys.settingsUpdatedAt.name, {key.name: 5000});
      await sync();
      expect((await serverChanges()).whereType<SettingsChange>(), isEmpty);
    });

    test("changing a synced setting stamps its time and a normal one "
        "doesn't", () async {
      items.install();
      Settings.set(SettingKeys.volume, 20);
      await Future<void>.delayed(Duration.zero);
      expect(Settings.raw(SettingKeys.settingsUpdatedAt.name), isNull);
      now += 1;
      Settings.set(key, 12);
      await Future<void>.delayed(Duration.zero);
      expect(Settings.raw(SettingKeys.settingsUpdatedAt.name), {key.name: now});
    });

    test("an incoming value doesn't stamp a time of its own", () async {
      items.install();
      await otherDeviceSetting(80, 2000);
      await sync();
      await Future<void>.delayed(Duration.zero);
      expect(Settings.get(key), 80);
      expect(Settings.raw(SettingKeys.settingsUpdatedAt.name), {
        key.name: 2000,
      });
    });
  });

  group("themes", () {
    test("a theme and its image round-trip to another device", () async {
      final image = Uint8List.fromList(
        List.generate(200, (i) => (i * 7) % 256),
      );
      final theme = ThemeModel.withDefaults(name: "Night", displayName: "Night")
        ..backgroundImage = "background.png";
      await Themes.save(theme, images: {"background.png": image});

      await sync();

      final remote = (await serverChanges()).whereType<ThemeChange>().single;
      expect(remote.manifest.id, "Night");
      expect(remote.manifest.files.keys, ["background.png"]);
      expect(remote.manifest.data.containsKey("name"), isFalse);
      expect(remote.manifest.data["backgroundImage"], "background.png");
      expect(machine.items.themes["Night"]!.baseRev, remote.manifest.rev);

      // Nothing changed: no second commit
      final commits = fake.requests
          .where((r) => r.path.contains("/themes/"))
          .length;
      await sync();
      expect(
        fake.requests.where((r) => r.path.contains("/themes/")).length,
        commits,
        reason: "an unchanged theme isn't pushed again",
      );

      // A second device with no themes pulls it
      await openApp("second");
      newDevice();
      await sync();
      final pulled = Themes.all.single;
      expect(pulled.name, "Night");
      expect(pulled.displayName, "Night");
      expect(pulled.backgroundImage, "background.png");
      expect(await Themes.readImage(pulled, "background.png"), image);
      expect(
        pulled.styles["accentColor"]?.toString(),
        theme.styles["accentColor"]?.toString(),
      );
    });

    test("a theme edited on both sides keeps the newer one", () async {
      final theme = ThemeModel.withDefaults(name: "Day", displayName: "Day");
      await Themes.save(theme);
      await sync();
      final baseRev = machine.items.themes["Day"]!.baseRev!;

      // The other device edits it
      final remote = (await serverChanges()).whereType<ThemeChange>().single;
      final reply = await fake.callAs(
        "toxen3",
        email: _email,
        method: "POST",
        path: "/v2/themes/Day/commit",
        json: ThemeCommitRequest(
          baseRev: baseRev,
          data: {...remote.manifest.data, "displayName": "Day (remote)"},
          updatedAt: now += 10000,
          files: const {},
        ).toJson(),
      );
      expect(reply.status, 200, reason: "${reply.json}");

      await sync();

      expect(Themes.all.single.displayName, "Day (remote)");
      expect(machine.items.themes["Day"]!.baseRev, greaterThan(baseRev));
    });

    test("a theme deleted elsewhere isn't deleted here", () async {
      await Themes.save(ThemeModel.withDefaults(name: "Keep"));
      await sync();
      final remote = (await serverChanges()).whereType<ThemeChange>().single;
      final reply = await fake.callAs(
        "toxen3",
        email: _email,
        method: "DELETE",
        path: "/v2/themes/Keep?baseRev=${remote.manifest.rev}",
      );
      expect(reply.status, 200);

      await sync();

      expect(Themes.all.map((theme) => theme.name), ["Keep"]);
    });
  });

  group("store", () {
    test("an account change starts the machine's item state over", () async {
      await Themes.save(ThemeModel.withDefaults(name: "Mine"));
      await sync();
      expect(machine.items.themes, isNotEmpty);

      machine.items = MachineItems(userId: 2, server: _server);
      machine.items.themes["Old"] = ThemeSyncState();
      await items.syncAll();
      expect(machine.items.userId, 1);
      expect(machine.items.themes.containsKey("Old"), isFalse);
    });

    test("canSync false does nothing", () async {
      await Playlists.create("Quiet");
      final quiet = SyncedItems(
        api: api,
        libraryState: () => library,
        machine: () => machine,
        userId: () => 1,
        server: () => _server,
        canSync: () => false,
        saveLibraryState: () {},
        saveMachine: () async {},
        isLibraryComplete: () => true,
      );
      final before = fake.requests.length;
      await quiet.syncAll();
      expect(fake.requests.length, before);
    });
  });
}
