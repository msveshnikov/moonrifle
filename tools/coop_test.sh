#!/bin/bash
# Two (sometimes three) games on this computer play together through a local copy of the relay.
#   bash tools/coop_test.sh                 everything: the long play, the same on a bad line (150 ms, 5 % late), every way of leaving
#   bash tools/coop_test.sh play|bad|leave|race|shots      one of them ("shots" opens two windows and writes renders/coop/*.png)
#   bash tools/coop_test.sh ring2|ring3|ring4|mother (bad_ring2 …)      a pair in one of the new places, with its boss; SEED=n
#   B=<folder> PORT=<n>      several of these at once
#   EXE=build/windows/Moonrifle.exe bash tools/coop_test.sh      the packed build instead of the project
#   GUEST_EXE=<an older Moonrifle.exe> (or HOST_EXE) bash tools/coop_test.sh play      two versions together: all from 1.4 on must be able to
#   LIVE=1 bash tools/coop_test.sh live      a short play over the live relay, in rooms of its own ("moonrifle-tx…"), never seen by players
# Needs node and the relay of the neighbour project (RELAY=…/village/server); it is copied, never changed. Saves go to build/coop/<who>.
cd "$(dirname "$0")/.."
GD="${GODOT:-$(command -v godot || echo "/c/My-progs/Godot/Godot_v4.8-stable_win64.exe")}"
RELAY="${RELAY:-../village/server}"; PORT=${PORT:-18091}; B="${B:-$PWD/build/coop}"; case "$B" in /*|?:*) ;; *) B="$PWD/$B" ;; esac; BAD=$((PORT + 1))
WIN() { command -v cygpath > /dev/null && cygpath -m "$1" || echo "$1"; }
[ -n "$EXE" ] && EXE="$(WIN "$(realpath "$EXE")")"
mkdir -p "$B/relay"; cp "$RELAY/relay.js" "$B/relay/"
export NODE_PATH="$(WIN "$(realpath "$RELAY")")/node_modules"
FAILS=0; PIDS=()
trap 'kill "${PIDS[@]}" 2> /dev/null' EXIT

relay() {
  PORT=$PORT HOST=127.0.0.1 LOG_DIR="$(WIN "$B/relay/logs")" node "$(WIN "$B/relay/relay.js")" > "$B/relay.log" 2>&1 & PIDS+=($!)
  TO=ws://127.0.0.1:$PORT PORT=$BAD DELAY=75 LATE=5 node tools/coop_proxy.js > "$B/proxy.log" 2>&1 & PIDS+=($!)
  sleep 1.5
  # another run on the same port would answer in its place, and die in the middle of this one (a run takes PORT and PORT + 1)
  grep -q EADDRINUSE "$B/relay.log" "$B/proxy.log" && { echo "CO-OP TEST FAILED: port $PORT or $BAD is in use, choose another PORT"; exit 1; }
}

# game <who> <server port or ""> <flags…>
game() {
  local who=$1 port=$2; shift 2
  mkdir -p "$B/$who"
  local srv=(); [ -n "$port" ] && srv=(--server=ws://127.0.0.1:$port)
  local view=(--headless); [ -n "$SHOTS" ] && view=(--resolution 1280x720 --rendering-method mobile)
  local run=("$GD" --path .); [ -n "$EXE" ] && run=("$EXE")
  [ $who = guest ] && [ -n "$GUEST_EXE" ] && run=("$GUEST_EXE"); [ $who = host ] && [ -n "$HOST_EXE" ] && run=("$HOST_EXE")
  # its own user:// folder: on Windows from APPDATA, on Linux from XDG_DATA_HOME
  APPDATA="$(WIN "$B/$who" | tr '/' '\\')" XDG_DATA_HOME="$B/$who" timeout -k 5 ${LIMIT:-420} "${run[@]}" "${view[@]}" -- --coop=$who "${srv[@]}" --sync="$(WIN "$B/sync")" --lang=ru "$@" 2>&1 | grep --line-buffered -E '^(COOP|SCRIPT ERROR|ERROR: |          at:|   at:)' > "$B/$who.log"
}

# play <name> <port> <flags…>: host and guest, with a third one where the test calls for it
play() {
  local name=$1 port=$2; shift 2
  rm -rf "$B/sync" "$B/host" "$B/guest" "$B/third"; mkdir -p "$B/sync"
  local room=x$RANDOM
  game host "$port" --net-test=$room "$@" & local a=$!
  game guest "$port" --net-test=$room "$@" & local b=$!
  local c=""; [[ " $* " == *" --third "* ]] && { game third "$port" --net-test=$room "$@" & c=$!; }
  wait $a $b $c
  for w in host guest ${c:+third}; do
    grep -E 'FAIL|SCRIPT ERROR|NOTE|traffic|line:|same places|where she sees|bite him' -A1 "$B/$w.log" | grep -v '^--' | sed "s/^/[$name $w] /" | cut -c1-330
    if grep -q "COOP PASSED" "$B/$w.log" && ! grep -q "SCRIPT ERROR" "$B/$w.log"; then echo "[$name $w] passed, $(grep -c 'COOP ok' "$B/$w.log") checks"; else echo "[$name $w] FAILED: $(tail -n 1 "$B/$w.log")"; FAILS=$((FAILS + 1)); fi
    cp "$B/$w.log" "$B/last_${name}_$w.log"
  done
}

leave() { for e in guest_bye host_bye guest_menu host_menu guest_closed host_closed guest_killed host_killed both; do play "$e" $PORT --end=$e; done; }

[ "$1" = live ] || relay
case "${1:-all}" in
  play) play play $PORT --third ;;
  bad) play bad $BAD --third; play bad_guest_bye $BAD --end=guest_bye; play bad_host_bye $BAD --end=host_bye ;;
  leave) leave ;;
  race) play race $PORT --race --third ;;
  shots) mkdir -p renders/coop; SHOTS=1; play shots $PORT --shots ;;
  touch) mkdir -p renders/coop; SHOTS=1; play touch $PORT --shots --touch --short ;;
  live) play live "" --short ;;
  ring?|mother) play "$1" $PORT  --ring=$1:${SEED:-1} $FLAGS ;;                # the two in a new place: beasts and the boss
  whole) LIMIT=${LIMIT:-9000}; play whole $PORT --whole=${SEED:-1} $FLAGS ;;      # the whole game for two, one to two hours
  bad_ring?|bad_mother) play "$1" $BAD --ring=${1#bad_}:${SEED:-1} ;;
  all) play play $PORT --third; play bad $BAD --third; play bad_guest_bye $BAD --end=guest_bye; play bad_host_bye $BAD --end=host_bye; play race $PORT --race --third; leave ;;
  *) play "$1" $PORT --end=$1 ;;
esac
echo "$([ $FAILS = 0 ] && echo "CO-OP TEST PASSED" || echo "CO-OP TEST FAILED: $FAILS")"; exit $FAILS
