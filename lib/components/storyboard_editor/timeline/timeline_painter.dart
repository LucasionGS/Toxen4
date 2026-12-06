import "dart:math" as math;
import "dart:ui" as ui;

import "package:flutter_svg/flutter_svg.dart";
import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_icon.dart";
import "../../../theme/toxen_colors.dart";
import "../../../toxen/storyboard/storyboard_values.dart";
import "../model/beat_grid.dart";
import "../model/component_catalog.dart";
import "../model/editor_event.dart";
import "../model/editor_selection.dart";
import "../model/editor_state.dart";
import "../model/editor_viewport.dart";
import "../storyboard_editor_host.dart";
import "../waveform/waveform_source.dart";
import "lane_layout.dart";
import "timeline_drag.dart";
import "timeline_hit.dart";
import "timeline_metrics.dart";

/// The clips that show resize handles: on touch, the primary selected clip,
/// or the only one. The mouse layout has no handles.
Set<EventId> timelineHandleIds(
  EditorSelection selection,
  TimelineMetrics metrics,
) {
  if (metrics.handleWidth <= 0) return const {};
  final id =
      selection.primary ?? (selection.length == 1 ? selection.ids.first : null);
  return id == null ? const {} : {id};
}

/// The Tabler icons the timeline paints on its canvas, rasterised once.
///
/// A `CustomPainter` can't hold widgets, so the clip and lane icons are
/// loaded from the same SVGs as `ToxenIcon` into white images, then tinted
/// when drawn. Loading is asynchronous: [image] gives null at first and
/// notifies when the image is ready, so painters pass this as `repaint:`. An
/// icon that isn't bundled is never drawn.
final class TimelineIcons extends ChangeNotifier {
  /// Creates an empty cache. The app uses [shared].
  TimelineIcons();

  /// The cache of the running app.
  static final shared = TimelineIcons();

  /// The size icons are rasterised at, in physical pixels. Drawing scales
  /// it down, so it stays sharp up to 3x screens at 16 dp.
  static const rasterSize = 48;

  final _images = <String, ui.Image>{};
  final _pending = <String, Future<void>>{};

  /// The white image of icon [name], or null while it loads or when there is
  /// no such icon. Starts loading it on the first call.
  ui.Image? image(String name) {
    final image = _images[name];
    if (image == null) _pending.putIfAbsent(name, () => _load(name));
    return image;
  }

  /// Loads [names] and completes when they are ready. Tests and screenshot
  /// harnesses call this, since loading needs real asynchronous work.
  Future<void> preload(Iterable<String> names) async {
    for (final name in names) {
      image(name);
    }
    await Future.wait([for (final name in names) ?_pending[name]]);
  }

  Future<void> _load(String name) async {
    try {
      final info = await vg.loadPicture(
        SvgAssetLoader(
          "${ToxenIcon.assetFolder}/$name.svg",
          theme: const SvgTheme(currentColor: Color(0xFFFFFFFF)),
        ),
        null,
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(rasterSize / info.size.width, rasterSize / info.size.height);
      canvas.drawPicture(info.picture);
      info.picture.dispose();
      final picture = recorder.endRecording();
      _images[name] = picture.toImageSync(rasterSize, rasterSize);
      picture.dispose();
      notifyListeners();
    } catch (_) {
      // An icon that isn't bundled stays missing, and nothing is drawn for it
    }
  }

  /// Draws icon [name] into [rect], tinted [color]. Draws nothing while it
  /// loads.
  void paint(Canvas canvas, String name, Rect rect, Color color) {
    final image = this.image(name);
    if (image == null) return;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      Paint()
        ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn)
        ..filterQuality = FilterQuality.medium,
    );
  }
}

/// Paints the canvas part of the timeline, right of the lane headers, from
/// top to bottom:
///
/// - the ruler, with bar.beat labels and times from `BeatGrid.linesIn`;
/// - the waveform track, when [peaks] is set;
/// - lane backgrounds and grid lines;
/// - the clips: a category colour or the clip's own colour, the category
///   icon and component name, the `ComponentCatalog.summary` (text, swatch,
///   from → to), and a selected outline with handles on touch;
/// - the overlay: marquee, snap line, hover edge;
/// - the playhead, read from `host.position` at paint time.
///
/// Pure drawing: it changes nothing. [repaint] merges the session's frame,
/// the state, the viewport and the overlay.
class TimelinePainter extends CustomPainter {
  /// Creates the painter.
  TimelinePainter({
    required this.state,
    required this.layout,
    required this.host,
    required this.metrics,
    required this.overlay,
    required this.colors,
    required this.tracksTop,
    required Listenable repaint,
    this.peaks,
    this.fontFamily,
    TimelineIcons? icons,
  }) : icons = icons ?? TimelineIcons.shared,
       super(repaint: repaint);

  final EditorState state;
  final LaneLayout layout;
  final StoryboardEditorHost host;
  final TimelineMetrics metrics;
  final TimelineOverlay overlay;
  final ToxenColors colors;

  /// Where the lanes start: `metrics.tracksTop(hasWaveform: peaks != null)`.
  final double tracksTop;

  /// The waveform, or null to leave the track out.
  final WaveformPeaks? peaks;

  /// The font of the labels, the app's body font.
  final String? fontFamily;

  /// Where the clip icons come from. Pass the same cache in `repaint`, so
  /// icons appear once they load.
  final TimelineIcons icons;

  // Text drawn on the canvas is laid out once and kept, since the same
  // labels are drawn every frame.
  static final _labels = <(String, double, int, bool), TextPainter>{};
  static const _maxLabels = 600;

  // The ruler's labels need this much room, in pixels.
  static const _barLabelSpacing = 44.0;
  static const _timeLabelSpacing = 72.0;

  // Grid lines closer than this are dropped.
  static const _gridSpacing = 7.0;

  static const _clipRadius = Radius.circular(4);

  static const _white = Color(0xFFFFFFFF);
  static const _black = Color(0xFF000000);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final viewport = state.viewport;
    canvas.clipRect(Offset.zero & size);
    final startMs = viewport.timeAt(0);
    final endMs = viewport.timeAt(size.width);
    final grid = state.grid;

    final lanesArea = Rect.fromLTRB(0, tracksTop, size.width, size.height);
    canvas.save();
    canvas.clipRect(lanesArea);
    _paintLanes(canvas, size, viewport);
    _paintGrid(canvas, lanesArea, viewport, grid, startMs, endMs);
    _paintClips(canvas, size, viewport, startMs, endMs);
    _paintMarquee(canvas);
    canvas.restore();

    _paintRuler(canvas, size, viewport, grid, startMs, endMs);
    final peaks = this.peaks;
    if (peaks != null) _paintWaveform(canvas, size, viewport, peaks);
    _paintSnapLine(canvas, size, viewport);
    _paintPlayhead(canvas, size, viewport);
  }

  //#region Lanes and grid

  void _paintLanes(Canvas canvas, Size size, EditorViewport viewport) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.primaryBg);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = _black.withValues(alpha: 0.22),
    );
    final stripe = Paint()..color = _white.withValues(alpha: 0.025);
    final line = Paint()..color = _white.withValues(alpha: 0.07);
    for (var i = 0; i < layout.lanes.length; i++) {
      final lane = layout.lanes[i];
      final top = tracksTop + lane.top - viewport.scrollY;
      if (top > size.height || top + lane.height < tracksTop) continue;
      if (i.isOdd) {
        canvas.drawRect(Rect.fromLTWH(0, top, size.width, lane.height), stripe);
      }
      canvas.drawRect(
        Rect.fromLTWH(0, top + lane.height, size.width, metrics.laneGap),
        line,
      );
    }
  }

  void _paintGrid(
    Canvas canvas,
    Rect area,
    EditorViewport viewport,
    BeatGrid grid,
    double startMs,
    double endMs,
  ) {
    final lines = grid.linesIn(
      startMs,
      endMs,
      minSpacingMs: _gridSpacing * viewport.msPerPx,
    );
    final bar = Paint()..color = _white.withValues(alpha: 0.13);
    final beat = Paint()..color = _white.withValues(alpha: 0.065);
    final step = Paint()..color = _white.withValues(alpha: 0.03);
    for (final line in lines) {
      final x = viewport.xOf(line.ms).roundToDouble();
      final paint = switch (line.kind) {
        GridLineKind.bar => bar,
        GridLineKind.beat => beat,
        GridLineKind.step => step,
      };
      canvas.drawRect(Rect.fromLTWH(x, area.top, 1, area.height), paint);
    }
  }

  //#endregion

  //#region Clips

  void _paintClips(
    Canvas canvas,
    Size size,
    EditorViewport viewport,
    double startMs,
    double endMs,
  ) {
    final selection = state.selection;
    final handles = timelineHandleIds(selection, metrics);
    final hover = overlay.hover;
    for (final lane in layout.lanes) {
      final laneTop = tracksTop + lane.top - viewport.scrollY;
      if (laneTop > size.height || laneTop + lane.height < tracksTop) {
        continue;
      }
      final laneColor = Color(lane.category.colorValue);
      for (final clip in lane.clips) {
        final event = clip.event;
        // The narrowest clip is still drawn minClipWidth wide
        final minMs = metrics.minClipWidth * viewport.msPerPx;
        if (event.startMs > endMs || event.endMs + minMs < startMs) continue;
        final rect = layout.clipRect(clip, viewport, tracksTop: tracksTop);
        final isSelected = selection.contains(clip.id);
        final hoverPart = hover is ClipHit && hover.id == clip.id
            ? hover.part
            : null;
        _paintClip(
          canvas,
          rect,
          event,
          laneColor,
          lane.category,
          size.width,
          isSelected: isSelected,
          hoverPart: hoverPart,
        );
        if (handles.contains(clip.id)) _paintHandles(canvas, rect);
      }
    }
  }

  void _paintClip(
    Canvas canvas,
    Rect rect,
    EditorEvent event,
    Color laneColor,
    ComponentCategory category,
    double width, {
    required bool isSelected,
    required ClipPart? hoverPart,
  }) {
    final summary = ComponentCatalog.summary(event.event);
    final fill = Color.lerp(laneColor, _black, isSelected ? 0.2 : 0.45)!;
    final shape = RRect.fromRectAndRadius(rect, _clipRadius);
    canvas.drawRRect(shape, Paint()..color = fill);

    // A colour transition runs along the bottom as a gradient
    final color = summary.color;
    if (color != null) {
      final from = _colorOf(color);
      final to = summary.toColor == null ? from : _colorOf(summary.toColor!);
      final band = Rect.fromLTRB(
        rect.left,
        rect.bottom - 4,
        rect.right,
        rect.bottom,
      );
      canvas.save();
      canvas.clipRRect(shape);
      canvas.drawRect(
        band,
        Paint()
          ..shader = ui.Gradient.linear(band.centerLeft, band.centerRight, [
            from,
            to,
          ]),
      );
      canvas.restore();
    }

    if (hoverPart != null && hoverPart != ClipPart.body) {
      final edge = hoverPart == ClipPart.startEdge
          ? Rect.fromLTWH(rect.left, rect.top, 3, rect.height)
          : Rect.fromLTWH(rect.right - 3, rect.top, 3, rect.height);
      canvas.save();
      canvas.clipRRect(shape);
      canvas.drawRect(edge, Paint()..color = _white.withValues(alpha: 0.8));
      canvas.restore();
    } else if (hoverPart == ClipPart.body && !isSelected) {
      canvas.drawRRect(shape, Paint()..color = _white.withValues(alpha: 0.06));
    }

    canvas.drawRRect(
      shape.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = isSelected
            ? colors.accentColor
            : laneColor.withValues(alpha: 0.75),
    );
    if (isSelected) {
      canvas.drawRRect(
        shape.inflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = colors.accentColor,
      );
    }

    _paintLabel(canvas, rect, event, category, summary, width);
  }

  // The icon, the name and the summary, kept in view while the clip starts
  // left of the canvas.
  void _paintLabel(
    Canvas canvas,
    Rect rect,
    EditorEvent event,
    ComponentCategory category,
    ClipSummary summary,
    double width,
  ) {
    const pad = 5.0;
    final visibleLeft = math.max(rect.left, 0.0);
    final visibleRight = math.min(rect.right, width);
    if (visibleRight - visibleLeft < 14) return;
    final iconSize = metrics.rowHeight >= 40 ? 16.0 : 13.0;
    final fontSize = metrics.rowHeight >= 40 ? 12.5 : 11.0;
    final ink = _white.withValues(alpha: 0.92);
    final muted = _white.withValues(alpha: 0.68);

    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(visibleLeft, rect.top, visibleRight - 2, rect.bottom),
    );
    // The label sits on the upper line of a tall touch row, and centred in a
    // dense desktop row
    final lineTop = metrics.rowHeight >= 40
        ? rect.top + 6
        : rect.top + (rect.height - iconSize) / 2 - 1;
    var x = visibleLeft + pad;
    icons.paint(
      canvas,
      category.icon,
      Rect.fromLTWH(x, lineTop, iconSize, iconSize),
      ink,
    );
    x += iconSize + 4;

    final name = _label(
      ComponentCatalog.name(event.component),
      fontSize,
      ink,
      bold: true,
    );
    final textTop = lineTop + (iconSize - name.height) / 2;
    name.paint(canvas, Offset(x, textTop));
    x += name.width + 6;

    // On touch the summary gets a second line under the name
    final isTwoLines = metrics.rowHeight >= 40;
    var summaryX = isTwoLines ? visibleLeft + pad : x;
    final summaryTop = isTwoLines ? lineTop + iconSize + 5 : textTop;
    final swatch = fontSize - 1;

    final color = summary.color;
    if (color != null) {
      summaryX = _paintSwatch(canvas, color, summaryX, summaryTop, swatch);
      final toColor = summary.toColor;
      if (toColor != null) {
        summaryX = _paintArrow(
          canvas,
          summaryX + 3,
          summaryTop + 1.5,
          swatch,
          muted,
        );
        summaryX = _paintSwatch(canvas, toColor, summaryX, summaryTop, swatch);
      }
      summaryX += 4;
    }
    final image = summary.image;
    final text = summary.text ?? (image == null ? null : _fileName(image));
    if (text != null) {
      _label(
        text.replaceAll("\n", " "),
        fontSize,
        muted,
      ).paint(canvas, Offset(summaryX, summaryTop));
    }
    canvas.restore();
  }

  double _paintSwatch(
    Canvas canvas,
    StoryboardColor color,
    double x,
    double top,
    double size,
  ) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, top + 1.5, size, size),
      const Radius.circular(2),
    );
    canvas.drawRRect(rect, Paint()..color = _colorOf(color));
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _white.withValues(alpha: 0.5),
    );
    return x + size;
  }

  // A small arrow between two swatches, drawn so it needs no glyph
  double _paintArrow(
    Canvas canvas,
    double x,
    double top,
    double size,
    Color color,
  ) {
    final y = top + size / 2;
    final width = size * 0.8;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(Offset(x, y), Offset(x + width, y), paint);
    canvas.drawPath(
      Path()
        ..moveTo(x + width - 3, y - 3)
        ..lineTo(x + width, y)
        ..lineTo(x + width - 3, y + 3),
      paint,
    );
    return x + width + 3;
  }

  // The 24 dp handles outside a selected clip's edges on touch
  void _paintHandles(Canvas canvas, Rect rect) {
    final width = metrics.handleWidth;
    final fill = Paint()..color = colors.accentColor;
    final grip = Paint()
      ..color = _black.withValues(alpha: 0.55)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final isStart in [true, false]) {
      final handle = isStart
          ? Rect.fromLTWH(rect.left - width, rect.top, width, rect.height)
          : Rect.fromLTWH(rect.right, rect.top, width, rect.height);
      final shape = isStart
          ? RRect.fromRectAndCorners(
              handle,
              topLeft: const Radius.circular(8),
              bottomLeft: const Radius.circular(8),
            )
          : RRect.fromRectAndCorners(
              handle,
              topRight: const Radius.circular(8),
              bottomRight: const Radius.circular(8),
            );
      canvas.drawRRect(shape, fill);
      final center = handle.center;
      for (final dx in [-3.0, 3.0]) {
        canvas.drawLine(center + Offset(dx, -7), center + Offset(dx, 7), grip);
      }
    }
  }

  //#endregion

  //#region Ruler and waveform

  void _paintRuler(
    Canvas canvas,
    Size size,
    EditorViewport viewport,
    BeatGrid grid,
    double startMs,
    double endMs,
  ) {
    final height = metrics.rulerHeight;
    final area = Rect.fromLTWH(0, 0, size.width, height);
    canvas.drawRect(area, Paint()..color = colors.primaryBg);
    canvas.drawRect(area, Paint()..color = _white.withValues(alpha: 0.04));
    canvas.drawRect(
      Rect.fromLTWH(0, height - 1, size.width, 1),
      Paint()..color = _white.withValues(alpha: 0.12),
    );

    // Ticks
    final tick = Paint()..color = _white.withValues(alpha: 0.35);
    final fineTick = Paint()..color = _white.withValues(alpha: 0.18);
    for (final line in grid.linesIn(
      startMs,
      endMs,
      minSpacingMs: _gridSpacing * viewport.msPerPx,
    )) {
      final x = viewport.xOf(line.ms).roundToDouble();
      final length = switch (line.kind) {
        GridLineKind.bar => height * 0.4,
        GridLineKind.beat => height * 0.22,
        GridLineKind.step => height * 0.12,
      };
      canvas.drawRect(
        Rect.fromLTWH(x, height - 1 - length, 1, length),
        line.kind == GridLineKind.bar ? tick : fineTick,
      );
    }

    // bar.beat labels along the top
    final fontSize = height >= 34 ? 11.0 : 10.0;
    final barInk = colors.textPrimary.withValues(alpha: 0.85);
    for (final line in grid.linesIn(
      startMs - _barLabelSpacing * viewport.msPerPx,
      endMs,
      minSpacingMs: _barLabelSpacing * viewport.msPerPx,
    )) {
      if (line.kind == GridLineKind.step) continue;
      final text = line.kind == GridLineKind.bar
          ? "${line.bar}"
          : "${line.bar}.${line.beat}";
      final x = viewport.xOf(line.ms);
      canvas.drawRect(
        Rect.fromLTWH(x.roundToDouble(), 2, 1, fontSize + 2),
        tick,
      );
      _label(
        text,
        fontSize,
        barInk,
        bold: line.kind == GridLineKind.bar,
      ).paint(canvas, Offset(x + 3, 2));
    }

    // Song times along the bottom
    final timeInk = colors.textMuted;
    final stepMs = _timeStep(_timeLabelSpacing * viewport.msPerPx);
    final first = (math.max(0, startMs) / stepMs).floor();
    final last = (endMs / stepMs).ceil();
    final timeTop = height - fontSize - 5;
    for (var n = first; n <= last; n++) {
      final ms = n * stepMs;
      final x = viewport.xOf(ms);
      _label(
        _formatTime(ms, stepMs),
        fontSize - 0.5,
        timeInk,
      ).paint(canvas, Offset(x + 3, timeTop));
    }
  }

  // A round time step at least [minMs] long.
  static double _timeStep(double minMs) {
    const steps = [
      100.0,
      250.0,
      500.0,
      1000.0,
      2000.0,
      5000.0,
      10000.0,
      15000.0,
      30000.0,
      60000.0,
      120000.0,
      300000.0,
      600000.0,
    ];
    for (final step in steps) {
      if (step >= minMs) return step;
    }
    return steps.last;
  }

  // Example: 1:05, or 1:05.25 when the step is under a second
  static String _formatTime(double ms, double stepMs) {
    final totalMs = ms.round();
    final minutes = totalMs ~/ 60000;
    final seconds = (totalMs % 60000) ~/ 1000;
    final base = "$minutes:${seconds.toString().padLeft(2, "0")}";
    if (stepMs >= 1000) return base;
    final hundredths = (totalMs % 1000) ~/ 10;
    final fraction = stepMs % 100 == 0
        ? "${hundredths ~/ 10}"
        : hundredths.toString().padLeft(2, "0");
    return "$base.$fraction";
  }

  void _paintWaveform(
    Canvas canvas,
    Size size,
    EditorViewport viewport,
    WaveformPeaks peaks,
  ) {
    final top = metrics.rulerHeight;
    final height = metrics.waveformHeight;
    final area = Rect.fromLTWH(0, top, size.width, height);
    canvas.drawRect(area, Paint()..color = colors.primaryBg);
    canvas.drawRect(area, Paint()..color = _black.withValues(alpha: 0.2));
    final mid = top + height / 2;
    final half = height / 2 - 2;
    const column = 2.0;
    final bars = Path();
    for (var x = 0.0; x < size.width; x += column) {
      final peak = peaks.maxIn(viewport.timeAt(x), viewport.timeAt(x + column));
      if (peak <= 0) continue;
      final extent = math.max(0.5, peak * half);
      bars.addRect(
        Rect.fromLTRB(x, mid - extent, x + column - 0.5, mid + extent),
      );
    }
    canvas.drawPath(
      bars,
      Paint()..color = colors.accentColor.withValues(alpha: 0.45),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, top + height - 1, size.width, 1),
      Paint()..color = _white.withValues(alpha: 0.08),
    );
  }

  //#endregion

  //#region Overlay and playhead

  void _paintMarquee(Canvas canvas) {
    final marquee = overlay.marquee;
    if (marquee == null) return;
    canvas.drawRect(
      marquee,
      Paint()..color = colors.accentColor.withValues(alpha: 0.12),
    );
    canvas.drawRect(
      marquee.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = colors.accentColor.withValues(alpha: 0.8),
    );
  }

  void _paintSnapLine(Canvas canvas, Size size, EditorViewport viewport) {
    final ms = overlay.snapLineMs;
    if (ms == null) return;
    final x = viewport.xOf(ms).roundToDouble();
    final paint = Paint()..color = colors.accentColor.withValues(alpha: 0.85);
    // Dashed, so it reads as a guide and not as the playhead
    for (var y = 0.0; y < size.height; y += 8) {
      canvas.drawRect(Rect.fromLTWH(x, y, 1, 4), paint);
    }
  }

  void _paintPlayhead(Canvas canvas, Size size, EditorViewport viewport) {
    final x = viewport.xOf(host.position.inMicroseconds / 1000);
    if (x < -8 || x > size.width + 8) return;
    final color = colors.errorColor;
    canvas.drawRect(
      Rect.fromLTWH(x - 0.75, 0, 1.5, size.height),
      Paint()..color = color,
    );
    // The marker on the ruler, a pentagon pointing down
    final ruler = metrics.rulerHeight;
    final half = ruler >= 34 ? 7.0 : 5.5;
    final marker = Path()
      ..moveTo(x - half, 0)
      ..lineTo(x + half, 0)
      ..lineTo(x + half, ruler * 0.45)
      ..lineTo(x, ruler * 0.45 + half)
      ..lineTo(x - half, ruler * 0.45)
      ..close();
    canvas.drawPath(marker, Paint()..color = color);
  }

  //#endregion

  TextPainter _label(
    String text,
    double fontSize,
    Color color, {
    bool bold = false,
  }) {
    final key = (text, fontSize, color.toARGB32(), bold);
    final cached = _labels[key];
    if (cached != null) return cached;
    if (_labels.length >= _maxLabels) {
      for (final painter in _labels.values) {
        painter.dispose();
      }
      _labels.clear();
    }
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: fontSize,
          height: 1.15,
          color: color,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return _labels[key] = painter;
  }

  // Drawn opaque, so a see-through colour still shows in its swatch
  static Color _colorOf(StoryboardColor color) => Color.fromARGB(
    255,
    color.red.round().clamp(0, 255),
    color.green.round().clamp(0, 255),
    color.blue.round().clamp(0, 255),
  );

  static String _fileName(String path) {
    final slash = path.lastIndexOf(RegExp(r"[\\/]"));
    return slash < 0 ? path : path.substring(slash + 1);
  }

  @override
  bool shouldRepaint(TimelinePainter oldDelegate) =>
      !identical(oldDelegate.layout, layout) ||
      !identical(oldDelegate.peaks, peaks) ||
      oldDelegate.colors != colors ||
      oldDelegate.metrics != metrics ||
      oldDelegate.tracksTop != tracksTop ||
      oldDelegate.fontFamily != fontFamily;
}
