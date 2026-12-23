#!/bin/bash
# A bot with the hands of a person plays the whole game, headless: bash tools/whole_test.sh [seed] [leo] [--skill=0.5] [--from=<save>] [--stop=<step>] [--hours=5]
# Log and a save at every task: build/whole/<hero>_<seed>[$TAG]/   A whole game takes 15 to 30 minutes of the machine.
cd "$(dirname "$0")/.."; GD="${GODOT:-$(command -v godot || echo "$USERPROFILE/OneDrive/Рабочий стол/Godot_v4.8-stable_win64.exe")}"
N="${1:-1}"; shift; H="selena"; F=(); if [ "$1" = leo ]; then H=leo; F=(--hero=leo); shift; fi
D="$PWD/build/whole/${H}_$N$TAG"; mkdir -p "$D"; command -v cygpath > /dev/null && D="$(cygpath -m "$D")"; U="$PWD/build/whole_u_$RANDOM"; mkdir -p "$U"; export XDG_DATA_HOME="$U"; command -v cygpath > /dev/null && export APPDATA="$(cygpath -w "$U")"
if [ -n "$EXE" ]; then RUN=("$EXE" --headless); else RUN=("$GD" --headless --path .); fi
timeout -k 5 "${LIMIT:-3000}" "${RUN[@]}" --fixed-fps "${FPS:-60}" -- --whole="$N" "${F[@]}" --out="$D" "$@" 2>&1 | grep -aE '^(AUTOTEST|SCRIPT ERROR|ERROR|WARNING|   at:|          at:)' > "$D/log.txt"
rm -rf "$U"; grep -aE "SCRIPT ERROR|FAIL|minutes per|fights|deaths \{|of play|PASSED" "$D/log.txt" | tail -12
grep -q "AUTOTEST PASSED" "$D/log.txt" && ! grep -q "SCRIPT ERROR" "$D/log.txt"
