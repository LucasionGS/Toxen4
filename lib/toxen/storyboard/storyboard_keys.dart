/// The override keys storyboard components write, named like Toxen3's
/// `Storyboard.data` and like `ResolverKey.storyboard` in
/// `settings_resolver.dart`.
///
/// A test keeps this list in step with `ResolverKeys`, so this folder
/// stays free of the resolver's imports.
abstract final class StoryboardKeys {
  // Visualizer
  static const visualizerColor = "visualizerColor";
  static const visualizerStyle = "visualizerStyle";
  static const visualizerIntensity = "visualizerIntensity";
  static const visualizerShuffle = "visualizerShuffle";
  static const visualizerNormalize = "visualizerNormalize";
  static const visualizerPulseBackground = "visualizerPulseBackground";
  static const visualizerGlow = "visualizerGlow";

  // Background
  static const backgroundDim = "backgroundDim";
  static const backgroundDynamicLighting = "backgroundDynamicLighting";
  static const background = "background";
  static const floatingTitleReactive = "floatingTitleReactive";

  // Star rush
  static const starRushEffect = "starRushEffect";
  static const starRushIntensity = "starRushIntensity";

  // Rainfall
  static const rainfallEffect = "rainfallEffect";
  static const rainfallFrequency = "rainfallFrequency";
  static const rainfallSpeed = "rainfallSpeed";
  static const rainfallImageScale = "rainfallImageScale";
  static const rainfallColor = "rainfallColor";

  /// Every key above.
  static const all = <String>[
    visualizerColor,
    visualizerStyle,
    visualizerIntensity,
    visualizerShuffle,
    visualizerNormalize,
    visualizerPulseBackground,
    visualizerGlow,
    backgroundDim,
    backgroundDynamicLighting,
    background,
    floatingTitleReactive,
    starRushEffect,
    starRushIntensity,
    rainfallEffect,
    rainfallFrequency,
    rainfallSpeed,
    rainfallImageScale,
    rainfallColor,
  ];
}
