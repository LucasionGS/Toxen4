import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../images/song_cover.dart";

/// The backdrop of the cover and lyrics modes: the song's cover blown up,
/// blurred and dimmed over the theme's background colour, like a phone music
/// player. It covers the live background, so the visualizer isn't drawn
/// behind it unseen.
///
/// Cross-fades when the song changes. In low performance mode the blur and
/// the fade are dropped and the cover is dimmed harder. A song without a
/// background shows the colour alone. Fills its parent.
class NowPlayingBackdrop extends StatelessWidget {
  /// Creates the backdrop for [song].
  const NowPlayingBackdrop({super.key, required this.song});

  /// The playing song, or null for the plain colour.
  final Song? song;

  static const _blurSigma = 36.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final song = this.song;
    return ListenableBuilder(
      listenable: Settings.listenableFor([SettingKeys.lowPerformanceMode]),
      builder: (context, _) {
        final isLow = Settings.get(SettingKeys.lowPerformanceMode);
        final picture = song == null
            ? const SizedBox.expand()
            : _blurred(
                SongCover(
                  key: ValueKey(song.uid),
                  song: song,
                  borderRadius: 0,
                  animate: false,
                ),
                isLow,
              );
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: colors.primaryBg),
            AnimatedSwitcher(
              duration: isLow ? Duration.zero : ToxenMetrics.normal,
              child: KeyedSubtree(key: ValueKey(song?.uid), child: picture),
            ),
            // A solid dim over the picture, then a darker bottom for the
            // controls; solid strips avoid the seams of translucent gradients
            ColoredBox(
              color: colors.primaryBg.withValues(alpha: isLow ? 0.82 : 0.55),
            ),
            const _BottomShade(),
          ],
        );
      },
    );
  }

  // The 160x90 thumbnail stretched over a phone is soft already; the blur
  // hides the stretching. Scaled up so the blurred edges stay off-screen.
  Widget _blurred(Widget cover, bool isLow) {
    if (isLow) return cover;
    return ClipRect(
      child: Transform.scale(
        scale: 1.25,
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(
            sigmaX: _blurSigma,
            sigmaY: _blurSigma,
          ),
          child: cover,
        ),
      ),
    );
  }
}

/// A black shade that deepens over the lower half, where the controls sit.
class _BottomShade extends StatelessWidget {
  const _BottomShade();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand(child: CustomPaint(painter: _ShadePainter()));
  }
}

class _ShadePainter extends CustomPainter {
  const _ShadePainter();

  static const _strip = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var top = size.height * 0.45; top < size.height; top += _strip) {
      final t = (top - size.height * 0.45) / (size.height * 0.55);
      paint.color = Color.fromRGBO(0, 0, 0, 0.45 * t);
      canvas.drawRect(Rect.fromLTWH(0, top, size.width, _strip), paint);
    }
  }

  @override
  bool shouldRepaint(_ShadePainter oldDelegate) => false;
}
