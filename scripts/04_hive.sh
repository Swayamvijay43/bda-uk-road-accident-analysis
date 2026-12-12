#!/usr/bin/env bash
# Step 4 - Hive. Usage: scripts/04_hive.sh sample|full
# Uses the `hive` CLI; with HiveServer2 swap it for:
#   beeline -u jdbc:hive2://localhost:10000 --hivevar ... -f hive/road_accidents.hql
set -euo pipefail

DATASET=${1:?usage: $0 sample|full}
BASE=/bda/p1
SRC=$BASE/$([ "$DATASET" = full ] && echo clean || echo sample)
OUT=$(pwd)/results/$DATASET/hive
LOG=logs/04_hive_$DATASET.log
mkdir -p logs "$OUT"
exec > >(tee "$LOG") 2>&1

echo "=== Hive analysis ($DATASET) ==="
time hive --hivevar DS=$DATASET --hivevar SRC=$SRC --hivevar LOOK=$BASE/lookups \
          --hivevar OUT="$OUT" -f hive/road_accidents.hql

echo "=== Results (each folder holds 000000_0 CSV files) ==="
for d in "$OUT"/*/; do echo "--- $(basename "$d")"; cat "$d"/0* | head -15; done
