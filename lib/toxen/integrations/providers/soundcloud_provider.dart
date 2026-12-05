import "dart:convert";

import "package:flutter/foundation.dart";
import "package:http/http.dart" as http;

import "../../json_x.dart";
import "../../toxen_exception.dart";
import "provider.dart";
import "provider_proxy.dart";

/// Direct streaming from public SoundCloud tracks (`PRV-03`, `PRV-04`).
///
/// Uses SoundCloud's unofficial `api-v2` with a client ID that is scraped
/// from soundcloud.com when the user hasn't set one, so it can break at any
/// time. On web every call goes through the Toxen server's proxy (`PRV-05`).
/// Toxen3 marks it experimental.
class SoundcloudProvider extends Provider {
  /// Creates the provider. [client] is the HTTP client, [proxy] the Toxen
  /// server proxy and [useProxy] whether to use it (`kIsWeb` by default).
  SoundcloudProvider({
    required this._client,
    required this.proxy,
    bool? useProxy,
    super.persist,
  }) : useProxy = useProxy ?? kIsWeb;

  /// The SoundCloud API.
  static const apiBase = "https://api-v2.soundcloud.com";

  /// The page whose scripts hold a client ID.
  static const homepage = "https://soundcloud.com/";

  /// Most results a search returns.
  static const searchLimit = 20;

  /// Most of the page's scripts looked at for a client ID.
  static const maxScriptsScanned = 12;

  final http.Client _client;

  /// The Toxen server proxy used when [useProxy] is true.
  final ProviderProxy proxy;

  /// Whether calls go through the Toxen server instead of SoundCloud.
  final bool useProxy;

  Future<String>? _clientIdDiscovery;

  @override
  String get id => "soundcloud";

  @override
  String get displayName => "SoundCloud";

  @override
  String get description => "Direct streaming from public SoundCloud tracks.";

  @override
  List<ProviderConfigurationField> getConfigurationFields() => const [
    ProviderConfigurationField(
      key: "clientId",
      label: "Client ID",
      placeholder: "Auto-detected when empty",
    ),
  ];

  @override
  Future<List<ProviderSearchResult>> search(String query) async {
    final clientId = await getClientId();
    final data = await _getJson(
      "/search/tracks",
      {
        "q": query,
        "client_id": clientId,
        "limit": searchLimit,
        "app_locale": "en",
      },
      apiPath: "/search/tracks",
      failure: "SoundCloud search failed",
    );
    final collection = data["collection"];
    return [
      if (collection is List)
        for (final track in collection)
          if (track is Map<String, Object?> &&
              track["id"] != null &&
              track["title"] is String &&
              (track["title"] as String).isNotEmpty)
            _trackToResult(track),
    ];
  }

  @override
  Future<ProviderAudioSource> getAudioSource(
    Map<String, Object?> reference,
  ) async {
    final clientId = await getClientId();
    final trackId = reference.nonEmptyString("trackId");
    final trackUrl = reference.nonEmptyString("url");
    final Map<String, Object?> track;
    if (trackId != null) {
      track = await _getJson(
        "/tracks/${Uri.encodeComponent(trackId)}",
        {"client_id": clientId},
        apiPath: "/tracks/${Uri.encodeComponent(trackId)}",
        failure: "Unable to load SoundCloud track",
      );
    } else if (trackUrl != null) {
      track = await _getJson(
        "/resolve",
        {"url": trackUrl, "client_id": clientId},
        apiPath: "/resolve",
        failure: "Unable to resolve SoundCloud URL",
      );
    } else {
      throw const ToxenException("SoundCloud track information is missing.");
    }
    return ProviderAudioSource(await _getStreamUrl(track, clientId));
  }

  /// The client ID to use: the one the user set, else one scraped from
  /// soundcloud.com (or the Toxen server on web) and saved as the option.
  /// Throws a [ToxenException] when none can be found.
  Future<String> getClientId() async {
    final configured = getOption("clientId").trim();
    if (configured.isNotEmpty) return configured;

    final discovery = _clientIdDiscovery ??= _discoverClientId().then((
      discovered,
    ) async {
      if (discovered.isNotEmpty) await setOption("clientId", discovered);
      return discovered;
    });
    final String discovered;
    try {
      discovered = await discovery;
    } catch (_) {
      _clientIdDiscovery = null;
      rethrow;
    }
    if (discovered.isEmpty) {
      // Toxen3 remembers the empty answer; asking again lets a later try
      // succeed once the network is back.
      _clientIdDiscovery = null;
      throw const ToxenException(
        "SoundCloud requires a client ID. Add one in the integration settings.",
      );
    }
    return discovered;
  }

  Future<String> _discoverClientId() async {
    if (useProxy) {
      final data = await proxy.getJson(
        proxy.uri(id, "/client-id"),
        "Unable to auto-detect SoundCloud client ID",
      );
      final clientId = data["clientId"];
      return clientId is String ? clientId : "";
    }

    try {
      final page = await _getText(Uri.parse(homepage));
      final scripts = RegExp(r'<script[^>]+src="([^"]+\.js)"')
          .allMatches(page)
          .map((match) => match.group(1)!)
          .map((src) => Uri.tryParse(src))
          .whereType<Uri>()
          .map(Uri.parse(homepage).resolveUri)
          .where(isTrustedScript)
          .toList()
          .reversed
          .take(maxScriptsScanned);
      for (final script in scripts) {
        final text = await _getText(script).catchError((_) => "");
        final match =
            RegExp(r'''client_id\s*[:=]\s*["']([a-zA-Z0-9_-]{32})["']''')
                .firstMatch(text) ??
            RegExp(r"[?&]client_id=([a-zA-Z0-9_-]{32})").firstMatch(text);
        final clientId = match?.group(1);
        if (clientId != null) return clientId;
      }
    } on Exception catch (error) {
      debugPrint("Unable to auto-detect SoundCloud client ID: $error");
    }
    return "";
  }

  /// Whether [script] may be fetched when looking for a client ID: HTTPS on
  /// soundcloud.com or sndcdn.com (or a subdomain), so a page can't point
  /// Toxen at another host or at plain HTTP.
  @visibleForTesting
  static bool isTrustedScript(Uri script) {
    if (script.scheme != "https") return false;
    final host = script.host.toLowerCase();
    return const [
      "soundcloud.com",
      "sndcdn.com",
    ].any((domain) => host == domain || host.endsWith(".$domain"));
  }

  Future<String> _getText(Uri url) async {
    final response = await _client.get(url);
    return response.statusCode >= 200 && response.statusCode < 300
        ? utf8.decode(response.bodyBytes, allowMalformed: true)
        : "";
  }

  /// GETs [apiPath] from SoundCloud, or [path] from the proxy on web.
  Future<Map<String, Object?>> _getJson(
    String path,
    Map<String, Object?> params, {
    required String apiPath,
    required String failure,
  }) async {
    if (useProxy) return proxy.getJson(proxy.uri(id, path, params), failure);
    return _getApiJson(
      Uri.parse("$apiBase$apiPath").replace(
        queryParameters: {
          for (final entry in params.entries) entry.key: "${entry.value}",
        },
      ),
      failure,
    );
  }

  Future<Map<String, Object?>> _getApiJson(Uri url, String failure) async {
    final http.Response response;
    try {
      response = await _client.get(url);
    } on http.ClientException catch (error) {
      throw ToxenException(
        "$failure: SoundCloud can't be reached (${error.message}). "
        "Check your connection.",
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ToxenException("$failure (${response.statusCode}).");
    }
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is Map<String, Object?>) return body;
    } on FormatException {
      // Falls through to the message below.
    }
    throw ToxenException(
      "$failure: SoundCloud sent an answer Toxen can't read.",
    );
  }

  Future<String> _getStreamUrl(
    Map<String, Object?> track,
    String clientId,
  ) async {
    if (useProxy) {
      final trackId = track["id"];
      return proxy
          .withToken(
            proxy.uri(id, "/stream", {
              "track_id": trackId,
              "url": trackId == null ? track["permalink_url"] : null,
              "client_id": clientId,
            }),
          )
          .toString();
    }

    final media = track["media"];
    final transcodings = [
      if (media is Map && media["transcodings"] is List)
        for (final item in media["transcodings"] as List)
          if (item is Map<String, Object?>) item,
    ];
    final progressives = transcodings.where(
      (item) => _format(item)["protocol"] == "progressive",
    );
    final progressive =
        progressives.where(_isMp3).firstOrNull ?? progressives.firstOrNull;
    final transcodingUrl = progressive?["url"];
    if (transcodingUrl is String && transcodingUrl.isNotEmpty) {
      final data = await _getApiJson(
        Uri.parse(_withClientId(transcodingUrl, clientId)),
        "Unable to fetch SoundCloud stream",
      );
      final url = data["url"];
      if (url is String && url.isNotEmpty) return url;
    }

    final streamUrl = track["stream_url"];
    if (streamUrl is String && streamUrl.isNotEmpty) {
      return _withClientId(streamUrl, clientId);
    }
    throw const ToxenException(
      "This SoundCloud track does not expose a direct stream.",
    );
  }

  Map<Object?, Object?> _format(Map<String, Object?> transcoding) {
    final format = transcoding["format"];
    return format is Map ? format : const {};
  }

  bool _isMp3(Map<String, Object?> transcoding) =>
      "${_format(transcoding)["mime_type"]}".contains("mpeg") ||
      "${transcoding["preset"]}".contains("mp3");

  String _withClientId(String url, String clientId) {
    final separator = url.contains("?") ? "&" : "?";
    return "$url${separator}client_id=${Uri.encodeQueryComponent(clientId)}";
  }

  ProviderSearchResult _trackToResult(Map<String, Object?> track) {
    final user = track["user"];
    final duration = track["duration"];
    return ProviderSearchResult(
      providerId: id,
      trackId: "${track["id"]}",
      title: track["title"] as String? ?? "Unknown Title",
      artist: user is Map && user["username"] is String
          ? user["username"] as String
          : "Unknown Artist",
      url: track["permalink_url"] as String?,
      artworkUrl: _artworkUrl(track["artwork_url"] as String?),
      duration: duration is num
          ? Duration(milliseconds: duration.round())
          : null,
    );
  }

  /// SoundCloud's `-large` artwork (100 px) upgraded to 500 px, through the
  /// server proxy on web.
  String? _artworkUrl(String? artworkUrl) {
    if (artworkUrl == null || artworkUrl.isEmpty) return null;
    final upgraded = artworkUrl.replaceFirst("-large", "-t500x500");
    if (!useProxy) return upgraded;
    return proxy
        .withToken(proxy.uri(id, "/artwork", {"url": upgraded}))
        .toString();
  }
}
