import "dart:async";

import "package:flutter/foundation.dart";

import "change_signal.dart";
import "library_index.dart";
import "result.dart";
import "song.dart";
import "storage/song_storage.dart";

/// The loaded songs of the library (Toxen3 `SongLibrary`).
///
/// Static manager: [load] runs at startup from `bootstrap.dart` and again
/// when the library folder changes. Loading lists the storage, builds the uid
/// index (duplicate uids get new ones), loads [Playlists], moves Toxen3's
/// name-keyed playlist settings to playlist ids, and saves every song whose
/// info was repaired (`B-08`, `B-11`). Songs without media are kept and
/// flagged (`LIB-06`, `docs/PLAN.md` §6.2).
///
/// Never shows UI: problems go out on [events], and the UI notifies
/// (`NTF-07`).
abstract final class SongLibrary {
  /// Typed events. Subscribe with `SongLibrary.events.loaded.listen(...)`.
  static final events = SongLibraryEvents._();

  /// Notifies when [songs] changes: load, import, delete, sort.
  static Listenable get listenable => _signal;
  static final _signal = ChangeSignal();

  /// Every loaded song, in [sortOrder]. Includes songs flagged
  /// [Song.isMissingMedia].
  static List<Song> get songs {
    // TODO(builder): unmodifiable view of the sorted list.
    throw UnimplementedError();
  }

  /// The storage the songs were loaded from, or `null` before [load].
  static SongStorage? get storage {
    // TODO(builder): set by load.
    throw UnimplementedError();
  }

  /// Whether [load] completed at least once.
  static bool get isLoaded {
    // TODO(builder): set by load.
    throw UnimplementedError();
  }

  /// Whether the last [load] read every folder. When `false`, playlists keep
  /// uids that weren't found (`PL-08`).
  static bool get isComplete {
    // TODO(builder): no skipped folders in the last load.
    throw UnimplementedError();
  }

  /// The order of [songs]. Artist by default (`LIB-10`).
  static SongSort get sortOrder {
    // TODO(builder): backing field, default SongSort.artist.
    throw UnimplementedError();
  }

  /// The song with [uid], or `null`.
  static Song? getSong(String uid) {
    // TODO(builder): map lookup.
    throw UnimplementedError();
  }

  /// Loads the library from [storage], replacing the loaded songs.
  ///
  /// [onProgress] gets folders read and the total, for the loading screen.
  /// With [persistRepairs] false nothing is written, which the import dry
  /// run relies on. Throws a [SongStorageException] when the library folder
  /// can't be listed; single unreadable folders are reported instead.
  static Future<LibraryLoadReport> load(
    SongStorage storage, {
    void Function(int done, int total)? onProgress,
    bool persistRepairs = true,
  }) {
    // TODO(builder): listSongs → buildLibraryIndex → Song.fromJson →
    // Playlists.load → split playlist settings keys → save repaired songs.
    throw UnimplementedError();
  }

  /// Re-sorts [songs] by [sort] and notifies.
  static void sort(SongSort sort) {
    // TODO(builder): Song.compare.
    throw UnimplementedError();
  }

  /// Imports media files at [paths] as new songs (`LIB-08`, `IMP-02`): one
  /// new folder per file, the file copied in, the info built from its name
  /// (`LIB-07`). Unsupported files fail on their own.
  static Future<List<Result<Song>>> importMedia(List<String> paths) {
    // TODO(builder): createSongFolder, writeFile(diskFile), buildSongInfo,
    // saveInfo, insert in sort order.
    throw UnimplementedError();
  }

  /// Saves [song]'s info through its storage. Throws a
  /// [SongStorageException] when it can't be written.
  static Future<void> saveSong(Song song) {
    // TODO(builder): song.storage!.saveInfo(song).
    throw UnimplementedError();
  }
}

/// What a [SongLibrary.load] found.
final class LibraryLoadReport {
  /// Creates a report.
  const LibraryLoadReport({
    required this.songCount,
    required this.skipped,
    required this.missingMedia,
    required this.reassigned,
    required this.repairedCount,
  });

  /// Number of songs loaded, including ones without media.
  final int songCount;

  /// Folders that couldn't be read (`LIB-05`).
  final List<SkippedSongFolder> skipped;

  /// Songs without media or provider (`LIB-06`).
  final List<Song> missingMedia;

  /// Songs that got a new uid because another folder had theirs.
  final List<UidReassignment> reassigned;

  /// Number of songs whose `info.json` was repaired (and saved, unless the
  /// load didn't persist).
  final int repairedCount;
}

/// Typed events of [SongLibrary].
final class SongLibraryEvents {
  SongLibraryEvents._();

  // Library loaded
  final _loaded = StreamController<LibraryLoadReport>.broadcast();

  /// A [SongLibrary.load] finished. The UI shows the skipped and
  /// missing-media notices from the report (`NTF-07`).
  Stream<LibraryLoadReport> get loaded => _loaded.stream;

  // Song saved
  final _saved = StreamController<Song>.broadcast();

  /// A song's info was saved.
  Stream<Song> get saved => _saved.stream;
}
