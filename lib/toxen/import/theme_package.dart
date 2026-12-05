import "dart:convert";
import "dart:typed_data";

import "package:archive/archive.dart";

import "../media_formats.dart";
import "../storage/utf8_text.dart";
import "../theme/theme_model.dart";
import "../toxen_exception.dart";
import "archive_paths.dart";

/// Reads and writes themes as files (`IMP-09`, `IMP-10`, `THM-05`): a
/// `.theme.json`, or a `.theme.zip` holding `theme.json` and the theme's
/// images (Toxen3 `importThemeArchive` and `exportTheme`).
///
/// Pure: images come in and go out as bytes. `Themes.save` stores what
/// [readJson] and [readZip] return.
abstract final class ThemePackage {
  /// The extension of a theme file, with the dot.
  static const jsonExtension = ".theme.json";

  /// The extension of a theme archive, with the dot.
  static const zipExtension = ".theme.zip";

  /// The most uncompressed data a theme archive may declare: 200 MB.
  static const maxUncompressedBytes = 200 * 1024 * 1024;

  /// The most entries a theme archive may hold.
  static const maxEntries = 500;

  static const _themeFile = "theme.json";
  static final _illegalNameCharacters = RegExp(r'[\\/:*?"<>|\x00-\x1f]');
  static const _dataImageExtensions = {
    "image/png": ".png",
    "image/jpeg": ".jpg",
    "image/gif": ".gif",
    "image/webp": ".webp",
  };

  /// Reads a `.theme.json`: Toxen3's format or Toxen4's `formatVersion: 2`.
  /// Images stored as `data:` URLs (a web export) become image files in
  /// [ThemeImport.images].
  ///
  /// Throws an [ImportException] when [text] isn't a theme.
  static ThemeImport readJson(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      throw ImportException(
        "The theme file isn't valid JSON (${error.message}).",
        cause: error,
      );
    }
    return _build(_checkTheme(decoded), const {});
  }

  /// Reads a `.theme.zip`: its `theme.json` (found by name anywhere in the
  /// archive) and the images that file names.
  ///
  /// Throws an [ImportException] when [bytes] isn't a zip, has no valid
  /// `theme.json`, or has an entry outside the extraction folder (nothing is
  /// read in that case).
  static ThemeImport readZip(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, throwOnError: true);
    } on Object catch (error) {
      throw ImportException(
        "The theme archive can't be read ($error). Choose a .theme.zip that "
        "was exported from Toxen.",
        cause: error,
      );
    }
    checkArchiveSize(
      archive,
      maxBytes: maxUncompressedBytes,
      maxEntries: maxEntries,
      what: "a theme archive",
    );
    final files = <String, ArchiveFile>{};
    for (final file in archive) {
      final path = safeArchivePath(file.name);
      if (path != null && file.isFile) files[path] = file;
    }
    final themePath = _shallowest(
      files.keys.where((path) => path.split("/").last == _themeFile),
    );
    if (themePath == null) {
      throw const ImportException("There is no theme.json in the archive.");
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(
        decodeUtf8WithoutBom(files[themePath]!.readBytes() ?? Uint8List(0)),
      );
    } on FormatException catch (error) {
      throw ImportException(
        "The theme.json in the archive isn't valid JSON (${error.message}).",
        cause: error,
      );
    }
    final slash = themePath.lastIndexOf("/");
    final folder = slash < 0 ? "" : themePath.substring(0, slash + 1);
    final images = <String, Uint8List>{};
    for (final entry in files.entries) {
      if (!entry.key.startsWith(folder) || entry.key == themePath) continue;
      final name = entry.key.substring(folder.length);
      if (name.contains("/") || !imageExtensions.contains(extensionOf(name))) {
        continue;
      }
      images[name] = entry.value.readBytes() ?? Uint8List(0);
    }
    return _build(_checkTheme(decoded), images);
  }

  /// Whether [theme] has a background or sidepanel image, which an export
  /// stores as a `.theme.zip`.
  static bool hasImages(ThemeModel theme) =>
      theme.backgroundImage != null || theme.sidepanelImage != null;

  /// Writes [theme] as a file.
  ///
  /// With [asZip] and an image on the theme, a `.theme.zip` with `theme.json`
  /// and the image files. Otherwise a `.theme.json` where images are
  /// embedded as `data:` URLs, so the theme stays one file. [readImage]
  /// returns the bytes of an image by the name the theme stores, or `null`
  /// when it is missing; such an image is left out.
  static Future<ThemeExport> export(
    ThemeModel theme, {
    required bool asZip,
    required Future<Uint8List?> Function(String image) readImage,
  }) async {
    final copy = theme.clone();
    final images = <String, Uint8List>{};
    for (final image in {copy.backgroundImage, copy.sidepanelImage}) {
      if (image == null || image.startsWith("data:")) continue;
      final bytes = await readImage(image);
      if (bytes != null) images[image] = bytes;
    }
    // A name that is missing on disk is left out, as Toxen3 does
    if (copy.backgroundImage case final name? when !name.startsWith("data:")) {
      if (!images.containsKey(name)) copy.backgroundImage = null;
    }
    if (copy.sidepanelImage case final name? when !name.startsWith("data:")) {
      if (!images.containsKey(name)) copy.sidepanelImage = null;
    }

    const encoder = JsonEncoder.withIndent("  ");
    if (asZip && images.isNotEmpty) {
      final archive = Archive()
        ..add(ArchiveFile.string(_themeFile, encoder.convert(copy.toJson())));
      for (final entry in images.entries) {
        archive.add(
          ArchiveFile.noCompress(entry.key, entry.value.length, entry.value),
        );
      }
      return ThemeExport(
        fileName: "${_fileStem(theme)}$zipExtension",
        bytes: ZipEncoder().encodeBytes(archive),
        mimeType: "application/zip",
      );
    }

    copy.backgroundImage = _embed(copy.backgroundImage, images);
    copy.sidepanelImage = _embed(copy.sidepanelImage, images);
    return ThemeExport(
      fileName: "${_fileStem(theme)}$jsonExtension",
      bytes: Uint8List.fromList(utf8.encode(encoder.convert(copy.toJson()))),
      mimeType: "application/json",
    );
  }

  static String _fileStem(ThemeModel theme) =>
      theme.name.replaceAll(_illegalNameCharacters, "_");

  static String? _embed(String? image, Map<String, Uint8List> images) {
    final bytes = image == null ? null : images[image];
    if (image == null || bytes == null) return image;
    final mime = switch (extensionOf(image)) {
      ".jpg" || ".jpeg" || ".jfif" => "image/jpeg",
      ".gif" => "image/gif",
      ".webp" => "image/webp",
      _ => "image/png",
    };
    return "data:$mime;base64,${base64Encode(bytes)}";
  }

  /// The decoded JSON as a theme object, or an [ImportException].
  static Map<String, dynamic> _checkTheme(Object? decoded) {
    if (decoded is! Map<String, dynamic>) {
      throw const ImportException(
        "This isn't a theme: the file should hold a JSON object.",
      );
    }
    final name = decoded["name"];
    if (name is! String || name.trim().isEmpty || decoded["styles"] is! Map) {
      throw const ImportException(
        "This isn't a theme: it needs a name and a styles object.",
      );
    }
    return decoded;
  }

  /// Builds the theme and its report; [images] are the files a zip carried.
  static ThemeImport _build(
    Map<String, dynamic> json,
    Map<String, Uint8List> images,
  ) {
    final theme = ThemeModel.fromJson(json);
    final name = theme.name
        .replaceAll(_illegalNameCharacters, "_")
        .replaceAll(RegExp(r"^[.\s]+|[.\s]+$"), "");
    if (name.isEmpty) {
      throw const ImportException("This theme has no usable name.");
    }
    theme.name = name;

    final files = <String, Uint8List>{};
    final missing = <String>[];
    theme.backgroundImage = _takeImage(
      theme.backgroundImage,
      "background",
      images,
      files,
      missing,
    );
    theme.sidepanelImage = _takeImage(
      theme.sidepanelImage,
      "sidepanel",
      images,
      files,
      missing,
    );
    return ThemeImport(
      theme: theme,
      images: files,
      report: ThemeImportReport(
        lostRules: List.unmodifiable(theme.droppedCss),
        missingImages: missing,
      ),
    );
  }

  /// Moves the image [name] of the theme into [files] and returns the name
  /// to store, or `null` when it can't be found (then it is added to
  /// [missing]).
  static String? _takeImage(
    String? name,
    String kind,
    Map<String, Uint8List> available,
    Map<String, Uint8List> files,
    List<String> missing,
  ) {
    if (name == null) return null;
    if (name.startsWith("data:")) {
      final data = _decodeDataUrl(name);
      final extension = data == null ? null : _dataImageExtensions[data.mime];
      if (data == null || extension == null) {
        missing.add(kind);
        return null;
      }
      files["$kind$extension"] = data.bytes;
      return "$kind$extension";
    }
    final fileName = name.replaceAll("\\", "/").split("/").last;
    final bytes = available[fileName];
    if (bytes == null) {
      missing.add(fileName);
      return null;
    }
    files[fileName] = bytes;
    return fileName;
  }

  static ({String mime, Uint8List bytes})? _decodeDataUrl(String url) {
    try {
      final data = UriData.parse(url);
      return (mime: data.mimeType, bytes: data.contentAsBytes());
    } on FormatException {
      return null;
    }
  }

  static String? _shallowest(Iterable<String> paths) {
    String? best;
    for (final path in paths) {
      if (best == null || path.split("/").length < best.split("/").length) {
        best = path;
      }
    }
    return best;
  }
}

/// A theme read from a file, ready for `Themes.save`.
final class ThemeImport {
  /// Creates the result.
  const ThemeImport({
    required this.theme,
    required this.images,
    required this.report,
  });

  /// The theme, with a name that is safe as a folder name and image names
  /// that [images] holds.
  final ThemeModel theme;

  /// The theme's image files by the name [theme] stores.
  final Map<String, Uint8List> images;

  /// What the import couldn't keep.
  final ThemeImportReport report;
}

/// What a theme import lost (`IMP-09`, `docs/PLAN.md` §4.2).
final class ThemeImportReport {
  /// Creates a report.
  const ThemeImportReport({
    required this.lostRules,
    required this.missingImages,
  });

  /// The CSS of the theme's `customCSS` that has no colour field to go to,
  /// one readable line each. Only the `--variable` colours of `:root`
  /// become fields.
  final List<String> lostRules;

  /// Images the theme names that the file didn't hold, or that aren't a
  /// supported image.
  final List<String> missingImages;

  /// Whether anything was lost.
  bool get hasLosses => lostRules.isNotEmpty || missingImages.isNotEmpty;
}

/// A theme written by [ThemePackage.export].
final class ThemeExport {
  /// Creates the result.
  const ThemeExport({
    required this.fileName,
    required this.bytes,
    required this.mimeType,
  });

  /// The suggested file name, `<theme>.theme.zip` or `<theme>.theme.json`.
  final String fileName;

  /// The file's contents.
  final Uint8List bytes;

  /// The MIME type of [bytes].
  final String mimeType;
}
