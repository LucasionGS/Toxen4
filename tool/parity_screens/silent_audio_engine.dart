import "dart:async";
import "dart:io";
import "dart:typed_data";

import "package:toxen/toxen/audio/audio_engine.dart";

/// An [AudioEngine] for the parity screenshots: opens no device and plays
/// nothing.
///
/// A track's length comes from its WAV header (the fixture library is WAV
/// only). The position stays where [play] or [seek] put it, and while a track
/// is loaded as current, [readSpectrum] returns the fixed spectrum, as
/// `capture_screens.ts` makes Toxen3's analyser do. So every frame of a
/// screen sees the same song time and the same bars.
final class SilentAudioEngine implements AudioEngine {
  /// Creates an engine whose [readSpectrum] returns `spectrum` (Toxen3's
  /// `AudioAnalyser.read` order, low frequencies last).
  SilentAudioEngine(this._spectrum);

  final Uint8List _spectrum;
  final _events = StreamController<PlaybackEvent>.broadcast();
  final _effects = _SilentEffects();
  bool _isReady = false;
  _SilentTrack? _current;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  double _volume = 1;
  double _playbackRate = 1;

  @override
  String get name => "silent";

  @override
  bool get isReady => _isReady;

  @override
  Future<void> init() async {
    _isReady = true;
  }

  @override
  Future<void> dispose() async {
    _isReady = false;
    _current = null;
    _isPlaying = false;
    await _events.close();
  }

  @override
  Future<AudioTrack> load(AudioSource source) async {
    final Uint8List bytes;
    switch (source) {
      case FileAudioSource(:final path):
        try {
          bytes = await File(path).readAsBytes();
        } on FileSystemException catch (error) {
          throw AudioEngineException(
            "Couldn't read ${source.label}: ${error.message}.",
            cause: error,
          );
        }
      case BytesAudioSource(bytes: final data):
        bytes = data;
      case UrlAudioSource():
        throw AudioEngineException(
          "${source.label} streams from the network, which the silent engine "
          "doesn't use.",
        );
    }
    return _SilentTrack(source, _wavDuration(bytes, source.label));
  }

  @override
  Future<void> unload(AudioTrack track) async {
    if (identical(track, _current)) await stop();
  }

  @override
  Future<void> play(AudioTrack track, {Duration from = Duration.zero}) async {
    final silent = _checkTrack(track);
    _current = silent;
    _position = _clamp(from, silent);
    _isPlaying = true;
    _events.add(PlaybackEvent(PlaybackEventType.playing, silent));
  }

  @override
  Future<void> pause() async {
    final current = _current;
    if (current == null || !_isPlaying) return;
    _isPlaying = false;
    _events.add(PlaybackEvent(PlaybackEventType.paused, current));
  }

  @override
  Future<void> resume() async {
    final current = _current;
    if (current == null || _isPlaying) return;
    _isPlaying = true;
    _events.add(PlaybackEvent(PlaybackEventType.playing, current));
  }

  @override
  Future<void> seek(Duration position) async {
    final current = _current;
    if (current == null) return;
    _position = _clamp(position, current);
  }

  @override
  Future<void> stop() async {
    _current = null;
    _isPlaying = false;
    _position = Duration.zero;
  }

  @override
  Future<void> crossfade(
    AudioTrack next,
    Duration duration, {
    Duration from = Duration.zero,
  }) async {
    final outgoing = _current;
    await play(next, from: from);
    if (outgoing != null && !identical(outgoing, next)) {
      _events.add(PlaybackEvent(PlaybackEventType.fadedOut, outgoing));
    }
  }

  @override
  double get playbackRate => _playbackRate;

  @override
  set playbackRate(double value) => _playbackRate = value;

  @override
  AudioEffects get effects => _effects;

  @override
  AudioTrack? get current => _current;

  @override
  bool get isPlaying => _isPlaying;

  @override
  Duration get position => _current == null ? Duration.zero : _position;

  @override
  double get volume => _volume;

  @override
  set volume(double value) => _volume = value.clamp(0, 1).toDouble();

  @override
  Stream<PlaybackEvent> get events => _events.stream;

  @override
  void readSpectrum(Uint8List out, int fftSize) {
    if (_current == null) {
      out.fillRange(0, out.length, 0);
      return;
    }
    for (var i = 0; i < out.length; i++) {
      out[i] = _spectrum[i * _spectrum.length ~/ out.length];
    }
  }

  _SilentTrack _checkTrack(AudioTrack track) {
    if (track is _SilentTrack) return track;
    throw const AudioEngineException(
      "This track was loaded by another engine. Load it with this engine "
      "first.",
    );
  }

  Duration _clamp(Duration position, _SilentTrack track) {
    if (position < Duration.zero) return Duration.zero;
    return position > track.duration ? track.duration : position;
  }

  // Example: "RIFF" size "WAVE", then "fmt " (16 bytes) and "data" chunks
  static Duration _wavDuration(Uint8List bytes, String label) {
    final view = ByteData.sublistView(bytes);
    String tag(int offset) => String.fromCharCodes(bytes, offset, offset + 4);
    if (bytes.length < 12 || tag(0) != "RIFF" || tag(8) != "WAVE") {
      throw AudioEngineException(
        "$label isn't a WAV file. The silent engine only reads the WAV files "
        "of the parity fixture library.",
        kind: AudioEngineErrorKind.undecodable,
      );
    }
    int? byteRate;
    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final size = view.getUint32(offset + 4, Endian.little);
      final id = tag(offset);
      if (id == "fmt ") byteRate = view.getUint32(offset + 16, Endian.little);
      if (id == "data" && byteRate != null && byteRate > 0) {
        return Duration(microseconds: size * 1000000 ~/ byteRate);
      }
      offset += 8 + size + (size & 1);
    }
    throw AudioEngineException(
      "$label has no `fmt ` and `data` chunks to take its length from.",
      kind: AudioEngineErrorKind.undecodable,
    );
  }
}

final class _SilentTrack implements AudioTrack {
  _SilentTrack(this.source, this.duration);

  @override
  final AudioSource source;

  @override
  final Duration duration;
}

final class _SilentEffects implements AudioEffects {
  @override
  AudioEffectsConfig config = AudioEffectsConfig.off;

  @override
  void apply(AudioEffectsConfig config) => this.config = config;
}
