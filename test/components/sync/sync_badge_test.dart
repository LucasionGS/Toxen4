import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/sync/sync_badge.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/sync/sync_engine.dart";

void main() {
  group("syncBadgeLook", () {
    SyncBadgeLook? look(
      SyncStatus status, {
      double? progress,
      String? error,
      int conflicts = 0,
    }) => syncBadgeLook(
      SyncSongStatus(
        status: status,
        progress: progress,
        error: error,
        conflicts: conflicts,
      ),
    );

    test("a device-only song has no badge", () {
      expect(look(SyncStatus.localOnly), isNull);
    });

    test("each state has its icon, kind and text", () {
      expect(look(SyncStatus.cloudOnly)?.icon, "cloud");
      expect(look(SyncStatus.cloudOnly)?.kind, SyncBadgeKind.cloud);
      expect(look(SyncStatus.synced)?.icon, "cloud-check");
      expect(look(SyncStatus.synced)?.tooltip, "Synced");
      expect(look(SyncStatus.queued)?.icon, "cloud-pause");
      expect(look(SyncStatus.queued)?.tooltip, "Waiting to sync");
    });

    test("transfers show their percentage", () {
      expect(look(SyncStatus.uploading)?.tooltip, "Uploading");
      expect(
        look(SyncStatus.uploading, progress: 0.426)?.tooltip,
        "Uploading 43%",
      );
      expect(
        look(SyncStatus.downloading, progress: 1)?.tooltip,
        "Downloading 100%",
      );
      expect(look(SyncStatus.downloading)?.icon, "cloud-down");
      expect(look(SyncStatus.uploading)?.kind, SyncBadgeKind.transfer);
    });

    test("conflicts and errors say what happened", () {
      expect(
        look(SyncStatus.conflict, conflicts: 1)?.tooltip,
        "1 sync conflict was resolved automatically. Click to review.",
      );
      expect(
        look(SyncStatus.conflict, conflicts: 3)?.tooltip,
        "3 sync conflicts were resolved automatically. Click to review.",
      );
      expect(
        look(SyncStatus.error, error: "Quota")?.tooltip,
        "Sync failed: Quota",
      );
      expect(
        look(SyncStatus.error)?.tooltip,
        "Sync failed. Toxen will try again.",
      );
      expect(look(SyncStatus.error)?.kind, SyncBadgeKind.error);
    });
  });

  test("a paused engine never says synced", () {
    expect(
      syncStatusWhilePaused(SongLocation.both).status,
      SyncStatus.localOnly,
    );
    expect(syncBadgeLook(syncStatusWhilePaused(SongLocation.both)), isNull);
    expect(
      syncStatusWhilePaused(SongLocation.cloudOnly).status,
      SyncStatus.cloudOnly,
    );
    expect(
      syncStatusWhilePaused(SongLocation.localOnly).status,
      SyncStatus.localOnly,
    );
  });

  testWidgets("a song in both places has no badge while sync is paused", (
    tester,
  ) async {
    final song = Song.fromJson({"uid": "pBadgeTest000002"})
      ..location = SongLocation.both;
    expect(SyncEngine.isRunning, isFalse);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SyncBadge(song: song),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(SyncBadge)), Size.zero);
  });

  group("SyncBadge", () {
    Song song() => Song.fromJson({"uid": "pBadgeTest000001"});

    Future<void> pumpBadge(WidgetTester tester, SyncSongStatus status) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SyncBadge(song: song(), status: status),
              ),
            ),
          ),
        );

    testWidgets("draws nothing for a device-only song", (tester) async {
      await pumpBadge(
        tester,
        const SyncSongStatus(status: SyncStatus.localOnly),
      );
      expect(tester.getSize(find.byType(SyncBadge)), Size.zero);
    });

    testWidgets("fills the badge box for a synced song", (tester) async {
      await pumpBadge(tester, const SyncSongStatus(status: SyncStatus.synced));
      expect(
        tester.getSize(find.byType(SyncBadge)).width,
        SyncBadge.size + SyncBadge.gap,
      );
    });

    testWidgets("changes with the status it is given", (tester) async {
      await pumpBadge(tester, const SyncSongStatus(status: SyncStatus.synced));
      expect(find.byType(SyncBadge), findsOneWidget);
      await pumpBadge(
        tester,
        const SyncSongStatus(status: SyncStatus.localOnly),
      );
      expect(tester.getSize(find.byType(SyncBadge)), Size.zero);
    });
  });
}
