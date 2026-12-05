@TestOn("browser")
library;

import "dart:convert";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/web/opfs_blob.dart";
import "package:toxen/toxen/platform/web/opfs_directory_tree.dart";
import "package:toxen/toxen/platform/web/opfs_folder_access.dart";
import "package:toxen/toxen/platform/web/opfs_song_storage.dart";
import "package:toxen/toxen/platform/web/opfs_writer.dart";
import "package:toxen/toxen/platform/web/web_storage.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";
import "package:web/web.dart" as web;

import "opfs_song_storage_suite.dart";

/// The web storage in the browser's origin private file system. Each test
/// works in its own folder under `toxen-test/`, removed at the end; the test
/// browser has a fresh profile, so nothing else is in OPFS.
void main() {
  const testRoot = "toxen-test";
  var treeCounter = 0;

  OpfsDirectoryTree newTree({bool useWorkerWrites = false}) =>
      OpfsDirectoryTree(
        [testRoot, "tree${treeCounter++}"],
        label: "opfs:test",
        useWorkerWrites: useWorkerWrites,
      );

  tearDownAll(
    () => OpfsDirectoryTree(
      const [],
      label: "opfs:",
    ).delete(const [testRoot], recursive: true),
  );

  opfsStorageSuite("OPFS with createWritable", newTree);
  opfsStorageSuite(
    "OPFS through the worker writer",
    () => newTree(useWorkerWrites: true),
  );

  group("OPFS tree", () {
    test("the browser under test has createWritable and OPFS", () {
      expect(OpfsDirectoryTree.isSupported, isTrue);
    });

    for (final useWorker in [false, true]) {
      final name = useWorker ? "worker" : "createWritable";

      test(
        "$name: replacing a file swaps it whole and leaves no swap files",
        () async {
          final tree = newTree(useWorkerWrites: useWorker);
          final big = Uint8List(3 * 1024 * 1024)..fillRange(0, 3145728, 7);
          await tree.writeBytes(["song", "track.mp3"], big);
          final reads = <Future<Uint8List?>>[];
          final writes = <Future<void>>[];
          for (var i = 0; i < 4; i++) {
            writes.add(
              tree.writeBytes([
                "song",
                "track.mp3",
              ], Uint8List(1024 * (i + 1))..fillRange(0, 1024 * (i + 1), i)),
            );
            reads.add(tree.readBytes(["song", "track.mp3"]));
          }
          await Future.wait(writes);
          // Every read sees one whole version, never a mix
          for (final read in await Future.wait(reads)) {
            expect(read, isNotNull);
            expect(read!.toSet(), hasLength(1));
            expect(
              read.length == big.length || read.length % 1024 == 0,
              isTrue,
            );
          }
          final last = (await tree.readBytes(["song", "track.mp3"]))!;
          expect(last.length, 4096);
          expect(last.every((byte) => byte == 3), isTrue);
          final names = (await tree.list(["song"])).map((entry) => entry.name);
          expect(names, ["track.mp3"]);
        },
      );

      test("$name: a missing parent fails without createParents", () async {
        final tree = newTree(useWorkerWrites: useWorker);
        await expectLater(
          tree.writeBytes(
            ["gone", "info.json"],
            utf8.encode("{}"),
            createParents: false,
          ),
          throwsA(isA<SongStorageException>()),
        );
        expect(await tree.isDirectory(["gone"]), isFalse);
      });
    }

    test("swap files left by a cut-off worker write are hidden", () async {
      final tree = newTree();
      await tree.writeBytes(["s", "a.mp3"], Uint8List(4));
      await tree.writeBytes(["s", "${OpfsWriter.swapPrefix}abc"], Uint8List(4));
      final names = (await tree.list(["s"])).map((entry) => entry.name);
      expect(names, ["a.mp3"]);
    });

    test("listing restores or removes the swap files writes left", () async {
      final tree = newTree();
      const prefix = OpfsWriter.swapPrefix;
      await tree.writeBytes(["s", "a.mp3"], Uint8List(4));
      // Complete, target missing: restored
      await tree.writeBytes(["s", "${prefix}k1-4-b.mp3"], Uint8List(4));
      await tree.writeBytes([
        "s",
        "${prefix}k0-4-b.mp3",
      ], Uint8List.fromList([9, 9, 9, 9]));
      // Cut short, target written since, and an older unnamed one: removed
      await tree.writeBytes(["s", "${prefix}k2-10-c.mp3"], Uint8List(4));
      await tree.writeBytes(["s", "${prefix}k3-4-a.mp3"], Uint8List(4));
      await tree.writeBytes(["s", "${prefix}abc"], Uint8List(4));

      final names = (await tree.list(["s"])).map((entry) => entry.name);
      expect(names.toList()..sort(), ["a.mp3", "b.mp3"]);
      expect(await tree.readBytes(["s", "b.mp3"]), hasLength(4));
      for (final swap in ["k0-4-b.mp3", "k1-4-b.mp3", "k2-10-c.mp3"]) {
        expect(await tree.isFile(["s", "$prefix$swap"]), isFalse);
      }
      expect(await tree.isFile(["s", "${prefix}k3-4-a.mp3"]), isFalse);
      expect(await tree.isFile(["s", "${prefix}abc"]), isFalse);
      expect(await tree.isFile(["s", "c.mp3"]), isFalse);
    });

    test("reading a missing file restores it from a complete swap", () async {
      final tree = newTree();
      await tree.writeBytes([
        "s",
        "${OpfsWriter.swapPrefix}k1-3-a.mp3",
      ], Uint8List.fromList([1, 2, 3]));
      expect(await tree.readBytes(["s", "a.mp3"]), [1, 2, 3]);
      expect(await tree.readBytes(["s", "none.mp3"]), isNull);
    });

    test(
      "createWritable failing leaves no empty file and the old content",
      () async {
        final tree = newTree();
        await tree.writeBytes(["w", "old.bin"], Uint8List.fromList([5]));
        _evalJs(
          "FileSystemFileHandle.prototype.__toxenCreateWritable = "
          "FileSystemFileHandle.prototype.createWritable; "
          "FileSystemFileHandle.prototype.createWritable = () => "
          "Promise.reject(new DOMException('Off in this test.', "
          "'NoModificationAllowedError'));",
        );
        try {
          await expectLater(
            tree.writeBytes(["w", "new.bin"], Uint8List(4)),
            throwsA(isA<SongStorageException>()),
          );
          await expectLater(
            tree.writeBytes(["w", "old.bin"], Uint8List(4)),
            throwsA(isA<SongStorageException>()),
          );
        } finally {
          _evalJs(
            "FileSystemFileHandle.prototype.createWritable = "
            "FileSystemFileHandle.prototype.__toxenCreateWritable; "
            "delete FileSystemFileHandle.prototype.__toxenCreateWritable;",
          );
        }
        expect(await tree.isFile(["w", "new.bin"]), isFalse);
        expect(await tree.readBytes(["w", "old.bin"]), [5]);
      },
    );

    test("worker: a move failing after the target is gone keeps the new "
        "content", () async {
      final tree = newTree(useWorkerWrites: true);
      await tree.writeBytes(["s", "a.mp3"], Uint8List.fromList([1, 1]));
      await tree.writeBytes(["s", "b.mp3"], Uint8List.fromList([1, 1]));
      OpfsWriter.testPrelude =
          "FileSystemFileHandle.prototype.move = () => Promise.reject("
          "new DOMException('Off in this test.', "
          "'NoModificationAllowedError'));";
      try {
        for (final name in ["a.mp3", "b.mp3"]) {
          await expectLater(
            tree.writeBytes(["s", name], Uint8List.fromList([2, 2, 2])),
            throwsA(
              isA<SongStorageException>().having(
                (error) => error.message,
                "message",
                contains("kept the new content"),
              ),
            ),
          );
        }
      } finally {
        OpfsWriter.testPrelude = "";
      }
      // The old files are gone, the new content waits in swap files
      expect(await tree.isFile(["s", "a.mp3"]), isFalse);
      expect(await tree.readBytes(["s", "a.mp3"]), [2, 2, 2]);
      final names = (await tree.list(["s"])).map((entry) => entry.name);
      expect(names.toList()..sort(), ["a.mp3", "b.mp3"]);
      expect(await tree.readBytes(["s", "b.mp3"]), [2, 2, 2]);
    });

    test("worker: a stuck worker times out and is replaced", () async {
      final tree = newTree(useWorkerWrites: true);
      OpfsWriter.baseTimeout = const Duration(milliseconds: 300);
      OpfsWriter.testPrelude = "StorageManager.prototype.getDirectory = () => new Promise(() => {});";
      try {
        await expectLater(
          tree.writeBytes(["t", "a.bin"], Uint8List(4)),
          throwsA(
            isA<SongStorageException>().having(
              (error) => error.message,
              "message",
              contains("stopped answering"),
            ),
          ),
        );
      } finally {
        OpfsWriter.testPrelude = "";
        OpfsWriter.baseTimeout = const Duration(seconds: 60);
      }
      await tree.writeBytes(["t", "a.bin"], Uint8List.fromList([7]));
      expect(await tree.readBytes(["t", "a.bin"]), [7]);
    });

    for (final useWorker in [false, true]) {
      test("${useWorker ? "worker" : "createWritable"}: a Blob is streamed "
          "in without reading it", () async {
        final tree = newTree(useWorkerWrites: useWorker);
        final data = Uint8List(3 * 1024 * 1024 + 5);
        for (var i = 0; i < data.length; i++) {
          data[i] = i % 251;
        }
        await tree.writeBlob(
          ["b", "big.bin"],
          OpfsBlob(web.Blob([data.toJS].toJS)),
          readBytes: () async => throw StateError("Read instead of streamed."),
        );
        final back = (await tree.readBytes(["b", "big.bin"]))!;
        expect(back.length, data.length);
        expect(
          back.sublist(back.length - 300),
          data.sublist(data.length - 300),
        );
      });
    }

    test("files and folders don't stand in for each other", () async {
      final tree = newTree();
      await tree.writeBytes(["dir", "file"], Uint8List(1));
      expect(await tree.isFile(["dir"]), isFalse);
      expect(await tree.isDirectory(["dir", "file"]), isFalse);
      expect(await tree.readBytes(["dir"]), isNull);
      expect(await tree.list(["dir", "file"]), isEmpty);
      expect(await tree.createDirectory(["dir"]), isFalse);
      await expectLater(
        tree.delete(["dir"]),
        throwsA(isA<SongStorageException>()),
      );
      await tree.delete(["dir"], recursive: true);
      expect(await tree.isDirectory(["dir"]), isFalse);
    });

    test("listing with stats gives size and modification time", () async {
      final tree = newTree();
      final before = DateTime.now().subtract(const Duration(seconds: 5));
      await tree.writeBytes(["a.bin"], Uint8List(10));
      final entry = (await tree.list(const [], withStats: true)).single;
      expect(entry.sizeBytes, 10);
      expect(entry.modified!.isAfter(before), isTrue);
    });
  });

  group("WebStorage", () {
    setUp(WebStorage.reset);
    tearDownAll(WebStorage.reset);

    test("app data and library live in OPFS and survive reopening", () async {
      final appData = await WebStorage.openAppData();
      expect(appData, isA<OpfsFolderAccess>());
      expect(appData.path, "opfs:appdata");
      expect(WebStorage.isPersistent, isTrue);
      await appData.writeText("settings.json", "{\"volume\":50}");

      final library = WebStorage.openLibrary(WebStorage.libraryFolder);
      expect(library, isA<OpfsSongStorage>());
      expect(library.libraryPath, WebStorage.libraryFolder);
      expect(library.kind, SongStorageKind.device);
      final folder = await library.createSongFolder("Artist - Title");
      final song = Song(
        uid: "web1",
        paths: SongPaths(dirname: folder, media: "a.mp3"),
      );
      await library.writeFile(song, "a.mp3", const SongWriteData.text("x"));
      await library.saveInfo(song);

      // A "reload": everything opened again from scratch
      WebStorage.reset();
      final reopened = await WebStorage.openAppData();
      expect(await reopened.readText("settings.json"), "{\"volume\":50}");
      final listing = await WebStorage.openLibrary(
        WebStorage.libraryFolder,
        readOnly: true,
      ).listSongs();
      expect(listing.songs.map((s) => s.info["uid"]), ["web1"]);

      await OpfsDirectoryTree(
        const [],
        label: "opfs:",
      ).delete(const [WebStorage.libraryDirectory], recursive: true);
      await reopened.delete("settings.json");
    });

    test("falls back to memory when OPFS can't be opened", () async {
      final appData = await WebStorage.openAppDataWith(
        () => throw const SongStorageException("No OPFS in this test."),
      );
      expect(appData, isA<MemoryFolderAccess>());
      expect(WebStorage.isPersistent, isFalse);
      // Said plainly, so the device storage section can warn
      expect(WebStorage.isMemoryOnly, isTrue);
      expect(WebStorage.memoryFallbackReason, "No OPFS in this test.");
      final info = await WebStorage.info();
      expect(info!.isMemoryOnly, isTrue);
      expect(info.isPersistent, isFalse);
      await appData.writeText("settings.json", "{}");
      expect(await appData.readText("settings.json"), "{}");

      final library = WebStorage.openLibrary(WebStorage.libraryFolder);
      final folder = await library.createSongFolder("Memory Song");
      await library.saveInfo(
        Song(
          uid: "mem",
          paths: SongPaths(dirname: folder),
        ),
      );
      // The library reopened writable (after the import gate) keeps its songs
      final reopened = WebStorage.openLibrary(WebStorage.libraryFolder);
      final listing = await reopened.listSongs();
      expect(listing.songs.map((s) => s.info["uid"]), ["mem"]);
      expect(
        await OpfsDirectoryTree(const [
          WebStorage.libraryDirectory,
        ], label: "opfs:library").isDirectory(const ["Memory Song"]),
        isFalse,
      );
    });

    test("a second tab doesn't open while another holds the lock", () async {
      const lock = "toxen4-test-other-tab";
      // "Another tab" takes the lock and never lets go
      _evalJs("navigator.locks.request('$lock', () => new Promise(() => {}));");
      final started = DateTime.now();
      await expectLater(
        WebStorage.openAppDataWith(
          () => throw const SongStorageException("Never opened."),
          lockName: lock,
        ),
        throwsA(
          isA<ToxenException>().having(
            (error) => error.message,
            "message",
            WebStorage.alreadyOpenMessage,
          ),
        ),
      );
      // It waited for a reload's old page to let go first
      expect(
        DateTime.now().difference(started),
        greaterThan(const Duration(seconds: 1)),
      );

      // A free lock is taken once and kept for the page
      const free = "toxen4-test-free";
      for (var i = 0; i < 2; i++) {
        WebStorage.reset();
        final appData = await WebStorage.openAppDataWith(
          () => throw const SongStorageException("Memory is enough here."),
          lockName: free,
        );
        expect(appData, isA<MemoryFolderAccess>());
      }
    });

    test("storage info and persist answer", () async {
      final info = await WebStorage.info();
      expect(info, isNotNull);
      expect(info!.isMemoryOnly, isFalse);
      expect(info.quotaBytes, isNotNull);
      expect(info.quotaBytes, greaterThan(0));
      expect(await WebStorage.persist(), isA<bool>());
    });
  });
}

/// Runs [script] in the page, to break or hold browser APIs for a test.
void _evalJs(String script) {
  globalContext.callMethod<JSAny?>("eval".toJS, script.toJS);
}
