import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/toxen_layout_scope.dart";
import "../../toxen/platform/toxen_platform.dart";

/// One sidepanel section (Toxen3 `SidepanelSection`, design §2.1).
///
/// Extension point: a new section is a [SidepanelSection] in
/// `sidepanelSections` (`sidepanel_sections.dart`); its widget reads
/// services from `ToxenScope.of(context)`.
///
/// The panel gives the section its full content area and a
/// `PrimaryScrollController` that remembers the scroll offset per section
/// and drives drag-to-scroll. The section builds one vertical scroll view
/// without its own controller (a `CustomScrollView` with a
/// `SliverSectionHeader` and its content padded by [contentPadding]), so
/// the sticky header spans the panel width as in Toxen3.
@immutable
final class SidepanelSection {
  /// Padding around a section's content on desktop (`Sidepanel.scss:682`).
  static const contentPadding = EdgeInsets.all(24);

  /// Padding around a section's content in the mobile layout (§1.6).
  static const mobileContentPadding = EdgeInsets.all(16);

  /// [mobileContentPadding] in the mobile layout, [contentPadding] otherwise.
  static EdgeInsets paddingOf(BuildContext context) =>
      ToxenLayoutScope.isMobileOf(context)
      ? mobileContentPadding
      : contentPadding;

  /// Creates a section.
  const SidepanelSection({
    required this.id,
    required this.builder,
    this.title,
    this.icon,
    this.separatorBefore = false,
    this.isAvailable = _always,
    this.mobileTab = false,
    this.visibleWhen,
    this.iconBuilder,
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

  /// Shows the section only while the value is true; null = always shown.
  /// Friends uses it to appear only while signed in. Consumers rebuild on
  /// [sidepanelVisibility] (`sidepanel_sections.dart`).
  final ValueListenable<bool>? visibleWhen;

  /// Wraps the strip icon, e.g. to draw a badge over it; null = the plain
  /// icon. Called with the icon widget (Toxen3's `FriendsIconBadge`).
  final Widget Function(BuildContext context, Widget icon)? iconBuilder;

  /// Builds the section content. Mounted fresh on every switch.
  final WidgetBuilder builder;

  /// Whether the section is shown now (see [visibleWhen]).
  bool get isVisible => visibleWhen?.value ?? true;

  /// Whether the section has a strip entry.
  bool get isHidden => title == null;

  static bool _always(ToxenPlatform platform) => true;
}
