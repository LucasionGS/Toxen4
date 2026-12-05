import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_menu.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/platform/window_controller.dart";
import "../../toxen/server/account.dart";
import "../shell/toxen_scope.dart";
import "app_bar_button.dart";
import "app_menu.dart";
import "user_dialog.dart";

/// The title bar (Toxen3 `AppBar.tsx`, `AppBar.scss`, design §4.1): logo,
/// the playing song, the user button and, where the window can be
/// controlled, mini-player, app menu, minimize, maximize and close.
///
/// The bar is the window's drag region and a double click maximizes. It
/// takes no space in fullscreen and in the mini-player (`NAV-13`, `NAV-14`),
/// so the shell mounts it above its body in a column and the body grows by
/// itself. The bar is called `ToxenAppBar` because Material has an `AppBar`.
class ToxenAppBar extends StatelessWidget {
  /// Creates the bar. It reads the services from `ToxenScope`.
  const ToxenAppBar({super.key});

  /// Logo next to the title.
  static const logoSize = 30.0;

  /// Asset of the logo, the green badge with the biohazard skull.
  static const logoAsset = "assets/images/tox128.png";

  /// Title size: Toxen3's `* { font-size: 1.1em !important }` applies to the
  /// group, the `h2` and the `span` inside one another, so the text ends up
  /// at 18 x 1.1^3 px, not the 1.1em the design doc reads from the `h2`.
  static const titleFontSize = 23.96;

  /// Title size in the mobile layout: Toxen3's mobile rule sets the same
  /// three nested elements to `0.95em !important`, so 18 x 0.95^3 px.
  static const mobileTitleFontSize = 15.43;

  /// Title shown before a song plays.
  static const defaultTitle = "Toxen";

  /// Bottom border in the accent colour.
  static const borderWidth = 2.0;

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
    return Container(
      height: ToxenMetrics.appBarHeight,
      decoration: BoxDecoration(
        color: colors.primaryBg,
        border: Border(
          bottom: BorderSide(
            color: colors.accentColor,
            width: ToxenAppBar.borderWidth,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: window.isAvailable
                  ? (_) => window.startDragging()
                  : null,
              onDoubleTap: window.isAvailable ? window.toggleMaximize : null,
              child: ListenableBuilder(
                listenable: services.player,
                builder: (context, _) => _Title(
                  text:
                      services.player.current?.displayName ??
                      ToxenAppBar.defaultTitle,
                ),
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
                icon: "caret-down",
                onPressed: () =>
                    controller.isOpen ? controller.close() : controller.open(),
              ),
            ),
            AppBarButton(icon: "window-minimize", onPressed: window.minimize),
            AppBarButton(icon: "maximize", onPressed: window.toggleMaximize),
            AppBarButton(icon: "x", onPressed: window.close, danger: true),
          ],
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Image.asset(
          ToxenAppBar.logoAsset,
          width: ToxenAppBar.logoSize,
          height: ToxenAppBar.logoSize,
          filterQuality: FilterQuality.medium,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.clip,
            softWrap: false,
            style: context.toxenText.appBarTitle.copyWith(
              fontSize: ToxenLayoutScope.isMobileOf(context)
                  ? ToxenAppBar.mobileTitleFontSize
                  : ToxenAppBar.titleFontSize,
            ),
          ),
        ),
      ],
    );
  }
}
