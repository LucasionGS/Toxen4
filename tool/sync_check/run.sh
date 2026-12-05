#!/usr/bin/env bash
# Phase 7 sync check: builds tool/sync_check as the Linux app, starts the
# fake Toxen server (tool/fake_server) on 127.0.0.1, makes a scratch home
# with a library of two generated songs, and runs the app silently (snd-aloop,
# Xvfb) inside a private D-Bus session. The session has no Secret Service, so
# the login stays in memory and nothing reaches the desktop's keyring. Prints
# the harness's PASS/FAIL table and exits 1 when a check failed. Overwrites
# the app bundle in build/linux.
#
# Usage: tool/sync_check/run.sh [--no-build]
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(lsmod)" != *$'\n'snd_aloop* ]]; then
  echo "snd-aloop isn't loaded, so the check would be audible. Load it with: sudo modprobe snd-aloop" >&2
  exit 1
fi
for tool in dbus-run-session xvfb-run ffmpeg dart; do
  if ! command -v "$tool" > /dev/null; then
    echo "$tool is needed for this check." >&2
    exit 1
  fi
done

if [[ "${1:-}" != "--no-build" ]]; then
  flutter build linux -t tool/sync_check/sync_check.dart 2>&1 | tail -n 3
fi

ROOT="$PWD/build/sync_check"
SCRATCH="$ROOT/home"
LIBRARY="$SCRATCH/library"
APP_DATA="$SCRATCH/.local/share/dev.ionnet.toxen"
PORT="${SYNC_CHECK_PORT:-39917}"
rm -rf "$ROOT"
mkdir -p "$APP_DATA" "$SCRATCH/.config" "$SCRATCH/.cache" "$LIBRARY"

# Two short generated songs with fixed uids
make_song() { # uid, folder, title, frequency
  mkdir -p "$LIBRARY/$2"
  ffmpeg -hide_banner -loglevel error -nostdin -y -f lavfi \
    -i "sine=frequency=$4:sample_rate=44100:duration=4" -ac 2 -b:a 96k \
    "$LIBRARY/$2/tone.mp3"
  cat > "$LIBRARY/$2/info.json" << EOF_INFO
{
  "uid": "$1",
  "artist": "Sync Check",
  "title": "$3",
  "paths": { "dirname": "$2", "media": "tone.mp3" }
}
EOF_INFO
}
make_song SyncCheckSongA01 "Sync Check - Tone A" "Tone A" 440
make_song SyncCheckSongB02 "Sync Check - Tone B" "Tone B" 660

cat > "$APP_DATA/settings.json" << EOF_SETTINGS
{
  "libraryDirectory": "$LIBRARY",
  "remoteServer": "http://127.0.0.1:$PORT/api",
  "discordPresence": false
}
EOF_SETTINGS

dart run tool/fake_server/fake_server.dart --port "$PORT" > "$ROOT/server.log" 2>&1 &
SERVER=$!
stop_server() {
  kill "$SERVER" 2> /dev/null || true
  wait "$SERVER" 2> /dev/null || true
}
trap stop_server EXIT
if ! timeout 300 bash -c "until grep -q 'Fake Toxen server on' '$ROOT/server.log' 2> /dev/null; do sleep 0.2; done"; then
  echo "The fake server didn't start:" >&2
  cat "$ROOT/server.log" >&2
  exit 1
fi

# The private bus has no service directories, so nothing on it can start the
# desktop's D-Bus services (no keyring, no portals)
cat > "$ROOT/bus.conf" << 'EOF_CONF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <type>session</type>
  <listen>unix:tmpdir=/tmp</listen>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
EOF_CONF

status=0
timeout 300 dbus-run-session --config-file="$ROOT/bus.conf" -- \
  env -u XDG_RUNTIME_DIR HOME="$SCRATCH" XDG_DATA_HOME="$SCRATCH/.local/share" \
  XDG_CONFIG_HOME="$SCRATCH/.config" XDG_CACHE_HOME="$SCRATCH/.cache" \
  TOXEN_MULTI_INSTANCE=1 \
  ALSA_CONFIG_PATH="$PWD/tool/silent_audio.conf" \
  xvfb-run -a -s "-screen 0 1280x800x24" \
  build/linux/x64/release/bundle/toxen > "$ROOT/app.log" 2>&1 || status=$?

grep -E "^\[startup\]|^SecretStore|^Account" "$ROOT/app.log" || true
echo
grep -E "^\[sync_check\]" "$ROOT/app.log" | sed -n '/^\[sync_check\] *$/,$p' | sed 's/^\[sync_check\] \{0,1\}//'
if [[ $status != 0 ]]; then
  echo
  echo "The app exited with $status. Logs: $ROOT/app.log, $ROOT/server.log"
fi
exit "$status"
