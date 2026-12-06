import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_action_sheet.dart";
import "../../../theme/kit/toxen_menu.dart";
import "../model/component_catalog.dart";
import "../model/editor_actions.dart";
import "../model/editor_selection.dart";
import "timeline_hit.dart";
import "timeline_view.dart";

/// One entry of the timeline's context menu. The desktop shows the entries
/// as a menu at the pointer, and touch shows them in an action sheet.
final class TimelineMenuAction {
  /// Creates an entry.
  const TimelineMenuAction({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.shortcut,
    this.isDanger = false,
    this.isEnabled = true,
  });

  final String label;

  /// Tabler icon name.
  final String icon;

  /// The key shown beside it on desktop ("Ctrl+D").
  final String? shortcut;

  final bool isDanger;
  final bool isEnabled;

  final VoidCallback onSelected;
}

/// The entries for a right-click or long-press on [hit]:
///
/// - on a clip (selecting it first when it isn't selected): Duplicate,
///   Copy, Cut, Split at playhead, Delete;
/// - on a lane or empty space: Add here (the lane's component, or the
///   picker), and Paste here when the clipboard has events;
/// - on the ruler: nothing (returns an empty list).
///
/// Each entry runs an `EditorActions` method, the same one its key runs.
List<TimelineMenuAction> timelineMenuActions(
  BuildContext context,
  TimelineInputHost view,
  TimelineHit hit,
) {
  final state = view.state;
  final at = _duration(hit.timeMs);
  switch (hit) {
    case ClipHit(:final id):
      if (!state.selection.contains(id)) {
        state.select(EditorSelection.only(id));
      }
      final playhead = view.session.host.position;
      final canSplit = state.document
          .byIds(state.selection.ids)
          .any(
            (event) =>
                event.event.start < playhead && playhead < event.event.end,
          );
      return [
        TimelineMenuAction(
          label: "Duplicate",
          icon: "copy",
          shortcut: "Ctrl+D",
          onSelected: state.duplicateSelection,
        ),
        TimelineMenuAction(
          label: "Copy",
          icon: "clipboard",
          shortcut: "Ctrl+C",
          onSelected: state.copySelection,
        ),
        TimelineMenuAction(
          label: "Cut",
          icon: "scissors",
          shortcut: "Ctrl+X",
          onSelected: state.cutSelection,
        ),
        TimelineMenuAction(
          label: "Split at playhead",
          icon: "brackets-contain-end",
          isEnabled: canSplit,
          onSelected: () => state.splitSelectionAt(view.session.host.position),
        ),
        TimelineMenuAction(
          label: "Delete",
          icon: "trash",
          shortcut: "Del",
          isDanger: true,
          onSelected: state.deleteSelection,
        ),
      ];
    case LaneHit(:final component):
      return [
        TimelineMenuAction(
          label: "Add ${ComponentCatalog.name(component)} here",
          icon: "plus",
          onSelected: () => state.addEventAt(component, at),
        ),
        ?_pasteHere(view, at),
      ];
    case EmptyHit():
      return [
        TimelineMenuAction(
          label: "Add here…",
          icon: "plus",
          onSelected: () => unawaited(_pickAndAdd(context, view, at)),
        ),
        ?_pasteHere(view, at),
      ];
    case RulerHit():
      return const [];
  }
}

TimelineMenuAction? _pasteHere(TimelineInputHost view, Duration at) {
  final state = view.state;
  if (state.clipboard.isEmpty) return null;
  return TimelineMenuAction(
    label: "Paste here",
    icon: "clipboard",
    shortcut: "Ctrl+V",
    onSelected: () => state.pasteAt(at),
  );
}

Future<void> _pickAndAdd(
  BuildContext context,
  TimelineInputHost view,
  Duration at,
) async {
  final component = await view.pickComponent(context);
  if (component == null) return;
  view.state.addEventAt(component, at);
}

Duration _duration(double ms) =>
    Duration(microseconds: (ms < 0 ? 0 : ms * 1000).round());

/// Shows [actions] as a menu at [globalPosition] (desktop), or as an action
/// sheet when [asSheet] is set (touch). Does nothing for an empty list.
/// [title] heads the sheet. Completes when the menu or sheet has closed.
Future<void> showTimelineMenu(
  BuildContext context,
  List<TimelineMenuAction> actions, {
  required Offset globalPosition,
  bool asSheet = false,
  String title = "Storyboard",
}) async {
  if (actions.isEmpty) return;
  if (asSheet) {
    final index = await showToxenActionSheet<int>(
      context,
      title: title,
      actions: [
        for (var i = 0; i < actions.length; i++)
          ToxenActionSheetAction(
            label: actions[i].label,
            value: i,
            icon: actions[i].icon,
            danger: actions[i].isDanger,
            enabled: actions[i].isEnabled,
          ),
      ],
    );
    if (index != null) actions[index].onSelected();
    return;
  }

  // A ToxenMenu anchored at the pointer in the root overlay, removed again
  // when it closes
  final overlay = Overlay.of(context, rootOverlay: true);
  final box = overlay.context.findRenderObject();
  if (box is! RenderBox) return;
  final local = box.globalToLocal(globalPosition);
  final controller = MenuController();
  final closed = Completer<void>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => Positioned(
      left: local.dx,
      top: local.dy,
      child: ToxenMenu(
        controller: controller,
        alignmentOffset: Offset.zero,
        minWidth: 220,
        entries: [
          for (final action in actions)
            ToxenMenuItem(
              label: action.label,
              icon: action.icon,
              shortcut: action.shortcut,
              danger: action.isDanger,
              onPressed: action.isEnabled ? action.onSelected : null,
            ),
        ],
        onClose: () {
          // The menu closes while it builds; take the entry out after
          WidgetsBinding.instance.addPostFrameCallback((_) {
            entry.remove();
            entry.dispose();
            if (!closed.isCompleted) closed.complete();
          });
          WidgetsBinding.instance.scheduleFrame();
        },
        builder: (context, controller) => const SizedBox.shrink(),
      ),
    ),
  );
  overlay.insert(entry);
  WidgetsBinding.instance.addPostFrameCallback((_) => controller.open());
  return closed.future;
}
