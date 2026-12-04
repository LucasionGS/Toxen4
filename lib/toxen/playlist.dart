/// A playlist: a named, ordered list of song uids (`playlists.json`,
/// `docs/toxen3-data.md` §3.3).
///
/// Songs play in [songList] order (`PL-10`). Uids of songs that aren't loaded
/// are kept when the library loaded incompletely (`PL-08`).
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
    // TODO(builder): parse, applying Toxen3's load defaults.
    throw UnimplementedError();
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

  /// Whether loading filled in missing data, so `playlists.json` should be
  /// saved.
  bool needsSave = false;

  /// Whether [uid] is in [songList].
  bool contains(String uid) => songList.contains(uid);

  /// The playlist as a `playlists.json` entry.
  Map<String, Object?> toJson() {
    // TODO(builder): Toxen3 keys; lastModified in ms; leave out null values.
    throw UnimplementedError();
  }

  /// Generates a new playlist id.
  static String generateId() {
    // TODO(builder): 16 random [A-Za-z0-9] characters.
    throw UnimplementedError();
  }
}
