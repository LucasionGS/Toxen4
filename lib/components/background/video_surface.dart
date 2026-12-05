import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";

import "../../toxen/video/video_source.dart";
import "../../toxen/video/video_sync.dart";
import "media_kit_video_surface.dart";

/// A muted video player and the widget that shows its picture (`PB-16`,
/// `BG-07`). The only way the app reaches the video package: everything else
/// talks to this interface, so the package can be swapped in one file.
///
/// The player never makes sound and never takes audio focus; the sound of a
/// video song plays through the audio engine.
abstract interface class VideoSurface implements VideoPlayback {
  /// Creates the platform's player.
  factory VideoSurface() = MediaKitVideoSurface;

  /// Size of the picture in pixels, or `null` while it isn't known or the
  /// file has no picture (a `.webm` with only sound).
  ValueListenable<Size?> get videoSize;

  /// Opens [source], paused at the start. With [loop] it starts over at the
  /// end. Throws a [VideoSurfaceException] when the file can't be opened.
  Future<void> open(VideoSource source, {required bool loop});

  /// Closes the open file, if any.
  Future<void> close();

  /// The picture, filling its parent and fitted with [fit]. Shows nothing
  /// until a frame is ready.
  Widget build({required BoxFit fit});

  /// Stops the player and frees it.
  Future<void> dispose();
}

/// A video file the player couldn't open.
final class VideoSurfaceException implements Exception {
  /// Creates the exception.
  const VideoSurfaceException(this.message);

  /// What went wrong, as a sentence.
  final String message;

  @override
  String toString() => message;
}
