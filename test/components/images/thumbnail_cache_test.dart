import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/images/thumbnail_cache.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";

void main() {
  group("ThumbnailCache stale files", () {
    test("deletes the song's older thumbnails only", () async {
      final bytes = Uint8List.fromList([1]);
      final folder = MemoryFolderAccess(
        files: {
          "cache/thumbnails/abc-1111.png": bytes,
          "cache/thumbnails/abc-2222.png": bytes,
          "cache/thumbnails/abc-def-3333.png": bytes,
          "cache/thumbnails/xyz-1111.png": bytes,
          "settings.json": bytes,
        },
      );
      await ThumbnailCache.deleteStale(folder, "abc-2222.png");
      expect(folder.files.keys.toSet(), {
        "cache/thumbnails/abc-2222.png",
        "cache/thumbnails/abc-def-3333.png",
        "cache/thumbnails/xyz-1111.png",
        "settings.json",
      });
    });
  });
}
