import "package:material_ui/material_ui.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:toxen/theme/toxen_theme_data.dart";
import "package:toxen/theme/toxen_theme_scope.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/platform/window_controller.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song.dart";

import "../../fakes/fake_audio_engine.dart";

/// A phone, or with [isDesktop] a desktop without a window: only what the
/// mobile player widgets read is real.
class PhonePlatform implements ToxenPlatform {
  /// Creates the platform.
  PhonePlatform({this.isDesktop = false});

  final _appData = MemoryFolderAccess();

  @override
  final bool isDesktop;

  @override
  bool get isMobile => !isDesktop;

  @override
  bool get isWeb => false;

  @override
  final WindowController window = NoWindowController();

  @override
  FolderAccess get appData => _appData;

  // The song menu of Now playing asks what the platform can do
  @override
  bool get canOpenFileManager => false;

  @override
  MediaTools get mediaTools => const NoMediaTools();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A player that plays [playing] and counts the skips instead of loading
/// media.
class SpyPlayer extends MusicPlayerController {
  /// Creates a player whose current song is [playing].
  SpyPlayer({this.playing})
    : super(engine: FakeAudioEngine(), mediaTools: const NoMediaTools());

  /// The song `current` reports.
  Song? playing;

  /// How often Next was asked for.
  int nexts = 0;

  /// How often Previous was asked for.
  int previouses = 0;

  /// The songs [playSong] was asked to play, in order.
  final played = <Song>[];

  @override
  Song? get current => playing;

  @override
  Future<void> playNext() async => nexts++;

  @override
  Future<void> playPrev() async => previouses++;

  @override
  Future<void> playSong(Song song, {bool addToHistory = true}) async {
    played.add(song);
  }
}

/// A song with a title and an artist and no media.
Song testSong(String uid, {String? title, String artist = "Artist"}) {
  return Song(
      uid: uid,
      paths: SongPaths(media: "$uid.mp3"),
    )
    ..title = title ?? "Title $uid"
    ..artist = artist;
}

/// Services around [player] for the widgets under test; loads empty settings.
Future<ToxenServices> createTestServices(
  SpyPlayer player, {
  bool isDesktop = false,
}) async {
  await Settings.load(MemoryFolderAccess());
  final platform = PhonePlatform(isDesktop: isDesktop);
  final services = ToxenServices.create(
    platform: platform,
    player: player,
    importer: Toxen3Importer(platform),
  );
  services.shell.isIdleDetectionEnabled = false;
  return services;
}

/// An app with the Toxen theme and [services] over [child], laid out like the
/// real root: scope above the navigator.
Widget testApp(ToxenServices services, Widget child) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: toxenThemeData(ToxenColors.defaults),
    builder: (context, navigator) => ToxenThemeScope(
      child: ToxenScope(services: services, child: navigator!),
    ),
    home: Material(child: child),
  );
}
