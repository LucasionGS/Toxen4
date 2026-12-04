import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/backgrounds.dart";
import "package:toxen/toxen/playlist.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/theme/theme_model.dart";

void main() {
  Song song({String? background}) => Song(
    uid: "aZ3kP9qLm2Xc7RtB",
    paths: SongPaths(background: background),
  );
  Playlist playlist({String? background, bool apply = false}) => Playlist(
    id: "Qm4T8wXz1LpR6aVn",
    name: "Chill",
    background: background,
    applyBackground: apply,
  );

  group("backgroundCandidates priority (BG-02)", () {
    test("nothing set falls back to the built-in image", () {
      expect(backgroundCandidates(), [const BuiltInBackgroundSource()]);
    });

    test("song background, then defaults, theme and built-in", () {
      final s = song(background: "bg.png");
      final theme = ThemeModel(name: "Night", backgroundImage: "back.jpg");
      final candidates = backgroundCandidates(
        song: s,
        defaultBackgrounds: ["/images/a.png", "/images/b.png"],
        theme: theme,
      );
      expect(candidates, [
        SongBackgroundSource(s, "bg.png"),
        const DefaultBackgroundSource("/images/a.png"),
        ThemeBackgroundSource(theme, "back.jpg"),
        const BuiltInBackgroundSource(),
      ]);
    });

    test("storyboard background beats the song's", () {
      final s = song(background: "bg.png");
      final candidates = backgroundCandidates(
        song: s,
        storyboard: {"background": "storm.png"},
      );
      expect(candidates.first, SongBackgroundSource(s, "storm.png"));
    });

    test("an empty storyboard value inherits", () {
      final s = song(background: "bg.png");
      final candidates = backgroundCandidates(
        song: s,
        storyboard: {"background": ""},
      );
      expect(candidates.first, SongBackgroundSource(s, "bg.png"));
    });

    test("applied playlist background beats storyboard and song", () {
      final s = song(background: "bg.png");
      final candidates = backgroundCandidates(
        song: s,
        playlist: playlist(background: "evening.jpg", apply: true),
        storyboard: {"background": "storm.png"},
      );
      expect(candidates.first, const PlaylistBackgroundSource("evening.jpg"));
      expect(
        (candidates.first as PlaylistBackgroundSource).relPath,
        ".playlistBackgrounds/evening.jpg",
      );
    });

    test("a playlist that doesn't apply its background is skipped", () {
      final s = song(background: "bg.png");
      final candidates = backgroundCandidates(
        song: s,
        playlist: playlist(background: "evening.jpg"),
      );
      expect(candidates.first, SongBackgroundSource(s, "bg.png"));
    });

    test("the song's background for the playlist beats everything", () {
      final s = song(background: "bg.png");
      final pl = playlist(background: "evening.jpg", apply: true);
      s.playlistSettings[pl.id] = SongSettings()
        ..paths = SongPaths(background: "chill.png");
      final candidates = backgroundCandidates(
        song: s,
        playlist: pl,
        storyboard: {"background": "storm.png"},
      );
      expect(candidates.first, SongBackgroundSource(s, "chill.png"));
    });

    test("the playlist-song background applies without applyBackground", () {
      final s = song();
      final pl = playlist();
      s.playlistSettings[pl.id] = SongSettings()
        ..paths = SongPaths(background: "chill.png");
      expect(
        backgroundCandidates(song: s, playlist: pl).first,
        SongBackgroundSource(s, "chill.png"),
      );
    });

    test("the playlist background shows without a song", () {
      expect(
        backgroundCandidates(
          playlist: playlist(background: "evening.jpg", apply: true),
        ).first,
        const PlaylistBackgroundSource("evening.jpg"),
      );
    });

    test("a storyboard background needs a song", () {
      expect(backgroundCandidates(storyboard: {"background": "storm.png"}), [
        const BuiltInBackgroundSource(),
      ]);
    });

    test("a theme without an image adds nothing", () {
      expect(backgroundCandidates(theme: ThemeModel(name: "Plain")), [
        const BuiltInBackgroundSource(),
      ]);
    });

    test("blank default entries are skipped", () {
      expect(
        backgroundCandidates(defaultBackgrounds: ["", "  ", "/b.png"]).first,
        const DefaultBackgroundSource("/b.png"),
      );
    });

    test("a saved song (new hash) is another image", () {
      final s = song(background: "bg.png")..hash = "one";
      final before = SongBackgroundSource(s, "bg.png").key;
      s.hash = "two";
      expect(SongBackgroundSource(s, "bg.png").key, isNot(before));
    });

    test("URLs are told apart from paths", () {
      expect(const DefaultBackgroundSource("https://x/y.png").isUrl, isTrue);
      expect(const DefaultBackgroundSource("txs://x/y.png").isUrl, isTrue);
      expect(const DefaultBackgroundSource("/home/a/y.png").isUrl, isFalse);
      expect(const DefaultBackgroundSource(r"C:\a\y.png").isUrl, isFalse);
    });
  });

  group("default background pick (BG-03)", () {
    // Expected values from Toxen3's hash run in JavaScript (Deno)
    test("matches Toxen3's hash", () {
      expect(stableBackgroundIndex("pAuroraDrift0001", 0, 3), 0);
      expect(stableBackgroundIndex("pAuroraDrift0001", 1, 3), 0);
      expect(stableBackgroundIndex("pAuroraDrift0001", 5, 7), 3);
      expect(stableBackgroundIndex("global", 0, 4), 1);
      expect(stableBackgroundIndex("global", 2, 5), 4);
      expect(stableBackgroundIndex("pGlassOrchard004", 3, 10), 9);
      expect(stableBackgroundIndex("z" * 40, 1000, 13), 8);
      expect(stableBackgroundIndex("héllo wörld", 7, 9), 1);
    });

    test("shuffle picks by the song uid and history index", () {
      final s = Song(uid: "pGlassOrchard004");
      final list = [for (var i = 0; i < 10; i++) "/bg/$i.png"];
      final candidates = backgroundCandidates(
        song: s,
        defaultBackgrounds: list,
        shuffleDefaults: true,
        historyIndex: 3,
      );
      expect(candidates.first, const DefaultBackgroundSource("/bg/9.png"));
    });

    test("shuffle without a song seeds with \"global\"", () {
      final candidates = backgroundCandidates(
        defaultBackgrounds: ["/0", "/1", "/2", "/3"],
        shuffleDefaults: true,
      );
      expect(candidates.first, const DefaultBackgroundSource("/1"));
    });

    test("the pick is stable for the same inputs", () {
      final first = stableBackgroundIndex("pAuroraDrift0001", 4, 6);
      for (var i = 0; i < 5; i++) {
        expect(stableBackgroundIndex("pAuroraDrift0001", 4, 6), first);
      }
    });

    test("no backgrounds gives index 0", () {
      expect(stableBackgroundIndex("x", 0, 0), 0);
    });
  });

  group("backgroundDim (BG-04, VIS-12)", () {
    test("static dim without dynamic lighting", () {
      final dim = backgroundDim(
        baseDim: 0.5,
        dynLight: 0.3,
        dynamicLighting: false,
      );
      expect(dim.alpha, 0.5);
      expect(dim.isTinted, isFalse);
      expect(dim.dynamicDim, closeTo(0.2, 1e-12));
    });

    test("dynamic lighting lowers the dim with the level", () {
      final dim = backgroundDim(
        baseDim: 0.5,
        dynLight: 0.3,
        dynamicLighting: true,
      );
      expect(dim.alpha, closeTo(0.2, 1e-12));
      expect(dim.isTinted, isFalse);
    });

    test("past zero the overlay tints at half the overshoot", () {
      final dim = backgroundDim(
        baseDim: 0.25,
        dynLight: 0.75,
        dynamicLighting: true,
      );
      expect(dim.isTinted, isTrue);
      expect(dim.alpha, closeTo(0.25, 1e-12));
      expect(dim.dynamicDim, closeTo(-0.5, 1e-12));
    });

    test("exactly zero stays black", () {
      final dim = backgroundDim(
        baseDim: 0.4,
        dynLight: 0.4,
        dynamicLighting: true,
      );
      expect(dim.isTinted, isFalse);
      expect(dim.alpha, 0);
    });
  });

  group("BackgroundSwap (BG-05)", () {
    const a = DefaultBackgroundSource("/a.png");
    const b = DefaultBackgroundSource("/b.png");
    const builtIn = BuiltInBackgroundSource();

    test("loads the best candidate and shows it once loaded", () {
      final swap = BackgroundSwap();
      expect(swap.request([a, builtIn]), a);
      expect(swap.shown, isNull);
      expect(swap.loaded(a), isTrue);
      expect(swap.shown, a);
      expect(swap.loading, isNull);
    });

    test("the shown image stays while the next one loads", () {
      final swap = BackgroundSwap()..request([a, builtIn]);
      swap.loaded(a);
      expect(swap.request([b, builtIn]), b);
      expect(swap.shown, a);
      expect(swap.loaded(b), isTrue);
      expect(swap.shown, b);
    });

    test("a failed candidate falls through to the next", () {
      final swap = BackgroundSwap();
      expect(swap.request([a, b, builtIn]), a);
      expect(swap.failed(a), b);
      expect(swap.failed(b), builtIn);
      expect(swap.loaded(builtIn), isTrue);
      expect(swap.shown, builtIn);
    });

    test("falling through to the shown image stops loading", () {
      final swap = BackgroundSwap()..request([b, builtIn]);
      swap.loaded(b);
      expect(swap.request([a, b, builtIn]), a);
      expect(swap.failed(a), isNull);
      expect(swap.shown, b);
      expect(swap.loading, isNull);
    });

    test("a load the candidates moved past is dropped", () {
      final swap = BackgroundSwap();
      expect(swap.request([a, builtIn]), a);
      expect(swap.request([b, builtIn]), b);
      expect(swap.loaded(a), isFalse);
      expect(swap.shown, isNull);
      expect(swap.failed(a), isNull);
      expect(swap.loaded(b), isTrue);
    });

    test("the same candidates again load nothing", () {
      final swap = BackgroundSwap()..request([a, builtIn]);
      swap.loaded(a);
      expect(swap.request([a, builtIn]), isNull);
    });

    test("candidates whose best is the shown image load nothing", () {
      final swap = BackgroundSwap()..request([a, builtIn]);
      swap.loaded(a);
      expect(swap.request([a, b, builtIn]), isNull);
      expect(swap.loading, isNull);
    });

    test("new candidates retry a source that failed before", () {
      final swap = BackgroundSwap()..request([a, builtIn]);
      swap.failed(a);
      swap.loaded(builtIn);
      expect(swap.request([a, b, builtIn]), a);
    });
  });
}
