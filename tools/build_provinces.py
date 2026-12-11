"""Compile all real Victoria 3 provinces and impassable terrain into assets/data/provinces.bin."""

from __future__ import annotations

import argparse
from collections import defaultdict
import json
import math
from pathlib import Path
import struct
import time

import cv2
import numpy as np
from PIL import Image
from shapely.geometry import LineString, MultiPolygon, Polygon
from shapely.ops import unary_union
import shapely

Image.MAX_IMAGE_PIXELS = None

from border_smoother import smooth_closed_pixel_loop, smooth_open_pixel_chain
from build_world import _build_state_instances, _parse_default_map, _parse_state_regions
from world_spec import (
    MAP_HEIGHT,
    MAP_WIDTH,
    OUT_JSON,
    ROOT,
    locate_game_root,
)

OUT_BIN = ROOT / "assets" / "data" / "provinces.bin"
MAGIC = b"MDPV"
VERSION = 2

SIMPLIFY_TOL_PX = 0.80
IMP_SIMPLIFY_TOL_PX = 0.90
OCEAN_MIN_PX = 200_000

TREATY_PORT_HEX_OVERRIDES: dict[str, int] = {
    "STATE_SHAOZHOU": 0xB03161,       # 香港 / Hong Kong (Vic3 xB03161)
    "STATE_SHENGJING": 0x709001,      # 大连 / 旅顺
    "STATE_SHANDONG": 0xAC24A6,       # 青岛 / 胶州湾
    "STATE_SUZHOU": 0x301000,         # 上海
    "STATE_JIANGSU": 0x57F598,        # 连云港 / 南通
    "STATE_FUJIAN": 0x67D814,         # 厦门 / 福州
    "STATE_ZHEJIANG": 0x301080,       # 宁波 / 舟山
    "STATE_BEIJING": 0xB00D9D,        # 天津港 / 塘沽
    "STATE_FORMOSA": 0xE73B31,        # 淡水 / 基隆
}


def _rdp_indices(pts: list[tuple[int, int]], tol2: float) -> list[tuple[int, int]]:
    """Fast iterative Ramer-Douglas-Peucker simplification on (x, y) tuples."""
    n = len(pts)
    if n <= 2:
        return pts
    keep = bytearray(n)
    keep[0] = 1
    keep[n - 1] = 1
    stack = [(0, n - 1)]
    while stack:
        i0, i1 = stack.pop()
        if i1 <= i0 + 1:
            continue
        ax, ay = pts[i0]
        bx, by = pts[i1]
        dx = bx - ax
        dy = by - ay
        len2 = dx * dx + dy * dy
        max_d2 = -1.0
        best_i = -1
        if len2 == 0:
            for k in range(i0 + 1, i1):
                px, py = pts[k]
                d2 = float((px - ax) ** 2 + (py - ay) ** 2)
                if d2 > max_d2:
                    max_d2 = d2
                    best_i = k
        else:
            inv_len2 = 1.0 / float(len2)
            for k in range(i0 + 1, i1):
                px, py = pts[k]
                cross = (px - ax) * dy - (py - ay) * dx
                d2 = float(cross * cross) * inv_len2
                if d2 > max_d2:
                    max_d2 = d2
                    best_i = k
        if best_i >= 0 and max_d2 > tol2:
            keep[best_i] = 1
            stack.append((i0, best_i))
            stack.append((best_i, i1))
    return [pts[k] for k in range(n) if keep[k]]


def _drop_collinear(pts: list[tuple[int, int]]) -> list[tuple[int, int]]:
    if len(pts) <= 2:
        return pts
    out = [pts[0]]
    for k in range(1, len(pts) - 1):
        ax, ay = out[-1]
        bx, by = pts[k]
        cx, cy = pts[k + 1]
        if (bx - ax) * (cy - by) != (by - ay) * (cx - bx):
            out.append((bx, by))
    out.append(pts[-1])
    return out


def _simplify_open_chain(pts: list[tuple[int, int]], tol: float) -> list[tuple[float, float]]:
    return smooth_open_pixel_chain(
        pts,
        MAP_WIDTH,
        MAP_HEIGHT,
        mode="smooth",
        rdp_pre_px=tol,
        rdp_post_px=0.25,
        chaikin_cut1=1.45,
        chaikin_cut2=0.80,
        straight_pin_px=14.0,
    )


def _simplify_closed_loop(pts: list[tuple[int, int]], tol: float) -> list[tuple[float, float]]:
    return smooth_closed_pixel_loop(
        pts,
        MAP_WIDTH,
        MAP_HEIGHT,
        mode="smooth",
        rdp_pre_px=tol,
        rdp_post_px=0.25,
        chaikin_cut1=1.30,
        chaikin_cut2=0.75,
    )


def _quantize_px(px: float, py: float) -> tuple[int, int]:
    qx = int(round(max(0.0, min(1.0, px / float(MAP_WIDTH))) * 65535.0))
    qy = int(round(max(0.0, min(1.0, py / float(MAP_HEIGHT))) * 65535.0))
    return qx, qy


def _ring_to_qpts(coords) -> list[tuple[int, int]]:
    pts = list(coords)
    if len(pts) >= 2 and pts[0] == pts[-1]:
        pts = pts[:-1]
    qpts: list[tuple[int, int]] = []
    for x, y in pts:
        q = _quantize_px(float(x), float(y))
        if not qpts or q != qpts[-1]:
            qpts.append(q)
    if len(qpts) >= 2 and qpts[0] == qpts[-1]:
        qpts.pop()
    return qpts


def _clean_polygon_list(geom) -> list[Polygon]:
    polys = [g for g in getattr(geom, "geoms", [geom]) if isinstance(g, Polygon) and not g.is_empty and g.area >= 0.25]
    return polys


def build_provinces(source_dir: Path | None = None, out_bin: Path = OUT_BIN) -> None:
    t0 = time.perf_counter()
    game_root = locate_game_root(str(source_dir) if source_dir else None)
    print(f"[1/6] Game root: {game_root}")

    world_data = json.loads(OUT_JSON.read_text(encoding="utf-8"))
    world_rids = [str(r["id"]) for r in world_data["regions"]]
    world_rid_to_idx = {rid: i for i, rid in enumerate(world_rids)}
    n_regions = len(world_rids)
    print(f"[1/6] Loaded {n_regions} region IDs from world.json")

    img_path = game_root / "map_data" / "provinces.png"
    img = np.asarray(Image.open(img_path).convert("RGB"), dtype=np.uint8)
    h, w, _ = img.shape
    if (h, w) != (MAP_HEIGHT, MAP_WIDTH):
        raise RuntimeError(f"Expected {(MAP_HEIGHT, MAP_WIDTH)}, got {(h, w)}")
    codes = (
        (img[:, :, 0].astype(np.int32) << 16)
        | (img[:, :, 1].astype(np.int32) << 8)
        | img[:, :, 2].astype(np.int32)
    )

    state_meta, _, _, _ = _parse_state_regions(game_root)
    instances, _ = _build_state_instances(game_root, state_meta, codes)
    inst_by_rid = {str(inst["id"]): inst for inst in instances}
    missing_rids = [rid for rid in world_rids if rid not in inst_by_rid]
    if missing_rids:
        raise RuntimeError(f"Missing {len(missing_rids)} world.json regions in source instances: {missing_rids[:5]}")

    # Build global sorted province list ordered by region_idx, then passable first, then hex
    print("[2/6] Indexing 40k+ land provinces & classifying ocean vs lakes...")
    prov_records: list[dict] = []
    lut = np.full(1 << 24, -1, dtype=np.int32)

    # First map each region's hexes tentatively to detect any 0-pixel ghost provinces
    temp_hex_list: list[tuple[int, str, bool, bool, int]] = []  # (ridx, state_id, is_imp, is_prime, hex_int)
    for ridx, rid in enumerate(world_rids):
        inst = inst_by_rid[rid]
        sid = str(inst["state_id"])
        smeta = state_meta[sid]
        imp_set = set(smeta.get("impassable", ()))
        prime_set = set(smeta.get("prime_land", ()))
        # Sort passable first (False < True), then hex int
        ordered_hexes = sorted(
            (int(hx) for hx in inst["provs"]),
            key=lambda hx: (1 if hx in imp_set else 0, hx),
        )
        for hx in ordered_hexes:
            temp_hex_list.append((ridx, sid, hx in imp_set, hx in prime_set, hx))
            lut[hx] = len(temp_hex_list) - 1

    raw_grid = lut[codes]
    # Count pixels and centroids for temp provinces
    land_ys, land_xs = np.where(raw_grid >= 0)
    land_vals = raw_grid[land_ys, land_xs]
    raw_counts = np.bincount(land_vals, minlength=len(temp_hex_list))
    raw_sum_x = np.bincount(land_vals, weights=land_xs, minlength=len(temp_hex_list))
    raw_sum_y = np.bincount(land_vals, weights=land_ys, minlength=len(temp_hex_list))

    # Rebuild compact LUT excluding any zero-pixel provinces
    lut.fill(-1)
    region_prov_indices: list[list[int]] = [[] for _ in range(n_regions)]
    region_hex_to_local: list[dict[int, int]] = [{} for _ in range(n_regions)]
    region_pass_counts = [0] * n_regions
    region_imp_counts = [0] * n_regions
    prov_ridx: list[int] = []
    prov_local_idx: list[int] = []
    prov_is_imp: list[bool] = []
    prov_is_prime: list[bool] = []
    prov_area_px: list[int] = []
    prov_centroid_px: list[tuple[float, float]] = []

    skipped_empty = 0
    for tmp_id, (ridx, _sid, is_imp, is_prime, hx) in enumerate(temp_hex_list):
        area = int(raw_counts[tmp_id])
        if area <= 0:
            skipped_empty += 1
            continue
        pid = len(prov_ridx)
        lidx = len(region_prov_indices[ridx])
        region_prov_indices[ridx].append(pid)
        region_hex_to_local[ridx][hx] = lidx
        if is_imp:
            region_imp_counts[ridx] += 1
        else:
            region_pass_counts[ridx] += 1
        prov_ridx.append(ridx)
        prov_local_idx.append(lidx)
        prov_is_imp.append(is_imp)
        prov_is_prime.append(is_prime)
        prov_area_px.append(area)
        prov_centroid_px.append((float(raw_sum_x[tmp_id]) / area + 0.5, float(raw_sum_y[tmp_id]) / area + 0.5))
        lut[hx] = pid

    n_provs = len(prov_ridx)
    prov_grid = lut[codes]
    prov_ridx_arr = np.array(prov_ridx, dtype=np.int32)
    prov_imp_arr = np.array(prov_is_imp, dtype=bool)
    print(
        f"[2/6] Active provinces: {n_provs} (passable={sum(region_pass_counts)}, "
        f"impassable={sum(region_imp_counts)}, skipped_0px={skipped_empty}) in {time.perf_counter() - t0:.2f}s"
    )

    # Identify sea vs inland lakes via connected components of non-land pixels (-1)
    nonland = (prov_grid < 0).astype(np.uint8)
    num_cc, cc_labels, cc_stats, _ = cv2.connectedComponentsWithStats(nonland, connectivity=4)
    # Also mark seam-connected components across x=0 / x=w-1
    cc_sizes = cc_stats[:, cv2.CC_STAT_AREA]
    is_ocean_cc = cc_sizes >= OCEAN_MIN_PX
    is_ocean_cc[0] = False
    ocean_mask = is_ocean_cc[cc_labels]

    # Vectorized province coastal & adjacency extraction
    print("[3/6] Computing coastal flags and province/state passable adjacency...")
    prov_coastal = np.zeros(n_provs, dtype=bool)
    # Horizontal non-land borders
    l_p = prov_grid[:, :-1]
    r_p = prov_grid[:, 1:]
    mask_lr_lo = (l_p >= 0) & (r_p < 0) & ocean_mask[:, 1:]
    mask_lr_ro = (r_p >= 0) & (l_p < 0) & ocean_mask[:, :-1]
    if np.any(mask_lr_lo):
        prov_coastal[np.unique(l_p[mask_lr_lo])] = True
    if np.any(mask_lr_ro):
        prov_coastal[np.unique(r_p[mask_lr_ro])] = True

    u_p = prov_grid[:-1, :]
    d_p = prov_grid[1:, :]
    mask_ud_uo = (u_p >= 0) & (d_p < 0) & ocean_mask[1:, :]
    mask_ud_do = (d_p >= 0) & (u_p < 0) & ocean_mask[:-1, :]
    if np.any(mask_ud_uo):
        prov_coastal[np.unique(u_p[mask_ud_uo])] = True
    if np.any(mask_ud_do):
        prov_coastal[np.unique(d_p[mask_ud_do])] = True

    # Designate primary coastal port province index per region (for 1-province Treaty Port carve-outs)
    region_port_prov_idx = [0xFFFF] * n_regions
    for ridx, rid in enumerate(world_rids):
        pcnt = region_pass_counts[ridx]
        if pcnt <= 0:
            continue
        sid = str(inst_by_rid[rid]["state_id"])
        hubs = state_meta[sid].get("hubs", {})
        hmap = region_hex_to_local[ridx]
        p_idxs = region_prov_indices[ridx]
        picked = 0xFFFF
        ov_hx = TREATY_PORT_HEX_OVERRIDES.get(rid)
        if ov_hx is not None and ov_hx in hmap:
            li = hmap[ov_hx]
            if li < pcnt and prov_coastal[p_idxs[li]]:
                picked = li
        if picked == 0xFFFF:
            port_hx = hubs.get("port")
            if port_hx is not None and port_hx in hmap:
                li = hmap[port_hx]
                if li < pcnt and prov_coastal[p_idxs[li]]:
                    picked = li
        if picked == 0xFFFF:
            coastal_locals = [li for li in range(pcnt) if prov_coastal[p_idxs[li]]]
            if coastal_locals:
                city_hx = hubs.get("city")
                if city_hx is not None and city_hx in hmap and hmap[city_hx] < len(p_idxs):
                    cx_c, cy_c = prov_centroid_px[p_idxs[hmap[city_hx]]]
                    picked = min(
                        coastal_locals,
                        key=lambda li: (prov_centroid_px[p_idxs[li]][0] - cx_c) ** 2 + (prov_centroid_px[p_idxs[li]][1] - cy_c) ** 2,
                    )
                else:
                    picked = max(coastal_locals, key=lambda li: prov_area_px[p_idxs[li]])
        region_port_prov_idx[ridx] = picked

    # Land-to-land borders
    local_nbs: list[set[int]] = [set() for _ in range(n_provs)]
    ext_nb_ridx: list[set[int]] = [set() for _ in range(n_provs)]
    region_pass_nbs: list[set[int]] = [set() for _ in range(n_regions)]

    for pair_grid in ((l_p, r_p), (u_p, d_p)):
        g0, g1 = pair_grid
        diff_land = (g0 >= 0) & (g1 >= 0) & (g0 != g1)
        a_vals = g0[diff_land]
        b_vals = g1[diff_land]
        # Pack unordered pair into uint64 to dedup before iterating in Python
        lo = np.minimum(a_vals, b_vals).astype(np.uint64)
        hi = np.maximum(a_vals, b_vals).astype(np.uint64)
        packed = (lo << np.uint64(32)) | hi
        uniq_pairs = np.unique(packed)
        lo_u = (uniq_pairs >> np.uint64(32)).astype(np.int32)
        hi_u = (uniq_pairs & np.uint64(0xFFFFFFFF)).astype(np.int32)
        for a, b in zip(lo_u.tolist(), hi_u.tolist()):
            ra = int(prov_ridx_arr[a])
            rb = int(prov_ridx_arr[b])
            if ra == rb:
                local_nbs[a].add(prov_local_idx[b])
                local_nbs[b].add(prov_local_idx[a])
            else:
                if not prov_imp_arr[a] and not prov_imp_arr[b]:
                    ext_nb_ridx[a].add(rb)
                    ext_nb_ridx[b].add(ra)
                    region_pass_nbs[ra].add(rb)
                    region_pass_nbs[rb].add(ra)

    print("[4/6] Tracing watertight pixel-crack boundary network across all provinces...")
    t_trace = time.perf_counter()
    left_vals = np.full((h, w + 1), -1, dtype=np.int32)
    right_vals = np.full((h, w + 1), -1, dtype=np.int32)
    left_vals[:, 1:] = prov_grid
    right_vals[:, :-1] = prov_grid
    vy, vx = np.where(left_vals != right_vals)
    va = left_vals[vy, vx]
    vb = right_vals[vy, vx]

    top_vals = np.full((h + 1, w), -1, dtype=np.int32)
    bot_vals = np.full((h + 1, w), -1, dtype=np.int32)
    top_vals[1:, :] = prov_grid
    bot_vals[:-1, :] = prov_grid
    hy, hx = np.where(top_vals != bot_vals)
    ha = top_vals[hy, hx]
    hb = bot_vals[hy, hx]

    # Store adjacency indexed by packed integer vertex key (y * (w + 1) + x) for speed & low RAM
    stride = w + 1
    adj: dict[int, list[tuple[int, int, int]]] = defaultdict(list)
    vy_l, vx_l, va_l, vb_l = vy.tolist(), vx.tolist(), va.tolist(), vb.tolist()
    for y, x, a, b in zip(vy_l, vx_l, va_l, vb_l):
        u = y * stride + x
        v = (y + 1) * stride + x
        pa, pb = (a, b) if a < b else (b, a)
        adj[u].append((v, pa, pb))
        adj[v].append((u, pa, pb))

    hy_l, hx_l, ha_l, hb_l = hy.tolist(), hx.tolist(), ha.tolist(), hb.tolist()
    for y, x, a, b in zip(hy_l, hx_l, ha_l, hb_l):
        u = y * stride + x
        v = y * stride + (x + 1)
        pa, pb = (a, b) if a < b else (b, a)
        adj[u].append((v, pa, pb))
        adj[v].append((u, pa, pb))

    print(f"[4/6] Built crack graph ({len(adj)} boundary vertices) in {time.perf_counter() - t_trace:.2f}s; simplifying chains...")
    t_chain = time.perf_counter()

    junctions: set[int] = set()
    for v, nbrs in adj.items():
        if len(nbrs) != 2 or (nbrs[0][1], nbrs[0][2]) != (nbrs[1][1], nbrs[1][2]):
            junctions.add(v)

    visited_dir: set[tuple[int, int]] = set()
    prov_lines: list[list[LineString]] = [[] for _ in range(n_provs)]
    prov_raw_lines: list[list[LineString]] = [[] for _ in range(n_provs)]

    def _unpack_pts(chain_ids: list[int]) -> list[tuple[int, int]]:
        return [(vid % stride, vid // stride) for vid in chain_ids]

    def _emit_open(chain_ids: list[int], pa: int, pb: int) -> None:
        pts_raw = _unpack_pts(chain_ids)
        pts_simp = _simplify_open_chain(pts_raw, SIMPLIFY_TOL_PX)
        ls = LineString(pts_simp)
        if pa >= 0:
            prov_lines[pa].append(ls)
        if pb >= 0:
            prov_lines[pb].append(ls)
        if len(pts_raw) != len(pts_simp):
            ls_r = LineString(_drop_collinear(pts_raw))
            if pa >= 0:
                prov_raw_lines[pa].append(ls_r)
            if pb >= 0:
                prov_raw_lines[pb].append(ls_r)
        else:
            if pa >= 0:
                prov_raw_lines[pa].append(ls)
            if pb >= 0:
                prov_raw_lines[pb].append(ls)

    for j in junctions:
        for nxt, pa, pb in adj[j]:
            if (j, nxt) in visited_dir:
                continue
            pair = (pa, pb)
            chain = [j, nxt]
            visited_dir.add((j, nxt))
            visited_dir.add((nxt, j))
            prev, curr = j, nxt
            while curr not in junctions:
                step = -1
                for cand, cpa, cpb in adj[curr]:
                    if cand != prev and (cpa, cpb) == pair and (curr, cand) not in visited_dir:
                        step = cand
                        break
                if step < 0:
                    break
                visited_dir.add((curr, step))
                visited_dir.add((step, curr))
                chain.append(step)
                prev, curr = curr, step
            _emit_open(chain, pa, pb)

    # Pure degree-2 closed loops
    for v, nbrs in adj.items():
        for nxt, pa, pb in nbrs:
            if (v, nxt) in visited_dir:
                continue
            pair = (pa, pb)
            chain = [v, nxt]
            visited_dir.add((v, nxt))
            visited_dir.add((nxt, v))
            prev, curr = v, nxt
            while True:
                step = -1
                for cand, cpa, cpb in adj[curr]:
                    if cand != prev and (cpa, cpb) == pair and (curr, cand) not in visited_dir:
                        step = cand
                        break
                if step < 0:
                    break
                visited_dir.add((curr, step))
                visited_dir.add((step, curr))
                chain.append(step)
                prev, curr = curr, step
                if curr == v:
                    break
            if chain[-1] != chain[0]:
                chain.append(chain[0])
            if len(chain) >= 4:
                pts_raw = _unpack_pts(chain)
                pts_simp = _simplify_closed_loop(pts_raw, SIMPLIFY_TOL_PX)
                ls = LineString(pts_simp)
                ls_r = LineString(_drop_collinear(pts_raw))
                if pa >= 0:
                    prov_lines[pa].append(ls)
                    prov_raw_lines[pa].append(ls_r)
                if pb >= 0:
                    prov_lines[pb].append(ls)
                    prov_raw_lines[pb].append(ls_r)

    adj.clear()
    visited_dir.clear()
    print(f"[4/6] Simplified chains in {time.perf_counter() - t_chain:.2f}s; polygonizing {n_provs} provinces...")

    t_poly = time.perf_counter()
    prov_polys_out: list[list[tuple[list[tuple[int, int]], list[list[tuple[int, int]]]]]] = [[] for _ in range(n_provs)]
    imp_polys_by_region: dict[int, list[Polygon]] = defaultdict(list)

    fallback_raw_count = 0
    for pid in range(n_provs):
        p = shapely.polygonize(prov_lines[pid])
        polys = _clean_polygon_list(p)
        if polys:
            fixed_p: list[Polygon] = []
            for gp in polys:
                if shapely.is_valid(gp):
                    fixed_p.append(gp)
                else:
                    fixed_p.extend(_clean_polygon_list(shapely.make_valid(gp)))
            polys = fixed_p
        if not polys and prov_raw_lines[pid]:
            # Tiny slivers/1-2px islands recover cleanly from unsimplified boundary lines
            p2 = shapely.polygonize(prov_raw_lines[pid])
            polys = _clean_polygon_list(p2)
            if polys:
                fallback_raw_count += 1
        if not polys:
            # Ultimate safety fallback: tiny box around pixel centroid
            cx, cy = prov_centroid_px[pid]
            half = max(0.5, math.sqrt(float(prov_area_px[pid])) * 0.5)
            polys = [Polygon([(cx - half, cy - half), (cx + half, cy - half), (cx + half, cy + half), (cx - half, cy + half)])]
            fallback_raw_count += 1

        if prov_imp_arr[pid]:
            imp_polys_by_region[int(prov_ridx_arr[pid])].extend(polys)

        encoded_polys: list[tuple[list[tuple[int, int]], list[list[tuple[int, int]]]]] = []
        for gpoly in polys:
            outer_q = _ring_to_qpts(gpoly.exterior.coords)
            if len(outer_q) < 3:
                continue
            holes_q: list[list[tuple[int, int]]] = []
            for ir in gpoly.interiors:
                hq = _ring_to_qpts(ir.coords)
                if len(hq) >= 3:
                    holes_q.append(hq)
            encoded_polys.append((outer_q, holes_q))
        if not encoded_polys:
            cx, cy = prov_centroid_px[pid]
            qx, qy = _quantize_px(cx, cy)
            dx = max(4, min(32, 65535 - qx))
            dy = max(4, min(32, 65535 - qy))
            q0x, q0y = max(0, qx - 4), max(0, qy - 4)
            q1x, q1y = min(65535, qx + dx), min(65535, qy + dy)
            encoded_polys.append(([(q0x, q0y), (q1x, q0y), (q1x, q1y), (q0x, q1y)], []))
        prov_polys_out[pid] = encoded_polys

    prov_lines.clear()
    prov_raw_lines.clear()
    print(f"[5/6] Polygonized {n_provs} provinces in {time.perf_counter() - t_poly:.2f}s (tiny fallback={fallback_raw_count})")

    # Build merged simplified impassable overlays per region
    merged_imp_encoded: dict[int, list[tuple[list[tuple[int, int]], list[list[tuple[int, int]]]]]] = {}
    for ridx, raw_list in imp_polys_by_region.items():
        if not raw_list:
            continue
        merged = unary_union(raw_list)
        if IMP_SIMPLIFY_TOL_PX > 0.0:
            merged = merged.simplify(IMP_SIMPLIFY_TOL_PX, preserve_topology=True)
        mpolys = _clean_polygon_list(merged)
        out_enc: list[tuple[list[tuple[int, int]], list[list[tuple[int, int]]]]] = []
        for gp in mpolys:
            oq = _ring_to_qpts(gp.exterior.coords)
            if len(oq) < 3:
                continue
            hqs = []
            for ir in gp.interiors:
                hq = _ring_to_qpts(ir.coords)
                if len(hq) >= 3:
                    hqs.append(hq)
            out_enc.append((oq, hqs))
        if out_enc:
            merged_imp_encoded[ridx] = out_enc

    # Serialize provinces.bin
    print(f"[6/6] Serializing {out_bin} ...")
    imp_blob = bytearray()
    imp_offsets: dict[int, tuple[int, int]] = {}  # ridx -> (rel_offset, poly_count)
    for ridx in sorted(merged_imp_encoded.keys()):
        enc_list = merged_imp_encoded[ridx]
        imp_offsets[ridx] = (len(imp_blob), len(enc_list))
        for oq, hqs in enc_list:
            imp_blob += struct.pack("<H", len(oq))
            for qx, qy in oq:
                imp_blob += struct.pack("<HH", qx, qy)
            imp_blob += struct.pack("<H", len(hqs))
            for hq in hqs:
                imp_blob += struct.pack("<H", len(hq))
                for qx, qy in hq:
                    imp_blob += struct.pack("<HH", qx, qy)

    prov_blob = bytearray()
    region_prov_rel_offsets = [0] * n_regions
    for ridx in range(n_regions):
        region_prov_rel_offsets[ridx] = len(prov_blob)
        for pid in region_prov_indices[ridx]:
            flags = (1 if prov_is_imp[pid] else 0) | (2 if prov_coastal[pid] else 0) | (4 if prov_is_prime[pid] else 0)
            cx_q, cy_q = _quantize_px(prov_centroid_px[pid][0], prov_centroid_px[pid][1])
            lnbs = sorted(local_nbs[pid])
            enbs = sorted(ext_nb_ridx[pid])
            polys_enc = prov_polys_out[pid]
            prov_blob += struct.pack("<BHHIH", flags, cx_q, cy_q, prov_area_px[pid], len(lnbs))
            for nb_l in lnbs:
                prov_blob += struct.pack("<H", nb_l)
            prov_blob += struct.pack("<H", len(enbs))
            for nb_r in enbs:
                prov_blob += struct.pack("<H", nb_r)
            prov_blob += struct.pack("<B", min(255, len(polys_enc)))
            for oq, hqs in polys_enc[:255]:
                prov_blob += struct.pack("<H", len(oq))
                for qx, qy in oq:
                    prov_blob += struct.pack("<HH", qx, qy)
                prov_blob += struct.pack("<B", min(255, len(hqs)))
                for hq in hqs[:255]:
                    prov_blob += struct.pack("<H", len(hq))
                    for qx, qy in hq:
                        prov_blob += struct.pack("<HH", qx, qy)

    # Calculate directory byte size first so all file offsets are exact
    dir_size = 0
    rid_bytes_list = [rid.encode("utf-8") for rid in world_rids]
    pass_nbs_sorted = [sorted(region_pass_nbs[ridx]) for ridx in range(n_regions)]
    for ridx in range(n_regions):
        # rid_len(u16) + rid + prov_offset(u32) + prov_count(u16) + passable_count(u16) + impassable_count(u16)
        # + port_prov_idx(u16) + pass_nb_count(u16) + 2*pass_nb_count + imp_poly_offset(u32) + imp_poly_count(u16)
        dir_size += 2 + len(rid_bytes_list[ridx]) + 4 + 2 + 2 + 2 + 2 + 2 + 2 * len(pass_nbs_sorted[ridx]) + 4 + 2

    header_size = 24
    imp_blob_offset = header_size + dir_size
    prov_blob_offset = imp_blob_offset + len(imp_blob)

    dir_buf = bytearray()
    for ridx in range(n_regions):
        rb = rid_bytes_list[ridx]
        pnbs = pass_nbs_sorted[ridx]
        abs_prov_off = prov_blob_offset + region_prov_rel_offsets[ridx]
        if ridx in imp_offsets:
            rel_imp, imp_cnt = imp_offsets[ridx]
            abs_imp_off = imp_blob_offset + rel_imp
        else:
            abs_imp_off, imp_cnt = 0, 0
        dir_buf += struct.pack("<H", len(rb))
        dir_buf += rb
        dir_buf += struct.pack(
            "<IHHHHH",
            abs_prov_off,
            len(region_prov_indices[ridx]),
            region_pass_counts[ridx],
            region_imp_counts[ridx],
            region_port_prov_idx[ridx],
            len(pnbs),
        )
        for nb_r in pnbs:
            dir_buf += struct.pack("<H", nb_r)
        dir_buf += struct.pack("<IH", abs_imp_off, imp_cnt)

    assert len(dir_buf) == dir_size
    header = struct.pack("<4sIIIII", MAGIC, VERSION, n_regions, n_provs, imp_blob_offset, prov_blob_offset)

    out_bin.parent.mkdir(parents=True, exist_ok=True)
    with out_bin.open("wb") as f:
        f.write(header)
        f.write(dir_buf)
        f.write(imp_blob)
        f.write(prov_blob)

    size_mb = out_bin.stat().st_size / (1024.0 * 1024.0)
    knc_idx = world_rid_to_idx.get("STATE_NORTHERN_TERRITORY__KNC", -1)
    knc_info = (
        f"pass={region_pass_counts[knc_idx]}, imp={region_imp_counts[knc_idx]}"
        if knc_idx >= 0
        else "missing"
    )
    print(
        f"[DONE] Wrote {out_bin} ({size_mb:.2f} MB) in {time.perf_counter() - t0:.2f}s | "
        f"regions={n_regions}, provs={n_provs}, imp_states={len(merged_imp_encoded)}, KNC=({knc_info})"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Compile Victoria 3 provinces into provinces.bin")
    parser.add_argument("--source", type=str, default=None, help="Optional Victoria 3 game directory override")
    parser.add_argument("--out", type=Path, default=OUT_BIN, help="Output binary path")
    args = parser.parse_args()
    build_provinces(Path(args.source) if args.source else None, args.out)


if __name__ == "__main__":
    main()
