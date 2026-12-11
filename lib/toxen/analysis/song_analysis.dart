import "../toxen_exception.dart";

/// What the audio analysis found in a song: its tempo and beats, its loud
/// and quiet sections and its drops.
///
/// Made by `analyzePcm` (pure, from PCM) or `SongAnalyzer.analyze` (from a
/// song's media file), and read by `generateStoryboardEvents`. Immutable.
final class SongAnalysis {
  /// Creates an analysis. [beats] and [sections] must be sorted by time.
  const SongAnalysis({
    required this.duration,
    required this.bpm,
    required this.gridOffset,
    required this.beats,
    required this.sections,
    required this.drops,
  });

  /// Parses what [toJson] wrote.
  ///
  /// Throws a [SongAnalysisException] when [json] isn't a saved analysis of
  /// this [formatVersion] or older.
  factory SongAnalysis.fromJson(Map<String, Object?> json) {
    try {
      final version = json["formatVersion"];
      if (version is! num || version > formatVersion) {
        throw const FormatException("Unknown format version.");
      }
      final times = _list(json["beats"]);
      final strengths = _list(json["beatStrengths"]);
      if (strengths.length != times.length) {
        throw const FormatException("Every beat needs a strength.");
      }
      final downbeatPhase = (json["downbeatPhase"] as num?)?.toInt() ?? 0;
      return SongAnalysis(
        duration: _ms(json["durationMs"]),
        bpm: (json["bpm"] as num).toDouble(),
        gridOffset: _ms(json["gridOffsetMs"]),
        beats: [
          for (var i = 0; i < times.length; i++)
            SongBeat(
              time: _ms(times[i]),
              strength: (strengths[i] as num).toDouble(),
              isDownbeat: i % 4 == downbeatPhase,
            ),
        ],
        sections: [
          for (final section in _list(json["sections"]))
            SongSection.fromJson(section as Map<String, Object?>),
        ],
        drops: [for (final drop in _list(json["dropsMs"])) _ms(drop)],
      );
    } on Object catch (error) {
      if (error is SongAnalysisException) rethrow;
      throw SongAnalysisException(
        "The saved song analysis can't be read. Analyse the song again.",
        cause: error,
      );
    }
  }

  /// Version of the JSON this build writes.
  static const formatVersion = 1;

  /// Length of the analysed audio.
  final Duration duration;

  /// Tempo in beats per minute, or 0 when the song has no steady beat.
  final double bpm;

  /// Where the first bar starts on a grid of constant [bpm], between zero
  /// and one bar. The value for `Storyboard.bpmOffset` and the editor's
  /// beat grid.
  final Duration gridOffset;

  /// The beats as tracked, which follow small tempo changes that the
  /// constant [bpm] grid doesn't.
  final List<SongBeat> beats;

  /// Consecutive sections covering the whole song, from zero to [duration].
  final List<SongSection> sections;

  /// Times where a quiet or normal part jumps to an intense one, each the
  /// start of a section.
  final List<Duration> drops;

  /// Length of one beat at [bpm], or [Duration.zero] when [bpm] is 0.
  Duration get beatLength => bpm > 0
      ? Duration(microseconds: (60000000 / bpm).round())
      : Duration.zero;

  /// The section playing at [time], or null past the end.
  SongSection? sectionAt(Duration time) {
    for (final section in sections) {
      if (time >= section.start && time < section.end) return section;
    }
    return null;
  }

  /// The analysis as JSON, beat times and strengths in two parallel lists.
  Map<String, Object?> toJson() {
    final phase = beats.indexWhere((beat) => beat.isDownbeat);
    return {
      "formatVersion": formatVersion,
      "durationMs": duration.inMilliseconds,
      "bpm": bpm,
      "gridOffsetMs": gridOffset.inMilliseconds,
      "downbeatPhase": phase < 0 ? 0 : phase % 4,
      "beats": [for (final beat in beats) beat.time.inMilliseconds],
      "beatStrengths": [
        for (final beat in beats) (beat.strength * 1000).round() / 1000,
      ],
      "sections": [for (final section in sections) section.toJson()],
      "dropsMs": [for (final drop in drops) drop.inMilliseconds],
    };
  }

  static List<Object?> _list(Object? value) =>
      value == null ? const [] : value as List<Object?>;

  static Duration _ms(Object? value) =>
      Duration(microseconds: ((value as num) * 1000).round());
}

/// One beat of a [SongAnalysis].
final class SongBeat {
  /// Creates a beat.
  const SongBeat({
    required this.time,
    required this.strength,
    this.isDownbeat = false,
  });

  final Duration time;

  /// How strongly the beat is played, from 0 (barely there) to 1 (one of
  /// the song's strongest).
  final double strength;

  /// Whether the beat starts a bar of four. A guess from where the bass
  /// hits and the loudness changes fall.
  final bool isDownbeat;
}

/// A stretch of a song with about the same energy.
final class SongSection {
  /// Creates a section.
  const SongSection({
    required this.start,
    required this.end,
    required this.energy,
    required this.kind,
  });

  /// Parses what [toJson] wrote.
  factory SongSection.fromJson(Map<String, Object?> json) {
    return SongSection(
      start: Duration(milliseconds: (json["startMs"] as num).round()),
      end: Duration(milliseconds: (json["endMs"] as num).round()),
      energy: (json["energy"] as num).toDouble(),
      kind: SongSectionKind.fromJson(json["kind"] as String),
    );
  }

  final Duration start;
  final Duration end;

  /// Loudness and activity from 0 (silent) to 1 (the song's loudest), from
  /// the section's level relative to the song's loud parts and how busy its
  /// onsets are.
  final double energy;

  final SongSectionKind kind;

  /// The section's length.
  Duration get length => end - start;

  /// The section as JSON.
  Map<String, Object?> toJson() => {
    "startMs": start.inMilliseconds,
    "endMs": end.inMilliseconds,
    "energy": (energy * 1000).round() / 1000,
    "kind": kind.json,
  };
}

/// How a [SongSection] feels next to the rest of the song.
enum SongSectionKind {
  /// Much quieter than the song's loud parts: an intro, a break, an outro.
  quiet("quiet"),

  /// The song's middle level: a verse.
  normal("normal"),

  /// Near the song's loudest: a chorus or the part after a drop.
  intense("intense");

  const SongSectionKind(this.json);

  /// The value written to JSON.
  final String json;

  /// The kind written as [json], or [normal] for an unknown value.
  static SongSectionKind fromJson(String value) => values.firstWhere(
    (kind) => kind.json == value,
    orElse: () => SongSectionKind.normal,
  );
}

/// A song couldn't be analysed. [message] says why and what to do.
class SongAnalysisException extends ToxenException {
  /// Creates an exception with a user-facing [message].
  const SongAnalysisException(super.message, {super.cause});
}

/// The analysis was stopped by its cancel token. Not a failure: show
/// nothing, or "Cancelled".
class SongAnalysisCancelled extends SongAnalysisException {
  /// Creates the exception.
  const SongAnalysisCancelled() : super("Cancelled.");
}
