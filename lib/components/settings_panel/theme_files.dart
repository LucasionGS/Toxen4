import "../../toxen/import/theme_package.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/theme/theme_model.dart";
import "../../toxen/theme/themes.dart";
import "../../toxen/toxen_exception.dart";
import "../import_panel/import_files.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";

/// Lets the user choose theme files and installs them (`THM-05`, `IMP-09`):
/// `.theme.json` everywhere, `.theme.zip` on desktop. The imported theme is
/// applied at once, and a toast lists the CSS the import couldn't keep.
Future<void> importThemeFiles(ToxenServices services) async {
  try {
    final files = await services.platform.pickFileData(
      kind: PickFileKind.themes,
      allowMultiple: true,
      title: "Choose theme files to import",
    );
    if (files.isEmpty) return;
    await importPickedFiles(services, files);
  } on ToxenException catch (error) {
    Notify.error(error.message);
  }
}

/// Saves [theme] as a file the user chooses (`THM-05`, `IMP-10`): a
/// `.theme.zip` with its images where the theme has images, else a
/// `.theme.json`. The web downloads a `.theme.json` with the images
/// embedded.
Future<void> exportTheme(ToxenPlatform platform, ThemeModel theme) async {
  try {
    final export = await ThemePackage.export(
      theme,
      asZip: !platform.isWeb,
      readImage: (image) => Themes.readImage(theme, image),
    );
    final isSaved = await platform.saveFile(
      fileName: export.fileName,
      bytes: export.bytes,
      mimeType: export.mimeType,
      title: "Export theme",
    );
    if (isSaved) Notify.log("Theme \"${theme.label}\" exported.");
  } on ToxenException catch (error) {
    Notify.error(error.message);
  }
}
