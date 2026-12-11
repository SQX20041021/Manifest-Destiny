"""Regression tests: run the real synchronizer only on temporary source copies."""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import re
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "sync_scenarios_under_test", ROOT / "tools" / "sync_scenarios.py"
)
sync_scenarios = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(sync_scenarios)


class SyncScenariosTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory(prefix="manifest-content-audit-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.world_path = self.root / "world.json"
        self.scenarios_path = self.root / "scenarios_data.gd"
        self.game_data_path = self.root / "game_data.gd"
        for source, target in (
            (sync_scenarios.WORLD_PATH, self.world_path),
            (sync_scenarios.SCENARIOS_PATH, self.scenarios_path),
            (sync_scenarios.GAME_DATA_PATH, self.game_data_path),
        ):
            shutil.copy2(source, target)
        paths = patch.multiple(
            sync_scenarios,
            ROOT=self.root,
            WORLD_PATH=self.world_path,
            SCENARIOS_PATH=self.scenarios_path,
            GAME_DATA_PATH=self.game_data_path,
        )
        paths.start()
        self.addCleanup(paths.stop)

    def read_const(self, name: str) -> dict:
        text = self.scenarios_path.read_text(encoding="utf-8")
        match = re.search(rf"const {name}\s*:=\s*(\{{.*?\n\}})", text, re.S)
        self.assertIsNotNone(match, name)
        return sync_scenarios._gd_dict_to_json(match.group(1))

    def write_const(self, name: str, value: dict) -> None:
        text = self.scenarios_path.read_text(encoding="utf-8")
        block = f"const {name} := " + json.dumps(value, ensure_ascii=False, indent=2)
        text, count = re.subn(
            rf"const {name}\s*:=\s*\{{.*?\n\}}", lambda _: block, text, flags=re.S
        )
        self.assertEqual(count, 1)
        self.scenarios_path.write_text(text, encoding="utf-8")

    def synchronize(self) -> bytes:
        # ROOT is patched too: main() must never resolve an output in the project.
        self.assertEqual(sync_scenarios.SCENARIOS_PATH.parent, self.root)
        with contextlib.redirect_stdout(io.StringIO()):
            sync_scenarios.main()
        return self.scenarios_path.read_bytes()

    def test_current_source_is_idempotent(self) -> None:
        first = self.synchronize()
        self.assertEqual(self.synchronize(), first)

    def test_hannover_brunswick_relation_does_not_create_brazil_relation(self) -> None:
        relations = self.read_const("RELATION_SEEDS")
        relations["HAN"]["BRA"] = 73
        relations["HAN"].pop("BRZ", None)
        self.write_const("RELATION_SEEDS", relations)
        world = json.loads(self.world_path.read_text(encoding="utf-8"))
        world["meta"]["diplomacy_relations"]["HAN"].pop("BRZ", None)
        self.world_path.write_text(json.dumps(world, ensure_ascii=False), encoding="utf-8")
        for run in range(2):
            self.synchronize()
            actual = self.read_const("RELATION_SEEDS")["HAN"]
            with self.subTest(run=run, target="BRA"):
                self.assertEqual(actual["BRA"], 73)
            with self.subTest(run=run, target="BRZ"):
                self.assertNotIn("BRZ", actual)

    def test_existing_brazil_relation_stays_distinct_from_brunswick(self) -> None:
        relations = self.read_const("RELATION_SEEDS")
        relations["HAN"]["BRA"] = 73
        relations["HAN"]["BRZ"] = -17
        self.write_const("RELATION_SEEDS", relations)
        for run in range(2):
            self.synchronize()
            actual = self.read_const("RELATION_SEEDS")["HAN"]
            with self.subTest(run=run, target="BRA"):
                self.assertEqual(actual["BRA"], 73)
            with self.subTest(run=run, target="BRZ"):
                self.assertEqual(actual["BRZ"], -17)

    def test_relation_source_tags_stay_distinct(self) -> None:
        relations = self.read_const("RELATION_SEEDS")
        relations["BRA"]["HAN"] = 71
        relations["BRZ"]["HAN"] = -19
        self.write_const("RELATION_SEEDS", relations)
        for run in range(2):
            self.synchronize()
            actual = self.read_const("RELATION_SEEDS")
            with self.subTest(run=run, source="BRA"):
                self.assertEqual(actual["BRA"]["HAN"], 71)
            with self.subTest(run=run, source="BRZ"):
                self.assertEqual(actual["BRZ"]["HAN"], -19)

    def test_brunswick_and_brazil_keep_their_own_curated_scenarios(self) -> None:
        scenarios = self.read_const("COUNTRY_SCENARIOS")
        # Distinguish countries even when their current curated defaults coincide.
        expected = {
            "BRA": {
                "authority": 71.0,
                "influence": 43.0,
                "treasury": 1700000.0,
                "investment_pool": 170000.0,
                "group_bias": {"工业家": 1.31},
                "group_approval": {"小市民": 3},
            },
            "BRZ": {
                "authority": 82.0,
                "influence": 54.0,
                "treasury": 2800000.0,
                "investment_pool": 280000.0,
                "group_bias": {"地主": 1.42},
                "group_approval": {"乡村民众": -2},
            },
        }
        for tag, values in expected.items():
            scenarios[tag].update(values)
        self.write_const("COUNTRY_SCENARIOS", scenarios)
        for run in range(2):
            self.synchronize()
            actual = self.read_const("COUNTRY_SCENARIOS")
            for tag, values in expected.items():
                for field, value in values.items():
                    with self.subTest(run=run, country=tag, field=field):
                        self.assertEqual(actual[tag][field], value)
                with self.subTest(run=run, country=tag, field="regions"):
                    # Levels are synchronized from world.json, not frozen scenario data.
                    self.assertEqual(set(actual[tag]["regions"]), set(scenarios[tag]["regions"]))


    def test_1836_tech_era_and_prereq_closure(self) -> None:
        # Inject an anachronistic era-5 tech plus a era-3 tech into a country; sync must drop them.
        scenarios = self.read_const("COUNTRY_SCENARIOS")
        scenarios["GBR"]["tech"] = list(scenarios["GBR"].get("tech", [])) + ["mass_communication", "central_banking"]
        self.write_const("COUNTRY_SCENARIOS", scenarios)
        self.synchronize()
        meta = sync_scenarios._tech_meta()
        actual = self.read_const("COUNTRY_SCENARIOS")
        for cid, spec in actual.items():
            techs = spec.get("tech", [])
            for t in techs:
                with self.subTest(country=cid, tech=t):
                    self.assertLessEqual(meta.get(t, {}).get("era", 1), 2)
            for t in techs:
                for r in meta.get(t, {}).get("reqs", []):
                    with self.subTest(country=cid, tech=t, req=r):
                        self.assertIn(r, techs)


if __name__ == "__main__":
    unittest.main(verbosity=2)
