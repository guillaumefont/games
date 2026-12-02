#!/usr/bin/env bash
# AI-against-AI balance runs: every pairing, every skirmish map, both seats (A as team 0, then as team 1).
# Usage: tools/duels.sh [games per map and seat, default 2] [pairings, default "vanguard:ashen choir:vanguard choir:ashen"]
# Extra env: AF_MIN (minutes, default 20), AF_OLD=1 (the old duel where team 0 plays by the player's rules), JOBS (default nproc).
# Prints one line per pairing and seat, then the totals. Output files go to ${OUT:-/tmp/duels}.
set -u
cd "$(dirname "$0")/.."
N=${1:-2}; PAIRS=${2:-"vanguard:ashen choir:vanguard choir:ashen"}
MAPS=${MAPS:-"crossing twin archi delta high"}; OUT=${OUT:-/tmp/duels}; JOBS=${JOBS:-$(nproc)}
rm -rf "$OUT"; mkdir -p "$OUT"
jobs_list=()
for p in $PAIRS; do a=${p%%:*}; b=${p##*:}
  for m in $MAPS; do jobs_list+=("$a $b $m" "$b $a $m"); done
done
printf '%s\n' "${jobs_list[@]}" | xargs -P "$JOBS" -L 1 bash -c '
  AF_ONLY=duel AF_A=$0 AF_B=$1 AF_MAP=$2 AF_N='"$N"' timeout 3600 godot --headless tests/sim_test.tscn > "'"$OUT"'/$0-$1-$2.log" 2>&1'
for p in $PAIRS; do a=${p%%:*}; b=${p##*:}
  # a as team 0 / a as team 1
  r0=$(cat "$OUT"/$a-$b-*.log | grep -h "^DUEL" | awk '{x+=$3; y+=$5; d+=$8+0} END {print x, y, d}')
  r1=$(cat "$OUT"/$b-$a-*.log | grep -h "^DUEL" | awk '{x+=$3; y+=$5; d+=$8+0} END {print y, x, d}')
  read w0 l0 d0 <<<"$r0"; read w1 l1 d1 <<<"$r1"
  echo "$a vs $b | $a in seat A: $w0-$l0 ($d0 draws) | $a in seat B: $w1-$l1 ($d1 draws) | total $a $((w0+w1)) : $((l0+l1)) $b"
done
seatA=$(cat "$OUT"/*.log | grep -h "^DUEL" | awk '{x+=$3; y+=$5} END {print x" : "y}')
echo "seat A : seat B overall = $seatA"
for f in "$OUT"/*.log; do grep -l "SCRIPT ERROR" "$f"; done
