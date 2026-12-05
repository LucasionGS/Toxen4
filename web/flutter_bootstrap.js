{{flutter_js}}
{{flutter_build_config}}

// Picks main.dart.wasm with the skwasm renderer where the browser supports
// WasmGC, and main.dart.js with CanvasKit everywhere else.
//
// No service worker: current browsers install the app without one, and a
// caching worker would keep serving an old build after a deploy.
_flutter.loader.load();
