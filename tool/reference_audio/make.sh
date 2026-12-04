#!/usr/bin/env bash
# Generates the three reference files the spectrum check uses, so no music
# has to be committed. Output: 44.1 kHz stereo 16-bit WAV, 10 seconds each.
#
# Usage: tool/reference_audio/make.sh [out_dir]   (default build/reference_audio)
set -euo pipefail

out="${1:-build/reference_audio}"
mkdir -p "$out"

if ! command -v ffmpeg >/dev/null; then
  if [ -f /etc/arch-release ]; then echo "ffmpeg is missing: sudo pacman -S ffmpeg" >&2
  elif [ -f /etc/debian_version ]; then echo "ffmpeg is missing: sudo apt install ffmpeg" >&2
  else echo "ffmpeg is missing." >&2
  fi
  exit 1
fi

gen() {
  ffmpeg -loglevel error -y -f lavfi -i "$1" -t 10 -ar 44100 -ac 2 -c:a pcm_s16le "$out/$2"
  echo "$out/$2"
}

# Logarithmic sine sweep from 20 Hz to 20 kHz at -6 dBFS
gen "aevalsrc=0.5*sin(2*PI*20*10/log(1000)*(pow(1000\,t/10)-1)):s=44100:d=10" sweep.wav

# Three steady tones (110 Hz, 880 Hz, 5 kHz) over pink noise
gen "aevalsrc=0.2*sin(2*PI*110*t)+0.15*sin(2*PI*880*t)+0.08*sin(2*PI*5000*t):s=44100:d=10[t];anoisesrc=c=pink:a=0.08:s=44100:d=10:seed=7[n];[t][n]amix=inputs=2:normalize=0" tones.wav

# 120 BPM beat: a decaying 55 Hz kick on every beat and a noise hi-hat in between
gen "aevalsrc=0.7*sin(2*PI*55*mod(t\,0.5))*exp(-12*mod(t\,0.5))+0.25*(random(0)*2-1)*exp(-40*mod(t+0.25\,0.5)):s=44100:d=10" beat.wav
