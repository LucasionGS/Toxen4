#!/bin/bash
# Regenerates the web app's favicon and PWA icons in web/ from assets/images/skull_max.png.
# "any" icons keep the transparent skull. Maskable icons and the Apple touch icon put it on the dark theme
# background (primaryBg), inside the middle 60 % so every mask shape (circle, squircle) keeps it whole.
# Needs ImageMagick 7 (`magick`): `pacman -S imagemagick` on Arch, `apt install imagemagick` on Debian/Ubuntu.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE="$ROOT_DIR/assets/images/skull_max.png"
WEB_DIR="$ROOT_DIR/web"
BACKGROUND="#202124"

if ! command -v magick >/dev/null; then
  echo "ImageMagick 7 (magick) is missing. Install it with pacman -S imagemagick or apt install imagemagick." >&2
  exit 1
fi

# Transparent icon, the skull filling all but a thin margin
any_icon() {
  local size=$1 out=$2
  local inner=$((size * 94 / 100))
  magick "$SOURCE" -trim +repage -resize "${inner}x${inner}" -background none -gravity center \
    -extent "${size}x${size}" -strip "$out"
}

# Full-bleed icon on the theme background, the skull inside the maskable safe zone
filled_icon() {
  local size=$1 out=$2 percent=$3
  local inner=$((size * percent / 100))
  magick "$SOURCE" -trim +repage -resize "${inner}x${inner}" -background "$BACKGROUND" -gravity center \
    -extent "${size}x${size}" -alpha remove -alpha off -strip "$out"
}

mkdir -p "$WEB_DIR/icons"
any_icon 192 "$WEB_DIR/icons/Icon-192.png"
any_icon 512 "$WEB_DIR/icons/Icon-512.png"
filled_icon 192 "$WEB_DIR/icons/Icon-maskable-192.png" 60
filled_icon 512 "$WEB_DIR/icons/Icon-maskable-512.png" 60
# iOS fills transparency with black and rounds the corners itself
filled_icon 180 "$WEB_DIR/icons/apple-touch-icon.png" 80
any_icon 32 "$WEB_DIR/favicon.png"
echo "Icons written to $WEB_DIR"
