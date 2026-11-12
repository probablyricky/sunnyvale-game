import importlib.util
import json
import math
from pathlib import Path
import unittest

SPEC = importlib.util.spec_from_file_location("import_osm", Path(__file__).resolve().parents[1] / "tools/import_osm.py")
osm = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(osm)


class MapImportTests(unittest.TestCase):
    def test_local_metres_have_north_as_negative_z(self):
        x, z = osm.project(37.001, -122, [37, -122])
        self.assertAlmostEqual(x, 0)
        self.assertAlmostEqual(z, -111.32)

    def test_long_segment_is_split_at_every_tile_boundary(self):
        pieces = list(osm.split_segment([-510, -5], [510, -5], 250))
        self.assertEqual([p[0] for p in pieces], [(x, -1) for x in range(-3, 3)])
        self.assertAlmostEqual(sum(math.dist(p[1], p[2]) for p in pieces), 1020)
        self.assertTrue(all(math.dist(p[1], p[2]) <= 250 for p in pieces))

    def test_diagonal_segments_preserve_total_length(self):
        pieces = list(osm.split_segment([-300, -320], [640, 570], 250))
        self.assertAlmostEqual(sum(math.dist(p[1], p[2]) for p in pieces), math.dist([-300, -320], [640, 570]))

    def test_clip_segment_and_parallel_outside(self):
        self.assertEqual(osm.clip_segment([-10, 5], [20, 5], [0, 0, 10, 10]), ([0, 5], [10, 5]))
        self.assertIsNone(osm.clip_segment([-10, -2], [20, -2], [0, 0, 10, 10]))

    def test_multipolygon_outer_ways_are_stitched(self):
        rings = osm.join_rings([[1, 2, 3], [1, 4, 3]])
        self.assertEqual(len(rings), 1)
        self.assertEqual(rings[0][0], rings[0][-1])
        self.assertEqual(set(rings[0]), {1, 2, 3, 4})

    def test_conversion_keeps_street_names_strips_business_names(self):
        raw = {"elements": [
            {"type": "node", "id": 1, "lat": 37, "lon": -122.001},
            {"type": "node", "id": 2, "lat": 37, "lon": -121.999},
            {"type": "node", "id": 3, "lat": 37.0002, "lon": -122.0002},
            {"type": "node", "id": 4, "lat": 37.0002, "lon": -122},
            {"type": "node", "id": 5, "lat": 37.0004, "lon": -122},
            {"type": "node", "id": 6, "lat": 37.0004, "lon": -122.0002},
            {"type": "way", "id": 10, "nodes": [1, 2], "tags": {"highway": "residential", "name": "Murphy Avenue"}},
            {"type": "way", "id": 11, "nodes": [3, 4, 5, 6, 3], "tags": {"building": "yes", "building:levels": "4", "brand": "FORBIDDEN_BRAND"}},
        ]}
        manifest, chunks = osm.convert(raw, (36.99, -122.01, 37.01, -121.99))
        self.assertEqual(manifest["stats"]["road_ways"], 1)
        self.assertEqual(manifest["stats"]["buildings"], 1)
        buildings = [b for c in chunks.values() for b in c["buildings"]]
        self.assertEqual(buildings[0]["height"], 12.8)
        self.assertNotIn("FORBIDDEN", json.dumps([manifest, list(chunks.values())]))
        labels = [l for c in chunks.values() for l in c["labels"]]
        self.assertEqual([l["text"] for l in labels], ["Murphy Avenue"])
        self.assertAlmostEqual(abs(manifest["spawn"][1]), 1.8)

    def test_bundled_map_is_real_and_all_manifest_tiles_exist(self):
        root = Path(__file__).resolve().parents[1] / "assets/map"
        manifest = json.loads((root / "manifest.json").read_text())
        self.assertGreater(manifest["stats"]["buildings"], 100)
        self.assertGreater(manifest["stats"]["road_ways"], 100)
        self.assertEqual(len(manifest["source"]["sha256"]), 64)
        for key in manifest["chunks"]:
            data = json.loads((root / "chunks" / f"{key}.json").read_text())
            self.assertIn("roads", data)
            self.assertIn("buildings", data)


if __name__ == "__main__":
    unittest.main()
