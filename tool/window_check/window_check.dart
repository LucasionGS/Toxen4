// Runs `DesktopWindowController` against a real (virtual) window and prints
// what the native window did, for checking P6's window rows under Xvfb.
//
//   flutter build linux -t tool/window_check/window_check.dart
//   tool/window_check/window_check.sh
//
// Modes (first argument):
//   state          init, then fullscreen and mini-player round trips
//   resize WxH     init, resize the window, wait for the size to be saved
//   report         init and print the size and the saved size (restart check)
//   close          init, then `close()`; the process should end by itself
//
// Settings live in `build/window_check/appdata`, and the run refuses to start
// when `HOME` is outside `build/`, so the real Toxen data is never touched.
import "dart:async";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/desktop_window_controller.dart";
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/settings.dart";
import "package:window_manager/window_manager.dart";

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  _checkScratchHome();
  final data = Directory(p.absolute("build/window_check/appdata"));
  await data.create(recursive: true);
  await Settings.load(IoFolderAccess(data.path));
  Settings.set(SettingKeys.restoreWindowSize, true);

  runApp(const SizedBox.expand());
  await WidgetsBinding.instance.endOfFrame;

  final window = DesktopWindowController();
  await window.init();
  await Future<void>.delayed(const Duration(milliseconds: 500));
  final native = WindowManager.instance.getCurrent();
  if (native == null) {
    _log("no native window");
    exit(1);
  }

  switch (args.firstOrNull ?? "state") {
    case "state":
      await _state(window, native);
    case "resize":
      await _resize(window, native, args[1]);
    case "report":
      _report("after init", window, native);
    case "close":
      _report("before close", window, native);
      await window.close();
      await Future<void>.delayed(const Duration(seconds: 3));
      _log("still running 3 s after close()");
      exit(1);
    default:
      _log("unknown mode ${args.first}");
      exit(2);
  }
  await stdout.flush();
  exit(0);
}

Future<void> _state(DesktopWindowController window, Window native) async {
  _report("init", window, native);
  await window.toggleFullscreen();
  await Future<void>.delayed(const Duration(milliseconds: 500));
  _report("fullscreen on", window, native);
  await window.toggleFullscreen();
  await Future<void>.delayed(const Duration(milliseconds: 500));
  _report("fullscreen off", window, native);
  await window.toggleMiniplayer();
  await Future<void>.delayed(const Duration(milliseconds: 500));
  _report("mini-player on", window, native);
  await window.toggleMiniplayer();
  await Future<void>.delayed(const Duration(milliseconds: 500));
  _report("mini-player off", window, native);
  await window.toggleMaximize();
  await Future<void>.delayed(const Duration(milliseconds: 500));
  _report("maximize on", window, native);
  await window.toggleMiniplayer();
  await Future<void>.delayed(const Duration(milliseconds: 500));
  _report("mini-player from maximized", window, native);
  await window.toggleMiniplayer();
  await Future<void>.delayed(const Duration(milliseconds: 500));
  _report("mini-player off, maximized back", window, native);
}

Future<void> _resize(
  DesktopWindowController window,
  Window native,
  String size,
) async {
  final parts = size.split("x").map(double.parse).toList();
  native.setSize(Size(parts[0], parts[1]).toNative(), false);
  await Future<void>.delayed(
    DesktopWindowController.sizeSaveDelay + const Duration(seconds: 1),
  );
  _report("after resize to $size", window, native);
}

void _report(String step, DesktopWindowController window, Window native) {
  final size = native.size.toSize();
  final position = native.position.toOffset();
  _log(
    "$step: size=${size.width.round()}x${size.height.round()} "
    "pos=${position.dx.round()},${position.dy.round()} "
    "onTop=${native.isAlwaysOnTop} maximizable=${native.isMaximizable} "
    "nativeFullscreen=${native.isFullScreen} "
    "nativeMaximized=${native.isMaximized} frameless=${native.isFrameless} | "
    "controller fullscreen=${window.isFullscreen} "
    "mini=${window.isMiniplayer} maximized=${window.isMaximized} | "
    "saved=${Settings.get(SettingKeys.windowWidth)}x"
    "${Settings.get(SettingKeys.windowHeight)}",
  );
}

void _log(String line) => stdout.writeln(line);

void _checkScratchHome() {
  final build = p.absolute("build");
  final home = Platform.environment["HOME"];
  if (home == null || !p.isWithin(build, p.absolute(home))) {
    stderr.writeln("Refusing to run: HOME must be inside $build.");
    exit(2);
  }
}
