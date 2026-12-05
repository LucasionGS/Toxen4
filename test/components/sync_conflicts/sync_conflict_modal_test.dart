import "dart:async";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/components/sync_conflicts/conflict_choices.dart";
import "package:toxen/components/sync_conflicts/conflict_source.dart";
import "package:toxen/components/sync_conflicts/conflict_values.dart";
import "package:toxen/components/sync_conflicts/sync_conflict_modal.dart";
import "package:toxen/toxen/sync/merge_types.dart";
import "package:toxen/toxen/toxen_exception.dart";

const _version = FileVersion(sha256: "aa", size: 12, mtimeMs: 1000);

ConflictRecord _record({String id = "c1"}) => ConflictRecord(
  id: id,
  uid: "song-1",
  songName: "Glass Orchard",
  createdAt: DateTime.now().millisecondsSinceEpoch,
  items: const [
    InfoConflict([
      InfoFieldConflict(
        field: "backgroundDim",
        winner: MergeSide.local,
        hasLocal: true,
        local: 40,
        hasRemote: true,
        remote: 70,
      ),
      InfoFieldConflict(
        field: "title",
        winner: MergeSide.remote,
        hasLocal: true,
        local: "Old",
        hasRemote: true,
        remote: "New",
      ),
    ]),
    FileConflict(
      kind: ConflictFileKind.text,
      path: "lyrics.srt",
      copyPath: "lyrics.conflict.srt",
      winner: MergeSide.local,
      local: _version,
      remote: _version,
    ),
  ],
);

final class _FakeSource implements ConflictSource {
  _FakeSource(this.records);

  final List<ConflictRecord> records;
  final resolved = <(String, List<ConflictChoice>)>[];
  Object? failWith;
  final _changes = StreamController<List<ConflictRecord>>.broadcast();

  @override
  List<ConflictRecord> conflicts({String? uid}) => [
    for (final record in records)
      if (uid == null || record.uid == uid) record,
  ];

  @override
  Stream<List<ConflictRecord>> get changes => _changes.stream;

  @override
  Future<void> resolve(String id, List<ConflictChoice> choices) async {
    final error = failWith;
    if (error != null) throw error;
    resolved.add((id, choices));
    records.removeWhere((record) => record.id == id);
  }

  @override
  Future<String?> readText(String uid, String path) async =>
      path == "lyrics.srt" ? "one\ntwo\nthree\n" : "one\n2\nthree\n";

  @override
  Future<Uint8List?> readBytes(String uid, String path) async => null;
}

void main() {
  group("choices", () {
    test("default to the winner of every field and file", () {
      final choices = defaultChoices(_record());
      expect(choices.keys, [
        "info:backgroundDim",
        "info:title",
        "file:lyrics.srt",
      ]);
      expect(
        (choices["info:backgroundDim"]! as InfoChoice).keep,
        MergeSide.local,
      );
      expect((choices["info:title"]! as InfoChoice).keep, MergeSide.remote);
      expect((choices["file:lyrics.srt"]! as FileChoice).keep, FileKeep.local);
    });

    test("differ only when one is changed", () {
      final record = _record();
      final choices = defaultChoices(record);
      expect(choicesChanged(record, choices), isFalse);
      choices["file:lyrics.srt"] = const FileChoice(
        "lyrics.srt",
        FileKeep.both,
      );
      expect(choicesChanged(record, choices), isTrue);
      choices["file:lyrics.srt"] = const FileChoice(
        "lyrics.srt",
        FileKeep.local,
      );
      expect(choicesChanged(record, choices), isFalse);
    });

    test("compare by field, path and kept side", () {
      const choice = InfoChoice("a", MergeSide.local);
      expect(
        sameChoice(choice, const InfoChoice("a", MergeSide.local)),
        isTrue,
      );
      expect(
        sameChoice(choice, const InfoChoice("a", MergeSide.remote)),
        isFalse,
      );
      expect(
        sameChoice(choice, const FileChoice("a", FileKeep.local)),
        isFalse,
      );
      expect(sameChoice(choice, null), isFalse);
    });
  });

  group("values", () {
    test("name fields the way Edit Song does", () {
      expect(fieldLabel("year"), "Release year");
      expect(
        fieldLabel("floatingTitleOutlineColor"),
        "Floating title outline color",
      );
      expect(fieldLabel("paths.media"), "Media file");
      expect(
        fieldLabel("playlistSettings.zzz.backgroundDim"),
        "In a playlist: Background dim",
      );
    });

    test("describe values for reading", () {
      expect(
        describeValue("x", null, isPresent: true).text,
        "Follow global setting",
      );
      expect(describeValue("x", null, isPresent: false).text, "not set");
      expect(describeValue("backgroundDim", 40, isPresent: true).text, "40%");
      expect(describeValue("x", true, isPresent: true).text, "On");
      expect(describeValue("x", "", isPresent: true).text, "Empty");
      final color = describeValue("accentColor", [255, 0, 16], isPresent: true);
      expect(color.text, "#ff0010");
      expect(color.color, const Color(0xFFFF0010));
    });

    test("format sizes and ages", () {
      expect(formatBytes(0), "0 B");
      expect(formatBytes(1536), "1.5 KB");
      expect(formatBytes(5 * 1024 * 1024), "5 MB");
      final now = DateTime(2026, 1, 1, 12);
      int ago(Duration d) => now.subtract(d).millisecondsSinceEpoch;
      expect(formatAgo(ago(const Duration(seconds: 10)), now: now), "just now");
      expect(
        formatAgo(ago(const Duration(minutes: 5)), now: now),
        "5 minutes ago",
      );
      expect(formatAgo(ago(const Duration(days: 1)), now: now), "1 day ago");
    });
  });

  group("SyncConflictModal", () {
    Future<void> pump(
      WidgetTester tester,
      _FakeSource source, {
      String? uid,
    }) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // The toasts of the modal run timers that would outlive the test
      addTearDown(Notify.dismissAll);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SyncConflictModal(
                uid: uid,
                source: source,
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets("leaving the defaults marks the record as reviewed", (
      tester,
    ) async {
      final source = _FakeSource([_record()]);
      await pump(tester, source);
      expect(find.text("Glass Orchard"), findsOneWidget);
      expect(find.text("Looks good"), findsOneWidget);

      await tester.tap(find.text("Looks good"));
      await tester.pumpAndSettle();

      final (id, choices) = source.resolved.single;
      expect(id, "c1");
      expect(choices, hasLength(3));
      expect(choices.whereType<FileChoice>().single.keep, FileKeep.local);
      expect(
        find.text("There are no sync conflicts to review."),
        findsOneWidget,
      );
    });

    testWidgets("changed choices are what resolve gets", (tester) async {
      final source = _FakeSource([_record()]);
      await pump(tester, source);

      await tester.tap(find.text("Keep both"));
      await tester.pumpAndSettle();
      expect(find.text("Apply my choices"), findsOneWidget);
      await tester.tap(find.text("Apply my choices"));
      await tester.pumpAndSettle();

      final choices = source.resolved.single.$2;
      expect(choices.whereType<FileChoice>().single.keep, FileKeep.both);
      expect(
        choices.whereType<InfoChoice>().map((c) => "${c.field}:${c.keep.json}"),
        ["backgroundDim:local", "title:remote"],
      );
    });

    testWidgets("a failed apply keeps the record open", (tester) async {
      final source = _FakeSource([_record()])
        ..failWith = const SyncException("This conflict was already resolved.");
      await pump(tester, source);

      await tester.tap(find.text("Looks good"));
      await tester.pumpAndSettle();

      expect(source.resolved, isEmpty);
      expect(find.text("Glass Orchard"), findsOneWidget);
      expect(find.text("Looks good"), findsOneWidget);
    });

    testWidgets("only the asked song's conflicts are shown", (tester) async {
      final source = _FakeSource([_record()]);
      await pump(tester, source, uid: "other-song");
      expect(
        find.text("There are no sync conflicts to review."),
        findsOneWidget,
      );
    });

    testWidgets("shows the text diff of a file conflict", (tester) async {
      await pump(tester, _FakeSource([_record()]));
      expect(find.text("This device (kept)"), findsOneWidget);
      expect(find.text("two"), findsOneWidget);
      expect(find.text("2"), findsWidgets);
    });
  });
}
