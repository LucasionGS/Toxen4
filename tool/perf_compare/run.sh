#!/usr/bin/env bash
# Runs the Toxen3 vs Toxen4 performance comparison and writes
# build/perf_compare/results.json and results.md. See README.md.
#
# Usage: tool/perf_compare/run.sh [--no-build] [--quick] [--only toxen3|toxen4]
#                                 [--stages coldstart,ui,vis] [--render software,gpu]
#                                 [--keep-raw]
#   --no-build   reuse the bundles in build/perf_compare/bin
#   --quick      2 cold starts per library and one visualizer style (a smoke run)
#   --only       run one app (the report then has one column of numbers)
#   --stages     run only these stages (default: all)
#   --render     software (Xvfb), gpu (gamescope headless on the GPU) or both
#                (default); a failing GPU run is reported as n/a
#   --keep-raw   append to the existing raw results instead of starting over
set -euo pipefail

cd "$(dirname "$0")/../.."
REPO="$PWD"
PERF_TOOL="$REPO/tool/perf_compare"
OUT="$REPO/build/perf_compare"
export PATH="$HOME/.local/share/flutter/bin:$HOME/.cargo/bin:$PATH"
source "$PERF_TOOL/lib.sh"

BUILD=1
RUNS=7
STYLES=(none bottom circle progressbar)
APPS=(toxen3 toxen4)
STAGES="coldstart,ui,vis"
RENDERS=(software gpu)
KEEP_RAW=0
TOXEN3_BINARY="${TOXEN3_BINARY:-/opt/toxen3/toxen3}"
AUDIO_DEVICE="hw:Loopback,1,7"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-build) BUILD=0 ;;
    --quick) RUNS=2; STYLES=(none bottom) ;;
    --only) APPS=("$2"); shift ;;
    --stages) STAGES="$2"; shift ;;
    --render) IFS=, read -r -a RENDERS <<<"$2"; shift ;;
    --keep-raw) KEEP_RAW=1 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

has_stage() {
  [[ ",$STAGES," == *",$1,"* ]]
}

#region Checks

if [[ "$(lsmod)" != *$'\n'snd_aloop* ]]; then
  echo "snd-aloop isn't loaded. Load it with: sudo modprobe snd-aloop" >&2
  exit 1
fi
if [[ ! -x "$TOXEN3_BINARY" ]]; then
  echo "Toxen3 isn't installed at $TOXEN3_BINARY. Install it or set TOXEN3_BINARY." >&2
  exit 1
fi
for tool in Xvfb gamescope dbus-daemon unshare setpriv python3 deno arecord; do
  command -v "$tool" >/dev/null || { echo "$tool is needed." >&2; exit 1; }
done
python3 -c "import Xlib" 2>/dev/null || { echo "python-xlib is needed (pacman -S python-xlib / apt install python3-xlib)." >&2; exit 1; }

#endregion

SUITE_START=$(date +%s)
mkdir -p "$OUT/bin" "$OUT/work"

#region Builds

if [[ $BUILD == 1 ]]; then
  echo "Building the Toxen4 release bundle..."
  flutter build linux 2>&1 | tail -n 1
  rm -rf "$OUT/bin/toxen4-release"
  cp -a build/linux/x64/release/bundle "$OUT/bin/toxen4-release"
  echo "Building the Toxen4 bench bundle..."
  flutter build linux -t tool/perf_compare/toxen4_bench.dart 2>&1 | tail -n 1
  rm -rf "$OUT/bin/toxen4-bench"
  cp -a build/linux/x64/release/bundle "$OUT/bin/toxen4-bench"
fi
for bundle in toxen4-release toxen4-bench; do
  [[ -x "$OUT/bin/$bundle/toxen" ]] || { echo "$OUT/bin/$bundle is missing. Run without --no-build." >&2; exit 1; }
done

#endregion

#region Fixtures

DENO=(deno run -A --cached-only --config "$PERF_TOOL/deno.json")
deno cache --config "$PERF_TOOL/deno.json" "$PERF_TOOL/fixture_large.ts" "$PERF_TOOL/toxen3_driver.ts" \
  "$PERF_TOOL/toxen4_driver.ts" "$PERF_TOOL/report.ts" >/dev/null
echo "Writing the fixture libraries..."
for app in "${APPS[@]}"; do
  for songs in 500 2000; do
    "${DENO[@]}" "$PERF_TOOL/fixture_large.ts" --songs "$songs" --out "$OUT/libraries/$app-$songs" \
      --pool "$OUT/libraries/pool" >/dev/null
  done
done

#endregion

#region Runs

DENO_DIR="$(deno info --json | python3 -c "import json, sys; print(json.load(sys.stdin)['denoDir'])")"
TOXEN4_VERSION="$(sed -n 's/^version: \([^+]*\).*/\1/p' pubspec.yaml)"
# The version in the package.json inside app.asar (a JSON header with offsets, then the files)
TOXEN3_VERSION="$(python3 -c '
import json, struct, sys
with open(sys.argv[1], "rb") as asar:
    prefix = asar.read(16)
    header = json.loads(asar.read(struct.unpack("<I", prefix[12:16])[0]))
    entry = header["files"]["package.json"]
    asar.seek(8 + struct.unpack("<I", prefix[4:8])[0] + int(entry["offset"]))
    print(json.loads(asar.read(entry["size"]))["version"])
' "$(dirname "$(readlink -f "$TOXEN3_BINARY")")/resources/app.asar" 2>/dev/null || true)"
TOXEN3_VERSION="${TOXEN3_VERSION:-unknown}"

perf_start_bus "$OUT/bus"
XVFB_PID=""
cleanup() {
  [[ -n "$XVFB_PID" ]] && perf_stop_display "$OUT/xdg"
  kill "$DBUS_PID" 2>/dev/null || true
}
trap cleanup EXIT

# Runs one driver step for an app inside its scratch home, offline.
drive() {
  local app="$1" mode="$2" songs="$3"
  shift 3
  local home="$OUT/homes/$app"
  local env_lines
  mapfile -t env_lines < <(perf_app_env "$home")
  local driver_args=("$mode" --library "$OUT/libraries/$app-$songs" --songs "$songs" --raw "$RAW"
    --work "$OUT/work/$RENDER/$app" --audio-device "$AUDIO_DEVICE" "$@")
  if [[ "$app" == toxen3 ]]; then
    driver_args+=(--binary "$TOXEN3_BINARY" --version "$TOXEN3_VERSION")
  else
    driver_args+=(--release "$OUT/bin/toxen4-release/toxen" --bench "$OUT/bin/toxen4-bench/toxen" --version "$TOXEN4_VERSION")
  fi
  echo "$app: $mode ($songs songs${*:+, $*})"
  perf_offline env -i "${env_lines[@]}" DENO_DIR="$DENO_DIR" DENO_NO_UPDATE_CHECK=1 \
    "$(command -v deno)" run -A --cached-only --config "$PERF_TOOL/deno.json" "$PERF_TOOL/${app}_driver.ts" "${driver_args[@]}"
}

# Runs every stage on one display: software (Xvfb) or gpu (gamescope headless).
run_render() {
  RENDER="$1"
  RAW="$OUT/raw-$RENDER.jsonl"
  [[ $KEEP_RAW == 1 ]] || rm -f "$RAW"
  rm -rf "$OUT/work/$RENDER"
  if [[ "$RENDER" == gpu ]]; then
    perf_start_display_gpu "$OUT/xdg" || return 1
  else
    perf_start_display
  fi
  echo "== $RENDER rendering on display $PERF_DISPLAY"
  # The apps take turns on every step, so drift in the machine's state hits both.
  if has_stage coldstart; then
    for songs in 500 2000; do
      for app in "${APPS[@]}"; do drive "$app" coldstart "$songs" --runs "$RUNS" || return 1; done
    done
  fi
  if has_stage ui; then
    for app in "${APPS[@]}"; do drive "$app" ui 2000 || return 1; done
  fi
  if has_stage vis; then
    for style in "${STYLES[@]}"; do
      for app in "${APPS[@]}"; do drive "$app" vis 500 --style "$style" || return 1; done
    done
  fi
  perf_stop_display "$OUT/xdg"
  XVFB_PID=""
}

for render in "${RENDERS[@]}"; do
  if ! run_render "$render"; then
    [[ "$render" == gpu ]] || exit 1
    echo "The GPU run failed; the report marks its columns n/a." >&2
    perf_stop_display "$OUT/xdg"
    XVFB_PID=""
  fi
done
#endregion

#region Report

SUITE_SECONDS=$(( $(date +%s) - SUITE_START ))
"${DENO[@]}" "$PERF_TOOL/report.ts" --raw "$OUT/raw-software.jsonl" --raw-gpu "$OUT/raw-gpu.jsonl" --out "$OUT" --suite-seconds "$SUITE_SECONDS" \
  --toxen3-dir "$(dirname "$(readlink -f "$TOXEN3_BINARY")")" --toxen4-dir "$OUT/bin/toxen4-release" \
  --toxen3-version "$TOXEN3_VERSION" --toxen4-version "$TOXEN4_VERSION"
echo "Done in ${SUITE_SECONDS} s. Results: $OUT/results.md"

#endregion
