import "dart:async";
import "dart:isolate";
import "dart:math" as math;

import "package:flutter/foundation.dart";
import "package:flutter_soloud/flutter_soloud.dart" as sl;
import "package:http/http.dart" as http;

import "../media_formats.dart";
import "analyser_spectrum.dart";
import "audio_download.dart";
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
/// is that seeking an MP3 or Opus file decodes from the start of the file:
/// about 0.4 ms (MP3) and 1 ms (Opus) per second of the seek target. Those
/// seeks run on a short-lived isolate so the UI keeps drawing; the sound
/// still pauses for that long, because soloud holds its audio lock while
/// seeking. Other formats seek instantly on the calling isolate.
///
/// A crossfade plays the incoming track on a second voice and fades both
/// with soloud's faders, which run on the audio clock: pausing pauses the
/// fade, and the outgoing voice is stopped by soloud when the fade ends.
///
/// Every operation runs after the ones started before it, so overlapping
/// calls can't interleave.
class SoloudAudioEngine implements AudioEngine {
  /// Creates an engine that mixes in buffers of [bufferSize] frames.
  ///
  /// The analyser delivers a window once per audio buffer, so 2048 frames
  /// (soloud's default) update the spectrum every 46 ms at 44.1 kHz and 1024
  /// every 23 ms. Smaller buffers risk underruns on slow devices.
  ///
  /// [outputIdleTimeout] is how long the output device stays open after
  /// nothing plays; `null` keeps soloud's default (500 ms). Mobile passes a
  /// few seconds so the gap between two songs in the background never
  /// closes the device.
  SoloudAudioEngine({
    this.bufferSize = 1024,
    this.outputIdleTimeout,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  /// Downloads [UrlAudioSource]s.
  final http.Client _httpClient;

  /// Mixing buffer size in frames.
  final int bufferSize;

  /// How long the output device stays open once nothing plays, or `null` for
  /// soloud's default.
  final Duration? outputIdleTimeout;

  /// Smallest and largest FFT sizes of Toxen3's `fftSize` setting.
  static const _minFftSize = 32;
  static const _maxFftSize = 16384;

  /// Smallest window soloud's analyser supports.
  static const _minSoloudWindow = 128;

  /// Largest window soloud's analyser supports.
  static const _maxSoloudWindow = 8192;

  /// Formats whose streamed seek decodes from the start of the file, so the
  /// seek runs off the calling isolate. Measured to 25 minutes of a 30 minute
  /// file: MP3 650 ms, Opus 1.5 s. `.ogg` may hold Opus, and the isolate costs
  /// a few milliseconds, so it is always treated as slow.
  static const _slowSeekExtensions = {".mp3", ".ogg", ".opus"};

  /// Formats soloud decodes on Linux through the system FFmpeg libraries.
  static const _systemDecoderExtensions = {".aac", ".m4a", ".mp4"};

  final _events = StreamController<PlaybackEvent>.broadcast();
  final _spectrum = AnalyserSpectrum();

  bool _isInitialized = false;
  StreamSubscription<sl.AudioVisualizationData>? _packetSubscription;
  StreamSubscription<sl.AudioDeviceStartFailure>? _deviceFailureSubscription;
  _SoloudTrack? _current;
  sl.SoundHandle? _handle;
  bool _isPaused = false;
  double _volume = 1;
  double _playbackRate = 1;

  // Outgoing voice of a crossfade
  _SoloudTrack? _fading;
  sl.SoundHandle? _fadingHandle;

  /// Target of a seek running on another isolate. While set, nothing calls
  /// into soloud from this isolate: the seek holds soloud's audio lock, and
  /// any call would block until it finishes.
  Duration? _seekTarget;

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
      final idleTimeout = outputIdleTimeout;
      if (idleTimeout != null) _soloud.setAudioDeviceIdleTimeout(idleTimeout);
      _packetSubscription = _soloud.audioVisualizationEvents.listen(_onPacket);
      _deviceFailureSubscription = _soloud.audioDeviceStartFailures.listen(
        (_) => unawaited(_restartDevice()),
      );
      _isInitialized = true;
      _configureVisualization(1024);
      effects.attach();
    } on sl.SoLoudException catch (error) {
      throw AudioEngineException(
        "Could not open the audio output (${error.message ?? error.description}). "
        "Check that an output device is connected and that ALSA, PulseAudio or PipeWire is running.",
      );
    }
  }

  @override
  Future<void> dispose() => _serial(() async {
    effects.detach();
    await _packetSubscription?.cancel();
    _packetSubscription = null;
    await _deviceFailureSubscription?.cancel();
    _deviceFailureSubscription = null;
    for (final track in _tracks) {
      await track.endedSubscription?.cancel();
      track.isUnloaded = true;
    }
    _tracks.clear();
    _handle = null;
    _current = null;
    _fading = null;
    _fadingHandle = null;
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
  Future<AudioTrack> load(AudioSource source) async {
    // The download runs outside the serial queue so that pause, seek and stop
    // keep working while a stream loads.
    final downloaded = switch (source) {
      UrlAudioSource(:final url, :final name, :final onProgress) =>
        await fetchAudioBytes(
          _httpClient,
          url,
          name: name,
          onProgress: onProgress,
        ),
      _ => null,
    };
    return _serial(() => _load(source, downloaded));
  }

  Future<AudioTrack> _load(AudioSource source, Uint8List? downloaded) async {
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
        UrlAudioSource(:final name) => await _soloud.loadMem(
          name,
          downloaded!,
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
        _loadFailedMessage(source, error),
        cause: error,
        kind: switch (error) {
          sl.SoLoudFileLoadFailedException() ||
          sl.SoLoudFailedToCreateDecoderCppException() ||
          sl.SoLoudAudioFormatNotSupportedCppException() =>
            AudioEngineErrorKind.undecodable,
          _ => AudioEngineErrorKind.other,
        },
      );
    }
  }

  String _loadFailedMessage(AudioSource source, sl.SoLoudException error) {
    final reason = error.message ?? error.description;
    if (source is UrlAudioSource) {
      return "Could not play the stream of ${source.label} ($reason). "
          "The provider may have sent a format Toxen can't decode.";
    }
    final ext = extensionOf(source.label);
    if (defaultTargetPlatform == TargetPlatform.linux &&
        _systemDecoderExtensions.contains(ext)) {
      return "Could not load ${source.label} ($reason). Toxen plays "
          "${ext.substring(1).toUpperCase()} files with the system's FFmpeg "
          "libraries: install ffmpeg with your package manager (`sudo pacman "
          "-S ffmpeg` or `sudo apt install ffmpeg`) and restart Toxen.";
    }
    return "Could not load ${source.label} ($reason). "
        "Check that the file exists and is a supported audio format.";
  }

  @override
  Future<void> unload(AudioTrack track) => _serial(() async {
    final loaded = _checkTrack(track);
    if (loaded.isUnloaded) return;
    if (identical(_current, loaded)) await _stop();
    if (identical(_fading, loaded)) await _stopFading();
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
  Future<void> play(AudioTrack track, {Duration from = Duration.zero}) =>
      _serial(() async {
        _requireReady();
        final loaded = _checkPlayable(track);
        await _stop();
        await _start(loaded, from, volume: 1);
        _events.add(PlaybackEvent(PlaybackEventType.playing, loaded));
      });

  @override
  Future<void> crossfade(
    AudioTrack next,
    Duration duration, {
    Duration from = Duration.zero,
  }) => _serial(() async {
    _requireReady();
    final loaded = _checkPlayable(next);
    final outgoing = _current;
    final outgoingHandle = _handle;
    if (outgoing == null ||
        outgoingHandle == null ||
        _isPaused ||
        duration <= Duration.zero) {
      await _stop();
      await _start(loaded, from, volume: 1);
      _events.add(PlaybackEvent(PlaybackEventType.playing, loaded));
      return;
    }
    await _stopFading();
    final sl.SoundHandle handle;
    try {
      handle = await _start(loaded, from, volume: 0, fadeIn: duration);
    } on AudioEngineException {
      // The outgoing track keeps playing as the current one.
      _handle = outgoingHandle;
      _current = outgoing;
      rethrow;
    }
    _fading = outgoing;
    _fadingHandle = outgoingHandle;
    try {
      _soloud.fadeVolume(outgoingHandle, 0, duration);
      _soloud.scheduleStop(outgoingHandle, duration);
    } on sl.SoLoudException {
      // The outgoing voice ended between the checks; its sound event reports
      // it as faded out.
    }
    _handle = handle;
    _events.add(PlaybackEvent(PlaybackEventType.playing, loaded));
  });

  /// Starts a voice for [track] at [from] and makes it current. With
  /// [fadeIn] the voice starts at [volume] and fades to 1.
  Future<sl.SoundHandle> _start(
    _SoloudTrack track,
    Duration from, {
    required double volume,
    Duration? fadeIn,
  }) async {
    sl.SoundHandle? handle;
    try {
      handle = _soloud.play(track.audio, paused: true, volume: volume);
      _handle = handle;
      _current = track;
      _isPaused = false;
      if (from > Duration.zero) await _seekHandle(handle, track, from);
      if (_playbackRate != 1) {
        _soloud.setRelativePlaySpeed(handle, _playbackRate);
      }
      if (fadeIn != null) _soloud.fadeVolume(handle, 1, fadeIn);
      _soloud.setPause(handle, false);
      effects.attach();
      return handle;
    } on Exception catch (error) {
      _handle = null;
      _current = null;
      if (handle != null && _soloud.getIsValidVoiceHandle(handle)) {
        await _soloud.stop(handle);
      }
      final reason = switch (error) {
        sl.SoLoudException() => error.message ?? error.description,
        AudioEngineException() => error.message,
        _ => "$error",
      };
      final message = "Could not play ${track.source.label} ($reason).";
      _events.add(
        PlaybackEvent(PlaybackEventType.error, track, message: message),
      );
      throw AudioEngineException(message);
    }
  }

  @override
  Future<void> pause() => _serial(() async {
    final handle = _handle;
    final track = _current;
    if (handle == null || track == null || _isPaused) return;
    _soloud.setPause(handle, true);
    _setFadingPaused(true);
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
    _setFadingPaused(false);
    _isPaused = false;
    _events.add(PlaybackEvent(PlaybackEventType.playing, track));
  });

  void _setFadingPaused(bool paused) {
    final handle = _fadingHandle;
    if (handle == null || !_soloud.getIsValidVoiceHandle(handle)) return;
    _soloud.setPause(handle, paused);
  }

  @override
  Future<void> seek(Duration position) => _serial(() async {
    final handle = _handle;
    final track = _current;
    if (handle == null || track == null) return;
    await _seekHandle(handle, track, position);
  });

  /// Seeks [handle] of [track] to [position], on another isolate for the
  /// formats in [_slowSeekExtensions].
  Future<void> _seekHandle(
    sl.SoundHandle handle,
    _SoloudTrack track,
    Duration position,
  ) async {
    final target = _clamp(position, track.duration);
    try {
      if (!_slowSeekExtensions.contains(extensionOf(track.source.label))) {
        _soloud.seek(handle, target);
        return;
      }
      _seekTarget = target;
      try {
        final error = await _seekOffIsolate(handle, target);
        if (error != 0) {
          throw AudioEngineException(
            "Could not seek in ${track.source.label} (soloud error $error).",
          );
        }
      } finally {
        _seekTarget = null;
        _applyDeferred();
      }
    } on sl.SoLoudException catch (error) {
      throw AudioEngineException(
        "Could not seek in ${track.source.label} (${error.message ?? error.description}).",
      );
    }
  }

  /// Runs soloud's seek on a new isolate through the isolate-safe bindings.
  /// Returns soloud's error code, 0 when it worked. Static, so the closure
  /// sent to the isolate captures nothing but its arguments.
  static Future<int> _seekOffIsolate(sl.SoundHandle handle, Duration target) {
    return Isolate.run(() {
      // The bindings are the only way to reach soloud from another isolate;
      // the seek is covered by tool/playback_check.
      // ignore: experimental_member_use
      final bindings = sl.SoLoudIsolate.instance.bindings;
      return bindings.seek(handle, target);
    });
  }

  @override
  Future<void> stop() => _serial(_stop);

  @override
  double get playbackRate => _playbackRate;

  @override
  set playbackRate(double value) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError.value(value, "value", "Must be a positive number");
    }
    _playbackRate = value;
    if (_seekTarget == null) _applyPlaybackRate();
  }

  void _applyPlaybackRate() {
    if (!_soloud.isInitialized) return;
    for (final handle in _activeVoices()) {
      _soloud.setRelativePlaySpeed(handle, _playbackRate);
    }
  }

  /// Applies the volume, playback rate and effects set while a seek held
  /// soloud.
  void _applyDeferred() {
    if (!_soloud.isInitialized) return;
    _soloud.setGlobalVolume(_volume);
    _applyPlaybackRate();
    effects.resync();
  }

  @override
  late final SoloudAudioEffects effects = SoloudAudioEffects(
    voices: _activeVoices,
    isBusy: () => _seekTarget != null,
  );

  /// The valid voices: the current one and a fading one. Empty while a seek
  /// holds soloud.
  Iterable<sl.SoundHandle> _activeVoices() sync* {
    if (_seekTarget != null || !_soloud.isInitialized) return;
    for (final handle in [_handle, _fadingHandle]) {
      if (handle != null && _soloud.getIsValidVoiceHandle(handle)) {
        yield handle;
      }
    }
  }

  Future<void> _stop() async {
    await _stopFading();
    final handle = _handle;
    _handle = null;
    _current = null;
    _isPaused = false;
    _fft = null;
    _wave = null;
    if (handle != null && _soloud.isInitialized) await _soloud.stop(handle);
  }

  /// Stops the outgoing voice of a crossfade at once and reports it as faded
  /// out, so its owner can unload it.
  Future<void> _stopFading() async {
    final track = _fading;
    final handle = _fadingHandle;
    _fading = null;
    _fadingHandle = null;
    if (track == null || handle == null) return;
    if (_soloud.isInitialized) await _soloud.stop(handle);
    _events.add(PlaybackEvent(PlaybackEventType.fadedOut, track));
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
    final seekTarget = _seekTarget;
    if (seekTarget != null) return seekTarget;
    return _clamp(_soloud.getPosition(handle), track.duration);
  }

  @override
  double get volume => _volume;

  @override
  set volume(double value) {
    _volume = value.clamp(0.0, 1.0);
    if (_soloud.isInitialized && _seekTarget == null) {
      _soloud.setGlobalVolume(_volume);
    }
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

  /// Restarts the output device after soloud failed to start it on its own,
  /// such as after a call on Android ended. Voices keep their state, so the
  /// song carries on. Tries three times, a second apart, then pauses and
  /// reports it, so nothing claims to play into a stopped device.
  Future<void> _restartDevice() async {
    for (var attempt = 1; attempt <= 3; attempt++) {
      if (!isReady) return;
      try {
        await _soloud.startAudioDevice();
        return;
      } on sl.SoLoudException catch (error) {
        debugPrint("[audio] output restart $attempt failed: $error");
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!isReady) return;
    final track = _current;
    await pause();
    // Another song started meanwhile and reports its own outcome
    if (track == null || !identical(_current, track)) return;
    _events.add(
      PlaybackEvent(
        PlaybackEventType.error,
        track,
        message:
            "The audio output couldn't be started. Check that an output "
            "device is available, then press play to try again.",
      ),
    );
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
    if (event.handle == _fadingHandle && identical(_fading, track)) {
      _fading = null;
      _fadingHandle = null;
      _events.add(PlaybackEvent(PlaybackEventType.fadedOut, track));
      return;
    }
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

  _SoloudTrack _checkPlayable(AudioTrack track) {
    final loaded = _checkTrack(track);
    if (loaded.isUnloaded) {
      throw AudioEngineException(
        "${loaded.source.label} was unloaded. Load it again before playing.",
      );
    }
    return loaded;
  }

  void _requireReady() {
    if (!isReady) {
      throw const AudioEngineException(
        "The audio engine isn't ready. Call init() first.",
        kind: AudioEngineErrorKind.notReady,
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
