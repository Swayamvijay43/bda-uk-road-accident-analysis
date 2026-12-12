#!/usr/bin/env bash
# Scale test: run every job on the sample, then on the full data.
# Compare the `real` times and the job counters in logs/*_sample.log vs logs/*_full.log.
set -euo pipefail
for ds in sample full; do
  scripts/02_mapreduce.sh $ds
  scripts/03_pig.sh $ds
  scripts/04_hive.sh $ds
done
grep -H "^real" logs/0[234]_*.log | tee logs/scale_test_times.txt
