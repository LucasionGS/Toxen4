import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../../../theme/kit/toxen_text_input.dart";
import "../../../../toxen/storyboard/storyboard_values.dart";
import "../../model/point_data.dart";
import "../argument_editor.dart";
import "../inspector_widgets.dart";

/// A point argument: X and Y fields, each from 0 (left, top) to 1 (right,
/// bottom) of the background, with three decimals. The preview shows the same
/// point as a handle to drag.
///
/// A value outside 0 to 1 is clamped. Clearing the argument removes it, and
/// the component then uses its own default. With [ArgumentField.isMixed] both
/// fields are empty with a "Mixed" hint, and a change to either sets every
/// selected event, keeping the other coordinate of the primary event.
class PointArgumentEditor extends StatefulWidget {
  /// Creates the editor.
  const PointArgumentEditor(this.field, {super.key});

  final ArgumentField field;

  @override
  State<PointArgumentEditor> createState() => _PointArgumentEditorState();
}

class _PointArgumentEditorState extends State<PointArgumentEditor> {
  late final _x = TextEditingController(text: _shown(true));
  late final _y = TextEditingController(text: _shown(false));
  final _xFocus = FocusNode();
  final _yFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _xFocus.addListener(() => _showStored(_xFocus, _x, true));
    _yFocus.addListener(() => _showStored(_yFocus, _y, false));
  }

  // When the field loses focus or is submitted, the text becomes what was
  // stored, so "1.5" shows as the clamped "1"
  void _showStored(
    FocusNode focus,
    TextEditingController controller,
    bool isX,
  ) {
    if (!focus.hasFocus) controller.text = _shown(isX);
  }

  ArgumentField get _field => widget.field;

  // The point in the data, or null when unset or not a point.
  StoryboardPoint? get _value => tryStoryboardPoint(_field.value);

  // What the component uses when the argument is unset.
  StoryboardPoint? get _default =>
      tryStoryboardPoint(_field.argument.defaultValue);

  String _shown(bool isX) {
    final point = _value;
    if (_field.isMixed || point == null) return "";
    return PointData.format(isX ? point.x : point.y);
  }

  @override
  void didUpdateWidget(PointArgumentEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync(_x, true);
    _sync(_y, false);
  }

  // Leaves the text alone while it already means the value, so "0." stays
  void _sync(TextEditingController controller, bool isX) {
    final point = _value;
    final typed = double.tryParse(controller.text.trim());
    final isSame = _field.isMixed || point == null
        ? controller.text.isEmpty
        : typed != null &&
              PointData.roundFraction(typed) == (isX ? point.x : point.y);
    if (!isSame) controller.text = _shown(isX);
  }

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    _xFocus.dispose();
    _yFocus.dispose();
    super.dispose();
  }

  void _onText(String text, {required bool isX}) {
    final number = double.tryParse(text.trim());
    if (number == null || !number.isFinite) return;
    final current = _value ?? _default ?? (x: 0.5, y: 0.5);
    final next = isX ? (x: number, y: current.y) : (x: current.x, y: number);
    _field.onChanged(storyboardPointData(PointData.normalize(next)));
  }

  Widget _input(
    TextEditingController controller,
    String label, {
    required bool isX,
  }) {
    final fallback = _default;
    return Expanded(
      child: ToxenTextInput(
        controller: controller,
        label: label,
        hint: _field.isMixed
            ? "Mixed"
            : fallback == null
            ? "Not set"
            : PointData.format(isX ? fallback.x : fallback.y),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r"^\d*\.?\d*")),
        ],
        focusNode: isX ? _xFocus : _yFocus,
        onChanged: (text) => _onText(text, isX: isX),
        onSubmitted: (_) => controller.text = _shown(isX),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final description = _field.argument.description;
    final hint = description != null && description.contains("preview")
        ? description
        : "${description ?? ""} Drag it on the preview.".trim();
    return InspectorFrame(
      label: _field.label,
      description: hint,
      isMixed: _field.isMixed,
      trailing: _field.argument.required || _value == null && !_field.isMixed
          ? null
          : ClearArgumentButton(onPressed: () => _field.onChanged(null)),
      child: Row(
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_input(_x, "X", isX: true), _input(_y, "Y", isX: false)],
      ),
    );
  }
}
