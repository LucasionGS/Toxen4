import "package:flutter/foundation.dart";

import "../../toxen/song.dart";

/// The songs picked with Ctrl+click or Ctrl+drag in the song list
/// (`LIB-15`), by uid.
///
/// Selected songs that a search or playlist change hides are dropped by the
/// panel.
class SongSelection extends ChangeNotifier {
  /// The selection of the song list. It is shared, as Toxen3 keeps the
  /// selected flag on the song, so it survives switching sections.
  static final shared = SongSelection();

  final _uids = <String>{};

  /// How many songs are selected.
  int get length => _uids.length;

  /// Whether nothing is selected.
  bool get isEmpty => _uids.isEmpty;

  /// Whether [song] is selected.
  bool contains(Song song) => _uids.contains(song.uid);

  /// The selected songs among [songs], in the order of [songs].
  List<Song> pick(Iterable<Song> songs) => [
    for (final song in songs)
      if (_uids.contains(song.uid)) song,
  ];

  /// Selects [song] if it isn't, deselects it if it is.
  void toggle(Song song) {
    if (!_uids.remove(song.uid)) _uids.add(song.uid);
    notifyListeners();
  }

  /// Selects [song].
  void add(Song song) {
    if (_uids.add(song.uid)) notifyListeners();
  }

  /// Deselects every song.
  void clear() {
    if (_uids.isEmpty) return;
    _uids.clear();
    notifyListeners();
  }

  /// Deselects the songs that are not in [songs], such as the ones a search
  /// or a playlist change hid.
  void retainOnly(Iterable<Song> songs) {
    final keep = {for (final song in songs) song.uid};
    final before = _uids.length;
    _uids.retainWhere(keep.contains);
    if (_uids.length != before) notifyListeners();
  }
}
