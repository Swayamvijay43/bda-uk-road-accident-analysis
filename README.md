# BDA End-Sem Project — P1: Road Accident Analysis (UK)

When, where and in what conditions do fatal road collisions happen? This project answers that with Hadoop (HDFS + Java MapReduce), Pig and Hive.

**Dataset:** Department for Transport, *Road Safety Data* — "last 5 years" collision, vehicle and casualty CSVs.
https://www.gov.uk/government/statistics/road-safety-data (Open Government Licence v3.0)

## Layout

| Path | What it is |
|---|---|
| `data/raw/` | Put the 3 downloaded DfT CSVs here (not committed) |
| `data/prepare.py` | Picks the needed columns by header name → clean headerless CSVs + a 5% sample that keeps whole collisions |
| `data/lookups/` | Code → label tables (road type, weather, vehicle type, police force…). Check them against the DfT data guide xlsx on the same page |
| `scripts/01_hdfs.sh` | HDFS dirs, upload, `fsck`, 64 MB block size, replication change |
| `mapreduce/` | Maven project: `AccidentsByYearHour` (Combiner + Partitioner + counters) and `CasualtySeverityJoin` (reduce-side join + count) |
| `pig/fatal_analysis.pig` | Fatal collisions by road type × weather; top 10 vehicle types in fatal collisions; severity mix |
| `hive/road_accidents.hql` | External tables, managed ORC tables partitioned by year, police-force ranking, queries for Q1, Q2, Q4, Q5 |
| `charts/make_charts.py` | Builds 6 PNG charts from `results/` |
| `report/report_template.md` | Report skeleton with a screenshot checklist |

## Run order (Linux / WSL shell with Hadoop, Pig and Hive on `PATH`, from the project root)

```bash
python3 data/prepare.py data/raw data/clean --sample-frac 0.05
(cd mapreduce && mvn package)          # -> mapreduce/target/p1-mapreduce.jar
scripts/01_hdfs.sh
scripts/run_all.sh                     # MR, Pig, Hive on sample, then full; times -> logs/scale_test_times.txt
python3 charts/make_charts.py full
```

Each script logs to `logs/` and copies its results into `results/<sample|full>/`.

## Questions → where the answer comes from

| Question | Source |
|---|---|
| Q1 Hours/days with most fatal collisions | Hive `q1_fatal_day_hour`, MR job 1 |
| Q2 Weather & road surface vs severity | Hive `q2_severity_by_weather`, `q2_severity_by_surface` |
| Q3 Vehicle types in fatal collisions | Pig `top10_vehicle_types_fatal` |
| Q4 Riskiest casualty age group | Hive `q4_age_band_risk` (share of casualties killed / KSI) |
| Q5 Casualties per 1,000 collisions by police force | Hive `q5_police_casualties_per_1000` |
