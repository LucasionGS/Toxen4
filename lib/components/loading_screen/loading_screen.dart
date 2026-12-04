import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/settings.dart";
import "../shell/shell_controller.dart";
import "../shell/toxen_scope.dart";
import "pulsing_logo.dart";

/// The loading screen over the body (Toxen3 `LoadingScreen`, design §1.3 I,
/// `NAV-16`, `DSK-01`): 50 % black with the state of
/// `ShellController.loading` centred, such as "Loading songs... 3/8" and a
/// progress bar, or the pulsing logo and "Buffering...".
///
/// Shows and hides instantly, as Toxen3 does, and blocks the pointer while
/// shown. Place it over the body area.
class LoadingScreen extends StatelessWidget {
  /// Creates the screen.
  const LoadingScreen({super.key});

  static const _scrim = Color(0x80000000);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ShellLoading?>(
      valueListenable: ToxenScope.of(context).shell.loading,
      builder: (context, state, _) {
        if (state == null) return const SizedBox.shrink();
        return ColoredBox(
          color: _scrim,
          child: LayoutBuilder(
            builder: (context, constraints) => Center(
              child: ConstrainedBox(
                // `max-width / max-height: 50vw`
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth / 2,
                  maxHeight: constraints.maxWidth / 2,
                ),
                child: _LoadingContent(state: state),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LoadingContent extends StatelessWidget {
  const _LoadingContent({required this.state});

  final ShellLoading state;

  // A `<p>`: 1em margins and the browser's normal line height
  static const _lineHeight = 1.55;
  static const _paragraphGap = 18.0;

  @override
  Widget build(BuildContext context) {
    final style = context.toxenText.body.copyWith(height: _lineHeight);
    final done = state.done;
    final total = state.total;
    final hasProgress = done != null && total != null;
    return IntrinsicWidth(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: _paragraphGap),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (state.showLogo) ...[
                ListenableBuilder(
                  listenable: Settings.listenable,
                  builder: (context, _) => PulsingLogo(
                    animate: !Settings.get(SettingKeys.lowPerformanceMode),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(child: Text(state.message, style: style)),
            ],
          ),
          if (hasProgress) ...[
            Text("$done/$total", style: style),
            const SizedBox(height: _paragraphGap),
            _ProgressTrack(value: total == 0 ? 0 : done / total),
          ],
        ],
      ),
    );
  }
}

/// A slim progress bar in the music progress bar's resting look.
class _ProgressTrack extends StatelessWidget {
  const _ProgressTrack({required this.value});

  /// Fraction done, 0-1.
  final double value;

  static const _height = 14.0;
  static const _inset = EdgeInsets.symmetric(horizontal: 6);
  static const _track = Color(0x4D000000);

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final radius = BorderRadius.circular(_height / 2);
    return Padding(
      padding: _inset,
      child: Container(
        height: _height,
        decoration: BoxDecoration(
          color: _track,
          borderRadius: radius,
          border: Border.all(color: colors.textSecondary),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value.clamp(0, 1),
            child: ColoredBox(color: colors.textPrimary),
          ),
        ),
      ),
    );
  }
}
