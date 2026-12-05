import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/settings.dart";
import "../background/background_scene.dart";
import "../music_controls/progress_bar.dart";
import "../music_controls/time_format.dart";
import "../music_controls/volume_slider.dart";
import "../shell/toxen_scope.dart";
import "mobile_haptics.dart";

/// The seek bar with its times, and the shuffle, previous, play/pause, next
/// and repeat row, shared by every mode of the Now playing screen.
///
/// Reads the player from `ToxenScope.of(context)`; the seek bar reports its
/// rectangle to the Progress Bar visualizer style, so build it only while the
/// screen is on show. Controls are 52 px boxes.
class NowPlayingTransport extends StatelessWidget {
  /// Creates the seek bar and the controls.
  const NowPlayingTransport({super.key, this.controlsMaxWidth});

  /// Widest the row of controls grows, centred under a wider seek bar; null
  /// spreads it over the whole width.
  final double? controlsMaxWidth;

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final player = services.player;
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    return ListenableBuilder(
      listenable: Listenable.merge([
        player,
        Settings.listenableFor([SettingKeys.progressBarShowMs]),
      ]),
      builder: (context, _) {
        final showMs = Settings.get(SettingKeys.progressBarShowMs);
        final timeStyle = text.copyWith(
          fontSize: 12.5,
          color: colors.textMuted,
          fontFeatures: const [ui.FontFeature.tabularFigures()],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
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
            _centred(
              controlsMaxWidth,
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
                      onTap: () {
                        MobileHaptics.light(context);
                        player.toggle();
                      },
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
            ),
          ],
        );
      },
    );
  }

  static Widget _centred(double? maxWidth, Widget child) {
    if (maxWidth == null) return child;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// The volume slider of the Now playing screen. Phones have volume keys, so it
/// is empty on Android and iOS and shows on the forced mobile layout of a
/// desktop.
class NowPlayingVolume extends StatelessWidget {
  /// Creates the slider.
  const NowPlayingVolume({super.key});

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    if (services.platform.isMobile) return const SizedBox.shrink();
    final player = services.player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
        child: VolumeSlider(
          volume: player.volume * 100,
          onChanged: (value) => player.volume = value / 100,
        ),
      ),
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
