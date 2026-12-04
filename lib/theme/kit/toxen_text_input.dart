import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_field.dart";
import "toxen_icon.dart";
import "toxen_surfaces.dart";

/// A text field in Toxen's input look (`docs/toxen3-design.md` §4.9): faint
/// fill, dim accent border, accent border and ring on focus.
///
/// Enter calls [onSubmitted] (single line) and Escape calls [onCancel], then
/// leaves the field (`KEY-22`). Give it a [controller], or an [initialValue]
/// for a field the widget owns.
class ToxenTextInput extends StatefulWidget {
  /// Creates a text input.
  const ToxenTextInput({
    super.key,
    this.controller,
    this.initialValue,
    this.label,
    this.description,
    this.error,
    this.hint,
    this.leadingIcon,
    this.leading,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
    this.onCancel,
    this.onTap,
    this.obscure = false,
    this.readOnly = false,
    this.enabled = true,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.inputFormatters,
    this.focusNode,
    this.autofocus = false,
    this.width,
  });

  /// Controller of the text; null = a widget-owned one seeded with
  /// [initialValue].
  final TextEditingController? controller;

  /// Starting text when no [controller] is given.
  final String? initialValue;

  /// Label above the field.
  final String? label;

  /// Help line under the field.
  final String? description;

  /// Error line under the field; also draws the error border.
  final String? error;

  /// Placeholder shown when empty.
  final String? hint;

  /// Tabler icon name drawn at the left edge.
  final String? leadingIcon;

  /// Widget at the left edge, drawn after [leadingIcon] (a colour swatch).
  final Widget? leading;

  /// Widget at the right edge (a clear button, a unit).
  final Widget? trailing;

  /// Called with the new text on every edit.
  final ValueChanged<String>? onChanged;

  /// Called with the text when Enter is pressed in a single-line field.
  final ValueChanged<String>? onSubmitted;

  /// Called when Escape is pressed, before the field gives up focus.
  final VoidCallback? onCancel;

  /// Called when a read-only field is tapped (file path displays).
  final VoidCallback? onTap;

  /// Whether the text is hidden (passwords).
  final bool obscure;

  /// Whether the text can't be edited but still shows normally.
  final bool readOnly;

  /// Whether the field reacts to input.
  final bool enabled;

  /// Fewest lines shown.
  final int minLines;

  /// Most lines shown; 1 = single line.
  final int maxLines;

  /// Keyboard type on touch devices.
  final TextInputType? keyboardType;

  /// Input filters (digits only and the like).
  final List<TextInputFormatter>? inputFormatters;

  /// Focus node to use; null = an internal one.
  final FocusNode? focusNode;

  /// Whether the field takes focus when first built.
  final bool autofocus;

  /// Fixed width; null = the width given by the parent.
  final double? width;

  @override
  State<ToxenTextInput> createState() => _ToxenTextInputState();
}

class _ToxenTextInputState extends State<ToxenTextInput> {
  TextEditingController? _ownController;
  FocusNode? _ownFocusNode;
  bool _focused = false;
  bool _hovered = false;

  TextEditingController get _controller =>
      widget.controller ??
      (_ownController ??= TextEditingController(text: widget.initialValue));

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  @override
  void dispose() {
    _ownController?.dispose();
    _ownFocusNode?.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onCancel?.call();
      node.unfocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final leadingIcon = widget.leadingIcon;
    final leading = widget.leading;
    final trailing = widget.trailing;
    final muted = !widget.enabled || widget.readOnly && widget.onTap == null;
    final textStyle = ToxenSurfaces.fieldText(colors)
        .copyWith(color: muted ? colors.textMuted : colors.textPrimary);
    final field = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (value) => setState(() => _focused = value),
        onKeyEvent: _onKey,
        child: AnimatedContainer(
          duration: ToxenMetrics.normal,
          curve: ToxenMetrics.spring,
          width: widget.width,
          padding: ToxenSurfaces.fieldPadding,
          decoration: ToxenSurfaces.field(
            colors,
            focused: _focused,
            hovered: _hovered && widget.enabled,
            enabled: widget.enabled,
            error: widget.error != null,
          ),
          child: Row(
            crossAxisAlignment: widget.maxLines == 1
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              if (leadingIcon != null) ...[
                ToxenIcon(leadingIcon, size: 16, color: colors.textMuted),
                const SizedBox(width: 10),
              ],
              if (leading != null) ...[leading, const SizedBox(width: 10)],
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  autofocus: widget.autofocus,
                  enabled: widget.enabled,
                  readOnly: widget.readOnly,
                  obscureText: widget.obscure,
                  minLines: widget.minLines,
                  maxLines: widget.obscure ? 1 : widget.maxLines,
                  keyboardType: widget.keyboardType,
                  inputFormatters: widget.inputFormatters,
                  style: textStyle,
                  cursorColor: colors.accentColor,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.maxLines == 1 ? widget.onSubmitted : null,
                  onTap: widget.onTap,
                  mouseCursor: widget.readOnly && widget.onTap != null
                      ? SystemMouseCursors.click
                      : null,
                  // The surround draws the field; the theme's fill and
                  // borders would draw a second one inside it
                  decoration:
                      InputDecoration.collapsed(
                        hintText: widget.hint,
                        hintStyle: textStyle.copyWith(color: colors.textMuted),
                      ).copyWith(
                        filled: false,
                        enabledBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                      ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
    return ToxenField(
      label: widget.label,
      description: widget.description,
      error: widget.error,
      child: field,
    );
  }
}
