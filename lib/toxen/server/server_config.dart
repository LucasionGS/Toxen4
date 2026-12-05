/// Where the Toxen server is and how Toxen4 introduces itself (`ACC-01`).
///
/// Pure: [resolve] turns the `remoteServer` setting into the v1 base URL.
/// [ServerClient] calls it on every request through its `server` getter, so
/// changing the setting takes effect without a restart.
abstract final class ServerConfig {
  /// The server Toxen3 and Toxen4 share (`toxen-stream-service`).
  static const defaultServer = "https://stream.toxen.net/api";

  /// The server used when the app starts with `--dev` and no `remoteServer`.
  static const devServer = "http://localhost:3000/api";

  /// Header naming the client, so the server can tell the apps apart
  /// (PLAN §2.9). Additive: it must be in the server's CORS
  /// `Access-Control-Allow-Headers` before the web build sends it.
  static const clientHeader = "X-Toxen-Client";

  /// Header carrying this device's id, so the server can mark socket echoes
  /// (`SyncV2.deviceHeader` is the same name).
  static const deviceHeader = "X-Toxen-Device";

  /// The value of [clientHeader]: `toxen4/<version>`.
  static String clientId(String appVersion) => "toxen4/$appVersion";

  /// The v1 base URL (`…/api`, no trailing slash) from the `remoteServer`
  /// setting. `null` or blank means [defaultServer], or [devServer] with
  /// [dev]. `tx://` and `txs://` become `http://` and `https://`
  /// (`Toxen.txToHttp`).
  static String resolve(String? remoteServer, {bool dev = false}) {
    // TODO(builder): trim, fall back, rewrite tx(s)://, strip trailing "/".
    throw UnimplementedError();
  }
}
