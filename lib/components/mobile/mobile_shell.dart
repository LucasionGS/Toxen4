import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/interaction_mode.dart";
import "../app_bar/toxen_app_bar.dart";
import "../background/background_stack.dart";
import "../loading_screen/loading_screen.dart";
import "../notifications/notify.dart";
import "../shell/shell_controller.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_content.dart";
import "../sidepanel/sidepanel_sections.dart";
import "../storyboard_editor/storyboard_editor.dart";
import "../subtitle_editor/subtitle_editor.dart";
import "hero_player.dart";
import "mini_player.dart";
import "mobile_back_scope.dart";
import "mobile_more_sheet.dart";
import "mobile_nav_bar.dart";
import "mobile_surfaces.dart";
import "mobile_ui_controller.dart";

/// The mobile layout: tab bar, More sheet, mini player and hero player (Toxen3 `MobileUI/*`; MOB-01-MOB-06, B-16).
///
/// Back to front under the app bar: the background (above the tab bar), the
/// panel as a full-screen overlay, the mini-player, the tab bar, the More
/// sheet, the hero player and the loading screen. Reads services with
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

  double _notifyInset = 0;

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

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final shell = services.shell;
    final ui = MobileUiController.of(shell);
    return MobileBackScope(
      ui: ui,
      shell: shell,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ToxenAppBar(),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([shell, ui, services.player]),
              builder: (context, _) => _buildBody(context, services, ui),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ToxenServices services,
    MobileUiController ui,
  ) {
    final shell = services.shell;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    final isPlayerMode = shell.mode == InteractionMode.player;
    // Editors take over the screen, so the player stays out of the way
    final showMini = services.player.current != null && isPlayerMode;
    final isHeroOpen = ui.isHeroOpen && showMini;
    if (ui.isHeroOpen && !showMini) {
      SchedulerBinding.instance.addPostFrameCallback((_) => ui.closeHero());
    }
    final navHeight = ToxenMetrics.mobileTabBarHeight + safeBottom;
    final barsHeight =
        navHeight + (showMini ? ToxenMetrics.mobileMiniPlayerHeight : 0);
    _setNotifyInset(
      ToxenMetrics.mobileTabBarHeight +
          (showMini ? ToxenMetrics.mobileMiniPlayerHeight : 0),
    );
    return Stack(
      children: [
        // The background stops above the tab bar
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: navHeight,
          child: BackgroundStack(
            scene: services.background,
            bottomInset: ToxenMetrics.mobileMiniPlayerHeight,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: navHeight,
          child: const StoryboardEditor(),
        ),
        if (shell.isPanelOpen && !shell.isPanelHidden)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: barsHeight,
            child: _PanelOverlay(shell: shell),
          ),
        if (shell.mode == InteractionMode.subtitlesEditor)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: navHeight,
            child: const SubtitleEditor(),
          ),
        if (showMini)
          Positioned(
            left: 0,
            right: 0,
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
            child: MobileNavBar(bottomPadding: safeBottom),
          ),
        ),
        Positioned.fill(child: MobileMoreSheet(bottomPadding: safeBottom)),
        Positioned.fill(
          child: HeroPlayer(isOpen: isHeroOpen, onClose: ui.closeHero),
        ),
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

/// The open section as a full-width overlay: `primary-bg` at 92 % over the
/// mobile blur, no resizer and no backdrop (design §1.6).
class _PanelOverlay extends StatelessWidget {
  const _PanelOverlay({required this.shell});

  final ShellController shell;

  @override
  Widget build(BuildContext context) {
    final section = sidepanelSection(shell.section);
    if (section == null) return const SizedBox.shrink();
    final colors = context.toxenColors;
    return MobileBlurBox(
      decoration: BoxDecoration(
        color: colors.primaryBg.withValues(alpha: 0.92),
      ),
      child: SidepanelContent(
        key: ValueKey((section.id, shell.sectionGeneration)),
        section: section,
        animate: false,
      ),
    );
  }
}
