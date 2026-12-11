import "dart:async";

import "package:flutter/gestures.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/storyboard/live/live_pad.dart";

/// One Live pad: its label, its key in the corner and its colour, lit with
/// a glow while its effect runs.
///
/// Fires on pointer down and releases on pointer up through a `Listener`,
/// so several fingers can hold several pads at once and a press shows
/// without waiting for a tap to be recognised. With [onTap] instead it is a
/// plain button, as in the pad editor.
class LivePadButton extends StatelessWidget {
  /// Creates the pad button.
  const LivePadButton({
    super.key,
    required this.pad,
    required this.isLit,
    this.isSelected = false,
    this.onDown,
    this.onUp,
    this.onTap,
    this.height = defaultHeight,
  });

  /// The pad shown.
  final LivePad pad;

  /// Whether the pad's effect is running.
  final bool isLit;

  /// Whether the pad editor has it selected.
  final bool isSelected;

  /// Called when the first pointer goes down on the pad.
  final VoidCallback? onDown;

  /// Called when the last pointer on the pad goes up or is cancelled.
  final VoidCallback? onUp;

  /// Called on a tap, for a pad that selects instead of firing.
  final VoidCallback? onTap;

  /// Height of the pad.
  final double height;

  /// Height of a pad on the desktop grid.
  static const defaultHeight = 58.0;

  static const _litDuration = Duration(milliseconds: 60);
  static const _idleAlpha = 0.22;
  static const _litAlpha = 0.7;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    final padColor = Color(pad.color);
    final borderColor = isSelected
        ? colors.accentColor
        : padColor.withValues(alpha: isLit ? 1 : 0.55);
    final body = AnimatedContainer(
      duration: _litDuration,
      height: height,
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          padColor.withValues(alpha: isLit ? _litAlpha : _idleAlpha),
          colors.primaryBg.withValues(alpha: 0.55),
        ),
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
        border: Border.all(
          color: borderColor,
          width: isLit || isSelected ? 2 : 1,
        ),
        boxShadow: isLit
            ? [
                BoxShadow(
                  color: padColor.withValues(alpha: 0.65),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: Stack(
        children: [
          if (pad.key.isNotEmpty)
            Positioned(
              top: 4,
              left: 7,
              child: Text(
                pad.key,
                style: text.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isLit ? colors.textPrimary : colors.textSecondary,
                ),
              ),
            ),
          Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
              child: Text(
                pad.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: text.copyWith(
                  fontSize: 13,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                  shadows: const [
                    Shadow(color: Color(0x99000000), blurRadius: 3),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final semantics = pad.key.isEmpty ? pad.label : "${pad.label}, ${pad.key}";
    final onTap = this.onTap;
    if (onTap != null) {
      return Semantics(
        button: true,
        selected: isSelected,
        label: semantics,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(onTap: onTap, child: body),
        ),
      );
    }
    return Semantics(
      button: true,
      label: semantics,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: _PadPointers(onDown: onDown, onUp: onUp, child: body),
      ),
    );
  }
}

/// Counts the pointers on a pad, so it is down from the first press to the
/// last release.
class _PadPointers extends StatefulWidget {
  const _PadPointers({
    required this.onDown,
    required this.onUp,
    required this.child,
  });

  final VoidCallback? onDown;
  final VoidCallback? onUp;
  final Widget child;

  @override
  State<_PadPointers> createState() => _PadPointersState();
}

class _PadPointersState extends State<_PadPointers> {
  final Set<int> _pointers = {};

  // The release of the pad that was pressed, kept from the press so a
  // layout change under the finger can't release another pad
  VoidCallback? _release;

  void _down(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    if (_pointers.add(event.pointer) && _pointers.length == 1) {
      _release = widget.onUp;
      widget.onDown?.call();
    }
  }

  void _up(int pointer) {
    if (_pointers.remove(pointer) && _pointers.isEmpty) _letGo();
  }

  void _letGo() {
    final release = _release;
    _release = null;
    release?.call();
  }

  @override
  void dispose() {
    // After the frame: releasing notifies listeners, which isn't allowed
    // while the tree is being torn down
    if (_pointers.isNotEmpty) scheduleMicrotask(_letGo);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerUp: (event) => _up(event.pointer),
      onPointerCancel: (event) => _up(event.pointer),
      child: widget.child,
    );
  }
}
