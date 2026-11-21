import csv
import io
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_stations  # noqa: E402

HEADER = ("GTFS Stop ID,Station ID,Complex ID,Division,Line,Stop Name,Borough,CBD,Daytime Routes,"
          "Structure,GTFS Latitude,GTFS Longitude,North Direction Label,South Direction Label\n")
TIMES_SQ = HEADER + (
    "127,611,611,IRT,Broadway - 7Av,Times Sq-42 St,M,true,1 2 3,Subway,40.75529,-73.987495,Uptown,Downtown\n"
    "725,611,611,IRT,Flushing,Times Sq-42 St,M,true,7,Subway,40.755477,-73.987691,Queens,Hudson Yards\n"
    "R16,611,611,BMT,Broadway - Brighton,Times Sq-42 St,M,true,N Q R W,Subway,40.754672,-73.986754,Uptown,Downtown\n"
    "902,611,611,IRT,Lexington - Shuttle,Times Sq-42 St,M,true,S,Subway,40.755983,-73.986229,Last Stop,Grand Central\n"
)


def rows(text):
    return list(csv.DictReader(io.StringIO(text)))


class BuildStationsTests(unittest.TestCase):
    def test_times_sq_groups_into_one_station(self):
        stations = build_stations.build(rows(TIMES_SQ))
        self.assertEqual(len(stations), 1)
        s = stations[0]
        self.assertEqual(s["id"], "complex-611")
        self.assertEqual(set(s["stopIDs"]), {"127", "725", "R16", "902"})
        self.assertEqual(s["routes"], ["1", "2", "3", "7", "GS", "N", "Q", "R", "W"])
        self.assertEqual(s["name"], "Times Sq-42 St")
        self.assertAlmostEqual(s["latitude"], 40.755355, places=5)

    def test_labels_from_row_with_most_routes_and_per_stop_map(self):
        s = build_stations.build(rows(TIMES_SQ))[0]
        self.assertEqual((s["northLabel"], s["southLabel"]), ("Uptown", "Downtown"))
        self.assertEqual(s["stopLabels"]["725"], ["Queens", "Hudson Yards"])
        self.assertEqual(s["stopLabels"]["902"], ["Last Stop", "Grand Central"])

    def test_route_mapping(self):
        self.assertEqual(build_stations.map_route("SIR", "Staten Island Railway"), "SI")
        self.assertEqual(build_stations.map_route("S", "Rockaway"), "H")
        self.assertEqual(build_stations.map_route("S", "Franklin Shuttle"), "FS")
        self.assertEqual(build_stations.map_route("S", "Broadway - Brighton"), "FS")
        self.assertEqual(build_stations.map_route("A", "8th Av - Fulton St"), "A")

    def test_most_common_name_wins(self):
        extra = "A27,611,611,IND,8th Av - Fulton St,42 St-Port Authority Bus Terminal,M,true,A C E,Subway,40.757308,-73.989735,Uptown,Downtown\n"
        s = build_stations.build(rows(TIMES_SQ + extra))[0]
        self.assertEqual(s["name"], "Times Sq-42 St")
        self.assertEqual(len(s["stopIDs"]), 5)


if __name__ == "__main__":
    unittest.main()
