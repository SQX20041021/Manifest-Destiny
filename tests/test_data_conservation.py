"""Task #12 data-conservation regressions.

Covers:
  * build_world population/building split apportionment (largest remainder, sum conserved)
  * enrich_resources parent-capacity allocation (deposits / arable / historical buildings)
  * conservative repair pass over assets/data/world.json (splits only, geometry untouched)
  * scenarios_data.gd 1836 tech lists: era <= 2 and prerequisite-closed

Run:  python tests/test_data_conservation.py
"""

from __future__ import annotations

import copy
import importlib.util
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "tools"
if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))

import build_world as bw  # noqa: E402
import enrich_resources as er  # noqa: E402
from world_spec import locate_game_root  # noqa: E402

WORLD_JSON = ROOT / "assets" / "data" / "world.json"
SCENARIOS_GD = ROOT / "scripts" / "data" / "scenarios_data.gd"
GAME_DATA_GD = ROOT / "scripts" / "game_data.gd"

_SPEC = importlib.util.spec_from_file_location("sync_scenarios_for_data_test", TOOLS / "sync_scenarios.py")
sync_scenarios = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(sync_scenarios)


def _load_world() -> dict:
    return json.loads(WORLD_JSON.read_text(encoding="utf-8"))


def _parent_of(r: dict) -> str:
    return r.get("parent_state") or r["id"].split("__")[0]


def _group_by_parent(regions: list[dict]) -> dict[str, list[dict]]:
    out: dict[str, list[dict]] = {}
    for r in regions:
        out.setdefault(_parent_of(r), []).append(r)
    return out


def _parse_techs() -> dict[str, dict]:
    """Read-only parse of the technology data file (era + reqs)."""
    techs: dict[str, dict] = {}
    src = GAME_DATA_GD
    tech_file = GAME_DATA_GD.parent / "data" / "tech_data.gd"
    if tech_file.exists():
        src = tech_file
    for line in src.read_text(encoding="utf-8").splitlines():
        m = re.match(r'^\t"([a-z0-9_]+)":\s*\{.*"era":\s*(\d+).*"reqs":\s*\[([^\]]*)\]', line)
        if m:
            reqs = re.findall(r'"([a-z0-9_]+)"', m.group(3))
            techs[m.group(1)] = {"era": int(m.group(2)), "reqs": reqs}
    return techs


def _parse_scenarios() -> dict:
    text = SCENARIOS_GD.read_text(encoding="utf-8")
    m = re.search(r"const COUNTRY_SCENARIOS\s*:=\s*(\{.*?\n\})", text, re.S)
    assert m, "COUNTRY_SCENARIOS block not found"
    return sync_scenarios._gd_dict_to_json(m.group(1))


_SOURCE_CACHE = None
_SOURCE_LOADED = False


def _source_data():
    global _SOURCE_CACHE, _SOURCE_LOADED
    if _SOURCE_LOADED:
        return _SOURCE_CACHE
    _SOURCE_LOADED = True
    try:
        game_root = locate_game_root()
    except Exception:
        return None
    if not game_root or not Path(game_root).exists():
        return None
    state_res = er.parse_state_regions(Path(game_root))
    hist_blds = er.parse_history_buildings(Path(game_root))
    culture_rel, _, _ = bw._parse_cultures_and_localizations(Path(game_root))
    pops, _ = bw._parse_pops(Path(game_root), culture_rel)
    _SOURCE_CACHE = (state_res, hist_blds, pops)
    return _SOURCE_CACHE


class ApportionmentTests(unittest.TestCase):
    def test_largest_remainder_conserves_sum(self) -> None:
        cases = [
            (10000, [0.9, 0.1]),
            (10000, [0.5, 0.5]),
            (10, [1, 1, 1]),
            (7, [0.2, 0.3, 0.5]),
            (1234567, [0.11, 0.23, 0.66]),
            (0, [0.4, 0.6]),
            (5000, [0.0, 1.0]),
        ]
        for total, shares in cases:
            alloc = bw.apportion_largest_remainder(total, shares)
            self.assertEqual(sum(alloc), total, (total, shares, alloc))
            self.assertTrue(all(a >= 0 for a in alloc))

    def test_zero_share_gets_zero(self) -> None:
        alloc = bw.apportion_largest_remainder(10000, [0.0, 0.5, 0.5])
        self.assertEqual(alloc[0], 0)
        self.assertEqual(sum(alloc), 10000)

    def test_regression_10000_split_not_inflated(self) -> None:
        # Old bug: max(5000, floor) turned 10000 -> 9000 + 5000 = 14000.
        alloc = bw.apportion_largest_remainder(10000, [0.9, 0.1])
        self.assertEqual(alloc, [9000, 1000])
        borrowed = bw.enforce_min_by_borrowing(alloc, [0.9, 0.1], 5000)
        self.assertEqual(sum(borrowed), 10000)
        self.assertTrue(all(a >= 5000 for a in borrowed))

    def test_borrowing_never_changes_sum(self) -> None:
        for total, shares in [(8000, [0.9, 0.1]), (12000, [0.7, 0.2, 0.1]), (300, [0.5, 0.5])]:
            alloc = bw.apportion_largest_remainder(total, shares)
            out = bw.enforce_min_by_borrowing(alloc, shares, 5000)
            self.assertEqual(sum(out), total)
            self.assertTrue(all(a >= 0 for a in out))


class EnrichAllocationTests(unittest.TestCase):
    """Synthetic parent with 3 splits: allocation must respect parent capacity."""

    def _fixture(self):
        regions = []
        for rid, pop in [("STATE_X", 0.6), ("STATE_X__a", 0.3), ("STATE_X__b", 0.1)]:
            regions.append({
                "id": rid, "parent_state": "STATE_X", "owner": "TAG",
                "population": pop, "coastal": False,
                "starting_buildings": {"farm": 2},
                "polygons": [[[0, 0], [1, 0], [1, 1], [0, 1]]],
                "neighbors": [],
            })
        state_res = {"STATE_X": {
            "arable_land": 40, "arable_resources": [], "grain_crop": "rice_farm",
            "resources": {"coal": 10, "silver": 6},
            "has_oil_disc": False, "has_rubber_disc": False, "has_gold_disc": False,
        }}
        hist_blds = {("STATE_X", "TAG"): {"silver_mine": 2, "banana_plantation": 3}}
        return regions, state_res, hist_blds

    def test_deposits_and_arable_within_parent_capacity(self) -> None:
        regions, state_res, hist_blds = self._fixture()
        er.enrich_regions(regions, state_res, hist_blds)
        self.assertLessEqual(sum(r["resources"].get("coal", 0) for r in regions), 10)
        self.assertLessEqual(sum(r["resources"].get("silver", 0) for r in regions), 6)
        self.assertLessEqual(sum(r["arable_land"] for r in regions), 40)

    def test_historical_buildings_not_duplicated_per_split(self) -> None:
        regions, state_res, hist_blds = self._fixture()
        er.enrich_regions(regions, state_res, hist_blds)
        self.assertLessEqual(sum(r["starting_buildings"].get("silver_mine", 0) for r in regions), 2)
        self.assertLessEqual(sum(r["starting_buildings"].get("banana_plantation", 0) for r in regions), 3)
        # silver mines must sit where silver capacity exists
        for r in regions:
            self.assertLessEqual(r["starting_buildings"].get("silver_mine", 0), r["resources"].get("silver", 0))


class RepairPassSyntheticTests(unittest.TestCase):
    def _fixture(self):
        world = {"regions": [
            {"id": "STATE_Y", "parent_state": "STATE_Y", "owner": "TAG", "population": 0.012,
             "arable_land": 30, "resources": {"coal": 8, "silver": 4},
             "starting_buildings": {"coal": 6, "silver_mine": 2, "farm": 3},
             "polygons": [[[0, 0], [2, 0], [2, 2], [0, 2]]], "neighbors": ["STATE_Y__s"],
             "center": [1, 1], "name": "Y", "city": "Y"},
            {"id": "STATE_Y__s", "parent_state": "STATE_Y", "owner": "TAG", "population": 0.012,
             "arable_land": 30, "resources": {"coal": 8, "silver": 4},
             "starting_buildings": {"coal": 6, "silver_mine": 2, "farm": 1},
             "polygons": [[[2, 0], [3, 0], [3, 2], [2, 2]]], "neighbors": ["STATE_Y"],
             "center": [2.5, 1], "name": "Y南", "city": "Y南"},
        ]}
        state_res = {"STATE_Y": {"arable_land": 40, "arable_resources": [], "grain_crop": "farm",
                                 "resources": {"coal": 10, "silver": 6},
                                 "has_oil_disc": False, "has_rubber_disc": False, "has_gold_disc": False}}
        hist_blds = {("STATE_Y", "TAG"): {"silver_mine": 2}}
        pops = {("STATE_Y", "TAG"): 12000}
        return world, state_res, hist_blds, pops

    def test_pass_repairs_conservation_and_capacity(self) -> None:
        world, state_res, hist_blds, pops = self._fixture()
        before = copy.deepcopy(world)
        er.conservative_repair_pass(world, state_res, hist_blds, pops)
        rs = world["regions"]
        self.assertEqual(round(sum(r["population"] for r in rs) * 10000), 120)
        self.assertLessEqual(sum(r["resources"].get("coal", 0) for r in rs), 10)
        self.assertLessEqual(sum(r["resources"].get("silver", 0) for r in rs), 6)
        self.assertLessEqual(sum(r["arable_land"] for r in rs), 40)
        self.assertLessEqual(sum(r["starting_buildings"].get("silver_mine", 0) for r in rs), 2)
        self.assertLessEqual(sum(r["starting_buildings"].get("coal", 0) for r in rs), 10)
        for r in rs:
            self.assertLessEqual(r["starting_buildings"].get("coal", 0), r["resources"].get("coal", 0))
        # geometry / identity fields untouched
        for r, b in zip(rs, before["regions"]):
            for k in ("id", "owner", "polygons", "neighbors", "center", "name", "city", "parent_state"):
                self.assertEqual(r[k], b[k], k)

    def test_pass_is_idempotent(self) -> None:
        world, state_res, hist_blds, pops = self._fixture()
        er.conservative_repair_pass(world, state_res, hist_blds, pops)
        snapshot = copy.deepcopy(world)
        changes = er.conservative_repair_pass(world, state_res, hist_blds, pops)
        self.assertEqual(world, snapshot)
        self.assertEqual(sum(changes.values()), 0)


@unittest.skipUnless(_source_data() is not None, "Victoria 3 source data not available")
class WorldJsonConservationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.world = _load_world()
        cls.state_res, cls.hist_blds, cls.pops = _source_data()
        cls.by_parent = _group_by_parent(cls.world["regions"])

    def test_split_population_conserved(self) -> None:
        bad = []
        for ps, rs in self.by_parent.items():
            by_owner: dict[str, list[dict]] = {}
            for r in rs:
                by_owner.setdefault(r["owner"], []).append(r)
            for tag, ors in by_owner.items():
                if len(ors) < 2:
                    continue
                base = self.pops.get((ps, tag), 15000)
                base_units = max(120, int(round(base / 100.0)))
                cur = int(round(sum(float(r["population"]) for r in ors) * 10000))
                if cur != base_units:
                    bad.append((ps, tag, cur, base_units))
        self.assertEqual(bad, [], f"split population not conserved: {bad[:10]}")

    def test_parent_resource_capacity(self) -> None:
        bad = []
        for ps, rs in self.by_parent.items():
            caps = self.state_res.get(ps, {}).get("resources", {})
            sums: dict[str, int] = {}
            for r in rs:
                for k, v in r.get("resources", {}).items():
                    sums[k] = sums.get(k, 0) + v
            for k, v in sums.items():
                if v > caps.get(k, 0):
                    bad.append((ps, k, v, caps.get(k, 0)))
        self.assertEqual(bad, [], f"resource over capacity: {bad[:10]}")

    def test_parent_arable_capacity(self) -> None:
        bad = []
        for ps, rs in self.by_parent.items():
            sr = self.state_res.get(ps)
            if not sr:
                continue
            total = sum(r.get("arable_land", 0) for r in rs)
            if total > sr["arable_land"]:
                bad.append((ps, total, sr["arable_land"]))
        self.assertEqual(bad, [], f"arable over capacity: {bad[:10]}")

    def test_split_deposit_buildings_within_capacity(self) -> None:
        bad = []
        for ps, rs in self.by_parent.items():
            if len(rs) < 2:
                continue
            caps = self.state_res.get(ps, {}).get("resources", {})
            sums: dict[str, int] = {}
            for r in rs:
                for k, v in r.get("starting_buildings", {}).items():
                    sums[k] = sums.get(k, 0) + v
            for k, v in sums.items():
                dk = er.DEPOSIT_KEY_MAP.get(k)
                if dk and v > caps.get(dk, 0):
                    bad.append((ps, k, v, caps.get(dk, 0)))
        self.assertEqual(bad, [], f"deposit buildings over capacity: {bad[:10]}")

    def test_no_historical_building_duplication(self) -> None:
        bad = []
        for ps, rs in self.by_parent.items():
            by_owner: dict[str, list[dict]] = {}
            for r in rs:
                by_owner.setdefault(r["owner"], []).append(r)
            for tag, ors in by_owner.items():
                if len(ors) < 2:
                    continue
                hb = self.hist_blds.get((ps, tag), {})
                for k in er.HB_MERGE_KEYS:
                    if hb.get(k, 0) > 0:
                        tot = sum(r.get("starting_buildings", {}).get(k, 0) for r in ors)
                        if tot > hb[k]:
                            bad.append((ps, tag, k, tot, hb[k]))
        self.assertEqual(bad, [], f"historical buildings duplicated: {bad[:10]}")

    def test_repair_pass_idempotent_on_current_world(self) -> None:
        world = _load_world()
        changes = er.conservative_repair_pass(world, self.state_res, self.hist_blds, self.pops)
        self.assertEqual(sum(changes.values()), 0, f"world.json still needs repair: {changes}")


class ScenarioTechEraTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.techs = _parse_techs()
        cls.scenarios = _parse_scenarios()

    def test_tech_catalog_parsed(self) -> None:
        self.assertGreater(len(self.techs), 150)
        self.assertEqual(self.techs["mass_communication"]["era"], 1)
        self.assertEqual(self.techs["mechanization"]["era"], 2)
        self.assertEqual(self.techs["dreadnoughts"]["era"], 4)

    def test_all_starting_techs_era_le_2(self) -> None:
        bad = []
        for tag, scen in self.scenarios.items():
            for t in scen.get("tech", []):
                era = self.techs.get(t, {}).get("era", 99)
                if era > 2:
                    bad.append((tag, t, era))
        self.assertEqual(bad, [], f"era>2 starting techs: {bad[:12]}")

    def test_starting_techs_prerequisite_closed(self) -> None:
        bad = []
        for tag, scen in self.scenarios.items():
            have = set(scen.get("tech", []))
            for t in sorted(have):
                for req in self.techs.get(t, {}).get("reqs", []):
                    if req not in have:
                        bad.append((tag, t, req))
        self.assertEqual(bad, [], f"missing prerequisites: {bad[:12]}")


if __name__ == "__main__":
    unittest.main(verbosity=2)