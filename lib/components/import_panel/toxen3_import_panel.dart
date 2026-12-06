import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../toxen/import/toxen3_importer.dart";
import "../../toxen/toxen3_import_gate.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

const _panelPadding = EdgeInsets.all(16);
const _problemsShownPerKind = 3;

/// Lets the footer of a modal around a [Toxen3ImportPanel] show and start the
/// panel's import.
class Toxen3ImportController extends ChangeNotifier {
  bool _canImport = false;
  bool _isBusy = false;
  bool _isDisposed = false;
  Future<void> Function()? _import;

  /// Whether a dry run found something to import.
  bool get canImport => _canImport;

  /// Whether the panel is locating, reading or importing.
  bool get isBusy => _isBusy;

  /// Applies the import the panel found. Does nothing without one.
  Future<void> apply() async => await _import?.call();

  // Called while the panel builds, so listeners are told after the frame
  void _sync({required bool canImport, required bool isBusy}) {
    if (canImport == _canImport && isBusy == _isBusy) return;
    _canImport = canImport;
    _isBusy = isBusy;
    scheduleMicrotask(() {
      if (!_isDisposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

/// Imports a Toxen3 installation: locates it, runs the dry run, shows the
/// [ImportReport] (counts and problems by kind), and applies it when the
/// user confirms. Closing it never stops an import that is running.
class Toxen3ImportPanel extends StatefulWidget {
  /// Creates the panel for [importer].
  const Toxen3ImportPanel({
    super.key,
    required this.importer,
    this.onClose,
    this.controller,
  });

  /// Plans and applies the import.
  final Toxen3Importer importer;

  /// Closes the panel, shown as a button when set. While the library is
  /// held for the import (`Toxen3ImportGate`), the button skips the import.
  final VoidCallback? onClose;

  /// Set when a modal footer carries the Import and Close buttons: the panel
  /// then leaves them out and reports its state to this controller.
  final Toxen3ImportController? controller;

  @override
  State<Toxen3ImportPanel> createState() => _Toxen3ImportPanelState();
}

class _Toxen3ImportPanelState extends State<Toxen3ImportPanel> {
  bool _isBusy = false;
  String _status = "Looking for Toxen3...";
  Toxen3ImportPlan? _plan;
  ImportReport? _result;

  @override
  void initState() {
    super.initState();
    widget.controller?._import = _apply;
    _locate();
  }

  @override
  void dispose() {
    widget.controller?._import = null;
    super.dispose();
  }

  Future<void> _locate() async {
    await _run(() async {
      final folder = await widget.importer.locate();
      if (folder == null) {
        if (!mounted) return;
        setState(() => _status = "No Toxen3 data folder was found.");
        return;
      }
      await _readPlan(folder);
    });
  }

  Future<void> _choose() async {
    await _run(() async {
      final folder = await widget.importer.platform.pickFolder(
        title: "Choose the Toxen3 data folder (.toxenData3)",
      );
      if (folder != null) await _readPlan(folder);
    });
  }

  Future<void> _readPlan(String folder) async {
    if (mounted) setState(() => _status = "Reading $folder...");
    final plan = await widget.importer.dryRun(folder);
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _status = "Found $folder";
    });
  }

  Future<void> _apply() async {
    final plan = _plan;
    if (plan == null) return;
    await _run(() async {
      final result = await widget.importer.apply(
        plan,
        onStep: (step) {
          if (mounted) setState(() => _status = "Importing: $step...");
        },
      );
      Notify.log("Toxen3 import finished.");
      if (!mounted) return;
      setState(() {
        _result = result;
        _plan = null;
        _status = "Imported";
      });
    });
  }

  /// Runs [action] with the buttons disabled, showing a thrown
  /// [ToxenException] as an error.
  Future<void> _run(Future<void> Function() action) async {
    if (mounted) setState(() => _isBusy = true);
    try {
      await action();
    } on ToxenException catch (error) {
      Notify.error(error.message);
      if (mounted) setState(() => _status = error.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _result ?? _plan?.report;
    final isHeld = Toxen3ImportGate.isHeld;
    final controller = widget.controller;
    controller?._sync(canImport: _plan != null, isBusy: _isBusy);
    final onClose = controller == null ? widget.onClose : null;
    return SingleChildScrollView(
      padding: _panelPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Import from Toxen3",
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (isHeld)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                "Toxen found Toxen3 on this computer. Your library is open "
                "read-only, and nothing is written until you import or skip.",
              ),
            ),
          Text(_status),
          if (_isBusy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: _isBusy ? null : _locate,
                child: const Text("Find again"),
              ),
              if (widget.importer.platform.canPickFolders)
                OutlinedButton(
                  onPressed: _isBusy ? null : _choose,
                  child: const Text("Choose folder"),
                ),
              if (_plan != null && controller == null)
                FilledButton(
                  onPressed: _isBusy ? null : _apply,
                  child: const Text("Import"),
                ),
              if (onClose != null)
                TextButton(
                  onPressed: onClose,
                  child: Text(isHeld ? "Skip import" : "Close"),
                ),
            ],
          ),
          if (report != null) _ReportView(report: report),
        ],
      ),
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.report});

  final ImportReport report;

  @override
  Widget build(BuildContext context) {
    final counts = {
      "Settings": report.hasSettings ? "found" : "none",
      "Settings migrations": "${report.settingsMigrations.length}",
      "Library": report.libraryFolder ?? "none",
      "Song folders": "${report.songFolderCount}",
      "Songs": "${report.songCount}",
      "Songs repaired": "${report.repairedSongCount}",
      "Playlists": "${report.playlistCount}",
      "Playlist settings moved to ids":
          "${report.remappedPlaylistSettingsCount}",
      "Themes": "${report.themeCount}",
      "Extensions": "${report.extensionCount}",
      "Statistics": report.hasStatistics ? "found" : "none",
    };
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(report.isDryRun ? "Nothing is written yet" : "Imported"),
          for (final entry in counts.entries)
            Text("${entry.key}: ${entry.value}"),
          const SizedBox(height: 8),
          for (final kind in ImportProblemKind.values)
            _ProblemGroup(
              kind: kind,
              problems: report.problemsOf(kind).toList(),
            ),
        ],
      ),
    );
  }
}

class _ProblemGroup extends StatelessWidget {
  const _ProblemGroup({required this.kind, required this.problems});

  final ImportProblemKind kind;
  final List<ImportProblem> problems;

  @override
  Widget build(BuildContext context) {
    if (problems.isEmpty) return const SizedBox.shrink();
    final hidden = problems.length - _problemsShownPerKind;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("${kind.name}: ${problems.length}"),
          for (final problem in problems.take(_problemsShownPerKind))
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text("${problem.subject}: ${problem.message}"),
            ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text("and $hidden more"),
            ),
        ],
      ),
    );
  }
}
