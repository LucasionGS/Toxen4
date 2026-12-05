import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../shell/toxen_scope.dart";

/// The Friends strip icon with the number of online friends on it (Toxen3
/// `FriendsIconBadge`; `FRN-05`). Reads the presences of the shared socket.
class FriendsIconBadge extends StatefulWidget {
  /// Creates the badge over [child], the strip's icon.
  const FriendsIconBadge({super.key, required this.child});

  /// The icon to draw the badge on.
  final Widget child;

  @override
  State<FriendsIconBadge> createState() => _FriendsIconBadgeState();
}

class _FriendsIconBadgeState extends State<FriendsIconBadge> {
  final _subscriptions = <StreamSubscription<Object?>>[];
  var _online = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cancel();
    final socket = ToxenScope.of(context).server.socket;
    int count() => socket.presences.where((p) => p.online).length;
    _online = count();
    void update(Object? _) {
      final next = count();
      if (next != _online && mounted) setState(() => _online = next);
    }

    _subscriptions
      ..add(socket.presenceChanged.listen(update))
      ..add(socket.presencesReplaced.listen(update));
  }

  void _cancel() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_online <= 0) return widget.child;
    final colors = context.toxenColors;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned(
          top: -6,
          right: -8,
          child: IgnorePointer(
            child: Container(
              constraints: const BoxConstraints(minWidth: 16),
              height: 16,
              padding: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: colors.accentColor,
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Text(
                _online > 99 ? "99+" : "$_online",
                style: TextStyle(
                  color: colors.textInverse,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
