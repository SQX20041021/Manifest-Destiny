#!/usr/bin/env python3
"""Upgrade assets/world_rivers.bin with continuous source-to-mouth widening, smooth confluence ramps & delta hierarchy.

Key hydrological rules:
1. Every river widens continuously along 100% of its course from source (`0.0055u`) to mouth (`0.04..0.18u`),
   using a long 14u headwater taper + convex drainage curve + 5.5u estuary funnel so width variation is
   immediately obvious within any single camera viewport.
2. At confluences (e.g. Mohawk + Upper Hudson at Albany -> Lower Hudson), the trunk river starts at
   `1.12 * max(tributary_end_hw)` at the junction (zero abrupt step!) and swells smoothly over the next
   6.0u downstream to its full combined drainage width.
3. At delta bifurcations (where >=2 polylines start near the end/interior of an upstream trunk, e.g.
   Nile Delta at Cairo), flow divides across all outgoing branches at every split level so delta branches
   visibly step down from mainstem (`0.145u`) -> primary branches (`0.082u`) -> secondary (`0.052u`) ->
   outer distributaries (`0.024..0.036u`).
"""

from __future__ import annotations

import math
from pathlib import Path
import struct
import cv2
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None
PROJECT_ROOT = Path(__file__).resolve().parent.parent
RIVERS_BIN = PROJECT_ROOT / "assets" / "world_rivers.bin"
WATER_TEX = PROJECT_ROOT / "assets" / "world_water.png"
BASE_W = 1600.0
BASE_H = 706.25
BASE_Y = 147.0


def chaikin_subdivide_poly(arr: np.ndarray, max_seg_u: float = 0.24, passes: int = 2) -> np.ndarray:
    """Apply endpoint-preserving Chaikin corner-cutting so river curves stay silky-smooth at 110x zoom."""
    cur = arr
    for _ in range(passes):
        n = len(cur)
        if n < 3 or n >= 8000:
            break
        diffs = np.hypot(np.diff(cur[:, 0]), np.diff(cur[:, 1]))
        if float(diffs.max()) <= max_seg_u:
            break
        out = [cur[0]]
        for idx in range(n - 1):
            a = cur[idx]
            b = cur[idx + 1]
            if float(diffs[idx]) > 0.12:
                out.append(0.75 * a + 0.25 * b)
                out.append(0.25 * a + 0.75 * b)
            elif idx > 0:
                out.append(a)
        out.append(cur[-1])
        stacked = np.vstack(out).astype(arr.dtype)
        # Filter near-duplicate interior vertices (< 0.035u) to guarantee crisp tangent frames
        if len(stacked) > 3:
            keep = [0]
            for idx in range(1, len(stacked) - 1):
                lx = float(stacked[keep[-1], 0])
                ly = float(stacked[keep[-1], 1])
                if math.hypot(float(stacked[idx, 0]) - lx, float(stacked[idx, 1]) - ly) >= 0.035:
                    keep.append(idx)
            keep.append(len(stacked) - 1)
            stacked = stacked[keep]
        cur = stacked
    return cur


def q_to_base_hw(q: float) -> float:
    """Map cumulative drainage flow Q (in world units) to target half-width hw without flat saturation."""
    if q <= 0.0:
        return 0.0062
    if q <= 34.0:
        # Convex power 1.15 gives crisp hierarchy across creek -> tributary -> regional river -> trunk
        return 0.0062 + 0.118 * ((q / 34.0) ** 1.15)
    extra = min(1.35, ((q - 34.0) / 140.0) ** 0.56)
    return 0.1242 + 0.048 * extra


def main() -> int:
    data = RIVERS_BIN.read_bytes()
    assert data[:4] == b"MDR1", "Invalid world_rivers.bin header"
    n_polys = struct.unpack("<I", data[4:8])[0]
    off = 8
    polys: list[np.ndarray] = []
    for _ in range(n_polys):
        nv = struct.unpack("<H", data[off : off + 2])[0]
        off += 2
        arr = np.frombuffer(data[off : off + nv * 24], dtype="<f4").reshape(nv, 6).copy()
        off += nv * 24
        polys.append(arr)

    # 1. Orient every polyline upstream -> downstream & subdivide sharp polyline bends via endpoint-preserving Chaikin spline
    for i, p in enumerate(polys):
        if p[0, 3] < p[-1, 3] - 0.05:
            polys[i] = p[::-1].copy()
        polys[i] = chaikin_subdivide_poly(polys[i], max_seg_u=0.24, passes=2)

    seg_lens: list[np.ndarray] = []
    poly_len = np.zeros(n_polys, dtype=np.float64)
    for i, p in enumerate(polys):
        diffs = np.hypot(np.diff(p[:, 0]), np.diff(p[:, 1]))
        seg_lens.append(diffs)
        poly_len[i] = float(diffs.sum())

    # 2. Strict topological order from highest upstream to sea mouths
    order = sorted(
        range(n_polys),
        key=lambda idx: (-float(polys[idx][-1, 3]), -float(polys[idx][0, 3]), idx),
    )
    rank_of = {idx: r for r, idx in enumerate(order)}

    start_pts = np.array([p[0, :2] for p in polys], dtype=np.float64)
    end_pts = np.array([p[-1, :2] for p in polys], dtype=np.float64)

    # 3. Detect all candidate connections between polylines:
    #    First check how many downstream polylines j start near end_pts[i].
    #    If >= 2 polylines start near end_pts[i] (like Nile Delta at Cairo!), that's a BIFURCATION SPLIT!
    downstream_of: list[tuple[int, int] | None] = [None] * n_polys
    in_tribs_at_vert: list[dict[int, list[int]]] = [dict() for _ in range(n_polys)]
    upstream_split: list[tuple[int, int] | None] = [None] * n_polys
    split_children: dict[tuple[int, int], list[int]] = {}

    for i in order:
        ex, ey = end_pts[i]
        # Find all strictly downstream polylines j whose START vertex (k == 0) is within 0.75u of end_pts[i]
        start_matches: list[int] = []
        for j in range(n_polys):
            if rank_of[j] <= rank_of[i]:
                continue
            d0 = math.hypot(float(start_pts[j, 0] - ex), float(start_pts[j, 1] - ey))
            if d0 < 0.75:
                start_matches.append(j)

        if len(start_matches) >= 2:
            # Delta bifurcation at the end of trunk i!
            nv_i = len(polys[i])
            for j in start_matches:
                upstream_split[j] = (i, nv_i - 1)
                split_children.setdefault((i, nv_i - 1), []).append(j)
                polys[j][0, 0] = polys[i][-1, 0]
                polys[j][0, 1] = polys[i][-1, 1]
                if len(polys[j]) >= 3:
                    polys[j][1, :2] = 0.65 * polys[j][1, :2] + 0.175 * (polys[j][0, :2] + polys[j][2, :2])
            continue

        # Normal single downstream target (confluence or continuation)
        best_j = -1
        best_k = -1
        best_d = 0.85
        for j in range(n_polys):
            if rank_of[j] <= rank_of[i]:
                continue
            q = polys[j]
            if ex < q[:, 0].min() - 1.0 or ex > q[:, 0].max() + 1.0 or ey < q[:, 1].min() - 1.0 or ey > q[:, 1].max() + 1.0:
                continue
            dists = np.hypot(q[:, 0] - ex, q[:, 1] - ey)
            k = int(np.argmin(dists))
            d = float(dists[k])
            if k == len(q) - 1 and d < 0.35:
                continue
            if d < best_d:
                best_d = d
                best_j = j
                best_k = k
        if best_j >= 0:
            downstream_of[i] = (best_j, best_k)
            in_tribs_at_vert[best_j].setdefault(best_k, []).append(i)
            polys[i][-1, 0] = polys[best_j][best_k, 0]
            polys[i][-1, 1] = polys[best_j][best_k, 1]
            if len(polys[i]) >= 3 and best_d > 0.10:
                polys[i][-2, :2] = 0.65 * polys[i][-2, :2] + 0.175 * (polys[i][-3, :2] + polys[i][-1, :2])

    # 4. Also detect interior delta splits (where start of i touches an interior vertex k > 0 of upstream j)
    for i in order:
        if upstream_split[i] is not None or (0 in in_tribs_at_vert[i]):
            continue
        sx, sy = start_pts[i]
        best_j = -1
        best_k = -1
        best_d = 0.75
        for j in range(n_polys):
            if rank_of[j] >= rank_of[i]:
                continue
            q = polys[j]
            if sx < q[:, 0].min() - 1.0 or sx > q[:, 0].max() + 1.0 or sy < q[:, 1].min() - 1.0 or sy > q[:, 1].max() + 1.0:
                continue
            dists = np.hypot(q[:, 0] - sx, q[:, 1] - sy)
            k = int(np.argmin(dists))
            d = float(dists[k])
            if d < best_d and k > 0:
                best_d = d
                best_j = j
                best_k = k
        if best_j >= 0:
            upstream_split[i] = (best_j, best_k)
            split_children.setdefault((best_j, best_k), []).append(i)
            polys[i][0, 0] = polys[best_j][best_k, 0]
            polys[i][0, 1] = polys[best_j][best_k, 1]
            if len(polys[i]) >= 3 and best_d > 0.10:
                polys[i][1, :2] = 0.65 * polys[i][1, :2] + 0.175 * (polys[i][0, :2] + polys[i][2, :2])

    # Extend true coastal river mouths slightly past beaches (+0.20u, +0.42u) so estuaries never stop on dry sand
    wd_max_img: np.ndarray | None = None
    if WATER_TEX.exists():
        with Image.open(WATER_TEX) as im_w:
            wd_arr = np.asarray(im_w.convert("RGBA"), dtype=np.float32) / 255.0
            wd_max_img = np.maximum(wd_arr[:, :, 0], wd_arr[:, :, 1])

    for i in order:
        p = polys[i]
        nv = len(p)
        is_true_mouth = (downstream_of[i] is None) and ((i, nv - 1) not in split_children)
        if not is_true_mouth or nv < 3 or nv >= 15980 or wd_max_img is None:
            continue
        wh, ww = wd_max_img.shape
        # First check if a coastal mouth ALREADY entered open sea/lake cleanly and then poked onto an offshore islet (e.g. Chongming!)
        # Never truncate before the last confluence/bifurcation vertex index referencing this polyline!
        min_keep_k = max(
            [max(1, nv // 3)]
            + [kk + 1 for kk in in_tribs_at_vert[i].keys()]
            + [kk + 1 for (pi_s, kk) in split_children.keys() if pi_s == i]
        )
        consec_w = 0
        trunc_idx = -1
        for k in range(min_keep_k, nv):
            px_k = int(round((float(p[k, 0]) / BASE_W) * ww)) % ww
            py_k = max(0, min(wh - 1, int(round(((float(p[k, 1]) - BASE_Y) / BASE_H) * wh))))
            if float(wd_max_img[py_k, px_k]) >= 0.88:
                consec_w += 1
                if consec_w >= 3 and k < nv - 2:
                    trunc_idx = k + 1
                    break
            else:
                consec_w = 0
        if trunc_idx > min_keep_k:
            polys[i] = p[:trunc_idx].copy()
            p = polys[i]
            nv = len(p)
        ex = float(p[-1, 0])
        ey = float(p[-1, 1])
        px_i = int(round((ex / BASE_W) * ww)) % ww
        py_i = max(0, min(wh - 1, int(round(((ey - BASE_Y) / BASE_H) * wh))))
        k_back = min(5, nv)
        dx = ex - float(p[-k_back, 0])
        dz = ey - float(p[-k_back, 1])
        dlen = math.hypot(dx, dz)
        if dlen < 1e-4:
            continue
        tx = dx / dlen
        tz = dz / dlen
        # Even if the raw endpoint barely touches shoreline water, ensure major coastal mouths extend ~0.9u cleanly
        # into open bay water (wd.g >= 0.90) so river water NEVER gets cut off before the bay!
        if float(wd_max_img[py_i, px_i]) >= 0.82:
            # Check whether we're already >= 0.75u deep into open water along outflow direction
            ocean_here = float(wd_arr[py_i, px_i, 1])
            if ocean_here >= 0.65:
                # Look back vertices to see how many are already in open sea
                sea_tail = 0
                for bk in range(1, min(6, nv) + 1):
                    bx_k = int(round((float(p[-bk, 0]) / BASE_W) * ww)) % ww
                    by_k = max(0, min(wh - 1, int(round(((float(p[-bk, 1]) - BASE_Y) / BASE_H) * wh))))
                    if float(wd_arr[by_k, bx_k, 1]) >= 0.86:
                        sea_tail += 1
                    else:
                        break
                if sea_tail < 4:
                    ext_extra = []
                    for step_e in range(1, 5 - sea_tail + 2):
                        dist_e = step_e * 0.22
                        nx = max(0.05, min(BASE_W - 0.05, ex + tx * dist_e))
                        nz = max(BASE_Y + 0.5, min(BASE_Y + BASE_H - 0.5, ey + tz * dist_e))
                        row = p[-1].copy()
                        row[0] = nx
                        row[1] = nz
                        ext_extra.append(row)
                    polys[i] = np.vstack([p, np.asarray(ext_extra, dtype=p.dtype)])
            continue
        # Probe ahead up to 3.6u across a narrow fan (-36..+36 deg) to steer coastal mouths cleanly into true open ocean/lakes!
        best_dir = None
        best_steps = 999
        for ang_deg in (0.0, -18.0, 18.0, -36.0, 36.0):
            ang = math.radians(ang_deg)
            ca, sa = math.cos(ang), math.sin(ang)
            rx = tx * ca - tz * sa
            rz = tx * sa + tz * ca
            consec = 0
            for step_idx in range(1, 17):
                dist_u = step_idx * 0.22
                px_p = int(round((max(0.05, min(BASE_W - 0.05, ex + rx * dist_u)) / BASE_W) * ww)) % ww
                py_p = max(0, min(wh - 1, int(round(((max(BASE_Y + 0.5, min(BASE_Y + BASE_H - 0.5, ey + rz * dist_u)) - BASE_Y) / BASE_H) * wh))))
                if float(wd_max_img[py_p, px_p]) >= 0.86:
                    consec += 1
                    if consec >= 3:
                        if step_idx < best_steps:
                            best_steps = step_idx
                            best_dir = (rx, rz)
                        break
                else:
                    consec = 0
        if best_dir is None:
            continue
        rx, rz = best_dir
        ext_rows = []
        for step_idx in range(1, best_steps + 4):
            dist_u = step_idx * 0.22
            nx = max(0.05, min(BASE_W - 0.05, ex + rx * dist_u))
            nz = max(BASE_Y + 0.5, min(BASE_Y + BASE_H - 0.5, ey + rz * dist_u))
            row = p[-1].copy()
            row[0] = nx
            row[1] = nz
            ext_rows.append(row)
        polys[i] = np.vstack([p, np.asarray(ext_rows, dtype=p.dtype)])

    # Recompute exact arc lengths after junction snaps and estuary mouth extensions
    for i, p in enumerate(polys):
        diffs = np.hypot(np.diff(p[:, 0]), np.diff(p[:, 1]))
        seg_lens[i] = diffs
        poly_len[i] = float(diffs.sum())

    # 5. Reverse topological pass for continuous distance-to-mouth D_mouth(v)
    true_dm: list[np.ndarray] = [np.zeros(len(p), dtype=np.float64) for p in polys]
    for i in reversed(order):
        p = polys[i]
        nv = len(p)
        dm_arr = np.zeros(nv, dtype=np.float64)
        if downstream_of[i] is not None:
            dj, dk = downstream_of[i]
            dm_arr[-1] = true_dm[dj][dk]
        elif (i, nv - 1) in split_children:
            ch_list = split_children[(i, nv - 1)]
            dm_arr[-1] = max(float(true_dm[c][0]) for c in ch_list)
        else:
            dm_arr[-1] = 0.0
        for k in range(nv - 2, -1, -1):
            dm_arr[k] = dm_arr[k + 1] + float(seg_lens[i][k])
        true_dm[i] = dm_arr

    # 6. Forward topological pass for effective drainage flow Q(v), source distance D_src(v), and delta depth
    flow_q: list[np.ndarray] = [np.zeros(len(p), dtype=np.float64) for p in polys]
    src_dist: list[np.ndarray] = [np.zeros(len(p), dtype=np.float64) for p in polys]
    delta_depth: list[int] = [0] * n_polys

    for i in order:
        p = polys[i]
        nv = len(p)
        q_arr = np.zeros(nv, dtype=np.float64)
        sd_arr = np.zeros(nv, dtype=np.float64)

        if upstream_split[i] is not None:
            pj, pk = upstream_split[i]
            delta_depth[i] = delta_depth[pj] + 1
            parent_eff_q = min(float(flow_q[pj][pk]), 46.0)
            siblings = split_children.get((pj, pk), [i])
            sib_sorted = sorted(siblings, key=lambda s_idx: (-float(true_dm[s_idx][0]), -float(poly_len[s_idx])))
            my_rank = sib_sorted.index(i) if i in sib_sorted else 0
            parent_continues = pk < len(polys[pj]) - 1
            if parent_continues:
                share = 0.56 if my_rank == 0 else (0.42 if my_rank == 1 else 0.30)
            else:
                share = 0.68 if my_rank == 0 else (0.52 if my_rank == 1 else 0.36)
            q_arr[0] = max(3.2, parent_eff_q * share)
            sd_arr[0] = src_dist[pj][pk]

        for k in range(nv):
            if k > 0:
                ds = float(seg_lens[i][k - 1])
                # Delta distributaries don't gain significant new mountain catchment Q in the flat delta
                inflow_scale = 0.18 if delta_depth[i] > 0 else 1.0
                q_arr[k] = q_arr[k - 1] + ds * inflow_scale
                sd_arr[k] = sd_arr[k - 1] + ds
            for t_idx in in_tribs_at_vert[i].get(k, []):
                if upstream_split[t_idx] is not None and delta_depth[t_idx] > 0:
                    # Rejoining delta loop: don't double-count full mainstem Q
                    q_arr[k] = max(q_arr[k], flow_q[t_idx][-1] * 1.12)
                else:
                    q_arr[k] += flow_q[t_idx][-1]
                sd_arr[k] = max(sd_arr[k], src_dist[t_idx][-1])
                delta_depth[i] = max(delta_depth[i], delta_depth[t_idx])
            if k > 0 and k < nv - 1 and (i, k) in split_children:
                q_arr[k] *= 0.80

        flow_q[i] = q_arr
        src_dist[i] = sd_arr

    # 7. Compute smooth physical half-width `hw` for every polyline
    for i in order:
        p = polys[i]
        nv = len(p)
        q_raw = flow_q[i].copy()
        sd = src_dist[i]
        dm = true_dm[i]

        # Smooth mid-polyline confluence jumps over a ~3.0u downstream ramp
        q_sm = q_raw.copy()
        for _ in range(6):
            nxt = q_sm.copy()
            for k in range(1, nv - 1):
                nxt[k] = 0.25 * q_sm[k - 1] + 0.50 * q_sm[k] + 0.25 * q_sm[k + 1]
            nxt[0] = q_sm[0]
            nxt[-1] = q_sm[-1]
            q_sm = nxt

        is_true_mouth = (downstream_of[i] is None) and ((i, nv - 1) not in split_children)
        is_delta = delta_depth[i] > 0

        # Check if this polyline starts at a confluence of >=1 incoming tributaries:
        # If so, ramp smoothly from `1.12 * max_trib_hw` at vertex 0 over the first 6.5u of arc length
        # so the trunk river visibly and continuously widens downstream from the confluence!
        start_tribs = in_tribs_at_vert[i].get(0, [])
        conf_start_hw = -1.0
        if start_tribs and not is_delta:
            max_thw = max(float(polys[t][-1, 2]) for t in start_tribs)
            conf_start_hw = max_thw * 1.12
        elif is_delta and upstream_split[i] is not None:
            pj, pk = upstream_split[i]
            parent_hw_here = float(polys[pj][pk, 2])
            siblings = split_children.get((pj, pk), [i])
            sib_sorted = sorted(siblings, key=lambda s_idx: (-float(true_dm[s_idx][0]), -float(poly_len[s_idx])))
            my_rank = sib_sorted.index(i) if i in sib_sorted else 0
            conf_start_hw = parent_hw_here * (0.76 if my_rank == 0 else (0.58 if my_rank == 1 else 0.42))

        # Check if this polyline reaches or feeds an ocean estuary (dmk < 7.5u at mouth or coastal delta branch!)
        is_coastal_estuary = (float(dm[-1]) < 7.5) and (
            is_true_mouth or ((i, nv - 1) in split_children) or is_delta
        )

        # Deterministic per-river phase for natural low-frequency width breathing (breaks uniform spline look!)
        p_seed = (float(p[0, 0]) * 0.37 + float(p[0, 1]) * 0.71 + float(i) * 1.13) % (2.0 * math.pi)
        p_seed2 = (float(p[-1, 0]) * 0.53 - float(p[-1, 1]) * 0.29 + float(i) * 2.31) % (2.0 * math.pi)

        arc_s = 0.0
        for k in range(nv):
            if k > 0:
                arc_s += float(seg_lens[i][k - 1])
            qk = float(q_sm[k])
            sdk = float(sd[k])
            dmk = float(dm[k])

            base_hw = q_to_base_hw(qk)
            # Long 13.5u headwater taper so single rivers visibly widen along their entire course!
            spring_taper = (0.88 + 0.12 * min(1.0, sdk / 6.0)) if is_delta else (0.40 + 0.60 * min(1.0, sdk / 13.5))

            # Low-frequency organic meander width swelling & pinching (+/-18..24%), damped right at junctions
            end_env = min(1.0, arc_s / 1.4) * min(1.0, max(0.0, float(poly_len[i]) - arc_s) / 1.4)
            w_mod_raw = (
                0.15 * math.sin(arc_s * 0.62 + p_seed)
                + 0.09 * math.sin(arc_s * 1.48 + p_seed2)
                + 0.05 * math.cos((float(p[k, 0]) + float(p[k, 1])) * 0.85 + p_seed)
            )
            organic_wave = 1.0 + w_mod_raw * (0.35 + 0.65 * end_env)

            # Natural 1.5x-2.5x downstream estuary funnel approaching coastal sea mouths (including coastal delta splits!)
            estuary_flare = 1.0
            if is_coastal_estuary and dmk < 7.5:
                mouth_prox = 1.0 - (dmk / 7.5)
                mouth_smooth = mouth_prox * mouth_prox * (3.0 - 2.0 * mouth_prox)
                river_mag = min(1.0, qk / 24.0)
                if is_delta:
                    # Coastal estuary/delta mouths still widen naturally into the sea (1.35x-1.95x)
                    flare_amp = 0.38 + 0.65 * river_mag
                else:
                    # Major single-channel & pre-split coastal rivers flare 1.55x-2.45x toward sea mouth!
                    flare_amp = 0.55 + 0.92 * river_mag
                estuary_flare = 1.0 + flare_amp * (mouth_smooth ** 1.15)

            hw = base_hw * spring_taper * organic_wave * estuary_flare
            if conf_start_hw > 0.0 and arc_s < 7.5:
                ramp_t = arc_s / 7.5
                ramp_t = ramp_t * ramp_t * (3.0 - 2.0 * ramp_t)
                hw = conf_start_hw * (1.0 - ramp_t) + hw * ramp_t

            hw = float(np.clip(hw, 0.0062, 0.34))
            p[k, 2] = hw
            p[k, 3] = float(dmk)
            p[k, 4] = float(min(1.0, sdk / 2.0))
            p[k, 5] = float(min(1.0, dmk / 2.4)) if is_true_mouth else 1.0

        # Gentle 3-pass smoothing on hw preserves natural meander swells & pinches while preventing jagged steps
        if nv >= 3:
            hw_arr = p[:, 2].copy()
            for _ in range(3):
                nxt_hw = hw_arr.copy()
                nxt_hw[1:-1] = 0.25 * hw_arr[:-2] + 0.50 * hw_arr[1:-1] + 0.25 * hw_arr[2:]
                hw_arr = nxt_hw
            p[:, 2] = hw_arr

    # 8. Ensure side tributary end width never exceeds 82% of the receiving trunk width at the confluence
    for i in order:
        if downstream_of[i] is not None:
            dj, dk = downstream_of[i]
            trunk_hw = float(polys[dj][dk, 2])
            tribs_here = in_tribs_at_vert[dj].get(dk, [])
            is_mainstem = (dk == 0) and (len(tribs_here) == 1 or i == max(tribs_here, key=lambda t: float(flow_q[t][-1])))
            cap_ratio = 0.96 if is_mainstem else 0.80
            if polys[i][-1, 2] > trunk_hw * cap_ratio:
                target_end = trunk_hw * cap_ratio
                scale = target_end / max(float(polys[i][-1, 2]), 1e-4)
                nv = len(polys[i])
                taper_n = min(6, nv)
                for m in range(taper_n):
                    idx = nv - 1 - m
                    t_m = float(m) / float(max(1, taper_n))
                    polys[i][idx, 2] *= scale + (1.0 - scale) * t_m

    # Pack into MDR1 binary
    buf = bytearray()
    buf.extend(b"MDR1")
    buf.extend(struct.pack("<I", n_polys))
    for p in polys:
        nv = len(p)
        buf.extend(struct.pack("<H", nv))
        buf.extend(p.astype("<f4").tobytes())
    RIVERS_BIN.write_bytes(bytes(buf))

    # Re-bake 2x-supersampled width-normalized Euclidean River SDF into world_water.png channel A!
    # Encodes a silky 4-layer alluvial gradient for map_3d_terrain.gdshader (R=lake, G=ocean, B=wetland preserved 100%):
    #   0.86 .. 1.00 : Submerged river channel floor (gently carved alluvial bowl)
    #   0.66 .. 0.86 : Waterline dark glossy wet-mud band
    #   0.32 .. 0.66 : Wide pale greyish-yellow dry sandbar & mudflat
    #   0.10 .. 0.32 : Outer noisy alluvial transition dissolving into meadow grass
    if WATER_TEX.exists():
        with Image.open(WATER_TEX) as im_w:
            w_rgba = np.asarray(im_w.convert("RGBA")).copy()
        wh, ww = w_rgba.shape[:2]
        # 2x supersampled rasterization (8192x3616, ~0.195u/px) for smooth sub-texel SDF without staircase artifacts
        sh, sw = wh * 2, ww * 2
        sx2 = float(sw) / BASE_W
        sy2 = float(sh) / BASE_H
        chan_bin = np.zeros((sh, sw), dtype=np.uint8)
        hw_img = np.zeros((sh, sw), dtype=np.float32)

        for p in polys:
            nv = len(p)
            if nv < 2:
                continue
            for k in range(nv - 1):
                ax = float(p[k, 0]) * sx2
                ay = (float(p[k, 1]) - BASE_Y) * sy2
                bx = float(p[k + 1, 0]) * sx2
                by = (float(p[k + 1, 1]) - BASE_Y) * sy2
                if abs(ax - bx) > sw * 0.5:
                    continue
                hw_k = max(float(p[k, 2]), float(p[k + 1, 2]))
                pt0 = (int(round(ax)) % sw, max(0, min(sh - 1, int(round(ay)))))
                pt1 = (int(round(bx)) % sw, max(0, min(sh - 1, int(round(by)))))
                # Channel core mask strictly reflects actual river water width
                core_th = max(1, int(round(hw_k * sx2 * 2.0)))
                cv2.line(chan_bin, pt0, pt1, 255, thickness=core_th, lineType=cv2.LINE_8)
                # Paint local river scale (hw_k) into a slightly wider collar so bank SDF knows river size!
                hw_th = max(2, int(round(hw_k * sx2 * 2.6 + 2.0)))
                cv2.line(hw_img, pt0, pt1, float(hw_k), thickness=hw_th, lineType=cv2.LINE_8)

        # Compute exact Euclidean distance outside river water edge (in world units, 1px = BASE_W / sw ~ 0.195u)
        px_to_u = BASE_W / float(sw)
        dist_out_u = cv2.distanceTransform(255 - chan_bin, cv2.DIST_L2, 5) * px_to_u
        dist_in_u = cv2.distanceTransform(chan_bin, cv2.DIST_L2, 5) * px_to_u

        # Propagate nearby river half-width outward strictly along immediate bank zone (~8px at 2x = ~1.5u)
        k_dil = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
        hw_near = cv2.dilate(hw_img, k_dil, iterations=2)
        hw_near = cv2.GaussianBlur(hw_near, (0, 0), sigmaX=1.4, sigmaY=1.4)

        # Tightly bounded riverbank SDF (reduced 65-72% from initial P0 so northern plains & peninsulas stay lush green/rocky!)
        #   tiny creek (hw=0.01) -> suppressed (renders purely as subtle narrow wet ditch on spline)
        #   medium river (hw=0.08) -> wet ~0.09u, dry sand ~0.22u, verge ~0.34u
        #   major trunk/estuary (hw=0.25-0.34) -> wet ~0.16u, dry sand ~0.44u, verge ~0.64u (hard-capped!)
        size_f = np.clip((hw_near - 0.014) / 0.14, 0.0, 1.0)
        wet_reach_u = np.minimum(0.065 + hw_near * 0.24 + size_f * 0.035, 0.17)
        sand_reach_u = wet_reach_u + np.minimum(0.095 + hw_near * 0.44 + size_f * 0.06, 0.30)
        verge_reach_u = sand_reach_u + np.minimum(0.095 + hw_near * 0.24, 0.20)

        sdf = np.zeros((sh, sw), dtype=np.float32)
        in_chan = chan_bin > 0
        # Inside water channel: 0.86 at waterline -> 1.00 along center spine (strongly suppressed for thin creeks < 0.048u!)
        in_core = np.clip(0.86 + np.clip(dist_in_u / np.maximum(hw_near * 0.75, 0.08), 0.0, 1.0) * 0.14, 0.86, 1.0)
        creek_cap = 0.34 + 0.66 * np.clip((hw_near - 0.024) / 0.055, 0.0, 1.0)
        sdf[in_chan] = in_core[in_chan] * creek_cap[in_chan]

        # Outside water edge: tight 3-band piecewise SDF (wet mud 0.86->0.68, dry sandbar 0.68->0.38, alluvial verge 0.38->0.0)
        out_m = (~in_chan) & (dist_out_u < verge_reach_u)
        d_m = dist_out_u[out_m]
        wr_m = wet_reach_u[out_m]
        sr_m = sand_reach_u[out_m]
        vr_m = verge_reach_u[out_m]
        cc_m = creek_cap[out_m]

        t_wet = np.clip(d_m / np.maximum(wr_m, 1e-4), 0.0, 1.0)
        t_sand = np.clip((d_m - wr_m) / np.maximum(sr_m - wr_m, 1e-4), 0.0, 1.0)
        t_verge = np.clip((d_m - sr_m) / np.maximum(vr_m - sr_m, 1e-4), 0.0, 1.0)

        val_out = np.where(
            d_m <= wr_m,
            0.86 - 0.18 * t_wet,
            np.where(
                d_m <= sr_m,
                0.68 - 0.30 * t_sand,
                0.38 * (1.0 - t_verge),
            ),
        )
        # Keep tiny creeks (like Lake Taihu's west & SW brooks) completely free of wide pale dry-sand halos!
        bank_creek_damp = np.clip((cc_m - 0.34) / 0.66, 0.0, 1.0)
        sdf[out_m] = val_out * (0.18 + 0.82 * bank_creek_damp)

        # Downsample cleanly to 4096x1808 with crisp anti-alias smoothing (ZERO wide blur bleed!)
        sdf_4k = cv2.resize(sdf, (ww, wh), interpolation=cv2.INTER_AREA)
        sdf_4k = cv2.GaussianBlur(sdf_4k, (0, 0), sigmaX=0.45, sigmaY=0.45)
        # Suppress bank SDF slightly over lake interiors (R channel) so river banks never bleach inland lakeshores!
        lake_mask_4k = w_rgba[:, :, 0].astype(np.float32) / 255.0
        sdf_4k *= (1.0 - np.clip((lake_mask_4k - 0.08) / 0.45, 0.0, 1.0) * 0.72)
        existing_a = w_rgba[:, :, 3].astype(np.float32) / 255.0
        # Preserve only subtle arid floodplain fertility (<0.12) — NEVER override tight river bank SDF!
        floodplain = np.minimum(existing_a * 0.25, 0.12)
        combined_a = np.clip(np.maximum(floodplain, sdf_4k), 0.0, 1.0)
        w_rgba[:, :, 3] = np.round(combined_a * 255.0).astype(np.uint8)
        Image.fromarray(w_rgba, mode="RGBA").save(WATER_TEX, optimize=True)
        print(f"[rivers] Baked 2x-supersampled 4-layer river SDF into {WATER_TEX.name} (maxA={w_rgba[:, :, 3].max()})")

    a_hw = np.array([float(v) for p in polys for v in p[:, 2]])
    pcts = np.percentile(a_hw, [0, 10, 25, 50, 75, 90, 95, 99, 100])
    print(f"[rivers] Upgraded {RIVERS_BIN.name}: {n_polys} polylines, {len(a_hw)} vertices")
    print("  hw percentiles [0,10,25,50,75,90,95,99,100]:", [round(float(x), 4) for x in pcts])
    for pi, label in (
        (402, "Mohawk"),
        (394, "Upper Hudson"),
        (405, "Lower Hudson"),
        (422, "Delaware"),
        (382, "Connecticut"),
        (406, "Susquehanna"),
        (588, "Nile Mainstem"),
        (555, "Nile Damietta"),
        (567, "Nile Rosetta"),
        (543, "Nile Mid Br"),
        (542, "Nile Minor"),
    ):
        p = polys[pi]
        nv = len(p)
        sample_hw = [round(float(x), 4) for x in p[:: max(1, nv // 8), 2]]
        if sample_hw[-1] != round(float(p[-1, 2]), 4):
            sample_hw.append(round(float(p[-1, 2]), 4))
        print(f"  poly#{pi:3d} ({label:13s}): d_depth={delta_depth[pi]} Q={flow_q[pi][0]:.1f}->{flow_q[pi][-1]:.1f}u | hw={sample_hw}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
