import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/storage/song_storage.dart";
import "../images/song_cover.dart";
import "swipe_to_skip.dart";

/// The large rounded cover of the cover mode, with a shadow. Swiping it to the
/// side skips songs ([SwipeToSkip]); the cover changes with a cross-fade
/// unless low performance mode is on. A square that fills the most of its
/// parent it can.
class NowPlayingCover extends StatelessWidget {
  /// Creates the cover of [player]'s song.
  const NowPlayingCover({super.key, required this.player});

  /// The player whose current song is shown and skipped.
  final MusicPlayerController player;

  static const _radius = 20.0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        player,
        Settings.listenableFor([SettingKeys.lowPerformanceMode]),
      ]),
      builder: (context, _) {
        final song = player.current;
        final animate = !Settings.get(SettingKeys.lowPerformanceMode);
        return LayoutBuilder(
          builder: (context, constraints) {
            final side = constraints.biggest.shortestSide;
            return Center(
              child: SwipeToSkip(
                animate: animate,
                onNext: player.playNext,
                onPrevious: player.playPrev,
                child: SizedBox.square(
                  dimension: side,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_radius),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x80000000),
                          blurRadius: 40,
                          offset: Offset(0, 16),
                        ),
                      ],
                    ),
                    child: AnimatedSwitcher(
                      duration: animate ? ToxenMetrics.normal : Duration.zero,
                      child: song == null
                          ? const SizedBox.expand()
                          : SongCover(
                              key: ValueKey(song.uid),
                              song: song,
                              borderRadius: _radius,
                              animate: animate,
                              size: PreviewSize.heroCover,
                            ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// The song's title above its artist, for the cover and lyrics modes.
class NowPlayingHeading extends StatelessWidget {
  /// Creates the heading for [song].
  const NowPlayingHeading({super.key, required this.song});

  /// The playing song, or null for an empty heading.
  final Song? song;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    final song = this.song;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          song == null ? "" : song.title ?? "Unknown Title",
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            height: 1.2,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          song?.displayArtist ?? "",
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.copyWith(fontSize: 16, color: colors.textMuted),
        ),
      ],
    );
  }
}
