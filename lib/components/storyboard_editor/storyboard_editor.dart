import "dart:async";

import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "editor_back.dart";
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
/// keys, the per-frame ticker, the Ogg warning, the unsaved-changes
/// question on closing, and the banner and overwrite question of a
/// storyboard file that couldn't be read. It knows nothing of the app, so
/// tests build it on a session with a fake host.
class StoryboardEditorScreen extends StatefulWidget {
  /// Creates the screen. [onExit] leaves the editor, after the user agreed
  /// to drop any unsaved changes.
  const StoryboardEditorScreen({
    super.key,
    required this.session,
    required this.onExit,
    this.preview,
    this.timelineBuilder,
    this.inspectorBuilder,
  });

  final StoryboardEditorSession session;

  /// Leaves the editor (the app wiring in `StoryboardEditorController`).
  final VoidCallback onExit;

  /// The live preview. Null shows the real `StoryboardPreview`, with the
  /// point and path handles of [session]. Tests pass a placeholder, since the
  /// real one needs the app's services.
  final Widget? preview;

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
  final _backHandlers = EditorBackHandlers();
  bool _isClosing = false;

  StoryboardEditorSession get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _keys = EditorKeys(_session, onShowShortcuts: _showShortcuts);
    _ticker = createTicker((_) => _session.onFrame())..start();
    _session.confirmOverwrite = _confirmOverwrite;
    FocusManager.instance.addListener(_reclaimFocus);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      if (_session.host.needsOggWarning) unawaited(_showOggWarning());
    });
  }

  @override
  void dispose() {
    if (_session.confirmOverwrite == _confirmOverwrite) {
      _session.confirmOverwrite = null;
    }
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

  Future<bool> _confirmOverwrite() async {
    if (!mounted) return false;
    final isConfirmed = await confirmOverwriteStoryboard(context, _session);
    if (mounted) _focus.requestFocus();
    return isConfirmed;
  }

  /// A press gives the editor's keys the focus back, unless it lands on a
  /// text field: taking the focus from a field being typed in would drop
  /// the phone's keyboard and the IME's composing text on every tap.
  void _onPointerDown(PointerDownEvent event) {
    if (_isOnFocusedField(event.position) || _isOnText(event)) return;
    _focus.requestFocus();
  }

  /// Whether [position] is on the text field that has the focus, its
  /// border and padding included.
  static bool _isOnFocusedField(Offset position) {
    if (!EditorKeys.isTyping) return false;
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return false;
    RenderObject? field;
    context.visitAncestorElements((element) {
      if (element.widget is! TextField) return true;
      field = element.renderObject;
      return false;
    });
    field ??= context
        .findAncestorStateOfType<EditableTextState>()
        ?.context
        .findRenderObject();
    final box = field;
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    return (box.localToGlobal(Offset.zero) & box.size).contains(position);
  }

  /// Whether [event] lands on the text of any text field, which focuses
  /// that field.
  static bool _isOnText(PointerDownEvent event) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    return result.path.any((entry) => entry.target is RenderEditable);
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

  /// Android back: the layout's handlers first (the phone's inspector
  /// sheet), then closing, which asks about unsaved changes.
  void _onBack() {
    if (_backHandlers.handle()) return;
    unawaited(_close());
  }

  Widget _layout(EditorLayoutSpec spec) {
    void onClose() => unawaited(_close());
    return switch (spec.kind) {
      EditorLayoutKind.wide => DesktopEditorLayout(
        session: _session,
        preview: widget.preview ?? StoryboardPreview(session: _session),
        onClose: onClose,
        input: spec.input,
        timelineBuilder: widget.timelineBuilder,
        inspectorBuilder: widget.inspectorBuilder,
      ),
      EditorLayoutKind.phone ||
      EditorLayoutKind.phoneLandscape => MobileEditorLayout(
        session: _session,
        preview: widget.preview ?? StoryboardPreview(session: _session),
        onClose: onClose,
        isLandscape: spec.kind == EditorLayoutKind.phoneLandscape,
        input: spec.input,
        backHandlers: _backHandlers,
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
            ? _withLoadError(_layout(spec))
            : Center(
                child: Text(
                  "Loading storyboard...",
                  style: TextStyle(color: colors.textMuted),
                ),
              ),
      ),
    );
    // Android back hides the phone's inspector sheet, then asks about
    // unsaved changes like the close button does
    if (ToxenLayoutScope.isMobileOf(context)) {
      body = PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _onBack();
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
        onPointerDown: _onPointerDown,
        child: body,
      ),
    );
  }

  /// [layout] under a banner while `session.loadError` is set.
  Widget _withLoadError(Widget layout) {
    final error = _session.loadError;
    if (error == null) return layout;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LoadErrorBanner(message: error),
        Expanded(child: layout),
      ],
    );
  }
}

/// The strip over the editor when the song's storyboard file couldn't be
/// read: the editor starts empty, and saving asks before replacing the
/// file.
class LoadErrorBanner extends StatelessWidget {
  /// Creates the banner for the read error [message].
  const LoadErrorBanner({super.key, required this.message});

  /// Why the file couldn't be read.
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ColoredBox(
      key: const ValueKey("storyboard-load-error"),
      color: colors.errorColor.withValues(alpha: 0.18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          spacing: 8,
          children: [
            ToxenIcon("alert-circle", size: 18, color: colors.errorColor),
            Expanded(
              child: Text(
                "The storyboard file couldn't be read, so the editor started "
                "empty, and saving asks before replacing it. $message",
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colors.textPrimary, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
