#!/usr/bin/env bash
# Builds tool/playback_check as the Linux app and runs it silently: output on
# the snd-aloop Loopback card, under Xvfb, with the scratch home from
# STRUCTURE.md. Overwrites the app bundle in build/linux.
#
# Usage: tool/playback_check/run.sh [--no-build]
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(lsmod)" != *$'\n'snd_aloop* ]]; then
  echo "snd-aloop isn't loaded, so the check would be audible. Load it with: sudo modprobe snd-aloop" >&2
  exit 1
fi

if [[ "${1:-}" != "--no-build" ]]; then
  flutter build linux -t tool/playback_check/playback_check.dart 2>&1 | tail -n 3
fi

SCRATCH="$PWD/build/fakehome"
mkdir -p "$SCRATCH/.local/share" "$SCRATCH/.config" "$SCRATCH/.cache"
env -u XDG_RUNTIME_DIR HOME="$SCRATCH" XDG_DATA_HOME="$SCRATCH/.local/share" \
  XDG_CONFIG_HOME="$SCRATCH/.config" XDG_CACHE_HOME="$SCRATCH/.cache" \
  TOXEN_MULTI_INSTANCE=1 \
  ALSA_CONFIG_PATH="$PWD/tool/silent_audio.conf" \
  xvfb-run -a -s "-screen 0 1280x800x24" \
  build/linux/x64/release/bundle/toxen "$PWD/build/playback_check"
