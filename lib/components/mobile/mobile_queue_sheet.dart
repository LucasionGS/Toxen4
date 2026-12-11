import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_empty_state.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/play_queue.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../images/song_cover.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "mobile_haptics.dart";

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
/// swipe a row away to remove it and tap one to play it. Under them "Then"
/// lists, read-only, the first [thenLimit] songs that play by themselves
/// once the queue runs out (`MusicPlayerController.autoPlayAfterQueue`).
/// Reads the player from `ToxenScope.of(context)`.
class MobileQueueSheet extends StatelessWidget {
  /// Creates the sheet's content, to sit in a modal bottom sheet.
  const MobileQueueSheet({super.key});

  /// The most songs the "Then" section lists.
  static const thenLimit = 20;

  static const _rowHeight = 64.0;

  /// How long the "Undo" toast stays.
  static const undoDuration = Duration(seconds: 6);

  /// Shows [message] with an "Undo" button that puts [removed] back into
  /// [queue] from index [at] on, in order. Only those songs return: songs
  /// queued since stay after them, a song queued again meanwhile keeps its
  /// place, and a song deleted from the library stays out.
  static void _offerUndo(
    PlayQueue queue,
    List<Song> removed,
    int at,
    String message,
  ) {
    Notify.notify(
      message: message,
      expiresIn: undoDuration,
      actions: [
        ToastAction(
          label: "Undo",
          onPressed: () {
            var index = at;
            for (final removedSong in removed) {
              // The library's current object, after a reload or an edit
              final song = SongLibrary.isLoaded
                  ? SongLibrary.getSong(removedSong.uid)
                  : removedSong;
              if (song == null || queue.isQueued(song)) continue;
              queue
                ..enqueue(song)
                ..move(queue.queue.length - 1, index);
              index++;
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final player = ToxenScope.of(context).player;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      // Settles on a height instead of stopping wherever the finger lifted
      snap: true,
      snapSizes: const [0.4, 0.7, 0.95],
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
            Playlists.listenable,
            SongLibrary.listenable,
            Settings.listenableFor([
              SettingKeys.lowPerformanceMode,
              SettingKeys.shuffle,
              SettingKeys.smartShuffle,
              SettingKeys.repeat,
            ]),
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
              footer: _Footer(
                player: player,
                isQueueEmpty: songs.isEmpty,
                animate: animate,
              ),
              itemCount: songs.length,
              onReorderItem: (from, to) {
                MobileHaptics.selection(context);
                player.queue.move(from, to);
              },
              proxyDecorator: (child, index, animation) => Material(
                color: colors.secondaryBg,
                elevation: 6,
                child: child,
              ),
              itemBuilder: (context, index) {
                final song = songs[index];
                return Dismissible(
                  key: ValueKey(song.uid),
                  onDismissed: (_) {
                    final at = player.queue.queue.indexOf(song);
                    player.queue.remove(song);
                    _offerUndo(
                      player.queue,
                      [song],
                      at < 0 ? 0 : at,
                      "Removed from the queue.",
                    );
                  },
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
                  onTap: () {
                    final before = player.queue.queue;
                    player.queue.clear();
                    MobileQueueSheet._offerUndo(
                      player.queue,
                      before,
                      0,
                      "Queue cleared.",
                    );
                  },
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

/// Under the queue: the empty-queue hint, then the "Then" section.
class _Footer extends StatelessWidget {
  const _Footer({
    required this.player,
    required this.isQueueEmpty,
    required this.animate,
  });

  final MusicPlayerController player;
  final bool isQueueEmpty;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final then = player.autoPlayAfterQueue(limit: MobileQueueSheet.thenLimit);
    // Repeat plays the current song again when it ends, so neither the
    // queue nor these songs come up by themselves
    final note = player.repeat
        ? "Repeat is on, so this song plays again when it ends."
        : player.shuffle
        ? player.smartShuffle
              ? "Shuffle is on, so these play in a shuffled order."
              : "Shuffle is on, so a random song plays after the queue."
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isQueueEmpty) const _EmptyQueue(),
        if (then.isNotEmpty || note != null) const _SectionLabel("Then"),
        if (note != null) _Note(note),
        for (final song in then)
          _SongRow(
            key: ValueKey("then-${song.uid}"),
            song: song,
            animate: animate,
            isMuted: true,
          ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Text(
        text,
        style: context.toxenText.body.copyWith(
          color: context.toxenColors.textMuted,
          height: 1.4,
        ),
      ),
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();

  @override
  Widget build(BuildContext context) {
    return const ToxenEmptyState(
      icon: "list",
      title: "Nothing is queued.",
      message:
          "Add songs to the queue from a song's menu and they play next, in "
          "this order.",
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
/// colour and doesn't react to taps; [isMuted] rows ("Then") are dimmed.
class _SongRow extends StatelessWidget {
  const _SongRow({
    super.key,
    required this.song,
    required this.animate,
    this.onTap,
    this.trailing,
    this.isCurrent = false,
    this.isMuted = false,
  });

  final Song song;
  final bool animate;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool isCurrent;
  final bool isMuted;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    final row = ToxenInteractive(
      onTap: onTap,
      enabled: onTap != null,
      canRequestFocus: false,
      semanticsLabel: song.displayName,
      builder: (context, state) => ToxenPressEffect(
        pressed: state.pressed,
        enabled: onTap != null,
        scale: 0.98,
        child: ColoredBox(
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
      ),
    );
    // The sheet is the same colour, so the fade only dims the content
    return isMuted ? Opacity(opacity: 0.6, child: row) : row;
  }
}
