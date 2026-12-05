/// A small web entrypoint that checks the parts of the web build that depend
/// on the host: the Rust WebAssembly, soloud (threaded or single-threaded),
/// playback, the browser media session and `fetch`. It doesn't need the song
/// library, so it runs on any build of the web platform.
///
/// Prints one `[startup] Step: detail` or `[startup] Step failed: error`
/// line per step, as `bootstrap.dart` does, for
/// `tool/web_smoke/web_smoke.ts --probe`.
///
/// Build: `tool/build_web.sh --probe`
library;

import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:math" as math;
import "dart:typed_data";

import "package:flutter/widgets.dart";
import "package:toxen/src/rust/api/ping.dart" as native;
import "package:toxen/src/rust/frb_generated.dart";
import "package:toxen/toxen/audio/audio_engine.dart";
import "package:toxen/toxen/audio/soloud_audio_engine.dart";
import "package:toxen/toxen/platform/media_session.dart";
import "package:toxen/toxen/platform/web/web_fetch.dart";
import "package:toxen/toxen/platform/web/web_isolation.dart";
import "package:toxen/toxen/platform/web/web_media_session.dart";
import "package:toxen/toxen/toxen_exception.dart";
import "package:web/web.dart" as web;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text("Toxen web probe")),
    ),
  );

  await _step("Build", () async {
    const isWasm = bool.fromEnvironment("dart.tool.dart2wasm");
    return isWasm ? "dart2wasm" : "dart2js";
  });

  await _step("Isolation", () async {
    return isCrossOriginIsolated
        ? "cross-origin isolated, SharedArrayBuffer available"
        : "not isolated, single-threaded";
  });

  await _step("Rust", () async {
    final unavailable = webNativeLibraryUnavailableReason();
    if (unavailable != null) throw ToxenException(unavailable);
    await RustLib.init();
    return native.ping();
  });

  final engine = SoloudAudioEngine();
  await _step("Audio", () async {
    await engine.init();
    final flavor = _soloudBuild();
    return "${engine.name} ready ($flavor build)";
  });

  await _step("Playback", () async {
    final track = await engine.load(
      AudioSource.bytes("tone.wav", _toneWav(const Duration(seconds: 2))),
    );
    await engine.play(track);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final position = engine.position;
    if (!engine.isPlaying || position <= Duration.zero) {
      throw StateError(
        "The tone didn't advance (playing: ${engine.isPlaying}, "
        "position: $position).",
      );
    }
    await engine.stop();
    await engine.unload(track);
    return "tone played to ${position.inMilliseconds} ms";
  });

  await _step("Media session", () async {
    final session = createWebMediaSession();
    if (!session.isAvailable) return "not available in this browser";
    await session.start();
    await session.setNowPlaying(
      const NowPlaying(
        id: "probe",
        title: "Probe tone",
        artist: "Toxen",
        duration: Duration(seconds: 2),
      ),
    );
    await session.setPlayback(
      MediaPlaybackState(
        hasSong: true,
        isPlaying: true,
        position: Duration.zero,
        updatedAt: DateTime.now(),
      ),
    );
    final browser = web.window.navigator.mediaSession;
    final title = browser.metadata?.title;
    final state = browser.playbackState;
    await session.dispose();
    if (title != "Probe tone" || state != "playing") {
      throw StateError("The browser shows \"$title\" ($state).");
    }
    return "metadata and playback state set";
  });

  await _step("Fetch", () async {
    final text = await webFetchText(Uri.base.resolve("version.json"));
    return "version.json, ${text.length} characters";
  });

  await _step("Fetch error", () async {
    try {
      await webFetchText(Uri.base.resolve("missing-file.json"));
    } catch (error) {
      return "reported: $error";
    }
    throw StateError("A missing file didn't throw.");
  });
}

Future<void> _step(String name, Future<String> Function() step) async {
  try {
    final detail = await step();
    debugPrint("[startup] $name: $detail");
  } catch (error) {
    debugPrint("[startup] $name failed: $error");
  }
}

/// The soloud WebAssembly flavor `init_soloud.js` picked: `mt`, `st` or
/// `manual`.
String _soloudBuild() {
  final flavor = web.window.getProperty("flutter_soloud_build".toJS);
  return flavor.isA<JSString>() ? (flavor as JSString).toDart : "unknown";
}

/// A quiet 440 Hz mono WAV of [length]. The smoke runs mute the browser
/// anyway.
Uint8List _toneWav(Duration length) {
  const sampleRate = 44100;
  final samples = sampleRate * length.inMilliseconds ~/ 1000;
  final data = ByteData(44 + samples * 2);
  void ascii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      data.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  ascii(0, "RIFF");
  data.setUint32(4, 36 + samples * 2, Endian.little);
  ascii(8, "WAVE");
  ascii(12, "fmt ");
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // Mono
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  ascii(36, "data");
  data.setUint32(40, samples * 2, Endian.little);
  for (var i = 0; i < samples; i++) {
    final value = math.sin(2 * math.pi * 440 * i / sampleRate) * 0.05;
    data.setInt16(44 + i * 2, (value * 32767).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}
