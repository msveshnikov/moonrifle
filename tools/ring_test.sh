#!/bin/bash
# A bot walks and fights through a new place, headless. bash tools/ring_test.sh ring2 [walk+gates+beasts+boss+dawn] [leo] [more flags]
cd "$(dirname "$0")/.."; GD="${GODOT:-$(command -v godot || echo "$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe")}"
R="$1"; shift; H=""; P=""
case "$1" in leo) ;; ""|--*) ;; *) P=":$1"; shift;; esac
if [ "$1" = leo ]; then H="--hero=leo"; shift; fi
U="$PWD/build/rings_$R$H$RANDOM"; mkdir -p "$U"; export XDG_DATA_HOME="$U"; command -v cygpath > /dev/null && export APPDATA="$(cygpath -w "$U")"
if [ -n "$EXE" ]; then RUN=("$EXE" --headless); else RUN=("$GD" --headless --path .); fi      # EXE=build/windows/Moonrifle.exe: the packed game
timeout -k 5 "${LIMIT:-600}" "${RUN[@]}" --fixed-fps "${FPS:-60}" -- --saves="$(command -v cygpath > /dev/null && cygpath -m "$PWD/tools/saves" || echo "$PWD/tools/saves")" --rings="$R$P" $H "$@" 2>&1 | grep -E '^(AUTOTEST|SCRIPT ERROR|ERROR|WARNING|   at:|          at:)' | awk '{print} /SCRIPT ERROR/{e=1} /AUTOTEST PASSED/{p=1} END{if(e||!p){print "RING TEST NOT PASSED"; exit 1}}'
C=$?; rm -rf "$U"; exit $C
