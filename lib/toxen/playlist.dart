import "dart:math";

import "json_x.dart";
import "toxen_exception.dart";

/// A playlist: a named, ordered list of song uids (`playlists.json`,
/// `docs/toxen3-data.md` §3.3).
///
/// Songs play in [songList] order (`PL-10`). Uids of songs that aren't loaded
/// (missing folders, cloud-only songs) are always kept and written back
/// (`PL-08`).
class Playlist {
  /// Creates a playlist named [name] with [id].
  Playlist({
    required this.id,
    required this.name,
    List<String>? songList,
    this.background,
    this.applyBackground = false,
    Map<String, String>? songBackground,
    DateTime? lastModified,
  }) : songList = songList ?? [],
       songBackground = songBackground ?? {},
       lastModified = lastModified ?? DateTime.now();

  /// Parses one entry of `playlists.json`.
  ///
  /// A missing `id` gets a new one and sets [needsSave], as do the other
  /// load defaults of `Playlist.tsx:30-37`. Throws a [ToxenException] when
  /// `name` or `songList` is missing.
  factory Playlist.fromJson(Map<String, Object?> json) {
    final name = json.string("name");
    final songList = json.stringList("songList");
    if (name == null || songList == null) {
      throw const ToxenException(
        "A playlist in playlists.json has no name or no songList. Fix or "
        "remove that entry and reload the library.",
      );
    }

    final storedId = json.nonEmptyString("id");
    final applyBackground = json.boolean("applyBackground");
    final songBackground = json.object("songBackground");
    final lastModified = json.number("lastModified");

    final background = <String, String>{};
    if (songBackground != null) {
      for (final entry in songBackground.entries) {
        final value = entry.value;
        if (value is String) background[entry.key] = value;
      }
    }

    return Playlist(
        id: storedId ?? generateId(),
        name: name,
        songList: songList,
        background: json.nonEmptyString("background"),
        applyBackground: applyBackground ?? false,
        songBackground: background,
        lastModified: lastModified == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(lastModified.round()),
      )
      ..needsSave =
          storedId == null ||
          applyBackground == null ||
          songBackground == null ||
          lastModified == null;
  }

  /// Sync key: 16 characters from `[A-Za-z0-9]`. Also the key of
  /// [Song.playlistSettings].
  final String id;

  /// Display name. Not unique.
  String name;

  /// Song uids in play order. May hold uids that aren't loaded.
  final List<String> songList;

  /// File name in `<library>/.playlistBackgrounds/`, or an absolute path in
  /// older files. `null` = none.
  String? background;

  /// Whether [background] is shown for every song of the playlist.
  bool applyBackground;

  /// Legacy per-song backgrounds, `{uid: fileName}`. Kept and saved, but no
  /// longer used to pick a background.
  final Map<String, String> songBackground;

  /// When the playlist last changed. Stored in Unix milliseconds.
  DateTime lastModified;

  /// Whether the user put [songList] in order by hand, so adding songs must
  /// not re-sort it by artist.
  ///
  /// Not part of `playlists.json`: Toxen3 writes only the keys it knows, so
  /// the flag would be lost on its next save. `Playlists` keeps it in
  /// `Playlists.orderFileName` instead.
  bool isHandOrdered = false;

  /// Whether loading filled in missing data, so `playlists.json` should be
  /// saved.
  bool needsSave = false;

  /// Whether [uid] is in [songList].
  bool contains(String uid) => songList.contains(uid);

  /// The playlist as a `playlists.json` entry.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{"id": id, "name": name};
    putNonNull(json, {
      "background": background,
      "applyBackground": applyBackground,
      "songBackground": songBackground,
      "songList": songList,
      "lastModified": lastModified.millisecondsSinceEpoch,
    });
    return json;
  }

  static const _idCharacters =
      "QWERTYUIOPASDFGHJKLZXCVBNMqwertyuiopasdfghjklzxcvbnm1234567890";

  /// Generates a new playlist id.
  static String generateId() {
    final random = Random.secure();
    return String.fromCharCodes(
      List.generate(
        16,
        (_) => _idCharacters.codeUnitAt(random.nextInt(_idCharacters.length)),
      ),
    );
  }
}
