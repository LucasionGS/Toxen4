import "dart:async";
import "dart:math" as math;
import "dart:typed_data";

import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/settings.dart";
import "../../toxen/theme/theme_model.dart";
import "../../toxen/theme/themes.dart";
import "../shell/shell_controller.dart";
import "../shell/toxen_scope.dart";
import "sidepanel_content.dart";
import "sidepanel_painters.dart";
import "sidepanel_resizer.dart";
import "sidepanel_sections.dart";
import "sidepanel_strip.dart";

/// The desktop sidepanel (Toxen3 `Sidepanel.tsx`/`.scss`, design §1.4,
/// `NAV-01`-`NAV-06`, `NAV-09`): the strip and the open section, sliding in
/// from the left or right edge, or up from the bottom with
/// `panelVerticalTransition` (`SET-06`-`SET-08`).
///
/// Fills the body area under the app bar and draws the panel at its edge;
/// while open, a transparent backdrop over the rest of the body closes it on
/// click. The open width is `panelWidth` (`SET-09`), else half the body,
/// at least 200 px; the resizer on the inner edge changes and saves it
/// (B-12: on a right panel it sits on the left edge and follows the
/// pointer). One blur sits behind the panel (P-09). The collapsed strip
/// fades out while the UI is idle. Driven by `ShellController`.
class Sidepanel extends StatefulWidget {
  /// Creates the panel.
  const Sidepanel({super.key});

  /// The panel's width while open in a body of [body]: [width] (the
  /// `panelWidth` setting or a drag) or else half the body, at least 200 px
  /// and at most the body.
  static double openWidthFor(Size body, double? width) =>
      _SidepanelState._clampWidth(width ?? body.width / 2, body.width);

  @override
  State<Sidepanel> createState() => _SidepanelState();
}

class _SidepanelState extends State<Sidepanel>
    with SingleTickerProviderStateMixin {
  late final _open = AnimationController(
    vsync: this,
    duration: ToxenMetrics.panelOpen,
    reverseDuration: ToxenMetrics.panelClose,
  );
  late final _openCurve = CurvedAnimation(
    parent: _open,
    curve: ToxenMetrics.spring,
  );
  // Only the settings the panel lays out and animates by, not every slider step
  final _settings = Settings.listenableFor(const [
    SettingKeys.panelWidth,
    SettingKeys.panelDirection,
    SettingKeys.panelVerticalTransition,
    SettingKeys.exposePanelIcons,
    SettingKeys.lowPerformanceMode,
  ]);
  late ShellController _shell;
  bool _isListening = false;
  double? _dragWidth; // while resizing; null = the saved width
  // Only the shadow and the opacity follow the pointer, not the content
  final _hovered = ValueNotifier<bool>(false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shell = ToxenScope.of(context).shell;
    if (_isListening && identical(shell, _shell)) return;
    if (_isListening) {
      _shell.removeListener(_onShellChanged);
      _openCurve.removeListener(_publishOpen);
    }
    _shell = shell;
    _shell.addListener(_onShellChanged);
    _isListening = true;
    _open.value = _shell.isPanelOpen ? 1 : 0;
    // Listened to after the jump, and published after the frame: this runs
    // in the build, and the shell lays the controls out from the value
    _openCurve.addListener(_publishOpen);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) _publishOpen();
    });
  }

  void _publishOpen() => _shell.panelOpenFraction.value = _openCurve.value;

  void _onShellChanged() {
    if (_shell.isPanelOpen) {
      unawaited(_open.forward());
    } else {
      unawaited(_open.reverse());
    }
    setState(() {});
  }

  @override
  void dispose() {
    if (_isListening) {
      _shell.removeListener(_onShellChanged);
      _openCurve.removeListener(_publishOpen);
    }
    if (_dragWidth != null) {
      // Gone mid-resize (an editor or the mini player took over): the
      // controls mustn't keep the dragged width. After the frame, as the
      // tree is locked while it unmounts
      final shell = _shell;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        shell.panelDragWidth.value = null;
      });
    }
    _hovered.dispose();
    _openCurve.dispose();
    _open.dispose();
    super.dispose();
  }

  //#region Resizing

  void _resizeTo(Offset global, Size body, bool isRight) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final x = box.globalToLocal(global).dx;
    // The pointer stays on the bar, 4 px in from the edge
    // (`Sidepanel.tsx:313-315`); mirrored on the right (B-12)
    final width = isRight
        ? body.width - x + ToxenMetrics.resizerWidth
        : x + ToxenMetrics.resizerWidth;
    setState(() => _dragWidth = _clampWidth(width, body.width));
    _shell.panelDragWidth.value = _dragWidth;
  }

  void _endResize() {
    final width = _dragWidth;
    if (width == null) return;
    Settings.set(SettingKeys.panelWidth, width);
    Settings.scheduleSave();
    setState(() => _dragWidth = null);
    _shell.panelDragWidth.value = null;
  }

  void _resetWidth(Size body) {
    Settings.set(SettingKeys.panelWidth, body.width / 2);
    Settings.scheduleSave();
  }

  static double _clampWidth(double width, double bodyWidth) {
    final max = bodyWidth < ToxenMetrics.panelMinWidth
        ? ToxenMetrics.panelMinWidth
        : bodyWidth;
    return width.clamp(ToxenMetrics.panelMinWidth, max);
  }

  //#endregion

  @override
  Widget build(BuildContext context) {
    final shell = _shell;
    final isOpen = shell.isPanelOpen;
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final body = constraints.biggest;
          final layout = _PanelLayout(
            body: body,
            width: _dragWidth ?? Settings.get(SettingKeys.panelWidth),
            isRight: Settings.get(SettingKeys.panelDirection) == "right",
            isVertical: Settings.get(SettingKeys.panelVerticalTransition),
            exposeIcons: Settings.get(SettingKeys.exposePanelIcons),
          );
          return Stack(
            children: [
              if (isOpen)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: shell.closePanel,
                  ),
                ),
              // Keyed, so the barrier coming and going doesn't make the
              // panel take its slot and rebuild: the section would lose its
              // state and vanish instead of sliding away
              Positioned(
                key: const ValueKey("panel"),
                left: layout.isRight ? null : 0,
                right: layout.isRight ? 0 : null,
                bottom: 0,
                child: _buildPanel(context, layout, isOpen),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPanel(BuildContext context, _PanelLayout layout, bool isOpen) {
    final shell = _shell;
    final lowPerformance = Settings.get(SettingKeys.lowPerformanceMode);
    final section = sidepanelSection(shell.section) ?? sidepanelSections.first;
    final services = ToxenScope.of(context);
    final colors = context.toxenColors;
    final radius = layout.radius;

    final strip = ListenableBuilder(
      listenable: sidepanelVisibility,
      builder: (context, _) => SidepanelStrip(
        sections: visibleSidepanelSections,
        activeId: shell.section,
        isOpen: isOpen,
        platform: services.platform,
        animate: !lowPerformance,
        onToggle: shell.togglePanel,
        onSelect: shell.openSection,
        onOpen: shell.openPanel,
      ),
    );
    final resizer = SidepanelResizer(
      growsRight: !layout.isRight,
      onDrag: (global) => _resizeTo(global, layout.body, layout.isRight),
      onDragEnd: _endResize,
      onReset: () => _resetWidth(layout.body),
    );
    final content = _ContentArea(
      width: layout.contentWidth,
      isOpen: isOpen,
      animation: _open,
      child: SidepanelContent(
        key: ValueKey((section.id, shell.sectionGeneration)),
        section: section,
        isVisible: isOpen,
      ),
    );

    return AnimatedBuilder(
      animation: _openCurve,
      builder: (context, _) {
        final t = _openCurve.value;
        final size = layout.sizeAt(t);
        final inner = layout.borderPadding(isOpen);
        final available = size.width - inner.horizontal;
        final stripWidth = math.min(
          SidepanelStrip.collapsedWidth +
              (SidepanelStrip.openWidth - SidepanelStrip.collapsedWidth) * t,
          available,
        );
        final resizerWidth = math.min(
          ToxenMetrics.resizerWidth * t,
          available - stripWidth,
        );
        final row = <Widget>[
          if (layout.isRight) SizedBox(width: resizerWidth, child: resizer),
          SizedBox(width: stripWidth, child: strip),
          Expanded(child: content),
          if (!layout.isRight) SizedBox(width: resizerWidth, child: resizer),
        ];
        return ValueListenableBuilder<bool>(
          valueListenable: _hovered,
          builder: (context, hovered, panel) => _PanelOpacity(
            isOpen: isOpen,
            hovered: hovered,
            child: CustomPaint(
              painter: PanelShadowPainter(
                radius: radius,
                shadows: hovered
                    ? ToxenMetrics.shadowSidepanelHover
                    : ToxenMetrics.shadowSidepanel,
              ),
              foregroundPainter: isOpen
                  ? PanelEdgePainter(
                      radius: radius,
                      color: colors.accentColor,
                      edge: layout.innerEdge,
                    )
                  : null,
              child: panel,
            ),
          ),
          child: MouseRegion(
            onEnter: (_) => _hovered.value = true,
            onExit: (_) => _hovered.value = false,
            child: SizedBox.fromSize(
              size: size,
              child: ClipRRect(
                borderRadius: radius,
                child: _PanelSurface(
                  isBlurred: !lowPerformance,
                  child: Padding(
                    padding: inner,
                    // Laid out at full height and clipped, so a vertical
                    // slide reveals the panel top first
                    child: OverflowBox(
                      alignment: Alignment.topLeft,
                      minHeight: layout.body.height - inner.vertical,
                      maxHeight: layout.body.height - inner.vertical,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: row,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The panel's opacity: 0.96, 1 on hover, 0 while collapsed and idle.
class _PanelOpacity extends StatelessWidget {
  const _PanelOpacity({
    required this.isOpen,
    required this.hovered,
    required this.child,
  });

  final bool isOpen;
  final bool hovered;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ToxenScope.of(context).shell.isIdle,
      builder: (context, idle, child) => AnimatedOpacity(
        opacity: idle && !isOpen
            ? 0
            : hovered
            ? 1
            : ToxenMetrics.panelOpacity,
        duration: ToxenMetrics.panelClose,
        curve: Curves.easeInOut,
        child: child,
      ),
      child: child,
    );
  }
}

/// The section's half of the panel: laid out at the open width and
/// clipped while the panel slides, fading in over 0.4 s. Unpainted and
/// paused once the panel is closed.
class _ContentArea extends StatelessWidget {
  const _ContentArea({
    required this.width,
    required this.isOpen,
    required this.animation,
    required this.child,
  });

  final double width;
  final bool isOpen;
  final Animation<double> animation;
  final Widget child;

  static const _background = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x05FFFFFF), Color(0x03FFFFFF)],
  );

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: width,
        maxWidth: width,
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            final hidden = !isOpen && animation.isDismissed;
            return Offstage(
              offstage: hidden,
              child: TickerMode(enabled: !hidden, child: child!),
            );
          },
          child: AnimatedOpacity(
            opacity: isOpen ? 1 : 0,
            duration: ToxenMetrics.panelClose,
            curve: ToxenMetrics.spring,
            child: DecoratedBox(
              decoration: const BoxDecoration(gradient: _background),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The panel background: blurred backdrop, the theme's sidepanel image
/// under an 80 % black veil or the secondary/tertiary gradient, and the
/// white gloss (`Sidepanel.scss:28-57`, `Sidepanel.tsx:212-227`). Without
/// [isBlurred] (low performance mode) the fills go straight over the
/// background: they are nearly opaque, and the blur would be redrawn under
/// every visualizer frame.
class _PanelSurface extends StatelessWidget {
  const _PanelSurface({required this.isBlurred, required this.child});

  final bool isBlurred;
  final Widget child;

  static const _gloss = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x1AFFFFFF), Color(0x0DFFFFFF), Color(0x05FFFFFF)],
    stops: [0, 0.5, 1],
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final surface = Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colors.secondaryBg,
                colors.tertiaryBg,
                colors.secondaryBg,
              ],
              stops: const [0, 0.5, 1],
            ),
          ),
        ),
        const _SidepanelImage(),
        const DecoratedBox(decoration: BoxDecoration(gradient: _gloss)),
        child,
      ],
    );
    // The same tree either way, so switching keeps the section's state
    return BackdropFilter(
      filter: panelBackdropFilter,
      enabled: isBlurred,
      child: surface,
    );
  }
}

/// The sidepanel image, cover-fitted under 80 % black: the user's
/// `sidepanelBackground` setting, or else the active theme's sidepanel
/// image, as in Toxen3.
class _SidepanelImage extends StatefulWidget {
  const _SidepanelImage();

  @override
  State<_SidepanelImage> createState() => _SidepanelImageState();
}

class _SidepanelImageState extends State<_SidepanelImage> {
  static const _veil = Color(0xCC000000);

  // What [_bytes] was read from: the user's path, or the theme name, image
  // path and revision
  Object? _source;
  Future<Uint8List?>? _bytes;

  // Each source falls back to the next while it can't be read, so a setting
  // synced from another device whose file isn't here shows the theme's
  Future<Uint8List?>? _bytesOf(String? userPath, ThemeModel? theme) {
    final themePath = theme?.sidepanelImage;
    final source = (
      userPath,
      theme?.name,
      themePath,
      themePath == null ? 0 : Themes.imageRevision,
    );
    if (userPath == null && (theme == null || themePath == null)) {
      _source = null;
      _bytes = null;
      return null;
    }
    if (source == _source) return _bytes;
    _source = source;
    final platform = ToxenScope.of(context).platform;
    _bytes = () async {
      if (userPath != null) {
        try {
          final bytes = await platform
              .openFolder(p.dirname(userPath), readOnly: true)
              .readBytes(p.basename(userPath));
          if (bytes != null) return bytes;
        } catch (error) {
          debugPrint("[Sidepanel] Can't read the background: $error");
        }
      }
      if (theme == null || themePath == null) return null;
      return Themes.readImage(theme, themePath);
    }();
    return _bytes;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        Themes.listenable,
        Settings.listenableFor(const [SettingKeys.sidepanelBackground]),
      ]),
      builder: (context, _) {
        final userPath = Settings.get(SettingKeys.sidepanelBackground);
        final bytes = _bytesOf(
          userPath == null || userPath.isEmpty ? null : userPath,
          Themes.active,
        );
        if (bytes == null) return const SizedBox.shrink();
        return FutureBuilder<Uint8List?>(
          future: bytes,
          builder: (context, snapshot) {
            final data = snapshot.data;
            if (data == null) return const SizedBox.shrink();
            return DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: const BoxDecoration(color: _veil),
              child: Image.memory(
                data,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            );
          },
        );
      },
    );
  }
}

/// Geometry of the panel for one body size and the panel settings.
final class _PanelLayout {
  _PanelLayout({
    required this.body,
    required double? width,
    required this.isRight,
    required this.isVertical,
    required this.exposeIcons,
  }) : openWidth = _SidepanelState._clampWidth(
         width ?? body.width / 2,
         body.width,
       );

  static const _border = 2.0;

  final Size body;
  final bool isRight;
  final bool isVertical;
  final bool exposeIcons;

  /// Width while open: `max(200, panelWidth ?? body / 2)`, at most the body.
  final double openWidth;

  /// Width while closed: the collapsed strip, or nothing.
  double get closedWidth => exposeIcons ? ToxenMetrics.stripWidthCollapsed : 0;

  /// Width of the section area when open.
  double get contentWidth {
    final width =
        openWidth -
        SidepanelStrip.openWidth -
        ToxenMetrics.resizerWidth -
        (isVertical ? 0 : _border);
    return width < 0 ? 0 : width;
  }

  /// The panel's size at open fraction [t]. Width always moves between
  /// closed and open; the vertical transition also grows the height from 0.
  Size sizeAt(double t) {
    final width = closedWidth + (openWidth - closedWidth) * t;
    final height = isVertical ? body.height * t : body.height;
    return Size(width, height);
  }

  /// Rounded outer corners (`--sidebar-radius`).
  BorderRadius get radius {
    const r = Radius.circular(ToxenMetrics.radiusLg);
    if (isVertical) return const BorderRadius.vertical(top: r);
    return isRight
        ? const BorderRadius.horizontal(left: r)
        : const BorderRadius.horizontal(right: r);
  }

  /// The edge that gets the 2 px accent border while open.
  AxisDirection get innerEdge {
    if (isVertical) return AxisDirection.up;
    return isRight ? AxisDirection.left : AxisDirection.right;
  }

  /// Space the open border takes from the panel's content.
  EdgeInsets borderPadding(bool isOpen) {
    if (!isOpen) return EdgeInsets.zero;
    return switch (innerEdge) {
      AxisDirection.up => const EdgeInsets.only(top: _border),
      AxisDirection.left => const EdgeInsets.only(left: _border),
      AxisDirection.right => const EdgeInsets.only(right: _border),
      AxisDirection.down => const EdgeInsets.only(bottom: _border),
    };
  }
}
