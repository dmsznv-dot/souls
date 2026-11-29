#!/bin/sh
# Usage: [PROJECT_PATH=/path/to/project] [RESOLUTION=1280x720] \
#        tools/bench/npc_all.sh <godot> <out dir>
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

for fixture in group grown torches; do
  log="$out/$fixture.log"
  if ! "$@" --path "$project" --windowed --resolution "${RESOLUTION:-1280x720}" \
    --rendering-driver opengl3 --audio-driver Dummy --disable-vsync \
    --log-file "$out/$fixture.engine.log" "res://tools/bench/npc_$fixture.tscn" \
    -- --pose-metrics > "$log" 2>&1 \
    || grep -Eq 'SCRIPT ERROR|NaN|not finite' "$log" || ! grep -q '^NPC_BENCH ' "$log"; then
    cat "$log" >&2
    exit 1
  fi
  grep '^NPC_BENCH ' "$log" | cut -d ' ' -f 2- > "$out/$fixture.json"
  cat "$out/$fixture.json"
done
