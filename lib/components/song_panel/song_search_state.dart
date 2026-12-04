import "package:flutter/foundation.dart";

/// The search of the song list (Toxen3 `Toxen.songSearch`, `LIB-11`).
///
/// It outlives the song panel, which is mounted fresh every time the Music
/// section opens, so the list stays filtered when the user switches section.
abstract final class SongSearchState {
  /// The search that filters the list. Empty = no search. Set when the user
  /// presses Enter or the search button, or clears the field.
  static final applied = ValueNotifier<String>("");

  /// What the search field holds, applied or not.
  static String draft = "";
}
