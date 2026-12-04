import "package:material_ui/material_ui.dart";

import "bootstrap.dart";
import "toxen_app.dart";

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final startup = await bootstrap();
  runApp(ToxenApp(startup: startup, initialFile: args.firstOrNull));
}
