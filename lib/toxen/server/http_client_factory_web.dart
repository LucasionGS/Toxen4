import "package:http/http.dart" as http;

/// The browser client. The browser has its own connection timeout, so
/// [connectionTimeout] isn't used; `ServerClient`'s idle timeout covers
/// stalled requests.
http.Client createHttpClient({required Duration connectionTimeout}) {
  return http.Client();
}
