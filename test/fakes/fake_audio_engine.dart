import "dart:async";
import "dart:typed_data";

import "package:toxen/toxen/audio/audio_engine.dart";

/// An [AudioEngine] that plays nothing and records what it was asked.
///
/// [onLoad] runs for every [load]; return a length, or throw an
/// [AudioEngineException] to fail the load.
class FakeAudioEngine implements AudioEngine {
  /// Creates an engine whose tracks last [trackLength].
  FakeAudioEngine({this.trackLength = const Duration(minutes: 3)});

  /// Length of every loaded track.
  final Duration trackLength;

  /// Replaces [load]'s result; may throw.
  FutureOr<void> Function(AudioSource source)? onLoad;

  /// Every source passed to [load], in order.
  final loaded = <AudioSource>[];

  /// Every track passed to [unload], in order.
  final unloaded = <AudioTrack>[];

  final _events = StreamController<PlaybackEvent>.broadcast();
  AudioTrack? _current;
  bool _isPlaying = false;

  @override
  String get name => "fake";

  @override
  bool get isReady => true;

  @override
  Future<void> init() async {}

  @override
  Future<void> dispose() => _events.close();

  @override
  Future<AudioTrack> load(AudioSource source) async {
    await onLoad?.call(source);
    loaded.add(source);
    return _FakeTrack(source, trackLength);
  }

  @override
  Future<void> unload(AudioTrack track) async {
    if (identical(_current, track)) _current = null;
    unloaded.add(track);
  }

  @override
  Future<void> play(AudioTrack track, {Duration from = Duration.zero}) async {
    _current = track;
    _isPlaying = true;
  }

  /// Plays the current track to its end: playback stops, the track stays
  /// loaded and an [PlaybackEventType.ended] event names it.
  void end() {
    final track = _current;
    if (track == null) return;
    _isPlaying = false;
    _events.add(PlaybackEvent(PlaybackEventType.ended, track));
  }

  @override
  Future<void> pause() async => _isPlaying = false;

  @override
  Future<void> resume() async => _isPlaying = _current != null;

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> stop() async {
    _current = null;
    _isPlaying = false;
  }

  @override
  Future<void> crossfade(
    AudioTrack next,
    Duration duration, {
    Duration from = Duration.zero,
  }) => play(next, from: from);

  @override
  double playbackRate = 1;

  @override
  final AudioEffects effects = _FakeEffects();

  @override
  AudioTrack? get current => _current;

  @override
  bool get isPlaying => _isPlaying;

  @override
  Duration get position => Duration.zero;

  @override
  double volume = 1;

  @override
  Stream<PlaybackEvent> get events => _events.stream;

  @override
  void readSpectrum(Uint8List out, int fftSize) {}
}

final class _FakeTrack implements AudioTrack {
  _FakeTrack(this.source, this.duration);

  @override
  final AudioSource source;

  @override
  final Duration duration;
}

final class _FakeEffects implements AudioEffects {
  @override
  AudioEffectsConfig config = AudioEffectsConfig.off;

  @override
  void apply(AudioEffectsConfig config) => this.config = config;
}
