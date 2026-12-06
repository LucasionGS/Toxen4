import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_segmented.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../shell/toxen_scope.dart";
import "../song_panel/song_action_sheet.dart";
import "../song_panel/song_menu_actions.dart";
import "fold_posture.dart";
import "mobile_queue_sheet.dart";
import "now_playing_backdrop.dart";
import "now_playing_controls.dart";
import "now_playing_cover.dart";
import "now_playing_lyrics.dart";
import "now_playing_mode.dart";

/// The full-screen Now playing screen (Toxen3 `MobilePlayer.tsx`, design
/// §4.36; MOB-05) in three modes, picked with the segmented control at the top
/// and remembered in the `nowPlayingMode` setting ([NowPlayingMode]):
///
/// - Cover: the song's large cover over its blurred self, the title, the seek
///   bar, the controls and a Queue button.
/// - Visualizer: the live background and the visualizer behind the title and
///   the controls, as before.
/// - Lyrics: the song's subtitles as a scrolling, highlighted list.
///
/// Slides up from the bottom when [isOpen] turns true, and builds its content
/// only while it is on screen, so the seek bar reports its rectangle to the
/// Progress Bar visualizer style only then. [onClose] is the chevron, and a
/// swipe down on the top bar or the cover. Fills its parent.
class HeroPlayer extends StatefulWidget {
  /// Creates the player.
  const HeroPlayer({super.key, required this.isOpen, required this.onClose});

  /// Whether the player is up.
  final bool isOpen;

  /// Called when the chevron is tapped or the screen is swiped down.
  final VoidCallback onClose;

  @override
  State<HeroPlayer> createState() => _HeroPlayerState();
}

class _HeroPlayerState extends State<HeroPlayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: ToxenMetrics.panelClose,
    value: widget.isOpen ? 1 : 0,
  );
  late final Animation<Offset> _offset = Tween(
    begin: const Offset(0, 1),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _slide, curve: ToxenMetrics.spring));

  @override
  void didUpdateWidget(HeroPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen == oldWidget.isOpen) return;
    widget.isOpen ? _slide.forward() : _slide.reverse();
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _slide,
      builder: (context, child) {
        if (_slide.isDismissed) return const SizedBox.shrink();
        return IgnorePointer(
          ignoring: !widget.isOpen,
          child: SlideTransition(position: _offset, child: child),
        );
      },
      child: NowPlayingView(onClose: widget.onClose),
    );
  }
}

/// The dark gradient over the background: `rgba(0,0,0,.35)` at the top,
/// `.05` at 30 %, `.55` at 62 % and `.88` at the bottom (design §4.36).
///
/// Painted as thin solid strips: a gradient with translucent stops came out
/// with seams on the Impeller GL backend under Mesa.
class _Scrim extends StatelessWidget {
  const _Scrim();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand(child: CustomPaint(painter: _ScrimPainter()));
  }
}

class _ScrimPainter extends CustomPainter {
  const _ScrimPainter();

  // Position down the screen (0-1) and opacity of each stop
  static const _stops = [(0.0, 0.35), (0.3, 0.05), (0.62, 0.55), (1.0, 0.88)];
  static const _strip = 4.0;

  static double _opacityAt(double t) {
    for (var i = 1; i < _stops.length; i++) {
      final (end, endOpacity) = _stops[i];
      if (t > end) continue;
      final (start, startOpacity) = _stops[i - 1];
      return startOpacity +
          (endOpacity - startOpacity) * (t - start) / (end - start);
    }
    return _stops.last.$2;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var top = 0.0; top < size.height; top += _strip) {
      final middle = (top + _strip / 2).clamp(0.0, size.height);
      paint.color = Color.fromRGBO(0, 0, 0, _opacityAt(middle / size.height));
      canvas.drawRect(
        Rect.fromLTWH(0, top, size.width, _strip.clamp(0, size.height - top)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ScrimPainter oldDelegate) => false;
}

/// What the Now playing screen shows, without the slide: the backdrop of
/// the mode, the top bar and the mode's body. [HeroPlayer] wraps it in the
/// modal; the two-pane tablet layout embeds it as a pane (`NowPlayingPane`).
///
/// Upright it is a column: the mode's area (cover, open background or
/// lyrics) over the title, the seek bar and the controls. Wider than
/// [landscapeAspect] (a phone on its side, a wide pane) the area moves left
/// and the top bar, title and controls stack on the right, so the short
/// height doesn't have to hold both.
///
/// A horizontal fold of the device ([FoldPosture], tabletop) goes before all
/// of these: the area takes the half above the fold and the top bar, title and
/// controls the half below it, so nothing sits on the fold.
///
/// [onClose] null embeds it: no close button and no swipe down. Insets come
/// from `MediaQuery.viewPaddingOf`, so the caller removes the sides that
/// don't touch the screen edge.
class NowPlayingView extends StatelessWidget {
  /// Creates the view.
  const NowPlayingView({super.key, this.onClose});

  /// Width to height ratio from which the view lays out side by side.
  static const landscapeAspect = 1.2;

  /// Height from which a landscape visualizer docks its controls at the
  /// bottom (a tablet, an unfolded phone) and leaves the screen above to the
  /// visualizer. A phone on its side is shorter and keeps the side column.
  static const dockedMinHeight = 500.0;

  /// Closes the modal; null when the view is embedded.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.viewPaddingOf(context);
    final player = ToxenScope.of(context).player;
    return ListenableBuilder(
      listenable: Listenable.merge([
        player,
        Settings.listenableFor([SettingKeys.nowPlayingMode]),
      ]),
      builder: (context, _) {
        final mode = NowPlayingMode.saved;
        return Stack(
          fit: StackFit.expand,
          children: [
            // The visualizer mode shows the live background through a scrim;
            // the others cover it with the blurred cover
            if (mode == NowPlayingMode.visualizer)
              const _Scrim()
            else
              NowPlayingBackdrop(song: player.current),
            LayoutBuilder(
              builder: (context, constraints) {
                final fold = _tabletopFold(context, constraints.maxHeight);
                if (fold != null) {
                  return _buildTabletop(player, mode, safe, fold);
                }
                final isLandscape =
                    constraints.maxWidth >
                    constraints.maxHeight * landscapeAspect;
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    16 + safe.left,
                    10 + safe.top,
                    16 + safe.right,
                    (isLandscape ? 12 : 24) + safe.bottom,
                  ),
                  child: !isLandscape
                      ? _buildPortrait(player, mode)
                      : mode == NowPlayingMode.visualizer &&
                            constraints.maxHeight >= dockedMinHeight
                      ? _buildDocked(player, mode)
                      : _buildLandscape(player, mode),
                );
              },
            ),
          ],
        );
      },
    );
  }

  // The horizontal fold in the view's own coordinates, or null when the view
  // is laid out without one. The view starts at the top of the area the shell
  // localizes the features to (the modal fills it, the pane starts at its
  // top), so the fold's `top` is the view's. A fold that doesn't leave room on
  // both sides inside the view is left out.
  static Rect? _tabletopFold(BuildContext context, double height) {
    final fold = FoldPosture.of(context).horizontal;
    if (fold == null) return null;
    if (fold.top < FoldPosture.minHalf ||
        height - fold.bottom < FoldPosture.minHalf) {
      return null;
    }
    return fold;
  }

  // The mode's area: the cover, the open background or the lyrics
  Widget _modeArea(MusicPlayerController player, NowPlayingMode mode) {
    return switch (mode) {
      NowPlayingMode.cover => _closable(
        Padding(
          padding: const EdgeInsets.all(4),
          child: NowPlayingCover(player: player),
        ),
      ),
      NowPlayingMode.visualizer => _closable(const SizedBox.expand()),
      NowPlayingMode.lyrics => const NowPlayingLyrics(),
    };
  }

  /// A half-folded device lying on a table: the area above the fold, the top
  /// bar, title and controls below it, and the fold itself empty.
  Widget _buildTabletop(
    MusicPlayerController player,
    NowPlayingMode mode,
    EdgeInsets safe,
    Rect fold,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: fold.top,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16 + safe.left,
              10 + safe.top,
              16 + safe.right,
              8,
            ),
            child: _modeArea(player, mode),
          ),
        ),
        SizedBox(height: fold.height),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16 + safe.left,
              8,
              16 + safe.right,
              12 + safe.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _closable(
                  _Top(onClose: onClose, mode: mode, hasQueueButton: true),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                            child: mode == NowPlayingMode.visualizer
                                ? _VisualizerHeading(song: player.current)
                                : NowPlayingHeading(song: player.current),
                          ),
                          const NowPlayingTransport(),
                          const NowPlayingVolume(),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPortrait(MusicPlayerController player, NowPlayingMode mode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _closable(_Top(onClose: onClose, mode: mode)),
        Expanded(
          child: switch (mode) {
            NowPlayingMode.cover => _CoverBody(
              player: player,
              onClose: onClose,
            ),
            NowPlayingMode.visualizer => _VisualizerBody(
              player: player,
              onClose: onClose,
            ),
            NowPlayingMode.lyrics => _LyricsBody(player: player),
          },
        ),
      ],
    );
  }

  Widget _buildLandscape(MusicPlayerController player, NowPlayingMode mode) {
    final area = _modeArea(player, mode);
    return LayoutBuilder(
      builder: (context, constraints) {
        // The controls keep a comfortable width; the area takes the rest
        final side = (constraints.maxWidth * 0.48).clamp(320.0, 460.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: area),
            const SizedBox(width: 24),
            SizedBox(
              width: side,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _closable(
                    _Top(onClose: onClose, mode: mode, hasQueueButton: true),
                  ),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
                              child: mode == NowPlayingMode.visualizer
                                  ? _VisualizerHeading(song: player.current)
                                  : NowPlayingHeading(song: player.current),
                            ),
                            const NowPlayingTransport(),
                            const NowPlayingVolume(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// The visualizer on a large landscape screen: the top bar at the top
  /// right, the song and the controls along the bottom, as the desktop
  /// player has them, and the visualizer free in between.
  Widget _buildDocked(MusicPlayerController player, NowPlayingMode mode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.topRight,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: _closable(
              _Top(onClose: onClose, mode: mode, hasQueueButton: true),
            ),
          ),
        ),
        Expanded(child: _closable(const SizedBox.expand())),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: _VisualizerHeading(song: player.current),
        ),
        const NowPlayingTransport(controlsMaxWidth: 520),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: const NowPlayingVolume(),
          ),
        ),
      ],
    );
  }

  // A swipe down closes the modal; the embedded view has nothing to close
  Widget _closable(Widget child) {
    final onClose = this.onClose;
    if (onClose == null) return child;
    return SwipeDownToClose(onClose: onClose, child: child);
  }
}

/// Calls [onClose] when [child] is flung downwards. Only vertical drags are
/// claimed, so the seek bar and horizontal swipes under it keep working.
class SwipeDownToClose extends StatelessWidget {
  /// Wraps [child].
  const SwipeDownToClose({
    super.key,
    required this.onClose,
    required this.child,
  });

  /// Pixels per second a downward swipe needs to close.
  static const velocity = 400.0;

  /// Called by the swipe.
  final VoidCallback onClose;

  /// The area that listens.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) > velocity) onClose();
      },
      child: child,
    );
  }
}

/// The close button (modal only), the mode control, the Queue button in
/// landscape ([hasQueueButton]) and the song menu (⋮), then the playlist
/// pill in the visualizer mode.
class _Top extends StatelessWidget {
  const _Top({
    required this.onClose,
    required this.mode,
    this.hasQueueButton = false,
  });

  final VoidCallback? onClose;
  final NowPlayingMode mode;
  final bool hasQueueButton;

  @override
  Widget build(BuildContext context) {
    final onClose = this.onClose;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (onClose != null) ...[
              _RoundButton(
                icon: "chevron-down",
                label: "Close the player",
                onTap: onClose,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: ToxenSegmented<NowPlayingMode>(
                expand: true,
                minSegmentHeight: 48,
                value: mode,
                onChanged: (mode) => mode.save(),
                segments: const [
                  ToxenSegment(value: NowPlayingMode.cover, label: "Cover"),
                  ToxenSegment(
                    value: NowPlayingMode.visualizer,
                    label: "Visualizer",
                  ),
                  ToxenSegment(value: NowPlayingMode.lyrics, label: "Lyrics"),
                ],
              ),
            ),
            if (hasQueueButton) ...[
              const SizedBox(width: 8),
              _RoundButton(
                icon: "list",
                label: "Queue",
                onTap: () => showMobileQueueSheet(context),
              ),
            ],
            _SongMenuButton(onClose: onClose),
          ],
        ),
        if (mode == NowPlayingMode.visualizer) const _PlaylistPill(),
      ],
    );
  }
}

/// A 48 px round glyph button of the top bar.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  static const _size = 48.0;

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenInteractive(
      onTap: onTap,
      canRequestFocus: false,
      semanticsLabel: label,
      builder: (context, state) => Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(
          color: colors.shadowHeavy,
          shape: BoxShape.circle,
          border: Border.all(color: colors.borderSecondary),
        ),
        child: Center(
          child: ToxenIcon(icon, size: 22, color: colors.textSecondary),
        ),
      ),
    );
  }
}

/// ⋮: the playing song's menu as an action sheet, the one a long press
/// opens in the song list. "Edit info" opens its panel, which the modal
/// would cover, so the modal closes first.
class _SongMenuButton extends StatelessWidget {
  const _SongMenuButton({required this.onClose});

  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final song = ToxenScope.of(context).player.current;
    if (song == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: _RoundButton(
        icon: "dots-vertical",
        label: "Song actions",
        onTap: () => showSongActionSheet(
          context,
          song,
          onSelected: (action) {
            if (action == SongMenuAction.editInfo) onClose?.call();
          },
        ),
      ),
    );
  }
}

/// The artist over the large title of the visualizer mode.
class _VisualizerHeading extends StatelessWidget {
  const _VisualizerHeading({required this.song});

  final Song? song;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    final song = this.song;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            song?.displayArtist ?? "",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.copyWith(fontSize: 15, color: colors.textMuted),
          ),
        ),
        Text(
          song == null ? "" : song.title ?? "Unknown Title",
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.copyWith(
            fontSize: 29,
            fontWeight: FontWeight.w700,
            height: 1.15,
            letterSpacing: -0.4,
          ),
        ),
      ],
    );
  }
}

/// The name of the active playlist, under the mode control.
class _PlaylistPill extends StatelessWidget {
  const _PlaylistPill();

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: Playlists.listenable,
      builder: (context, _) {
        final playlist = Playlists.active;
        if (playlist == null) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: colors.shadowHeavy,
              borderRadius: BorderRadius.circular(ToxenMetrics.radiusPill),
              border: Border.all(
                color: colors.accentColor.withValues(alpha: 0.22),
              ),
            ),
            child: Text(
              playlist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.toxenText.body.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The cover mode: the cover, the title, the controls and the Queue button.
class _CoverBody extends StatelessWidget {
  const _CoverBody({required this.player, required this.onClose});

  final MusicPlayerController player;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SwipeDownToClose(
            onClose: onClose ?? () {},
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
              child: NowPlayingCover(player: player),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
          child: NowPlayingHeading(song: player.current),
        ),
        const NowPlayingTransport(),
        const NowPlayingVolume(),
        const _QueueButton(),
      ],
    );
  }
}

/// The visualizer mode: the live background shows above the title, the seek
/// bar, the controls and the volume (on the forced mobile layout of a
/// desktop). Swiping down on the open background closes.
class _VisualizerBody extends StatelessWidget {
  const _VisualizerBody({required this.player, required this.onClose});

  final MusicPlayerController player;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SwipeDownToClose(
            onClose: onClose ?? () {},
            child: const SizedBox.expand(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: _VisualizerHeading(song: player.current),
        ),
        const NowPlayingTransport(),
        const NowPlayingVolume(),
        const _QueueButton(),
      ],
    );
  }
}

/// The lyrics mode: the title, the lyrics, then the seek bar and the controls.
class _LyricsBody extends StatelessWidget {
  const _LyricsBody({required this.player});

  final MusicPlayerController player;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: NowPlayingHeading(song: player.current),
        ),
        const Expanded(child: NowPlayingLyrics()),
        const NowPlayingTransport(),
        const NowPlayingVolume(),
        const _QueueButton(),
      ],
    );
  }
}

/// Opens the queue sheet; 48 px tall.
class _QueueButton extends StatelessWidget {
  const _QueueButton();

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Center(
        child: ToxenInteractive(
          onTap: () => showMobileQueueSheet(context),
          canRequestFocus: false,
          semanticsLabel: "Queue",
          builder: (context, state) => Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: colors.shadowHeavy,
              borderRadius: BorderRadius.circular(ToxenMetrics.radiusPill),
              border: Border.all(color: colors.borderSecondary),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ToxenIcon("list", size: 20, color: colors.textSecondary),
                const SizedBox(width: 8),
                Text(
                  "Queue",
                  style: context.toxenText.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
