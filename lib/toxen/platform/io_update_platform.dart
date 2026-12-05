import "dart:async";
import "dart:ffi";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;

import "../toxen_exception.dart";
import "linux_install_detector.dart";
import "update_platform.dart";

/// [UpdatePlatform] for Linux, Windows and macOS, over `dart:io`.
///
/// Replacing the files of a running app is done by a helper script that
/// waits for this process to exit, so [install] only prepares the files and
/// starts the helper. Neither swap has run on a real Windows or macOS
/// machine yet.
final class IoUpdatePlatform implements UpdatePlatform {
  /// Creates the platform. [executable] and [environment] default to the
  /// running process, and exist for tests.
  IoUpdatePlatform({String? executable, Map<String, String>? environment})
    : _executable = executable ?? Platform.resolvedExecutable,
      _environment = environment ?? Platform.environment;

  /// How long the connection and each chunk may take.
  static const _timeout = Duration(seconds: 30);

  /// The arguments of the silent Inno Setup install.
  static const _installerArguments = [
    "/VERYSILENT",
    "/SUPPRESSMSGBOXES",
    "/NORESTART",
    "/CLOSEAPPLICATIONS",
  ];

  /// Waits for the old process, swaps `$1` for `$2` and removes the staging
  /// folder `$4`. A failed swap puts the old files back. The caller adds the
  /// relaunch.
  static const _swapScript = r'''
while kill -0 "$3" 2>/dev/null; do sleep 0.3; done
rm -rf "$1.old"
if mv "$1" "$1.old"; then
  if mv "$2" "$1"; then rm -rf "$1.old"; else mv "$1.old" "$1"; fi
fi
rm -rf "$4"
''';

  final String _executable;
  final Map<String, String> _environment;

  @override
  bool get isSupported =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  @override
  bool get autoUpdateByDefault => Platform.isWindows || Platform.isMacOS;

  @override
  late final UpdateInstallKind? installKind = _detect();

  UpdateInstallKind? _detect() {
    if (Platform.isWindows) {
      return Abi.current() == Abi.windowsX64
          ? UpdateInstallKind.windowsInstaller
          : null;
    }
    if (Platform.isMacOS) {
      final bundle = _macBundle;
      return bundle != null && _isWritableFolder(p.dirname(bundle))
          ? UpdateInstallKind.macosBundle
          : null;
    }
    if (Platform.isLinux && Abi.current() == Abi.linuxX64) {
      final install = detectLinuxInstall(
        executable: _executable,
        isWritableFolder: _isWritableFolder,
        fileExists: (path) => File(path).existsSync(),
        environment: _environment,
      );
      return install == LinuxInstall.tarball
          ? UpdateInstallKind.linuxTarball
          : null;
    }
    return null;
  }

  /// The `.app` folder this process runs from, or `null` outside a bundle.
  String? get _macBundle {
    final parts = p.split(_executable);
    final index = parts.lastIndexWhere((part) => part.endsWith(".app"));
    return index < 0 ? null : p.joinAll(parts.sublist(0, index + 1));
  }

  static bool _isWritableFolder(String folder) {
    try {
      final probe = File(p.join(folder, ".toxen-write-test-$pid"));
      probe.createSync();
      probe.deleteSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  @override
  Future<DownloadedUpdate> download(
    Uri url,
    String fileName, {
    void Function(int received, int? total)? onProgress,
  }) async {
    final folder = await Directory.systemTemp.createTemp("toxen-update-");
    final file = File(p.join(folder.path, fileName));
    final client = HttpClient()..connectionTimeout = _timeout;
    final digest = _DigestSink();
    final hasher = sha256.startChunkedConversion(digest);
    final sink = file.openWrite();
    try {
      final request = await client.getUrl(url).timeout(_timeout);
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw ToxenException(
          "The update download answered with status ${response.statusCode}. "
          "Try again later.",
        );
      }
      final total = response.contentLength < 0 ? null : response.contentLength;
      var received = 0;
      await for (final chunk in response.timeout(_timeout)) {
        hasher.add(chunk);
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      hasher.close();
      await sink.close();
      return DownloadedUpdate(path: file.path, sha256: digest.value.toString());
    } on Object catch (error) {
      await sink.close().catchError((_) {});
      await folder.delete(recursive: true).catchError((_) => folder);
      if (error is ToxenException) rethrow;
      throw ToxenException(
        "Couldn't download the update ($error). Check your connection and "
        "try again.",
        cause: error,
      );
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> install(DownloadedUpdate update) async {
    switch (installKind) {
      case UpdateInstallKind.windowsInstaller:
        await _installWindows(update);
      case UpdateInstallKind.macosBundle:
        await _installMac(update);
      case UpdateInstallKind.linuxTarball:
        await _installLinux(update);
      case null:
        throw const UnsupportedPlatformException(
          "This install can't update itself.",
        );
    }
  }

  /// Runs the installer and starts Toxen again when it finishes.
  Future<void> _installWindows(DownloadedUpdate update) async {
    String quote(String path) => '"${path.replaceAll("%", "%%")}"';
    final script = File(p.join(p.dirname(update.path), "toxen-update.bat"));
    await script.writeAsString(
      "@echo off\r\n"
      'start "" /wait ${quote(update.path)} ${_installerArguments.join(" ")}\r\n'
      'start "" ${quote(_executable)}\r\n',
    );
    await _startDetached("cmd.exe", ["/c", script.path]);
  }

  /// Unzips next to the bundle, so the swap is a rename on one file system.
  Future<void> _installMac(DownloadedUpdate update) async {
    final bundle = _macBundle!;
    final stage = await Directory(p.dirname(bundle))
        .createTemp(".toxen-update-");
    try {
      await _run("ditto", ["-x", "-k", update.path, stage.path]);
      final app = stage
          .listSync()
          .whereType<Directory>()
          .where((folder) => folder.path.endsWith(".app"))
          .firstOrNull;
      if (app == null) {
        throw const ToxenException(
          "The downloaded update has no Toxen app inside, so it wasn't "
          "installed.",
        );
      }
      await _startDetached("/bin/sh", [
        "-c",
        '$_swapScript\nopen "\$1"\n',
        "sh",
        bundle,
        app.path,
        "$pid",
        stage.path,
      ]);
    } on Object {
      await stage.delete(recursive: true).catchError((_) => stage);
      rethrow;
    }
  }

  /// Unpacks next to the install folder and replaces it.
  Future<void> _installLinux(DownloadedUpdate update) async {
    final folder = p.dirname(_executable);
    final stage = await Directory(p.dirname(folder))
        .createTemp(".toxen-update-");
    try {
      await _run("tar", ["-xzf", update.path, "-C", stage.path]);
      final unpacked = stage
          .listSync()
          .whereType<Directory>()
          .where(
            (entry) =>
                File(p.join(entry.path, p.basename(_executable))).existsSync(),
          )
          .firstOrNull;
      if (unpacked == null) {
        throw const ToxenException(
          "The downloaded update has no Toxen folder inside, so it wasn't "
          "installed.",
        );
      }
      await _startDetached("/bin/sh", [
        "-c",
        '$_swapScript\n"\$5" >/dev/null 2>&1 &\n',
        "sh",
        folder,
        unpacked.path,
        "$pid",
        stage.path,
        _executable,
      ]);
    } on Object {
      await stage.delete(recursive: true).catchError((_) => stage);
      rethrow;
    }
  }

  static Future<void> _run(String tool, List<String> arguments) async {
    final ProcessResult result;
    try {
      result = await Process.run(tool, arguments);
    } on ProcessException catch (error) {
      throw ToxenException(
        "Couldn't run $tool to unpack the update (${error.message}).",
        cause: error,
      );
    }
    if (result.exitCode != 0) {
      throw ToxenException(
        "Unpacking the update failed ($tool exited with ${result.exitCode}): "
                "${result.stderr}"
            .trim(),
      );
    }
  }

  static Future<void> _startDetached(
    String tool,
    List<String> arguments,
  ) async {
    try {
      await Process.start(tool, arguments, mode: ProcessStartMode.detached);
    } on ProcessException catch (error) {
      throw ToxenException(
        "Couldn't start the update helper (${error.message}).",
        cause: error,
      );
    }
  }

  @override
  Future<void> discard(DownloadedUpdate update) async {
    final folder = Directory(p.dirname(update.path));
    if (!p.basename(folder.path).startsWith("toxen-update-")) return;
    try {
      await folder.delete(recursive: true);
    } on FileSystemException {
      // Already gone, or the OS still holds it; the temp folder gets cleaned
    }
  }
}

/// Receives the one [Digest] a chunked hash produces.
final class _DigestSink implements Sink<Digest> {
  late final Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
