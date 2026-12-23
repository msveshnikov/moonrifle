#!/bin/bash
# Checks the levels in Godot without touching the game project: copies assets/ and scripts/ to a temporary project, imports,
# walks the routes and takes screenshots. On a machine without a screen it runs under xvfb.
#   bash tools/level_check/run.sh [output folder] [walk] [pop] [map] [sweep] [bursts] [shots [levels [preset [camera]]]]     default: walk pop map shots
#   RENDERERS="mobile gl_compatibility"
cd "$(dirname "$0")/../.."; OUT="${1:-$(mktemp -d)}"; shift
GD="${GODOT:-$(command -v godot || echo "$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe")}"
X=""; [ "$(uname)" = Linux ] && [ -z "$DISPLAY" ] && X="xvfb-run -a -s '-screen 0 1280x1400x24'"
mkdir -p "$OUT/assets"
for d in architecture props textures materials levels characters data; do mkdir -p "$OUT/assets/$d"; cp -ru assets/$d/. "$OUT/assets/$d/"; done
mkdir -p "$OUT/scripts"; cp -u scripts/{kit_materials,level_builder,creature_visuals,effects,population,crust,portrait,wisp}.gd "$OUT/scripts/"; cp -u tools/level_check/{project.godot,check.gd,check.tscn} "$OUT/"; cd "$OUT"
"$GD" --headless --path . --import > import.log 2>&1; grep -iE "error" import.log | grep -v "leaked\|RID" | head -20
M="${*:-all}"
W=""; [[ $M =~ walk:([a-z,]+) ]] && W="${BASH_REMATCH[1]}"      # walk:hall,forge = only these
V=""; [[ $M == *verbose* ]] && { W="${W:-all}"; V=verbose; }          # verbose = which lights crowd a mesh
[[ $M == all || $M == *walk* ]] && "$GD" --headless --fixed-fps 60 --path . -- walk $W $V 2>&1 | grep -E "^(FAIL|LEVEL|WALK|  |SCRIPT|ERROR)"
[[ $M == all || $M == *pop* ]] && "$GD" --headless --fixed-fps 60 --path . -- pop 2>&1 | grep -E "^(FAIL|LEVEL|POP|  |SCRIPT|ERROR)"
for r in ${RENDERERS:-mobile}; do
  [[ $M == all || $M == *map* ]] && eval timeout 1500 $X '"$GD"' --path . --rendering-method $r -- map 2>&1 | grep -E "^(MAP|SCRIPT|ERROR)"
  [[ $M == *sweep* ]] && eval timeout 1500 $X '"$GD"' --fixed-fps 30 --path . --rendering-method $r -- sweep 2>&1 | grep -E "^(SHOT|SCRIPT|ERROR|   at)"
  [[ $M == *bursts* ]] && eval timeout 1500 $X '"$GD"' --fixed-fps 30 --path . --rendering-method $r -- bursts 2>&1 | grep -E "^(SHOT|SCRIPT|ERROR|   at)"
  if [[ $M == all ]]; then eval timeout 1500 $X '"$GD"' --path . --rendering-method $r -- shots 2>&1 | grep -E "^(SHOT|SCRIPT|ERROR|   at)"
  elif [[ $M == *shots* ]]; then eval timeout 1500 $X '"$GD"' --path . --rendering-method $r -- shots ${M#*shots} 2>&1 | grep -E "^(SHOT|SCRIPT|ERROR|   at)"; fi
done
echo "output: $OUT"
