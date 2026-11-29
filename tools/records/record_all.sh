#!/bin/sh
# Records every foe family from both views and writes mp4s and stance metrics.
#   tools/records/record_all.sh <godot> <out dir>
GODOT="$1"
OUT="$2"
mkdir -p "$OUT"
for kind in ${KINDS:-husk spearman ghoul brute}; do
  for view in side game; do
    rm -rf "$OUT/frames_${kind}_${view}"
    mkdir -p "$OUT/frames_${kind}_${view}"
    KIND=$kind VIEW=$view METRICS="$OUT/${kind}.json" xvfb-run -a "$GODOT" --rendering-driver opengl3 \
      --resolution 640x360 --path . --fixed-fps 30 --write-movie "$OUT/frames_${kind}_${view}/f.png" \
      --script res://tools/records/record_foes.gd > "$OUT/log_${kind}_${view}.txt" 2>&1
    ffmpeg -loglevel error -y -framerate 30 -i "$OUT/frames_${kind}_${view}/f%08d.png" \
      -pix_fmt yuv420p -vf "scale=640:-2" "$OUT/${kind}_${view}.mp4"
    grep "^RECORD" "$OUT/log_${kind}_${view}.txt" | head -1
  done
done
