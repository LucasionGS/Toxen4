import "package:material_ui/material_ui.dart";

import "../../toxen/song.dart";
import "../../toxen/storage/song_storage.dart";
import "../shell/toxen_scope.dart";
import "../song_panel/song_thumbnail.dart";
import "thumbnail_cache.dart";

/// A song's square cover: its background image, centre-cropped to fill the
/// box, with rounded corners. Used by the song grid, the mini player and the
/// mobile player. A song without a background shows the accent tint.
///
/// The picture is the [PreviewSize.cover] thumbnail from [ThumbnailCache]:
/// a 384x384 centre crop decoded with a target size, so decoding stays off
/// the full-size image, and kept on disk as a small JPEG, so a cloud song
/// downloads its background at most once.
class SongCover extends StatelessWidget {
  /// Draws [song]'s cover, filling its parent.
  const SongCover({
    super.key,
    required this.song,
    this.borderRadius = 10,
    this.animate = true,
  });

  /// The song whose background is shown.
  final Song song;

  /// Corner radius in logical pixels.
  final double borderRadius;

  /// Whether the loading shimmer moves (off in low performance mode).
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final image = ThumbnailCache.of(ToxenScope.of(context).platform.appData)
        .thumbnail(song, size: PreviewSize.cover);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SongThumbnail(image: image, animate: animate),
    );
  }
}
