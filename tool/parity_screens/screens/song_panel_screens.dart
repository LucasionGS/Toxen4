import "dart:async";

import "package:material_ui/material_ui.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/song_panel/song_context_menu.dart";
import "package:toxen/components/song_panel/song_element.dart";
import "package:toxen/components/song_panel/song_menu_actions.dart";
import "package:toxen/components/song_panel/song_panel.dart";
import "package:toxen/components/song_panel/song_selection.dart";
import "package:toxen/toxen/playlists.dart";
import "package:toxen/toxen/song_library.dart";

import "../parity_screen.dart";

/// Setups of the screens of the Music section: list, queue, curved list and the
/// song menu, by screen id.
final Map<String, ParitySetUp> songPanelScreens = {
  "d-music": (context) async {
    await _openMusic(context);
  },
  // Queue: Paper Satellites, then Lantern Season. Selected: Glass Orchard
  "d-music-queue": (context) async {
    SongSelection.shared.clear();
    final queue = context.services.player.queue;
    for (final uid in const ["pPaperSatell0002", "pLanternSeason07"]) {
      queue.enqueue(SongLibrary.getSong(uid)!);
    }
    SongSelection.shared.add(SongLibrary.getSong("pGlassOrchard004")!);
    await _openMusic(context);
  },
  "d-music-grid": (context) async {
    await _openMusic(context);
  },
  // Scrolled 60 px, so the rows curve at both ends
  "d-music-wheel": (context) async {
    await _openMusic(context);
    final scrollable = _find<ScrollableState>(
      context,
      (element) =>
          element is StatefulElement && element.state is ScrollableState,
    );
    scrollable?.position.jumpTo(60);
    await context.settle();
  },
  // Right click on the Glass Orchard row
  "x-song-menu": (context) async {
    SongSelection.shared.clear();
    await _openMusic(context);
    final host = _find<SongContextMenuHostState>(
      context,
      (element) =>
          element is StatefulElement &&
          element.state is SongContextMenuHostState,
    );
    final row = _findElement(
      context,
      (element) =>
          element.widget is SongElement &&
          (element.widget as SongElement).song.uid == "pGlassOrchard004",
    );
    final box = row?.renderObject;
    if (host == null || box is! RenderBox) {
      throw StateError("The Glass Orchard row isn't on screen.");
    }
    final song = SongLibrary.getSong("pGlassOrchard004")!;
    await host.show(
      globalPosition: box.localToGlobal(box.size.center(Offset.zero)),
      title: song.displayName,
      specs: songMenuSpecs(
        songCount: 1,
        inQueue: false,
        playlist: Playlists.active,
        advanced: false,
        canOpenFileManager: false,
      ),
      onSelected: (_) {},
    );
    await context.settle();
  },
};

/// Opens the Music section through the shell. While the shell can't draw a
/// section yet, the panel is shown in a stand-in frame at the place and size
/// the sidepanel gives it.
Future<void> _openMusic(ParityContext context) async {
  final navigator = Navigator.of(context.context);
  context.services.shell.openSection("songPanel");
  await context.settle();
  if (_findElement(context, (element) => element.widget is SongPanel) != null) {
    return;
  }
  final services = context.services;
  unawaited(
    navigator.push<void>(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, _, _) =>
            ToxenScope(services: services, child: const _StandInFrame()),
      ),
    ),
  );
  await context.settle();
}

Element? _findElement(ParityContext context, bool Function(Element) test) {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (test(element)) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}

T? _find<T>(ParityContext context, bool Function(Element) test) {
  final element = _findElement(context, test);
  return element is StatefulElement ? element.state as T : null;
}

/// The sidepanel around the Music section, as Toxen3 draws it at 1280x768:
/// 480 px wide, 160 px from the left, under the 32 px app bar.
class _StandInFrame extends StatelessWidget {
  const _StandInFrame();

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF6B74C4),
                    Color(0xFF7F9BDD),
                    Color(0xFF2BA3B5),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 160,
            top: 32,
            width: 480,
            bottom: 0,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: const DecoratedBox(
                decoration: BoxDecoration(color: Color(0xB8202020)),
                child: SongPanel(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
