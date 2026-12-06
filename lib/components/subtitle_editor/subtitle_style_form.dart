import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/subtitles/subtitle_style_field.dart";
import "../../toxen/subtitles/subtitle_track.dart";
import "../subtitles/css_color.dart";

/// The options of a [SubtitleStyle] as form fields: colour, font, size,
/// outline colour, vertical position, bold and italic (Toxen3
/// `SubtitleOptionsForm.tsx`). A field left empty inherits.
class SubtitleStyleForm extends StatelessWidget {
  /// Creates the form for [style]; [onChanged] gets the field and its new
  /// value (a `String`, `double` or `bool`, or null to clear it).
  const SubtitleStyleForm({
    super.key,
    required this.style,
    required this.onChanged,
    this.compact = false,
  });

  /// The options shown.
  final SubtitleStyle style;

  /// Called when a field changes.
  final void Function(SubtitleStyleField field, Object? value) onChanged;

  /// Whether the fields sit side by side, for rows in the cue list.
  final bool compact;

  static const _fieldWidth = 150.0;

  @override
  Widget build(BuildContext context) {
    final fields = [
      _StyleTextField(
        label: "Color",
        hint: "Inherit",
        value: style.color ?? "",
        isColor: true,
        onChanged: (value) => onChanged(SubtitleStyleField.color, value),
      ),
      _StyleTextField(
        label: "Font",
        hint: "Inherit",
        value: style.font ?? "",
        onChanged: (value) => onChanged(SubtitleStyleField.font, value),
      ),
      _StyleTextField(
        label: "Font size (px)",
        hint: "Inherit",
        value: _number(style.fontSize),
        isNumber: true,
        onChanged: (value) =>
            onChanged(SubtitleStyleField.fontSize, double.tryParse(value)),
      ),
      _StyleTextField(
        label: "Outline color",
        hint: "Default",
        value: style.outlineColor ?? "",
        isColor: true,
        onChanged: (value) => onChanged(SubtitleStyleField.outlineColor, value),
      ),
      _StyleTextField(
        label: "Vertical position (%)",
        hint: "Default",
        value: _number(style.verticalPosition),
        isNumber: true,
        onChanged: (value) => onChanged(
          SubtitleStyleField.verticalPosition,
          double.tryParse(value),
        ),
      ),
      // A wrap rather than a shrink-wrapped row: the checkbox's own row has a
      // flexible label and needs a bounded width
      Wrap(
        spacing: ToxenMetrics.space16,
        children: [
          ToxenCheckbox(
            label: "Bold",
            value: style.bold ?? false,
            onChanged: (value) =>
                onChanged(SubtitleStyleField.bold, value ? true : null),
          ),
          ToxenCheckbox(
            label: "Italic",
            value: style.italic ?? false,
            onChanged: (value) =>
                onChanged(SubtitleStyleField.italic, value ? true : null),
          ),
        ],
      ),
    ];
    if (!compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final field in fields) ...[
            field,
            const SizedBox(height: ToxenMetrics.space6),
          ],
        ],
      );
    }
    return Wrap(
      spacing: ToxenMetrics.space8,
      runSpacing: ToxenMetrics.space6,
      children: [
        for (final field in fields)
          field is _StyleTextField
              ? SizedBox(width: _fieldWidth, child: field)
              : field,
      ],
    );
  }

  static String _number(double? value) {
    if (value == null) return "";
    return value == value.roundToDouble() ? "${value.toInt()}" : "$value";
  }
}

/// One text option. Keeps what the user typed while it has focus, and shows
/// the style's value again otherwise (after an undo, say).
class _StyleTextField extends StatefulWidget {
  const _StyleTextField({
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
    this.isColor = false,
    this.isNumber = false,
  });

  final String label;
  final String hint;
  final String value;
  final bool isColor;
  final bool isNumber;
  final ValueChanged<String> onChanged;

  @override
  State<_StyleTextField> createState() => _StyleTextFieldState();
}

class _StyleTextFieldState extends State<_StyleTextField> {
  late final TextEditingController _text = TextEditingController(
    text: widget.value,
  );
  final _focus = FocusNode();

  @override
  void didUpdateWidget(_StyleTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && _text.text != widget.value) {
      _text.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final swatch = widget.isColor ? parseSubtitleColor(_text.text) : null;
    return ToxenTextInput(
      controller: _text,
      focusNode: _focus,
      label: widget.label,
      hint: widget.hint,
      keyboardType: widget.isNumber
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      inputFormatters: widget.isNumber
          ? [FilteringTextInputFormatter.allow(RegExp(r"[0-9.]"))]
          : null,
      leading: swatch == null ? null : _Swatch(color: swatch),
      onChanged: (value) {
        widget.onChanged(value);
        if (widget.isColor) setState(() {});
      },
    );
  }
}

/// A small square of the colour typed in a colour field.
class _Swatch extends StatelessWidget {
  const _Swatch({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs / 2),
        border: Border.all(color: const Color(0x66FFFFFF)),
      ),
    );
  }
}
