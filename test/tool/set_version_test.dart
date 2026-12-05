import "dart:io";

import "package:flutter_test/flutter_test.dart";

import "../../tool/set_version.dart";

/// A repository with only the files set_version touches, at
/// 4.0.0-alpha.0+1.
Directory _fixture() {
  final root = Directory.systemTemp.createTempSync("toxen-set-version-");
  void write(String path, String text) => (File(
    "${root.path}/$path",
  )..createSync(recursive: true)).writeAsStringSync(text);
  write(versionFiles.pubspec, "name: toxen\nversion: 4.0.0-alpha.0+1\n");
  write(
    versionFiles.appVersion,
    "/// The version.\nconst appVersion = \"4.0.0-alpha.0\";\n\n"
    "const sourceUrl = \"https://example.com\";\n",
  );
  write(
    versionFiles.pkgbuild,
    "pkgname=toxen4-bin\npkgver=4.0.0_alpha.0\npkgrel=3\n",
  );
  write(versionFiles.ipm, "name: toxen4\nversion: \"4.0.0\"\n");
  return root;
}

void main() {
  late Directory root;
  late StringBuffer out;
  late StringBuffer err;

  setUp(() {
    root = _fixture();
    out = StringBuffer();
    err = StringBuffer();
  });
  tearDown(() => root.deleteSync(recursive: true));

  int run(List<String> args) =>
      setVersion(args, root: root.path, out: out, err: err);
  String read(String path) => File("${root.path}/$path").readAsStringSync();

  test("stamps the version and build number into every file", () {
    expect(run(["4.0.0-alpha.7", "--build-number", "512"]), 0, reason: "$err");
    expect(
      read(versionFiles.pubspec),
      contains("version: 4.0.0-alpha.7+512\n"),
    );
    expect(
      read(versionFiles.appVersion),
      contains('const appVersion = "4.0.0-alpha.7";'),
    );
    expect(read(versionFiles.appVersion), contains("sourceUrl"));
    expect(
      read(versionFiles.pkgbuild),
      contains("pkgver=4.0.0_alpha.7\npkgrel=1\n"),
    );
    expect(read(versionFiles.ipm), contains('version: "4.0.0"'));
    expect(run(["--check"]), 0, reason: "$err");
  });

  test("raises the build number by one without one given", () {
    expect(run(["v4.0.1"]), 0);
    expect(read(versionFiles.pubspec), contains("version: 4.0.1+2\n"));
    expect(read(versionFiles.appVersion), contains('"4.0.1"'));
  });

  test("takes a build number after the plus", () {
    expect(run(["4.0.1+40"]), 0);
    expect(read(versionFiles.pubspec), contains("version: 4.0.1+40\n"));
  });

  test("--check finds an app version that disagrees", () {
    File("${root.path}/${versionFiles.appVersion}")
        .writeAsStringSync('const appVersion = "4.0.0-alpha.9";\n');
    expect(run(["--check"]), 1);
    expect("$err", contains("expected 4.0.0-alpha.0"));
  });

  test("keeps CRLF line endings", () {
    final file = File("${root.path}/${versionFiles.pubspec}");
    file.writeAsStringSync("name: toxen\r\nversion: 4.0.0-alpha.0+1\r\n");
    expect(run(["4.0.0-alpha.1", "-b", "3"]), 0);
    expect(
      file.readAsStringSync(),
      "name: toxen\r\nversion: 4.0.0-alpha.1+3\r\n",
    );
  });

  test("refuses bad arguments without changing anything", () {
    final before = read(versionFiles.pubspec);
    expect(run([]), 2);
    expect(run(["4.0"]), 2);
    expect(run(["4.0.0", "--build-number", "zero"]), 2);
    expect(run(["4.0.0+3", "--build-number", "4"]), 2);
    expect(run(["--check", "--build-number", "4"]), 2);
    expect(run(["4.0.0", "--fast"]), 2);
    expect(read(versionFiles.pubspec), before);
  });

  test("names a missing file", () {
    File("${root.path}/${versionFiles.appVersion}").deleteSync();
    expect(run(["4.0.1"]), 1);
    expect("$err", contains(versionFiles.appVersion));
  });
}
