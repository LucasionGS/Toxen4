// Sets the app version in every place that carries it, or checks that they agree.
//
//   dart run tool/set_version.dart <version>    e.g. 4.0.0, 4.0.0-alpha.1, or 4.0.0+7 to pick the build number
//   dart run tool/set_version.dart --check      Exit 1 when the files disagree (CI runs this on release tags)
//
// The build number after "+" is the Android versionCode and the iOS and macOS build number, so it must go up
// with every release. Without a "+N" it is the current one plus 1.
//
// Files:
//   pubspec.yaml                  version: 4.0.0-alpha.1+2
//   packaging/aur/PKGBUILD        pkgver=4.0.0_alpha.1 (pkgver can't hold a hyphen), pkgrel=1
//   ipm-package.yaml              version: "4.0.0" (IPM only takes x.y.z, so the prerelease suffix is dropped)
import "dart:io";

final RegExp _semver = RegExp(
  r"^(\d+\.\d+\.\d+)(-[0-9A-Za-z.-]+)?(?:\+(\d+))?$",
);
final RegExp _pubspecVersion = RegExp(
  r"^version:[ \t]*(\S+)[ \t]*$",
  multiLine: true,
);
final RegExp _pkgver = RegExp(r"^pkgver=(\S+)$", multiLine: true);
final RegExp _pkgrel = RegExp(r"^pkgrel=\S+$", multiLine: true);
final RegExp _ipmVersion = RegExp(
  r'^version:[ \t]*"([^"]*)"[ \t]*$',
  multiLine: true,
);

/// A parsed `x.y.z[-pre][+build]` version.
class Version {
  Version(this.core, this.pre, this.build);

  final String core;
  final String pre; // "" or "-alpha.1"
  final int? build;

  String get semver => "$core$pre";
  String get pubspec => "$semver+${build ?? 1}";
  String get pkgver => semver.replaceAll("-", "_");

  static Version? tryParse(String text) {
    final match = _semver.firstMatch(text);
    if (match == null) return null;
    return Version(
      match.group(1)!,
      match.group(2) ?? "",
      match.group(3) == null ? null : int.parse(match.group(3)!),
    );
  }
}

File _file(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    stderr.writeln(
      "Missing $path. Run this from the repository root: dart run tool/set_version.dart <version>",
    );
    exit(1);
  }
  return file;
}

String _read(File file) => file.readAsStringSync().replaceAll("\r\n", "\n");

void main(List<String> args) {
  // Dart ignores what main returns, so the status goes through exitCode
  exitCode = _run(args);
}

int _run(List<String> args) {
  if (args.length != 1) {
    stderr.writeln("Usage: dart run tool/set_version.dart <version> | --check");
    return 2;
  }

  final pubspec = _file("pubspec.yaml");
  final pkgbuild = _file("packaging/aur/PKGBUILD");
  final ipm = _file("ipm-package.yaml");
  final pubspecText = _read(pubspec);
  final current = Version.tryParse(
    _pubspecVersion.firstMatch(pubspecText)?.group(1) ?? "",
  );
  if (current == null) {
    stderr.writeln(
      "Could not read a version like 4.0.0-alpha.0+1 from pubspec.yaml.",
    );
    return 1;
  }

  if (args[0] == "--check") return _check(current, _read(pkgbuild), _read(ipm));

  final wanted = Version.tryParse(
    args[0].startsWith("v") ? args[0].substring(1) : args[0],
  );
  if (wanted == null) {
    stderr.writeln(
      '"${args[0]}" is not a version. Use x.y.z, x.y.z-prerelease or x.y.z+build, e.g. 4.0.0-alpha.1.',
    );
    return 2;
  }
  final next = Version(
    wanted.core,
    wanted.pre,
    wanted.build ?? (current.build ?? 0) + 1,
  );

  pubspec.writeAsStringSync(
    pubspecText.replaceFirst(_pubspecVersion, "version: ${next.pubspec}"),
  );
  pkgbuild.writeAsStringSync(
    _read(pkgbuild)
        .replaceFirst(_pkgver, "pkgver=${next.pkgver}")
        .replaceFirst(_pkgrel, "pkgrel=1"),
  );
  ipm.writeAsStringSync(
    _read(ipm).replaceFirst(_ipmVersion, 'version: "${next.core}"'),
  );

  stdout.writeln("Version is now ${next.pubspec} (tag v${next.semver}).");
  stdout.writeln(
    "Run \"updpkgsums\" in packaging/aur after the release assets exist, to fill in the PKGBUILD checksum.",
  );
  return 0;
}

int _check(Version current, String pkgbuild, String ipm) {
  var ok = true;
  void expect(String file, String? found, String wanted) {
    if (found == wanted) return;
    stderr.writeln("$file has ${found ?? "no version"}, expected $wanted.");
    ok = false;
  }

  expect(
    "packaging/aur/PKGBUILD",
    _pkgver.firstMatch(pkgbuild)?.group(1),
    current.pkgver,
  );
  expect(
    "ipm-package.yaml",
    _ipmVersion.firstMatch(ipm)?.group(1),
    current.core,
  );
  if (ok) stdout.writeln("All files are at ${current.pubspec}.");
  return ok ? 0 : 1;
}
