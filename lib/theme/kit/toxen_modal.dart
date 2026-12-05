import "dart:ui";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_button.dart";
import "toxen_icon_button.dart";
import "toxen_surfaces.dart";

/// Width of a modal (`docs/toxen3-design.md` §4.17, Mantine sizes).
enum ToxenModalSize {
  /// 440 px, confirmations.
  sm(440),

  /// 520 px.
  md(520),

  /// 620 px, forms and option lists.
  lg(620),

  /// 780 px, changelogs.
  xl(780);

  const ToxenModalSize(this.width);

  /// Width in logical pixels.
  final double width;
}

/// Shows a modal over a dimmed, blurred backdrop and completes with the
/// value passed to `Navigator.pop`, or null when it is dismissed.
///
/// [builder] draws the body; [footerBuilder] draws a right-aligned button
/// row under it. Escape, the close button and a tap on the backdrop dismiss
/// it unless [dismissible] is false or a `PopScope` in the body refuses.
Future<T?> showToxenModal<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  WidgetBuilder? footerBuilder,
  ToxenModalSize size = ToxenModalSize.md,
  bool dismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierLabel: title,
    barrierColor: const Color(0x00000000),
    transitionDuration: ToxenMetrics.normal,
    pageBuilder: (context, animation, secondaryAnimation) => _ModalPage(
      title: title,
      size: size,
      dismissible: dismissible,
      builder: builder,
      footerBuilder: footerBuilder,
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: ToxenMetrics.spring,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Asks a yes or no question and completes with true when confirmed
/// (`modals.openConfirmModal` in Toxen3). Dismissing counts as no.
///
/// [danger] makes the confirm button red, for deletes.
Future<bool> confirmToxen(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = "Confirm",
  String cancelLabel = "Cancel",
  bool danger = false,
}) async {
  final result = await showToxenModal<bool>(
    context,
    title: title,
    size: ToxenModalSize.sm,
    builder: (context) => Text(
      message,
      style: TextStyle(
        color: context.toxenColors.textSecondary,
        fontSize: 15,
        height: 1.5,
      ),
    ),
    footerBuilder: (context) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ToxenButton(
          label: cancelLabel,
          variant: ToxenButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        const SizedBox(width: 8),
        ToxenButton(
          label: confirmLabel,
          variant: danger
              ? ToxenButtonVariant.danger
              : ToxenButtonVariant.filled,
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return result ?? false;
}

class _ModalPage extends StatelessWidget {
  const _ModalPage({
    required this.title,
    required this.size,
    required this.dismissible,
    required this.builder,
    required this.footerBuilder,
  });

  final String title;
  final ToxenModalSize size;
  final bool dismissible;
  final WidgetBuilder builder;
  final WidgetBuilder? footerBuilder;

  // maybePop, so a PopScope in the body can hold the modal open while it
  // is busy
  void _dismiss(BuildContext context) {
    if (dismissible) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final footer = footerBuilder;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _dismiss(context),
      },
      child: FocusScope(
        autofocus: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _dismiss(context),
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: ToxenMetrics.blurModalOverlay,
                      sigmaY: ToxenMetrics.blurModalOverlay,
                    ),
                    child: const ColoredBox(color: Color(0xB3000000)),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: size.width),
                    child: _ModalSurface(
                      title: title,
                      onClose: dismissible ? () => _dismiss(context) : null,
                      body: Builder(builder: builder),
                      footer: footer == null ? null : Builder(builder: footer),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModalSurface extends StatelessWidget {
  const _ModalSurface({
    required this.title,
    required this.onClose,
    required this.body,
    required this.footer,
  });

  final String title;
  final VoidCallback? onClose;
  final Widget body;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final footer = this.footer;
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: ToxenSurfaces.modalGradient,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusLg),
          border: Border.all(color: colors.accentColorDim),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 60,
              offset: Offset(0, 20),
            ),
            BoxShadow(color: Color(0x1AFFFFFF), spreadRadius: 1),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusLg - 1),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(title: title, onClose: onClose),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: body,
                ),
              ),
              if (footer != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: footer,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.onClose});

  final String title;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.accentColor.withValues(alpha: 0.15),
            colors.accentColor.withValues(alpha: 0.05),
          ],
        ),
        border: Border(bottom: BorderSide(color: colors.accentColorDim)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (onClose != null)
              ToxenIconButton(
                icon: "x",
                size: 36,
                iconSize: 16,
                tooltip: "Close",
                onPressed: onClose,
              ),
          ],
        ),
      ),
    );
  }
}
