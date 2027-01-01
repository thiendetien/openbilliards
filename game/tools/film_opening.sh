#!/bin/sh
# Copyright (c) 2026 Bida Sim fork authors.
#
# film_opening.sh — shoots the opening film for phones and tablets and packs it, assets/film/:
#   GODOT=<godot> FFMPEG=<ffmpeg> sh tools/film_opening.sh <folder for the raw film> [hall]
# (PACK_ONLY=1: the raw film there is still good)
# A window opens and the film is drawn in it, several times slower than it runs (film_opening.gd).
# Theora is what the engine plays without an add-on. It is cut into four bands, for four threads to
# unpack (intro.gd): one is too slow. What the black bars cover is left out.
# The engine packs it, not ffmpeg: the Theora of ffmpeg for Windows (2025) spoils the pictures, and
# says nothing. Afterwards this looks for spoilt ones.
set -e
cd "$(dirname "$0")/.."
DIR="$1"
RAW="$DIR/film.mkv"
[ -n "$PACK_ONLY" ] || "$GODOT" --path . --script res://tools/film_opening.gd -- shoot "$RAW" "${2:-studio}" "$FFMPEG" 0 21.5
band() {       # <which>
	B="$DIR/band$1"
	mkdir -p "$B" assets/film
	cp tools/film_pack/* "$B/"
	printf '[display]\nwindow/size/viewport_width=%d\nwindow/size/viewport_height=%d\n' $W $((H / 5)) > "$B/override.cfg"
	"$GODOT" --path "$B" --position 9000,0 --write-movie "$B/packed.ogv" --fixed-fps 60 -- "$FFMPEG" "$RAW" $W $H $((H / 10 + H / 5 * $1))
	"$FFMPEG" -v error -y -i "$B/packed.ogv" -map 0:v -map_metadata -1 -c copy "assets/film/$1.ogv"
	BAD=$("$FFMPEG" -v error -threads 1 -i "assets/film/$1.ogv" -f null - 2>&1 | wc -l)
	[ "$BAD" -eq 0 ] || echo "spoilt: $1 $BAD"
}
W=1920 H=1080        # shot at 2560 x 1440 and shrunk
for i in 0 1 2 3; do band $i & done
wait
