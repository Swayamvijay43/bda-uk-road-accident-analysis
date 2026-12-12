#!/usr/bin/env bash
# Step 3 - Pig. Usage: scripts/03_pig.sh sample|full
set -euo pipefail

DATASET=${1:?usage: $0 sample|full}
BASE=/bda/p1
IN=$BASE/$([ "$DATASET" = full ] && echo clean || echo sample)
OUT=$BASE/output/$DATASET/pig
LOG=logs/03_pig_$DATASET.log
mkdir -p logs results/$DATASET/pig
exec > >(tee "$LOG") 2>&1

hdfs dfs -rm -r -f $OUT
echo "=== Pig fatal analysis ($DATASET) ==="
time pig -x mapreduce -param IN=$IN -param LOOK=$BASE/lookups -param OUT=$OUT pig/fatal_analysis.pig

echo "=== Results ==="
for r in fatal_by_road_weather top10_vehicle_types_fatal severity_mix; do
  hdfs dfs -getmerge $OUT/$r results/$DATASET/pig/$r.csv
  echo "--- $r"; head -20 results/$DATASET/pig/$r.csv
done
