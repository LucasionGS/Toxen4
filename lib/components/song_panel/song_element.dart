import "dart:async";

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/kit/toxen_tooltip.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/media_formats.dart";
import "../../toxen/song.dart";
import "../../toxen/sync/sync_engine_types.dart";
import "../images/thumbnail_cache.dart";
import "../shell/toxen_scope.dart";
import "../sync/sync_badge.dart";
import "song_equalizer.dart";
import "song_focus.dart";
import "song_selection.dart";
import "song_thumbnail.dart";

/// One row of the song list: thumbnail, title, "artist · album", duration,
/// and the states of design §4.4 (hover with the neighbour fan, playing with
/// the equalizer and progress line, selected, entrance).
///
/// A row only rebuilds for its own state. The hover fan and the selection
/// reach it through listenables, and the playing row's progress line listens
/// to the player's position on its own.
class SongElement extends StatefulWidget {
  /// Creates the row of [song] at [index] of its list.
  const SongElement({
    super.key,
    required this.song,
    required this.index,
    required this.hovered,
    required this.selection,
    required this.isCurrent,
    required this.isPlaying,
    required this.lowPerformance,
    required this.onPlay,
    required this.onContextMenu,
    this.onLongPress,
    this.entranceDelay,
    this.syncStatus,
  });

  /// Row height including the 4 px gap below it.
  static const extent = ToxenMetrics.songRowHeight + 4;

  /// The song shown.
  final Song song;

  /// Position of the row in its list, to know whether it is next to the
  /// hovered row.
  final int index;

  /// The index of the hovered row of the list, or `null`.
  final ValueNotifier<int?> hovered;

  /// The selected songs.
  final SongSelection selection;

  /// Whether this is the song the player has loaded.
  final bool isCurrent;

  /// Whether the player is playing; moves the equalizer of the current row.
  final bool isPlaying;

  /// Whether low performance mode is on: no entrance, shimmer or equalizer
  /// motion.
  final bool lowPerformance;

  /// Called when the row is tapped without Ctrl.
  final VoidCallback onPlay;

  /// Called with the pointer's global position on a right click.
  final ValueChanged<Offset> onContextMenu;

  /// Called on a long press (touch).
  final VoidCallback? onLongPress;

  /// Delay of the fade-in when the list opens; `null` = no entrance.
  final Duration? entranceDelay;

  /// A fixed sync status for the badge instead of the engine's (parity
  /// screens and tests).
  final SyncSongStatus? syncStatus;

  @override
  State<SongElement> createState() => _SongElementState();
}

class _SongElementState extends State<SongElement> {
  bool _hover = false;
  int _fan = 0;
  bool _selected = false;

  // A row is wide, so it dips less than a button when pressed
  static const _pressScale = 0.98;

  @override
  void initState() {
    super.initState();
    _fan = _computeFan();
    _selected = widget.selection.contains(widget.song);
    widget.hovered.addListener(_onHoveredChanged);
    widget.selection.addListener(_onSelectionChanged);
  }

  @override
  void didUpdateWidget(SongElement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hovered != widget.hovered) {
      oldWidget.hovered.removeListener(_onHoveredChanged);
      widget.hovered.addListener(_onHoveredChanged);
    }
    if (oldWidget.selection != widget.selection) {
      oldWidget.selection.removeListener(_onSelectionChanged);
      widget.selection.addListener(_onSelectionChanged);
    }
    _fan = _computeFan();
    _selected = widget.selection.contains(widget.song);
  }

  @override
  void dispose() {
    final hovered = widget.hovered;
    final index = widget.index;
    hovered.removeListener(_onHoveredChanged);
    widget.selection.removeListener(_onSelectionChanged);
    // A removed row never gets its pointer-exit, which would leave the rows
    // below it fanned out.
    if (hovered.value == index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (hovered.value == index) hovered.value = null;
        } on FlutterError {
          // The list is gone and took the notifier with it
        }
      });
    }
    super.dispose();
  }

  // Only the two rows below the hovered one, and the row that was fanned
  // before, rebuild when the hovered row changes.
  void _onHoveredChanged() {
    final fan = _computeFan();
    if (fan != _fan) setState(() => _fan = fan);
  }

  void _onSelectionChanged() {
    final selected = widget.selection.contains(widget.song);
    if (selected != _selected) setState(() => _selected = selected);
  }

  /// How many rows below the hovered one this row is: 1 or 2, else 0.
  int _computeFan() {
    final hovered = widget.hovered.value;
    if (hovered == null) return 0;
    final distance = widget.index - hovered;
    return distance == 1 || distance == 2 ? distance : 0;
  }

  void _setHover(bool value) {
    if (_hover == value) return;
    setState(() => _hover = value);
    final hovered = widget.hovered;
    if (value) {
      hovered.value = widget.index;
    } else if (hovered.value == widget.index) {
      hovered.value = null;
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.buttons != kPrimaryButton) return;
    if (HardwareKeyboard.instance.isControlPressed) {
      widget.selection.toggle(widget.song);
    }
  }

  void _onEnter(PointerEnterEvent event) {
    _setHover(true);
    if (event.buttons == kPrimaryButton &&
        HardwareKeyboard.instance.isControlPressed) {
      widget.selection.add(widget.song);
    }
  }

  void _onTap() {
    if (HardwareKeyboard.instance.isControlPressed) return;
    widget.onPlay();
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final thumbnail = ThumbnailCache.of(ToxenScope.of(context).platform.appData)
        .thumbnail(song);
    final isTouch = ToxenLayoutScope.isMobileOf(context);
    final row = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: _onEnter,
      onExit: (_) => _setHover(false),
      child: Listener(
        onPointerDown: _onPointerDown,
        child: SongFocusable(
          onTap: _onTap,
          onLongPress: widget.onLongPress,
          onMenu: widget.onContextMenu,
          semanticsLabel: song.displayName,
          semanticsSelected: widget.isCurrent,
          builder: (context, state) => ToxenPressEffect(
            pressed: state.pressed,
            enabled: isTouch,
            scale: _pressScale,
            borderRadius: BorderRadius.circular(_RowFrame._radius),
            child: _RowFrame(
              hover: _hover,
              fan: _fan,
              selected: _selected,
              playing: widget.isCurrent,
              focused: state.focused,
              song: song,
              thumbnail: thumbnail,
              isPlaying: widget.isPlaying,
              lowPerformance: widget.lowPerformance,
              syncStatus: widget.syncStatus,
            ),
          ),
        ),
      ),
    );
    final delay = widget.entranceDelay;
    return SizedBox(
      height: SongElement.extent,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: delay == null ? row : _Entrance(delay: delay, child: row),
      ),
    );
  }
}

/// `songElementFadeIn`: 0.25 s, slides in from 14 px to the left.
class _Entrance extends StatefulWidget {
  const _Entrance({required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, _controller.forward);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(
          offset: Offset(-14 * (1 - _curve.value), 0),
          child: child,
        ),
      ),
    );
  }
}

/// The animated box of a row: its fill, border, shadows and offset.
class _RowFrame extends StatelessWidget {
  const _RowFrame({
    required this.hover,
    required this.fan,
    required this.selected,
    required this.playing,
    required this.focused,
    required this.song,
    required this.thumbnail,
    required this.isPlaying,
    required this.lowPerformance,
    required this.syncStatus,
  });

  final SyncSongStatus? syncStatus;

  static const _radius = ToxenMetrics.radius;
  static const _restFill = Color(0x09FFFFFF);

  final bool hover;
  final int fan;
  final bool selected;
  final bool playing;
  final bool focused;
  final Song song;
  final ImageProvider? thumbnail;
  final bool isPlaying;
  final bool lowPerformance;

  double get _offset {
    if (selected) return 12;
    if (playing) return 8;
    if (hover) return 6;
    return switch (fan) {
      1 => 3,
      2 => 1,
      _ => 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final active = hover || playing || selected;
    final decoration = BoxDecoration(
      color: selected
          ? ToxenColors.selectedRowBg
          : playing
          ? colors.accentColorDim
          : hover
          ? colors.accentColor.withValues(alpha: 0.10)
          : _restFill,
      borderRadius: BorderRadius.circular(_radius),
      border: Border.all(
        color: selected
            ? colors.playerSelected
            : playing
            ? colors.playerPlaying
            : hover
            ? colors.accentColorHover
            : colors.borderSecondary,
      ),
      boxShadow: ToxenMetrics.fadingShadows(_shadows(colors), 3),
    );
    return AnimatedContainer(
      duration: ToxenMetrics.normal,
      curve: ToxenMetrics.spring,
      // Mobile has no hover, so rows don't shift (`SongElement.scss:315`)
      transform: Matrix4.translationValues(
        ToxenLayoutScope.isMobileOf(context) ? 0 : _offset,
        0,
        0,
      ),
      decoration: decoration,
      child: ToxenFocusRing(
        focused: focused,
        borderRadius: BorderRadius.circular(_radius - 1),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_radius - 1),
          child: Opacity(
            opacity: song.isMissingMedia ? 0.55 : 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: AnimatedScale(
                    duration: ToxenMetrics.slow,
                    curve: ToxenMetrics.spring,
                    scale: hover ? 1.06 : 1.02,
                    child: Opacity(
                      opacity: hover ? 1 : 0.9,
                      child: SongThumbnail(
                        image: thumbnail,
                        animate: !lowPerformance,
                      ),
                    ),
                  ),
                ),
                const Positioned.fill(child: _ContrastGradient()),
                _AccentBar(
                  visible: active,
                  wide: playing || selected,
                  color: selected ? colors.playerSelected : colors.accentColor,
                  glow: playing && !selected,
                ),
                _RowContent(
                  song: song,
                  active: active,
                  selected: selected,
                  playing: playing,
                  animateEqualizer: isPlaying && !lowPerformance,
                  syncStatus: syncStatus,
                ),
                if (playing) _RowProgress(selected: selected),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<BoxShadow> _shadows(ToxenColors colors) {
    if (selected) {
      return [
        const BoxShadow(
          color: ToxenColors.selectedRowShadow,
          blurRadius: 28,
          offset: Offset(0, 8),
        ),
        const BoxShadow(color: ToxenColors.selectedRowRing, spreadRadius: 2),
        if (playing) BoxShadow(color: colors.accentColorDim, blurRadius: 22),
      ];
    }
    if (playing) {
      return [
        BoxShadow(
          color: colors.shadowAccentColor,
          blurRadius: 22,
          offset: const Offset(0, 6),
        ),
        BoxShadow(color: colors.accentColorHover, spreadRadius: 1),
        BoxShadow(color: colors.accentColorDim, blurRadius: 22),
      ];
    }
    if (hover) {
      return [
        BoxShadow(
          color: colors.shadowHeavy,
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
        BoxShadow(color: colors.accentColorDim, spreadRadius: 1),
      ];
    }
    return const [];
  }
}

class _ContrastGradient extends StatelessWidget {
  const _ContrastGradient();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xD1000000), Color(0x8C000000), Color(0x1F000000)],
            stops: [0, 0.45, 1],
          ),
        ),
      ),
    );
  }
}

class _AccentBar extends StatelessWidget {
  const _AccentBar({
    required this.visible,
    required this.wide,
    required this.color,
    required this.glow,
  });

  final bool visible;
  final bool wide;
  final Color color;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      top: 0,
      bottom: 0,
      width: wide ? 4 : 3,
      child: AnimatedOpacity(
        duration: ToxenMetrics.normal,
        opacity: visible ? 1 : 0,
        child: AnimatedScale(
          duration: ToxenMetrics.normal,
          curve: ToxenMetrics.spring,
          scale: visible ? 1 : 0.3,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              boxShadow: glow
                  ? [BoxShadow(color: color, blurRadius: 12)]
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _RowContent extends StatelessWidget {
  const _RowContent({
    required this.song,
    required this.active,
    required this.selected,
    required this.playing,
    required this.animateEqualizer,
    required this.syncStatus,
  });

  final SyncSongStatus? syncStatus;
  final Song song;
  final bool active;
  final bool selected;
  final bool playing;
  final bool animateEqualizer;

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final colors = context.toxenColors;
    final title = (song.title?.isNotEmpty ?? false)
        ? song.title!
        : "Unknown Title";
    final coArtist = song.coArtists.isEmpty ? null : song.coArtists.first;
    final artist = (song.artist?.isNotEmpty ?? false)
        ? song.artist!
        : (coArtist?.isNotEmpty ?? false)
        ? coArtist!
        : "Unknown Artist";
    final album = song.album;
    final duration = song.duration;
    final isVideo =
        song.paths.media != null &&
        MediaKind.of(song.paths.media!) == MediaKind.video;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 14, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.songTitle.copyWith(
                    fontSize: ToxenLayoutScope.isMobileOf(context) ? 14 : null,
                    height: 1.25,
                    color: active ? const Color(0xFFFFFFFF) : null,
                    fontWeight: selected ? FontWeight.w700 : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    text: artist,
                    children: [
                      if (album != null && album.isNotEmpty)
                        TextSpan(
                          text: " · $album",
                          style: TextStyle(
                            color: colors.textMuted.withValues(alpha: 0.7),
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.songArtist.copyWith(height: 1.2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (playing) ...[
            SongEqualizer(animate: animateEqualizer),
            const SizedBox(width: 10),
          ],
          if (song.isMissingMedia) ...[
            ToxenTooltip(
              message: "This song has no media file.",
              child: ToxenIcon(
                "alert-triangle",
                size: 15,
                color: colors.warningColor,
              ),
            ),
            const SizedBox(width: 10),
          ],
          if (isVideo) ...[
            ToxenTooltip(
              message: "Video",
              child: ToxenIcon(
                "movie",
                size: 14,
                color: colors.textSecondary.withValues(alpha: 0.85),
              ),
            ),
            const SizedBox(width: 10),
          ],
          SyncBadge(song: song, status: syncStatus),
          if (duration != null && duration > Duration.zero)
            SongDurationPill(label: formatSongDuration(duration)),
        ],
      ),
    );
  }
}

/// The small dark pill with a song's duration, on a row and on a grid tile.
class SongDurationPill extends StatelessWidget {
  /// Creates the pill showing [label], from [formatSongDuration].
  const SongDurationPill({super.key, required this.label});

  /// The duration text.
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x59000000),
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: context.toxenText.fontFamily,
            fontSize: 12,
            letterSpacing: 0.3,
            color: context.toxenColors.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// The 3 px line along the bottom of the playing row, as wide as the share
/// of the song played. Listens to the player's position by itself.
class _RowProgress extends StatelessWidget {
  const _RowProgress({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final player = ToxenScope.of(context).player;
    final colors = context.toxenColors;
    final start = selected ? const Color(0xFFFF6B35) : colors.accentColor;
    final glow = selected ? const Color(0x99FF6B35) : colors.accentColorHover;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 3,
      child: ValueListenableBuilder<Duration>(
        valueListenable: player.position,
        builder: (context, position, _) {
          final total = player.duration.inMilliseconds;
          final fraction = total <= 0
              ? 0.0
              : (position.inMilliseconds / total).clamp(0.0, 1.0);
          return Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: fraction,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [start, start.withValues(alpha: 0.4)],
                  ),
                  boxShadow: [BoxShadow(color: glow, blurRadius: 8)],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A duration as the row's pill shows it: `03:07`, or `1:02:03` from one
/// hour (Toxen3 `hh?:mm:ss`).
String formatSongDuration(Duration duration) {
  final hours = duration.inHours;
  final minutes = (duration.inMinutes % 60).toString().padLeft(2, "0");
  final seconds = (duration.inSeconds % 60).toString().padLeft(2, "0");
  return hours > 0 ? "$hours:$minutes:$seconds" : "$minutes:$seconds";
}
