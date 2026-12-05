import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "toxen_button.dart";

/// One button of a [showToxenActionSheet] stack.
@immutable
class ToxenActionSheetAction<T> {
  /// Creates an action that completes the sheet with [value].
  const ToxenActionSheetAction({
    required this.label,
    required this.value,
    this.icon,
    this.danger = false,
    this.enabled = true,
  });

  /// Text of the button.
  final String label;

  /// Result of the sheet when this action is chosen.
  final T value;

  /// Tabler icon name drawn before the label.
  final String? icon;

  /// Whether the button is the red destructive style.
  final bool danger;

  /// Whether the button can be pressed.
  final bool enabled;
}

/// Shows a bottom sheet with a vertical stack of full-width buttons, the
/// mobile form of Toxen3's right-click modal (`docs/toxen3-design.md` §2.5,
/// §4.36). Completes with the chosen action's value, or null when dismissed.
Future<T?> showToxenActionSheet<T>(
  BuildContext context, {
  required String title,
  required List<ToxenActionSheetAction<T>> actions,
  String? message,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0x00000000),
    barrierColor: const Color(0xB3000000),
    builder: (context) =>
        _ActionSheet<T>(title: title, message: message, actions: actions),
  );
}

class _ActionSheet<T> extends StatelessWidget {
  const _ActionSheet({
    required this.title,
    required this.message,
    required this.actions,
  });

  final String title;
  final String? message;
  final List<ToxenActionSheetAction<T>> actions;

  /// Top corner radius of the mobile sheets.
  static const _radius = 18.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = message;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF51A1A1A),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(_radius),
        ),
        border: Border(top: BorderSide(color: colors.accentColorDim)),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (text != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
                  ),
                ),
              const SizedBox(height: 16),
              for (final action in actions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  // At least 44 dp, and taller where the mobile padding or
                  // a large system font needs it: a fixed height clips the
                  // label's descenders
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: ToxenButton(
                      label: action.label,
                      icon: action.icon,
                      expand: true,
                      variant: action.danger
                          ? ToxenButtonVariant.danger
                          : ToxenButtonVariant.standard,
                      onPressed: action.enabled
                          ? () => Navigator.of(context).pop(action.value)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
