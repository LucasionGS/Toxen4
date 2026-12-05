import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/settings.dart";
import "mobile_surfaces.dart";

/// The player docked above the tab bar: equalizer tile, title, artist,
/// progress, play/pause and next (Toxen3 `MobilePlayer.tsx`, design §4.36;
/// MOB-04). Tapping it calls [onOpen] (the hero player).
///
/// Rebuilds on [player]; the position only reaches the progress line. The
/// equalizer bars stop in low performance mode (P-10) and while paused.
class MiniPlayer extends StatefulWidget {
  /// Creates the mini-player for [player].
  const MiniPlayer({super.key, required this.player, required this.onOpen});

  /// The player the buttons drive.
  final MusicPlayerController player;

  /// Called when the bar is tapped.
  final VoidCallback onOpen;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer>
    with SingleTickerProviderStateMixin {
  // `tx-eqbar 0.9s`, bars delayed by 0, 0.25 and 0.5 s
  static const _eqSeconds = 0.9;
  static const _eqDelays = [0.0, 0.25, 0.5];
  static const _eqRest = 0.3;
  static const _eqMin = 0.25;
  static const _tileSize = 44.0;
  static const _barWidth = 3.0;
  static const _barGap = 4.0;
  static const _tileInset = 12.0;
  static const _buttonSize = 48.0;
  static const _buttonIcon = 24.0;
  static const _progressHeight = 3.0;

  late final AnimationController _eq = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void dispose() {
    _eq.dispose();
    super.dispose();
  }

  void _syncEqualizer(bool animate) {
    if (animate && !_eq.isAnimating) {
      _eq.repeat();
    } else if (!animate && _eq.isAnimating) {
      _eq.stop();
    }
  }

  // The keyframes `25% -> 100% -> 25%`, each half eased
  double _barHeight(double phase) {
    final p = phase % 1;
    final t = Curves.easeInOut.transform(p < 0.5 ? p * 2 : (1 - p) * 2);
    return _eqMin + (1 - _eqMin) * t;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final player = widget.player;
    return ListenableBuilder(
      listenable: Listenable.merge([player, Settings.listenable]),
      builder: (context, _) {
        final isPlaying = player.isPlaying;
        _syncEqualizer(
          isPlaying && !Settings.get(SettingKeys.lowPerformanceMode),
        );
        return ToxenInteractive(
          onTap: player.current == null ? null : widget.onOpen,
          canRequestFocus: false,
          semanticsLabel: "Now playing",
          builder: (context, state) => MobileBlurBox(
            decoration: BoxDecoration(
              color: colors.secondaryBg.withValues(alpha: 0.96),
              border: Border(top: BorderSide(color: colors.accentColorDim)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              height: ToxenMetrics.mobileMiniPlayerHeight - 1,
              child: Row(
                children: [
                  _buildTile(colors),
                  const SizedBox(width: 12),
                  Expanded(child: _buildInfo(context, colors)),
                  const SizedBox(width: 12),
                  _MiniButton(
                    icon: isPlaying ? "player-pause" : "player-play",
                    label: isPlaying ? "Pause" : "Play",
                    onTap: player.toggle,
                  ),
                  const SizedBox(width: 12),
                  _MiniButton(
                    icon: "chevrons-right",
                    label: "Next",
                    onTap: player.playNext,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTile(ToxenColors colors) {
    return Container(
      width: _tileSize,
      height: _tileSize,
      padding: const EdgeInsets.symmetric(vertical: _tileInset),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.accentColorActive, colors.accentColorDim],
        ),
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
      ),
      child: AnimatedBuilder(
        animation: _eq,
        builder: (context, _) {
          final animated = _eq.isAnimating;
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < _eqDelays.length; i++) ...[
                if (i > 0) const SizedBox(width: _barGap),
                FractionallySizedBox(
                  heightFactor: animated
                      ? _barHeight(_eq.value - _eqDelays[i] / _eqSeconds)
                      : _eqRest,
                  child: Container(
                    width: _barWidth,
                    decoration: BoxDecoration(
                      color: colors.accentColor,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildInfo(BuildContext context, ToxenColors colors) {
    final song = widget.player.current;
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
    final player = widget.player;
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
        width: _MiniPlayerState._buttonSize,
        height: _MiniPlayerState._buttonSize,
        child: Center(
          child: ToxenIcon(
            icon,
            size: _MiniPlayerState._buttonIcon,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
