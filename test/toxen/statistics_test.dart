import "dart:convert";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/statistics.dart";

MemoryFolderAccess _folder(String? text) => MemoryFolderAccess(
  files: {
    if (text != null)
      Statistics.fileName: Uint8List.fromList(utf8.encode(text)),
  },
);

void main() {
  test("loads Toxen3's counters and keeps other keys", () async {
    final folder = _folder(
      '{"timesOpened": 312, "secondsPlayed": 845210, "songsPlayed": 4120, '
      '"totalDuration": 5}',
    );
    await Statistics.load(folder);
    expect(Statistics.timesOpened, 312);
    expect(Statistics.songsPlayed, 4120);
    expect(Statistics.timePlayed, const Duration(seconds: 845210));

    Statistics.addSongPlayed();
    await Statistics.save();
    expect(jsonDecode(utf8.decode(folder.files[Statistics.fileName]!)), {
      "timesOpened": 312,
      "secondsPlayed": 845210,
      "songsPlayed": 4121,
      "totalDuration": 5,
    });
  });

  test("a missing file starts from zero", () async {
    await Statistics.load(_folder(null));
    expect(Statistics.toJson(), {
      "timesOpened": 0,
      "secondsPlayed": 0,
      "songsPlayed": 0,
    });
  });

  test("a damaged file is kept as .corrupt and counting starts over", () async {
    final folder = _folder("oops");
    await Statistics.load(folder);
    expect(Statistics.timesOpened, 0);
    expect(utf8.decode(folder.files["statistics.json.corrupt"]!), "oops");
  });

  test(
    "start counts a launch, seconds while playing, and stop saves",
    () async {
      final folder = _folder(null);
      await Statistics.load(folder);
      var playing = true;
      Statistics.start(isPlaying: () => playing);
      expect(Statistics.timesOpened, 1);
      await Future<void>.delayed(const Duration(milliseconds: 2300));
      playing = false;
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await Statistics.stop();
      expect(Statistics.timePlayed, const Duration(seconds: 2));
      final saved = jsonDecode(
        utf8.decode(folder.files[Statistics.fileName]!),
      ) as Map<String, Object?>;
      expect(saved["secondsPlayed"], 2);
      expect(saved["timesOpened"], 1);
    },
  );
}
