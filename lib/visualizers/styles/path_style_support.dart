import "../visualizer_frame.dart";

/// Returns the centre along one axis for a positioned style, from the option
/// [key] (a percentage of [extent], `-0.1` = centre, missing = 50).
///
/// Shared by the path styles, which all read `x` and `y` this way.
double optionCenter(VisualizerFrame frame, String key, double extent) {
  final value = frame.option<num>(key) ?? 50;
  return value > -0.1 ? extent / 100 * value : extent / 2;
}

/// Pushes [center] away from the middle [mid] with the audio level
/// [dynLight], as background pulse does for centred styles.
double pulseCenter(double center, double mid, double dynLight) =>
    mid + ((center - mid) * (1 + (dynLight / 4)));
