#!/bin/bash
# Checks the characters in Godot without touching the game project: copies them to a temporary project, imports, plays every
# clip, measures foot sliding on the imported animation and takes screenshots in both renderers.
#   bash tools/char_check/run.sh [output folder] [stage2]      stage2 = only the beasts and bosses of stage 2
cd "$(dirname "$0")/../.."; ROOT="$PWD"; OUT="${1:-$(mktemp -d)}"
GD="${GODOT:-$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe}"
mkdir -p "$OUT/assets"; cp -r assets/{characters,materials,textures,props,data} "$OUT/assets/"; cp -r scripts tools/char_check/{project.godot,test.gd,test.tscn,stage2.gd,stage2.tscn} "$OUT/"; cd "$OUT"
rm -f *.png
"$GD" --headless --path . --import > import.log 2>&1; grep -i "error" import.log
SC=(res://test.tscn res://stage2.tscn); [ "$2" = stage2 ] && SC=(res://stage2.tscn)
for s in "${SC[@]}"; do
  "$GD" --headless --path . $s -- clips
  for r in mobile gl_compatibility; do "$GD" --path . --rendering-method $r $s; done
done
echo "screenshots: $OUT"
