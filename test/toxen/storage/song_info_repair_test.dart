import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storage/song_info_repair.dart";

({Map<String, Object?> info, List<SongInfoRepair> repairs}) repair(
  Map<String, Object?>? info, {
  List<String> fileNames = const [],
  List<String> audioFiles = const [],
}) {
  return repairSongInfo(
    info,
    folderName: "Folder",
    fileNames: fileNames,
    audioFiles: audioFiles,
    newUid: () => "NEWUID",
  );
}

void main() {
  test("a healthy info is left alone", () {
    final info = <String, Object?>{
      "uid": "abc",
      "paths": <String, Object?>{"dirname": "Folder", "media": "a.mp3"},
    };
    final result = repair(info, audioFiles: ["b.mp3"]);
    expect(result.repairs, isEmpty);
    expect(result.info["paths"], {"dirname": "Folder", "media": "a.mp3"});
  });

  test("a missing info is rebuilt from the top-level files", () {
    final result = repair(
      null,
      fileNames: ["A - B.mp3", "bg.png"],
      audioFiles: ["A - B.mp3"],
    );
    expect(result.repairs, [SongInfoRepair.rebuilt]);
    expect(result.info["uid"], "NEWUID");
    expect(result.info["paths"], {
      "dirname": "Folder",
      "media": "A - B.mp3",
      "background": "bg.png",
    });
  });

  test("a missing uid is added", () {
    final result = repair({
      "paths": <String, Object?>{"dirname": "Folder", "media": "a.mp3"},
    });
    expect(result.repairs, [SongInfoRepair.uidAdded]);
    expect(result.info["uid"], "NEWUID");
  });

  test("an empty uid counts as missing", () {
    final result = repair({
      "uid": "",
      "paths": <String, Object?>{"dirname": "Folder", "media": "a.mp3"},
    });
    expect(result.repairs, [SongInfoRepair.uidAdded]);
  });

  test("missing paths are added with the folder name", () {
    final result = repair({"uid": "abc"});
    expect(result.repairs, [
      SongInfoRepair.pathsAdded,
      SongInfoRepair.dirnameCorrected,
    ]);
    expect(result.info["paths"], {"dirname": "Folder"});
  });

  test("paths that aren't an object are replaced", () {
    final result = repair({"uid": "abc", "paths": "oops"});
    expect(result.repairs, contains(SongInfoRepair.pathsAdded));
    expect(result.info["paths"], isA<Map<String, Object?>>());
  });

  test("a wrong dirname is corrected", () {
    final result = repair({
      "uid": "abc",
      "paths": <String, Object?>{"dirname": "Old name", "media": "a.mp3"},
    });
    expect(result.repairs, [SongInfoRepair.dirnameCorrected]);
    expect((result.info["paths"] as Map)["dirname"], "Folder");
  });

  test("the first audio file becomes the media", () {
    final result = repair(
      {
        "uid": "abc",
        "paths": <String, Object?>{"dirname": "Folder", "media": ""},
      },
      audioFiles: ["sub/one.ogg", "two.mp3"],
    );
    expect(result.repairs, [SongInfoRepair.mediaPicked]);
    expect((result.info["paths"] as Map)["media"], "sub/one.ogg");
  });

  test("video files are not picked as media", () {
    final result = repair(
      {
        "uid": "abc",
        "paths": <String, Object?>{"dirname": "Folder"},
      },
      audioFiles: ["clip.mp4"],
    );
    expect(result.repairs, isEmpty);
  });

  test("a song with a provider keeps no media", () {
    final result = repair(
      {
        "uid": "abc",
        "provider": {"id": "yt-1"},
        "paths": <String, Object?>{"dirname": "Folder"},
      },
      audioFiles: ["a.mp3"],
    );
    expect(result.repairs, isEmpty);
    expect((result.info["paths"] as Map).containsKey("media"), isFalse);
  });
}
