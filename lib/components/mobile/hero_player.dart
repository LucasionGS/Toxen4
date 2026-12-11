import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/kit/toxen_segmented.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_motion_scope.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../music_controls/sleep_timer_choices.dart";
import "../shell/shell_controller.dart";
import "../shell/toxen_scope.dart";
import "../song_panel/song_action_sheet.dart";
import "../song_panel/song_menu_actions.dart";
import "fold_posture.dart";
import "mobile_haptics.dart";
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
///
/// A swipe follows the finger, down from the top bar or the cover and up
/// from the mini player ([HeroPlayerPull]), and settles open or closed on
/// release by how far it went or how fast. Under reduced motion it neither
/// follows nor slides: the release decides and the player jumps.
class HeroPlayer extends StatefulWidget {
  /// Creates the player.
  const HeroPlayer({super.key, required this.isOpen, required this.onClose});

  /// Whether the player is up.
  final bool isOpen;

  /// Called when the chevron is tapped or the screen is swiped down.
  final VoidCallback onClose;

  /// Pixels per second a swipe needs to open or close whatever the distance.
  static const flingVelocity = 400.0;

  /// Share of the screen a slow swipe must travel to open or close.
  static const settleDistance = 1 / 3;

  @override
  State<HeroPlayer> createState() => _HeroPlayerState();
}

/// The link between the mini player's swipe up and the [HeroPlayer] of the
/// same shell, so the player rises under the finger. One per shell, found
/// with [HeroPlayerPull.of]; the hero attaches itself while it is built.
class HeroPlayerPull {
  HeroPlayerPull._();

  static final _instances = Expando<HeroPlayerPull>("HeroPlayerPull");

  /// The pull of [shell], created on first use.
  static HeroPlayerPull of(ShellController shell) =>
      _instances[shell] ??= HeroPlayerPull._();

  _HeroPlayerState? _player;

  /// Whether a [HeroPlayer] is there to follow the drag.
  bool get isAttached => _player != null;

  /// Starts a drag of the closed player.
  void start() => _player?._dragStart();

  /// Moves the player by [dy] pixels of the drag (negative = up).
  void update(double dy) => _player?._dragUpdate(dy);

  /// Ends the drag at [velocity] pixels per second (negative = up) and
  /// returns whether the player should open. When it should, the caller
  /// opens it (`onOpen`); otherwise it falls back down on its own.
  bool end(double velocity) => _player?._dragEnd(velocity) ?? false;
}

class _HeroPlayerState extends State<HeroPlayer>
    with SingleTickerProviderStateMixin {
  // 1 = open. Linear, so a drag follows the finger; the settle animations
  // take the curve
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: ToxenMetrics.panelClose,
    value: widget.isOpen ? 1 : 0,
  );
  late final Animation<Offset> _offset = _slide.drive(
    Tween(begin: const Offset(0, 1), end: Offset.zero),
  );

  HeroPlayerPull? _pull;
  bool _isDragging = false;
  double _dragStartValue = 0;
  // Where the drag would put the player, also tracked under reduced motion
  // when the player doesn't move
  double _dragValue = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shell = context
        .getInheritedWidgetOfExactType<ToxenScope>()
        ?.services
        .shell;
    final pull = shell == null ? null : HeroPlayerPull.of(shell);
    if (identical(pull, _pull)) return;
    _detach();
    _pull = pull?.._player = this;
  }

  @override
  void didUpdateWidget(HeroPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen == oldWidget.isOpen) return;
    _isDragging = false;
    _settle(widget.isOpen);
  }

  @override
  void dispose() {
    _detach();
    _slide.dispose();
    super.dispose();
  }

  void _detach() {
    if (identical(_pull?._player, this)) _pull!._player = null;
    _pull = null;
  }

  bool get _isReduced => ToxenMotionScope.reducedOf(context);

  void _settle(bool open) {
    if (_isReduced) {
      _slide.value = open ? 1 : 0;
    } else if (open) {
      _slide.animateTo(1, curve: ToxenMetrics.spring);
    } else {
      _slide.animateBack(0, curve: ToxenMetrics.spring);
    }
  }

  void _dragStart() {
    _slide.stop();
    _isDragging = true;
    _dragStartValue = _slide.value;
    _dragValue = _slide.value;
  }

  void _dragUpdate(double dy) {
    if (!_isDragging) return;
    final height = context.size?.height ?? 0;
    if (height <= 0) return;
    _dragValue = (_dragValue - dy / height).clamp(0.0, 1.0);
    if (!_isReduced) _slide.value = _dragValue;
  }

  // Settles the drag and returns whether the player ends up open. When that
  // differs from `isOpen` the caller tells the owner; should the owner not
  // follow, the player goes back to where `isOpen` says.
  bool _dragEnd(double velocity) {
    if (!_isDragging) return widget.isOpen;
    _isDragging = false;
    final bool open;
    if (velocity > HeroPlayer.flingVelocity) {
      open = false;
    } else if (velocity < -HeroPlayer.flingVelocity) {
      open = true;
    } else {
      final moved = (_dragValue - _dragStartValue).abs();
      final wasOpen = _dragStartValue >= 0.5;
      open = moved > HeroPlayer.settleDistance ? !wasOpen : wasOpen;
    }
    _settle(open);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isDragging && open != widget.isOpen) {
        _settle(widget.isOpen);
      }
    });
    return open;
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

/// Drags the [HeroPlayer] above it down with the finger and calls [onClose]
/// when the release settles it closed (see [HeroPlayer]); outside a hero
/// player only a downward fling closes. Only vertical drags are claimed, so
/// the seek bar and horizontal swipes under it keep working.
class SwipeDownToClose extends StatelessWidget {
  /// Wraps [child].
  const SwipeDownToClose({
    super.key,
    required this.onClose,
    required this.child,
  });

  /// Pixels per second a downward swipe needs to close.
  static const velocity = HeroPlayer.flingVelocity;

  /// Called by the swipe.
  final VoidCallback onClose;

  /// The area that listens.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    _HeroPlayerState? hero() =>
        context.findAncestorStateOfType<_HeroPlayerState>();
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) => hero()?._dragStart(),
      onVerticalDragUpdate: (details) => hero()?._dragUpdate(details.delta.dy),
      onVerticalDragEnd: (details) {
        final speed = details.primaryVelocity ?? 0;
        final player = hero();
        final isOpen = player == null
            ? speed <= velocity
            : player._dragEnd(speed);
        if (!isOpen) onClose();
      },
      onVerticalDragCancel: () => hero()?._dragEnd(0),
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
                onChanged: (mode) {
                  MobileHaptics.selection(context);
                  mode.save();
                },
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
            const SizedBox(width: 8),
            const _SleepTimerButton(),
            _SongMenuButton(onClose: onClose),
          ],
        ),
        if (mode == NowPlayingMode.visualizer) const _PlaylistPill(),
      ],
    );
  }
}

/// The sleep timer button of the top bar: opens the sheet of choices and
/// turns accent-coloured while a timer runs.
class _SleepTimerButton extends StatelessWidget {
  const _SleepTimerButton();

  @override
  Widget build(BuildContext context) {
    final timer = ToxenScope.of(context).sleepTimer;
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) => _RoundButton(
        icon: "moon",
        label: "Sleep timer",
        isOn: timer.isActive,
        onTap: () => showSleepTimerSheet(context, timer),
      ),
    );
  }
}

/// A 48 px round glyph button of the top bar; [isOn] draws the glyph in the
/// accent colour.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isOn = false,
  });

  static const _size = 48.0;

  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool isOn;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenInteractive(
      onTap: onTap,
      canRequestFocus: false,
      semanticsLabel: label,
      builder: (context, state) => ToxenPressEffect(
        pressed: state.pressed,
        borderRadius: BorderRadius.circular(_size / 2),
        child: Container(
          width: _size,
          height: _size,
          decoration: BoxDecoration(
            color: colors.shadowHeavy,
            shape: BoxShape.circle,
            border: Border.all(color: colors.borderSecondary),
          ),
          child: Center(
            child: ToxenIcon(
              icon,
              size: 22,
              color: isOn ? colors.accentColor : colors.textSecondary,
            ),
          ),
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

/// The large title over the artist in the visualizer mode, in the order of
/// `NowPlayingHeading`, shadowed so it reads over a bright visualizer.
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
        Text(
          song == null ? "" : song.title ?? "Unknown Title",
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.copyWith(
            fontSize: 29,
            fontWeight: FontWeight.w700,
            height: 1.15,
            letterSpacing: -0.4,
            shadows: ToxenTextStyles.overMedia,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            song?.displayArtist ?? "",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.copyWith(
              fontSize: 15,
              color: colors.textMuted,
              shadows: ToxenTextStyles.overMedia,
            ),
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
          builder: (context, state) => ToxenPressEffect(
            pressed: state.pressed,
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusPill),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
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
      ),
    );
  }
}
