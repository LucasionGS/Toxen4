import "package:flutter/widgets.dart";

import "../../toxen/settings_resolver.dart";
import "../shell/toxen_scope.dart";
import "subtitle_span.dart";

/// The current subtitle cue over the background (Toxen3 `Subtitles.tsx` and
/// `Subtitles.scss`; `SUB-05`, `SUB-07`, `SUB-08`, design §4.21).
///
/// Fills its parent and ignores pointers; the background stack puts it above
/// the background image and below the visualizer. Reads
/// `ToxenScope.of(context).subtitles` and `.shell`, and rebuilds only when
/// the cue or the idle state changes. The text is centred, at most half the
/// width (Toxen3's shrink-to-fit box starts at 50 %), and sits 20 % from the
/// bottom, 10 % when the UI is idle, 25 % in the mini-player, or where the
/// cue's `verticalPosition` says, moving over 0.5 s.
class SubtitlesOverlay extends StatelessWidget {
  /// Creates the overlay.
  const SubtitlesOverlay({
    super.key,
    this.hidden,
    this.miniplayer = false,
    this.bottomInset = 0,
  });

  /// How long the text takes to move between positions.
  static const moveDuration = Duration(milliseconds: 500);

  /// Where the text sits by default, % from the bottom.
  static const defaultPosition = 20.0;

  /// Where it sits while the UI is idle, % from the bottom.
  static const idlePosition = 10.0;

  /// Where it sits in the mini-player, % from the bottom.
  static const miniplayerPosition = 25.0;

  /// The widest the text gets, as a fraction of the width.
  static const maxWidthFraction = 0.5;

  /// Whether to draw nothing because the floating title shows the subtitles
  /// (`SUB-07`); `null` = read `useFloatingTitleSubtitles` from the settings
  /// whenever the cue changes. The background stack passes the value it has
  /// already resolved for the frame.
  final bool? hidden;

  /// Whether the window is the mini-player: 16 px text at 25 %.
  final bool miniplayer;

  /// Space kept free under the text, px, added to the percentage (the mobile
  /// tab bar's height, `MOB-01`).
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final controller = services.subtitles;
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          controller.current,
          services.shell.isIdle,
        ]),
        builder: (context, _) {
          final cue = controller.current.value;
          final style = controller.currentStyle;
          final isHidden =
              cue == null ||
              (hidden ??
                  SettingsResolver.resolve(
                    ResolverKeys.useFloatingTitleSubtitles,
                  ));
          final position =
              style.verticalPosition ??
              (miniplayer
                  ? miniplayerPosition
                  : services.shell.isIdle.value
                  ? idlePosition
                  : defaultPosition);

          return LayoutBuilder(
            builder: (context, constraints) {
              return Align(
                alignment: Alignment.bottomCenter,
                child: AnimatedPadding(
                  duration: moveDuration,
                  curve: Curves.easeInOut,
                  padding: EdgeInsets.only(
                    bottom:
                        bottomInset + constraints.maxHeight * position / 100,
                  ),
                  child: isHidden
                      ? const SizedBox.shrink()
                      : ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth * maxWidthFraction,
                          ),
                          child: Text.rich(
                            buildSubtitleSpan(
                              cue,
                              style,
                              miniplayer: miniplayer,
                            ),
                            textAlign: TextAlign.center,
                            strutStyle: StrutStyle(
                              fontSize: miniplayer
                                  ? SubtitleDefaults.miniplayerFontSize
                                  : SubtitleDefaults.fontSize,
                              height: SubtitleDefaults.lineHeight,
                              fontFamily: SubtitleDefaults.family,
                            ),
                          ),
                        ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
