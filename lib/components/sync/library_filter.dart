import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_segmented.dart";
import "../../toxen/server/account.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";

/// Which songs the list shows (`SYNC-03`; Toxen3 `Sync/libraryFilter.ts`),
/// saved as the `libraryFilter` setting.
enum LibraryFilter {
  /// Every song.
  all("all", "All"),

  /// Songs with a copy on this device.
  local("local", "On this device"),

  /// Songs with a copy in the cloud.
  cloud("cloud", "In the cloud");

  const LibraryFilter(this.json, this.label);

  /// The value in the setting.
  final String json;

  /// Text of the segment.
  final String label;

  /// The filter saved in the settings; anything unknown is [all].
  static LibraryFilter get current =>
      parse(Settings.get(SettingKeys.libraryFilter));

  /// The filter named [value], or [all].
  static LibraryFilter parse(String? value) {
    for (final filter in values) {
      if (filter.json == value) return filter;
    }
    return all;
  }

  /// Whether [song] passes. "On this device" is every song with a local copy
  /// and "In the cloud" every song with a cloud copy, so a synced song is in
  /// both.
  bool matches(Song song) => switch (this) {
    all => true,
    local => song.location.local,
    cloud => song.location.cloud,
  };
}

/// The songs of [songs] that pass the saved filter. Signed out, every song
/// does: there is no cloud to filter by, and a "cloud" filter saved before
/// logging out mustn't hide the library.
List<Song> applyLibraryFilter(List<Song> songs) {
  if (!Account.isLoggedIn) return songs;
  final filter = LibraryFilter.current;
  if (filter == LibraryFilter.all) return songs;
  return [
    for (final song in songs)
      if (filter.matches(song)) song,
  ];
}

/// The compact All / On this device / In the cloud switch above the song
/// list. It shows only while signed in.
class LibraryFilterBar extends StatelessWidget {
  /// Creates the bar.
  const LibraryFilterBar({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        Account.listenable,
        Settings.listenableFor(const [SettingKeys.libraryFilter]),
      ]),
      builder: (context, _) {
        if (!Account.isLoggedIn) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: ToxenSegmented<LibraryFilter>(
            expand: true,
            value: LibraryFilter.current,
            onChanged: (filter) =>
                Settings.set(SettingKeys.libraryFilter, filter.json),
            segments: [
              for (final filter in LibraryFilter.values)
                ToxenSegment(value: filter, label: filter.label),
            ],
          ),
        );
      },
    );
  }
}
