#!/usr/bin/env bash
# Draws docs/preview.png, the interface schematic used in the README.
#
# Like tools/make-assets.sh this is plain ImageMagick drawing: rectangles, circles,
# lines, bézier curves and text. No photography, no generated imagery — every shape
# is a command below, so the picture can be edited and regenerated instead of
# replaced.
#
#   ./tools/make-preview.sh        # writes docs/preview.png

set -euo pipefail

cd "$(dirname "$0")/.."

OUT=docs/preview.png
BG='#121317'          # app background
PLATE='#1B1D22'       # photo area
EDGE='#33363F'        # hairlines
INK='#E9EAEE'         # primary mark / text
DIM='#8E929B'         # secondary text
BTN='#22252B'         # toolbar button
ACCENT='#7FB3D5'      # slider fill

if ! command -v convert >/dev/null 2>&1; then
  echo "error: ImageMagick 'convert' not found" >&2
  exit 1
fi

mkdir -p docs

FONT=DejaVu-Sans

# Canvas 1200x1720, "page" background, then the app panel.
CMD=(convert -size 1200x1720 "xc:#E8E9ED")

# --- panel ------------------------------------------------------------------
CMD+=(-fill "$BG" -stroke none -draw "roundrectangle 130,120 1070,1600 48,48")

# --- photo area + the line drawing inside it --------------------------------
CMD+=(-fill "$PLATE" -stroke none -draw "roundrectangle 190,190 1010,1090 14,14")
CMD+=(-fill none -stroke "$EDGE" -strokewidth 2 \
      -draw "roundrectangle 190,190 1010,1090 14,14")

# A line drawing of a portrait: the kind of photo people actually trace. Head,
# shoulders, eyes, nose, mouth — all curves, nothing imported.
CMD+=(-stroke "$INK" -strokewidth 7 -fill none \
      -draw "ellipse 600,600 158,205 0,360" \
      -draw "bezier 442,620 452,430 540,372 600,370" \
      -draw "bezier 600,370 660,372 748,430 758,620" \
      -draw "bezier 420,1090 440,960 500,905 600,902" \
      -draw "bezier 780,1090 760,960 700,905 600,902" \
      -draw "line 300,1088 900,1088")
CMD+=(-stroke "$INK" -strokewidth 6 -fill none \
      -draw "bezier 512,556 530,540 556,540 574,554" \
      -draw "bezier 626,554 644,540 670,540 688,556" \
      -draw "bezier 600,596 592,650 588,672 604,678" \
      -draw "bezier 548,730 578,752 622,752 652,730")
CMD+=(-fill "$INK" -stroke none \
      -draw "circle 543,586 543,598" -draw "circle 657,586 657,598")

# --- toolbar: eight buttons -------------------------------------------------
# y=1180 is the button row. Glyphs are built from the same primitives.
button() {   # cx
  CMD+=(-fill "$BTN" -stroke none \
        -draw "roundrectangle $(( $1 - 44 )),1136 $(( $1 + 44 )),1224 20,20")
}

glyph_folder()  { CMD+=(-fill none -stroke "$INK" -strokewidth 5 \
                        -draw "roundrectangle $(( $1 - 22 )),1166 $(( $1 + 22 )),1200 4,4" \
                        -draw "polyline $(( $1 - 22 )),1166 $(( $1 - 12 )),1156 $(( $1 + 2 )),1156"); }
glyph_rotate()  { CMD+=(-fill none -stroke "$INK" -strokewidth 5 \
                        -draw "ellipse $1,1180 20,20 30,330" \
                        -draw "polyline $(( $1 + 14 )),1164 $(( $1 + 22 )),1180 $(( $1 + 6 )),1184"); }
glyph_flip_h()  { CMD+=(-fill none -stroke "$INK" -strokewidth 5 \
                        -draw "line $1,1160 $1,1200" \
                        -draw "polygon $(( $1 - 26 )),1180 $(( $1 - 6 )),1166 $(( $1 - 6 )),1194" \
                        -draw "polygon $(( $1 + 26 )),1180 $(( $1 + 6 )),1166 $(( $1 + 6 )),1194"); }
glyph_flip_v()  { CMD+=(-fill none -stroke "$INK" -strokewidth 5 \
                        -draw "line $(( $1 - 20 )),1180 $(( $1 + 20 )),1180" \
                        -draw "polygon $1,1156 $(( $1 - 12 )),1176 $(( $1 + 12 )),1176" \
                        -draw "polygon $1,1204 $(( $1 - 12 )),1184 $(( $1 + 12 )),1184"); }
glyph_reset()   { CMD+=(-fill none -stroke "$INK" -strokewidth 5 \
                        -draw "ellipse $1,1180 20,20 40,320" \
                        -draw "polyline $(( $1 - 18 )),1162 $(( $1 - 6 )),1160 $(( $1 - 3 )),1172"); }
glyph_help()    { CMD+=(-fill none -stroke "$INK" -strokewidth 5 \
                        -draw "circle $1,1180 $1,1156"); }
glyph_lock()    { CMD+=(-fill none -stroke "$INK" -strokewidth 5 \
                        -draw "roundrectangle $(( $1 - 18 )),1176 $(( $1 + 18 )),1204 5,5" \
                        -draw "ellipse $1,1176 12,14 180,360"); }
glyph_sun()     { CMD+=(-fill none -stroke "$INK" -strokewidth 5 \
                        -draw "circle $1,1180 $1,1164" \
                        -draw "line $1,1150 $1,1156" -draw "line $1,1204 $1,1210" \
                        -draw "line $(( $1 - 30 )),1180 $(( $1 - 24 )),1180" \
                        -draw "line $(( $1 + 24 )),1180 $(( $1 + 30 )),1180"); }

X0=232
STEP=105
button $X0;            glyph_folder $X0
button $((X0+STEP));   glyph_rotate $((X0+STEP))
button $((X0+2*STEP)); glyph_flip_h $((X0+2*STEP))
button $((X0+3*STEP)); glyph_flip_v $((X0+3*STEP))
button $((X0+4*STEP)); glyph_reset  $((X0+4*STEP))
button $((X0+5*STEP)); glyph_help   $((X0+5*STEP))
button $((X0+6*STEP)); glyph_lock   $((X0+6*STEP))
button $((X0+7*STEP)); glyph_sun    $((X0+7*STEP))

# The help glyph is a question mark: text on top of the circle drawn above.
CMD+=(-font "$FONT" -pointsize 30 -fill "$INK" -stroke none \
      -gravity NorthWest -annotate +$(( X0 + 5*STEP - 8 ))+1159 "?")

# --- sliders ----------------------------------------------------------------
slider() {   # y, label, fraction (0-100)
  local y=$1 label=$2 pct=$3
  local left=430 right=1000
  local knob=$(( left + (right - left) * pct / 100 ))

  CMD+=(-font "$FONT" -pointsize 24 -fill "$DIM" -stroke none \
        -annotate +190+$(( y + 9 )) "$label")
  CMD+=(-fill none -stroke "$EDGE" -strokewidth 6 \
        -draw "line $left,$y $right,$y")
  CMD+=(-fill none -stroke "$ACCENT" -strokewidth 6 \
        -draw "line $left,$y $knob,$y")
  CMD+=(-fill "$ACCENT" -stroke none -draw "circle $knob,$y $knob,$(( y - 13 ))")
}

slider 1300 BRIGHTNESS 88
slider 1390 CONTRAST   50
slider 1480 OPACITY    72

"${CMD[@]}" -strip "$OUT"

echo "wrote $OUT"
identify "$OUT"
