import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";

/// An uppercase heading inside an admin page.
class AdminHeading extends StatelessWidget {
  /// Creates a heading.
  const AdminHeading(this.text, {super.key, this.isFirst = false});

  /// The heading text.
  final String text;

  /// Whether it is the first thing on the page (no space above).
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: isFirst ? 0 : 16, bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: context.toxenColors.textSecondary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: 14 * 0.06,
        ),
      ),
    );
  }
}

/// A bordered surface for one row or card of an admin list. It is tappable
/// when [onTap] is given.
class AdminCard extends StatelessWidget {
  /// Creates a card around [child].
  const AdminCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(12),
    this.semanticsLabel,
  });

  /// The content.
  final Widget child;

  /// Called on a tap; `null` = not tappable.
  final VoidCallback? onTap;

  /// Space around [child].
  final EdgeInsets padding;

  /// What a screen reader says for a tappable card.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    Widget box(Color fill) => DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        border: Border.all(color: colors.borderSecondary),
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return box(colors.surfaceBg);
    return ToxenInteractive(
      onTap: onTap,
      semanticsLabel: semanticsLabel,
      builder: (context, state) =>
          box(state.isHot ? colors.surfaceBgHover : colors.surfaceBg),
    );
  }
}

/// An inline error with a Retry button, for a page that failed to load.
class AdminErrorBox extends StatelessWidget {
  /// Creates the box.
  const AdminErrorBox({super.key, required this.message, this.onRetry});

  /// The sentence to show.
  final String message;

  /// Called by Retry; `null` hides the button.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ToxenAlert(
          kind: ToxenAlertKind.error,
          title: "Couldn't load this",
          message: message,
        ),
        if (onRetry != null) ...[
          const SizedBox(height: 10),
          ToxenButton(
            label: "Retry",
            icon: "refresh",
            variant: ToxenButtonVariant.outline,
            onPressed: onRetry,
          ),
        ],
      ],
    );
  }
}

/// A small centred spinner for a page that is loading.
class AdminLoading extends StatelessWidget {
  /// Creates the spinner.
  const AdminLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 32),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

/// Previous and Next buttons with the range they show: `51–100 of 230`.
class AdminPager extends StatelessWidget {
  /// Creates a pager for [count] rows starting at [offset] of [total].
  const AdminPager({
    super.key,
    required this.offset,
    required this.count,
    required this.total,
    required this.onPrevious,
    required this.onNext,
  });

  /// Index of the first row shown.
  final int offset;

  /// Rows shown.
  final int count;

  /// Rows in all.
  final int total;

  /// Called by Previous; `null` disables it.
  final VoidCallback? onPrevious;

  /// Called by Next; `null` disables it.
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final range = count == 0
        ? "0 of $total"
        : "${offset + 1}–${offset + count} of $total";
    return Row(
      children: [
        ToxenButton(
          label: "Previous",
          icon: "chevron-left",
          variant: ToxenButtonVariant.outline,
          compact: true,
          onPressed: onPrevious,
        ),
        Expanded(
          child: Text(
            range,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
          ),
        ),
        ToxenButton(
          label: "Next",
          icon: "chevron-right",
          variant: ToxenButtonVariant.outline,
          compact: true,
          onPressed: onNext,
        ),
      ],
    );
  }
}
