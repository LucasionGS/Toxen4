import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/settings.dart";
import "../background/background_scene.dart";
import "../shell/toxen_scope.dart";
import "progress_bar.dart";
import "time_format.dart";
import "volume_slider.dart";

/// The controls over the visualizer: shuffle, previous, play/pause, next and
/// repeat, the seek bar, the times and the volume (Toxen3 `MusicControls.tsx`,
/// design §1.5; `PB-09`-`PB-13`, `THM-09`).
///
/// The shell places it: centred, `calc(95% - 128px)` wide, 3 vh from the
/// bottom. In the mini-player ([isMiniplayer], or the window's state when
/// null) the row also has the maximize button and a drag handle, with
/// smaller buttons; the shell then gives it the full width at the bottom.
/// While the shell is idle the buttons and times hide and the bar slides
/// away (`NAV-11`).
///
/// Rebuilds on [player] and the settings; the position only reaches the bar
/// and the time label. Reads the shell and the window from [ToxenScope] when
/// there is one.
class MusicControls extends StatelessWidget {
  /// Creates the controls for [player].
  const MusicControls({
    super.key,
    required this.player,
    this.fill,
    this.barRect,
    this.isMiniplayer,
  });

  /// The player the buttons drive.
  final MusicPlayerController player;

  /// The progress bar colour, `BackgroundScene.progressFill` (`PB-11`);
  /// white when null.
  final ValueListenable<ProgressFill>? fill;

  /// Receives the progress bar's rectangle for the Progress Bar visualizer
  /// style, `BackgroundScene.progressBarRect`.
  final ValueNotifier<Rect?>? barRect;

  /// Whether to draw the mini-player variant; null = follow the window.
  final bool? isMiniplayer;

  static final _neverIdle = ValueNotifier<bool>(false);

  // `.toxen-music-controls`: padding 8
  static const _padding = 8.0;
  // The time labels sit 5 % in, the volume block is 20 % wide
  static const _timeInsetFactor = 0.05;
  static const _volumeWidthFactor = 0.2;
  // `margin-top: 1rem`
  static const _volumeTop = 18.0;

  @override
  Widget build(BuildContext context) {
    final services = context
        .getInheritedWidgetOfExactType<ToxenScope>()
        ?.services;
    final window = services?.platform.window;
    // The mini-player is a smaller window, so a resize also rebuilds this
    MediaQuery.sizeOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([player, Settings.listenable, ?window]),
      builder: (context, _) {
        final isMini = isMiniplayer ?? window?.isMiniplayer ?? false;
        return ValueListenableBuilder<bool>(
          valueListenable: services?.shell.isIdle ?? _neverIdle,
          builder: (context, isIdle, _) =>
              _buildControls(context, isMini: isMini, isIdle: isIdle),
        );
      },
    );
  }

  Widget _buildControls(
    BuildContext context, {
    required bool isMini,
    required bool isIdle,
  }) {
    final showMs = Settings.get(SettingKeys.progressBarShowMs);
    final textStyle = context.toxenText.body.copyWith(
      shadows: const [
        Shadow(color: Color(0xFF000000), offset: Offset(1, 1), blurRadius: 1),
      ],
    );
    final hideBar = isMini && isIdle;
    return Padding(
      padding: const EdgeInsets.all(_padding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _IdleHidden(
            isIdle: isIdle,
            child: _buildButtons(context, isMini: isMini),
          ),
          if (!hideBar)
            ProgressBar(
              position: player.position,
              duration: player.duration,
              onSeek: player.seek,
              fill: fill,
              bufferedEnd: player.transcodeProgress ?? 0,
              showMs: showMs,
              isHidden: isIdle,
              rect: barRect,
            ),
          _IdleHidden(
            isIdle: isIdle,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: width * _timeInsetFactor),
                    ValueListenableBuilder<Duration>(
                      valueListenable: player.position,
                      builder: (context, position, _) => Text(
                        formatTimestamp(position, showMs: showMs),
                        style: textStyle,
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: width * _volumeWidthFactor,
                      child: Padding(
                        padding: const EdgeInsets.only(top: _volumeTop),
                        child: VolumeSlider(
                          volume: player.volume * 100,
                          onChanged: (value) => player.volume = value / 100,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      formatTimestamp(player.duration, showMs: showMs),
                      style: textStyle,
                    ),
                    SizedBox(width: width * _timeInsetFactor),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildButtons(BuildContext context, {required bool isMini}) {
    final window = context
        .getInheritedWidgetOfExactType<ToxenScope>()
        ?.services
        .platform
        .window;
    final size = isMini ? _ControlButton.miniSize : _ControlButton.fullSize;
    final margin = isMini
        ? _ControlButton.miniMargin
        : _ControlButton.fullMargin;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isMini)
          _ControlButton(
            icon: "window-maximize",
            label: "Leave the mini-player",
            size: size,
            margin: margin,
            onPressed: window?.toggleMiniplayer,
          ),
        _ControlButton(
          icon: "arrows-shuffle",
          label: "Shuffle",
          size: size,
          margin: margin,
          isOn: player.shuffle,
          onPressed: () => player.shuffle = !player.shuffle,
        ),
        _ControlButton(
          icon: "chevrons-left",
          label: "Previous",
          size: size,
          margin: margin,
          onPressed: player.playPrev,
        ),
        _ControlButton(
          icon: player.isPlaying ? "player-pause" : "player-play",
          label: player.isPlaying ? "Pause" : "Play",
          size: size,
          margin: margin,
          onPressed: player.toggle,
        ),
        _ControlButton(
          icon: "chevrons-right",
          label: "Next",
          size: size,
          margin: margin,
          onPressed: player.playNext,
        ),
        _ControlButton(
          icon: "refresh",
          label: "Repeat",
          size: size,
          margin: margin,
          isOn: player.repeat,
          onPressed: () => player.repeat = !player.repeat,
        ),
        if (isMini)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => window?.startDragging(),
            child: MouseRegion(
              cursor: SystemMouseCursors.move,
              child: _ControlButton(
                icon: "arrows-move",
                label: "Move the window",
                size: size,
                margin: margin,
              ),
            ),
          ),
      ],
    );
  }
}

/// Hides [child] while idle without changing the layout (`.hide-on-inactive`).
class _IdleHidden extends StatelessWidget {
  const _IdleHidden({required this.isIdle, required this.child});

  final bool isIdle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: isIdle,
      child: Opacity(opacity: isIdle ? 0 : 1, child: child),
    );
  }
}

/// One glyph of the button row (`.ctrl-btn`): a shadow under it, a 2 px
/// accent outline when [isOn], and on hover a lift with an accent glow.
class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.margin,
    this.onPressed,
    this.isOn = false,
  });

  final String icon;
  final String label;
  final double size;
  final double margin;
  final VoidCallback? onPressed;
  final bool isOn;

  /// Glyph size and margin of the full-size row.
  static const double fullSize = 32;
  static const double fullMargin = 8;

  /// Glyph size and margin of the mini-player row.
  static const double miniSize = 24;
  static const double miniMargin = 4;

  // `drop-shadow(±2px ±2px 1px accent)` four times
  static const _outline = [
    Offset(2, 2),
    Offset(-2, 2),
    Offset(2, -2),
    Offset(-2, -2),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenInteractive(
      onTap: onPressed,
      enabled: onPressed != null,
      canRequestFocus: false,
      semanticsLabel: label,
      builder: (context, state) {
        final lift = state.isHot ? -size * 0.1 : 0.0;
        return Padding(
          padding: EdgeInsets.all(margin),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            transform: Matrix4.translationValues(0, lift, 0),
            width: size,
            height: size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (state.isHot)
                  ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                    child: ToxenIcon(
                      icon,
                      size: size,
                      color: colors.accentColor,
                    ),
                  ),
                Transform.translate(
                  offset: const Offset(1, 1),
                  child: ToxenIcon(
                    icon,
                    size: size,
                    color: const Color(0xFF000000),
                  ),
                ),
                if (isOn)
                  for (final offset in _outline)
                    Transform.translate(
                      offset: offset,
                      child: ToxenIcon(
                        icon,
                        size: size,
                        color: colors.accentColor,
                      ),
                    ),
                ToxenIcon(icon, size: size, color: colors.textSecondary),
              ],
            ),
          ),
        );
      },
    );
  }
}
