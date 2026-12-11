import "dart:async";
import "dart:convert";

import "package:http/http.dart" as http;
import "package:http/testing.dart";
import "package:toxen/components/edit_song/edit_song_session.dart";
import "package:toxen/components/edit_song/lyrics_finder_modal.dart";
import "package:toxen/toxen/integrations/lyrics/lrclib_client.dart";
import "package:toxen/toxen/interaction_mode.dart";

import "../parity_screen.dart";

/// Setups of the screens of Edit song and the theme editor, by screen id.
///
/// Both open through the shell: the song section edits the playing fixture
/// song, and the theme editor mode shows the editor over a new theme. The
/// lyrics finder opens over the player with a fake LRCLIB, so no screen
/// touches the network.
final Map<String, ParitySetUp> editSongScreens = {
  "d-edit-song": (context) async {
    context.services.shell.openSection("editSong");
    await context.settle();
  },
  "l-theme-editor": (context) async {
    context.services.shell.setMode(InteractionMode.themeEditor);
    await context.settle();
  },
  "d-lyrics-finder": _openLyricsFinder,
  "m-lyrics-finder": _openLyricsFinder,
};

Future<void> _openLyricsFinder(ParityContext context) async {
  final song = context.services.player.current;
  if (song == null) return;
  // The modal stays open until the screen is captured
  unawaited(
    showLyricsFinder(
      context.context,
      session: EditSongSession(song),
      client: LrclibClient(MockClient(_fakeLrclib), userAgent: "Toxen4/parity"),
    ),
  );
  await context.settle();
}

Future<http.Response> _fakeLrclib(http.Request request) async {
  if (request.url.path == "/api/get") return http.Response("{}", 404);
  const synced =
      "[00:12.50] Colours fold over the water\n"
      "[00:17.00] Slow light on the glass\n"
      "[00:21.80] Hold on to the drifting sky\n"
      "[00:27.30] Let the evening pass\n"
      "[00:33.00] Colours fold over the water\n"
      "[00:38.40] Slow light on the glass\n";
  const plain =
      "Colours fold over the water\n"
      "Slow light on the glass\n"
      "Hold on to the drifting sky\n"
      "Let the evening pass";
  Map<String, Object?> track(
    int id,
    String album,
    double duration, {
    String? syncedLyrics,
    String? plainLyrics,
    bool instrumental = false,
  }) => {
    "id": id,
    "trackName": "Aurora Drift",
    "artistName": "Nova Lumen",
    "albumName": album,
    "duration": duration,
    "instrumental": instrumental,
    "plainLyrics": plainLyrics,
    "syncedLyrics": syncedLyrics,
  };
  return http.Response(
    jsonEncode([
      track(1, "Night Signal", 222, syncedLyrics: synced, plainLyrics: plain),
      track(2, "Night Signal (Deluxe)", 231, syncedLyrics: synced),
      track(3, "Aurora Drift - Single", 222, plainLyrics: plain),
      track(4, "Aurora Drift (Instrumental)", 219, instrumental: true),
    ]),
    200,
    headers: {"content-type": "application/json"},
  );
}
