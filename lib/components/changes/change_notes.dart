import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/toxen_exception.dart";

/// Where the online copy of the change notes lives: `changenotes.md` on the
/// default branch of the public repository.
const changeNotesUrl =
    "https://raw.githubusercontent.com/LucasionGS/Toxen4/master/changenotes.md";

/// The copy of the change notes that ships with the app.
const changeNotesAsset = "assets/changenotes.md";

/// The change notes text and where it came from.
@immutable
final class ChangeNotesText {
  /// Creates the result.
  const ChangeNotesText(this.text, {required this.isBundled});

  /// The markdown.
  final String text;

  /// Whether the online copy couldn't be read, so this is the copy bundled
  /// with the app.
  final bool isBundled;
}

/// Loads `changenotes.md` for the Changes panel and What's New (`NAV-18`,
/// `NTF-04`): the online copy first, so notes of newer releases show too, then
/// the copy bundled with the app when offline or when the request fails.
///
/// Static manager: the result is cached until [reset].
abstract final class ChangeNotes {
  /// Skips the request and always reads the bundled copy. For tests and the
  /// parity screens, which must not depend on the network.
  static bool offlineOnly = false;

  static ChangeNotesText? _cached;

  /// Forgets the cached notes, so the next [load] asks again (the "Reload
  /// change logs" button).
  static void reset() => _cached = null;

  /// The notes, from the cache when there is one. Never throws for a failed
  /// request; a missing bundled copy is a [ToxenException].
  static Future<ChangeNotesText> load(ToxenPlatform platform) async {
    final cached = _cached;
    if (cached != null) return cached;
    if (!offlineOnly) {
      try {
        final text = await platform.fetchText(Uri.parse(changeNotesUrl));
        if (text.trim().isNotEmpty) {
          return _cached = ChangeNotesText(text, isBundled: false);
        }
      } on ToxenException {
        // Offline, blocked or not found: the bundled copy answers.
      }
    }
    return _cached = ChangeNotesText(await loadBundled(), isBundled: true);
  }

  /// The copy of the notes that ships with the app. Throws a
  /// [ToxenException] when it is missing.
  static Future<String> loadBundled() async {
    try {
      return await rootBundle.loadString(changeNotesAsset);
    } on Object catch (error) {
      throw ToxenException(
        "The change notes that come with Toxen couldn't be read: $error "
        "Reinstall Toxen to restore them.",
        cause: error,
      );
    }
  }

  /// [markdown] without its first line when that is a level 1 heading, as
  /// the panel's header already carries the title.
  static String withoutTitle(String markdown) {
    final text = markdown.replaceAll("\r\n", "\n").trimLeft();
    if (!text.startsWith("# ")) return markdown;
    final end = text.indexOf("\n");
    return end < 0 ? "" : text.substring(end + 1).trimLeft();
  }

  /// The part of [markdown] that belongs to [version]: what follows its
  /// `<!-- VERSION: x.y.z -->` marker, up to the next marker (Toxen3
  /// `WhatsNewModal.tsx`), or `null` when the version has no section.
  static String? sectionOf(String markdown, String version) {
    final text = markdown.replaceAll("\r\n", "\n");
    final marker = RegExp(r"<!--\s*VERSION:\s*([^\s]+?)\s*-->");
    final matches = marker.allMatches(text).toList();
    for (var i = 0; i < matches.length; i++) {
      if (matches[i].group(1)!.toLowerCase() != version.toLowerCase()) continue;
      final end = i + 1 < matches.length ? matches[i + 1].start : text.length;
      final section = text.substring(matches[i].end, end).trim();
      return section.isEmpty ? null : section;
    }
    return null;
  }
}
