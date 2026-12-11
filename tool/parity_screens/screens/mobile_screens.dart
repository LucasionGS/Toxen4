import "dart:async";

import "package:toxen/components/mobile/mobile_queue_sheet.dart";
import "package:toxen/components/mobile/mobile_ui_controller.dart";
import "package:toxen/components/playlist_panel/phone_playlist_pages.dart";
import "package:toxen/components/playlist_panel/playlist_order_list.dart";
import "package:toxen/toxen/playlists.dart";
import "package:toxen/toxen/song_library.dart";

import "../parity_screen.dart";

/// Setups of the screens of the mobile layout, by screen id. The player
/// starts with the panel closed, as the app does. The Now playing mode of
/// `m-hero*` comes from the fixture's `nowPlayingMode` setting.
final Map<String, ParitySetUp> mobileScreens = {
  "m-player": (context) async {},
  "m-panel": (context) async => context.services.shell.openSection("songPanel"),
  "m-grid": (context) async => context.services.shell.openSection("songPanel"),
  "m-list": (context) async => context.services.shell.openSection("songPanel"),
  "m-more-sheet": (context) async =>
      MobileUiController.of(context.services.shell).openSheet(),
  "m-hero": (context) async =>
      MobileUiController.of(context.services.shell).openHero(),
  "m-hero-visualizer": (context) async =>
      MobileUiController.of(context.services.shell).openHero(),
  "m-hero-lyrics": (context) async =>
      MobileUiController.of(context.services.shell).openHero(),
  "m-queue": (context) async {
    final services = context.services;
    final playing = services.player.current?.uid;
    services.player.queue.enqueueAll(
      SongLibrary.songs.where((song) => song.uid != playing).take(5),
    );
    MobileUiController.of(services.shell).openHero();
    // The sheet stays open until the screen is captured
    unawaited(showMobileQueueSheet(context.context));
    await context.settle();
  },
  // Phase M4: the phone settings pages and the phone effects page
  "m-settings-root": (context) async =>
      context.services.shell.openSection("settings"),
  "m-settings-general": (context) async =>
      MobileUiController.of(context.services.shell).openSettingsPage("general"),
  "m-effects": (context) async => context.services.shell.openSection("effects"),
  "m-effects-presets": (context) async =>
      context.services.shell.openSection("effects"),
  "m-playlists": (context) async {
    // Shows the active mark
    Playlists.setActive(Playlists.byId("pPlaylistEvening"));
    context.services.shell.openSection("playlist");
  },
  "m-playlist-page": (context) async {
    PhonePlaylistPages.open(Playlists.byId("pPlaylistEvening"));
    context.services.shell.openSection("playlist");
  },
  "m-playlist-order": (context) async {
    final playlist = Playlists.byId("pPlaylistEvening")!;
    PhonePlaylistPages.open(playlist);
    PlaylistOrderMode.editing.value = playlist;
    context.services.shell.openSection("playlist");
  },
  // Phase M5: system insets, a phone on its side and a tablet. The insets
  // come from the fixture; the form factor follows from the size
  "m-edge": (context) async => context.services.shell.openSection("songPanel"),
  "m-land-grid": (context) async =>
      context.services.shell.openSection("songPanel"),
  "m-land-hero": (context) async =>
      MobileUiController.of(context.services.shell).openHero(),
  "t-home": (context) async => context.services.shell.openSection("songPanel"),
  "t-nowplaying": (context) async {},
  "t-visualizer": (context) async {},
  // Foldables: the fold comes from the fixture's `fold`
  "f-tabletop": (context) async {},
  "f-book": (context) async => context.services.shell.openSection("songPanel"),
};
