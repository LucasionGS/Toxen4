import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../background/background_scene.dart";
import "../music_controls/progress_bar.dart";
import "../music_controls/time_format.dart";
import "../music_controls/volume_slider.dart";
import "../shell/toxen_scope.dart";

/// The full-screen now playing player over the live background (Toxen3
/// `MobilePlayer.tsx`, design §4.36; MOB-05): close button and playlist pill,
/// artist and title, the seek bar with the times, shuffle, previous,
/// play/pause, next, repeat, and the volume.
///
/// Slides up from the bottom when [isOpen] turns true, and builds its content
/// only while it is on screen, so the seek bar reports its rectangle to the
/// Progress Bar visualizer style only then. [onClose] is the chevron. Fills
/// its parent.
class HeroPlayer extends StatefulWidget {
  /// Creates the player.
  const HeroPlayer({super.key, required this.isOpen, required this.onClose});

  /// Whether the player is up.
  final bool isOpen;

  /// Called when the chevron is tapped.
  final VoidCallback onClose;

  @override
  State<HeroPlayer> createState() => _HeroPlayerState();
}

class _HeroPlayerState extends State<HeroPlayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: ToxenMetrics.panelClose,
    value: widget.isOpen ? 1 : 0,
  );
  late final Animation<Offset> _offset = Tween(
    begin: const Offset(0, 1),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _slide, curve: ToxenMetrics.spring));

  @override
  void didUpdateWidget(HeroPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen == oldWidget.isOpen) return;
    widget.isOpen ? _slide.forward() : _slide.reverse();
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _slide,
      builder: (context, child) {
        if (_slide.isDismissed) return const SizedBox.shrink();
        return IgnorePointer(
          ignoring: !widget.isOpen,
          child: SlideTransition(position: _offset, child: child),
        );
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          const _Scrim(),
          _HeroContent(onClose: widget.onClose),
        ],
      ),
    );
  }
}

/// The dark gradient over the background: `rgba(0,0,0,.35)` at the top,
/// `.05` at 30 %, `.55` at 62 % and `.88` at the bottom (design §4.36).
///
/// Painted as thin solid strips: a gradient with translucent stops came out
/// with seams on the Impeller GL backend under Mesa.
class _Scrim extends StatelessWidget {
  const _Scrim();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand(child: CustomPaint(painter: _ScrimPainter()));
  }
}

class _ScrimPainter extends CustomPainter {
  const _ScrimPainter();

  // Position down the screen (0-1) and opacity of each stop
  static const _stops = [(0.0, 0.35), (0.3, 0.05), (0.62, 0.55), (1.0, 0.88)];
  static const _strip = 4.0;

  static double _opacityAt(double t) {
    for (var i = 1; i < _stops.length; i++) {
      final (end, endOpacity) = _stops[i];
      if (t > end) continue;
      final (start, startOpacity) = _stops[i - 1];
      return startOpacity +
          (endOpacity - startOpacity) * (t - start) / (end - start);
    }
    return _stops.last.$2;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var top = 0.0; top < size.height; top += _strip) {
      final middle = (top + _strip / 2).clamp(0.0, size.height);
      paint.color = Color.fromRGBO(0, 0, 0, _opacityAt(middle / size.height));
      canvas.drawRect(
        Rect.fromLTWH(0, top, size.width, _strip.clamp(0, size.height - top)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ScrimPainter oldDelegate) => false;
}

class _HeroContent extends StatelessWidget {
  const _HeroContent({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.viewPaddingOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 10 + safe.top, 16, 24 + safe.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Top(onClose: onClose),
          const Spacer(),
          const _Bottom(),
        ],
      ),
    );
  }
}

/// The close button and the playlist pill.
class _Top extends StatelessWidget {
  const _Top({required this.onClose});

  final VoidCallback onClose;

  static const _closeSize = 44.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Row(
      children: [
        ToxenInteractive(
          onTap: onClose,
          canRequestFocus: false,
          semanticsLabel: "Close the player",
          builder: (context, state) => Container(
            width: _closeSize,
            height: _closeSize,
            decoration: BoxDecoration(
              color: colors.shadowHeavy,
              shape: BoxShape.circle,
              border: Border.all(color: colors.borderSecondary),
            ),
            child: Center(
              child: ToxenIcon(
                "chevron-down",
                size: 22,
                color: colors.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: ListenableBuilder(
            listenable: Playlists.listenable,
            builder: (context, _) {
              final playlist = Playlists.active;
              if (playlist == null) return const SizedBox.shrink();
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: colors.shadowHeavy,
                  borderRadius: BorderRadius.circular(ToxenMetrics.radiusPill),
                  border: Border.all(
                    color: colors.accentColor.withValues(alpha: 0.22),
                  ),
                ),
                child: Text(
                  playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.toxenText.body.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Artist, title, seek bar, times, controls and volume.
class _Bottom extends StatelessWidget {
  const _Bottom();

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final player = services.player;
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    return ListenableBuilder(
      listenable: Listenable.merge([player, Settings.listenable]),
      builder: (context, _) {
        final song = player.current;
        final showMs = Settings.get(SettingKeys.progressBarShowMs);
        final timeStyle = text.copyWith(
          fontSize: 12.5,
          color: colors.textMuted,
          fontFeatures: const [ui.FontFeature.tabularFigures()],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                song?.displayArtist ?? "",
                style: text.copyWith(fontSize: 15, color: colors.textMuted),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Text(
                song == null ? "" : song.title ?? "Unknown Title",
                style: text.copyWith(
                  fontSize: 29,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            _SeekBar(
              position: player.position,
              duration: player.duration,
              onSeek: player.seek,
              fill: services.background.progressFill,
              rect: services.background.progressBarRect,
              bufferedEnd: player.transcodeProgress ?? 0,
              showMs: showMs,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ValueListenableBuilder<Duration>(
                    valueListenable: player.position,
                    builder: (context, position, _) => Text(
                      formatTimestamp(position, showMs: showMs),
                      style: timeStyle,
                    ),
                  ),
                  Text(
                    formatTimestamp(player.duration, showMs: showMs),
                    style: timeStyle,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Control(
                    icon: "arrows-shuffle",
                    label: "Shuffle",
                    size: 24,
                    isOn: player.shuffle,
                    onTap: () => player.shuffle = !player.shuffle,
                  ),
                  _Control(
                    icon: "chevrons-left",
                    label: "Previous",
                    size: 28,
                    onTap: player.playPrev,
                  ),
                  _PlayButton(
                    isPlaying: player.isPlaying,
                    onTap: player.toggle,
                  ),
                  _Control(
                    icon: "chevrons-right",
                    label: "Next",
                    size: 28,
                    onTap: player.playNext,
                  ),
                  _Control(
                    icon: "refresh",
                    label: "Repeat",
                    size: 24,
                    isOn: player.repeat,
                    onTap: () => player.repeat = !player.repeat,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
              child: VolumeSlider(
                volume: player.volume * 100,
                onChanged: (value) => player.volume = value / 100,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The shared [ProgressBar] at the full width of the player, in its touch
/// look (the knob always shows).
class _SeekBar extends StatelessWidget {
  const _SeekBar({
    required this.position,
    required this.duration,
    required this.onSeek,
    required this.fill,
    required this.rect,
    required this.bufferedEnd,
    required this.showMs,
  });

  final ValueListenable<Duration> position;
  final Duration duration;
  final Future<void> Function(Duration target) onSeek;
  final ValueListenable<ProgressFill> fill;
  final ValueNotifier<Rect?> rect;
  final double bufferedEnd;
  final bool showMs;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // The bar takes 95 % of what it is given; give it enough for 100 %
        final width = constraints.maxWidth / ProgressBar.touchWidthFactor;
        // An overflow box takes the biggest size it is given, so the column
        // above can't hand it an unbounded height
        return SizedBox(
          height: ProgressBar.restHeight,
          child: OverflowBox(
            minWidth: width,
            maxWidth: width,
            child: ProgressBar(
              position: position,
              duration: duration,
              onSeek: onSeek,
              fill: fill,
              bufferedEnd: bufferedEnd,
              showMs: showMs,
              isTouch: true,
              rect: rect,
            ),
          ),
        );
      },
    );
  }
}

/// A 52 px glyph of the controls row; on it glows in the accent colour.
class _Control extends StatelessWidget {
  const _Control({
    required this.icon,
    required this.label,
    required this.size,
    required this.onTap,
    this.isOn = false,
  });

  final String icon;
  final String label;
  final double size;
  final VoidCallback onTap;
  final bool isOn;

  static const _box = 52.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final Color color;
    if (isOn) {
      color = colors.accentColor;
    } else if (size < 28) {
      color = colors.textMuted;
    } else {
      color = colors.textSecondary;
    }
    return ToxenInteractive(
      onTap: onTap,
      canRequestFocus: false,
      semanticsLabel: label,
      builder: (context, state) => SizedBox(
        width: _box,
        height: _box,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isOn)
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                child: ToxenIcon(icon, size: size, color: color),
              ),
            ToxenIcon(icon, size: size, color: color),
          ],
        ),
      ),
    );
  }
}

/// The 74 px accent circle.
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.isPlaying, required this.onTap});

  final bool isPlaying;
  final VoidCallback onTap;

  static const _diameter = 74.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenInteractive(
      onTap: onTap,
      canRequestFocus: false,
      semanticsLabel: isPlaying ? "Pause" : "Play",
      builder: (context, state) => Container(
        width: _diameter,
        height: _diameter,
        decoration: BoxDecoration(
          color: colors.accentColor,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: colors.accentColor.withValues(alpha: 0.35),
              blurRadius: 28,
            ),
          ],
        ),
        child: Center(
          child: ToxenIcon(
            isPlaying ? "player-pause" : "player-play",
            size: 30,
            color: colors.textInverse,
          ),
        ),
      ),
    );
  }
}
