/// Every `settings.json` key (`ISettings`, `docs/toxen3-data.md` §3.2), with
/// its type, default and whether Toxen3 syncs it.
///
/// Keys and JSON shapes are Toxen3's, unchanged. A Toxen4-only setting is a
/// new key here, never a new meaning for an old one.
library;

/// The JSON type a [SettingKey] holds.
enum SettingType {
  /// A JSON string.
  string,

  /// A JSON boolean.
  boolean,

  /// A JSON number, read as a double.
  number,

  /// A JSON number, read as a rounded int.
  integer,

  /// A JSON array of strings.
  stringList,

  /// A JSON object.
  object,
}

/// One setting: its JSON key, type and default.
///
/// [T] is nullable for keys without a default (`String?` for `theme`). Read
/// with `Settings.get(SettingKeys.volume)`.
final class SettingKey<T> {
  /// Creates a key named [name].
  const SettingKey(
    this.name,
    this.type,
    this.defaultValue, {
    this.isSynced = false,
    this.isDeprecated = false,
  });

  /// The key in `settings.json`.
  final String name;

  /// The JSON type of the value.
  final SettingType type;

  /// The value when the key is missing, `null`, or of the wrong type.
  final T defaultValue;

  /// Whether Toxen3 syncs the key (`SyncV2.SYNCED_SETTINGS`).
  final bool isSynced;

  /// Whether the key is only read to migrate it (`isRemote`…).
  final bool isDeprecated;

  /// Decodes the stored JSON value [raw]. Wrong types read as the default.
  T read(Object? raw) {
    final Object? value = switch (type) {
      SettingType.string => raw is String ? raw : null,
      SettingType.boolean => raw is bool ? raw : null,
      SettingType.number => raw is num ? raw.toDouble() : null,
      SettingType.integer => raw is num ? raw.round() : null,
      SettingType.stringList =>
        raw is List ? List<String>.unmodifiable(raw.whereType<String>()) : null,
      SettingType.object => raw is Map<String, Object?> ? raw : null,
    };
    return value == null ? defaultValue : value as T;
  }
}

/// The settings Toxen reads, grouped like Toxen3's settings panel.
abstract final class SettingKeys {
  //#region Library and playback

  /// Absolute path of the library folder. `null` = the platform default.
  static const libraryDirectory = SettingKey<String?>(
    "libraryDirectory",
    SettingType.string,
    null,
  );

  /// Output volume, 0-100.
  static const volume = SettingKey<double>("volume", SettingType.number, 50);

  /// Whether the current song repeats (`PB-07`).
  static const repeat = SettingKey<bool>("repeat", SettingType.boolean, false);

  /// Whether Next picks a random song (`PB-06`).
  static const shuffle = SettingKey<bool>(
    "shuffle",
    SettingType.boolean,
    false,
  );

  /// Song list filter: `"all"`, `"local"` or `"cloud"`.
  static const libraryFilter = SettingKey<String>(
    "libraryFilter",
    SettingType.string,
    "all",
  );

  //#endregion

  //#region Audio effects and crossfade

  /// Whether the effects below are applied (`AFX-02`).
  static const audioEffectsEnabled = SettingKey<bool>(
    "audioEffectsEnabled",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Reverb level, 0-100 %.
  static const audioReverbLevel = SettingKey<double>(
    "audioReverbLevel",
    SettingType.number,
    0,
    isSynced: true,
  );

  /// Echo level, 0-100 %.
  static const audioEchoLevel = SettingKey<double>(
    "audioEchoLevel",
    SettingType.number,
    0,
    isSynced: true,
  );

  /// Bass boost, 0-20 dB.
  static const audioBassBoostLevel = SettingKey<double>(
    "audioBassBoostLevel",
    SettingType.number,
    0,
    isSynced: true,
  );

  /// 3D audio level, 0-100.
  static const audio3dLevel = SettingKey<double>(
    "audio3DLevel",
    SettingType.number,
    0,
    isSynced: true,
  );

  /// Whether songs crossfade (`PB-14`).
  static const crossfadeEnabled = SettingKey<bool>(
    "crossfadeEnabled",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Crossfade length in seconds, 0.5-10.
  static const crossfadeDuration = SettingKey<double>(
    "crossfadeDuration",
    SettingType.number,
    3,
    isSynced: true,
  );

  /// Toxen3's raw audio mode. Toxen4 keeps it and only turns effects and
  /// crossfade off with it (`SET-72`).
  static const rawAudioMode = SettingKey<bool>(
    "rawAudioMode",
    SettingType.boolean,
    false,
  );

  //#endregion

  //#region Panels and window

  /// Whether the panel slides vertically.
  static const panelVerticalTransition = SettingKey<bool>(
    "panelVerticalTransition",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Side of the panel: `"left"` or `"right"`.
  static const panelDirection = SettingKey<String>(
    "panelDirection",
    SettingType.string,
    "left",
    isSynced: true,
  );

  /// Whether the sidepanel icons are always shown.
  static const exposePanelIcons = SettingKey<bool>(
    "exposePanelIcons",
    SettingType.boolean,
    true,
    isSynced: true,
  );

  /// Panel width in px. `null` = default width.
  static const panelWidth = SettingKey<double?>(
    "panelWidth",
    SettingType.number,
    null,
    isSynced: true,
  );

  /// An image drawn under the sidepanel (an absolute path), over the
  /// theme's sidepanel image. `null` = the theme's.
  static const sidepanelBackground = SettingKey<String?>(
    "sidepanelBackground",
    SettingType.string,
    null,
  );

  /// Whether the window size is restored on start.
  static const restoreWindowSize = SettingKey<bool>(
    "restoreWindowSize",
    SettingType.boolean,
    false,
  );

  /// Window width in px, written while [restoreWindowSize] is on.
  static const windowWidth = SettingKey<double?>(
    "windowWidth",
    SettingType.number,
    null,
  );

  /// Window height in px, written while [restoreWindowSize] is on.
  static const windowHeight = SettingKey<double?>(
    "windowHeight",
    SettingType.number,
    null,
  );

  /// Whether clicking the background pauses.
  static const pauseWithClick = SettingKey<bool>(
    "pauseWithClick",
    SettingType.boolean,
    true,
    isSynced: true,
  );

  /// Whether the progress bar shows milliseconds.
  static const progressBarShowMs = SettingKey<bool>(
    "progressBarShowMs",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Whether advanced settings are shown.
  static const showAdvancedSettings = SettingKey<bool>(
    "showAdvancedSettings",
    SettingType.boolean,
    false,
  );

  /// Whether song rows outside the view are hidden.
  static const hideOffScreenSongElements = SettingKey<bool>(
    "hideOffScreenSongElements",
    SettingType.boolean,
    true,
  );

  /// Whether thumbnails of local songs are kept on disk. Cloud songs'
  /// thumbnails always are, since making one costs a download
  /// (`ThumbnailCache`).
  static const enableThumbnailCache = SettingKey<bool>(
    "enableThumbnailCache",
    SettingType.boolean,
    false,
  );

  /// Low performance mode.
  static const lowPerformanceMode = SettingKey<bool>(
    "lowPerformanceMode",
    SettingType.boolean,
    false,
  );

  /// The mobile Now playing screen's view: `"cover"`, `"visualizer"` or
  /// `"lyrics"` (`NowPlayingMode`).
  static const nowPlayingMode = SettingKey<String>(
    "nowPlayingMode",
    SettingType.string,
    "cover",
  );

  /// Toxen3's visualizer worker switch. Kept for import; unused.
  static const visualizerUseWorker = SettingKey<bool>(
    "visualizerUseWorker",
    SettingType.boolean,
    true,
  );

  /// Curved song list.
  static const songWheelEffect = SettingKey<bool>(
    "songWheelEffect",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// How the song list looks: `"auto"` (the grid on the mobile layout, the
  /// list on desktop), `"list"` or `"grid"`.
  static const songView = SettingKey<String>(
    "songView",
    SettingType.string,
    "auto",
  );

  /// Curvature of the song list.
  static const songWheelIntensity = SettingKey<double>(
    "songWheelIntensity",
    SettingType.number,
    1,
    isSynced: true,
  );

  /// Drag to scroll the song list.
  static const dragToScroll = SettingKey<bool>(
    "dragToScroll",
    SettingType.boolean,
    true,
  );

  //#endregion

  //#region Theme and visualizer

  /// Active theme name. `null` = built-in default.
  static const theme = SettingKey<String?>(
    "theme",
    SettingType.string,
    null,
    isSynced: true,
  );

  /// Whether the theme is derived from the background.
  static const autogeneratedTheme = SettingKey<bool>(
    "autogeneratedTheme",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Visualizer colour, hex. `null` = theme colour.
  static const visualizerColor = SettingKey<String?>(
    "visualizerColor",
    SettingType.string,
    null,
    isSynced: true,
  );

  /// Visualizer style id. `null` = `"progressbar"` (resolved by
  /// `SettingsResolver`).
  static const visualizerStyle = SettingKey<String?>(
    "visualizerStyle",
    SettingType.string,
    null,
    isSynced: true,
  );

  /// Per-style options, `{styleId: {optionKey: value}}`.
  static const visualizerStyleOptions = SettingKey<Map<String, Object?>>(
    "visualizerStyleOptions",
    SettingType.object,
    {},
    isSynced: true,
  );

  /// Visualizer intensity, 1 = 100 %. `null` = 1.
  static const visualizerIntensity = SettingKey<double?>(
    "visualizerIntensity",
    SettingType.number,
    null,
    isSynced: true,
  );

  /// Visualizer normalisation. `null` = off.
  static const visualizerNormalize = SettingKey<bool?>(
    "visualizerNormalize",
    SettingType.boolean,
    null,
    isSynced: true,
  );

  /// Visualizer shuffle (never implemented in Toxen3). `null` = off.
  static const visualizerShuffle = SettingKey<bool?>(
    "visualizerShuffle",
    SettingType.boolean,
    null,
    isSynced: true,
  );

  /// Rainbow colours.
  static const visualizerRainbowMode = SettingKey<bool>(
    "visualizerRainbowMode",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Background pulses with the music.
  static const visualizerPulseBackground = SettingKey<bool>(
    "visualizerPulseBackground",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Visualizer glow.
  static const visualizerGlow = SettingKey<bool>(
    "visualizerGlow",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// FFT size exponent: size = `2^(fftSize + 4)`. `null` = 1024.
  static const fftSize = SettingKey<int?>(
    "fftSize",
    SettingType.integer,
    null,
    isSynced: true,
  );

  /// Background lights up with the music.
  static const backgroundDynamicLighting = SettingKey<bool>(
    "backgroundDynamicLighting",
    SettingType.boolean,
    true,
    isSynced: true,
  );

  /// Background dim, 0-100.
  static const backgroundDim = SettingKey<double>(
    "backgroundDim",
    SettingType.number,
    50,
    isSynced: true,
  );

  /// Legacy single default background, migrated into [defaultBackgrounds].
  static const defaultBackground = SettingKey<String?>(
    "defaultBackground",
    SettingType.string,
    null,
    isDeprecated: true,
  );

  /// Default backgrounds: absolute paths on desktop, server URLs on web.
  static const defaultBackgrounds = SettingKey<List<String>>(
    "defaultBackgrounds",
    SettingType.stringList,
    [],
  );

  /// Whether the default backgrounds are shuffled.
  static const shuffleDefaultBackgrounds = SettingKey<bool>(
    "shuffleDefaultBackgrounds",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Star rush particles.
  static const starRushEffect = SettingKey<bool>(
    "starRushEffect",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Star rush intensity.
  static const starRushIntensity = SettingKey<double>(
    "starRushIntensity",
    SettingType.number,
    1,
    isSynced: true,
  );

  /// Rainfall particles.
  static const rainfallEffect = SettingKey<bool>(
    "rainfallEffect",
    SettingType.boolean,
    false,
    isSynced: true,
  );

  /// Rainfall frequency.
  static const rainfallFrequency = SettingKey<double>(
    "rainfallFrequency",
    SettingType.number,
    1,
    isSynced: true,
  );

  /// Rainfall speed.
  static const rainfallSpeed = SettingKey<double>(
    "rainfallSpeed",
    SettingType.number,
    1,
    isSynced: true,
  );

  /// Rainfall image, an absolute path. `null` = drops.
  static const rainfallImage = SettingKey<String?>(
    "rainfallImage",
    SettingType.string,
    null,
  );

  /// Rainfall image scale.
  static const rainfallImageScale = SettingKey<double>(
    "rainfallImageScale",
    SettingType.number,
    1,
    isSynced: true,
  );

  /// Rainfall colour, hex.
  static const rainfallColor = SettingKey<String>(
    "rainfallColor",
    SettingType.string,
    "#c8dcff",
    isSynced: true,
  );

  //#endregion

  //#region Integrations and account

  /// Server URL. `null` = `https://stream.toxen.net/api`.
  static const remoteServer = SettingKey<String?>(
    "remoteServer",
    SettingType.string,
    null,
  );

  /// Sync automatically.
  static const autoSync = SettingKey<bool>(
    "autoSync",
    SettingType.boolean,
    true,
  );

  /// When each synced key last changed on this device, `{key: unixMs}`.
  static const settingsUpdatedAt = SettingKey<Map<String, Object?>?>(
    "settingsUpdatedAt",
    SettingType.object,
    null,
  );

  /// Discord rich presence.
  static const discordPresence = SettingKey<bool>(
    "discordPresence",
    SettingType.boolean,
    true,
  );

  /// Detailed Discord presence.
  static const discordPresenceDetailed = SettingKey<bool>(
    "discordPresenceDetailed",
    SettingType.boolean,
    true,
  );

  /// Install new versions by themselves. `null` = the platform default: on
  /// for Windows, macOS and Android (where it downloads the update and then
  /// offers to install it), off for Linux.
  static const autoUpdate = SettingKey<bool?>(
    "autoUpdate",
    SettingType.boolean,
    null,
  );

  /// Hue streaming.
  static const hueEnabled = SettingKey<bool>(
    "hueEnabled",
    SettingType.boolean,
    false,
  );

  /// Hue bridge address.
  static const hueBridgeIp = SettingKey<String?>(
    "hueBridgeIp",
    SettingType.string,
    null,
  );

  /// Hue bridge id.
  static const hueBridgeId = SettingKey<String?>(
    "hueBridgeId",
    SettingType.string,
    null,
  );

  /// Hue API user (plaintext, as in Toxen3).
  static const hueUsername = SettingKey<String?>(
    "hueUsername",
    SettingType.string,
    null,
  );

  /// Hue client key (plaintext, as in Toxen3).
  static const hueClientkey = SettingKey<String?>(
    "hueClientkey",
    SettingType.string,
    null,
  );

  /// Hue entertainment area id.
  static const hueEntertainmentAreaId = SettingKey<String?>(
    "hueEntertainmentAreaId",
    SettingType.string,
    null,
  );

  /// Hue brightness, 0-100.
  static const hueBrightness = SettingKey<double>(
    "hueBrightness",
    SettingType.number,
    100,
  );

  /// Hue mode: `"uniform"` or `"spectrum"`.
  static const hueSyncMode = SettingKey<String>(
    "hueSyncMode",
    SettingType.string,
    "uniform",
  );

  /// Hue intensity, 0.1-2.
  static const hueSyncIntensity = SettingKey<double>(
    "hueSyncIntensity",
    SettingType.number,
    1,
  );

  /// Hue rainbow spread.
  static const hueRainbowSpread = SettingKey<bool>(
    "hueRainbowSpread",
    SettingType.boolean,
    true,
  );

  /// Hue update rate in Hz, 10-60.
  static const hueUpdateRate = SettingKey<double>(
    "hueUpdateRate",
    SettingType.number,
    50,
  );

  /// Hue debug output.
  static const hueDebug = SettingKey<bool>(
    "hueDebug",
    SettingType.boolean,
    false,
  );

  /// Media downloader disclaimer accepted.
  static const acceptedResponsibility = SettingKey<bool>(
    "acceptedResponsibility",
    SettingType.boolean,
    false,
  );

  /// Last change notes shown.
  static const lastShownChangeNotesVersion = SettingKey<String>(
    "lastShownChangeNotesVersion",
    SettingType.string,
    "",
  );

  /// Extension enabled flags, `{extId: bool}`. Kept for import.
  static const enabledExtensions = SettingKey<Map<String, Object?>?>(
    "enabledExtensions",
    SettingType.object,
    null,
  );

  /// Provider settings, `{providerId: {enabled, auth, options}}`.
  static const providers = SettingKey<Map<String, Object?>>(
    "providers",
    SettingType.object,
    {},
  );

  //#endregion

  //#region Toxen4 interface state

  /// Id of the last open Settings tab (`SET-76`). `null` = General.
  static const settingsTab = SettingKey<String?>(
    "settingsTab",
    SettingType.string,
    null,
  );

  /// Id of the last open tab inside Settings > Visuals (`SET-76`). `null` =
  /// Theme & Appearance.
  static const settingsVisualsTab = SettingKey<String?>(
    "settingsVisualsTab",
    SettingType.string,
    null,
  );

  //#endregion

  //#region Toxen4 features

  /// Whether shuffle plays every playable song once before any song repeats
  /// (Toxen3 `TODO-06`). Off = Toxen3's pure random pick.
  static const smartShuffle = SettingKey<bool>(
    "smartShuffle",
    SettingType.boolean,
    true,
  );

  /// Whether the visualizer colour follows the current background image
  /// where no song, playlist or storyboard sets a colour (Toxen3 `TODO-04`).
  static const visualizerColorFromBackground = SettingKey<bool>(
    "visualizerColorFromBackground",
    SettingType.boolean,
    false,
  );

  /// Sound presets the user saved, keyed by name (Toxen3 `TODO-08`). The
  /// shape of a preset is `SoundPreset.toJson`.
  static const audioPresets = SettingKey<Map<String, Object?>>(
    "audioPresets",
    SettingType.object,
    {},
  );

  /// Name of the sound preset in use. `null` = levels set by hand.
  static const audioPreset = SettingKey<String?>(
    "audioPreset",
    SettingType.string,
    null,
  );

  /// The user's Live pads, as written by `LivePadLayout.toJson` (Toxen3
  /// `TODO-02`). Empty = the built-in pads.
  static const livePads = SettingKey<Map<String, Object?>>(
    "livePads",
    SettingType.object,
    {},
  );

  /// Id of the playlist imported songs are added to (Toxen3 `TODO-11`).
  /// `null` = none.
  static const importPlaylist = SettingKey<String?>(
    "importPlaylist",
    SettingType.string,
    null,
  );

  //#endregion

  //#region Deprecated (read only to migrate)

  /// Toxen3 v1 remote library switch, migrated to [libraryFilter].
  static const isRemote = SettingKey<bool?>(
    "isRemote",
    SettingType.boolean,
    null,
    isDeprecated: true,
  );

  /// Migrated to [autoSync].
  static const remoteSyncOnStartup = SettingKey<bool?>(
    "remoteSyncOnStartup",
    SettingType.boolean,
    null,
    isDeprecated: true,
  );

  /// Migrated to [autoSync].
  static const remoteSyncOnSongEdit = SettingKey<bool?>(
    "remoteSyncOnSongEdit",
    SettingType.boolean,
    null,
    isDeprecated: true,
  );

  //#endregion

  /// Every key above, for the settings round-trip check and sync.
  static const all = <SettingKey<Object?>>[
    libraryDirectory,
    volume,
    repeat,
    shuffle,
    libraryFilter,
    audioEffectsEnabled,
    audioReverbLevel,
    audioEchoLevel,
    audioBassBoostLevel,
    audio3dLevel,
    crossfadeEnabled,
    crossfadeDuration,
    rawAudioMode,
    panelVerticalTransition,
    panelDirection,
    exposePanelIcons,
    panelWidth,
    sidepanelBackground,
    restoreWindowSize,
    windowWidth,
    windowHeight,
    pauseWithClick,
    progressBarShowMs,
    showAdvancedSettings,
    hideOffScreenSongElements,
    enableThumbnailCache,
    lowPerformanceMode,
    nowPlayingMode,
    visualizerUseWorker,
    songWheelEffect,
    songView,
    songWheelIntensity,
    dragToScroll,
    theme,
    autogeneratedTheme,
    visualizerColor,
    visualizerStyle,
    visualizerStyleOptions,
    visualizerIntensity,
    visualizerNormalize,
    visualizerShuffle,
    visualizerRainbowMode,
    visualizerPulseBackground,
    visualizerGlow,
    fftSize,
    backgroundDynamicLighting,
    backgroundDim,
    defaultBackground,
    defaultBackgrounds,
    shuffleDefaultBackgrounds,
    starRushEffect,
    starRushIntensity,
    rainfallEffect,
    rainfallFrequency,
    rainfallSpeed,
    rainfallImage,
    rainfallImageScale,
    rainfallColor,
    remoteServer,
    autoSync,
    settingsUpdatedAt,
    discordPresence,
    discordPresenceDetailed,
    autoUpdate,
    hueEnabled,
    hueBridgeIp,
    hueBridgeId,
    hueUsername,
    hueClientkey,
    hueEntertainmentAreaId,
    hueBrightness,
    hueSyncMode,
    hueSyncIntensity,
    hueRainbowSpread,
    hueUpdateRate,
    hueDebug,
    acceptedResponsibility,
    lastShownChangeNotesVersion,
    enabledExtensions,
    providers,
    settingsTab,
    settingsVisualsTab,
    isRemote,
    remoteSyncOnStartup,
    remoteSyncOnSongEdit,
    smartShuffle,
    visualizerColorFromBackground,
    audioPresets,
    audioPreset,
    livePads,
    importPlaylist,
  ];
}
