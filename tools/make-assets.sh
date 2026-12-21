#!/usr/bin/env bash
# Regenerates the bundled PNG/JPEG assets from the artwork masters in tools/art/.
#
# The masters are large working files and are intentionally not tracked by git.
# Drop replacements with these names into tools/art/ and re-run this script:
#   tools/art/icon-master.png    1024x1024 or larger, full-bleed square
#   tools/art/sample-coast.png   landscape photo
#   tools/art/sample-lake.png    landscape photo
#   tools/art/sample-city.png    landscape photo
#
# Theos copies the contents of Resources/ into the .app bundle, so the icons and
# launch images below end up at the bundle root where iOS expects them, and the
# photos end up in App.app/Images/.

set -euo pipefail

cd "$(dirname "$0")/.."

ART=tools/art
RES=Resources
IMAGES=$RES/Images

if ! command -v convert >/dev/null 2>&1; then
  echo "error: ImageMagick 'convert' not found" >&2
  exit 1
fi

for f in icon-master.png sample-coast.png sample-lake.png sample-city.png; do
  if [[ ! -f "$ART/$f" ]]; then
    echo "error: missing master $ART/$f" >&2
    exit 1
  fi
done

mkdir -p "$IMAGES"

BUILD_TMP=$(mktemp -d)
trap 'rm -rf "$BUILD_TMP"' EXIT

# --- Gallery photos -------------------------------------------------------
# 1600x900 is a good match for a 4-inch retina screen scaled up to 1:1 zoom.
for name in coast lake city; do
  convert "$ART/sample-$name.png" \
    -resize '1600x900^' -gravity center -extent 1600x900 \
    -strip -interlace Plane -quality 85 \
    "$IMAGES/$name.jpg"
done

# --- App icons ------------------------------------------------------------
# Base names are listed in CFBundleIconFiles; iOS picks the @2x/@3x variant.
make_icon() {
  convert "$ART/icon-master.png" -resize "${2}x${2}" -strip "$RES/$1.png"
}

# iPhone
make_icon Icon-60        60
make_icon Icon-60@2x     120
make_icon Icon-60@3x     180
make_icon Icon           57
make_icon Icon@2x        114
make_icon Icon-Small     29
make_icon Icon-Small@2x  58
make_icon Icon-40        40
make_icon Icon-40@2x     80
# iPad
make_icon Icon-76        76
make_icon Icon-76@2x     152
make_icon Icon-72        72
make_icon Icon-72@2x     144
make_icon Icon-Small-50  50
make_icon Icon-Small-50@2x 100

# --- Launch images --------------------------------------------------------
# Without a launch image iOS 8 assumes a 320x480 screen and letterboxes the app,
# so these are load-bearing, not decoration.
#
# The glyph is drawn rather than cut out of icon-master.png so that it sits on
# the gradient with clean edges and no square seam. The gradient endpoints match
# the icon artwork's own top-left and bottom-left colors.
LAUNCH_TOP='#061731'
LAUNCH_BOTTOM='#00B099'

# draw_glyph <size-px> <output-path>: transparent PNG with the white photo glyph
draw_glyph() {
  local g=$1 out=$2
  local sw=$(( g * 6 / 100 ))
  local fx1=$(( g * 10 / 100 )) fy1=$(( g * 22 / 100 ))
  local fx2=$(( g * 90 / 100 )) fy2=$(( g * 78 / 100 ))
  local t1x=$(( g * 24 / 100 )) t1y=$(( g * 70 / 100 ))
  local t2x=$(( g * 44 / 100 )) t2y=$(( g * 44 / 100 ))
  local t3x=$(( g * 64 / 100 )) t3y=$(( g * 70 / 100 ))
  local cx=$(( g * 70 / 100 ))  cy=$(( g * 36 / 100 ))
  local cr=$(( g * 7 / 100 ))

  convert -size "${g}x${g}" xc:none \
    -fill none -stroke white -strokewidth "$sw" \
    -draw "rectangle ${fx1},${fy1} ${fx2},${fy2}" \
    -stroke none -fill white \
    -draw "polygon ${t1x},${t1y} ${t2x},${t2y} ${t3x},${t3y}" \
    -draw "circle ${cx},${cy} ${cx},$(( cy - cr ))" \
    "$out"
}

make_launch() {
  local out=$1 w=$2 h=$3
  local glyph=$(( (w < h ? w : h) / 4 ))

  draw_glyph "$glyph" "$BUILD_TMP/glyph.png"
  convert -size "${w}x${h}" "gradient:${LAUNCH_TOP}-${LAUNCH_BOTTOM}" \
    "$BUILD_TMP/glyph.png" -gravity center -composite \
    -strip -define png:compression-level=9 "$RES/$out.png"
}

make_launch Default              320   480
make_launch Default@2x           640   960
make_launch Default-568h@2x      640   1136
make_launch Default-667h@2x      750   1334
make_launch Default-736h@3x      1242  2208
make_launch Default-Portrait     768   1024
make_launch Default-Portrait@2x  1536  2048
make_launch Default-Landscape    1024  768
make_launch Default-Landscape@2x 2048  1536

echo "assets regenerated:"
printf '  %s\n' "$RES"/Icon*.png "$RES"/Default*.png "$IMAGES"/*.jpg
