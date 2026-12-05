import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/settings.dart";
import "../images/song_cover.dart";
import "mobile_haptics.dart";
import "mobile_surfaces.dart";
import "swipe_to_skip.dart";

/// The player docked above the tab bar: the song's cover, title, artist,
/// progress, play/pause and next (Toxen3 `MobilePlayer.tsx`, design §4.36;
/// MOB-04). Tapping it or swiping it up calls [onOpen] (the hero player); a
/// swipe to the side skips to the next or previous song.
///
/// Rebuilds on [player]; the position only reaches the progress line. The
/// cover slides with the finger unless low performance mode is on (P-10).
class MiniPlayer extends StatelessWidget {
  /// Creates the mini-player for [player].
  const MiniPlayer({
    super.key,
    required this.player,
    required this.onOpen,
    this.bottomPadding = 0,
  });

  /// The player the buttons drive.
  final MusicPlayerController player;

  /// Called when the bar is tapped or swiped up.
  final VoidCallback onOpen;

  /// System inset under the bar (the gesture area) when it sits at the
  /// bottom of the screen, as in the rail layout; its colour fills it.
  final double bottomPadding;

  static const _coverSize = 48.0;
  static const _buttonSize = 48.0;
  static const _buttonIcon = 24.0;
  static const _progressHeight = 3.0;

  // Pixels per second an upward swipe needs to open the hero player
  static const _openVelocity = 300.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: Listenable.merge([
        player,
        Settings.listenableFor([SettingKeys.lowPerformanceMode]),
      ]),
      builder: (context, _) {
        final isPlaying = player.isPlaying;
        final animate = !Settings.get(SettingKeys.lowPerformanceMode);
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragEnd: (details) {
            if (player.current == null) return;
            if ((details.primaryVelocity ?? 0) < -_openVelocity) onOpen();
          },
          child: ToxenInteractive(
            onTap: player.current == null ? null : onOpen,
            canRequestFocus: false,
            semanticsLabel: "Now playing",
            builder: (context, state) => MobileBlurBox(
              decoration: BoxDecoration(
                color: colors.secondaryBg.withValues(alpha: 0.96),
                border: Border(top: BorderSide(color: colors.accentColorDim)),
              ),
              padding: EdgeInsets.fromLTRB(12, 0, 12, bottomPadding),
              child: SizedBox(
                height: ToxenMetrics.mobileMiniPlayerHeight - 1,
                child: Row(
                  children: [
                    Expanded(
                      child: SwipeToSkip(
                        animate: animate,
                        onNext: player.playNext,
                        onPrevious: player.playPrev,
                        child: Row(
                          children: [
                            _buildCover(colors, animate),
                            const SizedBox(width: 12),
                            Expanded(child: _buildInfo(context, colors)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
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
                      onTap: player.playNext,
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
    return SizedBox(
      width: _coverSize,
      height: _coverSize,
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
        const SizedBox(height: 5),
        _buildProgress(colors),
      ],
    );
  }

  Widget _buildProgress(ToxenColors colors) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: Container(
        height: _progressHeight,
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
      builder: (context, state) => SizedBox(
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
    );
  }
}
