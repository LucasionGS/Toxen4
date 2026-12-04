import "dart:async";

import "package:file_picker/file_picker.dart";
import "package:flutter/foundation.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/audio/analyser_spectrum.dart";
import "../../toxen/audio/audio_engine.dart";
import "../../visualizers/visualizer_input.dart";
import "frame_stats.dart";

/// State and actions of the Phase 2 player screen.
///
/// Wraps an [AudioEngine], remembers the loaded track and the visualizer
/// settings, and publishes the playback position on a timer.
class PlayerController extends ChangeNotifier {
  /// Creates a controller for [engine].
  ///
  /// When [autoplayPath] is set, the file is played right away and the
  /// position, spectrum peak and [frameStats] are printed once per second.
  PlayerController(this.engine, {String? autoplayPath})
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
  Future<void> pickFile() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.audio);
      if (file == null) return;
      final path = file.path;
      await openSource(
        path != null
            ? AudioSource.file(path)
            : AudioSource.bytes(file.name, await file.readAsBytes()),
      );
    } on Exception catch (error) {
      _fail("Could not pick a file: $error");
    }
  }

  /// Loads [source], replacing the loaded track, and starts playing it.
  Future<void> openSource(AudioSource source) async {
    _error = null;
    try {
      final previous = _track;
      final track = await engine.load(source);
      await engine.play(track);
      _track = track;
      _trackName = _nameOf(source);
      if (previous != null) await engine.unload(previous);
    } on AudioEngineException catch (error) {
      _fail(error.message);
      return;
    }
    notifyListeners();
  }

  /// Pauses, resumes, or restarts the track when it has ended.
  Future<void> togglePlay() async {
    final track = _track;
    if (track == null) return;
    if (engine.isPlaying) {
      await engine.pause();
    } else if (engine.current == null) {
      await engine.play(track);
    } else {
      await engine.resume();
    }
    notifyListeners();
  }

  /// Moves playback to [target].
  Future<void> seekTo(Duration target) async {
    final track = _track;
    if (track == null) return;
    if (engine.current == null) {
      await engine.play(track, from: target);
    } else {
      await engine.seek(target);
    }
    _updatePosition();
  }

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
    _poll.cancel();
    _log?.cancel();
    unawaited(_events.cancel());
    frameStats.dispose();
    position.dispose();
    super.dispose();
  }

  void _onEvent(PlaybackEvent event) {
    if (event.type == PlaybackEventType.error) _error = event.message;
    if (event.type == PlaybackEventType.ended) position.value = Duration.zero;
    notifyListeners();
  }

  void _updatePosition() {
    if (_track == null) return;
    position.value = engine.position;
  }

  void _fail(String message) {
    _error = message;
    debugPrint("[player] $message");
    notifyListeners();
  }

  void _printLog() {
    final bytes = Uint8List(AnalyserSpectrum.lengthFor(_settings.fftSize));
    engine.readSpectrum(bytes, _settings.fftSize);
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
