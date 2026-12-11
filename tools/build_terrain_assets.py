"""Compile high-resolution derived relief, biome weight maps, rivers/water masks, and PBR atlases.

Reads geographic source inputs via ``world_spec.locate_game_root()`` to build:
- ``assets/world_dem.png`` (4096x1808 RGBA: 16-bit packed elevation RG, shore bathymetry B, ridge mask A)
- ``assets/world_biomes_a.png`` (4096x1808 RGBA: plains, forest, jungle, hills blend weights)
- ``assets/world_biomes_b.png`` (4096x1808 RGBA: mountain, snow, desert, tundra blend weights)
- ``assets/world_water.png`` (4096x1808 RGBA: lake R, ocean G, wetland B, river valley A)
- ``assets/world_rivers.bin`` (packed vector river ribbons: x, z, half_w, flow_dist, src_t, mouth_t)
- ``assets/terrain/terrain_albedo.png`` (2048x1024 RGB 4x2 tileable PBR albedo)
- ``assets/terrain/terrain_normal.png`` (2048x1024 RGB 4x2 tileable tangent normal)
"""

from __future__ import annotations

from collections import deque
import math
from pathlib import Path
import struct

import cv2
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None

from world_spec import locate_game_root

PROJECT_ROOT = Path(__file__).resolve().parent.parent

OUT_W = 4096
OUT_H = 1808
SEA_LEVEL_RAW = 5020.0
MAX_RAW_PEAK = 53469.0

TILE_SIZE = 512
TILE_INNER = 448
TILE_PAD = 32  # 32 + 448 + 32 = 512; bilinear + 5 mips stay inside tile bounds cleanly


def _blur_wrap_x(arr: np.ndarray, sigma: float, pad_x: int = 32) -> np.ndarray:
    px = min(pad_x, arr.shape[1])
    padded = np.hstack([arr[:, -px:], arr, arr[:, :px]])
    blurred = cv2.GaussianBlur(padded, (0, 0), sigmaX=sigma, sigmaY=sigma)
    return blurred[:, px : px + arr.shape[1]]


def _load_province_terrain_lut(root: Path) -> tuple[np.ndarray, set[int]]:
    """Return dense lookup array indexed by 24-bit RGB (not feasible raw) -> sparse dict + categorized lists."""
    t_map: dict[int, str] = {}
    pt_path = root / "map_data" / "province_terrains.txt"
    with open(pt_path, "r", encoding="utf-8-sig") as f:
        for line in f:
            s = line.strip()
            if not s or s.startswith("#") or "=" not in s or not s.startswith("x"):
                continue
            k, v = s.split("=", 1)
            k = k.strip()[1:]
            if len(k) == 6:
                try:
                    rgb = int(k, 16)
                except ValueError:
                    continue
                t_map[rgb] = v.strip().strip('"').lower()
    return t_map, {"ocean", "lakes"}


def build_dem_and_biomes(root: Path) -> None:
    print("[terrain_assets] Loading heightmap and province terrains (4K isotropic bake)...")
    hm_path = root / "map_data" / "heightmap.png"
    prov_path = root / "map_data" / "provinces.png"
    t_map, water_names = _load_province_terrain_lut(root)

    # 1. Load heightmap (16384x7232 uint16) and downsample 4x4 -> 4096x1808 preserving razor-sharp ridges
    with Image.open(hm_path) as im_h:
        raw_h = np.asarray(im_h)
    src_h, src_w = raw_h.shape
    assert src_w == OUT_W * 4 and src_h == OUT_H * 4, f"Unexpected heightmap shape {raw_h.shape}"

    mean_raw = np.empty((OUT_H, OUT_W), dtype=np.float32)
    peak_raw = np.empty((OUT_H, OUT_W), dtype=np.float32)

    strip_rows = 256
    for y0 in range(0, OUT_H, strip_rows):
        y1 = min(OUT_H, y0 + strip_rows)
        sub = np.maximum(0.0, raw_h[y0 * 4 : y1 * 4, :].astype(np.float32) - SEA_LEVEL_RAW)
        blk = sub.reshape(y1 - y0, 4, OUT_W, 4).transpose(0, 2, 1, 3).reshape(y1 - y0, OUT_W, 16)
        mean_raw[y0:y1, :] = blk.mean(axis=2)
        # Top-3 of 16 samples (~85th percentile) preserves sharp mountain crests without single-pixel impulse noise
        part = np.partition(blk, 13, axis=2)
        peak_raw[y0:y1, :] = part[:, :, 13:].mean(axis=2)
    del raw_h

    # Blend mean & peak based on local ruggedness so lowlands stay silky and mountain crests stay razor-sharp
    diff_raw = np.maximum(0.0, peak_raw - mean_raw)
    ridge_blend = np.clip(diff_raw / 3500.0 + peak_raw / 40000.0, 0.0, 0.78)
    raw_blended = mean_raw * (1.0 - ridge_blend) + peak_raw * ridge_blend

    # Balanced non-linear transfer curve: keeps coastal plains low, lifts mountain ranges & plateaus cleanly,
    # and smoothly tapers extreme 35k-53k spikes instead of crushing the rest of the world flat.
    u = raw_blended / 19000.0
    num = 0.06 * u + 0.94 * np.power(u, 1.32)
    val = num / (1.0 + 0.56 * np.power(u, 1.18))
    u_max = (MAX_RAW_PEAK - SEA_LEVEL_RAW) / 19000.0
    max_val = (0.06 * u_max + 0.94 * (u_max ** 1.32)) / (1.0 + 0.56 * (u_max ** 1.18))
    dem_curved = np.clip(val / max_val, 0.0, 1.0)

    # 2. Load provinces.png (8192x3616 RGB) and rasterize land + 8 biome weights (2x2 -> 4096x1808)
    print("[terrain_assets] Rasterizing province biome map...")
    with Image.open(prov_path) as im_p:
        parr = np.asarray(im_p.convert("RGB"))
    p_h, p_w, _ = parr.shape
    assert p_w == OUT_W * 2 and p_h == OUT_H * 2, f"Unexpected provinces shape {parr.shape}"

    # Build vectorized color -> terrain code lookup over unique colors present in provinces.png
    rgb32 = (parr[:, :, 0].astype(np.int32) << 16) | (parr[:, :, 1].astype(np.int32) << 8) | parr[:, :, 2].astype(np.int32)
    del parr
    uniq_cols, inv = np.unique(rgb32, return_inverse=True)
    del rgb32

    # Biome weights: 0:plains, 1:forest, 2:jungle, 3:hills, 4:mountain, 5:snow, 6:desert, 7:tundra
    # plus 8:is_land (not ocean/lake), 9:is_lake, 10:is_ocean, 11:is_wetland
    lut = np.zeros((uniq_cols.size, 12), dtype=np.float32)
    for idx, col_int in enumerate(uniq_cols):
        tname = t_map.get(int(col_int), "plains")
        if tname == "ocean":
            lut[idx, 8] = 0.0
            lut[idx, 10] = 1.0
            continue
        if tname == "lakes":
            lut[idx, 8] = 0.0
            lut[idx, 9] = 1.0
            lut[idx, 0] = 0.65
            lut[idx, 1] = 0.35
            continue
        lut[idx, 8] = 1.0
        if tname == "plains":
            lut[idx, 0] = 1.0
        elif tname == "forest":
            lut[idx, 1] = 1.0
        elif tname == "jungle":
            lut[idx, 2] = 1.0
        elif tname == "hills":
            lut[idx, 3] = 1.0
        elif tname == "savanna":
            lut[idx, 0] = 0.45
            lut[idx, 3] = 0.35
            lut[idx, 6] = 0.20
        elif tname == "mountain":
            lut[idx, 4] = 1.0
        elif tname == "snow":
            lut[idx, 5] = 1.0
        elif tname == "desert":
            lut[idx, 6] = 1.0
        elif tname == "tundra":
            lut[idx, 7] = 1.0
        elif tname == "wetland":
            # Decouple lush temperate/boreal wetlands from cold Arctic tundra
            lut[idx, 0] = 0.45
            lut[idx, 1] = 0.55
            lut[idx, 11] = 1.0
        else:
            lut[idx, 0] = 1.0

    mapped = lut[inv].reshape(OUT_H, 2, OUT_W, 2, 12).mean(axis=(1, 3))
    del inv, uniq_cols

    lake_cov = np.clip(mapped[:, :, 9], 0.0, 1.0)
    ocean_cov = np.clip(mapped[:, :, 10], 0.0, 1.0)
    wetland_cov = np.clip(_blur_wrap_x(mapped[:, :, 11], 2.0, pad_x=16), 0.0, 1.0)
    non_ocean_bin = (ocean_cov < 0.65).astype(np.float32)

    # Organic highland massif pedestal: gently uplifts mountain-locked plateaus (Tibet, Altiplano, Pamir, Iran)
    # without rectangular boxes or flattening valleys, while keeping Tarim Desert & Po Valley low.
    mtn_massif = _blur_wrap_x(mapped[:, :, 4] + mapped[:, :, 5] + mapped[:, :, 7] * 0.7, 14.0, pad_x=64)
    desert_mask = _blur_wrap_x(mapped[:, :, 6], 6.0, pad_x=32)
    dem_wide = _blur_wrap_x(dem_curved * non_ocean_bin, 22.0, pad_x=80)
    shelf_gate = (
        np.clip((dem_wide - 0.09) / 0.16, 0.0, 1.0)
        * np.clip((mtn_massif - 0.20) / 0.55, 0.0, 1.0)
        * np.clip(1.0 - desert_mask * 0.88 * np.clip((0.18 - dem_curved) / 0.14, 0.0, 1.0), 0.12, 1.0)
    )
    pedestal = shelf_gate * np.clip(dem_wide * 1.15, 0.0, 0.22)
    dem_elev = np.clip(dem_curved * (1.0 - 0.25 * pedestal) + pedestal, 0.0, 1.0)

    # High-pass ridge accent + channel-A ridge crest map
    dem_smooth = _blur_wrap_x(dem_elev, 3.6, pad_x=24)
    ridge_hp = np.maximum(0.0, dem_elev - dem_smooth)
    dem_sharp = np.clip(dem_elev + ridge_hp * 0.42, 0.0, 1.0)

    # Local slope magnitude as auxiliary ridge/crag indicator
    gy, gx = np.gradient(dem_sharp)
    grad_mag = np.hypot(gx, gy)
    ridge_mask = np.clip(ridge_hp * 6.5 + grad_mag * 3.8 + np.maximum(0.0, dem_sharp - 0.34) * 0.58, 0.0, 1.0)

    # Smooth wide coastal bathymetry distance field from true ocean boundary (excluding inland lakes)
    shore_dist = non_ocean_bin.copy()
    for _ in range(4):
        shore_dist = _blur_wrap_x(shore_dist, 8.8, pad_x=48)

    # Flush-coastal attenuation applies strictly at ocean shorelines, preserving plateau lakes (Titicaca/Qinghai)
    inland_soft = np.clip((_blur_wrap_x(non_ocean_bin, 2.6, pad_x=20) - 0.12) / 0.72, 0.0, 1.0)
    dem_final = dem_sharp * inland_soft * non_ocean_bin

    # Flatten each connected lake basin smoothly to its own natural elevation (zero plateau craters)
    lake_mask_bin = (lake_cov > 0.20).astype(np.uint8)
    n_labels, labels = cv2.connectedComponents(lake_mask_bin, connectivity=8)
    if n_labels > 1:
        dem_base = dem_elev * inland_soft * non_ocean_bin
        lake_blend = np.clip((lake_cov - 0.06) / 0.44, 0.0, 1.0)
        flat_elev = dem_final.copy()
        for lid in range(1, n_labels):
            mask_l = labels == lid
            vals = dem_base[mask_l]
            if vals.size == 0:
                continue
            basin_y = float(np.percentile(vals, 25))
            flat_elev[mask_l] = basin_y
        # Smooth the flat basin slightly outward so shoreline vertices sit level with water surface
        for lid in range(1, n_labels):
            ys, xs = np.where(labels == lid)
            if ys.size == 0:
                continue
            y0 = max(0, int(ys.min()) - 4)
            y1 = min(OUT_H, int(ys.max()) + 5)
            x0 = max(0, int(xs.min()) - 4)
            x1 = min(OUT_W, int(xs.max()) + 5)
            basin_y = float(flat_elev[labels == lid][0])
            sub_b = np.clip(lake_cov[y0:y1, x0:x1] / 0.45, 0.0, 1.0)
            dem_final[y0:y1, x0:x1] = (
                dem_final[y0:y1, x0:x1] * (1.0 - sub_b) + basin_y * sub_b
            )
        _ = lake_blend

    # Sea zero clamp so oceans sit flush at y=0
    dem_final[non_ocean_bin < 0.1] = 0.0

    # Smooth biome weights slightly across province lines while preserving land weight normalization
    biomes = np.empty((OUT_H, OUT_W, 8), dtype=np.float32)
    for ch in range(8):
        biomes[:, :, ch] = _blur_wrap_x(mapped[:, :, ch], 3.2, pad_x=20)
    bsum = np.maximum(biomes.sum(axis=2, keepdims=True), 1e-4)
    biomes /= bsum

    # Zero crag ridge mask inside lakes and oceans so water mirrors stay calm
    water_calm = np.clip(1.0 - np.maximum(lake_cov * 1.4, ocean_cov), 0.0, 1.0)

    # Pack 16-bit DEM into RG + shore_dist B + ridge_mask A
    h16 = np.round(np.clip(dem_final, 0.0, 1.0) * 65535.0).astype(np.uint16)
    dem_rgba = np.empty((OUT_H, OUT_W, 4), dtype=np.uint8)
    dem_rgba[:, :, 0] = (h16 >> 8).astype(np.uint8)
    dem_rgba[:, :, 1] = (h16 & 0xFF).astype(np.uint8)
    dem_rgba[:, :, 2] = np.round(np.clip(shore_dist, 0.0, 1.0) * 255.0).astype(np.uint8)
    dem_rgba[:, :, 3] = np.round(np.clip(ridge_mask * non_ocean_bin * water_calm, 0.0, 1.0) * 255.0).astype(np.uint8)

    out_dem = PROJECT_ROOT / "assets" / "world_dem.png"
    out_ba = PROJECT_ROOT / "assets" / "world_biomes_a.png"
    out_bb = PROJECT_ROOT / "assets" / "world_biomes_b.png"
    out_dem.parent.mkdir(parents=True, exist_ok=True)

    Image.fromarray(dem_rgba, mode="RGBA").save(out_dem, optimize=True)
    ba_u8 = np.round(np.clip(biomes[:, :, 0:4], 0.0, 1.0) * 255.0).astype(np.uint8)
    bb_u8 = np.round(np.clip(biomes[:, :, 4:8], 0.0, 1.0) * 255.0).astype(np.uint8)
    Image.fromarray(ba_u8, mode="RGBA").save(out_ba, optimize=True)
    Image.fromarray(bb_u8, mode="RGBA").save(out_bb, optimize=True)
    print(f"[terrain_assets] Saved {out_dem.name}, {out_ba.name}, {out_bb.name} (lakes={int(n_labels - 1)})")

    return lake_cov, ocean_cov, wetland_cov, non_ocean_bin, dem_final


def _rdp_simplify(pts: list[tuple[float, float, float, float, float, float]], eps: float) -> list[tuple[float, float, float, float, float, float]]:
    if len(pts) <= 2:
        return pts
    ax, az = pts[0][0], pts[0][1]
    bx, bz = pts[-1][0], pts[-1][1]
    dx, dz = bx - ax, bz - az
    seg_len = math.hypot(dx, dz)
    best_i = -1
    best_d = -1.0
    for i in range(1, len(pts) - 1):
        px, pz = pts[i][0], pts[i][1]
        if seg_len > 1e-6:
            d = abs(dx * (az - pz) - (ax - px) * dz) / seg_len
        else:
            d = math.hypot(px - ax, pz - az)
        if d > best_d:
            best_d = d
            best_i = i
    if best_d > eps and best_i > 0:
        left = _rdp_simplify(pts[: best_i + 1], eps)
        right = _rdp_simplify(pts[best_i:], eps)
        return left[:-1] + right
    return [pts[0], pts[-1]]


def _smooth_and_subdivide_poly(
    pts: list[tuple[float, float, float, float, float, float]],
    max_seg: float = 0.75,
) -> list[tuple[float, float, float, float, float, float]]:
    if len(pts) <= 2:
        out = list(pts)
    else:
        # 2 passes of endpoint-pinned corner smoothing to remove staircase corners
        cur = list(pts)
        for _ in range(2):
            nxt = [cur[0]]
            for i in range(1, len(cur) - 1):
                p0, p1, p2 = cur[i - 1], cur[i], cur[i + 1]
                nxt.append(tuple(0.22 * p0[k] + 0.56 * p1[k] + 0.22 * p2[k] for k in range(6)))
            nxt.append(cur[-1])
            cur = nxt
        out = _rdp_simplify(cur, 0.055)

    # Subdivide any long straight span so vertices conform cleanly to terrain slope
    sub: list[tuple[float, float, float, float, float, float]] = [out[0]]
    for i in range(len(out) - 1):
        a = out[i]
        b = out[i + 1]
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        steps = max(1, int(math.ceil(d / max_seg)))
        for s in range(1, steps + 1):
            t = float(s) / float(steps)
            sub.append(tuple(a[k] * (1.0 - t) + b[k] * t for k in range(6)))
    return sub


def extract_world_rivers(
    root: Path,
    lake_cov: np.ndarray,
    ocean_cov: np.ndarray,
    wetland_cov: np.ndarray,
) -> None:
    """Extract sinuous multi-scale vector river polylines and alluvial valley mask from rivers.png."""
    rivers_path = root / "map_data" / "rivers.png"
    print(f"[terrain_assets] Extracting vector river network from {rivers_path.name}...")
    with Image.open(rivers_path) as im_r:
        arr = np.asarray(im_r)
    rh, rw = arr.shape
    assert rw == OUT_W * 2 and rh == OUT_H * 2, f"Unexpected rivers shape {arr.shape}"

    active = arr < 16
    ys, xs = np.where(active)
    n_pts = int(len(ys))
    coords = np.stack([ys, xs], axis=1)
    id_map = np.full((rh, rw), -1, dtype=np.int32)
    id_map[ys, xs] = np.arange(n_pts, dtype=np.int32)

    # 1. Build clean 4-connected graph + minimal non-redundant diagonal bridges
    adj: list[list[int]] = [[] for _ in range(n_pts)]
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        ny = ys + dy
        nx = xs + dx
        inb = (ny >= 0) & (ny < rh) & (nx >= 0) & (nx < rw)
        ny_b = ny[inb]
        nx_b = nx[inb]
        u_idx = np.nonzero(inb)[0]
        v_idx = id_map[ny_b, nx_b]
        valid = v_idx >= 0
        for u, v in zip(u_idx[valid].tolist(), v_idx[valid].tolist()):
            if u < v:
                adj[u].append(v)
                adj[v].append(u)

    # Diagonal bridge ONLY where no orthogonal 2-step path already joins the two pixels
    for dy, dx in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
        ny = ys + dy
        nx = xs + dx
        inb = (ny >= 0) & (ny < rh) & (nx >= 0) & (nx < rw)
        u_idx = np.nonzero(inb)[0]
        ny_b = ny[inb]
        nx_b = nx[inb]
        v_idx = id_map[ny_b, nx_b]
        valid = v_idx >= 0
        u_v = u_idx[valid]
        v_v = v_idx[valid]
        # Avoid short-circuiting orthogonal corners: require at least one orthogonal bridge pixel absent
        oy_a = ys[u_v] + dy
        ox_a = xs[u_v]
        oy_b = ys[u_v]
        ox_b = xs[u_v] + dx
        no_tri = (id_map[oy_a, ox_a] < 0) & (id_map[oy_b, ox_b] < 0)
        for u, v in zip(u_v[no_tri].tolist(), v_v[no_tri].tolist()):
            if u < v:
                adj[u].append(v)
                adj[v].append(u)

    # 2. Detect mouth pixels touching ocean/lake (palette index 254)
    is_mouth = np.zeros(n_pts, dtype=bool)
    mouth_dir = np.zeros((n_pts, 2), dtype=np.float32)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dy == 0 and dx == 0:
                continue
            ny = np.clip(ys + dy, 0, rh - 1)
            nx = np.clip(xs + dx, 0, rw - 1)
            hit = arr[ny, nx] == 254
            is_mouth |= hit
            mouth_dir[hit, 0] += float(dx)
            mouth_dir[hit, 1] += float(dy)

    codes = arr[ys, xs]

    # Map palette width tiers to target base water half-widths in world units (subtle & crisp)
    # 15: tiny headwater green; 3..11: progressive cyan -> indigo -> navy grand rivers
    tier_map = np.full(16, 0.30, dtype=np.float32)
    tier_map[15] = 0.16
    tier_map[3] = 0.28
    tier_map[4] = 0.42
    tier_map[5] = 0.56
    tier_map[6] = 0.72
    tier_map[8] = 0.86
    tier_map[11] = 1.00
    raw_tier = tier_map[codes].copy()
    # Replace junction/marker pixels (0,1,2) with neighbor average
    marker_ids = np.nonzero(codes <= 2)[0]
    for u in marker_ids.tolist():
        nbs = [v for v in adj[u] if codes[v] > 2]
        if nbs:
            raw_tier[u] = float(np.mean([raw_tier[v] for v in nbs]))

    # Smooth width tiers gently along graph so transitions at confluences never step abruptly
    sm_tier = raw_tier.copy()
    for _ in range(8):
        nxt = sm_tier.copy()
        for u in range(n_pts):
            nbs = adj[u]
            if nbs:
                nxt[u] = 0.55 * sm_tier[u] + 0.45 * (sum(sm_tier[v] for v in nbs) / float(len(nbs)))
        sm_tier = nxt

    # 3. Connected components + multi-source BFS from mouths -> orient river DAG
    dist_mouth = np.full(n_pts, -1.0, dtype=np.float32)
    parent = np.full(n_pts, -1, dtype=np.int32)
    comp_id = np.full(n_pts, -1, dtype=np.int32)
    cid_cur = 0
    for start in range(n_pts):
        if comp_id[start] >= 0:
            continue
        q = deque([start])
        comp_id[start] = cid_cur
        members = [start]
        mouths = [start] if is_mouth[start] else []
        while q:
            u = q.popleft()
            for v in adj[u]:
                if comp_id[v] < 0:
                    comp_id[v] = cid_cur
                    q.append(v)
                    members.append(v)
                    if is_mouth[v]:
                        mouths.append(v)
        # Fallback sink for isolated endorheic basins without 254 water adjacency
        if not mouths:
            deg1 = [m for m in members if len(adj[m]) <= 1]
            sink = max(deg1 if deg1 else members, key=lambda m: (float(sm_tier[m]), float(ys[m])))
            mouths = [sink]
            is_mouth[sink] = True
        bfs_q = deque()
        for m in mouths:
            dist_mouth[m] = 0.0
            bfs_q.append(m)
        while bfs_q:
            u = bfs_q.popleft()
            du = float(dist_mouth[u])
            py_u, px_u = int(ys[u]), int(xs[u])
            for v in adj[u]:
                step = math.hypot(float(int(xs[v]) - px_u), float(int(ys[v]) - py_u))
                nd = du + step
                if dist_mouth[v] < 0.0 or nd + 1e-4 < dist_mouth[v]:
                    dist_mouth[v] = nd
                    parent[v] = u
                    bfs_q.append(v)
        cid_cur += 1

    # Upstream drainage distance (max pixels from any headwater spring to u) along DAG u -> parent[u]
    dist_source = np.zeros(n_pts, dtype=np.float32)
    order = np.argsort(-dist_mouth)  # upstream-most vertices first
    for u in order.tolist():
        p = int(parent[u])
        if p >= 0:
            step = math.hypot(float(int(xs[p]) - int(xs[u])), float(int(ys[p]) - int(ys[u])))
            cand = float(dist_source[u]) + step
            if cand > dist_source[p]:
                dist_source[p] = cand

    # 4. Extract non-branching river ribbons and orient source -> mouth
    px_to_wx = 1600.0 / float(rw)
    px_to_wz = 706.25 / float(rh)

    def _vert_record(u: int, mouth_ext: bool = False) -> tuple[float, float, float, float, float, float]:
        ux = float(xs[u]) + 0.5
        uy = float(ys[u]) + 0.5
        if mouth_ext:
            mx, my = float(mouth_dir[u, 0]), float(mouth_dir[u, 1])
            ml = math.hypot(mx, my)
            if ml > 1e-4:
                ux += (mx / ml) * 0.72
                uy += (my / ml) * 0.72
        wx = (ux / float(rw)) * 1600.0
        wz = 147.0 + (uy / float(rh)) * 706.25
        dm_w = float(dist_mouth[u]) * px_to_wx
        ds_w = float(dist_source[u]) * px_to_wx
        src_t = min(1.0, ds_w / 1.4)
        mouth_t = min(1.0, dm_w / 1.6)
        # Fine cartographic half-width: 0.024u springs -> 0.145u grand lower Mississippi/Amazon
        base_hw = 0.028 + 0.112 * (float(sm_tier[u]) ** 1.15)
        spring_taper = 0.42 + 0.58 * src_t
        estuary_swell = 1.0 + 0.24 * (1.0 - mouth_t) * float(sm_tier[u])
        half_w = base_hw * spring_taper * estuary_swell
        return (wx, wz, half_w, dm_w, src_t, mouth_t)

    visited_edges: set[tuple[int, int]] = set()
    polylines: list[list[tuple[float, float, float, float, float, float]]] = []

    topo_nodes = [u for u in range(n_pts) if len(adj[u]) != 2]
    for node in topo_nodes:
        for nb in adj[node]:
            ekey = (node, nb) if node < nb else (nb, node)
            if ekey in visited_edges:
                continue
            chain = [node, nb]
            visited_edges.add(ekey)
            prev, cur = node, nb
            while len(adj[cur]) == 2:
                a, b = adj[cur][0], adj[cur][1]
                nxt = b if a == prev else a
                ekey2 = (cur, nxt) if cur < nxt else (nxt, cur)
                if ekey2 in visited_edges:
                    break
                visited_edges.add(ekey2)
                chain.append(nxt)
                prev, cur = cur, nxt
            if len(chain) < 2:
                continue
            # Ensure polyline runs strictly downstream (higher dist_mouth -> lower dist_mouth)
            if float(dist_mouth[chain[0]]) < float(dist_mouth[chain[-1]]):
                chain.reverse()
            # Keep every segment short & smoothly curved
            recs = [_vert_record(u, False) for u in chain]
            if is_mouth[chain[-1]]:
                recs[-1] = _vert_record(chain[-1], True)
            polylines.append(_smooth_and_subdivide_poly(recs, max_seg=0.72))

    # Handle any rare isolated 2-regular loops cleanly
    for u in range(n_pts):
        for nb in adj[u]:
            ekey = (u, nb) if u < nb else (nb, u)
            if ekey in visited_edges:
                continue
            chain = [u, nb]
            visited_edges.add(ekey)
            prev, cur = u, nb
            while len(adj[cur]) == 2:
                a, b = adj[cur][0], adj[cur][1]
                nxt = b if a == prev else a
                ekey2 = (cur, nxt) if cur < nxt else (nxt, cur)
                if ekey2 in visited_edges:
                    break
                visited_edges.add(ekey2)
                chain.append(nxt)
                prev, cur = cur, nxt
            if len(chain) >= 2:
                recs = [_vert_record(v, False) for v in chain]
                polylines.append(_smooth_and_subdivide_poly(recs, max_seg=0.72))

    # Write packed binary res://assets/world_rivers.bin
    out_bin = PROJECT_ROOT / "assets" / "world_rivers.bin"
    out_bin.parent.mkdir(parents=True, exist_ok=True)
    buf = bytearray()
    buf.extend(b"MDR1")
    buf.extend(struct.pack("<I", len(polylines)))
    total_verts = 0
    for pl in polylines:
        # Clamp polyline points if extraordinarily long
        n_v = min(len(pl), 65535)
        buf.extend(struct.pack("<H", n_v))
        for pt in pl[:n_v]:
            buf.extend(struct.pack("<6f", *pt))
        total_verts += n_v
    out_bin.write_bytes(bytes(buf))
    print(f"[terrain_assets] Saved {out_bin.name}: {len(polylines)} polylines, {total_verts} verts ({len(buf) // 1024} KB)")

    # Rasterize fertile riparian/valley strip onto 4096x1808 world_water.png alpha
    river_field = np.zeros((OUT_H, OUT_W), dtype=np.float32)
    scale_x = float(OUT_W) / 1600.0
    scale_y = float(OUT_H) / 706.25
    # Draw smooth width-weighted lines directly into OUT_W x OUT_H
    for u in range(n_pts):
        gx = min(OUT_W - 1, int((xs[u] * OUT_W) // rw))
        gy = min(OUT_H - 1, int((ys[u] * OUT_H) // rh))
        val = 0.28 + 0.72 * float(sm_tier[u])
        if val > river_field[gy, gx]:
            river_field[gy, gx] = val
    valley_glow = np.clip(_blur_wrap_x(river_field, 2.4, pad_x=18) * 1.85, 0.0, 1.0)
    # Suppress alluvial green inside open oceans/lakes
    valley_glow *= np.clip(1.0 - np.maximum(ocean_cov, lake_cov), 0.0, 1.0)
    _ = (scale_x, scale_y, px_to_wz, coords)

    water_rgba = np.empty((OUT_H, OUT_W, 4), dtype=np.uint8)
    water_rgba[:, :, 0] = np.round(np.clip(lake_cov, 0.0, 1.0) * 255.0).astype(np.uint8)
    water_rgba[:, :, 1] = np.round(np.clip(ocean_cov, 0.0, 1.0) * 255.0).astype(np.uint8)
    water_rgba[:, :, 2] = np.round(np.clip(wetland_cov, 0.0, 1.0) * 255.0).astype(np.uint8)
    water_rgba[:, :, 3] = np.round(np.clip(valley_glow, 0.0, 1.0) * 255.0).astype(np.uint8)
    out_water = PROJECT_ROOT / "assets" / "world_water.png"
    Image.fromarray(water_rgba, mode="RGBA").save(out_water, optimize=True)
    print(f"[terrain_assets] Saved {out_water.name} (lakes/oceans/wetlands/valleys)")


# --- Deterministic Tileable Noise Primitives for 448x448 Periodic Terrain Swatches ---

def _periodic_value_noise(n: int, period: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    grid = rng.random((period, period), dtype=np.float32)
    ys = np.arange(n, dtype=np.float32) * (float(period) / float(n))
    xs = np.arange(n, dtype=np.float32) * (float(period) / float(n))
    iy0 = np.floor(ys).astype(np.int32) % period
    ix0 = np.floor(xs).astype(np.int32) % period
    fy = ys - np.floor(ys)
    fx = xs - np.floor(xs)
    fy = fy * fy * (3.0 - 2.0 * fy)
    fx = fx * fx * (3.0 - 2.0 * fx)
    iy1 = (iy0 + 1) % period
    ix1 = (ix0 + 1) % period
    v00 = grid[iy0[:, None], ix0[None, :]]
    v10 = grid[iy0[:, None], ix1[None, :]]
    v01 = grid[iy1[:, None], ix0[None, :]]
    v11 = grid[iy1[:, None], ix1[None, :]]
    top = v00 * (1.0 - fx[None, :]) + v10 * fx[None, :]
    bot = v01 * (1.0 - fx[None, :]) + v11 * fx[None, :]
    return top * (1.0 - fy[:, None]) + bot * fy[:, None]


def _periodic_fbm(n: int, base_period: int, octaves: int, seed: int, persistence: float = 0.5) -> np.ndarray:
    acc = np.zeros((n, n), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        p = base_period * (1 << o)
        acc += _periodic_value_noise(n, p, seed + o * 131) * amp
        norm += amp
        amp *= persistence
    return acc / max(norm, 1e-6)


def _periodic_ridged_fbm(n: int, base_period: int, octaves: int, seed: int) -> np.ndarray:
    acc = np.zeros((n, n), dtype=np.float32)
    amp = 1.0
    weight = 1.0
    norm = 0.0
    for o in range(octaves):
        p = base_period * (1 << o)
        vn = _periodic_value_noise(n, p, seed + o * 257) * 2.0 - 1.0
        sig = 1.0 - np.abs(vn)
        sig = sig * sig * weight
        weight = np.clip(sig * 1.4, 0.25, 1.0)
        acc += sig * amp
        norm += amp
        amp *= 0.52
    return acc / max(norm, 1e-6)


def _periodic_worley_cell(n: int, cells: int, seed: int, jitter: float = 0.85) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Return (dist1, edge_dist2_minus_1, cell_hash) periodically tiled over [0..n)."""
    rng = np.random.default_rng(seed)
    px = np.arange(n, dtype=np.float32) * (float(cells) / float(n))
    py = np.arange(n, dtype=np.float32) * (float(cells) / float(n))
    gx, gy = np.meshgrid(px, py)
    ix = np.floor(gx).astype(np.int32)
    iy = np.floor(gy).astype(np.int32)

    pts_x = rng.random((cells, cells), dtype=np.float32) * jitter + (1.0 - jitter) * 0.5
    pts_y = rng.random((cells, cells), dtype=np.float32) * jitter + (1.0 - jitter) * 0.5
    cell_val = rng.random((cells, cells), dtype=np.float32)

    d1 = np.full((n, n), 9.0, dtype=np.float32)
    d2 = np.full((n, n), 9.0, dtype=np.float32)
    cid = np.zeros((n, n), dtype=np.float32)

    for dy in (-1, 0, 1):
        ny = (iy + dy) % cells
        for dx in (-1, 0, 1):
            nx = (ix + dx) % cells
            fx = ix.astype(np.float32) + float(dx) + pts_x[ny, nx]
            fy = iy.astype(np.float32) + float(dy) + pts_y[ny, nx]
            dist = np.hypot(gx - fx, gy - fy)
            m1 = dist < d1
            d2 = np.where(m1, d1, np.minimum(d2, dist))
            d1 = np.where(m1, dist, d1)
            cid = np.where(m1, cell_val[ny, nx], cid)
    return d1, np.maximum(0.0, d2 - d1), cid


def _height_to_normal(h: np.ndarray, strength: float) -> np.ndarray:
    """Compute wrap-periodic tangent-space normal RGB [0..1] from height [0..1]."""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(h, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nrgb = np.stack([(nx * inv_len) * 0.5 + 0.5, (ny * inv_len) * 0.5 + 0.5, (nz * inv_len) * 0.5 + 0.5], axis=2)
    return np.clip(nrgb, 0.0, 1.0)


def _pad_periodic_tile(arr: np.ndarray) -> np.ndarray:
    """Wrap TILE_INNER x TILE_INNER periodic image symmetrically into TILE_SIZE x TILE_SIZE."""
    # np.pad wrap directly handles trailing/leading periodic boundaries for any H x W x C array
    pad_spec = ((TILE_PAD, TILE_PAD), (TILE_PAD, TILE_PAD), (0, 0))
    return np.pad(arr, pad_spec, mode="wrap")


def _warp_uv(n: int, strength: float, seed: int) -> tuple[np.ndarray, np.ndarray]:
    """Return periodic 2D index grid shifted by smooth periodic FBM warp."""
    wx = (_periodic_fbm(n, 6, 3, seed) - 0.5) * strength
    wy = (_periodic_fbm(n, 6, 3, seed + 47) - 0.5) * strength
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    return (xx + wx) % float(n), (yy + wy) % float(n)


def _sample_periodic_bilinear(arr: np.ndarray, ux: np.ndarray, uy: np.ndarray) -> np.ndarray:
    n = arr.shape[0]
    x0 = np.floor(ux).astype(np.int32) % n
    y0 = np.floor(uy).astype(np.int32) % n
    fx = ux - np.floor(ux)
    fy = uy - np.floor(uy)
    x1 = (x0 + 1) % n
    y1 = (y0 + 1) % n
    top = arr[y0, x0] * (1.0 - fx) + arr[y0, x1] * fx
    bot = arr[y1, x0] * (1.0 - fx) + arr[y1, x1] * fx
    return top * (1.0 - fy) + bot * fy


def _build_tile_plains(n: int) -> tuple[np.ndarray, np.ndarray]:
    """Organic pastoral meadowland, soft warped pasture patches, subtle crop rows & scattered hedgerows."""
    ux, uy = _warp_uv(n, n * 0.14, 104)
    fbm_low = _periodic_fbm(n, 4, 4, 102)
    fbm_mid = _periodic_fbm(n, 12, 4, 103)
    blade = _periodic_fbm(n, 48, 4, 105)
    micro = _periodic_fbm(n, 96, 2, 109)

    # Softly warped field patches (no dark reptilian Voronoi outlines!)
    patch_a = _sample_periodic_bilinear(_periodic_fbm(n, 7, 3, 106), ux, uy)
    patch_b = _sample_periodic_bilinear(_periodic_fbm(n, 14, 3, 107), ux, uy)
    _, edge_m, cid_m = _periodic_worley_cell(n, 6, 101, jitter=0.78)
    edge_w = _sample_periodic_bilinear(edge_m, ux, uy)
    cid_w = _sample_periodic_bilinear(cid_m, ux, uy)

    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) * (2.0 * math.pi / float(n))
    ang = cid_w * 3.14159 + fbm_low * 1.1
    furrow = 0.5 + 0.5 * np.sin((xx * np.cos(ang) + yy * np.sin(ang)) * 42.0 + fbm_mid * 3.2)

    meadow_t = np.clip((fbm_low * 0.58 + patch_a * 0.42 - 0.30) * 2.2, 0.0, 1.0)
    golden_t = np.clip((patch_b - 0.50) * 2.8, 0.0, 1.0) * np.clip((fbm_mid - 0.38) * 2.4, 0.0, 1.0)
    loam_t = np.clip((0.35 - patch_a) * 3.2, 0.0, 1.0) * (1.0 - golden_t * 0.7)
    # Soft organic tree-line/bush scatter instead of hard polygonal cracks
    copse_band = 1.0 - np.clip(edge_w / 0.048, 0.0, 1.0)
    copse = np.clip(copse_band * np.clip((blade - 0.44) * 3.5, 0.0, 1.0) * np.clip((patch_b - 0.32) * 2.6, 0.0, 1.0), 0.0, 1.0)

    col_deep = np.array([0.235, 0.365, 0.165], dtype=np.float32)
    col_meadow = np.array([0.345, 0.475, 0.215], dtype=np.float32)
    col_golden = np.array([0.545, 0.495, 0.245], dtype=np.float32)
    col_loam = np.array([0.365, 0.315, 0.205], dtype=np.float32)
    col_copse = np.array([0.165, 0.275, 0.125], dtype=np.float32)

    albedo = col_deep * (1.0 - meadow_t[:, :, None]) + col_meadow * meadow_t[:, :, None]
    albedo = albedo * (1.0 - golden_t[:, :, None] * 0.55) + col_golden * (golden_t[:, :, None] * 0.55 * (0.90 + 0.18 * furrow[:, :, None]))
    albedo = albedo * (1.0 - loam_t[:, :, None] * 0.36) + col_loam * (loam_t[:, :, None] * 0.36 * (0.90 + 0.18 * furrow[:, :, None]))
    albedo = albedo * (1.0 - copse[:, :, None] * 0.54) + col_copse * (copse[:, :, None] * 0.54 * (0.85 + 0.30 * micro[:, :, None]))
    albedo *= 0.88 + 0.24 * (blade * 0.65 + micro * 0.35)[:, :, None]

    height = np.clip(0.32 + 0.26 * fbm_low + 0.18 * fbm_mid + 0.14 * blade + golden_t * furrow * 0.05 + 0.24 * copse, 0.0, 1.0)
    return np.clip(albedo, 0.0, 1.0), _height_to_normal(height, 4.2)


def _build_tile_forest(n: int) -> tuple[np.ndarray, np.ndarray]:
    """Natural fractal woodland foliage clusters with irregular leafy silhouettes & dappled clearings."""
    ux, uy = _warp_uv(n, n * 0.11, 205)
    fbm_low = _periodic_fbm(n, 6, 4, 208)
    fbm_m = _periodic_fbm(n, 16, 4, 203)
    leaf = _periodic_fbm(n, 56, 4, 204)
    tuft_r = _periodic_ridged_fbm(n, 24, 4, 207)

    d1_a, _, cid_a = _periodic_worley_cell(n, 11, 201, jitter=0.96)
    d1_b, _, cid_b = _periodic_worley_cell(n, 21, 202, jitter=0.96)
    d1_a = _sample_periodic_bilinear(d1_a, ux, uy)
    d1_b = _sample_periodic_bilinear(d1_b, ux, uy)

    # Strong fractal perturbation breaks circular bubble-wrap domes into natural jagged tree crowns
    rad_jagged = (leaf - 0.46) * 0.38 + (tuft_r - 0.5) * 0.24 + (fbm_m - 0.5) * 0.18
    crown_a = np.power(np.clip(1.0 - (d1_a + rad_jagged) * 1.42, 0.0, 1.0), 0.85)
    crown_b = np.power(np.clip(1.0 - (d1_b + rad_jagged * 0.90) * 1.50, 0.0, 1.0), 0.88) * 0.86
    clearing = np.clip((fbm_low - 0.58) * 2.6, 0.0, 0.55)

    canopy_core = np.clip((np.maximum(crown_a, crown_b) * (0.62 + 0.44 * leaf + 0.24 * tuft_r)) * (1.0 - clearing * 0.65), 0.0, 1.0)
    canopy_h = np.clip(canopy_core * 0.72 + leaf * 0.16 + fbm_m * 0.12, 0.0, 1.0)

    col_floor = np.array([0.120, 0.185, 0.090], dtype=np.float32)
    col_spruce = np.array([0.160, 0.285, 0.130], dtype=np.float32)
    col_pine = np.array([0.225, 0.365, 0.165], dtype=np.float32)
    col_olive = np.array([0.305, 0.425, 0.195], dtype=np.float32)

    hue_var = np.clip(cid_a * 0.42 + cid_b * 0.24 + fbm_low * 0.34, 0.0, 1.0)[:, :, None]
    mid_col = col_spruce * (1.0 - hue_var) + col_pine * hue_var
    rim_t = np.power(np.clip(canopy_core, 0.0, 1.0), 1.45)[:, :, None]
    canopy_col = mid_col * (1.0 - rim_t * 0.56) + col_olive * (rim_t * 0.56)

    ao = np.clip(0.24 + 0.76 * np.power(np.clip(canopy_core, 0.0, 1.0), 0.78), 0.0, 1.0)[:, :, None]
    albedo = col_floor * (1.0 - ao) + canopy_col * ao
    albedo *= 0.85 + 0.28 * (leaf * 0.6 + tuft_r * 0.4)[:, :, None]
    return np.clip(albedo, 0.0, 1.0), _height_to_normal(canopy_h, 4.8)


def _build_tile_jungle(n: int) -> tuple[np.ndarray, np.ndarray]:
    """Lush overlapping equatorial rainforest crowns with organic fractal fronds & deep canopy."""
    ux, uy = _warp_uv(n, n * 0.12, 305)
    fbm_low = _periodic_fbm(n, 5, 4, 308)
    fbm_f = _periodic_fbm(n, 16, 4, 303)
    leaf = _periodic_fbm(n, 52, 4, 304)
    tuft_r = _periodic_ridged_fbm(n, 20, 4, 307)

    d1_a, _, cid_a = _periodic_worley_cell(n, 9, 301, jitter=0.96)
    d1_b, _, cid_b = _periodic_worley_cell(n, 17, 302, jitter=0.96)
    d1_a = _sample_periodic_bilinear(d1_a, ux, uy)
    d1_b = _sample_periodic_bilinear(d1_b, ux, uy)

    scallop = (leaf - 0.46) * 0.36 + (tuft_r - 0.5) * 0.24 + (fbm_f - 0.5) * 0.16
    dome_a = np.power(np.clip(1.0 - (d1_a + scallop) * 1.36, 0.0, 1.0), 0.80)
    dome_b = np.power(np.clip(1.0 - (d1_b + scallop * 0.88) * 1.46, 0.0, 1.0), 0.84) * 0.90

    crown_m = np.clip(np.maximum(dome_a, dome_b) * (0.66 + 0.38 * leaf + 0.22 * tuft_r), 0.0, 1.0)
    h = np.clip(crown_m * 0.74 + leaf * 0.16 + fbm_f * 0.10, 0.0, 1.0)

    col_shadow = np.array([0.095, 0.175, 0.085], dtype=np.float32)
    col_emerald = np.array([0.155, 0.335, 0.140], dtype=np.float32)
    col_jade = np.array([0.225, 0.425, 0.170], dtype=np.float32)
    col_bright = np.array([0.305, 0.495, 0.195], dtype=np.float32)

    mix_t = np.clip(cid_a * 0.40 + cid_b * 0.25 + fbm_low * 0.35, 0.0, 1.0)[:, :, None]
    mid_col = col_emerald * (1.0 - mix_t) + col_jade * mix_t
    rim_t = np.power(crown_m, 1.40)[:, :, None]
    top_col = mid_col * (1.0 - rim_t * 0.54) + col_bright * (rim_t * 0.54)

    ao = np.clip(0.24 + 0.76 * np.power(crown_m, 0.74), 0.0, 1.0)[:, :, None]
    albedo = col_shadow * (1.0 - ao) + top_col * ao
    albedo *= 0.86 + 0.26 * (leaf * 0.6 + fbm_f * 0.4)[:, :, None]
    return np.clip(albedo, 0.0, 1.0), _height_to_normal(h, 5.0)


def _build_tile_hills(n: int) -> tuple[np.ndarray, np.ndarray]:
    """Highland moorland grass, warm russet heather & crisp weathered rocky outcrops."""
    ux, uy = _warp_uv(n, n * 0.08, 405)
    ridge = _sample_periodic_bilinear(_periodic_ridged_fbm(n, 7, 5, 401), ux, uy)
    fbm = _periodic_fbm(n, 8, 4, 402)
    micro = _periodic_fbm(n, 48, 4, 403)

    rock_mask = np.clip((ridge - 0.52) * 3.4, 0.0, 1.0)
    heather_mask = np.clip((fbm - 0.48) * 2.6, 0.0, 1.0) * (1.0 - rock_mask * 0.8)
    col_moor = np.array([0.285, 0.365, 0.195], dtype=np.float32)
    col_scrub = np.array([0.465, 0.415, 0.245], dtype=np.float32)
    col_outcrop = np.array([0.485, 0.455, 0.405], dtype=np.float32)

    grass = col_moor * (1.0 - heather_mask[:, :, None]) + col_scrub * heather_mask[:, :, None]
    albedo = grass * (1.0 - rock_mask[:, :, None]) + col_outcrop * rock_mask[:, :, None]
    albedo *= 0.82 + 0.34 * micro[:, :, None]

    h = np.clip(fbm * 0.32 + ridge * 0.54 + micro * 0.14, 0.0, 1.0)
    return np.clip(albedo, 0.0, 1.0), _height_to_normal(h, 5.4)


def _build_tile_mountain(n: int) -> tuple[np.ndarray, np.ndarray]:
    """Crisp fractured alpine granite & slate crags, dendritic erosion gullies & scree fans."""
    ux, uy = _warp_uv(n, n * 0.09, 506)
    r1 = _sample_periodic_bilinear(_periodic_ridged_fbm(n, 5, 6, 501), ux, uy)
    r2 = _sample_periodic_bilinear(_periodic_ridged_fbm(n, 13, 5, 502), ux, uy)
    r3 = _periodic_ridged_fbm(n, 28, 4, 507)
    fine_grit = _periodic_fbm(n, 64, 3, 505)

    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) * (2.0 * math.pi / float(n))
    warp_x = (_periodic_fbm(n, 6, 3, 503) - 0.5) * 3.0
    warp_y = (_periodic_fbm(n, 6, 3, 504) - 0.5) * 3.0
    strata_raw = np.sin((xx * 3.0 + yy * 5.0) + warp_x * 3.5 + warp_y * 2.2 + r1 * 3.4)
    strata_band = 0.5 + 0.5 * strata_raw
    gully = np.power(np.clip(1.0 - r1, 0.0, 1.0), 1.45)

    h = np.clip(r1 * 0.44 + r2 * 0.30 + r3 * 0.14 + strata_band * 0.12 - gully * 0.14, 0.0, 1.0)
    h = np.clip(h * 0.88 + fine_grit * 0.12, 0.0, 1.0)

    col_crevice = np.array([0.285, 0.275, 0.280], dtype=np.float32)
    col_slate = np.array([0.455, 0.425, 0.390], dtype=np.float32)
    col_ochre = np.array([0.555, 0.485, 0.405], dtype=np.float32)
    col_granite = np.array([0.655, 0.615, 0.560], dtype=np.float32)

    t1 = np.clip(h * 1.35, 0.0, 1.0)[:, :, None]
    t2 = np.power(np.clip((h - 0.42) / 0.58, 0.0, 1.0), 1.15)[:, :, None]
    warm_face = np.clip((strata_band - 0.45) * 2.0, 0.0, 1.0)[:, :, None]
    mid_rock = col_slate * (1.0 - warm_face * 0.45) + col_ochre * (warm_face * 0.45)
    albedo = col_crevice * (1.0 - t1) + mid_rock * t1
    albedo = albedo * (1.0 - t2) + col_granite * t2
    albedo *= 0.86 + 0.20 * strata_band[:, :, None] + 0.10 * fine_grit[:, :, None]
    return np.clip(albedo, 0.0, 1.0), _height_to_normal(h, 7.2)


def _build_tile_snow(n: int) -> tuple[np.ndarray, np.ndarray]:
    """Crisp wind-carved alpine firn, sastrugi drifts & slate-blue glacial crevices (balanced ceiling)."""
    ux, uy = _warp_uv(n, n * 0.08, 604)
    ridge = _sample_periodic_bilinear(_periodic_ridged_fbm(n, 6, 4, 601), ux, uy)
    drift = _periodic_fbm(n, 9, 4, 602)
    fine = _periodic_fbm(n, 48, 3, 603)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) * (2.0 * math.pi / float(n))
    sastrugi = 0.5 + 0.5 * np.sin((xx * 6.0 + yy * 3.0) + drift * 5.8)

    h = np.clip(drift * 0.40 + ridge * 0.36 + sastrugi * 0.14 + fine * 0.10, 0.0, 1.0)
    col_ice = np.array([0.56, 0.65, 0.76], dtype=np.float32)
    col_snow = np.array([0.85, 0.88, 0.91], dtype=np.float32)
    t_s = np.power(h[:, :, None], 0.80)
    albedo = col_ice * (1.0 - t_s) + col_snow * t_s
    return np.clip(albedo, 0.0, 1.0), _height_to_normal(h, 4.4)


def _build_tile_desert(n: int) -> tuple[np.ndarray, np.ndarray]:
    """Organic domain-warped barchan & star dunes, wind ripples & stony reg basins (zero parallel stripes)."""
    ux, uy = _warp_uv(n, n * 0.18, 707)
    warp_a = _periodic_fbm(n, 3, 4, 701)
    warp_b = _periodic_fbm(n, 7, 4, 703)
    warp_c = _periodic_fbm(n, 16, 4, 704)
    grit = _periodic_fbm(n, 56, 3, 702)
    ridged_d = _sample_periodic_bilinear(_periodic_ridged_fbm(n, 5, 4, 705), ux, uy)
    pebble, _, _ = _periodic_worley_cell(n, 52, 706, jitter=0.92)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) * (2.0 * math.pi / float(n))

    # Blend two warped crossing dune systems with ridged star-dune crests so no uniform stripes form
    wphase1 = (xx * 2.0 + yy * 1.0) + (warp_a - 0.5) * 9.5 + (warp_b - 0.5) * 3.6
    ph1 = wphase1 + 0.45 * np.sin(wphase1)
    dune1 = 0.5 + 0.5 * np.sin(ph1)
    lee_slope1 = np.clip(-np.cos(ph1), 0.0, 1.0)

    wphase2 = (xx * 1.0 - yy * 3.0) + (warp_b - 0.5) * 8.2 + (warp_c - 0.5) * 3.0
    ph2 = wphase2 + 0.40 * np.sin(wphase2)
    dune2 = 0.5 + 0.5 * np.sin(ph2)

    ripple_ph = (xx * 22.0 + yy * 9.0) + warp_a * 9.0 + warp_b * 4.5
    ripple = (0.5 + 0.5 * np.sin(ripple_ph)) * (0.30 + 0.70 * dune1)

    dune_body = dune1 * 0.40 + dune2 * 0.24 + ridged_d * 0.24 + warp_c * 0.12
    trough_reg = np.clip((0.38 - dune_body) * 2.5, 0.0, 1.0)
    slip_shadow = lee_slope1 * (0.42 + 0.58 * warp_b) * np.clip(dune1 * 1.5, 0.0, 1.0)

    h = np.clip(
        dune_body * 0.70
        + warp_a * 0.14
        + ripple * 0.07
        + (grit * 0.6 + (1.0 - np.clip(pebble * 1.8, 0.0, 1.0)) * 0.4) * (0.04 + 0.06 * trough_reg),
        0.0,
        1.0,
    )

    col_slip = np.array([0.49, 0.37, 0.24], dtype=np.float32)
    col_reg = np.array([0.54, 0.45, 0.33], dtype=np.float32)
    col_sand = np.array([0.70, 0.57, 0.38], dtype=np.float32)
    col_crest = np.array([0.80, 0.68, 0.47], dtype=np.float32)

    crest_t = np.power(np.clip(dune_body, 0.0, 1.0), 1.35)[:, :, None]
    albedo = col_sand * (1.0 - crest_t * 0.60) + col_crest * (crest_t * 0.60)
    albedo = albedo * (1.0 - slip_shadow[:, :, None] * 0.48) + col_slip * (slip_shadow[:, :, None] * 0.48)
    albedo = albedo * (1.0 - trough_reg[:, :, None] * 0.45) + col_reg * (trough_reg[:, :, None] * 0.45)
    albedo *= 0.90 + 0.15 * grit[:, :, None] + 0.05 * ripple[:, :, None]
    return np.clip(albedo, 0.0, 1.0), _height_to_normal(h, 4.6)


def _build_tile_tundra_wetland(n: int) -> tuple[np.ndarray, np.ndarray]:
    """High-plateau & arctic permafrost steppe: ochre-brown sedge, sage lichen & frost-shattered gravel."""
    ux, uy = _warp_uv(n, n * 0.09, 805)
    fbm_a = _sample_periodic_bilinear(_periodic_fbm(n, 6, 4, 801), ux, uy)
    fbm_b = _periodic_fbm(n, 16, 4, 802)
    ridged = _periodic_ridged_fbm(n, 14, 4, 803)
    fine = _periodic_fbm(n, 56, 3, 804)

    gravel_t = np.clip((ridged - 0.50) * 3.0, 0.0, 1.0)
    bog_t = np.clip((0.38 - fbm_a) * 3.4, 0.0, 1.0) * (1.0 - gravel_t * 0.7)
    lichen_t = np.clip((fbm_b - 0.52) * 3.0, 0.0, 1.0) * (1.0 - bog_t * 0.6)
    rust_t = np.clip((fbm_a - 0.48) * 2.8, 0.0, 1.0) * (1.0 - bog_t)
    h = np.clip((1.0 - bog_t) * 0.48 + fbm_b * 0.22 + ridged * 0.16 + fine * 0.14, 0.0, 1.0)

    col_bog = np.array([0.22, 0.27, 0.19], dtype=np.float32)
    col_moss = np.array([0.35, 0.37, 0.24], dtype=np.float32)
    col_rust = np.array([0.46, 0.39, 0.27], dtype=np.float32)
    col_lichen = np.array([0.54, 0.50, 0.41], dtype=np.float32)
    col_gravel = np.array([0.46, 0.43, 0.38], dtype=np.float32)

    albedo = col_moss * (1.0 - lichen_t[:, :, None]) + col_lichen * lichen_t[:, :, None]
    albedo = albedo * (1.0 - rust_t[:, :, None] * 0.52) + col_rust * (rust_t[:, :, None] * 0.52)
    albedo = albedo * (1.0 - bog_t[:, :, None] * 0.60) + col_bog * (bog_t[:, :, None] * 0.60)
    albedo = albedo * (1.0 - gravel_t[:, :, None] * 0.45) + col_gravel * (gravel_t[:, :, None] * 0.45)
    albedo *= 0.87 + 0.24 * fine[:, :, None]
    return np.clip(albedo, 0.0, 1.0), _height_to_normal(h, 4.4)


def build_pbr_atlases() -> None:
    print("[terrain_assets] Synthesizing 8 seamless tileable PBR terrain swatches (4x2 = 2048x1024 RGB)...")
    builders = [
        ("plains", _build_tile_plains),
        ("forest", _build_tile_forest),
        ("jungle", _build_tile_jungle),
        ("hills", _build_tile_hills),
        ("mountain", _build_tile_mountain),
        ("snow", _build_tile_snow),
        ("desert", _build_tile_desert),
        ("tundra_wetland", _build_tile_tundra_wetland),
    ]

    atlas_a = np.empty((TILE_SIZE * 2, TILE_SIZE * 4, 3), dtype=np.uint8)
    atlas_n = np.empty((TILE_SIZE * 2, TILE_SIZE * 4, 3), dtype=np.uint8)

    for idx, (tname, fn) in enumerate(builders):
        col = idx % 4
        row = idx // 4
        alb, nrm = fn(TILE_INNER)
        pad_a = _pad_periodic_tile(alb)
        pad_n = _pad_periodic_tile(nrm)

        y0, y1 = row * TILE_SIZE, (row + 1) * TILE_SIZE
        x0, x1 = col * TILE_SIZE, (col + 1) * TILE_SIZE
        atlas_a[y0:y1, x0:x1, :] = np.round(np.clip(pad_a, 0.0, 1.0) * 255.0).astype(np.uint8)
        atlas_n[y0:y1, x0:x1, :] = np.round(np.clip(pad_n, 0.0, 1.0) * 255.0).astype(np.uint8)
        print(f"  - tile ({col},{row}) {tname} complete")

    tdir = PROJECT_ROOT / "assets" / "terrain"
    tdir.mkdir(parents=True, exist_ok=True)
    Image.fromarray(atlas_a, mode="RGB").save(tdir / "terrain_albedo.png", optimize=True)
    Image.fromarray(atlas_n, mode="RGB").save(tdir / "terrain_normal.png", optimize=True)
    print(f"[terrain_assets] Saved terrain_albedo.png & terrain_normal.png in {tdir}")


def main() -> int:
    import sys

    if "--pbr-only" in sys.argv[1:]:
        build_pbr_atlases()
        return 0
    root = locate_game_root()
    if root is None:
        raise FileNotFoundError("Could not locate geographic source directory via world_spec.locate_game_root().")
    lake_cov, ocean_cov, wetland_cov, _, _ = build_dem_and_biomes(root)
    extract_world_rivers(root, lake_cov, ocean_cov, wetland_cov)
    build_pbr_atlases()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
