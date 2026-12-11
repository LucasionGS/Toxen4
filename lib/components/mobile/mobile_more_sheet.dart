import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_motion_scope.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../live_pads/live_pads_more_item.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "../sidepanel/sidepanel_sections.dart";
import "mobile_ui_controller.dart";

/// A row of the More sheet: a titled section that has no tab.
@immutable
class MobileMoreItem {
  /// Creates the item.
  const MobileMoreItem({required this.section, required this.isAvailable});

  /// The section it opens.
  final SidepanelSection section;

  /// Whether this platform has it; an unavailable one shows the "Desktop
  /// only" tag and does nothing.
  final bool isAvailable;
}

/// The rows of the More sheet.
abstract final class MobileMoreItems {
  /// Every titled section without a tab, in strip order, for [platform].
  static List<MobileMoreItem> of(ToxenPlatform platform) => [
    for (final section in visibleSidepanelSections)
      if (!section.mobileTab && !section.isHidden)
        MobileMoreItem(
          section: section,
          isAvailable: section.isAvailable(platform),
        ),
  ];
}

/// The bottom sheet of the "More" tab, over a scrim (Toxen3 `MobileNavBar.tsx`,
/// design §4.36; MOB-03). Slides up from the bottom edge; a tap on the scrim
/// closes it. Fills its parent, which should cover the whole screen.
///
/// A drag down on the sheet follows the finger and closes it on release when
/// it went [closeDistance] of the sheet's height or faster than
/// [closeVelocity]; otherwise it springs back. Under reduced motion the sheet
/// doesn't follow or slide: the release decides and it jumps.
class MobileMoreSheet extends StatefulWidget {
  /// Creates the sheet. [bottomPadding] is the system inset under it.
  const MobileMoreSheet({super.key, this.bottomPadding = 0});

  /// Space under the last row for the system navigation area.
  final double bottomPadding;

  /// Tag of a row this platform doesn't have.
  static const desktopOnlyTag = "Desktop only";

  /// Pixels per second a downward swipe needs to close the sheet.
  static const closeVelocity = 400.0;

  /// Share of the sheet's height a slow drag must travel to close it.
  static const closeDistance = 0.35;

  static const _scrim = Color(0x80000000);
  static const _handleSize = Size(44, 4);
  static const _itemHeight = 58.0;

  @override
  State<MobileMoreSheet> createState() => _MobileMoreSheetState();
}

class _MobileMoreSheetState extends State<MobileMoreSheet>
    with SingleTickerProviderStateMixin {
  final _sheetKey = GlobalKey();
  MobileUiController? _ui;
  // 1 = open. Linear, so a drag follows the finger; the settle animations
  // take the curve
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: ToxenMetrics.panelClose,
  );
  late final Animation<Offset> _offset = _slide.drive(
    Tween(begin: const Offset(0, 1), end: Offset.zero),
  );
  bool _wasOpen = false;
  bool _isDragging = false;
  // Where the drag would put the sheet, also tracked under reduced motion
  // when the sheet doesn't move
  double _dragValue = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ui = MobileUiController.of(ToxenScope.of(context).shell);
    if (identical(ui, _ui)) return;
    _ui?.removeListener(_onUiChanged);
    _ui = ui..addListener(_onUiChanged);
    _wasOpen = ui.isSheetOpen;
    _slide.value = _wasOpen ? 1 : 0;
  }

  @override
  void dispose() {
    _ui?.removeListener(_onUiChanged);
    _slide.dispose();
    super.dispose();
  }

  bool get _isOpen => _ui?.isSheetOpen ?? false;

  // The controller also changes for the hero and the panel; only an open or
  // a close moves the sheet
  void _onUiChanged() {
    if (!mounted || _isOpen == _wasOpen) return;
    _wasOpen = _isOpen;
    _isDragging = false;
    _settle();
  }

  // Slides to where the controller says, from wherever a drag left it
  void _settle() {
    final target = _isOpen ? 1.0 : 0.0;
    if (ToxenMotionScope.reducedOf(context)) {
      _slide.value = target;
    } else {
      _slide.animateTo(target, curve: ToxenMetrics.spring);
    }
  }

  void _onDragStart(DragStartDetails details) {
    if (!_isOpen) return;
    _slide.stop();
    _isDragging = true;
    _dragValue = _slide.value;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_isDragging) return;
    final height = _sheetKey.currentContext?.size?.height ?? 0;
    if (height <= 0) return;
    _dragValue = (_dragValue - details.delta.dy / height).clamp(0.0, 1.0);
    if (!ToxenMotionScope.reducedOf(context)) _slide.value = _dragValue;
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;
    final velocity = details.primaryVelocity ?? 0;
    final close =
        velocity > MobileMoreSheet.closeVelocity ||
        (velocity >= -MobileMoreSheet.closeVelocity &&
            1 - _dragValue > MobileMoreSheet.closeDistance);
    if (close) {
      _ui?.closeSheet();
    } else {
      _settle();
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final ui = MobileUiController.of(services.shell);
    final colors = context.toxenColors;
    final items = MobileMoreItems.of(services.platform);
    return ListenableBuilder(
      listenable: ui,
      builder: (context, _) {
        final isOpen = ui.isSheetOpen;
        return AnimatedBuilder(
          animation: _slide,
          builder: (context, sheet) => Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !isOpen,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: ui.closeSheet,
                    child: Opacity(
                      opacity: _slide.value,
                      child: const ColoredBox(color: MobileMoreSheet._scrim),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: !isOpen,
                  child: FractionalTranslation(
                    translation: _offset.value,
                    child: sheet,
                  ),
                ),
              ),
            ],
          ),
          child: GestureDetector(
            key: _sheetKey,
            behavior: HitTestBehavior.translucent,
            onVerticalDragStart: _onDragStart,
            onVerticalDragUpdate: _onDragUpdate,
            onVerticalDragEnd: _onDragEnd,
            onVerticalDragCancel: () {
              _isDragging = false;
              _settle();
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [colors.secondaryBg, colors.primaryBg],
                ),
                border: Border(
                  top: BorderSide(color: colors.accentColorActive),
                ),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(ToxenMetrics.radiusMobileSheet),
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.shadowHeavy,
                    blurRadius: 50,
                    offset: const Offset(0, -18),
                  ),
                ],
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  14,
                  10,
                  14,
                  16 + widget.bottomPadding,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: MobileMoreSheet._handleSize.width,
                        height: MobileMoreSheet._handleSize.height,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: colors.surfaceBgActive,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    for (final item in items)
                      _Item(
                        item: item,
                        onTap: () => ui.selectSection(item.section.id),
                      ),
                    LivePadsMoreItem(onDone: ui.closeSheet),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.item, required this.onTap});

  final MobileMoreItem item;
  final VoidCallback onTap;

  // A full-width row shrinks less than a button
  static const _pressScale = 0.98;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    final section = item.section;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Opacity(
        opacity: item.isAvailable ? 1 : 0.45,
        child: ToxenInteractive(
          onTap: item.isAvailable ? onTap : null,
          enabled: item.isAvailable,
          canRequestFocus: false,
          semanticsLabel: section.title,
          builder: (context, state) => ToxenPressEffect(
            pressed: state.pressed,
            scale: _pressScale,
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: MobileMoreSheet._itemHeight,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: colors.surfaceBg,
                borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
              ),
              child: Row(
                children: [
                  ToxenIcon(section.icon!, size: 20, color: colors.accentColor),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      section.title!,
                      style: text.copyWith(fontSize: 15),
                    ),
                  ),
                  if (!item.isAvailable)
                    Text(
                      MobileMoreSheet.desktopOnlyTag,
                      style: text.copyWith(
                        fontSize: 11.5,
                        color: colors.textMuted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
