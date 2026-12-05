#!/usr/bin/env bash
# Captures Toxen4's side of the parity screenshots: regenerates the fixture
# library, builds tool/parity_screens as the Linux app and runs it under Xvfb
# with the scratch home from STRUCTURE.md and the silent ALSA device. Writes
# docs/parity-screens/phase4/<id>-toxen4.png, or into $PARITY_OUT when set.
# Overwrites the app bundle in build/linux.
#
# Usage: tool/parity_screens/capture.sh [--no-build] [id,id,...]
set -euo pipefail

cd "$(dirname "$0")/../.."

BUILD=1
if [[ "${1:-}" == "--no-build" ]]; then
  BUILD=0
  shift
fi
IDS="${1:-}"

# Nothing plays (the engine is silent), but the bundle links the audio
# plugin, so it runs on the inaudible Loopback card like every other run.
if [[ "$(lsmod)" != *$'\n'snd_aloop* ]]; then
  echo "snd-aloop isn't loaded. Load it with: sudo modprobe snd-aloop" >&2
  exit 1
fi

deno run -A --config tool/toxen3_reference/deno.json \
  tool/toxen3_reference/fixture_library.ts

if [[ "$BUILD" == 1 ]]; then
  flutter build linux -t tool/parity_screens/parity_screens.dart 2>&1 | tail -n 3
fi

SCRATCH="$PWD/build/fakehome"
mkdir -p "$SCRATCH/.local/share" "$SCRATCH/.config" "$SCRATCH/.cache"
ARGS=()
if [[ -n "$IDS" ]]; then
  ARGS=(--screens "$IDS")
fi
env -u XDG_RUNTIME_DIR HOME="$SCRATCH" XDG_DATA_HOME="$SCRATCH/.local/share" \
  XDG_CONFIG_HOME="$SCRATCH/.config" XDG_CACHE_HOME="$SCRATCH/.cache" \
  ALSA_CONFIG_PATH="$PWD/tool/silent_audio.conf" \
  xvfb-run -a -s "-screen 0 1280x800x24" \
  build/linux/x64/release/bundle/toxen "${ARGS[@]}"
