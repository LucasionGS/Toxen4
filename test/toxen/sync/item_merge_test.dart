// Port of Toxen3's `ItemMerge.test.ts` (playlist and settings merges; the
// extension checks are dropped because Toxen4 doesn't sync extensions).
import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/sync/item_merge.dart";
import "package:toxen/toxen/sync/sync_v2.dart";

PlaylistVersion pl({
  String name = "P",
  List<String> songs = const ["a"],
  String? background,
  bool applyBackground = false,
  Map<String, String> songBackground = const {},
  int updatedAt = 10,
}) => PlaylistVersion(
  name: name,
  songs: songs,
  background: background,
  applyBackground: applyBackground,
  songBackground: songBackground,
  updatedAt: updatedAt,
);

void main() {
  group("song lists", () {
    test("adds on both sides are kept", () {
      expect(mergeSongList(["a", "b"], ["a", "b", "c"], ["a", "b", "d"]), [
        "a",
        "b",
        "c",
        "d",
      ]);
    });

    test("removes on both sides apply", () {
      expect(mergeSongList(["a", "b", "c"], ["a", "c"], ["a", "b"]), ["a"]);
    });

    test(
      "local reorder + remote add: local order, add after its predecessor",
      () {
        expect(
          mergeSongList(["a", "b", "c"], ["c", "b", "a"], ["a", "b", "x", "c"]),
          ["c", "b", "x", "a"],
        );
      },
    );

    test(
      "only remote reordered: remote order, local add after its predecessor",
      () {
        expect(
          mergeSongList(["a", "b", "c"], ["a", "b", "c", "l"], ["c", "a", "b"]),
          ["c", "l", "a", "b"],
        );
      },
    );

    test("both reordered: local order wins", () {
      expect(mergeSongList(["a", "b", "c"], ["b", "a", "c"], ["c", "b", "a"]), [
        "b",
        "a",
        "c",
      ]);
    });

    test("first merge is a union", () {
      expect(mergeSongList(null, ["a", "b"], ["b", "c"]), ["a", "b", "c"]);
    });

    test("remote add at the start", () {
      expect(mergeSongList(["a"], ["a"], ["z", "a"]), ["z", "a"]);
    });
  });

  group("playlists", () {
    test("one-sided field changes merge", () {
      final r = mergePlaylist(
        pl(),
        pl(name: "Local name", updatedAt: 20),
        pl(songs: ["a", "b"], updatedAt: 30),
      );
      expect(
        [r.merged.name, r.merged.songs, r.push, r.pull],
        [
          "Local name",
          ["a", "b"],
          true,
          true,
        ],
      );
      expect(r.merged.updatedAt, 30);
    });

    test("both renamed: newer wins", () {
      final r = mergePlaylist(
        pl(),
        pl(name: "L", updatedAt: 20),
        pl(name: "R", updatedAt: 30),
      );
      expect(r.merged.name, "R");
    });

    test("remote-only background change pulls only", () {
      final r = mergePlaylist(
        pl(),
        pl(),
        pl(background: "bg.png", songBackground: {"a": "a.png"}, updatedAt: 30),
      );
      expect(
        [r.merged.background, r.merged.songBackground, r.push, r.pull],
        [
          "bg.png",
          {"a": "a.png"},
          false,
          true,
        ],
      );
    });

    test("song background removed on one side stays removed", () {
      final base = pl(songBackground: {"a": "a.png", "b": "b.png"});
      final r = mergePlaylist(
        base,
        pl(songBackground: {"b": "b.png"}, updatedAt: 20),
        pl(songBackground: {"a": "a.png", "b": "b2.png"}, updatedAt: 15),
      );
      expect(r.merged.songBackground, {"b": "b2.png"});
    });

    test("first merge: differing fields go to the newer side, ties local", () {
      final newer = mergePlaylist(
        null,
        pl(name: "L", updatedAt: 5),
        pl(name: "R", updatedAt: 9),
      );
      expect(newer.merged.name, "R");
      final tie = mergePlaylist(null, pl(name: "L"), pl(name: "R"));
      expect(tie.merged.name, "L");
    });

    test("playlistChanged ignores updatedAt", () {
      expect(playlistChanged(pl(), pl(updatedAt: 99)), isFalse);
      expect(playlistChanged(pl(), pl(applyBackground: true)), isTrue);
    });

    test("a stored base round-trips", () {
      final base = pl(
        songs: ["a", "b"],
        background: "bg.png",
        songBackground: {"a": "a.png"},
      );
      final json =
          jsonDecode(jsonEncode(base.toJson())) as Map<String, Object?>;
      expect(PlaylistVersion.fromJson(json).toJson(), base.toJson());
    });
  });

  group("settings", () {
    const keys = ["visualizerStyle", "theme", "backgroundDim", "fftSize"];
    const remote = {
      "visualizerStyle": SettingEntry("circle", 100),
      "theme": SettingEntry("Dark", 50),
      "backgroundDim": SettingEntry(40, 70),
    };
    final plan = planSettings(
      keys,
      {
        "visualizerStyle": "bottom",
        "theme": "Light",
        "backgroundDim": 40,
        "fftSize": 2048,
      },
      {"theme": 60},
      remote,
    );

    test("untracked key takes the server value", () {
      expect(plan.pull["visualizerStyle"]?.toJson(), {
        "value": "circle",
        "updatedAt": 100,
      });
    });

    test("newer local value is pushed", () {
      expect(plan.push["theme"]?.toJson(), {"value": "Light", "updatedAt": 60});
    });

    test("equal values only adopt the time", () {
      expect(plan.adopt, {"backgroundDim": 70});
    });

    test("key missing on the server is uploaded", () {
      expect(plan.push["fftSize"]?.toJson(), {"value": 2048, "updatedAt": 1});
    });

    test("a key set to null here is a value; a missing key is not set", () {
      final nulls = planSettings(
        ["a", "b"],
        {"a": null},
        {"a": 5},
        {"b": const SettingEntry(1, 0)},
      );
      expect(nulls.push["a"]?.toJson(), {"value": null, "updatedAt": 5});
      expect(nulls.push.containsKey("b"), isFalse);
      expect(nulls.pull, isEmpty);
    });
  });
}
