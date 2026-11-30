#!/bin/bash
# Renders "A Day with Clawd" (ClaudeBar's promo video) from the real widgets. Needs ffmpeg + python3.
#   video/make-video.sh            → docs/video/day-with-clawd.mp4 (16:9), …-4x5.mp4 (LinkedIn), …-preview.gif
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/video docs/video
cp video/DayWithClawd.swift build/video/main.swift
SOURCES=$(find Sources -name '*.swift' ! -path 'Sources/Core/main.swift' | sort)
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos12.0" \
  -framework AppKit -framework CoreAudio -framework AudioToolbox -framework IOKit -framework CoreWLAN -framework EventKit -framework SwiftUI \
  $SOURCES build/video/main.swift -o build/video/render
python3 video/music.py build/video/soundtrack.wav
build/video/render --width 1920 --height 1080 --out build/video/wide.mp4
build/video/render --width 1080 --height 1350 --out build/video/tall.mp4
for v in wide tall; do
  ffmpeg -loglevel error -y -i build/video/$v.mp4 -i build/video/soundtrack.wav -c:v copy \
    -af "loudnorm=I=-15:TP=-1.5:LRA=11" -c:a aac -b:a 160k -ar 44100 -shortest build/video/$v-final.mp4
done
cp build/video/wide-final.mp4 docs/video/day-with-clawd.mp4
cp build/video/tall-final.mp4 docs/video/day-with-clawd-4x5.mp4
# lightweight README preview: the first 12 seconds as a GIF
ffmpeg -loglevel error -y -t 12 -i build/video/wide.mp4 -vf "fps=15,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=160:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=3:diff_mode=rectangle" docs/video/day-with-clawd-preview.gif
ls -la docs/video
