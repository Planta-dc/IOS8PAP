#!/usr/bin/env bash
# Draws every bundled image from primitives with ImageMagick: the 15 app icons and
# the 9 launch images.
#
# No artwork masters, no photography, no generated images: each file below is the
# output of a `convert` command in this script, so re-running it is reproducible and
# every pixel in the bundle can be traced back to a line of code here.
#
# Theos copies the contents of Resources/ into the .app bundle, so the icons and
# launch images end up at the bundle root, which is where iOS looks for them.

set -euo pipefail

cd "$(dirname "$0")/.."

RES=Resources
BG='#121317'          # app background, same value the UI uses
INK='#E9EAEE'         # the mark
FILL='#24262D'        # the lightbox plate

if ! command -v convert >/dev/null 2>&1; then
  echo "error: ImageMagick 'convert' not found" >&2
  exit 1
fi

BUILD_TMP=$(mktemp -d)
trap 'rm -rf "$BUILD_TMP"' EXIT

# --- The mark, drawn once at 1024x1024 -------------------------------------
# A lightbox: rounded plate, a frame around it, one diagonal line being traced
# across the plate, and a dot where the line starts.
convert -size 1024x1024 "xc:${BG}" \
  -fill "$FILL" -stroke none \
  -draw "roundrectangle 232,232 792,792 72,72" \
  -fill none -stroke "$INK" -strokewidth 26 \
  -draw "roundrectangle 152,152 872,872 96,96" \
  -stroke "$INK" -strokewidth 30 \
  -draw "line 352,672 672,352" \
  -fill "$INK" -stroke none \
  -draw "circle 352,672 352,700" \
  "$BUILD_TMP/icon-master.png"

# --- App icons ------------------------------------------------------------
# Base names are listed in CFBundleIconFiles; iOS picks the @2x/@3x variant.
# iOS 8 asks for 57/114 (3.5"), 60/120/180 (4", 4.7", 5.5"), 72/144, 76/152
# (iPad), 29/58 and 40/80 (Settings, Spotlight, notifications).
make_icon() {
  convert "$BUILD_TMP/icon-master.png" -resize "${2}x${2}" -strip "$RES/$1.png"
}

# iPhone
make_icon Icon               57
make_icon Icon@2x            114
make_icon Icon-60            60
make_icon Icon-60@2x         120
make_icon Icon-60@3x         180
# Shared
make_icon Icon-Small         29
make_icon Icon-Small@2x      58
make_icon Icon-40            40
make_icon Icon-40@2x         80
# iPad
make_icon Icon-76            76
make_icon Icon-76@2x         152
make_icon Icon-72            72
make_icon Icon-72@2x         144
make_icon Icon-Small-50      50
make_icon Icon-Small-50@2x   100

# --- Launch images --------------------------------------------------------
# Without a launch image iOS 8 assumes a 320x480 screen and letterboxes the app,
# so one file per screen size is load-bearing, not decoration.
#
# They are deliberately flat colour: no mark, nothing to look at. Each is a couple
# of hundred bytes, and the app's first frame is the same dark background, so the
# launch is invisible.
make_launch() {
  local out=$1 w=$2 h=$3
  convert -size "${w}x${h}" "xc:${BG}" -strip "$RES/$out.png"
}

make_launch Default              320    480
make_launch Default@2x           640    960
make_launch Default-568h@2x      640    1136
make_launch Default-667h@2x      750    1334
make_launch Default-736h@3x      1242   2208
make_launch Default-Portrait     768    1024
make_launch Default-Portrait@2x  1536   2048
make_launch Default-Landscape    1024   768
make_launch Default-Landscape@2x 2048   1536

# Stale assets from earlier versions of this project.
rm -f "$RES/Images/demo.jpg" "$RES"/Images/coast.jpg "$RES"/Images/lake.jpg \
      "$RES"/Images/city.jpg
rmdir "$RES/Images" 2>/dev/null || true

echo "assets regenerated:"
printf '  %s\n' "$RES"/Icon*.png "$RES"/Default*.png
