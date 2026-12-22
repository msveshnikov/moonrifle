#!/bin/bash
# Preview strips of every clip -> renders/previews/char_*. Needs blender/*_reskin.blend (written by the build scripts).
#   bash tools/char_check/previews.sh [names]
cd "$(dirname "$0")/../.."
BL="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.2/blender.exe}"
for n in ${@:-selena leo felix wolf fox bear hare squirrel hedgehog boar}; do
  T=$(mktemp -d); opt="--az 70 --res 220 --n 6"; ext=jpg
  [ $n = selena ] && { opt="--az 50 --res 240 --n 8 --back idle,walk,run,jump,fall,jump_down,hurt,death,cast,joy,defeat,sit_hurt"; ext=png; }
  [ $n = leo ] && { opt="--az 50 --res 240 --n 8 --back idle,walk,run,jump,fall,jump_down,hurt,death,cast,joy,sit_hurt,drink,throw,wave"; ext=png; }
  [ $n = felix ] && opt="--az 60 --res 220 --n 6"
  "$BL" -b blender/${n}_reskin.blend -P blender/scripts/char_strip.py -- "$T" $opt > "$T/log.txt" 2>&1
  grep -i "traceback\|error" "$T/log.txt"
  python blender/scripts/sheet_grid.py "$T" renders/previews/char_$n.$ext $([ $ext = png ] && echo 8 || echo 6)
  rm -rf "$T"; echo "char_$n.$ext"
done
