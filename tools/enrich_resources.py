"""Offline patcher enriching assets/data/world.json and scripts/data/scenarios_data.gd
with authentic 1836 state resource deposits, silver/gold mines, and grain farm varieties.
Reads state_regions and history/buildings from locate_game_root() without regenerating world_atlas.png.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

from world_spec import BUILDING_MAP, locate_game_root
from build_world import apportion_largest_remainder, enforce_min_by_borrowing

ROOT = Path(__file__).resolve().parent.parent
WORLD_JSON = ROOT / "assets" / "data" / "world.json"
SCENARIOS_GD = ROOT / "scripts" / "data" / "scenarios_data.gd"

# Mirror of game_data.gd DEPOSIT_KEY_MAP: building level -> parent deposit resource key.
DEPOSIT_KEY_MAP = {
    "coal": "coal",
    "iron": "iron",
    "copper": "copper",
    "lead_mine": "lead_mine",
    "sulfur_mine": "sulfur_mine",
    "gold_fields": "gold",
    "gold_mine": "gold",
    "silver_mine": "silver",
    "oil_well": "oil",
    "rubber_plantation": "rubber",
    "logging": "logging",
    "fishing": "fishing",
    "whaling": "whaling",
}

# Historical building keys merged from history/buildings; must be apportioned across
# splits (largest remainder), never backfilled as a full copy into every split.
HB_MERGE_KEYS = ("silver_mine", "gold_mine", "gold_fields", "whaling", "banana_plantation", "food_industries")

SILVER_SEED_STATES = {
    "STATE_POTOSI", "STATE_ZACATECAS", "STATE_GUANAJUATO", "STATE_LIMA", "STATE_SAXONY",
    "STATE_BOHEMIA", "STATE_EASTERN_NORWAY", "STATE_YUNNAN", "STATE_HUNAN",
}
SILVER_SEED_EXCLUDE = {"STATE_NEVADA", "STATE_COLORADO", "STATE_UTAH", "STATE_IDAHO", "STATE_MONTANA"}
GOLD_SEED_STATES = {"STATE_MINAS_GERAIS", "STATE_URAL"}

# Historical 19th-century silver mining hubs (Cerro Rico, Comstock, Mexican silver belt,
# Kongsberg, Erzgebirge, Bohemia, Iwami/Chugoku, Yunnan/Hunan).
SILVER_STATES = {
    "STATE_POTOSI": 10,
    "STATE_LA_PAZ": 6,
    "STATE_LIMA": 8,
    "STATE_AREQUIPA": 6,
    "STATE_CAJAMARCA": 5,
    "STATE_ZACATECAS": 12,
    "STATE_GUANAJUATO": 10,
    "STATE_SAN_LUIS_POTOSI": 7,
    "STATE_OAXACA": 5,
    "STATE_SONORA": 7,
    "STATE_SINALOA": 6,
    "STATE_CHIHUAHUA": 6,
    "STATE_DURANGO": 6,
    "STATE_NEVADA": 14,
    "STATE_COLORADO": 10,
    "STATE_UTAH": 7,
    "STATE_IDAHO": 6,
    "STATE_MONTANA": 6,
    "STATE_SAXONY": 5,
    "STATE_BOHEMIA": 5,
    "STATE_UPPER_HUNGARY": 4,
    "STATE_EASTERN_NORWAY": 4,
    "STATE_HUNAN": 5,
    "STATE_YUNNAN": 8,
    "STATE_SICHUAN": 4,
    "STATE_CHUGOKU": 5,
    "STATE_TOHOKU": 5,
    "STATE_NORTH_CHILE": 6,
    "STATE_ATACA": 5,
}

# Gold mines active or discoverable in the 19th century.
PURE_GOLD_STATES = {
    "STATE_MINAS_GERAIS": 8,
    "STATE_ANTIOQUIA": 7,
    "STATE_URAL": 8,
    "STATE_TOMSK": 6,
    "STATE_EASTERN_SIBERIA": 8,
    "STATE_TRANSBAIKAL": 7,
    "STATE_CALIFORNIA": 14,
    "STATE_TRANSVAAL": 18,
    "STATE_ORANGE_FREE_STATE": 6,
    "STATE_NEW_SOUTH_WALES": 10,
    "STATE_VICTORIA": 14,
    "STATE_WESTERN_AUSTRALIA": 10,
    "STATE_YUKON_TERRITORY": 10,
    "STATE_ALASKA": 10,
    "STATE_SOUTH_ISLAND": 8,
    "STATE_GUYANA": 5,
    "STATE_WEST_BORNEO": 5,
    "STATE_GHANA": 7,
}

COPPER_BONUSES = {
    "STATE_NORTH_CHILE": 18,
    "STATE_SANTIAGO": 14,
    "STATE_MICHIGAN": 18,
    "STATE_MONTANA": 16,
    "STATE_ARIZONA": 16,
    "STATE_UTAH": 12,
    "STATE_NEW_YORK": 8,
    "STATE_PENNSYLVANIA": 8,
    "STATE_YUNNAN": 14,
    "STATE_CONGO_ORIENTALE": 16,
    "STATE_KATANGA": 22,
    "STATE_ZAMBIA": 20,
    "STATE_URAL": 12,
    "STATE_TOHOKU": 12,
    "STATE_SHIKOKU": 10,
    "STATE_LOWER_ANDALUSIA": 14,
    "STATE_SVEALAND": 10,
    "STATE_CORNWALL": 10,
    "STATE_SOUTH_AUSTRALIA": 12,
}


def strip_comments(text: str) -> str:
    out = []
    in_q = False
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == '"':
            in_q = not in_q
            out.append(ch)
        elif ch == "#" and not in_q:
            while i < n and text[i] != "\n":
                i += 1
            continue
        else:
            out.append(ch)
        i += 1
    return "".join(out)


def find_top_blocks(text: str, prefix: str) -> dict[str, str]:
    blocks: dict[str, str] = {}
    pat = re.compile(rf"^({prefix}[A-Za-z0-9_]+)\s*=\s*\{{", re.M)
    for m in pat.finditer(text):
        name = m.group(1)
        idx = m.end()
        depth = 1
        in_q = False
        while idx < len(text) and depth > 0:
            c = text[idx]
            if c == '"':
                in_q = not in_q
            elif not in_q:
                if c == "{":
                    depth += 1
                elif c == "}":
                    depth -= 1
            idx += 1
        blocks[name] = text[m.end() : idx - 1]
    return blocks


def parse_state_regions(game_root: Path) -> dict[str, dict]:
    parsed: dict[str, dict] = {}
    for fn in sorted((game_root / "map_data" / "state_regions").glob("*.txt")):
        txt = strip_comments(fn.read_text(encoding="utf-8-sig", errors="replace"))
        for sid, body in find_top_blocks(txt, "STATE_").items():
            ar_m = re.search(r"arable_land\s*=\s*(\d+)", body)
            arable_land = int(ar_m.group(1)) if ar_m else 25

            ar_res_m = re.search(r"arable_resources\s*=\s*\{([^}]*)\}", body, re.S)
            ar_items = re.findall(r'"?(building_\w+)"?', ar_res_m.group(1)) if ar_res_m else []

            grain_crop = "farm"
            for crop_b, dst_b in [
                ("building_rice_farm", "rice_farm"),
                ("building_maize_farm", "maize_farm"),
                ("building_rye_farm", "rye_farm"),
                ("building_millet_farm", "millet_farm"),
                ("building_wheat_farm", "farm"),
            ]:
                if crop_b in ar_items:
                    grain_crop = dst_b
                    break

            res_caps: dict[str, int] = {}
            cr_m = re.search(r"capped_resources\s*=\s*\{([^}]*)\}", body, re.S)
            if cr_m:
                for bk, val in re.findall(r"(building_\w+)\s*=\s*(\d+)", cr_m.group(1)):
                    val_i = int(val)
                    if bk == "building_coal_mine":
                        res_caps["coal"] = res_caps.get("coal", 0) + val_i
                    elif bk == "building_iron_mine":
                        res_caps["iron"] = res_caps.get("iron", 0) + val_i
                    elif bk == "building_copper_mine":
                        res_caps["copper"] = res_caps.get("copper", 0) + val_i
                    elif bk == "building_lead_mine":
                        res_caps["lead_mine"] = res_caps.get("lead_mine", 0) + val_i
                    elif bk == "building_sulfur_mine":
                        res_caps["sulfur_mine"] = res_caps.get("sulfur_mine", 0) + val_i
                    elif bk == "building_logging_camp":
                        res_caps["logging"] = res_caps.get("logging", 0) + val_i
                    elif bk == "building_fishing_wharf":
                        res_caps["fishing"] = res_caps.get("fishing", 0) + val_i
                    elif bk == "building_whaling_station":
                        res_caps["whaling"] = res_caps.get("whaling", 0) + val_i
                    elif bk in ("building_gold_mine", "building_gold_field"):
                        if sid in SILVER_STATES:
                            res_caps["silver"] = res_caps.get("silver", 0) + val_i
                        else:
                            res_caps["gold"] = res_caps.get("gold", 0) + val_i
                    elif bk == "building_oil_rig":
                        res_caps["oil"] = res_caps.get("oil", 0) + val_i
                    elif bk == "building_rubber_plantation":
                        res_caps["rubber"] = res_caps.get("rubber", 0) + val_i

            # Parse discoverable resource = { ... } blocks
            disc_types: list[str] = []
            for dm in re.finditer(r"\bresource\s*=\s*\{([^}]*)\}", body, re.S):
                dbody = dm.group(1)
                tm = re.search(r'type\s*=\s*"([^"]+)"', dbody)
                if not tm:
                    continue
                tp = tm.group(1)
                am = re.search(r"(?:discovered_amount|undiscovered_amount)\s*=\s*(\d+)", dbody)
                amt = sum(int(x) for x in re.findall(r"(?:discovered_amount|undiscovered_amount)\s*=\s*(\d+)", dbody))
                if amt <= 0:
                    amt = 6
                disc_types.append(tp)
                if tp in ("building_gold_field", "building_gold_mine"):
                    if sid in SILVER_STATES and sid not in ("STATE_NEVADA", "STATE_COLORADO", "STATE_UTAH", "STATE_SONORA", "STATE_YUNNAN"):
                        res_caps["silver"] = res_caps.get("silver", 0) + amt
                    else:
                        res_caps["gold"] = res_caps.get("gold", 0) + amt
                elif tp == "building_oil_rig":
                    res_caps["oil"] = res_caps.get("oil", 0) + amt
                elif tp == "building_rubber_plantation":
                    res_caps["rubber"] = res_caps.get("rubber", 0) + amt

            # Explicit regional mineral overrides (silver belts, pure gold, copper)
            if sid in SILVER_STATES:
                res_caps["silver"] = max(res_caps.get("silver", 0), SILVER_STATES[sid])
            if sid in PURE_GOLD_STATES:
                res_caps["gold"] = max(res_caps.get("gold", 0), PURE_GOLD_STATES[sid])
            if sid in COPPER_BONUSES:
                res_caps["copper"] = max(res_caps.get("copper", 0), COPPER_BONUSES[sid])
            elif res_caps.get("iron", 0) >= 18 and "copper" not in res_caps:
                # Secondary polymetallic copper trace in heavy iron ranges
                res_caps["copper"] = max(4, res_caps["iron"] // 5)

            parsed[sid] = {
                "arable_land": arable_land,
                "arable_resources": ar_items,
                "grain_crop": grain_crop,
                "resources": {k: v for k, v in res_caps.items() if v > 0},
                "has_oil_disc": "building_oil_rig" in disc_types,
                "has_rubber_disc": "building_rubber_plantation" in disc_types,
                "has_gold_disc": ("building_gold_field" in disc_types or "building_gold_mine" in disc_types),
            }
    return parsed


def parse_history_buildings(game_root: Path) -> dict[tuple[str, str], dict[str, int]]:
    out: dict[tuple[str, str], dict[str, int]] = {}
    for fn in sorted((game_root / "common" / "history" / "buildings").glob("*.txt")):
        txt = strip_comments(fn.read_text(encoding="utf-8-sig", errors="replace"))
        for m_st in re.finditer(r"s:(STATE_[A-Za-z0-9_]+)\s*=\s*\{", txt):
            sid = m_st.group(1)
            idx = m_st.end()
            depth = 1
            while idx < len(txt) and depth > 0:
                if txt[idx] == "{":
                    depth += 1
                elif txt[idx] == "}":
                    depth -= 1
                idx += 1
            st_body = txt[m_st.end() : idx - 1]
            for m_rs in re.finditer(r"region_state:([A-Z0-9]+)\s*=\s*\{", st_body):
                tag = m_rs.group(1)
                ridx = m_rs.end()
                rdepth = 1
                while ridx < len(st_body) and rdepth > 0:
                    if st_body[ridx] == "{":
                        rdepth += 1
                    elif st_body[ridx] == "}":
                        rdepth -= 1
                    ridx += 1
                rs_body = st_body[m_rs.end() : ridx - 1]
                bcounts: dict[str, int] = {}
                for bm in re.finditer(r"create_building\s*=\s*\{", rs_body):
                    bidx = bm.end()
                    bdepth = 1
                    while bidx < len(rs_body) and bdepth > 0:
                        if rs_body[bidx] == "{":
                            bdepth += 1
                        elif rs_body[bidx] == "}":
                            bdepth -= 1
                        bidx += 1
                    bblock = rs_body[bm.end() : bidx - 1]
                    bm_name = re.search(r'building\s*=\s*"([^"]+)"', bblock)
                    if not bm_name:
                        continue
                    v_bid = bm_name.group(1)
                    if v_bid in ("building_gold_mine", "building_gold_field"):
                        mapped = "silver_mine" if sid in SILVER_STATES else (
                            "gold_fields" if v_bid == "building_gold_field" else "gold_mine"
                        )
                    else:
                        mapped = BUILDING_MAP.get(v_bid, "")
                    if not mapped:
                        continue
                    lvls = sum(int(x) for x in re.findall(r"\blevels\s*=\s*(\d+)", bblock))
                    if lvls <= 0:
                        lvls = 1
                    bcounts[mapped] = bcounts.get(mapped, 0) + lvls
                if bcounts:
                    out[(sid, tag)] = bcounts
    return out


def choose_specialty_resource(r: dict, sr: dict) -> str:
    res = sr.get("resources", {})
    sb = r.get("starting_buildings", {})
    ar = sr.get("arable_resources", [])
    # Prioritize active bullion & core industrial extraction, then plantations/agriculture
    if res.get("silver", 0) >= 4 and (sb.get("silver_mine", 0) > 0 or r.get("parent_state") in SILVER_STATES):
        return "白银"
    if res.get("gold", 0) >= 6 and (sb.get("gold_mine", 0) > 0 or sb.get("gold_fields", 0) > 0 or r.get("parent_state") in PURE_GOLD_STATES):
        return "黄金"
    if res.get("coal", 0) >= 12 or sb.get("coal", 0) > 0:
        return "煤炭"
    if res.get("iron", 0) >= 12 or res.get("copper", 0) >= 10 or sb.get("iron", 0) > 0 or sb.get("copper", 0) > 0:
        return "铁矿"
    if res.get("oil", 0) >= 20:
        return "石油"
    if res.get("rubber", 0) >= 10:
        return "橡胶"
    if "building_silk_plantation" in ar or "building_tea_plantation" in ar or sb.get("silk_plantation", 0) > 0 or sb.get("tea_plantation", 0) > 0:
        return "丝绸"
    if "building_cotton_plantation" in ar or "building_sugar_plantation" in ar or "building_coffee_plantation" in ar or sb.get("cotton", 0) > 0:
        return "棉花"
    if res.get("logging", 0) >= 14 or sb.get("logging", 0) > 0:
        return "木材"
    if r.get("coastal", False) and (res.get("fishing", 0) >= 4 or sb.get("port", 0) > 0 or sb.get("fishing", 0) > 0):
        return "港口"
    return "谷物"


def _parent_of(r: dict) -> str:
    return r.get("parent_state") or r["id"].split("__")[0]


def _pop_shares(regs: list[dict]) -> list[float]:
    pops = [max(0.01, float(r.get("population", 0.05))) for r in regs]
    tot = sum(pops)
    return [p / tot for p in pops]


def _ring_area(ring: list) -> float:
    s = 0.0
    pts = list(ring)
    for (x1, y1), (x2, y2) in zip(pts, pts[1:] + pts[:1]):
        s += x1 * y2 - x2 * y1
    return abs(s) / 2.0


def _polygon_area(r: dict) -> float:
    a = sum(_ring_area(ring) for ring in r.get("polygons", []))
    a -= sum(_ring_area(ring) for ring in r.get("holes", []))
    return max(0.0, a)


def _fit_deposit_levels(rs: list[dict], key: str, target: int, shares: list[float]) -> list[int]:
    """Apportion `target` levels of a deposit building across splits, never exceeding
    each split's own deposit amount; overflow moves to splits with headroom."""
    dk = DEPOSIT_KEY_MAP[key]
    dep = [int(r.get("resources", {}).get(dk, 0)) for r in rs]
    alloc = apportion_largest_remainder(target, shares)
    overflow = 0
    for i in range(len(rs)):
        if alloc[i] > dep[i]:
            overflow += alloc[i] - dep[i]
            alloc[i] = dep[i]
    for i in sorted(range(len(rs)), key=lambda i: dep[i] - alloc[i], reverse=True):
        if overflow <= 0:
            break
        give = min(overflow, dep[i] - alloc[i])
        alloc[i] += give
        overflow -= give
    return alloc


def _set_levels(rs: list[dict], key: str, alloc: list[int], field: str, changes: dict | None = None) -> None:
    for r, lv in zip(rs, alloc):
        d = r.setdefault(field, {})
        if int(d.get(key, 0)) != int(lv):
            if lv > 0:
                d[key] = int(lv)
            else:
                d.pop(key, None)
            if changes is not None:
                changes[field] = changes.get(field, 0) + 1


def enrich_regions(regions: list[dict], state_res: dict[str, dict], hist_blds: dict, decentralized_tags: set[str] | None = None) -> dict:
    """Capacity-conserving enrichment: deposits/arable/historical buildings are apportioned
    per parent state with largest remainder so split sums never exceed parent capacity."""
    by_parent: dict[str, list[dict]] = {}
    for r in regions:
        by_parent.setdefault(_parent_of(r), []).append(r)

    enriched_count = silver_seeded = gold_seeded = grain_upgraded = 0
    for ps, rs in by_parent.items():
        sr = state_res.get(ps)
        if not sr:
            continue
        multi = len(rs) > 1
        shares = _pop_shares(rs)

        # Arable land: split parent capacity exactly (min 2 via borrowing, never inflating).
        if multi:
            ar_alloc = enforce_min_by_borrowing(apportion_largest_remainder(sr["arable_land"], shares), shares, 2)
        else:
            ar_alloc = [int(sr["arable_land"])]
        # Deposits: sum across splits == parent capacity (<= capacity guaranteed).
        res_alloc = {
            rk: (apportion_largest_remainder(rv, shares) if multi else [int(rv)])
            for rk, rv in sr["resources"].items()
        }
        # Historical buildings apportioned within each owner subgroup (no full-copy duplication).
        by_owner: dict[str, list[int]] = {}
        for i, r in enumerate(rs):
            by_owner.setdefault(str(r.get("owner", "")), []).append(i)
        hist_alloc: dict[tuple[str, str], list[int]] = {}
        for tag, idxs in by_owner.items():
            hb = hist_blds.get((ps, tag), {})
            sub_shares = [shares[i] for i in idxs]
            for k in HB_MERGE_KEYS:
                if hb.get(k, 0) > 0:
                    hist_alloc[(tag, k)] = (
                        apportion_largest_remainder(hb[k], sub_shares) if len(idxs) > 1 else [int(hb[k])]
                    )

        for i, r in enumerate(rs):
            tag = str(r.get("owner", ""))
            hb = hist_blds.get((ps, tag), {})
            r["arable_land"] = ar_alloc[i]
            r["grain_crop"] = sr["grain_crop"]
            scaled_res = {rk: a[i] for rk, a in res_alloc.items() if a[i] > 0}
            r["resources"] = scaled_res

            sb = dict(r.get("starting_buildings", {}))
            # Remove bogus coal created from old building_gold_mine -> coal bug if state has 0 real coal
            if sb.get("coal", 0) > 0 and scaled_res.get("coal", 0) == 0 and ps in (set(SILVER_STATES) | set(PURE_GOLD_STATES)):
                wrong_lvl = sb.pop("coal", 0)
                if ps in SILVER_STATES:
                    sb["silver_mine"] = max(sb.get("silver_mine", 0), wrong_lvl)
                else:
                    sb["gold_mine"] = max(sb.get("gold_mine", 0), wrong_lvl)
            # Merge historical bullion/specialty farms by apportioned share (single region keeps full count)
            for k in HB_MERGE_KEYS:
                if hb.get(k, 0) > 0:
                    pos = by_owner[tag].index(i)
                    lv = hist_alloc[(tag, k)][pos]
                    if multi:
                        if lv > 0:
                            sb[k] = lv
                        else:
                            sb.pop(k, None)
                    elif lv > 0:
                        sb[k] = max(sb.get(k, 0), lv)
            # Seed historical silver/gold centers only where this split holds capacity and
            # only into the primary (largest-deposit) split of the owner subgroup.
            idxs = by_owner[tag]
            primary = max(idxs, key=lambda j: (res_alloc.get("silver", [0] * len(rs))[j], shares[j]))
            if (
                ps in SILVER_SEED_STATES and ps not in SILVER_SEED_EXCLUDE
                and i == primary and sb.get("silver_mine", 0) == 0 and scaled_res.get("silver", 0) > 0
            ):
                seed_val = 2 if ps in ("STATE_POTOSI", "STATE_ZACATECAS") else 1
                sb["silver_mine"] = min(seed_val, scaled_res["silver"])
            primary_g = max(idxs, key=lambda j: (res_alloc.get("gold", [0] * len(rs))[j], shares[j]))
            if (
                ps in GOLD_SEED_STATES and i == primary_g
                and sb.get("gold_mine", 0) == 0 and sb.get("gold_fields", 0) == 0
                and scaled_res.get("gold", 0) > 0
            ):
                sb["gold_mine"] = min(1, scaled_res["gold"])
            # Upgrade generic 'farm' to regional crop
            if "farm" in sb and sr["grain_crop"] != "farm":
                f_lvl = sb.pop("farm")
                sb[sr["grain_crop"]] = sb.get(sr["grain_crop"], 0) + f_lvl
                grain_upgraded += 1
            r["starting_buildings"] = sb

        # Deposit buildings must fit each split's deposit and the parent capacity.
        caps = sr["resources"]
        bkeys = {k for r in rs for k in r.get("starting_buildings", {})}
        for k in sorted(bkeys):
            dk = DEPOSIT_KEY_MAP.get(k)
            if not dk:
                continue
            cur = sum(r["starting_buildings"].get(k, 0) for r in rs)
            target = min(cur, int(caps.get(dk, 0)))
            alloc = _fit_deposit_levels(rs, k, target, shares)
            _set_levels(rs, k, alloc, "starting_buildings")

        for r in rs:
            if decentralized_tags is None or str(r.get("owner", "")) not in decentralized_tags:
                if sum(int(v) for v in r["starting_buildings"].values()) == 0:
                    if int(r.get("arable_land", 0)) >= 1:
                        crop_k = str(sr.get("grain_crop") or "farm")
                        r["starting_buildings"][crop_k] = 1
                    else:
                        r_res = r.get("resources", {})
                        picked_bk = ""
                        for bk, dk in DEPOSIT_KEY_MAP.items():
                            if int(r_res.get(dk, 0)) >= 1:
                                picked_bk = bk
                                break
                        r["starting_buildings"][picked_bk or "farm"] = 1
            if r["starting_buildings"].get("silver_mine", 0) > 0:
                silver_seeded += 1
            if r["starting_buildings"].get("gold_mine", 0) > 0 or r["starting_buildings"].get("gold_fields", 0) > 0:
                gold_seeded += 1
            r["resource"] = choose_specialty_resource(r, sr)
            enriched_count += 1

    return {
        "enriched": enriched_count, "grain_upgraded": grain_upgraded,
        "silver_regions": silver_seeded, "gold_regions": gold_seeded,
    }


def conservative_repair_pass(
    world: dict,
    state_res: dict[str, dict],
    hist_blds: dict,
    pop_baseline: dict | None = None,
) -> dict:
    """Conservative in-place repair of existing world.json split violations.

    Only recomputes population / resources / arable_land / starting_buildings of regions
    belonging to multi-region parent states, and only where conservation or parent
    capacity is violated. Never touches geometry, owner, id, neighbors or any other field.
    Idempotent: a second run reports zero changes.
    """
    changes = {"population": 0, "resources": 0, "arable_land": 0, "starting_buildings": 0}
    by_parent: dict[str, list[dict]] = {}
    for r in world["regions"]:
        by_parent.setdefault(_parent_of(r), []).append(r)

    for ps, rs in by_parent.items():
        if len(rs) < 2:
            continue
        by_owner: dict[str, list[dict]] = {}
        for r in rs:
            by_owner.setdefault(str(r.get("owner", "")), []).append(r)

        # 1) Population conservation per (parent, owner) against the historical baseline.
        if pop_baseline is not None:
            for tag, ors in by_owner.items():
                if len(ors) < 2:
                    continue
                base = pop_baseline.get((ps, tag), 15000)
                base_units = max(120, int(round(base / 100.0)))
                cur = int(round(sum(float(r.get("population", 0.0)) for r in ors) * 10000))
                delta = cur - base_units
                if delta == 0:
                    continue
                if abs(delta) <= len(ors):
                    # Pure rounding drift: correct the largest split only (minimal diff).
                    j = max(range(len(ors)), key=lambda i: float(ors[i].get("population", 0.0)))
                    ors[j]["population"] = (int(round(float(ors[j]["population"]) * 10000)) - delta) / 10000.0
                    changes["population"] += 1
                else:
                    # Inflated by the old max(5000, floor) / per-split clamp bug: rebuild
                    # the split with largest remainder on area shares, min playable via borrow.
                    ashares = [_polygon_area(r) for r in ors]
                    if sum(ashares) <= 0.0:
                        ashares = _pop_shares(ors)
                    units = enforce_min_by_borrowing(apportion_largest_remainder(base_units, ashares), ashares, 50)
                    for r, u in zip(ors, units):
                        if int(round(float(r.get("population", 0.0)) * 10000)) != u:
                            r["population"] = u / 10000.0
                            changes["population"] += 1

        sr = state_res.get(ps)
        if not sr:
            continue
        shares = _pop_shares(rs)
        caps = sr["resources"]

        # 2) Deposits: reduce only over-capacity keys, apportioned by population share.
        rkeys = {k for r in rs for k in r.get("resources", {})}
        for k in sorted(rkeys):
            cur = sum(r.get("resources", {}).get(k, 0) for r in rs)
            cap = int(caps.get(k, 0))
            if cur > cap:
                _set_levels(rs, k, apportion_largest_remainder(cap, shares), "resources", changes)

        # 3) Arable land: reduce only over-capacity parents (min 2 via borrowing).
        cur_al = sum(int(r.get("arable_land", 0)) for r in rs)
        if cur_al > int(sr["arable_land"]):
            alloc = enforce_min_by_borrowing(apportion_largest_remainder(int(sr["arable_land"]), shares), shares, 2)
            for r, a in zip(rs, alloc):
                if int(r.get("arable_land", 0)) != int(a):
                    r["arable_land"] = int(a)
                    changes["arable_land"] += 1

        # 4) Historical buildings: de-duplicate full copies backfilled into every split.
        for tag, ors in by_owner.items():
            if len(ors) < 2:
                continue
            hb = hist_blds.get((ps, tag), {})
            oshares = _pop_shares(ors)
            for k in HB_MERGE_KEYS:
                hk = int(hb.get(k, 0))
                if hk <= 0:
                    continue
                cur = sum(r.get("starting_buildings", {}).get(k, 0) for r in ors)
                if cur > hk:
                    _set_levels(ors, k, apportion_largest_remainder(hk, oshares), "starting_buildings", changes)
            # Seed de-duplication: seeds are per state, not per split.
            if ps in SILVER_SEED_STATES and ps not in SILVER_SEED_EXCLUDE and hb.get("silver_mine", 0) <= 0:
                seed_val = 2 if ps in ("STATE_POTOSI", "STATE_ZACATECAS") else 1
                cur = sum(r.get("starting_buildings", {}).get("silver_mine", 0) for r in ors)
                if cur > seed_val:
                    j = max(range(len(ors)), key=lambda i: (ors[i].get("resources", {}).get("silver", 0), oshares[i]))
                    alloc = [0] * len(ors)
                    alloc[j] = min(seed_val, int(ors[j].get("resources", {}).get("silver", 0)))
                    _set_levels(ors, "silver_mine", alloc, "starting_buildings", changes)
            if ps in GOLD_SEED_STATES and hb.get("gold_mine", 0) <= 0 and hb.get("gold_fields", 0) <= 0:
                cur = sum(r.get("starting_buildings", {}).get("gold_mine", 0) + r.get("starting_buildings", {}).get("gold_fields", 0) for r in ors)
                if cur > 1:
                    j = max(range(len(ors)), key=lambda i: (ors[i].get("resources", {}).get("gold", 0), oshares[i]))
                    alloc = [0] * len(ors)
                    alloc[j] = min(1, int(ors[j].get("resources", {}).get("gold", 0)))
                    _set_levels(ors, "gold_mine", alloc, "starting_buildings", changes)
                    _set_levels(ors, "gold_fields", [0] * len(ors), "starting_buildings", changes)

        # 5) Deposit buildings: enforce parent capacity (and per-split deposit headroom).
        bkeys = {k for r in rs for k in r.get("starting_buildings", {})}
        for k in sorted(bkeys):
            dk = DEPOSIT_KEY_MAP.get(k)
            if not dk:
                continue
            cur = sum(r.get("starting_buildings", {}).get(k, 0) for r in rs)
            cap = int(caps.get(dk, 0))
            if cur > cap:
                _set_levels(rs, k, _fit_deposit_levels(rs, k, cap, shares), "starting_buildings", changes)

    return changes


def _patch_scenarios_gd(regions: list[dict]) -> int:
    reg_lookup = {r["id"]: r for r in regions}
    sc_txt = SCENARIOS_GD.read_text(encoding="utf-8")
    new_lines: list[str] = []
    updated_sc_lines = 0
    cur_section = ""
    for line in sc_txt.splitlines():
        msec = re.search(r'"(regions|private|methods)":\s*\{', line)
        if msec:
            cur_section = msec.group(1)
        m = re.match(r'^(\s*"(STATE_[^"]+)":\s*)(\{.*\})(,?)\s*$', line)
        if m and cur_section in ("regions", "private"):
            prefix, rid_key, obj_raw, comma = m.groups()
            rinfo = reg_lookup.get(rid_key)
            if rinfo:
                try:
                    bobj = json.loads(obj_raw)
                except json.JSONDecodeError:
                    new_lines.append(line)
                    continue
                changed = False
                ps = str(rinfo.get("parent_state") or rid_key.split("__")[0])
                if "coal" in bobj and isinstance(bobj["coal"], int) and rinfo.get("resources", {}).get("coal", 0) == 0 and ps in (set(SILVER_STATES) | set(PURE_GOLD_STATES)):
                    c_lvl = bobj.pop("coal")
                    tgt_k = "silver_mine" if ps in SILVER_STATES else "gold_mine"
                    bobj[tgt_k] = max(int(bobj.get(tgt_k, 0)), int(c_lvl))
                    changed = True
                gc = str(rinfo.get("grain_crop", "farm"))
                if "farm" in bobj and isinstance(bobj["farm"], int) and gc != "farm":
                    f_lvl = bobj.pop("farm")
                    bobj[gc] = int(bobj.get(gc, 0)) + int(f_lvl)
                    changed = True
                if cur_section == "regions":
                    for bk in ("silver_mine", "gold_mine"):
                        sv = int(rinfo.get("starting_buildings", {}).get(bk, 0))
                        if sv > 0 and int(bobj.get(bk, 0)) == 0:
                            bobj[bk] = sv
                            changed = True
                if changed:
                    updated_sc_lines += 1
                    line = f"{prefix}{json.dumps(bobj, ensure_ascii=False)}{comma}"
        new_lines.append(line)
    SCENARIOS_GD.write_text("\n".join(new_lines) + "\n", encoding="utf-8")
    return updated_sc_lines


def main() -> None:
    import argparse

    parser = argparse.ArgumentParser(description="Enrich world.json resources, or run the conservative split repair pass.")
    parser.add_argument("--repair", action="store_true", help="Only repair split conservation/capacity violations in world.json (no scenario patching)")
    args = parser.parse_args()

    game_root = locate_game_root()
    state_res = parse_state_regions(game_root)
    hist_blds = parse_history_buildings(game_root)
    world = json.loads(WORLD_JSON.read_text(encoding="utf-8"))

    if args.repair:
        import build_world as bw

        culture_rel, _, _ = bw._parse_cultures_and_localizations(game_root)
        pop_baseline, _ = bw._parse_pops(game_root, culture_rel)
        changes = conservative_repair_pass(world, state_res, hist_blds, pop_baseline)
        WORLD_JSON.write_text(json.dumps(world, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        print(f"[repair] world.json conservative pass changes: {changes}")
        return

    dec_tags = {
        str(cid)
        for cid, cmeta in world.get("countries", {}).items()
        if isinstance(cmeta, dict) and cmeta.get("decentralized")
    }
    stats = enrich_regions(world["regions"], state_res, hist_blds, dec_tags)
    WORLD_JSON.write_text(json.dumps(world, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(
        f"Enriched {stats['enriched']} regions in world.json | grain_crop upgraded={stats['grain_upgraded']} "
        f"| silver_regions={stats['silver_regions']} | gold_regions={stats['gold_regions']}"
    )
    updated_sc_lines = _patch_scenarios_gd(world["regions"])
    print(f"Updated {updated_sc_lines} region blocks in scripts/data/scenarios_data.gd")


def clamp01(x: float) -> float:
    return max(0.0, min(1.0, x))


if __name__ == "__main__":
    main()
