/// Android back inside the storyboard editor. The editor screen owns one
/// `PopScope` and asks these handlers first, newest first. Only when none
/// of them used the press does it close the editor.
///
/// One `PopScope` decides, because Flutter calls every `PopScope` of the
/// route on one back press: a second scope in a layout couldn't tell that
/// the screen's scope is closing the editor at the same time.
class EditorBackHandlers {
  final List<bool Function()> _handlers = [];

  /// Adds [handler], which returns true when it used the back press (the
  /// phone layout hides its inspector sheet).
  void add(bool Function() handler) => _handlers.add(handler);

  /// Removes [handler].
  void remove(bool Function() handler) => _handlers.remove(handler);

  /// Offers the back press to the handlers, newest first. Returns true when
  /// one of them used it.
  bool handle() {
    for (final handler in _handlers.reversed.toList()) {
      if (handler()) return true;
    }
    return false;
  }
}
