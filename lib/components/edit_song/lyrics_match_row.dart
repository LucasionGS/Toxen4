import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/integrations/lyrics/lyrics_match.dart";
import "../music_controls/time_format.dart";

/// One found track in the lyrics finder: title, artist and album, length
/// (with the difference to the song's length when it is over
/// [differenceThreshold]) and a Synced, Plain or Instrumental badge.
class LyricsMatchRow extends StatelessWidget {
  /// Creates a row for [match], compared with a song of [songDuration].
  const LyricsMatchRow({
    super.key,
    required this.match,
    required this.songDuration,
    required this.isSelected,
    required this.onTap,
  });

  /// Differences in length above this are shown next to the length.
  static const differenceThreshold = Duration(seconds: 2);

  /// The track.
  final LyricsMatch match;

  /// Length of the song being edited; null = not measured yet.
  final Duration? songDuration;

  /// Whether this is the row whose lyrics are previewed.
  final bool isSelected;

  /// Called when the row is chosen.
  final VoidCallback onTap;

  /// "+12 s" or "-5 s": how much longer or shorter [match] is than the
  /// song, or null when the difference isn't over [differenceThreshold] or a
  /// length is unknown.
  String? differenceLabel() {
    final own = match.duration;
    final difference = match.differenceTo(songDuration);
    if (own == null || songDuration == null || difference == null) return null;
    if (difference <= differenceThreshold) return null;
    final seconds = (own - songDuration!).inMilliseconds / 1000;
    final rounded = seconds.round();
    return "${rounded > 0 ? "+" : "-"}${rounded.abs()} s";
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText;
    final details = [
      if (match.artistName.isNotEmpty) match.artistName,
      if (match.albumName != null) match.albumName!,
    ].join(" - ");
    final length = match.duration;
    final difference = differenceLabel();
    return ToxenInteractive(
      onTap: onTap,
      semanticsLabel: "${match.trackName}, $details",
      semanticsSelected: isSelected,
      builder: (context, state) => DecoratedBox(
        decoration: BoxDecoration(
          color: isSelected
              ? colors.accentColorDim
              : state.isHot
              ? colors.surfaceBgHover
              : colors.surfaceBg,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
          border: Border.all(
            color: isSelected ? colors.accentColor : colors.borderPrimary,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      match.trackName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.songTitle,
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.songArtist,
                      ),
                    if (length != null)
                      Text.rich(
                        TextSpan(
                          text: formatTimestamp(length),
                          children: [
                            if (difference != null)
                              TextSpan(
                                text: " ($difference)",
                                style: TextStyle(color: colors.warningColor),
                              ),
                          ],
                        ),
                        style: text.help,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _badge(colors),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(ToxenColors colors) {
    if (match.hasSynced) {
      return ToxenBadge("Synced", color: colors.successColor);
    }
    if (match.isPlainOnly) {
      return ToxenBadge("Plain", color: colors.warningColor);
    }
    if (match.isInstrumental) {
      return ToxenBadge("Instrumental", color: colors.infoColor);
    }
    return ToxenBadge("No lyrics", color: colors.textMuted);
  }
}
