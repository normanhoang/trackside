#!/usr/bin/python3
"""Generate LIRR and Metro-North station JSON from MTA static GTFS.

Usage: build_rail_stations.py [--lirr-zip PATH] [--mnr-zip PATH] [--out-dir DIR]
Without a zip path the feed is downloaded from rrgtfsfeeds.s3.amazonaws.com.
One station per stop that at least one trip serves. Route codes must match
RailLines.swift in TracksideCore.
"""
import argparse
import csv
import io
import json
import urllib.request
import zipfile

DEFAULT_OUT_DIR = "TracksideCore/Sources/TracksideCore/Resources"

RAILROADS = {
    "lirr": {
        "url": "https://rrgtfsfeeds.s3.amazonaws.com/gtfslirr.zip",
        "codes": {"1": "BAB", "2": "HEM", "3": "OB", "4": "RON", "5": "MTK", "6": "LB", "7": "FR",
                  "8": "WH", "9": "PW", "10": "PJ", "11": "BP", "12": "CTZ", "13": "GP"},
    },
    "mnr": {
        "url": "https://rrgtfsfeeds.s3.amazonaws.com/gtfsmnr.zip",
        "codes": {"1": "HUD", "2": "HAR", "3": "NH", "4": "NC", "5": "DAN", "6": "WAT"},
    },
}


def read_table(zf, name):
    with zf.open(name) as f:
        return list(csv.DictReader(io.TextIOWrapper(f, encoding="utf-8-sig")))


def build(mode, zip_bytes):
    codes = RAILROADS[mode]["codes"]
    zf = zipfile.ZipFile(io.BytesIO(zip_bytes))
    trip_route = {t["trip_id"]: t["route_id"] for t in read_table(zf, "trips.txt")}
    routes_at = {}
    for st in read_table(zf, "stop_times.txt"):
        code = codes.get(trip_route.get(st["trip_id"], ""))
        if code:
            routes_at.setdefault(st["stop_id"], set()).add(code)
    stations = []
    for s in read_table(zf, "stops.txt"):
        routes = routes_at.get(s["stop_id"])
        if not routes:
            continue
        stations.append({
            "id": f"{mode}-{s['stop_id']}",
            "name": s["stop_name"].strip(),
            "mode": mode,
            "stopIDs": [s["stop_id"]],
            "routes": sorted(routes),
            "latitude": round(float(s["stop_lat"]), 6),
            "longitude": round(float(s["stop_lon"]), 6),
            "northLabel": "To the city",
            "southLabel": "From the city",
            "stopLabels": {},
        })
    stations.sort(key=lambda st: st["name"])
    return stations


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lirr-zip")
    ap.add_argument("--mnr-zip")
    ap.add_argument("--out-dir", default=DEFAULT_OUT_DIR)
    args = ap.parse_args()
    for mode, path in (("lirr", args.lirr_zip), ("mnr", args.mnr_zip)):
        if path:
            data = open(path, "rb").read()
        else:
            data = urllib.request.urlopen(RAILROADS[mode]["url"], timeout=60).read()
        stations = build(mode, data)
        out = f"{args.out_dir}/{mode}_stations.json"
        with open(out, "w") as f:
            json.dump(stations, f, indent=1, ensure_ascii=False)
            f.write("\n")
        print(f"{mode}: {len(stations)} stations -> {out}")


if __name__ == "__main__":
    main()
