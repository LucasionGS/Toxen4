import "package:flutter/foundation.dart";

/// A [Listenable] that a static manager notifies when its state changes.
///
/// Static managers can't extend [ChangeNotifier], so each one keeps a private
/// `ChangeSignal` and exposes it as `static Listenable get listenable`.
/// Widgets rebuild with `ListenableBuilder(listenable: SongLibrary.listenable)`.
final class ChangeSignal extends ChangeNotifier {
  /// Tells every listener that the owner's state changed.
  void notify() => notifyListeners();
}
