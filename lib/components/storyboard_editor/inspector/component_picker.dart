import "package:material_ui/material_ui.dart";

/// Every registered component, grouped by `ComponentCategory` in lane
/// order, with a search field. Each entry shows the category icon, the
/// name, and the argument names as a hint. Picking one calls [onPicked].
class ComponentPicker extends StatelessWidget {
  /// Creates the picker.
  const ComponentPicker({
    super.key,
    required this.onPicked,
    this.selected,
    this.isTouch = false,
  });

  /// Called with the chosen component id.
  final ValueChanged<String> onPicked;

  /// The current component, which is marked.
  final String? selected;

  /// Whether to use 48 dp rows.
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}

/// Shows a [ComponentPicker] and returns the chosen id, or null when it is
/// dismissed. It is a modal on desktop and a bottom sheet on mobile
/// (`ToxenLayoutScope.isMobileOf`). The layouts pass this to
/// `TimelineView.pickComponent`, and the mobile add button uses it too.
Future<String?> showComponentPicker(BuildContext context, {String? selected}) {
  // TODO(builder)
  throw UnimplementedError();
}

/// The inspector header's component field: the category icon and the name,
/// which opens [showComponentPicker] when tapped.
class ComponentSelectField extends StatelessWidget {
  /// Creates the field.
  const ComponentSelectField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  /// The component id, which may be unknown (a half-written file).
  final String value;

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
