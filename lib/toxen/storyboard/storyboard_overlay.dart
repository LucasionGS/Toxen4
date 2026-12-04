/// Something a storyboard component draws after the dim (Toxen3 component
/// callbacks, `SB-14`, `SB-15`, `SB-20`).
///
/// Pure data, so `toxen/storyboard/` stays free of `dart:ui`: the runtime
/// collects these each frame and `components/background/` paints them.
/// Colours are ARGB32 ints.
sealed class StoryboardOverlay {
  const StoryboardOverlay();
}

/// Text component (`SB-14`). [x] and [y] are on Toxen3's 1920x1080 scale.
final class StoryboardText extends StoryboardOverlay {
  /// Creates the command.
  const StoryboardText({
    required this.text,
    required this.x,
    required this.y,
    this.fontSize = 12,
    this.font = "Arial",
    this.color = 0xFFFFFFFF,
  });

  final String text;
  final double x;
  final double y;
  final double fontSize;
  final String font;
  final int color;
}

/// Full-screen flash of the Pulse component (`SB-15`): fill the screen with
/// [color] at [alpha].
final class StoryboardFlash extends StoryboardOverlay {
  /// Creates the command.
  const StoryboardFlash({required this.color, required this.alpha});

  final int color;

  /// Opacity this frame, 0-1, already clamped.
  final double alpha;
}

/// Radial glows of the Corner Pulse component (`SB-20`).
///
/// Toxen3 draws each corner as a radial gradient from [color] to transparent
/// with radius 1000 on the 1920x1080 scale and a 50 px shadow blur in
/// [color], at [intensity] opacity.
final class StoryboardCornerGlow extends StoryboardOverlay {
  /// Creates the command.
  const StoryboardCornerGlow({
    required this.color,
    required this.intensity,
    required this.corners,
  });

  final int color;

  /// Opacity this frame, 0-1, already faded over the event and clamped.
  final double intensity;

  final Set<StoryboardCorner> corners;
}

/// Corners and edges of [StoryboardCornerGlow].
enum StoryboardCorner { topLeft, topRight, bottomLeft, bottomRight }
