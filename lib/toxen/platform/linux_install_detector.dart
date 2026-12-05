/// How a Linux install of Toxen got there.
enum LinuxInstall {
  /// Unpacked from the release tarball (it holds [linuxTarballMarker]) into a
  /// folder the user owns: Toxen can replace the folder.
  tarball,

  /// Owned by a package manager (`.deb`, `.rpm`, AUR, Flatpak, Nix, Snap) or
  /// an AppImage: only the package manager may change it.
  package,

  /// Not a package, but Toxen mustn't replace the folder: it isn't writable,
  /// or it has no [linuxTarballMarker] and may be shared with other files
  /// (`~/.local/bin`, a build folder).
  readOnly,
}

/// Folders a package manager installs into.
const _packageRoots = ["/opt/", "/usr/", "/snap/", "/app/", "/nix/"];

/// A file packages may put next to the executable to say the package
/// manager owns the folder.
const linuxPackageMarker = "package-managed";

/// A file only the release tarball ships next to the executable. A self-update
/// replaces the whole folder, so it only does that where this file proves the
/// folder is Toxen's own.
const linuxTarballMarker = ".toxen-tarball";

/// Tells how the Linux install at [executable] (the resolved path of the
/// running binary) can be updated.
///
/// [isWritableFolder] and [fileExists] answer for the real file system; the
/// tests pass fakes. [environment] is the process environment.
LinuxInstall detectLinuxInstall({
  required String executable,
  required bool Function(String folder) isWritableFolder,
  required bool Function(String path) fileExists,
  Map<String, String> environment = const {},
}) {
  final slash = executable.lastIndexOf("/");
  final folder = slash <= 0 ? "/" : executable.substring(0, slash);
  final parentSlash = folder.lastIndexOf("/");
  final parent = parentSlash <= 0 ? "/" : folder.substring(0, parentSlash);

  final isPackageFolder = _packageRoots.any(
    (root) => "$folder/".startsWith(root),
  );
  final isAppImage = environment.containsKey("APPIMAGE");
  if (isPackageFolder ||
      isAppImage ||
      fileExists("$folder/$linuxPackageMarker")) {
    return LinuxInstall.package;
  }
  // The folder is replaced by renaming, which needs its parent too
  if (!fileExists("$folder/$linuxTarballMarker") ||
      !isWritableFolder(folder) ||
      !isWritableFolder(parent)) {
    return LinuxInstall.readOnly;
  }
  return LinuxInstall.tarball;
}
