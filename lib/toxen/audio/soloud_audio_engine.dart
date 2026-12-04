import "dart:async";
import "dart:math" as math;
import "dart:typed_data";

import "package:flutter_soloud/flutter_soloud.dart" as sl;

import "analyser_spectrum.dart";
import "audio_engine.dart";
import "soloud_audio_effects.dart";
import "w3c_analyser.dart";

/// [AudioEngine] backed by flutter_soloud, used on every platform.
///
/// The engine's volume is soloud's global volume, and the spectrum is
/// analysed on the engine output, after that volume. Like Toxen3's analyser,
/// which sits after `media.volume`, the bytes follow [volume]: halving the
/// volume lowers every bin by about 6 dB. `docs/spectrum.md` has the
/// measurements.
///
/// The spectrum comes from soloud's FFT for [AudioEngine.readSpectrum] sizes
/// of 128 to 8192 samples. Sizes below 128 are computed from soloud's wave
/// data with [W3cAnalyser]. A size of 16384 is clamped to 8192, the largest
/// window soloud analyses: each analysed bin then fills two bytes, so the bars
/// cover the same frequencies as Toxen3 at half its resolution.
///
/// Tracks are decoded while they play (`LoadMode.disk`) instead of to PCM up
/// front. Decoding a five minute MP3 up front took 117 ms and 101 MB (114 MB
/// from bytes), which adds up to gigabytes for long mixes and doubles while
/// one track replaces another. Streaming took 1 ms and about 10 MB. The cost
/// is that seeking an MP3 scans from the start of the file on the calling
/// isolate: about 0.35 ms per second of the seek target (86 ms at 250 s of a
/// 128 kbit/s file). Other formats seek instantly.
///
/// Every operation runs after the ones started before it, so overlapping
/// calls can't interleave.
class SoloudAudioEngine implements AudioEngine {
  /// Creates an engine that mixes in buffers of [bufferSize] frames.
  ///
  /// The analyser delivers a window once per audio buffer, so 2048 frames
  /// (soloud's default) update the spectrum every 46 ms at 44.1 kHz and 1024
  /// every 23 ms. Smaller buffers risk underruns on slow devices.
  SoloudAudioEngine({this.bufferSize = 1024});

  /// Mixing buffer size in frames.
  final int bufferSize;

  /// Smallest and largest FFT sizes of Toxen3's `fftSize` setting.
  static const _minFftSize = 32;
  static const _maxFftSize = 16384;

  /// Smallest window soloud's analyser supports.
  static const _minSoloudWindow = 128;

  /// Largest window soloud's analyser supports.
  static const _maxSoloudWindow = 8192;

  final _events = StreamController<PlaybackEvent>.broadcast();
  final _spectrum = AnalyserSpectrum();

  bool _isInitialized = false;
  StreamSubscription<sl.AudioVisualizationData>? _packetSubscription;
  _SoloudTrack? _current;
  sl.SoundHandle? _handle;
  bool _isPaused = false;
  double _volume = 1;

  int _windowSize = 0;
  sl.VisualizationKind? _kind;
  Float32List? _fft;
  Float32List? _wave;

  W3cAnalyser? _w3c;
  Float64List _magnitudes = Float64List(0);
  Uint8List _scratch = Uint8List(0);
  Float64List _silence = Float64List(0);
  int _spectrumFftSize = 0;
  Future<void> _tail = Future.value();
  final _tracks = <_SoloudTrack>{};

  sl.SoLoud get _soloud => sl.SoLoud.instance;

  @override
  String get name => "soloud";

  @override
  bool get isReady => _soloud.isInitialized && _isInitialized;

  @override
  Future<void> init() async {
    if (isReady) return;
    try {
      if (!_soloud.isInitialized) await _soloud.init(bufferSize: bufferSize);
      _soloud.setFftSmoothing(0);
      _soloud.setFftDecibelRange(
        AnalyserSpectrum.rawMinDecibels,
        AnalyserSpectrum.rawMaxDecibels,
      );
      _soloud.setGlobalVolume(_volume);
      _packetSubscription = _soloud.audioVisualizationEvents.listen(_onPacket);
      _isInitialized = true;
      _configureVisualization(1024);
    } on sl.SoLoudException catch (error) {
      throw AudioEngineException(
        "Could not open the audio output (${error.message ?? error.description}). "
        "Check that an output device is connected and that ALSA, PulseAudio or PipeWire is running.",
      );
    }
  }

  @override
  Future<void> dispose() => _serial(() async {
    await _packetSubscription?.cancel();
    _packetSubscription = null;
    for (final track in _tracks) {
      await track.endedSubscription?.cancel();
      track.isUnloaded = true;
    }
    _tracks.clear();
    _handle = null;
    _current = null;
    _isPaused = false;
    _isInitialized = false;
    _fft = null;
    _wave = null;
    _windowSize = 0;
    _kind = null;
    _spectrum.reset();
    if (_soloud.isInitialized) await _soloud.deinitAsync();
    await _events.close();
  });

  @override
  Future<AudioTrack> load(AudioSource source) => _serial(() async {
    _requireReady();
    try {
      final loaded = switch (source) {
        FileAudioSource(:final path) => await _soloud.loadFile(
          path,
          mode: sl.LoadMode.disk,
        ),
        BytesAudioSource(:final name, :final bytes) => await _soloud.loadMem(
          name,
          bytes,
          mode: sl.LoadMode.disk,
        ),
      };
      final track = _SoloudTrack(source, loaded, _soloud.getLength(loaded));
      track.endedSubscription = loaded.soundEvents.listen(
        (event) => _onSoundEvent(track, event),
      );
      _tracks.add(track);
      return track;
    } on sl.SoLoudException catch (error) {
      throw AudioEngineException(
        "Could not load ${source.label} (${error.message ?? error.description}). "
        "Check that the file exists and is a supported audio format.",
      );
    }
  });

  @override
  Future<void> unload(AudioTrack track) => _serial(() async {
    final loaded = _checkTrack(track);
    if (loaded.isUnloaded) return;
    if (identical(_current, loaded)) await _stop();
    loaded.isUnloaded = true;
    _tracks.remove(loaded);
    await loaded.endedSubscription?.cancel();
    loaded.endedSubscription = null;
    if (!_soloud.isInitialized) return;
    try {
      await _soloud.disposeSource(loaded.audio);
    } on sl.SoLoudException catch (error) {
      throw AudioEngineException(
        "Could not free ${loaded.source.label} (${error.message ?? error.description}).",
      );
    }
  });

  @override
  Future<void> play(
    AudioTrack track, {
    Duration from = Duration.zero,
  }) => _serial(() async {
    _requireReady();
    final loaded = _checkTrack(track);
    if (loaded.isUnloaded) {
      throw AudioEngineException(
        "${loaded.source.label} was unloaded. Load it again before playing.",
      );
    }
    await _stop();
    try {
      final handle = _soloud.play(loaded.audio, paused: from > Duration.zero);
      _handle = handle;
      _current = loaded;
      _isPaused = false;
      if (from > Duration.zero) {
        _soloud.seek(handle, _clamp(from, loaded.duration));
        _soloud.setPause(handle, false);
      }
    } on sl.SoLoudException catch (error) {
      _handle = null;
      _current = null;
      final message =
          "Could not play ${loaded.source.label} (${error.message ?? error.description}).";
      _events.add(
        PlaybackEvent(PlaybackEventType.error, loaded, message: message),
      );
      throw AudioEngineException(message);
    }
    _events.add(PlaybackEvent(PlaybackEventType.playing, loaded));
  });

  @override
  Future<void> pause() => _serial(() async {
    final handle = _handle;
    final track = _current;
    if (handle == null || track == null || _isPaused) return;
    _soloud.setPause(handle, true);
    _isPaused = true;
    _fft = null;
    _wave = null;
    _events.add(PlaybackEvent(PlaybackEventType.paused, track));
  });

  @override
  Future<void> resume() => _serial(() async {
    final handle = _handle;
    final track = _current;
    if (handle == null || track == null || !_isPaused) return;
    _soloud.setPause(handle, false);
    _isPaused = false;
    _events.add(PlaybackEvent(PlaybackEventType.playing, track));
  });

  @override
  Future<void> seek(Duration position) => _serial(() async {
    final handle = _handle;
    final track = _current;
    if (handle == null || track == null) return;
    try {
      _soloud.seek(handle, _clamp(position, track.duration));
    } on sl.SoLoudException catch (error) {
      throw AudioEngineException(
        "Could not seek in ${track.source.label} (${error.message ?? error.description}).",
      );
    }
  });

  @override
  Future<void> stop() => _serial(_stop);

  @override
  Future<void> crossfade(
    AudioTrack next,
    Duration duration, {
    Duration from = Duration.zero,
  }) {
    // TODO(builder): second voice at volume 0, fadeVolume both over
    // [duration], stop the old voice after the fade and emit fadedOut.
    throw UnimplementedError();
  }

  @override
  double get playbackRate {
    // TODO(builder): backing field, 1 by default.
    throw UnimplementedError();
  }

  @override
  set playbackRate(double value) {
    // TODO(builder): setRelativePlaySpeed on the playing voices.
    throw UnimplementedError();
  }

  @override
  final SoloudAudioEffects effects = SoloudAudioEffects();

  Future<void> _stop() async {
    final handle = _handle;
    _handle = null;
    _current = null;
    _isPaused = false;
    _fft = null;
    _wave = null;
    if (handle != null && _soloud.isInitialized) await _soloud.stop(handle);
  }

  /// Runs [operation] after every operation started before it has finished,
  /// so overlapping calls can't interleave their awaits.
  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  AudioTrack? get current => _current;

  @override
  bool get isPlaying => _handle != null && !_isPaused;

  @override
  Duration get position {
    final handle = _handle;
    final track = _current;
    if (handle == null || track == null) return Duration.zero;
    return _clamp(_soloud.getPosition(handle), track.duration);
  }

  @override
  double get volume => _volume;

  @override
  set volume(double value) {
    _volume = value.clamp(0.0, 1.0);
    if (_soloud.isInitialized) _soloud.setGlobalVolume(_volume);
  }

  @override
  Stream<PlaybackEvent> get events => _events.stream;

  @override
  void readSpectrum(Uint8List out, int fftSize) {
    final size = _normaliseFftSize(fftSize);
    assert(
      out.length == AnalyserSpectrum.lengthFor(size),
      "out must hold AnalyserSpectrum.lengthFor($size) bytes.",
    );
    if (!isReady) {
      out.fillRange(0, out.length, 0);
      return;
    }
    if (size != _spectrumFftSize) {
      _spectrum.reset();
      _spectrumFftSize = size;
    }
    _configureVisualization(size);
    final analysedLength = AnalyserSpectrum.lengthFor(
      size >= _minSoloudWindow ? _windowSize : size,
    );
    if (_scratch.length != analysedLength) {
      _scratch = Uint8List(analysedLength);
    }
    if (!(isPlaying && _processLive(size, _scratch))) {
      if (_silence.length < analysedLength) {
        _silence = Float64List(analysedLength);
      }
      _spectrum.processMagnitudes(_silence, _scratch);
    }
    _spread(_scratch, out);
  }

  /// Runs the newest analyser window through the smoothing into [target].
  /// Returns `false`, touching nothing, when no window has arrived yet.
  bool _processLive(int fftSize, Uint8List target) {
    if (fftSize >= _minSoloudWindow) {
      final fft = _fft;
      if (fft == null || fft.length < target.length) return false;
      _spectrum.processNormalized(fft, target);
      return true;
    }
    final wave = _wave;
    if (wave == null || wave.length < fftSize) return false;
    final analyser = _w3c = _w3c?.fftSize == fftSize
        ? _w3c
        : W3cAnalyser(fftSize);
    if (_magnitudes.length != analyser!.binCount) {
      _magnitudes = Float64List(analyser.binCount);
    }
    analyser.magnitudes(
      Float32List.sublistView(wave, wave.length - fftSize),
      _magnitudes,
    );
    _spectrum.processMagnitudes(_magnitudes, target);
    return true;
  }

  /// Writes [analysed] to [out], giving each analysed byte the same number of
  /// output bytes when [out] is a whole multiple longer (the clamped 16384
  /// size).
  void _spread(Uint8List analysed, Uint8List out) {
    if (out.length == analysed.length) {
      out.setAll(0, analysed);
      return;
    }
    final repeat = math.max(1, out.length ~/ analysed.length);
    for (var i = 0; i < out.length; i++) {
      out[i] = analysed[math.min(i ~/ repeat, analysed.length - 1)];
    }
  }

  /// Rounds [fftSize] to the nearest power of two from 32 to 16384.
  static int _normaliseFftSize(int fftSize) {
    if (fftSize <= _minFftSize) return _minFftSize;
    if (fftSize >= _maxFftSize) return _maxFftSize;
    final lower = 1 << (fftSize.bitLength - 1);
    return fftSize - lower < lower * 2 - fftSize ? lower : lower * 2;
  }

  /// Points the engine output analyser at the window [fftSize] needs. Sizes below
  /// [_minSoloudWindow] analyse the smallest window and use its wave data.
  void _configureVisualization(int fftSize) {
    if (!isReady) return;
    final useFft = fftSize >= _minSoloudWindow;
    final windowSize = useFft
        ? math.min(fftSize, _maxSoloudWindow)
        : _minSoloudWindow;
    final kind = useFft ? sl.VisualizationKind.fft : sl.VisualizationKind.wave;
    if (windowSize == _windowSize && kind == _kind) return;
    _soloud.setVisualizationEnabled(true, windowSize: windowSize, kind: kind);
    _windowSize = windowSize;
    _kind = kind;
    _fft = null;
    _wave = null;
  }

  void _onPacket(sl.AudioVisualizationData data) {
    final fft = data.fftData;
    final wave = data.waveData;
    if (!isPlaying) return;
    if (_kind == sl.VisualizationKind.fft) {
      if (fft != null && fft.length == _windowSize ~/ 2) _fft = fft;
    } else if (wave != null && wave.length == _windowSize) {
      _wave = wave;
    }
  }

  void _onSoundEvent(_SoloudTrack track, sl.StreamSoundEvent event) {
    if (event.event != sl.SoundEventType.handleIsNoMoreValid) return;
    if (event.handle != _handle || !identical(_current, track)) return;
    _handle = null;
    _current = null;
    _isPaused = false;
    _events.add(PlaybackEvent(PlaybackEventType.ended, track));
  }

  _SoloudTrack _checkTrack(AudioTrack track) {
    if (track is _SoloudTrack) return track;
    throw ArgumentError.value(
      track,
      "track",
      "Was not loaded by this audio engine",
    );
  }

  void _requireReady() {
    if (!isReady) {
      throw const AudioEngineException(
        "The audio engine isn't ready. Call init() first.",
      );
    }
  }

  static Duration _clamp(Duration value, Duration length) {
    if (value < Duration.zero) return Duration.zero;
    return value > length ? length : value;
  }
}

final class _SoloudTrack implements AudioTrack {
  _SoloudTrack(this.source, this.audio, this.duration);

  @override
  final AudioSource source;

  @override
  final Duration duration;

  /// The loaded soloud source behind [source].
  final sl.AudioSource audio;

  StreamSubscription<sl.StreamSoundEvent>? endedSubscription;

  /// Whether [AudioEngine.unload] has freed this track.
  bool isUnloaded = false;
}
