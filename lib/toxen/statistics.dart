import "dart:async";
import "dart:convert";

import "package:flutter/foundation.dart";

import "json_x.dart";
import "platform/folder_access.dart";
import "toxen_exception.dart";

/// Usage counters (Toxen3 `Statistics`, `MISC-01`), stored as
/// `statistics.json` in the app data folder with Toxen3's keys.
///
/// Static manager: [load] at startup, then [start] counts playing time once
/// a second and saves every [saveInterval]. A damaged file is copied to
/// `statistics.json.corrupt` and counting starts from zero. A file that
/// can't be read at all, or a damaged one that can't be copied, blocks
/// saving until the next successful [load], so the counters are never
/// replaced by zeros (as `SET-78` does for settings).
abstract final class Statistics {
  /// File name in the app data folder.
  static const fileName = "statistics.json";

  /// How often the counters are saved while running.
  static const saveInterval = Duration(seconds: 30);

  static FolderAccess? _appData;
  static int _timesOpened = 0;
  static int _songsPlayed = 0;
  static int _secondsPlayed = 0;
  static final _extra = <String, Object?>{};
  static Timer? _countTimer;
  static Timer? _saveTimer;

  // Why the last load failed, which blocks saving; null = loaded
  static String? _loadFailure;

  /// Number of launches (`timesOpened`).
  static int get timesOpened => _timesOpened;

  /// Number of songs started (`songsPlayed`).
  static int get songsPlayed => _songsPlayed;

  /// Total playing time (`secondsPlayed`).
  static Duration get timePlayed => Duration(seconds: _secondsPlayed);

  /// Loads `statistics.json` from [appData]. Keys Toxen4 doesn't use
  /// (`totalDuration`) are kept and written back.
  ///
  /// Never throws: statistics that can't be read must not block startup.
  static Future<void> load(FolderAccess appData) async {
    _appData = appData;
    _timesOpened = 0;
    _songsPlayed = 0;
    _secondsPlayed = 0;
    _extra.clear();
    _loadFailure = null;

    final String? text;
    try {
      text = await appData.readText(fileName);
    } catch (error) {
      _failLoad("Toxen couldn't read $fileName in ${appData.path}: $error");
      return;
    }
    if (text == null) return;

    Map<String, Object?>? parsed;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, Object?>) parsed = decoded;
    } on FormatException {
      parsed = null;
    }
    if (parsed == null) {
      try {
        await appData.copy(fileName, "$fileName.corrupt");
      } catch (error) {
        _failLoad(
          "$fileName in ${appData.path} isn't valid JSON, and Toxen couldn't "
          "keep a copy of it as $fileName.corrupt: $error",
        );
      }
      return;
    }

    _timesOpened = parsed.integer("timesOpened") ?? 0;
    _songsPlayed = parsed.integer("songsPlayed") ?? 0;
    _secondsPlayed = parsed.integer("secondsPlayed") ?? 0;
    for (final entry in parsed.entries) {
      if (!_counterKeys.contains(entry.key)) _extra[entry.key] = entry.value;
    }
  }

  static const _counterKeys = {"timesOpened", "songsPlayed", "secondsPlayed"};

  static void _failLoad(String reason) {
    _loadFailure =
        "$reason Toxen won't save statistics until the file can be read, so "
        "your counters aren't replaced. Fix the file or its permissions, then "
        "restart Toxen.";
    debugPrint(_loadFailure);
  }

  /// Counts one launch, then adds a second to [timePlayed] for every second
  /// [isPlaying] returns true, and saves every [saveInterval].
  static void start({required bool Function() isPlaying}) {
    _countTimer?.cancel();
    _saveTimer?.cancel();
    _timesOpened++;
    _countTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (isPlaying()) _secondsPlayed++;
    });
    _saveTimer = Timer.periodic(saveInterval, (_) => unawaited(_saveQuietly()));
  }

  static Future<void> _saveQuietly() async {
    try {
      await save();
    } on ToxenException catch (error) {
      debugPrint(error.message);
    }
  }

  /// Counts one song start (`songsPlayed`).
  static void addSongPlayed() => _songsPlayed++;

  /// Stops the timers and saves.
  static Future<void> stop() {
    _countTimer?.cancel();
    _saveTimer?.cancel();
    _countTimer = null;
    _saveTimer = null;
    return save();
  }

  /// Writes `statistics.json` atomically (2-space JSON).
  ///
  /// Throws a [ToxenException] when it can't be written, or when the last
  /// [load] couldn't read the existing file.
  static Future<void> save() async {
    final appData = _appData;
    if (appData == null) {
      throw const ToxenException(
        "Statistics can't be saved before they are loaded.",
      );
    }
    final failure = _loadFailure;
    if (failure != null) throw ToxenException(failure);
    try {
      await appData.writeText(
        fileName,
        const JsonEncoder.withIndent("  ").convert(toJson()),
      );
    } catch (error) {
      throw ToxenException(
        "Toxen couldn't save $fileName in ${appData.path}: $error",
        cause: error,
      );
    }
  }

  /// The counters as `statistics.json` keys.
  static Map<String, Object?> toJson() => {
    "timesOpened": _timesOpened,
    "secondsPlayed": _secondsPlayed,
    "songsPlayed": _songsPlayed,
    ..._extra,
  };
}
