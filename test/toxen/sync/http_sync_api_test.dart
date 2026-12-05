import "dart:convert";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";
import "package:toxen/toxen/server/server_transport.dart";
import "package:toxen/toxen/server/storage_tier.dart";
import "package:toxen/toxen/sync/http_sync_api.dart";
import "package:toxen/toxen/sync/sync_api.dart";
import "package:toxen/toxen/sync/sync_v2.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "../../fakes/fake_server_socket.dart";
import "../../fakes/fake_sync_server.dart";

const _email = "alice@example.test";
const _uid = "7f3c1a52-1b0e-4a2f-9d3c-0a5e8b6d1c42";

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

String _sha(List<int> bytes) => sha256.convert(bytes).toString();

ServerStreamBody _stream(List<int> bytes) =>
    ServerStreamBody(() => Stream.value(bytes), length: bytes.length);

/// A server, one account, a client with its token and the API over it.
final class _Env {
  _Env({int? quota}) {
    fake.addUser(email: _email, name: "Alice");
    if (quota != null) fake.setQuota(_email, quota);
    token = fake.tokenFor(_email);
    client = ServerClient(
      transport: fake,
      readServer: () => "https://fake.example.test/api",
      readToken: () => token,
      readDeviceId: () => "laptop",
      clientId: ServerConfig.clientId("0.0.0-test"),
    );
    api = HttpSyncApi(client);
  }

  final fake = FakeSyncServer();
  late String token;
  late final ServerClient client;
  late final HttpSyncApi api;

  /// Uploads [data] and returns its entry.
  Future<SyncFileEntry> upload(String data) async {
    final bytes = _bytes(data);
    final sha = _sha(bytes);
    final result = await api.putBlob(sha, _stream(bytes));
    expect(result, isA<SyncOk<BlobPutResponse>>(), reason: "upload $data");
    return SyncFileEntry(sha256: sha, size: bytes.length);
  }

  /// Commits a new track with [files] (name to content).
  Future<CommitResponse> commitNew(
    String uid,
    Map<String, String> files, {
    int? baseRev,
    Map<String, Object?>? info,
  }) async {
    final entries = {
      for (final file in files.entries) file.key: await upload(file.value),
    };
    final result = await api.commit(
      uid,
      CommitRequest(
        baseRev: baseRev,
        info: info ?? {"title": "Song"},
        infoUpdatedAt: 1000,
        files: entries,
      ),
    );
    return (result as SyncOk<CommitResponse>).value;
  }
}

T _ok<T>(SyncResult<T> result) {
  expect(result, isA<SyncOk<T>>());
  return (result as SyncOk<T>).value;
}

R _refusal<R extends SyncRefusal>(SyncResult<Object?> result, int status) {
  expect(result, isA<SyncRefused<Object?>>());
  final refused = result as SyncRefused<Object?>;
  expect(refused.status, status);
  expect(refused.refusal, isA<R>());
  return refused.refusal as R;
}

void main() {
  // The fake server on the raw wire, without the sync_v2 types, so a bug in
  // the fake and a bug in the types show up apart.
  group("FakeSyncServer wire", () {
    final refused = {400, 404, 409, 413, 422};

    Future<ServerJson> call(
      _Env env,
      String method,
      String path, {
      Object? json,
      ServerRequestBody? body,
    }) {
      return env.client.sendJson(
        method,
        env.client.v2(path),
        json: json,
        body: body,
        expected: refused,
      );
    }

    test("blob upload, head and the commit round trip", () async {
      final env = _Env();
      final data = _bytes("audio");
      final sha = _sha(data);
      final put = await call(env, "PUT", "/blobs/$sha", body: _stream(data));
      expect(put.object, {"sha256": sha, "size": 5, "created": true});
      final head = await call(env, "HEAD", "/blobs/$sha");
      expect(head.headers["x-toxen-blob-size"], "5");

      final commit = await call(
        env,
        "POST",
        "/tracks/$_uid/commit",
        json: {
          "baseRev": null,
          "info": {"title": "T"},
          "infoUpdatedAt": 9,
          "files": {
            "song.mp3": {"sha256": sha, "size": 5},
          },
        },
      );
      expect(commit.status, 200);
      final manifest = commit.object["manifest"]! as Map<String, Object?>;
      expect(manifest["uid"], _uid);
      expect(manifest["rev"], 1);
      expect(manifest["deleted"], false);
      expect(manifest["deletedAt"], isNull);
      expect(manifest["infoUpdatedAt"], 9);
      final file = (manifest["files"]! as Map)["song.mp3"] as Map;
      expect(file["sha256"], sha);
      expect(file["receivedAt"], isA<int>());
      expect(commit.object["storageUsed"], 5);

      final changes = await call(env, "GET", "/sync/changes?since=0");
      expect(changes.object["nextSince"], 1);
      expect(changes.object["latestRev"], 1);
      expect(changes.object["hasMore"], false);
      expect(changes.object["fullResync"], false);
      final change = (changes.object["changes"]! as List).single as Map;
      expect(change["kind"], "track");
      expect(change["uid"], _uid);
      expect(change["rev"], 1);
    });

    test(
      "conflicts, missing blobs and quota use the v2 error bodies",
      () async {
        final env = _Env(quota: 8);
        final data = _bytes("audio");
        final sha = _sha(data);
        final unknown = _sha(_bytes("unknown"));

        final missing = await call(
          env,
          "POST",
          "/tracks/$_uid/commit",
          json: {
            "baseRev": null,
            "files": {
              "a.mp3": {"sha256": unknown, "size": 7},
            },
          },
        );
        expect(missing.status, 422);
        expect(missing.object["code"], "missing_blobs");
        expect(missing.object["missing"], [unknown]);

        await call(env, "PUT", "/blobs/$sha", body: _stream(data));
        final commit = {
          "baseRev": null,
          "files": {
            "a.mp3": {"sha256": sha, "size": 5},
          },
        };
        expect(
          (await call(
            env,
            "POST",
            "/tracks/$_uid/commit",
            json: commit,
          )).status,
          200,
        );

        final stale = await call(
          env,
          "POST",
          "/tracks/$_uid/commit",
          json: commit,
        );
        expect(stale.status, 409);
        expect(stale.object["code"], "stale_base");
        expect((stale.object["current"]! as Map)["rev"], 1);

        final big = _bytes("0123456789");
        final quota = await call(
          env,
          "PUT",
          "/blobs/${_sha(big)}",
          body: _stream(big),
        );
        expect(quota.status, 413);
        expect(quota.object["code"], "quota_exceeded");
        expect(quota.object["storageQuota"], 8);
        expect(quota.object["required"], 10);

        final mismatch = await call(
          env,
          "PUT",
          "/blobs/$unknown",
          body: _stream(data),
        );
        expect(mismatch.status, 400);
        expect(mismatch.object["code"], "hash_mismatch");
        expect(mismatch.object["actual"], sha);
      },
    );

    test("a blob upload without a JSON content type still reads", () async {
      final env = _Env();
      final data = _bytes("x");
      final answer = await call(
        env,
        "PUT",
        "/blobs/${_sha(data)}",
        body: _stream(data),
      );
      expect(answer.object["created"], true);
      expect(env.fake.blobOf(_email, _sha(data)), data);
    });

    test(
      "settings and playlists are items of the same revision counter",
      () async {
        final env = _Env();
        final settings = await call(
          env,
          "POST",
          "/settings/commit",
          json: {
            "baseRev": null,
            "values": {
              "volume": {"value": 30, "updatedAt": 1},
            },
          },
        );
        expect(settings.object["rev"], 1);
        final playlist = await call(
          env,
          "POST",
          "/playlists/mix/commit",
          json: {
            "baseRev": null,
            "name": "Mix",
            "songs": ["a"],
            "background": null,
            "applyBackground": false,
            "songBackground": <String, Object?>{},
            "position": 0,
            "updatedAt": 2,
          },
        );
        expect(playlist.object["rev"], 2);
        final staleSettings = await call(
          env,
          "POST",
          "/settings/commit",
          json: {
            "baseRev": null,
            "values": {
              "volume": {"value": 40, "updatedAt": 3},
            },
          },
        );
        expect(staleSettings.status, 409);
        final changes = await call(env, "GET", "/sync/changes?since=0");
        expect(
          [
            for (final c in changes.object["changes"]! as List)
              (c as Map)["kind"],
          ],
          ["settings", "playlist"],
        );
      },
    );
  });

  group("me", () {
    test("reads the account, tier and quota", () async {
      final env = _Env();
      final me = await env.api.me();
      expect(me.email, _email);
      expect(me.tier, StorageTier.free);
      expect(me.storageQuota, StorageTier.free.quotaBytes);
      expect(me.readOnly, isFalse);
      expect(me.latestRev, 0);
    });

    test("an expired session throws unauthorized", () async {
      final env = _Env();
      env.token = "expired";
      await expectLater(
        env.api.me(),
        throwsA(
          isA<ServerException>().having((e) => e.isUnauthorized, "401", true),
        ),
      );
    });

    test("a server without v2 is a 404", () async {
      final env = _Env();
      env.fake.failNext(404, code: "not_found");
      await expectLater(
        env.api.me(),
        throwsA(isA<ServerException>().having((e) => e.status, "status", 404)),
      );
    });
  });

  group("blobs", () {
    test("put, head and missing", () async {
      final env = _Env();
      final a = _bytes("alpha");
      final b = _bytes("beta");
      expect(await env.api.headBlob(_sha(a)), isNull);
      expect(await env.api.missingBlobs([_sha(a), _sha(b), _sha(a)]), [
        _sha(a),
        _sha(b),
      ]);

      final first = _ok(await env.api.putBlob(_sha(a), _stream(a)));
      expect(first.created, isTrue);
      expect(first.size, a.length);
      final again = _ok(await env.api.putBlob(_sha(a), _stream(a)));
      expect(again.created, isFalse);

      expect(await env.api.headBlob(_sha(a)), a.length);
      expect(await env.api.missingBlobs([_sha(a), _sha(b)]), [_sha(b)]);
    });

    test("a body that doesn't hash to the URL is a hash mismatch", () async {
      final env = _Env();
      final claimed = _sha(_bytes("one"));
      final result = await env.api.putBlob(claimed, _stream(_bytes("two")));
      final refusal = _refusal<HashMismatchRefusal>(result, 400);
      expect(refusal.expected, claimed);
      expect(refusal.actual, _sha(_bytes("two")));
      expect(await env.api.headBlob(claimed), isNull);
    });

    test("missingBlobs splits into requests of 1000", () async {
      final env = _Env();
      final hashes = [for (var i = 0; i < 2500; i++) _sha(_bytes("blob $i"))];
      final missing = await env.api.missingBlobs(hashes);
      expect(missing, hashes);
      expect(
        env.fake.requests.where((r) => r.path == "/v2/blobs/missing"),
        hasLength(3),
      );
    });

    test("a blob over the quota is refused with the numbers", () async {
      // Uncommitted blobs don't count towards usage, so one blob alone has
      // to be bigger than the quota.
      final env = _Env(quota: 10);
      final big = _bytes("0123456789A");
      final refusal = _refusal<QuotaRefusal>(
        await env.api.putBlob(_sha(big), _stream(big)),
        413,
      );
      expect(refusal.storageQuota, 10);
      expect(refusal.required, 11);
    });
  });

  group("tracks", () {
    test("commit a new track, then a follow-up with the new rev", () async {
      final env = _Env();
      final first = await env.commitNew(_uid, {
        "song.mp3": "audio",
        "a/b.txt": "x",
      });
      expect(first.rev, 1);
      expect(first.manifest.uid, _uid);
      expect(
        first.manifest.files.keys,
        unorderedEquals(["song.mp3", "a/b.txt"]),
      );
      expect(first.manifest.info["title"], "Song");
      expect(first.storageUsed, "audio".length + "x".length);

      final second = _ok(
        await env.api.commit(
          _uid,
          CommitRequest(
            baseRev: first.rev,
            info: {"title": "Renamed"},
            infoUpdatedAt: 2000,
            deletes: const ["a/b.txt"],
          ),
        ),
      );
      expect(second.rev, 2);
      expect(second.manifest.files.keys, ["song.mp3"]);
      expect(second.manifest.info["title"], "Renamed");
      expect(second.manifest.infoUpdatedAt, 2000);
    });

    test("a commit with a stale base returns the server's manifest", () async {
      final env = _Env();
      final first = await env.commitNew(_uid, {"song.mp3": "audio"});
      final result = await env.api.commit(
        _uid,
        const CommitRequest(
          baseRev: null,
          info: {"title": "Mine"},
          infoUpdatedAt: 1,
        ),
      );
      final refusal = _refusal<StaleBaseRefusal<TrackManifest>>(result, 409);
      expect(refusal.current?.rev, first.rev);
      expect(refusal.code, SyncErrorCode.staleBase);

      final other = await env.api.commit(
        "no-such-track",
        const CommitRequest(
          baseRev: 5,
          info: {"title": "Mine"},
          infoUpdatedAt: 1,
        ),
      );
      expect(
        _refusal<StaleBaseRefusal<TrackManifest>>(other, 409).current,
        isNull,
      );
    });

    test("a commit naming a blob that wasn't uploaded lists it", () async {
      final env = _Env();
      final missing = _sha(_bytes("never uploaded"));
      final result = await env.api.commit(
        _uid,
        CommitRequest(
          baseRev: null,
          files: {"song.mp3": SyncFileEntry(sha256: missing, size: 14)},
        ),
      );
      expect(_refusal<MissingBlobsRefusal>(result, 422).missing, [missing]);
    });

    test("growing past the quota is refused, shrinking isn't", () async {
      final env = _Env();
      final first = await env.commitNew(_uid, {"song.mp3": "audio-audio"});
      final big = await env.upload("a-second-file");
      env.fake.setQuota(_email, 5);
      final me = await env.api.me();
      expect(me.readOnly, isTrue);
      final grow = await env.api.commit(
        _uid,
        CommitRequest(baseRev: first.rev, files: {"more.bin": big}),
      );
      expect(_refusal<QuotaRefusal>(grow, 413).required, big.size);
      final shrink = await env.api.commit(
        _uid,
        CommitRequest(baseRev: first.rev, deletes: const ["song.mp3"]),
      );
      expect(_ok(shrink).storageUsed, 0);
    });

    test("delete makes a tombstone, a stale delete is refused", () async {
      final env = _Env();
      final first = await env.commitNew(_uid, {"song.mp3": "audio"});
      final stale = await env.api.deleteTrack(_uid, baseRev: first.rev + 3);
      expect(
        _refusal<StaleBaseRefusal<TrackManifest>>(stale, 409).current?.rev,
        first.rev,
      );
      final deleted = _ok(await env.api.deleteTrack(_uid, baseRev: first.rev));
      expect(deleted.rev, 2);
      expect(deleted.storageUsed, 0);
      expect(env.fake.trackOf(_email, _uid)!["deleted"], isTrue);
      await expectLater(
        env.api.deleteTrack(_uid),
        throwsA(isA<ServerException>().having((e) => e.status, "status", 404)),
      );
      // A deleted track can be created again with a null base
      final again = await env.commitNew(_uid, {"song.mp3": "audio"});
      expect(again.rev, 3);
      expect(again.manifest.deleted, isFalse);
    });
  });

  group("changes", () {
    test("lists the current state of every item after `since`", () async {
      final env = _Env();
      await env.commitNew("a", {"a.mp3": "aa"});
      await env.commitNew("b", {"b.mp3": "bb"});
      final all = await env.api.changes(since: 0);
      expect(all.changes.map((c) => c.rev), [1, 2]);
      expect(all.changes.every((c) => c is TrackChange), isTrue);
      expect(all.latestRev, 2);
      expect(all.hasMore, isFalse);
      expect(all.nextSince, 2);
      expect(all.fullResync, isFalse);

      final later = await env.api.changes(since: 1);
      expect(later.changes.map((c) => (c as TrackChange).manifest.uid), ["b"]);
      expect((await env.api.changes(since: 2)).changes, isEmpty);
    });

    test("pages by limit", () async {
      final env = _Env();
      for (final uid in ["a", "b", "c"]) {
        await env.commitNew(uid, {"$uid.mp3": uid});
      }
      final first = await env.api.changes(since: 0, limit: 2);
      expect(first.changes, hasLength(2));
      expect(first.hasMore, isTrue);
      expect(first.nextSince, 2);
      final second = await env.api.changes(since: first.nextSince, limit: 2);
      expect(second.changes.map((c) => c.rev), [3]);
      expect(second.hasMore, isFalse);
    });

    test(
      "another device's change shows, with tombstones and other kinds",
      () async {
        final env = _Env();
        await env.commitNew("a", {"a.mp3": "aa"});
        final remote = await env.fake.commitAs(
          "toxen3-desktop",
          email: _email,
          uid: "b",
          info: {"title": "From Toxen3"},
          files: {"b.mp3": utf8.encode("bb")},
        );
        expect(remote.isOk, isTrue);
        await env.fake.deleteAs("toxen3-desktop", email: _email, uid: "a");
        await env.fake.callAs(
          "toxen3-desktop",
          email: _email,
          method: "POST",
          path: "/v2/settings/commit",
          json: {
            "baseRev": null,
            "values": {
              "volume": {"value": 40, "updatedAt": 5},
            },
          },
        );
        final page = await env.api.changes(since: 0);
        final byKind = {
          for (final change in page.changes) change.runtimeType: change,
        };
        expect(byKind.keys, containsAll([TrackChange, SettingsChange]));
        final tracks = page.changes.whereType<TrackChange>().toList();
        expect(tracks.map((c) => c.manifest.uid), ["b", "a"]);
        expect(tracks.last.deleted, isTrue);
        expect(tracks.last.manifest.deleted, isTrue);
        final settings = page.changes.whereType<SettingsChange>().single;
        expect(settings.manifest.values["volume"]?.value, 40);
      },
    );

    test("pruned tombstones make a full resync", () async {
      final env = _Env();
      await env.commitNew("a", {"a.mp3": "aa"});
      await env.commitNew("b", {"b.mp3": "bb"});
      await env.api.deleteTrack("a");
      env.fake.pruneTombstones(_email);
      final page = await env.api.changes(since: 1);
      expect(page.fullResync, isTrue);
      expect(page.changes.map((c) => (c as TrackChange).manifest.uid), ["b"]);
      expect((await env.api.changes(since: 3)).fullResync, isFalse);
    });
  });

  group("files", () {
    test("opens a file with the header, encoding awkward paths", () async {
      final env = _Env();
      await env.commitNew(_uid, {"Sub Folder/é #1.txt": "hello"});
      final response = await env.api.openTrackFile(_uid, "Sub Folder/é #1.txt");
      expect(utf8.decode(await response.readBytes()), "hello");
      await expectLater(
        env.api.openTrackFile(_uid, "nope.txt"),
        throwsA(isA<ServerException>().having((e) => e.status, "status", 404)),
      );
    });

    test("a signed URL works without the header", () async {
      final env = _Env();
      await env.commitNew(_uid, {"song.mp3": "audio"});
      final me = await env.api.me();
      final tokens = await env.api.mediaTokens([_uid, _uid]);
      expect(tokens.keys, [_uid]);
      final uri = env.api.trackFileUri(
        _uid,
        "song.mp3",
        token: tokens[_uid],
        userId: me.id,
      );
      expect(uri.queryParameters["u"], "${me.id}");
      expect(uri.queryParameters["sig"], tokens[_uid]!.sig);
      expect(env.api.trackFileUri(_uid, "song.mp3").hasQuery, isFalse);

      final anonymous = ServerClient(
        transport: env.fake,
        readServer: () => env.client.server,
        readToken: () => null,
        readDeviceId: () => null,
        clientId: "toxen4/test",
      );
      final ok = await anonymous.send("GET", uri);
      expect(utf8.decode(await ok.readBytes()), "audio");
      final bad = await anonymous.send(
        "GET",
        uri.replace(queryParameters: {...uri.queryParameters, "sig": "forged"}),
      );
      expect(bad.status, 401);
    });
  });

  group("playlists, settings, themes, assets", () {
    test("playlist commit, stale commit and delete", () async {
      final env = _Env();
      const request = PlaylistCommitRequest(
        baseRev: null,
        name: "Mix",
        songs: ["a", "b"],
        background: null,
        applyBackground: false,
        songBackground: {},
        position: 0,
        updatedAt: 10,
      );
      final created = _ok(await env.api.commitPlaylist("mix", request));
      expect(created.manifest.songs, ["a", "b"]);
      expect(created.rev, 1);

      final stale = await env.api.commitPlaylist("mix", request);
      expect(
        _refusal<StaleBaseRefusal<PlaylistManifest>>(stale, 409).current?.name,
        "Mix",
      );
      final deleted = _ok(await env.api.deletePlaylist("mix", baseRev: 1));
      expect(deleted.rev, 2);
      expect(deleted.storageUsed, isNull);
    });

    test("settings patch merges, a stale base returns the record", () async {
      final env = _Env();
      final first = _ok(
        await env.api.commitSettings(
          const SettingsCommitRequest(
            baseRev: null,
            values: {"volume": SettingEntry(30, 1)},
          ),
        ),
      );
      expect(first.manifest.values["volume"]?.value, 30);
      final stale = await env.api.commitSettings(
        const SettingsCommitRequest(
          baseRev: null,
          values: {"visualizerStyle": SettingEntry("bars", 2)},
        ),
      );
      expect(
        _refusal<StaleBaseRefusal<SettingsManifest>>(stale, 409).current?.rev,
        first.rev,
      );
      final merged = _ok(
        await env.api.commitSettings(
          SettingsCommitRequest(
            baseRev: first.rev,
            values: const {"visualizerStyle": SettingEntry("bars", 2)},
          ),
        ),
      );
      expect(
        merged.manifest.values.keys,
        unorderedEquals(["volume", "visualizerStyle"]),
      );
    });

    test("a settings value over 64 KiB is too large", () async {
      final env = _Env();
      final result = await env.api.commitSettings(
        SettingsCommitRequest(
          baseRev: null,
          values: {"notes": SettingEntry("x" * (70 * 1024), 1)},
        ),
      );
      final refusal = _refusal<OtherRefusal>(result, 413);
      expect(refusal.code, SyncErrorCode.tooLarge);
    });

    test("theme with an image: commit, read back, delete", () async {
      final env = _Env();
      final image = await env.upload("png-bytes");
      final committed = _ok(
        await env.api.commitTheme(
          "Night",
          ThemeCommitRequest(
            baseRev: null,
            data: const {"accent": "#ff00aa"},
            updatedAt: 5,
            files: {"bg.png": image},
          ),
        ),
      );
      expect(committed.manifest.files.keys, ["bg.png"]);
      expect(committed.storageUsed, image.size);
      final file = await env.api.openThemeFile("Night", "bg.png");
      expect(utf8.decode(await file.readBytes()), "png-bytes");

      final missing = await env.api.commitTheme(
        "Day",
        ThemeCommitRequest(
          baseRev: null,
          data: const {},
          updatedAt: 6,
          files: {"x.png": SyncFileEntry(sha256: _sha(_bytes("zz")), size: 2)},
        ),
      );
      _refusal<MissingBlobsRefusal>(missing, 422);

      final deleted = _ok(
        await env.api.deleteTheme("Night", baseRev: committed.rev),
      );
      expect(deleted.storageUsed, 0);
    });

    test("assets: put, list ordered by name, open", () async {
      final env = _Env();
      final b = await env.upload("bbb");
      final a = await env.upload("aaaa");
      final putB = _ok(
        await env.api.putAsset(AssetKind.playlistBackground, "b.jpg", b.sha256),
      );
      expect(putB.size, 3);
      _ok(
        await env.api.putAsset(AssetKind.playlistBackground, "a.jpg", a.sha256),
      );
      final listed = await env.api.listAssets(AssetKind.playlistBackground);
      expect(listed.map((asset) => asset.name), ["a.jpg", "b.jpg"]);
      expect(await env.api.listAssets(AssetKind.defaultBackground), isEmpty);
      final file = await env.api.openAsset(
        AssetKind.playlistBackground,
        "a.jpg",
      );
      expect(utf8.decode(await file.readBytes()), "aaaa");

      final missing = await env.api.putAsset(
        AssetKind.playlistBackground,
        "c.jpg",
        _sha(_bytes("never")),
      );
      _refusal<MissingBlobsRefusal>(missing, 422);
    });
  });

  group("failures", () {
    test("a 5xx and an offline server are transient", () async {
      final env = _Env();
      env.fake.failNext(503, code: "internal");
      await expectLater(
        env.api.changes(since: 0),
        throwsA(
          isA<ServerException>().having(
            (e) => e.isTransient,
            "transient",
            true,
          ),
        ),
      );
      env.fake.offline = true;
      await expectLater(
        env.api.changes(since: 0),
        throwsA(isA<ServerException>().having((e) => e.status, "status", 0)),
      );
    });

    test("an aborted upload throws a cancelled ServerException", () async {
      final env = _Env();
      final data = _bytes("payload");
      final abort = Future<void>.value();
      await expectLater(
        env.api.putBlob(_sha(data), _stream(data), abort: abort),
        throwsA(isA<ServerException>().having((e) => e.status, "status", 0)),
      );
    });
  });

  group("FakeServerSocket", () {
    test("hears changes of other devices, with their origin", () async {
      final env = _Env();
      final socket = FakeServerSocket(env.fake);
      final events = <SyncChangedEvent>[];
      final connections = <bool>[];
      final a = socket.syncChanged.listen(events.add);
      final b = socket.connected.listen(connections.add);
      socket.connect(server: "x", token: env.token, deviceId: "laptop");
      await env.fake.commitAs(
        "toxen3-desktop",
        email: _email,
        uid: "a",
        info: {"title": "T"},
      );
      await env.commitNew("b", {"b.mp3": "bb"});
      await env.api.commitPlaylist(
        "mix",
        const PlaylistCommitRequest(
          baseRev: null,
          name: "Mix",
          songs: ["a"],
          background: null,
          applyBackground: false,
          songBackground: {},
          position: 0,
          updatedAt: 1,
        ),
      );
      await env.api.deleteTrack("b");
      await pumpEventQueue();
      expect(
        events.map(
          (e) => "${e.kind}:${e.id}:${e.rev}:${e.deleted}:${e.origin}",
        ),
        [
          "track:a:1:false:toxen3-desktop",
          "track:b:2:false:laptop",
          "playlist:mix:3:false:laptop",
          "track:b:4:true:laptop",
        ],
      );
      socket.simulateReconnect(
        server: "x",
        token: env.token,
        deviceId: "laptop",
      );
      expect(connections, [false, true]);
      await a.cancel();
      await b.cancel();
    });
  });
}
