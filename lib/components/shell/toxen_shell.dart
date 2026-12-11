import "dart:math" as math;

import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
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
import "../live_pads/live_pads_overlay.dart";
import "../loading_screen/loading_screen.dart";
import "../mobile/mobile_shell.dart";
import "../music_controls/music_controls.dart";
import "../notifications/notify.dart";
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
/// under it holds the background, Menu toggle, sidepanel, music controls
/// and loading screen, back to front. The controls sit beside the open
/// panel, above its click-to-close backdrop, so playback stays in reach
/// while a section is open. The bar takes no space in fullscreen and the
/// mini-player, so the body grows to the whole window there.
class _DesktopShell extends StatelessWidget {
  const _DesktopShell();

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final shell = services.shell;
    final body = LayoutBuilder(
      builder: (context, constraints) {
        final body = constraints.biggest;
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
            Positioned.fill(child: _DesktopControls(body: body)),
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
}

/// The music controls of the desktop body: `calc(95% - 128px)` of the area
/// the sidepanel leaves free, centred in it and 3 vh from the bottom, or the
/// full width at the bottom in the mini-player. They follow the panel's
/// slide and resize frame by frame (`ShellController.panelOpenFraction`),
/// fade out when the open panel leaves them too little room, and step aside
/// for the editors, which have their own transport.
///
/// Toasts sit above them: their top goes to `Notify.bottomInset`.
class _DesktopControls extends StatefulWidget {
  const _DesktopControls({required this.body});

  /// Size of the body the controls are laid out in.
  final Size body;

  @override
  State<_DesktopControls> createState() => _DesktopControlsState();
}

class _DesktopControlsState extends State<_DesktopControls> {
  // `.toxen-music-controls`: `calc(95% - 128px)` wide, `bottom: 3vh`
  static const _widthFactor = 0.95;
  static const _widthInset = 128.0;
  static const _bottomFactor = 0.03;

  // Narrowest the controls get beside the panel: the button row and the
  // times with the volume between them. With less room they fade out, as
  // the panel all but fills the body
  static const _minWidth = 360.0;

  // Only the panel settings the free area depends on
  final _panelSettings = Settings.listenableFor(const [
    SettingKeys.panelWidth,
    SettingKeys.panelDirection,
    SettingKeys.panelVerticalTransition,
  ]);

  Widget? _controls;
  double _height = 0;
  double _bottom = 0;
  bool _isShown = false;
  bool _fits = true;

  @override
  void dispose() {
    Notify.bottomInset.value = 0;
    super.dispose();
  }

  void _onHeight(double height) {
    _height = height;
    _publishInset();
  }

  // Set after the frame, as the controls are laid out in it
  void _publishInset() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Faded-out controls leave the toasts nothing to clear
      Notify.bottomInset.value = _isShown && _fits ? _bottom + _height : 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final shell = services.shell;
    final window = services.platform.window;
    final windowHeight = MediaQuery.sizeOf(context).height;
    // One instance, so the panel's slide moves the controls without
    // rebuilding them
    final controls = _controls ??= _HeightReporter(
      onHeight: _onHeight,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LivePadsOverlay(),
          MusicControls(
            player: services.player,
            fill: services.background.progressFill,
            barRect: services.background.progressBarRect,
          ),
        ],
      ),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([
        shell,
        window,
        _panelSettings,
        shell.panelOpenFraction,
        shell.panelDragWidth,
      ]),
      builder: (context, _) {
        final isShown =
            shell.mode != InteractionMode.storyboardEditor &&
            shell.mode != InteractionMode.subtitlesEditor;
        final bottom = window.isMiniplayer ? 0.0 : windowHeight * _bottomFactor;
        if (isShown != _isShown || bottom != _bottom) {
          _isShown = isShown;
          _bottom = bottom;
          _publishInset();
        }
        if (!isShown) return const SizedBox.shrink();
        if (window.isMiniplayer) {
          return Stack(
            children: [
              Positioned(left: 0, right: 0, bottom: 0, child: controls),
            ],
          );
        }
        final body = widget.body;
        final openWidth = Sidepanel.openWidthFor(
          body,
          shell.panelDragWidth.value ?? Settings.get(SettingKeys.panelWidth),
        );
        final fraction = shell.panelOpenFraction.value.clamp(0.0, 1.0);
        // A vertical panel rises at its full width, so the controls move
        // aside at once (animated) instead of with the slide
        final isVertical = Settings.get(SettingKeys.panelVerticalTransition);
        final cover = shell.isPanelHidden
            ? 0.0
            : isVertical
            ? (fraction > 0 ? openWidth : 0.0)
            : openWidth * fraction;
        final isRight = Settings.get(SettingKeys.panelDirection) == "right";
        final free = body.width - cover;
        final width = math.max(
          free * _widthFactor - _widthInset,
          math.min(_minWidth, body.width),
        );
        final start = isRight ? 0.0 : cover;
        final left = (start + (free - width) / 2)
            .clamp(0.0, math.max(0.0, body.width - width))
            .toDouble();
        final fits = cover == 0 || free >= _minWidth;
        if (fits != _fits) {
          _fits = fits;
          _publishInset();
        }
        return Stack(
          children: [
            AnimatedPositioned(
              duration: isVertical ? ToxenMetrics.fast : Duration.zero,
              curve: Curves.easeOut,
              left: left,
              width: width,
              bottom: bottom,
              child: IgnorePointer(
                ignoring: !fits,
                child: AnimatedOpacity(
                  opacity: fits ? 1 : 0,
                  duration: ToxenMetrics.fast,
                  child: controls,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Reports its child's height after each layout that changes it.
class _HeightReporter extends SingleChildRenderObjectWidget {
  const _HeightReporter({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReporter(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeightReporter renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderHeightReporter extends RenderProxyBox {
  _RenderHeightReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _height;

  @override
  void performLayout() {
    super.performLayout();
    if (size.height == _height) return;
    _height = size.height;
    onHeight(size.height);
  }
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
