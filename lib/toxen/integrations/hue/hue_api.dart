import "dart:async";
import "dart:convert";

import "package:flutter/foundation.dart";
import "package:http/http.dart" as http;

import "../../platform/hue_transport.dart";
import "../../toxen_exception.dart";

/// A bridge found by discovery.
@immutable
final class HueBridgeDevice {
  /// Creates a bridge entry.
  const HueBridgeDevice({required this.id, required this.internalIpAddress});

  /// Parses one entry of `discovery.meethue.com`.
  factory HueBridgeDevice.fromJson(Map<String, Object?> json) =>
      HueBridgeDevice(
        id: json["id"] as String? ?? "",
        internalIpAddress: json["internalipaddress"] as String? ?? "",
      );

  /// The bridge id.
  final String id;

  /// The bridge's address on the local network.
  final String internalIpAddress;
}

/// What the bridge hands out at registration.
@immutable
final class HueCredentials {
  /// Creates credentials.
  const HueCredentials({required this.username, required this.clientkey});

  /// The application key, sent as `hue-application-key`.
  final String username;

  /// The streaming key, 32 hex digits.
  final String clientkey;
}

/// One channel of an entertainment area: a light, or one segment of a
/// gradient strip.
@immutable
final class HueEntertainmentChannel {
  /// Creates a channel.
  const HueEntertainmentChannel({required this.channelId, this.x = 0});

  /// The id written into stream frames (not the index in the list).
  final int channelId;

  /// Left-right position in the room, -1 to 1.
  final double x;
}

/// An entertainment area (CLIP v2 `entertainment_configuration`).
@immutable
final class HueEntertainmentArea {
  /// Creates an area.
  const HueEntertainmentArea({
    required this.id,
    required this.name,
    required this.channels,
    this.isActive = false,
  });

  /// Parses one CLIP v2 resource.
  factory HueEntertainmentArea.fromJson(Map<String, Object?> json) {
    final metadata = json["metadata"];
    final channels = json["channels"];
    final id = json["id"] as String? ?? "";
    return HueEntertainmentArea(
      id: id,
      name: metadata is Map ? metadata["name"] as String? ?? id : id,
      channels: [
        if (channels is List)
          for (final channel in channels.whereType<Map<String, Object?>>())
            HueEntertainmentChannel(
              channelId: (channel["channel_id"] as num?)?.toInt() ?? 0,
              x: switch (channel["position"]) {
                final Map<String, Object?> position =>
                  (position["x"] as num?)?.toDouble() ?? 0,
                _ => 0,
              },
            ),
      ],
      isActive: json["status"] == "active",
    );
  }

  /// The configuration id.
  final String id;

  /// The name set in the Hue app.
  final String name;

  /// The channels in the bridge's order.
  final List<HueEntertainmentChannel> channels;

  /// Whether something is streaming to it.
  final bool isActive;
}

/// The bridge didn't register because its link button wasn't pressed. The
/// pairing loop waits and tries again.
class HueLinkButtonException extends HueException {
  /// Creates the exception.
  const HueLinkButtonException()
    : super(
        "Press the link button on your Hue bridge, then try again within 30 "
        "seconds.",
      );
}

/// The Philips Hue bridge's REST API (CLIP v2 over HTTPS) and the
/// Entertainment stream's lifecycle, as Toxen3's `HueAPI.ts`.
///
/// HTTP goes through `HueTransport.createBridgeClient`, which accepts the
/// bridge's self-signed certificate for its own address only.
final class HueApi {
  /// Creates a client for the bridge at [bridgeIp], signed in with
  /// [credentials].
  HueApi({
    required this.bridgeIp,
    required this.credentials,
    required this.transport,
    void Function(String message)? log,
  }) : _client = transport.createBridgeClient(bridgeIp),
       _log = log ?? _noLog;

  /// Philips' bridge discovery service.
  static final discoveryUri = Uri.parse("https://discovery.meethue.com/");

  /// Entertainment needs bridge firmware 1948086000 or newer.
  static const minimumEntertainmentFirmware = 1948086000;

  /// Toxen's `devicetype` at registration.
  static const deviceType = "toxen-music-player";

  /// How long a REST call may take.
  static const requestTimeout = Duration(seconds: 8);

  /// The bridge's address.
  final String bridgeIp;

  /// The registered application.
  final HueCredentials credentials;

  /// The HTTP and DTLS access.
  final HueTransport transport;

  final http.Client _client;
  final void Function(String message) _log;
  String? _streamingAreaId;

  static void _noLog(String message) {}

  /// Lists the bridges on the network through Philips' discovery service.
  /// Needs internet access; entering the IP is the fallback.
  static Future<List<HueBridgeDevice>> discover(HueTransport transport) async {
    final client = transport.createClient();
    try {
      final response = await client
          .get(discoveryUri, headers: const {"Accept": "application/json"})
          .timeout(requestTimeout);
      if (response.statusCode != 200) {
        throw HueException(
          "Bridge discovery failed: ${response.statusCode} "
                  "${response.reasonPhrase ?? ""}"
              .trim(),
        );
      }
      final data = jsonDecode(response.body);
      if (data is! List) {
        throw const HueException("Bridge discovery returned no bridge list.");
      }
      return [
        for (final entry in data.whereType<Map<String, Object?>>())
          HueBridgeDevice.fromJson(entry),
      ];
    } on HueException {
      rethrow;
    } on Object catch (error) {
      throw HueException("Bridge discovery failed: $error", cause: error);
    } finally {
      client.close();
    }
  }

  /// Registers Toxen with the bridge at [bridgeIp]. The user presses the
  /// bridge's link button first; until then this throws a
  /// [HueLinkButtonException], and the caller retries.
  static Future<HueCredentials> register(
    HueTransport transport,
    String bridgeIp,
  ) async {
    final client = transport.createBridgeClient(bridgeIp);
    try {
      final response = await client
          .post(
            Uri.http(bridgeIp, "/api"),
            headers: const {"Content-Type": "application/json"},
            body: jsonEncode({
              "devicetype": deviceType,
              "generateclientkey": true,
            }),
          )
          .timeout(requestTimeout);
      if (response.statusCode != 200) {
        throw HueException(
          "Registration request failed: ${response.statusCode} "
                  "${response.reasonPhrase ?? ""}"
              .trim(),
        );
      }
      // Example:
      // [{"error":{"type":101,"address":"","description":"link button not pressed"}}]
      // [{"success":{"username":"…","clientkey":"…"}}]
      final data = jsonDecode(response.body);
      if (data is List && data.isNotEmpty && data.first is Map) {
        final result = data.first as Map;
        final error = result["error"];
        if (error is Map) {
          final description = error["description"] as String?;
          if (error["type"] == 101 ||
              (description?.toLowerCase().contains("link button") ?? false)) {
            throw const HueLinkButtonException();
          }
          throw HueException(description ?? "Registration failed.");
        }
        final success = result["success"];
        if (success is Map &&
            success["username"] is String &&
            success["clientkey"] is String) {
          return HueCredentials(
            username: success["username"] as String,
            clientkey: success["clientkey"] as String,
          );
        }
      }
      throw const HueException("Unexpected response format from the bridge.");
    } on HueException {
      rethrow;
    } on Object catch (error) {
      throw HueException(
        "Couldn't reach the Hue bridge at $bridgeIp: $error",
        cause: error,
      );
    } finally {
      client.close();
    }
  }

  /// Whether firmware [swversion] supports Entertainment streaming.
  static bool supportsEntertainment(String? swversion) =>
      (int.tryParse(swversion ?? "") ?? 0) >= minimumEntertainmentFirmware;

  /// Every entertainment area on the bridge.
  Future<List<HueEntertainmentArea>> entertainmentAreas() async {
    final data = await _clip(
      "GET",
      "/clip/v2/resource/entertainment_configuration",
    );
    return [
      for (final area in data.whereType<Map<String, Object?>>())
        HueEntertainmentArea.fromJson(area),
    ];
  }

  /// The entertainment area [id]. Throws a [HueException] when it's gone.
  Future<HueEntertainmentArea> entertainmentArea(String id) async {
    final data = await _clip(
      "GET",
      "/clip/v2/resource/entertainment_configuration/$id",
    );
    final area = data.whereType<Map<String, Object?>>().firstOrNull;
    if (area == null) {
      throw HueException(
        "Entertainment area $id wasn't found on the bridge. Pick another "
        "area in Settings > Hue.",
      );
    }
    return HueEntertainmentArea.fromJson(area);
  }

  /// The bridge's public config (`/api/0/config`): firmware and API version.
  Future<Map<String, Object?>> bridgeInfo() async {
    final response = await _send("GET", "/api/0/config", authorized: false);
    final data = jsonDecode(response.body);
    if (data is! Map<String, Object?>) {
      throw const HueException("The bridge returned no config.");
    }
    return data;
  }

  /// The DTLS PSK identity: the `hue-application-id` header of
  /// `/auth/v1`. Falls back to the username, loudly, because that
  /// handshake usually fails and a silent fallback turns into an opaque
  /// timeout.
  Future<String> applicationId() async {
    try {
      final response = await _send("GET", "/auth/v1");
      final id = response.headers["hue-application-id"];
      if (id == null || id.isEmpty) {
        throw const HueException("No hue-application-id header in response.");
      }
      _log("hue-application-id: $id");
      return id;
    } on Object catch (error) {
      debugPrint(
        "[Hue] Couldn't fetch hue-application-id, falling back to the "
        "username as PSK identity. The DTLS handshake will likely fail. "
        "Check bridge reachability and credentials. ($error)",
      );
      return credentials.username;
    }
  }

  /// Starts or stops streaming on the area [areaId].
  Future<void> setStreaming(String areaId, {required bool active}) => _clip(
    "PUT",
    "/clip/v2/resource/entertainment_configuration/$areaId",
    body: {"action": active ? "start" : "stop"},
  );

  /// Activates [area] and opens the DTLS stream. The bridge listens on UDP
  /// 2100 only briefly after the start action, so nothing else is awaited
  /// between the two. On failure the area is released again: an area left
  /// active without a stream poisons the next attempt.
  Future<void> startEntertainment(
    HueEntertainmentArea area, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    _log('Starting entertainment for area "${area.name}"');
    _streamingAreaId = area.id;
    try {
      // Before the start action, so the REST to DTLS gap stays short
      final identity = await applicationId();

      // Another session (a crashed Toxen, the Hue Sync app, our own last
      // stream still closing) may hold the area; stop, then start recovers
      // it. The bridge needs about a second to free UDP 2100.
      try {
        final fresh = await entertainmentArea(area.id);
        if (fresh.isActive) {
          _log("Area is already active; stopping the existing session first");
          await setStreaming(area.id, active: false);
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      } on Object catch (error) {
        _log("Pre-start status check failed (continuing): $error");
      }

      await setStreaming(area.id, active: true);
      await transport.connect(
        bridgeIp: bridgeIp,
        identity: identity,
        clientKey: credentials.clientkey,
        timeout: timeout,
      );
      _log("Entertainment streaming started");
    } on Object {
      _streamingAreaId = null;
      await transport.close();
      try {
        await setStreaming(area.id, active: false);
      } on Object {
        // Best effort; the bridge times it out on its own
      }
      rethrow;
    }
  }

  /// Closes the DTLS stream, then releases the area. The close must land
  /// first: a stop that reaches the bridge while it still thinks the stream
  /// is live locks its single entertainment slot for a minute or more.
  Future<void> stopEntertainment() async {
    final areaId = _streamingAreaId;
    _streamingAreaId = null;
    await transport.close();
    if (areaId == null) return;
    try {
      await setStreaming(areaId, active: false);
      _log("Entertainment area released");
    } on Object catch (error) {
      _log("Failed to release the entertainment area (it times out): $error");
    }
  }

  /// Closes the HTTP client. The stream is [stopEntertainment]'s job.
  void close() => _client.close();

  /// A CLIP v2 call; returns its `data` list.
  Future<List<Object?>> _clip(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    final response = await _send(method, path, body: body);
    final Object? json;
    try {
      json = jsonDecode(response.body);
    } on FormatException catch (error) {
      throw HueException("The Hue bridge sent invalid JSON.", cause: error);
    }
    if (json is! Map) {
      throw const HueException("No data in Hue API response.");
    }
    final errors = json["errors"];
    if (errors is List && errors.isNotEmpty) {
      final first = errors.first;
      throw HueException(
        first is Map
            ? first["description"] as String? ?? "Hue API error."
            : "Hue API error.",
      );
    }
    final data = json["data"];
    if (data is! List) {
      throw const HueException("No data in Hue API response.");
    }
    return data;
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool authorized = true,
  }) async {
    final request = http.Request(method, Uri.https(bridgeIp, path));
    if (authorized) {
      request.headers["hue-application-key"] = credentials.username;
    }
    if (body != null) {
      request.headers["Content-Type"] = "application/json";
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(requestTimeout);
    } on Object catch (error) {
      throw HueException(
        "Couldn't reach the Hue bridge at $bridgeIp: $error",
        cause: error,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HueException(
        "Hue API request failed: ${response.statusCode} "
                "${response.reasonPhrase ?? ""}"
            .trim(),
      );
    }
    return response;
  }
}
