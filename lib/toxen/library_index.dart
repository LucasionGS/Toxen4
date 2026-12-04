/// Builds the uid index of a listed library and applies the duplicate-uid
/// policy (`docs/PLAN.md` §6.2). Pure: no I/O, shared by [SongLibrary] and
/// the Toxen3 import dry run, and tested directly.
library;

import "storage/song_info_repair.dart";
import "storage/song_storage.dart";

/// The uid index of a library listing.
final class LibraryIndex {
  /// Creates an index.
  const LibraryIndex({required this.byUid, required this.reassigned});

  /// Every listed song by uid, after duplicates got new uids.
  final Map<String, ListedSong> byUid;

  /// Songs whose uid was taken by an earlier folder and that got a new one.
  /// Playlists that held [UidReassignment.oldUid] must also get
  /// [UidReassignment.newUid], since the two can't be told apart.
  final List<UidReassignment> reassigned;
}

/// One duplicate uid that was replaced.
final class UidReassignment {
  /// Creates a reassignment.
  const UidReassignment({
    required this.folderName,
    required this.oldUid,
    required this.newUid,
  });

  /// The folder whose song got the new uid.
  final String folderName;

  /// The uid it shared with an earlier folder.
  final String oldUid;

  /// Its new uid, already written into its listed info.
  final String newUid;
}

/// Indexes [songs] by uid.
///
/// Folders are taken in folder-name order (case-sensitive, code unit order).
/// The first folder with a uid keeps it; each later one gets [newUid] in its
/// `info["uid"]`, which counts as a repair that must be saved. Listing order
/// is not stable across machines, so it isn't used.
LibraryIndex buildLibraryIndex(
  List<ListedSong> songs, {
  required String Function(Set<String> taken) newUid,
}) {
  final ordered = [...songs]
    ..sort((a, b) => a.folderName.compareTo(b.folderName));
  final byUid = <String, ListedSong>{};
  final reassigned = <UidReassignment>[];
  for (final listed in ordered) {
    final stored = listed.info["uid"];
    final uid = stored is String && stored.isNotEmpty ? stored : null;
    if (uid != null && !byUid.containsKey(uid)) {
      byUid[uid] = listed;
      continue;
    }
    final fresh = newUid(byUid.keys.toSet());
    listed.info["uid"] = fresh;
    byUid[fresh] = ListedSong(
      folderName: listed.folderName,
      info: listed.info,
      repairs: [
        ...listed.repairs,
        if (uid != null)
          SongInfoRepair.uidReassigned
        else
          SongInfoRepair.uidAdded,
      ],
      fileNames: listed.fileNames,
    );
    if (uid != null) {
      reassigned.add(
        UidReassignment(
          folderName: listed.folderName,
          oldUid: uid,
          newUid: fresh,
        ),
      );
    }
  }
  return LibraryIndex(byUid: byUid, reassigned: reassigned);
}
