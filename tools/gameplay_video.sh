#!/bin/sh
# Joins the episodes recorded by tools/gameplay_video.gd into one 1080p30 H.264 video for the
# store page: a card with the logo, the fights (each cut from its "ACTION" frame, faded in and
# out), the card again.
#
# Usage: tools/gameplay_video.sh <dir with <episode>.avi and <episode>.log> <out.mp4>
#   (record first: one Godot run per episode, see the header of tools/gameplay_video.gd, with
#   the window and the viewport at 1920x1080, e.g. an override.cfg with
#   display/window/size/viewport_width=1920 and viewport_height=1080)
set -e
DIR="$1"
OUT="$2"
CARD="$DIR/card.png"
FADE=0.35
# Episode and seconds kept from its action.
EPISODES="road:20 gatekeeper:20 hamlet:14 barrows:21 grown:20 double:20"
WORK=$(mktemp -d)
LIST="$WORK/list.txt"
: > "$LIST"

encode_card() {
	# $1 seconds, $2 output
	ffmpeg -v error -y -loop 1 -t "$1" -i "$CARD" -f lavfi -t "$1" -i anullsrc=r=48000:cl=stereo \
		-vf "fade=in:st=0:d=0.6,fade=out:st=$(awk "BEGIN { printf \"%.3f\", $1 - 0.6 }"):d=0.6,format=yuv420p" -r 30 \
		-c:v libx264 -crf 16 -preset medium -c:a aac -b:a 192k -ar 48000 -shortest "$2"
}

encode_card 2.5 "$WORK/00_card.mp4"
echo "file '$WORK/00_card.mp4'" >> "$LIST"
i=1
for item in $EPISODES; do
	ep=${item%%:*}
	len=${item##*:}
	first=$(grep -m1 "^ACTION" "$DIR/$ep.log" | awk '{print $2}')
	start=$(awk "BEGIN { printf \"%.3f\", $first / 30 }")
	out=$(awk "BEGIN { printf \"%.3f\", $len - $FADE }")
	ffmpeg -v error -y -ss "$start" -t "$len" -i "$DIR/$ep.avi" \
		-vf "fade=in:st=0:d=$FADE,fade=out:st=$out:d=$FADE,format=yuv420p" \
		-af "afade=in:st=0:d=$FADE,afade=out:st=$out:d=$FADE" -r 30 \
		-c:v libx264 -crf 16 -preset medium -c:a aac -b:a 192k -ar 48000 "$WORK/$i.mp4"
	echo "file '$WORK/$i.mp4'" >> "$LIST"
	i=$((i + 1))
done
encode_card 3.5 "$WORK/99_card.mp4"
echo "file '$WORK/99_card.mp4'" >> "$LIST"
ffmpeg -v error -y -f concat -safe 0 -i "$LIST" -c copy -movflags +faststart "$OUT"
rm -rf "$WORK"
echo "wrote $OUT"
