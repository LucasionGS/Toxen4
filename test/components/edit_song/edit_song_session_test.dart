import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/edit_song/edit_song_session.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";

void main() {
  late Directory temp;
  late String library;

  File info() => File(p.join(library, "A", "info.json"));

  Map<String, Object?> readInfo() =>
      jsonDecode(info().readAsStringSync()) as Map<String, Object?>;

  setUp(() {
    temp = Directory.systemTemp.createTempSync("toxen_edit_song_test");
    library = p.join(temp.path, "library");
    info()
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode({
          "uid": "song-a",
          "artist": "Old artist",
          "title": "Old title",
          "futureKey": {"kept": true},
          "paths": {"dirname": "A", "media": "a.mp3"},
        }),
      );
    File(p.join(library, "A", "a.mp3")).writeAsStringSync("x");
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test("an edit saves to info.json and keeps unknown keys", () async {
    await SongLibrary.load(LocalSongStorage(library));
    final session = EditSongSession(SongLibrary.getSong("song-a")!);
    session
      ..editSong(
        (song) => song
          ..artist = "New artist"
          ..title = "New title",
      )
      ..edit((settings) => settings.backgroundDim = 40, save: false);
    expect(session.hasUnsavedChanges, isTrue);
    await session.commit();
    session.dispose();

    final saved = readInfo();
    expect(saved["artist"], "New artist");
    expect(saved["title"], "New title");
    expect(saved["backgroundDim"], 40);
    expect(saved["futureKey"], {"kept": true});
    expect(saved["uid"], "song-a");
  });

  test("an edit tells SongLibrary.edits at once, before it is saved", () async {
    await SongLibrary.load(LocalSongStorage(library));
    var edits = 0;
    void listener() => edits++;
    SongLibrary.edits.addListener(listener);
    addTearDown(() => SongLibrary.edits.removeListener(listener));
    final session = EditSongSession(SongLibrary.getSong("song-a")!);
    session.setPath("background", "b.jpg", save: false);
    expect(edits, 1);
    expect(SongLibrary.getSong("song-a")!.paths.background, "b.jpg");
    session.dispose();
  });

  test("a read-only library is not written", () async {
    final before = info().readAsStringSync();
    await SongLibrary.load(LocalSongStorage(library, isReadOnly: true));
    final session = EditSongSession(SongLibrary.getSong("song-a")!);
    expect(session.isEditable, isFalse);
    session.editSong((song) => song.title = "New title", save: true);
    await session.commit();
    session.dispose();
    expect(info().readAsStringSync(), before);
  });
}
