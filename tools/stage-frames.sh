#!/bin/sh
# Copies every flipbook frame (tools/render-frames.py) into one flat folder for Studio's Bulk Import, named
# <Kind>_<file>.png so each uploaded image's name is its key in src/client/BugFrames.luau.
# Hungry Bug flies no flag, so its enemy frames are skipped: BugView falls back to the ally ones.
# Usage (Git Bash): sh tools/stage-frames.sh [Kind]   e.g. Flea, Sword_Flea; no kind stages them all
cd "$(dirname "$0")/.." || exit 1
out=assets/sprites/upload
rm -rf "$out"
mkdir -p "$out"
for dir in assets/sprites/frames/${1:-*}/; do
	kind=$(basename "$dir")
	for f in "$dir"*.png; do
		name=$(basename "$f")
		if [ "$kind" = Hungry_Bug ] && [ "${name#enemy_}" != "$name" ]; then continue; fi
		cp "$f" "$out/${kind}_$name"
	done
done
echo "$(ls "$out" | wc -l) frames in $out"
