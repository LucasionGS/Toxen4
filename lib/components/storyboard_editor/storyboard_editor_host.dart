import "package:flutter/foundation.dart";

import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/storage/song_storage.dart";
import "../../toxen/storyboard/storyboard.dart";
import "../../toxen/storyboard/storyboard_writer.dart";
import "../../toxen/toxen_exception.dart";
import "../edit_song/background_file_source.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";

/// What the storyboard editor needs from the rest of the app: the playhead
/// and transport, the live preview, and the song's files.
///
/// It is separate so the session, the timeline and the inspector work
/// without a player. Tests pass a fake, and the app passes
/// [PlayerStoryboardEditorHost]. Mirrors `SubtitleEditorHost`.
abstract interface class StoryboardEditorHost {
  /// The song whose storyboard is edited.
  Song get song;

  /// The playback position, read when asked. Per-frame drawing reads this
  /// value.
  Duration get position;

  /// The length of the song, or zero while it is unknown.
  Duration get duration;

  /// Whether the song is playing, not paused.
  bool get isPlaying;

  /// Notifies when playback starts, pauses, seeks or changes speed. This is
  /// for the transport widgets, not for every frame.
  Listenable get playbackChanges;

  /// Playback speed, 0.5 to 2 (`PB-20`).
  double get playbackRate;
  set playbackRate(double value);

  /// Moves playback to [target], clamped to the song.
  Future<void> seek(Duration target);

  /// Starts playback.
  Future<void> play();

  /// Pauses playback.
  Future<void> pause();

  /// Shows [storyboard] in the live preview (`StoryboardRuntime`).
  void showStoryboard(Storyboard storyboard);

  /// Reads and parses the song's storyboard without validation, so
  /// half-written files open. Returns null when the song has none.
  ///
  /// Throws a `ToxenException` with a readable message when the song names
  /// a storyboard file that is missing or can't be parsed, so the editor
  /// can tell it from "no storyboard" and won't silently save over it.
  Future<Storyboard?> loadStoryboard();

  /// Writes [storyboard] to the song's storyboard file. When the song has
  /// no storyboard yet, it writes `storyboard.tsb` and makes that the
  /// song's storyboard. Shows the outcome as a notification and returns
  /// whether it was saved.
  Future<bool> saveStoryboard(Storyboard storyboard);

  /// Whether timing may be off because the media isn't Ogg, so the editor
  /// warns first.
  bool get needsOggWarning;

  /// Whether this platform can convert the media to Ogg (desktop with
  /// ffmpeg).
  bool get canConvertToOgg;

  /// Converts the media to an Ogg file next to it and makes that the song's
  /// media. Shows a notification on failure, and returns whether it worked.
  Future<bool> convertToOgg();

  /// The song folder's images, for image arguments.
  BackgroundFileSource get imageSource;
}

/// The [StoryboardEditorHost] of the running app: the player, the
/// storyboard runtime, the song's storage and the media tools.
///
/// Its bodies are today's `StoryboardEditorController` `_load`, `save`,
/// `convertToOgg` and `needsOggWarning`, moved here.
class PlayerStoryboardEditorHost implements StoryboardEditorHost {
  /// Creates the host for [song] in the app of [services].
  PlayerStoryboardEditorHost(this.services, this.song);

  /// The app's services.
  final ToxenServices services;

  @override
  final Song song;

  @override
  Duration get position => services.player.engine.position;

  @override
  Duration get duration => services.player.duration;

  @override
  bool get isPlaying => services.player.isPlaying;

  @override
  Listenable get playbackChanges => services.player;

  @override
  double get playbackRate => services.player.playbackRate;

  @override
  set playbackRate(double value) => services.player.playbackRate = value;

  @override
  Future<void> seek(Duration target) => services.player.seek(target);

  @override
  Future<void> play() => services.player.resume();

  @override
  Future<void> pause() => services.player.pause();

  @override
  void showStoryboard(Storyboard storyboard) =>
      services.storyboard.setStoryboard(storyboard);

  @override
  Future<Storyboard?> loadStoryboard() async {
    final path = song.paths.storyboard;
    final storage = song.storage;
    if (path == null || path.isEmpty || storage == null) return null;
    final String? text;
    try {
      text = await storage.readText(song, path);
    } on ToxenException catch (error) {
      Notify.error("Failed to load storyboard: ${error.message}");
      rethrow;
    }
    if (text == null) {
      final message = "Storyboard file \"$path\" not found.";
      Notify.error(message);
      throw ToxenException(message);
    }
    try {
      return parseStoryboard(text, validateFields: false);
    } on ToxenException catch (error) {
      Notify.error("Failed to load storyboard: ${error.message}");
      rethrow;
    }
  }

  @override
  Future<bool> saveStoryboard(Storyboard storyboard) async {
    if (SongLibrary.isReadOnly) {
      Notify.error(
        "The library is read-only until the Toxen3 import is applied or "
        "skipped, so the storyboard can't be saved yet.",
      );
      return false;
    }
    final storage = song.storage;
    if (storage == null) {
      Notify.error(
        "Failed to save storyboard: the song isn't part of a library.",
      );
      return false;
    }
    final current = song.paths.storyboard;
    final path = current == null || current.isEmpty
        ? defaultStoryboardFile
        : current;
    try {
      await storage.writeFile(
        song,
        path,
        SongWriteText(serializeStoryboard(storyboard)),
      );
      if (current != path) {
        song.paths.storyboard = path;
        await SongLibrary.saveSong(song);
      }
      Notify.log("Storyboard saved", expiresIn: const Duration(seconds: 2));
      return true;
    } on ToxenException catch (error) {
      Notify.error("Failed to save storyboard: ${error.message}");
      return false;
    }
  }

  @override
  bool get needsOggWarning =>
      song.provider == null &&
      !(song.paths.media?.toLowerCase().endsWith(".ogg") ?? false);

  @override
  bool get canConvertToOgg => services.platform.mediaTools.canTranscode;

  @override
  Future<bool> convertToOgg() async {
    final storage = song.storage;
    final media = song.paths.media;
    final input = media == null ? null : storage?.fileLocation(song, media);
    if (storage == null || media == null || input == null) {
      Notify.error("Failed to convert: the song has no local media file.");
      return false;
    }
    final dot = media.lastIndexOf(".");
    final slash = media.lastIndexOf("/");
    final target = "${dot > slash ? media.substring(0, dot) : media}.ogg";
    final output = storage.fileLocation(song, target);
    if (output == null) {
      Notify.error("Failed to convert: the song's folder isn't on disk.");
      return false;
    }
    try {
      await services.platform.mediaTools.convertToOgg(input, output);
      song.paths.media = target;
      await SongLibrary.saveSong(song);
      return true;
    } on ToxenException catch (error) {
      Notify.error("Failed to convert to .OGG: ${error.message}");
      return false;
    }
  }

  @override
  BackgroundFileSource get imageSource => SongImageSource(song);
}
