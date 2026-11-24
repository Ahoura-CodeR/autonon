#!/usr/bin/env bash
# Records every story segment for the CIVITAS video, one after another, each starting at its own
# city day and hour (--start-day / --start-hour), and leaves the cut-list beside it.
# Run: bash tools/record_segments.sh [720|1080]
set -u
RES="${1:-720}"
if [ "$RES" = "1080" ]; then RES_ARG="1920x1080"; else RES_ARG="1280x720"; fi
GR="${GODOT:-C:/Users/Ahoura/Desktop/Godot_v4.4-stable_win64.exe}"
FF="${FFMPEG:-C:/Users/Ahoura/AppData/Local/hermes/tools/ffmpeg-9.0.1-win32-x64/bin/ffmpeg}"
PROJ="$(cd "$(dirname "$0")/.." && pwd -W 2>/dev/null || pwd)"
FRAMES_DIR="${LOCALAPPDATA:-/tmp}/Temp/segs"
mkdir -p "$FRAMES_DIR" "$PROJ/recordings" "$PROJ/out"

# name day hour speed seconds   (a city day is 43.2 s of video at 10x, 216 s at 2x, 432 s at 1x)
# A city day runs 06:00 -> 06:00, so a 06:00 event on city day N sits at "hour 5" of day N-1: the
# verdicts below start one hour before their trial, which is what puts them inside the take.
SEGMENTS="
life 1 8 2 45
layoff 4 5 1 30
arrest1 16 7 1 30
arrest2 16 8 1 30
sentence 17 5 1 25
verdict 17 6 1 25
"

run_one() {
	local name="$1" day="$2" hour="$3" speed="$4" secs="$5"
	local frames=$(( secs * 30 ))
	echo "=== $name: day=$day hour=$hour speed=$speed ${secs}s"
	rm -f "$PROJ/out/highlights.md" "$PROJ/out/narration.md"
	timeout 1200 "$GR" --path "$PROJ" --write-movie "$PROJ/recordings/seg_${name}.avi" \
		--fixed-fps 30 --resolution "$RES_ARG" --quit-after "$frames" -- \
		--seed=7 --camera=3 --speed="$speed" --profile=story --hideui=1 --litnight=1 \
		--start-day="$day" --start-hour="$hour" > "${TMPDIR:-/tmp}/seg_${name}.log" 2>&1
	echo "exit=$? $(grep -a '^skip to' "${TMPDIR:-/tmp}/seg_${name}.log" || true)"
	cp "$PROJ/out/highlights.md" "$PROJ/out/seg_${name}.highlights.md" 2>/dev/null || true
	cp "$PROJ/out/narration.md" "$PROJ/out/seg_${name}.narration.md" 2>/dev/null || true
	local t
	for t in 3 $(( secs / 2 )) $(( secs - 2 )); do
		"$FF" -nostdin -v error -ss "$t" -i "$PROJ/recordings/seg_${name}.avi" -frames:v 1 \
			-y "$FRAMES_DIR/${name}_${t}.png" 2>/dev/null || true
	done
}

# The whole list is read into an array first: a child that reads stdin (ffmpeg, and Godot's console
# build) must not be able to eat the next line, and `for x in $SEGMENTS` would split on every space,
# not on the line breaks. `DRY=1` prints the five fields per segment instead of recording.
mapfile -t SEG_LINES <<< "$SEGMENTS"
for line in "${SEG_LINES[@]}"; do
	read -r name day hour speed secs <<< "$line"
	[ -z "${name:-}" ] && continue
	if [ "${DRY:-0}" = "1" ]; then
		echo "dry: name=$name day=$day hour=$hour speed=$speed secs=$secs"
		continue
	fi
	run_one "$name" "$day" "$hour" "$speed" "$secs"
done

echo "=== files"
ls -la "$PROJ/recordings"/seg_*.avi "$PROJ/out"/seg_*.highlights.md 2>/dev/null
echo "=== done"