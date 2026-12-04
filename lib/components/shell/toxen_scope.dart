import "package:material_ui/material_ui.dart";

import "../../toxen/import/toxen3_importer.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/storyboard/storyboard_runtime.dart";
import "../../toxen/subtitles/subtitles_controller.dart";
import "shell_controller.dart";

/// The instance services the UI needs, created once by `toxen_app.dart`
/// from `StartupResult` (or by `tool/parity_screens/` with a silent engine).
final class ToxenServices {
  /// Creates the services.
  ToxenServices({
    required this.platform,
    required this.player,
    required this.importer,
    required this.subtitles,
    required this.storyboard,
    required this.shell,
  });

  /// Creates the services that don't come from startup and calls their
  /// `init`.
  factory ToxenServices.create({
    required ToxenPlatform platform,
    required MusicPlayerController player,
    required Toxen3Importer importer,
  }) {
    return ToxenServices(
      platform: platform,
      player: player,
      importer: importer,
      subtitles: SubtitlesController(player)..init(),
      storyboard: StoryboardRuntime(player)..init(),
      shell: ShellController(),
    );
  }

  final ToxenPlatform platform;
  final MusicPlayerController player;
  final Toxen3Importer importer;
  final SubtitlesController subtitles;
  final StoryboardRuntime storyboard;
  final ShellController shell;

  /// Frees the controllers created by [ToxenServices.create].
  void dispose() {
    subtitles.dispose();
    storyboard.dispose();
    shell.dispose();
  }
}

/// Hands [ToxenServices] down the tree: `ToxenScope.of(context).player`.
///
/// Never notifies; widgets bind to the controllers themselves with
/// `ListenableBuilder`. This replaces passing the player through every
/// constructor (Phase 3) now that the tree is deep.
class ToxenScope extends InheritedWidget {
  /// Provides [services] to [child].
  const ToxenScope({super.key, required this.services, required super.child});

  final ToxenServices services;

  /// The nearest services. Throws when there's no [ToxenScope] above.
  static ToxenServices of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<ToxenScope>();
    assert(scope != null, "No ToxenScope above this widget.");
    return scope!.services;
  }

  @override
  bool updateShouldNotify(ToxenScope oldWidget) =>
      !identical(services, oldWidget.services);
}
