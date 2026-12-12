"""Turn the three DfT 'last 5 years' CSVs into clean, headerless CSVs with a fixed
column order, plus a sample that keeps whole collisions (all their vehicles and
casualties).

Usage:
    python data/prepare.py <raw_dir> <out_dir> [--sample-frac 0.05]

<raw_dir> must contain the collision, vehicle and casualty CSVs downloaded from
https://www.gov.uk/government/statistics/road-safety-data (file names are matched
by the words 'collision'/'accident', 'vehicle', 'casualty').

Writes:
    <out_dir>/full/{collisions,vehicles,casualties}.csv
    <out_dir>/sample/{collisions,vehicles,casualties}.csv
"""
import argparse
import csv
import random
import sys
from pathlib import Path

# Output column -> accepted source header names (DfT renamed accident_* to collision_* in 2024).
COLLISION_COLS = {
    "collision_index": ["collision_index", "accident_index"],
    "year": ["collision_year", "accident_year"],
    "date": ["date"],
    "day_of_week": ["day_of_week"],
    "time": ["time"],
    "police_force": ["police_force"],
    "severity": ["collision_severity", "accident_severity"],
    "num_vehicles": ["number_of_vehicles"],
    "num_casualties": ["number_of_casualties"],
    "road_type": ["road_type"],
    "speed_limit": ["speed_limit"],
    "light": ["light_conditions"],
    "weather": ["weather_conditions"],
    "surface": ["road_surface_conditions"],
    "urban_rural": ["urban_or_rural_area"],
}
VEHICLE_COLS = {
    "collision_index": ["collision_index", "accident_index"],
    "year": ["collision_year", "accident_year"],
    "vehicle_ref": ["vehicle_reference"],
    "vehicle_type": ["vehicle_type"],
    "driver_age": ["age_of_driver"],
    "driver_sex": ["sex_of_driver"],
}
CASUALTY_COLS = {
    "collision_index": ["collision_index", "accident_index"],
    "year": ["collision_year", "accident_year"],
    "vehicle_ref": ["vehicle_reference"],
    "casualty_ref": ["casualty_reference"],
    "casualty_class": ["casualty_class"],
    "sex": ["sex_of_casualty"],
    "age": ["age_of_casualty"],
    "age_band": ["age_band_of_casualty"],
    "severity": ["casualty_severity"],
    "casualty_type": ["casualty_type"],
}


def find_file(raw_dir, words):
    # Every DfT file name contains "road-casualty-statistics", so drop that before matching.
    def key(p):
        return p.name.lower().replace("road-casualty-statistics", "")
    hits = [p for p in raw_dir.glob("*.csv") if any(w in key(p) for w in words)]
    if len(hits) != 1:
        sys.exit(f"Expected one CSV matching {words} in {raw_dir}, found {[h.name for h in hits]}")
    return hits[0]


def column_indexes(header, spec, path):
    lower = [h.strip().lower() for h in header]
    idx = []
    for out_name, aliases in spec.items():
        found = next((lower.index(a) for a in aliases if a in lower), None)
        if found is None:
            sys.exit(f"{path.name}: no column for '{out_name}' (tried {aliases}).\nHeader: {header}")
        idx.append(found)
    return idx


def transform_collision(row):
    # date dd/mm/yyyy -> month; time HH:MM -> hour. Missing values become -1.
    out = list(row)
    date, time = out[2], out[4]
    out[2] = date.split("/")[1] if date.count("/") == 2 else "-1"
    out[4] = time.split(":")[0] if ":" in time else "-1"
    return out


def convert(path, spec, out_full, out_sample, keep, transform=None):
    """Write selected columns. keep(index) decides whether a row goes to the sample."""
    rows = 0
    with open(path, newline="", encoding="utf-8-sig") as f, \
         open(out_full, "w", newline="") as full, open(out_sample, "w", newline="") as samp:
        reader = csv.reader(f)
        idx = column_indexes(next(reader), spec, path)
        wf, ws = csv.writer(full, lineterminator="\n"), csv.writer(samp, lineterminator="\n")
        for row in reader:
            sel = [row[i].strip().replace(",", " ") for i in idx]
            if transform:
                sel = transform(sel)
            wf.writerow(sel)
            if keep(sel[0]):
                ws.writerow(sel)
            rows += 1
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("raw_dir", type=Path)
    ap.add_argument("out_dir", type=Path)
    ap.add_argument("--sample-frac", type=float, default=0.05)
    ap.add_argument("--seed", type=int, default=42)
    a = ap.parse_args()

    full, sample = a.out_dir / "full", a.out_dir / "sample"
    full.mkdir(parents=True, exist_ok=True)
    sample.mkdir(parents=True, exist_ok=True)
    rng = random.Random(a.seed)
    sampled = set()

    def keep_collision(cid):
        if rng.random() < a.sample_frac:
            sampled.add(cid)
            return True
        return False

    jobs = [
        ("collisions", ["collision", "accident"], COLLISION_COLS, keep_collision, transform_collision),
        ("vehicles", ["vehicle"], VEHICLE_COLS, sampled.__contains__, None),
        ("casualties", ["casualty"], CASUALTY_COLS, sampled.__contains__, None),
    ]
    for name, words, spec, keep, tf in jobs:
        src = find_file(a.raw_dir, words)
        n = convert(src, spec, full / f"{name}.csv", sample / f"{name}.csv", keep, tf)
        print(f"{name}: {n} rows from {src.name}")
    print(f"sampled collisions: {len(sampled)}")


if __name__ == "__main__":
    main()
