import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../images/song_cover.dart";
import "../shell/toxen_scope.dart";

/// Opens the queue as a draggable bottom sheet over the Now playing screen.
Future<void> showMobileQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0x00000000),
    barrierColor: const Color(0xB3000000),
    builder: (context) => const MobileQueueSheet(),
  );
}

/// The queue of the mobile layout: the playing song, then the songs queued
/// after it (`QH-03`) with their covers. Drag a row's handle to reorder,
/// swipe a row away to remove it and tap one to play it. Reads the player
/// from `ToxenScope.of(context)`.
class MobileQueueSheet extends StatelessWidget {
  /// Creates the sheet's content, to sit in a modal bottom sheet.
  const MobileQueueSheet({super.key});

  static const _rowHeight = 64.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final player = ToxenScope.of(context).player;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => DecoratedBox(
        decoration: BoxDecoration(
          color: colors.secondaryBg,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(ToxenMetrics.radiusMobileSheet),
          ),
          border: Border(top: BorderSide(color: colors.accentColorDim)),
        ),
        child: ListenableBuilder(
          listenable: Listenable.merge([
            player,
            player.queue,
            Settings.listenableFor([SettingKeys.lowPerformanceMode]),
          ]),
          builder: (context, _) {
            final songs = player.queue.queue;
            final animate = !Settings.get(SettingKeys.lowPerformanceMode);
            return ReorderableListView.builder(
              scrollController: scroll,
              buildDefaultDragHandles: false,
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewPaddingOf(context).bottom + 16,
              ),
              header: _Header(player: player, animate: animate),
              footer: songs.isEmpty ? const _EmptyQueue() : null,
              itemCount: songs.length,
              onReorderItem: player.queue.move,
              proxyDecorator: (child, index, animation) => Material(
                color: colors.secondaryBg,
                elevation: 6,
                child: child,
              ),
              itemBuilder: (context, index) {
                final song = songs[index];
                return Dismissible(
                  key: ValueKey(song.uid),
                  onDismissed: (_) => player.queue.remove(song),
                  background: const _RemoveBackground(isStart: true),
                  secondaryBackground: const _RemoveBackground(isStart: false),
                  child: _SongRow(
                    song: song,
                    animate: animate,
                    onTap: () => player.playSong(song),
                    trailing: ReorderableDragStartListener(
                      index: index,
                      child: const _DragHandle(),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.player, required this.animate});

  final MusicPlayerController player;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText;
    final current = player.current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            decoration: BoxDecoration(
              color: colors.textMuted.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
          child: Row(
            children: [
              Expanded(child: Text("Queue", style: text.h2)),
              if (player.queue.queue.isNotEmpty)
                ToxenInteractive(
                  onTap: player.queue.clear,
                  canRequestFocus: false,
                  semanticsLabel: "Clear queue",
                  builder: (context, state) => Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    child: Text(
                      "Clear",
                      style: text.body.copyWith(
                        color: colors.errorColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (current != null) ...[
          const _SectionLabel("Now playing"),
          _SongRow(song: current, animate: animate, isCurrent: true),
        ],
        const _SectionLabel("Up next"),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Text(
        label.toUpperCase(),
        style: context.toxenText.body.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: context.toxenColors.textMuted,
        ),
      ),
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 8),
      child: Text(
        "Nothing is queued. Add songs to the queue from a song's menu and "
        "they play next, in this order.",
        textAlign: TextAlign.center,
        style: context.toxenText.body.copyWith(
          color: context.toxenColors.textMuted,
          height: 1.4,
        ),
      ),
    );
  }
}

class _RemoveBackground extends StatelessWidget {
  const _RemoveBackground({required this.isStart});

  final bool isStart;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Container(
      color: colors.errorColor.withValues(alpha: 0.3),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      alignment: isStart ? Alignment.centerLeft : Alignment.centerRight,
      child: ToxenIcon("trash", size: 22, color: colors.errorColor),
    );
  }
}

class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: ToxenIcon(
          "grip-vertical",
          size: 20,
          color: context.toxenColors.textMuted,
        ),
      ),
    );
  }
}

/// A row of the queue: the cover, title and artist, and [trailing] (the drag
/// handle) for the queued ones. The playing song's title is in the accent
/// colour and doesn't react to taps.
class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.song,
    required this.animate,
    this.onTap,
    this.trailing,
    this.isCurrent = false,
  });

  final Song song;
  final bool animate;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    return ToxenInteractive(
      onTap: onTap,
      enabled: onTap != null,
      canRequestFocus: false,
      semanticsLabel: song.displayName,
      builder: (context, state) => ColoredBox(
        color: colors.secondaryBg,
        child: SizedBox(
          height: MobileQueueSheet._rowHeight,
          child: Padding(
            padding: const EdgeInsets.only(left: 20, right: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 48,
                  height: 48,
                  child: SongCover(
                    key: ValueKey(song.uid),
                    song: song,
                    borderRadius: ToxenMetrics.radiusSm,
                    animate: animate,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title ?? "Unknown Title",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          color: isCurrent
                              ? colors.accentColor
                              : colors.textPrimary,
                        ),
                      ),
                      Text(
                        song.displayArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.copyWith(
                          fontSize: 12.5,
                          height: 1.2,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
