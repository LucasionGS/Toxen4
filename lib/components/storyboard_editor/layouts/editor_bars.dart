import "package:material_ui/material_ui.dart";

import "../storyboard_editor_session.dart";

/// The desktop top bar: ✕ Close · song title · ● unsaved · ↶ ↷ (with
/// `EditorHistory.undoLabel` tooltips) · Save, then on the right
/// `TempoButton` · `SnapButton` · ? (`showShortcutSheet`).
class EditorTopBar extends StatelessWidget {
  /// Creates the bar.
  const EditorTopBar({super.key, required this.session, required this.onClose});

  final StoryboardEditorSession session;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}

/// The phone app bar: ← (close) · "Storyboard" over the song title, then ↶
/// ↷ 💾 and ⋮. The ⋮ menu has "BPM & grid" (`showTempoSheet`), "Convert to
/// .ogg" (when `host.canConvertToOgg`) and "Help" (`showShortcutSheet` with
/// touch gestures).
class MobileEditorAppBar extends StatelessWidget {
  /// Creates the bar.
  const MobileEditorAppBar({
    super.key,
    required this.session,
    required this.onClose,
  });

  final StoryboardEditorSession session;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}

/// The transport row. Desktop: ⏮ ▶ ⏭ · time / length · speed menu (0.5×
/// to 2×) · zoom − slider + · follow toggle. Compact (phone): a big ▶,
/// the time, then `SnapButton(isCompact)` · speed · follow.
///
/// The time rebuilds on `session.frame`, and everything else on
/// `host.playbackChanges` and `state.viewport`. ⏮ and ⏭ jump to the
/// previous or next event start, or the song start or end.
class TransportBar extends StatelessWidget {
  /// Creates the row.
  const TransportBar({
    super.key,
    required this.session,
    this.isCompact = false,
  });

  final StoryboardEditorSession session;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
