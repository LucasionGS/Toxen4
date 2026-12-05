import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/images/thumbnail_cache.dart";
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/cloud_song_storage.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/storage/storage_selector.dart";
import "package:toxen/toxen/sync/http_sync_api.dart";
import "package:toxen/toxen/sync/sync_state.dart";
import "package:toxen/toxen/sync/sync_v2.dart";

import "../../fakes/fake_sync_server.dart";

void main() {
  late Directory temp;
  late LocalSongStorage local;
  late CloudSongStorage cloud;
  late SyncStateData state;

  void writeSong(String folder, String uid, String title) {
    final dir = Directory(p.join(temp.path, "library", folder))
      ..createSync(recursive: true);
    File(p.join(dir.path, "info.json")).writeAsStringSync(
      jsonEncode({
        "uid": uid,
        "title": title,
        "paths": {"dirname": folder, "media": "a.mp3"},
      }),
    );
    File(p.join(dir.path, "a.mp3")).writeAsStringSync("x");
  }

  void setCloud(String uid, String title, {bool deleted = false}) {
    state.songs.putIfAbsent(uid, SongSyncState.new).remote = TrackManifest(
      uid: uid,
      rev: 3,
      info: {
        "uid": uid,
        "title": title,
        "paths": {"media": "a.mp3", "dirname": "ignored"},
      },
      infoUpdatedAt: 1,
      files: deleted
          ? const {}
          : {
              "a.mp3": const ManifestFileEntry(
                sha256: "0",
                size: 1,
                receivedAt: 1,
              ),
            },
      deleted: deleted,
    );
  }

  setUp(() {
    temp = Directory.systemTemp.createTempSync("toxen_unified");
    Directory(p.join(temp.path, "library")).createSync();
    local = LocalSongStorage(p.join(temp.path, "library"));
    state = SyncStateData(userId: 1, server: "s");
    final fake = FakeSyncServer();
    cloud = CloudSongStorage(
      api: HttpSyncApi(
        ServerClient(
          transport: fake,
          readServer: () => "https://fake.example.test/api",
          readToken: () => null,
          readDeviceId: () => "laptop",
          clientId: ServerConfig.clientId("0.0.0-test"),
        ),
      ),
      cache: IoFolderAccess(temp.path),
      state: () => state,
      saveState: () {},
      isWeb: false,
    );
    StorageSelector.configure(library: () => local, cloud: cloud);
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test(
    "the library joins device and cloud songs with their locations",
    () async {
      writeSong("Only here", "localuid00000001", "Only Here");
      writeSong("Both", "bothuid000000001", "Both");
      setCloud("bothuid000000001", "Both (cloud copy)");
      setCloud("clouduid00000001", "Only Cloud");

      await SongLibrary.load(local, cloud: cloud);

      final byUid = {for (final song in SongLibrary.songs) song.uid: song};
      expect(byUid, hasLength(3));
      expect(byUid["localuid00000001"]!.location, SongLocation.localOnly);
      expect(byUid["bothuid000000001"]!.location, SongLocation.both);
      expect(byUid["clouduid00000001"]!.location, SongLocation.cloudOnly);
      expect(
        byUid["bothuid000000001"]!.title,
        "Both",
        reason: "the device copy wins",
      );
      expect(byUid["clouduid00000001"]!.storage, same(cloud));
      expect(byUid["localuid00000001"]!.storage, same(local));
      expect(byUid["clouduid00000001"]!.paths.dirname, "clouduid00000001");
    },
  );

  test("the selector picks the storage from the location", () async {
    writeSong("Both", "bothuid000000001", "Both");
    setCloud("clouduid00000001", "Only Cloud");
    await SongLibrary.load(local, cloud: cloud);
    final both = SongLibrary.getSong("bothuid000000001")!;
    final cloudOnly = SongLibrary.getSong("clouduid00000001")!;

    expect(StorageSelector.forSong(both), same(local));
    expect(StorageSelector.forSong(cloudOnly), same(cloud));
    expect(StorageSelector.forLibrary(), same(local));
    expect(StorageSelector.isOnDevice(both), isTrue);
    expect(StorageSelector.isLocal(both), isTrue);
    expect(StorageSelector.isOnDevice(cloudOnly), isFalse);
    expect(StorageSelector.isLocal(cloudOnly), isFalse);
    expect(cloud.kind, SongStorageKind.cloud);
  });

  test("a cloud-only song's row thumbnail reads from the cloud", () async {
    writeSong("Both", "bothuid000000001", "Both");
    setCloud("clouduid00000001", "Only Cloud");
    await SongLibrary.load(local, cloud: cloud);
    final both = SongLibrary.getSong("bothuid000000001")!
      ..paths.background = "bg.jpg";
    final cloudOnly = SongLibrary.getSong("clouduid00000001")!
      ..paths.background = "bg.jpg";
    final thumbnails = ThumbnailCache.of(MemoryFolderAccess());

    final cloudImage = thumbnails.thumbnail(cloudOnly)! as ThumbnailImage;
    final localImage = thumbnails.thumbnail(both)! as ThumbnailImage;
    expect(cloudImage.storage, same(cloud));
    expect(localImage.storage, same(local));
  });

  test("a web device storage is on the device but not local", () {
    final device = _DeviceStorage();
    StorageSelector.configure(library: () => device, cloud: cloud);
    final song = Song(uid: "u");
    expect(StorageSelector.isOnDevice(song), isTrue);
    expect(StorageSelector.isLocal(song), isFalse);
  });

  test("refreshCloud adds, updates and removes cloud songs and keeps device "
      "songs", () async {
    writeSong("Both", "bothuid000000001", "Both");
    setCloud("bothuid000000001", "Both");
    setCloud("clouduid00000001", "Only Cloud");
    await SongLibrary.load(local, cloud: cloud);
    final device = SongLibrary.getSong("bothuid000000001")!;
    var notified = 0;
    SongLibrary.listenable.addListener(() => notified++);

    // Another device deleted the shared song and added a new one; the old
    // cloud-only song got a new title
    setCloud("bothuid000000001", "Both", deleted: true);
    setCloud("newuid0000000001", "Brand New");
    setCloud("clouduid00000001", "Renamed");
    await SongLibrary.refreshCloud();

    expect(SongLibrary.getSong("bothuid000000001"), same(device));
    expect(device.location, SongLocation.localOnly);
    expect(SongLibrary.getSong("clouduid00000001")!.title, "Renamed");
    expect(
      SongLibrary.getSong("newuid0000000001")!.location,
      SongLocation.cloudOnly,
    );
    expect(notified, 1);

    setCloud("clouduid00000001", "Renamed", deleted: true);
    await SongLibrary.refreshCloud();
    expect(SongLibrary.getSong("clouduid00000001"), isNull);
  });

  test("refreshCloud keeps a device copy added while it listed", () async {
    setCloud("clouduid00000001", "Only Cloud");
    await SongLibrary.load(local, cloud: cloud);
    final refresh = SongLibrary.refreshCloud();
    // Sync downloads a song while the listing is read
    SongLibrary.putDeviceCopy("dluid00000000001", {
      "title": "Downloaded",
      "paths": {"media": "a.mp3"},
    }, dirname: "Downloaded");
    await refresh;
    final downloaded = SongLibrary.getSong("dluid00000000001");
    expect(downloaded?.title, "Downloaded");
    expect(downloaded?.location.local, isTrue);
  });

  test("a cloud song that can't be read hides only itself", () async {
    setCloud("badcloud00000001", "Bad");
    setCloud("goodcloud0000001", "Good");
    // Song.fromJson refuses an info without a uid
    state.songs["badcloud00000001"]!.remote = TrackManifest(
      uid: "",
      rev: 3,
      info: {"uid": "", "title": "Bad"},
      infoUpdatedAt: 1,
      files: const {
        "a.mp3": ManifestFileEntry(sha256: "0", size: 1, receivedAt: 1),
      },
    );
    await SongLibrary.load(local, cloud: cloud);
    expect(SongLibrary.getSong("badcloud00000001"), isNull);
    expect(SongLibrary.getSong("goodcloud0000001")?.title, "Good");
  });

  test("replaced and removed songs are announced by uid", () async {
    writeSong("Both", "bothuid000000001", "Both");
    setCloud("bothuid000000001", "Both");
    setCloud("clouduid00000001", "Only Cloud");
    await SongLibrary.load(local, cloud: cloud);
    final events = <SongReplacement>[];
    final subscription = SongLibrary.events.replaced.listen(events.add);
    addTearDown(subscription.cancel);
    final device = SongLibrary.getSong("bothuid000000001")!;
    final cloudOnly = SongLibrary.getSong("clouduid00000001")!;

    // Sync removed the download; the cloud copy stays
    SongLibrary.dropDeviceCopy(
      "bothuid000000001",
      cloudInfo: CloudSongStorage.toSongInfo(
        state.songs["bothuid000000001"]!.remote!,
      ),
    );
    expect(events.single.previous, same(device));
    final replacement = events.single.song!;
    expect(replacement.location, SongLocation.cloudOnly);
    expect(SongLibrary.getSong("bothuid000000001"), same(replacement));

    events.clear();
    setCloud("clouduid00000001", "Only Cloud", deleted: true);
    await SongLibrary.refreshCloud();
    final removed = events.singleWhere(
      (event) => event.uid == "clouduid00000001",
    );
    expect(removed.previous, same(cloudOnly));
    expect(removed.song, isNull);
  });

  test("a load without a cloud storage leaves every song local", () async {
    writeSong("Only here", "localuid00000001", "Only Here");
    await SongLibrary.load(local);
    expect(SongLibrary.songs.single.location, SongLocation.localOnly);
    await SongLibrary.refreshCloud();
    expect(SongLibrary.songs, hasLength(1));
  });
}

/// A library storage of the web kind: [kind] is `device`.
final class _DeviceStorage implements SongStorage {
  @override
  SongStorageKind get kind => SongStorageKind.device;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError("${invocation.memberName} isn't used here");
}
