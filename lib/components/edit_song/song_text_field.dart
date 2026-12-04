import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_text_input.dart";

/// A text field of Edit Song: the song changes while typing ([onChanged]) and
/// is saved on blur or Enter ([onCommit]), as Toxen3 does (`ED-02`).
///
/// The field keeps its own text after the first build; give it a key that
/// changes with the song to start over.
class SongTextField extends StatefulWidget {
  /// Creates a field showing [initialValue].
  const SongTextField({
    super.key,
    required this.label,
    required this.initialValue,
    required this.onChanged,
    required this.onCommit,
    this.description,
    this.icon,
    this.hint,
    this.isNumber = false,
    this.allowNegative = false,
  });

  /// Label above the field.
  final String label;

  /// Text at the start.
  final String initialValue;

  /// Called with the text on every edit.
  final ValueChanged<String> onChanged;

  /// Called when the field loses focus or Enter is pressed.
  final VoidCallback onCommit;

  /// Help line under the field.
  final String? description;

  /// Tabler icon name at the left edge.
  final String? icon;

  /// Placeholder shown when empty.
  final String? hint;

  /// Whether the field takes whole numbers only.
  final bool isNumber;

  /// Whether a number can start with a minus sign.
  final bool allowNegative;

  @override
  State<SongTextField> createState() => _SongTextFieldState();
}

class _SongTextFieldState extends State<SongTextField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus) widget.onCommit();
  }

  @override
  Widget build(BuildContext context) {
    return ToxenTextInput(
      focusNode: _focus,
      initialValue: widget.initialValue,
      label: widget.label,
      description: widget.description,
      leadingIcon: widget.icon,
      hint: widget.hint,
      keyboardType: widget.isNumber
          ? TextInputType.numberWithOptions(signed: widget.allowNegative)
          : null,
      inputFormatters: widget.isNumber
          ? [
              FilteringTextInputFormatter.allow(
                RegExp(widget.allowNegative ? "[-0-9]" : "[0-9]"),
              ),
            ]
          : null,
      onChanged: widget.onChanged,
      onSubmitted: (_) => widget.onCommit(),
    );
  }
}
