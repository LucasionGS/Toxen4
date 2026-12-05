import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

import "../../toxen/media_formats.dart";
import "../../toxen/platform/folder_access.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/theme/theme_model.dart";
import "../../toxen/theme/themes.dart";
import "../edit_song/background_file_source.dart";
import "../images/folder_file_image.dart";

/// The images in a theme's folder, for the theme editor's two
/// `BackgroundFileSelector`s (Toxen3 `saveThemeImage` and
/// `removeThemeImage`).
///
/// Adding a file reads it and stages it as `background.<ext>` or
/// `sidepanel.<ext>` (`Themes.stageImage`): the preview shows it and Save
/// writes it into the theme folder, so Cancel, or a name that turns out to
/// be another theme's, leaves the installed themes untouched. Deleting is not
/// offered: the folder access has no delete, so a replaced or unused image
/// stays in the folder.
final class ThemeImageSource implements BackgroundFileSource {
  /// Reads and writes the images of [theme] for [kind].
  ThemeImageSource({
    required this.platform,
    required this.theme,
    required this.kind,
  });

  /// Folder of the themes inside the app data folder.
  static const themesFolder = "themes";

  /// Where the files are read from and picked.
  final ToxenPlatform platform;

  /// The theme being edited. Its name can change while editing, and the
  /// source follows it.
  final ThemeModel theme;

  /// Which image of the theme a new file becomes.
  final ThemeImageKind kind;

  String get _folder => "$themesFolder/${theme.name}";

  @override
  Object get identity => theme.name;

  @override
  Future<List<String>> listImages() async {
    final entries = await platform.appData.list(_folder);
    return {
      for (final entry in entries)
        if (!entry.isDirectory &&
            imageExtensions.contains(extensionOf(entry.name)))
          entry.name,
      ...Themes.stagedImageNames(theme),
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  @override
  ImageProvider? previewOf(String file) {
    final staged = Themes.stagedImage(theme, file);
    if (staged != null) return MemoryImage(staged);
    return FolderFileImage(
      platform.appData,
      "$_folder/$file",
      version: Themes.imageRevision,
    );
  }

  @override
  bool get canAdd => !platform.isWeb && !platform.appData.isReadOnly;

  @override
  Future<String> addFile(String diskPath) async {
    final FolderAccess source = platform.openFolder(
      p.dirname(diskPath),
      readOnly: true,
    );
    final name = p.basename(diskPath);
    final bytes = await source.readBytes(name);
    if (bytes == null) {
      throw ThemeException(
        "Toxen couldn't read \"$diskPath\". Check that the file still exists.",
      );
    }
    return Themes.stageImage(theme, kind, bytes, extensionOf(name));
  }

  @override
  bool get canDelete => false;

  @override
  Future<void> deleteFile(String file) async {}
}
