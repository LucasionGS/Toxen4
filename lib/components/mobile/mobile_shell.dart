import "dart:async";

import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_motion_scope.dart";
import "../../toxen/interaction_mode.dart";
import "../../toxen/settings.dart";
import "../app_bar/toxen_app_bar.dart";
import "../background/background_stack.dart";
import "../live_pads/live_pads_overlay.dart";
import "../loading_screen/loading_screen.dart";
import "../notifications/notify.dart";
import "../shell/shell_controller.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_content.dart";
import "../sidepanel/sidepanel_image.dart";
import "../sidepanel/sidepanel_sections.dart";
import "../storyboard_editor/storyboard_editor.dart";
import "../subtitle_editor/subtitle_editor.dart";
import "fold_posture.dart";
import "hero_player.dart";
import "mini_player.dart";
import "mobile_back_scope.dart";
import "mobile_form_factor.dart";
import "mobile_more_sheet.dart";
import "mobile_nav_bar.dart";
import "mobile_nav_rail.dart";
import "mobile_surfaces.dart";
import "mobile_ui_controller.dart";
import "now_playing_mode.dart";
import "now_playing_pane.dart";

/// The mobile layout: tab bar, More sheet, mini player and hero player (Toxen3 `MobileUI/*`; MOB-01-MOB-06, B-16).
///
/// Arranged by [MobileFormFactor]: upright phones get the bottom tab bar, a
/// phone on its side or a narrow tablet gets the [MobileNavRail], and a wide
/// tablet shows the open section and [NowPlayingPane] side by side.
///
/// Back to front under the app bar: the background, the panel, the
/// mini-player, the tabs, the More sheet, the hero player and the loading
/// screen. The app draws edge to edge: the app bar reaches up behind the
/// status bar and the system insets keep the controls clear of the
/// navigation bar and display cutouts. Reads services with
/// `ToxenScope.of(context)`; Android back goes through [MobileBackScope].
class MobileShell extends StatefulWidget {
  /// Creates the widget.
  const MobileShell({super.key});

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  // `.mobile-navbar`, `.mobile-mini-player`: `transition: opacity` 0.3 s
  static const _barsFade = ToxenMetrics.normal;

  // Width of the section pane of the two-pane layout: a comfortable list
  // width, the rest goes to Now playing
  static const _paneFraction = 0.42;
  static const _paneMinWidth = 360.0;
  static const _paneMaxWidth = 480.0;

  // Narrowest section pane a vertical fold may leave; closer to the rail the
  // fold is ignored
  static const _foldPaneMinWidth = 240.0;

  // Space around the Live pads grid
  static const _livePadsInset = 8.0;

  // Keeps the open section's state when a rotation moves the panel to
  // another form factor, which builds it under a different parent
  final _panelKey = GlobalKey(debugLabel: "mobile panel");

  double _notifyInset = 0;

  // Whether the hero covers the background depends on its mode
  final _modeSetting = Settings.listenableFor(const [
    SettingKeys.nowPlayingMode,
  ]);

  @override
  void initState() {
    super.initState();
    // Android 15 enforces edge to edge for apps that target it; asking for it
    // makes older versions draw behind the bars the same way
    if (ToxenScope.of(context).platform.isMobile) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
  }

  @override
  void dispose() {
    Notify.bottomInset.value = 0;
    super.dispose();
  }

  // Toasts sit above the bars (`MOB-06`); set after the frame, as the bars
  // are built in it
  void _setNotifyInset(double inset) {
    if (inset == _notifyInset) return;
    _notifyInset = inset;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) Notify.bottomInset.value = _notifyInset;
    });
  }

  /// Transparent system bars with icons that read on the theme's background.
  static SystemUiOverlayStyle overlayStyleFor(ToxenColors colors) {
    final isDark = colors.primaryBg.computeLuminance() < 0.5;
    final icons = isDark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarDividerColor: const Color(0x00000000),
      systemNavigationBarContrastEnforced: false,
      systemStatusBarContrastEnforced: false,
      statusBarIconBrightness: icons,
      systemNavigationBarIconBrightness: icons,
      // iOS names the bar's background instead of its icons
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    );
  }

  /// Whether the app bar shows. The storyboard editor brings its own bar,
  /// so on a phone or the web the app's bar (logo, song title, account) is
  /// dropped to give the timeline its height. Where the app owns a desktop
  /// window (the mobile layout on desktop, as the parity screens run it),
  /// the bar stays, since it is the window's drag area and holds the window
  /// buttons.
  static bool _showsAppBar(ToxenServices services) =>
      services.shell.mode != InteractionMode.storyboardEditor ||
      services.platform.window.isAvailable;

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final shell = services.shell;
    final ui = MobileUiController.of(shell);
    final colors = context.toxenColors;
    final safe = MediaQuery.viewPaddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyleFor(colors),
      child: MobileBackScope(
        ui: ui,
        shell: shell,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The app bar's colour runs up behind the status bar
            ColoredBox(
              color: colors.primaryBg,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  safe.left,
                  safe.top,
                  safe.right,
                  0,
                ),
                child: ListenableBuilder(
                  listenable: shell,
                  builder: (context, appBar) => _showsAppBar(services)
                      ? appBar!
                      : const SizedBox.shrink(),
                  child: const ToxenAppBar(),
                ),
              ),
            ),
            Expanded(
              // The app bar took the top inset
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                // Folds are reported from here down in the body's coordinates
                child: FoldLocalizer(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([
                      shell,
                      ui,
                      services.player,
                      _modeSetting,
                    ]),
                    builder: (context, _) => _buildBody(context, services, ui),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ToxenServices services,
    MobileUiController ui,
  ) {
    final formFactor = MobileFormFactor.of(context);
    final shell = services.shell;
    final isPlayerMode = shell.mode == InteractionMode.player;
    final hasSong = services.player.current != null;
    // Editors take over the screen, so the player stays out of the way. Two
    // panes always show Now playing, so neither the mini player nor the
    // modal is needed there
    final showMini =
        hasSong && isPlayerMode && formFactor != MobileFormFactor.twoPane;
    final isHeroOpen = ui.isHeroOpen && showMini;
    if (ui.isHeroOpen && !showMini) {
      SchedulerBinding.instance.addPostFrameCallback((_) => ui.closeHero());
    }
    if (shell.mode == InteractionMode.storyboardEditor) {
      return _buildEditor(context);
    }
    return switch (formFactor) {
      MobileFormFactor.phone => _buildPhone(
        context,
        services,
        ui,
        showMini,
        isHeroOpen,
      ),
      MobileFormFactor.rail => _buildRail(
        context,
        services,
        ui,
        showMini,
        isHeroOpen,
      ),
      MobileFormFactor.twoPane => _buildTwoPane(context, services),
    };
  }

  /// The storyboard editor takes the whole body: no tab bar, rail, mini
  /// player or background, since the editor previews in its own stack.
  Widget _buildEditor(BuildContext context) {
    final safe = MediaQuery.viewPaddingOf(context);
    _setNotifyInset(0);
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(color: context.toxenColors.primaryBg),
        ),
        Positioned(
          left: safe.left,
          right: safe.right,
          top: 0,
          bottom: safe.bottom,
          child: const StoryboardEditor(),
        ),
        const Positioned.fill(child: LoadingScreen()),
      ],
    );
  }

  /// Whether the background is out of sight on a phone or the rail: under
  /// the hero player, unless its visualizer mode shows the background through,
  /// or under the open section, which spans the background down to the mini
  /// player.
  bool _isBackgroundCovered(bool isHeroOpen, bool isPanelShown) =>
      (isHeroOpen && NowPlayingMode.saved != NowPlayingMode.visualizer) ||
      isPanelShown;

  /// An upright phone: the tab bar at the bottom, the mini player above it.
  Widget _buildPhone(
    BuildContext context,
    ToxenServices services,
    MobileUiController ui,
    bool showMini,
    bool isHeroOpen,
  ) {
    final shell = services.shell;
    final safe = MediaQuery.viewPaddingOf(context);
    final navHeight = ToxenMetrics.mobileTabBarHeight + safe.bottom;
    final barsHeight =
        navHeight + (showMini ? ToxenMetrics.mobileMiniPlayerHeight : 0);
    _setNotifyInset(
      ToxenMetrics.mobileTabBarHeight +
          (showMini ? ToxenMetrics.mobileMiniPlayerHeight : 0),
    );
    // A side cutout can reach an upright phone's edges too
    final sides = EdgeInsets.only(left: safe.left, right: safe.right);
    final isPanelShown = shell.isPanelOpen && !shell.isPanelHidden;
    return Stack(
      children: [
        // The background stops above the tab bar, and reaches the bottom
        // under the hero player, which hides the bar; the subtitles keep
        // their place
        TweenAnimationBuilder<double>(
          tween: Tween(end: isHeroOpen ? 0 : navHeight),
          duration: ToxenMotionScope.reducedOf(context)
              ? Duration.zero
              : ToxenMetrics.panelClose,
          curve: ToxenMetrics.spring,
          builder: (context, bottom, _) => Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: bottom,
            child: _PausableBackground(
              isCovered: _isBackgroundCovered(isHeroOpen, isPanelShown),
              child: BackgroundStack(
                scene: services.background,
                bottomInset:
                    ToxenMetrics.mobileMiniPlayerHeight + navHeight - bottom,
              ),
            ),
          ),
        ),
        if (isPanelShown)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: barsHeight,
            child: Padding(
              padding: sides,
              child: _PanelOverlay(key: _panelKey, shell: shell),
            ),
          ),
        if (shell.mode == InteractionMode.subtitlesEditor)
          Positioned(
            left: safe.left,
            right: safe.right,
            top: 0,
            bottom: navHeight,
            child: const SubtitleEditor(),
          ),
        if (showMini)
          Positioned(
            left: safe.left,
            right: safe.right,
            bottom: navHeight,
            child: _FadeOut(
              isHidden: isHeroOpen,
              child: MiniPlayer(player: services.player, onOpen: ui.openHero),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _FadeOut(
            isHidden: isHeroOpen,
            child: Padding(
              padding: sides,
              child: MobileNavBar(bottomPadding: safe.bottom),
            ),
          ),
        ),
        if (!isPanelShown && shell.mode == InteractionMode.player)
          Positioned(
            left: safe.left + _livePadsInset,
            right: safe.right + _livePadsInset,
            bottom: barsHeight + _livePadsInset,
            child: _FadeOut(
              isHidden: isHeroOpen,
              child: const LivePadsOverlay(isCompact: true),
            ),
          ),
        Positioned.fill(child: MobileMoreSheet(bottomPadding: safe.bottom)),
        Positioned.fill(
          child: HeroPlayer(isOpen: isHeroOpen, onClose: ui.closeHero),
        ),
        const Positioned.fill(child: LoadingScreen()),
      ],
    );
  }

  /// A phone on its side or a narrow tablet: the rail on the left, the mini
  /// player at the bottom of the content and the modal Now playing.
  Widget _buildRail(
    BuildContext context,
    ToxenServices services,
    MobileUiController ui,
    bool showMini,
    bool isHeroOpen,
  ) {
    final shell = services.shell;
    final safe = MediaQuery.viewPaddingOf(context);
    final railWidth = MobileNavRail.width + safe.left;
    final compactMini = MiniPlayer.prefersCompact(context);
    final miniHeight = showMini
        ? MiniPlayer.heightFor(compact: compactMini)
        : 0.0;
    final isPanelShown = shell.isPanelOpen && !shell.isPanelHidden;
    _setNotifyInset(miniHeight);
    return Stack(
      children: [
        // Edge to edge: the background runs behind the navigation bar
        Positioned(
          left: railWidth,
          right: 0,
          top: 0,
          bottom: 0,
          child: _PausableBackground(
            isCovered: _isBackgroundCovered(isHeroOpen, isPanelShown),
            child: BackgroundStack(
              scene: services.background,
              bottomInset:
                  MiniPlayer.heightFor(compact: compactMini) + safe.bottom,
            ),
          ),
        ),
        if (isPanelShown)
          Positioned(
            left: railWidth,
            right: safe.right,
            top: 0,
            bottom: miniHeight,
            // Without the mini player the panel's colour fills the gesture
            // area, and its content stays above it
            child: _PanelOverlay(
              key: _panelKey,
              shell: shell,
              bottomPadding: showMini ? 0 : safe.bottom,
            ),
          ),
        if (shell.mode == InteractionMode.subtitlesEditor)
          Positioned(
            left: railWidth,
            right: safe.right,
            top: 0,
            bottom: safe.bottom,
            child: const SubtitleEditor(),
          ),
        if (showMini)
          Positioned(
            left: railWidth,
            right: safe.right,
            bottom: 0,
            child: _FadeOut(
              isHidden: isHeroOpen,
              child: MiniPlayer(
                player: services.player,
                onOpen: ui.openHero,
                bottomPadding: safe.bottom,
                compact: compactMini,
              ),
            ),
          ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: _FadeOut(
            isHidden: isHeroOpen,
            child: MobileNavRail(
              padding: EdgeInsets.only(left: safe.left, bottom: safe.bottom),
            ),
          ),
        ),
        if (!isPanelShown && shell.mode == InteractionMode.player)
          Positioned(
            left: railWidth + _livePadsInset,
            right: safe.right + _livePadsInset,
            bottom: miniHeight + _livePadsInset,
            child: _FadeOut(
              isHidden: isHeroOpen,
              child: const LivePadsOverlay(isCompact: true),
            ),
          ),
        Positioned.fill(child: MobileMoreSheet(bottomPadding: safe.bottom)),
        Positioned.fill(
          child: HeroPlayer(isOpen: isHeroOpen, onClose: ui.closeHero),
        ),
        const Positioned.fill(child: LoadingScreen()),
      ],
    );
  }

  /// A wide tablet: the rail, the open section and Now playing side by side.
  /// With no section open Now playing takes the whole width.
  Widget _buildTwoPane(BuildContext context, ToxenServices services) {
    final shell = services.shell;
    final safe = MediaQuery.viewPaddingOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final railWidth = MobileNavRail.width + safe.left;
    final isPanelShown = shell.isPanelOpen && !shell.isPanelHidden;
    // A vertical fold is the boundary between the panes: the section ends at
    // its left edge, Now playing starts at its right and the fold stays empty
    final fold = FoldPosture.of(context).vertical;
    final hasFold = fold != null && fold.left - railWidth >= _foldPaneMinWidth;
    final paneWidth = hasFold
        ? fold.left - railWidth
        : ((width - railWidth) * _paneFraction).clamp(
            _paneMinWidth,
            _paneMaxWidth,
          );
    final playingLeft = hasFold
        ? fold.right
        : railWidth + (isPanelShown ? paneWidth : 0);
    final isPlayerMode = shell.mode == InteractionMode.player;
    _setNotifyInset(0);
    return Stack(
      children: [
        Positioned(
          left: railWidth,
          right: 0,
          top: 0,
          bottom: 0,
          child: BackgroundStack(scene: services.background),
        ),
        if (isPlayerMode)
          AnimatedPositioned(
            duration: _barsFade,
            curve: Curves.easeOutCubic,
            left: playingLeft,
            right: 0,
            top: 0,
            bottom: 0,
            // The rail and the section pane hold the left edge
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: true,
              child: const NowPlayingPane(),
            ),
          ),
        if (isPanelShown)
          Positioned(
            left: railWidth,
            width: paneWidth,
            top: 0,
            bottom: 0,
            child: _PanelOverlay(
              key: _panelKey,
              shell: shell,
              hasDivider: true,
              bottomPadding: safe.bottom,
            ),
          ),
        if (shell.mode == InteractionMode.subtitlesEditor)
          Positioned(
            left: railWidth,
            right: safe.right,
            top: 0,
            bottom: safe.bottom,
            child: const SubtitleEditor(),
          ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: MobileNavRail(
            padding: EdgeInsets.only(left: safe.left, bottom: safe.bottom),
          ),
        ),
        if (isPlayerMode)
          Positioned(
            left: playingLeft + _livePadsInset,
            right: safe.right + _livePadsInset,
            top: safe.top + _livePadsInset,
            child: const LivePadsOverlay(isCompact: true),
          ),
        Positioned.fill(child: MobileMoreSheet(bottomPadding: safe.bottom)),
        const Positioned.fill(child: LoadingScreen()),
      ],
    );
  }
}

/// Fades [child] out and blocks the pointer while [isHidden] (the bars
/// under the hero player).
class _FadeOut extends StatelessWidget {
  const _FadeOut({required this.isHidden, required this.child});

  final bool isHidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: isHidden,
      child: AnimatedOpacity(
        duration: _MobileShellState._barsFade,
        opacity: isHidden ? 0 : 1,
        child: child,
      ),
    );
  }
}

/// Mutes the tickers of [child] (the background scene) while [isCovered],
/// once whatever covers it has had [_coverDelay] to slide or fade over it,
/// and unmutes them at once when it is uncovered.
class _PausableBackground extends StatefulWidget {
  const _PausableBackground({required this.isCovered, required this.child});

  final bool isCovered;
  final Widget child;

  // The hero player's slide
  static const _coverDelay = ToxenMetrics.panelClose;

  @override
  State<_PausableBackground> createState() => _PausableBackgroundState();
}

class _PausableBackgroundState extends State<_PausableBackground> {
  // Covered from the start (a rotation rebuilt the layout): nothing slides
  late bool _isPaused = widget.isCovered;
  Timer? _pause;

  @override
  void didUpdateWidget(_PausableBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCovered == oldWidget.isCovered) return;
    _pause?.cancel();
    _pause = null;
    if (!widget.isCovered) {
      _isPaused = false;
      return;
    }
    _pause = Timer(_PausableBackground._coverDelay, () {
      if (mounted) setState(() => _isPaused = true);
    });
  }

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TickerMode(enabled: !_isPaused, child: widget.child);
  }
}

/// The open section as a full-width overlay: `primary-bg` at 92 % over the
/// mobile blur, no resizer and no backdrop (design §1.6). It fades in when
/// it opens, and one section fades and slides into the next, in
/// `ToxenMetrics.fast` (at once when motion is reduced).
class _PanelOverlay extends StatelessWidget {
  const _PanelOverlay({
    super.key,
    required this.shell,
    this.hasDivider = false,
    this.bottomPadding = 0,
  });

  final ShellController shell;

  // System inset under the content when the panel reaches the screen bottom
  final double bottomPadding;

  // The section pane of two panes ends in a line against Now playing
  final bool hasDivider;

  // How far the incoming section slides up
  static const _slide = 8.0;

  @override
  Widget build(BuildContext context) {
    final section = sidepanelSection(shell.section);
    if (section == null) return const SizedBox.shrink();
    final colors = context.toxenColors;
    final duration = ToxenMotionScope.reducedOf(context)
        ? Duration.zero
        : ToxenMetrics.fast;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Curves.easeOut,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, alwaysIncludeSemantics: true, child: child),
      child: MobileBlurBox(
        decoration: BoxDecoration(
          color: colors.primaryBg.withValues(alpha: 0.92),
          border: hasDivider
              ? Border(right: BorderSide(color: colors.accentColorDim))
              : null,
        ),
        // The sidepanel image fills the whole overlay, under the padded
        // section as on the desktop panel
        child: Stack(
          fit: StackFit.expand,
          children: [
            const SidepanelImage(),
            Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: AnimatedSwitcher(
                duration: duration,
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, ?current],
                ),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  alwaysIncludeSemantics: true,
                  child: AnimatedBuilder(
                    animation: animation,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(0, _slide * (1 - animation.value)),
                      child: child,
                    ),
                    child: child,
                  ),
                ),
                child: SidepanelContent(
                  key: ValueKey((section.id, shell.sectionGeneration)),
                  section: section,
                  animate: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
