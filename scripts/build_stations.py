#!/usr/bin/python3
"""Generate TracksideCore/Sources/TracksideCore/Resources/subway_stations.json from the MTA stations CSV.

Usage: build_stations.py [--csv PATH] [--out PATH]
Without --csv the CSV is downloaded from data.ny.gov.
"""
import argparse
import csv
import io
import json
import urllib.request
from collections import Counter

URL = "https://data.ny.gov/api/views/39hk-dx4f/rows.csv?accessType=DOWNLOAD"
DEFAULT_OUT = "TracksideCore/Sources/TracksideCore/Resources/subway_stations.json"


def map_route(route, line):
    """Map a CSV Daytime Route to its canonical GTFS-realtime route ID (ruling R1)."""
    if route == "SIR":
        return "SI"
    if route == "S":
        if line == "Lexington - Shuttle":
            return "GS"
        if line == "Rockaway":
            return "H"
        return "FS"  # Franklin Shuttle and D26 Prospect Park
    return route


def row_routes(row):
    return [map_route(r, row["Line"]) for r in row["Daytime Routes"].split()]


def build(rows):
    complexes = {}
    for row in rows:
        complexes.setdefault(row["Complex ID"], []).append(row)
    stations = []
    for cid, group in complexes.items():
        names = Counter(r["Stop Name"] for r in group)
        top = max(names.values())
        name = next(r["Stop Name"] for r in group if names[r["Stop Name"]] == top)
        routes = sorted({x for r in group for x in row_routes(r)})
        best = max(group, key=lambda r: len(row_routes(r)))  # max() keeps the first on ties
        stations.append({
            "id": "complex-" + cid,
            "name": name,
            "mode": "subway",
            "stopIDs": sorted(r["GTFS Stop ID"] for r in group),
            "routes": routes,
            "latitude": round(sum(float(r["GTFS Latitude"]) for r in group) / len(group), 6),
            "longitude": round(sum(float(r["GTFS Longitude"]) for r in group) / len(group), 6),
            "northLabel": best["North Direction Label"],
            "southLabel": best["South Direction Label"],
            "stopLabels": {r["GTFS Stop ID"]: [r["North Direction Label"], r["South Direction Label"]]
                           for r in group},
        })
    stations.sort(key=lambda s: int(s["id"].split("-")[1]))
    return stations


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv", help="read a local CSV instead of downloading")
    ap.add_argument("--out", default=DEFAULT_OUT)
    args = ap.parse_args()
    if args.csv:
        text = open(args.csv, encoding="utf-8").read()
    else:
        with urllib.request.urlopen(URL, timeout=60) as resp:
            text = resp.read().decode("utf-8")
    stations = build(csv.DictReader(io.StringIO(text)))
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(stations, f, indent=1, sort_keys=True, ensure_ascii=False)
        f.write("\n")
    print(f"wrote {len(stations)} stations to {args.out}")


if __name__ == "__main__":
    main()
