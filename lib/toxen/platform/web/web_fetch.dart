/// Downloads the text at the http or https [uri] as UTF-8 with the browser's
/// `fetch`. Throws a `ToxenException` when the request fails (including
/// CORS refusals) or doesn't answer 200.
///
/// Phase 6 contract. Implemented by the web platform parcel.
Future<String> webFetchText(Uri uri) => throw UnimplementedError();
