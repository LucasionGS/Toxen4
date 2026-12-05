import "package:material_ui/material_ui.dart";

import "../../theme/toxen_layout_scope.dart";
import "../../toxen/settings.dart";

/// How the Music section shows its songs, saved as the `songView` setting.
enum SongViewMode {
  /// The grid on the mobile layout, the list on desktop.
  auto("auto", "Automatic"),

  /// One row per song.
  list("list", "List"),

  /// Square covers with the title and artist under them.
  grid("grid", "Grid");

  const SongViewMode(this.json, this.label);

  /// The value in the setting.
  final String json;

  /// Text of the settings option.
  final String label;

  /// The mode saved in the settings; anything unknown is [auto].
  static SongViewMode get current => parse(Settings.get(SettingKeys.songView));

  /// The mode named [value], or [auto].
  static SongViewMode parse(String? value) {
    for (final mode in values) {
      if (mode.json == value) return mode;
    }
    return auto;
  }

  /// Whether the saved mode shows the grid in the layout [context] is in.
  /// Reads the layout, so the widget rebuilds when it changes.
  static bool isGridOf(BuildContext context) =>
      current.resolveGrid(isMobileLayout: ToxenLayoutScope.isMobileOf(context));

  /// Whether this mode shows the grid. [auto] follows the layout.
  bool resolveGrid({required bool isMobileLayout}) => switch (this) {
    auto => isMobileLayout,
    list => false,
    grid => true,
  };
}
