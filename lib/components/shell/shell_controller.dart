import "package:flutter/foundation.dart";

import "../../toxen/interaction_mode.dart";

/// UI state of the app shell: interaction mode, sidepanel and idle (Toxen3
/// `Toxen` statics, `Sidepanel` state, `app.tsx` inactivity timer).
///
/// Instance controller in `ToxenServices`. Shortcuts, the app bar, the
/// background and the mobile shell all drive the panel through this, never
/// through widget state. Section ids are `SidepanelSectionId` names.
class ShellController extends ChangeNotifier {
  InteractionMode _mode = InteractionMode.player;
  bool _isPanelOpen = false; // closed at start (NAV-02)
  String _section = "songPanel";

  /// Whether the UI is idle (3 s without pointer movement, `NAV-15`).
  /// Separate so idle changes don't rebuild the whole shell.
  final isIdle = ValueNotifier<bool>(false);

  /// Ticks when a "show the playing track" or "focus search" request is
  /// made, for the song panel to act on (`KEY-01`, `KEY-02`).
  final requests = ValueNotifier<ShellRequest?>(null);

  InteractionMode get mode => _mode;
  bool get isPanelOpen => _isPanelOpen;

  /// Id of the section shown in the panel.
  String get section => _section;

  /// Opens [section] (opening the panel). Refused with an error toast in
  /// the theme editor mode (`NTF-03` preset), as Toxen3 `Sidepanel.tsx`.
  void openSection(String section) {
    // TODO(builder): P5 Shell. Mode check; mobile "tap active closes".
    _section = section;
    _isPanelOpen = true;
    notifyListeners();
  }

  /// Opens or closes the panel (Esc, `KEY-05`).
  void togglePanel() {
    _isPanelOpen = !_isPanelOpen;
    notifyListeners();
  }

  /// Closes the panel.
  void closePanel() {
    if (!_isPanelOpen) return;
    _isPanelOpen = false;
    notifyListeners();
  }

  /// Switches mode (`NAV-10`). Returns false when another editor is open.
  bool setMode(InteractionMode mode) {
    // TODO(builder): P5 Shell. Port `ToxenApp.setMode` rules.
    _mode = mode;
    notifyListeners();
    return true;
  }

  /// Marks pointer activity, resetting the idle timer.
  void markActive() {
    // TODO(builder): P5 Shell. 1 s timer, counter 3 (`app.tsx:186-211`).
    isIdle.value = false;
  }

  /// Asks the song panel to do [request].
  void request(ShellRequest request) {
    requests.value = null;
    requests.value = request;
  }

  @override
  void dispose() {
    isIdle.dispose();
    requests.dispose();
    super.dispose();
  }
}

/// One-off requests to a section.
enum ShellRequest {
  /// Focus the song search with its text selected (`KEY-01`).
  focusSearch,

  /// Scroll the song list to the playing song (`KEY-02`, `LIB-23`).
  showPlayingSong,
}
