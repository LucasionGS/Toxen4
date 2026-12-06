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
  static EditorSelection only(EventId id) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// This selection with [id] added or taken out (Shift or Ctrl click). An
  /// added id becomes primary. When the primary is taken out, the primary
  /// becomes null.
  EditorSelection toggle(EventId id) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// This selection with [more] added (a marquee with Shift held).
  EditorSelection union(Iterable<EventId> more) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// This selection without the ids [document] no longer has.
  EditorSelection retainIn(EditorDocument document) {
    // TODO(builder)
    throw UnimplementedError();
  }

  @override
  bool operator ==(Object other) {
    // TODO(builder): set equality on ids plus primary
    throw UnimplementedError();
  }

  @override
  int get hashCode {
    // TODO(builder)
    throw UnimplementedError();
  }
}
