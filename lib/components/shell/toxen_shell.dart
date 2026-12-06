import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/interaction_mode.dart";
import "../../toxen/settings.dart";
import "../app_bar/toxen_app_bar.dart";
import "../background/background_stack.dart";
import "../loading_screen/loading_screen.dart";
import "../mobile/mobile_shell.dart";
import "../music_controls/music_controls.dart";
import "../sidepanel/sidepanel.dart";
import "../storyboard_editor/storyboard_editor.dart";
import "../subtitle_editor/subtitle_editor.dart";
import "toxen_scope.dart";

/// The app below `MaterialApp`: picks the desktop or mobile layout and stacks the background, panels, controls and overlays (Toxen3 `ToxenApp.tsx:784-986`; NAV-01-NAV-10, NAV-15, MOB-01).
///
/// Reads services with `ToxenScope.of(context)`.
class ToxenShell extends StatelessWidget {
  /// Creates the widget. [layout] forces a layout (screenshots); by default
  /// the platform decides.
  const ToxenShell({super.key, this.layout = ShellLayout.auto});

  /// Which layout to show.
  final ShellLayout layout;

  /// Whether [layout] means the mobile layout here: on phones, and on web
  /// under 768 px wide when [layout] is auto.
  static bool isMobileFor(BuildContext context, ShellLayout layout) {
    final platform = ToxenScope.of(context).platform;
    return switch (layout) {
      ShellLayout.desktop => false,
      ShellLayout.mobile => true,
      // Desktop never switches (MOB-07); web switches under 768 px (§1.6)
      ShellLayout.auto =>
        platform.isMobile ||
            (platform.isWeb &&
                MediaQuery.sizeOf(context).width <=
                    ToxenMetrics.mobileBreakpoint),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = isMobileFor(context, layout);
    return Material(
      color: context.toxenColors.primaryBg,
      child: ToxenLayoutScope(
        isMobile: isMobile,
        child: _IdleDetector(
          hidesCursor: !isMobile,
          child: isMobile ? const MobileShell() : const _DesktopShell(),
        ),
      ),
    );
  }
}

/// Which layout [ToxenShell] shows.
enum ShellLayout {
  /// Mobile on phones and narrow web windows, desktop elsewhere.
  auto,

  /// Always the desktop layout.
  desktop,

  /// Always the mobile layout.
  mobile,
}

/// The desktop layer stack (design §1.2): [ToxenAppBar] on top, and the body
/// under it holds the background, music controls, Menu toggle, sidepanel
/// and loading screen, back to front. The bar takes no space in fullscreen
/// and the mini-player, so the body grows to the whole window there.
class _DesktopShell extends StatelessWidget {
  const _DesktopShell();

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final shell = services.shell;
    final body = LayoutBuilder(
      builder: (context, constraints) {
        final body = constraints.biggest;
        final window = MediaQuery.sizeOf(context);
        final controlsWidth =
            body.width * _controlsWidthFactor - _controlsWidthInset;
        final controls = MusicControls(
          player: services.player,
          fill: services.background.progressFill,
          barRect: services.background.progressBarRect,
        );
        return Stack(
          children: [
            // The storyboard editor previews in its own stack, and only one
            // may tick the scene
            Positioned.fill(
              child: ListenableBuilder(
                listenable: shell,
                builder: (context, _) =>
                    shell.mode == InteractionMode.storyboardEditor
                    ? const SizedBox.shrink()
                    : BackgroundStack(scene: services.background),
              ),
            ),
            const Positioned.fill(child: StoryboardEditor()),
            // The mini-player docks the controls full width at the bottom
            Positioned.fill(
              child: ListenableBuilder(
                listenable: Listenable.merge([shell, services.platform.window]),
                builder: (context, _) => Stack(
                  children: [
                    // The editor has its own transport
                    if (shell.mode != InteractionMode.storyboardEditor) ...[
                      if (services.platform.window.isMiniplayer)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: controls,
                        )
                      else
                        Positioned(
                          left: (body.width - controlsWidth) / 2,
                          width: controlsWidth,
                          bottom: window.height * _controlsBottomFactor,
                          child: controls,
                        ),
                    ],
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  shell,
                  Settings.listenable,
                  services.platform.window,
                ]),
                builder: (context, _) => Stack(
                  children: [
                    if (!Settings.get(SettingKeys.exposePanelIcons))
                      const Positioned(top: 0, left: 0, child: _MenuToggle()),
                    // `body[miniplayer] .sidepanel { display: none }`
                    if (!shell.isPanelHidden &&
                        !services.platform.window.isMiniplayer)
                      const Positioned.fill(child: Sidepanel()),
                    if (shell.mode == InteractionMode.subtitlesEditor)
                      const Positioned.fill(child: SubtitleEditor()),
                  ],
                ),
              ),
            ),
            // Above the panel too (`z-index: 1` over the panel's `auto`)
            const Positioned.fill(child: LoadingScreen()),
          ],
        );
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ToxenAppBar(),
        Expanded(child: body),
      ],
    );
  }

  // `.toxen-music-controls`: `calc(95% - 128px)` wide, `bottom: 3vh`
  static const _controlsWidthFactor = 0.95;
  static const _controlsWidthInset = 128.0;
  static const _controlsBottomFactor = 0.03;
}

/// "☰ Menu" in the top-left corner when the strip isn't exposed
/// (`ToxenApp.tsx:805-809`, `ToxenApp.scss:63-84`); toggles the panel and
/// hides instantly while idle.
class _MenuToggle extends StatelessWidget {
  const _MenuToggle();

  static const _iconSize = 48.0;
  static const _labelSize = 24.0;
  static const _labelPadding = EdgeInsets.all(8);
  // The leading `&nbsp;` and the line box around the 48 px glyph
  static const _offset = EdgeInsets.only(left: 12, top: 10);
  // `vertical-align: 10px` of the label in that line box
  static const _labelDrop = EdgeInsets.only(top: 10);

  @override
  Widget build(BuildContext context) {
    final shell = ToxenScope.of(context).shell;
    final colors = context.toxenColors;
    return ValueListenableBuilder<bool>(
      valueListenable: shell.isIdle,
      builder: (context, idle, child) =>
          Opacity(opacity: idle ? 0 : 1, child: child),
      child: ToxenInteractive(
        onTap: shell.togglePanel,
        semanticsLabel: "Menu",
        builder: (context, state) => AnimatedSlide(
          offset: Offset(0, state.hovered ? -0.05 : 0),
          duration: ToxenMetrics.fast,
          curve: Curves.easeInOut,
          child: _MenuToggleBody(
            color: colors.textPrimary,
            hovered: state.hovered,
          ),
        ),
      ),
    );
  }
}

class _MenuToggleBody extends StatelessWidget {
  const _MenuToggleBody({required this.color, required this.hovered});

  final Color color;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final glow = hovered
        ? const [
            Shadow(
              color: Color(0xFFFFFFFF),
              offset: Offset(3, 3),
              blurRadius: 5,
            ),
          ]
        : null;
    return Padding(
      padding: _MenuToggle._offset,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ToxenIcon("menu-2", size: _MenuToggle._iconSize, color: color),
          Padding(
            padding: _MenuToggle._labelPadding.add(_MenuToggle._labelDrop),
            child: Text(
              "Menu",
              style: TextStyle(
                color: color,
                fontSize: _MenuToggle._labelSize,
                height: 1,
                shadows: glow,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Marks the shell active on every pointer move and press, and hides the
/// mouse cursor while idle on desktop (`NAV-15`, `app.tsx:186-211`).
class _IdleDetector extends StatelessWidget {
  const _IdleDetector({required this.hidesCursor, required this.child});

  final bool hidesCursor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shell = ToxenScope.of(context).shell;
    final detector = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerHover: (_) => shell.markActive(),
      onPointerMove: (_) => shell.markActive(),
      onPointerDown: (_) => shell.markActive(),
      child: child,
    );
    if (!hidesCursor) return detector;
    return ValueListenableBuilder<bool>(
      valueListenable: shell.isIdle,
      builder: (context, idle, child) => MouseRegion(
        cursor: idle ? SystemMouseCursors.none : MouseCursor.defer,
        child: child,
      ),
      child: detector,
    );
  }
}
