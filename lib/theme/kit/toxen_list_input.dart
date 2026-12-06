import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_layout_scope.dart";
import "../toxen_metrics.dart";
import "toxen_field.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";
import "toxen_press_focus.dart";
import "toxen_text_input.dart";

/// A list of short strings shown as removable chips with a field to add
/// more (`docs/toxen3-design.md` §4.15: Edit Song co-artists and tags).
class ToxenListInput extends StatefulWidget {
  /// Creates a list input over [values].
  const ToxenListInput({
    super.key,
    required this.values,
    required this.onChanged,
    this.label,
    this.description,
    this.hint = "Add and press Enter",
    this.enabled = true,
  });

  /// The current entries, in order.
  final List<String> values;

  /// Called with the new list when an entry is added or removed.
  final ValueChanged<List<String>> onChanged;

  /// Label above the chips.
  final String? label;

  /// Help line under the field.
  final String? description;

  /// Placeholder of the add field.
  final String hint;

  /// Whether the list can be edited.
  final bool enabled;

  @override
  State<ToxenListInput> createState() => _ToxenListInputState();
}

class _ToxenListInputState extends State<ToxenListInput> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _add(String text) {
    final value = text.trim();
    _controller.clear();
    if (value.isNotEmpty && !widget.values.contains(value)) {
      widget.onChanged([...widget.values, value]);
    }
    _focusNode.requestFocus();
  }

  void _remove(String value) {
    widget.onChanged([
      for (final item in widget.values)
        if (item != value) item,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return ToxenField(
      label: widget.label,
      description: widget.description,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.values.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 10,
                children: [
                  for (final value in widget.values)
                    _Chip(
                      label: value,
                      onRemove: widget.enabled ? () => _remove(value) : null,
                    ),
                ],
              ),
            ),
          ToxenTextInput(
            controller: _controller,
            focusNode: _focusNode,
            hint: widget.hint,
            enabled: widget.enabled,
            onSubmitted: _add,
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback? onRemove;

  static const _removeSize = 20.0;
  static const _removeColor = Color(0xFFFF4757);

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final remove = onRemove;
    // No hover on touch, so the remove button is always there
    final isTouch = ToxenLayoutScope.isMobileOf(context);
    const radius = BorderRadius.all(Radius.circular(ToxenMetrics.radiusSm));
    final chip = ToxenInteractive(
      enabled: remove != null,
      cursor: SystemMouseCursors.basic,
      semanticsLabel: label,
      builder: (context, state) {
        final hot = state.isHot;
        final showRemove = hot || state.focused || isTouch;
        return ToxenFocusRing(
          focused: state.focused,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: ToxenMetrics.fast,
            curve: ToxenMetrics.spring,
            transformAlignment: Alignment.center,
            transform: Matrix4.translationValues(0, hot ? -2 : 0, 0)
              ..scaleByDouble(hot ? 1.02 : 1, hot ? 1.02 : 1, 1, 1),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: hot
                          ? [colors.accentColorHover, colors.accentColorActive]
                          : [colors.accentColorDim, colors.accentColorHover],
                    ),
                    borderRadius: radius,
                    border: Border.all(color: colors.accentColorDim),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                if (onRemove != null)
                  Positioned(
                    top: -8,
                    right: -6,
                    child: AnimatedOpacity(
                      opacity: showRemove ? 1 : 0,
                      duration: ToxenMetrics.fast,
                      child: IgnorePointer(
                        ignoring: !showRemove,
                        child: GestureDetector(
                          onTap: onRemove,
                          child: const MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: _removeColor,
                                shape: BoxShape.circle,
                              ),
                              child: SizedBox.square(
                                dimension: _removeSize,
                                child: Center(
                                  child: ToxenIcon(
                                    "x",
                                    size: 12,
                                    color: Color(0xFFFFFFFF),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (remove == null) return chip;
    // A focused chip is removed with Backspace or Delete
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.backspace): remove,
        const SingleActivator(LogicalKeyboardKey.delete): remove,
      },
      child: chip,
    );
  }
}
