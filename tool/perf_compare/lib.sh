# Helpers sourced by run.sh: the X display, the private bus, the offline
# network namespace and the scratch environment both apps run in.
#
# Nothing here touches the user's session: the display is a new Xvfb (or a
# headless gamescope with a runtime folder under build/), the bus
# has no service directories, the apps get a clean environment (no
# WAYLAND_DISPLAY, XDG_RUNTIME_DIR or PulseAudio), a scratch HOME and the
# silent ALSA device, and run in a network namespace with only loopback.

PERF_XVFB_DISPLAY="${PERF_XVFB_DISPLAY:-:96}"

# Starts Xvfb on $PERF_XVFB_DISPLAY and sets XVFB_PID and PERF_DISPLAY.
perf_start_display() {
  PERF_DISPLAY="$PERF_XVFB_DISPLAY"
  local number="${PERF_DISPLAY#:}"
  if [[ -e "/tmp/.X11-unix/X$number" ]]; then
    echo "Display $PERF_DISPLAY is taken. Set PERF_XVFB_DISPLAY to a free one." >&2
    return 1
  fi
  Xvfb "$PERF_DISPLAY" -screen 0 1920x1080x24 -nolisten tcp -noreset >"${PERF_XVFB_LOG:-/dev/null}" 2>&1 &
  XVFB_PID=$!
  local i
  for i in $(seq 1 100); do
    DISPLAY="$PERF_DISPLAY" python3 -c "from Xlib import display; display.Display().close()" 2>/dev/null && return 0
    sleep 0.1
  done
  echo "Xvfb didn't start on $PERF_DISPLAY." >&2
  return 1
}

# Starts a private D-Bus session bus in $1 and sets DBUS_PID and DBUS_ADDRESS.
perf_start_bus() {
  local dir="$1"
  mkdir -p "$dir"
  local info
  info=$(dbus-daemon --config-file="$PERF_TOOL/dbus-session.conf" --address="unix:dir=$dir" \
    --fork --print-address=1 --print-pid=1)
  DBUS_ADDRESS=$(sed -n 1p <<<"$info")
  DBUS_PID=$(sed -n 2p <<<"$info")
}

# Makes a scratch home under $1 and prints the environment for an app run in
# it, one NAME=value per line, for `env -i`.
perf_app_env() {
  local home="$1"
  mkdir -p "$home/.local/share" "$home/.config/alsa" "$home/.cache" "$home/tmp"
  cp "$PERF_TOOL/silent_alsa.conf" "$home/.config/alsa/asoundrc"
  cat <<EOF
PATH=/usr/bin:/bin
HOME=$home
USER=perf
LANG=C.UTF-8
XDG_DATA_HOME=$home/.local/share
XDG_CONFIG_HOME=$home/.config
XDG_CACHE_HOME=$home/.cache
TMPDIR=$home/tmp
TMP=$home/tmp
TEMP=$home/tmp
DISPLAY=$PERF_DISPLAY
GDK_BACKEND=x11
DBUS_SESSION_BUS_ADDRESS=$DBUS_ADDRESS
NO_AT_BRIDGE=1
PULSE_SERVER=unix:$home/tmp/no-pulse
PIPEWIRE_REMOTE=$home/tmp/no-pipewire
TOXEN_MULTI_INSTANCE=1
EOF
}

# Runs a command offline: a new network namespace with only loopback up (the
# Toxen3 driver talks to Electron's DevTools port over it) and no capabilities.
perf_offline() {
  unshare -c -n --keep-caps bash -c 'ip link set lo up && exec setpriv --inh-caps=-all --ambient-caps=-all -- "$@"' perf "$@"
}

# Starts gamescope's headless backend instead of Xvfb: it renders on the GPU
# and runs its own Xwayland at exactly 1280x768, which the apps join as X11
# clients, so everything else works as on Xvfb. Its runtime directory is
# $1, never the user's. Sets XVFB_PID (gamescope) and PERF_DISPLAY.
perf_start_display_gpu() {
  local dir="$1"
  mkdir -p "$dir"
  chmod 700 "$dir"
  rm -f "$dir/display"
  env -i PATH=/usr/bin:/bin HOME="$dir" XDG_RUNTIME_DIR="$dir" \
    gamescope --backend headless -W 1280 -H 768 -w 1280 -h 768 -r 60 -- \
    sh -c 'echo "$$" > "$0/holder.pid"; echo "$DISPLAY" > "$0/display"; exec sleep infinity' "$dir" >"$dir/gamescope.log" 2>&1 &
  XVFB_PID=$!
  local i
  for i in $(seq 1 100); do
    if [[ -s "$dir/display" ]]; then
      PERF_DISPLAY="$(cat "$dir/display")"
      DISPLAY="$PERF_DISPLAY" python3 -c "from Xlib import display; display.Display().close()" 2>/dev/null && return 0
    fi
    sleep 0.1
  done
  echo "gamescope didn't start. See $dir/gamescope.log." >&2
  return 1
}

# Stops what perf_start_display or perf_start_display_gpu started in $1 (the
# gamescope runtime directory, if any).
perf_stop_display() {
  local dir="${1:-}"
  if [[ -n "$dir" && -s "$dir/holder.pid" ]]; then
    kill "$(cat "$dir/holder.pid")" 2>/dev/null || true
    rm -f "$dir/holder.pid" "$dir/display"
  fi
  kill "$XVFB_PID" 2>/dev/null || true
  wait "$XVFB_PID" 2>/dev/null || true
}
