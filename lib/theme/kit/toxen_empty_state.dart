import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "../toxen_text_styles.dart";
import "toxen_button.dart";
import "toxen_icon.dart";

/// What a list or panel shows when it has nothing to show: a dim icon, a
/// title, an optional explanation and an optional action button.
///
/// It centres itself in the space it is given, so put it where the list
/// would be:
///
/// ```dart
/// ToxenEmptyState(
///   icon: "subtitles",
///   title: "No subtitles yet.",
///   message: "Seek to where the first line starts and add a cue.",
///   actionLabel: "Add first cue",
///   actionIcon: "plus",
///   onAction: addCue,
/// )
/// ```
class ToxenEmptyState extends StatelessWidget {
  /// Creates an empty state titled [title].
  const ToxenEmptyState({
    super.key,
    required this.title,
    this.icon,
    this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         "actionLabel and onAction go together.",
       );

  /// Widest the text column gets, so a message wraps on a wide panel.
  static const maxWidth = 320.0;

  /// Tabler icon name drawn above the title; null = none.
  final String? icon;

  /// What is missing, in one line ("No songs yet").
  final String title;

  /// What to do about it, in a sentence or two; null = none.
  final String? message;

  /// Label of the action button; null = no button. Needs [onAction].
  final String? actionLabel;

  /// Tabler icon name drawn in the action button; null = none.
  final String? actionIcon;

  /// Called when the action button is pressed. Needs [actionLabel].
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText;
    final iconName = icon;
    final body = message;
    final label = actionLabel;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(ToxenMetrics.space16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (iconName != null) ...[
                ToxenIcon(iconName, size: 40, color: colors.textMuted),
                const SizedBox(height: ToxenMetrics.space12),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: text.h6.copyWith(color: colors.textSecondary),
              ),
              if (body != null) ...[
                const SizedBox(height: ToxenMetrics.space8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: text.help.copyWith(fontSize: 13),
                ),
              ],
              if (label != null) ...[
                const SizedBox(height: ToxenMetrics.space16),
                ToxenButton(
                  label: label,
                  icon: actionIcon,
                  variant: ToxenButtonVariant.filled,
                  onPressed: onAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
