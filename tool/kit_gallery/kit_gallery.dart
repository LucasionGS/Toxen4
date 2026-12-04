// Shows every widget of the kit in every state at 1280x768, for checking the
// look against Toxen3 under Xvfb (`docs/phase4-parcels.md`, P2).
//
//   flutter build linux -t tool/kit_gallery/kit_gallery.dart
//   build/linux/x64/release/bundle/toxen --group buttons --shot build/kit_gallery
//
// `--group <id>` picks one group (see [galleryGroups]); without it the
// gallery is an interactive list. `--shot <dir>` writes `<dir>/<id>.png` of
// the group and exits. Hover and open states are driven by synthetic pointer
// events, so the shot shows them without a real mouse.
import "dart:async";
import "dart:io";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:window_manager/window_manager.dart";

import "groups.dart";

const _shotSize = Size(1280, 768);

/// Boundary above the navigator, so overlays (menus, modals) are captured.
final _boundary = GlobalKey();

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  String? option(String name) {
    final index = args.indexOf(name);
    return index >= 0 && index + 1 < args.length ? args[index + 1] : null;
  }

  final group = option("--group");
  final shotDir = option("--shot");
  runApp(_GalleryApp(group: group, shotDir: shotDir));
}

class _GalleryApp extends StatelessWidget {
  const _GalleryApp({this.group, this.shotDir});

  final String? group;
  final String? shotDir;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: "Roboto",
        scaffoldBackgroundColor: ToxenColors.defaults.primaryBg,
        splashFactory: NoSplash.splashFactory,
        highlightColor: const Color(0x00000000),
        extensions: const [ToxenColors.defaults],
      ),
      builder: (context, child) =>
          RepaintBoundary(key: _boundary, child: child),
      home: _Capture(group: group, shotDir: shotDir),
    );
  }
}

class _Capture extends StatefulWidget {
  const _Capture({this.group, this.shotDir});

  final String? group;
  final String? shotDir;

  @override
  State<_Capture> createState() => _CaptureState();
}

class _CaptureState extends State<_Capture> {
  @override
  void initState() {
    super.initState();
    final dir = widget.shotDir;
    final id = widget.group;
    if (dir != null && id != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _shoot(dir, id));
    }
  }

  void _resizeWindow() {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return;
    window.titleBarStyle = TitleBarStyle.hidden;
    window.setSize(_shotSize.toNative(), false);
  }

  Future<void> _shoot(String dir, String id) async {
    final group = galleryGroups.firstWhere(
      (g) => g.id == id,
      orElse: () => throw ArgumentError("Unknown group: $id"),
    );
    _resizeWindow();
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    stdout.writeln("Window ${MediaQuery.sizeOf(context)}");
    await group.drive?.call(context);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    final boundary =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(dir).create(recursive: true);
    await File("$dir/$id.png").writeAsBytes(bytes!.buffer.asUint8List());
    stdout.writeln("Wrote $dir/$id.png");
    await SystemChannels.platform.invokeMethod<void>("SystemNavigator.pop");
    exit(0);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.group;
    final selected = id == null
        ? null
        : galleryGroups.firstWhere((g) => g.id == id);
    return ColoredBox(
      color: ToxenColors.defaults.primaryBg,
      child: selected != null ? selected.builder(context) : const _Index(),
    );
  }
}

class _Index extends StatelessWidget {
  const _Index();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        for (final group in galleryGroups)
          ListTile(
            title: Text(group.title),
            subtitle: Text(group.id),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => Scaffold(body: group.builder(context)),
              ),
            ),
          ),
      ],
    );
  }
}
