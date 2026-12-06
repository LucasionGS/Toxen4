import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "toxen_surfaces.dart";

/// A panel that floats under (or over) its anchor while [open], in the
/// dropdown surface look (`docs/toxen3-design.md` §4.10, §4.14). Unlike a
/// menu its content can be anything, text fields included.
///
/// The popover is controlled: the owner sets [open] and closes it from
/// [onDismiss], which fires on an outside tap or Escape.
class ToxenPopover extends StatefulWidget {
  /// Creates a popover showing [popoverBuilder] next to [child].
  const ToxenPopover({
    super.key,
    required this.open,
    required this.onDismiss,
    required this.popoverBuilder,
    required this.child,
    this.width,
    this.estimatedHeight = 360,
  });

  /// Whether the panel is shown.
  final bool open;

  /// Called when the user taps outside the panel or presses Escape.
  final VoidCallback onDismiss;

  /// Builds the panel content.
  final WidgetBuilder popoverBuilder;

  /// The anchor the panel attaches to.
  final Widget child;

  /// Panel width; null = the anchor's width.
  final double? width;

  /// Height used to decide whether the panel fits below the anchor; when it
  /// doesn't, and there is more room above, it opens upward.
  final double estimatedHeight;

  @override
  State<ToxenPopover> createState() => _ToxenPopoverState();
}

class _ToxenPopoverState extends State<ToxenPopover> {
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  final _tapGroup = Object();

  @override
  void initState() {
    super.initState();
    if (widget.open) _portal.show();
  }

  @override
  void didUpdateWidget(ToxenPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open) return;
    if (widget.open) {
      // Showing during build asserts, so it waits for the end of the frame
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.open) _portal.show();
      });
    } else {
      _portal.hide();
    }
  }

  bool _opensUpward() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final screen = MediaQuery.sizeOf(context).height;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    final below = screen - bottom;
    return below < widget.estimatedHeight && top > below;
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildOverlay,
      child: TapRegion(
        groupId: _tapGroup,
        child: CompositedTransformTarget(link: _link, child: widget.child),
      ),
    );
  }

  Widget _buildOverlay(BuildContext overlayContext) {
    final upward = _opensUpward();
    final anchorWidth = (context.findRenderObject() as RenderBox?)?.size.width;
    final width = widget.width ?? anchorWidth;
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        targetAnchor: upward ? Alignment.topLeft : Alignment.bottomLeft,
        followerAnchor: upward ? Alignment.bottomLeft : Alignment.topLeft,
        offset: Offset(0, upward ? -4 : 4),
        child: TapRegion(
          groupId: _tapGroup,
          onTapOutside: (_) => widget.onDismiss(),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape):
                  widget.onDismiss,
            },
            child: Material(
              type: MaterialType.transparency,
              child: DecoratedBox(
                decoration: ToxenSurfaces.dropdown(context.toxenColors),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: width ?? 0,
                    maxWidth: width ?? double.infinity,
                    maxHeight: widget.estimatedHeight + 120,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Builder(builder: widget.popoverBuilder),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
