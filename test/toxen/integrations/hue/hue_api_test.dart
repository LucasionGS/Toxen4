import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/integrations/hue/hue_api.dart";
import "package:toxen/toxen/integrations/hue/hue_colors.dart";
import "package:toxen/toxen/integrations/hue/hue_stream_frame.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "hue_fakes.dart";

void main() {
  group("HueStreamFrame", () {
    test("encodes Toxen3's HueStream v2 byte layout", () {
      final frame = HueStreamFrame(areaId).encode([
        (channelId: 0, red: 255, green: 0, blue: 0),
        (channelId: 1, red: 16, green: 32, blue: 48),
      ]);
      // The same frame the toxen_hue loopback test sends
      expect(frame, [
        ..."HueStream".codeUnits,
        0x02, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, //
        ...areaId.codeUnits,
        0x00, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00, //
        0x01, 0x10, 0x10, 0x20, 0x20, 0x30, 0x30,
      ]);
    });

    test("counts the sequence up, wrapping at 255", () {
      final encoder = HueStreamFrame(areaId);
      const channels = [(channelId: 0, red: 1, green: 2, blue: 3)];
      for (var i = 1; i <= 255; i++) {
        expect(encoder.encode(channels)[11], i);
      }
      expect(encoder.encode(channels)[11], 0);
    });

    test("trims to the channels of each call and pads the id", () {
      final encoder = HueStreamFrame("short");
      final three = encoder.encode([
        for (var i = 0; i < 3; i++) (channelId: i, red: 0, green: 0, blue: 0),
      ]);
      expect(three.length, HueStreamFrame.headerSize + 21);
      expect(three.sublist(16, 21), "short".codeUnits);
      expect(three.sublist(21, 52), everyElement(0));
      final one = encoder.encode([(channelId: 7, red: 0, green: 0, blue: 0)]);
      expect(one.length, HueStreamFrame.headerSize + 7);
      expect(one[52], 7);
    });
  });

  group("Pairing", () {
    test("returns the username and client key", () async {
      final transport = FakeHueTransport();
      final credentials = await HueApi.register(transport, bridgeIp);
      expect(credentials.username, "user-key");
      expect(credentials.clientkey, "00112233445566778899AABBCCDDEEFF");
      expect(transport.requests, ["POST http://$bridgeIp/api"]);
    });

    test("asks for the link button until it is pressed", () async {
      final transport = FakeHueTransport()
        ..registerResponse = [
          {
            "error": {
              "type": 101,
              "address": "",
              "description": "link button not pressed",
            },
          },
        ];
      await expectLater(
        HueApi.register(transport, bridgeIp),
        throwsA(
          isA<HueLinkButtonException>().having(
            (error) => error.message,
            "message",
            contains("Press the link button"),
          ),
        ),
      );
    });

    test("reports other bridge errors and odd answers", () async {
      final transport = FakeHueTransport()
        ..registerResponse = [
          {
            "error": {"type": 7, "description": "invalid value"},
          },
        ];
      await expectLater(
        HueApi.register(transport, bridgeIp),
        throwsA(
          isA<HueException>()
              .having(
                (error) => error,
                "type",
                isNot(isA<HueLinkButtonException>()),
              )
              .having((error) => error.message, "message", "invalid value"),
        ),
      );
      transport.registerResponse = {"unexpected": true};
      await expectLater(
        HueApi.register(transport, bridgeIp),
        throwsA(isA<HueException>()),
      );
    });

    test("discovers bridges", () async {
      final bridges = await HueApi.discover(FakeHueTransport());
      expect(bridges.single.internalIpAddress, bridgeIp);
      expect(bridges.single.id, "001788fffe000000");
    });
  });

  group("REST and streaming", () {
    HueApi api(FakeHueTransport transport) => HueApi(
      bridgeIp: bridgeIp,
      credentials: const HueCredentials(
        username: "user-key",
        clientkey: "00112233445566778899AABBCCDDEEFF",
      ),
      transport: transport,
    );

    test("parses entertainment areas and their channels", () async {
      final areas = await api(FakeHueTransport()).entertainmentAreas();
      final area = areas.single;
      expect(area.id, areaId);
      expect(area.name, "Living room");
      expect(area.isActive, isFalse);
      expect([for (final c in area.channels) c.channelId], [0, 1, 2]);
      expect(area.channels[1].x, -0.9);
    });

    test("turns CLIP errors into a HueException", () async {
      await expectLater(
        api(FakeHueTransport()).entertainmentArea("missing"),
        throwsA(isA<HueException>()),
      );
    });

    test("starts the area, then handshakes as the application id", () async {
      final transport = FakeHueTransport();
      final client = api(transport);
      final area = await client.entertainmentArea(areaId);
      transport.requests.clear();
      await client.startEntertainment(area);

      expect(transport.requests, [
        "GET https://$bridgeIp/auth/v1",
        "GET https://$bridgeIp/clip/v2/resource/entertainment_configuration/$areaId",
        "PUT https://$bridgeIp/clip/v2/resource/entertainment_configuration/$areaId",
      ]);
      expect(transport.putBodies, [
        {"action": "start"},
      ]);
      expect(transport.connects.single.identity, "app-id");
      expect(
        transport.connects.single.clientKey,
        "00112233445566778899AABBCCDDEEFF",
      );

      await client.stopEntertainment();
      expect(transport.closes, 1);
      expect(transport.putBodies.last, {"action": "stop"});
    });

    test("falls back to the username without an application id", () async {
      final transport = FakeHueTransport()..applicationId = null;
      expect(await api(transport).applicationId(), "user-key");
    });

    test("releases the area when the handshake fails", () async {
      final transport = FakeHueTransport()
        ..connectError = const HueException("handshake timed out");
      final client = api(transport);
      final area = await client.entertainmentArea(areaId);
      await expectLater(
        client.startEntertainment(area),
        throwsA(isA<HueException>()),
      );
      expect(transport.putBodies, [
        {"action": "start"},
        {"action": "stop"},
      ]);
      expect(transport.closes, 1);
    });
  });

  group("Colours", () {
    test("splits a spectrum into Toxen3's bands", () {
      // 10 bins, low frequencies at the end: 4 treble, 4 mid, 2 bass
      final levels = HueAudioLevels.fromSpectrum(
        Uint8List.fromList([0, 0, 0, 51, 102, 102, 102, 102, 255, 255]),
      )!;
      expect(levels.treble, closeTo(51 / (4 * 255), 1e-9));
      expect(levels.mid, closeTo(0.4, 1e-9));
      expect(levels.bass, 1);
      expect(levels.level, closeTo(0.5 * 1 + 0.35 * 0.4 + 0.15 * 0.05, 1e-9));
      expect(HueAudioLevels.fromSpectrum(Uint8List.fromList([])), isNull);
    });

    test("parses hex colours and the wheel like Toxen3", () {
      expect(HueRgb.fromHex("#f80"), const HueRgb(255, 136, 0));
      expect(HueRgb.fromHex("102030ff"), const HueRgb(16, 32, 48));
      expect(HueRgb.fromHex("nope"), HueRgb.white);
      expect(HueRgb.wheel(0), const HueRgb(255, 0, 0));
      expect(HueRgb.wheel(120), const HueRgb(0, 255, 0));
      expect(HueRgb.wheel(-60), const HueRgb(255, 0, 255));
      expect(HueRgb.wheel(30), const HueRgb(255, 128, 0));
    });

    test("applies brightness, then gamma 1.6", () {
      expect(hueChannelValue(255, 1), 255);
      expect(hueChannelValue(255, 0.5), 84);
      expect(hueChannelValue(0, 1), 0);
      expect(hueChannelValue(300, 1), 255);
    });
  });
}
