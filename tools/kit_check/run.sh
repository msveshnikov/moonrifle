#!/bin/bash
# Checks the kit in Godot without touching the game project: copies assets/ and scripts/ to a temporary project,
# imports them, prints the collision probes and takes screenshots of every location in both renderers.
#   bash tools/kit_check/run.sh [output folder] [stage2]     stage2 = only the places of stage 2
cd "$(dirname "$0")/../.."; ROOT="$PWD"; OUT="${1:-$(mktemp -d)}"
GD="${GODOT:-$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe}"
mkdir -p "$OUT"; cp -r assets scripts tools/kit_check/{project.godot,test.gd,test.tscn,stage2.gd,stage2.tscn} "$OUT/"; cd "$OUT"
"$GD" --headless --path . --import > import.log 2>&1; grep -i "error" import.log
"$GD" --headless --path . res://stage2.tscn -- phys
for r in mobile gl_compatibility; do "$GD" --path . --rendering-method $r res://stage2.tscn; done
[ "$2" = stage2 ] && { echo "screenshots: $OUT"; exit; }
"$GD" --headless --path . -- phys
for r in mobile gl_compatibility; do "$GD" --path . --rendering-method $r; "$GD" --path . --rendering-method $r -- rooms; done
echo "screenshots: $OUT"
