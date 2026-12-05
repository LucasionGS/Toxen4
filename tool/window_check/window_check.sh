#!/usr/bin/env bash
# Runs build/linux/x64/release/bundle/toxen (built from window_check.dart)
# under Xvfb with the scratch home. Usage: tool/window_check/window_check.sh
# <state | resize WxH | report | close>
set -euo pipefail

cd "$(dirname "$0")/../.."

SCRATCH="$PWD/build/fakehome"
mkdir -p "$SCRATCH/.local/share" "$SCRATCH/.config" "$SCRATCH/.cache"
env -u XDG_RUNTIME_DIR HOME="$SCRATCH" XDG_DATA_HOME="$SCRATCH/.local/share" \
  XDG_CONFIG_HOME="$SCRATCH/.config" XDG_CACHE_HOME="$SCRATCH/.cache" \
  TOXEN_MULTI_INSTANCE=1 \
  ALSA_CONFIG_PATH="$PWD/tool/silent_audio.conf" \
  timeout 60 xvfb-run -a -s "-screen 0 1280x800x24" \
  build/linux/x64/release/bundle/toxen "$@" 2>&1 \
  | grep -vE "MESA|Atk-CRITICAL|IMPORTANT|^$"
