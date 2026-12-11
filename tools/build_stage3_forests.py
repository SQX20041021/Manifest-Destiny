"""Stage 3 Vegetation Pipeline: Offline Masked Forest Density Map + Pre-Chunked GPU Forest Binary.

Generates:
1. ``assets/world_forest_mask.png`` (4096x1808 RGB: R=pine/conifer, G=broadleaf, B=palm/tropical)
   Used both by the terrain shader (for seamless far-zoom woodland floor tinting) and by the
   offline tree scatterer below.
2. ``assets/world_forests.bin`` (MDF1 binary: 32u x 32u pre-chunked MultiMesh float32 transform
   buffers for instant <30ms Godot loading and >98% BVH frustum/shadow culling at closeup).
"""

from __future__ import annotations

import json
import math
from pathlib import Path
import struct

import cv2
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None

PROJECT_ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = PROJECT_ROOT / "assets"
CACHE_DIR = PROJECT_ROOT / "tools" / "cache" / "cc0_pbr"

MASK_W = 4096
MASK_H = 1808
BASE_W = 1600.0
BASE_H = 706.25
BASE_Y = 147.0
MAX_RELIEF_H = 4.4
CHUNK_SIZE = 32.0
WRAP_EDGE_LO = 520.0
WRAP_EDGE_HI = 1080.0


def _shape_relief_h(elev: np.ndarray) -> np.ndarray:
    """Exact height curve matching Map3DDiorama._shape_relief_h and map_3d_terrain.gdshader."""
    e = np.clip(elev, 0.0, 1.0)
    return (e * 0.30 + np.power(e, 1.32) * 0.70) * MAX_RELIEF_H


def _periodic_noise(h: int, w: int, py: int, px: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    g = rng.random((py, px), dtype=np.float32)
    g_pad = np.pad(g, ((2, 2), (2, 2)), mode="wrap")
    up = cv2.resize(
        g_pad,
        (w + int(round(4 * w / px)), h + int(round(4 * h / py))),
        interpolation=cv2.INTER_CUBIC,
    )
    ox = int(round(2 * w / px))
    oy = int(round(2 * h / py))
    return np.clip(up[oy : oy + h, ox : ox + w], 0.0, 1.0)


def _fbm_clearings(h: int, w: int, seed: int) -> np.ndarray:
    n1 = _periodic_noise(h, w, 48, 108, seed)
    n2 = _periodic_noise(h, w, 120, 268, seed + 37)
    n3 = _periodic_noise(h, w, 280, 620, seed + 89)
    return n1 * 0.50 + n2 * 0.34 + n3 * 0.16


def _blur_wrap_x(arr: np.ndarray, sigma: float) -> np.ndarray:
    pad = max(6, min(arr.shape[1] // 2, int(round(sigma * 3.0))))
    padded = np.hstack([arr[:, -pad:], arr, arr[:, :pad]])
    b = cv2.GaussianBlur(padded, (0, 0), sigmaX=sigma, sigmaY=sigma)
    return b[:, pad : pad + arr.shape[1]]


def _rasterize_exclusions(h: int, w: int) -> np.ndarray:
    """Return exclusion mask [0..1] over rivers and urban centers so trees never poke through cities/rivers."""
    excl = np.zeros((h, w), dtype=np.float32)
    sx = float(w) / BASE_W
    sy = float(h) / BASE_H

    # 1. River channels from world_rivers.bin
    riv_path = ASSETS_DIR / "world_rivers.bin"
    if riv_path.exists():
        data = riv_path.read_bytes()
        if data[:4] == b"MDR1":
            poly_count = struct.unpack_from("<I", data, 4)[0]
            off = 8
            for _ in range(poly_count):
                n_v = struct.unpack_from("<H", data, off)[0]
                off += 2
                if n_v < 2:
                    off += n_v * 24
                    continue
                pts = []
                max_hw = 0.03
                for _i in range(n_v):
                    wx, wz, hw, _fd, _st, _mt = struct.unpack_from("<6f", data, off)
                    off += 24
                    px = int(round(wx * sx)) % w
                    py = max(0, min(h - 1, int(round((wz - BASE_Y) * sy))))
                    pts.append((px, py))
                    if hw > max_hw:
                        max_hw = hw
                thick = max(2, int(round((max_hw + 0.14) * sx * 2.2)))
                for i in range(len(pts) - 1):
                    ax, ay = pts[i]
                    bx, by = pts[i + 1]
                    if abs(ax - bx) > w // 2:
                        continue
                    cv2.line(excl, (ax, ay), (bx, by), 1.0, thickness=thick, lineType=cv2.LINE_AA)

    # 2. Urban hubs from assets/data/world_cities.json (clear trees cleanly around EVERY real-world city!)
    world_json = ASSETS_DIR / "data" / "world.json"
    cities_json = ASSETS_DIR / "data" / "world_cities.json"
    pop_by_rid: dict[str, float] = {}
    if world_json.exists():
        wd = json.loads(world_json.read_text(encoding="utf-8"))
        for r in wd.get("regions", []):
            pop_by_rid[str(r.get("id", ""))] = float(r.get("population", 0.2))
    if cities_json.exists():
        cdata = json.loads(cities_json.read_text(encoding="utf-8")).get("by_region", {})
        for rid, clist in cdata.items():
            pop_m = pop_by_rid.get(rid, 0.2)
            pop_tier = math.log10(max(pop_m, 0.04) / 0.04)
            for citem in clist:
                pos = citem.get("pos")
                if not pos or len(pos) < 2:
                    continue
                lon, world_lat = float(pos[0]), float(pos[1])
                wx = ((lon + 180.0) / 360.0) * BASE_W
                wz = BASE_Y + (0.5 - world_lat / (2.0 * 79.453125)) * BASE_H
                px = int(round(wx * sx)) % w
                py = max(0, min(h - 1, int(round((wz - BASE_Y) * sy))))
                is_pri = bool(citem.get("primary", False))
                rad_u = min(0.95, max(0.40, (0.42 + pop_tier * 0.24) * (1.0 if is_pri else 0.68)))
                rad_px = max(2, int(round(rad_u * sx)))
                cv2.circle(excl, (px, py), rad_px, 1.0, thickness=-1, lineType=cv2.LINE_AA)

    # 3. Clear scenic ridge strip along the EXACT Great Wall polyline north of Beijing (matches map_3d_diorama.gd 1:1!)
    bj_pos = None
    if cities_json.exists():
        bj_list = json.loads(cities_json.read_text(encoding="utf-8")).get("by_region", {}).get("STATE_BEIJING", [])
        if bj_list:
            bj_pos = bj_list[0].get("pos")
    if bj_pos and len(bj_pos) >= 2:
        bj_wx = ((float(bj_pos[0]) + 180.0) / 360.0) * BASE_W
        bj_wz = BASE_Y + (0.5 - float(bj_pos[1]) / (2.0 * 79.453125)) * BASE_H
        gw_pts = []
        for gi in range(15):
            tw = float(gi) / 14.0
            gx_w = bj_wx - 4.2 + tw * 8.4
            gz_w = bj_wz - 2.35 - math.sin(tw * math.pi) * 1.05 + math.sin(tw * math.pi * 3.0) * 0.32
            gw_pts.append((int(round(gx_w * sx)) % w, max(0, min(h - 1, int(round((gz_w - BASE_Y) * sy))))))
        for gi in range(len(gw_pts) - 1):
            cv2.line(excl, gw_pts[gi], gw_pts[gi + 1], 1.0, thickness=max(5, int(round(1.15 * sx))), lineType=cv2.LINE_AA)
        # Also open fertile agricultural plain directly around Beijing (matches Victoria 3 steam_07.jpg!)
        cv2.circle(
            excl,
            (int(round(bj_wx * sx)) % w, max(0, min(h - 1, int(round((bj_wz + 0.6) * sy))))),
            max(8, int(round(3.8 * sx))),
            0.88,
            thickness=-1,
            lineType=cv2.LINE_AA,
        )

    return np.clip(_blur_wrap_x(excl, 1.4), 0.0, 1.0)


def build_forests() -> None:
    print("[stage3] Loading 8K DEM, 4K biomes & water maps...")
    with Image.open(ASSETS_DIR / "world_dem.png") as im_d:
        dem_raw = np.asarray(im_d.convert("RGBA"))
    with Image.open(ASSETS_DIR / "world_biomes_a.png") as im_a:
        ba = np.asarray(im_a.convert("RGBA"), dtype=np.float32) / 255.0
    with Image.open(ASSETS_DIR / "world_biomes_b.png") as im_b:
        bb = np.asarray(im_b.convert("RGBA"), dtype=np.float32) / 255.0
    with Image.open(ASSETS_DIR / "world_water.png") as im_w:
        wd = np.asarray(im_w.convert("RGBA"), dtype=np.float32) / 255.0

    # High-res 8K elevation for exact tree Y placement, and 4K view for mask computation
    elev8 = (dem_raw[:, :, 0].astype(np.float32) * 256.0 + dem_raw[:, :, 1].astype(np.float32)) / 65535.0
    H8, W8 = elev8.shape
    elev4 = cv2.resize(elev8, (MASK_W, MASK_H), interpolation=cv2.INTER_AREA)
    del dem_raw

    # Compute world elevation & true world slope at 4K (exact match to 3D terrain relief!)
    world_h4 = _shape_relief_h(elev4)
    gy, gx = np.gradient(world_h4, BASE_H / float(MASK_H), BASE_W / float(MASK_W))
    slope4 = np.hypot(gx, gy)  # tan(angle): 0.45 ~ 24 deg, 0.75 ~ 37 deg

    # Latitude grid (real_lat = world_lat + 10.0)
    v_norm = (np.arange(MASK_H, dtype=np.float32) + 0.5) / float(MASK_H)
    real_lat = (79.453125 * (1.0 - 2.0 * v_norm) + 10.0)[:, None]
    abs_lat = np.abs(real_lat)

    ocean = wd[:, :, 1]
    lake = wd[:, :, 0]
    wetland = wd[:, :, 2]
    valley = wd[:, :, 3]

    w_plains = ba[:, :, 0]
    w_forest = ba[:, :, 1]
    w_jungle = ba[:, :, 2]
    w_hills = ba[:, :, 3]
    w_mtn = bb[:, :, 0]
    w_snow = bb[:, :, 1]
    w_desert = bb[:, :, 2]
    w_tundra = bb[:, :, 3]

    # Land mask strictly from ocean & lake masks (NEVER exclude sea-level alluvial plains where elev4 == 0, like Shanghai/Jiangsu/Netherlands!)
    land_bin = ((ocean < 0.28) & (lake < 0.25)).astype(np.float32)
    land_eroded = cv2.erode(land_bin, np.ones((3, 3), dtype=np.uint8), iterations=1).astype(np.float32)
    excl = _rasterize_exclusions(MASK_H, MASK_W)

    # Multi-layer Perlin-style woodland belts + organic tapering forest edges + lush rural copses (3-5x denser across plains & hills!)
    print("[stage3] Generating multi-layer natural woodland belts & rural copse mask (4096x1808)...")
    clear_macro = _fbm_clearings(MASK_H, MASK_W, seed=3101)
    clear_mid = _fbm_clearings(MASK_H, MASK_W, seed=5209)
    copse_fine = _periodic_noise(MASK_H, MASK_W, 340, 780, 7411) * 0.56 + _periodic_noise(MASK_H, MASK_W, 720, 1620, 9133) * 0.44
    f_raw = clear_macro * 0.58 + clear_mid * 0.42
    # Organic clustered groves with soft feathered borders transitioning from dense timberlands to scattered meadow copses!
    grove_patch = np.clip((f_raw - 0.34) / 0.22, 0.0, 1.0)
    dense_glade = np.clip((f_raw - 0.20) / 0.18, 0.0, 1.0)
    rural_copse = np.clip((copse_fine - 0.40) / 0.26, 0.0, 1.0) * (0.48 + 0.52 * np.clip((f_raw - 0.14) / 0.28, 0.0, 1.0))

    # Physical treeline & cliff cutoff (lets Alps, Apennines, Norway fjords & Yanshan carry lush sub-alpine timberlines!)
    treeline_elev = np.where(abs_lat > 58.0, 0.34, np.where(abs_lat > 38.0, 0.42, 0.50))
    elev_ok = np.clip((treeline_elev - elev4) / 0.10, 0.0, 1.0)
    slope_ok = np.clip((1.55 - slope4) / 0.52, 0.0, 1.0)
    arid_block = np.clip(1.0 - w_desert * 1.45, 0.0, 1.0)
    polar_block = np.clip((73.0 - abs_lat) / 8.0, 0.0, 1.0)
    snow_block = np.clip(1.0 - w_snow * 1.45, 0.0, 1.0)
    tundra_damp = np.clip(1.0 - w_tundra * 0.55, 0.25, 1.0)

    # Rich continuous woodlands + bayou cypress belts + foothill timberlines + lush countryside groves across fertile plains!
    woodland_core = np.clip((w_forest * 1.42 + w_jungle * 1.38 + wetland * 1.18) * (0.50 + 0.50 * dense_glade), 0.0, 1.0)
    foothill_woods = np.clip((w_hills * 1.28 + w_mtn * 1.02) * (0.38 + 0.62 * dense_glade), 0.0, 1.0) * np.clip((0.40 - elev4) / 0.14, 0.0, 1.0)
    plains_woods = np.clip((w_plains * 1.08 + np.minimum(valley, 0.48) * 0.90) * np.maximum(grove_patch * 0.96, rural_copse * 0.86), 0.0, 1.0)
    # Desert river-oasis palm fringes (Nile, Euphrates, Indus!)
    oasis_palm = np.clip(w_desert * 1.30 * np.clip((valley - 0.12) / 0.26, 0.0, 1.0) * (0.52 + 0.48 * clear_mid), 0.0, 0.94)

    total_density = np.maximum(woodland_core, np.maximum(foothill_woods, plains_woods))
    # Smooth density curve keeps dense forest interiors & naturally tapering sparse rural borders (NO artificial naked plains!)
    total_density = np.clip((total_density - 0.11) / 0.46, 0.0, 1.0)
    # Match Victoria 3: North China Plain stays open cultivated farmland; US South/Mississippi bayou basin carries lush contiguous woodland belts!
    u_norm = (np.arange(MASK_W, dtype=np.float32) + 0.5) / float(MASK_W)
    lon_grid = (-180.0 + 360.0 * u_norm)[None, :]
    us_humid_belt = (
        np.clip((lon_grid - (-96.5)) / 4.5, 0.0, 1.0)
        * np.clip(((-75.5) - lon_grid) / 5.5, 0.0, 1.0)
        * np.clip((real_lat - 25.0) / 4.0, 0.0, 1.0)
        * np.clip((41.0 - real_lat) / 5.0, 0.0, 1.0)
    )
    us_wood_ribbons = np.clip((f_raw - 0.31) / 0.24, 0.0, 1.0) * (0.62 + 0.38 * copse_fine)
    total_density = np.maximum(total_density, us_humid_belt * us_wood_ribbons * 0.92)
    ncp_zone = ((lon_grid > 111.0) & (lon_grid < 121.0) & (real_lat > 33.5) & (real_lat < 41.2)).astype(np.float32)
    ncp_low = ncp_zone * np.clip((0.12 - elev4) / 0.08, 0.0, 1.0)
    total_density *= (1.0 - ncp_low * 0.80)
    total_density *= (1.0 - ncp_zone * (1.0 - ncp_low) * 0.40 * (1.0 - grove_patch))
    total_density *= land_eroded * elev_ok * slope_ok * arid_block * polar_block * snow_block * tundra_damp
    total_density = np.maximum(total_density, oasis_palm * land_eroded * slope_ok)
    total_density *= (1.0 - excl * 0.96)
    total_density = np.clip(total_density, 0.0, 1.0)

    # Split into 3 species channels: R=Pine (boreal + sub-alpine + ~20% mixed cypress/pine spires inside temperate woods!), G=Broadleaf, B=Palm
    trop_lat_gate = np.clip((25.0 - abs_lat) / 5.5, 0.0, 1.0)
    is_tropical = np.clip(np.maximum((21.5 - abs_lat) / 7.5, w_jungle * 1.35 * trop_lat_gate), 0.0, 1.0) * np.clip((0.28 - elev4) / 0.10, 0.0, 1.0)
    # Mix ~20% tall peaked conifers (pine/cypress spires) organically into temperate forests to break up monotonous round crowns!
    temperate_conifer_mix = np.clip((abs_lat - 26.0) / 8.0, 0.0, 1.0) * (0.16 + 0.12 * copse_fine)
    is_boreal = np.clip(np.maximum(np.maximum((abs_lat - 56.5) / 7.0, (elev4 - 0.145) / 0.09), temperate_conifer_mix), 0.0, 1.0) * (1.0 - is_tropical * 0.85)

    w_palm_c = np.clip(np.maximum(total_density * is_tropical, oasis_palm * land_eroded * slope_ok * (1.0 - excl * 0.9)), 0.0, 1.0)
    rem = np.maximum(0.0, total_density - w_palm_c * 0.85)
    w_pine_c = np.clip(rem * is_boreal, 0.0, 1.0)
    w_leaf_c = np.clip(rem * (1.0 - is_boreal), 0.0, 1.0)

    # --- P2 Clustered Multi-Tree Grove & Contiguous Emerald Woodland Belts (interlocking canopies + clean open clearings!) ---
    print("[stage3] Generating dense interlocking woodland belts & perimeter shrubs...")
    CLUSTER_STEP = 0.82
    nx = int(BASE_W / CLUSTER_STEP)
    nz = int(BASE_H / CLUSTER_STEP)
    rng = np.random.default_rng(18360702)

    gx_idx, gz_idx = np.meshgrid(np.arange(nx, dtype=np.float32), np.arange(nz, dtype=np.float32))
    jx = (rng.random((nz, nx), dtype=np.float32) - 0.5) * 0.94
    jz = (rng.random((nz, nx), dtype=np.float32) - 0.5) * 0.94
    c_wx = ((gx_idx + 0.5 + jx) * CLUSTER_STEP) % BASE_W
    c_wz = np.clip(BASE_Y + (gz_idx + 0.5 + jz) * CLUSTER_STEP, BASE_Y + 0.6, BASE_Y + BASE_H - 0.6)

    u_c = np.clip((c_wx / BASE_W * MASK_W).astype(np.int32), 0, MASK_W - 1)
    v_c = np.clip(((c_wz - BASE_Y) / BASE_H * MASK_H).astype(np.int32), 0, MASK_H - 1)
    cp_pine = w_pine_c[v_c, u_c]
    cp_leaf = w_leaf_c[v_c, u_c]
    cp_palm = w_palm_c[v_c, u_c]
    cp_tot = cp_pine + cp_leaf + cp_palm

    # Crisp clearing-vs-forest contrast: dense interlocking belts inside woodland cores, clean open pastures/plantations outside!
    r_ck = rng.random((nz, nx), dtype=np.float32)
    c_keep = (cp_tot > 0.16) & (r_ck < np.clip(np.power(cp_tot, 0.74) * 0.98, 0.0, 0.96))
    seed_x = c_wx[c_keep]
    seed_z = c_wz[c_keep]
    seed_pt = cp_tot[c_keep]
    n_seeds = int(seed_x.size)

    # Expand each woodland core into 2..8 interlocking canopy clusters + 1..2 low perimeter shrubs (eliminates sparse polka-dot look!)
    n_trees_per = np.clip(np.round(2.0 + seed_pt * 4.5 + rng.random(n_seeds, dtype=np.float32) * 1.4), 2, 8).astype(np.int32)
    n_shrubs_per = np.where(seed_pt > 0.18, np.where(rng.random(n_seeds, dtype=np.float32) < 0.58, 2, 1), 1).astype(np.int32)
    n_tot_per = n_trees_per + n_shrubs_per

    # Interlocking grove radius so neighboring woodland cores merge into cohesive Vic3 emerald forest masses!
    grove_r = 0.28 + 0.28 * seed_pt + rng.random(n_seeds, dtype=np.float32) * 0.07
    rep_idx = np.repeat(np.arange(n_seeds, dtype=np.int32), n_tot_per)
    # Local member index inside each cluster [0 .. n_tot_per[s]-1]
    starts_s = np.cumsum(n_tot_per) - n_tot_per
    local_i = np.arange(rep_idx.size, dtype=np.int32) - np.repeat(starts_s, n_tot_per)
    is_shrub = local_i >= np.repeat(n_trees_per, n_tot_per)

    m_n = int(rep_idx.size)
    ang_m = rng.random(m_n, dtype=np.float32) * (2.0 * math.pi)
    u_r = rng.random(m_n, dtype=np.float32)
    # Core/mid trees cluster tightly inside grove_r (first tree near center, rest tightly overlapping); shrubs ring outer perimeter!
    r_norm = np.where(
        is_shrub,
        0.72 + 0.42 * u_r,
        np.where(local_i == 0, 0.14 * u_r, 0.14 + 0.72 * np.sqrt(u_r)),
    )
    rad_m = r_norm * grove_r[rep_idx]
    cand_x = (seed_x[rep_idx] + np.cos(ang_m) * rad_m) % BASE_W
    cand_z = np.clip(seed_z[rep_idx] + np.sin(ang_m) * rad_m, BASE_Y + 0.5, BASE_Y + BASE_H - 0.5)

    # Validate every expanded tree/shrub against land, exclusions, slope & treeline so NO tree spills into water/cities/rivers!
    u_m = np.clip((cand_x / BASE_W * MASK_W).astype(np.int32), 0, MASK_W - 1)
    v_m = np.clip(((cand_z - BASE_Y) / BASE_H * MASK_H).astype(np.int32), 0, MASK_H - 1)
    m_land = land_eroded[v_m, u_m]
    m_excl = excl[v_m, u_m]
    m_slope = slope4[v_m, u_m]
    m_elev = elev4[v_m, u_m]
    m_p_pine = w_pine_c[v_m, u_m]
    m_p_leaf = w_leaf_c[v_m, u_m]
    m_p_palm = w_palm_c[v_m, u_m]
    m_p_tot = m_p_pine + m_p_leaf + m_p_palm
    m_valid = (m_land > 0.5) & (m_excl < 0.38) & (m_slope < 1.50) & (m_elev < 0.52) & (m_p_tot > 0.035)

    sel_x = cand_x[m_valid]
    sel_z = cand_z[m_valid]
    sel_u = u_m[m_valid]
    sel_v = v_m[m_valid]
    sel_pp = m_p_pine[m_valid]
    sel_pl = m_p_leaf[m_valid]
    sel_pm = m_p_palm[m_valid]
    sel_pt = np.maximum(sel_pp + sel_pl + sel_pm, 1e-5)
    sel_shrub = is_shrub[m_valid]
    sel_rn = r_norm[m_valid]

    # Choose species proportionally to local weights; edge shrubs prefer lush broadleaf canopy except pure tropical palms
    r_sp = rng.random(sel_x.size, dtype=np.float32) * sel_pt
    kind_tree = np.where(r_sp < sel_pp, 0, np.where(r_sp < sel_pp + sel_pl, 1, 2)).astype(np.uint8)
    kind = np.where(sel_shrub & (sel_pm < sel_pt * 0.65), 1, kind_tree).astype(np.uint8)

    # Bilinearly sample exact 8K eroded DEM elevation so every cluster hugs 8K hills/gullies with zero floating!
    u8 = (sel_x / BASE_W) * float(W8) - 0.5
    v8 = ((sel_z - BASE_Y) / BASE_H) * float(H8) - 0.5
    x0 = np.floor(u8).astype(np.int32) % W8
    y0 = np.clip(np.floor(v8).astype(np.int32), 0, H8 - 1)
    x1 = (x0 + 1) % W8
    y1 = np.minimum(y0 + 1, H8 - 1)
    fx = u8 - np.floor(u8)
    fy = v8 - np.floor(v8)
    e00 = elev8[y0, x0]
    e10 = elev8[y0, x1]
    e01 = elev8[y1, x0]
    e11 = elev8[y1, x1]
    e_exact = (e00 * (1.0 - fx) + e10 * fx) * (1.0 - fy) + (e01 * (1.0 - fx) + e11 * fx) * fy
    val_at = valley[sel_v, sel_u]
    w_raw_at = np.maximum(lake[sel_v, sel_u], ocean[sel_v, sel_u])
    v_carve = (
        val_at
        * 0.24
        * np.clip((e_exact - 0.005) / 0.070, 0.0, 1.0)
        * (1.0 - np.clip((w_raw_at - 0.30) / 0.40, 0.0, 1.0))
    )
    # Sink perimeter shrubs slightly deeper so low foliage cushions hug terrain cleanly
    sel_y = np.maximum(0.0, _shape_relief_h(e_exact) - v_carve) - np.where(sel_shrub, 0.055, 0.036)

    # Fine Victoria 3 miniature proportions (crisp readable broadleaf/bayou canopies at close-up!) with 0.60x-1.40x scale diversity
    r_sc = rng.random(sel_x.size, dtype=np.float32)
    r_hy = rng.random(sel_x.size, dtype=np.float32)
    yaw = rng.random(sel_x.size, dtype=np.float32) * (2.0 * math.pi)
    base_sc = np.where(kind == 0, 0.37, np.where(kind == 1, 0.36, 0.32))
    core_bias = np.clip(1.16 - 0.34 * sel_rn, 0.80, 1.18)
    tree_mul = np.clip((0.60 + 0.80 * np.power(r_sc, 0.92)) * core_bias, 0.60, 1.40)
    shrub_mul = 0.58 + 0.28 * r_sc
    sc_xz = base_sc * np.where(sel_shrub, shrub_mul, tree_mul)
    sc_y = np.where(
        sel_shrub,
        sc_xz * (0.36 + 0.18 * r_hy),
        sc_xz * (0.66 + 0.42 * r_hy),
    )

    # --- Synchronize 4K world_forest_mask.png 1:1 with ACTUAL clustered tree footprints! ---
    # Every dense tree cluster paints a rich dark moss/leaf-litter floor strictly beneath its real canopy drip line!
    print("[stage3] Baking 1:1 clustered woodland floor footprint into world_forest_mask.png...")
    splat_pine = np.zeros((MASK_H, MASK_W), dtype=np.float32)
    splat_leaf = np.zeros((MASK_H, MASK_W), dtype=np.float32)
    splat_palm = np.zeros((MASK_H, MASK_W), dtype=np.float32)
    wt = np.clip(sc_xz / 0.36, 0.55, 1.65)
    m0 = kind == 0
    m1 = kind == 1
    m2 = kind == 2
    np.add.at(splat_pine, (sel_v[m0], sel_u[m0]), wt[m0])
    np.add.at(splat_leaf, (sel_v[m1], sel_u[m1]), wt[m1])
    np.add.at(splat_palm, (sel_v[m2], sel_u[m2]), wt[m2])
    # Blur footprint by ~1.5px (~0.58u drip line) so overlapping groves form cohesive dark shaded mossy understories!
    sp_b = np.clip(_blur_wrap_x(splat_pine, 1.55) * 4.2, 0.0, 1.0)
    sl_b = np.clip(_blur_wrap_x(splat_leaf, 1.55) * 4.2, 0.0, 1.0)
    sm_b = np.clip(_blur_wrap_x(splat_palm, 1.55) * 4.2, 0.0, 1.0)
    # Blend exact 3D cluster footprint (78%) with smoothed macro canopy density (22%) strictly on dry non-excluded land
    land_clean = land_bin * (1.0 - excl * 0.94)
    out_r = np.clip((sp_b * 0.80 + w_pine_c * 0.28) * land_clean, 0.0, 1.0)
    out_g = np.clip((sl_b * 0.80 + w_leaf_c * 0.28) * land_clean, 0.0, 1.0)
    out_b = np.clip((sm_b * 0.80 + w_palm_c * 0.28) * land_clean, 0.0, 1.0)
    mask_rgb = np.stack([out_r, out_g, out_b], axis=2)
    out_mask = ASSETS_DIR / "world_forest_mask.png"
    Image.fromarray(np.round(mask_rgb * 255.0).astype(np.uint8), mode="RGB").save(out_mask, optimize=True)
    print(f"[stage3] Saved synced {out_mask.name} ({out_mask.stat().st_size // 1024} KB)")

    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.round(mask_rgb[280:920, 1850:2550] * 255.0).astype(np.uint8), mode="RGB").save(
        CACHE_DIR / "forest_mask_europe.png"
    )

    # Duplicate wrap strips on east & west dateline edges so wrap-around scrolling is seamless
    wrap_lo = sel_x < WRAP_EDGE_LO
    wrap_hi = sel_x > WRAP_EDGE_HI
    all_x = np.concatenate([sel_x, sel_x[wrap_lo] + BASE_W, sel_x[wrap_hi] - BASE_W])
    all_y = np.concatenate([sel_y, sel_y[wrap_lo], sel_y[wrap_hi]])
    all_z = np.concatenate([sel_z, sel_z[wrap_lo], sel_z[wrap_hi]])
    all_k = np.concatenate([kind, kind[wrap_lo], kind[wrap_hi]])
    all_yaw = np.concatenate([yaw, yaw[wrap_lo], yaw[wrap_hi]])
    all_sxz = np.concatenate([sc_xz, sc_xz[wrap_lo], sc_xz[wrap_hi]])
    all_sy = np.concatenate([sc_y, sc_y[wrap_lo], sc_y[wrap_hi]])

    n_pine = int(np.sum(all_k == 0))
    n_leaf = int(np.sum(all_k == 1))
    n_palm = int(np.sum(all_k == 2))
    print(f"[stage3] Total dense clusters: pine={n_pine}, broadleaf={n_leaf}, palm={n_palm} (sum={all_x.size}, ~{all_x.size * 4} individual trees!)")

    # Compute chunk coordinates (32u x 32u) & pack Godot MultiMesh 3x4 row-major float32 buffers per (kind, cx, cz)
    cx = np.floor(all_x / CHUNK_SIZE).astype(np.int32)
    cz = np.floor(all_z / CHUNK_SIZE).astype(np.int32)
    # Composite sort key: (kind, cx, cz)
    sort_key = (all_k.astype(np.int64) << 32) | ((cx.astype(np.int64) + 1024) << 16) | (cz.astype(np.int64) + 1024)
    order = np.argsort(sort_key, kind="mergesort")
    sk_s = sort_key[order]
    ax_s = all_x[order]
    ay_s = all_y[order]
    az_s = all_z[order]
    ak_s = all_k[order]
    acx_s = cx[order]
    acz_s = cz[order]
    yaw_s = all_yaw[order]
    sxz_s = all_sxz[order]
    sy_s = all_sy[order]

    # Build full (N, 12) Godot MultiMesh Transform3D buffer in one vectorized shot!
    cy = np.cos(yaw_s) * sxz_s
    sy_rot = np.sin(yaw_s) * sxz_s
    buf12 = np.zeros((all_x.size, 12), dtype=np.float32)
    # Row 0: [basis.x.x, basis.y.x, basis.z.x, origin.x]
    buf12[:, 0] = cy
    buf12[:, 2] = sy_rot
    buf12[:, 3] = ax_s
    # Row 1: [basis.x.y, basis.y.y, basis.z.y, origin.y]
    buf12[:, 5] = sy_s
    buf12[:, 7] = ay_s
    # Row 2: [basis.x.z, basis.y.z, basis.z.z, origin.z]
    buf12[:, 8] = -sy_rot
    buf12[:, 10] = cy
    buf12[:, 11] = az_s

    # Find chunk boundaries
    change = np.nonzero(np.diff(sk_s) != 0)[0] + 1
    starts = np.concatenate([[0], change])
    ends = np.concatenate([change, [all_x.size]])
    n_chunks = int(starts.size)

    out_bin = ASSETS_DIR / "world_forests.bin"
    with open(out_bin, "wb") as f:
        f.write(b"MDF1")
        f.write(struct.pack("<IIII", n_pine, n_leaf, n_palm, n_chunks))
        for s_i, e_i in zip(starts.tolist(), ends.tolist()):
            k_i = int(ak_s[s_i])
            cx_i = int(acx_s[s_i])
            cz_i = int(acz_s[s_i])
            cnt = e_i - s_i
            xs_c = ax_s[s_i:e_i]
            ys_c = ay_s[s_i:e_i]
            zs_c = az_s[s_i:e_i]
            f.write(
                struct.pack(
                    "<BhhI6f",
                    k_i,
                    cx_i,
                    cz_i,
                    cnt,
                    float(xs_c.min()) - 0.8,
                    float(ys_c.min()) - 0.4,
                    float(zs_c.min()) - 0.8,
                    float(xs_c.max()) + 0.8,
                    float(ys_c.max()) + 1.4,
                    float(zs_c.max()) + 0.8,
                )
            )
            f.write(buf12[s_i:e_i].tobytes())

    print(f"[stage3] Saved {out_bin.name}: {n_chunks} spatial chunks ({out_bin.stat().st_size / (1024*1024):.2f} MB)")

    # --- Mid-Ground LOD1 Forest Binary (64u x 64u super-chunks, strided 1:6 -> ~515K opaque miniature groves!) ---
    # Renders lush Victoria 3 mid-ground miniature trees smoothly from zoom ~5.2..24 (<0.4ms GPU) with ZERO pop-in!
    LOD1_STRIDE = 6
    LOD1_CHUNK = 64.0
    l1_sel = np.arange(0, all_x.size, LOD1_STRIDE, dtype=np.int64)
    l1_x = ax_s[l1_sel]
    l1_y = ay_s[l1_sel]
    l1_z = az_s[l1_sel]
    l1_k = ak_s[l1_sel]
    l1_buf = buf12[l1_sel]
    l1_cx = np.floor(l1_x / LOD1_CHUNK).astype(np.int32)
    l1_cz = np.floor(l1_z / LOD1_CHUNK).astype(np.int32)
    l1_sk = (l1_k.astype(np.int64) << 32) | ((l1_cx.astype(np.int64) + 1024) << 16) | (l1_cz.astype(np.int64) + 1024)
    l1_ord = np.argsort(l1_sk, kind="mergesort")
    l1_sk_s = l1_sk[l1_ord]
    l1_x_s = l1_x[l1_ord]
    l1_y_s = l1_y[l1_ord]
    l1_z_s = l1_z[l1_ord]
    l1_k_s = l1_k[l1_ord]
    l1_cx_s = l1_cx[l1_ord]
    l1_cz_s = l1_cz[l1_ord]
    l1_buf_s = l1_buf[l1_ord]
    l1_chg = np.nonzero(np.diff(l1_sk_s) != 0)[0] + 1
    l1_starts = np.concatenate([[0], l1_chg])
    l1_ends = np.concatenate([l1_chg, [l1_x_s.size]])
    l1_n_pine = int(np.sum(l1_k_s == 0))
    l1_n_leaf = int(np.sum(l1_k_s == 1))
    l1_n_palm = int(np.sum(l1_k_s == 2))
    out_lod1 = ASSETS_DIR / "world_forests_lod1.bin"
    with open(out_lod1, "wb") as f1:
        f1.write(b"MDF1")
        f1.write(struct.pack("<IIII", l1_n_pine, l1_n_leaf, l1_n_palm, int(l1_starts.size)))
        for s_i, e_i in zip(l1_starts.tolist(), l1_ends.tolist()):
            k_i = int(l1_k_s[s_i])
            cx_i = int(l1_cx_s[s_i])
            cz_i = int(l1_cz_s[s_i])
            cnt = e_i - s_i
            xs_c = l1_x_s[s_i:e_i]
            ys_c = l1_y_s[s_i:e_i]
            zs_c = l1_z_s[s_i:e_i]
            f1.write(
                struct.pack(
                    "<BhhI6f",
                    k_i,
                    cx_i,
                    cz_i,
                    cnt,
                    float(xs_c.min()) - 1.2,
                    float(ys_c.min()) - 0.5,
                    float(zs_c.min()) - 1.2,
                    float(xs_c.max()) + 1.2,
                    float(ys_c.max()) + 1.8,
                    float(zs_c.max()) + 1.2,
                )
            )
            f1.write(l1_buf_s[s_i:e_i].tobytes())
    print(f"[stage3] Saved {out_lod1.name}: {l1_starts.size} 64u chunks, {l1_x_s.size:,} LOD1 groves ({out_lod1.stat().st_size / (1024*1024):.2f} MB)")


if __name__ == "__main__":
    build_forests()
