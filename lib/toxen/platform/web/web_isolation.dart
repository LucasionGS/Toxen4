import "package:web/web.dart" as web;

/// Whether the page is cross-origin isolated (served with the COOP and COEP
/// headers in `web/_headers`), which is what gives it `SharedArrayBuffer`.
bool get isCrossOriginIsolated => web.window.crossOriginIsolated;

/// Why `toxen_native` can't be loaded on this page, or `null` when it can.
///
/// The Rust library is built with threads (shared WebAssembly memory and a
/// worker pool), so without cross-origin isolation it traps while loading and
/// `RustLib.init()` never finishes. Check this first and skip the library;
/// soloud and the renderer fall back to single-threaded builds by themselves.
String? webNativeLibraryUnavailableReason() {
  if (isCrossOriginIsolated) return null;
  return "The Rust library needs a cross-origin isolated page. Serve Toxen "
      "with the headers Cross-Origin-Opener-Policy: same-origin and "
      "Cross-Origin-Embedder-Policy: require-corp (see docs/web.md). "
      "Playback works without them, single-threaded.";
}
