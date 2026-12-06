import "dart:math";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/kit/toxen_surfaces.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "notify.dart";

/// Draws the toasts of [Notify] over [child], bottom right, newest at the
/// bottom (design §4.18, `NTF-01`). Placed once, above every screen.
///
/// The stack sits above `Notify.bottomInset` (the mobile tab bar and
/// mini-player, `MOB-06`, or the desktop music controls) and the system's
/// bottom padding. Info toasts take the info colour, as info alerts do.
///
/// The toasts get an overlay of their own, as the navigator's is below them:
/// their close button's tooltip needs one.
class NotificationHost extends StatelessWidget {
  /// Creates a host around [child].
  const NotificationHost({super.key, required this.child});

  /// The app content.
  final Widget child;

  // `ToxenApp.tsx:970`: fixed bottom right with 16 px padding
  static const _padding = 16.0;
  // Mantine notifications are 440 px wide at most; the container asks for 15vw
  static const _maxWidth = 440.0;
  static const _minWidthFactor = 0.15;
  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    // The host sits above the navigator, outside any `Material`, so the toast
    // text would have no default style without this
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(child: child),
          // Lets the pointer through wherever there is no toast
          Positioned.fill(
            child: Overlay.wrap(
              child: Stack(
                children: [
                  Positioned(
                    right: _padding,
                    bottom: _padding + safeBottom,
                    child: ValueListenableBuilder<double>(
                      valueListenable: Notify.bottomInset,
                      builder: (context, inset, stack) => Padding(
                        padding: EdgeInsets.only(bottom: inset),
                        child: stack,
                      ),
                      child: const _ToastColumn(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The toasts, newest at the bottom, 15 vw to 440 px wide.
class _ToastColumn extends StatelessWidget {
  const _ToastColumn();

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    const padding = NotificationHost._padding;
    return ValueListenableBuilder<List<ToxenNotification>>(
      valueListenable: Notify.notifications,
      builder: (context, notifications, _) {
        if (notifications.isEmpty) return const SizedBox.shrink();
        return ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: screen.width * NotificationHost._minWidthFactor,
            maxWidth: min(
              NotificationHost._maxWidth,
              screen.width - 2 * padding,
            ),
          ),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < notifications.length; i++) ...[
                  if (i > 0) const SizedBox(height: NotificationHost._gap),
                  _ToastCard(
                    key: ValueKey(notifications[i].id),
                    notification: notifications[i],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({super.key, required this.notification});

  final ToxenNotification notification;

  static const _enter = Duration(milliseconds: 250);
  static const _barWidth = 6.0;
  static const _barInset = 8.0;
  static const _padding = EdgeInsets.fromLTRB(20, 12, 8, 12);

  Color _kindColor(ToxenColors colors) => switch (notification.kind) {
    ToxenNotificationKind.log => colors.infoColor,
    ToxenNotificationKind.warning => colors.warningColor,
    ToxenNotificationKind.error => colors.errorColor,
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final kind = _kindColor(colors);
    final title = notification.title;
    final content = notification.content;
    final progress = notification.progress;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: _enter,
      curve: ToxenMetrics.spring,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(40 * (1 - t), 0),
          child: child,
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: ToxenSurfaces.modalGradient,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
          border: Border.all(color: colors.accentColorDim),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 32,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              left: _barInset - 4,
              top: _barInset,
              bottom: _barInset,
              width: _barWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: kind,
                  borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
                ),
              ),
            ),
            Padding(
              padding: _padding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (title != null)
                          Text(
                            title,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                        if (notification.message.isNotEmpty)
                          Text(
                            notification.message,
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 14,
                              height: 1.4,
                            ),
                          ),
                        ?content,
                        if (progress != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, right: 12),
                            child: _ProgressTrack(value: progress, color: kind),
                          ),
                        if (notification.actions.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, right: 12),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final action in notification.actions)
                                  ToxenButton(
                                    label: action.label,
                                    variant: action.variant,
                                    compact: true,
                                    onPressed: () {
                                      action.onPressed();
                                      if (action.closesToast) {
                                        Notify.dismiss(notification);
                                      }
                                    },
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (notification.canClose)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ToxenIconButton(
                        icon: "x",
                        tooltip: "Close",
                        size: 24,
                        iconSize: 14,
                        subtle: true,
                        onPressed: () => Notify.dismiss(notification),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressTrack extends StatelessWidget {
  const _ProgressTrack({required this.value, required this.color});

  final double value;
  final Color color;

  static const _height = 6.0;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(_height),
      child: SizedBox(
        height: _height,
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0x1AFFFFFF))),
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: ToxenMetrics.fast,
                  widthFactor: value.clamp(0.0, 1.0),
                  heightFactor: 1,
                  child: ColoredBox(color: color),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
