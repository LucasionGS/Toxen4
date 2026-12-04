/// The toasts being shown and the ones waiting for room (`NTF-01`).
///
/// Mantine's `Notifications` shows at most `limit` toasts and holds the rest
/// in a queue until one closes; this is that rule without timers or widgets,
/// so it can be tested on its own. Newest last in both lists.
final class ToastQueue<T> {
  /// Creates a queue that shows up to [limit] items at once.
  ToastQueue({required this.limit}) : assert(limit > 0, "limit must be > 0");

  /// The most items shown at once.
  final int limit;

  final List<T> _shown = [];
  final List<T> _waiting = [];

  /// The items currently shown, oldest first.
  List<T> get shown => List.unmodifiable(_shown);

  /// The items waiting for a free place, oldest first.
  List<T> get waiting => List.unmodifiable(_waiting);

  /// Shows [item], or queues it when [limit] items are shown. Returns whether
  /// it is shown now.
  bool add(T item) {
    if (_shown.length < limit) {
      _shown.add(item);
      return true;
    }
    _waiting.add(item);
    return false;
  }

  /// Removes the items matching [test], shown or waiting, and moves waiting
  /// items into the freed places. Returns the items that became shown.
  List<T> remove(bool Function(T item) test) {
    _shown.removeWhere(test);
    _waiting.removeWhere(test);
    final promoted = <T>[];
    while (_shown.length < limit && _waiting.isNotEmpty) {
      final next = _waiting.removeAt(0);
      _shown.add(next);
      promoted.add(next);
    }
    return promoted;
  }

  /// Replaces the items matching [test] with [change] of them, keeping their
  /// place. Returns whether anything matched.
  bool update(bool Function(T item) test, T Function(T item) change) {
    var matched = false;
    for (final list in [_shown, _waiting]) {
      for (var i = 0; i < list.length; i++) {
        if (!test(list[i])) continue;
        list[i] = change(list[i]);
        matched = true;
      }
    }
    return matched;
  }
}
