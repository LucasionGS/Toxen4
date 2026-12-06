import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_icon.dart";
import "../../../theme/kit/toxen_interactive.dart";
import "../../../theme/kit/toxen_modal.dart";
import "../../../theme/kit/toxen_surfaces.dart";
import "../../../theme/kit/toxen_text_input.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_layout_scope.dart";
import "../../../theme/toxen_metrics.dart";
import "../../../toxen/storyboard/storyboard_component.dart";
import "../../../toxen/storyboard/storyboard_components.dart";
import "../model/component_catalog.dart";
import "inspector_widgets.dart";

/// Every registered component, grouped by `ComponentCategory` in lane
/// order, with a search field. Each entry shows the category icon, the
/// name, and the argument names as a hint. Picking one calls [onPicked].
///
/// It fills the height it is given, so put it in a sized box, a modal or a
/// sheet ([showComponentPicker] does).
class ComponentPicker extends StatefulWidget {
  /// Creates the picker.
  const ComponentPicker({
    super.key,
    required this.onPicked,
    this.selected,
    this.isTouch = false,
    this.autofocusSearch = false,
  });

  /// Called with the chosen component id.
  final ValueChanged<String> onPicked;

  /// The current component, which is marked.
  final String? selected;

  /// Whether to use 48 dp rows.
  final bool isTouch;

  /// Whether the search field takes focus at once (desktop, where it opens
  /// the keyboard on nothing).
  final bool autofocusSearch;

  @override
  State<ComponentPicker> createState() => _ComponentPickerState();
}

class _ComponentPickerState extends State<ComponentPicker> {
  String _query = "";

  bool _matches(StoryboardComponent component, String query) {
    if (query.isEmpty) return true;
    final category = ComponentCatalog.category(component.id).label;
    final haystack = [
      component.name,
      component.id,
      category,
      for (final argument in component.arguments) argument.name,
    ].join("\n").toLowerCase();
    return query.split(RegExp(r"\s+")).every(haystack.contains);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final query = _query.trim().toLowerCase();
    final groups = [
      for (final category in ComponentCategory.values)
        (
          category: category,
          components: [
            for (final component in ComponentCatalog.inCategory(
              category,
              includeAliases: false,
            ))
              if (_matches(component, query)) component,
          ],
        ),
    ].where((group) => group.components.isNotEmpty).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToxenTextInput(
          leadingIcon: "search",
          hint: "Search components",
          autofocus: widget.autofocusSearch,
          onChanged: (text) => setState(() => _query = text),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: groups.isEmpty
              ? Center(
                  child: Text(
                    "No component matches \"${_query.trim()}\".",
                    style: TextStyle(color: colors.textMuted, fontSize: 14),
                  ),
                )
              : ListView(
                  children: [
                    for (final group in groups) ...[
                      _GroupHeader(category: group.category),
                      for (final component in group.components)
                        _ComponentRow(
                          component: component,
                          category: group.category,
                          isSelected: component.id == widget.selected,
                          isTouch: widget.isTouch,
                          onTap: () => widget.onPicked(component.id),
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.category});

  final ComponentCategory category;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
      child: Row(
        spacing: 8,
        children: [
          ToxenIcon(categoryIconName(category), size: 14, color: color),
          Text(
            category.label.toUpperCase(),
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _ComponentRow extends StatelessWidget {
  const _ComponentRow({
    required this.component,
    required this.category,
    required this.isSelected,
    required this.isTouch,
    required this.onTap,
  });

  final StoryboardComponent component;
  final ComponentCategory category;
  final bool isSelected;
  final bool isTouch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final hint = component.arguments
        .map((argument) => argument.name)
        .join(", ");
    return ToxenInteractive(
      key: ValueKey("component:${component.id}"),
      onTap: onTap,
      semanticsLabel: component.name,
      builder: (context, state) => Container(
        constraints: BoxConstraints(minHeight: isTouch ? 52 : 44),
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? colors.accentColorDim
              : state.isHot || state.focused
              ? colors.surfaceBgHover
              : null,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        ),
        child: Row(
          spacing: 12,
          children: [
            CategoryBadge(category: category, size: isTouch ? 36 : 30),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    component.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (hint.isNotEmpty)
                    Text(
                      hint,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                ],
              ),
            ),
            if (isSelected)
              ToxenIcon("check", size: 16, color: colors.accentColor),
          ],
        ),
      ),
    );
  }
}

/// Shows a [ComponentPicker] and returns the chosen id, or null when it is
/// dismissed. It is a modal on desktop and a bottom sheet on mobile
/// (`ToxenLayoutScope.isMobileOf`). The layouts pass this to
/// `TimelineView.pickComponent`, and the mobile add button uses it too.
Future<String?> showComponentPicker(
  BuildContext context, {
  String? selected,
  String title = "Choose a component",
}) {
  if (ToxenLayoutScope.isMobileOf(context)) {
    return showComponentPickerSheet(context, selected: selected, title: title);
  }
  return showComponentPickerDialog(context, selected: selected, title: title);
}

/// Shows the picker in a [showToxenModal] dialog, whatever the platform.
Future<String?> showComponentPickerDialog(
  BuildContext context, {
  String? selected,
  String title = "Choose a component",
}) {
  return showToxenModal<String>(
    context,
    title: title,
    builder: (context) => SizedBox(
      height: 440,
      child: ComponentPicker(
        selected: selected,
        autofocusSearch: true,
        onPicked: (id) => Navigator.of(context).pop(id),
      ),
    ),
  );
}

/// Shows the picker in a tall bottom sheet with touch-sized rows, whatever
/// the platform.
Future<String?> showComponentPickerSheet(
  BuildContext context, {
  String? selected,
  String title = "Choose a component",
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: const Color(0x00000000),
    barrierColor: const Color(0xB3000000),
    builder: (context) {
      final colors = context.toxenColors;
      return FractionallySizedBox(
        heightFactor: 0.85,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ToxenSurfaces.dropdownFill,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(ToxenMetrics.radiusMobileSheet),
            ),
            border: Border(top: BorderSide(color: colors.accentColorDim)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    title,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: ComponentPicker(
                    selected: selected,
                    isTouch: true,
                    onPicked: (id) => Navigator.of(context).pop(id),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// The inspector header's component field: the category icon and the name,
/// which opens [showComponentPicker] when tapped. With [isMixed] it reads
/// "Mixed components" and picking one sets them all.
class ComponentSelectField extends StatelessWidget {
  /// Creates the field.
  const ComponentSelectField({
    super.key,
    required this.value,
    required this.onChanged,
    this.isMixed = false,
  });

  /// The component id, which may be unknown (a half-written file).
  final String value;

  final ValueChanged<String> onChanged;

  /// Whether the selected events have different components.
  final bool isMixed;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final category = ComponentCatalog.category(value);
    final isKnown = storyboardComponentsById.containsKey(value);
    return ToxenInteractive(
      key: const ValueKey("component-select"),
      semanticsLabel: "Component",
      onTap: () async {
        final picked = await showComponentPicker(
          context,
          selected: isMixed ? null : value,
        );
        if (picked != null && (isMixed || picked != value)) onChanged(picked);
      },
      builder: (context, state) => Container(
        constraints: BoxConstraints(minHeight: isMobile ? 48 : 40),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: ToxenSurfaces.field(
          colors,
          focused: state.focused,
          hovered: state.isHot,
        ),
        child: Row(
          spacing: 10,
          children: [
            CategoryBadge(category: category, size: 26),
            Expanded(
              child: Text(
                isMixed
                    ? "Mixed components"
                    : isKnown
                    ? ComponentCatalog.name(value)
                    : "$value (unknown)",
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ToxenIcon("chevron-down", size: 16, color: colors.textMuted),
          ],
        ),
      ),
    );
  }
}
