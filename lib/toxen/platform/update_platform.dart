/// How this install can replace itself.
enum UpdateInstallKind {
  /// Windows: run the release's silent Inno Setup installer.
  windowsInstaller,

  /// macOS: swap the `.app` bundle for the one in the release's zip.
  macosBundle,

  /// Linux tarball install in a writable folder: replace the folder.
  linuxTarball;

  /// The name of this kind's file in the release of [version] (`4.0.1`).
  String assetName(String version) => switch (this) {
    windowsInstaller => "toxen4-$version-windows-x64-setup.exe",
    macosBundle => "toxen4-$version-macos.zip",
    linuxTarball => "toxen4-$version-linux-x64.tar.gz",
  };
}

/// A file [UpdatePlatform.download] saved.
final class DownloadedUpdate {
  /// Creates the result.
  const DownloadedUpdate({required this.path, required this.sha256});

  /// Where the file is.
  final String path;

  /// The lower-case hex SHA-256 of the file's bytes.
  final String sha256;
}

/// The platform side of the updater (`DIST-01`): where updates can run,
/// downloading, and replacing the installed files. Exposed as
/// `ToxenPlatform.updates`.
abstract interface class UpdatePlatform {
  /// Whether the app checks for updates here. `false` on the web and on
  /// mobile, where the site and the stores deliver them.
  bool get isSupported;

  /// What the `autoUpdate` setting means while it is `null`: on for Windows
  /// and macOS, off for Linux.
  bool get autoUpdateByDefault;

  /// How this install can update itself, or `null` when it can't (a package
  /// install, a folder that isn't writable, an unsupported architecture).
  UpdateInstallKind? get installKind;

  /// Downloads [url] to a temporary file called [fileName] and hashes it
  /// while writing. [onProgress] gets the bytes received and the total when
  /// known. Throws a `ToxenException` when the download fails.
  Future<DownloadedUpdate> download(
    Uri url,
    String fileName, {
    void Function(int received, int? total)? onProgress,
  });

  /// Starts replacing the installed files with [update] and returns once the
  /// helper that finishes the job is running. The caller then closes the
  /// app; the helper waits for it, replaces the files and starts Toxen
  /// again. Throws a `ToxenException` when the update can't be prepared, in
  /// which case nothing was changed.
  Future<void> install(DownloadedUpdate update);

  /// Deletes what [download] saved, ignoring a file that is already gone.
  Future<void> discard(DownloadedUpdate update);
}
