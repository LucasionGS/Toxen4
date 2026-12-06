import "package:material_ui/material_ui.dart";

import "../../theme/kit/ambient_motion.dart";
import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/kit/toxen_tooltip.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/playlist.dart";
import "../../toxen/settings.dart";
import "playlist_background_view.dart";

/// One card of the playlist list (`PlaylistPanel.tsx:559-626`, design §4.7;
/// `PL-02`): the playlist's name and song count over its background, an
/// "Active" badge and a pulse while it is the current one.
///
/// [playlist] null is the "No playlist" card. Tapping selects; a secondary
/// tap or a long press asks for the options.
class PlaylistCard extends StatefulWidget {
  /// Creates the card of [playlist], or "No playlist" for null.
  const PlaylistCard({
    super.key,
    required this.playlist,
    required this.isCurrent,
    required this.onTap,
    this.onOptions,
  });

  /// The playlist, or null for "No playlist".
  final Playlist? playlist;

  /// Whether it is the active playlist.
  final bool isCurrent;

  /// Called when the card is chosen.
  final VoidCallback onTap;

  /// Called for the options (right click, long press); null for no options.
  final VoidCallback? onOptions;

  // `.playlist-item`: Mantine `radius="md"`, `padding="md"`, 2 px border
  static const _radius = ToxenMetrics.radiusSm;
  static const _borderWidth = 2.0;
  static const _padding = 16.0;
  // The card's text rows are taller than their lines in Toxen3 (the title
  // row is 39 px, the count row 24 px, 11 px under it); measured on the
  // reference screenshot
  static const _titleRowHeight = 39.0;
  static const _countRowHeight = 24.0;
  static const _countBottom = 11.0;
  static const _pulse = Duration(seconds: 1);
  static const _pulseScale = 1.02;

  @override
  State<PlaylistCard> createState() => _PlaylistCardState();
}

class _PlaylistCardState extends State<PlaylistCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: PlaylistCard._pulse,
  );

  @override
  void initState() {
    super.initState();
    Settings.listenable.addListener(_syncPulse);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(PlaylistCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  @override
  void dispose() {
    Settings.listenable.removeListener(_syncPulse);
    _pulse.dispose();
    super.dispose();
  }

  // The pulse is an infinite decorative animation, so low performance mode
  // stops it (design §6.8), and it rests while the app is idle
  void _syncPulse() {
    final shouldPulse =
        widget.isCurrent &&
        !Settings.get(SettingKeys.lowPerformanceMode) &&
        AmbientMotion.isOn(context);
    if (shouldPulse) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else if (_pulse.isAnimating || _pulse.value != 0) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final playlist = widget.playlist;
    return ToxenInteractive(
      onTap: widget.onTap,
      onLongPress: widget.onOptions,
      onSecondaryTapDown: widget.onOptions == null
          ? null
          : (_) => widget.onOptions!(),
      semanticsLabel: playlist?.name ?? "No playlist",
      builder: (context, state) {
        final isCurrent = widget.isCurrent;
        final Color border;
        if (isCurrent) {
          border = colors.accentColor;
        } else if (state.hovered) {
          border = colors.borderSecondary;
        } else {
          border = const Color(0x00000000);
        }
        final radius = BorderRadius.circular(PlaylistCard._radius);
        return AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) => Transform.scale(
            scale:
                1 +
                (PlaylistCard._pulseScale - 1) *
                    Curves.easeInOut.transform(_pulse.value),
            child: child,
          ),
          child: ToxenPressEffect(
            pressed: state.pressed,
            scale: 0.98,
            borderRadius: radius,
            child: ToxenFocusRing(
              focused: state.focused,
              borderRadius: radius,
              child: AnimatedContainer(
                duration: ToxenMetrics.normal,
                curve: Curves.ease,
                transform: Matrix4.translationValues(
                  0,
                  state.hovered ? -2 : 0,
                  0,
                ),
                decoration: BoxDecoration(
                  color: colors.secondaryBg,
                  borderRadius: BorderRadius.circular(PlaylistCard._radius),
                  border: Border.all(
                    color: border,
                    width: PlaylistCard._borderWidth,
                  ),
                  boxShadow: ToxenMetrics.fadingShadows([
                    if (isCurrent) ...[
                      BoxShadow(color: colors.accentColor, spreadRadius: 1),
                      BoxShadow(
                        color: colors.shadowAccentColor,
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ] else if (state.hovered)
                      BoxShadow(
                        color: colors.shadowMedium,
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                  ], 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    PlaylistCard._radius - PlaylistCard._borderWidth,
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: _CardBackground(
                          playlist: playlist,
                          isCurrent: isCurrent,
                        ),
                      ),
                      _buildContent(context, colors),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContent(BuildContext context, ToxenColors colors) {
    final playlist = widget.playlist;
    final count = playlist?.songList.length ?? 0;
    final hasBackground = playlist?.background != null;
    return Padding(
      padding: const EdgeInsets.all(PlaylistCard._padding),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: PlaylistCard._titleRowHeight,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      playlist?.name ?? "No playlist",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        shadows: [
                          Shadow(
                            color: colors.shadowHeavy,
                            offset: const Offset(0, 1),
                            blurRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (playlist != null) ...[
                  SizedBox(
                    height: PlaylistCard._countRowHeight,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        "$count song${count == 1 ? "" : "s"}",
                        style: TextStyle(color: colors.textMuted, fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: PlaylistCard._countBottom),
                ],
              ],
            ),
          ),
          if (hasBackground)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: ToxenTooltip(
                message: playlist!.applyBackground
                    ? "Background enabled"
                    : "Background disabled",
                child: ToxenIcon(
                  playlist.applyBackground ? "eye" : "eye-off",
                  size: 14,
                  color: playlist.applyBackground
                      ? colors.successColor
                      : colors.textMuted,
                ),
              ),
            ),
          if (widget.isCurrent)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: ToxenBadge("Active", color: colors.infoColor, solid: true),
            ),
        ],
      ),
    );
  }
}

/// The layers behind a card's text: the accent gradient (or the background
/// image at 30 %) and the diagonal overlay, brighter and accent-tinted on the
/// current card.
class _CardBackground extends StatelessWidget {
  const _CardBackground({required this.playlist, required this.isCurrent});

  final Playlist? playlist;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final background = playlist?.background;
    final overlay = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: isCurrent
              ? [colors.accentColorDim, colors.accentColorHover]
              : [colors.shadowLight, const Color(0x1AFFFFFF)],
        ),
      ),
    );
    if (playlist == null) {
      // "No playlist": the primary colour into the accent, at 60 %
      return Opacity(
        opacity: 0.6,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors.primaryBg, colors.accentColor],
                ),
              ),
            ),
            overlay,
          ],
        ),
      );
    }
    return AnimatedOpacity(
      duration: ToxenMetrics.normal,
      opacity: background != null ? 0.3 : (isCurrent ? 0.8 : 1),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (background != null)
            PlaylistBackgroundView(fileName: background, cacheWidth: 640)
          else
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors.accentColorDim, colors.accentColorHover],
                ),
              ),
            ),
          overlay,
        ],
      ),
    );
  }
}
