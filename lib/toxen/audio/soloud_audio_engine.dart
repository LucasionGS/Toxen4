import "dart:async";
import "dart:math" as math;
import "dart:typed_data";

import "package:flutter_soloud/flutter_soloud.dart" as sl;

import "analyser_spectrum.dart";
import "audio_engine.dart";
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
class SoloudAudioEngine implements AudioEngine {
  /// Creates an engine that mixes in buffers of [bufferSize] frames.
  ///
  /// The analyser delivers a window once per audio buffer, so 2048 frames
  /// (soloud's default) update the spectrum every 46 ms at 44.1 kHz and 1024
  /// every 23 ms. Smaller buffers risk underruns on slow devices.
  SoloudAudioEngine({this.bufferSize = 1024});

  /// Mixing buffer size in frames.
  final int bufferSize;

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
  Uint8List _held = Uint8List(0);
  Uint8List _clamped = Uint8List(0);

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
  Future<void> dispose() async {
    await _packetSubscription?.cancel();
    _packetSubscription = null;
    _handle = null;
    _current = null;
    _isInitialized = false;
    _fft = null;
    _wave = null;
    _windowSize = 0;
    _kind = null;
    if (_soloud.isInitialized) await _soloud.deinitAsync();
  }

  @override
  Future<AudioTrack> load(AudioSource source) async {
    _requireReady();
    try {
      final loaded = switch (source) {
        FileAudioSource(:final path) => await _soloud.loadFile(path),
        BytesAudioSource(:final name, :final bytes) => await _soloud.loadMem(
          name,
          bytes,
        ),
      };
      final track = _SoloudTrack(source, loaded, _soloud.getLength(loaded));
      track.endedSubscription = loaded.soundEvents.listen(
        (event) => _onSoundEvent(track, event),
      );
      return track;
    } on sl.SoLoudException catch (error) {
      throw AudioEngineException(
        "Could not load ${source.label} (${error.message ?? error.description}). "
        "Check that the file exists and is a supported audio format.",
      );
    }
  }

  @override
  Future<void> unload(AudioTrack track) async {
    final loaded = _checkTrack(track);
    if (identical(_current, loaded)) await stop();
    await loaded.endedSubscription?.cancel();
    loaded.endedSubscription = null;
    if (_soloud.isInitialized) await _soloud.disposeSource(loaded.audio);
  }

  @override
  Future<void> play(AudioTrack track, {Duration from = Duration.zero}) async {
    _requireReady();
    final loaded = _checkTrack(track);
    await stop();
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
      final message =
          "Could not play ${loaded.source.label} (${error.message ?? error.description}).";
      _events.add(
        PlaybackEvent(PlaybackEventType.error, loaded, message: message),
      );
      throw AudioEngineException(message);
    }
    _events.add(PlaybackEvent(PlaybackEventType.playing, loaded));
  }

  @override
  Future<void> pause() async {
    final handle = _handle;
    final track = _current;
    if (handle == null || track == null || _isPaused) return;
    _soloud.setPause(handle, true);
    _isPaused = true;
    _events.add(PlaybackEvent(PlaybackEventType.paused, track));
  }

  @override
  Future<void> resume() async {
    final handle = _handle;
    final track = _current;
    if (handle == null || track == null || !_isPaused) return;
    _soloud.setPause(handle, false);
    _isPaused = false;
    _events.add(PlaybackEvent(PlaybackEventType.playing, track));
  }

  @override
  Future<void> seek(Duration position) async {
    final handle = _handle;
    final track = _current;
    if (handle == null || track == null) return;
    _soloud.seek(handle, _clamp(position, track.duration));
  }

  @override
  Future<void> stop() async {
    final handle = _handle;
    _handle = null;
    _current = null;
    _isPaused = false;
    _spectrum.reset();
    _held = Uint8List(0);
    if (handle != null && _soloud.isInitialized) await _soloud.stop(handle);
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
    if (!isReady || _handle == null) {
      out.fillRange(0, out.length, 0);
      return;
    }
    if (_isPaused) {
      _copyHeld(out);
      return;
    }
    _configureVisualization(fftSize);
    if (_windowSize >= _minSoloudWindow && _kind == sl.VisualizationKind.fft) {
      final fft = _fft;
      final analysedLength = AnalyserSpectrum.lengthFor(_windowSize);
      if (fft == null || fft.length < analysedLength) {
        out.fillRange(0, out.length, 0);
        return;
      }
      if (analysedLength == out.length) {
        _spectrum.processNormalized(fft, out);
      } else {
        _processClamped(fft, out, analysedLength);
      }
    } else {
      final wave = _wave;
      if (wave == null || wave.length < fftSize) {
        out.fillRange(0, out.length, 0);
        return;
      }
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
      _spectrum.processMagnitudes(_magnitudes, out);
    }
    if (_held.length != out.length) _held = Uint8List(out.length);
    _held.setAll(0, out);
  }

  /// Spreads a spectrum of [analysedLength] bytes over [out], which is a whole
  /// multiple longer, giving each analysed bin the same number of bytes.
  void _processClamped(Float32List fft, Uint8List out, int analysedLength) {
    if (_clamped.length != analysedLength) {
      _clamped = Uint8List(analysedLength);
    }
    _spectrum.processNormalized(fft, _clamped);
    final repeat = out.length ~/ analysedLength;
    for (var i = 0; i < out.length; i++) {
      out[i] = _clamped[i ~/ repeat];
    }
  }

  void _copyHeld(Uint8List out) {
    if (_held.length == out.length) {
      out.setAll(0, _held);
    } else {
      out.fillRange(0, out.length, 0);
    }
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
}
