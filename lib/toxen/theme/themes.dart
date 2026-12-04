import "package:flutter/foundation.dart";

import "../change_signal.dart";
import "../platform/folder_access.dart";
import "theme_model.dart";

/// The installed themes and the active one (Toxen3 `Theme` statics,
/// `THM-01`, `THM-05` reload).
///
/// Static manager: `bootstrap.dart` calls [load] after `Settings.load`.
/// Themes live in `<appData>/themes/<name>/theme.json` (+ images); legacy
/// `*.theme.json` files are read too. The active theme is the `theme`
/// setting; a name not found keeps the setting and shows the defaults.
abstract final class Themes {
  static final _signal = ChangeSignal();
  static final _all = <ThemeModel>[];
  static ThemeModel? _preview;

  /// Notifies when the list, the active theme or the preview changes.
  static Listenable get listenable => _signal;

  /// Every installed theme, by display name.
  static List<ThemeModel> get all => List.unmodifiable(_all);

  /// The theme shown: the editor's [preview] if any, else the one named by
  /// the `theme` setting, else null (`<Default>`).
  static ThemeModel? get active => _preview;

  /// Reads every theme from [appData]. Ctrl+Shift+T calls it again
  /// (`KEY-11`).
  static Future<void> load(FolderAccess appData) async {
    // TODO(builder): P1 Theme.
  }

  /// Saves [theme] to its folder (the theme editor's Save).
  static Future<void> save(ThemeModel theme) async {
    // TODO(builder): P1 Theme.
  }

  /// Makes [theme] active and stores its name in `theme` (null =
  /// `<Default>`).
  static void setActive(ThemeModel? theme) {
    // TODO(builder): P1 Theme.
    _signal.notify();
  }

  /// Shows [theme] without saving it, for the editor's live preview
  /// (`THM-04`); null ends the preview.
  static void setPreview(ThemeModel? theme) {
    _preview = theme;
    _signal.notify();
  }

  /// Reads the image [relPath] of [theme] (background or sidepanel image).
  static Future<Uint8List?> readImage(ThemeModel theme, String relPath) async {
    // TODO(builder): P1 Theme.
    return null;
  }
}
