import "dart:async";
import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;

import "../toxen_exception.dart";
import "media_tools.dart";

/// Starts a process, as [Process.start] does. [environment] adds variables to
/// the inherited ones.
typedef ProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
});

/// Stops a process and the programs it started (yt-dlp's ffmpeg, for one).
typedef ProcessTreeKiller = void Function(Process process);

/// Starts a process in its own process group where the OS has `setsid`, so
/// [killProcessTree] can stop the whole tree.
Future<Process> startToolProcess(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
}) async {
  if (!Platform.isWindows && await _hasSetsid()) {
    final process = await Process.start("setsid", [
      executable,
      ...arguments,
    ], environment: environment);
    startedThroughSetsid[process] = true;
    return process;
  }
  return Process.start(executable, arguments, environment: environment);
}

/// Marks the processes [startToolProcess] started through `setsid`. There a
/// program that can't be started doesn't throw a [ProcessException]:
/// `setsid` exits with 127 (not found) or 126 (not executable) instead.
final startedThroughSetsid = Expando<bool>("startedThroughSetsid");

Future<bool>? _setsid;

Future<bool> _hasSetsid() =>
    _setsid ??= lookUpOnPath("setsid").then((path) => path != null);

/// Kills [process] and its children. On Windows that is `taskkill /T /F`; on
/// Linux and macOS it is the process group [startToolProcess] made. Without
/// `setsid` there is no group and only [process] is killed.
void killProcessTree(Process process) {
  process.kill();
  final pid = process.pid;
  if (pid <= 0) return;
  final Future<ProcessResult> tree = Platform.isWindows
      ? Process.run("taskkill", ["/T", "/F", "/PID", "$pid"])
      : Process.run("kill", ["-KILL", "--", "-$pid"]);
  tree.then<void>((_) {}, onError: (_) {});
}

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
/// [ToolResult.stdout]. Cancelling [cancel], or passing [timeout] (a limit on
/// the whole run) or [idleTimeout] (a limit on the time between two output
/// lines), kills the process and its children through [killTree]; a cancel
/// throws [MediaToolsCancelled], a timeout throws [MediaToolsException] with
/// [timeoutMessage]. [environment] adds variables for the process.
/// [missingMessage] is the error when the program can't be started.
Future<ToolResult> runTool(
  ProcessStarter start,
  String executable,
  List<String> arguments, {
  void Function(String line)? onStdout,
  void Function(String line)? onStderr,
  bool keepStdout = false,
  ToolCancelToken? cancel,
  Duration? timeout,
  Duration? idleTimeout,
  String? timeoutMessage,
  Map<String, String>? environment,
  ProcessTreeKiller killTree = killProcessTree,
  required String missingMessage,
}) async {
  if (cancel?.isCancelled ?? false) throw const MediaToolsCancelled();
  final Process process;
  try {
    process = await start(executable, arguments, environment: environment);
  } on ProcessException catch (error) {
    throw MediaToolsException(missingMessage, cause: error);
  }
  var isTimedOut = false;
  cancel?.attach(() => killTree(process));
  void expire() {
    isTimedOut = true;
    killTree(process);
  }

  final timer = timeout == null ? null : Timer(timeout, expire);
  Timer? idleTimer;
  void touch() {
    if (idleTimeout == null) return;
    idleTimer?.cancel();
    idleTimer = Timer(idleTimeout, expire);
  }

  touch();
  final tail = <String>[];
  final out = <String>[];
  try {
    await Future.wait([
      _lines(process.stdout).forEach((line) {
        touch();
        if (keepStdout) out.add(line);
        onStdout?.call(line);
      }),
      _lines(process.stderr).forEach((line) {
        touch();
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
    if ((exitCode == 127 || exitCode == 126) &&
        (startedThroughSetsid[process] ?? false)) {
      throw MediaToolsException(missingMessage);
    }
    return ToolResult(exitCode, tail, stdout: out);
  } finally {
    timer?.cancel();
    idleTimer?.cancel();
    cancel?.detach();
  }
}

/// Splits [bytes] into lines on `\n` and `\r`. A partial line, and a UTF-8
/// character cut in two by a chunk, wait for the next chunk to complete them.
Stream<String> _lines(Stream<List<int>> bytes) async* {
  final breaks = RegExp(r"[\r\n]+");
  var pending = StringBuffer();
  await for (final chunk in bytes.transform(
    const Utf8Decoder(allowMalformed: true),
  )) {
    final last = _lastBreak(chunk);
    if (last < 0) {
      pending.write(chunk);
      continue;
    }
    pending.write(chunk.substring(0, last));
    final complete = pending.toString();
    pending = StringBuffer(chunk.substring(last + 1));
    for (final line in complete.split(breaks)) {
      if (line.isNotEmpty) yield line;
    }
  }
  final rest = pending.toString();
  if (rest.isNotEmpty) yield rest;
}

int _lastBreak(String text) {
  for (var i = text.length - 1; i >= 0; i--) {
    final unit = text.codeUnitAt(i);
    if (unit == 0x0A || unit == 0x0D) return i;
  }
  return -1;
}
