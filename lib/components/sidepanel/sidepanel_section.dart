import "package:material_ui/material_ui.dart";

import "../../toxen/platform/toxen_platform.dart";

/// One sidepanel section (Toxen3 `SidepanelSection`, design §2.1).
///
/// Extension point: a new section is a [SidepanelSection] in
/// `sidepanelSections` (`sidepanel_sections.dart`); its widget reads
/// services from `ToxenScope.of(context)`.
@immutable
final class SidepanelSection {
  /// Creates a section.
  const SidepanelSection({
    required this.id,
    required this.builder,
    this.title,
    this.icon,
    this.separatorBefore = false,
    this.isAvailable = _always,
    this.mobileTab = false,
  });

  /// Id stored by `ShellController.section` (Toxen3 ids: `songPanel`…).
  final String id;

  /// Strip label; null = hidden section (Edit Song, Theme Editor).
  final String? title;

  /// Tabler icon name for `ToxenIcon` (`"music"`); null for hidden ones.
  final String? icon;

  /// Draws the 1 px separator above it in the strip (before Settings).
  final bool separatorBefore;

  /// Whether it's enabled here; disabled sections show at 0.4 opacity
  /// (desktop) or tagged "Desktop only" (mobile More sheet).
  final bool Function(ToxenPlatform platform) isAvailable;

  /// Whether it's one of the mobile tab bar's primary tabs (Music,
  /// Playlist, Effects); the rest go in the More sheet.
  final bool mobileTab;

  /// Builds the section content. Mounted fresh on every switch.
  final WidgetBuilder builder;

  /// Whether the section has a strip entry.
  bool get isHidden => title == null;

  static bool _always(ToxenPlatform platform) => true;
}
