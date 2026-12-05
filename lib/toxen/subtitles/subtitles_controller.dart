import "dart:async";

import "package:flutter/foundation.dart";

import "../music_player_controller.dart";
import "../song.dart";
import "subtitle_parse_exception.dart";
import "subtitle_track.dart";

/// The subtitles of the playing song and the cue showing now (Toxen3
/// `SubtitlesController.ts`, `SUB-05`, `SUB-06`).
///
/// Loads `song.paths.subtitles` through `song.storage` when
/// [MusicPlayerController.events] reports a started song, and clears on
/// a song without subtitles. The background scene calls [tick] once per
/// frame; [current] changes only when the cue does, so the overlay rebuilds
/// rarely. Never shows UI: failures go out on [events] as sentences.
class SubtitlesController extends ChangeNotifier {
  /// Creates the controller for [player]. Call [init] once.
  SubtitlesController(this.player);

  /// The player whose songs this follows.
  final MusicPlayerController player;

  /// Typed events.
  final events = SubtitlesEvents._();

  /// The cue on screen, or null. Already offset by the song's
  /// `subtitleDelay`.
  final current = ValueNotifier<SubtitleCue?>(null);

  SubtitleTrack? _track;
  Song? _song;
  SubtitleStyle _currentStyle = const SubtitleStyle();
  StreamSubscription<Song>? _startedSubscription;

  /// Increased by every load; a load that was superseded while reading the
  /// file is dropped.
  int _loadToken = 0;

  /// The loaded track, or null.
  SubtitleTrack? get track => _track;

  /// The song the track belongs to, or null.
  Song? get song => _song;

  /// The style of the cue that showed last, with the TST resolution applied
  /// (`SUB-04`). It is set before [current] changes, and kept while no cue
  /// shows, as Toxen3 keeps the last vertical position.
  SubtitleStyle get currentStyle => _currentStyle;

  /// How much later the subtitles show than the file says, from the song's
  /// `subtitleDelay`; negative shows them earlier (`ED-14`). Read on every
  /// [tick], so editing it takes effect at once.
  Duration get delay => _song?.settings.subtitleDelay ?? Duration.zero;

  /// Starts following [player].
  void init() {
    if (_startedSubscription != null) return;
    _startedSubscription = player.events.started.listen(_load);
    final playing = player.current;
    if (playing != null) unawaited(_load(playing));
  }

  /// Replaces the track, for the subtitle editor's live preview (Phase 7)
  /// and tests.
  void setTrack(SubtitleTrack? track) {
    _track = track;
    _currentStyle = const SubtitleStyle();
    current.value = null;
    notifyListeners();
  }

  /// Updates [current] for [position] (binary search, `subtitleDelay`
  /// applied first).
  void tick(Duration position) {
    final track = _track;
    if (track == null) return;
    final cue = track.cueAt(position, delay: delay);
    if (identical(cue, current.value)) return;
    if (cue != null) _currentStyle = track.styleOf(cue);
    current.value = cue;
  }

  /// Reloads the current song's subtitles (after editing the song).
  Future<void> reload() async {
    final song = _song ?? player.current;
    if (song == null) return;
    await _load(song);
  }

  Future<void> _load(Song song) async {
    final token = ++_loadToken;
    _song = song;
    final path = song.paths.subtitles;
    if (path == null) {
      setTrack(null);
      return;
    }

    final format = SubtitleFormat.fromPath(path);
    if (format == null) {
      events._error.add(
        "The subtitle file \"$path\" isn't supported. Use an .srt, .vtt, "
        ".lrc or .tst file.",
      );
      setTrack(null);
      return;
    }

    String? text;
    try {
      text = await song.storage?.readText(song, path);
    } on Object catch (error) {
      debugPrint("Reading the subtitles \"$path\" failed: $error");
    }
    if (token != _loadToken) return;
    if (text == null) {
      events._error.add("Failed to load subtitles.");
      setTrack(null);
      return;
    }

    try {
      final track = parseSubtitles(text, format);
      for (final warning in track.warnings) {
        events._error.add("$path: $warning");
      }
      setTrack(track);
    } on SubtitleParseException catch (error) {
      final line = error.line;
      events._error.add(
        line == null
            ? "$path: ${error.message}"
            : "$path, line $line: ${error.message}",
      );
      setTrack(null);
    } on Object catch (error) {
      debugPrint("Parsing the subtitles \"$path\" failed: $error");
      events._error.add("$path: The subtitles couldn't be read.");
      setTrack(null);
    }
  }

  @override
  void dispose() {
    _loadToken++;
    _startedSubscription?.cancel();
    events._close();
    current.dispose();
    super.dispose();
  }
}

/// Typed events of [SubtitlesController].
final class SubtitlesEvents {
  SubtitlesEvents._();

  // Load problem
  final _error = StreamController<String>.broadcast();

  /// A sentence for the user: the file couldn't be read or has no usable
  /// cue, or the parser skipped something. The UI shows it.
  Stream<String> get error => _error.stream;

  void _close() {
    _error.close();
  }
}
