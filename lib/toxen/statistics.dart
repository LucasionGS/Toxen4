import "platform/folder_access.dart";

/// Usage counters (Toxen3 `Statistics`, `MISC-01`), stored as
/// `statistics.json` in the app data folder with Toxen3's keys.
///
/// Static manager: [load] at startup, then [start] counts playing time once
/// a second and saves every [saveInterval]. A damaged file is copied to
/// `statistics.json.corrupt` and counting starts from zero.
abstract final class Statistics {
  /// File name in the app data folder.
  static const fileName = "statistics.json";

  /// How often the counters are saved while running.
  static const saveInterval = Duration(seconds: 30);

  /// Number of launches (`timesOpened`).
  static int get timesOpened {
    // TODO(builder): backing field.
    throw UnimplementedError();
  }

  /// Number of songs started (`songsPlayed`).
  static int get songsPlayed {
    // TODO(builder): backing field.
    throw UnimplementedError();
  }

  /// Total playing time (`secondsPlayed`).
  static Duration get timePlayed {
    // TODO(builder): backing field in seconds.
    throw UnimplementedError();
  }

  /// Loads `statistics.json` from [appData]. Keys Toxen4 doesn't use
  /// (`totalDuration`) are kept and written back.
  static Future<void> load(FolderAccess appData) {
    // TODO(builder): parse, keep unknown keys, .corrupt on a parse error.
    throw UnimplementedError();
  }

  /// Counts one launch, then adds a second to [timePlayed] for every second
  /// [isPlaying] returns true, and saves every [saveInterval].
  static void start({required bool Function() isPlaying}) {
    // TODO(builder): timesOpened++, two periodic timers.
    throw UnimplementedError();
  }

  /// Counts one song start (`songsPlayed`).
  static void addSongPlayed() {
    // TODO(builder): increment.
    throw UnimplementedError();
  }

  /// Stops the timers and saves.
  static Future<void> stop() {
    // TODO(builder): cancel timers, save.
    throw UnimplementedError();
  }

  /// Writes `statistics.json` atomically (2-space JSON).
  static Future<void> save() {
    // TODO(builder): appData.writeText.
    throw UnimplementedError();
  }

  /// The counters as `statistics.json` keys.
  static Map<String, Object?> toJson() {
    // TODO(builder): secondsPlayed, songsPlayed, timesOpened + kept keys.
    throw UnimplementedError();
  }
}
