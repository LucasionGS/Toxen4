import "live_pad.dart";
import "live_pad_effects.dart";

/// The Live pads in grid order, three rows of four, as stored in the
/// `livePads` setting.
final class LivePadLayout {
  /// Creates a layout of [pads] in grid order.
  LivePadLayout(List<LivePad> pads) : pads = List.unmodifiable(pads);

  /// Reads a layout written by [toJson].
  ///
  /// Tolerant: a pad that can't be used (unknown component, missing
  /// argument, broken entry) or repeats an id is skipped, a key already
  /// taken by an earlier pad is dropped, and the grid is filled up to
  /// [padCount] from [defaults]. An empty map is the built-in layout.
  factory LivePadLayout.fromJson(Map<String, Object?> json) {
    final rawPads = json["pads"];
    if (rawPads is! List) return defaults;
    final pads = <LivePad>[];
    final ids = <String>{};
    final keys = <String>{};
    for (final raw in rawPads) {
      if (pads.length == padCount) break;
      if (raw is! Map) continue;
      final LivePad pad;
      try {
        pad = LivePad.fromJson({
          for (final MapEntry(:key, :value) in raw.entries) "$key": value,
        });
      } on LivePadException {
        continue;
      }
      if (!ids.add(pad.id)) continue;
      final hasKey = pad.key.isNotEmpty && keys.add(pad.key);
      pads.add(hasKey || pad.key.isEmpty ? pad : pad.copyWith(key: ""));
    }
    for (final pad in defaults.pads.skip(pads.length)) {
      if (ids.contains(pad.id)) continue;
      pads.add(keys.add(pad.key) ? pad : pad.copyWith(key: ""));
    }
    return LivePadLayout(pads);
  }

  /// How many pads the grid holds.
  static const padCount = 12;

  /// Pads in a row of the grid.
  static const columns = 4;

  /// The built-in layout on Q W E R / A S D F / Z X C V: the corners on the
  /// grid's corners, a flash, washes, lasers, a blackout and a boost.
  static final LivePadLayout defaults = LivePadLayout([
    for (final (index, (key, effect)) in const [
      ("Q", "cornerTopLeft"),
      ("W", "cornersAll"),
      ("E", "flash"),
      ("R", "cornerTopRight"),
      ("A", "washPink"),
      ("S", "washBlue"),
      ("D", "laserFan"),
      ("F", "laserRing"),
      ("Z", "cornerBottomLeft"),
      ("X", "blackout"),
      ("C", "boost"),
      ("V", "cornerBottomRight"),
    ].indexed)
      LivePadEffect.byId(effect)!.toPad(id: "pad${index + 1}", key: key),
  ]);

  /// The pads in grid order, row by row.
  final List<LivePad> pads;

  /// The pad [key] fires, or null.
  LivePad? padForKey(String key) {
    final normalized = LivePad.normalizeKey(key);
    if (normalized.isEmpty) return null;
    for (final pad in pads) {
      if (pad.key == normalized) return pad;
    }
    return null;
  }

  /// A copy with the pad of the same id replaced by [pad]. A key [pad] takes
  /// is removed from the pad that had it, so each key fires one pad.
  LivePadLayout replace(LivePad pad) {
    return LivePadLayout([
      for (final current in pads)
        if (current.id == pad.id)
          pad
        else if (pad.key.isNotEmpty && current.key == pad.key)
          current.copyWith(key: "")
        else
          current,
    ]);
  }

  /// The layout as stored in the `livePads` setting.
  Map<String, Object?> toJson() {
    return {
      "version": 1,
      "pads": [for (final pad in pads) pad.toJson()],
    };
  }
}
