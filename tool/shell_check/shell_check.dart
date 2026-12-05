// Scripted run of the app shell: opens and closes every sidepanel section,
// resizes the panel and reloads the settings, switches the panel side,
// waits for idle, toggles the panel, checks the interaction mode rules,
// drag-to-scroll and the section scroll memory, and prints what happened.
//
// Build: flutter build linux -t tool/shell_check/shell_check.dart
// Run:   tool/shell_check/run.sh (builds, then runs under Xvfb with the
//        scratch home and the silent ALSA device)
//
// Writes only under build/shell_check/ and refuses to run when HOME isn't
// inside build/. Nothing plays: the engine is the parity screens' silent
// one. Pointer input is sent through the gesture binding, so the real
// resizer and drag recognizers handle it.
import "dart:async";
import "dart:io";
import "dart:typed_data";

import "package:flutter/gestures.dart";
import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/components/sidepanel/sidepanel_content.dart";
import "package:toxen/components/sidepanel/sidepanel_resizer.dart";
import "package:toxen/components/sidepanel/sidepanel_section.dart";
import "package:toxen/components/sidepanel/sidepanel_sections.dart";
import "package:toxen/components/sidepanel/sidepanel_strip.dart";
import "package:toxen/helpers/drag_scroll_physics.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/interaction_mode.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/settings.dart";

import "../parity_screens/silent_audio_engine.dart";

const _workFolder = "build/shell_check";
const _settle = Duration(milliseconds: 900);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var code = 1;
  try {
    code = await _Check().run();
  } on Object catch (error, stack) {
    stderr.writeln("shell_check failed: $error\n$stack");
  }
  await stdout.flush();
  exit(code);
}

final class _Check {
  late ToxenServices _services;
  late IoFolderAccess _appFolder;
  late String _library;
  var _failures = 0;
  final _clock = Stopwatch()..start();
  var _pointer = 100;

  Future<int> run() async {
    _checkScratchHome();
    final work = p.absolute(_workFolder);
    final appData = Directory(p.join(work, "appdata"));
    if (await appData.exists()) await appData.delete(recursive: true);
    await appData.create(recursive: true);
    _library = p.join(work, "library");
    await Directory(_library).create(recursive: true);
    _appFolder = IoFolderAccess(appData.path);
    await Settings.load(_appFolder, defaultLibraryDirectory: _library);

    final platform = ToxenPlatform.create();
    await platform.init();
    _services = await _createServices(platform);
    runApp(ToxenRoot(services: _services, layout: ShellLayout.desktop));
    await _wait();
    _log("body ${_fmt(_bodySize())}, panel ${_fmt(_panelRect())}");

    await _sections();
    await _resizeAndReload(platform);
    await _rightSide();
    await _idle();
    await _toggle();
    await _modes();
    await _dragScroll();
    _log(_failures == 0 ? "ALL OK" : "$_failures FAILED");
    return _failures == 0 ? 0 : 1;
  }

  //#region Steps

  Future<void> _sections() async {
    _log("-- sections");
    for (final section in visibleSidepanelSections) {
      _services.shell.openSection(section.id);
      await _wait();
      final mounted = _find<SidepanelContent>()?.widget as SidepanelContent?;
      _expect(
        "open ${section.id}",
        mounted?.section.id == section.id && _services.shell.isPanelOpen,
        "panel ${_fmt(_panelRect())}, content ${mounted?.section.id}",
      );
      _services.shell.closePanel();
      await _wait();
      _expect(
        "close ${section.id}",
        !_services.shell.isPanelOpen &&
            (_panelRect()?.width ?? 0).round() == 67,
        "panel ${_fmt(_panelRect())}",
      );
    }
  }

  Future<void> _resizeAndReload(ToxenPlatform platform) async {
    _log("-- resize (left panel)");
    _services.shell.openPanel();
    await _wait();
    final before = _panelRect()!;
    final grip = _centerOf<SidepanelResizer>()!;
    await _mouseDrag(grip, grip + const Offset(-180, 0));
    await _wait();
    final after = _panelRect()!;
    _expect(
      "drag resizer 180 px left",
      (before.width - after.width - 180).abs() < 1,
      "width ${before.width} -> ${after.width}, saved "
          "${Settings.get(SettingKeys.panelWidth)}",
    );

    await Settings.save();
    await Settings.load(_appFolder, defaultLibraryDirectory: _library);
    await _restart(platform);
    _services.shell.openPanel();
    await _wait();
    _expect(
      "width kept after reload",
      (_panelRect()!.width - after.width).abs() < 1,
      "width ${_panelRect()!.width}",
    );

    final grip2 = _centerOf<SidepanelResizer>()!;
    await _mouseDoubleClick(grip2);
    await _wait();
    _expect(
      "double-click resets to half",
      (_panelRect()!.width - _bodySize().width / 2).abs() < 1,
      "width ${_panelRect()!.width}",
    );
  }

  Future<void> _rightSide() async {
    _log("-- right side");
    Settings.set(SettingKeys.panelDirection, "right");
    await _wait();
    final rect = _panelRect()!;
    _expect(
      "panel on the right",
      (rect.right - _bodySize().width).abs() < 1,
      "panel ${_fmt(rect)}",
    );
    final grip = _centerOf<SidepanelResizer>()!;
    _expect(
      "resizer on the inner (left) edge",
      grip.dx < rect.left + 10,
      "resizer at x ${grip.dx.toStringAsFixed(1)}",
    );
    await _mouseDrag(grip, grip + const Offset(-100, 0));
    await _wait();
    _expect(
      "drag left widens a right panel (B-12)",
      (_panelRect()!.width - rect.width - 100).abs() < 1,
      "width ${rect.width} -> ${_panelRect()!.width}",
    );
    Settings.set(SettingKeys.panelDirection, "left");
    Settings.set(SettingKeys.panelVerticalTransition, true);
    _services.shell.closePanel();
    await _wait();
    _expect(
      "vertical: closed panel has no height",
      _panelRect()!.height == 0,
      "panel ${_fmt(_panelRect())}",
    );
    _services.shell.openPanel();
    await _wait();
    _expect(
      "vertical: open panel fills the body",
      _panelRect()!.height == _bodySize().height,
      "panel ${_fmt(_panelRect())}",
    );
    Settings.set(SettingKeys.panelVerticalTransition, false);
    _services.shell.closePanel();
    await _wait();
  }

  Future<void> _idle() async {
    _log("-- idle");
    final shell = _services.shell;
    shell.isIdleDetectionEnabled = true;
    await _mouseMove(const Offset(600, 300));
    final start = _clock.elapsed;
    _expect("active after a move", !shell.isIdle.value, "");
    final idle = Completer<Duration>();
    void listener() {
      if (shell.isIdle.value && !idle.isCompleted) {
        idle.complete(_clock.elapsed - start);
      }
    }

    shell.isIdle.addListener(listener);
    final after = await idle.future.timeout(const Duration(seconds: 6));
    shell.isIdle.removeListener(listener);
    await _wait();
    final seconds = after.inMilliseconds / 1000;
    _expect(
      "idle 3-4 s after the last move",
      seconds >= 3 && seconds <= 4.2,
      "idle after ${seconds.toStringAsFixed(2)} s, strip opacity "
          "${_stripOpacity()}",
    );
    await _mouseMove(const Offset(610, 300));
    await _wait();
    _expect(
      "move wakes it",
      !shell.isIdle.value && _stripOpacity() > 0.9,
      "strip opacity ${_stripOpacity()}",
    );
    shell.isIdleDetectionEnabled = false;
  }

  Future<void> _toggle() async {
    _log("-- toggle (what Esc runs; the key binding is P6)");
    final shell = _services.shell;
    shell.togglePanel();
    await _wait();
    _expect("toggle opens", shell.isPanelOpen, "panel ${_fmt(_panelRect())}");
    await _mouseClick(Offset(_bodySize().width - 50, 300));
    await _wait();
    _expect(
      "backdrop click closes",
      !shell.isPanelOpen,
      "panel ${_fmt(_panelRect())}",
    );
    shell.togglePanel();
    shell.togglePanel();
    await _wait();
    _expect("toggle twice stays closed", !shell.isPanelOpen, "");
  }

  Future<void> _modes() async {
    _log("-- modes");
    final shell = _services.shell;
    _expect(
      "theme editor mode",
      shell.setMode(InteractionMode.themeEditor) &&
          shell.section == "themeEditor" &&
          shell.isPanelOpen,
      "section ${shell.section}",
    );
    shell.openSection("settings");
    _expect(
      "sections refused in theme editor",
      shell.section == "themeEditor",
      "toast: ${Notify.notifications.value.lastOrNull?.message}",
    );
    _expect(
      "storyboard refused while theme editing",
      !shell.setMode(InteractionMode.storyboardEditor),
      "mode ${shell.mode.name}",
    );
    shell.setMode(InteractionMode.player);
    shell.setMode(InteractionMode.subtitlesEditor);
    await _wait();
    _expect(
      "subtitle editor hides the panel",
      shell.isPanelHidden && _find<SidepanelStrip>() == null,
      "strip mounted: ${_find<SidepanelStrip>() != null}",
    );
    shell.setMode(InteractionMode.player);
    await _wait();
    _expect(
      "player mode shows Music",
      shell.section == "songPanel" && _find<SidepanelStrip>() != null,
      "section ${shell.section}",
    );
    Notify.notifications.value.toList().forEach(Notify.dismiss);
  }

  Future<void> _dragScroll() async {
    _log("-- drag to scroll and scroll memory");
    var taps = 0;
    final section = SidepanelSection(
      id: "shellCheck",
      title: "Check",
      icon: "list",
      builder: (context) => ListView.builder(
        itemCount: 200,
        itemExtent: 40,
        itemBuilder: (context, i) =>
            GestureDetector(onTap: () => taps++, child: Text("Row $i")),
      ),
    );
    final navigator = Navigator.of(_shellContext());
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => Material(
            child: SidepanelContent(section: section, animate: false),
          ),
        ),
      ),
    );
    await _wait();
    final list = _scrollPosition()!;
    final at = Offset(_bodySize().width / 2, 400);

    await _mouseClick(at, jitter: 3);
    _expect("3 px click still taps", taps == 1, "taps $taps");

    await _mouseDrag(at, at + const Offset(0, -150), steps: 10);
    final dragged = list.pixels;
    await Future<void>.delayed(const Duration(seconds: 2));
    _expect(
      "drag scrolls the whole distance, then glides",
      (dragged - 150).abs() < 1 && list.pixels > dragged + 20,
      "after drag ${dragged.toStringAsFixed(1)}, after glide "
          "${list.pixels.toStringAsFixed(1)}",
    );
    _expect("a drag doesn't tap", taps == 1, "taps $taps");

    final held = list.pixels;
    await _mouseDrag(
      at,
      at + const Offset(0, -100),
      steps: 10,
      holdBeforeUp: DragScrollPhysics.staleAfter * 2,
    );
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _expect(
      "held still before release: no glide",
      (list.pixels - held - 100).abs() < 1,
      "${held.toStringAsFixed(1)} -> ${list.pixels.toStringAsFixed(1)}",
    );

    final remembered = list.pixels;
    navigator.pop();
    await _wait();
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => Material(
            child: SidepanelContent(section: section, animate: false),
          ),
        ),
      ),
    );
    await _wait();
    _expect(
      "scroll offset restored on remount",
      (_scrollPosition()!.pixels - remembered).abs() < 1,
      "remembered ${remembered.toStringAsFixed(1)}, restored "
          "${_scrollPosition()!.pixels.toStringAsFixed(1)}",
    );

    Settings.set(SettingKeys.dragToScroll, false);
    await _wait();
    final before = _scrollPosition()!.pixels;
    await _mouseDrag(at, at + const Offset(0, -100), steps: 10);
    await _wait();
    _expect(
      "dragToScroll off: no scrolling",
      _scrollPosition()!.pixels == before,
      "${_scrollPosition()!.pixels}",
    );
    navigator.pop();
    await _wait();
  }

  //#endregion

  //#region Helpers

  Future<ToxenServices> _createServices(ToxenPlatform platform) async {
    final engine = SilentAudioEngine(Uint8List(256));
    await engine.init();
    final player = MusicPlayerController(
      engine: engine,
      mediaTools: const NoMediaTools(),
    );
    await player.init();
    final services = ToxenServices.create(
      platform: platform,
      player: player,
      importer: Toxen3Importer(platform),
    );
    services.shell.isIdleDetectionEnabled = false;
    return services;
  }

  Future<void> _restart(ToxenPlatform platform) async {
    final old = _services;
    _services = await _createServices(platform);
    runApp(
      KeyedSubtree(
        key: UniqueKey(),
        child: ToxenRoot(services: _services, layout: ShellLayout.desktop),
      ),
    );
    await _wait();
    old.dispose();
    old.player.dispose();
    await old.player.engine.dispose();
  }

  Future<void> _wait([Duration duration = _settle]) async {
    await Future<void>.delayed(duration);
    await WidgetsBinding.instance.endOfFrame;
  }

  void _log(String line) => stdout.writeln(line);

  /// A rect or size as numbers; their `toString` is stripped in release
  /// builds.
  String _fmt(Object? value) => switch (value) {
    Rect r =>
      "(${r.left.toStringAsFixed(1)}, ${r.top.toStringAsFixed(1)}) "
          "${r.width.toStringAsFixed(1)}x${r.height.toStringAsFixed(1)}",
    Size s => "${s.width.toStringAsFixed(1)}x${s.height.toStringAsFixed(1)}",
    _ => "$value",
  };

  void _expect(String what, bool ok, String detail) {
    if (!ok) _failures++;
    _log("${ok ? "ok  " : "FAIL"} $what${detail.isEmpty ? "" : ": $detail"}");
  }

  Element? _find<T extends Widget>() {
    Element? found;
    void visit(Element element) {
      if (found != null) return;
      if (element.widget is T) {
        found = element;
        return;
      }
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
    return found;
  }

  BuildContext _shellContext() => _find<ToxenShell>()!;

  Size _bodySize() {
    final box = _find<ToxenShell>()!.renderObject! as RenderBox;
    return Size(box.size.width, box.size.height - 32);
  }

  /// The panel's clip box, from the strip up, in global coordinates.
  Rect? _panelRect() {
    RenderObject? node = _find<SidepanelStrip>()?.renderObject;
    while (node != null && node is! RenderClipRRect) {
      node = node.parent;
    }
    if (node is! RenderClipRRect) return null;
    final origin = node.localToGlobal(Offset.zero);
    return (origin & node.size).shift(const Offset(0, -32));
  }

  double _stripOpacity() {
    RenderObject? node = _find<SidepanelStrip>()?.renderObject;
    while (node != null && node is! RenderAnimatedOpacity) {
      node = node.parent;
    }
    return node is RenderAnimatedOpacity ? node.opacity.value : -1;
  }

  /// The position of the check section's list, under its content host.
  ScrollPosition? _scrollPosition() {
    Element? host;
    void findHost(Element element) {
      if (host != null) return;
      final widget = element.widget;
      if (widget is SidepanelContent && widget.section.id == "shellCheck") {
        host = element;
        return;
      }
      element.visitChildren(findHost);
    }

    ScrollableState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is ScrollableState) {
        found = element.state as ScrollableState;
        return;
      }
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(findHost);
    host?.visitChildren(visit);
    return found?.position;
  }

  Offset? _centerOf<T extends Widget>() {
    final box = _find<T>()?.renderObject as RenderBox?;
    if (box == null) return null;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  Duration get _now => _clock.elapsed;

  void _send(PointerEvent event) =>
      GestureBinding.instance.handlePointerEvent(event);

  Future<void> _mouseMove(Offset to) async {
    _send(
      PointerHoverEvent(
        timeStamp: _now,
        kind: PointerDeviceKind.mouse,
        position: to,
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _mouseClick(Offset at, {double jitter = 0}) async {
    final pointer = ++_pointer;
    _send(
      PointerDownEvent(
        timeStamp: _now,
        pointer: pointer,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
        position: at,
      ),
    );
    if (jitter > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      _send(
        PointerMoveEvent(
          timeStamp: _now,
          pointer: pointer,
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryMouseButton,
          position: at + Offset(0, jitter),
          delta: Offset(0, jitter),
        ),
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 16));
    _send(
      PointerUpEvent(
        timeStamp: _now,
        pointer: pointer,
        kind: PointerDeviceKind.mouse,
        position: at + Offset(0, jitter),
      ),
    );
    // Lets a pending double-tap recognizer give up and fire the tap
    await _wait(kDoubleTapTimeout + const Duration(milliseconds: 100));
  }

  Future<void> _mouseDoubleClick(Offset at) async {
    for (var i = 0; i < 2; i++) {
      final pointer = ++_pointer;
      _send(
        PointerDownEvent(
          timeStamp: _now,
          pointer: pointer,
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryMouseButton,
          position: at,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      _send(
        PointerUpEvent(
          timeStamp: _now,
          pointer: pointer,
          kind: PointerDeviceKind.mouse,
          position: at,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
  }

  Future<void> _mouseDrag(
    Offset from,
    Offset to, {
    int steps = 12,
    Duration holdBeforeUp = Duration.zero,
  }) async {
    final pointer = ++_pointer;
    _send(
      PointerDownEvent(
        timeStamp: _now,
        pointer: pointer,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
        position: from,
      ),
    );
    var last = from;
    for (var i = 1; i <= steps; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final next = Offset.lerp(from, to, i / steps)!;
      _send(
        PointerMoveEvent(
          timeStamp: _now,
          pointer: pointer,
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryMouseButton,
          position: next,
          delta: next - last,
        ),
      );
      last = next;
    }
    if (holdBeforeUp > Duration.zero) {
      await Future<void>.delayed(holdBeforeUp);
    }
    _send(
      PointerUpEvent(
        timeStamp: _now,
        pointer: pointer,
        kind: PointerDeviceKind.mouse,
        position: to,
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
  }

  void _checkScratchHome() {
    final build = p.absolute("build");
    for (final name in [
      "HOME",
      "XDG_DATA_HOME",
      "XDG_CONFIG_HOME",
      "XDG_CACHE_HOME",
    ]) {
      final value = Platform.environment[name];
      if (value != null && !p.isWithin(build, p.absolute(value))) {
        throw StateError(
          "Refusing to run with $name=$value: it must be inside $build. Run "
          "through tool/shell_check/run.sh.",
        );
      }
    }
  }

  //#endregion
}
