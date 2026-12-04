import "package:material_ui/material_ui.dart";

/// How the progress bar is filled (`PB-11`): the visualizer colour, or the
/// rainbow gradient in rainbow mode.
///
/// Same shape as `ProgressFill` of `BackgroundScene.progressFill`. When P12
/// is merged, delete this file and import that class instead.
@immutable
final class ProgressFill {
  /// Creates a fill of [color], or the rainbow gradient with [isRainbow].
  const ProgressFill({required this.color, this.isRainbow = false});

  /// Colours of Toxen3's `RAINBOW_GRADIENT`, left to right.
  static const rainbowColors = [
    Color(0xFFFF0000),
    Color(0xFFFF9A00),
    Color(0xFFD0DE21),
    Color(0xFF4FDC4A),
    Color(0xFF3FDAD8),
    Color(0xFF2FC9E2),
    Color(0xFF1C7FEE),
    Color(0xFF5F15F2),
    Color(0xFFBA0CF8),
    Color(0xFFFB07D9),
    Color(0xFFFF0000),
  ];

  /// The visualizer colour.
  final Color color;

  /// Whether the fill is the rainbow gradient instead of [color].
  final bool isRainbow;

  /// The rainbow as a left-to-right gradient, or null for a plain [color].
  Gradient? get gradient =>
      isRainbow ? const LinearGradient(colors: rainbowColors) : null;

  @override
  bool operator ==(Object other) =>
      other is ProgressFill &&
      other.color == color &&
      other.isRainbow == isRainbow;

  @override
  int get hashCode => Object.hash(color, isRainbow);
}
