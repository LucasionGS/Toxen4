import "editor_document.dart";
import "editor_event.dart";

/// Which events are selected. It is a value: change it by making a new one
/// and passing it to `EditorState.select`.
final class EditorSelection {
  /// Creates a selection of [ids]. [primary] must be in [ids] when set.
  const EditorSelection({this.ids = const {}, this.primary});

  /// Nothing selected.
  static const none = EditorSelection();

  /// The selected events.
  final Set<EventId> ids;

  /// The event the inspector shows, which is the one clicked last. It is null
  /// when nothing is selected, and also after a marquee selection until one
  /// event is clicked.
  final EventId? primary;

  /// Whether nothing is selected.
  bool get isEmpty => ids.isEmpty;

  /// How many events are selected.
  int get length => ids.length;

  /// Whether [id] is selected.
  bool contains(EventId id) => ids.contains(id);

  /// Only [id], made primary (a plain click).
  static EditorSelection only(EventId id) =>
      EditorSelection(ids: {id}, primary: id);

  /// This selection with [id] added or taken out (Shift or Ctrl click). An
  /// added id becomes primary. When the primary is taken out, the primary
  /// becomes null.
  EditorSelection toggle(EventId id) {
    if (ids.contains(id)) {
      return EditorSelection(
        ids: {...ids}..remove(id),
        primary: primary == id ? null : primary,
      );
    }
    return EditorSelection(ids: {...ids, id}, primary: id);
  }

  /// This selection with [more] added (a marquee with Shift held).
  EditorSelection union(Iterable<EventId> more) =>
      EditorSelection(ids: {...ids, ...more}, primary: primary);

  /// This selection without the ids [document] no longer has.
  EditorSelection retainIn(EditorDocument document) {
    final kept = {
      for (final id in ids)
        if (document.byId(id) != null) id,
    };
    if (kept.length == ids.length) return this;
    return EditorSelection(
      ids: kept,
      primary: kept.contains(primary) ? primary : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is EditorSelection &&
      other.primary == primary &&
      other.ids.length == ids.length &&
      other.ids.containsAll(ids);

  @override
  int get hashCode => Object.hash(primary, Object.hashAllUnordered(ids));
}
