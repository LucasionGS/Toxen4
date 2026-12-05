#!/usr/bin/env bash
# Joins each screen's Toxen3 and Toxen4 captures side by side (Toxen3 left)
# into docs/parity-screens/phase4/<id>.png, padding the shorter one at the
# bottom, then regenerates that folder's README.md: one row per id in
# tool/fixtures/parity_screens.json, keeping the notes column of the previous
# README. Notes must not contain a line break.
#
# Usage: tool/parity_screens/side_by_side.sh [id,id,...]
# Without ids, every pair with both captures is joined.
set -euo pipefail

cd "$(dirname "$0")/../.."

SPEC="tool/fixtures/parity_screens.json"
# PARITY_OUT picks another folder (a later phase); its README then lists only
# the screens that have a joined image there
OUT="${PARITY_OUT:-docs/parity-screens/phase4}"
README="$OUT/README.md"
PHASE="$(basename "$OUT" | sed -E 's/^phase/Phase /')"

# Prints the notes cell of the row for id $1 in the previous README.
previous_notes() {
  local ID="$1"
  [[ -f "$README" ]] || return 0
  grep -F "| \`$ID\` |" "$README" | head -n 1 | cut -d'|' -f6- | sed -E 's/^ //; s/ ?\|$//'
}

# Prints the larger pixel height of the images $1 and $2.
max_height() {
  local A B
  A="$(ffprobe -v error -select_streams v -show_entries stream=height -of csv=p=0 "$1")"
  B="$(ffprobe -v error -select_streams v -show_entries stream=height -of csv=p=0 "$2")"
  echo $(( A > B ? A : B ))
}

# Prints the notes a fresh README starts with for id $1.
default_notes() {
  local ID="$1"
  case "$ID" in
    g-miniplayer)
      echo "Toxen3 emulated: \`body[miniplayer]\` at 300x168 (desktop only). Compare with Toxen3's \`docs/images/preview*.png\`." ;;
    h-fullscreen)
      echo "Toxen3 emulated: \`body[fullscreen]\` (desktop only). Compare with Toxen3's \`docs/images/preview*.png\`." ;;
    d-settings-*)
      echo "Toxen3 is the web build: no Hue or Extensions tab, and a \"Not all settings are available on Toxen Web\" alert." ;;
    l-theme-editor)
      echo "Toxen3's web build shows \"Desktop Only\" toasts here; they are dismissed before the capture." ;;
  esac
}

if [[ -n "${1:-}" ]]; then
  IFS=", " read -r -a IDS <<< "$*"
else
  mapfile -t IDS < <(jq -r '.[].id' "$SPEC")
fi

for ID in "${IDS[@]}"; do
  if ! jq -e --arg id "$ID" 'any(.[]; .id == $id)' "$SPEC" > /dev/null; then
    echo "Unknown screen id: $ID. The ids are listed in $SPEC." >&2
    exit 1
  fi
  LEFT="$OUT/$ID-toxen3.png"
  RIGHT="$OUT/$ID-toxen4.png"
  if [[ ! -f "$LEFT" || ! -f "$RIGHT" ]]; then
    echo "Skipped $ID: $( [[ -f "$LEFT" ]] && echo "$RIGHT" || echo "$LEFT") is missing."
    continue
  fi
  HEIGHT="$(max_height "$LEFT" "$RIGHT")"
  ffmpeg -loglevel error -y -i "$LEFT" -i "$RIGHT" -filter_complex \
    "[0]pad=iw:$HEIGHT:0:0:black[l];[1]pad=iw:$HEIGHT:0:0:black[r];[l][r]hstack" \
    -frames:v 1 "$OUT/$ID.png"
  echo "Joined $OUT/$ID.png"
done

TMP="$(mktemp "$OUT/.README.XXXXXX")"
{
  echo "# $PHASE parity screens"
  echo
  echo "Each image is Toxen3 (left) beside Toxen4 (right) for one screen in \`$SPEC\`, captured with the invented fixture library from \`tool/toxen3_reference/fixture_library.ts\`."
  echo
  echo "- Toxen3: \`deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/capture_screens.ts --screens <ids>\` (Toxen3's web build, headless and muted; set \`TOXEN3\` when Toxen3 isn't checked out next to this repo)."
  echo "- Toxen4: \`tool/parity_screens/capture.sh <ids>\` (Xvfb, scratch home, silent audio engine)."
  echo "- Join and regenerate this file: \`tool/parity_screens/side_by_side.sh <ids>\`. The notes column is kept between runs."
  echo
  echo "Toxen3 is captured from its web build, so desktop-only parts are emulated with Toxen3's own markup: the app bar window buttons on every desktop screen, \`g-miniplayer\`, \`h-fullscreen\`, and the reported version (2.13.0 from Toxen3's \`package.json\`)."
  echo
  echo "| Id | Screen | Design | Side by side | Notes |"
  echo "|---|---|---|---|---|"
  while IFS=$'\t' read -r ID TITLE DESIGN; do
    if [[ -n "${PARITY_OUT:-}" && ! -f "$OUT/$ID.png" ]]; then
      continue
    fi
    if [[ -f "$OUT/$ID.png" ]]; then
      IMAGE="[$ID.png]($ID.png)"
    else
      IMAGE="not captured"
    fi
    NOTES="$(previous_notes "$ID")"
    [[ -n "$NOTES" ]] || NOTES="$(default_notes "$ID")"
    echo "| \`$ID\` | $TITLE | $DESIGN | $IMAGE | $NOTES |"
  done < <(jq -r '.[] | [.id, .title, .design] | @tsv' "$SPEC")
} > "$TMP"
mv "$TMP" "$README"
echo "Wrote $README"
