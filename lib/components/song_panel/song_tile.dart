import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/media_formats.dart";
import "../../toxen/song.dart";
import "../../toxen/sync/sync_engine_types.dart";
import "../images/song_cover.dart";
import "../sync/sync_badge.dart";
import "song_element.dart";
import "song_equalizer.dart";
import "song_focus.dart";
import "song_selection.dart";

/// One tile of the song grid: the square cover with the duration, the sync
/// and warning badges, and the title and artist under it. The grid
/// counterpart of [SongElement], with the same states: playing (accent
/// outline and equalizer), selected (outline in the selection colour) and
/// hover.
///
/// A tile only rebuilds for its own state; the selection reaches it through
/// the listenable.
class SongTile extends StatefulWidget {
  /// Creates the tile of [song].
  const SongTile({
    super.key,
    required this.song,
    required this.selection,
    required this.isCurrent,
    required this.isPlaying,
    required this.lowPerformance,
    required this.onPlay,
    required this.onContextMenu,
    this.onLongPress,
    this.syncStatus,
  });

  /// The song shown.
  final Song song;

  /// The selected songs.
  final SongSelection selection;

  /// Whether this is the song the player has loaded.
  final bool isCurrent;

  /// Whether the player is playing; moves the equalizer of the current tile.
  final bool isPlaying;

  /// Whether low performance mode is on: no shimmer or equalizer motion.
  final bool lowPerformance;

  /// Called when the tile is tapped without Ctrl.
  final VoidCallback onPlay;

  /// Called with the pointer's global position on a right click.
  final ValueChanged<Offset> onContextMenu;

  /// Called on a long press (touch).
  final VoidCallback? onLongPress;

  /// A fixed sync status for the badge instead of the engine's (parity
  /// screens and tests).
  final SyncSongStatus? syncStatus;

  @override
  State<SongTile> createState() => _SongTileState();
}

class _SongTileState extends State<SongTile> {
  bool _hover = false;
  bool _selected = false;

  // The tile is small enough for the kit's usual dip to read as a press
  static const _pressScale = 0.96;

  @override
  void initState() {
    super.initState();
    _selected = widget.selection.contains(widget.song);
    widget.selection.addListener(_onSelectionChanged);
  }

  @override
  void didUpdateWidget(SongTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selection != widget.selection) {
      oldWidget.selection.removeListener(_onSelectionChanged);
      widget.selection.addListener(_onSelectionChanged);
    }
    _selected = widget.selection.contains(widget.song);
  }

  @override
  void dispose() {
    widget.selection.removeListener(_onSelectionChanged);
    super.dispose();
  }

  void _onSelectionChanged() {
    final selected = widget.selection.contains(widget.song);
    if (selected != _selected) setState(() => _selected = selected);
  }

  // Ctrl+click and Ctrl+drag select, as on the rows
  void _onPointerDown(PointerDownEvent event) {
    if (event.buttons != kPrimaryButton) return;
    if (HardwareKeyboard.instance.isControlPressed) {
      widget.selection.toggle(widget.song);
    }
  }

  void _onEnter(PointerEnterEvent event) {
    setState(() => _hover = true);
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
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final hover = _hover && !isMobile;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: _onEnter,
      onExit: (_) => setState(() => _hover = false),
      child: Listener(
        onPointerDown: _onPointerDown,
        child: SongFocusable(
          onTap: _onTap,
          onLongPress: widget.onLongPress,
          onMenu: widget.onContextMenu,
          semanticsLabel: song.displayName,
          semanticsSelected: widget.isCurrent,
          builder: (context, state) => ExcludeSemantics(
            child: ToxenPressEffect(
              pressed: state.pressed,
              scale: _pressScale,
              borderRadius: BorderRadius.circular(ToxenMetrics.radius),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: ToxenFocusRing(
                      focused: state.focused,
                      borderRadius: BorderRadius.circular(ToxenMetrics.radius),
                      child: _Cover(
                        song: song,
                        hover: hover,
                        selected: _selected,
                        playing: widget.isCurrent,
                        isPlaying: widget.isPlaying,
                        lowPerformance: widget.lowPerformance,
                        syncStatus: widget.syncStatus,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _Label(
                      song: song,
                      active: hover || widget.isCurrent || _selected,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The cover with its outline and badges.
class _Cover extends StatelessWidget {
  const _Cover({
    required this.song,
    required this.hover,
    required this.selected,
    required this.playing,
    required this.isPlaying,
    required this.lowPerformance,
    required this.syncStatus,
  });

  static const _radius = ToxenMetrics.radius;
  static const _outline = 2.0;

  final Song song;
  final bool hover;
  final bool selected;
  final bool playing;
  final bool isPlaying;
  final bool lowPerformance;
  final SyncSongStatus? syncStatus;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final duration = song.duration;
    final isVideo =
        song.paths.media != null &&
        MediaKind.of(song.paths.media!) == MediaKind.video;
    final outline = selected
        ? colors.playerSelected
        : playing
        ? colors.playerPlaying
        : hover
        ? colors.accentColorHover
        : colors.borderSecondary;
    return AnimatedScale(
      duration: ToxenMetrics.normal,
      curve: ToxenMetrics.spring,
      scale: hover ? 1.03 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: [
            if (selected)
              const BoxShadow(
                color: ToxenColors.selectedRowShadow,
                blurRadius: 18,
                offset: Offset(0, 4),
              )
            else if (playing)
              BoxShadow(color: colors.shadowAccentColor, blurRadius: 18)
            else if (hover)
              BoxShadow(
                color: colors.shadowHeavy,
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: song.isMissingMedia ? 0.55 : 1,
              child: SongCover(
                song: song,
                borderRadius: _radius,
                animate: !lowPerformance,
              ),
            ),
            const Positioned.fill(child: _BottomScrim()),
            if (selected)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ToxenColors.selectedRowBg,
                      borderRadius: BorderRadius.circular(_radius),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 6,
              bottom: 5,
              child: SyncBadge(song: song, status: syncStatus, trailingGap: 0),
            ),
            if (duration != null && duration > Duration.zero)
              Positioned(
                right: 6,
                bottom: 6,
                child: SongDurationPill(label: formatSongDuration(duration)),
              ),
            Positioned(
              left: 6,
              top: 6,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (song.isMissingMedia)
                    _BadgePill(
                      child: ToxenIcon(
                        "alert-triangle",
                        size: 14,
                        color: colors.warningColor,
                      ),
                    ),
                  if (isVideo)
                    _BadgePill(
                      child: ToxenIcon(
                        "movie",
                        size: 14,
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            if (playing)
              Positioned(
                right: 6,
                top: 6,
                child: _BadgePill(
                  child: SongEqualizer(animate: isPlaying && !lowPerformance),
                ),
              ),
            // Drawn last, so the outline sits over the cover's edge
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: ToxenMetrics.normal,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(_radius),
                    border: Border.all(
                      color: outline,
                      width: selected || playing ? _outline : 1,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Darkens the lower part of the cover so the badges and the duration read
/// on any picture.
class _BottomScrim extends StatelessWidget {
  const _BottomScrim();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ToxenMetrics.radius),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0x00000000), Color(0x8C000000)],
            stops: [0, 0.6, 1],
          ),
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0x8C000000),
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: child,
        ),
      ),
    );
  }
}

/// Title and artist under the cover.
class _Label extends StatelessWidget {
  const _Label({required this.song, required this.active});

  final Song song;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final title = (song.title?.isNotEmpty ?? false)
        ? song.title!
        : "Unknown Title";
    final coArtist = song.coArtists.isEmpty ? null : song.coArtists.first;
    final artist = (song.artist?.isNotEmpty ?? false)
        ? song.artist!
        : (coArtist?.isNotEmpty ?? false)
        ? coArtist!
        : "Unknown Artist";
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.songTitle.copyWith(
              fontSize: 14,
              height: 1.25,
              color: active ? const Color(0xFFFFFFFF) : null,
            ),
          ),
          Text(
            artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.songArtist.copyWith(fontSize: 12, height: 1.2),
          ),
        ],
      ),
    );
  }
}
