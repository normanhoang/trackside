#!/usr/bin/python3
"""Add northRoutes / southRoutes to the subway, LIRR and Metro-North station JSON from MTA static GTFS.

A route is left out of a direction at a station only when the station is where that route's
trips end and none of its trips leave toward that direction, so a line's terminal departs one
way. A route that merely skips a stop (e.g. during track work) is kept. A station gets a key
only when some route is missing from that direction (absent = every route). PATH
needs no data: its line keys name the destination (see Station.routes(toward:)).

Run after build_stations.py / build_rail_stations.py.
Usage: build_direction_routes.py [--subway-zip PATH] [--lirr-zip PATH] [--mnr-zip PATH] [--resources DIR]
Without a zip path the feed is downloaded from rrgtfsfeeds.s3.amazonaws.com.
"""
import argparse
import csv
import io
import json
import math
import urllib.request
import zipfile
from collections import defaultdict

from build_rail_stations import RAILROADS

SUBWAY_URL = "https://rrgtfsfeeds.s3.amazonaws.com/gtfs_subway.zip"
DEFAULT_RESOURCES = "TracksideCore/Sources/TracksideCore/Resources"
SUBWAY_ALIASES = {"6X": "6", "7X": "7", "FX": "F", "SS": "SI"}   # as SubwayFeedParser.routeAliases
MNR_GRAND_CENTRAL = "1"


def _table(zf, name):
    with zf.open(name) as f:
        yield from csv.DictReader(io.TextIOWrapper(f, encoding="utf-8-sig"))


def _departures(zip_bytes, route_of, place):
    """{stop: {"N": departing routes, "S": departing routes, "end": routes with trips ending here}}.
    place(stop_id, trip, stop_ids) -> (stop, "N"/"S") or None."""
    zf = zipfile.ZipFile(io.BytesIO(zip_bytes))
    trips = {t["trip_id"]: t for t in _table(zf, "trips.txt")}
    seqs = defaultdict(list)
    for st in _table(zf, "stop_times.txt"):
        seqs[st["trip_id"]].append((int(st["stop_sequence"]), st["stop_id"]))
    out = defaultdict(lambda: {"N": set(), "S": set(), "end": set()})
    for trip_id, seq in seqs.items():
        trip = trips.get(trip_id)
        route = trip and route_of(trip)
        if not route:
            continue
        ids = [s for _, s in sorted(seq)]
        for stop_id in ids[:-1]:   # the last stop is an arrival, not a departure
            where = place(stop_id, trip, ids)
            if where:
                out[where[0]][where[1]].add(route)
        last = place(ids[-1], trip, ids)
        if last:
            out[last[0]]["end"].add(route)
    return out


def subway_departures(zip_bytes):
    """Keyed by parent stop ID; the platform suffix (N/S) is the direction, as in the realtime feed."""
    return _departures(
        zip_bytes,
        lambda t: SUBWAY_ALIASES.get(t["route_id"], t["route_id"]),
        lambda stop, t, ids: (stop[:-1], stop[-1]) if stop[-1:] in ("N", "S") else None)


def _km(a, b):
    """Great-circle distance between (lat, lon) pairs, as StationCatalog.haversine."""
    p1, p2 = math.radians(a[0]), math.radians(b[0])
    dp, dl = p2 - p1, math.radians(b[1] - a[1])
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * 6371 * math.asin(math.sqrt(h))


def rail_departures(mode, zip_bytes):
    """Directions as RailFeedParser. LIRR north = direction_id 1. Metro-North north = ends at Grand Central,
    or ends closer to it than it starts (branch shuttles to Bridgeport, South Norwalk, Stamford)."""
    codes = RAILROADS[mode]["codes"]
    if mode == "mnr":
        zf = zipfile.ZipFile(io.BytesIO(zip_bytes))
        at = {s["stop_id"]: (float(s["stop_lat"]), float(s["stop_lon"])) for s in _table(zf, "stops.txt")}

        def toward_city(ids):
            if ids[-1] == MNR_GRAND_CENTRAL:
                return True
            gct, first, last = at.get(MNR_GRAND_CENTRAL), at.get(ids[0]), at.get(ids[-1])
            return bool(gct and first and last) and _km(last, gct) < _km(first, gct)

        def place(stop, t, ids):
            return stop, "N" if toward_city(ids) else "S"
    else:
        def place(stop, t, ids):
            return stop, "N" if t.get("direction_id") == "1" else "S"
    return _departures(zip_bytes, lambda t: codes.get(t["route_id"]), place)


def apply(stations, departures):
    """Sets or clears northRoutes / southRoutes on each station that has GTFS data (in place)."""
    for s in stations:
        stops = [departures[x] for x in s["stopIDs"] if x in departures]
        if not stops:
            continue
        north = set().union(*(d["N"] for d in stops))
        south = set().union(*(d["S"] for d in stops))
        ends = set().union(*(d["end"] for d in stops))
        for key, dep in (("northRoutes", north), ("southRoutes", south)):
            # Only a route that ends here can be one-way; one the schedule skips or lacks is kept.
            listed = [r for r in s["routes"] if r in dep or r not in ends]
            if listed == s["routes"]:
                s.pop(key, None)
            else:
                s[key] = listed


def _load(path_or_none, url):
    if path_or_none:
        return open(path_or_none, "rb").read()
    return urllib.request.urlopen(url, timeout=120).read()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--subway-zip")
    ap.add_argument("--lirr-zip")
    ap.add_argument("--mnr-zip")
    ap.add_argument("--resources", default=DEFAULT_RESOURCES)
    args = ap.parse_args()
    jobs = [
        ("subway", lambda: subway_departures(_load(args.subway_zip, SUBWAY_URL)), True),
        ("lirr", lambda: rail_departures("lirr", _load(args.lirr_zip, RAILROADS["lirr"]["url"])), False),
        ("mnr", lambda: rail_departures("mnr", _load(args.mnr_zip, RAILROADS["mnr"]["url"])), False),
    ]
    for mode, departures, sort_keys in jobs:
        path = f"{args.resources}/{mode}_stations.json"
        stations = json.load(open(path, encoding="utf-8"))
        apply(stations, departures())
        with open(path, "w", encoding="utf-8") as f:   # same layout as the builders write
            json.dump(stations, f, indent=1, sort_keys=sort_keys, ensure_ascii=False)
            f.write("\n")
        one_way = sum(1 for s in stations if "northRoutes" in s or "southRoutes" in s)
        print(f"{mode}: {one_way} of {len(stations)} stations have a one-way route -> {path}")


if __name__ == "__main__":
    main()
