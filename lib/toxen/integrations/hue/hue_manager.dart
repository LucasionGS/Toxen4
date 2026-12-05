import "dart:async";
import "dart:math" as math;

import "package:flutter/foundation.dart";

import "../../audio/analyser_spectrum.dart";
import "../../platform/hue_transport.dart";
import "../../settings.dart";
import "../../settings_resolver.dart";
import "../../toxen_exception.dart";
import "hue_api.dart";
import "hue_colors.dart";
import "hue_stream_frame.dart";

/// Where [HueManager] is in its connection lifecycle.
enum HueStatus {
  disabled("Disabled"),
  unconfigured("Not configured"),
  connecting("Connecting…"),
  connected("Connected"),
  streaming("Streaming"),
  error("Error");

  const HueStatus(this.label);

  /// Shown on the Hue tab's badge.
  final String label;
}

/// The spectrum read the lights react to: [HueAudioLevels] from
/// `AudioEngine.readSpectrum` at the visualizer's FFT size.
HueAudioLevels? Function() hueSpectrumReader(
  void Function(Uint8List out, int fftSize) readSpectrum,
) {
  var buffer = Uint8List(0);
  return () {
    final exponent = Settings.get(SettingKeys.fftSize);
    final fftSize = exponent == null ? 1024 : 1 << (exponent + 4);
    final length = AnalyserSpectrum.lengthFor(fftSize);
    if (buffer.length != length) buffer = Uint8List(length);
    readSpectrum(buffer, fftSize);
    return HueAudioLevels.fromSpectrum(buffer);
  };
}

/// Drives a Philips Hue entertainment area in time with playback (`HUE-05`
/// to `HUE-11`), ported from Toxen3's `HueManager.ts`.
///
/// It runs its own send loop on a timer, not the visualizer's frame
/// callback: the stream needs frames every few seconds to stay alive, and
/// frames stop when the window is hidden while music keeps playing.
/// Storyboard components write colours in with a short TTL; when none holds
/// control, the manager computes audio-reactive colours itself.
///
/// Self-reconciles from `Settings` like Toxen3: [reconcile] after anything
/// Hue-related changes (it listens to setting changes itself) and it works
/// out the rest. [instance] is the app's manager, `null` where
/// `HueTransport.isAvailable` is `false`.
class HueManager extends ChangeNotifier {
  /// Creates a manager streaming through [transport].
  ///
  /// [isPlaying] and [songTime] read the player; [audioLevels] reads the
  /// spectrum (see [hueSpectrumReader]). [visualizerColor] and
  /// [isRainbow] default to the resolved visualizer settings, storyboard
  /// overrides included. [settingChanges] emits the key of every changed
  /// setting (default: none). [clock] and [wait] replace `DateTime.now` and
  /// `Future.delayed` in tests; [retryDelays] are the reconnect backoff.
  HueManager({
    required this.transport,
    required this._isPlaying,
    required this._songTime,
    required this._audioLevels,
    String Function()? visualizerColor,
    bool Function()? isRainbow,
    Stream<String>? settingChanges,
    DateTime Function()? clock,
    Future<void> Function(Duration duration)? wait,
    this.retryDelays = defaultRetryDelays,
  }) : _visualizerColor =
           visualizerColor ??
           (() => SettingsResolver.resolve(ResolverKeys.visualizerColor)),
       _isRainbow =
           isRainbow ??
           (() => SettingsResolver.resolve(ResolverKeys.visualizerRainbowMode)),
       _clock = clock ?? DateTime.now,
       _wait = wait ?? Future<void>.delayed {
    _settingsSubscription = settingChanges
        ?.where((key) => key.startsWith("hue"))
        .listen((_) => reconcile());
  }

  /// The app's manager, set by `bootstrap.dart`; `null` on the web and
  /// wherever the platform can't stream. Storyboard components, shortcuts
  /// and the Hue tab reach Hue through it.
  static HueManager? instance;

  /// How long a storyboard write keeps control before auto-sync resumes.
  static const storyboardTtl = Duration(milliseconds: 250);

  /// Envelope smoothing per tick: fast attack, slow release.
  static const attack = 0.55;
  static const release = 0.12;

  /// Brightness floor while syncing, so the lights never die mid-song.
  static const syncFloor = 0.03;

  /// Brightness while paused. Also the keepalive frame.
  static const idleLevel = 0.08;

  /// The reconnect backoff, measured by Toxen3 against a real bridge: each
  /// failed attempt refreshes the bridge's cooldown, while about 90 s of
  /// silence recovers it. Few, widely spaced attempts converge.
  static const defaultRetryDelays = [
    Duration(seconds: 20),
    Duration(seconds: 45),
    Duration(seconds: 90),
  ];

  /// The DTLS and HTTP access.
  final HueTransport transport;

  /// The reconnect backoff; the last entry repeats.
  final List<Duration> retryDelays;

  final bool Function() _isPlaying;
  final Duration Function() _songTime;
  final HueAudioLevels? Function() _audioLevels;
  final String Function() _visualizerColor;
  final bool Function() _isRainbow;
  final DateTime Function() _clock;
  final Future<void> Function(Duration duration) _wait;
  StreamSubscription<String>? _settingsSubscription;

  HueApi? _api;
  HueEntertainmentArea? _area;
  HueStreamFrame? _frame;
  bool _streaming = false;
  List<int> _channelIds = const [];
  List<int> _channelBands = const [];
  List<double> _channelRankFractions = const [];

  Timer? _sendTimer;
  int _sendTimerRate = 0;
  bool _sending = false;

  HueStatus _status = HueStatus.disabled;
  String? _lastError;
  bool _syncEnabled = true;

  List<HueRgb>? _storyboardColors;
  DateTime _storyboardControlUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _autoRequestUntil = DateTime.fromMillisecondsSinceEpoch(0);

  double _envelope = 0;
  final _bandEnvelopes = [0.0, 0.0, 0.0];

  bool _connecting = false;
  String _connectedKey = "";
  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;
  bool _disposed = false;

  /// Bumped by [disconnect]; a connect from an older generation is stale.
  int _generation = 0;

  /// Session work (connects and teardowns) runs one at a time in this
  /// chain: the bridge allows one DTLS client, and handshaking while the
  /// old session still closes times out.
  Future<void> _queue = Future<void>.value();

  void _enqueue(Future<void> Function() work) {
    _queue = _queue.then((_) => work()).catchError((Object error) {
      debugPrint("[Hue] $error");
    });
  }

  /// Completes once all queued session work is done.
  @visibleForTesting
  Future<void> get settled => _queue;

  final _errors = StreamController<String>.broadcast();

  /// Sentences for the user when a working stream was lost.
  Stream<String> get errors => _errors.stream;

  /// The current state.
  HueStatus get status => _status;

  /// Why the last connect failed, or `null`.
  String? get lastError => _lastError;

  /// Channels of the area being streamed to.
  int get channelCount => _channelIds.length;

  /// The area being streamed to, or `null`.
  HueEntertainmentArea? get area => _area;

  /// Whether auto-sync is on (Ctrl+H). Not saved, as in Toxen3.
  bool get isSyncEnabled => _syncEnabled;

  /// Whether frames are going out.
  bool get isStreaming => _streaming && _api != null;

  void _setStatus(HueStatus status, [String? error]) {
    _status = status;
    _lastError = error;
    if (!_disposed) notifyListeners();
  }

  void _log(String message) {
    if (Settings.get(SettingKeys.hueDebug)) debugPrint("[Hue] $message");
  }

  //#region Lifecycle

  /// Reconciles the manager with the settings. Cheap and idempotent when
  /// nothing changed.
  void reconcile() {
    if (_disposed) return;
    if (!Settings.get(SettingKeys.hueEnabled)) {
      if (_status != HueStatus.disabled) disconnect(HueStatus.disabled);
      return;
    }

    final ip = Settings.get(SettingKeys.hueBridgeIp);
    final username = Settings.get(SettingKeys.hueUsername);
    final clientkey = Settings.get(SettingKeys.hueClientkey);
    if (_isBlank(ip) || _isBlank(username) || _isBlank(clientkey)) {
      disconnect(HueStatus.unconfigured);
      return;
    }

    final fingerprint = _fingerprint(
      Settings.get(SettingKeys.hueEntertainmentAreaId),
    );
    if (fingerprint == _connectedKey &&
        (_connecting || _reconnectTimer != null || _api != null)) {
      // Same configuration and a live or pending session; only the rate
      // may need adjusting
      if (_sendTimer != null && _sendTimerRate != _updateRate) {
        _startSendTimer();
      }
      return;
    }

    disconnect(HueStatus.connecting);
    _connectedKey = fingerprint;
    _startConnect();
  }

  /// Tears the session down and moves to [nextStatus].
  void disconnect([HueStatus nextStatus = HueStatus.disabled]) {
    _generation++;
    _connecting = false;
    _cancelReconnect();
    _reconnectAttempts = 0;
    _releaseSession();
    _area = null;
    _channelIds = const [];
    _channelBands = const [];
    _channelRankFractions = const [];
    if (nextStatus != HueStatus.connecting) _connectedKey = "";
    _setStatus(nextStatus);
  }

  /// Stops streaming and releases the area, waiting for the bridge. Call on
  /// app exit so the bridge leaves streaming mode at once.
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _cancelReconnect();
    await _settingsSubscription?.cancel();
    _releaseSession();
    await _queue;
    await _errors.close();
    super.dispose();
  }

  String _fingerprint(String? areaId) =>
      "${Settings.get(SettingKeys.hueBridgeIp)}|"
      "${Settings.get(SettingKeys.hueUsername)}|"
      "${Settings.get(SettingKeys.hueClientkey)}|${areaId ?? ""}";

  static bool _isBlank(String? value) => value == null || value.trim().isEmpty;

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// Stops the send loop and queues the teardown of the current session.
  void _releaseSession() {
    _stopSendTimer();
    _streaming = false;
    final api = _api;
    _api = null;
    _frame = null;
    if (api == null) return;
    _enqueue(() async {
      try {
        await api.stopEntertainment();
      } finally {
        api.close();
      }
    });
  }

  HueApi _createApi() => HueApi(
    bridgeIp: Settings.get(SettingKeys.hueBridgeIp)!.trim(),
    credentials: HueCredentials(
      username: Settings.get(SettingKeys.hueUsername)!,
      clientkey: Settings.get(SettingKeys.hueClientkey)!,
    ),
    transport: transport,
    log: _log,
  );

  /// Queues a connect for the current generation.
  void _startConnect() {
    final generation = _generation;
    _connecting = true;
    _setStatus(HueStatus.connecting);
    _enqueue(() => _connect(generation));
  }

  Future<void> _connect(int generation) async {
    bool isStale() => generation != _generation || _disposed;
    if (isStale()) return;
    final api = _createApi();
    var started = false;
    try {
      // The saved area, else the first one
      final savedAreaId = Settings.get(SettingKeys.hueEntertainmentAreaId);
      final HueEntertainmentArea area;
      if (!_isBlank(savedAreaId)) {
        area = await api.entertainmentArea(savedAreaId!);
      } else {
        final areas = await api.entertainmentAreas();
        if (areas.isEmpty) {
          throw const HueException(
            "No entertainment areas found on the bridge. Create one in the "
            "Hue app first.",
          );
        }
        area = areas.first;
        if (!isStale()) {
          // Updated first, so the reconcile the save triggers keeps this
          // session
          _connectedKey = _fingerprint(area.id);
          Settings.set(SettingKeys.hueEntertainmentAreaId, area.id);
          unawaited(_save());
        }
      }
      if (isStale()) {
        api.close();
        return;
      }

      _setArea(area);
      _setStatus(HueStatus.connected);
      await api.startEntertainment(area);
      started = true;
      if (isStale()) {
        await api.stopEntertainment();
        api.close();
        return;
      }
      _api = api;
      _streaming = true;
      _frame = HueStreamFrame(area.id);
      _connecting = false;
      _startSendTimer();
      _reconnectAttempts = 0;
      _setStatus(HueStatus.streaming);
    } on Object catch (error) {
      if (started) await api.stopEntertainment();
      api.close();
      if (isStale()) return;
      _connecting = false;
      _scheduleReconnect(error, silent: _reconnectAttempts > 0);
    }
  }

  static Future<void> _save() async {
    try {
      await Settings.save();
    } on SettingsException catch (error) {
      debugPrint("[Hue] Couldn't save the entertainment area: $error");
    }
  }

  void _setArea(HueEntertainmentArea area) {
    _area = area;
    _channelIds = [for (final channel in area.channels) channel.channelId];
    _computeChannelLayout(area.channels);
  }

  /// Bands and rainbow offsets from the channels' left-right positions: the
  /// leftmost third reacts to bass, the middle to mids, the rightmost to
  /// treble; the rank fraction spreads the rainbow across the room.
  void _computeChannelLayout(List<HueEntertainmentChannel> channels) {
    final count = channels.length;
    final bands = List<int>.filled(count, 0);
    final fractions = List<double>.filled(count, 0);
    final order = List<int>.generate(count, (i) => i)
      ..sort((a, b) => channels[a].x.compareTo(channels[b].x));
    for (var rank = 0; rank < count; rank++) {
      final i = order[rank];
      bands[i] = math.min(2, (rank / count * 3).floor());
      fractions[i] = count > 1 ? rank / count : 0;
    }
    _channelBands = bands;
    _channelRankFractions = fractions;
  }

  void _scheduleReconnect(Object error, {bool silent = false}) {
    if (_reconnectTimer != null || _disposed) return;
    if (!Settings.get(SettingKeys.hueEnabled)) return;

    _releaseSession();
    final message = error is ToxenException ? error.message : "$error";
    _setStatus(HueStatus.error, message);
    if (!silent && _reconnectAttempts == 0) {
      _errors.add(
        "Hue connection lost: $message. Reconnecting, this can take a minute "
        "or two…",
      );
    }
    final delay =
        retryDelays[math.min(_reconnectAttempts++, retryDelays.length - 1)];
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      _startConnect();
    });
  }

  //#endregion

  //#region Send loop

  int get _updateRate =>
      Settings.get(SettingKeys.hueUpdateRate).clamp(10, 60).round();

  void _startSendTimer() {
    _stopSendTimer();
    _sendTimerRate = _updateRate;
    _sendTimer = Timer.periodic(
      Duration(milliseconds: (1000 / _sendTimerRate).round()),
      (_) => unawaited(tick()),
    );
  }

  void _stopSendTimer() {
    _sendTimer?.cancel();
    _sendTimer = null;
  }

  /// Sends one frame. Runs on the send timer; a frame whose predecessor is
  /// still in flight is skipped.
  @visibleForTesting
  Future<void> tick() async {
    final api = _api;
    final frame = _frame;
    if (!isStreaming || api == null || frame == null) return;
    if (_channelIds.isEmpty || _sending) return;

    final colors = computeFrameColors();
    final master = (Settings.get(SettingKeys.hueBrightness) / 100).clamp(
      0.0,
      1.0,
    );
    final channels = [
      for (var i = 0; i < _channelIds.length; i++)
        _channelColor(
          _channelIds[i],
          i < colors.length
              ? colors[i]
              : (colors.isEmpty ? HueRgb.black : colors.first),
          master,
        ),
    ];

    _sending = true;
    try {
      await transport.send(frame.encode(channels));
    } on Object catch (error) {
      if (identical(_api, api)) _scheduleReconnect(error);
    } finally {
      _sending = false;
    }
  }

  static HueChannelColor _channelColor(int id, HueRgb rgb, double master) => (
    channelId: id,
    red: hueChannelValue(rgb.red, master),
    green: hueChannelValue(rgb.green, master),
    blue: hueChannelValue(rgb.blue, master),
  );

  /// The colours of this frame before brightness and gamma: a storyboard's
  /// while it holds control, else the audio-reactive ones while playing
  /// (or while a storyboard asks for them), else a dim idle colour.
  @visibleForTesting
  List<HueRgb> computeFrameColors() {
    final now = _clock();
    final storyboard = _storyboardColors;
    if (storyboard != null && now.isBefore(_storyboardControlUntil)) {
      return storyboard;
    }
    if ((_syncEnabled || now.isBefore(_autoRequestUntil)) && _isPlaying()) {
      return computeAutoColors();
    }
    return [for (final color in _computeBaseColors()) color * idleLevel];
  }

  /// Per-channel colours at full brightness. In rainbow mode the wheel turns
  /// with the visualizer's phase (song seconds x 50 degrees), so it stays in
  /// step with the bars; with rainbow spread each channel is offset by its
  /// place in the room.
  List<HueRgb> _computeBaseColors() {
    if (_isRainbow()) {
      final phase = _songTime().inMicroseconds / 1e6 * 50;
      if (Settings.get(SettingKeys.hueRainbowSpread) &&
          _channelRankFractions.length > 1) {
        return [
          for (final fraction in _channelRankFractions)
            HueRgb.wheel(phase + fraction * 360),
        ];
      }
      return [HueRgb.wheel(phase)];
    }
    return [HueRgb.fromHex(_visualizerColor())];
  }

  /// The audio-reactive colours (Toxen3 `computeAutoColors`): uniform mode
  /// scales every channel by one envelope of the level and bass; spectrum
  /// mode gives each third of the room its own band's envelope.
  @visibleForTesting
  List<HueRgb> computeAutoColors() {
    final bases = _computeBaseColors();
    HueRgb colorAt(int i) => i < bases.length ? bases[i] : bases.first;
    final levels = _audioLevels();
    if (levels == null) {
      return [for (var i = 0; i < _channelIds.length; i++) colorAt(i) * 0.3];
    }

    final intensity = Settings.get(SettingKeys.hueSyncIntensity).clamp(0.1, 2);

    if (Settings.get(SettingKeys.hueSyncMode) == "spectrum" &&
        _channelBands.length > 1) {
      final raw = [levels.bass, levels.mid, levels.treble];
      for (var band = 0; band < 3; band++) {
        final factor = raw[band] > _bandEnvelopes[band] ? attack : release;
        _bandEnvelopes[band] += (raw[band] - _bandEnvelopes[band]) * factor;
      }
      final bandLevels = [
        for (final envelope in _bandEnvelopes)
          (envelope * intensity * 1.5).clamp(syncFloor, 1.0),
      ];
      return [
        for (var i = 0; i < _channelBands.length; i++)
          colorAt(i) * bandLevels[_channelBands[i]],
      ];
    }

    final raw = 0.55 * levels.level + 0.45 * levels.bass;
    _envelope += (raw - _envelope) * (raw > _envelope ? attack : release);
    final level = (_envelope * intensity * 1.5).clamp(syncFloor, 1.0);
    return [for (var i = 0; i < _channelIds.length; i++) colorAt(i) * level];
  }

  //#endregion

  //#region Storyboard

  /// Sets every channel to [rgb] and holds control for [ttl]; auto-sync
  /// resumes on its own when the writes stop.
  void setAllChannels(HueRgb rgb, [Duration ttl = storyboardTtl]) {
    _storyboardColors = [rgb.clamped()];
    _storyboardControlUntil = _clock().add(ttl);
  }

  /// Per-channel storyboard colours, in the area's channel order.
  void setChannelColors(List<HueRgb> colors, [Duration ttl = storyboardTtl]) {
    if (colors.isEmpty) return;
    _storyboardColors = [for (final color in colors) color.clamped()];
    _storyboardControlUntil = _clock().add(ttl);
  }

  /// Asks for the built-in audio sync this frame, even when the user turned
  /// sync off, so a `hueVisualizerSync` event always animates.
  void requestAutoFrame() {
    _autoRequestUntil = _clock().add(storyboardTtl);
  }

  //#endregion

  //#region Runtime controls

  /// Flips auto-sync (not saved). Returns the new state.
  bool toggleSync() {
    _syncEnabled = !_syncEnabled;
    notifyListeners();
    return _syncEnabled;
  }

  /// Moves the master brightness by [delta] percent and saves it. Returns
  /// the new brightness.
  int nudgeBrightness(double delta) {
    final next = (Settings.get(SettingKeys.hueBrightness) + delta)
        .round()
        .clamp(0, 100);
    Settings.set(SettingKeys.hueBrightness, next.toDouble());
    unawaited(_save());
    return next;
  }

  //#endregion

  //#region Setup (Settings > Hue)

  /// The bridges on the network.
  Future<List<HueBridgeDevice>> discoverBridges() => HueApi.discover(transport);

  /// One registration attempt. Throws a [HueLinkButtonException] until the
  /// link button is pressed; the Hue tab owns the retry loop.
  Future<HueCredentials> registerBridge(String bridgeIp) =>
      HueApi.register(transport, bridgeIp);

  /// The bridge's entertainment areas. Throws a [HueException] when no
  /// bridge is registered.
  Future<List<HueEntertainmentArea>> entertainmentAreas() async {
    final live = _api;
    if (live != null) return live.entertainmentAreas();
    final api = _configuredApi();
    try {
      return await api.entertainmentAreas();
    } finally {
      api.close();
    }
  }

  HueApi _configuredApi() {
    if (_isBlank(Settings.get(SettingKeys.hueBridgeIp)) ||
        _isBlank(Settings.get(SettingKeys.hueUsername)) ||
        _isBlank(Settings.get(SettingKeys.hueClientkey))) {
      throw const HueException(
        "Hue bridge is not configured. Register with a bridge first.",
      );
    }
    return _createApi();
  }

  /// Blinks every channel red, green, blue, white and off over the live
  /// stream, so the user can check the area and every gradient segment.
  Future<void> identify() async {
    if (!isStreaming) {
      reconcile();
      // A user-clicked action: give the connect a moment
      await _wait(const Duration(milliseconds: 2500));
      if (!isStreaming) {
        throw const HueException(
          "Hue stream is not active. Enable Hue and check the connection "
          "status first.",
        );
      }
    }
    const steps = [
      HueRgb(255, 0, 0),
      HueRgb(0, 255, 0),
      HueRgb(0, 0, 255),
      HueRgb.white,
      HueRgb.black,
    ];
    for (final color in steps) {
      setAllChannels(color, const Duration(milliseconds: 700));
      await _wait(const Duration(milliseconds: 500));
    }
  }

  /// A readable connection report.
  ///
  /// While streaming it covers the live session and touches nothing:
  /// tearing down and handshaking again just to test is the churn that trips
  /// the bridge's lockout. The full test (handshake and a 2 s colour cycle)
  /// runs only when nothing streams, and the settings' state is restored
  /// after.
  Future<String> runDiagnostics() async {
    final HueApi api;
    try {
      api = _configuredApi();
    } on HueException catch (error) {
      return "Cannot run diagnostics: ${error.message}";
    }

    try {
      final area = _area;
      if (isStreaming && area != null) {
        final lines = [
          'Streaming LIVE to "${area.name}" ($channelCount channels) at '
              "$_sendTimerRate Hz.",
          "Sync ${_syncEnabled ? "enabled" : "toggled off (Ctrl+H)"} | "
              "mode: ${Settings.get(SettingKeys.hueSyncMode)} | brightness: "
              "${Settings.get(SettingKeys.hueBrightness).round()}%",
          await _firmwareLine(api),
          "Everything looks healthy. The full handshake test is skipped while "
              "streaming. Use Identify to check the lights.",
        ];
        return lines.join("\n");
      }

      // Nothing may reconnect into the bridge's single slot mid-test
      disconnect(HueStatus.connecting);
      await _queue;
      String report;
      try {
        final savedAreaId = Settings.get(SettingKeys.hueEntertainmentAreaId);
        final testArea = _isBlank(savedAreaId)
            ? (await api.entertainmentAreas()).firstOrNull
            : await api.entertainmentArea(savedAreaId!);
        if (testArea == null) {
          report =
              "No entertainment areas found on the bridge. Create one in the "
              "Hue app first.";
        } else {
          report =
              "Area: ${testArea.name} (${testArea.channels.length} channels)\n"
              "${await _quickStreamTest(api, testArea)}\n\n"
              "Note: after any streaming session ends, the bridge can refuse "
              "new connections for a while, and retrying too often extends "
              'it. If the handshake failed or the status stays on "error", '
              "leave it alone for a couple of minutes (or power-cycle the "
              "bridge). It recovers on its own.";
        }
      } on Object catch (error) {
        report = "Diagnostics failed: ${_message(error)}";
      }
      // Back to whatever the settings say should run
      _connectedKey = "";
      reconcile();
      return report;
    } finally {
      api.close();
    }
  }

  Future<String> _firmwareLine(HueApi api) async {
    try {
      final version = (await api.bridgeInfo())["swversion"] as String?;
      final supported = HueApi.supportsEntertainment(version)
          ? "supported"
          : "NOT supported";
      return "Bridge firmware: ${version ?? "unknown"} "
          "(Entertainment $supported)";
    } on Object catch (error) {
      return "Bridge REST check failed: ${_message(error)}";
    }
  }

  /// Activates [area], handshakes, streams a red, green, blue cycle at 50 Hz
  /// for 2 s and tears down. The stream must stay at a healthy rate the
  /// whole time: the bridge locks sessions with sparse frames out.
  Future<String> _quickStreamTest(HueApi api, HueEntertainmentArea area) async {
    final lines = <String>[];
    try {
      lines.add(await _firmwareLine(api));
      final identity = await api.applicationId();
      final fallback = identity == api.credentials.username
          ? " (FALLBACK to username, the handshake will likely fail)"
          : "";
      lines.add("PSK identity: $identity$fallback");
      final before = await api.entertainmentArea(area.id);
      lines.add(
        "Area status before start: ${before.isActive ? "active" : "inactive"}",
      );

      await api.startEntertainment(area);
      lines.add("DTLS handshake: OK");

      final frame = HueStreamFrame(area.id);
      const colors = [HueRgb(255, 0, 0), HueRgb(0, 255, 0), HueRgb(0, 0, 255)];
      final watch = Stopwatch()..start();
      while (watch.elapsedMilliseconds < 2000) {
        final color = colors[(watch.elapsedMilliseconds ~/ 700) % 3];
        await transport.send(
          frame.encode([
            for (final channel in area.channels)
              _channelColor(channel.channelId, color, 1),
          ]),
        );
        await _wait(const Duration(milliseconds: 20));
      }
      lines.add(
        "Streamed a 2 s color cycle to ${area.channels.length} channel(s) "
        "at 50 Hz",
      );
      await api.stopEntertainment();
      lines.add("Stream stopped cleanly");
    } on Object catch (error) {
      lines.add("FAILED: ${_message(error)}");
      await api.stopEntertainment();
    }
    return lines.join("\n");
  }

  static String _message(Object error) =>
      error is ToxenException ? error.message : "$error";

  //#endregion
}
