import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/import/song_file_export.dart";
import "package:toxen/toxen/media_formats.dart";
import "package:toxen/toxen/platform/picked_file.dart";
import "package:toxen/toxen/result.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";
import "package:toxen/toxen/toxen_exception.dart";

const _srt = "1\n00:00:01,000 --> 00:00:02,500\nHello\n\n";

void main() {
  late Directory temp;
  late LocalSongStorage storage;
  late Song song;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync("toxen_export_test");
    final library = p.join(temp.path, "library");
    Directory(library).createSync();
    storage = LocalSongStorage(library);
    await SongLibrary.load(storage);
    final results = await SongLibrary.importMedia([
      MemoryPickedFile(
        "Artist - Title.mp3",
        Uint8List.fromList(utf8.encode("audio")),
      ),
    ]);
    song = (results.single as Success<Song>).data;
    await storage.writeFile(song, "lyrics/Title.srt", SongWriteData.text(_srt));
    await storage.writeFile(song, "b cover.png", SongWriteData.text("b"));
    await storage.writeFile(song, "A cover.jpg", SongWriteData.text("a"));
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test("lists the files with the given extensions, sorted by name", () async {
    expect(await SongFileExport.list(song, storage, imageExtensions), [
      "A cover.jpg",
      "b cover.png",
    ]);
    expect(await SongFileExport.list(song, storage, subtitleExtensions), [
      "lyrics/Title.srt",
    ]);
  });

  test("reads a file under its own name without folders", () async {
    final file = await SongFileExport.read(song, storage, "lyrics/Title.srt");

    expect(file.fileName, "Title.srt");
    expect(utf8.decode(file.bytes), _srt);
  });

  test("converts a subtitle file to another format", () async {
    final file = await SongFileExport.read(
      song,
      storage,
      "lyrics/Title.srt",
      subtitleFormat: SubtitleFormat.vtt,
    );

    expect(file.fileName, "Title.vtt");
    final text = utf8.decode(file.bytes);
    expect(text, startsWith("WEBVTT"));
    expect(text, contains("00:00:01.000 --> 00:00:02.500"));
  });

  test("keeps a subtitle file that is in the chosen format", () async {
    final file = await SongFileExport.read(
      song,
      storage,
      "lyrics/Title.srt",
      subtitleFormat: SubtitleFormat.srt,
    );

    expect(file.fileName, "Title.srt");
    expect(utf8.decode(file.bytes), _srt);
  });

  test("a file that is gone fails with a sentence", () async {
    expect(
      SongFileExport.read(song, storage, "missing.png"),
      throwsA(isA<SongStorageException>()),
    );
  });

  test("names the package after the song", () async {
    final package = await SongFileExport.package(song, storage);

    expect(package.fileName, "Artist - Title.txz");
    expect(package.bytes, isNotEmpty);
  });
}
