#!/usr/bin/env bash
# Step 1 - HDFS: directories, upload, fsck, replication change, non-default block size.
# Run from the project root after `python data/prepare.py data/raw data/clean`.
# Take a screenshot of each "=== ... ===" section for the report.
set -euo pipefail

BASE=/bda/p1
LOG=logs/01_hdfs.log
mkdir -p logs
exec > >(tee "$LOG") 2>&1

echo "=== Create directories ==="
hdfs dfs -mkdir -p $BASE/raw $BASE/clean $BASE/sample $BASE/lookups $BASE/output
hdfs dfs -ls $BASE

echo "=== Upload raw DfT files with a non-default 64 MB block size (default is 128 MB) ==="
hdfs dfs -D dfs.blocksize=67108864 -put -f data/raw/*.csv $BASE/raw/
hdfs dfs -ls -h $BASE/raw

echo "=== Upload cleaned full data, sample and lookups (default block size) ==="
# One folder per table, so Hive external tables can point at a directory.
for t in collisions vehicles casualties; do
  hdfs dfs -mkdir -p $BASE/clean/$t $BASE/sample/$t
  hdfs dfs -put -f data/clean/full/$t.csv $BASE/clean/$t/
  hdfs dfs -put -f data/clean/sample/$t.csv $BASE/sample/$t/
done
for f in data/lookups/*.csv; do
  t=$(basename "$f" .csv)
  hdfs dfs -mkdir -p $BASE/lookups/$t
  hdfs dfs -put -f "$f" $BASE/lookups/$t/
done
hdfs dfs -ls -R $BASE/clean $BASE/sample
hdfs dfs -du -h $BASE

echo "=== fsck: files, blocks and block locations ==="
hdfs fsck $BASE/raw -files -blocks -locations
hdfs fsck $BASE/clean -files -blocks

echo "=== Block size check: raw (64 MB) vs clean (default) ==="
hdfs dfs -stat "%n  blocksize=%o  replication=%r  size=%b" $BASE/raw/* $BASE/clean/*/*

echo "=== Change replication of raw files to 2 and show the effect ==="
# On a single-node cluster there is only one DataNode, so fsck will now report
# the blocks as under-replicated: that is the expected, visible effect.
hdfs dfs -setrep 2 $BASE/raw
hdfs dfs -stat "%n  replication=%r" $BASE/raw/*
hdfs fsck $BASE/raw | grep -Ei "replicat|Status"

echo "=== Set it back to 1 ==="
hdfs dfs -setrep -w 1 $BASE/raw
hdfs fsck $BASE/raw | grep -Ei "replicat|Status"
