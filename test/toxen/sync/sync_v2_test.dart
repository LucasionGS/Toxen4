// Wire and stored shapes of sync v2 round-trip through the Dart types
// unchanged, because Toxen3 reads the same `.toxen/sync.json` and the same
// server.
import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/server/storage_tier.dart";
import "package:toxen/toxen/sync/item_merge.dart";
import "package:toxen/toxen/sync/merge.dart";
import "package:toxen/toxen/sync/sync_v2.dart";
import "package:toxen/toxen/toxen_exception.dart";

Map<String, Object?> decode(String text) =>
    jsonDecode(text) as Map<String, Object?>;

/// `docs/toxen3-data.md` §7.7, verbatim.
const syncJsonExample = """
{
  "version": 1,
  "userId": 42,
  "server": "https://stream.toxen.net/api",
  "lastPulledRev": 1280,
  "lastSyncAt": 1764850000000,
  "songs": {
    "aZ3kP9qLm2Xc7RtB": {
      "baseRev": 1275,
      "baseInfo": { "uid": "aZ3kP9qLm2Xc7RtB", "title": "Some Title", "paths": { "media": "Some Artist - Some Title.mp3" } },
      "baseInfoUpdatedAt": 1764849000000,
      "baseFiles": { "Some Artist - Some Title.mp3": "<64 hex sha256>" },
      "hashCache": { "Some Artist - Some Title.mp3": { "size": 8123456, "mtimeMs": 1764800000000, "sha256": "<64 hex>" } },
      "remote": null,
      "pinned": false,
      "keepInCloud": false,
      "upload": false,
      "localInfoUpdatedAt": 1764849000000,
      "lastError": null
    }
  },
  "pending": [],
  "conflicts": [],
  "playlists": {}
}
""";

final sha1 = "1" * 64;
final sha2 = "2" * 64;
final sha3 = "3" * 64;

/// The §7.7 song once it has a cloud copy, a conflict and a synced playlist:
/// the parts of `sync.json` whose types live in `sync_v2*` / `merge_types`
/// / `item_merge` (made up in the §7.7 shape; Toxen3 writes the same keys).
String syncJsonWithRemote() =>
    """
{
  "version": 1,
  "userId": 42,
  "server": "https://stream.toxen.net/api",
  "lastPulledRev": 1280,
  "lastSyncAt": 1764850000000,
  "songs": {
    "aZ3kP9qLm2Xc7RtB": {
      "baseRev": 1275,
      "baseInfo": { "uid": "aZ3kP9qLm2Xc7RtB", "title": "Some Title", "paths": { "media": "Some Artist - Some Title.mp3" } },
      "baseInfoUpdatedAt": 1764849000000,
      "baseFiles": { "Some Artist - Some Title.mp3": "$sha1" },
      "hashCache": { "Some Artist - Some Title.mp3": { "size": 8123456, "mtimeMs": 1764800000000.25, "sha256": "$sha1" } },
      "remote": {
        "uid": "aZ3kP9qLm2Xc7RtB",
        "rev": 1275,
        "info": { "uid": "aZ3kP9qLm2Xc7RtB", "title": "Some Title", "artist": null, "paths": { "media": "Some Artist - Some Title.mp3" }, "playlistSettings": { "12": { "backgroundDim": 40 } } },
        "infoUpdatedAt": 1764849000000,
        "files": {
          "Some Artist - Some Title.mp3": { "sha256": "$sha1", "size": 8123456, "receivedAt": 1764849000123 },
          "subtitles.conflict-20251204-1210.srt": { "sha256": "$sha3", "size": 2048, "receivedAt": 1764850000000 }
        },
        "deleted": false,
        "deletedAt": null
      },
      "pinned": false,
      "keepInCloud": false,
      "upload": false,
      "localInfoUpdatedAt": 1764849000000,
      "lastError": null
    }
  },
  "pending": [],
  "conflicts": [
    {
      "id": "aZ3kP9qLm2Xc7RtB-1764850000000",
      "uid": "aZ3kP9qLm2Xc7RtB",
      "songName": "Some Title",
      "createdAt": 1764850000000,
      "items": [
        {
          "type": "file",
          "kind": "text",
          "path": "subtitles.srt",
          "copyPath": "subtitles.conflict-20251204-1210.srt",
          "winner": "local",
          "local": { "sha256": "$sha2", "size": 2050, "mtimeMs": 1764849999000 },
          "remote": { "sha256": "$sha3", "size": 2048, "mtimeMs": 1764849000000 }
        },
        {
          "type": "info",
          "fields": [
            { "field": "title", "local": "Some Title", "remote": "Other Title", "winner": "local" },
            { "field": "playlistSettings.12", "remote": { "backgroundDim": 40 }, "winner": "remote" }
          ]
        }
      ]
    }
  ],
  "playlists": {
    "favourites": {
      "base": { "name": "Favourites", "songs": ["aZ3kP9qLm2Xc7RtB"], "background": null, "applyBackground": false, "songBackground": {}, "updatedAt": 1764849000000 },
      "baseRev": 1270,
      "remote": { "id": "favourites", "rev": 1270, "name": "Favourites", "songs": ["aZ3kP9qLm2Xc7RtB"], "background": "fav.png", "applyBackground": true, "songBackground": { "aZ3kP9qLm2Xc7RtB": "song.png" }, "position": 0, "updatedAt": 1764849000000, "deleted": false, "deletedAt": null }
    }
  }
}
""";

/// A `GET /v2/sync/changes` page in the server's shape (`SyncV2.ChangesResponse`
/// in Toxen3's `SyncApi.ts`): one change of every kind, a tombstone, and an
/// extensions change Toxen4 doesn't sync. Made up, not captured from a live
/// server.
String changesPage() =>
    """
{
  "changes": [
    {
      "kind": "track",
      "uid": "aZ3kP9qLm2Xc7RtB",
      "rev": 1276,
      "deleted": false,
      "manifest": {
        "uid": "aZ3kP9qLm2Xc7RtB",
        "rev": 1276,
        "info": { "uid": "aZ3kP9qLm2Xc7RtB", "title": "Some Title", "artist": "Some Artist", "tags": ["a", "b"], "visualizerStyleOptions": { "orb": { "size": 1.5 } }, "unknownFutureKey": { "nested": [1, null, true] } },
        "infoUpdatedAt": 1764849500000,
        "files": {
          "Some Artist - Some Title.mp3": { "sha256": "$sha1", "size": 8123456, "receivedAt": 1764849000123 },
          "background.jpg": { "sha256": "$sha2", "size": 340112, "receivedAt": 1764849500456 }
        },
        "deleted": false,
        "deletedAt": null
      }
    },
    {
      "kind": "track",
      "uid": "Qw8eR7tY6uI5oP4a",
      "rev": 1277,
      "deleted": true,
      "manifest": {
        "uid": "Qw8eR7tY6uI5oP4a",
        "rev": 1277,
        "info": { "uid": "Qw8eR7tY6uI5oP4a", "title": "Gone" },
        "infoUpdatedAt": 1764800000000,
        "files": {},
        "deleted": true,
        "deletedAt": 1764849600000
      }
    },
    {
      "kind": "playlist",
      "id": "favourites",
      "rev": 1278,
      "deleted": false,
      "manifest": { "id": "favourites", "rev": 1278, "name": "Favourites", "songs": ["aZ3kP9qLm2Xc7RtB", "Qw8eR7tY6uI5oP4a"], "background": null, "applyBackground": false, "songBackground": {}, "position": 2, "updatedAt": 1764849700000, "deleted": false, "deletedAt": null }
    },
    {
      "kind": "settings",
      "rev": 1279,
      "deleted": false,
      "manifest": { "rev": 1279, "values": { "theme": { "value": "Dark", "updatedAt": 1764849800000 }, "backgroundDim": { "value": 40, "updatedAt": 1764849800001 }, "visualizerStyleOptions": { "value": { "orb": { "size": 2 } }, "updatedAt": 1764849800002 }, "visualizerColor": { "value": null, "updatedAt": 1764849800003 } } }
    },
    {
      "kind": "theme",
      "id": "My Theme",
      "rev": 1280,
      "deleted": false,
      "manifest": { "id": "My Theme", "rev": 1280, "data": { "displayName": "My Theme", "formatVersion": 2, "styles": { "accent": "#ff0080" } }, "updatedAt": 1764849900000, "files": { "background.png": { "sha256": "$sha3", "size": 51200, "receivedAt": 1764849900321 } }, "deleted": false, "deletedAt": null }
    },
    {
      "kind": "extensions",
      "rev": 1281,
      "deleted": false,
      "manifest": { "rev": 1281, "extensions": [{ "id": "whaleshark", "version": "1.0.0", "enabled": true, "removed": false, "updatedAt": 1764849950000 }] }
    }
  ],
  "nextSince": 1281,
  "latestRev": 1281,
  "hasMore": false,
  "fullResync": false
}
""";

void main() {
  group("docs/toxen3-data.md §7.7", () {
    test("the example's song parses as merge input", () {
      final sync = decode(syncJsonExample);
      final song =
          (sync["songs"]! as Map<String, Object?>)["aZ3kP9qLm2Xc7RtB"]!
              as Map<String, Object?>;
      expect(song["remote"], isNull);
      final baseInfo = song["baseInfo"]! as SongInfo;
      expect(stripInfo(baseInfo), baseInfo);
      final base = PlanBase(
        rev: song["baseRev"]! as int,
        info: baseInfo,
        infoUpdatedAt: song["baseInfoUpdatedAt"]! as int,
        files: (song["baseFiles"]! as Map<String, Object?>)
            .cast<String, String>(),
      );
      // Local copy unchanged since the base, no cloud copy: the cloud deleted it
      final plan = planSong(
        PlanInput(
          uid: "aZ3kP9qLm2Xc7RtB",
          base: base,
          local: PlanLocal(
            info: baseInfo,
            infoUpdatedAt: 1764849000000,
            files: {
              "Some Artist - Some Title.mp3": FileVersion.fromJson({
                "sha256": "<64 hex sha256>",
                "size": 8123456,
                "mtimeMs": 1764800000000,
              }),
            },
          ),
          remote: null,
          now: DateTime.utc(2025, 12, 4, 12, 10),
        ),
      );
      expect(plan.song, SongOutcome.deleteLocal);
      expect((sync["conflicts"]! as List).isEmpty, isTrue);
    });

    test("remote, conflicts and playlists round-trip byte for byte", () {
      final text = syncJsonWithRemote();
      final sync = decode(text);
      final songs = sync["songs"]! as Map<String, Object?>;
      final song = songs["aZ3kP9qLm2Xc7RtB"]! as Map<String, Object?>;

      final remoteJson = song["remote"]! as Map<String, Object?>;
      final remote = TrackManifest.fromJson(remoteJson);
      expect(remote.files.length, 2);
      expect(remote.info["artist"], isNull);
      expect(remote.info.containsKey("artist"), isTrue);
      expect(jsonEncode(remote.toJson()), jsonEncode(remoteJson));

      final conflictJson =
          (sync["conflicts"]! as List).single as Map<String, Object?>;
      final conflict = ConflictRecord.fromJson(conflictJson);
      final info = conflict.items[1] as InfoConflict;
      expect(info.fields[1].hasLocal, isFalse);
      expect(info.fields[1].hasRemote, isTrue);
      expect(jsonEncode(conflict.toJson()), jsonEncode(conflictJson));

      final playlists = sync["playlists"]! as Map<String, Object?>;
      final entry = playlists["favourites"]! as Map<String, Object?>;
      final baseJson = entry["base"]! as Map<String, Object?>;
      final remotePlaylistJson = entry["remote"]! as Map<String, Object?>;
      expect(
        jsonEncode(PlaylistVersion.fromJson(baseJson).toJson()),
        jsonEncode(baseJson),
      );
      expect(
        jsonEncode(PlaylistManifest.fromJson(remotePlaylistJson).toJson()),
        jsonEncode(remotePlaylistJson),
      );

      // Rebuilt from the types, the whole file is what Toxen3 wrote
      final rebuilt = {
        ...sync,
        "songs": {
          "aZ3kP9qLm2Xc7RtB": {...song, "remote": remote.toJson()},
        },
        "conflicts": [conflict.toJson()],
        "playlists": {
          "favourites": {
            ...entry,
            "base": PlaylistVersion.fromJson(baseJson).toJson(),
            "remote": PlaylistManifest.fromJson(remotePlaylistJson).toJson(),
          },
        },
      };
      expect(jsonEncode(rebuilt), jsonEncode(sync));
    });

    test("a fractional Toxen3 mtimeMs is floored", () {
      final version = FileVersion.fromJson({
        "sha256": sha1,
        "size": 1,
        "mtimeMs": 1764800000000.75,
      });
      expect(version.mtimeMs, 1764800000000);
    });
  });

  group("changes page", () {
    test("parses every kind and round-trips unchanged", () {
      final json = decode(changesPage());
      final page = ChangesPage.fromJson(json);
      expect(page.changes.length, 6);
      expect(page.nextSince, 1281);
      expect(page.hasMore, isFalse);

      final track = page.changes[0] as TrackChange;
      expect(track.manifest.files["background.jpg"]?.receivedAt, 1764849500456);
      expect(track.manifest.info["unknownFutureKey"], {
        "nested": [1, null, true],
      });
      final tombstone = page.changes[1] as TrackChange;
      expect(tombstone.deleted, isTrue);
      expect(remoteVersions(tombstone.manifest), isEmpty);
      final playlist = page.changes[2] as PlaylistChange;
      expect(playlist.manifest.position, 2);
      final settings = page.changes[3] as SettingsChange;
      expect(settings.manifest.values["visualizerColor"]?.value, isNull);
      expect(
        settings.manifest.values["backgroundDim"]?.updatedAt,
        1764849800001,
      );
      final theme = page.changes[4] as ThemeChange;
      expect(theme.manifest.id, "My Theme");
      final other = page.changes[5] as OtherChange;
      expect(other.kind, "extensions");
      expect(other.rev, 1281);

      expect(jsonEncode(page.toJson()), jsonEncode(json));
    });

    test("a remote manifest from the page plans against a local copy", () {
      final page = ChangesPage.fromJson(decode(changesPage()));
      final remote = (page.changes[0] as TrackChange).manifest;
      final plan = planSong(
        PlanInput(
          uid: remote.uid,
          base: null,
          local: PlanLocal(
            info: {"uid": remote.uid, "title": "Some Title"},
            infoUpdatedAt: 1,
            files: {
              "Some Artist - Some Title.mp3": FileVersion(
                sha256: sha1,
                size: 8123456,
                mtimeMs: 1,
              ),
            },
          ),
          remote: remote,
          now: DateTime.utc(2025, 12, 4),
        ),
      );
      expect(plan.song, SongOutcome.sync);
      expect(
        [for (final d in plan.files.downloads) d.path],
        ["background.jpg"],
      );
      expect(plan.infoToCommit, isNull);
      expect(plan.infoToWrite?["artist"], "Some Artist");
    });

    test("a wrong shape names the field", () {
      final json = decode(changesPage());
      final changes = json["changes"]! as List;
      final track = changes[0] as Map<String, Object?>;
      (track["manifest"]! as Map<String, Object?>)["rev"] = "1276";
      expect(
        () => ChangesPage.fromJson(json),
        throwsA(
          isA<SyncException>().having(
            (error) => error.message,
            "message",
            contains("track.rev"),
          ),
        ),
      );
    });
  });

  group("requests and responses", () {
    test("commit request leaves out unset fields but keeps baseRev", () {
      expect(const CommitRequest(baseRev: null).toJson(), {"baseRev": null});
      final commit = CommitRequest(
        baseRev: 4,
        info: const {"title": "T"},
        infoUpdatedAt: 9,
        files: {"a.srt": SyncFileEntry(sha256: sha1, size: 3)},
        deletes: const ["b.srt"],
      );
      final json = decode(jsonEncode(commit.toJson()));
      expect(CommitRequest.fromJson(json).toJson(), commit.toJson());
    });

    test("responses round-trip", () {
      final manifestJson =
          (decode(changesPage())["changes"]! as List)[0]
              as Map<String, Object?>;
      final trackJson = manifestJson["manifest"]! as Map<String, Object?>;
      final bodies =
          <
            Map<String, Object?>,
            Map<String, Object?> Function(Map<String, Object?>)
          >{
            {
              "rev": 5,
              "manifest": trackJson,
              "storageUsed": 10,
              "storageQuota": 20,
            }: (json) => CommitResponse.fromJson(json)
                .toJson(),
            {"rev": 6}: (json) => DeleteResponse.fromJson(json).toJson(),
            {"rev": 6, "storageUsed": 1, "storageQuota": 2}: (json) =>
                DeleteResponse.fromJson(json).toJson(),
            {"sha256": sha1, "size": 3, "created": true}: (json) =>
                BlobPutResponse.fromJson(json).toJson(),
            {"name": "bg.png", "sha256": sha2, "size": 4, "updatedAt": 7}: (
              json,
            ) => AssetEntry.fromJson(json).toJson(),
            {"exp": 1764850000, "sig": "abc"}: (json) =>
                MediaToken.fromJson(json).toJson(),
            {
              "baseRev": 3,
              "values": {
                "theme": {"value": "Dark", "updatedAt": 1},
              },
            }: (json) => SettingsCommitRequest.fromJson(json)
                .toJson(),
            {
              "baseRev": null,
              "data": {"formatVersion": 2},
              "updatedAt": 1,
              "files": {
                "bg.png": {"sha256": sha3, "size": 9},
              },
            }: (json) => ThemeCommitRequest.fromJson(json)
                .toJson(),
            {
              "baseRev": null,
              "name": "P",
              "songs": ["a"],
              "background": null,
              "applyBackground": false,
              "songBackground": <String, Object?>{},
              "position": 0,
              "updatedAt": 1,
            }: (json) => PlaylistCommitRequest.fromJson(json)
                .toJson(),
          };
      for (final MapEntry(key: body, value: roundTrip) in bodies.entries) {
        final json = decode(jsonEncode(body));
        expect(jsonEncode(roundTrip(json)), jsonEncode(json));
      }
    });

    test("/v2/me parses the tier and the expiry", () {
      final json = decode(
        jsonEncode({
          "id": 42,
          "name": "Someone",
          "email": "someone@example.com",
          "roles": ["user"],
          "tier": "pro",
          "premium": true,
          "premiumExpire": "2027-01-01T00:00:00.000Z",
          "storageUsed": 1024,
          "storageQuota": 2048,
          "readOnly": false,
          "latestRev": 1281,
        }),
      );
      final me = SyncMe.fromJson(json);
      expect(me.tier, StorageTier.pro);
      expect(me.premiumExpire, DateTime.utc(2027));
      expect(me.toJson(), json);
    });

    test("socket events carry uid for tracks and id otherwise", () {
      final track = SyncChangedEvent.fromJson({
        "kind": "track",
        "uid": "aZ3kP9qLm2Xc7RtB",
        "rev": 5,
        "deleted": false,
        "origin": "device-1",
      });
      expect(track.id, "aZ3kP9qLm2Xc7RtB");
      expect(track.toJson()["uid"], "aZ3kP9qLm2Xc7RtB");
      final settings = SyncChangedEvent.fromJson({
        "kind": "settings",
        "rev": 6,
        "deleted": false,
        "origin": null,
      });
      expect(settings.id, isNull);
      expect(settings.toJson(), {
        "kind": "settings",
        "rev": 6,
        "deleted": false,
        "origin": null,
      });
      final playlist = SyncChangedEvent.fromJson({
        "kind": "playlist",
        "id": "favourites",
        "rev": 7,
        "deleted": true,
        "origin": null,
      });
      expect(playlist.toJson()["id"], "favourites");
    });

    test("an unknown side is a SyncException", () {
      expect(() => MergeSide.fromJson("both"), throwsA(isA<SyncException>()));
      expect(MergeSide.fromJson("remote"), MergeSide.remote);
    });
  });
}
