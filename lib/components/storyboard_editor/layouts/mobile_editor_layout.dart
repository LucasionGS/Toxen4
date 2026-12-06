import "dart:async";
import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_icon.dart";
import "../../../theme/toxen_colors.dart";
import "../editor_back.dart";
import "../inspector/component_picker.dart";
import "../inspector/event_inspector.dart";
import "../model/editor_actions.dart";
import "../model/editor_event.dart";
import "../model/editor_selection.dart";
import "../storyboard_editor_session.dart";
import "../timeline/timeline_view.dart";
import "editor_bars.dart";
import "editor_panels.dart";

/// The phone layout:
///
/// ```
/// ┌ MobileEditorAppBar: ← Storyboard · Song   ↶ ↷ 💾 ⋮ ┐
/// │ [preview] (~35 % of the height)                    │
/// ├ TransportBar(isCompact)                            ┤
/// │ TimelineView (touch)                          (＋) │
/// └────────────────────────────────────────────────────┘
/// InspectorSheet over it: hidden, peek 30 %, or expanded
/// ```
///
/// With [isLandscape], the preview becomes a strip at the top and the
/// inspector a side sheet on the right. Tapping a clip opens the sheet at
/// peek height (`TimelineView.onOpenInspector`). The add button
/// calls `showComponentPicker`, then `EditorActions.addEventAt` at the
/// playhead. Android back hides the sheet before it closes the editor
/// ([backHandlers]).
class MobileEditorLayout extends StatefulWidget {
  /// Creates the layout.
  const MobileEditorLayout({
    super.key,
    required this.session,
    required this.preview,
    required this.onClose,
    this.isLandscape = false,
    this.input = TimelineInput.touch,
    this.backHandlers,
    this.timelineBuilder,
    this.inspectorBuilder,
  });

  final StoryboardEditorSession session;

  /// The live preview (`StoryboardPreview`). Tests pass a placeholder.
  final Widget preview;

  /// Leaves the editor. The entry widget asks about unsaved changes first.
  final VoidCallback onClose;

  final bool isLandscape;

  /// Touch on phones. A narrow desktop window passes mouse.
  final TimelineInput input;

  /// The screen's back handlers. The layout adds one that hides the
  /// inspector sheet while it shows.
  final EditorBackHandlers? backHandlers;

  /// Replaces the timeline. Tests pass a stand-in.
  @visibleForTesting
  final EditorTimelineBuilder? timelineBuilder;

  /// Replaces the inspector. Tests pass a stand-in.
  @visibleForTesting
  final WidgetBuilder? inspectorBuilder;

  /// The share of the height the preview takes in portrait.
  static const previewFraction = 0.35;

  @override
  State<MobileEditorLayout> createState() => _MobileEditorLayoutState();
}

class _MobileEditorLayoutState extends State<MobileEditorLayout> {
  final _sheet = ValueNotifier(InspectorSheetState.hidden);

  @override
  void initState() {
    super.initState();
    _selection = widget.session.state.selection;
    widget.session.state.addListener(_onState);
    widget.backHandlers?.add(_onBack);
  }

  @override
  void didUpdateWidget(MobileEditorLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.backHandlers != widget.backHandlers) {
      oldWidget.backHandlers?.remove(_onBack);
      widget.backHandlers?.add(_onBack);
    }
    if (oldWidget.session.state == widget.session.state) return;
    oldWidget.session.state.removeListener(_onState);
    widget.session.state.addListener(_onState);
  }

  @override
  void dispose() {
    widget.backHandlers?.remove(_onBack);
    widget.session.state.removeListener(_onState);
    _sheet.dispose();
    super.dispose();
  }

  // Back hides the inspector sheet first, keeping the selection
  bool _onBack() {
    if (_sheet.value == InspectorSheetState.hidden) return false;
    _sheet.value = InspectorSheetState.hidden;
    return true;
  }

  // The last selection seen, to tell a new one from an edit
  late EditorSelection _selection;

  // Selecting a clip opens the sheet, and clearing the selection closes it
  void _onState() {
    final selection = widget.session.state.selection;
    if (selection == _selection) return;
    _selection = selection;
    if (selection.isEmpty) {
      _sheet.value = InspectorSheetState.hidden;
    } else {
      _showSheet();
    }
  }

  void _showSheet() {
    if (_sheet.value == InspectorSheetState.hidden) {
      _sheet.value = InspectorSheetState.peek;
    }
  }

  void _openInspector(EventId _) => _showSheet();

  Future<void> _addEvent(BuildContext context) async {
    final componentId = await showComponentPicker(context);
    if (componentId == null || !mounted) return;
    final session = widget.session;
    session.state.addEventAt(componentId, session.host.position);
    _showSheet();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final isLandscape = widget.isLandscape;
    final timeline =
        widget.timelineBuilder?.call(context, _openInspector) ??
        buildEditorTimeline(session, widget.input, _openInspector);
    final inspector =
        widget.inspectorBuilder?.call(context) ??
        EventInspector(session: session, isTouch: true);
    return Stack(
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final previewHeight = isLandscape
                  ? (constraints.maxHeight * 0.22).clamp(56.0, 96.0)
                  : constraints.maxHeight * MobileEditorLayout.previewFraction;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MobileEditorAppBar(session: session, onClose: widget.onClose),
                  SizedBox(
                    height: previewHeight,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: widget.preview,
                    ),
                  ),
                  TransportBar(session: session, isCompact: true),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(child: timeline),
                        Positioned(
                          right: 16,
                          bottom: 16,
                          child: ValueListenableBuilder(
                            valueListenable: _sheet,
                            builder: (context, state, child) =>
                                state == InspectorSheetState.hidden
                                ? child!
                                : const SizedBox.shrink(),
                            child: _AddButton(
                              onPressed: () => unawaited(_addEvent(context)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Positioned.fill(
          child: InspectorSheet(
            state: _sheet,
            isSide: isLandscape,
            child: inspector,
          ),
        ),
      ],
    );
  }
}

/// The round "+" button that adds an event at the playhead.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.onPressed});

  final VoidCallback onPressed;

  static const _size = 56.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Semantics(
      button: true,
      label: "Add event at the playhead",
      child: Material(
        key: const ValueKey("add-event-button"),
        color: colors.accentColor,
        elevation: 6,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: _size,
            height: _size,
            child: Center(
              child: ToxenIcon(
                "plus",
                size: math.min(_size * 0.5, 28),
                color: colors.primaryBg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
