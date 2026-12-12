# P1 — Road Accident Analysis (UK)

**Group members:**
**Course:** Big Data Analytics — End-Semester Project

## 1. Problem
A transport department wants to know when, where and in what conditions fatal road collisions happen.

## 2. Dataset
Department for Transport (2025). *Road Safety Data — collisions, vehicles and casualties, last 5 years*. GOV.UK. https://www.gov.uk/government/statistics/road-safety-data. Open Government Licence v3.0.

| File | Rows | Size |
|---|---|---|
| collision | | |
| vehicle | | |
| casualty | | |

Preparation: `data/prepare.py` keeps the needed columns, turns date/time into month/hour, and builds a 5% sample that keeps every vehicle and casualty of the sampled collisions.

## 3. Setup
Hadoop / Pig / Hive / Java versions, single-node or multi-node, machine specs.
📸 `jps`, `hadoop version`, NameNode web UI.

## 4. HDFS
📸 directory tree (`hdfs dfs -ls -R /bda/p1`) — 5 directories
📸 upload with 64 MB block size + `hdfs dfs -stat` showing block size
📸 `fsck -files -blocks -locations`
📸 `setrep 2` and the fsck under-replication result; explain why (one DataNode)

## 5. MapReduce (Java)
- **Job 1 – AccidentsByYearHour:** mapper emits `Y,<year>` and `H,<hour>`; `SumReducer` as Combiner; `YearHourPartitioner` sends years to reducer 0 and hours to reducer 1; counters `MALFORMED_ROWS`, `MISSING_HOUR`.
- **Job 2 – CasualtySeverityJoin:** reduce-side join on `collision_index` (tagged mappers via `MultipleInputs`), then a counting job with a Combiner; counters `MATCHED_CASUALTIES`, `UNMATCHED_CASUALTIES`.

📸 job run + counters (Combiner input/output records, custom counters), YARN UI, output.

## 6. Pig
Operators: LOAD, SPLIT, FILTER, FOREACH, GROUP, JOIN, DISTINCT, ORDER, LIMIT, UNION, STORE. Built-ins: COUNT, ROUND, TRIM.
📸 script run + outputs.

## 7. Hive
External tables (CSV) → managed ORC tables partitioned by year → queries (joins + GROUP BY + RANK window).
📸 `SHOW PARTITIONS`, `DESCRIBE FORMATTED` (ORC, MANAGED_TABLE), each query result.

## 8. Results and answers
| # | Question | Answer (from output) | Chart |
|---|---|---|---|
| Q1 | Hours/days of most fatal collisions | | q1 heatmap |
| Q2 | Weather & road surface vs severity | | q2 |
| Q3 | Vehicle types in fatal collisions | | q3 |
| Q4 | Riskiest age group | | q4 |
| Q5 | Police forces, casualties per 1,000 collisions | | q5 |

Police force ranking by fatalities per year: table from `police_fatalities_rank`.

## 9. Scale test
| Job | Sample time | Full time | Map tasks (S/F) | Records in (S/F) |
|---|---|---|---|---|
| MR job 1 | | | | |
| MR job 2 | | | | |
| Pig | | | | |
| Hive | | | | |

Comment on how time grows with data size and where the fixed start-up cost dominates.

## 10. Conclusions and limitations
- Q4 measures risk as the share of casualties killed in each age band, not per head of population.
- Code labels come from the DfT data guide; `-1` / unknown values are excluded from charts.
