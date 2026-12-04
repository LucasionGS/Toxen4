import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_field.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";
import "toxen_menu.dart";
import "toxen_surfaces.dart";

/// One choice of a [ToxenSelect].
@immutable
class ToxenSelectOption<T> {
  /// Creates an option. [label] is also what the closed select shows.
  const ToxenSelectOption({
    required this.value,
    required this.label,
    this.rowBuilder,
    this.enabled = true,
  });

  /// Value passed to `onChanged` when chosen.
  final T value;

  /// Text of the choice.
  final String label;

  /// Replaces the plain label in the open list (the background selector
  /// draws a preview and a menu here); the closed select still shows
  /// [label].
  final WidgetBuilder? rowBuilder;

  /// Whether the choice can be picked.
  final bool enabled;
}

/// A drop-down select in Toxen's input look (`docs/toxen3-design.md` §4.10).
///
/// The list opens as a [MenuAnchor], so it scrolls, flips at the screen edge
/// and follows arrow keys.
class ToxenSelect<T> extends StatefulWidget {
  /// Creates a select over [options] with [value] chosen.
  const ToxenSelect({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.description,
    this.hint,
    this.enabled = true,
    this.leading,
    this.maxMenuHeight = 320,
  });

  /// The choices, in order.
  final List<ToxenSelectOption<T>> options;

  /// The chosen value; null (or a value matching no option) shows [hint].
  final T? value;

  /// Called with the chosen value; null disables the select.
  final ValueChanged<T>? onChanged;

  /// Label above the select.
  final String? label;

  /// Help line under the select.
  final String? description;

  /// Text shown when nothing is chosen.
  final String? hint;

  /// Whether the select reacts to input.
  final bool enabled;

  /// Widget drawn before the chosen label in the closed select.
  final Widget? leading;

  /// Tallest the open list gets before it scrolls.
  final double maxMenuHeight;

  @override
  State<ToxenSelect<T>> createState() => _ToxenSelectState<T>();
}

class _ToxenSelectState<T> extends State<ToxenSelect<T>> {
  final _controller = MenuController();
  bool _open = false;

  bool get _enabled => widget.enabled && widget.onChanged != null;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenField(
      label: widget.label,
      description: widget.description,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 240.0;
          return MenuAnchor(
            controller: _controller,
            alignmentOffset: const Offset(0, 4),
            onOpen: () => setState(() => _open = true),
            onClose: () => setState(() => _open = false),
            style: toxenMenuStyle(colors).copyWith(
              minimumSize: WidgetStatePropertyAll(Size(width, 0)),
              maximumSize: WidgetStatePropertyAll(
                Size(width, widget.maxMenuHeight),
              ),
            ),
            menuChildren: [
              for (final option in widget.options) _optionItem(colors, option),
            ],
            builder: (context, controller, child) => _Trigger(
              label: _selectedLabel(),
              hint: widget.hint,
              leading: widget.leading,
              open: _open,
              enabled: _enabled,
              onTap: () => _open ? controller.close() : controller.open(),
            ),
          );
        },
      ),
    );
  }

  String? _selectedLabel() {
    for (final option in widget.options) {
      if (option.value == widget.value) return option.label;
    }
    return null;
  }

  Widget _optionItem(ToxenColors colors, ToxenSelectOption<T> option) {
    final selected = option.value == widget.value;
    final rowBuilder = option.rowBuilder;
    return MenuItemButton(
      onPressed: option.enabled
          ? () => widget.onChanged?.call(option.value)
          : null,
      style: toxenMenuItemStyle(colors, selected: selected),
      child: rowBuilder != null
          ? Builder(builder: rowBuilder)
          : Text(option.label, overflow: TextOverflow.ellipsis),
    );
  }
}

class _Trigger extends StatelessWidget {
  const _Trigger({
    required this.label,
    required this.hint,
    required this.leading,
    required this.open,
    required this.enabled,
    required this.onTap,
  });

  final String? label;
  final String? hint;
  final Widget? leading;
  final bool open;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final style = ToxenSurfaces.fieldText(colors);
    return ToxenInteractive(
      onTap: onTap,
      enabled: enabled,
      builder: (context, state) {
        final shown = label ?? hint ?? "";
        return AnimatedContainer(
          duration: ToxenMetrics.normal,
          curve: ToxenMetrics.spring,
          padding: ToxenSurfaces.fieldPadding,
          decoration: ToxenSurfaces.field(
            colors,
            focused: open || state.focused,
            hovered: state.isHot,
            enabled: enabled,
          ),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              Expanded(
                child: Text(
                  shown,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(
                    color: label == null || !enabled
                        ? colors.textMuted
                        : colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: ToxenMetrics.fast,
                child: ToxenIcon(
                  "chevron-down",
                  size: 16,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
