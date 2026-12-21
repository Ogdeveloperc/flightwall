#!/usr/bin/env python3
"""Builds Sources/Flightwall/Airfields/airfields.json from OurAirports (public domain).

Usage: build-airfields.py airports.csv runways.csv
Data: https://davidmegginson.github.io/ourairports-data/ (airports.csv, runways.csv)
Keeps large and medium airports with their open runways that have both end coordinates.
"""
import csv, json, sys, os

airports_csv, runways_csv = sys.argv[1], sys.argv[2]
keep = {}
with open(airports_csv, newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        if row["type"] in ("large_airport", "medium_airport"):
            keep[row["id"]] = {
                "c": row["iata_code"] or row["icao_code"] or row["ident"],
                "la": round(float(row["latitude_deg"]), 4),
                "lo": round(float(row["longitude_deg"]), 4),
                "r": [],
            }
with open(runways_csv, newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        a = keep.get(row["airport_ref"])
        if not a or row["closed"] == "1":
            continue
        try:
            ends = [float(row[k]) for k in ("le_latitude_deg", "le_longitude_deg", "he_latitude_deg", "he_longitude_deg")]
        except ValueError:
            continue
        a["r"].append([round(v, 4) for v in ends])
out = [a for a in keep.values()]
dest = os.path.join(os.path.dirname(__file__), "..", "Sources", "Flightwall", "Airfields", "airfields.json")
os.makedirs(os.path.dirname(dest), exist_ok=True)
with open(dest, "w") as f:
    json.dump(out, f, separators=(",", ":"))
print(len(out), "airports,", sum(len(a["r"]) for a in out), "runways,", os.path.getsize(dest), "bytes")
