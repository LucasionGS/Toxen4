import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_action_sheet.dart";
import "../../theme/kit/toxen_menu.dart";
import "../../theme/toxen_layout_scope.dart";
import "../shell/toxen_scope.dart";
import "song_menu_actions.dart";

/// Hosts the song menu of the song panel (`LIB-16`, `LIB-17`, `P-06`).
///
/// On desktop a [ToxenMenu] opens at the pointer; on mobile the same rows
/// come up as a bottom sheet of buttons. One anchor serves every row: a row
/// asks [SongContextMenuHostState.show] with the rows of the moment, so no
/// row carries a menu of its own.
class SongContextMenuHost extends StatefulWidget {
  /// Wraps [child], the scroll view whose rows ask for the menu.
  const SongContextMenuHost({super.key, required this.child});

  /// The content the menu opens over.
  final Widget child;

  @override
  State<SongContextMenuHost> createState() => SongContextMenuHostState();
}

/// The state of a [SongContextMenuHost]; [show] opens the menu.
class SongContextMenuHostState extends State<SongContextMenuHost> {
  final _controller = MenuController();
  List<ToxenMenuEntry> _entries = const [];

  /// Opens the menu of [specs] at [globalPosition] (a sheet titled [title]
  /// on mobile) and calls [onSelected] with the chosen action.
  Future<void> show({
    required Offset globalPosition,
    required String title,
    required List<SongMenuSpec> specs,
    required ValueChanged<SongMenuAction> onSelected,
  }) async {
    // A sheet for touch: a phone, or the phone layout of a narrow window
    if (ToxenScope.of(context).platform.isMobile ||
        ToxenLayoutScope.isMobileOf(context)) {
      final action = await showSongMenuSheet(
        context,
        title: title,
        specs: specs,
      );
      if (action != null) onSelected(action);
      return;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    setState(() {
      _entries = [
        for (final spec in specs)
          if (spec.action == null)
            const ToxenMenuDivider()
          else
            ToxenMenuItem(
              label: spec.label,
              icon: spec.icon,
              danger: spec.danger,
              onPressed: () => onSelected(spec.action!),
            ),
      ];
    });
    final local = box.globalToLocal(globalPosition);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.open(position: local);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ToxenMenu(
      controller: _controller,
      entries: _entries,
      minWidth: 220,
      builder: (context, controller) => widget.child,
    );
  }
}

/// Shows the rows of [specs] as a bottom sheet of buttons titled [title], the
/// touch form of the song menu, and returns the chosen action, or null when
/// the sheet is dismissed. Dividers are left out.
Future<SongMenuAction?> showSongMenuSheet(
  BuildContext context, {
  required String title,
  required List<SongMenuSpec> specs,
}) {
  return showToxenActionSheet<SongMenuAction>(
    context,
    title: title,
    actions: [
      for (final spec in specs)
        if (spec.action != null)
          ToxenActionSheetAction(
            label: spec.label,
            value: spec.action!,
            icon: spec.icon,
            danger: spec.danger,
          ),
    ],
  );
}
