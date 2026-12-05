import "dart:typed_data";

import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/playlists.dart";
import "../../toxen/song_library.dart";
import "../shell/toxen_scope.dart";

/// A playlist's background image, read from `.playlistBackgrounds/` of the
/// library (`PL-06`). Draws nothing while it loads or when the file is gone.
///
/// Files are read once per name; a new upload gets a new name, so a cached
/// image is never stale.
class PlaylistBackgroundView extends StatefulWidget {
  /// Shows the image [fileName], the `background` of a playlist (a name in
  /// `.playlistBackgrounds/`, or an absolute path in older files).
  const PlaylistBackgroundView({
    super.key,
    required this.fileName,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  /// The `background` of the playlist.
  final String fileName;

  /// How the image fills its box.
  final BoxFit fit;

  /// Decodes the image no wider than this many pixels, to keep thumbnails
  /// small in memory.
  final int? cacheWidth;

  @override
  State<PlaylistBackgroundView> createState() => _PlaylistBackgroundViewState();
}

class _PlaylistBackgroundViewState extends State<PlaylistBackgroundView> {
  static final _cache = <String, Future<Uint8List?>>{};

  Future<Uint8List?>? _bytes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bytes ??= _load();
  }

  @override
  void didUpdateWidget(PlaylistBackgroundView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileName != widget.fileName) _bytes = _load();
  }

  Future<Uint8List?> _load() {
    final platform = ToxenScope.of(context).platform;
    final name = widget.fileName;
    final library = SongLibrary.storage?.libraryPath ?? "";
    final key = p.isAbsolute(name) ? name : "$library|$name";
    final cached = _cache[key];
    if (cached != null) return cached;
    final future = _read(platform, name);
    _cache[key] = future;
    // A failed read isn't kept, so the next build tries again
    future.then((bytes) {
      if (bytes == null) _cache.remove(key);
    });
    return future;
  }

  static Future<Uint8List?> _read(ToxenPlatform platform, String name) {
    return Playlists.readBackground(
      name,
      library: Playlists.libraryFolder,
      openFolder: (path) => platform.openFolder(path, readOnly: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return const SizedBox.shrink();
        return Image.memory(
          bytes,
          fit: widget.fit,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: widget.cacheWidth,
          gaplessPlayback: true,
          errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
        );
      },
    );
  }
}
