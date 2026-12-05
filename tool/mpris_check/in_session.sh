#!/usr/bin/env bash
# The part of tool/mpris_check/run.sh that runs inside the private D-Bus
# session: starts the harness, checks what playerctl sees and that the player
# follows playerctl's commands. Prints PASS or FAIL per check and exits 1 when
# anything failed.
set -uo pipefail

if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
  echo "Run this through tool/mpris_check/run.sh, inside dbus-run-session." >&2
  exit 2
fi

ROOT="$PWD/build/mpris_check"
LOG="$ROOT/app.log"
SCRATCH="$PWD/build/fakehome"
mkdir -p "$SCRATCH/.local/share" "$SCRATCH/.config" "$SCRATCH/.cache"
rm -f "$ROOT/quit" "$LOG"

env -u XDG_RUNTIME_DIR HOME="$SCRATCH" XDG_DATA_HOME="$SCRATCH/.local/share" \
  XDG_CONFIG_HOME="$SCRATCH/.config" XDG_CACHE_HOME="$SCRATCH/.cache" \
  TOXEN_MULTI_INSTANCE=1 \
  ALSA_CONFIG_PATH="$PWD/tool/silent_audio.conf" \
  xvfb-run -a -s "-screen 0 1280x800x24" \
  build/linux/x64/release/bundle/toxen "$ROOT" > "$LOG" 2>&1 &
APP=$!

failures=0
report() { # name, passed (0/1), detail
  if [[ "$2" == 0 ]]; then
    echo "PASS $1: $3"
  else
    echo "FAIL $1: $3"
    failures=$((failures + 1))
  fi
}

# Waits until the log has a line matching $1 after line $2, up to 10 seconds
wait_log() {
  timeout 10 bash -c "until tail -n +$(( $2 + 1 )) '$LOG' | grep -q -- '$1'; do sleep 0.1; done"
}
lines() { wc -l < "$LOG"; }

finish() {
  touch "$ROOT/quit"
  if ! timeout 15 tail --pid="$APP" -f /dev/null; then kill "$APP" 2> /dev/null; fi
  wait "$APP" 2> /dev/null
  echo
  echo "--- app log ---"
  cat "$LOG"
  echo
  if [[ $failures == 0 ]]; then echo "All checks passed."; else echo "$failures checks failed."; fi
  exit $(( failures == 0 ? 0 : 1 ))
}
trap finish EXIT

if ! timeout 90 bash -c "until grep -q READY '$LOG' 2> /dev/null; do sleep 0.2; done"; then
  report "harness started" 1 "no READY in the log"
  exit
fi
report "harness started" 0 "READY"

players=$(playerctl -l 2>&1)
echo "\$ playerctl -l"
echo "$players"
[[ "$players" == *toxen* ]]
report "listed" $? "$(echo "$players" | tr '\n' ' ')"

P=(playerctl -p toxen)

metadata=$("${P[@]}" metadata 2>&1)
echo "\$ playerctl -p toxen metadata"
echo "$metadata"
[[ "$metadata" == *"xesam:title"*"Tone 1"* && "$metadata" == *"xesam:artist"*"MPRIS Check"* ]]
report "metadata" $? "title and artist of Tone 1"
[[ "$metadata" == *"mpris:length"*"120000000"* ]]
report "length" $? "mpris:length is 120 s"
[[ "$metadata" == *"mpris:artUrl"*"file://"*"background.png"* ]]
report "artwork" $? "artUrl is the song's background"

status=$("${P[@]}" status 2>&1)
[[ "$status" == Playing ]]
report "status playing" $? "$status"

n=$(lines); "${P[@]}" pause
wait_log "STATE playing=false song=Tone 1" "$n"
report "pause" $? "player paused"
sleep 0.3
status=$("${P[@]}" status 2>&1)
[[ "$status" == Paused ]]
report "status paused" $? "$status"

n=$(lines); "${P[@]}" play
wait_log "STATE playing=true song=Tone 1" "$n"
report "play" $? "player resumed"

n=$(lines); "${P[@]}" play-pause
wait_log "STATE playing=false" "$n"
report "play-pause" $? "toggled to paused"
n=$(lines); "${P[@]}" play-pause
wait_log "STATE playing=true" "$n"
report "play-pause again" $? "toggled to playing"

n=$(lines); "${P[@]}" next
wait_log "song=Tone 2" "$n"
report "next" $? "Tone 2 plays"
sleep 0.3
title=$("${P[@]}" metadata title 2>&1)
[[ "$title" == "Tone 2" ]]
report "metadata follows" $? "title is now \"$title\""

n=$(lines); "${P[@]}" previous
wait_log "song=Tone 1" "$n"
report "previous" $? "Tone 1 plays again"

n=$(lines); "${P[@]}" position 60
wait_log "JUMP 60" "$n"
report "seek" $? "position set to 60 s"
sleep 1.5
position=$("${P[@]}" position 2>&1)
[[ "${position%%.*}" -ge 60 && "${position%%.*}" -le 64 ]]
report "position" $? "playerctl position is $position"

n=$(lines); "${P[@]}" position 5+
wait_log "JUMP 6[5-9]" "$n"
report "relative seek" $? "position moved 5 s forward"
