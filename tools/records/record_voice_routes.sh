#!/bin/sh
# Usage: [ROUTES="duel crawler graves hamlet fountain"] [PROJECT_PATH=/path/to/project] \
#        tools/records/record_voice_routes.sh <godot> <out dir>
set -eu

if [ "$#" -ne 2 ]; then
  echo "Usage: $0 <godot> <out dir>" >&2
  exit 2
fi

godot="$1"
mkdir -p "$2"
out=$(cd "$2" && pwd)
project=${PROJECT_PATH:-$(cd "$(dirname "$0")/../.." && pwd)}

for route in ${ROUTES:-duel crawler graves hamlet fountain}; do
  log="$out/$route.log"
  if ! VOICE_ROUTE="$route" VOICE_OUT="$out" "$godot" --headless --max-fps 60 \
    --path "$project" --log-file "$out/$route.engine.log" \
    --script res://tools/records/record_voice_routes.gd > "$log" 2>&1 \
    || grep -Eq 'SCRIPT ERROR|NaN|not finite' "$log" || ! grep '^VOICE_ROUTE ' "$log"; then
    cat "$log" >&2
    exit 1
  fi
done
