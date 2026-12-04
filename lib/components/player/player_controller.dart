import "dart:async";

import "package:flutter/foundation.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/audio/audio_engine.dart";
import "../../toxen/platform/audio_file_picker.dart";
import "../../visualizers/visualizer_input.dart";
import "../background/engine_visualizer_input.dart";
import "frame_stats.dart";

/// State and actions of the Phase 2 player screen.
///
/// Wraps an [AudioEngine], remembers the loaded track and the visualizer
/// settings, and publishes the playback position on a timer.
class PlayerController extends ChangeNotifier {
  /// Creates a controller for [engine], which opens files with [filePicker].
  ///
  /// When [autoplayPath] is set, the file is played right away and the
  /// position, spectrum peak and [frameStats] are printed once per second.
  PlayerController(this.engine, this.filePicker, {String? autoplayPath})
    : _autoplayPath = autoplayPath {
    _events = engine.events.listen(_onEvent);
    _poll = Timer.periodic(_pollInterval, (_) => _updatePosition());
    if (autoplayPath != null) {
      unawaited(openSource(AudioSource.file(autoplayPath)));
      _log = Timer.periodic(const Duration(seconds: 1), (_) => _printLog());
    }
  }

  static const _pollInterval = Duration(milliseconds: 100);

  /// The engine that plays the tracks.
  final AudioEngine engine;

  /// Opens the file dialog for [pickFile].
  final AudioFilePicker filePicker;

  /// What the visualizer reads, also used for the autoplay log.
  late final input = EngineVisualizerInput(engine);

  /// Frame timings of the app, shown by the overlay.
  final frameStats = FrameStats();

  /// Playback position, updated about ten times a second.
  final position = ValueNotifier<Duration>(Duration.zero);

  final String? _autoplayPath;
  late final StreamSubscription<PlaybackEvent> _events;
  late final Timer _poll;
  Timer? _log;
  AudioTrack? _track;
  String? _trackName;
  String? _error;
  int _openCount = 0;
  bool _isDisposed = false;
  VisualizerSettings _settings = const VisualizerSettings(
    styleId: "bottom",
    color: ToxenColors.accent,
  );

  /// Name of the loaded file, or `null` before one is opened.
  String? get trackName => _trackName;

  /// Length of the loaded track, or [Duration.zero] before one is opened.
  Duration get duration => _track?.duration ?? Duration.zero;

  /// Whether a track is loaded.
  bool get hasTrack => _track != null;

  /// Whether the track is playing.
  bool get isPlaying => engine.isPlaying;

  /// The last error to show, or `null`.
  String? get error => _error;

  /// Current visualizer settings.
  VisualizerSettings get settings => _settings;

  /// Output volume from 0 to 1.
  double get volume => engine.volume;

  /// Lets the user pick an audio file and plays it.
  Future<void> pickFile() => _guard(() async {
    final source = await filePicker.pickAudio();
    if (source != null) await openSource(source);
  });

  /// Loads [source], replacing the loaded track, and starts playing it.
  ///
  /// When another open starts before this one finishes, this one is dropped
  /// and its track freed.
  Future<void> openSource(AudioSource source) => _guard(() async {
    final ticket = ++_openCount;
    _error = null;
    final track = await engine.load(source);
    if (ticket != _openCount || _isDisposed) {
      await _unloadQuietly(track);
      return;
    }
    try {
      await engine.play(track);
    } on AudioEngineException {
      await _unloadQuietly(track);
      rethrow;
    }
    if (ticket != _openCount || _isDisposed) {
      await _unloadQuietly(track);
      return;
    }
    final previous = _track;
    _track = track;
    _trackName = _nameOf(source);
    _notify();
    if (previous != null) await _unloadQuietly(previous);
  });

  /// Pauses, resumes, or restarts the track when it has ended.
  Future<void> togglePlay() => _guard(() async {
    final track = _track;
    if (track == null) return;
    if (engine.isPlaying) {
      await engine.pause();
    } else if (engine.current == null) {
      await engine.play(track);
    } else {
      await engine.resume();
    }
    _notify();
  });

  /// Moves playback to [target].
  Future<void> seekTo(Duration target) => _guard(() async {
    final track = _track;
    if (track == null) return;
    if (engine.current == null) {
      await engine.play(track, from: target);
    } else {
      await engine.seek(target);
    }
    _updatePosition();
  });

  /// Sets the output volume from 0 to 1.
  void setVolume(double value) {
    engine.volume = value;
    _settings = _settings.copyWith(volume: engine.volume);
    notifyListeners();
  }

  /// Replaces the visualizer settings.
  void updateSettings(VisualizerSettings settings) {
    _settings = settings;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _poll.cancel();
    _log?.cancel();
    unawaited(_events.cancel());
    final track = _track;
    _track = null;
    if (track != null) unawaited(_unloadQuietly(track));
    frameStats.dispose();
    position.dispose();
    super.dispose();
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on AudioEngineException catch (error) {
      _fail(error.message);
    }
  }

  Future<void> _unloadQuietly(AudioTrack track) async {
    try {
      await engine.unload(track);
    } on AudioEngineException catch (error) {
      debugPrint("[player] ${error.message}");
    }
  }

  void _onEvent(PlaybackEvent event) {
    if (event.type == PlaybackEventType.error) _error = event.message;
    if (event.type == PlaybackEventType.ended) position.value = Duration.zero;
    _notify();
  }

  void _updatePosition() {
    if (_track == null) return;
    position.value = engine.position;
  }

  void _fail(String message) {
    if (_isDisposed) return;
    _error = message;
    debugPrint("[player] $message");
    notifyListeners();
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  void _printLog() {
    final bytes = input.lastSpectrum;
    final peak = bytes.fold<int>(0, (max, value) => value > max ? value : max);
    debugPrint(
      "[player] ${_autoplayPath ?? ""} "
      "position=${position.value.inMilliseconds}ms "
      "playing=$isPlaying spectrumPeak=$peak "
      "${frameStats.snapshot.value}",
    );
  }

  static String _nameOf(AudioSource source) {
    final label = source.label;
    final cut = label.lastIndexOf(RegExp(r"[/\\]"));
    return cut < 0 ? label : label.substring(cut + 1);
  }
}
