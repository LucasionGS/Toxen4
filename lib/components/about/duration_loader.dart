import "../../toxen/audio/audio_engine.dart";
import "../../toxen/media_formats.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";

/// What [loadMissingDurations] did.
final class DurationLoadResult {
  /// Creates the result.
  const DurationLoadResult({required this.measured, required this.skipped});

  /// Songs whose length was measured and saved.
  final int measured;

  /// Songs that couldn't be measured: no media file, a format that needs
  /// ffmpeg, or a file that failed to load. They are measured on first play.
  final int skipped;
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
  try {
    final source = await storage.audioSource(song, media);
    if (source == null) return false;
    final track = await engine.load(source);
    final length = track.duration;
    await engine.unload(track);
    if (length <= Duration.zero) return false;
    song.duration = length;
    await SongLibrary.saveSong(song);
    return true;
  } on ToxenException {
    return false;
  }
}
