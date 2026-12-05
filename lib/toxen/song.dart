import "dart:math";

import "json_x.dart";
import "playlist_settings_keys.dart";
import "song_location.dart";
import "song_paths.dart";
import "song_settings.dart";
import "storage/song_storage.dart";
import "toxen_exception.dart";

export "song_location.dart";
export "song_paths.dart";
export "song_settings.dart";

/// One song: its metadata, file paths and setting overrides, in the shape of
/// Toxen3's `info.json` (`ISong`, `docs/toxen3-data.md` §3.1).
///
/// [Song.fromJson] and [toJson] keep Toxen3's keys, so Toxen3 and Toxen4 can
/// share one library folder. Keys this class doesn't model (a newer Toxen3's,
/// or an unknown key inside `paths`) are kept and written back unchanged, so
/// a save never deletes them from a synced copy. Toxen4-only data goes into
/// the [SongSidecar], never into `info.json`, because Toxen3 drops unknown
/// keys when it saves.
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
    final uid = json.nonEmptyString("uid");
    if (uid == null) {
      throw const SongValidationException(
        "This song's info.json has no uid. Delete the file so Toxen can "
        "rebuild it, or add a uid of 16 letters and digits.",
      );
    }
    final duration = json.number("duration");
    final song =
        Song(
            uid: uid,
            paths: SongPaths.fromJson(json.object("paths") ?? {}),
            settings: SongSettings.fromJson(json),
          )
          ..artist = json.string("artist")
          ..coArtists = json.stringList("coArtists") ?? []
          ..title = json.string("title")
          ..album = json.string("album")
          ..genre = json.string("genre")
          ..source = json.string("source")
          ..url = json.string("url")
          ..language = json.string("language")
          ..tags = json.stringList("tags") ?? []
          ..year = json.integer("year")
          ..provider = json.object("provider")
          ..duration = duration == null
              ? null
              : Duration(milliseconds: duration.round())
          ..hash = json.string("hash") ?? "";

    final storedPaths = json.object("paths");
    if (storedPaths != null) {
      for (final entry in storedPaths.entries) {
        if (!_pathKeys.contains(entry.key)) {
          song.unknownPathKeys[entry.key] = entry.value;
        }
      }
    }

    final stored = json.object("playlistSettings");
    if (stored != null) {
      for (final entry in stored.entries) {
        final value = entry.value;
        if (value is Map<String, Object?>) {
          song.unmatchedPlaylistSettings[entry.key] = value;
        }
      }
    }
    return song;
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

  /// Keys of `paths` that [SongPaths] doesn't model, kept verbatim and
  /// written back.
  final Map<String, Object?> unknownPathKeys = {};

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

  /// Where the song exists (`SYNC-01`). [SongLibrary] sets it when it joins
  /// the local listing with the cloud songs; a song nothing set is on this
  /// device only.
  SongLocation location = SongLocation.localOnly;

  /// Whether the song has no media file and no provider, so it can't play.
  /// Such songs are kept and listed, never deleted (`docs/PLAN.md` §6.2).
  bool get isMissingMedia => paths.media == null && provider?["id"] == null;

  //#endregion

  /// Replaces this song's saved data with [other]'s, keeping this object
  /// (and its [storage] and [location]), so everything holding it sees the
  /// new values. Used when sync rewrote the song's `info.json`. Renews
  /// [hash], because the files behind the paths may have changed too.
  ///
  /// Throws an [ArgumentError] when [other] is a different song.
  void updateFrom(Song other) {
    if (other.uid != uid) {
      throw ArgumentError.value(
        other.uid,
        "other",
        "Can't update the song \"$uid\" from a different song.",
      );
    }
    artist = other.artist;
    coArtists = [...other.coArtists];
    title = other.title;
    album = other.album;
    genre = other.genre;
    source = other.source;
    url = other.url;
    language = other.language;
    tags = [...other.tags];
    year = other.year;
    paths = other.paths;
    provider = other.provider;
    duration = other.duration;
    settings = other.settings;
    hash = randomHash();
    unknownPathKeys
      ..clear()
      ..addAll(other.unknownPathKeys);
    playlistSettings
      ..clear()
      ..addAll(other.playlistSettings);
    unmatchedPlaylistSettings
      ..clear()
      ..addAll(other.unmatchedPlaylistSettings);
  }

  /// The name shown for the artist: [artist], else the first co-artist,
  /// else "Unknown Artist".
  String get displayArtist {
    final coArtist = coArtists.isEmpty || coArtists.first.isEmpty
        ? null
        : coArtists.first;
    return artist ?? coArtist ?? "Unknown Artist";
  }

  /// "Artist - Title", as Toxen3's `getDisplayName`.
  String get displayName => "$displayArtist - ${title ?? "Unknown Title"}";

  /// The overrides for the playlist with id [playlistId], or `null`.
  SongSettings? playlistSettingsFor(String? playlistId) =>
      playlistId == null ? null : playlistSettings[playlistId];

  /// The stored value of an `info.json` key, such as `"backgroundDim"` or
  /// `"paths.background"`, or `null` when unset. Used by [SettingsResolver].
  Object? valueAt(String key) {
    const pathsPrefix = "paths.";
    if (key.startsWith(pathsPrefix)) {
      return paths[key.substring(pathsPrefix.length)];
    }
    return settings.valueAt(key);
  }

  /// The song as an `info.json` object.
  ///
  /// [playlists] are the known playlists. Each id-keyed entry of
  /// [playlistSettings] is also written under its playlist's current name, so
  /// Toxen3 sharing the library still finds it (`B-08`). Without playlists,
  /// only id keys and [unmatchedPlaylistSettings] are written.
  Map<String, Object?> toJson({List<PlaylistKey> playlists = const []}) {
    final json = <String, Object?>{"uid": uid};
    putNonNull(json, {
      "artist": artist,
      "title": title,
      "coArtists": coArtists.isEmpty ? null : coArtists,
      "album": album,
      "source": source,
      "url": url,
      "genre": genre,
      "language": language,
      "tags": tags.isEmpty ? null : tags,
      "year": year,
      "paths": paths.toJson(),
      "provider": provider,
    });
    if (unknownPathKeys.isNotEmpty) {
      json["paths"] = {...paths.toJson(), ...unknownPathKeys};
    }

    final settingsJson = settings.toJson()..remove("paths");
    json.addAll(settingsJson);

    final byId = <String, Map<String, Object?>>{};
    for (final entry in playlistSettings.entries) {
      final overrides = entry.value.toJson();
      if (overrides.isNotEmpty) byId[entry.key] = overrides;
    }
    putNonNull(json, {
      "playlistSettings": joinPlaylistSettings(
        byId,
        unmatchedPlaylistSettings,
        playlists,
      ),
      "hash": hash.isEmpty ? null : hash,
      "duration": duration?.inMilliseconds,
    });
    return json;
  }

  static const _pathKeys = {
    "dirname",
    "media",
    "background",
    "subtitles",
    "storyboard",
  };

  static const _idCharacters =
      "QWERTYUIOPASDFGHJKLZXCVBNMqwertyuiopasdfghjklzxcvbnm1234567890";

  /// Generates a new uid that isn't in [taken].
  static String generateUid({Set<String> taken = const {}}) {
    final random = Random.secure();
    String uid;
    do {
      uid = String.fromCharCodes(
        List.generate(
          16,
          (_) => _idCharacters.codeUnitAt(random.nextInt(_idCharacters.length)),
        ),
      );
    } while (taken.contains(uid));
    return uid;
  }

  /// Generates a new [hash].
  static String randomHash() {
    final random = Random();
    return List.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

  /// Compares two songs for [sort] (`LIB-10`). Songs without the sort field
  /// come last, then everything is ordered by title (`B-10`).
  static int compare(Song a, Song b, SongSort sort) {
    final (String? fieldA, String? fieldB) = switch (sort) {
      SongSort.artist => (a.artist, b.artist),
      SongSort.title => (a.title, b.title),
      SongSort.album => (a.album, b.album),
      SongSort.dateAdded => (a.title, b.title),
    };
    final byField = _compareOptional(fieldA, fieldB);
    if (byField != 0) return byField;
    final byTitle = _compareOptional(a.title, b.title);
    if (byTitle != 0) return byTitle;
    final byArtist = _compareOptional(a.artist, b.artist);
    return byArtist != 0 ? byArtist : a.uid.compareTo(b.uid);
  }

  /// Compares two songs for [SongSort.dateAdded] (`P-04`): the song added
  /// last comes first, songs whose date [dateOf] doesn't know come last, and
  /// equal dates fall back to [compare] by title.
  static int compareByDateAdded(
    Song a,
    Song b,
    DateTime? Function(Song song) dateOf,
  ) {
    final dateA = dateOf(a);
    final dateB = dateOf(b);
    if (dateA != null && dateB != null) {
      final byDate = dateB.compareTo(dateA);
      if (byDate != 0) return byDate;
    } else if (dateA != null || dateB != null) {
      return dateA != null ? -1 : 1;
    }
    return compare(a, b, SongSort.title);
  }

  // Missing and empty values sort after present ones
  static int _compareOptional(String? a, String? b) {
    final hasA = a != null && a.isNotEmpty;
    final hasB = b != null && b.isNotEmpty;
    if (!hasA || !hasB) return hasA == hasB ? 0 : (hasA ? -1 : 1);
    return a.toLowerCase().compareTo(b.toLowerCase());
  }
}

/// Orders of the song list.
enum SongSort {
  /// By artist, then title. The default (`LIB-10`).
  artist("Artist"),

  /// By title.
  title("Title"),

  /// By album, then title.
  album("Album"),

  /// Newest first, by when the song's files were added to the library
  /// (`P-04`). Toxen3 doesn't store a date, so it is read from the files.
  dateAdded("Date added");

  const SongSort(this.label);

  /// Name shown in the sort menu.
  final String label;
}
