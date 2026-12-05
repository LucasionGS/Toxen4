import "dart:convert";
import "dart:typed_data";

import "package:http/http.dart" as http;
import "package:http/testing.dart";
import "package:toxen/toxen/integrations/hue/hue_stream_frame.dart";
import "package:toxen/toxen/platform/hue_transport.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// The bridge's address in the tests (documentation range, never reached).
const bridgeIp = "192.0.2.10";

/// The entertainment area the fake bridge serves.
const areaId = "1a8d99cc-967b-44f2-9202-43f976c0fa6b";

/// An area with three channels, listed out of left-right order.
Map<String, Object?> areaJson({bool active = false}) => {
  "id": areaId,
  "type": "entertainment_configuration",
  "metadata": {"name": "Living room"},
  "status": active ? "active" : "inactive",
  "channels": [
    {
      "channel_id": 0,
      "position": {"x": 0.8, "y": 0, "z": 0},
    },
    {
      "channel_id": 1,
      "position": {"x": -0.9, "y": 0, "z": 0},
    },
    {
      "channel_id": 2,
      "position": {"x": 0.1, "y": 0, "z": 0},
    },
  ],
};

/// A Hue bridge behind a `MockClient` and a stream that records frames.
/// Never touches the network.
final class FakeHueTransport implements HueTransport {
  /// Every request, as `METHOD url`.
  final requests = <String>[];

  /// Bodies of the PUT requests.
  final putBodies = <Object?>[];

  /// What `POST /api` answers.
  Object registerResponse = [
    {
      "success": {
        "username": "user-key",
        "clientkey": "00112233445566778899AABBCCDDEEFF",
      },
    },
  ];

  /// Whether the area reports itself as active.
  bool areaActive = false;

  /// The `hue-application-id` header, or `null` to leave it out.
  String? applicationId = "app-id";

  /// Thrown by [connect], or `null` for a handshake that works.
  HueException? connectError;

  /// Thrown by [send], or `null`.
  HueException? sendError;

  /// Arguments of each [connect].
  final connects = <({String bridgeIp, String identity, String clientKey})>[];

  /// Every frame sent.
  final frames = <Uint8List>[];

  /// How often [close] ran.
  int closes = 0;

  bool _open = false;

  @override
  bool get isAvailable => true;

  @override
  http.Client createBridgeClient(String ip) => MockClient(_bridge);

  @override
  http.Client createClient() => MockClient((request) async {
    requests.add("${request.method} ${request.url}");
    return http.Response(
      jsonEncode([
        {"id": "001788fffe000000", "internalipaddress": bridgeIp},
      ]),
      200,
    );
  });

  Future<http.Response> _bridge(http.Request request) async {
    requests.add("${request.method} ${request.url}");
    final path = request.url.path;
    if (request.method == "POST" && path == "/api") {
      return http.Response(jsonEncode(registerResponse), 200);
    }
    if (path == "/auth/v1") {
      final id = applicationId;
      return http.Response("", 200, headers: {"hue-application-id": ?id});
    }
    if (path == "/api/0/config") {
      return http.Response(jsonEncode({"swversion": "1972004020"}), 200);
    }
    if (path.startsWith("/clip/v2/resource/entertainment_configuration")) {
      if (request.method == "PUT") {
        putBodies.add(jsonDecode(request.body));
        return http.Response(
          jsonEncode({"errors": <Object>[], "data": <Object>[]}),
          200,
        );
      }
      if (path.endsWith("/missing")) {
        return http.Response(
          jsonEncode({
            "errors": [
              {"description": "Not Found"},
            ],
          }),
          404,
        );
      }
      return http.Response(
        jsonEncode({
          "errors": <Object>[],
          "data": [areaJson(active: areaActive)],
        }),
        200,
      );
    }
    return http.Response("", 404);
  }

  @override
  Future<void> connect({
    required String bridgeIp,
    required String identity,
    required String clientKey,
    required Duration timeout,
  }) async {
    connects.add((
      bridgeIp: bridgeIp,
      identity: identity,
      clientKey: clientKey,
    ));
    final error = connectError;
    if (error != null) throw error;
    _open = true;
  }

  @override
  Future<void> send(Uint8List frame) async {
    final error = sendError;
    if (error != null) throw error;
    if (!_open) throw const HueException("The stream is closed.");
    frames.add(Uint8List.fromList(frame));
  }

  @override
  Future<bool> isOpen() async => _open;

  @override
  Future<void> close() async {
    closes++;
    _open = false;
  }
}

/// The channels of a frame: id and 8-bit RGB.
List<HueChannelColor> decodeChannels(Uint8List frame) => [
  for (
    var offset = HueStreamFrame.headerSize;
    offset < frame.length;
    offset += HueStreamFrame.bytesPerChannel
  )
    (
      channelId: frame[offset],
      red: frame[offset + 1],
      green: frame[offset + 3],
      blue: frame[offset + 5],
    ),
];
