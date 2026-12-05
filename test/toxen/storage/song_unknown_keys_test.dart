import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";

void main() {
  // What a newer Toxen3 might write: keys this Toxen4 doesn't model, at the
  // top level and inside paths, with nulls and nested values
  final info = <String, Object?>{
    "uid": "abcdefghijklmnop",
    "artist": "Artist",
    "title": "Title",
    "paths": {
      "dirname": "Song",
      "media": "a.mp3",
      "waveform": "wave.json",
      "futureNull": null,
    },
    "futureFlag": true,
    "futureNull": null,
    "futureObject": {
      "nested": [
        1,
        2,
        {"deep": "value"},
      ],
    },
    "backgroundDim": 0.5,
    "playlistSettings": {
      "Gone": {"backgroundDim": 0.2, "futureSetting": 1},
    },
  };

  test("Song keeps unknown keys through fromJson and toJson", () {
    final song = Song.fromJson(info);
    final json = song.toJson();
    expect(json["futureFlag"], true);
    expect(json.containsKey("futureNull"), isTrue);
    expect(json["futureNull"], isNull);
    expect(json["futureObject"], info["futureObject"]);
    expect(json["paths"], info["paths"]);
    expect(
      jsonEncode(json["playlistSettings"]),
      jsonEncode(info["playlistSettings"]),
    );
    expect(json["backgroundDim"], 0.5);
  });

  test("a changed path keeps the unknown paths keys", () {
    final song = Song.fromJson(info);
    song.paths.media = "b.mp3";
    final paths = song.toJson()["paths"]! as Map<String, Object?>;
    expect(paths["media"], "b.mp3");
    expect(paths["waveform"], "wave.json");
    expect(paths.containsKey("futureNull"), isTrue);
  });

  test("saveInfo writes the unknown keys back to disk unchanged", () async {
    final temp = Directory.systemTemp.createTempSync("toxen_unknown_keys");
    addTearDown(() => temp.deleteSync(recursive: true));
    final folder = Directory(p.join(temp.path, "Song"))..createSync();
    File(p.join(folder.path, "info.json")).writeAsStringSync(jsonEncode(info));

    final storage = LocalSongStorage(temp.path);
    final song = Song.fromJson(info);
    await storage.saveInfo(song);

    final saved = jsonDecode(
      File(p.join(folder.path, "info.json")).readAsStringSync(),
    ) as Map<String, Object?>;
    for (final key in ["futureFlag", "futureNull", "futureObject", "paths"]) {
      expect(saved.containsKey(key), isTrue, reason: key);
      expect(jsonEncode(saved[key]), jsonEncode(info[key]), reason: key);
    }
    // The raw read the merge uses sees them too
    expect(await storage.readInfoJson(song), saved);
  });

  test("a new song is on this device only", () {
    expect(Song(uid: "u").location, SongLocation.localOnly);
  });
}
