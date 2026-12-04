import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/playlist.dart";
import "package:toxen/toxen/toxen_exception.dart";

// Example from docs/toxen3-data.md §7.3
const _entry = """
{
  "id": "Qm4T8wXz1LpR6aVn",
  "name": "Chill",
  "background": "kP2sD9fG4hJ7lZ0x.jpg",
  "applyBackground": true,
  "songBackground": {},
  "songList": ["aZ3kP9qLm2Xc7RtB", "Bc8dE1fG2hI3jK4l"],
  "lastModified": 1764850000000
}
""";

void main() {
  test("a complete entry round trips", () {
    final json = jsonDecode(_entry) as Map<String, Object?>;
    final playlist = Playlist.fromJson(json);
    expect(playlist.needsSave, isFalse);
    expect(playlist.name, "Chill");
    expect(playlist.applyBackground, isTrue);
    expect(
      playlist.lastModified,
      DateTime.fromMillisecondsSinceEpoch(1764850000000),
    );
    expect(playlist.toJson(), json);
  });

  test("missing data gets Toxen3's load defaults and needsSave", () {
    final playlist = Playlist.fromJson({
      "name": "Rock",
      "songList": ["a"],
    });
    expect(playlist.id, matches(RegExp(r"^[A-Za-z0-9]{16}$")));
    expect(playlist.applyBackground, isFalse);
    expect(playlist.songBackground, isEmpty);
    expect(playlist.background, isNull);
    expect(playlist.needsSave, isTrue);
    expect(playlist.toJson().containsKey("background"), isFalse);
  });

  test("a missing name or songList is an error", () {
    expect(
      () => Playlist.fromJson({"songList": []}),
      throwsA(isA<ToxenException>()),
    );
    expect(
      () => Playlist.fromJson({"name": "x"}),
      throwsA(isA<ToxenException>()),
    );
  });

  test("an empty background reads as none", () {
    final playlist = Playlist.fromJson({
      "name": "x",
      "songList": <String>[],
      "background": "",
    });
    expect(playlist.background, isNull);
  });
}
