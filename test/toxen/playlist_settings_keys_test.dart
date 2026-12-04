import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/playlist_settings_keys.dart";

void main() {
  const chill = (id: "Qm4T8wXz1LpR6aVn", name: "Chill");
  const rock = (id: "Bc8dE1fG2hI3jK4l", name: "Rock");
  const playlists = [chill, rock];

  group("splitPlaylistSettings", () {
    test("a name key moves to the playlist's id", () {
      final result = splitPlaylistSettings({
        "Chill": {"visualizerColor": "#3b82f6"},
      }, playlists);
      expect(result.byId, {
        chill.id: {"visualizerColor": "#3b82f6"},
      });
      expect(result.unmatched, isEmpty);
      expect(result.changed, isTrue);
    });

    test("an id key stays and nothing changes", () {
      final result = splitPlaylistSettings({
        chill.id: {"backgroundDim": 20},
      }, playlists);
      expect(result.byId, {
        chill.id: {"backgroundDim": 20},
      });
      expect(result.changed, isFalse);
    });

    test("an equal name entry is dropped as the id entry's mirror", () {
      final result = splitPlaylistSettings({
        "Chill": {
          "backgroundDim": 20,
          "visualizerStyleOptions": {
            "bars": {"count": 64},
          },
        },
        chill.id: {
          "backgroundDim": 20,
          "visualizerStyleOptions": {
            "bars": {"count": 64},
          },
        },
      }, playlists);
      expect(result.byId.keys, [chill.id]);
      expect(result.unmatched, isEmpty);
      expect(result.changed, isFalse);
    });

    test("a differing name entry is a Toxen3 edit and wins", () {
      final result = splitPlaylistSettings({
        "Chill": {"backgroundDim": 10},
        chill.id: {"backgroundDim": 20},
      }, playlists);
      expect(result.byId, {
        chill.id: {"backgroundDim": 10},
      });
      expect(result.unmatched, isEmpty);
      expect(result.changed, isTrue);
    });

    test("the name entry wins whichever key comes first", () {
      final result = splitPlaylistSettings({
        chill.id: {"backgroundDim": 20},
        "Chill": {"backgroundDim": 10},
      }, playlists);
      expect(result.byId[chill.id], {"backgroundDim": 10});
      expect(result.changed, isTrue);
    });

    test("a key added or removed in Toxen3 counts as a difference", () {
      final added = splitPlaylistSettings({
        chill.id: {"backgroundDim": 20},
        "Chill": {"backgroundDim": 20, "rainfallEffect": true},
      }, playlists);
      expect(added.byId[chill.id], {
        "backgroundDim": 20,
        "rainfallEffect": true,
      });
      final removed = splitPlaylistSettings({
        chill.id: {"backgroundDim": 20, "rainfallEffect": true},
        "Chill": {"backgroundDim": 20},
      }, playlists);
      expect(removed.byId[chill.id], {"backgroundDim": 20});
      expect(removed.changed, isTrue);
    });

    test("a Toxen3 edit survives the next join as both keys", () {
      final split = splitPlaylistSettings({
        chill.id: {"backgroundDim": 20},
        "Chill": {"backgroundDim": 10},
      }, playlists);
      expect(joinPlaylistSettings(split.byId, split.unmatched, playlists), {
        chill.id: {"backgroundDim": 10},
        "Chill": {"backgroundDim": 10},
      });
    });

    test("unknown keys are kept verbatim", () {
      final result = splitPlaylistSettings({
        "Deleted playlist": {"visualizerColor": "#000000"},
        "Rock": {"rainfallEffect": true},
      }, playlists);
      expect(result.unmatched, {
        "Deleted playlist": {"visualizerColor": "#000000"},
      });
      expect(result.byId, {
        rock.id: {"rainfallEffect": true},
      });
    });

    test("non-object values are dropped", () {
      final result = splitPlaylistSettings({
        "Chill": "oops",
        "Other": 5,
        chill.id: null,
      }, playlists);
      expect(result.byId, isEmpty);
      expect(result.unmatched, isEmpty);
      expect(result.changed, isFalse);
    });

    test("a duplicate name goes to the first playlist", () {
      const twin = (id: "Zz9yY8xX7wW6vV5u", name: "Chill");
      final result = splitPlaylistSettings(
        {
          "Chill": {"backgroundDim": 1},
        },
        [chill, twin],
      );
      expect(result.byId.keys, [chill.id]);
    });

    test("without playlists everything is unmatched", () {
      final result = splitPlaylistSettings({
        "Chill": {"backgroundDim": 1},
      }, const []);
      expect(result.unmatched.keys, ["Chill"]);
      expect(result.changed, isFalse);
    });
  });

  group("joinPlaylistSettings", () {
    test("writes id keys and name mirrors", () {
      final result = joinPlaylistSettings(
        {
          chill.id: {"backgroundDim": 20},
        },
        const {},
        playlists,
      );
      expect(result, {
        chill.id: {"backgroundDim": 20},
        "Chill": {"backgroundDim": 20},
      });
    });

    test("a renamed playlist keeps its settings under the new name", () {
      const renamed = (id: "Qm4T8wXz1LpR6aVn", name: "Calm");
      final stored = {
        "Chill": {"backgroundDim": 20},
      };
      final split = splitPlaylistSettings(stored, playlists);
      final result = joinPlaylistSettings(split.byId, split.unmatched, [
        renamed,
        rock,
      ]);
      expect(result, {
        chill.id: {"backgroundDim": 20},
        "Calm": {"backgroundDim": 20},
      });
    });

    test("without mirrors only ids and unmatched entries are written", () {
      final result = joinPlaylistSettings(
        {
          chill.id: {"backgroundDim": 20},
        },
        {
          "Deleted": {"visualizerColor": "#000000"},
        },
        playlists,
        mirrorNames: false,
      );
      expect(result, {
        chill.id: {"backgroundDim": 20},
        "Deleted": {"visualizerColor": "#000000"},
      });
    });

    test("orphans are kept", () {
      final result = joinPlaylistSettings(const {}, {
        "Deleted": {"visualizerColor": "#000000"},
      }, playlists);
      expect(result, {
        "Deleted": {"visualizerColor": "#000000"},
      });
    });

    test(
      "an unmatched entry named like a mirror is replaced by the mirror",
      () {
        final result = joinPlaylistSettings(
          {
            chill.id: {"backgroundDim": 20},
          },
          {
            "Chill": {"backgroundDim": 99},
          },
          playlists,
        );
        expect(result!["Chill"], {"backgroundDim": 20});
      },
    );

    test("empty entries are left out and nothing left returns null", () {
      expect(
        joinPlaylistSettings(
          {chill.id: <String, Object?>{}},
          {"Gone": <String, Object?>{}},
          playlists,
        ),
        isNull,
      );
    });

    test("split then join round trips", () {
      final stored = {
        chill.id: {"backgroundDim": 20},
        "Chill": {"backgroundDim": 20},
        "Deleted": {"visualizerColor": "#000000"},
      };
      final split = splitPlaylistSettings(stored, playlists);
      expect(
        joinPlaylistSettings(split.byId, split.unmatched, playlists),
        stored,
      );
    });
  });
}
