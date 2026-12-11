// ignore: depend_on_referenced_packages
import "package:fake_async/fake_async.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/audio/audio_engine.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/sleep_timer.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/song_storage.dart";

import "../fakes/fake_audio_engine.dart";

/// A storage whose songs play from a fixed file path.
class _FileStorage implements SongStorage {
  @override
  String? fileLocation(Song song, [String? relPath]) => null;

  @override
  Future<AudioSource?> audioSource(Song song, String relPath) async =>
      const AudioSource.file("/cache/song.mp3");

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Song _song() => Song(uid: "SONGUID")
  ..title = "Sleepy"
  ..duration = const Duration(minutes: 3)
  ..paths.media = "song.mp3"
  ..storage = _FileStorage();

class _Rig {
  _Rig(FakeAsync async) : engine = FakeAudioEngine() {
    player = MusicPlayerController(
      engine: engine,
      mediaTools: const NoMediaTools(),
    );
    timer = SleepTimer(player);
    player.init();
    timer.events.stopped.listen((_) => stopped++);
    async.flushMicrotasks();
    player.playSong(_song());
    async.flushMicrotasks();
  }

  final FakeAudioEngine engine;
  late final MusicPlayerController player;
  late final SleepTimer timer;
  int stopped = 0;

  void dispose() {
    timer.dispose();
    player.dispose();
  }
}

void main() {
  setUp(() => Settings.set(SettingKeys.volume, 80.0));

  test("a countdown pauses playback when its time is up", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      expect(rig.player.isPlaying, isTrue);

      rig.timer.start(const Duration(minutes: 15));
      expect(rig.timer.mode, SleepTimerMode.countdown);
      expect(rig.timer.isActive, isTrue);
      expect(rig.timer.remaining.value, const Duration(minutes: 15));

      async.elapse(const Duration(minutes: 14, seconds: 59));
      expect(rig.player.isPlaying, isTrue);
      expect(rig.timer.remaining.value, const Duration(seconds: 1));

      async.elapse(const Duration(seconds: 2));
      expect(rig.player.isPlaying, isFalse);
      expect(rig.timer.isActive, isFalse);
      expect(rig.timer.remaining.value, isNull);
      expect(rig.stopped, 1);
      rig.dispose();
    });
  });

  test("the remaining time ticks once a second", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      final seen = <Duration?>[];
      rig.timer.remaining.addListener(
        () => seen.add(rig.timer.remaining.value),
      );
      rig.timer.start(const Duration(minutes: 1));
      seen.clear();
      async.elapse(const Duration(seconds: 3));
      expect(seen, [
        const Duration(seconds: 59),
        const Duration(seconds: 58),
        const Duration(seconds: 57),
      ]);
      rig.dispose();
    });
  });

  test("the fade lowers the output but never writes the volume setting", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      expect(rig.engine.volume, closeTo(0.8, 1e-9));

      rig.timer.start(const Duration(minutes: 1));
      async.elapse(const Duration(seconds: 49));
      expect(rig.engine.volume, closeTo(0.8, 1e-9));

      async.elapse(const Duration(seconds: 6));
      expect(rig.engine.volume, lessThan(0.5));
      expect(rig.engine.volume, greaterThan(0));
      expect(Settings.get(SettingKeys.volume), 80.0);

      async.elapse(const Duration(seconds: 6));
      expect(rig.player.isPlaying, isFalse);
      expect(rig.engine.volume, closeTo(0.8, 1e-9));
      expect(Settings.get(SettingKeys.volume), 80.0);
      expect(rig.player.volume, closeTo(0.8, 1e-9));
      rig.dispose();
    });
  });

  test("a short countdown fades over its whole length", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      rig.timer.start(const Duration(seconds: 4));
      async.elapse(const Duration(seconds: 2));
      expect(rig.engine.volume, closeTo(0.4, 0.05));
      async.elapse(const Duration(seconds: 3));
      expect(rig.player.isPlaying, isFalse);
      expect(rig.engine.volume, closeTo(0.8, 1e-9));
      rig.dispose();
    });
  });

  test("cancel stops the countdown and restores a fading volume", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      rig.timer.start(const Duration(seconds: 30));
      async.elapse(const Duration(seconds: 25));
      expect(rig.engine.volume, lessThan(0.8));

      rig.timer.cancel();
      expect(rig.timer.isActive, isFalse);
      expect(rig.engine.volume, closeTo(0.8, 1e-9));

      async.elapse(const Duration(minutes: 5));
      expect(rig.player.isPlaying, isTrue);
      expect(rig.stopped, 0);
      rig.dispose();
    });
  });

  test("starting again replaces the running countdown", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      rig.timer.start(const Duration(minutes: 15));
      async.elapse(const Duration(minutes: 10));
      rig.timer.start(const Duration(minutes: 30));
      expect(rig.timer.remaining.value, const Duration(minutes: 30));

      async.elapse(const Duration(minutes: 20));
      expect(rig.player.isPlaying, isTrue);
      async.elapse(const Duration(minutes: 11));
      expect(rig.player.isPlaying, isFalse);
      expect(rig.stopped, 1);
      rig.dispose();
    });
  });

  test("pausing and seeking by hand keep the timer", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      rig.timer.start(const Duration(minutes: 5));
      rig.player.pause();
      rig.player.seek(const Duration(seconds: 30));
      async.flushMicrotasks();
      expect(rig.timer.isActive, isTrue);

      rig.player.resume();
      async.elapse(const Duration(minutes: 6));
      expect(rig.player.isPlaying, isFalse);
      expect(rig.stopped, 1);
      rig.dispose();
    });
  });

  test("a countdown that ends while paused stays quiet", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      rig.player.pause();
      async.flushMicrotasks();
      rig.timer.start(const Duration(seconds: 20));
      async.elapse(const Duration(seconds: 21));
      expect(rig.timer.isActive, isFalse);
      expect(rig.stopped, 0);
      expect(rig.engine.volume, closeTo(0.8, 1e-9));
      rig.dispose();
    });
  });

  test("end of song pauses instead of advancing", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      rig.timer.startAtEndOfSong();
      expect(rig.timer.mode, SleepTimerMode.endOfSong);
      expect(rig.timer.remaining.value, isNull);
      async.elapse(const Duration(hours: 1));
      expect(rig.timer.isActive, isTrue);

      rig.engine.end();
      async.flushMicrotasks();

      expect(rig.engine.loaded, hasLength(1));
      expect(rig.player.isPlaying, isFalse);
      expect(rig.timer.isActive, isFalse);
      expect(rig.player.holdAtSongEnd, isFalse);
      expect(rig.stopped, 1);
      rig.dispose();
    });
  });

  test("end of song also holds with repeat on", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      rig.player.repeat = true;
      rig.timer.startAtEndOfSong();

      rig.engine.end();
      async.flushMicrotasks();

      expect(rig.player.isPlaying, isFalse);
      expect(rig.stopped, 1);
      rig.player.repeat = false;
      rig.dispose();
    });
  });

  test("cancel releases the end-of-song hold", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      rig.timer.startAtEndOfSong();
      expect(rig.player.holdAtSongEnd, isTrue);
      rig.timer.cancel();
      expect(rig.player.holdAtSongEnd, isFalse);
      rig.dispose();
    });
  });

  test("cancelling end of song lets the song end as usual", () {
    fakeAsync((async) {
      final rig = _Rig(async);
      rig.timer.startAtEndOfSong();
      rig.timer.cancel();

      rig.engine.end();
      async.flushMicrotasks();

      expect(rig.stopped, 0);
      expect(rig.player.holdAtSongEnd, isFalse);
      rig.dispose();
    });
  });
}
