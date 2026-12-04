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
  final applied = <SettingsMigration>[];

  const legacySyncKeys = [
    "isRemote",
    "remoteSyncOnStartup",
    "remoteSyncOnSongEdit",
  ];
  if (legacySyncKeys.any(settings.containsKey)) {
    if (settings["isRemote"] == true && isDesktop) {
      settings["libraryFilter"] = "cloud";
    }
    settings["autoSync"] ??= true;
    legacySyncKeys.forEach(settings.remove);
    applied.add(SettingsMigration.syncSettings);
  }

  final legacyBackground = settings["defaultBackground"];
  if (legacyBackground is String && legacyBackground.isNotEmpty) {
    final stored = settings["defaultBackgrounds"];
    final backgrounds = stored is List
        ? stored.whereType<String>().toList()
        : <String>[];
    if (!backgrounds.contains(legacyBackground)) {
      backgrounds.add(legacyBackground);
    }
    settings["defaultBackgrounds"] = backgrounds;
    settings["defaultBackground"] = null;
    applied.add(SettingsMigration.defaultBackground);
  }

  if (settings["visualizerStyle"] == "whaleshark") {
    settings["visualizerStyle"] = "ext:whaleshark:whaleshark";
    applied.add(SettingsMigration.whalesharkStyle);
  }

  return applied;
}
