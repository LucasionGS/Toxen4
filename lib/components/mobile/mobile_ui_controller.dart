import "package:flutter/foundation.dart";

import "../shell/shell_controller.dart";

/// UI state of the mobile layout that `ShellController` doesn't hold: the
/// hero player and the More sheet, plus the Android back order (B-16).
///
/// One per [ShellController], found with [MobileUiController.of], so the
/// mobile shell, the parity screens and the tests share it without a field
/// in `ToxenServices`.
class MobileUiController extends ChangeNotifier {
  /// Creates a controller that closes the panel of [shell] on back.
  @visibleForTesting
  MobileUiController(this._shell) {
    _shell.addListener(_onShellChanged);
  }

  static final _instances = Expando<MobileUiController>("MobileUiController");

  /// The controller of [shell], created on first use.
  static MobileUiController of(ShellController shell) =>
      _instances[shell] ??= MobileUiController(shell);

  final ShellController _shell;
  bool _isHeroOpen = false;
  bool _isSheetOpen = false;
  String? _settingsPage;
  VoidCallback? _panelBack;

  /// Whether the hero (now playing) player is open.
  bool get isHeroOpen => _isHeroOpen;

  /// Whether the More sheet is open.
  bool get isSheetOpen => _isSheetOpen;

  /// Id of the settings category page open in the Settings panel, or null
  /// while it shows the category list. Always null with the panel closed or
  /// on another section, so a reopened Settings starts at the list.
  String? get settingsPage => _settingsPage;

  /// Whether Android back has something to close: the hero player, the More
  /// sheet, a settings page, the panel's own page or the panel. When false
  /// back leaves the app.
  bool get hasBackTarget =>
      _isHeroOpen || _isSheetOpen || _panelBack != null || _shell.isPanelOpen;

  /// Lets the open panel keep a page of its own (the playlist page): back
  /// calls [onBack] before it closes the panel. Pass the same [onBack] to
  /// [clearPanelBack] when the page closes.
  void setPanelBack(VoidCallback onBack) {
    if (_panelBack == onBack) return;
    _panelBack = onBack;
    notifyListeners();
  }

  /// Removes [onBack] if it is the registered panel back handler.
  void clearPanelBack(VoidCallback onBack) {
    if (_panelBack != onBack) return;
    _panelBack = null;
    notifyListeners();
  }

  /// Opens the settings category page [id] (a `SettingsTab.id`), opening the
  /// Settings panel first when it isn't open.
  void openSettingsPage(String id) {
    // Asking again would repeat the "currently editing" refusal
    if (!_shell.isPanelOpen || _shell.section != "settings") {
      _shell.openSection("settings");
    }
    // Refused outside the player mode: the panel shows another section
    if (_shell.section != "settings" || _settingsPage == id) return;
    _settingsPage = id;
    notifyListeners();
  }

  /// Goes back from a settings page to the category list.
  void closeSettingsPage() {
    if (_settingsPage == null) return;
    _settingsPage = null;
    notifyListeners();
  }

  /// Opens the hero player over the open panel and closes the sheet. The
  /// panel stays open underneath, so closing the hero (or back) returns to
  /// the list it was opened from.
  void openHero() {
    _isSheetOpen = false;
    _isHeroOpen = true;
    notifyListeners();
  }

  /// Closes the hero player.
  void closeHero() {
    if (!_isHeroOpen) return;
    _isHeroOpen = false;
    notifyListeners();
  }

  /// Opens the More sheet.
  void openSheet() {
    if (_isSheetOpen) return;
    _isSheetOpen = true;
    notifyListeners();
  }

  /// Closes the More sheet.
  void closeSheet() {
    if (!_isSheetOpen) return;
    _isSheetOpen = false;
    notifyListeners();
  }

  /// Opens or closes the More sheet (the "More" tab).
  void toggleSheet() => _isSheetOpen ? closeSheet() : openSheet();

  /// Opens the panel on [section] and closes the sheet and the hero player.
  /// Opening the section that is already open closes the panel (the tab
  /// bar, `MobileNavBar.tsx`).
  void selectSection(String section) {
    _isSheetOpen = false;
    _isHeroOpen = false;
    _shell.openSection(section, closeIfActive: true);
    notifyListeners();
  }

  /// Handles Android back: closes the hero player, else the More sheet, else
  /// a settings page, else the panel's page, else the panel. Returns false
  /// when none was open, and the app should be left (B-16).
  bool handleBack() {
    if (_isHeroOpen) {
      closeHero();
    } else if (_isSheetOpen) {
      closeSheet();
    } else if (_settingsPage != null) {
      closeSettingsPage();
    } else if (_panelBack != null) {
      _panelBack!();
    } else if (_shell.isPanelOpen) {
      _shell.closePanel();
    } else {
      return false;
    }
    return true;
  }

  // A settings page only exists while the Settings panel is open
  void _onShellChanged() {
    if (_settingsPage == null) return;
    if (_shell.isPanelOpen && _shell.section == "settings") return;
    _settingsPage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _shell.removeListener(_onShellChanged);
    super.dispose();
  }
}
