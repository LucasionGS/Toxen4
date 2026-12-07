import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_colors.dart";
import "../../../toxen/storyboard/storyboard_component.dart";
import "../../../toxen/storyboard/storyboard_values.dart";
import "../model/component_catalog.dart";
import "../model/editor_commands.dart";
import "../model/editor_event.dart";
import "../model/point_data.dart";
import "../storyboard_editor_session.dart";
import "inflated_stack.dart";

/// The editing overlay of the live preview: when exactly one event is
/// selected and its component has `point` or `path` arguments, they are
/// drawn on the preview and can be edited there.
///
/// - Each point argument is a handle with a label, in its own colour. Drag it.
/// - Each path argument is a dashed line through draggable dots, with a
///   faint segment from the last point back to the first (a looping path
///   closes). The path's name is written at its first dot.
/// - While `EditorState.drawingPath` names a path ("Draw on preview" in the
///   inspector), a click or tap on empty preview space adds a point to it,
///   and a right-click or long-press on one of its dots removes that dot.
///   Esc stops drawing (`EditorKeys`).
///
/// Drags use the state's gesture, so one drag is one undo step. Adding or
/// removing a dot is a step of its own. Both are the inspector's `SetArgument`
/// command. Positions are fractions of the background, local position divided
/// by [size], and clamped to 0 to 1.
///
/// The overlay belongs inside the preview's window-sized box, so its local
/// coordinates are window pixels, and that box must give it tight
/// constraints. [scale] is how much the preview shrinks that box on screen,
/// which keeps handles the same size on screen and at least 44 px to hit with
/// [isTouch]. Without a selection to edit it draws nothing and takes no
/// pointer events, and elsewhere only the handles do (everything, while
/// drawing). A handle on the edge of the box can be hit on its whole hit
/// box, also the half outside it, if every box above the overlay takes
/// events that far out too (`InflatedStack`, `Transform`).
class PreviewHandles extends StatefulWidget {
  /// Creates the overlay of [session] for a preview of window [size] shown at
  /// [scale].
  const PreviewHandles({
    super.key,
    required this.session,
    required this.size,
    this.scale = 1,
    this.isTouch = false,
  });

  final StoryboardEditorSession session;

  /// The window size, which the preview lays the scene out at.
  final Size size;

  /// Screen pixels per window pixel (the `FittedBox` scale).
  final double scale;

  /// Whether to use touch sizes and long-press to remove a dot.
  final bool isTouch;

  /// The colours of the point handles, in the order of the component's point
  /// arguments.
  static const pointColors = [
    Color(0xFF4FC3F7),
    Color(0xFFFFB74D),
    Color(0xFFF06292),
    Color(0xFFAED581),
  ];

  /// The size of a handle's hit target on screen, in dp.
  static double hitSize({required bool isTouch}) => isTouch ? 44 : 28;

  @override
  State<PreviewHandles> createState() => _PreviewHandlesState();
}

class _PreviewHandlesState extends State<PreviewHandles> {
  final _overlayKey = GlobalKey();

  // The distance from the pointer to the handle's centre when it went down,
  // in fractions
  Offset _grab = Offset.zero;

  StoryboardEditorSession get _session => widget.session;

  // One screen pixel in window pixels.
  double get _unit => widget.scale > 0 ? 1 / widget.scale : 1;

  // [global] as a fraction of the background, unclamped.
  Offset _fractionOf(Offset global) {
    final box = _overlayKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return Offset.zero;
    final local = box.globalToLocal(global);
    return Offset(local.dx / widget.size.width, local.dy / widget.size.height);
  }

  StoryboardPoint _clamped(Offset fraction) =>
      PointData.normalize((x: fraction.dx, y: fraction.dy));

  // The pointer went down on the handle at [at], so the drag moves it by
  // how far the pointer travels and it doesn't jump to the pointer.
  void _down(StoryboardPoint at, Offset global) {
    final pointer = _fractionOf(global);
    _grab = Offset(at.x - pointer.dx, at.y - pointer.dy);
  }

  void _dragUpdate(
    EventId id,
    ComponentArgument argument,
    int? index,
    Offset global,
  ) {
    final point = _clamped(_fractionOf(global) + _grab);
    final Object? value;
    if (index == null) {
      value = storyboardPointData(point);
    } else {
      final event = _current(id);
      if (event == null) return;
      final path = _pathOf(event, argument);
      value = PointData.pathData(PointData.replacedAt(path, index, point));
    }
    _session.state.updateGesture(SetArgument({id}, argument.identifier, value));
  }

  void _dragEnd() => _session.state.endGesture();

  // The path as the preview shows it: the data, else the default points.
  List<StoryboardPoint> _pathOf(
    EditorEvent event,
    ComponentArgument argument,
  ) =>
      PointData.tryPath(event.event.data[argument.identifier]) ??
      PointData.tryPath(argument.defaultValue) ??
      const [];

  // The event as it is now, which a handle's build may be a frame behind.
  EditorEvent? _current(EventId id) {
    final events = _session.state.document.byIds({id});
    return events.isEmpty ? null : events.single;
  }

  void _append(EventId id, ComponentArgument argument, Offset local) {
    final event = _current(id);
    if (event == null) return;
    final point = _clamped(
      Offset(local.dx / widget.size.width, local.dy / widget.size.height),
    );
    final path = PointData.appended(_pathOf(event, argument), point);
    _session.state.execute(
      SetArgument(
        {event.id},
        argument.identifier,
        PointData.pathData(path),
        merges: false,
      ),
    );
  }

  void _remove(EventId id, ComponentArgument argument, int index) {
    final event = _current(id);
    if (event == null) return;
    final path = PointData.removedAt(_pathOf(event, argument), index);
    _session.state.execute(
      SetArgument(
        {event.id},
        argument.identifier,
        PointData.pathData(path),
        merges: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _session.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final events = state.document.byIds(state.selection.ids);
        if (events.length != 1) return const SizedBox.shrink();
        final event = events.single;
        final arguments = [
          for (final argument
              in ComponentCatalog.component(event.component)?.arguments ??
                  const <ComponentArgument>[])
            if (argument.type == ComponentArgumentType.point ||
                argument.type == ComponentArgumentType.path)
              argument,
        ];
        if (arguments.isEmpty) return const SizedBox.shrink();
        return _overlay(context, event, arguments, state.drawingPath);
      },
    );
  }

  Widget _overlay(
    BuildContext context,
    EditorEvent event,
    List<ComponentArgument> arguments,
    String? drawing,
  ) {
    final colors = context.toxenColors;
    final unit = _unit;
    final size = widget.size;
    final hit = PreviewHandles.hitSize(isTouch: widget.isTouch) * unit;
    final dot = (widget.isTouch ? 18.0 : 14.0) * unit;
    final paths = <_PathLine>[];
    final children = <Widget>[];
    final handles = <Widget>[];
    var pointColorIndex = 0;
    for (final argument in arguments) {
      if (argument.type == ComponentArgumentType.path) {
        final points = _pathOf(event, argument);
        final isDrawing = drawing == argument.identifier;
        paths.add(_PathLine(points, colors.accentColor, isDrawing));
        if (isDrawing) {
          children.add(
            Positioned.fill(
              child: MouseRegion(
                cursor: SystemMouseCursors.precise,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) =>
                      _append(event.id, argument, details.localPosition),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          );
        }
        for (final (index, point) in points.indexed) {
          handles.add(
            _handle(
              key: ValueKey("${argument.identifier}:$index"),
              point: point,
              color: colors.accentColor,
              diameter: dot * 0.75,
              hit: hit,
              onDown: (global) => _down(point, global),
              onDragUpdate: (global) =>
                  _dragUpdate(event.id, argument, index, global),
              onRemove: isDrawing
                  ? () => _remove(event.id, argument, index)
                  : null,
            ),
          );
        }
        if (points.isNotEmpty) {
          handles.add(
            _label(argument.name, points.first, unit, size, textColor: colors),
          );
        }
      } else {
        final point =
            tryStoryboardPoint(event.event.data[argument.identifier]) ??
            tryStoryboardPoint(argument.defaultValue);
        final color = PreviewHandles
            .pointColors[pointColorIndex++ % PreviewHandles.pointColors.length];
        if (point == null) continue;
        handles.add(
          _handle(
            key: ValueKey(argument.identifier),
            point: point,
            color: color,
            diameter: dot,
            hit: hit,
            isRing: true,
            onDown: (global) => _down(point, global),
            onDragUpdate: (global) =>
                _dragUpdate(event.id, argument, null, global),
          ),
        );
        handles.add(
          _label(argument.name, point, unit, size, textColor: colors),
        );
      }
    }
    return InflatedStack(
      key: _overlayKey,
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      inset: hit / 2,
      children: [
        if (drawing != null)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: colors.accentColor.withValues(alpha: 0.8),
                    width: 3 * unit,
                  ),
                ),
              ),
            ),
          ),
        ...children,
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _PathPainter(paths, unit)),
          ),
        ),
        ...handles,
      ],
    );
  }

  // A draggable handle whose hit box is [hit] window pixels wide and whose
  // dot is [diameter].
  Widget _handle({
    required Key key,
    required StoryboardPoint point,
    required Color color,
    required double diameter,
    required double hit,
    required ValueChanged<Offset> onDown,
    required ValueChanged<Offset> onDragUpdate,
    bool isRing = false,
    VoidCallback? onRemove,
  }) {
    final size = widget.size;
    final unit = _unit;
    return Positioned(
      key: key,
      left: point.x * size.width - hit / 2,
      top: point.y * size.height - hit / 2,
      width: hit,
      height: hit,
      child: MouseRegion(
        cursor: SystemMouseCursors.move,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // A tap on a dot is its own, so drawing doesn't add a point there
          onTap: () {},
          onSecondaryTap: onRemove,
          onLongPress: widget.isTouch ? onRemove : null,
          onPanDown: (details) => onDown(details.globalPosition),
          onPanStart: (_) => _session.state.beginGesture(),
          onPanUpdate: (details) => onDragUpdate(details.globalPosition),
          onPanEnd: (_) => _dragEnd(),
          onPanCancel: _dragEnd,
          child: Center(
            child: Container(
              width: diameter,
              height: diameter,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isRing ? color.withValues(alpha: 0.25) : color,
                border: Border.all(
                  color: isRing ? color : Colors.white,
                  width: (isRing ? 3 : 2) * unit,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0x99000000),
                    blurRadius: 4 * unit,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // The name of an argument next to its handle, on the side with room.
  Widget _label(
    String text,
    StoryboardPoint point,
    double unit,
    Size size, {
    required ToxenColors textColor,
  }) {
    final isLeft = point.x > 0.7;
    final offset = (widget.isTouch ? 18.0 : 14.0) * unit;
    return Positioned(
      left: isLeft ? null : point.x * size.width + offset,
      right: isLeft ? size.width - point.x * size.width + offset : null,
      top: point.y * size.height - 9 * unit,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xB3000000),
            borderRadius: BorderRadius.circular(4 * unit),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 5 * unit,
              vertical: 1 * unit,
            ),
            child: Text(
              text,
              style: TextStyle(
                color: textColor.textPrimary,
                fontSize: 11 * unit,
                height: 1.3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One path to draw: its points, colour and whether it is being drawn.
final class _PathLine {
  const _PathLine(this.points, this.color, this.isDrawing);

  final List<StoryboardPoint> points;
  final Color color;
  final bool isDrawing;
}

/// Paints the paths as dashed polylines, with a faint closing segment.
class _PathPainter extends CustomPainter {
  _PathPainter(this.paths, this.unit);

  final List<_PathLine> paths;

  /// One screen pixel in window pixels.
  final double unit;

  @override
  void paint(Canvas canvas, Size size) {
    for (final line in paths) {
      final points = [
        for (final point in line.points)
          Offset(point.x * size.width, point.y * size.height),
      ];
      if (points.length < 2) continue;
      for (var i = 0; i + 1 < points.length; i++) {
        _dashed(canvas, points[i], points[i + 1], line.color, 1);
      }
      if (points.length > 2) {
        _dashed(canvas, points.last, points.first, line.color, 0.35);
      }
    }
  }

  // A dark line under a coloured one keeps the dashes visible on any
  // background.
  void _dashed(
    Canvas canvas,
    Offset from,
    Offset to,
    Color color,
    double alpha,
  ) {
    final under = Paint()
      ..color = Color.fromRGBO(0, 0, 0, 0.5 * alpha)
      ..strokeWidth = 4 * unit
      ..strokeCap = StrokeCap.round;
    final over = Paint()
      ..color = color.withValues(alpha: alpha)
      ..strokeWidth = 2 * unit
      ..strokeCap = StrokeCap.round;
    final length = (to - from).distance;
    if (length == 0) return;
    final direction = (to - from) / length;
    final dash = 8 * unit;
    final gap = 6 * unit;
    for (var start = 0.0; start < length; start += dash + gap) {
      final end = math.min(start + dash, length);
      canvas.drawLine(from + direction * start, from + direction * end, under);
      canvas.drawLine(from + direction * start, from + direction * end, over);
    }
  }

  @override
  bool shouldRepaint(_PathPainter oldDelegate) => true;
}
