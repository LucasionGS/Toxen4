import "dart:async";
import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;

import "../toxen_exception.dart";
import "media_tools.dart";

/// Starts a process, as [Process.start] does.
typedef ProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments,
);

/// Finds the program called [name] on the `PATH`, as `which` does. Returns
/// its path, or `null` when there is none.
typedef PathLookup = Future<String?> Function(String name);

/// Looks for [name] with `which` (`where` on Windows).
Future<String?> lookUpOnPath(String name) async {
  try {
    final result = await Process.run(Platform.isWindows ? "where" : "which", [
      name,
    ]);
    if (result.exitCode != 0) return null;
    final lines = const LineSplitter()
        .convert(result.stdout as String)
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    if (lines.isEmpty) return null;
    return await File(lines.first).exists() ? lines.first : null;
  } on ProcessException {
    return null;
  }
}

/// Looks for the program [name] (no extension): the `PATH` through [lookUp],
/// then [toolsFolder]. Returns its path, or `null`.
Future<String?> findTool(
  String name,
  String toolsFolder,
  PathLookup lookUp,
) async {
  final onPath = await lookUp(name);
  if (onPath != null) return onPath;
  final inTools = p.join(toolsFolder, Platform.isWindows ? "$name.exe" : name);
  return await File(inTools).exists() ? inTools : null;
}

/// How to install a program: the package commands on Linux, a link elsewhere.
///
/// [pacman] and [apt] name the package; [pip] is the `pip` command for
/// programs that ship there; [link] is the download page.
String installHint({
  required String pacman,
  required String apt,
  String? pip,
  required String link,
}) {
  if (Platform.isLinux) {
    final options = [
      "`sudo pacman -S $pacman` on Arch",
      "`sudo apt install $apt` on Debian or Ubuntu",
      if (pip != null) "`$pip`",
    ];
    return "Install it with ${options.join(", ")}";
  }
  return "Download it from $link and add it to your PATH";
}

/// Cancels a running tool. Pass one to a [MediaTools] call, then call
/// [cancel] to stop its process; the call throws [MediaToolsCancelled].
final class ToolCancelToken {
  /// Creates a token that hasn't been cancelled.
  ToolCancelToken();

  bool _isCancelled = false;
  void Function()? _onCancel;

  /// Whether [cancel] was called.
  bool get isCancelled => _isCancelled;

  /// Stops the tool this token was given to. Calling it again does nothing.
  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    _onCancel?.call();
  }

  /// Sets what [cancel] does; runs it at once when already cancelled.
  void attach(void Function() onCancel) {
    _onCancel = onCancel;
    if (_isCancelled) onCancel();
  }

  /// Forgets what was attached.
  void detach() => _onCancel = null;
}

/// How a tool run ended.
final class ToolResult {
  /// Creates a result.
  const ToolResult(this.exitCode, this.tail, {this.stdout = const []});

  /// The process's exit code.
  final int exitCode;

  /// The last lines of its error output, oldest first.
  final List<String> tail;

  /// Every line of standard output, when the run was asked to keep it.
  final List<String> stdout;
}

/// Starts [executable] with [arguments] through [start] and reads its output
/// line by line: [onStdout] and [onStderr] get each line (progress bars end
/// their lines with `\r`, which counts as a line break).
///
/// With [keepStdout] the standard output lines also come back in
/// [ToolResult.stdout]. Cancelling [cancel] or passing [timeout] kills the
/// process; a cancel throws [MediaToolsCancelled], a timeout throws
/// [MediaToolsException] with [timeoutMessage]. [missingMessage] is the error
/// when the program can't be started.
Future<ToolResult> runTool(
  ProcessStarter start,
  String executable,
  List<String> arguments, {
  void Function(String line)? onStdout,
  void Function(String line)? onStderr,
  bool keepStdout = false,
  ToolCancelToken? cancel,
  Duration? timeout,
  String? timeoutMessage,
  required String missingMessage,
}) async {
  if (cancel?.isCancelled ?? false) throw const MediaToolsCancelled();
  final Process process;
  try {
    process = await start(executable, arguments);
  } on ProcessException catch (error) {
    throw MediaToolsException(missingMessage, cause: error);
  }
  var isTimedOut = false;
  cancel?.attach(() => process.kill());
  final timer = timeout == null
      ? null
      : Timer(timeout, () {
          isTimedOut = true;
          process.kill();
        });
  final tail = <String>[];
  final out = <String>[];
  try {
    await Future.wait([
      _lines(process.stdout).forEach((line) {
        if (keepStdout) out.add(line);
        onStdout?.call(line);
      }),
      _lines(process.stderr).forEach((line) {
        tail.add(line);
        if (tail.length > 8) tail.removeAt(0);
        onStderr?.call(line);
      }),
    ]);
    final exitCode = await process.exitCode;
    if (cancel?.isCancelled ?? false) throw const MediaToolsCancelled();
    if (isTimedOut) {
      throw MediaToolsException(
        timeoutMessage ?? "The tool took too long and was stopped.",
      );
    }
    return ToolResult(exitCode, tail, stdout: out);
  } finally {
    timer?.cancel();
    cancel?.detach();
  }
}

Stream<String> _lines(Stream<List<int>> bytes) => bytes
    .transform(const Utf8Decoder(allowMalformed: true))
    .expand((chunk) => chunk.split(RegExp(r"[\r\n]+")))
    .where((line) => line.isNotEmpty);
