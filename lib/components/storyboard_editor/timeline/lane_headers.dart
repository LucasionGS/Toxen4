import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_icon_button.dart";
import "../../../theme/kit/toxen_interactive.dart";
import "../../../theme/kit/toxen_surfaces.dart";
import "../../../theme/kit/toxen_tooltip.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_metrics.dart";
import "../model/component_catalog.dart";
import "../model/editor_actions.dart";
import "../model/editor_viewport.dart";
import "lane_layout.dart";
import "timeline_painter.dart";
import "timeline_touch_input.dart";
import "timeline_view.dart";

/// The column left of the lanes, scrolled with them (`viewport.scrollY`).
/// It has a blank cell beside the ruler and waveform, then one header per
/// lane, then "+ Add lane".
///
/// On desktop a header shows the category icon, the component name, the
/// event count, and a "+" that adds an event of that component at the
/// playhead (`EditorActions.addEventAt`). On touch a header shows only the
/// icon (`metrics.headerWidth` = 44). A tap on it shows the name in a
/// tooltip, and a long-press adds an event at the playhead.
///
/// "+ Add lane" calls `view.pickComponent` and then
/// `EditorState.addLane`.
class LaneHeaders extends StatelessWidget {
  /// Creates the headers of [view].
  const LaneHeaders({super.key, required this.view});

  final TimelineInputHost view;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final metrics = view.metrics;
    final layout = view.layout;
    final isTouch = metrics.handleWidth > 0;
    final lanes = layout.lanes;
    return Container(
      width: metrics.headerWidth,
      decoration: BoxDecoration(
        color: colors.primaryBg,
        border: Border(right: BorderSide(color: colors.borderSecondary)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: view.tracksTop),
          Expanded(
            child: ClipRect(
              child: Flow(
                delegate: _ScrollDelegate(view.state.viewport),
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < lanes.length; i++) ...[
                        _LaneHeader(
                          view: view,
                          lane: lanes[i],
                          isOdd: i.isOdd,
                          isTouch: isTouch,
                        ),
                        SizedBox(
                          height: metrics.laneGap,
                          child: ColoredBox(
                            color: const Color(0xFFFFFFFF)
                                .withValues(alpha: 0.07),
                          ),
                        ),
                      ],
                      SizedBox(
                        height: metrics.emptyLaneHeight,
                        child: _AddLaneButton(view: view, isTouch: isTouch),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Moves the headers by the lanes' vertical scroll at paint time, so
// scrolling repaints them without a rebuild.
class _ScrollDelegate extends FlowDelegate {
  _ScrollDelegate(this.viewport) : super(repaint: viewport);

  final EditorViewport viewport;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth);

  @override
  void paintChildren(FlowPaintingContext context) {
    context.paintChild(
      0,
      transform: Matrix4.translationValues(0, -viewport.scrollY, 0),
    );
  }

  @override
  bool shouldRepaint(_ScrollDelegate oldDelegate) =>
      !identical(oldDelegate.viewport, viewport);
}

class _LaneHeader extends StatelessWidget {
  const _LaneHeader({
    required this.view,
    required this.lane,
    required this.isOdd,
    required this.isTouch,
  });

  final TimelineInputHost view;
  final Lane lane;
  final bool isOdd;
  final bool isTouch;

  void _addAtPlayhead() {
    final position = view.session.host.position;
    view.state.addEventAt(lane.component, position);
    view.state.viewport.reveal(position.inMicroseconds / 1000);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final metrics = view.metrics;
    final category = lane.category;
    final categoryColor = Color(category.colorValue);
    final name = ComponentCatalog.name(lane.component);
    // The header lines up with the lane's first row
    final rowHeight = metrics.rowHeight + 2 * metrics.lanePadding;
    final headerHeight = lane.height < rowHeight ? lane.height : rowHeight;

    final Widget content;
    if (isTouch) {
      // A tap shows the name, since a long-press adds an event
      content = Tooltip(
        message: "$name (${lane.count})",
        triggerMode: TooltipTriggerMode.tap,
        preferBelow: false,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: ToxenSurfaces.dropdownFill,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
          border: Border.all(color: colors.accentColorDim),
        ),
        textStyle: TextStyle(
          color: colors.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () {
            timelineHaptic();
            _addAtPlayhead();
          },
          child: Center(
            child: TimelineIcon(category.icon, size: 20, color: categoryColor),
          ),
        ),
      );
    } else {
      content = Row(
        children: [
          const SizedBox(width: 10),
          TimelineIcon(category.icon, size: 15, color: categoryColor),
          const SizedBox(width: 8),
          Expanded(
            child: ToxenTooltip(
              message: name,
              child: Text(
                _shortName(name, category),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          if (lane.count > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                "${lane.count}",
                style: TextStyle(color: colors.textMuted, fontSize: 11),
              ),
            ),
          ToxenIconButton(
            icon: "plus",
            size: 24,
            iconSize: 14,
            subtle: true,
            tooltip: "Add $name at the playhead",
            onPressed: _addAtPlayhead,
          ),
          const SizedBox(width: 4),
        ],
      );
    }

    return Container(
      height: lane.height,
      decoration: BoxDecoration(
        color: isOdd ? const Color(0xFFFFFFFF).withValues(alpha: 0.025) : null,
        border: Border(left: BorderSide(color: categoryColor, width: 3)),
      ),
      alignment: Alignment.topCenter,
      child: SizedBox(height: headerHeight, child: content),
    );
  }
}

// The name without what the category icon already says, so the narrow
// header tells lanes apart.
// Example: "Visualizer Color Transition" -> "Color Transition",
// "Philips Hue: Color" -> "Color"
String _shortName(String name, ComponentCategory category) {
  final colon = name.indexOf(": ");
  if (colon >= 0) return name.substring(colon + 2);
  final prefix = "${category.label} ";
  if (name.length > prefix.length && name.startsWith(prefix)) {
    return name.substring(prefix.length);
  }
  return name;
}

class _AddLaneButton extends StatelessWidget {
  const _AddLaneButton({required this.view, required this.isTouch});

  final TimelineInputHost view;
  final bool isTouch;

  Future<void> _addLane(BuildContext context) async {
    final component = await view.pickComponent(context);
    if (component == null) return;
    view.state.addLane(component);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    if (isTouch) {
      return Center(
        child: ToxenIconButton(
          icon: "plus",
          size: 36,
          iconSize: 18,
          subtle: true,
          tooltip: "Add lane",
          onPressed: () => _addLane(context),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: ToxenInteractive(
        onTap: () => _addLane(context),
        builder: (context, interaction) => Container(
          decoration: BoxDecoration(
            color: interaction.hovered ? colors.surfaceBgHover : null,
            borderRadius: BorderRadius.circular(6),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              TimelineIcon("plus", size: 14, color: colors.textSecondary),
              const SizedBox(width: 8),
              Text(
                "Add lane",
                style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A Tabler icon drawn from [TimelineIcons], so an icon that isn't bundled
/// yet leaves a blank space instead of failing.
class TimelineIcon extends StatelessWidget {
  /// Creates the icon [name].
  const TimelineIcon(this.name, {super.key, required this.size, this.color});

  /// Tabler icon name.
  final String name;

  final double size;

  /// The tint; null is the primary text colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _IconPainter(
        name,
        color ?? context.toxenColors.textPrimary,
        TimelineIcons.shared,
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.name, this.color, this.icons) : super(repaint: icons);

  final String name;
  final Color color;
  final TimelineIcons icons;

  @override
  void paint(Canvas canvas, Size size) {
    icons.paint(canvas, name, Offset.zero & size, color);
  }

  @override
  bool shouldRepaint(_IconPainter oldDelegate) =>
      oldDelegate.name != name || oldDelegate.color != color;
}
