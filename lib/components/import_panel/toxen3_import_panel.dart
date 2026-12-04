import "package:material_ui/material_ui.dart";

import "../../toxen/import/toxen3_importer.dart";
import "../../toxen/toxen3_import_gate.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

const _panelPadding = EdgeInsets.all(16);
const _problemsShownPerKind = 3;

/// Imports a Toxen3 installation: locates it, runs the dry run, shows the
/// [ImportReport] (counts and problems by kind), and applies it when the
/// user confirms. Closing it never stops an import that is running.
class Toxen3ImportPanel extends StatefulWidget {
  /// Creates the panel for [importer].
  const Toxen3ImportPanel({super.key, required this.importer, this.onClose});

  /// Plans and applies the import.
  final Toxen3Importer importer;

  /// Closes the panel, shown as a button when set. While the library is
  /// held for the import (`Toxen3ImportGate`), the button skips the import.
  final VoidCallback? onClose;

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
    _locate();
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
    final onClose = widget.onClose;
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
              if (_plan != null)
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
