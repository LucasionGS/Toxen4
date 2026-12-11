#!/bin/bash
# Synthesises a music-like test track for auto_storyboard_check.dart with ffmpeg: 126 BPM, a kick
# on every beat, a snare on 2 and 4, high hats on the off-beats, a bass note per bar and a pad. A
# quiet intro (16 bars, soft kick and pad), a loud part (24 bars), a quiet break (8 bars), a second
# loud part (24 bars) and a quiet outro (8 bars), 2:32 in all.
#
# Usage: tool/auto_storyboard_check/make_sample.sh [output.flac] [minutes]
#   minutes   Loop the track to this length, for timing the analysis.
#
# Writes only the output file (default build/auto_storyboard_check/sample.flac), plays nothing.
set -euo pipefail

OUT="${1:-build/auto_storyboard_check/sample.flac}"
MINUTES="${2:-}"
mkdir -p "$(dirname "$OUT")"

BEAT=0.476190476
BAR=1.904761905
LENGTH=152.381
# 1 inside the two loud parts, 0 elsewhere
LOUD="(between(t,30.476,76.190)+between(t,91.429,137.143))"
PHASE="mod(t,$BEAT)"

KICK="(0.12+0.68*$LOUD)*sin(2*PI*(50*$PHASE+3.333*(1-exp(-30*$PHASE))))*exp(-18*$PHASE)"
SNARE="0.3*$LOUD*(2*random(0)-1)*exp(-25*mod(t-$BEAT,2*$BEAT))*gte(t,$BEAT)"
HATS="(0.05+0.2*$LOUD)*(2*random(1)-1)*exp(-90*mod(t+$BEAT/2,$BEAT))"
NOTE="mod(floor(t/$BAR),4)"
FREQ="if(eq($NOTE,0),55,if(eq($NOTE,1),65.41,if(eq($NOTE,2),49,73.42)))"
BASS="0.3*$LOUD*sin(2*PI*$FREQ*t)*exp(-0.6*mod(t,$BAR))"
PAD="0.05*(sin(2*PI*220*t)+sin(2*PI*277.18*t)+sin(2*PI*329.63*t))"

GRAPH="aevalsrc=exprs='$KICK':s=44100:d=$LENGTH[k];"
GRAPH+="aevalsrc=exprs='$SNARE':s=44100:d=$LENGTH,bandpass=f=1800:w=1500[s];"
GRAPH+="aevalsrc=exprs='$HATS':s=44100:d=$LENGTH,highpass=f=6000[h];"
GRAPH+="aevalsrc=exprs='$BASS':s=44100:d=$LENGTH[b];"
GRAPH+="aevalsrc=exprs='$PAD':s=44100:d=$LENGTH[p];"
GRAPH+="[k][s][h][b][p]amix=inputs=5:normalize=0,volume=0.8,alimiter=limit=0.95"

if [[ -z "$MINUTES" ]]; then
  ffmpeg -nostdin -v error -y -filter_complex "$GRAPH" -ac 2 "$OUT"
else
  BASE="${OUT%.*}.base.flac"
  ffmpeg -nostdin -v error -y -filter_complex "$GRAPH" -ac 2 "$BASE"
  ffmpeg -nostdin -v error -y -stream_loop -1 -i "$BASE" -t "$((MINUTES * 60))" "$OUT"
  rm -f "$BASE"
fi
echo "Wrote $OUT"
