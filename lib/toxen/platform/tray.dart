/// The system tray icon on desktop (`DSK-23`, PLAN P-12).
///
/// `DesktopTray` (`tray_manager`) on Linux, Windows and macOS; [NoTray]
/// elsewhere. Exposed as `ToxenPlatform.tray`. Callers check [isAvailable],
/// never the platform name.
abstract interface class Tray {
  /// Whether a tray icon exists on this platform.
  bool get isAvailable;

  /// Shows the icon with [tooltip] and a context menu of [items].
  /// [onActivate] runs when the icon itself is clicked, where the platform
  /// reports that (Windows and macOS; Linux panels only open the menu).
  ///
  /// Returns whether the icon was created. A desktop without a tray host
  /// still gets `true` on Linux: the icon waits on D-Bus for one. Calling it
  /// again while shown does nothing.
  bool show({
    required String tooltip,
    required List<TrayMenuItem> items,
    void Function()? onActivate,
  });

  /// Changes the label of the menu item [id].
  void setLabel(String id, String label);

  /// Changes the text shown when hovering the icon.
  void setTooltip(String tooltip);

  /// Removes the icon.
  void dispose();
}

/// An entry of the tray menu: a labelled item, or a separator.
final class TrayMenuItem {
  /// Creates an item named [id] that runs [onClick].
  const TrayMenuItem(String this.id, String this.label, this.onClick);

  /// Creates a separator line.
  const TrayMenuItem.separator() : id = null, label = null, onClick = null;

  /// Name for [Tray.setLabel], or `null` for a separator.
  final String? id;

  /// Text of the item, or `null` for a separator.
  final String? label;

  /// Runs when the item is clicked.
  final void Function()? onClick;

  /// Whether this is a separator.
  bool get isSeparator => id == null;
}

/// [Tray] for mobile and web: there is no tray.
final class NoTray implements Tray {
  /// Creates the no-op tray.
  const NoTray();

  @override
  bool get isAvailable => false;

  @override
  bool show({
    required String tooltip,
    required List<TrayMenuItem> items,
    void Function()? onActivate,
  }) => false;

  @override
  void setLabel(String id, String label) {}

  @override
  void setTooltip(String tooltip) {}

  @override
  void dispose() {}
}
