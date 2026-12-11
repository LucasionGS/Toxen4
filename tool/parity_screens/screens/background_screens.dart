import "dart:async";

import "package:material_ui/material_ui.dart";
import "package:toxen/components/app_bar/toxen_app_bar.dart";
import "package:toxen/components/background/background_scene.dart";
import "package:toxen/components/background/background_stack.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:toxen/theme/toxen_theme_data.dart";

import "../parity_screen.dart";

/// Setups of the screens of the background stack: dim, floating title and
/// storyboard, by screen id.
///
/// The song and settings come from the JSON. When the shell already mounts a
/// [BackgroundStack], the screen is the app as it stands; otherwise the
/// setup shows the stack under the app bar on a route of its own, which is
/// where the shell puts it.
final Map<String, ParitySetUp> backgroundScreens = {
  "x-background-dim": _showBackground,
  "x-background-colors": _showBackground,
  "x-floating-title": _showBackground,
  "x-storyboard": (context) async {
    await _waitForStoryboard(context);
    await _showBackground(context);
  },
};

/// How long a storyboard may take to load before the screen goes on
/// without it.
const _storyboardTimeout = Duration(seconds: 2);

Future<void> _waitForStoryboard(ParityContext context) async {
  final runtime = context.services.storyboard;
  final deadline = DateTime.now().add(_storyboardTimeout);
  while (runtime.storyboard == null && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  if (runtime.storyboard == null) {
    throw StateError(
      "The fixture song's storyboard didn't load. Regenerate the fixture "
      "library with tool/toxen3_reference/fixture_library.ts.",
    );
  }
}

Future<void> _showBackground(ParityContext context) async {
  if (!_isStackMounted()) {
    final services = context.services;
    unawaited(
      Navigator.of(context.context).push(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => ToxenScope(
            services: services,
            child: Theme(
              data: toxenThemeData(ToxenColors.defaults),
              child: const Material(
                color: Color(0xFF000000),
                child: Column(
                  children: [
                    ToxenAppBar(),
                    Expanded(child: _BackgroundPage()),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
  await context.settle();
}

/// Where Toxen3's progress bar sits at 1280x768 with the panel closed, in
/// window pixels, measured from its screenshots. Stands in for the rect the
/// music controls publish until they render here.
const _toxen3ProgressBar = Rect.fromLTWH(158, 688, 965, 16);

/// The stack with a scene of its own whose progress bar is where Toxen3's
/// is, so the Progress Bar style and the floating title line up with it.
class _BackgroundPage extends StatefulWidget {
  const _BackgroundPage();

  @override
  State<_BackgroundPage> createState() => _BackgroundPageState();
}

class _BackgroundPageState extends State<_BackgroundPage> {
  BackgroundScene? _scene;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scene != null) return;
    final services = ToxenScope.of(context);
    _scene = BackgroundScene(
      player: services.player,
      storyboard: services.storyboard,
      subtitles: services.subtitles,
      platform: services.platform,
    )..progressBarRect.value = _toxen3ProgressBar;
  }

  @override
  void dispose() {
    _scene?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BackgroundStack(scene: _scene);
}

bool _isStackMounted() {
  var found = false;
  void visit(Element element) {
    if (found) return;
    if (element.widget is BackgroundStack) {
      found = true;
      return;
    }
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}
