#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Organic natural-curve border dividers and domain-warped Voronoi region builders.

Eliminates unnatural straight latitude/longitude box slices and post-1890 colonial
rectilinear borders across uncolonized deserts, mountain watersheds, and plains.
"""
from __future__ import annotations

import math
from collections import defaultdict
from shapely import make_valid, voronoi_polygons
from shapely.geometry import MultiPoint, MultiPolygon, Polygon, box
from shapely.ops import unary_union


def _sample_spline(waypoints: list[tuple[float, float]], step: float = 0.25) -> list[tuple[float, float]]:
    pts: list[tuple[float, float]] = []
    for i in range(len(waypoints) - 1):
        x0, y0 = waypoints[i]
        x1, y1 = waypoints[i + 1]
        n = max(4, int(math.ceil(math.hypot(x1 - x0, y1 - y0) / step)))
        for k in range(n):
            t = k / n
            pts.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
    pts.append(waypoints[-1])
    return pts


def wavy_lat_band_mask(
    waypoints_xy: list[tuple[float, float]],
    amp_deg: float = 0.85,
    phase: float = 0.3,
    keep_north: bool = True,
    bound_lat: float = 84.0,
) -> Polygon:
    """Create a large half-plane polygon bounded along an undulating E-W curve."""
    base = _sample_spline(waypoints_xy, step=0.28)
    curve: list[tuple[float, float]] = []
    for idx, (x, y) in enumerate(base):
        w = amp_deg * (
            0.58 * math.sin(0.24 * x + phase)
            + 0.27 * math.cos(0.51 * x - 1.3 * phase)
            + 0.15 * math.sin(0.95 * x + 0.7 * phase)
        )
        # Taper wave smoothly near extreme endpoints if interior
        curve.append((x, max(-56.8, min(83.4, y + w))))

    top_y = bound_lat if keep_north else -bound_lat
    x_left = curve[0][0]
    x_right = curve[-1][0]
    if keep_north:
        ring = curve + [(x_right, top_y), (x_left, top_y), curve[0]]
    else:
        ring = [(x_left, top_y), (x_right, top_y)] + list(reversed(curve)) + [(x_left, top_y)]
    return make_valid(Polygon(ring))


def wavy_lon_band_mask(
    waypoints_xy: list[tuple[float, float]],
    amp_deg: float = 0.75,
    phase: float = 0.7,
    keep_west: bool = True,
    bound_lon: float = 180.0,
) -> Polygon:
    """Create a large half-plane polygon bounded along an undulating N-S curve."""
    base = _sample_spline(waypoints_xy, step=0.25)
    curve: list[tuple[float, float]] = []
    for x, y in base:
        w = amp_deg * (
            0.58 * math.sin(0.32 * y + phase)
            + 0.28 * math.cos(0.68 * y - 1.1 * phase)
            + 0.14 * math.sin(1.22 * y + 0.5 * phase)
        )
        curve.append((max(-179.9, min(179.9, x + w)), y))

    side_x = -bound_lon if keep_west else bound_lon
    y_bot = curve[0][1]
    y_top = curve[-1][1]
    if keep_west:
        ring = [(side_x, y_bot)] + curve + [(side_x, y_top), (side_x, y_bot)]
    else:
        ring = list(reversed(curve)) + [(side_x, y_bot), (side_x, y_top), curve[-1]]
    return make_valid(Polygon(ring))


# Authentic 19th-century desert, Sahel, and Kalahari basin centers for organic states
# Format: (state_id, chinese_name, macro_zone_owner, lon, lat, jitter_scale)
ORGANIC_AFRICA_SEEDS: list[tuple[str, str, str, float, float, float]] = [
    # Sahara (`SAH`)
    ("AF_RIO_ORO", "萨吉亚阿尔哈姆拉（西撒哈拉）", "SAH", -13.4, 24.5, 2.2),
    ("AF_ADRAR", "欣盖提与阿德拉尔", "SAH", -10.8, 20.3, 2.1),
    ("AF_TAOUDENNI", "陶代尼与阿扎瓦德盐漠", "SAH", -4.7, 23.1, 2.5),
    ("AF_TIDIKELT", "图阿特与阿哈加尔高原", "SAH", 3.4, 26.9, 2.8),
    ("AF_TASSILI", "塔西利与阿杰尔高原", "SAH", 9.1, 24.8, 2.3),
    ("AF_FEZZAN", "费赞与穆尔祖格", "SAH", 14.3, 25.9, 2.2),
    ("AF_KUFRA", "库夫拉与利比亚沙海", "SAH", 22.9, 24.2, 2.5),
    ("AF_TIBESTI", "提贝斯提与恩内迪山地", "SAH", 18.4, 20.4, 2.4),
    ("AF_AIR", "阿伊尔与阿加德兹", "SAH", 8.8, 18.5, 2.2),
    # Sahel (`SAHEL`)
    ("AF_TAGANT", "塔甘特与塞内加尔北岸", "SAHEL", -12.3, 16.5, 1.8),
    ("AF_MACINA", "廷巴克图与马西纳", "SAHEL", -2.6, 15.6, 2.1),
    ("AF_ZINDER", "达马加拉姆（津德尔）", "SAHEL", 8.6, 14.4, 1.8),
    ("AF_WADAI", "瓦达伊与巴吉尔米", "SAHEL", 18.5, 13.7, 2.1),
    ("AF_DARFUR", "达尔富尔", "SAHEL", 24.7, 13.6, 2.0),
    # Kalahari / Kunene / Southern interior (`SAFR`)
    ("AF_NAMIB", "纳米布与达马拉兰", "SAFR", 16.2, -20.8, 2.1),
    ("AF_NAMAQUALAND", "纳马夸兰与大奥兰治", "SAFR", 18.4, -26.2, 1.9),
    ("AF_KALAHARI", "卡拉哈里与茨瓦纳诸部", "SAFR", 23.6, -22.9, 2.2),
    ("AF_NGAMI", "恩加米湖与奥卡万戈", "SAFR", 21.8, -17.6, 2.0),
]


def build_organic_africa_basins(interior_geom) -> list[dict]:
    """Partition unified colonial-desert African interior into organic 19th-century basins.

    Uses multi-cluster Shapely Voronoi tessellation with deterministic multi-directional
    sub-seeds so every internal frontier has natural organic meanders instead of
    rectilinear post-1884 lines.
    """
    if interior_geom is None or interior_geom.is_empty:
        return []
    interior_geom = make_valid(interior_geom)
    pts: list[tuple[float, float]] = []
    pt_to_seed: dict[tuple[float, float], int] = {}

    for sidx, (_, _, _, cx, cy, r) in enumerate(ORGANIC_AFRICA_SEEDS):
        # 8 asymmetric sub-points per cluster prevent collinear Voronoi bisectors
        offsets = [(0.19 * math.sin(sidx * 1.3), -0.17 * math.cos(sidx * 0.9))]
        for k in range(7):
            ang = 2.0 * math.pi * k / 7.0 + 0.37 * sidx + 0.21 * math.sin(sidx + k)
            rad = r * (0.44 + 0.30 * math.sin(sidx * 1.7 + k * 2.3))
            offsets.append((rad * math.cos(ang), rad * 0.85 * math.sin(ang)))
        for ox, oy in offsets:
            px = round(cx + ox, 4)
            py = round(cy + oy, 4)
            pts.append((px, py))
            pt_to_seed[(px, py)] = sidx

    mp = MultiPoint(pts)
    vor = voronoi_polygons(mp, extend_to=box(-22.0, -37.0, 42.0, 38.0))

    # Map every Voronoi cell polygon cleanly back to its seed index
    buckets: dict[int, list] = defaultdict(list)
    for cell in vor.geoms:
        rp = cell.representative_point()
        best_s = 0
        best_d = 1e18
        for (px, py), sidx in pt_to_seed.items():
            d = (rp.x - px) ** 2 + (rp.y - py) ** 2
            if d < best_d:
                best_d = d
                best_s = sidx
        buckets[best_s].append(cell)

    out: list[dict] = []
    for sidx, cells in buckets.items():
        sid, name_zh, macro_owner, _, _, _ = ORGANIC_AFRICA_SEEDS[sidx]
        merged_cell = unary_union(cells)
        clipped = interior_geom.intersection(merged_cell)
        if clipped.is_empty:
            continue
        clipped = make_valid(clipped)
        if clipped.area < 0.05:
            continue
        # Densify subtly and smooth micro-jags? Keep exact shared topology so neighbors meet seamlessly!
        out.append({
            "state_id": sid,
            "name": name_zh,
            "fixed_owner": None,
            "pop_w": None,
            "resource": None,
            "terrain": None,
            "geom": clipped,
            "is_us46": False,
        })
    return out
