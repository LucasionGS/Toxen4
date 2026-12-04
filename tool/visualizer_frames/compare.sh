#!/bin/bash
# Joins each Toxen3/Toxen4 pair of visualizer renders side by side and prints
# their mean absolute error.
#
# Usage: tool/visualizer_frames/compare.sh [--dir DIR] [ID...]
#   DIR defaults to docs/parity-screens/phase4/visualizers. Without IDs, every
#   <id>-toxen3.png in DIR that has an <id>-toxen4.png is compared.
# Writes DIR/<id>.png (Toxen3 left, Toxen4 right) and prints one line per id:
#   <id> <MAE as a fraction of full scale>
# Needs ffmpeg and ImageMagick (`magick`).

set -euo pipefail

DIR="docs/parity-screens/phase4/visualizers"
IDS=()

# Prints usage and exits with the given code
usage() {
  echo "Usage: tool/visualizer_frames/compare.sh [--dir DIR] [ID...]"
  exit "$1"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)
      [[ $# -ge 2 ]] || usage 2
      DIR="$2"
      shift 2
      ;;
    -h|--help) usage 0 ;;
    -*) echo "Unknown flag: $1"; usage 2 ;;
    *) IDS+=("$1"); shift ;;
  esac
done

for TOOL in ffmpeg magick; do
  if ! command -v "$TOOL" >/dev/null; then
    echo "$TOOL is not installed. Install it with 'pacman -S ${TOOL/magick/imagemagick}' or 'apt install ${TOOL/magick/imagemagick}'."
    exit 1
  fi
done

if [[ ${#IDS[@]} -eq 0 ]]; then
  for FILE in "$DIR"/*-toxen3.png; do
    [[ -e "$FILE" ]] || continue
    ID="$(basename "$FILE" -toxen3.png)"
    [[ -e "$DIR/$ID-toxen4.png" ]] && IDS+=("$ID")
  done
fi

STATUS=0
for ID in "${IDS[@]}"; do
  LEFT="$DIR/$ID-toxen3.png"
  RIGHT="$DIR/$ID-toxen4.png"
  if [[ ! -e "$LEFT" || ! -e "$RIGHT" ]]; then
    echo "$ID missing $( [[ -e "$LEFT" ]] && echo "toxen4" || echo "toxen3" ) render"
    STATUS=1
    continue
  fi
  ffmpeg -loglevel error -y -i "$LEFT" -i "$RIGHT" -filter_complex hstack "$DIR/$ID.png"
  # `compare` prints "<absolute> (<normalised>)" on stderr and exits 1 when the images differ
  MAE="$(magick compare -metric MAE "$LEFT" "$RIGHT" null: 2>&1 || true)"
  MAE="${MAE##*(}"
  echo "$ID ${MAE%)}"
done
exit "$STATUS"
