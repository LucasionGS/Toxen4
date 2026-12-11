import "../components/laser_component.dart";
import "../storyboard_writer.dart";
import "live_pad.dart";

/// A named effect a Live pad can fire, so the pad editor offers choices
/// instead of raw component arguments.
final class LivePadEffect {
  /// Creates an effect.
  const LivePadEffect({
    required this.id,
    required this.name,
    required this.component,
    required this.data,
    required this.color,
    this.mode = LivePadMode.hit,
    this.length = LivePad.defaultLength,
  });

  /// Stable id in [livePadEffects].
  final String id;

  /// Shown in the pad editor and as a new pad's label.
  final String name;

  /// The storyboard component id.
  final String component;

  /// The component's arguments as `.tsb` data.
  final Map<String, Object?> data;

  /// The pad colour that goes with it, as ARGB.
  final int color;

  /// The mode a pad gets when it picks this effect.
  final LivePadMode mode;

  /// The length a [LivePadMode.hit] pad gets when it picks this effect.
  final Duration length;

  /// Whether [pad] fires this effect: same component and arguments.
  bool matches(LivePad pad) =>
      pad.component == component && storyboardValuesEqual(pad.data, data);

  /// A pad [id] on [key] that fires this effect, labelled [label] or the
  /// effect's [name].
  LivePad toPad({required String id, String key = "", String? label}) {
    return LivePad(
      id: id,
      label: label ?? name,
      key: key,
      component: component,
      data: data,
      color: color,
      mode: mode,
      length: length,
    );
  }

  /// The effect [pad] fires, or null for arguments no effect has.
  static LivePadEffect? of(LivePad pad) {
    for (final effect in livePadEffects) {
      if (effect.matches(pad)) return effect;
    }
    return null;
  }

  /// The effect with [id], or null.
  static LivePadEffect? byId(String id) {
    for (final effect in livePadEffects) {
      if (effect.id == id) return effect;
    }
    return null;
  }
}

// Pad colours, ARGB
const _white = 0xFFF5F7FF;
const _pink = 0xFFFF4FA3;
const _blue = 0xFF3D8BFF;
const _gold = 0xFFFFC23D;
const _green = 0xFF00FF78;
const _violet = 0xFFB45CFF;
const _cyan = 0xFF2FE6FF;
const _red = 0xFFFF4040;
const _grey = 0xFF8A8F9E;

const _cornerLength = Duration(milliseconds: 500);

Map<String, Object?> _corners(
  List<String> corners, {
  List<int> color = const [255, 255, 255, 255],
  double intensity = 0.5,
}) => {
  "color": color,
  "intensity": intensity,
  for (final corner in corners) corner: true,
};

Map<String, Object?> _wash(List<int> color, {String beatScale = "1/1"}) => {
  "color": color,
  "intensity": 0.3,
  "beatScale": beatScale,
};

Map<String, Object?> _laser(
  List<int> color, {
  required String pattern,
  required String mirror,
  required double loopBeats,
  List<double> center = const [0.5, 0.35],
}) => {
  "color": color,
  "projector": const [0.5, 1.0],
  "pattern": pattern,
  "center": center,
  "size": 0.3,
  "loopBeats": loopBeats,
  "playback": LaserComponent.playbackLoop,
  "mirror": mirror,
  "width": 3,
  "glow": 0.7,
  "extend": true,
};

/// Every effect the pad editor offers, grouped as it lists them.
final List<LivePadEffect> livePadEffects = List.unmodifiable([
  // Corner pulses
  LivePadEffect(
    id: "cornerTopLeft",
    name: "Top left",
    component: "cornerPulseSingle",
    data: _corners(const ["pos_topLeft"]),
    color: _white,
    length: _cornerLength,
  ),
  LivePadEffect(
    id: "cornerTopRight",
    name: "Top right",
    component: "cornerPulseSingle",
    data: _corners(const ["pos_topRight"]),
    color: _white,
    length: _cornerLength,
  ),
  LivePadEffect(
    id: "cornerBottomLeft",
    name: "Bottom left",
    component: "cornerPulseSingle",
    data: _corners(const ["pos_bottomLeft"]),
    color: _white,
    length: _cornerLength,
  ),
  LivePadEffect(
    id: "cornerBottomRight",
    name: "Bottom right",
    component: "cornerPulseSingle",
    data: _corners(const ["pos_bottomRight"]),
    color: _white,
    length: _cornerLength,
  ),
  LivePadEffect(
    id: "cornersAll",
    name: "All corners",
    component: "cornerPulseSingle",
    // Four glows add up, so each is fainter than a single corner's
    data: _corners(
      const [
        "pos_topLeft",
        "pos_topRight",
        "pos_bottomLeft",
        "pos_bottomRight",
      ],
      color: const [47, 230, 255, 255],
      intensity: 0.3,
    ),
    color: _cyan,
    length: const Duration(milliseconds: 600),
  ),

  // Flashes and washes
  const LivePadEffect(
    id: "flash",
    name: "Flash",
    component: "pulse",
    // One beat of 300 ms: a single flash over the pad's length
    data: {
      "color": [255, 255, 255, 255],
      "bpm": 200,
      "intensity": 0.5,
      "beatScale": "1/1",
    },
    color: _white,
    length: Duration(milliseconds: 300),
  ),
  LivePadEffect(
    id: "washPink",
    name: "Pink wash",
    component: "pulse",
    data: _wash(const [255, 79, 163, 255]),
    color: _pink,
    mode: LivePadMode.hold,
  ),
  LivePadEffect(
    id: "washBlue",
    name: "Blue wash",
    component: "pulse",
    data: _wash(const [61, 139, 255, 255]),
    color: _blue,
    mode: LivePadMode.hold,
  ),
  LivePadEffect(
    id: "washGold",
    name: "Gold wash",
    component: "pulse",
    data: _wash(const [255, 194, 61, 255]),
    color: _gold,
    mode: LivePadMode.hold,
  ),
  LivePadEffect(
    id: "strobe",
    name: "Strobe",
    component: "pulse",
    data: _wash(const [255, 255, 255, 255], beatScale: "1/4"),
    color: _white,
    mode: LivePadMode.hold,
  ),

  // Lasers
  LivePadEffect(
    id: "laserFan",
    name: "Laser fan",
    component: "laser",
    data: _laser(
      const [0, 255, 120, 255],
      pattern: LaserComponent.patternSweep,
      mirror: LaserComponent.mirrorLeftRight,
      loopBeats: 2,
    ),
    color: _green,
    mode: LivePadMode.hold,
  ),
  LivePadEffect(
    id: "laserRing",
    name: "Laser ring",
    component: "laser",
    data: _laser(
      const [180, 92, 255, 255],
      pattern: LaserComponent.patternCircle,
      mirror: LaserComponent.mirrorBoth,
      loopBeats: 4,
      center: const [0.5, 0.5],
    ),
    color: _violet,
    mode: LivePadMode.hold,
  ),
  LivePadEffect(
    id: "laserFigure8",
    name: "Laser figure 8",
    component: "laser",
    data: _laser(
      const [47, 230, 255, 255],
      pattern: LaserComponent.patternFigure8,
      mirror: LaserComponent.mirrorNone,
      loopBeats: 4,
    ),
    color: _cyan,
    mode: LivePadMode.hold,
  ),

  // Scene
  const LivePadEffect(
    id: "blackout",
    name: "Blackout",
    component: "backgroundDim",
    data: {"dim": 100},
    color: _grey,
    mode: LivePadMode.hold,
  ),
  const LivePadEffect(
    id: "boost",
    name: "Boost",
    component: "visualizerIntensity",
    data: {"intensity": 2.5},
    color: _gold,
    mode: LivePadMode.hold,
  ),
  const LivePadEffect(
    id: "glow",
    name: "Glow",
    component: "visualizerGlow",
    data: {"glow": true},
    color: _cyan,
    mode: LivePadMode.hold,
  ),
  const LivePadEffect(
    id: "visualizerRed",
    name: "Red visualizer",
    component: "visualizerColor",
    data: {
      "color": [255, 64, 64, 255],
    },
    color: _red,
    mode: LivePadMode.hold,
  ),
  const LivePadEffect(
    id: "starRush",
    name: "Star rush",
    component: "starRushEffect",
    data: {"enabled": true},
    color: _violet,
    mode: LivePadMode.hold,
  ),
]);
