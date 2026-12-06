import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_modal.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_layout_scope.dart";
import "../../notifications/notify.dart";
import "../editor_keys.dart";
import "../storyboard_editor_session.dart";

/// Shows the shortcut sheet: [EditorKeys.mouseShortcuts], or
/// [EditorKeys.touchShortcuts] when [isTouch]. It is a modal on desktop and
/// a bottom sheet on phones. It replaces the old "Quick Controls" overlay.
Future<void> showShortcutSheet(BuildContext context, {bool isTouch = false}) {
  final rows = isTouch ? EditorKeys.touchShortcuts : EditorKeys.mouseShortcuts;
  final title = isTouch ? "Gestures" : "Keyboard and mouse";
  if (ToxenLayoutScope.isMobileOf(context)) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0x00000000),
      barrierColor: const Color(0xB3000000),
      builder: (context) => _ShortcutSheet(title: title, rows: rows),
    );
  }
  return showToxenModal<void>(
    context,
    title: title,
    size: ToxenModalSize.lg,
    builder: (context) => _ShortcutList(rows: rows),
  );
}

class _ShortcutSheet extends StatelessWidget {
  const _ShortcutSheet({required this.title, required this.rows});

  final String title;
  final List<EditorShortcut> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final height = MediaQuery.sizeOf(context).height;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height * 0.85),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xF51A1A1A),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          border: Border(top: BorderSide(color: colors.accentColorDim)),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _ShortcutList(rows: rows),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The rows of a shortcut sheet: the action on the left and the keys as a
/// chip on the right.
class _ShortcutList extends StatelessWidget {
  const _ShortcutList({required this.rows});

  final List<EditorShortcut> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Text(
                      row.action,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  Container(
                    constraints: const BoxConstraints(minWidth: 60),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.accentColorDim,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      row.keys,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: "JetBrains Mono",
                        fontFamilyFallback: const ["Consolas", "monospace"],
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colors.accentColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The "Storyboard Warning" modal (`SB-24`), moved from the old
/// `storyboard_editor.dart`: timing is only precise with Ogg. Cancel leaves
/// the editor through [onCancel], Continue closes the modal, and "Convert
/// to .OGG" shows when `host.canConvertToOgg`.
Future<void> showOggWarning(
  BuildContext context,
  StoryboardEditorSession session, {
  required VoidCallback onCancel,
}) {
  return showToxenModal<void>(
    context,
    title: "Storyboard Warning",
    dismissible: false,
    builder: (context) => _OggWarning(session: session, onCancel: onCancel),
  );
}

/// The body of the "Storyboard Warning" modal, with its buttons.
class _OggWarning extends StatefulWidget {
  const _OggWarning({required this.session, required this.onCancel});

  final StoryboardEditorSession session;
  final VoidCallback onCancel;

  @override
  State<_OggWarning> createState() => _OggWarningState();
}

class _OggWarningState extends State<_OggWarning> {
  bool _isConverting = false;

  Future<void> _convert() async {
    setState(() => _isConverting = true);
    final isDone = await widget.session.host.convertToOgg();
    if (!mounted) return;
    setState(() => _isConverting = false);
    if (!isDone) return;
    Navigator.of(context).pop();
    Notify.log("Converted to .OGG", expiresIn: const Duration(seconds: 2));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const Text(
          "Storyboard works optimially with .ogg files. Precise timing may "
          "not be accurate with other file types.",
        ),
        const Text("Would you like to continue?"),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ToxenButton(
              label: "Cancel",
              variant: ToxenButtonVariant.danger,
              onPressed: _isConverting
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onCancel();
                    },
            ),
            ToxenButton(
              label: "Continue",
              variant: ToxenButtonVariant.filled,
              onPressed: _isConverting
                  ? null
                  : () => Navigator.of(context).pop(),
            ),
            if (widget.session.host.canConvertToOgg)
              ToxenButton(
                label: _isConverting ? "Converting..." : "Convert to .OGG",
                variant: ToxenButtonVariant.filled,
                onPressed: _isConverting ? null : () => unawaited(_convert()),
              ),
          ],
        ),
      ],
    );
  }
}

enum _CloseChoice { save, discard, cancel }

/// Asks whether to discard unsaved changes before closing. Returns true to
/// close: after Save worked, or on Discard. Returns true at once when
/// nothing is unsaved.
Future<bool> confirmCloseEditor(
  BuildContext context,
  StoryboardEditorSession session,
) async {
  if (!session.state.isDirty) return true;
  final choice = await showToxenModal<_CloseChoice>(
    context,
    title: "Unsaved changes",
    size: ToxenModalSize.sm,
    builder: (context) => Text(
      "The storyboard has changes that aren't saved yet. Save them before "
      "closing the editor?",
      style: TextStyle(
        color: context.toxenColors.textSecondary,
        fontSize: 15,
        height: 1.5,
      ),
    ),
    footerBuilder: (context) => Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 8,
      children: [
        ToxenButton(
          label: "Cancel",
          variant: ToxenButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(_CloseChoice.cancel),
        ),
        ToxenButton(
          label: "Discard",
          variant: ToxenButtonVariant.danger,
          onPressed: () => Navigator.of(context).pop(_CloseChoice.discard),
        ),
        ToxenButton(
          label: "Save",
          variant: ToxenButtonVariant.filled,
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(_CloseChoice.save),
        ),
      ],
    ),
  );
  return switch (choice) {
    _CloseChoice.discard => true,
    _CloseChoice.save => await _saveAll(session),
    _ => false,
  };
}

/// Saves until nothing is unsaved. A save that was already running (Ctrl+S)
/// is waited for, and the edits made while it ran are saved after it.
Future<bool> _saveAll(StoryboardEditorSession session) async {
  var isSaved = await session.save();
  if (isSaved && session.state.isDirty) isSaved = await session.save();
  return isSaved;
}

/// Asks whether to save over the storyboard file that couldn't be read
/// (`StoryboardEditorSession.loadError`). Returns true to overwrite it.
Future<bool> confirmOverwriteStoryboard(
  BuildContext context,
  StoryboardEditorSession session,
) async {
  final isConfirmed = await showToxenModal<bool>(
    context,
    title: "Replace the storyboard file?",
    size: ToxenModalSize.sm,
    builder: (context) => Text(
      "The song's storyboard file couldn't be read: ${session.loadError}\n\n"
      "Saving replaces that file with what's in the editor, and anything "
      "the file held is lost.",
      style: TextStyle(
        color: context.toxenColors.textSecondary,
        fontSize: 15,
        height: 1.5,
      ),
    ),
    footerBuilder: (context) => Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 8,
      children: [
        ToxenButton(
          label: "Cancel",
          variant: ToxenButtonVariant.outline,
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        ToxenButton(
          label: "Replace",
          variant: ToxenButtonVariant.danger,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return isConfirmed ?? false;
}
