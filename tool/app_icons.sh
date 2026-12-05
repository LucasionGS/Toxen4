#!/bin/bash
# Regenerates every platform's app icon from tool/icons/toxen_logo.png, Toxen3's app icon (the biohazard skull):
# Android launcher and notification icons, iOS and macOS app icons (Linux packages use the macOS ones), the
# Windows .ico, and the web favicon and PWA icons.
#
# Android draws notification icons and themed launcher icons as a one-colour silhouette, so the script also cuts
# the skull out of the logo: grey pixels (low saturation) become the shape, and the dark biohazard sign, eyes and
# nose stay holes. Full-bleed icons put the logo on the dark theme background (primaryBg).
# Needs ImageMagick 7 (`magick`): `pacman -S imagemagick` on Arch, `apt install imagemagick` on Debian/Ubuntu.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOGO="$ROOT_DIR/tool/icons/toxen_logo.png"
RES="$ROOT_DIR/android/app/src/main/res"
BACKGROUND="#202124"

if ! command -v magick >/dev/null; then
  echo "ImageMagick 7 (magick) is missing. Install it with pacman -S imagemagick or apt install imagemagick." >&2
  exit 1
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

# White skull on transparent, trimmed to its edges
SILHOUETTE="$WORK_DIR/silhouette.png"
magick "$LOGO" -colorspace HSL -channel G -separate +channel -threshold 25% -negate \
  \( "$LOGO" -alpha extract -threshold 50% \) -compose multiply -composite \
  \( "$LOGO" -colorspace HSL -channel B -separate +channel -threshold 35% \) -compose multiply -composite \
  -morphology open disk:2 "$WORK_DIR/mask.png"
magick "$WORK_DIR/mask.png" -fill white -colorize 100 "$WORK_DIR/mask.png" -alpha off -compose copy-opacity \
  -composite -trim +repage "$SILHOUETTE"

# fit <source> <size> <percent> <out>: the source centred on a transparent square, filling percent of it
fit() {
  local inner=$(($2 * $3 / 100))
  magick "$1" -trim +repage -resize "${inner}x${inner}" -background none -gravity center \
    -extent "${2}x${2}" -strip "$4"
}

# filled <size> <percent> <out>: the logo on the theme background, with no transparency
filled() {
  local inner=$(($1 * $2 / 100))
  magick "$LOGO" -trim +repage -resize "${inner}x${inner}" -background "$BACKGROUND" -gravity center \
    -extent "${1}x${1}" -alpha remove -alpha off -strip "$3"
}

# Android, per density: launcher icons are 48 dp, adaptive layers 108 dp and notification icons 24 dp
for entry in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
  density="${entry%%:*}"
  scale="${entry##*:}"
  px() { awk -v dp="$1" -v s="$scale" 'BEGIN { printf "%d", dp * s }'; }
  mkdir -p "$RES/mipmap-$density" "$RES/drawable-$density"
  fit "$LOGO" "$(px 48)" 92 "$RES/mipmap-$density/ic_launcher.png"
  # Masks show the middle 72 dp of the 108 dp layer; the logo fills it, its ragged edge just inside a round mask
  fit "$LOGO" "$(px 108)" 68 "$RES/mipmap-$density/ic_launcher_foreground.png"
  fit "$SILHOUETTE" "$(px 108)" 50 "$RES/mipmap-$density/ic_launcher_monochrome.png"
  fit "$SILHOUETTE" "$(px 24)" 88 "$RES/drawable-$density/ic_notification.png"
done

# iOS: sizes come from the file names (Icon-App-20x20@3x.png is 60 px). iOS rounds the corners itself
for file in "$ROOT_DIR"/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-*.png; do
  name="$(basename "$file" .png)"
  points="${name#Icon-App-}"
  points="${points%%x*}"
  scale="${name##*@}"
  scale="${scale%x}"
  filled "$(awk -v p="$points" -v s="$scale" 'BEGIN { printf "%d", p * s + 0.5 }')" 88 "$file"
done

# macOS (and the Linux packages): the round logo needs no plate, inside macOS's ~80 % icon grid
for size in 16 32 64 128 256 512 1024; do
  fit "$LOGO" "$size" 82 "$ROOT_DIR/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$size.png"
done

# Windows
magick "$LOGO" -trim +repage -background none -define icon:auto-resize=256,128,64,48,32,24,16 \
  "$ROOT_DIR/windows/runner/resources/app_icon.ico"

# Web: "any" icons keep the transparent logo; maskable ones keep it inside the middle 80 % safe circle
mkdir -p "$ROOT_DIR/web/icons"
fit "$LOGO" 192 94 "$ROOT_DIR/web/icons/Icon-192.png"
fit "$LOGO" 512 94 "$ROOT_DIR/web/icons/Icon-512.png"
filled 192 76 "$ROOT_DIR/web/icons/Icon-maskable-192.png"
filled 512 76 "$ROOT_DIR/web/icons/Icon-maskable-512.png"
filled 180 88 "$ROOT_DIR/web/icons/apple-touch-icon.png"
fit "$LOGO" 32 100 "$ROOT_DIR/web/favicon.png"

echo "App icons written."
