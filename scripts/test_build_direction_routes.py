import io
import os
import sys
import unittest
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_direction_routes as b  # noqa: E402


def gtfs(trips, stop_times, stops=()):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        zf.writestr("stops.txt", "stop_id,stop_lat,stop_lon\n" + "".join(f"{i},{a},{o}\n" for i, a, o in stops))
        zf.writestr("trips.txt", "route_id,trip_id,direction_id\n" + "".join(f"{r},{t},{d}\n" for r, t, d in trips))
        zf.writestr("stop_times.txt", "trip_id,stop_id,stop_sequence\n"
                    + "".join(f"{t},{s},{n}\n" for t, s, n in stop_times))
    return buf.getvalue()


# A 2 train runs 227 -> 247 (south, ends at Flatbush) and 247 -> 227 (north, starts there).
SUBWAY = gtfs(
    [("2", "s1", "1"), ("2", "n1", "0"), ("6X", "x1", "0")],
    [("s1", "227S", 1), ("s1", "247S", 2), ("n1", "247N", 1), ("n1", "227N", 2),
     ("x1", "601N", 1), ("x1", "602N", 2)],
)


class DirectionRoutesTests(unittest.TestCase):
    def test_subway_terminal_departs_one_way(self):
        out = b.subway_departures(SUBWAY)
        self.assertEqual(out["247"], {"N": {"2"}, "S": set(), "end": {"2"}})
        self.assertEqual(out["227"], {"N": set(), "S": {"2"}, "end": {"2"}})  # n1 ends at 227, s1 starts there

    def test_subway_aliases_express_routes(self):
        self.assertEqual(b.subway_departures(SUBWAY)["601"]["N"], {"6"})

    def test_mnr_north_means_toward_grand_central(self):
        data = gtfs([("1", "in", "0"), ("1", "out", "1")],
                    [("in", "9", 1), ("in", "1", 2), ("out", "1", 1), ("out", "9", 2)])
        out = b.rail_departures("mnr", data)
        self.assertEqual(out["1"], {"N": set(), "S": {"HUD"}, "end": {"HUD"}})
        self.assertEqual(out["9"], {"N": {"HUD"}, "S": set(), "end": {"HUD"}})

    def test_mnr_shuttle_ending_nearer_grand_central_is_north(self):
        # Waterbury (172) -> Bridgeport (140) heads to the city though it never reaches Grand Central.
        data = gtfs([("6", "in", "0"), ("6", "out", "1")],
                    [("in", "172", 1), ("in", "140", 2), ("out", "140", 1), ("out", "172", 2)],
                    [("1", 40.752998, -73.977056), ("140", 41.178677, -73.187076), ("172", 41.552728, -73.046126)])
        out = b.rail_departures("mnr", data)
        self.assertEqual(out["172"]["N"], {"WAT"})
        self.assertEqual(out["140"]["S"], {"WAT"})

    def test_lirr_north_is_direction_id_1(self):
        data = gtfs([("1", "w", "1"), ("1", "e", "0")],
                    [("w", "102", 1), ("w", "237", 2), ("e", "237", 1), ("e", "102", 2)])
        out = b.rail_departures("lirr", data)
        self.assertEqual(out["237"], {"N": set(), "S": {"BAB"}, "end": {"BAB"}})

    def test_apply_writes_only_short_directions(self):
        stations = [
            {"id": "a", "stopIDs": ["247"], "routes": ["2", "5"]},
            {"id": "b", "stopIDs": ["227"], "routes": ["2", "3"], "northRoutes": ["2"]},
        ]
        deps = {"247": {"N": {"2", "5", "Night"}, "S": set(), "end": {"2", "5"}},
                "227": {"N": {"2", "3"}, "S": {"2", "3"}, "end": set()}}
        b.apply(stations, deps)
        self.assertEqual(stations[0]["northRoutes"] if "northRoutes" in stations[0] else None, None)
        self.assertEqual(stations[0]["southRoutes"], [])
        self.assertNotIn("northRoutes", stations[1])  # stale key removed when every route departs
        self.assertNotIn("southRoutes", stations[1])

    def test_apply_keeps_a_route_that_only_skips_the_stop(self):
        # 7 trains skipping 69 St northbound during work: no 7 trip ends there, so it isn't a terminal.
        stations = [{"id": "d", "stopIDs": ["711"], "routes": ["7"]}]
        b.apply(stations, {"711": {"N": set(), "S": {"7"}, "end": set()}})
        self.assertNotIn("northRoutes", stations[0])

    def test_apply_leaves_stations_without_gtfs_data(self):
        stations = [{"id": "c", "stopIDs": ["X"], "routes": ["1"]}]
        b.apply(stations, {})
        self.assertEqual(stations, [{"id": "c", "stopIDs": ["X"], "routes": ["1"]}])


if __name__ == "__main__":
    unittest.main()
