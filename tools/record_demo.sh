#!/usr/bin/env bash
# Enregistre la démo automatique (joueur scripté, chapitre 1) en vidéo + GIF + planche.
# Usage : GODOT=/chemin/godot tools/record_demo.sh [dossier_sortie] [images]
# Sans écran : préfixer par xvfb-run ; sans GPU : Vulkan logiciel (mesa lavapipe).
set -euo pipefail
OUT="${1:-export/demo}"
FRAMES="${2:-900}"
GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$OUT"
"$GODOT" --path "$ROOT" --resolution 1280x720 --write-movie "$OUT/demo.avi" --fixed-fps 30 \
  --quit-after "$FRAMES" -- --autoplay --speed=32
ffmpeg -loglevel error -y -i "$OUT/demo.avi" -c:v libx264 -pix_fmt yuv420p -crf 26 -preset slow \
  -movflags +faststart "$OUT/demo.mp4"
ffmpeg -loglevel error -y -i "$OUT/demo.avi" -vf \
  "fps=8,scale=560:-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=96[p];[s1][p]paletteuse=dither=bayer:bayer_scale=4" \
  "$OUT/demo.gif"
N=$((FRAMES - 1))
ffmpeg -loglevel error -y -i "$OUT/demo.mp4" -vf \
  "select='eq(n\,$((N/10)))+eq(n\,$((N*4/10)))+eq(n\,$((N*7/10)))+eq(n\,$N)',scale=640:-1,tile=2x2" \
  -frames:v 1 -fps_mode vfr "$OUT/planche.png"
rm -f "$OUT/demo.avi"
ls -la "$OUT"
