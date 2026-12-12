"""Draw the report charts from the Hive / Pig / MapReduce outputs in results/<dataset>/.

Usage: python charts/make_charts.py [full|sample]      (default: full)
Writes PNGs to charts/out/<dataset>/.
"""
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

DS = sys.argv[1] if len(sys.argv) > 1 else "full"
RES = Path("results") / DS
OUT = Path("charts/out") / DS
OUT.mkdir(parents=True, exist_ok=True)


def read(path, names, sep=","):
    """Read one CSV file, or every part file inside a Hive/Pig output folder."""
    path = RES / path
    files = sorted(p for p in path.iterdir() if p.is_file() and not p.name.startswith((".", "_"))) \
        if path.is_dir() else [path]
    return pd.concat([pd.read_csv(f, sep=sep, header=None, names=names) for f in files], ignore_index=True)


def save(fig, name):
    fig.tight_layout()
    fig.savefig(OUT / name, dpi=150)
    plt.close(fig)
    print("wrote", OUT / name)


# 1. Q1 - fatal collisions by day of week and hour (Hive)
q1 = read("hive/q1_fatal_day_hour", ["dow", "day", "hour", "fatal"])
grid = q1.pivot_table(index=["dow", "day"], columns="hour", values="fatal", fill_value=0)
grid.index = grid.index.get_level_values("day")
fig, ax = plt.subplots(figsize=(12, 4))
im = ax.imshow(grid.values, aspect="auto", cmap="Reds")
ax.set_xticks(range(len(grid.columns)), grid.columns)
ax.set_yticks(range(len(grid.index)), grid.index)
ax.set_xlabel("Hour of day")
ax.set_title("Fatal collisions by day and hour")
fig.colorbar(im, ax=ax, label="Fatal collisions")
save(fig, "q1_fatal_day_hour_heatmap.png")

# 2. Q2 - severity by weather and road surface (Hive)
cols = ["label", "collisions", "fatal", "serious", "fatal_pct", "ksi_pct"]
fig, axes = plt.subplots(1, 2, figsize=(13, 5))
for ax, (path, title) in zip(axes, [("hive/q2_severity_by_weather", "Weather"),
                                    ("hive/q2_severity_by_surface", "Road surface")]):
    d = read(path, cols)
    d = d[~d.label.isin(["Missing", "Unknown"])].sort_values("ksi_pct")
    ax.barh(d.label, d.ksi_pct, label="Killed or seriously injured %")
    ax.barh(d.label, d.fatal_pct, label="Fatal %")
    ax.set_title(f"Collision severity by {title.lower()}")
    ax.set_xlabel("% of collisions")
axes[0].legend(loc="lower right")
save(fig, "q2_severity_weather_surface.png")

# 3. Q3 - top 10 vehicle types in fatal collisions (Pig)
q3 = read("pig/top10_vehicle_types_fatal.csv", ["vehicle_type", "vehicles", "fatal_collisions"])
q3 = q3.sort_values("vehicles")
fig, ax = plt.subplots(figsize=(9, 5))
ax.barh(q3.vehicle_type, q3.vehicles)
ax.set_xlabel("Vehicles involved in fatal collisions")
ax.set_title("Top 10 vehicle types in fatal collisions")
save(fig, "q3_top10_vehicle_types.png")

# 4. Q4 - risk by casualty age group (Hive)
q4 = read("hive/q4_age_band_risk", ["band", "age_group", "casualties", "killed", "killed_pct", "ksi_pct"])
q4 = q4.sort_values("band")
fig, ax1 = plt.subplots(figsize=(10, 5))
ax1.bar(q4.age_group, q4.casualties, color="lightgray", label="Casualties")
ax1.set_ylabel("Casualties")
ax2 = ax1.twinx()
ax2.plot(q4.age_group, q4.killed_pct, "o-", color="crimson", label="Killed %")
ax2.set_ylabel("% of casualties killed")
ax1.set_xlabel("Casualty age group")
ax1.set_title("Casualties and fatality rate by age group")
fig.legend(loc="upper right", bbox_to_anchor=(0.9, 0.9))
save(fig, "q4_age_group_risk.png")

# 5. Q5 - casualties per 1,000 collisions by police force (Hive)
q5 = read("hive/q5_police_casualties_per_1000",
          ["force", "collisions", "casualties", "fatalities", "per_1000"])
top = q5.sort_values("per_1000", ascending=False).head(15).iloc[::-1]
fig, ax = plt.subplots(figsize=(9, 6))
ax.barh(top.force, top.per_1000)
ax.set_xlabel("Casualties per 1,000 collisions")
ax.set_title("Top 15 police forces: casualties per 1,000 collisions")
save(fig, "q5_police_casualties_per_1000.png")

# 6. MapReduce job 1 - collisions per year and per hour
years = read("mr_by_year.tsv", ["key", "n"], sep="\t")
hours = read("mr_by_hour.tsv", ["key", "n"], sep="\t")
fig, (a, b) = plt.subplots(1, 2, figsize=(13, 4))
a.bar(years.key.str[2:], years.n)
a.set_title("Collisions per year (MapReduce)")
b.bar(hours.key.str[2:], hours.n)
b.set_title("Collisions per hour of day (MapReduce)")
b.set_xlabel("Hour")
save(fig, "mr_collisions_year_hour.png")
