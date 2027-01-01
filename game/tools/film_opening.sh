#!/bin/sh
# Copyright (c) 2026 Bida Sim fork authors.
#
# film_opening.sh — shoots the opening film and packs it, assets/film/:
#   GODOT=<godot> FFMPEG=<ffmpeg> sh tools/film_opening.sh <folder for the raw film> [hall]
# (PACK_ONLY=1: the raw film there is still good)
# A window opens and the film is drawn in it, several times slower than it runs (film_opening.gd).
# Theora is what the engine plays without an add-on. 1080 lines, 60 a second: 1440 would take the
# processor half as long again. What lies under the black bars is painted black, so it costs nothing.
# The engine packs it, not ffmpeg: the Theora of ffmpeg for Windows (2025) spoils the pictures, and
# says nothing. Afterwards this looks for spoilt ones.
set -e
cd "$(dirname "$0")/.."
RAW="$1/film.mkv"
[ -n "$PACK_ONLY" ] || "$GODOT" --path . --script res://tools/film_opening.gd -- shoot "$RAW" "${2:-studio}" "$FFMPEG" 0 21.5
mkdir -p assets/film
# for computers, and a smaller one for phones and tablets: a fifth less for the processor to do
for it in "opening 1920 1080" "opening_small 1600 900"; do
	set -- "$1" $it
	printf '[display]\nwindow/size/viewport_width=%s\nwindow/size/viewport_height=%s\n' "$3" "$4" > tools/film_pack/override.cfg
	"$GODOT" --path tools/film_pack --position 9000,0 --write-movie "$1/packed.ogv" --fixed-fps 60 -- "$FFMPEG" "$RAW"
	rm tools/film_pack/override.cfg
	"$FFMPEG" -v error -y -i "$1/packed.ogv" -map 0:v -map_metadata -1 -c copy "assets/film/$2.ogv"
	BAD=$("$FFMPEG" -v error -threads 1 -i "assets/film/$2.ogv" -f null - 2>&1 | wc -l)
	[ "$BAD" -eq 0 ] || { echo "spoilt: $2 $BAD"; exit 1; }
done
