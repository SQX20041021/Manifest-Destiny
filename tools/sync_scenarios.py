"""Synchronize scripts/data/scenarios_data.gd with 1836 world.json (291 playable nations, 1156 state regions)."""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORLD_PATH = ROOT / "assets" / "data" / "world.json"
GAME_DATA_PATH = ROOT / "scripts" / "game_data.gd"
SCENARIOS_PATH = ROOT / "scripts" / "data" / "scenarios_data.gd"

FEATURED_ORDER = ["USA", "GBR", "FRA", "PRU", "AUS", "RUS", "CHI", "JAP", "MEX", "BRZ", "NET", "TUR", "SPA"]

REGION_MIGRATION = {
    "NY": "STATE_NEW_YORK",
    "PA": "STATE_PENNSYLVANIA",
    "MA": "STATE_MASSACHUSETTS",
    "VA": "STATE_VIRGINIA",
    "OH": "STATE_OHIO",
    "GA": "STATE_GEORGIA",
    "ME": "STATE_MAINE",
    "LA": "STATE_LOUISIANA",
    "MD": "STATE_MARYLAND",
    "IL": "STATE_ILLINOIS",
    "MO": "STATE_MISSOURI",
    "SC": "STATE_SOUTH_CAROLINA",
    "CA": "STATE_CALIFORNIA",
    "TX": "STATE_TEXAS",
    "UK_HOME": "STATE_HOME_COUNTIES",
    "UK_LANCASHIRE": "STATE_LANCASHIRE",
    "UK_MIDLANDS": "STATE_MIDLANDS",
    "UK_YORKSHIRE": "STATE_YORKSHIRE",
    "UK_WALES": "STATE_WALES",
    "UK_NORTH": "STATE_WEST_COUNTRY",
    "UK_LOWLANDS": "STATE_LOWLANDS",
    "UK_LEINSTER": "STATE_LEINSTER",
    "UK_ANGLIA": "STATE_EAST_ANGLIA",
    "GEN_JAMAICA_ALL": "STATE_JAMAICA",
    "FR_IDF": "STATE_ILE_DE_FRANCE",
    "CN_ZHILI": "STATE_ZHILI",
    "CN_JIANGXI": "STATE_JIANGXI",
    "DE_BRANDENBURG_PRU": "STATE_BRANDENBURG",
    "EG_LOWER": "STATE_LOWER_EGYPT",
    "GEN_PANAMA_ALL": "STATE_PANAMA",
    "MX_MEXICO": "STATE_MEXICO",
    "MX_SONORA": "STATE_SONORA",
    "BR_RIO": "STATE_RIO_DE_JANEIRO",
    "RU_INGRIA": "STATE_INGRIA",
    "RU_MOSCOW": "STATE_MOSCOW",
    "AT_AUSTRIA": "STATE_AUSTRIA",
    "TR_EAST_THRACE": "STATE_EASTERN_THRACE",
}


def _gd_dict_to_json(block_text: str) -> dict:
    # Strip full-line # comments, remove trailing commas before } or ]
    cleaned = re.sub(r"#.*$", "", block_text, flags=re.M)
    cleaned = re.sub(r",(\s*[}\]])", r"\1", cleaned)
    return json.loads(cleaned)


def _valid_catalog_ids() -> tuple[set[str], set[str], set[str], set[str]]:
    txt = GAME_DATA_PATH.read_text(encoding="utf-8")

    def extract_const(name: str) -> set[str]:
        m = re.search(rf"const {name}\s*:=\s*\{{(.*?)\n\}}", txt, re.S)
        return set(re.findall(r'^\t"([a-z0-9_]+)"\s*:', m.group(1), re.M)) if m else set()

    return extract_const("TECHS"), extract_const("LAWS"), extract_const("COMPANIES"), extract_const("BUILDINGS")


def _tech_meta() -> dict:
    txt = GAME_DATA_PATH.read_text(encoding="utf-8")
    m = re.search(r"const TECHS\s*:=\s*(\{.*?\n\})", txt, re.S)
    if not m:
        return {}
    raw = _gd_dict_to_json(m.group(1))
    out = {}
    for tid, spec in raw.items():
        reqs = spec.get("reqs") or ([spec["requires"]] if spec.get("requires") else [])
        out[tid] = {"era": int(spec.get("era", 1)), "reqs": [str(r) for r in reqs if r]}
    return out


def _filter_1836_techs(techs: list[str], meta: dict, valid: set[str]) -> list[str]:
    kept = [t for t in techs if t in valid and meta.get(t, {}).get("era", 1) <= 2]
    changed = True
    while changed:
        changed = False
        for t in list(kept):
            for r in meta.get(t, {}).get("reqs", []):
                if r in valid and r not in kept:
                    kept.append(r)
                    changed = True
    return kept


def _fmt_inline(val) -> str:
    return json.dumps(val, ensure_ascii=False, separators=(", ", ": "))


def main() -> None:
    world = json.loads(WORLD_PATH.read_text(encoding="utf-8"))
    countries = world["countries"]
    regions_list = world["regions"]
    valid_techs, valid_laws, valid_comps, valid_blds = _valid_catalog_ids()
    tech_meta = _tech_meta()

    playable = {cid: c for cid, c in countries.items() if not c.get("decentralized", False)}
    owned_regions: dict[str, list[dict]] = {cid: [] for cid in playable}
    region_by_id = {r["id"]: r for r in regions_list}
    for r in regions_list:
        if r["owner"] in owned_regions:
            owned_regions[r["owner"]].append(r)

    old_txt = SCENARIOS_PATH.read_text(encoding="utf-8")
    m_rel = re.search(r"const RELATION_SEEDS\s*:=\s*(\{.*?\n\})", old_txt, re.S)
    m_scen = re.search(r"const COUNTRY_SCENARIOS\s*:=\s*(\{.*?\n\})", old_txt, re.S)
    old_rels: dict[str, dict[str, int]] = _gd_dict_to_json(m_rel.group(1))
    old_scens: dict[str, dict] = _gd_dict_to_json(m_scen.group(1))

    # Sort all playable tags consistently
    def sort_key(cid: str) -> tuple[int, str]:
        return (FEATURED_ORDER.index(cid), "") if cid in FEATURED_ORDER else (len(FEATURED_ORDER), cid)

    sorted_playable = sorted(playable.keys(), key=sort_key)

    # 1. CAPITAL_REGIONS
    cap_lines = ["extends RefCounted", "## 1836 scenario baselines: starting capitals, diplomatic relations, laws, technologies, buildings, and companies.", "", "const CAPITAL_REGIONS := {"]
    for cid in sorted_playable:
        cap_lines.append(f'\t"{cid}": "{playable[cid]["default_region"]}",')
    cap_lines.append("}")
    cap_lines.append("")

    # 2. RELATION_SEEDS: base from world.json diplomacy_relations + migrated old_rels
    merged_rels: dict[str, dict[str, int]] = {}
    raw_v3_rels: dict[str, dict[str, int]] = world.get("meta", {}).get("diplomacy_relations", {})
    for src, dst_map in raw_v3_rels.items():
        if src not in playable:
            continue
        for dst, val in dst_map.items():
            if dst in playable and dst != src:
                merged_rels.setdefault(src, {})[dst] = int(val)
    for old_src, dst_map in old_rels.items():
        ns = old_src
        if ns not in playable:
            continue
        for old_dst, val in dst_map.items():
            nd = old_dst
            if nd in playable and nd != ns:
                merged_rels.setdefault(ns, {})[nd] = int(val)

    rel_lines = ["const RELATION_SEEDS := {"]
    for cid in sorted(merged_rels.keys(), key=sort_key):
        pairs = merged_rels[cid]
        if not pairs:
            continue
        sorted_pairs = dict(sorted(pairs.items(), key=lambda kv: kv[0]))
        rel_lines.append(f'\t"{cid}": {_fmt_inline(sorted_pairs)},')
    rel_lines.append("}")
    rel_lines.append("")

    # 2b. INITIAL_DIPLOMACY & INITIAL_BLOCS from authoritative 1836 treaties/blocs
    raw_pacts: dict[str, dict] = world.get("meta", {}).get("diplomacy_pacts", {})
    pac_lines = ["const INITIAL_DIPLOMACY := {"]
    for cid in sorted(raw_pacts.keys(), key=sort_key):
        if cid not in playable:
            continue
        pac_lines.append(f'\t"{cid}": {_fmt_inline(raw_pacts[cid])},')
    pac_lines.append("}")
    pac_lines.append("")

    raw_blocs: dict[str, dict] = world.get("meta", {}).get("power_blocs", {})
    bloc_lines = ["const INITIAL_BLOCS := {"]
    for cid in sorted(raw_blocs.keys(), key=sort_key):
        if cid not in playable:
            continue
        bloc_lines.append(f'\t"{cid}": {_fmt_inline(raw_blocs[cid])},')
    bloc_lines.append("}")
    bloc_lines.append("")

    # 3. COUNTRY_SCENARIOS for all 291 playable nations
    scen_lines = ["const COUNTRY_SCENARIOS := {"]
    for cid in sorted_playable:
        cmeta = playable[cid]
        cur = old_scens.get(cid, {})

        pop = float(cmeta.get("population", 0.5))
        treasury = max(float(cur.get("treasury", 0.0)), float(cmeta.get("treasury", max(10000.0, round(pop * 4200.0, -2)))))
        inv_pool = max(float(cur.get("investment_pool", 0.0)), max(4000.0, min(85000.0, round(treasury * 0.14, -2))))
        authority = float(cur.get("authority", 60.0 if cmeta.get("recognized") else 55.0))
        influence = float(cur.get("influence", 80.0 if cid in FEATURED_ORDER else (45.0 if cmeta.get("recognized") else 30.0)))

        if cid == "USA":
            techs = []
        else:
            techs = []
            for t in list(cmeta.get("tech", [])) + list(cur.get("tech", [])):
                if t in valid_techs and t not in techs:
                    techs.append(t)
            techs = _filter_1836_techs(techs, tech_meta, valid_techs)

        # Use authoritative 1836 history laws for all nations except USA tutorial baseline
        if cid == "USA":
            raw_laws = []
        else:
            raw_laws = list(cmeta.get("laws", []))
            if not raw_laws and cur.get("laws"):
                raw_laws = list(cur.get("laws", []))
            if cid == "GBR" and "abolition" not in raw_laws:
                raw_laws.append("abolition")
        laws: list[str] = []
        for lid in raw_laws:
            if lid in valid_laws and lid not in laws:
                laws.append(lid)

        companies = [c for c in cur.get("companies", []) if c in valid_comps]

        # Build region buildings directly from world.json official starting_buildings
        reg_blds: dict[str, dict[str, int]] = {}
        for r in owned_regions[cid]:
            sb = {k: int(v) for k, v in r.get("starting_buildings", {}).items() if int(v) > 0 and k in valid_blds}
            if sb:
                reg_blds[r["id"]] = sb

        cap_id = cmeta["default_region"]
        cap_r = region_by_id.get(cap_id, {})
        cap_map = reg_blds.setdefault(cap_id, {})
        if not cap_map:
            cap_map["farm"] = 1
            cap_map["trade_center"] = 1
            if cap_r.get("coastal"):
                cap_map["port"] = 1
        if cid == "USA" and "STATE_NEW_YORK" in reg_blds:
            ny_map = reg_blds["STATE_NEW_YORK"]
            ny_map["farm"] = max(2, ny_map.get("farm", 0))
            ny_map["logging"] = max(1, ny_map.get("logging", 0))
            ny_map["tools"] = max(2, ny_map.get("tools", 0))
            ny_map["textile"] = max(3, ny_map.get("textile", 0))
            ny_map["trade_center"] = max(1, ny_map.get("trade_center", 0))
            ny_map["port"] = max(1, ny_map.get("port", 0))
        if cid == "USA" and "STATE_PENNSYLVANIA" in reg_blds:
            pa_map = reg_blds["STATE_PENNSYLVANIA"]
            pa_map["coal"] = max(3, pa_map.get("coal", 0))
            pa_map["iron"] = max(2, pa_map.get("iron", 0))
        if cid == "CHI" and "STATE_JIANGXI" in reg_blds:
            jx_map = reg_blds["STATE_JIANGXI"]
            jx_map["porcelain_kiln"] = max(3, jx_map.get("porcelain_kiln", 0))

        # Migrate private & methods keys onto actual owned STATE_* regions
        private_map: dict[str, dict[str, int]] = {}
        for old_r, pmap in cur.get("private", {}).items():
            nr = REGION_MIGRATION.get(old_r, old_r)
            if nr in reg_blds:
                kept = {b: min(int(v), reg_blds[nr][b]) for b, v in pmap.items() if b in reg_blds[nr] and int(v) > 0}
                if kept:
                    private_map[nr] = kept

        method_map: dict[str, dict[str, str]] = {}
        for old_r, mmap in cur.get("methods", {}).items():
            nr = REGION_MIGRATION.get(old_r, old_r)
            if nr in reg_blds:
                kept_m = {b: m for b, m in mmap.items() if b in reg_blds[nr]}
                if kept_m:
                    method_map[nr] = kept_m

        group_bias = cur.get("group_bias", {})
        group_approval = cur.get("group_approval", {})

        scen_lines.append(f'\t"{cid}": {{')
        scen_lines.append(f'\t\t"treasury": {treasury:.1f},')
        scen_lines.append(f'\t\t"investment_pool": {inv_pool:.1f},')
        scen_lines.append(f'\t\t"authority": {authority:.1f},')
        scen_lines.append(f'\t\t"influence": {influence:.1f},')
        scen_lines.append(f'\t\t"tech": {_fmt_inline(techs)},')
        scen_lines.append(f'\t\t"laws": {_fmt_inline(laws)},')
        scen_lines.append(f'\t\t"companies": {_fmt_inline(companies)},')
        scen_lines.append('\t\t"regions": {')
        for rid in sorted(reg_blds.keys()):
            scen_lines.append(f'\t\t\t"{rid}": {_fmt_inline(reg_blds[rid])},')
        scen_lines.append('\t\t},')
        scen_lines.append(f'\t\t"private": {_fmt_inline(private_map)},')
        scen_lines.append(f'\t\t"methods": {_fmt_inline(method_map)},')
        scen_lines.append(f'\t\t"group_bias": {_fmt_inline(group_bias)},')
        scen_lines.append(f'\t\t"group_approval": {_fmt_inline(group_approval)},')
        scen_lines.append('\t},')

    scen_lines.append("}")
    out_text = "\n".join(cap_lines + rel_lines + pac_lines + bloc_lines + scen_lines) + "\n"
    SCENARIOS_PATH.write_text(out_text, encoding="utf-8")
    print(f"[sync_scenarios] Wrote {SCENARIOS_PATH.relative_to(ROOT)}: {len(sorted_playable)} playable nations, {len(merged_rels)} relation hubs, {len(out_text.splitlines())} lines.")


if __name__ == "__main__":
    main()
