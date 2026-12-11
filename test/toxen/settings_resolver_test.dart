import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/playlist.dart";
import "package:toxen/toxen/settings_resolver.dart";
import "package:toxen/toxen/song.dart";

void main() {
  final global = <String, Object?>{};
  String? themeColor;
  String? backgroundColor;
  Song? currentSong;
  Playlist? currentPlaylist;
  Map<String, Object?>? currentStoryboard;

  setUp(() {
    global.clear();
    themeColor = null;
    backgroundColor = null;
    currentSong = null;
    currentPlaylist = null;
    currentStoryboard = null;
    SettingsResolver.configure(
      SettingsResolverEnvironment(
        context: () => SettingsResolverContext(
          song: currentSong,
          playlist: currentPlaylist,
          storyboard: currentStoryboard,
        ),
        global: (key) => global[key],
        defaultColor: () => themeColor ?? "#ffffff",
        backgroundColor: () => backgroundColor,
        optionDefault: (style, key) =>
            style == "orb" && key == "size" ? 300 : null,
      ),
    );
  });

  Song song() => Song(uid: "aZ3kP9qLm2Xc7RtB");
  Playlist playlist() => Playlist(id: "Qm4T8wXz1LpR6aVn", name: "Chill");

  group("levels", () {
    test("default when nothing is set", () {
      final resolved = SettingsResolver.explain(ResolverKeys.backgroundDim);
      expect(resolved.value, 0);
      expect(resolved.level, SettingsLevel.defaults);
    });

    test("global beats default, song beats global", () {
      global["backgroundDim"] = 30;
      expect(SettingsResolver.explain(ResolverKeys.backgroundDim), (
        value: 30.0,
        level: SettingsLevel.global,
      ));

      currentSong = song()..settings.backgroundDim = 60;
      expect(SettingsResolver.explain(ResolverKeys.backgroundDim), (
        value: 60.0,
        level: SettingsLevel.song,
      ));
    });

    test("playlist beats song and storyboard beats playlist", () {
      final pl = playlist();
      currentPlaylist = pl;
      currentSong = song()
        ..settings.backgroundDim = 60
        ..playlistSettings[pl.id] = (SongSettings()..backgroundDim = 80);
      expect(
        SettingsResolver.explain(ResolverKeys.backgroundDim).level,
        SettingsLevel.playlist,
      );
      expect(SettingsResolver.resolve(ResolverKeys.backgroundDim), 80);

      currentStoryboard = {"backgroundDim": 10};
      expect(SettingsResolver.explain(ResolverKeys.backgroundDim), (
        value: 10.0,
        level: SettingsLevel.storyboard,
      ));
    });

    test("an explicit context replaces the app state", () {
      currentSong = song()..settings.backgroundDim = 60;
      final other = song()..settings.backgroundDim = 5;
      expect(
        SettingsResolver.resolve(
          ResolverKeys.backgroundDim,
          SettingsResolverContext(song: other),
        ),
        5,
      );
      expect(
        SettingsResolver.resolve(
          ResolverKeys.backgroundDim,
          const SettingsResolverContext(),
        ),
        0,
      );
    });

    test("playlist overrides are looked up by id, not name", () {
      final pl = playlist();
      currentPlaylist = pl;
      currentSong = song()
        ..playlistSettings["Chill"] = (SongSettings()..backgroundDim = 80);
      expect(SettingsResolver.resolve(ResolverKeys.backgroundDim), 0);
    });

    test("a key without a song field skips the song levels", () {
      currentSong = song();
      global["backgroundDynamicLighting"] = true;
      expect(
        SettingsResolver.resolve(ResolverKeys.backgroundDynamicLighting),
        isTrue,
      );
    });
  });

  group("false and 0 are values", () {
    test("false on a song beats a global true", () {
      global["visualizerGlow"] = true;
      currentSong = song()..settings.visualizerGlow = false;
      final resolved = SettingsResolver.explain(ResolverKeys.visualizerGlow);
      expect(resolved.value, isFalse);
      expect(resolved.level, SettingsLevel.song);
    });

    test("0 on a song beats a global number", () {
      global["backgroundDim"] = 50;
      currentSong = song()..settings.backgroundDim = 0;
      expect(SettingsResolver.resolve(ResolverKeys.backgroundDim), 0);
      expect(
        SettingsResolver.explain(ResolverKeys.backgroundDim).level,
        SettingsLevel.song,
      );
    });

    test("a value equal to the default still counts", () {
      currentSong = song()..settings.starRushIntensity = 1;
      expect(
        SettingsResolver.explain(ResolverKeys.starRushIntensity).level,
        SettingsLevel.song,
      );
    });
  });

  group("coercions", () {
    test("truthy: empty strings inherit", () {
      global["visualizerStyle"] = "orb";
      currentStoryboard = {"visualizerStyle": ""};
      expect(SettingsResolver.explain(ResolverKeys.visualizerStyle), (
        value: "orb",
        level: SettingsLevel.global,
      ));
    });

    test("number: non-numbers inherit", () {
      global["backgroundDim"] = 40;
      currentStoryboard = {"backgroundDim": "70"};
      expect(
        SettingsResolver.explain(ResolverKeys.backgroundDim).level,
        SettingsLevel.global,
      );
    });

    test("pulse: strings become booleans", () {
      currentSong = song()..settings.visualizerPulseBackground = "pulse-off";
      global["visualizerPulseBackground"] = true;
      expect(SettingsResolver.explain(ResolverKeys.visualizerPulseBackground), (
        value: false,
        level: SettingsLevel.song,
      ));

      currentSong!.settings.visualizerPulseBackground = "pulse";
      global["visualizerPulseBackground"] = false;
      expect(
        SettingsResolver.resolve(ResolverKeys.visualizerPulseBackground),
        isTrue,
      );
    });

    test("pulse: other strings inherit, storyboard booleans count", () {
      currentSong = song()..settings.visualizerPulseBackground = "sometimes";
      global["visualizerPulseBackground"] = true;
      expect(
        SettingsResolver.explain(ResolverKeys.visualizerPulseBackground).level,
        SettingsLevel.global,
      );
      currentStoryboard = {"visualizerPulseBackground": false};
      expect(SettingsResolver.explain(ResolverKeys.visualizerPulseBackground), (
        value: false,
        level: SettingsLevel.storyboard,
      ));
    });

    test("forceOn: false on a song inherits, true forces on", () {
      global["visualizerRainbowMode"] = true;
      currentSong = song()..settings.visualizerForceRainbowMode = false;
      expect(SettingsResolver.explain(ResolverKeys.visualizerRainbowMode), (
        value: true,
        level: SettingsLevel.global,
      ));

      global["visualizerRainbowMode"] = false;
      currentSong!.settings.visualizerForceRainbowMode = true;
      expect(SettingsResolver.explain(ResolverKeys.visualizerRainbowMode), (
        value: true,
        level: SettingsLevel.song,
      ));
    });

    test("forceOn: a storyboard can switch rainbow off", () {
      global["visualizerRainbowMode"] = true;
      currentStoryboard = {"visualizerForceRainbowMode": false};
      expect(SettingsResolver.explain(ResolverKeys.visualizerRainbowMode), (
        value: false,
        level: SettingsLevel.storyboard,
      ));
    });

    test("titleText: a storyboard may blank the text, a song may not", () {
      currentSong = song()..settings.floatingTitleText = "Hello";
      currentStoryboard = {"floatingTitleText": ""};
      expect(SettingsResolver.explain(ResolverKeys.floatingTitleText), (
        value: "",
        level: SettingsLevel.storyboard,
      ));

      currentStoryboard = null;
      currentSong!.settings.floatingTitleText = null;
      expect(SettingsResolver.explain(ResolverKeys.floatingTitleText), (
        value: "",
        level: SettingsLevel.defaults,
      ));
    });

    test("whole numbers resolve as doubles", () {
      currentStoryboard = {"visualizerIntensity": 2};
      final value = SettingsResolver.resolve(ResolverKeys.visualizerIntensity);
      expect(value, 2.0);
      expect(value, isA<double>());
    });

    test("values of the wrong type inherit", () {
      global["visualizerColor"] = 5;
      expect(
        SettingsResolver.explain(ResolverKeys.visualizerColor).level,
        SettingsLevel.defaults,
      );
    });
  });

  group("defaults", () {
    test("the visualizer colour defaults to the theme colour", () {
      themeColor = "#123456";
      expect(SettingsResolver.explain(ResolverKeys.visualizerColor), (
        value: "#123456",
        level: SettingsLevel.defaults,
      ));
    });

    test("without an environment only global and default apply", () {
      SettingsResolver.configure(const SettingsResolverEnvironment());
      currentSong = song()..settings.backgroundDim = 60;
      expect(SettingsResolver.resolve(ResolverKeys.backgroundDim), 0);
      expect(SettingsResolver.resolve(ResolverKeys.visualizerColor), "#ffffff");
    });
  });

  group("background", () {
    test("none when nothing is set", () {
      currentSong = song();
      final resolution = SettingsResolver.resolveBackground();
      expect(resolution.value, isNull);
      expect(resolution.level, SettingsLevel.defaults);
    });

    test("the song's background", () {
      currentSong = song()..paths.background = "cover.jpg";
      currentPlaylist = playlist();
      final resolution = SettingsResolver.resolveBackground();
      expect(resolution.value, "cover.jpg");
      expect(resolution.level, SettingsLevel.song);
      expect(resolution.isPlaylistBackground, isFalse);
    });

    test("an applied playlist background beats the song's", () {
      currentSong = song()..paths.background = "cover.jpg";
      currentPlaylist = playlist()
        ..background = "kP2sD9fG4hJ7lZ0x.jpg"
        ..applyBackground = true;
      final resolution = SettingsResolver.resolveBackground();
      expect(resolution.value, "kP2sD9fG4hJ7lZ0x.jpg");
      expect(resolution.level, SettingsLevel.playlist);
      expect(resolution.isPlaylistBackground, isTrue);
    });

    test("a playlist background that isn't applied is ignored", () {
      currentSong = song()..paths.background = "cover.jpg";
      currentPlaylist = playlist()..background = "x.jpg";
      expect(SettingsResolver.resolveBackground().value, "cover.jpg");
    });

    test(
      "the song's override for the playlist beats the playlist background",
      () {
        final pl = playlist()
          ..background = "pl.jpg"
          ..applyBackground = true;
        currentPlaylist = pl;
        currentSong = song()
          ..paths.background = "cover.jpg"
          ..playlistSettings[pl.id] = (SongSettings()
            ..paths = SongPaths(background: "alt.png"));
        final resolution = SettingsResolver.resolveBackground();
        expect(resolution.value, "alt.png");
        expect(resolution.level, SettingsLevel.playlist);
        expect(resolution.isPlaylistBackground, isFalse);
      },
    );

    test("the storyboard beats everything", () {
      currentPlaylist = playlist()
        ..background = "pl.jpg"
        ..applyBackground = true;
      currentSong = song()..paths.background = "cover.jpg";
      currentStoryboard = {"background": "story.png"};
      final resolution = SettingsResolver.resolveBackground();
      expect(resolution.value, "story.png");
      expect(resolution.level, SettingsLevel.storyboard);
    });
  });

  group("visualizer options", () {
    test("playlist, song, global, then the declared default", () {
      final pl = playlist();
      currentPlaylist = pl;
      currentSong = song();
      expect(SettingsResolver.explainVisualizerOption("orb", "size"), (
        value: 300,
        level: SettingsLevel.defaults,
      ));

      global["visualizerStyleOptions"] = {
        "orb": {"size": 100},
      };
      expect(SettingsResolver.explainVisualizerOption("orb", "size"), (
        value: 100,
        level: SettingsLevel.global,
      ));

      currentSong!.settings.visualizerStyleOptions = {
        "orb": {"size": 200},
      };
      expect(SettingsResolver.explainVisualizerOption("orb", "size"), (
        value: 200,
        level: SettingsLevel.song,
      ));

      currentSong!.playlistSettings[pl.id] = SongSettings()
        ..visualizerStyleOptions = {
          "orb": {"size": 0},
        };
      expect(SettingsResolver.explainVisualizerOption("orb", "size"), (
        value: 0,
        level: SettingsLevel.playlist,
      ));
    });

    test("each option key inherits on its own", () {
      currentSong = song();
      currentSong!.settings.visualizerStyleOptions = {
        "orb": {"size": 200},
      };
      global["visualizerStyleOptions"] = {
        "orb": {"thickness": 4},
      };
      expect(
        SettingsResolver.explainVisualizerOption("orb", "thickness").level,
        SettingsLevel.global,
      );
    });
  });

  group("visualizer colour from the background", () {
    const fromBackground = "visualizerColorFromBackground";

    test("the background's colour replaces the global colour when on", () {
      global[fromBackground] = true;
      global["visualizerColor"] = "#00ff00";
      backgroundColor = "#ff0000";
      expect(SettingsResolver.explain(ResolverKeys.visualizerColor), (
        value: "#ff0000",
        level: SettingsLevel.background,
      ));
    });

    test("the background's colour replaces the theme colour when on", () {
      global[fromBackground] = true;
      themeColor = "#123456";
      backgroundColor = "#ff0000";
      expect(SettingsResolver.resolve(ResolverKeys.visualizerColor), "#ff0000");
    });

    test("off or unset leaves the global colour alone", () {
      global["visualizerColor"] = "#00ff00";
      backgroundColor = "#ff0000";
      expect(SettingsResolver.resolve(ResolverKeys.visualizerColor), "#00ff00");

      global[fromBackground] = false;
      expect(SettingsResolver.resolve(ResolverKeys.visualizerColor), "#00ff00");
    });

    test("a song's own colour wins over the background", () {
      global[fromBackground] = true;
      backgroundColor = "#ff0000";
      currentSong = song()..settings.visualizerColor = "#0000ff";
      expect(SettingsResolver.explain(ResolverKeys.visualizerColor), (
        value: "#0000ff",
        level: SettingsLevel.song,
      ));
    });

    test("a playlist's colour for the song wins over the background", () {
      global[fromBackground] = true;
      backgroundColor = "#ff0000";
      final pl = playlist();
      currentPlaylist = pl;
      currentSong = song()
        ..playlistSettings[pl.id] = (SongSettings()
          ..visualizerColor = "#abcdef");
      expect(SettingsResolver.explain(ResolverKeys.visualizerColor), (
        value: "#abcdef",
        level: SettingsLevel.playlist,
      ));
    });

    test("a storyboard's colour wins over the background", () {
      global[fromBackground] = true;
      backgroundColor = "#ff0000";
      currentSong = song()..settings.visualizerColor = "#0000ff";
      currentStoryboard = {"visualizerColor": "#ffff00"};
      expect(SettingsResolver.explain(ResolverKeys.visualizerColor), (
        value: "#ffff00",
        level: SettingsLevel.storyboard,
      ));
    });

    test("a missing colour falls back to the global setting", () {
      global[fromBackground] = true;
      global["visualizerColor"] = "#00ff00";
      expect(SettingsResolver.explain(ResolverKeys.visualizerColor), (
        value: "#00ff00",
        level: SettingsLevel.global,
      ));
    });

    test("only the visualizer colour follows the background", () {
      global[fromBackground] = true;
      backgroundColor = "#ff0000";
      expect(
        SettingsResolver.resolve(ResolverKeys.rainfallColor),
        isNot("#ff0000"),
      );
    });
  });

  test("snapshot resolves every key by name", () {
    global["backgroundDim"] = 25;
    currentSong = song()..settings.visualizerGlow = true;
    final snapshot = SettingsResolver.snapshot();
    expect(snapshot.length, ResolverKeys.all.length);
    expect(snapshot["backgroundDim"], 25);
    expect(snapshot["visualizerGlow"], isTrue);
    expect(snapshot["visualizerColor"], "#ffffff");
    expect(snapshot["background"], isNull);
  });
}
