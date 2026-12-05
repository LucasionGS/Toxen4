import "dart:typed_data";

import "../toxen_exception.dart";
import "audio_effects.dart";

export "audio_effects.dart";

/// Plays songs and exposes the data the visualizers need.
///
/// Implementations are chosen once in `bootstrap.dart`. One track plays at a
/// time, two during a [crossfade].
abstract interface class AudioEngine {
  /// Short name of the backend, shown in diagnostics.
  String get name;

  /// Whether [init] completed and the engine can play audio.
  bool get isReady;

  /// Opens the audio output device. Must complete before anything is played.
  ///
  /// Throws an [AudioEngineException] when no output device can be opened.
  Future<void> init();

  /// Releases the audio device and every loaded track.
  Future<void> dispose();

  /// Loads [source] so it can be played.
  ///
  /// Throws an [AudioEngineException] when the file is missing or its format
  /// can't be decoded.
  Future<AudioTrack> load(AudioSource source);

  /// Frees a track loaded with [load]. Stops it first if it's playing.
  Future<void> unload(AudioTrack track);

  /// Starts [track] at [from], replacing whatever was playing.
  Future<void> play(AudioTrack track, {Duration from = Duration.zero});

  /// Pauses the current track. Does nothing when nothing is playing.
  Future<void> pause();

  /// Continues the current track after [pause].
  Future<void> resume();

  /// Moves the current track to [position], clamped to its length.
  Future<void> seek(Duration position);

  /// Stops the current track. It stays loaded.
  Future<void> stop();

  /// Starts [next] at [from] at volume 0 and fades it in while the current
  /// track fades out, both over [duration] (`PB-14`).
  ///
  /// Completes once [next] is playing: from then on [current], [position] and
  /// [events] follow [next]. The outgoing track never emits
  /// [PlaybackEventType.ended]; when its fade finishes it is stopped (not
  /// unloaded) and a [PlaybackEventType.fadedOut] event names it, so the
  /// caller can unload it. Starting another [play] or [crossfade] during a
  /// fade stops the outgoing track at once. With nothing playing, this is
  /// [play].
  Future<void> crossfade(
    AudioTrack next,
    Duration duration, {
    Duration from = Duration.zero,
  });

  /// Playback speed of the current and later tracks, 1 = normal (`PB-20`).
  /// Pitch changes with it, as with Toxen3's `playbackRate` on a media
  /// element.
  double get playbackRate;
  set playbackRate(double value);

  /// The effects applied to everything the engine plays (`AFX-01`).
  AudioEffects get effects;

  /// The track that is playing or paused, or `null` when stopped.
  AudioTrack? get current;

  /// Whether the current track is playing (not paused, stopped or ended).
  bool get isPlaying;

  /// Playback position of the current track, or [Duration.zero] when stopped.
  Duration get position;

  /// Output volume from 0 to 1. [readSpectrum] follows it, as in Toxen3 where
  /// the analyser sits after `media.volume`: at volume `v` every bin is
  /// `20 * log10(v)` dB lower.
  double get volume;
  set volume(double value);

  /// Playing, paused, ended and error events of the current track.
  Stream<PlaybackEvent> get events;

  /// Fills [out] with the current spectrum in Toxen3's `AudioAnalyser.read`
  /// form: `AnalyserNode.getByteFrequencyData` with an FFT of [fftSize]
  /// samples, smoothing 0.8 and -100 to -30 dB, then the front half of the
  /// bins in reverse order (low frequencies last).
  ///
  /// [fftSize] is rounded to the nearest power of two from 32 to 16384. [out]
  /// must hold `AnalyserSpectrum.lengthFor` of that many bytes. Called once
  /// per frame, and each call is one smoothing step. While paused, stopped or
  /// ended the analyser sees silence, so the bars fall away over about half a
  /// second and rise again on resume, as in Toxen3.
  void readSpectrum(Uint8List out, int fftSize);
}

/// Where a track's audio comes from.
sealed class AudioSource {
  const AudioSource();

  /// A file on disk. Not available on web.
  const factory AudioSource.file(String path) = FileAudioSource;

  /// Encoded audio in memory, such as a file read from OPFS on web. [name]
  /// is used to recognise the format and in error messages.
  const factory AudioSource.bytes(String name, Uint8List bytes) =
      BytesAudioSource;

  /// A stream the engine downloads before it plays, such as a provider's
  /// stream URL (`PB-25`). [name] labels the track in error messages and
  /// must not contain the URL, which may carry a token. [onProgress] is
  /// called with the downloaded fraction from 0 to 1 while the engine fetches
  /// it, if the server tells the length.
  const factory AudioSource.url(
    String url, {
    required String name,
    void Function(double fraction)? onProgress,
  }) = UrlAudioSource;

  /// A short label for diagnostics: the path or the name.
  String get label;
}

/// An [AudioSource] read from a file path.
final class FileAudioSource extends AudioSource {
  /// Creates a source for the file at [path].
  const FileAudioSource(this.path);

  /// Absolute path of the audio file.
  final String path;

  @override
  String get label => path;
}

/// An [AudioSource] held in memory.
final class BytesAudioSource extends AudioSource {
  /// Creates a source from encoded [bytes] named [name].
  const BytesAudioSource(this.name, this.bytes);

  /// File name, including the extension.
  final String name;

  /// The encoded file contents.
  final Uint8List bytes;

  @override
  String get label => name;
}

/// An [AudioSource] the engine downloads over HTTP.
///
/// Every engine downloads the whole stream first and then plays it from
/// memory: a provider's stream URL expires and doesn't always support
/// ranges, and on web that is the only way to reach the analyser.
final class UrlAudioSource extends AudioSource {
  /// Creates a source for the stream at [url], labelled [name].
  const UrlAudioSource(this.url, {required this.name, this.onProgress});

  /// The stream address.
  final String url;

  /// Human-readable name of the track, used in error messages.
  final String name;

  /// Reports the downloaded fraction while [AudioEngine.load] fetches [url].
  final void Function(double fraction)? onProgress;

  @override
  String get label => name;
}

/// A loaded track. Created by [AudioEngine.load] and only valid for the
/// engine that loaded it.
abstract interface class AudioTrack {
  /// Where the track was loaded from.
  AudioSource get source;

  /// Length of the track.
  Duration get duration;
}

/// What happened to the current track.
enum PlaybackEventType {
  /// Playback started or resumed.
  playing,

  /// Playback was paused.
  paused,

  /// The track played to its end.
  ended,

  /// Playback failed; see [PlaybackEvent.message].
  error,

  /// The outgoing track of a [AudioEngine.crossfade] finished fading and was
  /// stopped. It is still loaded.
  fadedOut,
}

/// An event on [AudioEngine.events].
final class PlaybackEvent {
  /// Creates an event of [type] for [track].
  const PlaybackEvent(this.type, this.track, {this.message});

  /// What happened.
  final PlaybackEventType type;

  /// The track it happened to.
  final AudioTrack track;

  /// Why playback failed, for [PlaybackEventType.error].
  final String? message;
}

/// Thrown when the audio backend fails in a way the user can act on.
class AudioEngineException extends ToxenException {
  /// Creates an exception with a [message] that says how to fix the problem.
  const AudioEngineException(
    super.message, {
    super.cause,
    this.kind = AudioEngineErrorKind.other,
  });

  /// What failed, for callers that recover from some failures.
  final AudioEngineErrorKind kind;

  @override
  String toString() => "AudioEngineException: $message";
}

/// What an [AudioEngineException] reports.
enum AudioEngineErrorKind {
  /// Anything not listed below: the output device, a missing file, a failed
  /// play or seek.
  other,

  /// The engine isn't initialised, so nothing could be tried.
  notReady,

  /// [AudioEngine.load] could not download a [UrlAudioSource]: the network is
  /// down, the server refused or the stream address has expired.
  download,

  /// [AudioEngine.load] found the file but couldn't decode its contents,
  /// such as a WebM saved as `.mp3`. Another decoder may still play it.
  undecodable,
}
