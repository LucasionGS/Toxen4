import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/library_index.dart";
import "package:toxen/toxen/storage/song_info_repair.dart";
import "package:toxen/toxen/storage/song_storage.dart";

ListedSong listed(String folder, Object? uid) {
  return ListedSong(
    folderName: folder,
    info: {"uid": uid},
    repairs: const [],
    fileNames: const [],
  );
}

void main() {
  test("unique uids are indexed untouched", () {
    final index = buildLibraryIndex([
      listed("b", "u2"),
      listed("a", "u1"),
    ], newUid: (taken) => fail("no new uid expected"));
    expect(index.byUid.keys, ["u1", "u2"]);
    expect(index.reassigned, isEmpty);
    expect(index.byUid["u1"]!.repairs, isEmpty);
  });

  test("the first folder in name order keeps a duplicate uid", () {
    final songs = [listed("Zed", "dup"), listed("Alpha", "dup")];
    final index = buildLibraryIndex(songs, newUid: (taken) => "fresh");
    expect(index.byUid["dup"]!.folderName, "Alpha");
    expect(index.byUid["fresh"]!.folderName, "Zed");
    expect(index.byUid["fresh"]!.info["uid"], "fresh");
    expect(index.byUid["fresh"]!.repairs, [SongInfoRepair.uidReassigned]);
    expect(index.reassigned, hasLength(1));
    expect(index.reassigned.single.folderName, "Zed");
    expect(index.reassigned.single.oldUid, "dup");
    expect(index.reassigned.single.newUid, "fresh");
  });

  test("the order of the listing doesn't change the result", () {
    String run(List<ListedSong> songs) {
      final index = buildLibraryIndex(songs, newUid: (taken) => "n");
      return index.reassigned.map((r) => r.folderName).join(",");
    }

    expect(
      run([listed("b", "x"), listed("a", "x"), listed("c", "x")]),
      run([listed("c", "x"), listed("a", "x"), listed("b", "x")]),
    );
  });

  test("new uids avoid every uid taken so far", () {
    final seen = <Set<String>>[];
    var counter = 0;
    final index = buildLibraryIndex(
      [listed("a", "x"), listed("b", "x"), listed("c", "x")],
      newUid: (taken) {
        seen.add({...taken});
        return "n${counter++}";
      },
    );
    expect(index.byUid.keys, ["x", "n0", "n1"]);
    expect(seen.last, containsAll(["x", "n0"]));
  });

  test("a missing uid gets a new one without being a reassignment", () {
    final index = buildLibraryIndex([
      listed("a", null),
    ], newUid: (taken) => "fresh");
    expect(index.byUid["fresh"]!.repairs, [SongInfoRepair.uidAdded]);
    expect(index.reassigned, isEmpty);
  });
}
