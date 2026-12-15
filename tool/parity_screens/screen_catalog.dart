import "dart:convert";
import "dart:io";

import "parity_screen.dart";
import "screens/account_sync_screens.dart";
import "screens/admin_screens.dart";
import "screens/background_screens.dart";
import "screens/conflicts_friends_screens.dart";
import "screens/edit_song_screens.dart";
import "screens/live_pads_screens.dart";
import "screens/mobile_screens.dart";
import "screens/panels_screens.dart";
import "screens/sections_screens.dart";
import "screens/settings_screens.dart";
import "screens/shell_screens.dart";
import "screens/song_panel_screens.dart";
import "screens/storyboard_editor_screens.dart";
import "screens/subtitle_editor_screens.dart";
import "screens/subtitles_screens.dart";
import "screens/window_screens.dart";

/// One screen: its spec from `tool/fixtures/parity_screens.json` and the
/// setup its parcel registered, if any.
final class ParityScreen {
  /// Creates a screen.
  const ParityScreen(this.spec, this.setUp);

  final ParityScreenSpec spec;

  /// The owning area's setup, or `null` while it isn't written yet.
  final ParitySetUp? setUp;

  /// Whether the screen has no setup yet. It is still captured, with only
  /// the JSON's settings and song applied.
  bool get isPending => setUp == null;
}

/// Joins `tool/fixtures/parity_screens.json` with the area setup maps in
/// `screens/`.
abstract final class ScreenCatalog {
  /// Every area map. A screen id may appear in one of them only.
  static final List<Map<String, ParitySetUp>> areas = [
    shellScreens,
    windowScreens,
    subtitlesScreens,
    subtitleEditorScreens,
    backgroundScreens,
    songPanelScreens,
    panelsScreens,
    settingsScreens,
    editSongScreens,
    mobileScreens,
    sectionsScreens,
    storyboardEditorScreens,
    conflictsFriendsScreens,
    accountSyncScreens,
    livePadsScreens,
    adminScreens,
  ];

  /// Reads the JSON at [path] and returns the screens in its order, limited
  /// to [only] when given.
  ///
  /// Throws a [FormatException] when an id in [only] or in an area map isn't
  /// in the JSON, or an id has setups in two areas.
  static Future<List<ParityScreen>> load(
    String path, {
    Set<String>? only,
  }) async {
    final json = jsonDecode(await File(path).readAsString()) as List<dynamic>;
    final specs = [
      for (final entry in json)
        ParityScreenSpec.fromJson(entry as Map<String, dynamic>),
    ];
    final ids = {for (final spec in specs) spec.id};

    final setUps = <String, ParitySetUp>{};
    for (final area in areas) {
      for (final MapEntry(:key, :value) in area.entries) {
        if (!ids.contains(key)) {
          throw FormatException(
            "A setup is registered for \"$key\", which isn't in $path. Add "
            "the screen to the JSON or fix the id.",
          );
        }
        if (setUps.containsKey(key)) {
          throw FormatException(
            "\"$key\" has setups in two areas. Keep it in one "
            "screens/<area>_screens.dart map.",
          );
        }
        setUps[key] = value;
      }
    }

    final unknown = only?.difference(ids) ?? const <String>{};
    if (unknown.isNotEmpty) {
      throw FormatException(
        "Unknown screen ids: ${unknown.join(", ")}. The ids are in $path.",
      );
    }
    return [
      for (final spec in specs)
        if (only == null || only.contains(spec.id))
          ParityScreen(spec, setUps[spec.id]),
    ];
  }
}
