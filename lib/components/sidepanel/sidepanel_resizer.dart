import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";

/// The grab bar on the open panel's inner edge (`Sidepanel.scss:748-785`,
/// `NAV-05`): 4 px, an accent glow 6 px wide on hover and 8 px while
/// dragging. Double-click resets the width.
///
/// The wider hover and drag looks are drawn over the content next to it, so
/// the panel's layout doesn't shift under the pointer.
class SidepanelResizer extends StatefulWidget {
  /// Creates a resizer. [growsRight] tells which side the wider looks
  /// spread to (away from the panel's outer edge).
  const SidepanelResizer({
    super.key,
    required this.onDrag,
    required this.onDragEnd,
    required this.onReset,
    this.growsRight = true,
  });

  /// Called with the pointer's global position while dragging.
  final ValueChanged<Offset> onDrag;

  /// Called when a drag ends.
  final VoidCallback onDragEnd;

  /// Called on double-click.
  final VoidCallback onReset;

  /// Whether the hover and drag looks extend to the right of the bar.
  final bool growsRight;

  @override
  State<SidepanelResizer> createState() => _SidepanelResizerState();
}

class _SidepanelResizerState extends State<SidepanelResizer> {
  static const _hoverWidth = 6.0;
  static const _dragWidth = 8.0;

  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final accent = colors.accentColor;
    final dim = colors.accentColorDim;
    final transparent = accent.withValues(alpha: 0);

    final Decoration? look;
    final double width;
    if (_dragging) {
      width = _dragWidth;
      look = BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [transparent, accent, accent, transparent],
          stops: const [0, 0.2, 0.8, 1],
        ),
        boxShadow: [BoxShadow(color: accent, blurRadius: 12)],
      );
    } else if (_hovered) {
      width = _hoverWidth;
      look = BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [transparent, dim, accent, dim, transparent],
          stops: const [0, 0.2, 0.5, 0.8, 1],
        ),
        boxShadow: [BoxShadow(color: dim, blurRadius: 8)],
      );
    } else {
      width = ToxenMetrics.resizerWidth;
      look = null;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (details) =>
            widget.onDrag(details.globalPosition),
        onHorizontalDragEnd: (_) => _endDrag(),
        onHorizontalDragCancel: _endDrag,
        onDoubleTap: widget.onReset,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: 0,
              bottom: 0,
              left: widget.growsRight ? 0 : null,
              right: widget.growsRight ? null : 0,
              width: width,
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: ToxenMetrics.normal,
                  decoration: look ?? const BoxDecoration(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _endDrag() {
    if (!_dragging) return;
    setState(() => _dragging = false);
    widget.onDragEnd();
  }
}
