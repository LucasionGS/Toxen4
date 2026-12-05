import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/settings.dart";
import "../../toxen/subtitles/subtitle_markup.dart";
import "../../toxen/subtitles/subtitle_track.dart";
import "../shell/toxen_scope.dart";

/// The lyrics mode of the Now playing screen: every cue of the song's
/// subtitles as a line, the one that has started last in white and the others
/// dimmed, kept near the middle of the view as the song plays. Tapping a line
/// seeks to it. A song without subtitles shows "No lyrics".
///
/// Scrolling it by hand stops it following for [followPause], so a reader
/// isn't pulled away mid-line. Reads the player and the subtitles from
/// `ToxenScope.of(context)`.
class NowPlayingLyrics extends StatefulWidget {
  /// Creates the lyrics view, filling its parent.
  const NowPlayingLyrics({super.key});

  /// How long the view leaves the reader alone after they scrolled it.
  static const followPause = Duration(seconds: 3);

  @override
  State<NowPlayingLyrics> createState() => _NowPlayingLyricsState();
}

class _NowPlayingLyricsState extends State<NowPlayingLyrics> {
  final _scroll = ScrollController();
  final _active = ValueNotifier<int>(-1);
  ToxenServices? _services;
  SubtitleTrack? _track;
  List<GlobalKey> _keys = const [];
  List<String> _lines = const [];
  DateTime _lastUserScroll = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = ToxenScope.of(context);
    if (identical(services, _services)) return;
    _unsubscribe();
    _services = services;
    services.player.position.addListener(_onPosition);
    services.player.addListener(_onPosition);
    services.subtitles.addListener(_onPosition);
    _syncTrack();
    _syncActive();
  }

  void _unsubscribe() {
    final services = _services;
    if (services == null) return;
    services.player.position.removeListener(_onPosition);
    services.player.removeListener(_onPosition);
    services.subtitles.removeListener(_onPosition);
  }

  @override
  void dispose() {
    _unsubscribe();
    _active.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // The track loads a moment after the song starts, so it is looked at on
  // every tick as well as when the song changes
  void _onPosition() {
    if (_syncTrack() && mounted) setState(() {});
    _syncActive();
  }

  // Returns whether the track changed
  bool _syncTrack() {
    final track = _services?.subtitles.track;
    if (identical(track, _track)) return false;
    _track = track;
    final cues = track?.cues ?? const <SubtitleCue>[];
    _keys = [for (final _ in cues) GlobalKey()];
    _lines = [for (final cue in cues) _plainText(cue)];
    _active.value = -1;
    return true;
  }

  void _syncActive() {
    final services = _services;
    final track = _track;
    if (services == null || track == null) return;
    final index = _indexAt(
      track,
      services.player.position.value - services.subtitles.delay,
    );
    if (index == _active.value) return;
    _active.value = index;
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow(index));
  }

  // The last cue that has started, kept until the next one starts so the
  // line stays lit through the gap
  static int _indexAt(SubtitleTrack track, Duration time) {
    var low = 0;
    var high = track.cues.length - 1;
    var found = -1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      if (track.cues[middle].start <= time) {
        found = middle;
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return found;
  }

  static String _plainText(SubtitleCue cue) {
    final text = parseSubtitleMarkup(cue.text).map((run) => run.text).join();
    return text.replaceAll(RegExp(r"\s*\n\s*"), "\n").trim();
  }

  void _follow(int index) {
    if (!mounted || index < 0 || index >= _keys.length) return;
    final sinceScroll = DateTime.now().difference(_lastUserScroll);
    if (sinceScroll < NowPlayingLyrics.followPause) return;
    final context = _keys[index].currentContext;
    if (context == null) return;
    final animate = !Settings.get(SettingKeys.lowPerformanceMode);
    Scrollable.ensureVisible(
      context,
      alignment: 0.4,
      duration: animate ? const Duration(milliseconds: 450) : Duration.zero,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    if (_lines.isEmpty) {
      return Center(
        child: Text(
          "No lyrics",
          style: text.copyWith(fontSize: 16, color: colors.textMuted),
        ),
      );
    }
    final animate = !Settings.get(SettingKeys.lowPerformanceMode);
    final player = ToxenScope.of(context).player;
    final subtitles = ToxenScope.of(context).subtitles;
    return LayoutBuilder(
      builder: (context, constraints) =>
          NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is UserScrollNotification) {
                _lastUserScroll = DateTime.now();
              } else if (notification is ScrollUpdateNotification &&
                  notification.dragDetails != null) {
                _lastUserScroll = DateTime.now();
              }
              return false;
            },
            child: ValueListenableBuilder<int>(
              valueListenable: _active,
              builder: (context, active, _) => SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: constraints.maxHeight * 0.4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < _lines.length; i++)
                      GestureDetector(
                        key: _keys[i],
                        behavior: HitTestBehavior.opaque,
                        onTap: () => player.seek(
                          _track!.cues[i].start + subtitles.delay,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: AnimatedDefaultTextStyle(
                            duration: animate
                                ? const Duration(milliseconds: 250)
                                : Duration.zero,
                            style: text.copyWith(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              color: i == active
                                  ? colors.textPrimary
                                  : colors.textPrimary.withValues(alpha: 0.35),
                            ),
                            child: Text(_lines[i]),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
    );
  }
}
