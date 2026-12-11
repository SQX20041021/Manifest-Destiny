"""Compile authoritative 1836 world geometry, scenarios, and paper atlas from source assets."""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import json
import math
from pathlib import Path
import re
import time

import numpy as np
from PIL import Image
from shapely.algorithms.polylabel import polylabel
from shapely.geometry import LineString, MultiPolygon, Polygon
import shapely

Image.MAX_IMAGE_PIXELS = None

import atlas_renderer
from world_spec import (
    ATLAS_SIZE,
    BUILDING_MAP,
    CONTINENT_BY_FILE,
    COUNTRY_NAME_OVERRIDES,
    EXTENT,
    FEATURED_MAJORS,
    LAW_MAP,
    MODERN_STATE_PARTITIONS,
    PROVINCE_STATE_REASSIGN,
    LON_SPAN,
    MAP_HEIGHT,
    MAP_WIDTH,
    OUT_ATLAS,
    OUT_JSON,
    OUT_NOTES,
    REGION_CITY_OVERRIDES,
    RESOURCE_PRIORITY,
    RESOURCE_TO_ZH,
    TAG_SHORT_ZH,
    TECH_ID_MAP,
    TECH_TIER_MAP,
    TERRAIN_ZH,
    locate_game_root,
    parse_color_hex,
    px_to_lonlat,
)


# 加拿大未建制（松散部落）地区的殖民领专属宣称：
# 哥伦比亚河/北哥伦比亚流域归英属哥伦比亚(ORG)，鲁珀特地/草原与育空归哈得孙湾公司(HBC)。
CANADA_COLONIAL_CLAIMS = {
    "STATE_BRITISH_COLUMBIA": "ORG",
    "STATE_IDAHO": "ORG",
    "STATE_ALBERTA": "HBC",
    "STATE_SASKATCHEWAN": "HBC",
    "STATE_MANITOBA": "HBC",
    "STATE_YUKON_TERRITORY": "HBC",
}


def apportion_largest_remainder(total: int, shares: list[float]) -> list[int]:
    """Largest-remainder integer allocation with sum(result) == max(0, total).

    Zero-share entries receive 0; the sum is never inflated above `total`.
    """
    n = len(shares)
    total = max(0, int(total))
    pos = [max(0.0, float(s)) for s in shares]
    tot_s = sum(pos)
    if n == 0 or total == 0 or tot_s <= 0.0:
        return [0] * n
    quotas = [total * s / tot_s for s in pos]
    floors = [int(math.floor(q)) for q in quotas]
    rem = total - sum(floors)
    order = sorted(range(n), key=lambda j: (quotas[j] - floors[j], pos[j]), reverse=True)
    for j in order[:rem]:
        floors[j] += 1
    return floors


def enforce_min_by_borrowing(alloc: list[int], shares: list[float], minimum: int) -> list[int]:
    """Raise positive-share entries to `minimum` by borrowing from the largest shares.

    The allocation sum is never changed; if the total is too small to satisfy every
    minimum, the borrow is partial (still conserving the sum) instead of inflating it.
    """
    out = list(alloc)
    n = len(out)
    for j in range(n):
        if shares[j] <= 0 or out[j] >= minimum:
            continue
        need = minimum - out[j]
        for k in sorted((k for k in range(n) if k != j), key=lambda k: out[k], reverse=True):
            if need <= 0:
                break
            keep = minimum if shares[k] > 0 else 0
            give = min(need, max(0, out[k] - keep))
            out[k] -= give
            out[j] += give
            need -= give
    return out


def _strip_comments(text: str) -> str:
    return re.sub(r"#.*", "", text)


def _iter_blocks(text: str):
    """Yield (key, body) for top-level `key = { ... }` clauses."""
    n = len(text)
    i = 0
    while i < n:
        m = re.search(r"([A-Za-z0-9_:.?/-]+)\s*(?:\?=|=)\s*\{", text[i:])
        if not m:
            break
        key = m.group(1)
        start = i + m.end()
        depth = 1
        j = start
        in_str = False
        while j < n and depth > 0:
            ch = text[j]
            if ch == '"':
                in_str = not in_str
            elif not in_str:
                if ch == "{":
                    depth += 1
                elif ch == "}":
                    depth -= 1
            j += 1
        yield key, text[start : max(start, j - 1)]
        i = j


def _load_yml_map(path: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    if not path.exists():
        return out
    for line in path.read_text(encoding="utf-8-sig", errors="replace").splitlines():
        m = re.match(r'^\s*([A-Za-z0-9_.-]+):\d*\s+"([^"]*)"', line)
        if m:
            out[m.group(1)] = m.group(2)
    return out


def _parse_default_map(source_dir: Path) -> tuple[set[int], set[int]]:
    txt = _strip_comments((source_dir / "map_data" / "default.map").read_text(encoding="utf-8-sig"))
    sea_hex: set[int] = set()
    lake_hex: set[int] = set()
    for key, body in _iter_blocks(txt):
        if key == "sea_starts":
            sea_hex.update(int(h[1:], 16) for h in re.findall(r"x[0-9a-fA-F]{6}", body))
        elif key == "lakes":
            lake_hex.update(int(h[1:], 16) for h in re.findall(r"x[0-9a-fA-F]{6}", body))
    return sea_hex, lake_hex


def _parse_state_regions(source_dir: Path) -> tuple[dict[str, dict], dict[int, str], set[int], dict[str, str]]:
    state_meta: dict[str, dict] = {}
    prov_to_state: dict[int, str] = {}
    sea_prov_set: set[int] = set()
    sea_names: dict[str, str] = {}

    for p in sorted((source_dir / "map_data" / "state_regions").glob("*.txt")):
        txt = _strip_comments(p.read_text(encoding="utf-8-sig"))
        continent = CONTINENT_BY_FILE.get(p.name, "asia")
        if p.name == "99_seas.txt":
            for sid, blk in _iter_blocks(txt):
                provs = {int(h[1:], 16) for h in re.findall(r"x[0-9a-fA-F]{6}", blk)}
                sea_prov_set.update(provs)
                sea_names[sid] = sid
            continue
        for sid, blk in _iter_blocks(txt):
            if not sid.startswith("STATE_"):
                continue
            provs: set[int] = set()
            impassable: set[int] = set()
            prime_land: set[int] = set()
            arable_land = 10
            arable_res: list[str] = []
            capped_res: dict[str, int] = {}
            traits: list[str] = []
            subs_building = ""
            hubs: dict[str, int] = {}

            for sub_k, sub_b in _iter_blocks(blk):
                if sub_k == "provinces":
                    provs = {int(h[1:], 16) for h in re.findall(r"x[0-9a-fA-F]{6}", sub_b)}
                elif sub_k == "impassable":
                    impassable = {int(h[1:], 16) for h in re.findall(r"x[0-9a-fA-F]{6}", sub_b)}
                elif sub_k == "prime_land":
                    prime_land = {int(h[1:], 16) for h in re.findall(r"x[0-9a-fA-F]{6}", sub_b)}
                elif sub_k == "arable_resources":
                    arable_res = re.findall(r'"((?:bg|building)_[a-z0-9_]+)"', sub_b)
                elif sub_k == "capped_resources":
                    for cm in re.finditer(r'((?:bg|building)_[a-z0-9_]+)\s*=\s*(\d+)', sub_b):
                        capped_res[cm.group(1)] = int(cm.group(2))
                elif sub_k == "resource":
                    tm = re.search(r'type\s*=\s*"?((?:bg|building)_[a-z0-9_]+)"?', sub_b)
                    if tm:
                        am = re.search(r'(?:discovered|undiscovered)_amount\s*=\s*(\d+)', sub_b)
                        capped_res[tm.group(1)] = max(capped_res.get(tm.group(1), 0), int(am.group(1)) if am else 15)
                elif sub_k == "traits":
                    traits = re.findall(r'"(state_trait_[a-z0-9_]+)"', sub_b)

            m_arab = re.search(r"arable_land\s*=\s*(\d+)", blk)
            if m_arab:
                arable_land = int(m_arab.group(1))
            m_subs = re.search(r'subsistence_building\s*=\s*"([^"]+)"', blk)
            if m_subs:
                subs_building = m_subs.group(1)
            for hkey in ("city", "port", "mine", "farm", "wood"):
                hm = re.search(rf'\b{hkey}\s*=\s*"?(x[0-9a-fA-F]{{6}})"?', blk)
                if hm:
                    hubs[hkey] = int(hm.group(1)[1:], 16)

            for c in provs:
                prov_to_state[c] = sid
            state_meta[sid] = {
                "id": sid,
                "continent": continent,
                "provs": provs,
                "impassable": impassable,
                "prime_land": prime_land,
                "arable_land": arable_land,
                "arable_res": arable_res,
                "capped_res": capped_res,
                "traits": traits,
                "subs_building": subs_building,
                "hubs": hubs,
                "malaria": 2 if "state_trait_severe_malaria" in traits else (1 if "state_trait_malaria" in traits else 0),
            }
    for hx, target_sid in PROVINCE_STATE_REASSIGN.items():
        old_sid = prov_to_state.get(hx)
        if old_sid and old_sid != target_sid and old_sid in state_meta and target_sid in state_meta:
            state_meta[old_sid]["provs"].discard(hx)
            state_meta[old_sid]["impassable"].discard(hx)
            state_meta[old_sid]["prime_land"].discard(hx)
            state_meta[target_sid]["provs"].add(hx)
            prov_to_state[hx] = target_sid
    return state_meta, prov_to_state, sea_prov_set, sea_names


def _pick_resource_zh(meta: dict, coastal: bool) -> str:
    scores: dict[str, int] = defaultdict(int)
    land = int(meta.get("arable_land", 20))
    for bg, lvl in meta["capped_res"].items():
        zh = RESOURCE_TO_ZH.get(bg)
        if zh:
            scores[zh] = max(scores[zh], lvl)
    for bg in meta["arable_res"]:
        zh = RESOURCE_TO_ZH.get(bg)
        if zh:
            w = max(8, land // 3) if zh in ("丝绸", "棉花") else max(4, land // 5)
            scores[zh] = max(scores[zh], w)
    if coastal and "港口" in scores and scores["港口"] > 0:
        scores["港口"] = max(scores["港口"], 12 if meta.get("hubs", {}).get("port") else 8)
    ranked = [
        (k, v)
        for k, v in scores.items()
        if v > 0 and (k != "港口" or coastal)
    ]
    if ranked:
        best_res, best_val = max(
            ranked,
            key=lambda kv: (kv[1], -(RESOURCE_PRIORITY.index(kv[0]) if kv[0] in RESOURCE_PRIORITY else 99)),
        )
        if best_res == "谷物" and coastal and best_val <= 15 and meta.get("hubs", {}).get("port"):
            return "港口"
        return best_res
    if coastal:
        return "港口"
    return "谷物"


def _parse_country_defs(source_dir: Path) -> dict[str, dict]:
    defs: dict[str, dict] = {}
    for p in sorted((source_dir / "common" / "country_definitions").glob("*.txt")):
        txt = _strip_comments(p.read_text(encoding="utf-8-sig"))
        for tag, blk in _iter_blocks(txt):
            if not re.match(r"^[A-Z0-9_]{2,4}$", tag):
                continue
            mc = re.search(r"^\s*color\s*=\s*(.+)$", blk, re.M)
            color_hex = parse_color_hex(mc.group(1)) if mc else "#8a8576"
            mtype = re.search(r"country_type\s*=\s*([a-z_]+)", blk)
            mtier = re.search(r"tier\s*=\s*([a-z_]+)", blk)
            mcap = re.search(r"capital\s*=\s*(STATE_[A-Z0-9_]+)", blk)
            defs[tag] = {
                "color": color_hex,
                "country_type": mtype.group(1) if mtype else "unrecognized",
                "tier": mtier.group(1) if mtier else "principality",
                "capital_state": mcap.group(1) if mcap else "",
            }
    return defs


def _parse_country_histories(source_dir: Path) -> dict[str, dict]:
    hist: dict[str, dict] = {}
    for p in sorted((source_dir / "common" / "history" / "countries").glob("*.txt")):
        txt = _strip_comments(p.read_text(encoding="utf-8-sig"))
        for _, outer in _iter_blocks(txt):
            for tag_key, blk in _iter_blocks(outer):
                if not tag_key.startswith("c:"):
                    continue
                tag = tag_key[2:]
                techs: list[str] = []
                mt = re.search(r"effect_starting_technology_tier_(\d)_tech\s*=\s*yes", blk)
                if mt:
                    techs.extend(TECH_TIER_MAP.get(int(mt.group(1)), []))
                for tm in re.finditer(r"add_technology_researched\s*=\s*([a-z0-9_]+)", blk):
                    tid = TECH_ID_MAP.get(tm.group(1))
                    if tid and tid not in techs:
                        techs.append(tid)
                laws: list[str] = []
                for lm in re.finditer(r"activate_law\s*=\s*law_type:(law_[a-z0-9_]+)", blk):
                    lid = LAW_MAP.get(lm.group(1))
                    if lid and lid not in laws:
                        laws.append(lid)
                hist[tag] = {
                    "tech": techs,
                    "laws": laws,
                    "tech_tier": int(mt.group(1)) if mt else 5,
                    "conservative": "effect_starting_politics_conservative" in blk,
                    "reactionary": "effect_starting_politics_reactionary" in blk,
                    "traditional": "effect_starting_politics_traditional" in blk,
                    "liberal": "effect_starting_politics_liberal" in blk,
                }
    return hist


def _parse_cultures_and_localizations(source_dir: Path) -> tuple[dict[str, str], dict[str, str], dict[str, str]]:
    """Parse culture default religions plus Chinese names for cultures and religions."""
    culture_rel: dict[str, str] = {}
    for p in sorted((source_dir / "common" / "cultures").glob("*.txt")):
        txt = _strip_comments(p.read_text(encoding="utf-8-sig"))
        for cid, cblk in _iter_blocks(txt):
            mr = re.search(r"religion\s*=\s*([A-Za-z0-9_]+)", cblk)
            if mr:
                culture_rel[cid] = mr.group(1)
    c_loc = _load_yml_map(source_dir / "localization" / "simp_chinese" / "cultures_l_simp_chinese.yml")
    r_loc = _load_yml_map(source_dir / "localization" / "simp_chinese" / "religion_l_simp_chinese.yml")
    return culture_rel, c_loc, r_loc


def _parse_pops(
    source_dir: Path,
    culture_rel: dict[str, str],
) -> tuple[dict[tuple[str, str], int], dict[tuple[str, str], dict]]:
    pops: dict[tuple[str, str], int] = defaultdict(int)
    details: dict[tuple[str, str], dict] = {}
    for p in sorted((source_dir / "common" / "history" / "pops").glob("*.txt")):
        txt = _strip_comments(p.read_text(encoding="utf-8-sig"))
        for _, outer in _iter_blocks(txt):
            for skey, sblk in _iter_blocks(outer):
                if not skey.startswith("s:"):
                    continue
                sid = skey[2:]
                for rkey, rblk in _iter_blocks(sblk):
                    if not rkey.startswith("region_state:"):
                        continue
                    tag = rkey.split(":", 1)[1]
                    ent = details.setdefault((sid, tag), {
                        "cultures": Counter(),
                        "religions": Counter(),
                        "pop_types": Counter(),
                    })
                    found_blk = False
                    for bkey, bblk in _iter_blocks(rblk):
                        if bkey != "create_pop":
                            continue
                        found_blk = True
                        ms = re.search(r"size\s*=\s*(\d+)", bblk)
                        if not ms:
                            continue
                        sz = int(ms.group(1))
                        pops[(sid, tag)] += sz
                        mc = re.search(r"culture\s*=\s*([A-Za-z0-9_]+)", bblk)
                        cult = mc.group(1) if mc else "unknown"
                        mr = re.search(r"religion\s*=\s*([A-Za-z0-9_]+)", bblk)
                        rel = mr.group(1) if mr else culture_rel.get(cult, "animist")
                        mp = re.search(r"pop_type\s*=\s*([A-Za-z0-9_]+)", bblk)
                        ent["cultures"][cult] += sz
                        ent["religions"][rel] += sz
                        if mp:
                            ent["pop_types"][mp.group(1)] += sz
                    if not found_blk:
                        total = sum(int(m.group(1)) for m in re.finditer(r"size\s*=\s*(\d+)", rblk))
                        pops[(sid, tag)] += total
    return pops, details


SUBJECT_TYPE_MAP = {
    "puppet": "vassal",
    "vassal": "vassal",
    "colony": "colony",
    "chartered_company": "colony",
    "dominion": "dominion",
    "personal_union": "dominion",
    "crown_land": "dominion",
    "protectorate": "protectorate",
    "tributary": "protectorate",
}

BLOC_IDENTITY_MAP = {
    "identity_sovereign_empire": ("sovereign_empire", "主权殖民帝国"),
    "identity_ideological_union": ("ideological_union", "正统意识形态联盟"),
    "identity_trade_league": ("trade_league", "关税贸易同盟"),
    "identity_military_treaty_organization": ("military_treaty", "军事同盟条约网"),
    "identity_religious_convocation": ("religious_convocation", "宗教圣会联盟"),
}

BLOC_LOC_NAMES = {
    "BRITISH_EMPIRE": "大英帝国体系",
    "METTERNICH_SYSTEM": "梅特涅正统体系",
    "ZOLLVEREIN": "德意志关税同盟",
    "ROSSIYSKAYA_IMPERIYA": "圣神罗斯宗主体系",
    "DEVLET_I__ALIYE": "奥斯曼崇高国体系",
}

BLOC_PRINCIPLE_MAP = {
    "vassalization": "exploitation_of_members",
    "colonial_offices": "colonial_offices",
    "creative_legislature": "creative_legislature",
    "defensive_cooperation": "defensive_cooperation",
    "internal_trade": "market_unification",
    "external_trade": "market_unification",
    "foreign_investment": "foreign_investment",
    "police_coordination": "defensive_cooperation",
}


def _parse_buildings(source_dir: Path) -> tuple[dict[tuple[str, str], dict[str, int]], dict[str, dict[str, int]]]:
    blds: dict[tuple[str, str], dict[str, int]] = defaultdict(lambda: defaultdict(int))
    mil: dict[str, dict[str, int]] = defaultdict(lambda: {"army": 0, "navy": 0})
    for p in sorted((source_dir / "common" / "history" / "buildings").glob("*.txt")):
        txt = _strip_comments(p.read_text(encoding="utf-8-sig"))
        for _, outer in _iter_blocks(txt):
            for skey, sblk in _iter_blocks(outer):
                if not skey.startswith("s:"):
                    continue
                sid = skey[2:]
                for rkey, rblk in _iter_blocks(sblk):
                    if not rkey.startswith("region_state:"):
                        continue
                    tag = rkey.split(":", 1)[1]
                    for bkey, bblk in _iter_blocks(rblk):
                        if bkey != "create_building":
                            continue
                        mb = re.search(r'building\s*=\s*"([^"]+)"', bblk)
                        if not mb:
                            continue
                        b_raw = mb.group(1)
                        lvls = sum(int(m.group(1)) for m in re.finditer(r"levels\s*=\s*(\d+)", bblk))
                        if lvls <= 0:
                            lvls = 1
                        if b_raw in ("building_barrack", "building_barracks"):
                            mil[tag]["army"] += lvls
                        elif b_raw in ("building_naval_base", "building_naval_administration", "building_naval_fortification"):
                            mil[tag]["navy"] += lvls
                        bid = BUILDING_MAP.get(b_raw)
                        if not bid:
                            continue
                        # Scale large baseline agrarian slots proportionally to gameplay range
                        blds[(sid, tag)][bid] += max(1, int(round(lvls * 0.45))) if lvls > 3 else lvls
    return blds, mil


def _add_unique(bucket: dict[str, list[str]], src: str, dst: str) -> None:
    if src and dst and src != dst:
        arr = bucket.setdefault(src, [])
        if dst not in arr:
            arr.append(dst)


def _parse_diplomacy(source_dir: Path) -> tuple[dict[str, dict[str, str]], dict[str, dict[str, int]], dict[str, dict], dict[str, dict]]:
    subjects: dict[str, dict[str, str]] = {}
    relations: dict[str, dict[str, int]] = defaultdict(dict)
    pacts: dict[str, dict] = defaultdict(lambda: {
        "defensive_pacts": [],
        "alliances": [],
        "guarantees": [],
        "trade_pacts": [],
        "investment_rights": [],
        "treaty_ports": [],
        "embargoes": [],
        "rivals": [],
        "truces": {},
        "obligations": {},
    })
    power_blocs: dict[str, dict] = {}

    sub_p = source_dir / "common" / "history" / "diplomacy" / "00_subject_relationships.txt"
    txt = _strip_comments(sub_p.read_text(encoding="utf-8-sig"))
    for _, outer in _iter_blocks(txt):
        for ckey, cblk in _iter_blocks(outer):
            if not ckey.startswith("c:"):
                continue
            overlord = ckey[2:]
            for pkey, pblk in _iter_blocks(cblk):
                if pkey != "create_diplomatic_pact":
                    continue
                mc = re.search(r"country\s*=\s*c:([A-Z0-9_]+)", pblk)
                mt = re.search(r"type\s*=\s*([a-z_]+)", pblk)
                if not mc or not mt:
                    continue
                ptype = mt.group(1)
                if ptype not in SUBJECT_TYPE_MAP:
                    continue
                sub = mc.group(1)
                subjects[sub] = {"overlord": overlord, "type": SUBJECT_TYPE_MAP[ptype]}
                relations[overlord].setdefault(sub, 55)
                relations[sub].setdefault(overlord, 45)

    rel_p = source_dir / "common" / "history" / "diplomacy" / "00_relations.txt"
    rtxt = _strip_comments(rel_p.read_text(encoding="utf-8-sig"))
    for _, outer in _iter_blocks(rtxt):
        for ckey, cblk in _iter_blocks(outer):
            if not ckey.startswith("c:"):
                continue
            src = ckey[2:]
            for sk, sb in _iter_blocks(cblk):
                if sk == "set_relations":
                    mc = re.search(r"country\s*=\s*c:([A-Z0-9_]+)", sb)
                    mv = re.search(r"value\s*=\s*(-?\d+)", sb)
                    if mc and mv:
                        dst = mc.group(1)
                        val = int(mv.group(1))
                        relations[src][dst] = val
                        relations[dst].setdefault(src, val)

    riv_p = source_dir / "common" / "history" / "diplomacy" / "00_rivalries.txt"
    rvtxt = _strip_comments(riv_p.read_text(encoding="utf-8-sig"))
    for _, outer in _iter_blocks(rvtxt):
        for ckey, cblk in _iter_blocks(outer):
            if not ckey.startswith("c:"):
                continue
            src = ckey[2:]
            for sk, sb in _iter_blocks(cblk):
                if sk == "create_diplomatic_pact":
                    mc = re.search(r"country\s*=\s*c:([A-Z0-9_]+)", sb)
                    if mc and "rivalry" in sb:
                        dst = mc.group(1)
                        relations[src][dst] = min(relations[src].get(dst, -55), -55)
                        relations[dst][src] = min(relations[dst].get(src, -55), -55)
                        _add_unique(pacts[src], "rivals", dst)
                        _add_unique(pacts[dst], "rivals", src)

    truce_p = source_dir / "common" / "history" / "diplomacy" / "00_truces.txt"
    if truce_p.exists():
        ttxt = _strip_comments(truce_p.read_text(encoding="utf-8-sig"))
        for _, outer in _iter_blocks(ttxt):
            for ckey, cblk in _iter_blocks(outer):
                if not ckey.startswith("c:"):
                    continue
                src = ckey[2:]
                for sk, sb in _iter_blocks(cblk):
                    if sk == "create_bidirectional_truce":
                        mc = re.search(r"country\s*=\s*c:([A-Z0-9_]+)", sb)
                        mm = re.search(r"months\s*=\s*(\d+)", sb)
                        if mc and mm:
                            dst = mc.group(1)
                            wks = min(520, max(4, int(round(int(mm.group(1)) * 52.0 / 12.0))))
                            pacts[src]["truces"][dst] = max(pacts[src]["truces"].get(dst, 0), wks)
                            pacts[dst]["truces"][src] = max(pacts[dst]["truces"].get(src, 0), wks)

    emb_p = source_dir / "common" / "history" / "diplomacy" / "00_embargos.txt"
    if emb_p.exists():
        etxt = _strip_comments(emb_p.read_text(encoding="utf-8-sig"))
        for _, outer in _iter_blocks(etxt):
            for ckey, cblk in _iter_blocks(outer):
                if not ckey.startswith("c:"):
                    continue
                src = ckey[2:]
                for sk, sb in _iter_blocks(cblk):
                    if sk == "create_diplomatic_pact" and "embargo" in sb:
                        mc = re.search(r"country\s*=\s*c:([A-Z0-9_]+)", sb)
                        if mc:
                            dst = mc.group(1)
                            _add_unique(pacts[src], "embargoes", dst)
                            _add_unique(pacts[dst], "embargoes", src)

    fav_p = source_dir / "common" / "history" / "diplomacy" / "00_favors.txt"
    if fav_p.exists():
        ftxt = _strip_comments(fav_p.read_text(encoding="utf-8-sig"))
        for _, outer in _iter_blocks(ftxt):
            for ckey, cblk in _iter_blocks(outer):
                if not ckey.startswith("c:"):
                    continue
                debtor = ckey[2:]
                for sk, sb in _iter_blocks(cblk):
                    if sk == "set_owes_obligation_to":
                        mc = re.search(r"country\s*=\s*c:([A-Z0-9_]+)", sb)
                        if mc and "setting = yes" in sb:
                            holder = mc.group(1)
                            pacts[holder]["obligations"][debtor] = max(1, pacts[holder]["obligations"].get(debtor, 0))

    treat_dir = source_dir / "common" / "history" / "treaties"
    if treat_dir.exists():
        for tp in sorted(treat_dir.glob("*.txt")):
            ttxt = _strip_comments(tp.read_text(encoding="utf-8-sig"))
            for blk in re.findall(r"create_treaty\s*=\s*\{(.*?)\n\t\}", ttxt, re.S):
                m1 = re.search(r"first_country\s*=\s*c:([A-Z0-9_]+)", blk)
                m2 = re.search(r"second_country\s*=\s*c:([A-Z0-9_]+)", blk)
                c1, c2 = (m1.group(1) if m1 else ""), (m2.group(1) if m2 else "")
                for am in re.finditer(r"\{\s*article\s*=\s*([a-z_]+)(.*?)\}", blk, re.S):
                    art, abody = am.group(1), am.group(2)
                    ms = re.search(r"source_country\s*=\s*c:([A-Z0-9_]+)", abody)
                    mt = re.search(r"target_country\s*=\s*c:([A-Z0-9_]+)", abody)
                    sa = ms.group(1) if ms else c1
                    ta = mt.group(1) if mt else c2
                    if art == "defensive_pact" and c1 and c2:
                        _add_unique(pacts[c1], "defensive_pacts", c2)
                        _add_unique(pacts[c2], "defensive_pacts", c1)
                        relations[c1].setdefault(c2, 25)
                        relations[c2].setdefault(c1, 25)
                    elif art == "guarantee_independence" and sa and ta:
                        _add_unique(pacts[sa], "guarantees", ta)
                        relations[sa].setdefault(ta, 20)
                        relations[ta].setdefault(sa, 20)
                    elif art == "trade_privilege" and sa and ta:
                        _add_unique(pacts[sa], "trade_pacts", ta)
                        _add_unique(pacts[ta], "trade_pacts", sa)
                    elif art == "foreign_investment_rights" and sa and ta:
                        _add_unique(pacts[ta], "investment_rights", sa)
                    elif art == "treaty_port" and sa and ta:
                        _add_unique(pacts[ta], "treaty_ports", sa)

    pb_p = source_dir / "common" / "history" / "power_blocs" / "00_power_blocs.txt"
    if pb_p.exists():
        pb_txt = _strip_comments(pb_p.read_text(encoding="utf-8-sig"))
        for ckey, cblk in _iter_blocks(pb_txt.split("{", 1)[1].rsplit("}", 1)[0] if "{" in pb_txt else pb_txt):
            if not ckey.startswith("c:"):
                continue
            leader = ckey[2:]
            m_name = re.search(r"\bname\s*=\s*([A-Z0-9_]+)", cblk)
            m_id = re.search(r"\bidentity\s*=\s*([a-z0-9_]+)", cblk)
            raw_id = m_id.group(1) if m_id else "identity_sovereign_empire"
            bid, def_label = BLOC_IDENTITY_MAP.get(raw_id, ("sovereign_empire", "主权殖民帝国"))
            bname = BLOC_LOC_NAMES.get(m_name.group(1) if m_name else "", def_label)
            prins: list[str] = []
            for pm in re.finditer(r"(?:principle|add_principle)\s*=\s*principle_([a-z_]+)_\d+", cblk):
                mapped = BLOC_PRINCIPLE_MAP.get(pm.group(1))
                if mapped and mapped not in prins and len(prins) < 3:
                    prins.append(mapped)
            members = [m.group(1) for m in re.finditer(r"member\s*=\s*c:([A-Z0-9_]+)", cblk) if m.group(1) != leader]
            power_blocs[leader] = {
                "name": bname,
                "identity": bid,
                "leader": leader,
                "cohesion": 78.0 if leader == "GBR" else 72.0,
                "principles": prins,
                "members": list(dict.fromkeys(members)),
            }

    return subjects, {k: dict(v) for k, v in relations.items()}, {k: dict(v) for k, v in pacts.items()}, power_blocs


def _build_state_instances(
    source_dir: Path,
    state_meta: dict[str, dict],
    codes: np.ndarray,
) -> tuple[list[dict], np.ndarray]:
    """Parse 00_states.txt into sequential last-writer-wins (state_id, owner) instances and fill pixel label_grid."""
    txt = _strip_comments((source_dir / "common" / "history" / "states" / "00_states.txt").read_text(encoding="utf-8-sig"))
    raw_states: dict[str, dict] = {}

    for _, outer in _iter_blocks(txt):
        for skey, sblk in _iter_blocks(outer):
            if not skey.startswith("s:"):
                continue
            sid = skey[2:]
            homelands: list[str] = re.findall(r"add_homeland\s*=\s*(?:cu:)?([a-z0-9_]+)", sblk)
            claims: list[str] = re.findall(r"add_claim\s*=\s*c:([A-Z0-9_]+)", sblk)
            blocks: list[dict] = []
            for ckey, cblk in _iter_blocks(sblk):
                if ckey != "create_state":
                    continue
                mc = re.search(r"country\s*=\s*c:([A-Z0-9_]+)", cblk)
                if not mc:
                    continue
                owner = mc.group(1)
                pm = re.search(r"owned_provinces\s*=\s*\{([^}]*)\}", cblk)
                provs = (
                    [
                        int(h[1:], 16)
                        for h in re.findall(r"x[0-9a-fA-F]{6}", pm.group(1))
                        if PROVINCE_STATE_REASSIGN.get(int(h[1:], 16), sid) == sid
                    ]
                    if pm
                    else []
                )
                stype_m = re.search(r"state_type\s*=\s*([a-z_]+)", cblk)
                stype = stype_m.group(1) if stype_m else "incorporated"
                blocks.append({"owner": owner, "provs": provs, "state_type": stype})
            raw_states[sid] = {"blocks": blocks, "claims": claims, "homelands": homelands}

    prov_to_rid: dict[int, int] = {}
    instances: list[dict] = []

    flat_codes = codes.ravel()
    h, w = codes.shape

    # Precompute centroids & pixel areas only for provinces inside MODERN_STATE_PARTITIONS
    part_hexes: list[int] = sorted({
        int(phex)
        for psid in MODERN_STATE_PARTITIONS
        if psid in state_meta
        for phex in state_meta[psid]["provs"]
    })
    prov_cen: dict[int, tuple[float, float, int]] = {}
    if part_hexes:
        p_lut = np.zeros(1 << 24, dtype=np.int32)
        for pidx, phx in enumerate(part_hexes, 1):
            p_lut[phx] = pidx
        p_map = p_lut[codes]
        pys, pxs = np.nonzero(p_map)
        pvals = p_map[pys, pxs]
        cnt = np.bincount(pvals, minlength=len(part_hexes) + 1)
        sumx = np.bincount(pvals, weights=pxs, minlength=len(part_hexes) + 1)
        sumy = np.bincount(pvals, weights=pys, minlength=len(part_hexes) + 1)
        for pidx, phx in enumerate(part_hexes, 1):
            c = int(cnt[pidx])
            if c > 0:
                cx = float(sumx[pidx]) / c
                cy = float(sumy[pidx]) / c
                lon = -180.0 + (cx / w) * LON_SPAN
                lat = float(px_to_lonlat(cx, cy)[1])
                prov_cen[phx] = (lon, lat, c)
    lr_same = codes[:, 1:] != codes[:, :-1]
    ud_same = codes[1:, :] != codes[:-1, :]
    adj_provs: dict[int, set[int]] = defaultdict(set)
    ys, xs = np.where(lr_same)
    for y, x in zip(ys.tolist(), xs.tolist()):
        a, b = int(codes[y, x]), int(codes[y, x + 1])
        adj_provs[a].add(b)
        adj_provs[b].add(a)
    ys, xs = np.where(ud_same)
    for y, x in zip(ys.tolist(), xs.tolist()):
        a, b = int(codes[y, x]), int(codes[y + 1, x])
        adj_provs[a].add(b)
        adj_provs[b].add(a)

    for sid in sorted(state_meta.keys()):
        entry = raw_states.get(sid)
        if not entry or not entry["blocks"]:
            continue
        powner: dict[int, str] = {}
        stypes: dict[str, str] = {}
        for blk in entry["blocks"]:
            own = blk["owner"]
            if blk["state_type"] == "incorporated" or own not in stypes:
                stypes[own] = blk["state_type"]
            for phex in blk["provs"]:
                powner[phex] = own
        if not powner:
            continue
        dom_owner = Counter(powner.values()).most_common(1)[0][0]
        for phex in state_meta[sid]["provs"]:
            if phex not in powner:
                votes = Counter()
                for nb in adj_provs.get(phex, ()):
                    if nb in powner:
                        votes[powner[nb]] += 1
                powner[phex] = votes.most_common(1)[0][0] if votes else dom_owner

        by_own: dict[str, set[int]] = defaultdict(set)
        for phex, own in powner.items():
            by_own[own].add(phex)
        is_split = len(by_own) > 1
        part_rules = MODERN_STATE_PARTITIONS.get(sid)
        for own, prov_set in by_own.items():
            if not part_rules:
                ridx = len(instances)
                rid = f"{sid}__{own}" if is_split else sid
                instances.append({
                    "id": rid,
                    "state_id": sid,
                    "owner": own,
                    "provs": prov_set,
                    "state_type": stypes.get(own, "incorporated"),
                    "claims": entry["claims"],
                    "homelands": entry["homelands"],
                    "is_split": is_split,
                    "sub_key": "",
                    "sub_name": "",
                    "area_share": 1.0,
                    "sub_count": 1,
                    "rid_idx": ridx,
                })
                for phex in prov_set:
                    prov_to_rid[phex] = ridx
                continue

            sub_buckets: dict[str, set[int]] = defaultdict(set)
            sub_names: dict[str, str] = {"": ""}
            sub_areas: dict[str, int] = defaultdict(int)
            total_own_area = 0
            for phex in prov_set:
                lon, lat, p_area = prov_cen.get(phex, (0.0, 0.0, 1))
                total_own_area += p_area
                hit_k = ""
                hit_zh = ""
                for sk, szh, pred in part_rules:
                    matched = (phex in pred) if isinstance(pred, set) else bool(pred(lon, lat, phex))
                    if matched:
                        hit_k = sk
                        hit_zh = szh
                        break
                sub_buckets[hit_k].add(phex)
                if hit_k:
                    sub_names[hit_k] = hit_zh
                sub_areas[hit_k] += p_area

            sub_count = len(sub_buckets)
            # Deterministic order: primary ("") first, then definition order
            ordered_keys = ([""] if "" in sub_buckets else []) + [
                sk for sk, _, _ in part_rules if sk in sub_buckets
            ]
            for sk in ordered_keys:
                s_provs = sub_buckets[sk]
                ridx = len(instances)
                if sk == "":
                    rid = f"{sid}__{own}" if is_split else sid
                else:
                    rid = f"{sid}__{sk}__{own}" if is_split else f"{sid}__{sk}"
                area_share = float(sub_areas[sk]) / max(1.0, float(total_own_area))
                instances.append({
                    "id": rid,
                    "state_id": sid,
                    "owner": own,
                    "provs": s_provs,
                    "state_type": stypes.get(own, "incorporated"),
                    "claims": entry["claims"],
                    "homelands": entry["homelands"],
                    "is_split": is_split,
                    "sub_key": sk,
                    "sub_name": sub_names.get(sk, ""),
                    "area_share": area_share,
                    "sub_count": sub_count,
                    "rid_idx": ridx,
                })
                for phex in s_provs:
                    prov_to_rid[phex] = ridx

    # Vectorized LUT from 24-bit RGB province code -> rid_idx (-1 sea, -2 lake)
    max_code = 1 << 24
    lut = np.full(max_code, -3, dtype=np.int32)
    sea_hex, lake_hex = _parse_default_map(source_dir)
    for hx in sea_hex:
        lut[hx] = -1
    for hx in lake_hex:
        lut[hx] = -2
    # Add any remaining 99_seas.txt provinces
    txt_seas = _strip_comments((source_dir / "map_data" / "state_regions" / "99_seas.txt").read_text(encoding="utf-8-sig"))
    for hx_s in re.findall(r"x[0-9a-fA-F]{6}", txt_seas):
        hx_v = int(hx_s[1:], 16)
        if lut[hx_v] == -3:
            lut[hx_v] = -1
    for phex, ridx in prov_to_rid.items():
        lut[phex] = ridx

    label_grid = lut[flat_codes].reshape((h, w))
    unassigned = int(np.sum(label_grid < -2))
    if unassigned > 0:
        raise RuntimeError(f"Unclassified map pixels detected: {unassigned}")

    return instances, label_grid


def _vectorize_coverage(label_grid: np.ndarray, num_regions: int, simplify_px: float = 0.88):
    """Exact topological pixel-crack vectorizer with C1 clamped-Chaikin shared-edge smoothing."""
    from border_smoother import vectorize_smooth_coverage

    geoms, stats = vectorize_smooth_coverage(
        label_grid,
        num_regions,
        px_to_lonlat,
        rdp_pre_px=max(0.45, min(1.25, simplify_px)),
        rdp_post_px=0.22,
        chaikin_cut1=1.85,
        chaikin_cut2=1.05,
        straight_pin_px=16.0,
    )
    print(
        f"[build_world] Smoothed watertight coverage: {stats['chains']} chains "
        f"(smooth={stats['smooth']}, mild={stats['mild']}, rdp={stats['rdp']}, raw={stats['raw']})"
    )
    return geoms


def _extract_rings_and_center(geom) -> tuple[list[list[list[float]]], list[list[list[float]]], list[float]]:
    if geom.is_empty:
        return [], [], [0.0, 0.0]
    parts = list(geom.geoms) if isinstance(geom, MultiPolygon) else [geom]
    parts = [p for p in parts if isinstance(p, Polygon) and not p.is_empty and p.area > 0.0]
    if not parts:
        return [], [], [0.0, 0.0]
    parts.sort(key=lambda g: g.area, reverse=True)

    exteriors: list[list[list[float]]] = []
    holes: list[list[list[float]]] = []
    for p in parts:
        ext = [[round(x, 4), round(y, 4)] for x, y in list(p.exterior.coords)[:-1]]
        if len(ext) >= 3:
            exteriors.append(ext)
        for intr in p.interiors:
            hr = [[round(x, 4), round(y, 4)] for x, y in list(intr.coords)[:-1]]
            if len(hr) >= 3:
                holes.append(hr)

    main_part = parts[0]
    try:
        lbl_pt = polylabel(main_part, tolerance=0.05)
        center = [round(lbl_pt.x, 4), round(lbl_pt.y, 4)]
    except Exception:
        rp = main_part.representative_point()
        center = [round(rp.x, 4), round(rp.y, 4)]
    return exteriors, holes, center


def build_document(source_dir: Path, simplify_px: float = 1.65) -> tuple[dict, np.ndarray, np.ndarray]:
    t0 = time.time()
    print(f"[build_world] Using source directory: {source_dir}")
    img = np.asarray(Image.open(source_dir / "map_data" / "provinces.png").convert("RGB"), dtype=np.uint32)
    codes = (img[:, :, 0] << 16) | (img[:, :, 1] << 8) | img[:, :, 2]

    state_meta, _, _, _ = _parse_state_regions(source_dir)
    country_defs = _parse_country_defs(source_dir)
    country_hist = _parse_country_histories(source_dir)
    culture_rel, culture_loc, religion_loc = _parse_cultures_and_localizations(source_dir)
    pops_map, pop_details = _parse_pops(source_dir, culture_rel)
    bld_map, mil_map = _parse_buildings(source_dir)
    subjects_map, relations_map, diplomacy_pacts, power_blocs_map = _parse_diplomacy(source_dir)

    c_loc = _load_yml_map(source_dir / "localization" / "simp_chinese" / "countries_l_simp_chinese.yml")
    s_loc = _load_yml_map(source_dir / "localization" / "simp_chinese" / "map" / "states_l_simp_chinese.yml")
    h_loc = _load_yml_map(source_dir / "localization" / "simp_chinese" / "hub_names_l_simp_chinese.yml")

    instances, label_grid = _build_state_instances(source_dir, state_meta, codes)
    del img, codes
    n_reg = len(instances)
    print(f"[build_world] Parsed {n_reg} state instances across {len({it['owner'] for it in instances})} countries in {time.time() - t0:.2f}s")

    # Pixel-derived coastal flags & land neighbors (with horizontal dateline wrap)
    is_coastal = np.zeros(n_reg, dtype=bool)
    neighbors: list[set[int]] = [set() for _ in range(n_reg)]

    lr_diff = label_grid[:, 1:] != label_grid[:, :-1]
    ys, xs = np.where(lr_diff)
    a_lr = label_grid[ys, xs]
    b_lr = label_grid[ys, xs + 1]
    # Coastal: land (>=0) adjacent to sea (-1)
    for a, b in zip(a_lr.tolist(), b_lr.tolist()):
        if a >= 0 and b >= 0:
            neighbors[a].add(b)
            neighbors[b].add(a)
        elif a >= 0 and b == -1:
            is_coastal[a] = True
        elif b >= 0 and a == -1:
            is_coastal[b] = True

    # Dateline wrap (x=0 vs x=W-1)
    col_l = label_grid[:, 0]
    col_r = label_grid[:, -1]
    wm = col_l != col_r
    for a, b in zip(col_l[wm].tolist(), col_r[wm].tolist()):
        if a >= 0 and b >= 0:
            neighbors[a].add(b)
            neighbors[b].add(a)
        elif a >= 0 and b == -1:
            is_coastal[a] = True
        elif b >= 0 and a == -1:
            is_coastal[b] = True

    ud_diff = label_grid[1:, :] != label_grid[:-1, :]
    ys, xs = np.where(ud_diff)
    a_ud = label_grid[ys, xs]
    b_ud = label_grid[ys + 1, xs]
    for a, b in zip(a_ud.tolist(), b_ud.tolist()):
        if a >= 0 and b >= 0:
            neighbors[a].add(b)
            neighbors[b].add(a)
        elif a >= 0 and b == -1:
            is_coastal[a] = True
        elif b >= 0 and a == -1:
            is_coastal[b] = True

    area_counts = np.bincount(label_grid[label_grid >= 0], minlength=n_reg)

    t1 = time.time()
    simp_geoms = _vectorize_coverage(label_grid, n_reg, simplify_px=simplify_px)
    print(f"[build_world] Vectorized & validated watertight coverage ({simplify_px}px) in {time.time() - t1:.2f}s")

    # Apportion buildings and pops cleanly across any modern sub-partition instances
    so_groups: dict[tuple[str, str], list[int]] = defaultdict(list)
    inst_geoms: list[tuple[list, list, list]] = []
    for idx, it in enumerate(instances):
        exteriors, holes, center = _extract_rings_and_center(simp_geoms[idx])
        inst_geoms.append((exteriors, holes, center))
        if exteriors:
            so_groups[(it["state_id"], it["owner"])].append(idx)

    inst_blds: dict[int, dict[str, int]] = {}
    inst_pops: dict[int, int] = {}
    inst_pop_units: dict[int, int] = {}
    for so_key, idxs in so_groups.items():
        base_blds = dict(bld_map.get(so_key, {}))
        base_pop = pops_map.get(so_key, 15000)
        if len(idxs) == 1:
            inst_blds[idxs[0]] = base_blds
            inst_pops[idxs[0]] = base_pop
            continue
        shares = [instances[i]["area_share"] for i in idxs]
        tot_s = max(1e-9, sum(shares))
        norm_s = [s / tot_s for s in shares]
        # Apportion integer population by largest remainder so sum == base_pop exactly;
        # keep a minimum playable population by borrowing from the largest share, never
        # by inflating the total (old max(5000, floor) bug turned 10000 into 9000+5000).
        int_p = apportion_largest_remainder(base_pop, norm_s)
        int_p = enforce_min_by_borrowing(int_p, norm_s, 5000)
        # Output rounding (0.0001M units) must also conserve the parent total, with the
        # same 0.012M parent-level floor used for unsplit regions.
        base_units = max(120, int(round(base_pop / 100.0)))
        unit_p = apportion_largest_remainder(base_units, norm_s)
        unit_p = enforce_min_by_borrowing(unit_p, norm_s, 50)
        for j, i in enumerate(idxs):
            inst_pops[i] = int_p[j]
            inst_pop_units[i] = unit_p[j]
            inst_blds[i] = {}
        # Apportion each building type by largest remainder so building count is exact
        for bid, total_lv in base_blds.items():
            if total_lv <= 0:
                continue
            floors = apportion_largest_remainder(total_lv, norm_s)
            for j, i in enumerate(idxs):
                if floors[j] > 0:
                    inst_blds[i][bid] = floors[j]

    # Assemble regions & aggregate countries
    regions_out: list[dict] = []
    country_acc: dict[str, dict] = {}
    used_cultures: set[str] = set()
    used_religions: set[str] = set()
    coord_count = 0

    for idx, it in enumerate(instances):
        sid = it["state_id"]
        owner = it["owner"]
        meta = state_meta[sid]
        exteriors, holes, center = inst_geoms[idx]
        if not exteriors:
            continue
        coord_count += sum(len(r) for r in exteriors) + sum(len(r) for r in holes)
        if idx in inst_pop_units:
            # Split instance: pre-conserved 0.0001M units (no upward clamp per split).
            pop_m = inst_pop_units[idx] / 10000.0
        else:
            pop_raw = inst_pops.get(idx, pops_map.get((sid, owner), 15000))
            pop_m = max(0.012, round(pop_raw / 1_000_000.0, 4))
        coastal = bool(is_coastal[idx])
        res_zh = _pick_resource_zh(meta, coastal)
        s_zh = s_loc.get(sid, sid.replace("STATE_", "").replace("_", " ").title())
        sub_name = it.get("sub_name", "")
        if sub_name:
            if it["is_split"]:
                o_short = TAG_SHORT_ZH.get(owner) or COUNTRY_NAME_OVERRIDES.get(owner, c_loc.get(owner, owner))[:2]
                reg_name = f"{sub_name}（{o_short}）"
            else:
                reg_name = sub_name
        elif it["is_split"]:
            o_short = TAG_SHORT_ZH.get(owner) or COUNTRY_NAME_OVERRIDES.get(owner, c_loc.get(owner, owner))[:2]
            reg_name = f"{s_zh}（{o_short}）"
        else:
            reg_name = s_zh

        city_zh = REGION_CITY_OVERRIDES.get(it["id"], "") or (sub_name if sub_name else (h_loc.get(f"HUB_NAME_{sid}_city", "") or s_zh))
        nbr_ids = sorted(instances[n]["id"] for n in neighbors[idx] if instances[n]["id"] != it["id"])

        pdet = pop_details.get((sid, owner))
        cultures_top: list[list] = []
        religions_top: list[list] = []
        slave_share = 0.0
        strata_seed: dict[str, float] = {}
        if pdet:
            tot_det = max(1, sum(pdet["cultures"].values()))
            for cid, cnt in pdet["cultures"].most_common(3):
                used_cultures.add(cid)
                cultures_top.append([cid, round(cnt / tot_det, 4)])
            for rel_id, cnt in pdet["religions"].most_common(2):
                used_religions.add(rel_id)
                religions_top.append([rel_id, round(cnt / tot_det, 4)])
            slave_cnt = int(pdet["pop_types"].get("slaves", 0))
            if slave_cnt > 0:
                slave_share = round(min(0.65, slave_cnt / tot_det), 4)
            for pt, cnt in pdet["pop_types"].items():
                if pt != "slaves" and cnt > 0:
                    strata_seed[pt] = round(min(0.35, cnt / tot_det), 4)

        arable_val = meta["arable_land"]
        if it.get("sub_count", 1) > 1:
            arable_val = max(4, int(round(arable_val * it.get("area_share", 1.0))))

        claims_out = list(it["claims"])
        if owner == "HBC":
            claims_out = ["HBC"]
        elif owner == "ORG":
            claims_out = ["ORG"]
        elif sid in CANADA_COLONIAL_CLAIMS:
            owner_def = country_defs.get(owner, {})
            if str(owner_def.get("country_type", "")) == "decentralized":
                claims_out = [CANADA_COLONIAL_CLAIMS[sid]]

        reg_obj = {
            "id": it["id"],
            "state_id": sid,
            "parent_state": sid,
            "name": reg_name,
            "city": city_zh,
            "owner": owner,
            "population": pop_m,
            "resource": res_zh,
            "coastal": coastal,
            "terrain": TERRAIN_ZH.get(meta.get("subs_building", "").replace("building_subsistence_", ""), "平原"),
            "malaria": meta["malaria"],
            "continent": meta["continent"],
            "incorporated": it["state_type"] == "incorporated",
            "arable_land": arable_val,
            "center": center,
            "polygons": exteriors,
            "neighbors": nbr_ids,
            "claims": claims_out,
            "starting_buildings": dict(inst_blds.get(idx, {})),
            "cultures": cultures_top,
            "religions": religions_top,
            "slave_share": slave_share,
            "strata_seed": strata_seed,
        }
        if holes:
            reg_obj["holes"] = holes
        regions_out.append(reg_obj)

        acc = country_acc.setdefault(owner, {
            "regions": [],
            "pop_m": 0.0,
            "total_area": 0.0,
            "blds": 0,
            "coastal": False,
        })
        acc["regions"].append(reg_obj)
        acc["pop_m"] += pop_m
        acc["total_area"] += max(1.0, float(area_counts[idx]))
        acc["coastal"] = acc["coastal"] or coastal

    # Populate missing starting buildings for empty non-decentralized regions and sparse capitals
    for tag, acc in country_acc.items():
        cdef = country_defs.get(tag, {"color": "#8a8576", "country_type": "unrecognized", "tier": "principality", "capital_state": ""})
        ctype = cdef["country_type"]
        if ctype == "decentralized":
            for reg_obj in acc["regions"]:
                acc["blds"] += sum(reg_obj["starting_buildings"].values())
            continue
        is_rec = ctype in ("recognized", "colonial", "company")
        cap_state = cdef.get("capital_state", "")
        cap_reg_tmp = next((r for r in acc["regions"] if r["state_id"] == cap_state), None)
        if cap_reg_tmp is None:
            cap_reg_tmp = max(acc["regions"], key=lambda r: r["population"])
        for reg_obj in acc["regions"]:
            sb = reg_obj["starting_buildings"]
            is_cap = reg_obj["id"] == cap_reg_tmp["id"]
            if not sb:
                pm = float(reg_obj["population"])
                res_zh = reg_obj["resource"]
                terr = reg_obj["terrain"]
                base_lv = max(1, min(4, int(round(pm * 1.35 + 0.45))))
                if terr in ("荒漠", "稀树草原", "冻原"):
                    sb["ranch"] = base_lv
                else:
                    sb["farm"] = base_lv
                    if pm >= 0.45:
                        sb["ranch"] = 1
                if res_zh == "煤炭" and (is_rec or pm >= 0.12):
                    sb["coal"] = 1 if pm < 0.8 else 2
                elif res_zh == "铁矿":
                    sb["iron"] = 1 if pm < 0.9 else 2
                elif res_zh == "木材":
                    sb["logging"] = 1 if pm < 0.7 else 2
                elif res_zh == "棉花":
                    sb["cotton"] = 1
                elif res_zh == "丝绸":
                    if "ASSAM" in reg_obj["id"] or "HIMALAYA" in reg_obj["id"]:
                        sb["tea_plantation"] = 1
                    else:
                        sb["silk_plantation"] = 1
                if reg_obj["coastal"]:
                    if res_zh == "港口" or pm >= 0.06 or is_cap:
                        sb["fishing"] = 1
                    if is_cap or res_zh == "港口" or pm >= 0.08:
                        sb["port"] = 1
                if pm >= 0.50 and "logging" not in sb and terr not in ("荒漠",):
                    sb["logging"] = 1
                if pm >= 0.80:
                    sb["tools"] = 1
                    if is_rec and "textile" not in sb:
                        sb["textile"] = 1
                if is_cap:
                    sb.setdefault("government_admin", 1)
                    sb.setdefault("trade_center", 1)
                    sb.setdefault("barracks", 1 if pm < 0.8 else 2)
                elif pm >= 0.90:
                    sb["barracks"] = 2
                    sb["government_admin"] = 1
            elif is_cap:
                sb.setdefault("government_admin", 1)
                if reg_obj["coastal"] and "port" not in sb:
                    sb["port"] = 1
            acc["blds"] += sum(sb.values())

    # Build countries dictionary
    countries_out: dict[str, dict] = {}
    for tag, acc in sorted(country_acc.items()):
        cdef = country_defs.get(tag, {"color": "#8a8576", "country_type": "unrecognized", "tier": "principality", "capital_state": ""})
        chist = country_hist.get(tag, {"tech": [], "laws": [], "tech_tier": 5})
        ctype = cdef["country_type"]
        is_dec = ctype == "decentralized"
        tier = cdef["tier"]

        # Resolve capital region belonging to this tag
        cap_state = cdef.get("capital_state", "")
        cap_reg = None
        for r in acc["regions"]:
            if r["state_id"] == cap_state:
                cap_reg = r
                break
        if cap_reg is None:
            cap_reg = max(acc["regions"], key=lambda r: r["population"])

        tier_base = {"hegemony": 55, "empire": 45, "kingdom": 28, "grand_principality": 18, "principality": 12, "city_state": 10}.get(tier, 12)
        type_mult = 1.65 if ctype == "recognized" else (1.2 if ctype in ("colonial", "company") else (0.25 if is_dec else 0.78))
        pop_bonus = min(65.0, math.sqrt(max(0.05, acc["pop_m"])) * 4.2)
        bld_bonus = min(40.0, acc["blds"] * 0.45)
        prestige = 3 if is_dec else max(8, int(round(tier_base * type_mult + pop_bonus + bld_bonus)))
        if tag in ("GBR", "FRA", "PRU", "AUS", "RUS", "USA", "CHI", "TUR", "SPA"):
            prestige = max(prestige, {"GBR": 132, "FRA": 110, "RUS": 102, "AUS": 92, "PRU": 88, "USA": 84, "CHI": 96, "TUR": 72, "SPA": 68}[tag])

        # Default AI treasury scaled cleanly from economy size
        treasury = max(8000.0, round(acc["pop_m"] * 4200.0 + acc["blds"] * 350.0, -2))
        if tag in ("GBR", "FRA", "RUS", "USA", "PRU", "AUS", "CHI"):
            treasury = max(treasury, 180000.0)

        cname = COUNTRY_NAME_OVERRIDES.get(tag) or c_loc.get(tag, tag)
        sub_info = subjects_map.get(tag)
        laws_list = chist.get("laws", [])
        recognized = ctype in ("recognized", "colonial", "company")
        if is_dec:
            government = "松散部落"
        elif ctype == "company":
            government = "特许公司"
        elif ctype == "colonial":
            government = "殖民总督制"
        elif "parliamentary_republic" in laws_list or "governance" in laws_list:
            government = "议会共和制"
        elif "presidential_republic" in laws_list:
            government = "总统共和制"
        elif "theocracy" in laws_list:
            government = "神权政体"
        elif "council_republic" in laws_list:
            government = "委员会制"
        elif any(x in laws_list for x in ("wealth_voting", "census_voting", "universal_suffrage", "landed_voting")):
            government = "立宪君主制"
        else:
            government = "君主专制"

        tech_tier = int(chist.get("tech_tier", 5))
        lit_base = {1: 0.56, 2: 0.34, 3: 0.18, 4: 0.11, 5: 0.08}.get(tech_tier, 0.10)
        if "schools" in laws_list or "public_schools" in laws_list:
            lit_base += 0.08
        literacy = round(0.05 if is_dec else min(0.82, lit_base), 2)
        sol = 4.8 if is_dec else round({1: 12.2, 2: 9.8, 3: 7.9, 4: 6.4, 5: 5.5}.get(tech_tier, 6.2) + (0.8 if recognized else 0.0), 1)
        mil_entry = mil_map.get(tag, {})
        raw_army = int(mil_entry.get("army", 0))
        raw_navy = int(mil_entry.get("navy", 0))
        army_val = max(1 if is_dec else 3, int(round(raw_army * 0.85))) if raw_army > 0 else max(1 if is_dec else 3, int(round(math.sqrt(max(0.1, acc["pop_m"])) * (1.2 if is_dec else 2.5))))
        navy_val = max(1, int(round(raw_navy * 0.90))) if raw_navy > 0 and acc["coastal"] else (2 if acc["coastal"] and not is_dec and acc["pop_m"] >= 1.5 else 0)

        countries_out[tag] = {
            "id": tag,
            "name": cname,
            "color": cdef["color"],
            "country_type": ctype,
            "tier": tier,
            "continent": cap_reg["continent"],
            "government": government,
            "capital": "维多利亚" if tag == "ORG" else (cap_reg.get("city") or cap_reg["name"]),
            "recognized": recognized,
            "decentralized": is_dec,
            "playable": not is_dec,
            "featured": tag in FEATURED_MAJORS,
            "prestige": prestige,
            "default_region": cap_reg["id"],
            "center": cap_reg["center"],
            "population": round(acc["pop_m"], 3),
            "sol": sol,
            "literacy": literacy,
            "army": army_val,
            "navy": navy_val,
            "treasury": treasury,
            "subject_of": sub_info["overlord"] if sub_info and sub_info["overlord"] in country_acc else "",
            "subject_type": sub_info["type"] if sub_info and sub_info["overlord"] in country_acc else "",
            "tech": chist.get("tech", []),
            "laws": laws_list,
            "coastal": acc["coastal"],
        }

    valid_cids = set(countries_out.keys())
    clean_pacts: dict[str, dict] = {}
    for cid in sorted(valid_cids):
        if countries_out[cid]["decentralized"]:
            continue
        raw_p = diplomacy_pacts.get(cid)
        if not raw_p:
            continue
        entry: dict = {}
        for k in ("defensive_pacts", "alliances", "guarantees", "trade_pacts", "investment_rights", "treaty_ports", "embargoes", "rivals"):
            vals = [x for x in raw_p.get(k, []) if x in valid_cids and x != cid]
            if vals:
                entry[k] = vals
        tr = {k: int(v) for k, v in raw_p.get("truces", {}).items() if k in valid_cids and k != cid and int(v) > 0}
        if tr:
            entry["truces"] = tr
        ob = {k: int(v) for k, v in raw_p.get("obligations", {}).items() if k in valid_cids and k != cid and int(v) > 0}
        if ob:
            entry["obligations"] = ob
        if entry:
            clean_pacts[cid] = entry

    clean_blocs: dict[str, dict] = {}
    for leader, pb in sorted(power_blocs_map.items()):
        if leader not in valid_cids:
            continue
        mems = [m for m in pb.get("members", []) if m in valid_cids and m != leader]
        if pb.get("identity") == "sovereign_empire":
            for c_id, c_meta in sorted(countries_out.items()):
                if c_meta.get("subject_of") == leader and c_id not in mems:
                    mems.append(c_id)
        clean_blocs[leader] = {
            "name": pb["name"],
            "identity": pb["identity"],
            "leader": leader,
            "cohesion": float(pb.get("cohesion", 72.0)),
            "principles": list(pb.get("principles", [])),
            "members": mems,
        }

    culture_names_out = {cid: culture_loc.get(cid, cid.replace("_", " ")) for cid in sorted(used_cultures)}
    religion_names_out = {rid: religion_loc.get(rid, rid.replace("_", " ")) for rid in sorted(used_religions)}

    doc = {
        "meta": {
            "epoch": 1836,
            "projection": "isotropic_planar",
            "extent": EXTENT,
            "atlas_size": list(ATLAS_SIZE),
            "region_count": len(regions_out),
            "country_count": len(countries_out),
            "decentralized_count": sum(1 for c in countries_out.values() if c["decentralized"]),
            "playable_count": sum(1 for c in countries_out.values() if c["playable"]),
            "coord_count": coord_count,
            "diplomacy_relations": relations_map,
            "diplomacy_pacts": clean_pacts,
            "power_blocs": clean_blocs,
            "culture_names": culture_names_out,
            "religion_names": religion_names_out,
        },
        "countries": countries_out,
        "regions": regions_out,
    }
    lake_mask = label_grid == -2
    return doc, label_grid, lake_mask


def _write_world_notes(doc: dict) -> None:
    meta = doc["meta"]
    lines = [
        f"World Baseline: 1836 ({meta['country_count']} nations & polities, {meta['region_count']} state regions)",
        f"Playable Sovereign / Subject / Colonial States: {meta['playable_count']}",
        f"Decentralized Polities: {meta['decentralized_count']}",
        f"Projection: Isotropic Planar {ATLAS_SIZE[0]}x{ATLAS_SIZE[1]}, Extent {EXTENT}",
        f"Vector Geometry Vertex Count: {meta['coord_count']} (Zero-Overlap Validated Coverage)",
    ]
    OUT_NOTES.parent.mkdir(parents=True, exist_ok=True)
    OUT_NOTES.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description="Compile 1836 world geometry, metadata, and parchment atlas.")
    parser.add_argument("--source-dir", type=str, default=None, help="Optional override to map/history data directory")
    parser.add_argument("--simplify", type=float, default=1.65, help="Coverage simplification tolerance in pixels")
    parser.add_argument("--skip-atlas", action="store_true", help="Skip PNG atlas rendering (JSON only)")
    args = parser.parse_args()

    src = locate_game_root(args.source_dir)
    doc, label_grid, lake_mask = build_document(src, simplify_px=args.simplify)

    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    _write_world_notes(doc)
    meta = doc["meta"]
    print(
        f"[build_world] Wrote {OUT_JSON.name} ({OUT_JSON.stat().st_size / 1024 / 1024:.2f} MB): "
        f"{meta['region_count']} regions, {meta['country_count']} countries "
        f"({meta['playable_count']} playable + {meta['decentralized_count']} decentralized), "
        f"{meta['coord_count']} coords."
    )

    if not args.skip_atlas:
        import gc
        gc.collect()
        t2 = time.time()
        atlas_renderer.render_atlas(
            doc,
            OUT_ATLAS,
            region_grid=label_grid,
            lake_mask=lake_mask,
            source_dir=src,
        )
        print(f"[build_world] Rendered {OUT_ATLAS.name} ({OUT_ATLAS.stat().st_size / 1024 / 1024:.2f} MB) in {time.time() - t2:.2f}s")


if __name__ == "__main__":
    main()
