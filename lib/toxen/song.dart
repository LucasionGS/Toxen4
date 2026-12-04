import "playlist_settings_keys.dart";
import "song_paths.dart";
import "song_settings.dart";
import "storage/song_storage.dart";

export "song_paths.dart";
export "song_settings.dart";

/// One song: its metadata, file paths and setting overrides, in the shape of
/// Toxen3's `info.json` (`ISong`, `docs/toxen3-data.md` §3.1).
///
/// [Song.fromJson] and [toJson] keep Toxen3's keys, so Toxen3 and Toxen4 can
/// share one library folder. Toxen4-only data goes into the [SongSidecar],
/// never into `info.json`, because Toxen3 drops unknown keys when it saves.
///
/// A song is attached to the [SongStorage] that loaded it; file access goes
/// through [storage], never through paths built by hand.
class Song {
  /// Creates a song with [uid] and no other data.
  Song({required this.uid, SongPaths? paths, SongSettings? settings})
    : paths = paths ?? SongPaths(),
      settings = settings ?? SongSettings();

  /// Parses an `info.json` object.
  ///
  /// Throws a [SongValidationException] when [json] has no non-empty `uid`.
  /// Repairs such as a missing uid are made before this, by the storage
  /// listing (`song_info_repair.dart`).
  ///
  /// `playlistSettings` entries are read with their stored keys into
  /// [unmatchedPlaylistSettings]; [SongLibrary] moves the ones that name a
  /// known playlist into [playlistSettings] (`playlist_settings_keys.dart`).
  factory Song.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse metadata, paths, provider, duration (ms), hash,
    // SongSettings.fromJson(json), and the raw playlistSettings map.
    throw UnimplementedError();
  }

  /// Unique id: 16 characters from `[A-Za-z0-9]`. Playlists, the queue and
  /// sync refer to songs by it.
  final String uid;

  // Metadata
  String? artist; // null = "Unknown Artist" (or the first co-artist)
  List<String> coArtists = [];
  String? title; // null = "Unknown Title"
  String? album;
  String? genre;
  String? source; // free text: where the song came from
  String? url; // free text: link to where it came from
  String? language;
  List<String> tags = [];
  int? year; // can be 0, from Toxen3's `+input`

  /// File paths, relative to the song folder.
  SongPaths paths;

  /// Streaming provider reference (`provider` in `info.json`), kept as raw
  /// JSON until providers are ported. A song with `provider.id` is playable
  /// without media.
  Map<String, Object?>? provider;

  /// Length of the media, measured on first play (`PB-19`). Stored as
  /// `duration` in milliseconds. `null` = not measured yet.
  Duration? duration;

  /// Cache-busting token for image URLs. Renewed on every save, never synced.
  String hash = "";

  /// The song's own overrides of the global settings.
  SongSettings settings;

  /// Overrides per playlist, keyed by playlist id (`B-08`). Applied over
  /// [settings] when the song plays from that playlist.
  final Map<String, SongSettings> playlistSettings = {};

  /// `playlistSettings` entries whose key isn't a known playlist id: Toxen3's
  /// name keys that weren't matched yet, and entries of deleted playlists.
  /// Kept verbatim and written back.
  final Map<String, Map<String, Object?>> unmatchedPlaylistSettings = {};

  //#region Runtime state (not saved)

  /// The storage that loaded this song, or `null` before it is attached.
  SongStorage? storage;

  /// Whether the song has no media file and no provider, so it can't play.
  /// Such songs are kept and listed, never deleted (`docs/PLAN.md` §6.2).
  bool get isMissingMedia => paths.media == null && provider?["id"] == null;

  //#endregion

  /// The name shown for the artist: [artist], else the first co-artist,
  /// else "Unknown Artist".
  String get displayArtist {
    // TODO(builder): port Song.tsx:343-349.
    throw UnimplementedError();
  }

  /// "Artist - Title", as Toxen3's `getDisplayName`.
  String get displayName {
    // TODO(builder): port Song.getDisplayName.
    throw UnimplementedError();
  }

  /// The overrides for the playlist with id [playlistId], or `null`.
  SongSettings? playlistSettingsFor(String? playlistId) =>
      playlistId == null ? null : playlistSettings[playlistId];

  /// The stored value of an `info.json` key, such as `"backgroundDim"` or
  /// `"paths.background"`, or `null` when unset. Used by [SettingsResolver].
  Object? valueAt(String key) {
    // TODO(builder): "paths.x" reads [paths], anything else [settings].
    throw UnimplementedError();
  }

  /// The song as an `info.json` object.
  ///
  /// [playlists] are the known playlists. Each id-keyed entry of
  /// [playlistSettings] is also written under its playlist's current name, so
  /// Toxen3 sharing the library still finds it (`B-08`). Without playlists,
  /// only id keys and [unmatchedPlaylistSettings] are written.
  Map<String, Object?> toJson({List<PlaylistKey> playlists = const []}) {
    // TODO(builder): metadata, paths, settings.toJson(), duration in ms,
    // hash, and joinPlaylistSettingsKeys(...). Leave out null values.
    throw UnimplementedError();
  }

  /// Generates a new uid that isn't in [taken].
  static String generateUid({Set<String> taken = const {}}) {
    // TODO(builder): 16 random [A-Za-z0-9] characters (Song.tsx:408-418).
    throw UnimplementedError();
  }

  /// Generates a new [hash].
  static String randomHash() {
    // TODO(builder): up to 32 lower-case hex characters (Song.tsx:423-425).
    throw UnimplementedError();
  }

  /// Compares two songs for [sort] (`LIB-10`). Songs without the sort field
  /// come last, then everything is ordered by title (`B-10`).
  static int compare(Song a, Song b, SongSort sort) {
    // TODO(builder): case-insensitive compare with the B-10 tie-breaks.
    throw UnimplementedError();
  }
}

/// Orders of the song list.
enum SongSort {
  /// By artist, then title. The default (`LIB-10`).
  artist,

  /// By title.
  title,

  /// By album, then title.
  album,
}
