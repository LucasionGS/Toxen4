import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/semver.dart";

SemVer _v(String text) => SemVer.tryParse(text)!;

void main() {
  group("SemVer.tryParse", () {
    test("reads plain, v-prefixed and build versions", () {
      expect(_v("1.2.3").toString(), "1.2.3");
      expect(_v("v1.2.3").toString(), "1.2.3");
      expect(_v("v1.2.3+7").toString(), "1.2.3");
      expect(_v("4.0.0-alpha.0").preRelease, ["alpha", "0"]);
    });

    test("rejects what isn't a version", () {
      expect(SemVer.tryParse("1.2"), isNull);
      expect(SemVer.tryParse("latest"), isNull);
      expect(SemVer.tryParse("1.2.x"), isNull);
    });
  });

  group("ordering", () {
    test("compares the numbers, not the text", () {
      expect(_v("1.10.0") > _v("1.9.9"), isTrue);
      expect(_v("2.0.0") > _v("1.99.99"), isTrue);
      expect(_v("1.0.1") > _v("1.0.0"), isTrue);
      expect(_v("1.0.0") > _v("1.0.0"), isFalse);
    });

    test("a release is newer than its prereleases", () {
      expect(_v("4.0.0") > _v("4.0.0-rc.1"), isTrue);
      expect(_v("4.0.0-rc.1") > _v("4.0.0"), isFalse);
    });

    test("prerelease identifiers follow the semver precedence list", () {
      final ordered = [
        "1.0.0-alpha",
        "1.0.0-alpha.1",
        "1.0.0-alpha.beta",
        "1.0.0-beta",
        "1.0.0-beta.2",
        "1.0.0-beta.11",
        "1.0.0-rc.1",
        "1.0.0",
      ];
      for (var i = 0; i < ordered.length - 1; i++) {
        expect(
          _v(ordered[i + 1]) > _v(ordered[i]),
          isTrue,
          reason: "${ordered[i + 1]} > ${ordered[i]}",
        );
      }
    });

    test("equal versions are equal whatever the build metadata", () {
      expect(_v("1.2.3+a"), _v("v1.2.3"));
    });
  });
}
