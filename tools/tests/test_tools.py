"""Tests des outils Python : python3 -m unittest discover -s tools/tests"""
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import simlib  # noqa: E402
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
        self.assertEqual(len(report["bench_room"]), 6)

    def test_unknown_strain_reference(self):
        self._edit("differentiation.json", lambda d: d["agar"].append("ghost"))
        errors, _ = validate_data.validate(self.data)
        self.assertTrue(any("ghost" in e for e in errors), errors)

    def test_unreachable_objective_detected(self):
        # Sans la mutation qui débloque la souche cellulolytique, digest_paper est impossible.
        self._edit("mutations.json", lambda d: [m for m in d if m["id"] != "cellulases"])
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

    def test_mutation_cycle_detected(self):
        def cycle(ms):
            for m in ms:
                if m["id"] == "thick_cords":
                    m["requires"] = ["climbing_matrix"]
        self._edit("mutations.json", cycle)
        errors, _ = validate_data.validate(self.data)
        self.assertTrue(any("cycle" in e for e in errors), errors)


if __name__ == "__main__":
    unittest.main()
