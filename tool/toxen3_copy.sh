#!/usr/bin/env bash
# Builds a scratch copy of the real Toxen3 data and library under build/fakehome,
# so Toxen4 runs, tools and tests never touch the real folders.
#
#   tool/toxen3_copy.sh [--limit N] [--dest DIR]
#
# Reads (never writes) ~/.local/share/.toxenData3 and the library named by its
# settings.json `libraryDirectory`. Writes only below the destination, which
# must be inside <repo>/build (default build/fakehome):
#
#   <dest>/.local/share/.toxenData3/   the Toxen3 data: files under 1 MB copied,
#                                      larger ones symlinked
#   <dest>/Music/ToxenMusic/           the library, same rule; the copied
#                                      settings.json points `libraryDirectory`
#                                      here
#
# Large media stay symlinks to the real files. Writers replace a symlink with
# a regular file (atomic rename) and never write through it. `--limit N` copies
# only the first N song folders (by name). `cli-session.json` and the yt-dlp
# binary are not copied. Run the app or a tool with HOME, XDG_DATA_HOME,
# XDG_CONFIG_HOME and XDG_CACHE_HOME under <dest>.
set -euo pipefail

SIZE_LIMIT_BYTES=1048576
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
DEST="$ROOT/build/fakehome"
LIMIT=""

while [ $# -gt 0 ]; do
  case "$1" in
    --limit) LIMIT=${2:?--limit needs a number}; shift 2 ;;
    --dest) DEST=${2:?--dest needs a folder}; shift 2 ;;
    -h|--help) sed -n '2,19p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ -n "$LIMIT" ] && ! [[ "$LIMIT" =~ ^[0-9]+$ ]]; then
  echo "--limit must be a whole number." >&2
  exit 2
fi
command -v jq >/dev/null || { echo "jq is required (pacman -S jq / apt install jq)." >&2; exit 1; }

# The account's home, not $HOME, which a scratch run replaces
REAL_HOME=$(getent passwd "$(id -u)" | cut -d: -f6)
DATA_SRC="$REAL_HOME/.local/share/.toxenData3"
[ -f "$DATA_SRC/settings.json" ] || { echo "No Toxen3 settings.json in $DATA_SRC." >&2; exit 1; }
LIB_SRC=$(jq -r '.libraryDirectory // empty' "$DATA_SRC/settings.json")
LIB_SRC=${LIB_SRC:-$REAL_HOME/Music/ToxenMusic}
[ -d "$LIB_SRC" ] || { echo "The Toxen3 library $LIB_SRC doesn't exist." >&2; exit 1; }

DEST=$(realpath -m "$DEST")
DATA_DST="$DEST/.local/share/.toxenData3"
LIB_DST="$DEST/Music/ToxenMusic"

# Everything this script writes or deletes is below build/ and outside the real folders
assert_scratch() {
  local path
  path=$(realpath -m "$1")
  case "$path/" in
    "$ROOT/build/"*) ;;
    *) echo "Refusing to write outside $ROOT/build: $path" >&2; exit 1 ;;
  esac
  for real in "$DATA_SRC" "$LIB_SRC"; do
    case "$path/" in
      "$(realpath -m "$real")/"*) echo "Refusing to write inside the real folder $real." >&2; exit 1 ;;
    esac
  done
}
assert_scratch "$DATA_DST"
assert_scratch "$LIB_DST"

rm -rf "$DATA_DST" "$LIB_DST"
mkdir -p "$DATA_DST" "$LIB_DST"

copied=0
linked=0
copied_bytes=0

# copy_tree <source> <destination> <exclude regex for relative paths> <allowed top folders file or "">
copy_tree() {
  local src=$1 dst=$2 exclude=$3 allowed=$4 rel size type top
  declare -A allow=()
  if [ -n "$allowed" ]; then
    while IFS= read -r top; do allow["$top"]=1; done <"$allowed"
  fi
  skip() {
    local first=${1%%/*}
    [ -n "$exclude" ] && [[ "$1" =~ $exclude ]] && return 0
    if [ -n "$allowed" ] && [[ "$1" == */* || -d "$src/$1" ]] && [[ "$first" != .* ]] && [ -z "${allow[$first]:-}" ]; then
      return 0
    fi
    return 1
  }

  while IFS= read -r -d '' rel; do
    skip "$rel" && continue
    mkdir -p "$dst/$rel"
  done < <(find -P "$src" -mindepth 1 -type d -printf '%P\0')

  while IFS= read -r -d '' rec; do
    IFS=' ' read -r size type rel <<<"$rec"
    skip "$rel" && continue
    mkdir -p "$(dirname "$dst/$rel")"
    if [ "$type" = "l" ]; then
      ln -s "$(readlink -f "$src/$rel")" "$dst/$rel"
      linked=$((linked + 1))
    elif [ "$size" -lt "$SIZE_LIMIT_BYTES" ]; then
      cp -p "$src/$rel" "$dst/$rel"
      copied=$((copied + 1))
      copied_bytes=$((copied_bytes + size))
    else
      ln -s "$src/$rel" "$dst/$rel"
      linked=$((linked + 1))
    fi
  done < <(find -P "$src" -mindepth 1 \( -type f -o -type l \) -printf '%s %y %P\0')
}

copy_tree "$DATA_SRC" "$DATA_DST" '^(cli-session\.json|ytdlp[^/]*)$' ""

allowed_file=""
if [ -n "$LIMIT" ]; then
  allowed_file=$(mktemp)
  trap 'rm -f "$allowed_file"' EXIT
  find -P "$LIB_SRC" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -printf '%f\n' | LC_ALL=C sort | head -n "$LIMIT" >"$allowed_file"
fi
copy_tree "$LIB_SRC" "$LIB_DST" "" "$allowed_file"

jq --arg dir "$LIB_DST" '.libraryDirectory = $dir' "$DATA_DST/settings.json" >"$DATA_DST/settings.json.new"
mv "$DATA_DST/settings.json.new" "$DATA_DST/settings.json"

songs=$(find -P "$LIB_DST" -mindepth 1 -maxdepth 1 -type d ! -name '.*' | wc -l)
echo "Scratch home:  $DEST"
echo "Toxen3 data:   $DATA_DST"
echo "Library:       $LIB_DST ($songs song folders)"
echo "Copied files:  $copied ($((copied_bytes / 1024)) KiB), symlinked: $linked"
echo "libraryDirectory in the copied settings.json: $(jq -r .libraryDirectory "$DATA_DST/settings.json")"
