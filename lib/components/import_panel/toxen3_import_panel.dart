import "package:material_ui/material_ui.dart";

import "../../toxen/import/toxen3_importer.dart";

/// Imports a Toxen3 installation: locates it, runs the dry run, shows the
/// [ImportReport] (counts and problems by kind), and applies it when the
/// user confirms.
class Toxen3ImportPanel extends StatefulWidget {
  /// Creates the panel for [importer].
  const Toxen3ImportPanel({super.key, required this.importer});

  /// Plans and applies the import.
  final Toxen3Importer importer;

  @override
  State<Toxen3ImportPanel> createState() => _Toxen3ImportPanelState();
}

class _Toxen3ImportPanelState extends State<Toxen3ImportPanel> {
  @override
  Widget build(BuildContext context) {
    // TODO(builder): locate → dryRun → report view → apply, errors to Notify.
    return const Placeholder();
  }
}
