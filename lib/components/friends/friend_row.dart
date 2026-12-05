import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/server/friends.dart";

/// Colour of the online dot and the now playing note (`#3ba55c`).
const _onlineColor = Color(0xFF3BA55C);

/// Colour of the offline dot (`#72767d`).
const _offlineColor = Color(0xFF72767D);

/// The first letter of [name] in capitals, `?` for none.
String avatarLetter(String name) =>
    name.isEmpty ? "?" : name.substring(0, 1).toUpperCase();

/// What a friend's activity line says: their song, "Online" or "Offline".
String activityText(FriendPresence? presence) {
  final nowPlaying = presence?.nowPlaying;
  if (nowPlaying != null) {
    final text = [
      nowPlaying.artist,
      nowPlaying.title,
    ].whereType<String>().where((part) => part.isNotEmpty).join(" — ");
    return text.isEmpty ? "Listening to music" : text;
  }
  return (presence?.online ?? false) ? "Online" : "Offline";
}

/// One person in the Friends panel: avatar, name, an activity line and the
/// row's action buttons (`.friend-item`).
class FriendRow extends StatefulWidget {
  /// Creates a row. [presence] adds the status dot and the activity line;
  /// without it (a pending request) [subtitle] is shown instead.
  const FriendRow({
    super.key,
    required this.name,
    required this.actions,
    this.presence,
    this.showStatus = false,
    this.subtitle,
  });

  /// The person's name.
  final String name;

  /// The latest presence, `null` when unknown.
  final FriendPresence? presence;

  /// Whether to draw the status dot and the presence activity line.
  final bool showStatus;

  /// The line under the name when [showStatus] is false (the e-mail of a
  /// request).
  final String? subtitle;

  /// The buttons on the right.
  final List<Widget> actions;

  @override
  State<FriendRow> createState() => _FriendRowState();
}

class _FriendRowState extends State<FriendRow> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final presence = widget.presence;
    final isPlaying = widget.showStatus && presence?.nowPlaying != null;
    final activity = widget.showStatus
        ? activityText(presence)
        : (widget.subtitle ?? "");
    final secondary = TextStyle(color: colors.textSecondary, fontSize: 13.5);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: ToxenMetrics.fast,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _hovered ? const Color(0x0FFFFFFF) : const Color(0x00FFFFFF),
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        ),
        child: Row(
          children: [
            _Avatar(
              letter: avatarLetter(widget.name),
              isOnline: widget.showStatus ? (presence?.online ?? false) : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Row(
                    children: [
                      if (isPlaying) ...[
                        const ToxenIcon("music", size: 11, color: _onlineColor),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          activity,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: secondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            ...widget.actions,
          ],
        ),
      ),
    );
  }
}

/// The 36 px round avatar with the status dot (`.avatar`).
class _Avatar extends StatelessWidget {
  const _Avatar({required this.letter, required this.isOnline});

  final String letter;

  /// `null` = no status dot.
  final bool? isOnline;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final online = isOnline;
    return SizedBox(
      width: 36,
      height: 36,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.accentColor,
              shape: BoxShape.circle,
            ),
            child: Text(
              letter,
              style: TextStyle(
                color: colors.textInverse,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (online != null)
            Positioned(
              right: 1,
              bottom: 1,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: online ? _onlineColor : _offlineColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.primaryBg, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small icon button of a friend row (accept, decline, remove).
class FriendAction extends StatelessWidget {
  /// Creates the button.
  const FriendAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.danger = false,
  });

  /// Tabler icon name.
  final String icon;

  /// Tooltip text.
  final String tooltip;

  /// Called on a tap.
  final VoidCallback onPressed;

  /// Whether it is drawn in the error colour.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return ToxenIconButton(
      icon: icon,
      tooltip: tooltip,
      onPressed: onPressed,
      size: 28,
      iconSize: 14,
      danger: danger,
      subtle: true,
    );
  }
}
