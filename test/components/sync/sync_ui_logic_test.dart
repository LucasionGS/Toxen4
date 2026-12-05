import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/account/storage_bar.dart";
import "package:toxen/components/song_panel/delete_song_dialog.dart";
import "package:toxen/components/song_panel/song_menu_actions.dart";
import "package:toxen/components/sync/library_filter.dart";
import "package:toxen/components/sync/sync_format.dart";
import "package:toxen/components/sync/sync_notifications_host.dart";
import "package:toxen/toxen/server/storage_tier.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/sync/merge_types.dart";
import "package:toxen/toxen/sync/sync_engine.dart";

Song _song(SongLocation location) =>
    Song.fromJson({"uid": "pLogicTest000001"})..location = location;

void main() {
  group("formatting", () {
    test("formatBytes", () {
      expect(formatBytes(0), "0 B");
      expect(formatBytes(1536), "1.5 KB");
      expect(formatBytes(10 * 1024 * 1024 * 1024), "10 GB");
      expect(formatBytes((1.5 * 1024 * 1024 * 1024).round()), "1.5 GB");
    });

    test("formatAgo", () {
      final now = DateTime.utc(2026, 11, 7, 12);
      int ago(Duration duration) =>
          now.subtract(duration).millisecondsSinceEpoch;
      expect(formatAgo(ago(const Duration(seconds: 10)), now: now), "just now");
      expect(
        formatAgo(ago(const Duration(minutes: 5)), now: now),
        "5 minutes ago",
      );
      expect(formatAgo(ago(const Duration(hours: 1)), now: now), "1 hour ago");
      expect(formatAgo(ago(const Duration(days: 3)), now: now), "3 days ago");
    });

    test("formatQuotaUsage", () {
      expect(
        formatQuotaUsage(1610612736, 10 * 1024 * 1024 * 1024),
        "1.50GB/10.00GB used (15.00%)",
      );
    });
  });

  group("delete scopes", () {
    test("a device song has the one device choice", () {
      final options = deleteScopeOptions([
        _song(SongLocation.localOnly),
      ], signedIn: true);
      expect(options.map((option) => option.scope), [SyncDeleteScope.device]);
    });

    test("signed in, a song in both places offers all three", () {
      final options = deleteScopeOptions([
        _song(SongLocation.both),
      ], signedIn: true);
      expect(options.map((option) => option.label), [
        "From this device",
        "From cloud",
        "Everywhere",
      ]);
    });

    test("signed out, the cloud choices are gone", () {
      final options = deleteScopeOptions([
        _song(SongLocation.both),
      ], signedIn: false);
      expect(options.map((option) => option.scope), [SyncDeleteScope.device]);
    });

    test("a cloud-only song can only be deleted from the cloud", () {
      final options = deleteScopeOptions([
        _song(SongLocation.cloudOnly),
      ], signedIn: true);
      expect(options.map((option) => option.scope), [SyncDeleteScope.cloud]);
    });

    test("deleteScopeFor maps a mixed selection per song", () {
      final device = _song(SongLocation.localOnly);
      final cloud = _song(SongLocation.cloudOnly);
      final both = _song(SongLocation.both);
      expect(deleteScopeFor(device, SyncDeleteScope.cloud), isNull);
      expect(deleteScopeFor(cloud, SyncDeleteScope.device), isNull);
      expect(
        deleteScopeFor(both, SyncDeleteScope.device),
        SyncDeleteScope.device,
      );
      expect(
        deleteScopeFor(both, SyncDeleteScope.everywhere),
        SyncDeleteScope.everywhere,
      );
      expect(
        deleteScopeFor(device, SyncDeleteScope.everywhere),
        SyncDeleteScope.device,
      );
      expect(
        deleteScopeFor(cloud, SyncDeleteScope.everywhere),
        SyncDeleteScope.cloud,
      );
    });

    test("only a song without a copy left leaves the queue", () {
      final both = _song(SongLocation.both);
      final device = _song(SongLocation.localOnly);
      final cloud = _song(SongLocation.cloudOnly);
      expect(deleteLeavesLibrary(both, SyncDeleteScope.device), isFalse);
      expect(deleteLeavesLibrary(both, SyncDeleteScope.cloud), isFalse);
      expect(deleteLeavesLibrary(both, SyncDeleteScope.everywhere), isTrue);
      expect(deleteLeavesLibrary(device, SyncDeleteScope.device), isTrue);
      expect(deleteLeavesLibrary(cloud, SyncDeleteScope.cloud), isTrue);
    });

    test("a read-only library deletes only from the cloud", () {
      for (final scope in SyncDeleteScope.values) {
        expect(canDeleteScope(scope, readOnly: false), isTrue);
      }
      expect(canDeleteScope(SyncDeleteScope.cloud, readOnly: true), isTrue);
      expect(canDeleteScope(SyncDeleteScope.device, readOnly: true), isFalse);
      expect(
        canDeleteScope(SyncDeleteScope.everywhere, readOnly: true),
        isFalse,
      );
    });
  });

  group("song menu", () {
    List<String> labels(int songCount, {int d = 0, int r = 0, int u = 0}) => [
      for (final spec in songMenuSpecs(
        songCount: songCount,
        inQueue: false,
        playlist: null,
        advanced: false,
        canOpenFileManager: false,
        downloadCount: d,
        removeCount: r,
        uploadCount: u,
      ))
        spec.label,
    ];

    test("shows only the cloud rows that apply", () {
      expect(labels(1), isNot(contains("Upload to cloud")));
      expect(labels(1, d: 1), contains("Make available offline"));
      expect(labels(1, r: 1), contains("Remove download"));
      expect(labels(1, u: 1), contains("Upload to cloud"));
      expect(labels(1, d: 1, r: 1), isNot(contains("Upload to cloud")));
    });

    test("counts the songs a row applies to for a selection", () {
      expect(labels(4, d: 3), contains("Make available offline (3)"));
      expect(labels(4, u: 2), contains("Upload to cloud (2)"));
    });
  });

  group("library filter", () {
    test("matches by where the copies are", () {
      final local = _song(SongLocation.localOnly);
      final cloud = _song(SongLocation.cloudOnly);
      final both = _song(SongLocation.both);
      final all = [local, cloud, both];
      expect(all.where(LibraryFilter.all.matches).length, 3);
      expect(all.where(LibraryFilter.local.matches), [local, both]);
      expect(all.where(LibraryFilter.cloud.matches), [cloud, both]);
    });

    test("an unknown saved value is All", () {
      expect(LibraryFilter.parse("nonsense"), LibraryFilter.all);
      expect(LibraryFilter.parse(null), LibraryFilter.all);
      expect(LibraryFilter.parse("cloud"), LibraryFilter.cloud);
    });
  });

  group("storage", () {
    test("upgradeTiers offers the tiers above the quota", () {
      expect(upgradeTiers(StorageTier.free.quotaBytes), [
        StorageTier.basic,
        StorageTier.pro,
        StorageTier.ultimate,
      ]);
      expect(upgradeTiers(StorageTier.ultimate.quotaBytes), isEmpty);
    });
  });

  group("sync notifications", () {
    test("the conflict toast names the song", () {
      const record = ConflictRecord(
        id: "c1",
        uid: "pLogicTest000001",
        songName: "Aurora Drift",
        createdAt: 0,
        items: [],
      );
      expect(syncConflictMessage(record), "0 sync conflicts in 'Aurora Drift'");
    });

    test("kept messages say which side kept it", () {
      const local = SyncKept(
        uid: "u",
        songName: "Aurora Drift",
        kept: MergeSide.local,
        paths: [],
      );
      expect(
        syncKeptMessage(local),
        startsWith("Kept your edited copy of Aurora Drift."),
      );
      const remote = SyncKept(
        uid: "u",
        songName: "Aurora Drift",
        kept: MergeSide.remote,
        paths: ["a.mp3", "b.jpg"],
      );
      expect(
        syncKeptMessage(remote),
        "Kept 2 files of Aurora Drift that changed on another device. They "
        "were deleted here.",
      );
    });

    test("the throttle lets a kind through once per window", () {
      var now = DateTime.utc(2026, 11, 7);
      final throttle = SyncToastThrottle(clock: () => now);
      expect(throttle.allow("quota"), isTrue);
      expect(throttle.allow("quota"), isFalse);
      expect(throttle.allow("network"), isTrue);
      now = now.add(syncToastRepeat);
      expect(throttle.allow("quota"), isTrue);
    });
  });
}
