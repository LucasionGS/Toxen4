import "package:flutter/foundation.dart";

import "playlist.dart";
import "song.dart";
import "theme/theme_model.dart";
import "theme/themes.dart";

/// The background image the stack shows, in Toxen3's priority order
/// (`BackgroundController.getBackground`, `Playlist.getBackgroundPath`,
/// `BG-02`, `BG-03`, `PL-06`, `THM-08`).
///
/// Pure: the background scene calls [backgroundCandidates] whenever the song,
/// playlist, storyboard overrides or settings change, and the image layer
/// loads them through a [BackgroundSwap].
sealed class BackgroundSource {
  const BackgroundSource();

  /// Identity of the image: two sources with the same key show the same
  /// pixels. Includes the song's `hash`, so a saved song reloads its image
  /// (Toxen3's `?h=<hash>`, `BG-05`).
  String get key;

  @override
  bool operator ==(Object other) =>
      other is BackgroundSource &&
      other.runtimeType == runtimeType &&
      other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => key;
}

/// A file in the song's folder: the song's background, its background for
/// the active playlist, or a storyboard's `background`.
final class SongBackgroundSource extends BackgroundSource {
  /// Creates the source for [relPath] of [song].
  const SongBackgroundSource(this.song, this.relPath);

  /// The song whose folder holds the file.
  final Song song;

  /// Path relative to the song folder.
  final String relPath;

  @override
  String get key => "song:${song.uid}:${song.hash}:$relPath";
}

/// A playlist's own background, a file in the library's
/// `.playlistBackgrounds/` folder.
final class PlaylistBackgroundSource extends BackgroundSource {
  /// Creates the source for [fileName].
  const PlaylistBackgroundSource(this.fileName);

  /// Folder of playlist backgrounds, relative to the library folder.
  static const folder = ".playlistBackgrounds";

  /// File name inside [folder].
  final String fileName;

  /// Path relative to the library folder.
  String get relPath => "$folder/$fileName";

  @override
  String get key => "playlist:$fileName";
}

/// One of the `defaultBackgrounds` setting (`SET-29`): an absolute path on
/// desktop, a server URL on the web.
final class DefaultBackgroundSource extends BackgroundSource {
  /// Creates the source for [location].
  const DefaultBackgroundSource(this.location);

  /// Absolute path or URL.
  final String location;

  /// Whether [location] is a URL rather than a path on disk.
  bool get isUrl =>
      RegExp(r"^(https?|txs?)://", caseSensitive: false).hasMatch(location);

  @override
  String get key => "default:$location";
}

/// The active theme's background image (`THM-08`).
final class ThemeBackgroundSource extends BackgroundSource {
  /// Creates the source for [relPath] of [theme].
  const ThemeBackgroundSource(this.theme, this.relPath);

  /// The theme the image belongs to.
  final ThemeModel theme;

  /// File in the theme's folder, or a `data:` URL.
  final String relPath;

  // The revision makes an image staged or saved under the same file name
  // another source.
  @override
  String get key => "theme:${theme.name}:$relPath:${Themes.imageRevision}";
}

/// The bundled fallback, `assets/images/skull_max.png`.
final class BuiltInBackgroundSource extends BackgroundSource {
  /// Creates the source.
  const BuiltInBackgroundSource();

  /// Asset path of the image.
  static const asset = "assets/images/skull_max.png";

  @override
  String get key => "builtin";
}

/// The backgrounds to try, best first: at most one from the song tier, the
/// default pick, the theme's background and the built-in image, which is
/// always last.
///
/// Song tier, as Toxen3 draws it: the song's background for [playlist]
/// (`paths.background` in its playlist settings, even when the playlist
/// doesn't apply its own) > the playlist's own background when
/// `applyBackground` is on > the [storyboard]'s `background` > the song's
/// `paths.background`. The storyboard value is a file in the song folder,
/// so it needs a [song].
///
/// Defaults: the first of [defaultBackgrounds], or with [shuffleDefaults] the
/// one [stableBackgroundIndex] picks for the song's uid (`"global"` without a
/// song) and [historyIndex]. Blank entries are skipped.
List<BackgroundSource> backgroundCandidates({
  Song? song,
  Playlist? playlist,
  Map<String, Object?>? storyboard,
  List<String> defaultBackgrounds = const [],
  bool shuffleDefaults = false,
  int historyIndex = 0,
  ThemeModel? theme,
}) {
  final candidates = <BackgroundSource>[];
  final songTier = _songTier(song, playlist, storyboard);
  if (songTier != null) candidates.add(songTier);

  final defaults = [
    for (final location in defaultBackgrounds)
      if (location.trim().isNotEmpty) location,
  ];
  if (defaults.isNotEmpty) {
    final index = shuffleDefaults
        ? stableBackgroundIndex(
            song?.uid ?? "global",
            historyIndex,
            defaults.length,
          )
        : 0;
    candidates.add(DefaultBackgroundSource(defaults[index]));
  }

  final themeImage = theme?.backgroundImage;
  if (theme != null && themeImage != null && themeImage.isNotEmpty) {
    candidates.add(ThemeBackgroundSource(theme, themeImage));
  }

  candidates.add(const BuiltInBackgroundSource());
  return candidates;
}

BackgroundSource? _songTier(
  Song? song,
  Playlist? playlist,
  Map<String, Object?>? storyboard,
) {
  if (song != null && playlist != null) {
    final playlistSong = _nonEmpty(
      song.playlistSettingsFor(playlist.id)?.valueAt("paths.background"),
    );
    if (playlistSong != null) return SongBackgroundSource(song, playlistSong);
  }

  if (playlist != null && playlist.applyBackground) {
    final own = _nonEmpty(playlist.background);
    if (own != null) return PlaylistBackgroundSource(own);
  }

  if (song == null) return null;
  final fromStoryboard = _nonEmpty(storyboard?["background"]);
  if (fromStoryboard != null) {
    return SongBackgroundSource(song, fromStoryboard);
  }
  final own = _nonEmpty(song.valueAt("paths.background"));
  return own == null ? null : SongBackgroundSource(song, own);
}

String? _nonEmpty(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// The index of the default background shown for [seed] (a song uid) at
/// [historyIndex] among [count] backgrounds (`BG-03`).
///
/// Toxen3's string hash with its JavaScript number semantics: `hash << 5`
/// works on the 32-bit integer of `hash`, while the subtraction and addition
/// don't wrap. Stable for a song until the history moves.
int stableBackgroundIndex(String seed, int historyIndex, int count) {
  if (count <= 0) return 0;
  var hash = 0;
  for (final unit in seed.codeUnits) {
    hash = (hash.toSigned(32) << 5).toSigned(32) - hash + (unit + historyIndex);
  }
  return hash.abs() % count;
}

/// The dim drawn over the background this frame (`BG-04`, `VIS-12`).
///
/// [baseDim] is `backgroundDim` as a fraction (0.5 for 50). Without
/// [dynamicLighting] the dim is black at [baseDim]. With it, the dim drops by
/// the frame's [dynLight]; once that goes below zero the overlay tints with
/// the visualizer colour at half the overshoot (`Visualizer.tsx:141-149`).
BackgroundDim backgroundDim({
  required double baseDim,
  required double dynLight,
  required bool dynamicLighting,
}) {
  final dynamicDim = baseDim - dynLight;
  if (!dynamicLighting) {
    return BackgroundDim(dynamicDim: dynamicDim, alpha: baseDim);
  }
  return dynamicDim >= 0
      ? BackgroundDim(dynamicDim: dynamicDim, alpha: dynamicDim)
      : BackgroundDim(
          dynamicDim: dynamicDim,
          alpha: -dynamicDim / 2,
          isTinted: true,
        );
}

/// The result of [backgroundDim].
@immutable
final class BackgroundDim {
  /// Creates a result.
  const BackgroundDim({
    required this.dynamicDim,
    required this.alpha,
    this.isTinted = false,
  });

  /// `backgroundDim - dynLight`, which the reactive floating title grows
  /// with (Toxen3's `dynamicDim`).
  final double dynamicDim;

  /// Opacity of the overlay. Canvas clamps it to 0-1 when drawing.
  final double alpha;

  /// Whether the overlay is the visualizer colour instead of black.
  final bool isTinted;

  @override
  bool operator ==(Object other) =>
      other is BackgroundDim &&
      other.dynamicDim == dynamicDim &&
      other.alpha == alpha &&
      other.isTinted == isTinted;

  @override
  int get hashCode => Object.hash(dynamicDim, alpha, isTinted);
}

/// Which background image is shown and which one is loading: Toxen3's
/// preload-then-swap (`Visualizer.tsx:460`, `BG-05`).
///
/// The shown image stays until the next one has loaded, so a song change
/// never flashes an empty background. A candidate that fails to load is
/// skipped for the next one ([backgroundCandidates] ends with the built-in
/// image). A load the candidates have moved past is dropped.
final class BackgroundSwap {
  List<BackgroundSource> _candidates = const [];
  final Set<BackgroundSource> _failed = {};
  int _index = 0;
  BackgroundSource? _shown;
  BackgroundSource? _loading;

  /// The source on screen, or null before the first load finished.
  BackgroundSource? get shown => _shown;

  /// The source being loaded, or null.
  BackgroundSource? get loading => _loading;

  /// Takes the current [candidates] and returns the source to load now, or
  /// null when the shown image already is the best one or nothing changed.
  BackgroundSource? request(List<BackgroundSource> candidates) {
    if (listEquals(candidates, _candidates)) return null;
    _candidates = List.unmodifiable(candidates);
    _failed.clear();
    _index = 0;
    return _advance();
  }

  /// Reports that [source] has loaded. Returns whether to show it, which is
  /// false when the candidates moved on while it loaded.
  bool loaded(BackgroundSource source) {
    if (source != _loading) return false;
    _shown = source;
    _loading = null;
    return true;
  }

  /// Reports that [source] couldn't be loaded. Returns the next source to
  /// load, or null when the shown image stays.
  BackgroundSource? failed(BackgroundSource source) {
    if (source != _loading) return null;
    _failed.add(source);
    _index++;
    return _advance();
  }

  BackgroundSource? _advance() {
    while (_index < _candidates.length) {
      final candidate = _candidates[_index];
      if (candidate == _shown) {
        _loading = null;
        return null;
      }
      if (!_failed.contains(candidate)) return _loading = candidate;
      _index++;
    }
    _loading = null;
    return null;
  }
}
