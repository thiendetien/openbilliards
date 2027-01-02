#!/bin/sh
# Copyright (c) 2026 Bida Sim fork authors.
#
# film_music.sh — the sound of the opening film, assets/music/opening.ogg:
#   sh tools/film_music.sh <the whole song>
# The song up to 14 s and its last bars from 19.5 s, when the 9 has dropped; a whoosh, loudest at
# 13.9 s, as the camera stops in front of the 9; and in the silence a rumble that swells and is cut
# off as the ball drops. A tablet cannot play a rumble that low, so its overtones are added.
# Whoosh and rumble: tools/sfx_src/CREDITS.md. The game plays all this at -4 dB (intro.gd).
set -e
cd "$(dirname "$0")/.."
ffmpeg -v error -y -i "$1" -i tools/sfx_src/deep-whoosh-6.mp3 -i tools/sfx_src/low-rumble.mp3 -filter_complex "
[0]aresample=44100,asplit=5[a][b][c][d][e];
[a]atrim=0.045:14.045,asetpts=PTS-STARTPTS,afade=t=in:d=0.005,afade=t=out:st=13.99:d=0.01[x];
[b]atrim=26.045:27.5,asetpts=PTS-STARTPTS,afade=t=in:d=0.004,volume=2dB,afade=t=out:st=0.15:d=1.25:curve=qsin,adelay=14000:all=1[y];
[c]atrim=28.045:30.045,asetpts=PTS-STARTPTS,afade=t=in:d=0.003,afade=t=out:st=1.985:d=0.015,volume=3.5dB,adelay=19500:all=1[z];
[d]atrim=40.095:41.95,asetpts=PTS-STARTPTS,afade=t=out:st=0.9:d=0.9,volume=1dB,adelay=19500:all=1[w];
[e]atrim=40.095:41.95,asetpts=PTS-STARTPTS,afade=t=in:d=0.003,afade=t=out:st=1.2:d=0.65,volume=4dB,adelay=21500:all=1[v];
[1]aresample=44100,aformat=channel_layouts=stereo,afade=t=in:d=0.05,volume=-1dB,adelay=13050:all=1[whoosh];
[2]aresample=44100,aformat=channel_layouts=stereo,atrim=1:6.55,asetpts=PTS-STARTPTS,asplit[low][over];
[over]volume=14dB,asoftclip=type=tanh,highpass=f=150,highpass=f=150,lowpass=f=600,volume=8dB[high];
[low][high]amix=inputs=2:normalize=0,afade=t=in:d=1.6:curve=qsin,volume='pow(10,(-5+6*t/5.5)/20)':eval=frame,afade=t=out:st=5.5:d=0.05,adelay=14000:all=1[rumble];
[x][y][z][w][v][whoosh][rumble]amix=inputs=7:normalize=0:duration=longest,alimiter=limit=0.94:level=disabled:latency=1,apad=whole_dur=23.6,atrim=0:23.6[o]" \
	-map "[o]" -map_metadata -1 -c:a libvorbis -q:a 6 assets/music/opening.ogg
