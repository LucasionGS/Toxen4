import "dart:math" as math;

import "onset_envelope.dart";
import "song_analysis.dart";

/// The sections and drops [findSections] found.
typedef SectionScan = ({List<SongSection> sections, List<Duration> drops});

/// Splits a song into sections of about the same energy and finds its drops.
///
/// The song is cut into blocks: bars of four [beats] (in seconds) starting
/// at [downbeatPhase], or two-second blocks where there are no beats. Each
/// block gets an energy from its loudness relative to the song's loud parts
/// and from how busy its onsets are. Sections start where the mean energy
/// of the next four blocks differs clearly from the four before, are at
/// least [minBlocks] blocks long, and start on the beat where the loudness
/// changes most. A drop is a section start where a quiet or normal part
/// jumps to an intense one.
SectionScan findSections(
  OnsetEnvelope envelope, {
  required List<double> beats,
  required int downbeatPhase,
  required double durationSeconds,
  int minBlocks = 4,
}) {
  final edges = _blockEdges(beats, downbeatPhase, durationSeconds);
  final blocks = edges.length - 1;
  if (blocks < 1) return (sections: const [], drops: const []);

  final levels = <double>[];
  final busyness = <double>[];
  for (var b = 0; b < blocks; b++) {
    final from = envelope.frameAt(edges[b]);
    final to = math.max(from + 1, envelope.frameAt(edges[b + 1]));
    var power = 0.0;
    var flux = 0.0;
    for (var i = from; i < to && i < envelope.length; i++) {
      power += envelope.power[i];
      flux += envelope.flux[i];
    }
    levels.add(_db(power / (to - from)));
    busyness.add(flux / (to - from));
  }

  final loudest = _percentile(levels, 0.95);
  if (loudest < silenceDb) {
    return (
      sections: [
        SongSection(
          start: Duration.zero,
          end: _duration(durationSeconds),
          energy: 0,
          kind: SongSectionKind.quiet,
        ),
      ],
      drops: const [],
    );
  }
  final busiest = math.max(_percentile(busyness, 0.95), 1e-9);
  final energy = [
    for (var b = 0; b < blocks; b++)
      0.75 * (1 + (levels[b] - loudest) / dynamicRangeDb).clamp(0.0, 1.0) +
          0.25 * (busyness[b] / busiest).clamp(0.0, 1.0),
  ];
  final smooth = _median3(energy);

  final cuts = _changePoints(smooth);
  var segments = _segments(cuts, blocks);
  final shortest = blocks < minBlocks * 2
      ? math.max(1, blocks ~/ 2)
      : minBlocks;
  segments = _mergeShort(segments, energy, shortest);
  segments = _mergeSimilar(segments, energy);

  final means = [for (final s in segments) _mean(energy, s.from, s.to)];
  final kinds = _kinds(means);

  final starts = <double>[0];
  for (var k = 1; k < segments.length; k++) {
    final rising = means[k] > means[k - 1];
    starts.add(
      _snapToBeat(
        edges[segments[k].from],
        beats,
        envelope,
        rising: rising,
        after: starts.last,
        before: edges[segments[k].to],
      ),
    );
  }

  final sections = <SongSection>[];
  for (var k = 0; k < segments.length; k++) {
    sections.add(
      SongSection(
        start: _duration(starts[k]),
        end: _duration(
          k + 1 < segments.length ? starts[k + 1] : durationSeconds,
        ),
        energy: means[k],
        kind: kinds[k],
      ),
    );
  }
  final drops = <Duration>[
    for (var k = 1; k < sections.length; k++)
      if (kinds[k] == SongSectionKind.intense &&
          kinds[k - 1] != SongSectionKind.intense &&
          means[k] - means[k - 1] >= dropJump)
        sections[k].start,
  ];
  return (sections: sections, drops: drops);
}

/// Blocks quieter than this (in dB of full scale) are silence.
const silenceDb = -70.0;

/// How far below the song's loud level a block's energy reaches zero, in
/// dB.
const dynamicRangeDb = 18.0;

/// The smallest energy difference between neighbouring blocks that starts
/// a new section.
const sectionChange = 0.12;

/// The smallest energy rise into an intense section that counts as a drop.
const dropJump = 0.3;

typedef _Segment = ({int from, int to});

/// Block edges in seconds: bar lines where there are beats, two-second
/// steps before the first and after the last, merging slivers.
List<double> _blockEdges(
  List<double> beats,
  int downbeatPhase,
  double duration,
) {
  if (!(duration > 0)) return const [];
  final bars = <double>[
    for (var i = downbeatPhase; i < beats.length; i += 4) beats[i],
  ];
  if (bars.length < 2) {
    final count = math.max(1, (duration / 2).round());
    return [for (var i = 0; i <= count; i++) duration * i / count];
  }
  final bar = (bars.last - bars.first) / (bars.length - 1);
  final lead = <double>[
    for (var t = bars.first - bar; t > bar / 2; t -= bar) t,
  ];
  final edges = <double>[0, ...lead.reversed];
  void add(double t) {
    if (t < duration - bar / 2 && t - edges.last > bar / 2) edges.add(t);
  }

  bars.forEach(add);
  for (var t = bars.last + bar; t < duration - bar / 2; t += bar) {
    add(t);
  }
  edges.add(duration);
  return edges;
}

/// Block indices where a new section starts.
List<int> _changePoints(List<double> energy) {
  const width = 4;
  final n = energy.length;
  final novelty = List<double>.filled(n, 0);
  for (var b = 1; b < n; b++) {
    final left = _mean(energy, math.max(0, b - width), b);
    final right = _mean(energy, b, math.min(n, b + width));
    novelty[b] = (right - left).abs();
  }
  final cuts = <int>[];
  for (var b = 1; b < n; b++) {
    if (novelty[b] < sectionChange) continue;
    var isPeak = true;
    for (var j = b - 2; j <= b + 2; j++) {
      if (j < 1 || j >= n || j == b) continue;
      if (novelty[j] > novelty[b] || (j < b && novelty[j] == novelty[b])) {
        isPeak = false;
      }
    }
    if (isPeak) cuts.add(b);
  }
  return cuts;
}

List<_Segment> _segments(List<int> cuts, int blocks) {
  final segments = <_Segment>[];
  var from = 0;
  for (final cut in cuts) {
    segments.add((from: from, to: cut));
    from = cut;
  }
  segments.add((from: from, to: blocks));
  return segments;
}

/// Merges segments shorter than [shortest] blocks into the neighbour of
/// the nearest energy, shortest first.
List<_Segment> _mergeShort(
  List<_Segment> segments,
  List<double> energy,
  int shortest,
) {
  final out = List.of(segments);
  while (out.length > 1) {
    var index = -1;
    for (var k = 0; k < out.length; k++) {
      final length = out[k].to - out[k].from;
      if (length >= shortest) continue;
      if (index < 0 || length < out[index].to - out[index].from) index = k;
    }
    if (index < 0) break;
    final own = _mean(energy, out[index].from, out[index].to);
    final int other;
    if (index == 0) {
      other = 1;
    } else if (index == out.length - 1) {
      other = index - 1;
    } else {
      final left = out[index - 1];
      final right = out[index + 1];
      final toLeft = (_mean(energy, left.from, left.to) - own).abs();
      final toRight = (_mean(energy, right.from, right.to) - own).abs();
      other = toLeft <= toRight ? index - 1 : index + 1;
    }
    final first = math.min(index, other);
    out[first] = (from: out[first].from, to: out[first + 1].to);
    out.removeAt(first + 1);
  }
  return out;
}

/// Joins neighbouring segments whose mean energies are nearly the same.
List<_Segment> _mergeSimilar(List<_Segment> segments, List<double> energy) {
  final out = List.of(segments);
  var k = 1;
  while (k < out.length) {
    final left = _mean(energy, out[k - 1].from, out[k - 1].to);
    final right = _mean(energy, out[k].from, out[k].to);
    if ((left - right).abs() < sectionChange * 0.66) {
      out[k - 1] = (from: out[k - 1].from, to: out[k].to);
      out.removeAt(k);
    } else {
      k++;
    }
  }
  return out;
}

/// The kind of each section from its mean energy: intense near the loudest
/// section, quiet well below it (or below 0.45 in any case), normal in
/// between. A song without clear loud and quiet parts is normal throughout.
List<SongSectionKind> _kinds(List<double> means) {
  final top = means.reduce(math.max);
  final bottom = means.reduce(math.min);
  if (top - bottom < 0.2) {
    return [for (final _ in means) SongSectionKind.normal];
  }
  final intense = math.max(0.75, top - 0.12);
  final quiet = math.max(0.45, top - 0.45);
  return [
    for (final mean in means)
      if (mean >= intense)
        SongSectionKind.intense
      else if (mean <= quiet)
        SongSectionKind.quiet
      else
        SongSectionKind.normal,
  ];
}

/// The beat near [time] where the loudness rises most ([rising]) or falls
/// most, kept between [after] and [before]. [time] itself without beats.
double _snapToBeat(
  double time,
  List<double> beats,
  OnsetEnvelope envelope, {
  required bool rising,
  required double after,
  required double before,
}) {
  if (beats.length < 5) return time;
  var nearest = 0;
  for (var i = 1; i < beats.length; i++) {
    if ((beats[i] - time).abs() < (beats[nearest] - time).abs()) nearest = i;
  }
  final interval = (beats.last - beats.first) / (beats.length - 1);
  if ((beats[nearest] - time).abs() > 2 * interval) return time;

  double level(double from, double to) {
    final a = envelope.frameAt(from);
    final b = math.max(a + 1, envelope.frameAt(to));
    var sum = 0.0;
    for (var i = a; i < b && i < envelope.length; i++) {
      sum += envelope.power[i];
    }
    return _db(sum / (b - a));
  }

  var best = time;
  var bestStep = double.negativeInfinity;
  for (var i = nearest - 3; i <= nearest + 3; i++) {
    final t = i < 0
        ? beats.first + i * interval
        : i >= beats.length
        ? beats.last + (i - beats.length + 1) * interval
        : beats[i];
    if (t <= after || t >= before) continue;
    final step = level(t, t + 2 * interval) - level(t - 2 * interval, t);
    final signed = rising ? step : -step;
    if (signed > bestStep) {
      bestStep = signed;
      best = t;
    }
  }
  return best;
}

List<double> _median3(List<double> values) {
  if (values.length < 3) return List.of(values);
  return [
    for (var i = 0; i < values.length; i++)
      if (i == 0 || i == values.length - 1)
        values[i]
      else
        ([values[i - 1], values[i], values[i + 1]]..sort())[1],
  ];
}

double _mean(List<double> values, int from, int to) {
  if (to <= from) return 0;
  var sum = 0.0;
  for (var i = from; i < to; i++) {
    sum += values[i];
  }
  return sum / (to - from);
}

double _percentile(List<double> values, double fraction) {
  final sorted = List.of(values)..sort();
  return sorted[((sorted.length - 1) * fraction).round()];
}

double _db(double power) => 10 * math.log(power + 1e-12) / math.ln10;

Duration _duration(double seconds) =>
    Duration(microseconds: (seconds * 1000000).round());
