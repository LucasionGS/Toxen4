import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/integrations/hue/hue_colors.dart";
import "package:toxen/toxen/integrations/hue/hue_manager.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "hue_fakes.dart";

void main() {
  late FakeHueTransport transport;
  late HueManager manager;
  late DateTime now;
  var playing = true;
  HueAudioLevels? levels;

  void configure({bool enabled = true, String? area = areaId}) {
    Settings.replaceAll({
      "hueEnabled": enabled,
      "hueBridgeIp": bridgeIp,
      "hueUsername": "user-key",
      "hueClientkey": "00112233445566778899AABBCCDDEEFF",
      "hueEntertainmentAreaId": area,
      "hueBrightness": 100.0,
      "hueUpdateRate": 10.0,
    });
  }

  /// Reconciles and waits until the queued session work is done.
  Future<void> reconcile() async {
    manager.reconcile();
    await manager.settled;
  }

  setUp(() {
    transport = FakeHueTransport();
    now = DateTime(2026);
    playing = true;
    levels = null;
    manager = HueManager(
      transport: transport,
      isPlaying: () => playing,
      songTime: () => Duration.zero,
      audioLevels: () => levels,
      visualizerColor: () => "#ff8000",
      isRainbow: () => false,
      clock: () => now,
      wait: (duration) async => now = now.add(duration),
      retryDelays: const [Duration(hours: 1)],
    );
  });

  tearDown(() async {
    await manager.dispose();
    Settings.replaceAll({});
  });

  group("Reconcile", () {
    test("stays disabled while Hue is off", () async {
      configure(enabled: false);
      await reconcile();
      expect(manager.status, HueStatus.disabled);
      expect(transport.requests, isEmpty);
    });

    test("is unconfigured without credentials", () async {
      configure();
      Settings.setRaw("hueClientkey", null);
      await reconcile();
      expect(manager.status, HueStatus.unconfigured);
      expect(transport.connects, isEmpty);
    });

    test("connects and streams with valid settings", () async {
      configure();
      final seen = <HueStatus>[];
      manager.addListener(() => seen.add(manager.status));
      await reconcile();
      expect(manager.status, HueStatus.streaming);
      expect(
        seen,
        containsAllInOrder([
          HueStatus.connecting,
          HueStatus.connected,
          HueStatus.streaming,
        ]),
      );
      expect(manager.channelCount, 3);
      expect(transport.connects.single.identity, "app-id");
    });

    test("does nothing when called again with the same settings", () async {
      configure();
      await reconcile();
      final requests = transport.requests.length;
      await reconcile();
      expect(transport.requests.length, requests);
      expect(transport.connects, hasLength(1));
    });

    test("picks and saves the first area when none is chosen", () async {
      configure(area: null);
      await reconcile();
      expect(manager.status, HueStatus.streaming);
      expect(Settings.get(SettingKeys.hueEntertainmentAreaId), areaId);
      // The save must not restart the session
      await reconcile();
      expect(transport.connects, hasLength(1));
    });

    test("reports a failed handshake once and waits to retry", () async {
      configure();
      transport.connectError = const HueException("handshake timed out");
      final errors = <String>[];
      manager.errors.listen(errors.add);
      await reconcile();
      await Future<void>.delayed(Duration.zero);
      expect(manager.status, HueStatus.error);
      expect(manager.lastError, "handshake timed out");
      expect(
        errors.single,
        contains("Hue connection lost: handshake timed out"),
      );
      // The area was released again
      expect(transport.putBodies.last, {"action": "stop"});
    });

    test("stops the stream and the area when disabled", () async {
      configure();
      await reconcile();
      Settings.set(SettingKeys.hueEnabled, false);
      await reconcile();
      expect(manager.status, HueStatus.disabled);
      expect(transport.closes, greaterThanOrEqualTo(1));
      expect(transport.putBodies.last, {"action": "stop"});
    });
  });

  group("Send loop", () {
    test("sends gamma-corrected frames to every channel id", () async {
      configure();
      await reconcile();
      playing = false;
      transport.frames.clear();
      await manager.tick();
      final channels = decodeChannels(transport.frames.last);
      expect([for (final c in channels) c.channelId], [0, 1, 2]);
      // Paused: the base colour at 8%
      final idle = hueChannelValue(255 * HueManager.idleLevel, 1);
      expect(channels.first.red, idle);
      expect(channels.first.blue, 0);
    });

    test("a storyboard colour holds control for its TTL", () async {
      configure();
      await reconcile();
      manager.setAllChannels(const HueRgb(0, 0, 300));
      expect(manager.computeFrameColors(), [const HueRgb(0, 0, 255)]);
      now = now.add(HueManager.storyboardTtl);
      expect(manager.computeFrameColors(), isNot([const HueRgb(0, 0, 255)]));
    });

    test("toggled off, the lights idle until a storyboard asks", () async {
      configure();
      await reconcile();
      levels = const HueAudioLevels(level: 1, bass: 1, mid: 1, treble: 1);
      expect(manager.toggleSync(), isFalse);
      final idle = manager.computeFrameColors();
      expect(idle.single, HueRgb.fromHex("#ff8000") * HueManager.idleLevel);
      manager.requestAutoFrame();
      expect(manager.computeFrameColors(), hasLength(3));
    });

    test("a lost stream schedules a reconnect", () async {
      configure();
      await reconcile();
      transport.sendError = const HueException("The stream is closed.");
      await manager.tick();
      expect(manager.status, HueStatus.error);
      expect(manager.isStreaming, isFalse);
    });

    test("brightness nudges clamp to 0-100", () {
      configure();
      expect(manager.nudgeBrightness(10), 100);
      expect(manager.nudgeBrightness(-30), 70);
      expect(Settings.get(SettingKeys.hueBrightness), 70);
    });
  });

  group("Audio-reactive colours", () {
    // Treble 0.05, mids 0.4, bass 1: see the band test in hue_api_test
    final spectrum = Uint8List.fromList([
      0,
      0,
      0,
      51,
      102,
      102,
      102,
      102,
      255,
      255,
    ]);

    test("uniform mode follows one envelope", () async {
      configure();
      await reconcile();
      levels = HueAudioLevels.fromSpectrum(spectrum);
      final colors = manager.computeAutoColors();
      final raw = 0.55 * levels!.level + 0.45 * levels!.bass;
      final level = (raw * HueManager.attack * 1.5).clamp(0.0, 1.0);
      expect(colors, hasLength(3));
      expect(colors.first.red, closeTo(255 * level, 1e-9));
      expect(colors.first.green, closeTo(128 * level, 1e-9));
      // Silence releases slowly
      levels = HueAudioLevels.fromSpectrum(Uint8List(10));
      final released = manager.computeAutoColors().first.red;
      expect(
        released,
        closeTo(255 * raw * HueManager.attack * 0.88 * 1.5, 1e-6),
      );
    });

    test("spectrum mode gives each third of the room its band", () async {
      configure();
      Settings.set(SettingKeys.hueSyncMode, "spectrum");
      await reconcile();
      levels = HueAudioLevels.fromSpectrum(spectrum);
      final colors = manager.computeAutoColors();
      // By x: channel 1 (left) bass, channel 2 (middle) mids, channel 0
      // (right) treble
      double band(double raw) =>
          (raw * HueManager.attack * 1.5).clamp(HueManager.syncFloor, 1.0);
      expect(colors[1].red, closeTo(255 * band(1), 1e-9));
      expect(colors[2].red, closeTo(255 * band(0.4), 1e-9));
      expect(colors[0].red, closeTo(255 * band(51 / 1020), 1e-9));
    });

    test("without audio the lights sit at 30%", () async {
      configure();
      await reconcile();
      expect(
        manager.computeAutoColors().first,
        HueRgb.fromHex("#ff8000") * 0.3,
      );
    });
  });

  group("Identify and diagnostics", () {
    test("identify needs a live stream", () async {
      configure(enabled: false);
      await expectLater(manager.identify(), throwsA(isA<HueException>()));
    });

    test("identify blinks red, green, blue, white and off", () async {
      configure();
      await reconcile();
      await manager.identify();
      expect(manager.computeFrameColors(), [HueRgb.black]);
    });

    test("diagnostics report the live session without touching it", () async {
      configure();
      await reconcile();
      final report = await manager.runDiagnostics();
      expect(report, contains('Streaming LIVE to "Living room" (3 channels)'));
      expect(report, contains("Entertainment supported"));
      expect(transport.connects, hasLength(1));
    });

    test("diagnostics explain a missing registration", () async {
      Settings.replaceAll({});
      expect(
        await manager.runDiagnostics(),
        startsWith("Cannot run diagnostics: Hue bridge is not configured."),
      );
    });
  });
}
