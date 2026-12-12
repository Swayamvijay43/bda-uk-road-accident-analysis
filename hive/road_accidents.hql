-- Step 4 - Hive: external tables, managed ORC tables partitioned by year, analysis queries.
-- Run via scripts/04_hive.sh, which passes:
--   DS   = sample | full           (one database per dataset, for the scale test)
--   SRC  = HDFS dir holding collisions/, vehicles/, casualties/
--   LOOK = HDFS dir holding the lookup folders
--   OUT  = LOCAL absolute dir for query results (CSV, read by charts/make_charts.py)

CREATE DATABASE IF NOT EXISTS road_${hivevar:DS};
USE road_${hivevar:DS};

-- ---------------------------------------------------------------------------
-- 1. External tables over the cleaned CSVs (dropping them keeps the HDFS files)
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS collisions_ext;
CREATE EXTERNAL TABLE collisions_ext (
    collision_index STRING, year INT, month INT, day_of_week INT, hour INT,
    police_force INT, severity INT, num_vehicles INT, num_casualties INT,
    road_type INT, speed_limit INT, light INT, weather INT, surface INT, urban_rural INT)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
STORED AS TEXTFILE LOCATION '${hivevar:SRC}/collisions';

DROP TABLE IF EXISTS casualties_ext;
CREATE EXTERNAL TABLE casualties_ext (
    collision_index STRING, year INT, vehicle_ref INT, casualty_ref INT,
    casualty_class INT, sex INT, age INT, age_band INT, severity INT, casualty_type INT)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
STORED AS TEXTFILE LOCATION '${hivevar:SRC}/casualties';

DROP TABLE IF EXISTS vehicles_ext;
CREATE EXTERNAL TABLE vehicles_ext (
    collision_index STRING, year INT, vehicle_ref INT, vehicle_type INT,
    driver_age INT, driver_sex INT)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
STORED AS TEXTFILE LOCATION '${hivevar:SRC}/vehicles';

-- Lookup tables (code -> label)
DROP TABLE IF EXISTS police_force_lk;
CREATE EXTERNAL TABLE police_force_lk (code INT, label STRING)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ',' LOCATION '${hivevar:LOOK}/police_force';
DROP TABLE IF EXISTS age_band_lk;
CREATE EXTERNAL TABLE age_band_lk (code INT, label STRING)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ',' LOCATION '${hivevar:LOOK}/age_band';
DROP TABLE IF EXISTS weather_lk;
CREATE EXTERNAL TABLE weather_lk (code INT, label STRING)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ',' LOCATION '${hivevar:LOOK}/weather';
DROP TABLE IF EXISTS surface_lk;
CREATE EXTERNAL TABLE surface_lk (code INT, label STRING)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ',' LOCATION '${hivevar:LOOK}/road_surface';
DROP TABLE IF EXISTS day_lk;
CREATE EXTERNAL TABLE day_lk (code INT, label STRING)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ',' LOCATION '${hivevar:LOOK}/day_of_week';

-- ---------------------------------------------------------------------------
-- 2. Managed ORC tables, partitioned by year (dynamic partitioning)
-- ---------------------------------------------------------------------------
SET hive.exec.dynamic.partition = true;
SET hive.exec.dynamic.partition.mode = nonstrict;

DROP TABLE IF EXISTS collisions_orc;
CREATE TABLE collisions_orc (
    collision_index STRING, month INT, day_of_week INT, hour INT,
    police_force INT, severity INT, num_vehicles INT, num_casualties INT,
    road_type INT, speed_limit INT, light INT, weather INT, surface INT, urban_rural INT)
PARTITIONED BY (year INT)
STORED AS ORC;

INSERT OVERWRITE TABLE collisions_orc PARTITION (year)
SELECT collision_index, month, day_of_week, hour, police_force, severity, num_vehicles,
       num_casualties, road_type, speed_limit, light, weather, surface, urban_rural, year
FROM collisions_ext;

DROP TABLE IF EXISTS casualties_orc;
CREATE TABLE casualties_orc (
    collision_index STRING, vehicle_ref INT, casualty_ref INT, casualty_class INT,
    sex INT, age INT, age_band INT, severity INT, casualty_type INT)
PARTITIONED BY (year INT)
STORED AS ORC;

INSERT OVERWRITE TABLE casualties_orc PARTITION (year)
SELECT collision_index, vehicle_ref, casualty_ref, casualty_class, sex, age, age_band,
       severity, casualty_type, year
FROM casualties_ext;

SHOW PARTITIONS collisions_orc;
DESCRIBE FORMATTED collisions_orc;

-- ---------------------------------------------------------------------------
-- 3. Step 4: rank police forces by number of fatalities each year
--    (join + GROUP BY + aggregation + window function)
-- ---------------------------------------------------------------------------
INSERT OVERWRITE LOCAL DIRECTORY '${hivevar:OUT}/police_fatalities_rank'
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
SELECT year, label AS police_force, fatalities, rnk
FROM (
    SELECT f.year, p.label, f.fatalities,
           RANK() OVER (PARTITION BY f.year ORDER BY f.fatalities DESC) AS rnk
    FROM (
        SELECT k.year, c.police_force, COUNT(*) AS fatalities
        FROM casualties_orc k
        JOIN collisions_orc c ON k.collision_index = c.collision_index AND k.year = c.year
        WHERE k.severity = 1
        GROUP BY k.year, c.police_force
    ) f
    JOIN police_force_lk p ON f.police_force = p.code
) ranked
ORDER BY year, rnk;

-- ---------------------------------------------------------------------------
-- Q1. Hours and days with the most fatal collisions
-- ---------------------------------------------------------------------------
INSERT OVERWRITE LOCAL DIRECTORY '${hivevar:OUT}/q1_fatal_day_hour'
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
SELECT c.day_of_week, d.label AS day, c.hour, COUNT(*) AS fatal_collisions
FROM collisions_orc c
JOIN day_lk d ON c.day_of_week = d.code
WHERE c.severity = 1 AND c.hour BETWEEN 0 AND 23
GROUP BY c.day_of_week, d.label, c.hour
ORDER BY c.day_of_week, c.hour;

-- ---------------------------------------------------------------------------
-- Q2. Weather and road surface vs collision severity
-- ---------------------------------------------------------------------------
INSERT OVERWRITE LOCAL DIRECTORY '${hivevar:OUT}/q2_severity_by_weather'
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
SELECT w.label AS weather,
       COUNT(*) AS collisions,
       SUM(CASE WHEN c.severity = 1 THEN 1 ELSE 0 END) AS fatal,
       SUM(CASE WHEN c.severity = 2 THEN 1 ELSE 0 END) AS serious,
       ROUND(100 * SUM(CASE WHEN c.severity = 1 THEN 1 ELSE 0 END) / COUNT(*), 2) AS fatal_pct,
       ROUND(100 * SUM(CASE WHEN c.severity <= 2 THEN 1 ELSE 0 END) / COUNT(*), 2) AS ksi_pct
FROM collisions_orc c
JOIN weather_lk w ON c.weather = w.code
GROUP BY w.label
ORDER BY fatal_pct DESC;

INSERT OVERWRITE LOCAL DIRECTORY '${hivevar:OUT}/q2_severity_by_surface'
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
SELECT s.label AS surface,
       COUNT(*) AS collisions,
       SUM(CASE WHEN c.severity = 1 THEN 1 ELSE 0 END) AS fatal,
       SUM(CASE WHEN c.severity = 2 THEN 1 ELSE 0 END) AS serious,
       ROUND(100 * SUM(CASE WHEN c.severity = 1 THEN 1 ELSE 0 END) / COUNT(*), 2) AS fatal_pct,
       ROUND(100 * SUM(CASE WHEN c.severity <= 2 THEN 1 ELSE 0 END) / COUNT(*), 2) AS ksi_pct
FROM collisions_orc c
JOIN surface_lk s ON c.surface = s.code
GROUP BY s.label
ORDER BY fatal_pct DESC;

-- ---------------------------------------------------------------------------
-- Q4. Casualty age group at the highest risk (share of casualties killed / KSI)
-- ---------------------------------------------------------------------------
INSERT OVERWRITE LOCAL DIRECTORY '${hivevar:OUT}/q4_age_band_risk'
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
SELECT k.age_band, a.label AS age_group,
       COUNT(*) AS casualties,
       SUM(CASE WHEN k.severity = 1 THEN 1 ELSE 0 END) AS killed,
       ROUND(100 * SUM(CASE WHEN k.severity = 1 THEN 1 ELSE 0 END) / COUNT(*), 2) AS killed_pct,
       ROUND(100 * SUM(CASE WHEN k.severity <= 2 THEN 1 ELSE 0 END) / COUNT(*), 2) AS ksi_pct
FROM casualties_orc k
JOIN age_band_lk a ON k.age_band = a.code
WHERE k.age_band > 0
GROUP BY k.age_band, a.label
ORDER BY k.age_band;

-- ---------------------------------------------------------------------------
-- Q5. Police forces with the most casualties per 1,000 collisions
-- ---------------------------------------------------------------------------
-- On the full data Hive turns this join into an in-memory map join whose local
-- task runs out of memory (return code 3); a normal shuffle join works.
SET hive.auto.convert.join = false;
INSERT OVERWRITE LOCAL DIRECTORY '${hivevar:OUT}/q5_police_casualties_per_1000'
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
SELECT p.label AS police_force, a.collisions, k.casualties, k.fatalities,
       ROUND(1000 * k.casualties / a.collisions, 1) AS casualties_per_1000
FROM (SELECT police_force, COUNT(*) AS collisions
      FROM collisions_orc GROUP BY police_force) a
JOIN (SELECT c.police_force, COUNT(*) AS casualties,
             SUM(CASE WHEN k.severity = 1 THEN 1 ELSE 0 END) AS fatalities
      FROM casualties_orc k
      JOIN collisions_orc c ON k.collision_index = c.collision_index AND k.year = c.year
      GROUP BY c.police_force) k ON a.police_force = k.police_force
JOIN police_force_lk p ON a.police_force = p.code
ORDER BY casualties_per_1000 DESC;
