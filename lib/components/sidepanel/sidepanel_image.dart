import "dart:typed_data";

import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

import "../../toxen/settings.dart";
import "../../toxen/theme/theme_model.dart";
import "../../toxen/theme/themes.dart";
import "../shell/toxen_scope.dart";

/// The sidepanel image, cover-fitted under 80 % black: the user's
/// `sidepanelBackground` setting, or else the active theme's sidepanel
/// image, as in Toxen3. Shown by the desktop panel and the mobile panel
/// overlay, under their content.
class SidepanelImage extends StatefulWidget {
  /// Creates the image layer. It reads the platform from `ToxenScope`.
  const SidepanelImage({super.key});

  @override
  State<SidepanelImage> createState() => _SidepanelImageState();
}

class _SidepanelImageState extends State<SidepanelImage> {
  static const _veil = Color(0xCC000000);

  // What [_bytes] was read from: the user's path, or the theme name, image
  // path and revision
  Object? _source;
  Future<Uint8List?>? _bytes;

  // Each source falls back to the next while it can't be read, so a setting
  // synced from another device whose file isn't here shows the theme's
  Future<Uint8List?>? _bytesOf(String? userPath, ThemeModel? theme) {
    final themePath = theme?.sidepanelImage;
    final source = (
      userPath,
      theme?.name,
      themePath,
      themePath == null ? 0 : Themes.imageRevision,
    );
    if (userPath == null && (theme == null || themePath == null)) {
      _source = null;
      _bytes = null;
      return null;
    }
    if (source == _source) return _bytes;
    _source = source;
    final platform = ToxenScope.of(context).platform;
    _bytes = () async {
      if (userPath != null) {
        try {
          final bytes = await platform
              .openFolder(p.dirname(userPath), readOnly: true)
              .readBytes(p.basename(userPath));
          if (bytes != null) return bytes;
        } catch (error) {
          debugPrint("[Sidepanel] Can't read the background: $error");
        }
      }
      if (theme == null || themePath == null) return null;
      return Themes.readImage(theme, themePath);
    }();
    return _bytes;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        Themes.listenable,
        Settings.listenableFor(const [SettingKeys.sidepanelBackground]),
      ]),
      builder: (context, _) {
        final userPath = Settings.get(SettingKeys.sidepanelBackground);
        final bytes = _bytesOf(
          userPath == null || userPath.isEmpty ? null : userPath,
          Themes.active,
        );
        if (bytes == null) return const SizedBox.shrink();
        return FutureBuilder<Uint8List?>(
          future: bytes,
          builder: (context, snapshot) {
            final data = snapshot.data;
            if (data == null) return const SizedBox.shrink();
            return DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: const BoxDecoration(color: _veil),
              child: Image.memory(
                data,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            );
          },
        );
      },
    );
  }
}
