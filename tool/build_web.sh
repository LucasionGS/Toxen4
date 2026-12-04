#!/bin/bash
# Builds the web app: compiles toxen_native to WebAssembly into web/pkg, then runs `flutter build web`.
# Extra arguments are passed to `flutter build web` (for example `--wasm`).
# Needs the nightly Rust toolchain with rust-src, the wasm32-unknown-unknown target and wasm-pack (docs/rust-notes.md).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

dart run flutter_rust_bridge build-web --dart-root "$ROOT_DIR" --rust-root rust/toxen_native --release
flutter build web --release "$@"
