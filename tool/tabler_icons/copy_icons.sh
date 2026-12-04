#!/usr/bin/env bash
# Copies the Tabler icons listed in tool/tabler_icons/icons.txt (one outline
# icon name per line, `#` comments allowed) into assets/icons/tabler/, with
# Tabler's MIT licence.
#
#   tool/tabler_icons/copy_icons.sh [ICONS_DIR]
#
# ICONS_DIR is the `icons/outline` folder of the `@tabler/icons` package.
# Defaults to ../Toxen3/node_modules/@tabler/icons/icons/outline (version 3.46,
# the set Toxen3 uses). Reads only; writes only below assets/icons/tabler/.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
SRC=${1:-"$ROOT/../Toxen3/node_modules/@tabler/icons/icons/outline"}
DEST="$ROOT/assets/icons/tabler"
LIST="$ROOT/tool/tabler_icons/icons.txt"

if [ ! -d "$SRC" ]; then
  echo "Icon folder not found: $SRC" >&2
  echo "Pass the icons/outline folder of @tabler/icons as the first argument." >&2
  exit 1
fi

mkdir -p "$DEST"
find "$DEST" -maxdepth 1 -name '*.svg' -delete

count=0
while IFS= read -r line; do
  name=${line%%#*}
  name=$(echo "$name" | tr -d '[:space:]')
  [ -z "$name" ] && continue
  if [ ! -f "$SRC/$name.svg" ]; then
    echo "Unknown Tabler icon: $name" >&2
    exit 1
  fi
  cp "$SRC/$name.svg" "$DEST/$name.svg"
  count=$((count + 1))
done < "$LIST"

PKG=$(dirname "$(dirname "$SRC")")
if [ ! -f "$PKG/LICENSE" ]; then
  echo "Tabler LICENSE not found next to the icons: $PKG/LICENSE" >&2
  exit 1
fi
cp "$PKG/LICENSE" "$DEST/LICENSE"
echo "Copied $count icons to ${DEST#"$ROOT"/}"
