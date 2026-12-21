#!/bin/bash
# Checks the characters in Godot without touching the game project: copies them to a temporary project, imports, plays every
# clip, measures foot sliding on the imported animation and takes screenshots in both renderers.
#   bash tools/char_check/run.sh [output folder]
cd "$(dirname "$0")/../.."; ROOT="$PWD"; OUT="${1:-$(mktemp -d)}"
GD="${GODOT:-$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe}"
mkdir -p "$OUT/assets"; cp -r assets/characters assets/materials assets/textures "$OUT/assets/"; cp -r scripts tools/char_check/{project.godot,test.gd,test.tscn} "$OUT/"; cd "$OUT"
rm -f *.png
"$GD" --headless --path . --import > import.log 2>&1; grep -i "error" import.log
"$GD" --headless --path . -- clips
for r in mobile gl_compatibility; do "$GD" --path . --rendering-method $r; done
echo "screenshots: $OUT"
