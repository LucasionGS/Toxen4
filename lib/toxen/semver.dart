/// A semantic version (`1.3.0`, `4.0.0-alpha.0`), ordered by the semver
/// rules.
final class SemVer implements Comparable<SemVer> {
  /// Creates a version from its parts.
  const SemVer(
    this.major,
    this.minor,
    this.patch, [
    this.preRelease = const [],
  ]);

  /// Parses [text], with or without a leading `v` and build metadata
  /// (`v1.2.3+4`). Returns `null` when it isn't a semantic version.
  static SemVer? tryParse(String text) {
    final match = _pattern.firstMatch(text.trim());
    if (match == null) return null;
    final preRelease = match.group(4);
    return SemVer(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      preRelease == null ? const [] : preRelease.split("."),
    );
  }

  static final _pattern = RegExp(
    r"^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$",
  );

  /// The major number.
  final int major;

  /// The minor number.
  final int minor;

  /// The patch number.
  final int patch;

  /// The dot-separated identifiers after the `-`, empty for a release.
  final List<String> preRelease;

  /// Whether this is a prerelease (`4.0.0-alpha.0`).
  bool get isPreRelease => preRelease.isNotEmpty;

  @override
  int compareTo(SemVer other) {
    for (final order in [
      major.compareTo(other.major),
      minor.compareTo(other.minor),
      patch.compareTo(other.patch),
    ]) {
      if (order != 0) return order;
    }
    // A release is newer than any of its prereleases
    if (preRelease.isEmpty || other.preRelease.isEmpty) {
      return other.preRelease.length.compareTo(preRelease.length);
    }
    for (var i = 0; i < preRelease.length && i < other.preRelease.length; i++) {
      final order = _compareIdentifier(preRelease[i], other.preRelease[i]);
      if (order != 0) return order;
    }
    return preRelease.length.compareTo(other.preRelease.length);
  }

  static int _compareIdentifier(String a, String b) {
    final numberA = int.tryParse(a);
    final numberB = int.tryParse(b);
    if (numberA != null && numberB != null) return numberA.compareTo(numberB);
    // Numbers sort before words
    if (numberA != null) return -1;
    if (numberB != null) return 1;
    return a.compareTo(b);
  }

  /// Whether this version is newer than [other].
  bool operator >(SemVer other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) => other is SemVer && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, preRelease.join("."));

  @override
  String toString() =>
      "$major.$minor.$patch${isPreRelease ? "-${preRelease.join(".")}" : ""}";
}
