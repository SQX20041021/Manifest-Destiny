"""Build clean-room real-world geographic city gazetteer (assets/data/world_cities.json).

1. Converts ~260+ historically prominent 19th-century cities from public WGS84 (lon, lat)
   into our map's isotropic projection via the calibrated polynomial latitude curve,
   matches each city strictly into its containing region polygon from assets/data/world.json,
   and snaps coastal cities to their true harbor shoreline and river cities to their riverbank.
2. For all remaining regions among the 1,199 world regions, computes a physically realistic
   lowland/coastal/riverbank settlement position inside the region polygon (never placing towns
   on mountain peaks!).
3. Outputs assets/data/world_cities.json with multiple cities per major province so both 3D
   urban hubs and 3D close-up city nameplates reflect real geography.
"""

from __future__ import annotations

import json
import math
from pathlib import Path
import re
import sys

import cv2
import numpy as np
from PIL import Image
from shapely.geometry import Point, Polygon
from shapely.ops import nearest_points

try:
    from world_spec import MAP_HEIGHT, MAP_WIDTH, locate_game_root
except ImportError:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from world_spec import MAP_HEIGHT, MAP_WIDTH, locate_game_root

Image.MAX_IMAGE_PIXELS = None

PROJECT_ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = PROJECT_ROOT / "assets"
WORLD_JSON = ASSETS_DIR / "data" / "world.json"
OUT_CITIES = ASSETS_DIR / "data" / "world_cities.json"

BASE_W = 1600.0
BASE_H = 706.25
BASE_Y = 147.0
EXTENT = (-180.0, -79.453125, 180.0, 79.453125)

# Fallback empirically calibrated WGS84 real_lat -> map_lat curve
LAT_POLY = np.array([4.88944870e-05, -2.19160051e-04, 9.72016369e-01, -1.25890437e+01], dtype=np.float64)

# Curated cities directly anchored to local Victoria 3 map locators (state_region, "city"|"port"|"farm"|"mine"|"wood")
VIC3_LOCATOR_ANCHORS: dict[str, tuple[str, str]] = {
    # China & East Asia
    "香港": ("STATE_SHAOZHOU", "port"),
    "广州": ("STATE_GUANGDONG", "city"),
    "北京": ("STATE_BEIJING", "city"),
    "保定": ("STATE_ZHILI", "city"),
    "天津": ("STATE_BEIJING", "port"),
    "沈阳": ("STATE_SHENGJING", "city"),
    "大连": ("STATE_SHENGJING", "port"),
    "上海": ("STATE_SUZHOU", "city"),
    "南京": ("STATE_NANJING", "city"),
    "合肥": ("STATE_SOUTHERN_ANHUI", "city"),
    "武汉": ("STATE_EASTERN_HUBEI", "city"),
    "济南": ("STATE_SHANDONG", "city"),
    "青岛": ("STATE_SHANDONG", "port"),
    "台北": ("STATE_FORMOSA", "city"),
    "台南": ("STATE_FORMOSA", "wood"),
    "江户": ("STATE_KANTO", "city"),
    "横滨": ("STATE_KANTO", "port"),
    "京都": ("STATE_KYOTO", "city"),
    "大阪": ("STATE_KANSAI", "city"),
    "长崎": ("STATE_KYUSHU", "port"),
    "汉城": ("STATE_SEOUL", "city"),
    # SE & South Asia
    "新加坡": ("STATE_MALAYA", "port"),
    "加尔各答": ("STATE_WEST_BENGAL", "city"),
    "孟买": ("STATE_BOMBAY", "city"),
    "德里": ("STATE_DELHI", "city"),
    "马德拉斯": ("STATE_MADRAS", "city"),
    "科伦坡": ("STATE_CEYLON", "city"),
    "曼谷": ("STATE_BANGKOK", "city"),
    "河内": ("STATE_TONKIN", "city"),
    "西贡": ("STATE_MEKONG", "city"),
    "巴达维亚": ("STATE_WEST_JAVA", "city"),
    "马尼拉": ("STATE_LUZON", "city"),
    # Europe & MENA
    "伦敦": ("STATE_HOME_COUNTIES", "city"),
    "朴茨茅斯": ("STATE_HOME_COUNTIES", "port"),
    "巴黎": ("STATE_ILE_DE_FRANCE", "city"),
    "柏林": ("STATE_BRANDENBURG", "city"),
    "科隆": ("STATE_NORTH_RHINE", "city"),
    "埃森": ("STATE_WESTPHALIA", "wood"),
    "莱比锡": ("STATE_SAXONY", "mine"),
    "阿姆斯特丹": ("STATE_HOLLAND", "city"),
    "鹿特丹": ("STATE_HOLLAND", "port"),
    "布鲁塞尔": ("STATE_FLANDERS", "city"),
    "威尼斯": ("STATE_VENETIA", "port"),
    "罗马": ("STATE_LAZIO", "city"),
    "那不勒斯": ("STATE_CAMPANIA", "city"),
    "巴勒莫": ("STATE_SICILY", "city"),
    "墨西拿": ("STATE_SICILY", "port"),
    "巴塞罗那": ("STATE_CATALONIA", "city"),
    "里斯本": ("STATE_ESTREMADURA", "city"),
    "直布罗陀": ("STATE_UPPER_ANDALUSIA", "port"),
    "斯德哥尔摩": ("STATE_SVEALAND", "city"),
    "哥本哈根": ("STATE_ZEALAND", "city"),
    "赫尔辛基": ("STATE_UUSIMAA", "city"),
    "维也纳": ("STATE_AUSTRIA", "city"),
    "布拉格": ("STATE_BOHEMIA", "city"),
    "布达佩斯": ("STATE_CENTRAL_HUNGARY", "city"),
    "华沙": ("STATE_GREATER_POLAND", "city"),
    "克拉科夫": ("STATE_WEST_GALICIA", "city"),
    "圣彼得堡": ("STATE_INGRIA", "city"),
    "莫斯科": ("STATE_MOSCOW", "city"),
    "第比利斯": ("STATE_GREATER_CAUCASUS", "city"),
    "君士坦丁堡": ("STATE_EASTERN_THRACE", "city"),
    "塞萨洛尼基": ("STATE_MACEDONIA", "city"),
    "士麦那": ("STATE_AYDIN", "city"),
    "开罗": ("STATE_LOWER_EGYPT", "city"),
    "亚历山大": ("STATE_LOWER_EGYPT", "port"),
    "阿斯旺": ("STATE_EGYPTIAN_DESERT", "city"),
    "大马士革": ("STATE_SYRIA", "city"),
    "耶路撒冷": ("STATE_PALESTINE", "city"),
    "巴格达": ("STATE_BAGHDAD", "city"),
    "德黑兰": ("STATE_IRAKAJEMI", "city"),
    "亚丁": ("STATE_YEMEN", "city"),
    "塞得港": ("STATE_SINAI", "city"),
    # Americas, Africa & Oceania
    "纽约": ("STATE_NEW_YORK", "city"),
    "华盛顿": ("STATE_DISTRICT_OF_COLUMBIA", "city"),
    "费城": ("STATE_PENNSYLVANIA", "city"),
    "波士顿": ("STATE_MASSACHUSETTS", "city"),
    "新奥尔良": ("STATE_LOUISIANA", "port"),
    "芝加哥": ("STATE_ILLINOIS", "city"),
    "底特律": ("STATE_MICHIGAN", "city"),
    "辛辛那提": ("STATE_OHIO", "wood"),
    "旧金山": ("STATE_CALIFORNIA", "port"),
    "里约热内卢": ("STATE_RIO_DE_JANEIRO", "city"),
    "布宜诺斯艾利斯": ("STATE_BUENOS_AIRES", "city"),
    "开普敦": ("STATE_CAPE_COLONY", "city"),
    "德班": ("STATE_ZULULAND", "port"),
    "悉尼": ("STATE_NEW_SOUTH_WALES", "city"),
}


def _vic3_xz_to_map(x: float, z: float) -> tuple[float, float]:
    u = float(x) / float(MAP_WIDTH)
    v = 1.0 - (float(z) / float(MAP_HEIGHT))
    mlon = EXTENT[0] + u * (EXTENT[2] - EXTENT[0])
    mlat = EXTENT[3] - v * (EXTENT[3] - EXTENT[1])
    return mlon, max(-78.5, min(78.5, mlat))


def _load_vic3_locators() -> tuple[
    dict[str, tuple[float, float]],
    dict[str, tuple[float, float]],
    dict[str, dict[str, tuple[float, float]]],
    dict[str, dict[str, str]],
]:
    """Load official 5-type hub locators (city/port/farm/mine/wood) & Simplified Chinese hub names from local Vic3."""
    try:
        vic3_root = locate_game_root()
    except Exception:
        return {}, {}, {}, {}

    sr_ids: dict[str, int] = {}
    sr_dir = vic3_root / "map_data" / "state_regions"
    if sr_dir.exists():
        for sr_file in sorted(sr_dir.glob("*.txt")):
            txt = sr_file.read_text(encoding="utf-8-sig", errors="ignore")
            i, n = 0, len(txt)
            while i < n:
                m = re.search(r"(STATE_[A-Z0-9_]+)\s*=\s*\{", txt[i:])
                if not m:
                    break
                st = m.group(1)
                start = i + m.end()
                depth, j = 1, start
                while j < n and depth > 0:
                    ch = txt[j]
                    if ch == "{":
                        depth += 1
                    elif ch == "}":
                        depth -= 1
                    j += 1
                body = txt[start : j - 1]
                im = re.search(r"\bid\s*=\s*(\d+)", body)
                if im:
                    sr_ids[st] = int(im.group(1))
                i = j

    def _parse_locs(rel_path: str) -> dict[int, tuple[float, float]]:
        p = vic3_root / rel_path
        if not p.exists():
            return {}
        content = p.read_text(encoding="utf-8-sig", errors="ignore")
        return {
            int(m.group(1)): (float(m.group(2)), float(m.group(3)))
            for m in re.finditer(r"id=(\d+)\s+position=\{\s*([-\d.]+)\s+[-\d.]+\s+([-\d.]+)\s*\}", content)
        }

    hub_types = ("city", "port", "farm", "mine", "wood")
    raw_by_type: dict[str, dict[int, tuple[float, float]]] = {
        ht: _parse_locs(f"gfx/map/map_object_data/generated_map_object_locators_{ht}.txt")
        for ht in hub_types
    }

    hub_names_raw: dict[str, str] = {}
    for lf in ("hub_names_l_simp_chinese.yml", "dynamic_state_and_hub_names_l_simp_chinese.yml"):
        lp = vic3_root / "localization" / "simp_chinese" / lf
        if not lp.exists():
            continue
        for line in lp.read_text(encoding="utf-8-sig", errors="ignore").splitlines():
            m = re.match(r'\s*(HUB_NAME_[A-Za-z0-9_]+):\d*\s+"([^"]+)"', line)
            if m and m.group(1) not in hub_names_raw:
                hub_names_raw[m.group(1)] = m.group(2).strip()

    city_pos: dict[str, tuple[float, float]] = {}
    port_pos: dict[str, tuple[float, float]] = {}
    all_hub_pos: dict[str, dict[str, tuple[float, float]]] = {}
    all_hub_zh: dict[str, dict[str, str]] = {}
    for st, sid in sr_ids.items():
        hp: dict[str, tuple[float, float]] = {}
        hz: dict[str, str] = {}
        for ht in hub_types:
            if sid in raw_by_type[ht]:
                rx, rz = raw_by_type[ht][sid]
                if rx <= 1.0 and rz <= 1.0:
                    continue
                pos = _vic3_xz_to_map(rx, rz)
                hp[ht] = pos
                if ht == "city":
                    city_pos[st] = pos
                elif ht == "port":
                    port_pos[st] = pos
            zh = hub_names_raw.get(f"HUB_NAME_{st}_{ht}", "")
            if zh:
                hz[ht] = zh
        if hp:
            all_hub_pos[st] = hp
        if hz:
            all_hub_zh[st] = hz
    return city_pos, port_pos, all_hub_pos, all_hub_zh


def _build_wgs84_calibrator(
    vic3_all_pos: dict[str, dict[str, tuple[float, float]]],
    vic3_all_zh: dict[str, dict[str, str]],
) -> tuple[np.ndarray, list[tuple[float, float, float, float]], dict[str, tuple[str, str, tuple[float, float]]]]:
    """Calibrate WGS84 -> Vic3 map projection using ALL verified Vic3 hub matches (~320+ global anchors)."""
    def _lookup_anchor(st_key: str, kind: str) -> tuple[float, float] | None:
        return vic3_all_pos.get(st_key, {}).get(kind)

    # Pass 1: seed calibration from explicit VIC3_LOCATOR_ANCHORS
    rlats0: list[float] = []
    vlats0: list[float] = []
    pairs0: list[tuple[float, float, float, float]] = []
    for cname, rlon, rlat, _tier, _is_c, _is_r in CURATED_CITIES:
        anc = VIC3_LOCATOR_ANCHORS.get(cname)
        if not anc:
            continue
        vpos = _lookup_anchor(anc[0], anc[1])
        if vpos is None:
            continue
        rlats0.append(rlat)
        vlats0.append(vpos[1])
        pairs0.append((rlon, rlat, vpos[0], vpos[1]))

    poly0 = np.polyfit(np.array(rlats0, dtype=np.float64), np.array(vlats0, dtype=np.float64), 5) if len(pairs0) >= 8 else LAT_POLY
    anchors0: list[tuple[float, float, float, float]] = []
    for rlon, rlat, vlon, vlat in pairs0:
        dlon = ((vlon - rlon + 180.0) % 360.0) - 180.0
        dlat = vlat - float(np.polyval(poly0, rlat))
        anchors0.append((rlon, rlat, dlon, dlat))

    # Build zh_name -> [(state, hub_type, pos)] lookup across all 5 hub types
    zh_to_hubs: dict[str, list[tuple[str, str, tuple[float, float]]]] = {}
    hub_prio = {"city": 0, "port": 1, "farm": 2, "mine": 3, "wood": 4}
    for st, hmap in vic3_all_zh.items():
        pmap = vic3_all_pos.get(st, {})
        for ht, nm in hmap.items():
            if ht in pmap:
                zh_to_hubs.setdefault(nm.strip(), []).append((st, ht, pmap[ht]))

    # Pass 2: auto-match every curated city with an exact Vic3 hub name within 2.2 deg of initial projection
    resolved_anchors: dict[str, tuple[str, str, tuple[float, float]]] = {}
    rlats: list[float] = []
    vlats: list[float] = []
    pairs: list[tuple[float, float, float, float]] = []
    for cname, rlon, rlat, _tier, _is_c, _is_r in CURATED_CITIES:
        pinned = PINNED_REGION.get(cname, "")
        anc = VIC3_LOCATOR_ANCHORS.get(cname)
        if anc:
            vpos = _lookup_anchor(anc[0], anc[1])
            if vpos is not None:
                resolved_anchors[cname] = (anc[0], anc[1], vpos)
                rlats.append(rlat)
                vlats.append(vpos[1])
                pairs.append((rlon, rlat, vpos[0], vpos[1]))
                continue
        est_lon, est_lat = _calibrated_wgs84_to_map(rlon, rlat, poly0, anchors0)
        cands = zh_to_hubs.get(cname, [])
        if cands:
            if pinned:
                pinned_base = pinned.split("__")[0]
                cands_in = [c for c in cands if c[0] == pinned_base]
                if not cands_in:
                    # Respect explicit region pin (e.g. Lanzhou pinned to STATE_GANSU) instead of pulling to neighbor state
                    continue
                cands = cands_in
            best = min(cands, key=lambda c: math.hypot(c[2][0] - est_lon, c[2][1] - est_lat) + hub_prio.get(c[1], 5) * 0.02)
            d_est = math.hypot(best[2][0] - est_lon, best[2][1] - est_lat)
            if d_est <= 2.2:
                resolved_anchors[cname] = best
                rlats.append(rlat)
                vlats.append(best[2][1])
                pairs.append((rlon, rlat, best[2][0], best[2][1]))

    poly = np.polyfit(np.array(rlats, dtype=np.float64), np.array(vlats, dtype=np.float64), 5) if len(pairs) >= 12 else poly0
    anchors: list[tuple[float, float, float, float]] = []
    for rlon, rlat, vlon, vlat in pairs:
        dlon = ((vlon - rlon + 180.0) % 360.0) - 180.0
        dlat = vlat - float(np.polyval(poly, rlat))
        anchors.append((rlon, rlat, dlon, dlat))
    return poly, anchors, resolved_anchors


def _calibrated_wgs84_to_map(
    rlon: float,
    rlat: float,
    poly: np.ndarray,
    anchors: list[tuple[float, float, float, float]],
) -> tuple[float, float]:
    base_lat = float(np.polyval(poly, rlat))
    mlon = ((rlon + 180.0) % 360.0) - 180.0
    mlat = base_lat
    if anchors:
        inv_2s2 = 1.0 / (2.0 * 9.0 * 9.0)
        w_sum = 0.0
        dlon_sum = 0.0
        dlat_sum = 0.0
        for a_lon, a_lat, dlon_a, dlat_a in anchors:
            dx = ((mlon - a_lon + 180.0) % 360.0) - 180.0
            dy = rlat - a_lat
            w = math.exp(-(dx * dx + dy * dy) * inv_2s2)
            if w > 1e-6:
                w_sum += w
                dlon_sum += w * dlon_a
                dlat_sum += w * dlat_a
        if w_sum > 1e-6:
            mlon = ((mlon + max(-6.0, min(6.0, dlon_sum / w_sum)) + 180.0) % 360.0) - 180.0
            mlat = base_lat + max(-6.0, min(6.0, dlat_sum / w_sum))
    return mlon, max(-78.5, min(78.5, mlat))


def wgs84_to_map(rlon: float, rlat: float) -> tuple[float, float]:
    mlat = float(np.polyval(LAT_POLY, rlat))
    mlon = ((rlon + 180.0) % 360.0) - 180.0
    mlat = max(-78.5, min(78.5, mlat))
    return (mlon, mlat)


def map_to_px(mlon: float, mlat: float, w: int, h: int) -> tuple[int, int]:
    u = (mlon - EXTENT[0]) / (EXTENT[2] - EXTENT[0])
    v = (EXTENT[3] - mlat) / (EXTENT[3] - EXTENT[1])
    px = int(round(u * w)) % w
    py = max(0, min(h - 1, int(round(v * h))))
    return px, py


def px_to_map(px: float, py: float, w: int, h: int) -> tuple[float, float]:
    mlon = EXTENT[0] + (px / float(w)) * (EXTENT[2] - EXTENT[0])
    mlat = EXTENT[3] - (py / float(h)) * (EXTENT[3] - EXTENT[1])
    return mlon, mlat


# Clean-room public geographic gazetteer of major 19th-century world cities:
# (name_zh, real_lon, real_lat, tier[3=megacity/capital, 2=major, 1=regional], coastal, river)
CURATED_CITIES: list[tuple[str, float, float, int, bool, bool]] = [
    # ── United States & Canada (multi-city per major state!) ──
    ("纽约", -74.01, 40.71, 3, True, True),
    ("奥尔巴尼", -73.76, 42.65, 2, False, True),
    ("布法罗", -78.88, 42.89, 2, False, False),
    ("罗切斯特", -77.61, 43.16, 1, False, False),
    ("锡拉丘兹", -76.15, 43.05, 1, False, False),
    ("华盛顿", -77.04, 38.90, 3, False, True),
    ("巴尔的摩", -76.61, 39.29, 2, True, False),
    ("费城", -75.16, 39.95, 3, False, True),
    ("匹兹堡", -80.00, 40.44, 2, False, True),
    ("哈里斯堡", -76.89, 40.27, 1, False, True),
    ("波士顿", -71.06, 42.36, 3, True, False),
    ("伍斯特", -71.80, 42.26, 1, False, False),
    ("纽黑文", -72.93, 41.31, 2, True, False),
    ("哈特福德", -72.68, 41.76, 1, False, True),
    ("普罗维登斯", -71.41, 41.82, 2, True, False),
    ("纽瓦克", -74.17, 40.74, 2, True, False),
    ("波特兰", -70.26, 43.66, 2, True, False),
    ("里士满", -77.44, 37.54, 2, False, True),
    ("诺福克", -76.29, 36.85, 2, True, False),
    ("查尔斯顿", -79.93, 32.78, 2, True, False),
    ("萨凡纳", -81.09, 32.08, 2, True, False),
    ("亚特兰大", -84.39, 33.75, 2, False, False),
    ("新奥尔良", -90.07, 29.95, 3, True, True),
    ("莫比尔", -88.04, 30.69, 1, True, False),
    ("孟菲斯", -90.05, 35.15, 2, False, True),
    ("纳什维尔", -86.78, 36.16, 1, False, True),
    ("路易斯维尔", -85.76, 38.25, 2, False, True),
    ("辛辛那提", -84.51, 39.10, 2, False, True),
    ("克利夫兰", -81.69, 41.50, 2, False, False),
    ("底特律", -83.05, 42.33, 2, False, True),
    ("芝加哥", -87.63, 41.88, 3, False, False),
    ("密尔沃基", -87.91, 43.04, 2, False, False),
    ("圣路易斯", -90.20, 38.63, 2, False, True),
    ("明尼阿波利斯", -93.27, 44.98, 2, False, True),
    ("堪萨斯城", -94.58, 39.10, 1, False, True),
    ("休斯敦", -95.37, 29.76, 2, True, False),
    ("加尔维斯敦", -94.80, 29.30, 1, True, False),
    ("奥斯汀", -97.74, 30.27, 2, False, True),
    ("圣安东尼奥", -98.49, 29.42, 1, False, False),
    ("旧金山", -122.42, 37.77, 3, True, False),
    ("洛杉矶", -118.24, 34.05, 2, True, False),
    ("圣迭戈", -117.16, 32.72, 1, True, False),
    ("萨克拉门托", -121.49, 38.58, 1, False, True),
    ("西雅图", -122.33, 47.61, 2, True, False),
    ("丹佛", -104.99, 39.74, 2, False, False),
    ("盐湖城", -111.89, 40.76, 1, False, False),
    ("圣奥古斯丁", -81.31, 29.90, 1, True, False),
    ("蒙特利尔", -73.57, 45.50, 3, False, True),
    ("魁北克", -71.21, 46.81, 2, True, True),
    ("多伦多", -79.38, 43.65, 2, False, False),
    ("渥太华", -75.70, 45.42, 2, False, True),
    ("哈利法克斯", -63.57, 44.65, 2, True, False),
    ("圣约翰斯", -52.71, 47.56, 1, True, False),
    ("温哥华", -123.12, 49.28, 2, True, False),
    # Additional key North American cities (Midwest, South, West & Canada)
    ("印第安纳波利斯", -86.16, 39.77, 2, False, True),
    ("哥伦布", -82.99, 39.96, 2, False, True),
    ("代顿", -84.19, 39.76, 2, False, True),
    ("斯普林菲尔德", -89.65, 39.80, 1, False, False),
    ("得梅因", -93.62, 41.59, 2, False, True),
    ("奥马哈", -95.93, 41.26, 2, False, True),
    ("小石城", -92.29, 34.75, 2, False, True),
    ("巴吞鲁日", -91.19, 30.45, 2, False, True),
    ("蒙哥马利", -86.30, 32.37, 2, False, True),
    ("诺克斯维尔", -83.92, 35.96, 1, False, True),
    ("夏洛特", -80.84, 35.23, 2, False, False),
    ("罗利", -78.64, 35.78, 2, False, False),
    ("威尔明顿", -77.94, 34.23, 2, True, True),
    ("杰克逊维尔", -81.66, 30.33, 2, True, True),
    ("坦帕", -82.46, 27.95, 2, True, False),
    ("彭萨科拉", -87.22, 30.42, 1, True, False),
    ("达拉斯", -96.80, 32.78, 2, False, True),
    ("埃尔帕索", -106.49, 31.76, 2, False, True),
    ("圣菲", -105.94, 35.69, 2, False, False),
    ("图森", -110.97, 32.22, 1, False, False),
    ("俄勒冈波特兰", -122.68, 45.52, 2, False, True),
    ("斯波坎", -117.43, 47.66, 1, False, True),
    ("圣何塞", -121.89, 37.34, 2, False, False),
    ("列克星敦", -84.50, 38.04, 1, False, False),
    ("温尼伯", -97.14, 49.90, 2, False, True),
    ("维多利亚", -123.37, 48.43, 2, True, False),
    ("圣约翰", -66.06, 45.27, 2, True, True),
    ("金斯顿港", -76.49, 44.23, 1, False, True),

    # ── British Isles (multi-city per English/Scottish/Irish state!) ──
    ("伦敦", -0.12, 51.51, 3, False, True),
    ("朴茨茅斯", -1.09, 50.80, 2, True, False),
    ("南安普敦", -1.40, 50.91, 1, True, False),
    ("布莱顿", -0.14, 50.82, 1, True, False),
    ("牛津", -1.26, 51.75, 2, False, True),
    ("剑桥", 0.12, 52.21, 2, False, False),
    ("诺里奇", 1.30, 52.63, 2, False, False),
    ("伊普斯威奇", 1.15, 52.06, 1, True, False),
    ("伯明翰", -1.90, 52.49, 3, False, False),
    ("诺丁汉", -1.15, 52.95, 2, False, True),
    ("莱斯特", -1.13, 52.64, 1, False, False),
    ("曼彻斯特", -2.24, 53.48, 3, False, False),
    ("利物浦", -2.99, 53.41, 3, True, False),
    ("利兹", -1.55, 53.80, 2, False, False),
    ("谢菲尔德", -1.47, 53.38, 2, False, False),
    ("约克", -1.08, 53.96, 1, False, False),
    ("赫尔", -0.34, 53.74, 1, True, False),
    ("纽卡斯尔", -1.61, 54.98, 2, True, False),
    ("布里斯托尔", -2.59, 51.45, 2, True, False),
    ("普利茅斯", -4.14, 50.38, 2, True, False),
    ("卡迪夫", -3.18, 51.48, 2, True, False),
    ("斯旺西", -3.94, 51.62, 1, True, False),
    ("爱丁堡", -3.19, 55.95, 3, True, False),
    ("格拉斯哥", -4.25, 55.86, 3, True, True),
    ("阿伯丁", -2.09, 57.15, 2, True, False),
    ("因弗内斯", -4.22, 57.48, 1, True, False),
    ("都柏林", -6.26, 53.35, 3, True, False),
    ("贝尔法斯特", -5.93, 54.60, 2, True, False),
    ("科克", -8.47, 51.90, 2, True, False),
    ("高威", -9.05, 53.27, 1, True, False),
    # Additional key British & Irish cities
    ("埃克塞特", -3.53, 50.72, 2, False, True),
    ("多佛", 1.31, 51.13, 2, True, False),
    ("巴斯", -2.36, 51.38, 1, False, True),
    ("考文垂", -1.51, 52.41, 2, False, False),
    ("德比", -1.47, 52.92, 1, False, True),
    ("桑德兰", -1.38, 54.91, 2, True, True),
    ("卡莱尔", -2.94, 54.89, 2, False, True),
    ("米德尔斯堡", -1.23, 54.57, 2, True, True),
    ("邓迪", -2.97, 56.46, 2, True, False),
    ("伦敦德里", -7.31, 55.00, 2, True, True),
    ("利默里克", -8.63, 52.66, 2, False, True),
    ("沃特福德", -7.11, 52.26, 1, True, True),

    # ── France & Low Countries ──
    ("巴黎", 2.35, 48.86, 3, False, True),
    ("鲁昂", 1.10, 49.44, 2, False, True),
    ("勒阿弗尔", 0.11, 49.49, 2, True, False),
    ("卡昂", -0.37, 49.18, 1, True, False),
    ("里尔", 3.06, 50.63, 2, False, False),
    ("加来", 1.86, 50.95, 1, True, False),
    ("布雷斯特", -4.49, 48.39, 2, True, False),
    ("南特", -1.55, 47.22, 2, True, True),
    ("波尔多", -0.58, 44.84, 3, True, True),
    ("图卢兹", 1.44, 43.60, 2, False, True),
    ("马赛", 5.37, 43.30, 3, True, False),
    ("土伦", 5.93, 43.12, 2, True, False),
    ("尼斯", 7.26, 43.70, 2, True, False),
    ("里昂", 4.84, 45.76, 3, False, True),
    ("斯特拉斯堡", 7.75, 48.58, 2, False, True),
    ("梅斯", 6.18, 49.12, 1, False, True),
    ("第戎", 5.04, 47.32, 1, False, False),
    ("奥尔良", 1.91, 47.90, 2, False, True),
    ("阿姆斯特丹", 4.90, 52.37, 3, True, False),
    ("鹿特丹", 4.48, 51.92, 2, True, True),
    ("海牙", 4.30, 52.07, 2, True, False),
    ("布鲁塞尔", 4.35, 50.85, 3, False, False),
    ("安特卫普", 4.40, 51.22, 2, True, True),
    ("根特", 3.72, 51.05, 1, False, False),
    ("列日", 5.57, 50.63, 2, False, True),
    # Additional key French & Benelux cities
    ("兰斯", 4.03, 49.26, 2, False, False),
    ("亚眠", 2.30, 49.89, 2, False, True),
    ("图尔", 0.69, 47.39, 2, False, True),
    ("瑟堡", -1.62, 49.64, 2, True, False),
    ("雷恩", -1.68, 48.11, 2, False, False),
    ("勒芒", 0.20, 48.00, 2, False, True),
    ("普瓦捷", 0.34, 46.58, 2, False, False),
    ("拉罗谢尔", -1.15, 46.16, 2, True, False),
    ("利摩日", 1.26, 45.83, 2, False, True),
    ("克莱蒙费朗", 3.08, 45.78, 2, False, False),
    ("圣艾蒂安", 4.39, 45.44, 2, False, False),
    ("格勒诺布尔", 5.72, 45.19, 2, False, True),
    ("蒙彼利埃", 3.88, 43.61, 2, False, False),
    ("阿维尼翁", 4.81, 43.95, 2, False, True),
    ("佩皮尼昂", 2.90, 42.70, 2, False, False),
    ("巴约讷", -1.47, 43.49, 2, True, True),
    ("南锡", 6.18, 48.69, 2, False, True),
    ("贝桑松", 6.02, 47.24, 2, False, True),
    ("格罗宁根", 6.57, 53.22, 2, False, False),
    ("乌得勒支", 5.12, 52.09, 2, False, True),
    ("卢森堡", 6.13, 49.61, 2, False, False),

    # ── Germany, Switzerland & Austria-Hungary ──
    ("柏林", 13.40, 52.52, 3, False, True),
    ("波茨坦", 13.06, 52.40, 1, False, True),
    ("汉堡", 9.99, 53.55, 3, True, True),
    ("不来梅", 8.80, 53.08, 2, True, True),
    ("吕贝克", 10.69, 53.87, 1, True, False),
    ("汉诺威", 9.74, 52.37, 2, False, False),
    ("科隆", 6.96, 50.94, 3, False, True),
    ("杜塞尔多夫", 6.77, 51.23, 2, False, True),
    ("埃森", 7.01, 51.46, 2, False, False),
    ("法兰克福", 8.68, 50.11, 3, False, True),
    ("美因茨", 8.25, 50.00, 1, False, True),
    ("慕尼黑", 11.58, 48.14, 3, False, True),
    ("纽伦堡", 11.08, 49.45, 2, False, False),
    ("斯图加特", 9.18, 48.78, 2, False, False),
    ("德累斯顿", 13.74, 51.05, 2, False, True),
    ("莱比锡", 12.37, 51.34, 2, False, False),
    ("马格德堡", 11.63, 52.13, 1, False, True),
    ("什切青", 14.55, 53.43, 2, True, True),
    ("但泽", 18.65, 54.35, 2, True, True),
    ("柯尼斯堡", 20.51, 54.71, 2, True, False),
    ("布雷斯劳", 17.04, 51.11, 2, False, True),
    ("波森", 16.93, 52.41, 2, False, True),
    ("苏黎世", 8.54, 47.37, 2, False, False),
    ("伯尔尼", 7.45, 46.95, 2, False, False),
    ("日内瓦", 6.14, 46.20, 2, False, False),
    ("维也纳", 16.37, 48.21, 3, False, True),
    ("格拉茨", 15.44, 47.07, 2, False, False),
    ("因斯布鲁克", 11.40, 47.27, 1, False, False),
    ("布拉格", 14.44, 50.08, 3, False, True),
    ("布尔诺", 16.61, 49.20, 1, False, False),
    ("布达佩斯", 19.04, 47.50, 3, False, True),
    ("普雷斯堡", 17.11, 48.15, 1, False, True),
    ("萨格勒布", 15.98, 45.81, 2, False, True),
    ("的里雅斯特", 13.78, 45.65, 2, True, False),
    ("克拉科夫", 19.94, 50.06, 2, False, True),
    ("利沃夫", 24.03, 49.84, 2, False, False),
    # Additional key German, Swiss & Austro-Hungarian cities
    ("基尔", 10.14, 54.32, 2, True, False),
    ("罗斯托克", 12.14, 54.09, 2, True, False),
    ("明斯特", 7.63, 51.96, 2, False, False),
    ("多特蒙德", 7.47, 51.51, 2, False, False),
    ("亚琛", 6.08, 50.78, 2, False, False),
    ("科布伦茨", 7.60, 50.36, 2, False, True),
    ("特里尔", 6.64, 49.76, 1, False, True),
    ("卡塞尔", 9.50, 51.31, 2, False, True),
    ("不伦瑞克", 10.52, 52.27, 2, False, False),
    ("埃尔福特", 11.03, 50.98, 2, False, False),
    ("哈雷", 11.97, 51.48, 2, False, True),
    ("开姆尼茨", 12.92, 50.83, 2, False, False),
    ("曼海姆", 8.47, 49.49, 2, False, True),
    ("卡尔斯鲁厄", 8.40, 49.01, 2, False, False),
    ("弗赖堡", 7.85, 48.00, 2, False, False),
    ("乌尔姆", 9.99, 48.40, 2, False, True),
    ("奥格斯堡", 10.90, 48.37, 2, False, True),
    ("雷根斯堡", 12.10, 49.01, 2, False, True),
    ("维尔茨堡", 9.95, 49.79, 2, False, True),
    ("巴塞尔", 7.59, 47.56, 2, False, True),
    ("洛桑", 6.63, 46.52, 1, False, False),
    ("林茨", 14.29, 48.31, 2, False, True),
    ("萨尔茨堡", 13.05, 47.80, 2, False, True),
    ("比尔森", 13.38, 49.75, 2, False, True),
    ("俄斯特拉发", 18.29, 49.82, 2, False, True),
    ("德布勒森", 21.63, 47.53, 2, False, False),
    ("塞格德", 20.15, 46.25, 2, False, True),
    ("佩奇", 18.23, 46.07, 2, False, False),
    ("蒂米什瓦拉", 21.23, 45.75, 2, False, False),
    ("克卢日", 23.59, 46.77, 2, False, False),
    ("布拉索夫", 25.60, 45.65, 2, False, False),
    ("卢布尔雅那", 14.51, 46.06, 2, False, False),
    ("斯普利特", 16.44, 43.51, 2, True, False),
    ("杜布罗夫尼克", 18.09, 42.65, 2, True, False),

    # ── Italy, Spain & Portugal ──
    ("罗马", 12.50, 41.90, 3, False, True),
    ("那不勒斯", 14.27, 40.85, 3, True, False),
    ("米兰", 9.19, 45.46, 3, False, False),
    ("威尼斯", 12.32, 45.44, 3, True, False),
    ("维罗纳", 10.99, 45.44, 1, False, False),
    ("都灵", 7.69, 45.07, 3, False, True),
    ("热那亚", 8.93, 44.41, 2, True, False),
    ("佛罗伦萨", 11.26, 43.77, 3, False, True),
    ("利沃诺", 10.31, 43.55, 1, True, False),
    ("博洛尼亚", 11.34, 44.49, 2, False, False),
    ("帕尔马", 10.33, 44.80, 2, False, False),
    ("巴里", 16.87, 41.12, 2, True, False),
    ("巴勒莫", 13.36, 38.12, 2, True, False),
    ("墨西拿", 15.55, 38.19, 1, True, False),
    ("卡利亚里", 9.12, 39.22, 1, True, False),
    ("马德里", -3.70, 40.42, 3, False, False),
    ("巴塞罗那", 2.17, 41.39, 3, True, False),
    ("瓦伦西亚", -0.38, 39.47, 2, True, False),
    ("塞维利亚", -5.98, 37.39, 2, False, True),
    ("加的斯", -6.29, 36.53, 2, True, False),
    ("马拉加", -4.42, 36.72, 1, True, False),
    ("格拉纳达", -3.60, 37.18, 1, False, False),
    ("毕尔巴鄂", -2.93, 43.26, 2, True, False),
    ("萨拉戈萨", -0.89, 41.65, 2, False, True),
    ("拉科鲁尼亚", -8.41, 43.36, 1, True, False),
    ("里斯本", -9.14, 38.72, 3, True, True),
    ("波尔图", -8.61, 41.15, 2, True, True),
    # Additional key Italian, Spanish & Portuguese cities
    ("帕多瓦", 11.88, 45.41, 2, False, False),
    ("布雷西亚", 10.21, 45.54, 2, False, False),
    ("拉韦纳", 12.20, 44.42, 2, True, False),
    ("安科纳", 13.52, 43.62, 2, True, False),
    ("佩鲁贾", 12.39, 43.11, 2, False, False),
    ("锡耶纳", 11.33, 43.32, 1, False, False),
    ("塔兰托", 17.24, 40.47, 2, True, False),
    ("雷焦卡拉布里亚", 15.65, 38.11, 2, True, False),
    ("卡塔尼亚", 15.09, 37.50, 2, True, False),
    ("锡拉库萨", 15.29, 37.08, 1, True, False),
    ("科尔多瓦", -4.78, 37.88, 2, False, True),
    ("穆尔西亚", -1.13, 37.99, 2, False, False),
    ("阿利坎特", -0.49, 38.35, 2, True, False),
    ("巴利亚多利德", -4.72, 41.65, 2, False, True),
    ("萨拉曼卡", -5.66, 40.97, 2, False, True),
    ("托莱多", -4.02, 39.86, 2, False, True),
    ("桑坦德", -3.81, 43.46, 2, True, False),
    ("奥维耶多", -5.85, 43.36, 2, False, False),
    ("维戈", -8.72, 42.24, 2, True, False),
    ("潘普洛纳", -1.64, 42.81, 2, False, False),
    ("科英布拉", -8.43, 40.20, 2, False, True),
    ("布拉加", -8.42, 41.55, 1, False, False),
    ("法鲁", -7.93, 37.02, 1, True, False),

    # ── Nordic & Baltic ──
    ("克里斯蒂安尼亚", 10.75, 59.91, 3, True, False),
    ("卑尔根", 5.32, 60.39, 2, True, False),
    ("特隆赫姆", 10.40, 63.43, 1, True, False),
    ("斯德哥尔摩", 18.07, 59.33, 3, True, False),
    ("哥德堡", 11.97, 57.71, 2, True, False),
    ("马尔默", 13.00, 55.61, 2, True, False),
    ("哥本哈根", 12.57, 55.68, 3, True, False),
    ("奥胡斯", 10.20, 56.16, 1, True, False),
    ("雷克雅未克", -21.94, 64.15, 2, True, False),
    ("赫尔辛基", 24.94, 60.17, 3, True, False),
    ("图尔库", 22.27, 60.45, 1, True, False),
    ("塔林", 24.75, 59.44, 2, True, False),
    ("里加", 24.11, 56.95, 2, True, True),
    ("维尔纽斯", 25.28, 54.69, 2, False, False),

    # ── Russia, Poland & Eastern Europe ──
    ("圣彼得堡", 30.34, 59.93, 3, True, True),
    ("莫斯科", 37.62, 55.76, 3, False, True),
    ("华沙", 21.01, 52.23, 3, False, True),
    ("罗兹", 19.46, 51.76, 2, False, False),
    ("基辅", 30.52, 50.45, 3, False, True),
    ("敖德萨", 30.72, 46.48, 3, True, False),
    ("哈尔科夫", 36.23, 49.99, 2, False, False),
    ("明斯克", 27.56, 53.90, 2, False, False),
    ("塞瓦斯托波尔", 33.52, 44.62, 2, True, False),
    ("顿河畔罗斯托夫", 39.70, 47.24, 2, False, True),
    ("下诺夫哥罗德", 44.00, 56.33, 2, False, True),
    ("喀山", 49.11, 55.80, 2, False, True),
    ("萨拉托夫", 46.03, 51.53, 1, False, True),
    ("阿斯特拉罕", 48.04, 46.35, 2, True, True),
    ("阿尔汉格尔斯克", 40.52, 64.54, 2, True, True),
    ("叶卡捷琳堡", 60.60, 56.84, 2, False, False),
    ("鄂木斯克", 73.37, 54.99, 2, False, True),
    ("伊尔库茨克", 104.28, 52.29, 2, False, True),
    ("海参崴", 131.89, 43.12, 2, True, False),
    ("第比利斯", 44.78, 41.72, 2, False, True),
    ("巴库", 49.87, 40.41, 2, True, False),
    ("塔什干", 69.24, 41.30, 2, False, False),
    ("撒马尔罕", 66.96, 39.65, 2, False, False),
    ("布哈拉", 64.42, 39.77, 2, False, False),
    ("布加勒斯特", 26.10, 44.43, 2, False, False),
    ("贝尔格莱德", 20.45, 44.79, 2, False, True),
    ("索非亚", 23.32, 42.70, 2, False, False),
    ("萨拉热窝", 18.41, 43.86, 2, False, False),
    # Additional key Russian, Polish, Ukrainian, Baltic, Caucasus & Balkan cities
    ("雅西", 27.59, 47.16, 2, False, False),
    ("加拉茨", 28.05, 45.44, 2, False, True),
    ("普罗夫迪夫", 24.75, 42.14, 2, False, True),
    ("瓦尔纳", 27.91, 43.21, 2, True, False),
    ("尼什", 21.90, 43.32, 2, False, True),
    ("斯科普里", 21.43, 42.00, 2, False, True),
    ("地拉那", 19.82, 41.33, 2, False, False),
    ("诺夫哥罗德", 31.27, 58.52, 2, False, True),
    ("普斯科夫", 28.33, 57.82, 2, False, True),
    ("斯摩棱斯克", 32.04, 54.78, 2, False, True),
    ("图拉", 37.62, 54.19, 2, False, False),
    ("雅罗斯拉夫尔", 39.89, 57.63, 2, False, True),
    ("沃罗涅日", 39.21, 51.67, 2, False, True),
    ("萨马拉", 50.10, 53.20, 2, False, True),
    ("察里津", 44.51, 48.70, 2, False, True),
    ("彼尔姆", 56.25, 58.01, 2, False, True),
    ("乌法", 55.97, 54.74, 2, False, True),
    ("奥伦堡", 55.10, 51.77, 2, False, True),
    ("车里雅宾斯克", 61.40, 55.16, 2, False, False),
    ("托木斯克", 84.97, 56.50, 2, False, True),
    ("克拉斯诺亚尔斯克", 92.89, 56.01, 2, False, True),
    ("赤塔", 113.50, 52.03, 2, False, True),
    ("伯力", 135.07, 48.48, 2, False, True),
    ("海兰泡", 127.53, 50.28, 2, False, True),
    ("尼古拉耶夫", 31.99, 46.97, 2, True, True),
    ("叶卡捷琳诺斯拉夫", 35.04, 48.46, 2, False, True),
    ("波尔塔瓦", 34.55, 49.59, 2, False, True),
    ("切尔尼戈夫", 31.29, 51.49, 1, False, True),
    ("维捷布斯克", 30.20, 55.19, 2, False, True),
    ("格罗德诺", 23.83, 53.67, 2, False, True),
    ("考纳斯", 23.90, 54.90, 2, False, True),
    ("卢布林", 22.57, 51.25, 2, False, False),
    ("比亚韦斯托克", 23.16, 53.13, 2, False, False),
    ("托伦", 18.60, 53.01, 2, False, True),
    ("埃里温", 44.51, 40.18, 2, False, False),
    ("巴统", 41.64, 41.64, 2, True, False),
    ("弗拉季高加索", 44.68, 43.02, 2, False, True),

    # ── Ottoman Empire, Greece, Egypt & Middle East ──
    ("君士坦丁堡", 28.98, 41.01, 3, True, False),
    ("埃迪尔内", 26.56, 41.68, 2, False, True),
    ("塞萨洛尼基", 22.94, 40.64, 2, True, False),
    ("雅典", 23.73, 37.98, 3, True, False),
    ("帕特雷", 21.73, 38.25, 1, True, False),
    ("伊拉克利翁", 25.14, 35.34, 1, True, False),
    ("士麦那", 27.14, 38.42, 3, True, False),
    ("布尔萨", 29.06, 40.18, 2, False, False),
    ("安卡拉", 32.86, 39.93, 2, False, False),
    ("特拉布宗", 39.72, 41.00, 2, True, False),
    ("阿勒颇", 37.16, 36.20, 2, False, False),
    ("大马士革", 36.29, 33.51, 3, False, False),
    ("贝鲁特", 35.50, 33.89, 2, True, False),
    ("耶路撒冷", 35.21, 31.77, 2, False, False),
    ("巴格达", 44.37, 33.31, 3, False, True),
    ("摩苏尔", 43.13, 36.34, 2, False, True),
    ("巴士拉", 47.78, 30.51, 2, True, True),
    ("开罗", 31.23, 30.04, 3, False, True),
    ("亚历山大", 29.92, 31.20, 3, True, False),
    ("苏伊士", 32.55, 29.97, 2, True, False),
    ("阿斯旺", 32.90, 24.09, 1, False, True),
    ("喀土穆", 32.56, 15.50, 2, False, True),
    ("德黑兰", 51.39, 35.69, 3, False, False),
    ("大不里士", 46.29, 38.08, 2, False, False),
    ("伊斯法罕", 51.67, 32.65, 2, False, False),
    ("设拉子", 52.53, 29.59, 2, False, False),
    ("麦加", 39.83, 21.42, 2, False, False),
    ("吉达", 39.17, 21.49, 2, True, False),
    ("亚丁", 45.03, 12.79, 2, True, False),
    ("马斯喀特", 58.54, 23.61, 2, True, False),
    ("阿尔及尔", 3.06, 36.75, 2, True, False),
    ("突尼斯", 10.18, 36.81, 2, True, False),
    ("的黎波里", 13.19, 32.89, 2, True, False),
    ("非斯", -5.00, 34.03, 2, False, False),
    ("丹吉尔", -5.81, 35.76, 1, True, False),
    ("直布罗陀", -5.35, 36.14, 2, True, False),
    ("塞得港", 32.30, 31.26, 2, True, False),
    # Additional key Ottoman, Persian, Arabian & North African cities
    ("科尼亚", 32.48, 37.87, 2, False, False),
    ("阿达纳", 35.32, 37.00, 2, False, True),
    ("埃尔祖鲁姆", 41.28, 39.90, 2, False, False),
    ("迪亚巴克尔", 40.23, 37.91, 2, False, True),
    ("萨姆松", 36.33, 41.29, 2, True, False),
    ("霍姆斯", 36.72, 34.73, 2, False, True),
    ("海法", 34.99, 32.79, 2, True, False),
    ("马什哈德", 59.60, 36.30, 2, False, False),
    ("克尔曼", 57.08, 30.28, 2, False, False),
    ("阿巴斯港", 56.27, 27.19, 2, True, False),
    ("麦地那", 39.61, 24.47, 2, False, False),
    ("利雅得", 46.72, 24.71, 2, False, False),
    ("萨那", 44.21, 15.37, 2, False, False),
    ("君士坦丁", 6.61, 36.37, 2, False, False),
    ("奥兰", -0.64, 35.70, 2, True, False),
    ("马拉喀什", -7.98, 31.63, 2, False, False),
    ("拉巴特", -6.85, 34.02, 2, True, True),
    ("班加西", 20.07, 32.12, 2, True, False),

    # ── China, Korea & Japan (rich multi-city coverage!) ──
    ("北京", 116.40, 39.90, 3, False, False),
    ("天津", 117.20, 39.13, 3, True, True),
    ("保定", 115.46, 38.87, 1, False, False),
    ("沈阳", 123.43, 41.80, 3, False, True),
    ("大连", 121.61, 38.91, 2, True, False),
    ("吉林", 126.55, 43.84, 2, False, True),
    ("哈尔滨", 126.64, 45.75, 2, False, True),
    ("济南", 117.00, 36.65, 2, False, True),
    ("青岛", 120.38, 36.07, 2, True, False),
    ("烟台", 121.45, 37.46, 1, True, False),
    ("太原", 112.55, 37.87, 2, False, True),
    ("西安", 108.94, 34.26, 3, False, True),
    ("开封", 114.31, 34.80, 2, False, True),
    ("洛阳", 112.45, 34.62, 1, False, True),
    ("南京", 118.80, 32.06, 3, False, True),
    ("上海", 121.47, 31.23, 3, True, True),
    ("苏州", 120.58, 31.30, 3, False, False),
    ("扬州", 119.41, 32.39, 2, False, True),
    ("杭州", 120.16, 30.27, 3, True, True),
    ("宁波", 121.55, 29.87, 2, True, False),
    ("合肥", 117.28, 31.86, 2, False, False),
    ("安庆", 117.06, 30.54, 2, False, True),
    ("武汉", 114.30, 30.59, 3, False, True),
    ("长沙", 112.94, 28.23, 2, False, True),
    ("南昌", 115.86, 28.68, 2, False, True),
    ("福州", 119.30, 26.07, 2, True, True),
    ("厦门", 118.09, 24.48, 2, True, False),
    ("台北", 121.56, 25.03, 2, True, False),
    ("台南", 120.21, 22.99, 2, True, False),
    ("广州", 113.26, 23.13, 3, False, True),
    ("香港", 114.17, 22.28, 3, True, False),
    ("汕头", 116.68, 23.35, 2, True, False),
    ("澳门", 113.54, 22.19, 1, True, False),
    ("桂林", 110.29, 25.27, 2, False, True),
    ("成都", 104.07, 30.57, 3, False, True),
    ("重庆", 106.55, 29.56, 3, False, True),
    ("昆明", 102.83, 24.88, 2, False, False),
    ("贵阳", 106.63, 26.65, 1, False, False),
    ("兰州", 103.83, 36.06, 2, False, True),
    ("银川", 106.23, 38.49, 2, False, True),
    ("西宁", 101.78, 36.62, 2, False, True),
    ("拉萨", 91.11, 29.65, 2, False, True),
    ("乌鲁木齐", 87.62, 43.82, 2, False, False),
    ("伊宁", 81.32, 43.92, 1, False, True),
    ("喀什", 75.99, 39.47, 2, False, False),
    ("库伦", 106.91, 47.92, 2, False, False),
    ("汉城", 126.98, 37.57, 3, False, True),
    ("釜山", 129.07, 35.18, 2, True, False),
    ("平壤", 125.76, 39.04, 2, False, True),
    ("江户", 139.69, 35.69, 3, True, False),
    ("横滨", 139.64, 35.44, 2, True, False),
    ("京都", 135.77, 35.01, 3, False, False),
    ("大阪", 135.50, 34.69, 3, True, False),
    ("名古屋", 136.91, 35.18, 2, True, False),
    ("长崎", 129.87, 32.75, 2, True, False),
    ("广岛", 132.46, 34.39, 2, True, False),
    ("仙台", 140.87, 38.27, 2, True, False),
    ("金泽", 136.66, 36.56, 1, True, False),
    ("函馆", 140.73, 41.77, 2, True, False),
    # Additional key Chinese, Japanese & Korean cities (major commercial, river, prefectural & port hubs!)
    ("郑州", 113.65, 34.75, 2, False, True),
    ("正定", 114.57, 38.14, 2, False, True),
    ("唐山", 118.18, 39.63, 2, False, False),
    ("张家口", 114.88, 40.81, 2, False, False),
    ("承德", 117.96, 40.95, 2, False, True),
    ("大同", 113.30, 40.08, 2, False, False),
    ("归化", 111.67, 40.82, 2, False, False),
    ("齐齐哈尔", 123.95, 47.34, 2, False, True),
    ("锦州", 121.13, 41.11, 2, True, False),
    ("营口", 122.24, 40.67, 2, True, True),
    ("长春", 125.32, 43.82, 2, False, False),
    ("威海", 122.12, 37.51, 2, True, False),
    ("潍坊", 119.16, 36.71, 2, False, False),
    ("南阳", 112.53, 33.00, 2, False, True),
    ("商丘", 115.65, 34.41, 2, False, False),
    ("邯郸", 114.54, 36.63, 2, False, False),
    ("徐州", 117.28, 34.21, 2, False, True),
    ("无锡", 120.31, 31.49, 2, False, True),
    ("镇江", 119.45, 32.20, 2, False, True),
    ("南通", 120.89, 31.98, 2, True, True),
    ("淮安", 119.02, 33.61, 2, False, True),
    ("绍兴", 120.58, 30.00, 2, False, False),
    ("温州", 120.70, 28.00, 2, True, True),
    ("金华", 119.65, 29.08, 2, False, True),
    ("芜湖", 118.38, 31.33, 2, False, True),
    ("九江", 116.00, 29.71, 2, False, True),
    ("赣州", 114.94, 25.83, 2, False, True),
    ("景德镇", 117.18, 29.29, 2, False, True),
    ("宜昌", 111.29, 30.69, 2, False, True),
    ("襄阳", 112.12, 32.01, 2, False, True),
    ("荆州", 112.24, 30.33, 2, False, True),
    ("岳阳", 113.13, 29.36, 2, False, True),
    ("衡阳", 112.57, 26.89, 2, False, True),
    ("常德", 111.70, 29.03, 2, False, True),
    ("泉州", 118.68, 24.87, 2, True, False),
    ("潮州", 116.62, 23.66, 2, False, True),
    ("肇庆", 112.47, 23.05, 2, False, True),
    ("北海", 109.12, 21.48, 2, True, False),
    ("南宁", 108.37, 22.82, 2, False, True),
    ("梧州", 111.28, 23.48, 2, False, True),
    ("柳州", 109.41, 24.33, 2, False, True),
    ("海口", 110.33, 20.03, 2, True, False),
    ("遵义", 106.93, 27.73, 2, False, False),
    ("大理", 100.23, 25.59, 2, False, False),
    ("曲靖", 103.80, 25.49, 1, False, False),
    ("绵阳", 104.68, 31.47, 2, False, True),
    ("泸州", 105.44, 28.87, 2, False, True),
    ("宜宾", 104.64, 28.75, 2, False, True),
    ("南充", 106.11, 30.84, 2, False, True),
    ("汉中", 107.03, 33.07, 2, False, True),
    ("天水", 105.72, 34.58, 2, False, True),
    ("酒泉", 98.49, 39.73, 2, False, False),
    ("吐鲁番", 89.19, 42.95, 2, False, False),
    ("阿克苏", 80.26, 41.17, 2, False, True),
    ("和田", 79.92, 37.11, 2, False, True),
    ("日喀则", 88.88, 29.27, 2, False, True),
    ("昌都", 97.17, 31.14, 2, False, True),
    ("高雄", 120.30, 22.63, 2, True, False),
    ("札幌", 141.35, 43.06, 2, False, False),
    ("青森", 140.75, 40.82, 2, True, False),
    ("新潟", 139.04, 37.92, 2, True, True),
    ("秋田", 140.10, 39.72, 2, True, False),
    ("盛冈", 141.15, 39.70, 2, False, True),
    ("静冈", 138.38, 34.98, 2, True, False),
    ("神户", 135.19, 34.69, 2, True, False),
    ("冈山", 133.92, 34.66, 2, True, True),
    ("下关", 130.94, 33.96, 2, True, False),
    ("高松", 134.05, 34.34, 2, True, False),
    ("松山", 132.77, 33.84, 2, True, False),
    ("福冈", 130.40, 33.59, 2, True, False),
    ("熊本", 130.74, 32.80, 2, False, False),
    ("鹿儿岛", 130.56, 31.60, 2, True, False),
    ("那霸", 127.68, 26.21, 2, True, False),
    ("仁川", 126.71, 37.46, 2, True, False),
    ("大邱", 128.60, 35.87, 2, False, False),
    ("光州", 126.85, 35.16, 2, False, False),
    ("元山", 127.44, 39.15, 2, True, False),
    ("咸兴", 127.54, 39.92, 2, True, True),

    # ── South Asia, SE Asia, Latin America, Africa & Oceania ──
    ("加尔各答", 88.36, 22.57, 3, True, True),
    ("达卡", 90.41, 23.81, 2, False, True),
    ("德里", 77.21, 28.61, 3, False, True),
    ("阿格拉", 78.01, 27.18, 2, False, True),
    ("勒克瑙", 80.95, 26.85, 2, False, True),
    ("瓦拉纳西", 83.00, 25.32, 2, False, True),
    ("拉合尔", 74.36, 31.55, 3, False, True),
    ("孟买", 72.88, 19.08, 3, True, False),
    ("苏拉特", 72.83, 21.17, 2, True, False),
    ("浦那", 73.86, 18.52, 2, False, False),
    ("海得拉巴", 78.49, 17.39, 2, False, False),
    ("马德拉斯", 80.27, 13.08, 3, True, False),
    ("班加罗尔", 77.59, 12.97, 2, False, False),
    ("卡拉奇", 67.01, 24.86, 2, True, False),
    ("科伦坡", 79.86, 6.93, 2, True, False),
    ("喀布尔", 69.21, 34.56, 2, False, False),
    ("曼谷", 100.50, 13.76, 3, True, True),
    ("仰光", 96.17, 16.87, 2, True, True),
    ("新加坡", 103.82, 1.35, 3, True, False),
    ("巴达维亚", 106.85, -6.21, 3, True, False),
    ("泗水", 112.75, -7.25, 2, True, False),
    ("马尼拉", 120.98, 14.60, 3, True, False),
    ("河内", 105.85, 21.03, 2, False, True),
    ("顺化", 107.59, 16.46, 2, True, False),
    ("西贡", 106.70, 10.82, 2, True, True),
    ("墨西哥城", -99.13, 19.43, 3, False, False),
    ("韦拉克鲁斯", -96.13, 19.17, 2, True, False),
    ("瓜达拉哈拉", -103.35, 20.66, 2, False, False),
    ("蒙特雷", -100.31, 25.69, 2, False, False),
    ("哈瓦那", -82.37, 23.11, 3, True, False),
    ("金斯敦", -76.79, 18.00, 2, True, False),
    ("巴拿马城", -79.52, 8.98, 2, True, False),
    ("波哥大", -74.07, 4.71, 2, False, False),
    ("卡塔赫纳", -75.48, 10.39, 2, True, False),
    ("加拉加斯", -66.90, 10.48, 2, True, False),
    ("利马", -77.04, -12.05, 3, True, False),
    ("基多", -78.47, -0.18, 2, False, False),
    ("圣地亚哥", -70.67, -33.45, 3, False, False),
    ("瓦尔帕莱索", -71.62, -33.05, 2, True, False),
    ("布宜诺斯艾利斯", -58.38, -34.60, 3, True, True),
    ("蒙得维的亚", -56.16, -34.90, 2, True, False),
    ("里约热内卢", -43.17, -22.91, 3, True, False),
    ("圣保罗", -46.63, -23.55, 2, False, False),
    ("萨尔瓦多", -38.50, -12.97, 2, True, False),
    ("累西腓", -34.88, -8.05, 2, True, False),
    ("贝伦", -48.50, -1.46, 2, True, True),
    ("开普敦", 18.42, -33.92, 3, True, False),
    ("德班", 31.02, -29.86, 2, True, False),
    ("拉各斯", 3.38, 6.52, 2, True, False),
    ("廷巴克图", -3.01, 16.77, 2, False, True),
    ("贡德尔", 37.47, 12.60, 2, False, False),
    ("桑给巴尔", 39.19, -6.16, 2, True, False),
    ("塔那那利佛", 47.51, -18.88, 2, False, False),
    ("悉尼", 151.21, -33.87, 3, True, False),
    ("墨尔本", 144.96, -37.81, 2, True, False),
    ("霍巴特", 147.33, -42.88, 1, True, False),
    ("阿德莱德", 138.60, -34.93, 2, True, False),
    ("珀斯", 115.86, -31.95, 1, True, False),
    ("奥克兰", 174.76, -36.85, 2, True, False),
    ("惠灵顿", 174.78, -41.29, 2, True, False),
    # Additional key South Asian, SE Asian, Latin American, African & Oceanian cities
    ("阿姆利则", 74.87, 31.63, 2, False, False),
    ("白沙瓦", 71.52, 34.02, 2, False, False),
    ("木尔坦", 71.52, 30.16, 2, False, True),
    ("斋浦尔", 75.79, 26.91, 2, False, False),
    ("焦特布尔", 73.02, 26.24, 2, False, False),
    ("艾哈迈达巴德", 72.57, 23.02, 2, False, True),
    ("印多尔", 75.86, 22.72, 2, False, False),
    ("博帕尔", 77.41, 23.26, 2, False, False),
    ("瓜廖尔", 78.18, 26.22, 2, False, False),
    ("坎普尔", 80.33, 26.45, 2, False, True),
    ("阿拉哈巴德", 81.85, 25.44, 2, False, True),
    ("巴特那", 85.14, 25.59, 2, False, True),
    ("古瓦哈提", 91.74, 26.14, 2, False, True),
    ("吉大港", 91.83, 22.36, 2, True, False),
    ("那格浦尔", 79.09, 21.15, 2, False, False),
    ("维沙卡帕特南", 83.22, 17.69, 2, True, False),
    ("马杜赖", 78.12, 9.93, 2, False, False),
    ("科钦", 76.27, 9.93, 2, True, False),
    ("迈索尔", 76.64, 12.30, 2, False, False),
    ("曼德勒", 96.09, 21.96, 2, False, True),
    ("清迈", 98.98, 18.79, 2, False, True),
    ("金边", 104.92, 11.56, 2, False, True),
    ("海防", 106.68, 20.84, 2, True, True),
    ("槟城", 100.33, 5.41, 2, True, False),
    ("马六甲", 102.25, 2.19, 2, True, False),
    ("三宝垄", 110.42, -6.97, 2, True, False),
    ("日惹", 110.37, -7.80, 2, False, False),
    ("棉兰", 98.67, 3.59, 2, False, False),
    ("巨港", 104.75, -2.98, 2, False, True),
    ("望加锡", 119.43, -5.14, 2, True, False),
    ("宿务", 123.89, 10.32, 2, True, False),
    ("普埃布拉", -98.20, 19.04, 2, False, False),
    ("梅里达", -89.59, 20.97, 2, False, False),
    ("瓦哈卡", -96.73, 17.07, 2, False, False),
    ("圣路易斯波托西", -100.98, 22.16, 2, False, False),
    ("阿卡普尔科", -99.89, 16.85, 2, True, False),
    ("奇瓦瓦", -106.07, 28.63, 2, False, False),
    ("危地马拉城", -90.51, 14.63, 2, False, False),
    ("太子港", -72.34, 18.54, 2, True, False),
    ("圣多明各", -69.93, 18.49, 2, True, False),
    ("麦德林", -75.56, 6.24, 2, False, False),
    ("巴兰基亚", -74.79, 10.96, 2, True, True),
    ("马拉开波", -71.64, 10.65, 2, True, False),
    ("拉巴斯", -68.12, -16.50, 2, False, False),
    ("波托西", -65.75, -19.58, 2, False, False),
    ("阿雷基帕", -71.54, -16.41, 2, False, False),
    ("库斯科", -71.97, -13.53, 2, False, False),
    ("瓜亚基尔", -79.89, -2.19, 2, True, True),
    ("康塞普西翁", -73.05, -36.82, 2, True, True),
    ("阿根廷科尔多瓦", -64.18, -31.42, 2, False, False),
    ("罗萨里奥", -60.65, -32.95, 2, False, True),
    ("门多萨", -68.84, -32.89, 2, False, False),
    ("亚松森", -57.58, -25.26, 2, False, True),
    ("阿雷格里港", -51.22, -30.03, 2, True, True),
    ("库里蒂巴", -49.27, -25.43, 2, False, False),
    ("福塔莱萨", -38.54, -3.72, 2, True, False),
    ("马瑙斯", -60.02, -3.12, 2, False, True),
    ("马萨瓦", 39.45, 15.61, 2, True, False),
    ("哈拉尔", 42.12, 9.31, 2, False, False),
    ("蒙巴萨", 39.67, -4.04, 2, True, False),
    ("达累斯萨拉姆", 39.27, -6.79, 2, True, False),
    ("洛伦索马贵斯", 32.57, -25.97, 2, True, False),
    ("布隆方丹", 26.21, -29.12, 2, False, False),
    ("伊丽莎白港", 25.60, -33.96, 2, True, False),
    ("比勒陀利亚", 28.23, -25.75, 2, False, False),
    ("罗安达", 13.23, -8.84, 2, True, False),
    ("阿克拉", -0.19, 5.56, 2, True, False),
    ("弗里敦", -13.23, 8.48, 2, True, False),
    ("达喀尔", -17.45, 14.69, 2, True, False),
    ("卡诺", 8.52, 12.00, 2, False, False),
    ("索科托", 5.24, 13.06, 2, False, False),
    ("库马西", -1.62, 6.69, 2, False, False),
    ("布里斯班", 153.03, -27.47, 2, True, True),
    ("朗塞斯顿", 147.14, -41.44, 1, False, True),
    ("基督城", 172.64, -43.53, 2, True, False),
    ("达尼丁", 170.50, -45.87, 2, True, False),
]


def _load_terrain_grids():
    with Image.open(ASSETS_DIR / "world_dem.png") as im_d:
        d_raw = np.asarray(im_d.convert("RGBA"))
    elev8 = (d_raw[:, :, 0].astype(np.float32) * 256.0 + d_raw[:, :, 1].astype(np.float32)) / 65535.0
    elev = cv2.resize(elev8, (4096, 1808), interpolation=cv2.INTER_AREA)
    del d_raw, elev8

    with Image.open(ASSETS_DIR / "world_water.png") as im_w:
        wd_raw = np.asarray(im_w.convert("RGBA"), dtype=np.float32) / 255.0
    wd = cv2.resize(wd_raw, (4096, 1808), interpolation=cv2.INTER_AREA)
    del wd_raw

    ocean = wd[:, :, 1]
    lake = wd[:, :, 0]
    valley = wd[:, :, 3]
    dry = ((ocean < 0.30) & (lake < 0.25)).astype(np.uint8)
    # Coastal land pixels: dry land touching ocean within 2 px
    ocean_dil = cv2.dilate((ocean > 0.40).astype(np.uint8), np.ones((5, 5), dtype=np.uint8), iterations=1)
    coast_land = (dry > 0) & (ocean_dil > 0)
    # Local terrain slope
    gy, gx = np.gradient(np.power(np.clip(elev, 0.0, 1.0), 1.32) * 5.2, BASE_H / 1808.0, BASE_W / 4096.0)
    slope = np.hypot(gx, gy)
    return elev, slope, dry, coast_land, valley


def _build_region_polys(regions: list[dict]) -> dict[str, list[Polygon]]:
    out: dict[str, list[Polygon]] = {}
    for r in regions:
        polys: list[Polygon] = []
        for ring in r.get("polygons", []):
            if len(ring) < 3:
                continue
            # Skip rings crossing antimeridian in raw lon
            xs = [p[0] for p in ring]
            if max(xs) - min(xs) > 180.0:
                continue
            try:
                pg = Polygon([(float(p[0]), float(p[1])) for p in ring])
                if not pg.is_valid:
                    pg = pg.buffer(0.0)
                if pg.is_empty:
                    continue
                if pg.geom_type == "Polygon":
                    polys.append(pg)
                elif pg.geom_type == "MultiPolygon":
                    polys.extend(list(pg.geoms))
            except Exception:
                continue
        out[r["id"]] = polys
    return out


def _snap_city_point(
    mlon: float,
    mlat: float,
    polys: list[Polygon],
    elev: np.ndarray,
    slope: np.ndarray,
    dry: np.ndarray,
    coast_land: np.ndarray,
    valley: np.ndarray,
    want_coastal: bool,
    want_river: bool,
    search_deg: float = 0.28,
    existing_pts: list[tuple[float, float]] | None = None,
    is_vic3_anchored: bool = False,
) -> tuple[float, float]:
    h, w = elev.shape
    pt0 = Point(mlon, mlat)
    # Lock strictly onto the matching/nearest sub-polygon so MultiPolygon states (e.g. Malaya/Singapore)
    # can NEVER jump across water into a distant mainland sub-polygon!
    target_pg = None
    if polys:
        for pg in polys:
            if pg.contains(pt0):
                target_pg = pg
                break
        if target_pg is None:
            best_d = 1e9
            for pg in polys:
                d = pg.distance(pt0)
                if d < best_d:
                    best_d = d
                    target_pg = pg
        if target_pg is not None and not target_pg.contains(pt0):
            _, p_on = nearest_points(pt0, target_pg)
            rep = target_pg.representative_point()
            cand_in = Point(p_on.x + (rep.x - p_on.x) * 0.03, p_on.y + (rep.y - p_on.y) * 0.03)
            best_p = cand_in if target_pg.contains(cand_in) else p_on
            mlon, mlat = float(best_p.x), float(best_p.y)

    existing = existing_pts or []

    def _min_exist_dist(x: float, y: float) -> float:
        if not existing:
            return 99.0
        return min(math.hypot(x - ex, y - ey) for ex, ey in existing)

    px0, py0 = map_to_px(mlon, mlat, w, h)
    if is_vic3_anchored and dry[py0, px0] > 0 and _min_exist_dist(mlon, mlat) >= 0.34:
        return round(mlon, 4), round(mlat, 4)

    def _search_local(r_deg: float, strict_dist_only: bool = False) -> tuple[float, float, bool]:
        rad_px = max(2, int(round(r_deg / 360.0 * w)))
        best_score = -1e9
        best_lon, best_lat = mlon, mlat
        found = False
        for dy in range(-rad_px, rad_px + 1):
            py = py0 + dy
            if py < 2 or py >= h - 2:
                continue
            for dx in range(-rad_px, rad_px + 1):
                px = (px0 + dx) % w
                if dry[py, px] == 0:
                    continue
                cand_lon, cand_lat = px_to_map(px + 0.5, py + 0.5, w, h)
                if target_pg is not None and not target_pg.contains(Point(cand_lon, cand_lat)):
                    continue
                dist_deg = math.hypot(cand_lon - mlon, cand_lat - mlat)
                if dist_deg > r_deg * 1.15:
                    continue
                if strict_dist_only:
                    score = -dist_deg * 28.0
                else:
                    el = float(elev[py, px])
                    sl = float(slope[py, px])
                    is_c = 1.0 if coast_land[py, px] else 0.0
                    rv = float(valley[py, px])
                    score = -dist_deg * 28.0 - el * 1.5 - sl * 0.8
                    if want_coastal and is_c > 0.5:
                        score += 0.6
                    if want_river and rv > 0.25:
                        score += 0.4
                d_ex = _min_exist_dist(cand_lon, cand_lat)
                if d_ex < 0.34:
                    score -= 28.0 * (0.34 - d_ex)
                if score > best_score:
                    best_score = score
                    best_lon, best_lat = cand_lon, cand_lat
                    found = True
        return best_lon, best_lat, found

    blon, blat, ok = _search_local(search_deg, strict_dist_only=False)
    if not ok:
        blon, blat, ok = _search_local(0.65, strict_dist_only=True)
    return round(blon, 4), round(blat, 4)


def _best_fallback_spot(
    region: dict,
    polys: list[Polygon],
    elev: np.ndarray,
    slope: np.ndarray,
    dry: np.ndarray,
    coast_land: np.ndarray,
    valley: np.ndarray,
    vic3_city_pos: dict[str, tuple[float, float]] | None = None,
) -> tuple[float, float]:
    h, w = elev.shape
    clon, clat = float(region["center"][0]), float(region["center"][1])
    if not polys:
        return round(clon, 4), round(clat, 4)
    base_st = str(region["id"]).split("__")[0]
    if vic3_city_pos and base_st in vic3_city_pos:
        vx, vy = vic3_city_pos[base_st]
        vpt = Point(vx, vy)
        if any(pg.contains(vpt) or pg.distance(vpt) <= 0.15 for pg in polys):
            return _snap_city_point(
                vx,
                vy,
                polys,
                elev,
                slope,
                dry,
                coast_land,
                valley,
                bool(region.get("coastal", False)),
                False,
                search_deg=0.22,
                is_vic3_anchored=True,
            )
    big_pg = max(polys, key=lambda p: p.area)
    minx, miny, maxx, maxy = big_pg.bounds
    span_x = max(maxx - minx, 0.2)
    span_y = max(maxy - miny, 0.2)
    coastal_reg = bool(region.get("coastal", False))

    # Sample a 7x7 candidate grid inside the state's main polygon + its centroid
    best_score = -1e9
    best_lon, best_lat = clon, clat
    cands: list[tuple[float, float]] = [(clon, clat)]
    for ix in range(7):
        for iy in range(7):
            cx = minx + (ix + 0.5) / 7.0 * span_x
            cy = miny + (iy + 0.5) / 7.0 * span_y
            if big_pg.contains(Point(cx, cy)):
                cands.append((cx, cy))

    for cx, cy in cands:
        px, py = map_to_px(cx, cy, w, h)
        if dry[py, px] == 0:
            continue
        el = float(elev[py, px])
        sl = float(slope[py, px])
        is_c = 1.0 if coast_land[py, px] else 0.0
        rv = float(valley[py, px])
        d_ctr = math.hypot(cx - clon, cy - clat) / max(math.hypot(span_x, span_y), 0.5)
        # Strongly avoid mountains/steep slopes, gently prefer fertile valleys/harbors & central lowlands!
        score = -el * 18.0 - sl * 6.5 - d_ctr * 1.15 + min(rv * 2.4, 1.8)
        if coastal_reg:
            score += is_c * 1.65
        if score > best_score:
            best_score = score
            best_lon, best_lat = cx, cy
    return round(best_lon, 4), round(best_lat, 4)


# Optional region-ID pin overrides for border/estuary cities so they always sit on their historical side
PINNED_REGION: dict[str, str] = {
    "费城": "STATE_PENNSYLVANIA",
    "君士坦丁堡": "STATE_EASTERN_THRACE",
    "北京": "STATE_BEIJING",
    "天津": "STATE_BEIJING",
    "兰州": "STATE_GANSU",
    "银川": "STATE_NINGXIA",
    "西宁": "STATE_QINGHAI",
    "伊宁": "STATE_JETISY",
    "合肥": "STATE_SOUTHERN_ANHUI",
    "广州": "STATE_GUANGDONG__CHI",
    "香港": "STATE_SHAOZHOU",
    "上海": "STATE_SUZHOU",
    "南京": "STATE_NANJING",
    "华盛顿": "STATE_DISTRICT_OF_COLUMBIA",
    "纽约": "STATE_NEW_YORK",
    "波士顿": "STATE_MASSACHUSETTS",
    "底特律": "STATE_MICHIGAN",
    "辛辛那提": "STATE_OHIO",
    "伦敦": "STATE_HOME_COUNTIES",
    "巴黎": "STATE_ILE_DE_FRANCE",
    "柏林": "STATE_BRANDENBURG",
    "科隆": "STATE_NORTH_RHINE",
    "埃森": "STATE_WESTPHALIA__PRU",
    "莱比锡": "STATE_SAXONY",
    "罗马": "STATE_LAZIO",
    "开罗": "STATE_LOWER_EGYPT",
    "亚历山大": "STATE_LOWER_EGYPT",
    "阿斯旺": "STATE_EGYPTIAN_DESERT",
    "克里斯蒂安尼亚": "STATE_EASTERN_NORWAY",
    "雅典": "STATE_ATTICA",
    "新加坡": "STATE_MALAYA__GBR",
    "布宜诺斯艾利斯": "STATE_BUENOS_AIRES__ARG",
    "大马士革": "STATE_SYRIA",
    "华沙": "STATE_GREATER_POLAND",
    "克拉科夫": "STATE_WEST_GALICIA__KRA",
    "直布罗陀": "STATE_UPPER_ANDALUSIA__GBR",
    "塞得港": "STATE_SINAI",
    "汕头": "STATE_SHAOZHOU",
    "澳门": "STATE_GUANGDONG__POR",
    "京都": "STATE_KYOTO",
    "大阪": "STATE_KANSAI",
    "的里雅斯特": "STATE_ISTRIA__trieste",
    "萨拉热窝": "STATE_BOSNIA",
    "克卢日": "STATE_NORTHERN_TRANSYLVANIA",
}


def main() -> int:
    print("[cities] Loading world.json, Victoria 3 locators & terrain grids...")
    world = json.loads(WORLD_JSON.read_text(encoding="utf-8"))
    regions = world["regions"]
    countries = world.get("countries", {})
    by_id = {r["id"]: r for r in regions}
    reg_polys = _build_region_polys(regions)
    elev, slope, dry, coast_land, valley = _load_terrain_grids()
    vic3_city_pos, vic3_port_pos, vic3_all_pos, vic3_all_zh = _load_vic3_locators()
    cal_poly, cal_anchors, resolved_anchors = _build_wgs84_calibrator(vic3_all_pos, vic3_all_zh)
    print(f"[cities] Loaded Vic3 locators: cities={len(vic3_city_pos)}, ports={len(vic3_port_pos)}, hub_states={len(vic3_all_zh)}, matched_anchors={len(resolved_anchors)}")

    # Build quick bbox index for fast point-in-polygon matching
    reg_bboxes: list[tuple[str, float, float, float, float]] = []
    for rid, plist in reg_polys.items():
        if not plist:
            continue
        xs0 = min(p.bounds[0] for p in plist)
        ys0 = min(p.bounds[1] for p in plist)
        xs1 = max(p.bounds[2] for p in plist)
        ys1 = max(p.bounds[3] for p in plist)
        reg_bboxes.append((rid, xs0, ys0, xs1, ys1))

    # Map country capital city names so we mark true national capitals
    cap_names_by_owner: dict[str, str] = {}
    for cid, cmeta in countries.items():
        cap = str(cmeta.get("capital", "")).strip()
        if cap:
            cap_names_by_owner[cid] = cap

    by_region: dict[str, list[dict]] = {}
    curated_names_used: set[str] = set()
    matched = 0
    unmatched = []

    for cname, rlon, rlat, tier, is_c, is_r in CURATED_CITIES:
        r_anc = resolved_anchors.get(cname)
        is_vic3_anchored = False
        mlon, mlat = _calibrated_wgs84_to_map(rlon, rlat, cal_poly, cal_anchors)
        if r_anc is not None:
            mlon, mlat = r_anc[2]
            is_vic3_anchored = True
        pt = Point(mlon, mlat)
        hit_rid = PINNED_REGION.get(cname, "")
        if hit_rid and hit_rid not in reg_polys:
            hit_rid = ""
        # 1. Exact containment check
        if not hit_rid:
            for rid, x0, y0, x1, y1 in reg_bboxes:
                if x0 <= mlon <= x1 and y0 <= mlat <= y1:
                    if any(pg.contains(pt) for pg in reg_polys[rid]):
                        hit_rid = rid
                        break
        # 2. Nearest polygon within 2.4 degrees (for coastal islands/harbors like NYC, Venice, Hong Kong, Singapore!)
        if not hit_rid:
            best_d = 2.4
            for rid, x0, y0, x1, y1 in reg_bboxes:
                if mlon < x0 - 2.5 or mlon > x1 + 2.5 or mlat < y0 - 2.5 or mlat > y1 + 2.5:
                    continue
                for pg in reg_polys[rid]:
                    d = pg.distance(pt)
                    if d < best_d:
                        best_d = d
                        hit_rid = rid
        if not hit_rid:
            unmatched.append(cname)
            continue

        nearby_pts: list[tuple[float, float]] = [
            (float(ex["pos"][0]), float(ex["pos"][1]))
            for clist_ex in by_region.values()
            for ex in clist_ex
            if abs(float(ex["pos"][0]) - mlon) < 1.5 and abs(float(ex["pos"][1]) - mlat) < 1.5
        ]
        snapped_lon, snapped_lat = _snap_city_point(
            mlon,
            mlat,
            reg_polys[hit_rid],
            elev,
            slope,
            dry,
            coast_land,
            valley,
            is_c,
            is_r,
            search_deg=0.22 if is_vic3_anchored else 0.28,
            existing_pts=nearby_pts,
            is_vic3_anchored=is_vic3_anchored,
        )
        owner = str(by_id[hit_rid].get("owner", ""))
        is_cap = (cap_names_by_owner.get(owner, "") == cname) or (cname in ("伦敦", "巴黎", "柏林", "华盛顿", "北京", "开罗", "罗马", "维也纳", "圣彼得堡", "君士坦丁堡", "雅典", "克里斯蒂安尼亚", "斯德哥尔摩", "哥本哈根", "马德里", "里斯本", "阿姆斯特丹", "布鲁塞尔", "江户", "汉城", "墨西哥城", "里约热内卢", "布宜诺斯艾利斯"))
        entry = {
            "name": cname,
            "region_id": hit_rid,
            "pos": [snapped_lon, snapped_lat],
            "tier": tier,
            "capital": is_cap,
            "coastal": is_c,
            "river": is_r,
            "curated": True,
        }
        by_region.setdefault(hit_rid, []).append(entry)
        curated_names_used.add(cname)
        matched += 1

    # Deduplicate same city name inside a region & sort so primary (capital / highest tier) is index 0
    for rid, clist in by_region.items():
        seen: set[str] = set()
        dedup: list[dict] = []
        clist.sort(key=lambda c: (1 if c["capital"] else 0, int(c["tier"])), reverse=True)
        for c in clist:
            if c["name"] in seen:
                continue
            seen.add(c["name"])
            c["primary"] = len(dedup) == 0
            dedup.append(c)
        by_region[rid] = dedup

    # Clean split-state & historical region fallback city overrides
    # (Replaces geographic/corridor labels like "江原北界", "三八线南缘", "北孟加拉走廊", "东京"(Vietnam) with real cities!)
    SPLIT_CITY_NAMES: dict[str, str] = {
        # China, Korea, Japan, Sakhalin & Vietnam
        "STATE_GUANGDONG__hainan__CHI": "琼州",
        "STATE_NORTHERN_ANHUI": "宿州",
        "STATE_JIANGSU": "徐州",
        "STATE_HINGGAN": "归绥",
        "STATE_ALXA": "定远营",
        "STATE_NGARI": "噶大克",
        "STATE_ULIASTAI": "乌里雅苏台",
        "STATE_ALTAI": "科布多",
        "STATE_TUVA": "克孜勒",
        "STATE_SEOUL__gangwon_north": "春川",
        "STATE_SARIWON__south_dmz": "铁原",
        "STATE_RYUKYU_ISLANDS__JAP": "名濑",
        "STATE_KYOTO": "京都",
        "STATE_TONKIN__SCT": "老街",
        "STATE_TENASSERIM__SIA": "班武里",
        "STATE_SAKHALIN__SKH": "亚历山德罗夫斯克",
        "STATE_SAKHALIN__ULT": "奥哈",
        "STATE_SAKHALIN__south__AIN": "大泊",
        "STATE_SAKHALIN__south__ULT": "敷香",
        "STATE_SAKHALIN__south_kurils__EZO": "国后",
        "STATE_SAKHALIN__kurils__EZO": "择捉",
        "STATE_SAKHALIN__kurils__ALK": "占守",
        # Malaya & South Asia
        "STATE_MALAYA__SEL": "巴生",
        "STATE_MALAYA__JOH": "新山",
        "STATE_MALAYA__PRK": "怡保",
        "STATE_MALAYA__SIA": "哥打巴鲁",
        "STATE_WEST_BENGAL__siliguri__BIC": "西里古里",
        "STATE_WEST_BENGAL__siliguri__COO": "库奇比哈尔",
        "STATE_ASSAM__arunachal__ASM": "达旺",
        "STATE_ASSAM__arunachal__NGA": "科希马",
        "STATE_EAST_BENGAL__chittagong": "兰加马蒂",
        "STATE_CEYLON__MLD": "马累",
        "STATE_BOMBAY__POR": "果阿",
        "STATE_BOMBAY__SAT": "萨塔拉",
        "STATE_BOMBAY__KHP": "戈尔哈布尔",
        "STATE_RAJPUTANA__BIK": "比卡内尔",
        "STATE_RAJPUTANA__JAS": "杰伊瑟尔梅尔",
        "STATE_RAJPUTANA__MEW": "乌代布尔",
        "STATE_RAJPUTANA__JOD": "焦特布尔",
        "STATE_RAJPUTANA__JAI": "斋浦尔",
        "STATE_RAJPUTANA__BIC": "阿杰梅尔",
        "STATE_RAJPUTANA__ALW": "阿尔瓦尔",
        "STATE_RAJPUTANA__KOT": "科塔",
        "STATE_RAJPUTANA__GWA": "尼默杰",
        "STATE_RAJPUTANA__IND": "拉特兰",
        "STATE_KASHMIR__gilgit_azad__KAS": "穆扎法拉巴德",
        "STATE_KASHMIR__gilgit_azad__CHT": "吉德拉尔",
        "STATE_KASHMIR__gilgit_azad__LAD": "吉尔吉特",
        "STATE_KASHMIR__ladakh__LAD": "列城",
        "STATE_KASHMIR__aksai_chin__LAD": "日土",
        # Europe & Mediterranean
        "STATE_EMILIA__MOD": "摩德纳",
        "STATE_EMILIA__LUC": "卢卡",
        "STATE_ISTRIA__trieste": "的里雅斯特",
        "STATE_ELBE__BRE": "不来梅",
        "STATE_ELBE__HAN": "施塔德",
        "STATE_ELBE__altmark__HAN": "吕讷堡",
        "STATE_HESSE__HEK": "卡塞尔",
        "STATE_HESSE__NAS": "威斯巴登",
        "STATE_ANHALT__ANH": "德绍",
        "STATE_SAXONY__thuringia__MEI": "迈宁根",
        "STATE_SAXONY__thuringia__COB": "科堡",
        "STATE_SAXONY__thuringia__SCW": "鲁多尔施塔特",
        "STATE_BRANDENBURG__neumark": "兰茨贝格",
        "STATE_LOWER_SILESIA__lausitz": "科特布斯",
        "STATE_POMERANIA__vorpommern": "施特拉尔松德",
        "STATE_SCHLESWIG_HOLSTEIN__north__SCH": "弗伦斯堡",
        "STATE_TYROL__trentino": "特伦托",
        "STATE_ULSTER__donegal": "莱特肯尼",
        "STATE_ARAGON__SPC": "韦斯卡",
        "STATE_CATALONIA__SPC": "赫罗纳",
        "STATE_AL_RIF__SPA": "梅利利亚",
        "STATE_BOSNIA": "萨拉热窝",
        "STATE_BESSARABIA__budjak": "伊兹梅尔",
        "STATE_BESSARABIA__transnistria": "蒂拉斯波尔",
        "STATE_CHERSON__left_bank": "梅利托波尔",
        "STATE_KHARKOV__donbas": "尤佐夫卡",
        "STATE_EAST_GALICIA__bukovina_north": "切尔诺夫策",
        "STATE_CYPRUS__north": "凯里尼亚",
        # Middle East, Africa & Americas
        "STATE_ALEPPO__hatay": "安塔基亚",
        "STATE_SYRIA__golan": "库奈特拉",
        "STATE_PALESTINE__gaza": "加沙",
        "STATE_ISTRIA": "阜姆",
        "STATE_BOSNIA__srpska": "巴尼亚卢卡",
        "STATE_EGYPTIAN_DESERT": "哈里杰",
        "STATE_BLUE_NILE__south_sudan": "马拉卡尔",
        "STATE_KORDOFAN__south_sudan": "瓦乌",
        "STATE_CAPE_COLONY__NAM": "斯普林博克",
        "STATE_SOMALILAND__south__GLD": "摩加迪沙",
        "STATE_SOMALILAND__south__MJT": "博萨索",
        "STATE_TANGANYIKA__MSI": "阿鲁沙",
        "STATE_KENYA__MBS": "马林迪",
        "STATE_TIMBUKTU__ADR": "阿塔尔",
        "STATE_WEST_INDIES__VNZ": "波拉马尔",
        "STATE_NEW_SOUTH_WALES__KNC": "蒂布布拉",
        "STATE_QUEENSLAND__KNC": "伯兹维尔",
        "STATE_NEW_SOUTH_WALES__PAA": "博克",
        "STATE_QUEENSLAND__PAA": "坎纳马拉",
        "STATE_SOUTH_AUSTRALIA__PAA": "仁马克",
        "STATE_NORTHERN_TERRITORY__NYP": "坦南特克里克",
        "STATE_WESTERN_AUSTRALIA__NYP": "霍尔斯克里克",
        "STATE_TUCUMAN": "图库曼",
    }

    # Sanitize occasional awkward raw Vic3 Chinese hub translations
    HUB_NAME_FIXES: dict[str, str] = {
        "图库曼省圣米格尔": "图库曼",
        "巴蜀": "班武里",
        "阿伊": "亚历山德罗夫斯克",
    }

    # Large empires / colonial administrations whose country names must NOT be used as fallback town names
    GENERIC_OWNERS: set[str] = {
        "GBR", "FRA", "PRU", "AUS", "RUS", "USA", "CHI", "TUR", "SPA", "POR", "NET",
        "BIC", "DEI", "NSW", "SAS", "WAS", "VAN", "HBC", "ONT", "QUE", "SAF", "ALK",
        "MEX", "BRZ", "ARG", "CHL", "BOL", "PEU", "CLM", "VNZ", "EGY", "PER", "SIA",
        "JAP", "KOR", "DAI", "SWE", "DEN", "BEL", "SAR", "SIC", "PAP", "GRE", "SER",
        "SPC", "PRA", "PNI", "TRI", "TUN", "MOR", "OMA", "ETH", "BUR", "PAN",
    }

    def _clean_hub(nm: str) -> str:
        nm2 = re.sub(r"[（(][^）)]*[）)]", "", nm).strip()
        return HUB_NAME_FIXES.get(nm2, nm2)

    # Track globally used city names so split sub-states never copy identical duplicate names!
    used_city_names: set[str] = set(curated_names_used)
    for rid_k, clist_k in by_region.items():
        for ck in clist_k:
            used_city_names.add(str(ck["name"]))

    # Process larger/more populous fallback regions first so main split states get the primary hub (city/port)
    # and smaller tribal/minor split pieces naturally get farm/mine/wood or their own local polity name!
    fallback_regions = [r for r in regions if r["id"] not in by_region]
    fallback_regions.sort(
        key=lambda r: (
            1 if r["id"] in SPLIT_CITY_NAMES else 0,
            0 if "__" in r["id"] else 1,
            float(r.get("population", 0.0)),
        ),
        reverse=True,
    )

    fallback_n = 0
    hub_order = ("city", "port", "farm", "mine", "wood")
    for r in fallback_regions:
        rid = r["id"]
        base_st = rid.split("__")[0]
        r_polys = reg_polys.get(rid, [])
        owner = str(r.get("owner", ""))
        owner_meta = countries.get(owner, {})
        owner_name = _clean_hub(str(owner_meta.get("name", "")))
        owner_is_dec = bool(owner_meta.get("decentralized", False))

        cname = ""
        chosen_pos: tuple[float, float] | None = None

        # 1. Explicit curated override for custom geographic sub-splits & misnamed historical regions
        st_pos_map = vic3_all_pos.get(base_st, {})
        st_zh_map = vic3_all_zh.get(base_st, {})
        if rid in SPLIT_CITY_NAMES:
            cname = SPLIT_CITY_NAMES[rid]
            # Snap to the exact matching Vic3 hub locator if one shares this name & lies inside/near this polygon!
            for ht in hub_order:
                if _clean_hub(st_zh_map.get(ht, "")) == cname and ht in st_pos_map and r_polys:
                    vx, vy = st_pos_map[ht]
                    vpt = Point(vx, vy)
                    if any(pg.contains(vpt) or pg.distance(vpt) <= 0.65 for pg in r_polys):
                        chosen_pos = _snap_city_point(
                            vx, vy, r_polys, elev, slope, dry, coast_land, valley,
                            ht == "port" or bool(r.get("coastal", False)), False,
                            search_deg=0.22, is_vic3_anchored=True,
                        )
                        break
        else:
            # 2a. Prefer an unused Vic3 hub (city > port > farm > mine > wood) physically inside this polygon!
            for ht in hub_order:
                zh = _clean_hub(st_zh_map.get(ht, ""))
                if not zh or zh in used_city_names:
                    continue
                if ht in st_pos_map and r_polys:
                    vx, vy = st_pos_map[ht]
                    vpt = Point(vx, vy)
                    if any(pg.contains(vpt) or pg.distance(vpt) <= 0.25 for pg in r_polys):
                        cname = zh
                        chosen_pos = _snap_city_point(
                            vx, vy, r_polys, elev, slope, dry, coast_land, valley,
                            ht == "port" or bool(r.get("coastal", False)), False,
                            search_deg=0.22, is_vic3_anchored=True,
                        )
                        break

            # 2b. If this is a small non-generic local minor/princely/tribal polity in a split state,
            # prefer its own authentic local name before grabbing an unrelated distant hub
            if not cname and "__" in rid and owner not in GENERIC_OWNERS and owner_name and owner_name not in used_city_names and not owner_is_dec:
                cname = owner_name

            # 2c. Otherwise pick the closest unused Vic3 hub of this base state ONLY if nearby (<= 1.4 deg),
            # never teleporting a distant city name across a huge continental split state!
            if not cname:
                best_ht_name = ""
                best_ht_dist = 1.4
                for idx_ht, ht in enumerate(hub_order):
                    zh = _clean_hub(st_zh_map.get(ht, ""))
                    if not zh or zh in used_city_names:
                        continue
                    if ht in st_pos_map and r_polys:
                        vx, vy = st_pos_map[ht]
                        vpt = Point(vx, vy)
                        d = min(pg.distance(vpt) for pg in r_polys)
                        if d + idx_ht * 0.15 < best_ht_dist:
                            best_ht_dist = d + idx_ht * 0.15
                            best_ht_name = zh
                if best_ht_name:
                    cname = best_ht_name

            # 2d. For 6th-10th indigenous/decentralized split pieces after all 5 Vic3 hubs are used,
            # use the local indigenous polity name (e.g. 拉拉基亚, 阿伦特, 考尔纳) instead of duplicating 达尔文 10x!
            if not cname and owner not in GENERIC_OWNERS and owner_name and owner_name not in used_city_names:
                cname = owner_name

            # 2e. Final clean fallback
            if not cname:
                raw_c = _clean_hub(str(r.get("city") or ""))
                raw_n = _clean_hub(str(r.get("name") or rid))
                if raw_c and raw_c not in used_city_names:
                    cname = raw_c
                elif owner not in GENERIC_OWNERS and owner_name:
                    cname = owner_name
                elif raw_n and raw_n not in used_city_names:
                    cname = raw_n
                else:
                    cname = raw_c or raw_n

        if chosen_pos is not None:
            fx, fy = chosen_pos
        else:
            fx, fy = _best_fallback_spot(r, r_polys, elev, slope, dry, coast_land, valley, vic3_city_pos)

        used_city_names.add(cname)
        pop_m = float(r.get("population", 0.1))
        is_cap = (cap_names_by_owner.get(owner, "") == cname) and (cname not in curated_names_used)
        tier = 3 if is_cap else (2 if pop_m >= 1.8 else 1)
        by_region[rid] = [{
            "name": cname,
            "region_id": rid,
            "pos": [fx, fy],
            "tier": tier,
            "capital": is_cap,
            "coastal": bool(r.get("coastal", False)),
            "river": False,
            "curated": False,
            "primary": True,
        }]
        fallback_n += 1

    # Build flat list sorted by importance for fast iteration
    all_cities: list[dict] = []
    for rid, clist in by_region.items():
        all_cities.extend(clist)
    all_cities.sort(key=lambda c: (1 if c["capital"] else 0, 1 if c["curated"] else 0, int(c["tier"])), reverse=True)

    payload = {
        "meta": {"curated_matched": matched, "fallback_regions": fallback_n, "total_cities": len(all_cities)},
        "by_region": by_region,
    }
    OUT_CITIES.write_text(json.dumps(payload, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"[cities] Saved {OUT_CITIES.name}: curated={matched} (unmatched={unmatched}), fallback={fallback_n}, total={len(all_cities)}")
    # Spot check iconic multi-city states!
    for check_rid in ("STATE_NEW_YORK", "STATE_HOME_COUNTIES", "STATE_MIDLANDS", "STATE_LANCASHIRE", "STATE_PENNSYLVANIA", "STATE_MASSACHUSETTS", "STATE_LOWER_EGYPT", "STATE_BEIJING", "STATE_EASTERN_NORWAY", "STATE_LAZIO"):
        if check_rid in by_region:
            summary = ", ".join(f"{c['name']}@{c['pos']}{'★' if c['capital'] else ''}" for c in by_region[check_rid])
            print(f"  {check_rid:22s}: {summary}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
