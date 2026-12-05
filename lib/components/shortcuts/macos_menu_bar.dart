import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter/widgets.dart";

import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/toxen_exception.dart";
import "../about/app_version.dart";
import "../import_panel/import_files.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "shortcut_activators.dart";
import "toxen_shortcuts.dart";

/// Shortcuts that stay out of the menu: Cmd+M is the system's Minimize, and
/// the menu would claim it. Bare keys (Space, Esc, F11, media keys) stay out
/// too, see [_menuActivator].
const _noMenuAccelerator = {"KEY-07"};

/// The macOS menu bar (`DSK-08`, `NAV-12`): Toxen, File, Playback, View,
/// Window and Help, built from the same [toxenShortcuts] the keyboard uses,
/// so the menu and the keys run one action.
///
/// On every other platform it returns [child] as it is: `PlatformMenuBar`
/// only exists on macOS, and Linux and Windows keep the in-app menu.
///
/// Mount it inside `ToxenScope`.
class MacosMenuBar extends StatelessWidget {
  /// Creates the menu bar around [child]. [isMac] defaults to the running
  /// platform; tests override it.
  const MacosMenuBar({super.key, required this.child, this.isMac});

  /// The app below.
  final Widget child;

  /// Whether to show the menu bar; null = the running platform is macOS.
  final bool? isMac;

  @override
  Widget build(BuildContext context) {
    final show =
        isMac ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS);
    if (!show) return child;
    return PlatformMenuBar(
      menus: buildMacosMenus(ToxenScope.of(context)),
      child: child,
    );
  }
}

/// The menus for [services], as `PlatformMenuBar` takes them.
@visibleForTesting
List<PlatformMenuItem> buildMacosMenus(ToxenServices services) {
  PlatformMenuItem item(
    String id, {
    String? label,
    MenuSerializableShortcut? keys,
  }) {
    final shortcut = toxenShortcutById(id);
    if (shortcut == null) {
      throw StateError("The shortcut $id isn't in the registry.");
    }
    return PlatformMenuItem(
      label: label ?? shortcut.label,
      shortcut: keys ?? _menuActivator(id, shortcut),
      onSelected: shortcut.isAvailable(services)
          ? () => shortcut.run(services)
          : null,
    );
  }

  PlatformProvidedMenuItem provided(PlatformProvidedMenuItemType type) =>
      PlatformProvidedMenuItem(type: type);

  return [
    PlatformMenu(
      label: "Toxen",
      menus: [
        PlatformMenuItemGroup(
          members: [provided(PlatformProvidedMenuItemType.about)],
        ),
        PlatformMenuItemGroup(members: [item("KEY-09")]),
        PlatformMenuItemGroup(
          members: [provided(PlatformProvidedMenuItemType.servicesSubmenu)],
        ),
        PlatformMenuItemGroup(
          members: [
            provided(PlatformProvidedMenuItemType.hide),
            provided(PlatformProvidedMenuItemType.hideOtherApplications),
            provided(PlatformProvidedMenuItemType.showAllApplications),
          ],
        ),
        PlatformMenuItemGroup(
          members: [provided(PlatformProvidedMenuItemType.quit)],
        ),
      ],
    ),
    PlatformMenu(
      label: "File",
      menus: [
        PlatformMenuItem(
          label: "Import Songs...",
          shortcut: const SingleActivator(LogicalKeyboardKey.keyO, meta: true),
          onSelected: () => unawaited(_importSongs(services)),
        ),
        item("KEY-10"),
      ],
    ),
    PlatformMenu(
      label: "Playback",
      menus: [
        item("KEY-17-play-pause", label: "Play/Pause"),
        item("KEY-17-next"),
        item("KEY-17-previous"),
      ],
    ),
    PlatformMenu(
      label: "View",
      menus: [
        PlatformMenuItemGroup(
          members: [
            item("KEY-05"),
            item("KEY-07"),
            item("KEY-08"),
            item("KEY-01"),
            item("KEY-02"),
          ],
        ),
        PlatformMenuItemGroup(
          members: [
            item(
              "KEY-14",
              keys: const SingleActivator(
                LogicalKeyboardKey.keyF,
                meta: true,
                control: true,
              ),
            ),
            item("KEY-15"),
          ],
        ),
        PlatformMenuItemGroup(members: [item("KEY-11"), item("KEY-12")]),
      ],
    ),
    PlatformMenu(
      label: "Window",
      menus: [
        provided(PlatformProvidedMenuItemType.minimizeWindow),
        provided(PlatformProvidedMenuItemType.zoomWindow),
        provided(PlatformProvidedMenuItemType.arrangeWindowsInFront),
      ],
    ),
    PlatformMenu(
      label: "Help",
      menus: [
        PlatformMenuItem(
          label: "Toxen on GitHub",
          onSelected: () => unawaited(
            services.platform.openExternalUrl(Uri.parse(sourceUrl)),
          ),
        ),
      ],
    ),
  ];
}

/// The accelerator [shortcut] shows in the menu: its first key combination
/// when that has a modifier, `null` otherwise. A bare key in the menu would
/// be taken by AppKit before a focused text field sees it, so Space, Esc,
/// F11 and the media keys stay on the keyboard handler only.
MenuSerializableShortcut? _menuActivator(String id, ToxenShortcut shortcut) {
  if (_noMenuAccelerator.contains(id) || shortcut.activators.isEmpty) {
    return null;
  }
  final activator = shortcut.activators.first;
  if (!(activator.control || activator.meta || activator.alt)) return null;
  return platformActivator(activator, isMac: true);
}

/// File > Import Songs: the import panel's picker, then the same import.
Future<void> _importSongs(ToxenServices services) async {
  try {
    final files = await services.platform.pickFileData(
      kind: PickFileKind.mediaAndPackages,
      allowMultiple: true,
      title: "Choose songs or song packages to import",
    );
    if (files.isEmpty) return;
    await importPickedFiles(services, files);
  } on ToxenException catch (error) {
    Notify.error(error.message);
  }
}
