# P1 — Road Accident Analysis (UK)

**Group members:**
**Course:** Big Data Analytics — End-Semester Project

## 1. Problem
A transport department wants to know when, where and in what conditions fatal road collisions happen.

## 2. Dataset
Department for Transport (2026). *Road safety open data — collisions, vehicles and casualties, last 5 years (2021–2025)*. GOV.UK. https://www.gov.uk/government/statistical-data-sets/road-safety-open-data. Open Government Licence v3.0. Codes decoded with the DfT *Road Safety Open Dataset Data Guide 2025*.

| File | Rows | Raw size | Cleaned size |
|---|---|---|---|
| collision | 513,801 | 97.7 MB | 25.0 MB |
| vehicle | 937,265 | 103.7 MB | 26.4 MB |
| casualty | 652,821 | 53.7 MB | 23.6 MB |

Sample (5% of collisions with all their vehicles and casualties): 25,493 collisions, 46,358 vehicles, 32,204 casualties.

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
| Q1 | Hours/days of most fatal collisions | Friday (1,231) and Saturday (1,233) have the most fatal collisions, Tuesday the fewest (934). By hour, 14:00–17:59 is the peak (17:00 = 480). The single worst slots are Saturday 18:00 (87) and Friday 17:00 (85); weekend nights (Sun 00:00 = 79) are also high, while weekday early mornings are lowest. | q1 heatmap |
| Q2 | Weather & road surface vs severity | Fog/mist (2.82% fatal) and high winds (2.62% fine + winds, 2.36% rain + winds) are almost twice as deadly per collision as fine weather (1.52%). Snow has a lower fatal rate (1.06%), likely because people drive slower. On surfaces, flooding (2.79%) and wet/damp (1.75%) are worse than dry (1.42%); frost/ice and snow are lower (1.18%, 1.11%). Most fatal collisions still happen in fine, dry conditions simply because those are most common. | q2 |
| Q3 | Vehicle types in fatal collisions | Cars (8,242 vehicles in 5,681 fatal collisions), then motorcycles over 500cc (1,236), vans ≤3.5t (989), HGVs ≥7.5t (915) and pedal cycles (493). Fatal collisions happen most on single carriageways in fine weather (4,781). | q3 |
| Q4 | Riskiest age group | Over 75s: 4.34% of casualties are killed (33.6% killed or seriously injured), then 66–75 (2.39%) and 56–65 (1.62%). Risk rises steadily with age; 16–20 is a smaller peak (1.17%) among younger people. 26–35 has the most casualties (132,804) but a low fatality rate (0.97%). | q4 |
| Q5 | Police forces, casualties per 1,000 collisions | Dyfed-Powys (1,391), Cambridgeshire (1,376), Bedfordshire (1,375), Lancashire (1,373), Hertfordshire (1,368). City of London (1,069) and the Metropolitan Police (1,149) have the lowest — urban, low-speed collisions involve fewer people. | q5 |

Overall severity (Pig): 7,553 fatal (1.5%), 116,813 serious (22.7%), 389,435 slight (75.8%) collisions. Casualties by severity (MapReduce join): 8,033 killed, 129,011 serious, 515,777 slight; all 652,821 casualties matched a collision (`UNMATCHED_CASUALTIES` = 0). Collisions per year are flat at ~101–106k (2021–2025).

Police force ranking by fatalities (Hive `RANK()`), 2025: Police Scotland 134, Metropolitan Police 96, Essex 58, Thames Valley 58 (tied 3rd), West Mercia 55. Full table in `results/full/hive/police_fatalities_rank`.

## 9. Scale test
Single-node Docker cluster, 5% sample vs full data (wall-clock time from `time`).

| Job | Sample time | Full time | Map tasks (S/F) | Records in (S/F) |
|---|---|---|---|---|
| MR job 1 (year/hour) | 15.7 s | 8.6 s | 1 / 1 | 25,493 / 513,801 |
| MR job 2 (join + count, 2 jobs) | 34.4 s | 41.7 s | 2+1 / 2+1 | 57,697 / 1,166,622 |
| Pig (3 outputs) | 3 m 51 s | 3 m 38 s | — | 25,493 / 513,801 collisions |
| Hive (load ORC + 6 queries) | 5 m 23 s | 7 m 13 s | — | 25,493 / 513,801 collisions |

20× more data took about the same time for MapReduce and Pig: every run is dominated by the fixed cost of starting YARN containers and JVMs (~10–15 s per job), and the files (≤26 MB cleaned) fit in one block, so each job still uses one mapper per input. MR job 1 on the full data was even faster than the sample because the sample ran first on a cold cluster. Combiners kept shuffle tiny: job 1 combined 1,027,602 map outputs into 29 records. Hive is the only one that grew noticeably (+34%), because writing the ORC tables and the large casualties ⨝ collisions joins do real work. On the full data Hive's automatic map join ran out of local-task memory for Q5, so `hive.auto.convert.join` is turned off for that query (the sample run above still used the map join, so its Hive time is slightly optimistic).

## 10. Conclusions and limitations
- Q4 measures risk as the share of casualties killed in each age band, not per head of population.
- Code labels come from the DfT data guide; `-1` / unknown values are excluded from charts.
