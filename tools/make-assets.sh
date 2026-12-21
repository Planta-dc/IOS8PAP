#!/usr/bin/env bash
# Regenerates the bundled PNG/JPEG assets from the artwork masters in tools/art/.
#
# The masters are large working files and are intentionally not tracked by git.
# Drop replacements with these names into tools/art/ and re-run this script:
#   tools/art/icon-master.png    1024x1024 or larger, full-bleed square, dark background
#   tools/art/sample-trace.png   line art used as the built-in demo photo
#
# Theos copies the contents of Resources/ into the .app bundle, so the icons and
# launch images below end up at the bundle root where iOS expects them, and the
# demo photo ends up in TraceLock.app/Images/.

set -euo pipefail

cd "$(dirname "$0")/.."

ART=tools/art
RES=Resources
IMAGES=$RES/Images

if ! command -v convert >/dev/null 2>&1; then
  echo "error: ImageMagick 'convert' not found" >&2
  exit 1
fi

for f in icon-master.png sample-trace.png; do
  if [[ ! -f "$ART/$f" ]]; then
    echo "error: missing master $ART/$f" >&2
    exit 1
  fi
done

mkdir -p "$IMAGES"

BUILD_TMP=$(mktemp -d)
trap 'rm -rf "$BUILD_TMP"' EXIT

# --- Built-in demo photo ---------------------------------------------------
# Line art, so the very first launch of a lightbox app has something worth
# tracing. 1600px on the long edge is plenty for a 1:1 zoom on any iOS 8 screen.
convert "$ART/sample-trace.png" \
  -resize '1600x1600>' -strip -interlace Plane -quality 90 \
  "$IMAGES/demo.jpg"

# --- App icons ------------------------------------------------------------
# Base names are listed in CFBundleIconFiles; iOS picks the @2x/@3x variant.
# iOS 8 asks for 57/114 (3.5"), 60/120/180 (4", 4.7", 5.5"), 72/144, 76/152
# (iPad), 29/58 and 40/80 (Settings, Spotlight, notifications).
make_icon() {
  convert "$ART/icon-master.png" -resize "${2}x${2}" -strip "$RES/$1.png"
}

# iPhone
make_icon Icon-60          60
make_icon Icon-60@2x       120
make_icon Icon-60@3x       180
make_icon Icon             57
make_icon Icon@2x          114
make_icon Icon-Small       29
make_icon Icon-Small@2x    58
make_icon Icon-40          40
make_icon Icon-40@2x       80
# iPad
make_icon Icon-76          76
make_icon Icon-76@2x       152
make_icon Icon-72          72
make_icon Icon-72@2x       144
make_icon Icon-Small-50    50
make_icon Icon-Small-50@2x 100

# --- Launch images --------------------------------------------------------
# Without a launch image iOS 8 assumes a 320x480 screen and letterboxes the app,
# so these are load-bearing, not decoration.
#
# The icon artwork sits on a flat dark background, so scaling it down onto the
# same flat colour gives a seamless mark with no square edge.
ICON_BG='#121317'

make_launch() {
  local out=$1 w=$2 h=$3
  local mark=$(( (w < h ? w : h) * 30 / 100 ))

  convert -size "${w}x${h}" "xc:${ICON_BG}" \
    \( "$ART/icon-master.png" -resize "${mark}x${mark}" \) \
    -gravity center -composite -strip "$RES/$out.png"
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
rm -f "$IMAGES/coast.jpg" "$IMAGES/lake.jpg" "$IMAGES/city.jpg"

echo "assets regenerated:"
printf '  %s\n' "$RES"/Icon*.png "$RES"/Default*.png "$IMAGES"/*.jpg
