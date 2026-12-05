import "package:flutter/foundation.dart";

import "subtitle_parsing.dart";
import "subtitle_track.dart";

/// The subtitles being edited, as plain immutable data (Toxen3
/// `EditorCue` / `EditorStyleEvent` lists).
///
/// Every edit makes a new draft, so the editor's undo history is a list of
/// drafts and comparing two of them says whether anything changed. Cue text
/// holds real line feeds where a [SubtitleTrack] holds `<br />`.
@immutable
final class SubtitleDraft {
  /// Creates a draft. [cues] and [styleEvents] must be sorted
  /// ([sortedCues], [sortedStyleEvents]).
  const SubtitleDraft({
    this.cues = const [],
    this.styleEvents = const [],
    this.globalStyle = const SubtitleStyle(),
  });

  /// Turns [track] into a draft, numbering its cues and then its style events
  /// from 1.
  factory SubtitleDraft.fromTrack(SubtitleTrack track) {
    var uid = 1;
    final cues = [
      for (final cue in track.cues)
        DraftCue(
          uid: uid++,
          start: cue.start,
          end: cue.end,
          text: cue.text.replaceAll(subtitleLineBreak, "\n"),
          style: cue.style,
        ),
    ];
    final events = [
      for (final event in track.styleEvents)
        DraftStyleEvent(
          uid: uid++,
          time: event.time,
          style: event.style,
          reset: event.reset,
        ),
    ];
    return SubtitleDraft(
      cues: sortedCues(cues),
      styleEvents: sortedStyleEvents(events),
      globalStyle: track.globalStyle,
    );
  }

  /// Cues sorted by start, then end.
  final List<DraftCue> cues;

  /// TST style changes sorted by time.
  final List<DraftStyleEvent> styleEvents;

  /// The file-wide style (TST).
  final SubtitleStyle globalStyle;

  /// The uid for the next new cue or style change.
  int get nextUid {
    var highest = 0;
    for (final cue in cues) {
      if (cue.uid > highest) highest = cue.uid;
    }
    for (final event in styleEvents) {
      if (event.uid > highest) highest = event.uid;
    }
    return highest + 1;
  }

  /// Whether any style is set: the file-wide one, a style change or a cue's.
  bool get hasStyling =>
      !globalStyle.isEmpty ||
      styleEvents.isNotEmpty ||
      cues.any((cue) => !cue.style.isEmpty);

  /// The cue with [uid], or null.
  DraftCue? cueOf(int uid) {
    for (final cue in cues) {
      if (cue.uid == uid) return cue;
    }
    return null;
  }

  /// The style change with [uid], or null.
  DraftStyleEvent? styleEventOf(int uid) {
    for (final event in styleEvents) {
      if (event.uid == uid) return event;
    }
    return null;
  }

  /// The first cue showing at [position], or null.
  DraftCue? cueAt(Duration position) {
    for (final cue in cues) {
      if (cue.start <= position && cue.end > position) return cue;
    }
    return null;
  }

  /// The uids of cues whose time range overlaps another cue's. Only one cue
  /// shows at a time, so these are mistakes.
  Set<int> get overlappingUids {
    final overlapping = <int>{};
    var latestEnd = Duration.zero;
    int? latestEndUid;
    for (final cue in cues) {
      final earlier = latestEndUid;
      if (earlier != null && cue.start < latestEnd) {
        overlapping
          ..add(cue.uid)
          ..add(earlier);
      }
      if (earlier == null || cue.end > latestEnd) {
        latestEnd = cue.end;
        latestEndUid = cue.uid;
      }
    }
    return overlapping;
  }

  /// This draft with the given parts replaced; lists are sorted.
  SubtitleDraft copyWith({
    List<DraftCue>? cues,
    List<DraftStyleEvent>? styleEvents,
    SubtitleStyle? globalStyle,
  }) {
    return SubtitleDraft(
      cues: cues == null ? this.cues : sortedCues(cues),
      styleEvents: styleEvents == null
          ? this.styleEvents
          : sortedStyleEvents(styleEvents),
      globalStyle: globalStyle ?? this.globalStyle,
    );
  }

  /// The draft as a track in [format], numbered and ready for
  /// `writeSubtitles` or the live preview. Line feeds become `<br />`.
  SubtitleTrack toTrack(SubtitleFormat format) {
    return SubtitleTrack(
      format: format,
      cues: [
        for (final cue in cues)
          SubtitleCue(
            start: cue.start,
            end: cue.end,
            text: cue.text.replaceAll("\n", subtitleLineBreakTag),
            style: cue.style,
          ),
      ],
      globalStyle: globalStyle,
      styleEvents: [
        for (final event in styleEvents)
          SubtitleStyleEvent(
            time: event.time,
            style: event.style,
            reset: event.reset,
          ),
      ],
    );
  }

  /// Sentences saying what saving as [format] loses (`SUB-14`), empty when
  /// nothing is lost.
  List<String> warningsFor(SubtitleFormat format) {
    return [
      if (format != SubtitleFormat.tst && hasStyling)
        "The .${format.extension} format cannot store styling options. All "
            "styling will be dropped from the saved file.",
      if (format == SubtitleFormat.lrc)
        "The .lrc format only stores start times. End times are approximated "
            "when the file is loaded again.",
    ];
  }

  /// Cues ordered by start, then end, then uid.
  static List<DraftCue> sortedCues(List<DraftCue> cues) {
    return [...cues]..sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      final byEnd = a.end.compareTo(b.end);
      return byEnd != 0 ? byEnd : a.uid.compareTo(b.uid);
    });
  }

  /// Style changes ordered by time, then uid.
  static List<DraftStyleEvent> sortedStyleEvents(List<DraftStyleEvent> events) {
    return [...events]..sort((a, b) {
      final byTime = a.time.compareTo(b.time);
      return byTime != 0 ? byTime : a.uid.compareTo(b.uid);
    });
  }

  @override
  bool operator ==(Object other) =>
      other is SubtitleDraft &&
      other.globalStyle == globalStyle &&
      listEquals(other.cues, cues) &&
      listEquals(other.styleEvents, styleEvents);

  @override
  int get hashCode => Object.hash(
    globalStyle,
    Object.hashAll(cues),
    Object.hashAll(styleEvents),
  );
}

/// One cue of a [SubtitleDraft].
@immutable
final class DraftCue {
  /// Creates a cue.
  const DraftCue({
    required this.uid,
    required this.start,
    required this.end,
    required this.text,
    this.style = const SubtitleStyle(),
  });

  /// Identifies the cue while it moves; not saved.
  final int uid;

  /// When it appears.
  final Duration start;

  /// When it disappears.
  final Duration end;

  /// Text, lines separated by `\n`.
  final String text;

  /// Options of this cue only.
  final SubtitleStyle style;

  /// How long it shows.
  Duration get length => end - start;

  /// This cue with the given parts replaced.
  DraftCue copyWith({
    Duration? start,
    Duration? end,
    String? text,
    SubtitleStyle? style,
  }) {
    return DraftCue(
      uid: uid,
      start: start ?? this.start,
      end: end ?? this.end,
      text: text ?? this.text,
      style: style ?? this.style,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DraftCue &&
      other.uid == uid &&
      other.start == start &&
      other.end == end &&
      other.text == text &&
      other.style == style;

  @override
  int get hashCode => Object.hash(uid, start, end, text, style);
}

/// One TST style change of a [SubtitleDraft].
@immutable
final class DraftStyleEvent {
  /// Creates a style change.
  const DraftStyleEvent({
    required this.uid,
    required this.time,
    this.style = const SubtitleStyle(),
    this.reset = false,
  });

  /// Identifies the change while it moves; not saved.
  final int uid;

  /// From when it applies.
  final Duration time;

  /// The options it sets.
  final SubtitleStyle style;

  /// Whether earlier style changes are dropped first (`@reset`).
  final bool reset;

  /// This style change with the given parts replaced.
  DraftStyleEvent copyWith({
    Duration? time,
    SubtitleStyle? style,
    bool? reset,
  }) {
    return DraftStyleEvent(
      uid: uid,
      time: time ?? this.time,
      style: style ?? this.style,
      reset: reset ?? this.reset,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DraftStyleEvent &&
      other.uid == uid &&
      other.time == time &&
      other.style == style &&
      other.reset == reset;

  @override
  int get hashCode => Object.hash(uid, time, style, reset);
}
