-- Step 3 - Pig: fatal collisions by road type and weather; top 10 vehicle types in fatal collisions.
-- Run: pig -param IN=/bda/p1/sample -param LOOK=/bda/p1/lookups -param OUT=/bda/p1/output/sample/pig pig/fatal_analysis.pig
-- Operators used: LOAD, SPLIT, FILTER, FOREACH, GROUP, JOIN, DISTINCT, ORDER, LIMIT, UNION, STORE.
-- Built-in functions: COUNT, ROUND, TRIM.

SET default_parallel 2;

coll = LOAD '$IN/collisions' USING PigStorage(',') AS (
    collision_index:chararray, year:int, month:int, day_of_week:int, hour:int,
    police_force:int, severity:int, num_vehicles:int, num_casualties:int,
    road_type:int, speed_limit:int, light:int, weather:int, surface:int, urban_rural:int);

veh = LOAD '$IN/vehicles' USING PigStorage(',') AS (
    collision_index:chararray, year:int, vehicle_ref:int, vehicle_type:int,
    driver_age:int, driver_sex:int);

road_lk    = LOAD '$LOOK/road_type' USING PigStorage(',') AS (code:int, label:chararray);
weather_lk = LOAD '$LOOK/weather' USING PigStorage(',') AS (code:int, label:chararray);
vtype_lk   = LOAD '$LOOK/vehicle_type' USING PigStorage(',') AS (code:int, label:chararray);

-- Split collisions by severity (1 = Fatal, 2 = Serious, 3 = Slight).
SPLIT coll INTO fatal IF severity == 1, serious IF severity == 2, slight IF severity == 3;

-- ---------------------------------------------------------------------------
-- A. Fatal collisions grouped by road type and weather
-- ---------------------------------------------------------------------------
fatal_rw  = FOREACH fatal GENERATE road_type, weather;
g_rw      = GROUP fatal_rw BY (road_type, weather);
rw_counts = FOREACH g_rw GENERATE FLATTEN(group) AS (road_type, weather), COUNT(fatal_rw) AS n;

rw_j1 = JOIN rw_counts BY road_type LEFT OUTER, road_lk BY code;
rw_l1 = FOREACH rw_j1 GENERATE road_lk::label AS road_label, rw_counts::weather AS weather, rw_counts::n AS n;
rw_j2 = JOIN rw_l1 BY weather LEFT OUTER, weather_lk BY code;
rw_out = FOREACH rw_j2 GENERATE TRIM(rw_l1::road_label) AS road_type,
                                TRIM(weather_lk::label) AS weather,
                                rw_l1::n AS fatal_collisions;
rw_sorted = ORDER rw_out BY fatal_collisions DESC;
STORE rw_sorted INTO '$OUT/fatal_by_road_weather' USING PigStorage(',');

-- ---------------------------------------------------------------------------
-- B. Top 10 vehicle types involved in fatal collisions
-- ---------------------------------------------------------------------------
veh_ok    = FILTER veh BY vehicle_type IS NOT NULL AND vehicle_type != -1;
fatal_ids = FOREACH fatal GENERATE collision_index;
fv        = JOIN fatal_ids BY collision_index, veh_ok BY collision_index;
fv2       = FOREACH fv GENERATE veh_ok::collision_index AS cid, veh_ok::vehicle_type AS vtype;
g_v       = GROUP fv2 BY vtype;
v_counts  = FOREACH g_v {
                ids = DISTINCT fv2.cid;
                GENERATE group AS vtype, COUNT(fv2) AS vehicles, COUNT(ids) AS fatal_collisions;
            };

v_j   = JOIN v_counts BY vtype LEFT OUTER, vtype_lk BY code;
v_out = FOREACH v_j GENERATE TRIM(vtype_lk::label) AS vehicle_type,
                             v_counts::vehicles AS vehicles,
                             v_counts::fatal_collisions AS fatal_collisions;
v_sorted = ORDER v_out BY vehicles DESC;
top10    = LIMIT v_sorted 10;
STORE top10 INTO '$OUT/top10_vehicle_types_fatal' USING PigStorage(',');

-- ---------------------------------------------------------------------------
-- C. Severity mix overall (uses all three SPLIT branches)
-- ---------------------------------------------------------------------------
g_all   = GROUP coll ALL;
g_f     = GROUP fatal ALL;
g_se    = GROUP serious ALL;
g_sl    = GROUP slight ALL;
c_all   = FOREACH g_all GENERATE COUNT(coll) AS n;
c_f     = FOREACH g_f   GENERATE 'Fatal'   AS severity, COUNT(fatal)   AS n;
c_se    = FOREACH g_se  GENERATE 'Serious' AS severity, COUNT(serious) AS n;
c_sl    = FOREACH g_sl  GENERATE 'Slight'  AS severity, COUNT(slight)  AS n;
c_union = UNION c_f, c_se, c_sl;
c_pct   = FOREACH c_union GENERATE severity, n, ROUND(1000.0 * n / (double) c_all.n) / 10.0 AS pct;
STORE c_pct INTO '$OUT/severity_mix' USING PigStorage(',');
