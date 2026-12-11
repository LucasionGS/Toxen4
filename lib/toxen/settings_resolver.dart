import "playlist.dart";
import "song.dart";

/// Resolves every setting that can be overridden per storyboard, playlist,
/// song and globally (Toxen3 `SettingsResolver`, `ED-12`).
///
/// Order: storyboard → the song's settings for the active playlist → song →
/// (the background image's colour, for the visualizer colour only) → global →
/// default. A level "has a value" when the value isn't `null` after
/// the key's [ResolverCoercion], so an explicit `false` or `0` on a song
/// beats a global `true`. The key table is `docs/toxen3-data.md` §4, key for
/// key; playlist overrides are looked up by playlist id (`B-08`).
///
/// Static manager without I/O: `bootstrap.dart` calls [configure] with the
/// current song, playlist and storyboard, and the global settings reader.
/// Tests configure it with plain values.
///
/// Extension point: add a [ResolverKey] to [ResolverKeys] and to
/// [ResolverKeys.all].
abstract final class SettingsResolver {
  static SettingsResolverEnvironment _environment =
      const SettingsResolverEnvironment();

  /// Hands the resolver the app state it must not import itself. Until it is
  /// called, only the global and default levels apply.
  static void configure(SettingsResolverEnvironment environment) {
    _environment = environment;
  }

  /// The value of [key] for [context], or for the current app state when
  /// [context] is `null`.
  static T resolve<T>(ResolverKey<T> key, [SettingsResolverContext? context]) =>
      explain(key, context).value;

  /// Like [resolve], also saying which level the value came from (settings
  /// UI "inherited from…" hints).
  static Resolved<T> explain<T>(
    ResolverKey<T> key, [
    SettingsResolverContext? context,
  ]) => _explain(key, _levels(context));

  /// Every key at once, for a whole frame of the visualizer. Reuse the result
  /// while the context and settings don't change.
  static Map<String, Object?> snapshot([SettingsResolverContext? context]) {
    final levels = _levels(context);
    return {
      for (final key in ResolverKeys.all)
        key.name: _explain<Object?>(key, levels).value,
    };
  }

  /// The background to show: storyboard → the song's settings for the
  /// playlist → the playlist's own background when it applies one → the
  /// song's background → none (`SettingsResolver.ts:92-105`).
  static BackgroundResolution resolveBackground([
    SettingsResolverContext? context,
  ]) {
    final levels = _levels(context);
    final resolved = _explain(ResolverKeys.background, levels);

    final playlist = levels.playlist;
    final isOverridden =
        resolved.level == SettingsLevel.storyboard ||
        resolved.level == SettingsLevel.playlist;
    if (!isOverridden && playlist != null && playlist.applyBackground) {
      final background = playlist.background;
      if (background != null && background.isNotEmpty) {
        return BackgroundResolution(
          value: background,
          level: SettingsLevel.playlist,
          isPlaylistBackground: true,
        );
      }
    }
    return BackgroundResolution(value: resolved.value, level: resolved.level);
  }

  /// A visualizer style option: playlist → song → global
  /// `visualizerStyleOptions[style][key]` → the style's declared default. No
  /// storyboard level.
  static Resolved<Object?> explainVisualizerOption(
    String style,
    String key, [
    SettingsResolverContext? context,
  ]) {
    final levels = _levels(context);
    final globalOptions = _environment.global?.call("visualizerStyleOptions");
    final candidates = <(SettingsLevel, Object?)>[
      (
        SettingsLevel.playlist,
        levels.overrides?.visualizerStyleOptions?[style]?[key],
      ),
      (
        SettingsLevel.song,
        levels.song?.settings.visualizerStyleOptions?[style]?[key],
      ),
      (
        SettingsLevel.global,
        globalOptions is Map ? _optionOf(globalOptions[style], key) : null,
      ),
    ];
    for (final (level, value) in candidates) {
      if (value != null) return (value: value, level: level);
    }
    return (
      value: _environment.optionDefault?.call(style, key),
      level: SettingsLevel.defaults,
    );
  }

  static Object? _optionOf(Object? options, String key) =>
      options is Map ? options[key] : null;

  static Resolved<T> _explain<T>(ResolverKey<T> key, _Levels levels) {
    final songKey = key.song;
    final storyboardKey = key.storyboard;
    final globalKey = key.global;
    final candidates = <(SettingsLevel, Object?)>[
      (
        SettingsLevel.storyboard,
        storyboardKey == null ? null : levels.storyboard?[storyboardKey],
      ),
      (
        SettingsLevel.playlist,
        songKey == null ? null : levels.overrides?.valueAt(songKey),
      ),
      (
        SettingsLevel.song,
        songKey == null ? null : levels.song?.valueAt(songKey),
      ),
      (SettingsLevel.background, _backgroundColor(key)),
      (
        SettingsLevel.global,
        globalKey == null ? null : _environment.global?.call(globalKey),
      ),
    ];
    for (final (level, raw) in candidates) {
      final value = key.cast(_coerce(key.coercion, raw, level));
      if (value != null) return (value: value, level: level);
    }

    if (key.usesThemeColor) {
      final themeColor = key.cast(_environment.defaultColor?.call());
      if (themeColor != null) {
        return (value: themeColor, level: SettingsLevel.defaults);
      }
    }
    return (value: key.defaultValue, level: SettingsLevel.defaults);
  }

  /// The background image's colour for [key], or `null` when the key doesn't
  /// follow the background, the `visualizerColorFromBackground` setting is
  /// off or the image has no colour.
  static String? _backgroundColor(ResolverKey<Object?> key) {
    if (!key.usesBackgroundColor) return null;
    if (_environment.global?.call("visualizerColorFromBackground") != true) {
      return null;
    }
    return _environment.backgroundColor?.call();
  }

  /// The value [raw] counts as at [level], or `null` when the level inherits.
  static Object? _coerce(
    ResolverCoercion coercion,
    Object? raw,
    SettingsLevel level,
  ) {
    final isSongLevel =
        level == SettingsLevel.song || level == SettingsLevel.playlist;
    switch (coercion) {
      case ResolverCoercion.none:
        return raw;
      case ResolverCoercion.truthy:
        return _isFalsy(raw) ? null : raw;
      case ResolverCoercion.number:
        return raw is num ? raw : null;
      case ResolverCoercion.pulse:
        if (raw == "pulse") return true;
        if (raw == "pulse-off") return false;
        return raw is bool ? raw : null;
      case ResolverCoercion.forceOn:
        if (isSongLevel) return raw == true ? true : null;
        return raw is bool ? raw : null;
      case ResolverCoercion.titleText:
        if (level == SettingsLevel.storyboard) {
          return raw is String ? raw : null;
        }
        return _isFalsy(raw) ? null : raw;
    }
  }

  static bool _isFalsy(Object? raw) =>
      raw == null ||
      raw == false ||
      raw == "" ||
      (raw is num && (raw == 0 || raw.isNaN));

  static _Levels _levels(SettingsResolverContext? context) {
    final resolved = context ?? _environment.context?.call();
    final song = resolved?.song;
    final playlist = resolved?.playlist;
    return _Levels(
      song: song,
      playlist: playlist,
      storyboard: resolved?.storyboard,
      overrides: song != null && playlist != null
          ? song.playlistSettingsFor(playlist.id)
          : null,
    );
  }
}

/// The inputs of one resolution, with the song's playlist overrides looked up.
final class _Levels {
  const _Levels({
    required this.song,
    required this.playlist,
    required this.storyboard,
    required this.overrides,
  });

  final Song? song;
  final Playlist? playlist;
  final Map<String, Object?>? storyboard;
  final SongSettings? overrides;
}

/// Which level a resolved value came from.
enum SettingsLevel {
  /// The running storyboard.
  storyboard,

  /// The song's settings for the active playlist.
  playlist,

  /// The song itself.
  song,

  /// The colours of the background image, when the visualizer colour
  /// follows it.
  background,

  /// The global settings.
  global,

  /// The key's built-in default.
  defaults,
}

/// A resolved value and its level.
typedef Resolved<T> = ({T value, SettingsLevel level});

/// What a level's raw value must look like to count, before falling through.
enum ResolverCoercion {
  /// `null` inherits; any other value of the right type counts.
  none,

  /// Falsy values (`""`, `0`, `false`) inherit too.
  truthy,

  /// Only numbers count.
  number,

  /// Song and playlist store `"pulse"` / `"pulse-off"`, which become
  /// `true` / `false`; storyboard and global store booleans. Anything else
  /// inherits.
  pulse,

  /// Song and playlist only count `true` (`visualizerForceRainbowMode` can
  /// only force on); storyboard and global count any boolean.
  forceOn,

  /// Storyboard counts any string (it may blank the title); song and
  /// playlist only a non-empty one.
  titleText,
}

/// How one resolved key is read at each level. A `null` level name means the
/// level doesn't override this key.
final class ResolverKey<T> {
  /// Creates a key.
  const ResolverKey(
    this.name, {
    this.storyboard,
    this.song,
    this.global,
    required this.defaultValue,
    this.coercion = ResolverCoercion.none,
    this.usesThemeColor = false,
    this.usesBackgroundColor = false,
  });

  /// Name of the resolved value (the global key where song and global names
  /// differ).
  final String name;

  /// Key in the storyboard's overrides.
  final String? storyboard;

  /// `info.json` key, also used inside `playlistSettings`. May be dotted
  /// (`paths.background`).
  final String? song;

  /// `settings.json` key.
  final String? global;

  /// Value when no level has one.
  final T defaultValue;

  /// How raw values are checked.
  final ResolverCoercion coercion;

  /// Whether the default is the theme colour from
  /// [SettingsResolverEnvironment.defaultColor] instead of [defaultValue].
  final bool usesThemeColor;

  /// Whether the `visualizerColorFromBackground` setting makes this key take
  /// [SettingsResolverEnvironment.backgroundColor], under the song level and
  /// over the global one.
  final bool usesBackgroundColor;

  /// [value] as a [T], or `null` when it isn't one. Whole numbers are
  /// accepted where [T] is `double`.
  T? cast(Object? value) {
    if (value is T) return value;
    if (value is int && 0.0 is T) return value.toDouble() as T;
    return null;
  }
}

/// The keys of [SettingsResolver], from `docs/toxen3-data.md` §4.
abstract final class ResolverKeys {
  // Visualizer
  /// Visualizer colour, hex.
  static const visualizerColor = ResolverKey<String>(
    "visualizerColor",
    storyboard: "visualizerColor",
    song: "visualizerColor",
    global: "visualizerColor",
    defaultValue: "#ffffff",
    coercion: ResolverCoercion.truthy,
    usesThemeColor: true,
    usesBackgroundColor: true,
  );

  /// Rainbow colours.
  static const visualizerRainbowMode = ResolverKey<bool>(
    "visualizerRainbowMode",
    storyboard: "visualizerForceRainbowMode",
    song: "visualizerForceRainbowMode",
    global: "visualizerRainbowMode",
    defaultValue: false,
    coercion: ResolverCoercion.forceOn,
  );

  /// Visualizer style id.
  static const visualizerStyle = ResolverKey<String>(
    "visualizerStyle",
    storyboard: "visualizerStyle",
    song: "visualizerStyle",
    global: "visualizerStyle",
    defaultValue: "progressbar",
    coercion: ResolverCoercion.truthy,
  );

  /// Visualizer intensity, 1 = 100 %.
  static const visualizerIntensity = ResolverKey<double>(
    "visualizerIntensity",
    storyboard: "visualizerIntensity",
    song: "visualizerIntensity",
    global: "visualizerIntensity",
    defaultValue: 1,
  );

  /// Visualizer shuffle.
  static const visualizerShuffle = ResolverKey<bool>(
    "visualizerShuffle",
    storyboard: "visualizerShuffle",
    song: "visualizerShuffle",
    global: "visualizerShuffle",
    defaultValue: false,
  );

  /// Visualizer normalisation.
  static const visualizerNormalize = ResolverKey<bool>(
    "visualizerNormalize",
    storyboard: "visualizerNormalize",
    song: "visualizerNormalize",
    global: "visualizerNormalize",
    defaultValue: false,
  );

  /// Background pulse.
  static const visualizerPulseBackground = ResolverKey<bool>(
    "visualizerPulseBackground",
    storyboard: "visualizerPulseBackground",
    song: "visualizerPulseBackground",
    global: "visualizerPulseBackground",
    defaultValue: false,
    coercion: ResolverCoercion.pulse,
  );

  /// Visualizer glow.
  static const visualizerGlow = ResolverKey<bool>(
    "visualizerGlow",
    storyboard: "visualizerGlow",
    song: "visualizerGlow",
    global: "visualizerGlow",
    defaultValue: false,
  );

  // Background
  /// Background dim, 0-100.
  static const backgroundDim = ResolverKey<double>(
    "backgroundDim",
    storyboard: "backgroundDim",
    song: "backgroundDim",
    global: "backgroundDim",
    defaultValue: 0,
    coercion: ResolverCoercion.number,
  );

  /// Background lights up with the music.
  static const backgroundDynamicLighting = ResolverKey<bool>(
    "backgroundDynamicLighting",
    storyboard: "backgroundDynamicLighting",
    global: "backgroundDynamicLighting",
    defaultValue: false,
  );

  /// Background file relative to the song folder. Prefer
  /// [SettingsResolver.resolveBackground], which adds the playlist's own
  /// background.
  static const background = ResolverKey<String?>(
    "background",
    storyboard: "background",
    song: "paths.background",
    defaultValue: null,
    coercion: ResolverCoercion.truthy,
  );

  /// Theme derived from the background.
  static const autogeneratedTheme = ResolverKey<bool>(
    "autogeneratedTheme",
    song: "autogeneratedTheme",
    global: "autogeneratedTheme",
    defaultValue: false,
  );

  // Floating title
  /// Floating title shown.
  static const floatingTitle = ResolverKey<bool>(
    "floatingTitle",
    storyboard: "floatingTitle",
    song: "floatingTitle",
    defaultValue: false,
  );

  /// Floating title text. `""` = the song title.
  static const floatingTitleText = ResolverKey<String>(
    "floatingTitleText",
    storyboard: "floatingTitleText",
    song: "floatingTitleText",
    defaultValue: "",
    coercion: ResolverCoercion.titleText,
  );

  /// Floating title underline.
  static const floatingTitleUnderline = ResolverKey<bool>(
    "floatingTitleUnderline",
    storyboard: "floatingTitleUnderline",
    song: "floatingTitleUnderline",
    defaultValue: false,
  );

  /// Floating title reacts to the music.
  static const floatingTitleReactive = ResolverKey<bool>(
    "floatingTitleReactive",
    storyboard: "floatingTitleReactive",
    song: "floatingTitleReactive",
    defaultValue: false,
  );

  /// Floating title replaces the visualizer.
  static const floatingTitleOverrideVisualizer = ResolverKey<bool>(
    "floatingTitleOverrideVisualizer",
    storyboard: "floatingTitleOverrideVisualizer",
    song: "floatingTitleOverrideVisualizer",
    defaultValue: false,
  );

  /// Floating title position.
  static const floatingTitlePosition = ResolverKey<String>(
    "floatingTitlePosition",
    storyboard: "floatingTitlePosition",
    song: "floatingTitlePosition",
    defaultValue: "center",
    coercion: ResolverCoercion.truthy,
  );

  /// Floating title outline colour.
  static const floatingTitleOutlineColor = ResolverKey<String>(
    "floatingTitleOutlineColor",
    storyboard: "floatingTitleOutlineColor",
    song: "floatingTitleOutlineColor",
    defaultValue: "white",
    coercion: ResolverCoercion.truthy,
  );

  /// Floating title shows the subtitles.
  static const useFloatingTitleSubtitles = ResolverKey<bool>(
    "useFloatingTitleSubtitles",
    storyboard: "useFloatingTitleSubtitles",
    song: "useFloatingTitleSubtitles",
    defaultValue: false,
  );

  // Star rush
  /// Star rush particles.
  static const starRushEffect = ResolverKey<bool>(
    "starRushEffect",
    storyboard: "starRushEffect",
    song: "starRushEffect",
    global: "starRushEffect",
    defaultValue: false,
  );

  /// Star rush intensity.
  static const starRushIntensity = ResolverKey<double>(
    "starRushIntensity",
    storyboard: "starRushIntensity",
    song: "starRushIntensity",
    global: "starRushIntensity",
    defaultValue: 1,
  );

  // Rainfall
  /// Rainfall particles.
  static const rainfallEffect = ResolverKey<bool>(
    "rainfallEffect",
    storyboard: "rainfallEffect",
    song: "rainfallEffect",
    global: "rainfallEffect",
    defaultValue: false,
  );

  /// Rainfall frequency.
  static const rainfallFrequency = ResolverKey<double>(
    "rainfallFrequency",
    storyboard: "rainfallFrequency",
    song: "rainfallFrequency",
    global: "rainfallFrequency",
    defaultValue: 1,
  );

  /// Rainfall speed.
  static const rainfallSpeed = ResolverKey<double>(
    "rainfallSpeed",
    storyboard: "rainfallSpeed",
    song: "rainfallSpeed",
    global: "rainfallSpeed",
    defaultValue: 1,
  );

  /// Rainfall image: song level relative to the song folder, global level
  /// an absolute path. [SettingsResolver.explain] says which.
  static const rainfallImage = ResolverKey<String?>(
    "rainfallImage",
    storyboard: "rainfallImage",
    song: "rainfallImage",
    global: "rainfallImage",
    defaultValue: null,
    coercion: ResolverCoercion.truthy,
  );

  /// Rainfall image scale.
  static const rainfallImageScale = ResolverKey<double>(
    "rainfallImageScale",
    storyboard: "rainfallImageScale",
    song: "rainfallImageScale",
    global: "rainfallImageScale",
    defaultValue: 1,
  );

  /// Rainfall colour, hex.
  static const rainfallColor = ResolverKey<String>(
    "rainfallColor",
    storyboard: "rainfallColor",
    song: "rainfallColor",
    global: "rainfallColor",
    defaultValue: "#c8dcff",
    coercion: ResolverCoercion.truthy,
  );

  /// Every key, for [SettingsResolver.snapshot].
  static const all = <ResolverKey<Object?>>[
    visualizerColor,
    visualizerRainbowMode,
    visualizerStyle,
    visualizerIntensity,
    visualizerShuffle,
    visualizerNormalize,
    visualizerPulseBackground,
    visualizerGlow,
    backgroundDim,
    backgroundDynamicLighting,
    background,
    autogeneratedTheme,
    floatingTitle,
    floatingTitleText,
    floatingTitleUnderline,
    floatingTitleReactive,
    floatingTitleOverrideVisualizer,
    floatingTitlePosition,
    floatingTitleOutlineColor,
    useFloatingTitleSubtitles,
    starRushEffect,
    starRushIntensity,
    rainfallEffect,
    rainfallFrequency,
    rainfallSpeed,
    rainfallImage,
    rainfallImageScale,
    rainfallColor,
  ];
}

/// The inputs of one resolution. A `null` member skips its level.
final class SettingsResolverContext {
  /// Creates a context.
  const SettingsResolverContext({this.song, this.playlist, this.storyboard});

  /// The song, for the song and playlist levels.
  final Song? song;

  /// The active playlist, for the playlist level.
  final Playlist? playlist;

  /// The running storyboard's overrides, keyed like `Storyboard.data`.
  final Map<String, Object?>? storyboard;
}

/// App state [SettingsResolver] reads but can't import.
final class SettingsResolverEnvironment {
  /// Creates an environment. Omitted members leave their level empty.
  const SettingsResolverEnvironment({
    this.context,
    this.global,
    this.defaultColor,
    this.backgroundColor,
    this.optionDefault,
  });

  /// The current song, playlist and storyboard. Called on every resolution,
  /// so keep it cheap.
  final SettingsResolverContext Function()? context;

  /// A global setting by key, with Toxen3's rule that defaults fill only
  /// missing keys (`Settings.valueOrDefault`).
  final Object? Function(String key)? global;

  /// The theme's visualizer colour, the default of [ResolverKeys.visualizerColor].
  final String Function()? defaultColor;

  /// The colour (`#rrggbb`) of the background image on screen, or `null`
  /// when it has none. Only read while `visualizerColorFromBackground` is on.
  final String? Function()? backgroundColor;

  /// The declared default of a visualizer style option, from the visualizer
  /// registry.
  final Object? Function(String style, String key)? optionDefault;
}

/// The result of [SettingsResolver.resolveBackground].
final class BackgroundResolution {
  /// Creates a result.
  const BackgroundResolution({
    required this.value,
    required this.level,
    this.isPlaylistBackground = false,
  });

  /// The background: a file relative to the song folder, the storyboard's
  /// value, or (with [isPlaylistBackground]) the playlist's `background`.
  /// `null` = none, so the default backgrounds apply.
  final String? value;

  /// The level it came from.
  final SettingsLevel level;

  /// Whether [value] is the playlist's own background, found in
  /// `<library>/.playlistBackgrounds/`.
  final bool isPlaylistBackground;
}
