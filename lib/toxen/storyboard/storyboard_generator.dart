import "dart:math" as math;

import "../analysis/song_analysis.dart";
import "components/laser_component.dart";
import "storyboard.dart";
import "storyboard_values.dart";

/// Turns [analysis] into a storyboard draft: [generateStoryboardEvents] with
/// the storyboard's tempo and beat grid set from the analysis (120 BPM when
/// the song has no steady beat).
Storyboard generateStoryboard(
  SongAnalysis analysis, [
  StoryboardGeneratorOptions options = const StoryboardGeneratorOptions(),
]) {
  return Storyboard(
    events: generateStoryboardEvents(analysis, options),
    bpm: analysis.bpm > 0 ? analysis.bpm : 120,
    bpmOffset: analysis.bpm > 0 ? analysis.gridOffset : Duration.zero,
  );
}

/// Turns [analysis] into storyboard events, sorted by start, inside the
/// song and using only registered components with valid arguments.
///
/// The section sets the mood: each section gets a colour derived from
/// [StoryboardGeneratorOptions.baseColor] (quiet ones muted, intense ones
/// the opposite hue), a background dim and a visualizer intensity, changed
/// smoothly at section starts and at once on drops. Quiet sections get
/// nothing else. Normal and intense sections get beat pulses in phrases of
/// up to four bars, stronger on stronger beats and in intense sections.
/// Corner pulses accent the downbeats of intense sections, and lasers run
/// from drops (and, at [StoryboardGeneratorIntensity.intense], every other
/// eight bars of intense sections). At most two flashes, glows or lasers overlap, plus
/// one event each for colour, dim and visualizer intensity.
List<StoryboardEvent> generateStoryboardEvents(
  SongAnalysis analysis,
  StoryboardGeneratorOptions options,
) {
  return _Generator(analysis, options).run();
}

/// How busy a generated storyboard is.
enum StoryboardGeneratorIntensity {
  /// Pulses in intense sections only, accents at drops, short lasers.
  calm,

  /// Pulses in normal and intense sections, corner pulses every other bar
  /// of intense sections, lasers after drops.
  balanced,

  /// Stronger and busier: pulses that change every two bars, corner pulses
  /// on every intense bar and lasers on and off through intense sections.
  intense,
}

/// What [generateStoryboardEvents] makes.
final class StoryboardGeneratorOptions {
  /// Creates options; every effect family is on by default.
  const StoryboardGeneratorOptions({
    this.intensity = StoryboardGeneratorIntensity.balanced,
    this.baseColor = defaultBaseColor,
    this.beatPulses = true,
    this.cornerPulses = true,
    this.colorChanges = true,
    this.intensityChanges = true,
    this.lasers = true,
    this.seed,
  });

  /// The colour [baseColor] defaults to, a light blue.
  static const defaultBaseColor = StoryboardColor(64, 160, 255);

  final StoryboardGeneratorIntensity intensity;

  /// The colour the section colours are derived from by turning its hue.
  /// The alpha is ignored.
  final StoryboardColor baseColor;

  /// Whether to flash the screen on the beat (`pulse`).
  final bool beatPulses;

  /// Whether to glow corners on strong downbeats (`cornerPulseSingle`).
  final bool cornerPulses;

  /// Whether to change the visualizer colour per section
  /// (`visualizerColorTransition`).
  final bool colorChanges;

  /// Whether to change the background dim and visualizer intensity per
  /// section (`backgroundDimTransition`, `visualizerIntensityTransition`).
  final bool intensityChanges;

  /// Whether to sweep lasers around drops and intense sections (`laser`).
  final bool lasers;

  /// Seed of the random choices (laser patterns, hue direction), so the
  /// same options give the same storyboard. null = different each time.
  final int? seed;
}

/// The numbers behind one [StoryboardGeneratorIntensity].
final class _Profile {
  const _Profile({
    required this.pulseScale,
    required this.phraseBars,
    required this.normalBeatScale,
    required this.intenseBeatScale,
    required this.cornerEveryBars,
    required this.normalCornerEveryBars,
    required this.dropLaserBars,
    required this.lasersThroughIntense,
    required this.dim,
    required this.visualizer,
    required this.laserWidth,
  });

  static _Profile of(StoryboardGeneratorIntensity intensity) =>
      switch (intensity) {
        StoryboardGeneratorIntensity.calm => const _Profile(
          pulseScale: 0.6,
          phraseBars: 4,
          normalBeatScale: null,
          intenseBeatScale: "2/1",
          cornerEveryBars: 0,
          normalCornerEveryBars: 0,
          dropLaserBars: 4,
          lasersThroughIntense: false,
          dim: (quiet: 60, normal: 50, intense: 40),
          visualizer: (quiet: 0.9, normal: 1.0, intense: 1.15),
          laserWidth: 2,
        ),
        StoryboardGeneratorIntensity.balanced => const _Profile(
          pulseScale: 1,
          phraseBars: 4,
          normalBeatScale: "4/1",
          intenseBeatScale: "1/1",
          cornerEveryBars: 2,
          normalCornerEveryBars: 0,
          dropLaserBars: 8,
          lasersThroughIntense: false,
          dim: (quiet: 65, normal: 50, intense: 30),
          visualizer: (quiet: 0.8, normal: 1.0, intense: 1.3),
          laserWidth: 3,
        ),
        StoryboardGeneratorIntensity.intense => const _Profile(
          pulseScale: 1.35,
          phraseBars: 2,
          normalBeatScale: "2/1",
          intenseBeatScale: "1/1",
          cornerEveryBars: 1,
          normalCornerEveryBars: 4,
          dropLaserBars: 16,
          lasersThroughIntense: true,
          dim: (quiet: 70, normal: 50, intense: 20),
          visualizer: (quiet: 0.7, normal: 1.0, intense: 1.5),
          laserWidth: 4,
        ),
      };

  /// Multiplies every pulse and corner intensity.
  final double pulseScale;

  /// Bars in one pulse event, each with its own tempo and intensity.
  final int phraseBars;

  /// `beatScale` of pulses in normal sections; null = no pulses there.
  final String? normalBeatScale;

  /// `beatScale` of pulses in intense sections.
  final String intenseBeatScale;

  /// A corner pulse on every this many bars of an intense section; 0 =
  /// only at drops.
  final int cornerEveryBars;

  /// The same for normal sections; 0 = none.
  final int normalCornerEveryBars;

  /// Bars a laser runs from a drop.
  final int dropLaserBars;

  /// Whether lasers run on and off through whole intense sections.
  final bool lasersThroughIntense;

  /// Background dim per section kind, 0-100.
  final ({int quiet, int normal, int intense}) dim;

  /// Visualizer intensity per section kind.
  final ({double quiet, double normal, double intense}) visualizer;

  /// Laser beam width in pixels.
  final double laserWidth;
}

/// One bar: its start, end and the beats in it.
typedef _Bar = ({Duration start, Duration end, List<SongBeat> beats});

final class _Generator {
  _Generator(this.analysis, this.options)
    : profile = _Profile.of(options.intensity),
      random = math.Random(options.seed ?? math.Random().nextInt(1 << 31));

  final SongAnalysis analysis;
  final StoryboardGeneratorOptions options;
  final _Profile profile;
  final math.Random random;
  final List<StoryboardEvent> _events = [];

  /// Times when a laser runs, so corner pulses stay out of them.
  final List<(Duration, Duration)> _laserSpans = [];

  /// Events shorter than this are left out.
  static const _minLength = Duration(milliseconds: 100);

  static const _laserPatterns = [
    LaserComponent.patternSweep,
    LaserComponent.patternFigure8,
    LaserComponent.patternCircle,
    LaserComponent.patternZigzag,
  ];

  List<StoryboardEvent> run() {
    final sections = analysis.sections;
    if (sections.isEmpty || analysis.duration <= Duration.zero) return [];
    final colors = _sectionColors(sections);
    final bars = _bars();

    for (var k = 0; k < sections.length; k++) {
      final section = sections[k];
      final previous = k > 0 ? sections[k - 1] : null;
      final isDrop = analysis.drops.contains(section.start);
      final change = _changeLength(isDrop);
      if (options.colorChanges) {
        _colorTransition(
          section,
          colors[k],
          k > 0 ? colors[k - 1] : null,
          change,
        );
      }
      if (options.intensityChanges) {
        _levelTransitions(section, previous, change);
      }
    }

    if (options.lasers) _lasers(sections, colors, bars);
    for (var k = 0; k < sections.length; k++) {
      final section = sections[k];
      final sectionBars = [
        for (final bar in bars)
          if (bar.start >= section.start && bar.start < section.end) bar,
      ];
      if (options.beatPulses) _pulses(section, colors[k], sectionBars);
      if (options.cornerPulses) _corners(section, colors[k], sectionBars);
    }

    final order = List.generate(_events.length, (i) => i)
      ..sort((a, b) {
        final byStart = _events[a].start.compareTo(_events[b].start);
        return byStart != 0 ? byStart : a.compareTo(b);
      });
    return [for (final i in order) _events[i]];
  }

  //#region Structure

  /// Bars of four beats from each downbeat. The last bar ends a bar length
  /// after its start, inside the song.
  List<_Bar> _bars() {
    final beats = analysis.beats;
    final bars = <_Bar>[];
    final barLength = analysis.beatLength * 4;
    for (var i = 0; i < beats.length; i++) {
      if (!beats[i].isDownbeat) continue;
      final end = i + 4 < beats.length
          ? beats[i + 4].time
          : _clampToSong(beats[i].time + barLength);
      bars.add((
        start: beats[i].time,
        end: end,
        beats: beats.sublist(i, math.min(beats.length, i + 4)),
      ));
    }
    return bars;
  }

  /// How long a section change takes: at once on a drop, else a bar (two
  /// seconds without a beat).
  Duration _changeLength(bool isDrop) {
    if (isDrop) return Duration.zero;
    final bar = analysis.beatLength * 4;
    return bar > Duration.zero ? bar : const Duration(seconds: 2);
  }

  //#endregion

  //#region Section state

  /// A colour per section: quiet ones a muted [baseColor], normal ones its
  /// hue turned a little, intense ones the opposite hue, alternating
  /// between two shades so a second chorus differs from the first.
  List<StoryboardColor> _sectionColors(List<SongSection> sections) {
    final base = _Hsv.of(options.baseColor);
    final direction = random.nextBool() ? 1.0 : -1.0;
    final quiet = base.copyWith(
      saturation: base.saturation * 0.55,
      value: base.value * 0.8,
    );
    final normal = base.turned(30 * direction);
    final intense = [
      base.turned(180 + 20 * direction).vivid(),
      base.turned(180 - 40 * direction).vivid(),
    ];
    var intenseCount = 0;
    return [
      for (final section in sections)
        switch (section.kind) {
          SongSectionKind.quiet => quiet.toColor(),
          SongSectionKind.normal => normal.toColor(),
          SongSectionKind.intense => intense[intenseCount++ % 2].toColor(),
        },
    ];
  }

  void _colorTransition(
    SongSection section,
    StoryboardColor color,
    StoryboardColor? previous,
    Duration change,
  ) {
    _add(section.start, section.end, "visualizerColorTransition", {
      "fromColor": _colorData(previous ?? color),
      "toColor": _colorData(color),
      "duration": _seconds(previous == null ? Duration.zero : change),
    });
  }

  void _levelTransitions(
    SongSection section,
    SongSection? previous,
    Duration change,
  ) {
    final dim = _dimFor(section.kind);
    final level = _visualizerFor(section.kind);
    final length = _seconds(previous == null ? Duration.zero : change);
    _add(section.start, section.end, "backgroundDimTransition", {
      "fromDim": previous == null ? dim : _dimFor(previous.kind),
      "toDim": dim,
      "duration": length,
    });
    _add(section.start, section.end, "visualizerIntensityTransition", {
      "fromIntensity": previous == null ? level : _visualizerFor(previous.kind),
      "toIntensity": level,
      "duration": length,
    });
  }

  int _dimFor(SongSectionKind kind) => switch (kind) {
    SongSectionKind.quiet => profile.dim.quiet,
    SongSectionKind.normal => profile.dim.normal,
    SongSectionKind.intense => profile.dim.intense,
  };

  double _visualizerFor(SongSectionKind kind) => switch (kind) {
    SongSectionKind.quiet => profile.visualizer.quiet,
    SongSectionKind.normal => profile.visualizer.normal,
    SongSectionKind.intense => profile.visualizer.intense,
  };

  //#endregion

  //#region Beat effects

  /// Pulses in phrases of [_Profile.phraseBars] bars, each at the phrase's
  /// own tempo so they stay on the tracked beats.
  void _pulses(SongSection section, StoryboardColor color, List<_Bar> bars) {
    final beatScale = switch (section.kind) {
      SongSectionKind.quiet => null,
      SongSectionKind.normal => profile.normalBeatScale,
      SongSectionKind.intense => profile.intenseBeatScale,
    };
    if (beatScale == null || bars.isEmpty) return;
    final base = section.kind == SongSectionKind.intense ? 0.08 : 0.05;
    final tint = _colorData(color.lerp(StoryboardColor.white, 0.35));
    final size = profile.phraseBars;
    for (var i = 0; i < bars.length; i += size) {
      final phrase = bars.sublist(i, math.min(bars.length, i + size));
      final beats = [for (final bar in phrase) ...bar.beats];
      final start = phrase.first.start;
      final end = _min(phrase.last.end, section.end);
      final bpm = _localBpm(beats, start, end);
      if (bpm == null) continue;
      final strength =
          beats.fold(0.0, (sum, beat) => sum + beat.strength) / beats.length;
      _add(start, end, "pulse", {
        "color": tint,
        "bpm": bpm,
        "intensity": _round(
          base * profile.pulseScale * (0.75 + 0.5 * strength),
          1000,
        ),
        "beatScale": beatScale,
      });
    }
  }

  /// Tempo of [beats], or the analysis tempo for a phrase of one beat.
  double? _localBpm(List<SongBeat> beats, Duration start, Duration end) {
    if (beats.length >= 2) {
      final span = beats.last.time - beats.first.time;
      if (span > Duration.zero) {
        return _round(60 * (beats.length - 1) / _seconds(span), 100);
      }
    }
    return analysis.bpm > 0 && end > start ? analysis.bpm : null;
  }

  /// Corner glows on the downbeats of intense (and, when busy, normal)
  /// sections, alternating diagonals, all four corners on a drop without a
  /// laser. Never while a laser runs.
  void _corners(SongSection section, StoryboardColor color, List<_Bar> bars) {
    final isDrop = analysis.drops.contains(section.start);
    final every = switch (section.kind) {
      SongSectionKind.quiet => 0,
      SongSectionKind.normal => profile.normalCornerEveryBars,
      SongSectionKind.intense => profile.cornerEveryBars,
    };
    final beat = analysis.beatLength > Duration.zero
        ? analysis.beatLength
        : const Duration(milliseconds: 500);
    final glow = _colorData(color);

    if (isDrop) {
      final end = _min(section.start + beat * 2, section.end);
      if (!_inLaser(section.start, end)) {
        _add(section.start, end, "cornerPulseSingle", {
          "color": glow,
          "intensity": _round(0.4 * profile.pulseScale, 1000),
          "pos_topLeft": true,
          "pos_topRight": true,
          "pos_bottomLeft": true,
          "pos_bottomRight": true,
        });
      }
    }
    if (every <= 0) return;
    for (var i = isDrop ? every : 0; i < bars.length; i += every) {
      final bar = bars[i];
      final strength = bar.beats.first.strength;
      if (strength < 0.35) continue;
      final end = _min(bar.start + beat * 1.5, section.end);
      if (_inLaser(bar.start, end)) continue;
      final diagonal = (i ~/ every).isEven;
      _add(bar.start, end, "cornerPulseSingle", {
        "color": glow,
        "intensity": _round((0.1 + 0.15 * strength) * profile.pulseScale, 1000),
        "pos_topLeft": diagonal,
        "pos_topRight": !diagonal,
        "pos_bottomLeft": !diagonal,
        "pos_bottomRight": diagonal,
      });
    }
  }

  //#endregion

  //#region Lasers

  /// Lasers from each drop and, with [_Profile.lasersThroughIntense], on
  /// every other eight bars of intense sections, changing patterns.
  void _lasers(
    List<SongSection> sections,
    List<StoryboardColor> colors,
    List<_Bar> bars,
  ) {
    final barLength = analysis.beatLength > Duration.zero
        ? analysis.beatLength * 4
        : const Duration(seconds: 2);
    var run = 0;
    for (var k = 0; k < sections.length; k++) {
      final section = sections[k];
      if (section.kind != SongSectionKind.intense) continue;
      final isDrop = analysis.drops.contains(section.start);
      final color = colors[k].lerp(StoryboardColor.white, 0.2);
      if (profile.lasersThroughIntense) {
        final chunk = barLength * 8;
        var start = section.start;
        var on = true;
        while (start < section.end) {
          final length = isDrop && start == section.start
              ? barLength * profile.dropLaserBars
              : chunk;
          final end = _min(start + length, section.end);
          if (on) _laser(start, end, color, run++);
          on = !on;
          start = end;
        }
      } else if (isDrop) {
        final end = _min(
          section.start + barLength * profile.dropLaserBars,
          section.end,
        );
        _laser(section.start, end, color, run++);
      }
    }
  }

  void _laser(Duration start, Duration end, StoryboardColor color, int run) {
    if (end - start < analysis.beatLength * 2 || end - start < _minLength) {
      return;
    }
    final pattern = _laserPatterns[random.nextInt(_laserPatterns.length)];
    final mirror = run.isEven
        ? LaserComponent.mirrorLeftRight
        : LaserComponent.mirrorBoth;
    _add(start, end, "laser", {
      "color": _colorData(color),
      "projector": [run.isEven ? 0.2 : 0.3, 1.0],
      "pattern": pattern,
      "center": [0.5, 0.35],
      "size": 0.25,
      "loopBeats": profile.lasersThroughIntense ? 4 : 8,
      if (analysis.bpm > 0) "bpm": analysis.bpm,
      "playback": random.nextBool()
          ? LaserComponent.playbackLoop
          : LaserComponent.playbackPingPong,
      "mirror": mirror,
      "width": profile.laserWidth,
      "glow": 0.7,
      "extend": true,
    });
    _laserSpans.add((start, end));
  }

  bool _inLaser(Duration start, Duration end) =>
      _laserSpans.any((span) => start < span.$2 && end > span.$1);

  //#endregion

  //#region Helpers

  void _add(
    Duration start,
    Duration end,
    String component,
    Map<String, Object?> data,
  ) {
    final from = _toMs(start);
    final to = _toMs(_clampToSong(end));
    if (from < Duration.zero || to - from < _minLength) return;
    _events.add(
      StoryboardEvent(start: from, end: to, component: component, data: data),
    );
  }

  Duration _clampToSong(Duration time) => _min(time, analysis.duration);

  static Duration _min(Duration a, Duration b) => a < b ? a : b;

  static Duration _toMs(Duration time) =>
      Duration(milliseconds: (time.inMicroseconds / 1000).round());

  static double _seconds(Duration time) =>
      _round(time.inMicroseconds / Duration.microsecondsPerSecond, 1000);

  static double _round(double value, int scale) =>
      (value * scale).round() / scale;

  static List<int> _colorData(StoryboardColor color) => [
    color.red.round().clamp(0, 255),
    color.green.round().clamp(0, 255),
    color.blue.round().clamp(0, 255),
    255,
  ];

  //#endregion
}

/// A colour as hue (degrees), saturation and value (0-1).
final class _Hsv {
  const _Hsv(this.hue, this.saturation, this.value);

  factory _Hsv.of(StoryboardColor color) {
    final r = color.red / 255;
    final g = color.green / 255;
    final b = color.blue / 255;
    final top = math.max(r, math.max(g, b));
    final bottom = math.min(r, math.min(g, b));
    final range = top - bottom;
    var hue = 0.0;
    if (range > 0) {
      if (top == r) {
        hue = 60 * (((g - b) / range) % 6);
      } else if (top == g) {
        hue = 60 * ((b - r) / range + 2);
      } else {
        hue = 60 * ((r - g) / range + 4);
      }
    }
    return _Hsv(hue, top == 0 ? 0 : range / top, top);
  }

  final double hue;
  final double saturation;
  final double value;

  _Hsv copyWith({double? saturation, double? value}) =>
      _Hsv(hue, saturation ?? this.saturation, value ?? this.value);

  /// This colour with its hue turned by [degrees].
  _Hsv turned(double degrees) => _Hsv((hue + degrees) % 360, saturation, value);

  /// This hue at a strong saturation and full brightness.
  _Hsv vivid() => _Hsv(hue, math.max(saturation, 0.8), 1);

  StoryboardColor toColor() {
    final c = value * saturation;
    final x = c * (1 - ((hue / 60) % 2 - 1).abs());
    final m = value - c;
    final (r, g, b) = switch (hue ~/ 60) {
      0 => (c, x, 0.0),
      1 => (x, c, 0.0),
      2 => (0.0, c, x),
      3 => (0.0, x, c),
      4 => (x, 0.0, c),
      _ => (c, 0.0, x),
    };
    return StoryboardColor((r + m) * 255, (g + m) * 255, (b + m) * 255);
  }
}
