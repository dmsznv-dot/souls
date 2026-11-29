#!/bin/sh
# Records the same 30 fps route from both cameras, with stance measurements.
# Usage: [KINDS="husk spearman ghoul brute"] [PROJECT_PATH=/path/to/project] \
#        tools/records/record_all.sh <godot> <out dir>
set -eu

if [ "$#" -ne 2 ]; then
  echo "Usage: $0 <godot> <out dir>" >&2
  exit 2
fi

godot="$1"
mkdir -p "$2"
out=$(cd "$2" && pwd)
project=${PROJECT_PATH:-$(cd "$(dirname "$0")/../.." && pwd)}

if [ "$(uname -s)" = Linux ] && [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
  set -- xvfb-run -a "$godot"
else
  set -- "$godot"
fi

for kind in ${KINDS:-husk spearman ghoul brute}; do
  for view in side game; do
    name="${kind}_${view}"
    scratch=$(mktemp -d "$out/record-${name}.XXXXXX")
    KIND=$kind VIEW=$view METRICS="$out/$name.json" "$@" \
      --rendering-driver opengl3 --resolution 640x360 --fixed-fps 30 --disable-vsync \
      --path "$project" --write-movie "$scratch/route.avi" --log-file "$scratch/godot.log" \
      --script res://tools/records/record_foes.gd > "$out/$name.log" 2>&1
    if grep -Eq 'SCRIPT ERROR|NaN|not finite' "$out/$name.log" || ! grep '^RECORD ' "$out/$name.log"; then
      cat "$out/$name.log" >&2
      exit 1
    fi
    ffmpeg -hide_banner -loglevel error -y -i "$scratch/route.avi" \
      -an -pix_fmt yuv420p -vf 'scale=640:-2' "$out/$name.mp4"
    if [ "$view" = game ]; then
      cp "$out/$name.json" "$out/$kind.json"
    fi
    rm -r "$scratch"
  done
done
