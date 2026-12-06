import "dart:async";

import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "editor_keys.dart";
import "layouts/desktop_editor_layout.dart";
import "layouts/editor_dialogs.dart";
import "layouts/editor_layout_kind.dart";
import "layouts/editor_panels.dart";
import "layouts/mobile_editor_layout.dart";
import "layouts/storyboard_preview.dart";
import "storyboard_editor_controller.dart";
import "storyboard_editor_session.dart";
import "timeline/timeline_view.dart";

/// The storyboard editor mode's screen over the playing song (Toxen3
/// `StoryboardEditor`, design §1.3 J; `SB-24` to `SB-29`): a live preview,
/// the timeline and an inspector, laid out for the screen.
///
/// The shell puts it over the window while
/// [StoryboardEditorController.active] is set. It shows nothing otherwise.
class StoryboardEditor extends StatelessWidget {
  /// Creates the editor layer.
  const StoryboardEditor({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: StoryboardEditorController.active,
      builder: (context, controller, _) => controller == null
          ? const SizedBox.shrink()
          : StoryboardEditorScreen(
              key: ObjectKey(controller),
              session: controller.session,
              onExit: controller.close,
            ),
    );
  }
}

/// The editor of one [session]: the layout for the screen, the editor's
/// keys, the per-frame ticker, the Ogg warning and the unsaved-changes
/// question on closing. It knows nothing of the app, so tests build it on
/// a session with a fake host.
class StoryboardEditorScreen extends StatefulWidget {
  /// Creates the screen. [onExit] leaves the editor, after the user agreed
  /// to drop any unsaved changes.
  const StoryboardEditorScreen({
    super.key,
    required this.session,
    required this.onExit,
    this.preview = const StoryboardPreview(),
    this.timelineBuilder,
    this.inspectorBuilder,
  });

  final StoryboardEditorSession session;

  /// Leaves the editor (the app wiring in `StoryboardEditorController`).
  final VoidCallback onExit;

  /// The live preview. Tests pass a placeholder, since the real one needs
  /// the app's services.
  final Widget preview;

  /// Replaces the timeline. Tests pass a stand-in.
  @visibleForTesting
  final EditorTimelineBuilder? timelineBuilder;

  /// Replaces the inspector. Tests pass a stand-in.
  @visibleForTesting
  final WidgetBuilder? inspectorBuilder;

  @override
  State<StoryboardEditorScreen> createState() => _StoryboardEditorScreenState();
}

class _StoryboardEditorScreenState extends State<StoryboardEditorScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final EditorKeys _keys;
  final _focus = FocusNode(debugLabel: "StoryboardEditor");
  bool _isClosing = false;

  StoryboardEditorSession get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _keys = EditorKeys(_session, onShowShortcuts: _showShortcuts);
    _ticker = createTicker((_) => _session.onFrame())..start();
    FocusManager.instance.addListener(_reclaimFocus);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      if (_session.host.needsOggWarning) unawaited(_showOggWarning());
    });
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_reclaimFocus);
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Takes focus back when it falls to an ancestor (a field was left), so
  /// the editor's keys keep winning over the app shortcuts.
  void _reclaimFocus() {
    if (!mounted || _focus.hasFocus) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null || !_focus.ancestors.contains(primary)) return;
    _focus.requestFocus();
  }

  Future<void> _showOggWarning() async {
    await showOggWarning(context, _session, onCancel: widget.onExit);
    if (mounted) _focus.requestFocus();
  }

  void _showShortcuts() {
    final isTouch = EditorLayoutSpec.of(context).input == TimelineInput.touch;
    unawaited(
      showShortcutSheet(context, isTouch: isTouch).whenComplete(() {
        if (mounted) _focus.requestFocus();
      }),
    );
  }

  /// Closes after asking about unsaved changes.
  Future<void> _close() async {
    if (_isClosing) return;
    _isClosing = true;
    try {
      final isConfirmed = await confirmCloseEditor(context, _session);
      if (isConfirmed && mounted) widget.onExit();
    } finally {
      _isClosing = false;
      if (mounted) _focus.requestFocus();
    }
  }

  Widget _layout(EditorLayoutSpec spec) {
    void onClose() => unawaited(_close());
    return switch (spec.kind) {
      EditorLayoutKind.wide => DesktopEditorLayout(
        session: _session,
        preview: widget.preview,
        onClose: onClose,
        input: spec.input,
        timelineBuilder: widget.timelineBuilder,
        inspectorBuilder: widget.inspectorBuilder,
      ),
      EditorLayoutKind.phone ||
      EditorLayoutKind.phoneLandscape => MobileEditorLayout(
        session: _session,
        preview: widget.preview,
        onClose: onClose,
        isLandscape: spec.kind == EditorLayoutKind.phoneLandscape,
        input: spec.input,
        timelineBuilder: widget.timelineBuilder,
        inspectorBuilder: widget.inspectorBuilder,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final spec = EditorLayoutSpec.of(context);
    Widget body = ColoredBox(
      color: colors.primaryBg,
      child: ListenableBuilder(
        listenable: _session,
        builder: (context, _) => _session.isLoaded
            ? _layout(spec)
            : Center(
                child: Text(
                  "Loading storyboard...",
                  style: TextStyle(color: colors.textMuted),
                ),
              ),
      ),
    );
    // Android back asks about unsaved changes like the close button does
    if (ToxenLayoutScope.isMobileOf(context)) {
      body = PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_close());
        },
        child: body,
      );
    }
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (node, event) => _keys.handle(event),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _focus.requestFocus(),
        child: body,
      ),
    );
  }
}
