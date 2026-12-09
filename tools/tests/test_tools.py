"""Tests des outils Python : python3 -m unittest discover -s tools/tests"""
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import simlib  # noqa: E402
import sweep  # noqa: E402
import validate_data  # noqa: E402


class RngTest(unittest.TestCase):
    def test_reference_sequence_matches_gdscript(self):
        # Même séquence que tests/test_rng.gd::test_reference_sequence.
        r = simlib.SimRng(42)
        self.assertEqual([r.next_u32() for _ in range(5)],
                         [11355432, 2836018348, 476557059, 3648046016, 3759983556])

    def test_zero_seed(self):
        self.assertNotEqual(simlib.SimRng(0).next_u32(), 0)


class ValidateTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        shutil.copytree(simlib.DATA_DIR, self.tmp / "data")
        self.data = self.tmp / "data"

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def _edit(self, name, fn):
        p = self.data / name
        obj = json.loads(p.read_text(encoding="utf-8"))
        obj = fn(obj) or obj
        p.write_text(json.dumps(obj), encoding="utf-8")

    def test_shipped_data_valid(self):
        errors, report = validate_data.validate(simlib.DATA_DIR)
        self.assertEqual(errors, [])
        self.assertEqual(len(report["vertical_slice"]), 9)

    def test_unknown_strain_reference(self):
        self._edit("differentiation.json", lambda d: d["agar"].append("ghost"))
        errors, _ = validate_data.validate(self.data)
        self.assertTrue(any("ghost" in e for e in errors), errors)

    def test_unreachable_objective_detected(self):
        # Sans la mutation qui débloque la souche cellulolytique, digest_paper est impossible.
        self._edit("mutations.json", lambda d: [dict(m, requires=[]) for m in d if m["id"] != "cellulases"])
        self._edit("strains.json", lambda d: [dict(s, requires="thick_cords") if s["id"] == "cellulolytic" else s for s in d])
        errors, _ = validate_data.validate(self.data)
        self.assertTrue(any("digest_paper" in e for e in errors), errors)

    def test_walled_off_terrain_detected(self):
        def wall_water(room):
            room["tiles"] = [row.replace("W", "#") for row in room["tiles"]]
        self._edit("rooms/bench_room.json", wall_water)
        errors, _ = validate_data.validate(self.data)
        self.assertTrue(any("reach_water" in e for e in errors), errors)

    def test_climbing_requires_climb_resource(self):
        # Sans voie produisant l'EPS, impossible de remonter : étagère et papier inaccessibles.
        self._edit("pathways.json", lambda d: d.clear())
        errors, _ = validate_data.validate(self.data)
        joined = " ".join(errors)
        for oid in ("make_eps", "reach_shelf", "digest_paper"):
            self.assertIn(oid, joined)
        self.assertNotIn("reach_water", joined)

    def test_duct_is_the_only_way_upstairs(self):
        def no_link(b):
            b["links"] = []
        self._edit("buildings/vertical_slice.json", no_link)
        errors, _ = validate_data.validate(self.data)
        joined = " ".join(errors)
        self.assertIn("reach_cold_room", joined)
        self.assertIn("digest_starch", joined)

    def test_overlapping_rooms_detected(self):
        def overlap(b):
            b["rooms"][1]["offset"] = [0, 5]
        self._edit("buildings/vertical_slice.json", overlap)
        errors, _ = validate_data.validate(self.data)
        self.assertTrue(any("superposées" in e for e in errors), errors)

    def test_amylases_needs_cellulases_points(self):
        # Amylases trop chère pour les points disponibles : l'amidon devient inatteignable.
        def pricey(ms):
            for m in ms:
                if m["id"] == "amylases":
                    m["cost"] = 50
        self._edit("mutations.json", pricey)
        errors, _ = validate_data.validate(self.data)
        self.assertTrue(any("digest_starch" in e for e in errors), errors)

    def test_mutation_cycle_detected(self):
        def cycle(ms):
            for m in ms:
                if m["id"] == "thick_cords":
                    m["requires"] = ["climbing_matrix"]
        self._edit("mutations.json", cycle)
        errors, _ = validate_data.validate(self.data)
        self.assertTrue(any("cycle" in e for e in errors), errors)


class ExportFilterTest(unittest.TestCase):
    def test_every_data_file_is_exported(self):
        # Régression : data/buildings/ absent du filtre => jeu exporté inutilisable.
        import fnmatch
        import re
        cfg = (simlib.ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        filters = re.findall(r'^include_filter="([^"]*)"', cfg, re.M)
        self.assertTrue(filters)
        for flt in filters:
            pats = [p.strip() for p in flt.split(",")]
            for f in simlib.DATA_DIR.rglob("*.json"):
                rel = f.relative_to(simlib.ROOT).as_posix()
                self.assertTrue(any(fnmatch.fnmatch(rel, p) and rel.count("/") == p.count("/") for p in pats),
                                f"{rel} non couvert par {flt}")


class SweepPlotTest(unittest.TestCase):
    """Graphiques du balayage sur des données synthétiques (sans Godot)."""

    ROWS = [{"seed": "1", "a": "10.0", "b": "70.5", "reseau": "5", "D_max": "1.2"},
            {"seed": "2", "a": "12.0", "b": "65.0", "reseau": "5", "D_max": "1.3"}]

    def test_chapter_end_and_ids(self):
        ids = sweep.objective_ids(self.ROWS)
        self.assertEqual(ids, ["a", "b"])
        self.assertEqual(sweep.chapter_end(self.ROWS[0], ids), 70.5)
        unreached = dict(self.ROWS[0], b="-1.0")
        self.assertNotEqual(sweep.chapter_end(unreached, ids), sweep.chapter_end(unreached, ids))  # NaN

    def test_plots_are_written(self):
        try:
            import matplotlib  # noqa: F401
        except ImportError:
            self.skipTest("matplotlib absent")
        with tempfile.TemporaryDirectory() as tmp:
            png = Path(tmp) / "t.png"
            sweep.plot_timeline(self.ROWS, ["a", "b"], png)
            self.assertGreater(png.stat().st_size, 1000)
            png2 = Path(tmp) / "s.png"
            sweep.plot_sweep("x", [1.0, 2.0], {1.0: self.ROWS, 2.0: self.ROWS}, ["a", "b"], png2)
            self.assertGreater(png2.stat().st_size, 1000)


if __name__ == "__main__":
    unittest.main()
