import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/playlists.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

void main() {
  late Directory temp;
  late String library;

  List<Map<String, Object?>> saved() => (jsonDecode(
    File(p.join(library, Playlists.fileName)).readAsStringSync(),
  ) as List<Object?>).cast<Map<String, Object?>>();

  Future<void> load({bool readOnly = false}) async {
    File(p.join(library, Playlists.fileName)).writeAsStringSync(
      jsonEncode([
        {"id": "a", "name": "Chill", "songList": <String>[]},
        {"id": "b", "name": "Rock", "songList": <String>[]},
      ]),
    );
    await Playlists.load(
      LocalSongStorage(library, isReadOnly: readOnly),
      persist: false,
    );
  }

  setUp(() {
    temp = Directory.systemTemp.createTempSync("toxen_playlists_test");
    library = p.join(temp.path, "library");
    Directory(library).createSync();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test("rename trims, re-sorts and saves", () async {
    await load();
    await Playlists.rename(Playlists.byId("a")!, "  Zen ");
    expect(
      [for (final playlist in Playlists.all) playlist.name],
      ["Rock", "Zen"],
    );
    expect(saved().map((entry) => entry["name"]), ["Rock", "Zen"]);
  });

  test("rename keeps the same name for the same playlist", () async {
    await load();
    await Playlists.rename(Playlists.byId("a")!, "Chill");
    expect(Playlists.byId("a")!.name, "Chill");
  });

  test("rename refuses an empty or taken name", () async {
    await load();
    final chill = Playlists.byId("a")!;
    expect(
      () => Playlists.rename(chill, "   "),
      throwsA(isA<ToxenException>()),
    );
    expect(
      () => Playlists.rename(chill, "Rock"),
      throwsA(isA<ToxenException>()),
    );
    expect(chill.name, "Chill");
  });

  test("name errors and duplicate checks", () async {
    await load();
    expect(Playlists.nameError(""), "Playlist name cannot be empty");
    expect(Playlists.nameError(" Chill "), "This name already exists");
    expect(Playlists.nameError("Chill", except: Playlists.byId("a")), isNull);
    expect(Playlists.isNameTaken("chill"), isFalse);
    expect(Playlists.isNameTaken("chill", ignoreCase: true), isTrue);
  });

  test("a read-only library refuses a rename", () async {
    await load(readOnly: true);
    expect(
      () => Playlists.rename(Playlists.byId("a")!, "New"),
      throwsA(isA<ToxenException>()),
    );
    expect(Playlists.byId("a")!.name, "Chill");
  });

  test(
    "a background is copied under a random name and can be removed",
    () async {
      await load();
      final chill = Playlists.byId("a")!;
      final folder = MemoryFolderAccess();
      await Playlists.setBackgroundImage(
        chill,
        library: folder,
        bytes: Uint8List.fromList([1, 2, 3]),
        extension: ".PNG",
      );
      final name = chill.background!;
      expect(name, matches(RegExp(r"^[A-Za-z0-9]{16}\.png$")));
      expect(folder.files["${Playlists.backgroundFolder}/$name"], [1, 2, 3]);
      expect(saved().first["background"], name);

      await Playlists.setApplyBackground(chill, true);
      expect(saved().first["applyBackground"], isTrue);

      await Playlists.clearBackground(chill);
      expect(chill.background, isNull);
      expect(saved().first.containsKey("background"), isFalse);
    },
  );
}
