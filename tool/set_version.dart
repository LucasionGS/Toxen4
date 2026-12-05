// Sets the app version in every place that carries it, or checks that they agree.
//
//   dart run tool/set_version.dart <version> [--build-number <n>]
//       e.g. 4.0.0, 4.0.0-alpha.1, or 4.0.0+7 to pick the build number
//   dart run tool/set_version.dart --check      Exit 1 when the files disagree (CI runs this on every push)
//
// The build number after "+" is the Android versionCode and the iOS and macOS build number, so it must go up
// with every release: Android refuses to install an update with a lower versionCode. Without a "+N" or
// --build-number it is the current one plus 1. CI stamps release and alpha builds with
// `tool/ci_version.sh build-number` before building and never commits the result (docs/release.md).
//
// Files:
//   pubspec.yaml                          version: 4.0.0-alpha.1+2
//   lib/components/about/app_version.dart const appVersion = "4.0.0-alpha.1";
//   packaging/aur/PKGBUILD                pkgver=4.0.0_alpha.1 (pkgver can't hold a hyphen), pkgrel=1
//   ipm-package.yaml                      version: "4.0.0" (IPM only takes x.y.z, so the prerelease suffix is dropped)
import "dart:io";

final RegExp _semver = RegExp(
  r"^(\d+\.\d+\.\d+)(-[0-9A-Za-z.-]+)?(?:\+(\d+))?$",
);
final RegExp _pubspecVersion = RegExp(
  r"^version:[ \t]*(\S+)[ \t]*$",
  multiLine: true,
);
final RegExp _appVersion = RegExp(
  r'^const appVersion = "([^"]*)";$',
  multiLine: true,
);
final RegExp _pkgver = RegExp(r"^pkgver=(\S+)$", multiLine: true);
final RegExp _pkgrel = RegExp(r"^pkgrel=\S+$", multiLine: true);
final RegExp _ipmVersion = RegExp(
  r'^version:[ \t]*"([^"]*)"[ \t]*$',
  multiLine: true,
);

/// The files that carry the version, relative to the repository root.
const versionFiles = (
  pubspec: "pubspec.yaml",
  appVersion: "lib/components/about/app_version.dart",
  pkgbuild: "packaging/aur/PKGBUILD",
  ipm: "ipm-package.yaml",
);

/// A parsed `x.y.z[-pre][+build]` version.
class Version {
  /// Creates a version from its parts.
  Version(this.core, this.pre, this.build);

  /// The `x.y.z` part.
  final String core;

  /// The prerelease part with its hyphen (`-alpha.1`), or "" for none.
  final String pre;

  /// The build number after `+`, or `null` when there is none.
  final int? build;

  /// The version without the build number (`4.0.0-alpha.1`).
  String get semver => "$core$pre";

  /// The version as `pubspec.yaml` holds it (`4.0.0-alpha.1+2`).
  String get pubspec => "$semver+${build ?? 1}";

  /// The version as the AUR's `pkgver` holds it (`4.0.0_alpha.1`).
  String get pkgver => semver.replaceAll("-", "_");

  /// Parses `x.y.z[-pre][+build]`, or returns `null` when [text] isn't one.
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

void main(List<String> args) {
  // Dart ignores what main returns, so the status goes through exitCode
  exitCode = setVersion(args);
}

/// Runs the tool with [args] in the repository at [root] and returns the exit
/// code: 0 on success, 1 when a file is missing or disagrees, 2 for bad
/// arguments. Messages go to [out] and [err] (stdout and stderr by default).
int setVersion(
  List<String> args, {
  String root = ".",
  StringSink? out,
  StringSink? err,
}) {
  out ??= stdout;
  err ??= stderr;
  const usage =
      "Usage: dart run tool/set_version.dart <version> [--build-number <n>] | --check";

  String? versionArgument;
  int? buildNumber;
  var check = false;
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == "--check") {
      check = true;
    } else if (arg == "--build-number" || arg == "-b") {
      final value = i + 1 < args.length ? int.tryParse(args[++i]) : null;
      if (value == null || value < 1) {
        err.writeln("--build-number needs a whole number above 0.\n$usage");
        return 2;
      }
      buildNumber = value;
    } else if (arg.startsWith("-")) {
      err.writeln("Unknown option $arg.\n$usage");
      return 2;
    } else if (versionArgument == null) {
      versionArgument = arg;
    } else {
      err.writeln("Give one version, not \"$versionArgument\" and \"$arg\".");
      return 2;
    }
  }
  if (check == (versionArgument != null) || (check && buildNumber != null)) {
    err.writeln(usage);
    return 2;
  }

  final files = <String, File>{};
  for (final path in [
    versionFiles.pubspec,
    versionFiles.appVersion,
    versionFiles.pkgbuild,
    versionFiles.ipm,
  ]) {
    final file = File("$root/$path");
    if (!file.existsSync()) {
      err.writeln(
        "Missing $path. Run this from the repository root: dart run tool/set_version.dart <version>",
      );
      return 1;
    }
    files[path] = file;
  }
  String read(String path) => _read(files[path]!);

  final pubspecText = read(versionFiles.pubspec);
  final current = Version.tryParse(
    _pubspecVersion.firstMatch(pubspecText)?.group(1) ?? "",
  );
  if (current == null) {
    err.writeln(
      "Could not read a version like 4.0.0-alpha.0+1 from pubspec.yaml.",
    );
    return 1;
  }

  if (check) {
    return _check(
      current,
      appVersion: read(versionFiles.appVersion),
      pkgbuild: read(versionFiles.pkgbuild),
      ipm: read(versionFiles.ipm),
      out: out,
      err: err,
    );
  }

  final text = versionArgument!;
  final wanted = Version.tryParse(
    text.startsWith("v") ? text.substring(1) : text,
  );
  if (wanted == null) {
    err.writeln(
      '"$text" is not a version. Use x.y.z, x.y.z-prerelease or x.y.z+build, e.g. 4.0.0-alpha.1.',
    );
    return 2;
  }
  if (buildNumber != null &&
      wanted.build != null &&
      wanted.build != buildNumber) {
    err.writeln(
      "\"$text\" already has build number ${wanted.build}, which disagrees with --build-number $buildNumber.",
    );
    return 2;
  }
  final next = Version(
    wanted.core,
    wanted.pre,
    buildNumber ?? wanted.build ?? (current.build ?? 0) + 1,
  );

  final appVersionText = read(versionFiles.appVersion);
  if (!_appVersion.hasMatch(appVersionText)) {
    err.writeln(
      "${versionFiles.appVersion} has no line like const appVersion = \"4.0.0\";",
    );
    return 1;
  }

  _write(
    files[versionFiles.pubspec]!,
    pubspecText.replaceFirst(_pubspecVersion, "version: ${next.pubspec}"),
  );
  _write(
    files[versionFiles.appVersion]!,
    appVersionText.replaceFirst(
      _appVersion,
      'const appVersion = "${next.semver}";',
    ),
  );
  _write(
    files[versionFiles.pkgbuild]!,
    read(versionFiles.pkgbuild)
        .replaceFirst(_pkgver, "pkgver=${next.pkgver}")
        .replaceFirst(_pkgrel, "pkgrel=1"),
  );
  _write(
    files[versionFiles.ipm]!,
    read(versionFiles.ipm).replaceFirst(_ipmVersion, 'version: "${next.core}"'),
  );

  out.writeln("Version is now ${next.pubspec} (tag v${next.semver}).");
  out.writeln(
    "Run \"updpkgsums\" in packaging/aur after the release assets exist, to fill in the PKGBUILD checksum.",
  );
  return 0;
}

/// Reads [file] with LF line endings, whatever the file uses.
String _read(File file) => file.readAsStringSync().replaceAll("\r\n", "\n");

/// Writes [text] to [file], keeping CRLF line endings when the file had them.
void _write(File file, String text) {
  final crlf = file.readAsStringSync().contains("\r\n");
  file.writeAsStringSync(crlf ? text.replaceAll("\n", "\r\n") : text);
}

int _check(
  Version current, {
  required String appVersion,
  required String pkgbuild,
  required String ipm,
  required StringSink out,
  required StringSink err,
}) {
  var ok = true;
  void expect(String file, String? found, String wanted) {
    if (found == wanted) return;
    err.writeln("$file has ${found ?? "no version"}, expected $wanted.");
    ok = false;
  }

  expect(
    versionFiles.appVersion,
    _appVersion.firstMatch(appVersion)?.group(1),
    current.semver,
  );
  expect(
    versionFiles.pkgbuild,
    _pkgver.firstMatch(pkgbuild)?.group(1),
    current.pkgver,
  );
  expect(versionFiles.ipm, _ipmVersion.firstMatch(ipm)?.group(1), current.core);
  if (ok) out.writeln("All files are at ${current.pubspec}.");
  return ok ? 0 : 1;
}
