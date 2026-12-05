import "package:flutter/foundation.dart";
import "package:tray_manager/tray_manager.dart";

import "tray.dart";

/// [Tray] for Linux, Windows and macOS over `tray_manager`'s native API
/// (`DSK-23`, PLAN P-12). On Linux the icon is a StatusNotifierItem on the
/// session bus, shown by any panel that hosts them.
final class DesktopTray implements Tray {
  /// Creates the tray. Nothing native is made until [show].
  DesktopTray();

  /// The icon's image, from the app's assets.
  static const iconAsset = "assets/images/tox128.png";

  // Kept for as long as the icon shows: a collected wrapper removes it. The
  // attached menu stays alive natively; its items are kept to relabel them
  TrayIcon? _icon;
  final _items = <String, MenuItem>{};

  @override
  bool get isAvailable => true;

  @override
  bool show({
    required String tooltip,
    required List<TrayMenuItem> items,
    void Function()? onActivate,
  }) {
    if (_icon != null) return true;
    TrayIcon? icon;
    try {
      icon = TrayIcon.create();
      final menu = Menu.create();
      if (icon == null || menu == null) {
        icon?.dispose();
        debugPrint("The tray icon couldn't be created.");
        return false;
      }
      final image = ImageAsset.fromAsset(iconAsset);
      if (image != null) icon.icon = image;
      icon.setTooltip(tooltip);
      for (final item in items) {
        _add(menu, item);
      }
      icon.setContextMenu(menu);
      icon.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
      if (onActivate != null) {
        icon.addListener((event) {
          if (event is TrayIconClickedEvent) onActivate();
        });
      }
      icon.setVisible(true);
      _icon = icon;
      return true;
    } on Object catch (error) {
      icon?.dispose();
      _items.clear();
      debugPrint("The tray icon couldn't be shown ($error).");
      return false;
    }
  }

  void _add(Menu menu, TrayMenuItem item) {
    final id = item.id;
    if (id == null) {
      menu.addSeparator();
      return;
    }
    final native = MenuItem.createWithLabelAndType(
      item.label ?? "",
      MenuItemType.normal,
    );
    if (native == null) return;
    final onClick = item.onClick;
    if (onClick != null) {
      native.addListener((event) {
        if (event is MenuItemClickedEvent) onClick();
      });
    }
    menu.addItem(native);
    _items[id] = native;
  }

  @override
  void setLabel(String id, String label) => _items[id]?.label = label;

  @override
  void setTooltip(String tooltip) => _icon?.setTooltip(tooltip);

  @override
  void dispose() {
    _icon?.dispose();
    _icon = null;
    _items.clear();
  }
}
