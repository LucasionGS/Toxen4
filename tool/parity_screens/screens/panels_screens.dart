import "dart:async";

import "package:toxen/components/notifications/notify.dart";
import "package:toxen/components/playlist_panel/playlist_options_dialog.dart";
import "package:toxen/components/playlist_panel/playlist_order_list.dart";
import "package:toxen/toxen/playlists.dart";

import "../parity_screen.dart";

// "Evening Drive" and "Night Focus" come with the fixture library
const _eveningDrive = "pPlaylistEvening";
const _nightFocus = "pPlaylistFocus01";

// The toasts stay open in Toxen3; here they close well after the capture, and
// the next screen starts by closing what is left
const _toastLifetime = Duration(seconds: 8);

/// Setups of the screens of the Playlist and Effects sections, toasts and
/// dialogs, by screen id.
final Map<String, ParitySetUp> panelsScreens = {
  // "Evening Drive" is the current playlist
  "d-playlist": (context) async {
    Notify.dismissAll();
    Playlists.setActive(Playlists.byId(_eveningDrive));
    context.services.shell.openSection("playlist");
  },
  "d-effects": (context) async {
    Notify.dismissAll();
    context.services.shell.openSection("effects");
  },
  // "Concert Hall" is the active preset, "Late Night" a saved one
  "d-effects-presets": (context) async {
    Notify.dismissAll();
    context.services.shell.openSection("effects");
  },
  // Right click on the "Evening Drive" card
  "x-playlist-options": (context) async {
    Notify.dismissAll();
    final playlist = Playlists.byId(_eveningDrive)!;
    Playlists.setActive(playlist);
    context.services.shell.openSection("playlist");
    unawaited(showPlaylistOptions(context.context, playlist));
  },
  // "Evening Drive" in the Music section, with the order being edited
  "x-playlist-order": (context) async {
    Notify.dismissAll();
    final playlist = Playlists.byId(_eveningDrive)!;
    Playlists.setActive(playlist);
    PlaylistOrderMode.editing.value = playlist;
    context.services.shell.openSection("songPanel");
  },
  // Three toasts: info, warning, error (newest at the bottom)
  "x-toast": (context) async {
    Notify.dismissAll();
    context.services.shell.closePanel();
    Notify.log("Library reloaded: 8 tracks.", expiresIn: _toastLifetime);
    Notify.warn(
      "Paper Satellites has no background image.",
      expiresIn: _toastLifetime,
    );
    Notify.error(
      "Unable to read lyrics.tst: the file is empty.",
      expiresIn: _toastLifetime,
    );
  },
  // Playlist options of "Night Focus", then Delete: the confirm dialog
  "x-confirm": (context) async {
    Notify.dismissAll();
    Playlists.setActive(Playlists.byId(_eveningDrive));
    context.services.shell.openSection("playlist");
    unawaited(
      confirmDeletePlaylist(context.context, Playlists.byId(_nightFocus)!),
    );
  },
};
