"""Topology-preserving sub-pixel shared-edge smoother for watertight cartographic coverages.

Eliminates 0/90/45-degree raster pixel-staircase artifacts from pixel-crack vectorized
polygonal coverages (state regions in world.json and 40k+ micro-provinces in provinces.bin)
while guaranteeing:
  1. 100% shared-edge watertightness (bit-identical canonical coordinates on both sides)
  2. Exact pinning of all degree != 2 junctions, map borders (x=0/W, y=0/H), and
     genuine long straight artificial borders (e.g. 49th parallel, US western state lines)
  3. RDP staircase collapse + Clamped Chaikin C1 spline corner-rounding (zero ringing,
     bounded radius, dense smooth sampling along organic curves)
  4. Iterative per-chain fallback guaranteeing shapely.coverage_is_valid() == True
"""

from __future__ import annotations

from collections import defaultdict
import math
from typing import Callable, Sequence

import numpy as np
import shapely
from shapely.geometry import LineString, MultiPolygon, Polygon

Pt = tuple[float, float]


def _rdp_float(pts: Sequence[Pt], tol2: float) -> list[Pt]:
    """Iterative Ramer-Douglas-Peucker simplification on float (x, y) tuples."""
    n = len(pts)
    if n <= 2:
        return list(pts)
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
        if len2 <= 1e-12:
            for k in range(i0 + 1, i1):
                px, py = pts[k]
                d2 = (px - ax) * (px - ax) + (py - ay) * (py - ay)
                if d2 > max_d2:
                    max_d2 = d2
                    best_i = k
        else:
            inv_len2 = 1.0 / len2
            for k in range(i0 + 1, i1):
                px, py = pts[k]
                cross = (px - ax) * dy - (py - ay) * dx
                d2 = (cross * cross) * inv_len2
                if d2 > max_d2:
                    max_d2 = d2
                    best_i = k
        if best_i >= 0 and max_d2 > tol2:
            keep[best_i] = 1
            stack.append((i0, best_i))
            stack.append((best_i, i1))
    return [pts[k] for k in range(n) if keep[k]]


def _drop_collinear_int(pts: Sequence[tuple[int, int]]) -> list[tuple[int, int]]:
    if len(pts) <= 2:
        return list(pts)
    out = [pts[0]]
    for k in range(1, len(pts) - 1):
        ax, ay = out[-1]
        bx, by = pts[k]
        cx, cy = pts[k + 1]
        if (bx - ax) * (cy - by) != (by - ay) * (cx - bx):
            out.append((bx, by))
    out.append(pts[-1])
    return out


def _clamped_chaikin_open(
    pts: Sequence[Pt],
    map_w: int,
    map_h: int,
    max_cut: float = 1.8,
    straight_pin: float = 16.0,
) -> list[Pt]:
    """One pass of distance-clamped Chaikin corner-cutting with straight-border corner pinning."""
    n = len(pts)
    if n <= 2:
        return list(pts)

    pin = bytearray(n)
    pin[0] = 1
    pin[n - 1] = 1
    for i in range(1, n - 1):
        x1, y1 = pts[i]
        if x1 <= 0.01 or x1 >= map_w - 0.01 or y1 <= 0.01 or y1 >= map_h - 0.01:
            pin[i] = 1
            continue
        x0, y0 = pts[i - 1]
        x2, y2 = pts[i + 1]
        l1 = math.hypot(x1 - x0, y1 - y0)
        l2 = math.hypot(x2 - x1, y2 - y1)
        # Pin crisp 90-degree corners between genuine long straight artificial borders
        ax1 = (abs(x1 - x0) < 0.35 or abs(y1 - y0) < 0.35) and l1 >= straight_pin
        ax2 = (abs(x2 - x1) < 0.35 or abs(y2 - y1) < 0.35) and l2 >= straight_pin
        if ax1 and ax2:
            pin[i] = 1

    out: list[Pt] = [pts[0]]
    for i in range(n - 1):
        ax, ay = pts[i]
        bx, by = pts[i + 1]
        L = math.hypot(bx - ax, by - ay)
        if L < 1e-6:
            continue
        t = min(0.25, max_cut / L)
        if not pin[i]:
            out.append((ax + (bx - ax) * t, ay + (by - ay) * t))
        if not pin[i + 1]:
            out.append((bx - (bx - ax) * t, by - (by - ay) * t))
        else:
            out.append((bx, by))
    return out


def _clamped_chaikin_closed(
    ring: Sequence[Pt],
    map_w: int,
    map_h: int,
    max_cut: float = 1.6,
) -> list[Pt]:
    """One pass of distance-clamped Chaikin corner-cutting on a closed ring."""
    n = len(ring)
    if n < 3:
        return list(ring)
    pin = bytearray(n)
    for i, (x, y) in enumerate(ring):
        if x <= 0.01 or x >= map_w - 0.01 or y <= 0.01 or y >= map_h - 0.01:
            pin[i] = 1
    out: list[Pt] = []
    for i in range(n):
        ax, ay = ring[i]
        bx, by = ring[(i + 1) % n]
        L = math.hypot(bx - ax, by - ay)
        if L < 1e-6:
            continue
        t = min(0.25, max_cut / L)
        if pin[i]:
            out.append((ax, ay))
        else:
            out.append((ax + (bx - ax) * t, ay + (by - ay) * t))
        if not pin[(i + 1) % n]:
            out.append((bx - (bx - ax) * t, by - (by - ay) * t))
    return out


def smooth_open_pixel_chain(
    raw_pts: Sequence[tuple[int, int]],
    map_w: int,
    map_h: int,
    *,
    mode: str = "smooth",
    rdp_pre_px: float = 0.88,
    rdp_post_px: float = 0.22,
    chaikin_cut1: float = 1.85,
    chaikin_cut2: float = 1.05,
    straight_pin_px: float = 16.0,
) -> list[Pt]:
    """Canonically smooth & densely resample an open unit-step pixel-crack chain.

    Orientation-invariant: reversing raw_pts yields the exact reversed output,
    guaranteeing 100% shared-edge vertex match between adjacent polygons.
    Modes:
      - 'smooth': RDP staircase collapse + 2x clamped Chaikin + fine RDP polish
      - 'mild':   tighter RDP + 1x small clamped Chaikin (used for thin spits)
      - 'rdp':    staircase-collapsing RDP only, no corner cutting
      - 'raw':    exact collinear-collapsed pixel cracks (ultimate fallback)
    """
    n = len(raw_pts)
    if n <= 2:
        return [(float(x), float(y)) for x, y in raw_pts]

    pts = list(raw_pts)
    rev = False
    if pts[0] > pts[-1] or (pts[0] == pts[-1] and n > 2 and pts[1] > pts[-2]):
        pts.reverse()
        rev = True

    dc = _drop_collinear_int(pts)
    fpts: list[Pt] = [(float(x), float(y)) for x, y in dc]

    if mode == "raw" or len(fpts) <= 2:
        out = fpts
    elif mode == "rdp":
        out = _rdp_float(fpts, (rdp_pre_px * 0.65) ** 2)
    elif mode == "mild":
        simp = _rdp_float(fpts, (rdp_pre_px * 0.68) ** 2)
        out = _clamped_chaikin_open(simp, map_w, map_h, max_cut=0.50, straight_pin=straight_pin_px)
    else:
        # Stage 1: collapse 1-pixel raster stair-steps onto true diagonal chords
        simp = _rdp_float(fpts, rdp_pre_px * rdp_pre_px)
        # Stage 2: 2 passes of clamped Chaikin C1 B-spline curve rounding
        if chaikin_cut1 > 0.0:
            simp = _clamped_chaikin_open(simp, map_w, map_h, max_cut=chaikin_cut1, straight_pin=straight_pin_px)
        if chaikin_cut2 > 0.0:
            simp = _clamped_chaikin_open(simp, map_w, map_h, max_cut=chaikin_cut2, straight_pin=straight_pin_px)
        # Stage 3: prune near-collinear redundant samples while keeping dense curve fidelity
        out = _rdp_float(simp, rdp_post_px * rdp_post_px) if rdp_post_px > 0.0 else simp

    if rev:
        out.reverse()
    return out


def smooth_closed_pixel_loop(
    raw_pts: Sequence[tuple[int, int]],
    map_w: int,
    map_h: int,
    *,
    mode: str = "smooth",
    rdp_pre_px: float = 0.85,
    rdp_post_px: float = 0.22,
    chaikin_cut1: float = 1.60,
    chaikin_cut2: float = 0.95,
) -> list[Pt]:
    """Canonically smooth & densely resample a closed unit-step pixel-crack loop (pts[-1] == pts[0])."""
    ring = list(raw_pts[:-1]) if (len(raw_pts) >= 2 and raw_pts[0] == raw_pts[-1]) else list(raw_pts)
    n = len(ring)
    if n < 4:
        res = [(float(x), float(y)) for x, y in ring]
        return res + [res[0]] if res else res

    min_i = min(range(n), key=lambda idx: ring[idx])
    ring = ring[min_i:] + ring[:min_i]
    if ring[1] > ring[-1]:
        ring = [ring[0]] + list(reversed(ring[1:]))

    dc = _drop_collinear_int(ring + [ring[0]])[:-1]
    if len(dc) < 3:
        res = [(float(x), float(y)) for x, y in ring]
        return res + [res[0]]

    fpts: list[Pt] = [(float(x), float(y)) for x, y in dc]
    if mode == "raw":
        return fpts + [fpts[0]]

    x0, y0 = fpts[0]
    far_i = max(range(1, len(fpts)), key=lambda idx: (fpts[idx][0] - x0) ** 2 + (fpts[idx][1] - y0) ** 2)
    tol = rdp_pre_px if mode == "smooth" else (rdp_pre_px * 0.65)
    h1 = _rdp_float(fpts[: far_i + 1], tol * tol)
    h2 = _rdp_float(fpts[far_i:] + [fpts[0]], tol * tol)
    simp = (h1[:-1] + h2)[:-1]
    if len(simp) < 3:
        simp = fpts

    if mode == "rdp":
        return simp + [simp[0]]

    if mode == "mild":
        mc = 0.35 if len(simp) >= 4 else 0.20
        simp = _clamped_chaikin_closed(simp, map_w, map_h, max_cut=mc)
        return simp + [simp[0]]

    # Smooth mode: tiny islets get gentler corner cut so they stay crisp & non-collapsing
    mc1 = chaikin_cut1 if len(simp) >= 8 else min(0.55, chaikin_cut1)
    simp = _clamped_chaikin_closed(simp, map_w, map_h, max_cut=mc1)
    if len(simp) >= 8 and chaikin_cut2 > 0.0:
        simp = _clamped_chaikin_closed(simp, map_w, map_h, max_cut=chaikin_cut2)

    if rdp_post_px > 0.0 and len(simp) >= 8:
        sx0, sy0 = simp[0]
        fi = max(range(1, len(simp)), key=lambda idx: (simp[idx][0] - sx0) ** 2 + (simp[idx][1] - sy0) ** 2)
        s1 = _rdp_float(simp[: fi + 1], rdp_post_px * rdp_post_px)
        s2 = _rdp_float(simp[fi:] + [simp[0]], rdp_post_px * rdp_post_px)
        cand = (s1[:-1] + s2)[:-1]
        if len(cand) >= 4:
            simp = cand

    return simp + [simp[0]]


def vectorize_smooth_coverage(
    label_grid: np.ndarray,
    num_regions: int,
    px_to_out: Callable[[float, float], tuple[float, float]],
    *,
    rdp_pre_px: float = 0.88,
    rdp_post_px: float = 0.22,
    chaikin_cut1: float = 1.85,
    chaikin_cut2: float = 1.05,
    straight_pin_px: float = 16.0,
) -> tuple[np.ndarray, dict]:
    """Trace pixel cracks, smooth shared chains, polygonize, and guarantee 100% coverage validity."""
    h, w = label_grid.shape
    bin_grid = np.where(label_grid >= 0, label_grid, -1).astype(np.int32)

    left_vals = np.full((h, w + 1), -1, dtype=np.int32)
    right_vals = np.full((h, w + 1), -1, dtype=np.int32)
    left_vals[:, 1:] = bin_grid
    right_vals[:, :-1] = bin_grid
    vy, vx = np.where(left_vals != right_vals)
    va, vb = left_vals[vy, vx], right_vals[vy, vx]

    top_vals = np.full((h + 1, w), -1, dtype=np.int32)
    bot_vals = np.full((h + 1, w), -1, dtype=np.int32)
    top_vals[1:, :] = bin_grid
    bot_vals[:-1, :] = bin_grid
    hy, hx = np.where(top_vals != bot_vals)
    ha, hb = top_vals[hy, hx], bot_vals[hy, hx]

    stride = w + 1
    adj: dict[int, list[tuple[int, int, int]]] = defaultdict(list)
    for y, x, a, b in zip(vy.tolist(), vx.tolist(), va.tolist(), vb.tolist()):
        u = y * stride + x
        v = (y + 1) * stride + x
        pa, pb = (a, b) if a < b else (b, a)
        adj[u].append((v, pa, pb))
        adj[v].append((u, pa, pb))
    for y, x, a, b in zip(hy.tolist(), hx.tolist(), ha.tolist(), hb.tolist()):
        u = y * stride + x
        v = y * stride + (x + 1)
        pa, pb = (a, b) if a < b else (b, a)
        adj[u].append((v, pa, pb))
        adj[v].append((u, pa, pb))

    junctions = {
        v
        for v, nbrs in adj.items()
        if len(nbrs) != 2 or (nbrs[0][1], nbrs[0][2]) != (nbrs[1][1], nbrs[1][2])
    }
    visited: set[tuple[int, int]] = set()
    raw_chains: list[tuple[bool, int, int, list[tuple[int, int]]]] = []

    def _unpack(c: list[int]) -> list[tuple[int, int]]:
        return [(vid % stride, vid // stride) for vid in c]

    for j in junctions:
        for nxt, pa, pb in adj[j]:
            if (j, nxt) in visited:
                continue
            pair = (pa, pb)
            chain = [j, nxt]
            visited.add((j, nxt))
            visited.add((nxt, j))
            prev, curr = j, nxt
            while curr not in junctions:
                step = -1
                for cand, cpa, cpb in adj[curr]:
                    if cand != prev and (cpa, cpb) == pair and (curr, cand) not in visited:
                        step = cand
                        break
                if step < 0:
                    break
                visited.add((curr, step))
                visited.add((step, curr))
                chain.append(step)
                prev, curr = curr, step
            raw_chains.append((False, pa, pb, _unpack(chain)))

    for v, nbrs in adj.items():
        for nxt, pa, pb in nbrs:
            if (v, nxt) in visited:
                continue
            pair = (pa, pb)
            chain = [v, nxt]
            visited.add((v, nxt))
            visited.add((nxt, v))
            prev, curr = v, nxt
            while True:
                step = -1
                for cand, cpa, cpb in adj[curr]:
                    if cand != prev and (cpa, cpb) == pair and (curr, cand) not in visited:
                        step = cand
                        break
                if step < 0:
                    break
                visited.add((curr, step))
                visited.add((step, curr))
                chain.append(step)
                prev, curr = curr, step
                if curr == v:
                    break
            if chain[-1] != chain[0]:
                chain.append(chain[0])
            if len(chain) >= 4:
                raw_chains.append((True, pa, pb, _unpack(chain)))

    adj.clear()
    visited.clear()

    def _eval_chain(ci: int, mode: str) -> LineString:
        is_closed, _pa, _pb, pts = raw_chains[ci]
        if is_closed:
            sm = smooth_closed_pixel_loop(
                pts,
                w,
                h,
                mode=mode,
                rdp_pre_px=rdp_pre_px,
                rdp_post_px=rdp_post_px,
                chaikin_cut1=chaikin_cut1,
                chaikin_cut2=chaikin_cut2,
            )
        else:
            sm = smooth_open_pixel_chain(
                pts,
                w,
                h,
                mode=mode,
                rdp_pre_px=rdp_pre_px,
                rdp_post_px=rdp_post_px,
                chaikin_cut1=chaikin_cut1,
                chaikin_cut2=chaikin_cut2,
                straight_pin_px=straight_pin_px,
            )
        return LineString([px_to_out(px, py) for px, py in sm])

    chain_modes = ["smooth"] * len(raw_chains)
    chain_geoms: list[LineString] = [_eval_chain(ci, "smooth") for ci in range(len(raw_chains))]
    region_chains: list[list[int]] = [[] for _ in range(num_regions)]
    for ci, (_ic, pa, pb, _pts) in enumerate(raw_chains):
        if pa >= 0:
            region_chains[pa].append(ci)
        if pb >= 0:
            region_chains[pb].append(ci)

    geoms = np.empty(num_regions, dtype=object)

    def _rebuild_regions(r_indices: Sequence[int] | set[int]) -> None:
        for ridx in r_indices:
            p = shapely.polygonize([chain_geoms[ci] for ci in region_chains[ridx]])
            polys = [g for g in getattr(p, "geoms", [p]) if isinstance(g, Polygon) and not g.is_empty]
            geom = polys[0] if len(polys) == 1 else (MultiPolygon(polys) if len(polys) > 1 else Polygon())
            if not shapely.is_valid(geom):
                mv = shapely.make_valid(geom)
                mps = [q for q in getattr(mv, "geoms", [mv]) if isinstance(q, Polygon) and not q.is_empty]
                geom = mps[0] if len(mps) == 1 else (MultiPolygon(mps) if len(mps) > 1 else Polygon())
            geoms[ridx] = geom

    _rebuild_regions(range(num_regions))

    next_mode = {"smooth": "mild", "mild": "rdp", "rdp": "raw", "raw": "raw"}

    def _downgrade_regions(bad_regions: set[int]) -> bool:
        touched_chains: set[int] = set()
        affected_regions: set[int] = set(bad_regions)
        changed = False
        for ridx in bad_regions:
            for ci in region_chains[ridx]:
                if chain_modes[ci] != "raw":
                    touched_chains.add(ci)
        for ci in touched_chains:
            nm = next_mode[chain_modes[ci]]
            if nm != chain_modes[ci]:
                chain_modes[ci] = nm
                chain_geoms[ci] = _eval_chain(ci, nm)
                changed = True
                _ic, pa, pb, _pts = raw_chains[ci]
                if pa >= 0:
                    affected_regions.add(pa)
                if pb >= 0:
                    affected_regions.add(pb)
        if changed:
            _rebuild_regions(affected_regions)
        return changed

    # Phase 1: Ensure every individual region polygon is valid and non-empty
    for _ in range(4):
        bad = {i for i in range(num_regions) if not shapely.is_valid(geoms[i]) or geoms[i].is_empty}
        if not bad:
            break
        if not _downgrade_regions(bad):
            # Force make_valid on any remaining raw pixel-checkerboard vertex touch
            for i in bad:
                mv = shapely.make_valid(geoms[i])
                mps = [q for q in getattr(mv, "geoms", [mv]) if isinstance(q, Polygon) and not q.is_empty]
                geoms[i] = mps[0] if len(mps) == 1 else (MultiPolygon(mps) if len(mps) > 1 else Polygon())
            break

    # Phase 2: Ensure global zero-overlap / zero-gap topological coverage validity
    for _ in range(6):
        if shapely.coverage_is_valid(geoms):
            break
        inv = shapely.coverage_invalid_edges(geoms)
        bad = {i for i, e in enumerate(inv) if not e.is_empty}
        if not bad or not _downgrade_regions(bad):
            break

    if not shapely.coverage_is_valid(geoms):
        raise RuntimeError("Smoothed coverage failed validity check even after fallback!")

    stats = {
        "chains": len(raw_chains),
        "smooth": chain_modes.count("smooth"),
        "mild": chain_modes.count("mild"),
        "rdp": chain_modes.count("rdp"),
        "raw": chain_modes.count("raw"),
    }
    return geoms, stats
