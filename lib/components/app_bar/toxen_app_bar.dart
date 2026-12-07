import "dart:math";

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_menu.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_motion_scope.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/platform/window_controller.dart";
import "../../toxen/server/account.dart";
import "../shell/toxen_scope.dart";
import "app_bar_button.dart";
import "app_menu.dart";
import "user_dialog.dart";

/// The title bar (Toxen3 `AppBar.tsx`, design §4.1): logo, the playing song,
/// the user button and, where the window can be controlled, mini-player, app
/// menu and the window controls in a group of their own.
///
/// The bar is the window's drag region and a double click maximizes. It
/// takes no space in fullscreen and in the mini-player (`NAV-13`, `NAV-14`),
/// so the shell mounts it above its body in a column and the body grows by
/// itself. The bar is called `ToxenAppBar` because Material has an `AppBar`.
class ToxenAppBar extends StatelessWidget {
  /// Creates the bar. It reads the services from `ToxenScope`.
  const ToxenAppBar({super.key});

  /// Logo next to the title.
  static const logoSize = 20.0;

  /// Asset of the logo, the green badge with the biohazard skull.
  static const logoAsset = "assets/images/tox128.png";

  /// Title size on a desktop.
  static const titleFontSize = 15.0;

  /// Title size in the mobile layout.
  static const mobileTitleFontSize = 14.0;

  /// Title shown before a song plays.
  static const defaultTitle = "Toxen";

  /// Height of the accent line along the bottom.
  static const borderWidth = 2.0;

  /// Time of the title's fade when the song changes.
  static const titleFade = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final window = services.platform.window;
    return ListenableBuilder(
      listenable: window,
      builder: (context, _) {
        if (window.isFullscreen || window.isMiniplayer) {
          return const SizedBox.shrink();
        }
        return _Bar(window: window);
      },
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.window});

  final WindowController window;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final services = ToxenScope.of(context);
    final isMac = defaultTargetPlatform == TargetPlatform.macOS;
    final accent = colors.accentColor;
    return SizedBox(
      height: ToxenMetrics.appBarHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // A slight lift at the top, settling into the theme's background
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(colors.primaryBg, const Color(0xFFFFFFFF), 0.04)!,
                  colors.primaryBg,
                ],
              ),
            ),
          ),
          // The accent line, strongest under the logo and title
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: ToxenAppBar.borderWidth,
            child: CustomPaint(
              painter: _AccentLinePainter(
                accent: accent,
                background: colors.primaryBg,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(
              bottom: ToxenAppBar.borderWidth,
              right: ToxenMetrics.space4,
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: window.isAvailable
                        ? (_) => window.startDragging()
                        : null,
                    onDoubleTap: window.isAvailable
                        ? window.toggleMaximize
                        : null,
                    child: ListenableBuilder(
                      listenable: services.player,
                      builder: (context, _) {
                        final song = services.player.current;
                        return _Title(
                          artist: song?.displayArtist,
                          title: song == null
                              ? ToxenAppBar.defaultTitle
                              : song.title ?? "Unknown Title",
                        );
                      },
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: Account.listenable,
                  builder: (context, _) => AppBarButton(
                    icon: "user-circle",
                    tooltip: Account.user?.name,
                    onPressed: () => showUserDialog(context),
                  ),
                ),
                if (window.isAvailable) ...[
                  AppBarButton(
                    icon: "minimize",
                    tooltip: "Enable Mini-player",
                    onPressed: window.toggleMiniplayer,
                  ),
                  ToxenMenu(
                    entries: buildAppMenuEntries(services, isMac: isMac),
                    builder: (context, controller) => AppBarButton(
                      icon: "chevron-down",
                      onPressed: () => controller.isOpen
                          ? controller.close()
                          : controller.open(),
                    ),
                  ),
                  const _GroupDivider(),
                  AppBarButton(icon: "minus", onPressed: window.minimize),
                  AppBarButton(
                    icon: window.isMaximized ? "copy" : "window-maximize",
                    onPressed: window.toggleMaximize,
                  ),
                  AppBarButton(
                    icon: "x",
                    onPressed: window.close,
                    danger: true,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The accent line along the bar's bottom, fading from the full accent at
/// the left into the background towards the right.
///
/// Drawn as short solid segments: a horizontal gradient on a rect this thin
/// comes out as one flat colour on some Linux renderers (llvmpipe).
class _AccentLinePainter extends CustomPainter {
  const _AccentLinePainter({required this.accent, required this.background});

  final Color accent;
  final Color background;

  static const _segmentWidth = 8.0;

  // Strength of the accent at [t] across the bar: full, then easing to 15 %
  double _strength(double t) => 1 - 0.85 * Curves.easeInOut.transform(t);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final paint = Paint();
    for (var x = 0.0; x < size.width; x += _segmentWidth) {
      final width = min(_segmentWidth, size.width - x);
      paint.color = Color.lerp(
        background,
        accent,
        _strength((x + width / 2) / size.width),
      )!;
      canvas.drawRect(Rect.fromLTWH(x, 0, width, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_AccentLinePainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.background != background;
}

/// The thin line between the app's buttons and the window controls.
class _GroupDivider extends StatelessWidget {
  const _GroupDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ToxenMetrics.space6),
      child: SizedBox(
        width: 1,
        height: 16,
        child: ColoredBox(color: context.toxenColors.borderSecondary),
      ),
    );
  }
}

/// The logo and the playing song: the artist muted, the title bright, fading
/// over when the song changes.
class _Title extends StatelessWidget {
  const _Title({required this.artist, required this.title});

  /// Artist of the playing song; null before a song plays.
  final String? artist;

  /// Title of the playing song, or [ToxenAppBar.defaultTitle].
  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final style = context.toxenText.appBarTitle.copyWith(
      fontSize: ToxenLayoutScope.isMobileOf(context)
          ? ToxenAppBar.mobileTitleFontSize
          : ToxenAppBar.titleFontSize,
    );
    final muted = style.copyWith(
      color: colors.textSecondary,
      fontWeight: FontWeight.w500,
    );
    final artist = this.artist;
    final fade = ToxenMotionScope.reducedOf(context)
        ? Duration.zero
        : ToxenAppBar.titleFade;
    return Padding(
      padding: const EdgeInsets.only(left: ToxenMetrics.space8),
      child: Row(
        children: [
          Image.asset(
            ToxenAppBar.logoAsset,
            width: ToxenAppBar.logoSize,
            height: ToxenAppBar.logoSize,
            filterQuality: FilterQuality.medium,
          ),
          const SizedBox(width: ToxenMetrics.space10),
          Expanded(
            child: AnimatedSwitcher(
              duration: fade,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
              child: Text.rich(
                key: ValueKey("$artist\u0000$title"),
                TextSpan(
                  children: [
                    if (artist != null) ...[
                      TextSpan(text: artist, style: muted),
                      TextSpan(
                        text: "  \u2014  ",
                        style: muted.copyWith(
                          color: colors.textMuted,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                    TextSpan(text: title),
                  ],
                ),
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
