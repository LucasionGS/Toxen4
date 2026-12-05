#!/bin/bash
# Runs a command with a private, silent PulseAudio server: its own PipeWire instance (null_sink.conf) with only a
# null sink, and WirePlumber with every device monitor off, all in a temporary runtime folder. Nothing in it
# reaches the desktop's sound server or any sound card, so a browser can play without being heard.
# Playwright's Firefox only talks PulseAudio, so without a server its AudioContext never starts.
#
# Usage: tool/web_smoke/with_null_sink.sh <command> [arguments...]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ $# -eq 0 ]]; then
  echo "Runs a command with a private, silent PulseAudio server."
  echo "Usage: tool/web_smoke/with_null_sink.sh <command> [arguments...]"
  exit 2
fi
for tool in pipewire wireplumber; do
  if ! command -v "$tool" >/dev/null; then
    echo "$tool is missing. Install it with pacman -S pipewire wireplumber or apt install pipewire wireplumber." >&2
    exit 1
  fi
done

RUNTIME_DIR="$(mktemp -d -t toxen-null-sink-XXXXXX)"
PIPEWIRE_PID=""
WIREPLUMBER_PID=""

# Stops the two servers this script started and removes their runtime folder
cleanup() {
  [[ -n "$WIREPLUMBER_PID" ]] && kill "$WIREPLUMBER_PID" 2>/dev/null || true
  [[ -n "$PIPEWIRE_PID" ]] && kill "$PIPEWIRE_PID" 2>/dev/null || true
  wait 2>/dev/null || true
  rm -rf "$RUNTIME_DIR"
}
trap cleanup EXIT

# WirePlumber links streams to the null sink. With the monitors off it never opens a device, and its own
# config and state folders keep it from reading or changing the desktop's
mkdir -p "$RUNTIME_DIR/config/wireplumber/wireplumber.conf.d" "$RUNTIME_DIR/state"
cat > "$RUNTIME_DIR/config/wireplumber/wireplumber.conf.d/no-devices.conf" <<'EOF'
wireplumber.profiles = {
  main = {
    monitor.alsa = disabled
    monitor.alsa-midi = disabled
    monitor.bluez = disabled
    monitor.bluez.midi = disabled
    monitor.bluez-midi = disabled
    monitor.libcamera = disabled
    monitor.v4l2 = disabled
    support.dbus = disabled
    support.reserve-device = disabled
    support.portal-permissionstore = disabled
  }
}
EOF

export XDG_RUNTIME_DIR="$RUNTIME_DIR"
export PIPEWIRE_RUNTIME_DIR="$RUNTIME_DIR"
export XDG_CONFIG_HOME="$RUNTIME_DIR/config"
export XDG_STATE_HOME="$RUNTIME_DIR/state"
export PULSE_SERVER="unix:$RUNTIME_DIR/pulse/native"
unset DBUS_SESSION_BUS_ADDRESS PIPEWIRE_REMOTE

pipewire -c "$SCRIPT_DIR/null_sink.conf" >"$RUNTIME_DIR/pipewire.log" 2>&1 &
PIPEWIRE_PID=$!
for _ in $(seq 50); do
  [[ -S "$RUNTIME_DIR/pulse/native" ]] && break
  sleep 0.1
done
if [[ ! -S "$RUNTIME_DIR/pulse/native" ]]; then
  echo "The private PipeWire didn't start:" >&2
  cat "$RUNTIME_DIR/pipewire.log" >&2
  exit 1
fi
wireplumber >"$RUNTIME_DIR/wireplumber.log" 2>&1 &
WIREPLUMBER_PID=$!

"$@"
