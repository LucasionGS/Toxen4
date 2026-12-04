import "../about/about_section.dart";
import "../changes/changes_panel.dart";
import "../edit_song/edit_song_panel.dart";
import "../effects_panel/effects_panel.dart";
import "../import_panel/import_section.dart";
import "../playlist_panel/playlist_panel.dart";
import "../settings_panel/settings_panel.dart";
import "../song_panel/song_panel.dart";
import "../subtitle_editor/subtitle_panel.dart";
import "../theme_editor/theme_editor_panel.dart";
import "sidepanel_section.dart";

/// Every sidepanel section in Toxen3's strip order (`ToxenApp.tsx:811-962`,
/// design §2.1), hidden ones last. Friends joins in Phase 7.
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

/// The section with [id], or null.
SidepanelSection? sidepanelSection(String id) {
  for (final section in sidepanelSections) {
    if (section.id == id) return section;
  }
  return null;
}
