import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_icon.dart";

/// Severity of a [ToxenAlert] and its colour.
enum ToxenAlertKind {
  /// Neutral information, the `info` colour.
  info("info-circle"),

  /// Success, the `success` colour.
  success("circle-check"),

  /// A caution, the `warning` colour.
  warning("alert-triangle"),

  /// A failure or destructive consequence, the `error` colour.
  error("alert-circle");

  const ToxenAlertKind(this.icon);

  /// Tabler icon drawn by default.
  final String icon;

  /// The status colour of this kind.
  Color color(ToxenColors colors) => switch (this) {
    info => colors.infoColor,
    success => colors.successColor,
    warning => colors.warningColor,
    error => colors.errorColor,
  };
}

/// An inline message box: status icon, optional title and a body, on a
/// faint tint of the status colour (Mantine `Alert`, used for the delete
/// confirmation).
class ToxenAlert extends StatelessWidget {
  /// Creates an alert with a text [message] or a [child].
  const ToxenAlert({
    super.key,
    this.kind = ToxenAlertKind.info,
    this.title,
    this.message,
    this.child,
    this.icon,
  }) : assert(
         message != null || child != null,
         "A ToxenAlert needs a message or a child.",
       );

  /// Severity, which picks the colour and default icon.
  final ToxenAlertKind kind;

  /// Bold line above the body.
  final String? title;

  /// Body text.
  final String? message;

  /// Body widget used instead of [message].
  final Widget? child;

  /// Tabler icon name replacing the default of [kind].
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final color = kind.color(colors);
    final heading = title;
    final text = message;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.statusBg(color),
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: ToxenIcon(icon ?? kind.icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (heading != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        heading,
                        style: TextStyle(
                          color: color,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (text != null)
                    Text(
                      text,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                  ?child,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
