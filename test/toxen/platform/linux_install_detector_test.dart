import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/linux_install_detector.dart";

LinuxInstall _detect(
  String executable, {
  Set<String> writable = const {},
  Set<String>? files,
  Map<String, String> environment = const {},
}) => detectLinuxInstall(
  executable: executable,
  isWritableFolder: writable.contains,
  // Defaults to a folder that carries the tarball marker
  fileExists:
      (files ?? {"${_folderOf(executable)}/$linuxTarballMarker"}).contains,
  environment: environment,
);

String _folderOf(String path) => path.substring(0, path.lastIndexOf("/"));

void main() {
  group("detectLinuxInstall", () {
    test("a tarball unpacked in a home folder is replaceable", () {
      expect(
        _detect(
          "/home/me/apps/toxen4/toxen",
          writable: {"/home/me/apps/toxen4", "/home/me/apps"},
        ),
        LinuxInstall.tarball,
      );
    });

    test("package folders are never replaced, even when writable", () {
      for (final path in [
        "/opt/toxen4/toxen",
        "/usr/lib/toxen4/toxen",
        "/usr/share/toxen4/toxen",
        "/snap/toxen4/current/toxen",
        "/nix/store/abc-toxen/toxen",
        "/app/toxen4/toxen",
      ]) {
        final folder = path.substring(0, path.lastIndexOf("/"));
        final parent = folder.substring(0, folder.lastIndexOf("/"));
        expect(
          _detect(path, writable: {folder, parent}),
          LinuxInstall.package,
          reason: path,
        );
      }
    });

    test("a folder like /optical is not /opt", () {
      expect(
        _detect(
          "/optical/toxen4/toxen",
          writable: {"/optical/toxen4", "/optical"},
        ),
        LinuxInstall.tarball,
      );
    });

    test("the package marker file wins", () {
      expect(
        _detect(
          "/home/me/toxen4/toxen",
          writable: {"/home/me/toxen4", "/home/me"},
          files: {"/home/me/toxen4/$linuxPackageMarker"},
        ),
        LinuxInstall.package,
      );
    });

    test("a folder without the tarball marker is never replaced", () {
      expect(
        _detect(
          "/home/me/.local/bin/toxen",
          writable: {"/home/me/.local/bin", "/home/me/.local"},
          files: {},
        ),
        LinuxInstall.readOnly,
      );
    });

    test("an AppImage is a package", () {
      expect(
        _detect(
          "/tmp/.mount_toxen/toxen",
          writable: {"/tmp/.mount_toxen", "/tmp"},
          environment: {"APPIMAGE": "/home/me/Toxen.AppImage"},
        ),
        LinuxInstall.package,
      );
    });

    test("a folder or parent that isn't writable can't be replaced", () {
      expect(
        _detect("/srv/toxen4/toxen", writable: {"/srv/toxen4"}),
        LinuxInstall.readOnly,
      );
      expect(
        _detect("/srv/toxen4/toxen", writable: {"/srv"}),
        LinuxInstall.readOnly,
      );
    });
  });
}
