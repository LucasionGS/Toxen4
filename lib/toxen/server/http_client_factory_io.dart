import "dart:io";

import "package:http/http.dart" as http;
import "package:http/io_client.dart";

/// A `package:http` client over `dart:io` that gives up on a connection
/// that isn't made within [connectionTimeout].
http.Client createHttpClient({required Duration connectionTimeout}) {
  final client = HttpClient()..connectionTimeout = connectionTimeout;
  return IOClient(client);
}
