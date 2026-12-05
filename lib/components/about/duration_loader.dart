import "package:flutter/foundation.dart";

import "../../toxen/audio/audio_engine.dart";
import "../../toxen/media_formats.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";

/// What [loadMissingDurations] did.
final class DurationLoadResult {
  /// Creates the result.
  const DurationLoadResult({
    required this.measured,
    required this.skipped,
    this.isReadOnly = false,
  });

  /// Songs whose length was measured and saved.
  final int measured;

  /// Songs that couldn't be measured: no media file, a format that needs
  /// ffmpeg, or a file that failed to load. They are measured on first play.
  final int skipped;

  /// Whether nothing was measured because the library is read-only, so a
  /// length couldn't be saved.
  final bool isReadOnly;
}

/// The one length-measuring run of the app, so leaving the About panel and
/// coming back neither starts a second run nor re-enables the button.
abstract final class DurationLoadJob {
  /// The progress text while a run is going, `null` when none is.
  static final ValueNotifier<String?> progress = ValueNotifier(null);

  static Future<DurationLoadResult>? _running;

  /// Whether a run is going.
  static bool get isRunning => _running != null;

  /// Starts [loadMissingDurations] unless a run is going, and returns the
  /// result of the run that is.
  static Future<DurationLoadResult> start(
    AudioEngine engine,
    Iterable<Song> songs,
  ) {
    return _running ??= _run(engine, songs);
  }

  static Future<DurationLoadResult> _run(
    AudioEngine engine,
    Iterable<Song> songs,
  ) async {
    progress.value = "Calculating durations...";
    try {
      return await loadMissingDurations(
        engine,
        songs,
        onProgress: (done, total) {
          progress.value = "Calculated $done/$total durations";
        },
      );
    } finally {
      _running = null;
      progress.value = null;
    }
  }
}

/// Measures the length of every song in [songs] that has none (`LIB-27`,
/// Toxen3 `Song.calculateFullDuration`): loads its media in [engine] without
/// playing it, reads the length, unloads it and saves the song's info.
///
/// Files that need ffmpeg to load are skipped, as converting a whole library
/// here would take long; the player measures them on first play (`PB-19`).
/// [onProgress] gets the number of songs handled so far and the total.
Future<DurationLoadResult> loadMissingDurations(
  AudioEngine engine,
  Iterable<Song> songs, {
  void Function(int done, int total)? onProgress,
}) async {
  final missing = songs.where((song) => song.duration == null).toList();
  if (SongLibrary.isReadOnly) {
    return DurationLoadResult(
      measured: 0,
      skipped: missing.length,
      isReadOnly: true,
    );
  }
  var measured = 0;
  var skipped = 0;
  for (var i = 0; i < missing.length; i++) {
    final song = missing[i];
    if (await _measure(engine, song)) {
      measured++;
    } else {
      skipped++;
    }
    onProgress?.call(i + 1, missing.length);
  }
  return DurationLoadResult(measured: measured, skipped: skipped);
}

Future<bool> _measure(AudioEngine engine, Song song) async {
  final media = song.paths.media;
  final storage = song.storage;
  if (media == null || storage == null) return false;
  if (MediaPlaybackRoute.of(media, canTranscode: false) !=
      MediaPlaybackRoute.native) {
    return false;
  }
  AudioTrack? track;
  try {
    final source = await storage.audioSource(song, media);
    if (source == null) return false;
    track = await engine.load(source);
    final length = track.duration;
    if (length <= Duration.zero) return false;
    song.duration = length;
    await SongLibrary.saveSong(song);
    return true;
  } on Object catch (error) {
    debugPrint("Measuring \"${song.displayName}\" failed: $error");
    return false;
  } finally {
    if (track != null) {
      try {
        await engine.unload(track);
      } on Object catch (error) {
        debugPrint("Unloading \"${song.displayName}\" failed: $error");
      }
    }
  }
}
