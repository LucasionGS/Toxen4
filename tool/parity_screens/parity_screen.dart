// Contract of the Phase 4 side-by-side screenshots (PLAN §4.3).
//
// Toxen3 side: `tool/toxen3_reference/capture_screens.ts` drives Toxen3's
// web build to each id in `tool/fixtures/parity_screens.json` and writes
// `docs/parity-screens/phase4/<id>-toxen3.png`.
// Toxen4 side: `tool/parity_screens/parity_screens.dart` (a Linux target)
// renders `ToxenRoot` with a silent engine, a fixed spectrum and the fixture
// library, runs each id's [ParitySetUp] and writes `<id>-toxen4.png`.
// `side_by_side.sh` joins each pair into `<id>.png`.
//
// Extension point: a screen is one entry in the JSON and one entry in the
// owning parcel's `screens/<area>_screens.dart` map. The JSON's `settings`
// and `play` are applied by the runner before the setup runs, on both sides;
// the setup does the rest (open a section, a modal, a mode).
import "dart:ui" show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import "package:flutter/widgets.dart";
import "package:toxen/components/shell/toxen_scope.dart";

/// Puts the app into the state of one screen.
typedef ParitySetUp = Future<void> Function(ParityContext context);

/// What a [ParitySetUp] can drive. Setups change state through controllers
/// and `Settings`, never through simulated taps, so every run is the same.
abstract interface class ParityContext {
  /// The app's services (silent engine, fixture library).
  ToxenServices get services;

  /// A context below the navigator, for modals and menus.
  BuildContext get context;

  /// Changes a setting for this screen only; restored before the next one.
  void setSetting(String key, Object? value);

  /// Plays the fixture song [uid] at [position] (silent, paused visualizer
  /// clock frozen at the same time as the Toxen3 side).
  Future<void> playFixture(String uid, {Duration position});

  /// Lets animations finish: pumps frames until idle, at most [timeout].
  Future<void> settle({Duration timeout});
}

/// One entry of `tool/fixtures/parity_screens.json`.
final class ParityScreenSpec {
  /// Creates a spec.
  const ParityScreenSpec({
    required this.id,
    required this.title,
    required this.design,
    required this.size,
    this.mobile = false,
    this.owner = "",
    this.settings = const {},
    this.play,
    this.insets = EdgeInsets.zero,
    this.displayFeatures = const [],
  });

  /// Reads one JSON entry.
  factory ParityScreenSpec.fromJson(Map<String, dynamic> json) {
    final size = json["size"] as List<dynamic>;
    final play = json["play"] as Map<String, dynamic>?;
    final insets = (json["insets"] as List<dynamic>?)
        ?.map((value) => (value as num).toDouble())
        .toList();
    return ParityScreenSpec(
      id: json["id"] as String,
      title: json["title"] as String,
      design: json["design"] as String,
      size: Size((size[0] as num).toDouble(), (size[1] as num).toDouble()),
      mobile: json["mobile"] as bool? ?? false,
      owner: json["owner"] as String? ?? "",
      settings: (json["settings"] as Map<String, dynamic>?) ?? const {},
      play: play == null
          ? null
          : ParityPlay(
              uid: play["uid"] as String,
              position: Duration(
                milliseconds: ((play["position"] as num) * 1000).round(),
              ),
            ),
      insets: insets == null
          ? EdgeInsets.zero
          : EdgeInsets.fromLTRB(insets[0], insets[1], insets[2], insets[3]),
      displayFeatures: [
        if (json["fold"] case final Map<String, dynamic> fold) _foldFrom(fold),
      ],
    );
  }

  // `{"rect": [l, t, r, b], "type": "hinge" | "fold", "state": "halfOpened"}`
  static DisplayFeature _foldFrom(Map<String, dynamic> json) {
    final rect = (json["rect"] as List<dynamic>)
        .map((value) => (value as num).toDouble())
        .toList();
    return DisplayFeature(
      bounds: Rect.fromLTRB(rect[0], rect[1], rect[2], rect[3]),
      type: json["type"] == "hinge"
          ? DisplayFeatureType.hinge
          : DisplayFeatureType.fold,
      state: switch (json["state"]) {
        "halfOpened" => DisplayFeatureState.postureHalfOpened,
        "flat" => DisplayFeatureState.postureFlat,
        _ => DisplayFeatureState.unknown,
      },
    );
  }

  /// File stem: `d-settings-general`.
  final String id;
  final String title;

  /// Where `docs/toxen3-design.md` describes it: `§1.3 D`.
  final String design;

  /// Logical size of both captures, scale 1.
  final Size size;

  /// Whether Toxen4 renders the mobile layout (Toxen3: web under 768 px).
  final bool mobile;

  /// The parcel whose setup this screen waits for: `P5`.
  final String owner;

  /// Settings both apps start this screen with, by setting key. The runner
  /// sets them before [play] and the screen's [ParitySetUp].
  final Map<String, Object?> settings;

  /// The fixture song playing in this screen, or `null` when nothing plays.
  final ParityPlay? play;

  /// System insets the screen pretends the device has (status bar,
  /// navigation bar, cutout), left, top, right, bottom, to check the edge to
  /// edge layout. Toxen4 only.
  final EdgeInsets insets;

  /// The foldable hinge the screen pretends the device has (the optional
  /// `fold` of the JSON), empty for a rigid device. Toxen4 only.
  final List<DisplayFeature> displayFeatures;
}

/// The fixture song a screen plays, and where it is frozen.
final class ParityPlay {
  /// Creates a play entry.
  const ParityPlay({required this.uid, required this.position});

  /// Uid of a song in the fixture library
  /// (`tool/toxen3_reference/fixture_library.ts`).
  final String uid;

  /// Where playback stands for the whole screen.
  final Duration position;
}
