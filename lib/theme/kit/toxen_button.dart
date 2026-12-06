import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_layout_scope.dart";
import "../toxen_metrics.dart";
import "toxen_button_group.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";
import "toxen_tooltip.dart";

/// Look of a [ToxenButton] (`docs/toxen3-design.md` §4.8).
enum ToxenButtonVariant {
  /// The sidepanel gradient: dim accent to hover accent, brighter on hover.
  standard,

  /// Solid accent fill with dark text.
  filled,

  /// Transparent with a 2 px dim accent border.
  outline,

  /// Faint accent fill (10 %, 20 % on hover).
  light,

  /// Error-coloured, for destructive actions (`.sync-danger-button`).
  danger,
}

/// Colour variants of Toxen3's `.tx-btn` (`tx.scss:43-82`). Overrides
/// [ToxenButton.variant].
enum ToxenTxStyle {
  /// Green: confirm and apply.
  action,

  /// Amber with dark text.
  warning,

  /// Red to orange: cancel and remove.
  cancel,

  /// Neutral grey: continue.
  next,
}

/// A button in Toxen's sidepanel look: gradient fill, lift and glow on
/// hover, press squash.
///
/// Give it a [label] or a [child]. With [onPressed] null it is disabled.
/// A [label] that doesn't fit is cut with an ellipsis and shown in full in a
/// tooltip.
class ToxenButton extends StatelessWidget {
  /// Creates a button.
  const ToxenButton({
    super.key,
    this.label,
    this.child,
    this.icon,
    this.onPressed,
    this.variant = ToxenButtonVariant.standard,
    this.txStyle,
    this.expand = false,
    this.compact = false,
    this.tooltip,
    this.focusNode,
    this.autofocus = false,
  }) : assert(
         label != null || child != null || icon != null,
         "A ToxenButton needs a label, a child or an icon.",
       );

  /// Text of the button.
  final String? label;

  /// Content replacing [label] (shown after [icon]).
  final Widget? child;

  /// Tabler icon name drawn before the label.
  final String? icon;

  /// Called on tap, Enter and Space; null disables the button.
  final VoidCallback? onPressed;

  /// The look; ignored when [txStyle] is set.
  final ToxenButtonVariant variant;

  /// A `.tx-btn` colour variant, or null for the [variant] look.
  final ToxenTxStyle? txStyle;

  /// Whether the button fills the width it is given (action sheets, forms).
  final bool expand;

  /// Whether the button uses tight padding (headers and footers).
  final bool compact;

  /// Hover text for the whole button (an icon-only button, a hint); null =
  /// none, except that a cut-off [label] shows itself in full.
  final String? tooltip;

  /// Focus node to use; null = an internal one.
  final FocusNode? focusNode;

  /// Whether the button takes focus when first built.
  final bool autofocus;

  static const _radius = ToxenMetrics.radius;
  static const _fontSize = 14.0;

  /// The width the button takes in one line, for layouts that decide before
  /// building (`ToxenButtonGroup`); null for a button with a [child], whose
  /// width can't be known. Close to, not exactly, the laid-out width.
  double? estimateWidth(BuildContext context) {
    if (child != null) return null;
    final text = label;
    final iconName = icon;
    var content = iconName == null ? 0.0 : 16.0;
    if (text != null) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(
            const TextStyle(fontSize: _fontSize, fontWeight: FontWeight.w600),
          ),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      content += (iconName == null ? 0 : 8) + painter.width;
      painter.dispose();
    }
    // Padding, a border of up to 2 px each side and a pixel of slack
    return content + 2 * (compact ? 12 : 16) + 5;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    // 48 dp tall in the mobile layout, a phone touch target
    final buttonPadding = ToxenLayoutScope.isMobileOf(context) ? 14.0 : 10.0;
    final position = ToxenButtonGroupScope.of(context);
    final isJoined = position != ToxenButtonGroupPosition.only;
    final hint = tooltip;
    final button = ToxenInteractive(
      onTap: onPressed,
      enabled: onPressed != null,
      focusNode: focusNode,
      autofocus: autofocus,
      semanticsLabel: label,
      builder: (context, state) {
        final look = _ButtonLook.resolve(colors, variant, txStyle, state);
        final dy = !state.enabled || isJoined
            ? 0.0
            : state.pressed
            ? -1.0
            : state.hovered
            ? -2.0
            : 0.0;
        final scale = !state.enabled || isJoined
            ? 1.0
            : state.pressed
            ? 1.01
            : state.hovered
            ? 1.02
            : 1.0;
        final side = BorderSide(color: look.border, width: look.borderWidth);
        final halfSide = side.copyWith(width: look.borderWidth / 2);
        return AnimatedContainer(
          duration: state.pressed ? ToxenMetrics.fast : ToxenMetrics.normal,
          curve: ToxenMetrics.spring,
          transformAlignment: Alignment.center,
          transform: Matrix4.translationValues(0, dy, 0)
            ..scaleByDouble(scale, scale, 1, 1),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 6 : buttonPadding,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [look.start, look.end],
            ),
            borderRadius: BorderRadius.horizontal(
              left: Radius.circular(position.hasLeftNeighbour ? 0 : _radius),
              right: Radius.circular(position.hasRightNeighbour ? 0 : _radius),
            ),
            // Inner sides are half width, so two neighbours make one seam
            // (Mantine's `border-inline-*-width: calc(1px / 2)`)
            border: Border(
              top: side,
              bottom: side,
              left: position.hasLeftNeighbour ? halfSide : side,
              right: position.hasRightNeighbour ? halfSide : side,
            ),
            boxShadow: [
              if (state.focused)
                BoxShadow(color: colors.accentColorDim, spreadRadius: 3)
              else
                const BoxShadow(color: Color(0x00000000), spreadRadius: 3),
              look.shadow,
            ],
          ),
          child: IconTheme(
            data: IconThemeData(color: look.foreground),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: look.foreground,
                fontSize: _fontSize,
                fontWeight: FontWeight.w600,
              ),
              child: _Content(
                label: label,
                icon: icon,
                expand: expand,
                showFullLabel: hint == null,
                child: child,
              ),
            ),
          ),
        );
      },
    );
    return hint == null ? button : ToxenTooltip(message: hint, child: button);
  }
}

class _Content extends StatelessWidget {
  const _Content({
    this.label,
    this.icon,
    this.child,
    this.expand = false,
    this.showFullLabel = true,
  });

  final bool expand;

  /// Whether a cut-off label gets a tooltip with the full text.
  final bool showFullLabel;
  final String? label;
  final String? icon;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final iconName = icon;
    final text = label;
    final extra = child;
    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (iconName != null) ...[
          ToxenIcon(iconName, size: 16),
          if (text != null || extra != null) const SizedBox(width: 8),
        ],
        if (text != null)
          Flexible(child: _LabelText(text, showFullLabel: showFullLabel)),
        if (extra != null) Flexible(child: extra),
      ],
    );
  }
}

/// The label of a button: one line, cut with an ellipsis, and in a tooltip
/// with the full text when it is cut and [showFullLabel] is set.
///
/// Whether it is cut is learnt after layout rather than with a
/// `LayoutBuilder`, which can't answer the intrinsic sizes that a button in
/// an `IntrinsicWidth` (a toast's actions) is asked for.
class _LabelText extends StatefulWidget {
  const _LabelText(this.text, {required this.showFullLabel});

  final String text;
  final bool showFullLabel;

  @override
  State<_LabelText> createState() => _LabelTextState();
}

class _LabelTextState extends State<_LabelText> {
  bool _isCut = false;
  TextStyle _style = const TextStyle();
  TextDirection _direction = TextDirection.ltr;
  TextScaler _scaler = TextScaler.noScaling;

  void _onLaidOut(double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: _style),
      textDirection: _direction,
      textScaler: _scaler,
      maxLines: 1,
    )..layout();
    final isCut = maxWidth.isFinite && painter.width > maxWidth + 0.5;
    painter.dispose();
    if (isCut == _isCut) return;
    // Layout can't rebuild; the tooltip follows in the next frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isCut != isCut) setState(() => _isCut = isCut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final label = Text(
      widget.text,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
    if (!widget.showFullLabel) return label;
    _style = DefaultTextStyle.of(context).style;
    _direction = Directionality.of(context);
    _scaler = MediaQuery.textScalerOf(context);
    final measured = _AfterLayout(onLayout: _onLaidOut, child: label);
    return _isCut
        ? ToxenTooltip(message: widget.text, child: measured)
        : measured;
  }
}

/// Tells [onLayout] the width its child was allowed, after each layout.
class _AfterLayout extends SingleChildRenderObjectWidget {
  const _AfterLayout({required this.onLayout, required super.child});

  final ValueChanged<double> onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderAfterLayout(onLayout);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAfterLayout renderObject,
  ) {
    renderObject.onLayout = onLayout;
  }
}

class _RenderAfterLayout extends RenderProxyBox {
  _RenderAfterLayout(this.onLayout);

  ValueChanged<double> onLayout;

  @override
  void performLayout() {
    super.performLayout();
    onLayout(constraints.maxWidth);
  }
}

/// The resolved colours of a button in one state.
class _ButtonLook {
  const _ButtonLook({
    required this.start,
    required this.end,
    required this.border,
    required this.foreground,
    required this.shadow,
    this.borderWidth = 1,
  });

  final Color start;
  final Color end;
  final Color border;
  final Color foreground;
  final BoxShadow shadow;
  final double borderWidth;

  static const _restShadow = BoxShadow(
    color: Color(0x1A000000),
    blurRadius: 8,
    offset: Offset(0, 2),
  );

  static BoxShadow _hoverShadow(Color color) => BoxShadow(
    color: color.withValues(alpha: 0.3),
    blurRadius: 16,
    offset: const Offset(0, 4),
  );

  static _ButtonLook resolve(
    ToxenColors c,
    ToxenButtonVariant variant,
    ToxenTxStyle? txStyle,
    ToxenInteraction state,
  ) {
    if (!state.enabled) {
      return _ButtonLook(
        start: const Color(0x1AFFFFFF),
        end: const Color(0x1AFFFFFF),
        border: c.textMuted,
        foreground: c.textMuted,
        shadow: const BoxShadow(color: Color(0x00000000)),
      );
    }
    final hot = state.hovered || state.pressed;
    if (txStyle != null) return _tx(c, txStyle, hot);
    switch (variant) {
      case ToxenButtonVariant.standard:
        return _ButtonLook(
          start: hot ? c.accentColorHover : c.accentColorDim,
          end: hot ? c.accentColor : c.accentColorHover,
          border: hot ? c.accentColor : c.accentColorDim,
          foreground: c.textPrimary,
          shadow: hot ? _hoverShadow(c.accentColor) : _restShadow,
        );
      case ToxenButtonVariant.filled:
        final fill = hot
            ? Color.lerp(c.accentColor, const Color(0xFFFFFFFF), 0.15)!
            : c.accentColor;
        return _ButtonLook(
          start: fill,
          end: fill,
          border: c.accentColor,
          foreground: c.sidepanelColor,
          shadow: hot ? _hoverShadow(c.accentColor) : _restShadow,
        );
      case ToxenButtonVariant.outline:
        final fill = hot ? c.accentColorHover : const Color(0x00000000);
        return _ButtonLook(
          start: fill,
          end: fill,
          border: hot ? c.accentColor : c.accentColorDim,
          borderWidth: 2,
          foreground: c.textPrimary,
          shadow: const BoxShadow(color: Color(0x00000000)),
        );
      case ToxenButtonVariant.light:
        final fill = c.accentColor.withValues(alpha: hot ? 0.2 : 0.1);
        return _ButtonLook(
          start: fill,
          end: fill,
          border: c.accentColorDim,
          foreground: c.textPrimary,
          shadow: const BoxShadow(color: Color(0x00000000)),
        );
      case ToxenButtonVariant.danger:
        final fill = hot
            ? c.errorColor
            : Color.alphaBlend(
                c.errorColor.withValues(alpha: 0.75),
                const Color(0xFF1A1A1A),
              );
        return _ButtonLook(
          start: fill,
          end: fill,
          border: c.errorColor,
          foreground: c.textPrimary,
          shadow: hot ? _hoverShadow(c.errorColor) : _restShadow,
        );
    }
  }

  static _ButtonLook _tx(ToxenColors c, ToxenTxStyle style, bool hot) {
    final (
      Color a,
      Color b,
      Color hotA,
      Color hotB,
      Color fg,
    ) = switch (style) {
      ToxenTxStyle.action => (
        c.successColor,
        const Color(0xFF02A021),
        const Color(0xFF02A021),
        const Color(0xFF03B324),
        c.textPrimary,
      ),
      ToxenTxStyle.warning => (
        c.warningColor,
        const Color(0xFFFFC107),
        const Color(0xFFFFC107),
        const Color(0xFFFFD54F),
        c.textInverse,
      ),
      ToxenTxStyle.cancel => (
        c.errorColor,
        const Color(0xFFFF5722),
        const Color(0xFFFF5722),
        const Color(0xFFFF6F42),
        c.textPrimary,
      ),
      ToxenTxStyle.next => (
        const Color(0xFF707070),
        const Color(0xFF858585),
        const Color(0xFF858585),
        const Color(0xFF9E9E9E),
        c.textPrimary,
      ),
    };
    return _ButtonLook(
      start: hot ? hotA : a,
      end: hot ? hotB : b,
      border: a,
      foreground: fg,
      shadow: hot ? _hoverShadow(b) : _restShadow,
    );
  }
}
