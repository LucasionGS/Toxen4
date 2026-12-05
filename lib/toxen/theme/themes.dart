import "dart:convert";

import "package:flutter/foundation.dart";

import "../change_signal.dart";
import "../platform/folder_access.dart";
import "../settings.dart";
import "../toxen_exception.dart";
import "theme_css_mapping.dart";
import "theme_model.dart";

/// The installed themes and the active one (Toxen3 `Theme` statics,
/// `THM-01`, `THM-05` reload).
///
/// Static manager: `bootstrap.dart` calls [load] after `Settings.load`.
/// Themes live in `<appData>/themes/<name>/theme.json` (+ images); legacy
/// `*.theme.json` files are read too, in place. The active theme is the
/// `theme` setting; a name not found keeps the setting and shows the
/// defaults.
abstract final class Themes {
  static const _folder = "themes";
  static const _themeFile = "theme.json";
  static const _legacySuffix = ".theme.json";
  static const _legacyCssSuffix = ".theme.css";
  static const _externalCss = "custom.css";
  static final _illegalNameCharacters = RegExp(r'[\\/:*?"<>|\x00-\x1f]');

  static final _signal = ChangeSignal();
  static final _all = <ThemeModel>[];
  static final _problems = <String>[];
  static FolderAccess? _appData;
  static ThemeModel? _active;
  static ThemeModel? _preview;
  static final _staged = <String, Uint8List>{}; // file name -> bytes
  static ThemeModel? _stagedFor; // the theme [_staged] belongs to
  static int _imageRevision = 0;

  /// Notifies when the list, the active theme or the preview changes.
  static Listenable get listenable => _signal;

  /// Changes whenever a theme image may have changed under the same file
  /// name (an image staged, dropped or saved), so caches keyed by theme and
  /// file name read it again.
  static int get imageRevision => _imageRevision;

  /// Every installed theme, by display name.
  static List<ThemeModel> get all => List.unmodifiable(_all);

  /// Why themes couldn't be read by the last [load], one sentence each.
  static List<String> get problems => List.unmodifiable(_problems);

  /// The theme shown: the editor's preview if any, else the one named by
  /// the `theme` setting, else null (`<Default>`).
  static ThemeModel? get active => _preview ?? _active;

  /// The theme editor's preview, or null when none is shown.
  static ThemeModel? get preview => _preview;

  /// The theme named by the `theme` setting, ignoring the preview. Null when
  /// no theme is selected or the named theme isn't installed.
  static ThemeModel? get selected => _active;

  /// The visualizer colour when nothing sets one (`THM-07`, Toxen3
  /// `Visualizer.DEFAULT_COLOR`): the active theme's accent as `#rrggbb`, or
  /// `#ffffff` when no theme is active or it sets no accent.
  static String get defaultVisualizerColor {
    final accent = active?.styles["accentColor"];
    return accent == null ? "#ffffff" : formatThemeHex(accent);
  }

  /// Reads every theme from [appData]. Ctrl+Shift+T calls it again
  /// (`KEY-11`).
  static Future<void> load(FolderAccess appData) async {
    _appData = appData;
    _problems.clear();
    final themes = <String, ThemeModel>{};
    final entries = await appData.list(_folder);

    for (final entry in entries.where((entry) => entry.isDirectory)) {
      final theme = await _readFolderTheme(appData, entry.name);
      if (theme != null) themes[theme.name] = theme;
    }
    for (final entry in entries.where((entry) => !entry.isDirectory)) {
      if (!entry.name.endsWith(_legacySuffix)) continue;
      final name = entry.name.substring(
        0,
        entry.name.length - _legacySuffix.length,
      );
      if (themes.containsKey(name)) continue;
      final theme = await _readLegacyTheme(appData, name);
      if (theme != null) themes[name] = theme;
    }

    _all
      ..clear()
      ..addAll(themes.values)
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    _selectFromSetting();
    _signal.notify();
  }

  /// Saves [theme] to its folder (the theme editor's Save), with the images
  /// it uses: the bytes in [images] by file name (an import), else the ones
  /// staged for it ([stageImage]).
  ///
  /// Throws a [ThemeException] when the name can't be a folder name or the
  /// files can't be written.
  static Future<void> save(
    ThemeModel theme, {
    Map<String, Uint8List> images = const {},
  }) async {
    final appData = _appData;
    if (appData == null) {
      throw const ThemeException(
        "Themes can't be saved before they are loaded.",
      );
    }
    _checkName(theme.name);
    for (final image in {theme.backgroundImage, theme.sidepanelImage}) {
      final bytes = image == null
          ? null
          : images[image] ?? stagedImage(theme, image);
      if (bytes == null) continue;
      try {
        await appData.writeBytes("$_folder/${theme.name}/$image", bytes);
      } catch (error) {
        throw ThemeException(
          "Toxen couldn't save the image $image of the theme "
          "\"${theme.name}\": $error Check that the folder is writable.",
          cause: error,
        );
      }
    }
    try {
      await appData.writeText(
        "$_folder/${theme.name}/$_themeFile",
        const JsonEncoder.withIndent("  ").convert(theme.toJson()),
      );
    } catch (error) {
      throw ThemeException(
        "Toxen couldn't save the theme \"${theme.name}\" in ${appData.path}: "
        "$error Check that the folder is writable and the disk isn't full.",
        cause: error,
      );
    }
    final index = _all.indexWhere((other) => other.name == theme.name);
    if (index >= 0) {
      _all[index] = theme;
    } else {
      _all.add(theme);
      _all.sort(
        (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
      );
    }
    if (_active?.name == theme.name) _active = theme;
    _imageRevision++;
    _signal.notify();
  }

  /// Makes [theme] active and stores its name in `theme` (null =
  /// `<Default>`).
  static void setActive(ThemeModel? theme) {
    _active = theme;
    Settings.set(SettingKeys.theme, theme?.name);
    if (Settings.isLoaded) Settings.scheduleSave();
    _signal.notify();
  }

  /// Reads the `theme` setting again, for when settings were replaced (an
  /// import or a sync). A name that isn't installed keeps the setting and
  /// shows the defaults.
  static void applySetting() {
    _selectFromSetting();
    _signal.notify();
  }

  /// Shows [theme] without saving it, for the editor's live preview
  /// (`THM-04`); null ends the preview and drops staged images.
  static void setPreview(ThemeModel? theme) {
    _preview = theme;
    if (theme == null) _dropStaged();
    _signal.notify();
  }

  /// Reads the image [relPath] of [theme] (background or sidepanel image):
  /// a `data:` URL is decoded, a file name is read from the theme's folder.
  /// Null when the image is missing or unreadable.
  static Future<Uint8List?> readImage(ThemeModel theme, String relPath) async {
    if (relPath.startsWith("data:")) {
      try {
        return UriData.parse(relPath).contentAsBytes();
      } on FormatException {
        return null;
      }
    }
    final staged = stagedImage(theme, relPath);
    if (staged != null) return staged;
    final appData = _appData;
    if (appData == null) return null;
    try {
      return await appData.readBytes("$_folder/${theme.name}/$relPath");
    } on ToxenException {
      return null;
    }
  }

  /// Holds [bytes] as the [kind] image of [theme] without writing it, for the
  /// theme editor: the preview shows it and [save] writes it into the theme
  /// folder, so picking an image never touches an installed theme before the
  /// editor saves. Returns the file name to store in
  /// [ThemeModel.backgroundImage] or [ThemeModel.sidepanelImage]
  /// (`background<extension>` or `sidepanel<extension>`). [extension]
  /// includes the dot (`.png`).
  ///
  /// Only one theme holds staged images; staging for another theme, or
  /// ending the preview, drops them.
  static String stageImage(
    ThemeModel theme,
    ThemeImageKind kind,
    Uint8List bytes,
    String extension,
  ) {
    if (!identical(theme, _stagedFor)) {
      _staged.clear();
      _stagedFor = theme;
    }
    final fileName = "${kind.name}$extension";
    _staged[fileName] = bytes;
    _imageRevision++;
    _signal.notify();
    return fileName;
  }

  /// The image [relPath] staged for [theme] by [stageImage], or null when
  /// none is.
  static Uint8List? stagedImage(ThemeModel theme, String relPath) =>
      identical(theme, _stagedFor) ? _staged[relPath] : null;

  /// The file names staged for [theme] by [stageImage].
  static Iterable<String> stagedImageNames(ThemeModel theme) =>
      identical(theme, _stagedFor) ? _staged.keys : const [];

  static void _dropStaged() {
    if (_stagedFor == null) return;
    _staged.clear();
    _stagedFor = null;
    _imageRevision++;
  }

  //#region Reading

  static Future<ThemeModel?> _readFolderTheme(
    FolderAccess appData,
    String folderName,
  ) async {
    final path = "$_folder/$folderName/$_themeFile";
    final external = await _readOptional(
      appData,
      "$_folder/$folderName/$_externalCss",
    );
    return _parse(appData, path, folderName, external);
  }

  static Future<ThemeModel?> _readLegacyTheme(
    FolderAccess appData,
    String name,
  ) async {
    final external = await _readOptional(
      appData,
      "$_folder/$name$_legacyCssSuffix",
    );
    return _parse(appData, "$_folder/$name$_legacySuffix", name, external);
  }

  static Future<ThemeModel?> _parse(
    FolderAccess appData,
    String path,
    String name,
    String? externalCss,
  ) async {
    try {
      final text = await appData.readText(path);
      if (text == null) return null;
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        _problems.add("$path isn't a theme: it should hold a JSON object.");
        return null;
      }
      if (externalCss != null && externalCss.trim().isNotEmpty) {
        final own = decoded["customCSS"];
        decoded["customCSS"] = own is String && own.trim().isNotEmpty
            ? "$own\n\n$externalCss"
            : externalCss;
      }
      return ThemeModel.fromJson(decoded)..name = name;
    } on FormatException catch (error) {
      _problems.add("$path isn't valid JSON (${error.message}).");
    } on ToxenException catch (error) {
      _problems.add(error.message);
    }
    return null;
  }

  static Future<String?> _readOptional(
    FolderAccess appData,
    String path,
  ) async {
    try {
      return await appData.readText(path);
    } on ToxenException {
      return null;
    }
  }

  static void _selectFromSetting() {
    final name = Settings.get(SettingKeys.theme);
    _active = name == null
        ? null
        : _all.cast<ThemeModel?>().firstWhere(
            (theme) => theme!.name == name,
            orElse: () => null,
          );
  }

  static void _checkName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        trimmed == "." ||
        trimmed == ".." ||
        trimmed.endsWith(".") ||
        _illegalNameCharacters.hasMatch(name)) {
      throw ThemeException(
        "\"$name\" can't be a theme name. Use letters, digits, spaces and "
        "simple punctuation, without / \\ : * ? \" < > | and without a "
        "trailing dot.",
      );
    }
  }

  //#endregion
}

/// Which image of a theme [Themes.stageImage] holds.
enum ThemeImageKind {
  /// The player background, `background.<ext>`.
  background,

  /// The sidepanel background, `sidepanel.<ext>`.
  sidepanel,
}

/// A theme couldn't be saved.
class ThemeException extends ToxenException {
  /// Creates a theme exception.
  const ThemeException(super.message, {super.cause});
}
