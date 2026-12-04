import "dart:async";
import "dart:math" as math;

import "package:flutter_soloud/flutter_soloud.dart" as sl;

import "audio_effects.dart";

/// [AudioEffects] over soloud's global filters, owned by
/// [SoloudAudioEngine].
///
/// Bass boost is a low shelf at 200 Hz built from the parametric EQ's bands,
/// echo the echo filter, reverb freeverb, and 3D audio a left-right sweep of
/// each playing voice on a timer. The filters are global, so they apply to
/// both voices of a crossfade, and each is switched off while its level is 0.
///
/// Toxen3 adds each effect as a wet copy on top of the dry signal
/// (`AudioEffects.ts`). The mappings below keep its parameters where soloud
/// has the same control and match its levels where it doesn't; each one says
/// which.
final class SoloudAudioEffects implements AudioEffects {
  /// Creates the effects. They act once the engine has initialised soloud.
  ///
  /// [voices] returns the handles of the voices playing now; 3D audio pans
  /// them. While [isBusy] returns true, soloud is held by a seek on another
  /// isolate, and [apply] only stores the config until [resync].
  SoloudAudioEffects({
    Iterable<sl.SoundHandle> Function()? voices,
    bool Function()? isBusy,
  }) : _voices = voices ?? (() => const []),
       _isBusy = isBusy ?? (() => false);

  //#region Bass boost

  /// Centres of the EQ bands that form the shelf, in Hz.
  static const _shelfCentres = [15.0, 30.0, 60.0, 120.0, 240.0];

  /// Q of every shelf band.
  static const _shelfQ = 0.8;

  /// Each band's share of the boost in dB. Fitted against the Web Audio
  /// `lowshelf` at 200 Hz that Toxen3 uses; with [_shelfScale] the result is
  /// within 1 dB of it from 20 Hz up for every boost from 0 to 20 dB.
  static const _shelfShares = [0.666, 0.651, 0.608, 0.681, 0.135];

  /// Frequency at which the shelf must reach the full boost.
  static const _shelfPlateauHz = 40.0;

  /// Largest gain of one EQ band (soloud's limit, +12 dB).
  static const _maxBandGain = 4.0;

  /// STFT window of the EQ. 2048 samples resolve the bass in 21.5 Hz bins at
  /// 44.1 kHz and delay the sound by 46 ms while the boost is on.
  static const _eqWindow = 2048.0;

  //#endregion

  //#region Echo

  /// Delay between echoes (Toxen3: 300 ms).
  static const _echoDelaySeconds = 0.3;

  //#endregion

  //#region Reverb

  /// Freeverb room size. 0.7 decays by 60 dB in about 2 s, the length of
  /// Toxen3's impulse.
  static const _reverbRoomSize = 0.7;
  static const _reverbDamp = 0.5;
  static const _reverbWidth = 1.0;

  //#endregion

  //#region 3D audio

  /// How often the 3D position is updated.
  static const _orbitInterval = Duration(milliseconds: 50);

  /// Channel volume of a centred voice under soloud's equal-power pan law.
  static const _centreVolume = math.sqrt1_2;

  //#endregion

  final Iterable<sl.SoundHandle> Function() _voices;
  final bool Function() _isBusy;
  AudioEffectsConfig _config = AudioEffectsConfig.off;
  bool _isAttached = false;
  Timer? _orbit;
  bool _isPanned = false;

  // What is applied to soloud now, so a slider move only touches what changed
  double _appliedBassDb = 0;
  double _appliedEchoLevel = 0;
  double _appliedReverbLevel = 0;

  sl.SoLoud get _soloud => sl.SoLoud.instance;

  @override
  AudioEffectsConfig get config => _config;

  /// Sets the effects. During a seek the filters are left alone, since any
  /// call into soloud would block the UI until the seek ends; the engine
  /// applies the latest config with [resync] afterwards.
  @override
  void apply(AudioEffectsConfig config) {
    _config = config;
    if (_isAttached && !_isBusy()) _sync();
  }

  /// Re-applies [config] after soloud was initialised or a voice started.
  /// Called by the engine only.
  void attach() {
    _isAttached = true;
    _sync();
  }

  /// Applies the config that [apply] stored during a seek. Called by the
  /// engine only, when the seek has ended.
  void resync() {
    if (_isAttached) _sync();
  }

  /// Stops the 3D orbit timer. Called by the engine on dispose.
  void detach() {
    _isAttached = false;
    _orbit?.cancel();
    _orbit = null;
    _isPanned = false;
    _appliedBassDb = 0;
    _appliedEchoLevel = 0;
    _appliedReverbLevel = 0;
  }

  void _sync() {
    if (!_soloud.isInitialized) return;
    final enabled = _config.isEnabled;
    _syncBass(enabled ? _config.bassBoostDb.clamp(0.0, 20.0) : 0);
    _syncEcho(enabled ? _config.echoLevel.clamp(0.0, 100.0) / 100 : 0);
    _syncReverb(enabled ? _config.reverbLevel.clamp(0.0, 100.0) / 100 : 0);
    _syncOrbit(enabled ? _config.audio3dLevel.clamp(0.0, 100.0) / 100 : 0);
  }

  //#region Bass boost

  void _syncBass(double boostDb) {
    final eq = _soloud.filters.parametricEqFilter;
    if (boostDb <= 0) {
      if (eq.isActive) eq.deactivate();
      _appliedBassDb = 0;
      return;
    }
    if (!eq.isActive) {
      eq.activate();
      eq.wet.value = 1;
      eq.stftWindowSize.value = _eqWindow;
      eq.numBands.value = _shelfCentres.length.toDouble();
      for (var band = 0; band < _shelfCentres.length; band++) {
        eq.bandFreq(band).value = _shelfCentres[band];
        eq.bandQ(band).value = _shelfQ;
      }
      _appliedBassDb = 0;
    }
    if (boostDb == _appliedBassDb) return;
    final gains = shelfGains(boostDb);
    for (var band = 0; band < gains.length; band++) {
      eq.bandGain(band).value = gains[band];
    }
    _appliedBassDb = boostDb;
  }

  /// Linear gains of the shelf bands for a boost of [boostDb] dB below
  /// 200 Hz. Public for the format and playback checks.
  ///
  /// The band shares are scaled so the EQ reaches [boostDb] at
  /// [_shelfPlateauHz]; the bands multiply where they overlap, so their dB
  /// don't simply add.
  static List<double> shelfGains(double boostDb) {
    if (boostDb <= 0) return List.filled(_shelfCentres.length, 1);
    var low = 0.3;
    var high = 1.5;
    var gains = _shelfBandGains(boostDb, 1);
    for (var step = 0; step < 30; step++) {
      final scale = (low + high) / 2;
      gains = _shelfBandGains(boostDb, scale);
      if (_eqResponseDb(_shelfPlateauHz, gains) > boostDb) {
        high = scale;
      } else {
        low = scale;
      }
    }
    return gains;
  }

  static List<double> _shelfBandGains(double boostDb, double scale) => [
    for (final share in _shelfShares)
      math.min(
        _maxBandGain,
        math.pow(10, boostDb * share * scale / 20).toDouble(),
      ),
  ];

  /// The response of soloud's parametric EQ at [hz] with [gains] on the shelf
  /// bands: each band scales by `1 + (gain - 1) * w`, where `w` is a Gaussian
  /// in log frequency (`parametric_eq_filter.cpp`).
  static double _eqResponseDb(double hz, List<double> gains) {
    var total = 1.0;
    for (var band = 0; band < gains.length; band++) {
      final distance = math.log(hz / _shelfCentres[band]);
      final weight = math.exp(
        -4.16277 * _shelfQ * _shelfQ * distance * distance,
      );
      total *= math.max(0, 1 + (gains[band] - 1) * weight);
    }
    return 20 * math.log(total) / math.ln10;
  }

  //#endregion

  //#region Echo

  void _syncEcho(double level) {
    final echo = _soloud.filters.echoFilter;
    if (level <= 0) {
      if (echo.isActive) echo.deactivate();
      _appliedEchoLevel = 0;
      return;
    }
    if (!echo.isActive) {
      echo.activate();
      echo.delay.value = _echoDelaySeconds;
      echo.filter.value = 0;
      echo.wet.value = 1;
      _appliedEchoLevel = 0;
    }
    if (level == _appliedEchoLevel) return;
    echo.decay.value = echoDecay(level);
    _appliedEchoLevel = level;
  }

  /// soloud's echo decay for an echo [level] of 0-1.
  ///
  /// Toxen3's echoes are `0.8 L`, `0.8 L × 0.4 L`, … on top of the dry
  /// signal. soloud's are `d`, `d²`, … with one parameter, so `d` is chosen
  /// to give the same total echo energy: `d² = E / (1 + E)` with
  /// `E = 0.64 L² / (1 - 0.16 L²)`. At level 1 that is `d` = 0.66: the first
  /// echo is a little quieter than Toxen3's 0.8 and the tail a little longer.
  static double echoDecay(double level) {
    final energy = 0.64 * level * level / (1 - 0.16 * level * level);
    return math.sqrt(energy / (1 + energy)).clamp(0.001, 1.0);
  }

  //#endregion

  //#region Reverb

  void _syncReverb(double level) {
    final reverb = _soloud.filters.freeverbFilter;
    if (level <= 0) {
      if (reverb.isActive) reverb.deactivate();
      _appliedReverbLevel = 0;
      return;
    }
    if (!reverb.isActive) {
      reverb.activate();
      reverb.freeze.value = 0;
      reverb.roomSize.value = _reverbRoomSize;
      reverb.damp.value = _reverbDamp;
      reverb.width.value = _reverbWidth;
      _appliedReverbLevel = 0;
    }
    if (level == _appliedReverbLevel) return;
    reverb.wet.value = reverbWet(level);
    _appliedReverbLevel = level;
  }

  /// Freeverb's wet setting for a reverb [level] of 0-1.
  ///
  /// Toxen3 adds the reverb at `0.6 L` of an impulse that is itself scaled by
  /// `L`, so `0.6 L²` of the dry level. Freeverb mixes `3 w` wet with
  /// `2 (1 - w)` dry, so `w = r / (1.5 + r)` gives that ratio `r`.
  static double reverbWet(double level) {
    final ratio = 0.6 * level * level;
    return ratio / (1.5 + ratio);
  }

  //#endregion

  //#region 3D audio

  void _syncOrbit(double level) {
    if (level <= 0) {
      _orbit?.cancel();
      _orbit = null;
      if (_isPanned) _centreVoices();
      return;
    }
    _orbit ??= Timer.periodic(_orbitInterval, (_) => _updateOrbit());
    _updateOrbit();
  }

  void _updateOrbit() {
    if (!_soloud.isInitialized) return;
    final level = _config.isEnabled
        ? _config.audio3dLevel.clamp(0.0, 100.0) / 100
        : 0.0;
    if (level <= 0) return;
    final (left, right) = orbitVolumes(level, DateTime.now());
    for (final handle in _voices()) {
      if (!_soloud.getIsValidVoiceHandle(handle)) continue;
      _soloud.setPanAbsolute(handle, left, right);
    }
    _isPanned = true;
  }

  void _centreVoices() {
    for (final handle in _voices()) {
      if (!_soloud.getIsValidVoiceHandle(handle)) continue;
      _soloud.setPan(handle, 0);
    }
    _isPanned = false;
  }

  /// Left and right channel volumes for 3D audio at [level] 0-1 and [now].
  ///
  /// Toxen3 moves an equal-power panner to `x = 10 L sin(t)`, one metre in
  /// front of the listener, with `t` in seconds of wall time, and adds it at
  /// `L` on top of the dry signal. Here that sum becomes per-channel volumes,
  /// scaled so a centred voice keeps soloud's normal level.
  static (double, double) orbitVolumes(double level, DateTime now) {
    final t = now.millisecondsSinceEpoch / 1000;
    final azimuth = math.atan2(10 * level * math.sin(t), 1);
    final position = (azimuth + math.pi / 2) / math.pi;
    final left = 1 + level * math.cos(position * math.pi / 2);
    final right = 1 + level * math.sin(position * math.pi / 2);
    final centre = 1 + level * _centreVolume;
    return (_centreVolume * left / centre, _centreVolume * right / centre);
  }

  //#endregion
}
