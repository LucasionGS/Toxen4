import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_popover.dart";
import "toxen_text_input.dart";

/// The 20 swatches of Toxen3's theme editor (`ThemeEditorPanel.tsx:518-529`).
const toxenColorSwatches = <Color>[
  Color(0xFFB6FFBA),
  Color(0xFF4ADE80),
  Color(0xFF22C55E),
  Color(0xFF16A34A),
  Color(0xFF3B82F6),
  Color(0xFF2563EB),
  Color(0xFF1D4ED8),
  Color(0xFF60A5FA),
  Color(0xFF8B5CF6),
  Color(0xFF7C3AED),
  Color(0xFF6D28D9),
  Color(0xFFA855F7),
  Color(0xFFFF6B35),
  Color(0xFFEF4444),
  Color(0xFFFBBF24),
  Color(0xFFEC4899),
  Color(0xFF6B7280),
  Color(0xFF374151),
  Color(0xFF1F2937),
  Color(0xFF111827),
];

/// Formats [color] as `#rrggbb`, or `#rrggbbaa` when [withAlpha] and not
/// opaque.
String toxenColorToHex(Color color, {bool withAlpha = false}) {
  String channel(double value) =>
      (value * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, "0");
  final rgb = "#${channel(color.r)}${channel(color.g)}${channel(color.b)}";
  if (!withAlpha || color.a >= 1) return rgb;
  return "$rgb${channel(color.a)}";
}

/// Reads `#rgb`, `#rrggbb` or `#rrggbbaa` (the `#` is optional); null when
/// [text] is not a colour.
Color? parseToxenHexColor(String text) {
  var hex = text.trim();
  if (hex.startsWith("#")) hex = hex.substring(1);
  if (hex.length == 3) hex = hex.split("").map((c) => "$c$c").join();
  if (hex.length != 6 && hex.length != 8) return null;
  final value = int.tryParse(hex, radix: 16);
  if (value == null) return null;
  if (hex.length == 6) return Color(0xFF000000 | value);
  return Color.fromARGB(
    value & 0xFF,
    (value >> 24) & 0xFF,
    (value >> 16) & 0xFF,
    (value >> 8) & 0xFF,
  );
}

/// A hex colour field that opens a picker (`docs/toxen3-design.md` §4.14):
/// saturation box, hue slider, optional alpha slider and the theme editor's
/// 20 swatches. Typing a valid hex updates the colour live.
class ToxenColorInput extends StatefulWidget {
  /// Creates a colour input showing [value].
  const ToxenColorInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.description,
    this.withAlpha = false,
    this.swatches = toxenColorSwatches,
  });

  /// The current colour.
  final Color value;

  /// Called with each new colour while the user picks or types.
  final ValueChanged<Color> onChanged;

  /// Label above the field.
  final String? label;

  /// Help line under the field.
  final String? description;

  /// Whether the picker has an alpha slider and the hex may carry alpha.
  final bool withAlpha;

  /// Colours offered under the picker.
  final List<Color> swatches;

  @override
  State<ToxenColorInput> createState() => _ToxenColorInputState();
}

class _ToxenColorInputState extends State<ToxenColorInput> {
  final _focusNode = FocusNode();
  late final TextEditingController _controller = TextEditingController(
    text: _hex(widget.value),
  );
  bool _open = false;

  String _hex(Color color) =>
      toxenColorToHex(color, withAlpha: widget.withAlpha);

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(ToxenColorInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value) return;
    final typed = parseToxenHexColor(_controller.text);
    if (typed != widget.value) _controller.text = _hex(widget.value);
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (_focusNode.hasFocus && !_open) setState(() => _open = true);
  }

  void _close() {
    if (_open) setState(() => _open = false);
    _focusNode.unfocus();
  }

  void _typed(String text) {
    final color = parseToxenHexColor(text);
    if (color != null && color != widget.value) widget.onChanged(color);
  }

  void _picked(Color color) {
    widget.onChanged(color);
    _controller.text = _hex(color);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenPopover(
      open: _open,
      onDismiss: _close,
      width: 280,
      estimatedHeight: 380,
      popoverBuilder: (context) => _ColorPicker(
        color: widget.value,
        withAlpha: widget.withAlpha,
        swatches: widget.swatches,
        onChanged: _picked,
      ),
      child: ToxenTextInput(
        controller: _controller,
        focusNode: _focusNode,
        label: widget.label,
        description: widget.description,
        onChanged: _typed,
        onSubmitted: (_) => _close(),
        onCancel: _close,
        onTap: () => setState(() => _open = true),
        leading: DecoratedBox(
          decoration: BoxDecoration(
            color: widget.value,
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
            border: Border.all(color: colors.borderSecondary),
          ),
          child: const SizedBox.square(dimension: 20),
        ),
      ),
    );
  }
}

class _ColorPicker extends StatefulWidget {
  const _ColorPicker({
    required this.color,
    required this.withAlpha,
    required this.swatches,
    required this.onChanged,
  });

  final Color color;
  final bool withAlpha;
  final List<Color> swatches;
  final ValueChanged<Color> onChanged;

  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.color);

  @override
  void didUpdateWidget(_ColorPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_hsv.toColor() != widget.color) {
      final next = HSVColor.fromColor(widget.color);
      _hsv = next.saturation == 0 || next.value == 0
          ? next.withHue(_hsv.hue)
          : next;
    }
  }

  void _set(HSVColor next) {
    setState(() => _hsv = next);
    widget.onChanged(next.toColor());
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 150,
          child: _SaturationBox(
            hsv: _hsv,
            onChanged: (saturation, value) =>
                _set(_hsv.withSaturation(saturation).withValue(value)),
          ),
        ),
        const SizedBox(height: 12),
        _GradientBar(
          position: _hsv.hue / 360,
          gradient: const LinearGradient(
            colors: [
              Color(0xFFFF0000),
              Color(0xFFFFFF00),
              Color(0xFF00FF00),
              Color(0xFF00FFFF),
              Color(0xFF0000FF),
              Color(0xFFFF00FF),
              Color(0xFFFF0000),
            ],
          ),
          onChanged: (t) => _set(_hsv.withHue(t * 360)),
        ),
        if (widget.withAlpha) ...[
          const SizedBox(height: 12),
          _GradientBar(
            position: _hsv.alpha,
            gradient: LinearGradient(
              colors: [
                _hsv.withAlpha(0).toColor(),
                _hsv.withAlpha(1).toColor(),
              ],
            ),
            onChanged: (t) => _set(_hsv.withAlpha(t)),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final swatch in widget.swatches)
              _Swatch(
                color: swatch,
                selected: swatch.toARGB32() == widget.color.toARGB32(),
                borderColor: colors.accentColor,
                onTap: () {
                  setState(() => _hsv = HSVColor.fromColor(swatch));
                  widget.onChanged(swatch);
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _SaturationBox extends StatelessWidget {
  const _SaturationBox({required this.hsv, required this.onChanged});

  final HSVColor hsv;
  final void Function(double saturation, double value) onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        void update(Offset position) {
          final s = (position.dx / size.width).clamp(0.0, 1.0);
          final v = 1 - (position.dy / size.height).clamp(0.0, 1.0);
          onChanged(s, v);
        }

        return GestureDetector(
          onPanDown: (details) => update(details.localPosition),
          onPanUpdate: (details) => update(details.localPosition),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFFFFFFFF),
                          HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                        ],
                      ),
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0xFF000000)],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: hsv.saturation * size.width - 7,
                  top: (1 - hsv.value) * size.height - 7,
                  child: const _Thumb(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GradientBar extends StatelessWidget {
  const _GradientBar({
    required this.position,
    required this.gradient,
    required this.onChanged,
  });

  final double position;
  final Gradient gradient;
  final ValueChanged<double> onChanged;

  static const _height = 14.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        void update(Offset position) =>
            onChanged((position.dx / width).clamp(0.0, 1.0));
        return GestureDetector(
          onPanDown: (details) => update(details.localPosition),
          onPanUpdate: (details) => update(details.localPosition),
          child: SizedBox(
            height: _height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: gradient,
                      borderRadius: BorderRadius.circular(
                        ToxenMetrics.radiusSm,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: position.clamp(0.0, 1.0) * width - 7,
                  top: 0,
                  child: const _Thumb(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.fromBorderSide(
          BorderSide(color: Color(0xFFFFFFFF), width: 2),
        ),
        boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 3)],
      ),
      child: SizedBox.square(dimension: 14),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.borderColor,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
            border: Border.all(
              color: selected ? borderColor : const Color(0x33FFFFFF),
              width: selected ? 2 : 1,
            ),
          ),
          child: const SizedBox.square(dimension: 22),
        ),
      ),
    );
  }
}
