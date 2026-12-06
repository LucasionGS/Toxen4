import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

/// Pointer and keyboard state handed to a [ToxenInteractive] builder.
@immutable
class ToxenInteraction {
  /// Creates an interaction state.
  const ToxenInteraction({
    this.hovered = false,
    this.pressed = false,
    this.focused = false,
    this.enabled = true,
  });

  /// Whether the pointer is over the control.
  final bool hovered;

  /// Whether the primary button is down on the control.
  final bool pressed;

  /// Whether keyboard focus is on the control and shown (focus ring).
  final bool focused;

  /// Whether the control reacts at all.
  final bool enabled;

  /// Whether the control should draw its hover look.
  bool get isHot => enabled && hovered;
}

/// The hover, press and focus tracking every kit control shares.
///
/// Toxen3 draws hover as lift and glow instead of ripples, so the kit uses
/// this instead of `InkWell`. Enter and Space activate [onTap] when focused.
class ToxenInteractive extends StatefulWidget {
  /// Creates a tracker around the widget [builder] returns.
  const ToxenInteractive({
    super.key,
    required this.builder,
    this.onTap,
    this.onSecondaryTapDown,
    this.onLongPress,
    this.enabled = true,
    this.cursor,
    this.focusNode,
    this.autofocus = false,
    this.canRequestFocus = true,
    this.onHoverChanged,
    this.semanticsLabel,
    this.semanticsSelected,
    this.semanticsToggled,
  });

  /// Builds the control from the current [ToxenInteraction].
  final Widget Function(BuildContext context, ToxenInteraction state) builder;

  /// Called on tap, Enter and Space. Null disables activation (the control
  /// still reports hover).
  final VoidCallback? onTap;

  /// Called on a right click or two-finger tap, with the pointer position.
  final GestureTapDownCallback? onSecondaryTapDown;

  /// Called on a long press.
  final VoidCallback? onLongPress;

  /// Whether the control reacts to input.
  final bool enabled;

  /// Mouse cursor; null = a pointer when tappable, else basic.
  final MouseCursor? cursor;

  /// Focus node to use; null = an internal one.
  final FocusNode? focusNode;

  /// Whether the control takes focus when first built.
  final bool autofocus;

  /// Whether the control joins keyboard focus traversal.
  final bool canRequestFocus;

  /// Called when the pointer enters or leaves.
  final ValueChanged<bool>? onHoverChanged;

  /// Accessible label.
  final String? semanticsLabel;

  /// Whether the control is the selected one of a set (a tab, a segment);
  /// null = not a selectable item.
  final bool? semanticsSelected;

  /// Whether the control is a toggle that is on (shuffle, a checkbox); null =
  /// not a toggle.
  final bool? semanticsToggled;

  @override
  State<ToxenInteractive> createState() => _ToxenInteractiveState();
}

class _ToxenInteractiveState extends State<ToxenInteractive> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _active => widget.enabled && widget.onTap != null;

  void _set({bool? hovered, bool? pressed, bool? focused}) {
    final nextHovered = hovered ?? _hovered;
    final nextPressed = pressed ?? _pressed;
    final nextFocused = focused ?? _focused;
    if (nextHovered == _hovered &&
        nextPressed == _pressed &&
        nextFocused == _focused) {
      return;
    }
    setState(() {
      _hovered = nextHovered;
      _pressed = nextPressed;
      _focused = nextFocused;
    });
  }

  @override
  void didUpdateWidget(ToxenInteractive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && (_pressed || _hovered)) {
      _hovered = false;
      _pressed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    return Semantics(
      label: widget.semanticsLabel,
      button: onTap != null,
      selected: widget.semanticsSelected,
      toggled: widget.semanticsToggled,
      enabled: widget.enabled,
      child: FocusableActionDetector(
        enabled: widget.enabled && widget.canRequestFocus,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        mouseCursor:
            widget.cursor ??
            (_active ? SystemMouseCursors.click : SystemMouseCursors.basic),
        onShowHoverHighlight: (value) {
          _set(hovered: value);
          widget.onHoverChanged?.call(value);
        },
        onShowFocusHighlight: (value) => _set(focused: value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (_active) onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _active ? (_) => _set(pressed: true) : null,
          onTapUp: _active ? (_) => _set(pressed: false) : null,
          onTapCancel: _active ? () => _set(pressed: false) : null,
          onTap: _active ? onTap : null,
          onLongPress: widget.enabled ? widget.onLongPress : null,
          onSecondaryTapDown: widget.enabled ? widget.onSecondaryTapDown : null,
          child: widget.builder(
            context,
            ToxenInteraction(
              hovered: _hovered,
              pressed: _pressed,
              focused: _focused,
              enabled: widget.enabled,
            ),
          ),
        ),
      ),
    );
  }
}
