import "dart:js_interop";

import "package:web/web.dart" as web;

import "../../toxen_exception.dart";

/// Downloads the text at the http or https [uri] as UTF-8 with the browser's
/// `fetch`. Throws a `ToxenException` when the request fails (including
/// CORS refusals) or doesn't answer 200.
Future<String> webFetchText(Uri uri) async {
  if (uri.scheme != "http" && uri.scheme != "https") {
    throw ToxenException(
      "Only http and https addresses can be downloaded, "
      "not \"$uri\".",
    );
  }

  final web.Response response;
  try {
    response = await web.window.fetch(uri.toString().toJS).toDart;
  } catch (error) {
    // The browser hides why: offline, DNS, TLS and CORS all look the same
    throw ToxenException(
      "${uri.host} couldn't be reached. Check the connection. If it works, "
      "the server doesn't allow this site to read it (it must send CORS "
      "headers, such as Access-Control-Allow-Origin).",
      cause: error,
    );
  }

  if (response.status != 200) {
    final status = [
      response.status,
      if (response.statusText.isNotEmpty) response.statusText,
    ].join(" ");
    throw ToxenException(
      "${uri.host} answered $status for $uri. Check the address, or try "
      "again later.",
    );
  }

  try {
    return (await response.text().toDart).toDart;
  } catch (error) {
    throw ToxenException(
      "The download from ${uri.host} was cut off. Try again.",
      cause: error,
    );
  }
}
