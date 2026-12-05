#!/bin/bash
# Builds the web app into build/web: compiles toxen_native to WebAssembly into web/pkg, then runs
# `flutter build web --wasm`, which emits main.dart.wasm (skwasm) and the main.dart.js fallback (CanvasKit).
# CanvasKit and skwasm are bundled instead of loaded from Google's CDN, so the build works offline and under
# cross-origin isolation. Host it with the headers in web/_headers (docs/web.md).
#
# Usage: tool/build_web.sh [--probe] [flutter build web arguments...]
#   --probe   Also build tool/web_smoke/web_probe.dart into build/web_probe for `web_smoke.ts --probe`.
#
# Needs the nightly Rust toolchain with rust-src, the wasm32-unknown-unknown target and wasm-pack
# (docs/rust-notes.md).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

BUILD_PROBE=false
FLUTTER_ARGS=()
for arg in "$@"; do
  case "$arg" in
    --probe) BUILD_PROBE=true ;;
    *) FLUTTER_ARGS+=("$arg") ;;
  esac
done

dart run flutter_rust_bridge build-web --dart-root "$ROOT_DIR" --rust-root rust/toxen_native --release

WEB_ARGS=(--release --wasm --no-web-resources-cdn)
flutter build web "${WEB_ARGS[@]}" "${FLUTTER_ARGS[@]}"

if [[ "$BUILD_PROBE" == true ]]; then
  flutter build web "${WEB_ARGS[@]}" -t tool/web_smoke/web_probe.dart -o "$ROOT_DIR/build/web_probe" "${FLUTTER_ARGS[@]}"
fi
