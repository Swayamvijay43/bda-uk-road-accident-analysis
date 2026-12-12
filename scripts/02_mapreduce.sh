#!/usr/bin/env bash
# Step 2 - MapReduce jobs. Usage: scripts/02_mapreduce.sh sample|full
# Build first: (cd mapreduce && mvn package)  ->  mapreduce/target/p1-mapreduce.jar
# Timing and counters are written to logs/02_mapreduce_<dataset>.log for the scale test.
set -euo pipefail

DATASET=${1:?usage: $0 sample|full}
BASE=/bda/p1
IN=$BASE/$([ "$DATASET" = full ] && echo clean || echo sample)
OUT=$BASE/output/$DATASET/mr
JAR=mapreduce/target/p1-mapreduce.jar
LOG=logs/02_mapreduce_$DATASET.log
mkdir -p logs results/$DATASET
exec > >(tee "$LOG") 2>&1

hdfs dfs -rm -r -f $OUT/job1 $OUT/job2 $OUT/job2_join

echo "=== Job 1: accidents per year and per hour ($DATASET) ==="
time hadoop jar $JAR bda.p1.AccidentsByYearHour $IN/collisions $OUT/job1

echo "=== Job 2: join collisions + casualties, casualties by severity ($DATASET) ==="
time hadoop jar $JAR bda.p1.CasualtySeverityJoin $IN/collisions $IN/casualties $OUT/job2

echo "=== Results ==="
hdfs dfs -cat $OUT/job1/part-r-00000 | tee results/$DATASET/mr_by_year.tsv
hdfs dfs -cat $OUT/job1/part-r-00001 | tee results/$DATASET/mr_by_hour.tsv
hdfs dfs -cat $OUT/job2/part-r-* | tee results/$DATASET/mr_casualty_severity.tsv
