import "package:material_ui/material_ui.dart";

import "../../toxen/server/account.dart";

import "../about/about_section.dart";
import "../admin/admin_access_listenable.dart";
import "../admin/admin_section.dart";
import "../changes/changes_panel.dart";
import "../edit_song/edit_song_panel.dart";
import "../effects_panel/effects_panel.dart";
import "../friends/friends_icon_badge.dart";
import "../friends/friends_panel.dart";
import "../friends/signed_in_listenable.dart";
import "../import_panel/import_section.dart";
import "../playlist_panel/playlist_panel.dart";
import "../settings_panel/settings_panel.dart";
import "../song_panel/song_panel.dart";
import "../subtitle_editor/subtitle_panel.dart";
import "../theme_editor/theme_editor_panel.dart";
import "sidepanel_section.dart";

/// Every sidepanel section in Toxen3's strip order (`ToxenApp.tsx:811-962`,
/// design §2.1), hidden ones last. Friends (Phase 7) sits after Settings and shows only
/// while signed in, then Admin for accounts with the admin role.
///
/// Extension point: add a section here; nothing else lists them.
final List<SidepanelSection> sidepanelSections = [
  SidepanelSection(
    id: "songPanel",
    title: "Music",
    icon: "music",
    mobileTab: true,
    builder: (context) => const SongPanel(),
  ),
  SidepanelSection(
    id: "playlist",
    title: "Playlist",
    icon: "list",
    mobileTab: true,
    builder: (context) => const PlaylistPanel(),
  ),
  SidepanelSection(
    id: "effects",
    title: "Effects",
    icon: "wand",
    mobileTab: true,
    builder: (context) => const EffectsPanel(),
  ),
  SidepanelSection(
    id: "importSong",
    title: "Import",
    icon: "file-import",
    builder: (context) => const ImportSection(),
  ),
  SidepanelSection(
    id: "settings",
    title: "Settings",
    icon: "settings",
    separatorBefore: true,
    builder: (context) => const SettingsPanel(),
  ),
  SidepanelSection(
    id: "friends",
    title: "Friends",
    icon: "users",
    visibleWhen: SignedInListenable.instance,
    iconBuilder: (context, icon) => FriendsIconBadge(child: icon),
    // A new panel (and controller) per account, so a logout or an account
    // switch never shows the previous account's friends
    builder: (context) => ListenableBuilder(
      listenable: Account.listenable,
      builder: (context, _) => FriendsPanel(key: ValueKey(Account.user?.id)),
    ),
  ),
  SidepanelSection(
    id: "admin",
    title: "Admin",
    icon: "shield-lock",
    visibleWhen: AdminAccessListenable.instance,
    builder: (context) => const AdminSection(),
  ),
  SidepanelSection(
    id: "stats",
    title: "About",
    icon: "info-circle",
    builder: (context) => const AboutSection(),
  ),
  SidepanelSection(
    id: "changelogs",
    title: "Changes",
    icon: "mail-opened",
    builder: (context) => const ChangesPanel(),
  ),
  SidepanelSection(
    id: "subtitleEditor",
    title: "Subtitles",
    icon: "badge-cc",
    builder: (context) => const SubtitlePanel(),
  ),
  SidepanelSection(id: "editSong", builder: (context) => const EditSongPanel()),
  SidepanelSection(
    id: "themeEditor",
    builder: (context) => const ThemeEditorPanel(),
  ),
];

/// The sections shown now, in strip order (those whose `visibleWhen` is
/// true or absent).
List<SidepanelSection> get visibleSidepanelSections => [
  for (final section in sidepanelSections)
    if (section.isVisible) section,
];

/// Changes whenever a section's `visibleWhen` does; the strip and the More
/// sheet rebuild on it.
final Listenable sidepanelVisibility = Listenable.merge([
  for (final section in sidepanelSections)
    if (section.visibleWhen != null) section.visibleWhen,
]);

/// The section with [id] that is shown now, or null.
SidepanelSection? sidepanelSection(String id) {
  for (final section in sidepanelSections) {
    if (section.id == id && section.isVisible) return section;
  }
  return null;
}
