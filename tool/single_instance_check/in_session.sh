#!/usr/bin/env bash
# The part of tool/single_instance_check/run.sh that runs inside the private
# D-Bus session and Xvfb: starts the first instance, launches a second one
# and checks the hand-over. Prints PASS or FAIL per check and exits 1 when
# anything failed.
set -uo pipefail

if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" || -z "${DISPLAY:-}" ]]; then
  echo "Run this through tool/single_instance_check/run.sh." >&2
  exit 2
fi

ROOT="$PWD/build/single_instance_check"
APP_BIN="$PWD/build/linux/x64/debug/bundle/toxen"
FIRST_LOG="$ROOT/first.log"
SECOND_LOG="$ROOT/second.log"
SCRATCH="$PWD/build/fakehome"
mkdir -p "$SCRATCH/.local/share" "$SCRATCH/.config" "$SCRATCH/.cache"
rm -f "$FIRST_LOG" "$SECOND_LOG"

# Scratch home and silent audio for both launches
run_app() {
  env -u XDG_RUNTIME_DIR -u TOXEN_MULTI_INSTANCE HOME="$SCRATCH" \
    XDG_DATA_HOME="$SCRATCH/.local/share" XDG_CONFIG_HOME="$SCRATCH/.config" \
    XDG_CACHE_HOME="$SCRATCH/.cache" \
    ALSA_CONFIG_PATH="$PWD/tool/silent_audio.conf" \
    "$APP_BIN" "$@"
}

failures=0
report() { # name, passed (0/1), detail
  if [[ "$2" == 0 ]]; then
    echo "PASS $1: $3"
  else
    echo "FAIL $1: $3"
    failures=$((failures + 1))
  fi
}

# Waits until the first instance's log has a line matching $1, up to $2 seconds
wait_log() {
  timeout "$2" bash -c "until grep -q -- '$1' '$FIRST_LOG' 2> /dev/null; do sleep 0.2; done"
}

run_app "toxen://open?from=check" > "$FIRST_LOG" 2>&1 &
FIRST=$!

finish() {
  if kill -0 "$FIRST" 2> /dev/null; then
    kill "$FIRST" 2> /dev/null
    if ! timeout 15 tail --pid="$FIRST" -f /dev/null; then kill -9 "$FIRST" 2> /dev/null; fi
  fi
  wait "$FIRST" 2> /dev/null
  echo
  echo "--- first instance (filtered) ---"
  grep -E "deep link|instance|startup\] Deep|launch" "$FIRST_LOG"
  echo "--- second instance ---"
  cat "$SECOND_LOG" 2> /dev/null
  echo
  if [[ $failures == 0 ]]; then echo "All checks passed."; else echo "$failures checks failed."; fi
  exit $(( failures == 0 ? 0 : 1 ))
}
trap finish EXIT

if wait_log "\[deep link\] open" 120; then
  report "launch link" 0 "the first instance handled toxen://open"
else
  report "launch link" 1 "no '[deep link] open' in the first instance's log"
  exit
fi

# The second launch carries only the link: the handler ignores file arguments
# that share a launch with a link, so the file goes in a launch of its own
mkdir -p "$ROOT/elsewhere"
start=$(date +%s%N)
( cd "$ROOT/elsewhere" && run_app "toxen://premium?from=check" ) \
  > "$SECOND_LOG" 2>&1 &
SECOND=$!
if timeout 20 tail --pid="$SECOND" -f /dev/null; then
  wait "$SECOND"
  status=$?
  elapsed=$(( ($(date +%s%N) - start) / 1000000 ))
  report "second instance exits" "$(( status == 0 ? 0 : 1 ))" "exit status $status after ${elapsed} ms"
else
  kill "$SECOND" 2> /dev/null
  report "second instance exits" 1 "still running after 20 seconds"
fi

if grep -q "already running" "$SECOND_LOG"; then
  report "second instance forwarded" 0 "it found the first on the bus"
else
  report "second instance forwarded" 1 "no 'already running' in its output"
fi

if wait_log "\[deep link\] premium" 10; then
  report "forwarded link" 0 "the first instance handled toxen://premium"
else
  report "forwarded link" 1 "no '[deep link] premium' in the first instance's log"
fi

# The third launch runs in another folder with a relative file path, which
# the runner makes absolute before forwarding it
( cd "$ROOT/elsewhere" && run_app "song.mp3" ) >> "$SECOND_LOG" 2>&1 &
THIRD=$!
timeout 20 tail --pid="$THIRD" -f /dev/null || kill "$THIRD" 2> /dev/null
if wait_log "\[deep link\] 1 file(s) to open" 10 && [[ $(grep -c "passed 1 argument" "$FIRST_LOG") -ge 2 ]]; then
  report "forwarded file" 0 "the runner passed the file in its own launch and Dart got 1 file"
else
  report "forwarded file" 1 "the file argument didn't arrive"
fi

if kill -0 "$FIRST" 2> /dev/null; then
  report "first instance" 0 "still running"
else
  report "first instance" 1 "exited"
fi
