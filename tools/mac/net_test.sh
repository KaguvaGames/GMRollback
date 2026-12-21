#!/bin/bash
# Two real programs on this Mac play the demo's game over UDP, three matches at the same time (a good, a bad and a terrible network).
# In each match both must end with the same checksum. First build with tools/mac/run_mac.sh <work folder>:
#   bash tools/mac/net_test.sh <work folder> [frames=1800]
# One side only, against another computer:  ONE="player=0 port=7810 lag=40" bash tools/mac/net_test.sh <work folder>
set -u
WORK="${1:?work folder of run_mac.sh}"; FRAMES="${2:-1800}"; DATA="$WORK/bin/game.ios"; OUT="$WORK/out"
RT=$(ls -d /Users/Shared/GameMakerStudio2/Cache/runtimes/runtime-* | sort -V | tail -1); BASE="$HOME/Library/Application Support"
[ -f "$DATA" ] || { echo "no build in $WORK"; exit 1; }
find "$BASE" -maxdepth 2 -name 'gmrollback_net_*' -delete 2>/dev/null; rm -f "$OUT"/gmrollback_net_*; WANT=0
start() { # name=value ...
    local env=(--env GMROLLBACK_NET=udp --env "GMROLLBACK_FRAMES=$FRAMES") s tag=x
    for s in "$@"; do env+=(--env "GMROLLBACK_$(echo "${s%%=*}" | tr a-z A-Z)=${s#*=}"); done
    open -n -g -a "$RT/mac/YoYo Runner.app" "${env[@]}" --stdout "$OUT/net_$WANT.log" --stderr "$OUT/net_$WANT.log" --args -game "$DATA"; WANT=$((WANT + 1))
}
if [ -n "${ONE:-}" ]; then start $ONE
else
    pair() { start tag=$1 player=0 port=$2 $3; start tag=$1 player=1 peer=127.0.0.1:$2 $3; }
    pair good 7811 ""; pair bad 7812 "lag=40 jitter=30 loss=0.1"; pair terrible 7813 "lag=80 jitter=60 loss=0.25"
fi
for i in $(seq 1 "${SECONDS_MAX:-120}"); do sleep 1; [ "$(find "$BASE" -maxdepth 2 -name 'gmrollback_net_*' 2>/dev/null | wc -l)" -ge $WANT ] && break; done
sleep 2; pkill -f "game $DATA"
find "$BASE" -maxdepth 2 -name 'gmrollback_net_*' -exec mv {} "$OUT/" \;
OK=$(ls "$OUT"/gmrollback_net_* 2>/dev/null | wc -l | tr -d ' ')
for f in "$OUT"/gmrollback_net_*; do echo "--- $(basename "$f")"; cat "$f"; echo; done
[ -n "${ONE:-}" ] && exit 0
BAD=0; [ "$OK" = 6 ] || BAD=1
for t in good bad terrible; do [ "$(head -1 "$OUT/gmrollback_net_${t}0.txt")" = "$(head -1 "$OUT/gmrollback_net_${t}1.txt")" ] || BAD=1; done
grep -L "RESULT=PASS" "$OUT"/gmrollback_net_* | grep -q . && BAD=1
[ $BAD = 0 ] && echo "NET TEST PASS" || { echo "NET TEST FAIL"; exit 1; }
