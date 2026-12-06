import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../../../theme/kit/toxen_slider.dart";
import "../../../../theme/kit/toxen_text_input.dart";
import "../argument_editor.dart";
import "../inspector_widgets.dart";

/// A number argument: a `ToxenSlider` over [range] next to a field, or just
/// the field when there is no range. Whole numbers are stored as ints, as
/// today's event dialog does, so files keep `1` and don't get `1.0`.
///
/// Clearing the field removes the argument. With [ArgumentField.isMixed] the
/// field is empty with a "Mixed" hint, and the first change sets every
/// selected event.
class NumberArgumentEditor extends StatefulWidget {
  /// Creates the editor.
  const NumberArgumentEditor(this.field, {super.key, required this.range});

  final ArgumentField field;

  /// The slider range from `ComponentCatalog.range`, or null.
  final ({double min, double max})? range;

  /// Writes [value] as an int when it is a whole number, so the file keeps
  /// `1` and not `1.0`.
  static num toStored(double value) =>
      value == value.roundToDouble() ? value.round() : value;

  /// Formats [value] for the field: whole numbers without a fraction and
  /// others with up to four decimals, without trailing zeros.
  static String format(num value) {
    if (value == value.roundToDouble()) return "${value.round()}";
    return value
        .toStringAsFixed(4)
        .replaceFirst(RegExp(r"0+$"), "")
        .replaceFirst(RegExp(r"\.$"), "");
  }

  @override
  State<NumberArgumentEditor> createState() => _NumberArgumentEditorState();
}

class _NumberArgumentEditorState extends State<NumberArgumentEditor> {
  late final _controller = TextEditingController(text: _shown());

  ArgumentField get _field => widget.field;

  String _shown() {
    final value = _field.value;
    if (_field.isMixed || value is! num) return "";
    return NumberArgumentEditor.format(value);
  }

  @override
  void didUpdateWidget(NumberArgumentEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Leave the text alone while it already means the value, so "1." stays
    final value = _field.value;
    final typed = double.tryParse(_controller.text.trim());
    final isSame = _field.isMixed
        ? _controller.text.isEmpty
        : value is num
        ? typed == value.toDouble()
        : _controller.text.trim().isEmpty;
    if (!isSame) _controller.text = _shown();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onText(String text) {
    if (text.trim().isEmpty) return _field.onChanged(null);
    final number = double.tryParse(text.trim());
    if (number != null && number.isFinite) {
      _field.onChanged(NumberArgumentEditor.toStored(number));
    }
  }

  void _onSlider(double value, ({double min, double max}) range) {
    // Wide ranges move in whole numbers, narrow ones in hundredths
    final snapped = range.max - range.min >= 50
        ? value.roundToDouble()
        : (value * 100).roundToDouble() / 100;
    _field.onChanged(NumberArgumentEditor.toStored(snapped));
  }

  @override
  Widget build(BuildContext context) {
    final range = widget.range;
    final value = _field.value;
    final input = ToxenTextInput(
      controller: _controller,
      hint: _field.isMixed ? "Mixed" : _field.argument.placeholder ?? "Not set",
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r"^-?\d*\.?\d*")),
      ],
      onChanged: _onText,
    );
    return InspectorFrame(
      label: _field.label,
      description: _field.argument.description,
      isMixed: _field.isMixed,
      trailing: _field.argument.required || value == null && !_field.isMixed
          ? null
          : ClearArgumentButton(onPressed: () => _field.onChanged(null)),
      child: range == null
          ? input
          : Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Opacity(
                    opacity: _field.isMixed || value is! num ? 0.5 : 1,
                    child: ToxenSlider(
                      value: value is num ? value.toDouble() : range.min,
                      min: range.min,
                      max: range.max,
                      onChanged: (picked) => _onSlider(picked, range),
                    ),
                  ),
                ),
                SizedBox(width: _field.isTouch ? 104 : 88, child: input),
              ],
            ),
    );
  }
}
