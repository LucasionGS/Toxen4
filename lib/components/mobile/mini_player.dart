import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/settings.dart";
import "../images/song_cover.dart";
import "../shell/toxen_scope.dart";
import "hero_player.dart";
import "mobile_haptics.dart";
import "mobile_surfaces.dart";
import "swipe_to_skip.dart";

/// The player docked above the tab bar: the song's cover, title, artist,
/// progress, play/pause and next (Toxen3 `MobilePlayer.tsx`, design §4.36;
/// MOB-04). Tapping it calls [onOpen] (the hero player); a swipe up pulls the
/// hero player up under the finger ([HeroPlayerPull]) and opens it when the
/// release says so. A swipe to the side skips to the next or previous song.
///
/// [compact] is the lower bar of a phone on its side ([compactHeight]), where
/// the progress runs along its top edge. The text follows the system text
/// scale up to [maxTextScale], so the bar keeps its height.
///
/// Rebuilds on [player]; the position only reaches the progress line. The
/// cover slides with the finger unless low performance mode is on (P-10).
class MiniPlayer extends StatefulWidget {
  /// Creates the mini-player for [player].
  const MiniPlayer({
    super.key,
    required this.player,
    required this.onOpen,
    this.bottomPadding = 0,
    this.compact = false,
  });

  /// The player the buttons drive.
  final MusicPlayerController player;

  /// Called when the bar is tapped or swiped up.
  final VoidCallback onOpen;

  /// System inset under the bar (the gesture area) when it sits at the
  /// bottom of the screen, as in the rail layout; its colour fills it.
  final double bottomPadding;

  /// Whether the bar is the low one of a short landscape screen.
  final bool compact;

  /// Height the layout reserves for the compact bar.
  static const compactHeight = 52.0;

  /// Screen height under which the rail layout should use the compact bar
  /// ([prefersCompact]): a phone on its side.
  static const compactBelowHeight = 500.0;

  /// Largest system text scale the bar's text follows.
  static const maxTextScale = 1.3;

  /// Whether the screen is short enough for the compact bar.
  static bool prefersCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).height < compactBelowHeight;

  /// Height the layout reserves for the bar above [bottomPadding]; the bar
  /// itself stays 1 px under it, as the full bar always has.
  static double heightFor({required bool compact}) =>
      compact ? compactHeight : ToxenMetrics.mobileMiniPlayerHeight;

  static const _coverSize = 48.0;
  static const _compactCoverSize = 40.0;
  static const _buttonSize = 48.0;
  static const _buttonIcon = 24.0;
  static const _progressHeight = 3.0;
  static const _compactProgressHeight = 2.0;

  // Pixels per second an upward swipe needs to open the hero player when
  // there is none to pull
  static const _openVelocity = 300.0;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  // How far the current vertical drag has gone (negative = up)
  double _dragDy = 0;
  HeroPlayerPull? _pull;

  MusicPlayerController get player => widget.player;

  HeroPlayerPull? _findPull() {
    final shell = context
        .getInheritedWidgetOfExactType<ToxenScope>()
        ?.services
        .shell;
    return shell == null ? null : HeroPlayerPull.of(shell);
  }

  void _onDragStart(DragStartDetails details) {
    if (player.current == null) return;
    _dragDy = 0;
    _pull = _findPull();
    _pull?.start();
  }

  // Only the start checks for a song: one that goes away mid-swipe must
  // still end the pull, or the hero stays half raised
  void _onDragUpdate(DragUpdateDetails details) {
    _dragDy += details.delta.dy;
    _pull?.update(details.delta.dy);
  }

  void _onDragEnd(DragEndDetails details) {
    if (player.current == null) {
      _onDragCancel();
      return;
    }
    final velocity = details.primaryVelocity ?? 0;
    final pull = _pull;
    _pull = null;
    final bool open;
    if (pull != null && pull.isAttached) {
      open = pull.end(velocity);
    } else {
      final height = MiniPlayer.heightFor(compact: widget.compact);
      open = velocity < -MiniPlayer._openVelocity || _dragDy < -height;
    }
    if (open) widget.onOpen();
  }

  void _onDragCancel() {
    _pull?.end(0);
    _pull = null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final compact = widget.compact;
    return ListenableBuilder(
      listenable: Listenable.merge([
        player,
        Settings.listenableFor([SettingKeys.lowPerformanceMode]),
      ]),
      builder: (context, _) {
        final isPlaying = player.isPlaying;
        final animate = !Settings.get(SettingKeys.lowPerformanceMode);
        final hasSong = player.current != null;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragStart: _onDragStart,
          onVerticalDragUpdate: _onDragUpdate,
          onVerticalDragEnd: _onDragEnd,
          onVerticalDragCancel: _onDragCancel,
          child: MobileBlurBox(
            decoration: BoxDecoration(
              color: colors.secondaryBg.withValues(alpha: 0.96),
              border: Border(top: BorderSide(color: colors.accentColorDim)),
            ),
            padding: EdgeInsets.fromLTRB(
              compact ? 8 : 12,
              0,
              compact ? 8 : 12,
              widget.bottomPadding,
            ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: MiniPlayer.maxTextScale,
              child: SizedBox(
                height: MiniPlayer.heightFor(compact: compact) - 1,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ToxenInteractive(
                            onTap: hasSong ? widget.onOpen : null,
                            canRequestFocus: false,
                            semanticsLabel: "Now playing",
                            builder: (context, state) => ToxenPressEffect(
                              pressed: state.pressed,
                              scale: 1,
                              borderRadius: BorderRadius.circular(
                                ToxenMetrics.radiusSm,
                              ),
                              child: SwipeToSkip(
                                animate: animate,
                                onNext: player.playNext,
                                onPrevious: player.playPrev,
                                child: Row(
                                  children: [
                                    _buildCover(colors, animate),
                                    SizedBox(width: compact ? 10 : 12),
                                    Expanded(
                                      child: _buildInfo(context, colors),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: compact ? 4 : 12),
                        _MiniButton(
                          icon: isPlaying ? "player-pause" : "player-play",
                          label: isPlaying ? "Pause" : "Play",
                          onTap: () {
                            MobileHaptics.light(context);
                            player.toggle();
                          },
                        ),
                        const SizedBox(width: 4),
                        _MiniButton(
                          icon: "chevrons-right",
                          label: "Next",
                          onTap: () {
                            MobileHaptics.selection(context);
                            unawaited(player.playNext());
                          },
                        ),
                      ],
                    ),
                    // Over the top border, the full width of the bar
                    if (compact)
                      Positioned(
                        left: -8,
                        right: -8,
                        top: -1,
                        child: _buildProgress(
                          colors,
                          MiniPlayer._compactProgressHeight,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCover(ToxenColors colors, bool animate) {
    final song = player.current;
    final size = widget.compact
        ? MiniPlayer._compactCoverSize
        : MiniPlayer._coverSize;
    return SizedBox(
      width: size,
      height: size,
      child: song == null
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: colors.accentColorDim,
                borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
              ),
            )
          : SongCover(
              key: ValueKey(song.uid),
              song: song,
              borderRadius: ToxenMetrics.radiusSm,
              animate: animate,
            ),
    );
  }

  Widget _buildInfo(BuildContext context, ToxenColors colors) {
    final song = player.current;
    final text = context.toxenText.body;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          song == null ? "" : song.title ?? "Unknown Title",
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
        ),
        Text(
          song?.displayArtist ?? "",
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.copyWith(
            fontSize: 12,
            color: colors.textMuted,
            height: 1.2,
          ),
        ),
        if (!widget.compact) ...[
          const SizedBox(height: 5),
          _buildProgress(colors, MiniPlayer._progressHeight),
        ],
      ],
    );
  }

  Widget _buildProgress(ToxenColors colors, double height) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: Container(
        height: height,
        color: colors.surfaceBgActive,
        alignment: Alignment.centerLeft,
        child: ValueListenableBuilder<Duration>(
          valueListenable: player.position,
          builder: (context, position, _) {
            final total = player.duration.inMicroseconds;
            final fraction = total <= 0
                ? 0.0
                : (position.inMicroseconds / total).clamp(0.0, 1.0);
            return FractionallySizedBox(
              widthFactor: fraction,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.accentColor,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: [
                    BoxShadow(
                      color: colors.accentColor,
                      blurRadius: 8,
                      spreadRadius: -2,
                    ),
                  ],
                ),
                child: const SizedBox(height: double.infinity),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A 48 px glyph button of the mini-player.
class _MiniButton extends StatelessWidget {
  const _MiniButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenInteractive(
      onTap: onTap,
      canRequestFocus: false,
      semanticsLabel: label,
      builder: (context, state) => ToxenPressEffect(
        pressed: state.pressed,
        borderRadius: BorderRadius.circular(MiniPlayer._buttonSize / 2),
        child: SizedBox(
          width: MiniPlayer._buttonSize,
          height: MiniPlayer._buttonSize,
          child: Center(
            child: ToxenIcon(
              icon,
              size: MiniPlayer._buttonIcon,
              color: colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
