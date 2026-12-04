#!/usr/bin/env bash
# Run the simulator into a fresh folder and compare every screenshot with a
# reference run (pixel-exact). Usage: sim/compare.sh REF_DIR [OUT_DIR]
# Make the reference first with: (cd sim && ./plane_radar_sim REF_DIR)
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REF="${1:?reference folder}"
OUT="${2:-cmp_out}"
cd "$HERE"
rm -rf sim_fs "$OUT" && mkdir -p sim_fs "$OUT"
./plane_radar_sim "$OUT" > "$OUT/log.txt" 2>&1
tail -1 "$OUT/log.txt" | grep -E "passed" || tail -3 "$OUT/log.txt"
diff=0
for f in "$REF"/*.png; do
  b="$(basename "$f")"
  if ! cmp -s "$f" "$OUT/$b"; then echo "  DIFF $b"; diff=$((diff + 1)); fi
done
echo "screenshots differing from $REF: $diff"
