import "package:material_ui/material_ui.dart";

import "../../helpers/drag_scroll_physics.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/settings.dart";
import "../shell/toxen_scope.dart";
import "sidepanel_section.dart";

/// Hosts one section's content: restores its scroll offset (`NAV-09`),
/// drag-to-scroll with the mouse (`NAV-07`) and the `fadeInUp` entrance
/// when the section mounts or the panel opens (`Sidepanel.scss:882-922`).
///
/// Used by the desktop sidepanel and the mobile panel overlay. Key it with
/// the section id, so a switch mounts the new section fresh as Toxen3 does.
class SidepanelContent extends StatefulWidget {
  /// Shows [section]. The entrance replays each time [isVisible] turns
  /// true.
  const SidepanelContent({
    super.key,
    required this.section,
    this.isVisible = true,
    this.animate = true,
  });

  /// The section to show.
  final SidepanelSection section;

  /// Whether the panel showing it is open.
  final bool isVisible;

  /// Whether the entrance animation runs; off on mobile (§1.6).
  final bool animate;

  @override
  State<SidepanelContent> createState() => _SidepanelContentState();
}

// `fadeInUp` 0.6 s after a 0.1 s delay, 20 px up
const _entrance = Duration(milliseconds: 700);
const _entranceCurve = Interval(1 / 7, 1, curve: ToxenMetrics.spring);
const _entranceRise = 20.0;

class _SidepanelContentState extends State<SidepanelContent>
    with SingleTickerProviderStateMixin {
  late final _scroll = ScrollController(
    initialScrollOffset: ToxenScope.of(context).shell
        .scrollOffsetOf(widget.section.id),
  )..addListener(_rememberOffset);

  late final _entranceController = AnimationController(
    vsync: this,
    duration: _entrance,
  );
  late final _entranceAnimation = CurvedAnimation(
    parent: _entranceController,
    curve: _entranceCurve,
  );

  @override
  void initState() {
    super.initState();
    _playEntrance();
  }

  @override
  void didUpdateWidget(SidepanelContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) _playEntrance();
  }

  void _playEntrance() {
    if (widget.animate && widget.isVisible) {
      _entranceController.forward(from: 0);
    } else {
      _entranceController.value = 1;
    }
  }

  void _rememberOffset() {
    // A section with several vertical scroll views has no single offset
    if (_scroll.positions.length != 1) return;
    ToxenScope.of(context).shell
        .rememberScrollOffset(widget.section.id, _scroll.offset);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _entranceAnimation.dispose();
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PrimaryScrollController(
      controller: _scroll,
      automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
      child: ListenableBuilder(
        listenable: Settings.listenable,
        builder: (context, child) => DragToScroll(
          controller: _scroll,
          enabled: Settings.get(SettingKeys.dragToScroll),
          child: child!,
        ),
        child: AnimatedBuilder(
          animation: _entranceAnimation,
          builder: (context, child) {
            final t = _entranceAnimation.value;
            return Opacity(
              opacity: t.clamp(0, 1),
              child: Transform.translate(
                offset: Offset(0, _entranceRise * (1 - t)),
                child: child,
              ),
            );
          },
          child: Builder(builder: widget.section.builder),
        ),
      ),
    );
  }
}
