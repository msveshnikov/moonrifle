#!/bin/bash
# Plays the short scenes: bash tools/story.sh <scene+scene> [name for pictures, - for none] [--skip=1.5] [--hero=leo]   pictures -> renders/shots/<name>_NNN.png
cd "$(dirname "$0")/.."; GD="${GODOT:-$(command -v godot || echo "$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe")}"
S="$1"; N="${2:--}"; shift 2; H=(); if [ "$N" = - ]; then H=(--headless); else H=(--resolution 960x540 --rendering-method "${RENDERER:-mobile}"); set -- "$@" --shots="renders/shots/$N"; mkdir -p renders/shots; fi
U="$PWD/build/story_$RANDOM"; mkdir -p "$U"; command -v cygpath > /dev/null && export APPDATA="$(cygpath -w "$U")"; export XDG_DATA_HOME="$U"
timeout -k 5 "${LIMIT:-280}" "$GD" "${H[@]}" --path . -- --story="$S" --lang="${GAMELANG:-ru}" "$@" 2>&1 | grep -aE "^(STORY|SCRIPT ERROR|ERROR|WARNING|   at:|          at:)" | grep -avE "string_name.cpp|Unreferenced static|leaked at exit|PagedAlloc|paged_alloc"
rm -rf "$U"
