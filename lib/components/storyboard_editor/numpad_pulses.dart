import "../../toxen/storyboard/storyboard.dart";

/// The component numpad keys record (`SB-27`).
const cornerPulseComponent = "cornerPulseSingle";

/// The corners each numpad digit lights, laid out like the keys
/// (`StoryboardEditor.tsx:186-245`): 7 top left, 9 top right, 1 bottom
/// left, 3 bottom right, 8 the top, 2 the bottom, 4 the left, 6 the right,
/// 5 all four.
const numpadCorners = <int, List<String>>{
  1: ["pos_bottomLeft"],
  2: ["pos_bottomLeft", "pos_bottomRight"],
  3: ["pos_bottomRight"],
  4: ["pos_topLeft", "pos_bottomLeft"],
  5: ["pos_topRight", "pos_topLeft", "pos_bottomRight", "pos_bottomLeft"],
  6: ["pos_topRight", "pos_bottomRight"],
  7: ["pos_topLeft"],
  8: ["pos_topLeft", "pos_topRight"],
  9: ["pos_topRight"],
};

/// The event numpad [digit] starts at [time]: a white Corner Pulse of
/// intensity 1 on the digit's corners, ending where it starts until the key
/// is released.
StoryboardEvent numpadPulse(int digit, Duration time) {
  return StoryboardEvent(
    start: time,
    end: time,
    component: cornerPulseComponent,
    data: {
      "color": const [255, 255, 255, 255],
      "intensity": 1,
      for (final corner in numpadCorners[digit] ?? const <String>[])
        corner: true,
    },
  );
}
