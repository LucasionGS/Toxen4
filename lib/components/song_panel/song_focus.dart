import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_interactive.dart";

/// Asks a focused song row or tile to open its context menu.
class OpenSongMenuIntent extends Intent {
  /// Creates the intent.
  const OpenSongMenuIntent();
}

/// The focus node of a song row or tile, so the traversal policy can tell the
/// songs of a list from the controls around it.
class SongItemFocusNode extends FocusNode {
  /// Creates a node for a song item.
  SongItemFocusNode({super.debugLabel});
}

/// Keyboard order for the song panel. The arrow keys move between rows and
/// tiles (the default directional traversal), so Tab and Shift+Tab only need
/// one stop in the list: they enter at the first song on screen and leave it
/// to the next control, instead of walking every row.
///
/// Wrap the whole panel in a `FocusTraversalGroup` with this policy.
class SongListTraversalPolicy extends ReadingOrderTraversalPolicy {
  /// Creates the policy.
  SongListTraversalPolicy({super.requestFocusCallback});

  // Only songs on screen are a way into the list, so Tab never scrolls the
  // list back to rows far above the view.
  @override
  Iterable<FocusNode> sortDescendants(
    Iterable<FocusNode> descendants,
    FocusNode currentNode,
  ) {
    final sorted = super.sortDescendants(descendants, currentNode);
    final viewports = <ScrollableState, Rect?>{};
    return sorted.where((node) {
      if (node is! SongItemFocusNode || node == currentNode) return true;
      final context = node.context;
      if (context == null) return false;
      final scrollable = Scrollable.maybeOf(context);
      if (scrollable == null) return true;
      final viewport = viewports.putIfAbsent(scrollable, () {
        final box = scrollable.context.findRenderObject();
        return box is RenderBox && box.hasSize
            ? box.localToGlobal(Offset.zero) & box.size
            : null;
      });
      return viewport == null || viewport.overlaps(node.rect);
    });
  }

  @override
  bool next(FocusNode currentNode) =>
      _leaveList(currentNode, forward: true) ?? super.next(currentNode);

  @override
  bool previous(FocusNode currentNode) =>
      _leaveList(currentNode, forward: false) ?? super.previous(currentNode);

  /// Moves focus from a song item to the nearest control that isn't one, in
  /// the direction of travel (wrapping round); null when [current] isn't a
  /// song item.
  bool? _leaveList(FocusNode current, {required bool forward}) {
    if (current is! SongItemFocusNode) return null;
    final scope = current.nearestScope;
    if (scope == null) return null;
    final sorted = sortDescendants(
      scope.traversalDescendants,
      current,
    ).toList();
    final index = sorted.indexOf(current);
    if (index < 0) return null;
    final ahead = forward
        ? [...sorted.skip(index + 1), ...sorted.take(index)]
        : [
            ...sorted.take(index).toList().reversed,
            ...sorted.skip(index + 1).toList().reversed,
          ];
    for (final node in ahead) {
      if (node is SongItemFocusNode) continue;
      requestFocusCallback(node);
      return true;
    }
    return false;
  }
}

/// What a song row or tile is on the keyboard and to a pointer: focusable
/// (Enter and Space tap it), a context menu on the Menu key or Shift+F10 as
/// well as a right click, and press and focus state for [builder].
class SongFocusable extends StatefulWidget {
  /// Creates the wrapper around what [builder] returns.
  const SongFocusable({
    super.key,
    required this.builder,
    required this.onTap,
    required this.onMenu,
    this.onLongPress,
    this.semanticsLabel,
    this.semanticsSelected,
  });

  /// Builds the item from the current pointer and keyboard state.
  final Widget Function(BuildContext context, ToxenInteraction state) builder;

  /// Called on a tap, Enter and Space.
  final VoidCallback onTap;

  /// Called with the global position the menu should open at: the pointer on
  /// a right click, the item itself on a key.
  final ValueChanged<Offset> onMenu;

  /// Called on a long press (touch).
  final VoidCallback? onLongPress;

  /// Accessible label of the item.
  final String? semanticsLabel;

  /// Whether the item is the current song, for accessibility.
  final bool? semanticsSelected;

  @override
  State<SongFocusable> createState() => _SongFocusableState();
}

class _SongFocusableState extends State<SongFocusable> {
  static const _menuKeys = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.contextMenu): OpenSongMenuIntent(),
    SingleActivator(LogicalKeyboardKey.f10, shift: true): OpenSongMenuIntent(),
  };

  final _node = SongItemFocusNode(debugLabel: "song");

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  void _openMenuAtItem() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    widget.onMenu(box.localToGlobal(Offset(24, box.size.height / 2)));
  }

  void _onSecondaryTapDown(TapDownDetails details) =>
      widget.onMenu(details.globalPosition);

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: _menuKeys,
      child: Actions(
        actions: {
          OpenSongMenuIntent: CallbackAction<OpenSongMenuIntent>(
            onInvoke: (_) {
              _openMenuAtItem();
              return null;
            },
          ),
        },
        child: ToxenInteractive(
          focusNode: _node,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onSecondaryTapDown: _onSecondaryTapDown,
          semanticsLabel: widget.semanticsLabel,
          semanticsSelected: widget.semanticsSelected,
          builder: widget.builder,
        ),
      ),
    );
  }
}
