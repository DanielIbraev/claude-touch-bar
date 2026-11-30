#!/bin/bash
# Regenerates every README image/GIF from the code (demo data, no Touch Bar needed). Requires ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/.."
BIN=build/ClaudeBar.app/Contents/MacOS/ClaudeBar
[ -x "$BIN" ] || ./build.sh --native
OUT=docs/img; TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
"$BIN" --render-preview "$OUT"
"$BIN" --render-preview "$OUT" --config docs/showcase.json --at 2
gif() { # page seconds fps crop out [config]
  rm -rf "$TMP/f" && mkdir -p "$TMP/f"
  "$BIN" --render-frames "$TMP/f" --page "$1" --seconds "$2" --fps "$3" ${6:+--config "$6"} >/dev/null
  ffmpeg -loglevel error -y -framerate "$3" -i "$TMP/f/frame_%04d.png" \
    -vf "crop=$4:60:0:0,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
    -loop 0 "$OUT/$5"
}
gif main 9 15 2008 claudebar.gif
gif gallery-media 4 20 1300 music.gif docs/showcase.json
echo "Assets written to $OUT"
