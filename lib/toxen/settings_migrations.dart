/// Toxen3's settings migrations (`docs/toxen3-data.md` §5), applied to a raw
/// `settings.json` map. Pure: no I/O, used by [Settings.load] on every load
/// and by the Toxen3 import, and tested directly.
library;

/// One migration [migrateSettings] applied, for the import report.
enum SettingsMigration {
  /// `isRemote`, `remoteSyncOnStartup` and `remoteSyncOnSongEdit` were
  /// removed; `isRemote: true` on desktop became `libraryFilter: "cloud"` and
  /// `autoSync` was set if missing (`Settings.migrateSyncSettings`).
  syncSettings,

  /// A non-empty `defaultBackground` was appended to `defaultBackgrounds` and
  /// set to `null` (`applyDefaultSettings`).
  defaultBackground,

  /// `visualizerStyle: "whaleshark"` became `"ext:whaleshark:whaleshark"`,
  /// which the visualizer registry shows as `bottom` while extensions are
  /// dropped.
  whalesharkStyle,
}

/// Applies Toxen3's migrations to [settings] in place and returns the ones
/// that changed something. [isDesktop] decides the `isRemote` rule.
List<SettingsMigration> migrateSettings(
  Map<String, Object?> settings, {
  required bool isDesktop,
}) {
  // TODO(builder): port Settings.ts:44-76, :157-171, ExtensionManager.ts:545-550.
  throw UnimplementedError();
}
