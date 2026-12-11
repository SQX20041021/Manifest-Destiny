"""Stage 3B Geological 3D Outcrops Pipeline: Pre-Chunked Mountain Crags, Cliff Slabs & Talus Boulders.

Generates ``assets/world_rocks.bin`` (MDRK binary: 32u x 32u pre-chunked MultiMesh float32 transform
buffers) placing 3 sculpted 3D geological rock formations physically onto steep mountain ridges,
escarpments, fjords, foothills, and desert mesas so close-up terrain breaks free of 2.5D heightfield
smoothness just like Victoria 3's 3D mountain cliff props!

Kinds:
  0 = prop_alpine_crag  (jagged high-ridge granite/slate spires & crest outcrops)
  1 = prop_cliff_slab   (slope-aligned protruding stratified cliff faces on steep mountain flanks & fjords)
  2 = prop_hill_boulder (talus scree boulders & rocky foothill/coastline outcrops)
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
    e = np.clip(elev, 0.0, 1.0)
    return (e * 0.30 + np.power(e, 1.32) * 0.70) * MAX_RELIEF_H


def _rasterize_exclusions(h: int, w: int) -> np.ndarray:
    """Keep 3D rock crags cleanly off rivers, cities, and major roads."""
    excl = np.zeros((h, w), dtype=np.float32)
    sx = float(w) / BASE_W
    sy = float(h) / BASE_H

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
                thick = max(3, int(round((max_hw + 0.18) * sx * 2.4)))
                for i in range(len(pts) - 1):
                    ax, ay = pts[i]
                    bx, by = pts[i + 1]
                    if abs(ax - bx) > w // 2:
                        continue
                    cv2.line(excl, (ax, ay), (bx, by), 1.0, thickness=thick, lineType=cv2.LINE_AA)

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
                rad_u = min(2.2, max(0.85, (0.90 + pop_tier * 0.52) * (1.0 if is_pri else 0.72)))
                rad_px = max(3, int(round(rad_u * sx)))
                cv2.circle(excl, (px, py), rad_px, 1.0, thickness=-1, lineType=cv2.LINE_AA)

    return np.clip(excl, 0.0, 1.0)


def build_rocks() -> None:
    print("[stage3b] Loading 8K DEM, biomes & water maps for 3D cliff/crag outcrops...")
    with Image.open(ASSETS_DIR / "world_dem.png") as im_d:
        dem_raw = np.asarray(im_d.convert("RGBA"))
    with Image.open(ASSETS_DIR / "world_biomes_a.png") as im_a:
        ba = np.asarray(im_a.convert("RGBA"), dtype=np.float32) / 255.0
    with Image.open(ASSETS_DIR / "world_biomes_b.png") as im_b:
        bb = np.asarray(im_b.convert("RGBA"), dtype=np.float32) / 255.0
    with Image.open(ASSETS_DIR / "world_water.png") as im_w:
        wd = np.asarray(im_w.convert("RGBA"), dtype=np.float32) / 255.0

    elev8 = (dem_raw[:, :, 0].astype(np.float32) * 256.0 + dem_raw[:, :, 1].astype(np.float32)) / 65535.0
    ridge8 = dem_raw[:, :, 3].astype(np.float32) / 255.0
    H8, W8 = elev8.shape
    elev4 = cv2.resize(elev8, (MASK_W, MASK_H), interpolation=cv2.INTER_AREA)
    ridge4 = cv2.resize(ridge8, (MASK_W, MASK_H), interpolation=cv2.INTER_AREA)
    del dem_raw

    world_h4 = _shape_relief_h(elev4)
    gy, gx = np.gradient(world_h4, BASE_H / float(MASK_H), BASE_W / float(MASK_W))
    slope4 = np.hypot(gx, gy)  # tan(angle): 0.6 ~ 31 deg, 1.0 ~ 45 deg
    aspect4 = np.arctan2(-gx, -gy)  # downslope facing yaw

    # Convex ridge curvature detector (positive on sharp mountain crests & spurs, negative in valley troughs!)
    blur_h = cv2.GaussianBlur(world_h4, (0, 0), sigmaX=2.2, sigmaY=2.2)
    convex4 = np.clip((world_h4 - blur_h) * 3.8, -1.0, 1.0)

    ocean = wd[:, :, 1]
    lake = wd[:, :, 0]
    valley = wd[:, :, 3]
    w_hills = ba[:, :, 3]
    w_mtn = bb[:, :, 0]
    w_desert = bb[:, :, 2]

    land_ok = ((ocean < 0.25) & (lake < 0.22) & (elev4 > 0.002)).astype(np.float32)
    land_eroded = cv2.erode(land_ok, np.ones((3, 3), dtype=np.uint8), iterations=1).astype(np.float32)
    # Detect rocky coastal cliff-skirt rim (1-4 px inland from ocean) so low-elevation headlands also get grounded talus scree!
    coast_near = (cv2.dilate((ocean > 0.35).astype(np.uint8), np.ones((7, 7), dtype=np.uint8), iterations=1) > 0).astype(np.float32) * ((ocean < 0.22) & (lake < 0.20)).astype(np.float32)
    excl = _rasterize_exclusions(MASK_H, MASK_W)
    clear_ok = land_eroded * (1.0 - excl)
    coast_clear_ok = coast_near * (1.0 - excl)

    rng = np.random.default_rng(18360919)

    def _sample_elev8(xs: np.ndarray, zs: np.ndarray) -> np.ndarray:
        u8 = (xs / BASE_W) * float(W8) - 0.5
        v8 = ((zs - BASE_Y) / BASE_H) * float(H8) - 0.5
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
        return (e00 * (1.0 - fx) + e10 * fx) * (1.0 - fy) + (e01 * (1.0 - fx) + e11 * fx) * fy

    all_x_list, all_y_list, all_z_list = [], [], []
    all_k_list, all_yaw_list, all_sxz_list, all_sy_list = [], [], [], []
    all_tilt_x_list, all_tilt_z_list = [], []

    # --- 1. Low Stratified Alpine Bedrock Ledges (Kind 0) embedded flush along mountain ridges (NEVER protruding blobs!) ---
    STEP_CRAG = 1.65
    nx0, nz0 = int(BASE_W / STEP_CRAG), int(BASE_H / STEP_CRAG)
    gxi, gzi = np.meshgrid(np.arange(nx0, dtype=np.float32), np.arange(nz0, dtype=np.float32))
    wx0 = ((gxi + 0.5 + (rng.random((nz0, nx0), dtype=np.float32) - 0.5) * 0.80) * STEP_CRAG) % BASE_W
    wz0 = np.clip(BASE_Y + (gzi + 0.5 + (rng.random((nz0, nx0), dtype=np.float32) - 0.5) * 0.80) * STEP_CRAG, BASE_Y + 0.8, BASE_Y + BASE_H - 0.8)
    u0 = np.clip((wx0 / BASE_W * MASK_W).astype(np.int32), 0, MASK_W - 1)
    v0 = np.clip(((wz0 - BASE_Y) / BASE_H * MASK_H).astype(np.int32), 0, MASK_H - 1)

    p_crag = (
        clear_ok[v0, u0]
        * np.clip((elev4[v0, u0] - 0.16) / 0.18, 0.0, 1.0)
        * np.clip((slope4[v0, u0] - 0.28) / 0.32, 0.0, 1.0)
        * np.clip((ridge4[v0, u0] * 0.80 + np.maximum(convex4[v0, u0], 0.0) * 0.55 - 0.48) / 0.45, 0.0, 1.0)
    )
    k0 = (p_crag > 0.34) & (rng.random((nz0, nx0), dtype=np.float32) < p_crag * 0.50)
    sx0, sz0 = wx0[k0], wz0[k0]
    e0 = _sample_elev8(sx0, sz0)
    # Bury deeply so stepped rock strata ledges emerge seamlessly out of the mountainside
    sy0 = _shape_relief_h(e0) - 0.10
    yaw0 = aspect4[v0[k0], u0[k0]] + (rng.random(sx0.size, dtype=np.float32) - 0.5) * 0.65
    sc0 = 0.36 + 0.28 * rng.random(sx0.size, dtype=np.float32)
    sy_sc0 = sc0 * (0.34 + 0.18 * rng.random(sx0.size, dtype=np.float32))

    all_x_list.append(sx0)
    all_y_list.append(sy0)
    all_z_list.append(sz0)
    all_k_list.append(np.zeros(sx0.size, dtype=np.uint8))
    all_yaw_list.append(yaw0)
    all_sxz_list.append(sc0)
    all_sy_list.append(sy_sc0)
    all_tilt_x_list.append(np.zeros(sx0.size, dtype=np.float32))
    all_tilt_z_list.append(np.zeros(sx0.size, dtype=np.float32))

    # --- 2. Steep Stratified Escarpment Ledges (Kind 1) subtly accentuating cliff faces & fjord walls ---
    STEP_CLIFF = 1.32
    nx1, nz1 = int(BASE_W / STEP_CLIFF), int(BASE_H / STEP_CLIFF)
    gxi1, gzi1 = np.meshgrid(np.arange(nx1, dtype=np.float32), np.arange(nz1, dtype=np.float32))
    wx1 = ((gxi1 + 0.5 + (rng.random((nz1, nx1), dtype=np.float32) - 0.5) * 0.80) * STEP_CLIFF) % BASE_W
    wz1 = np.clip(BASE_Y + (gzi1 + 0.5 + (rng.random((nz1, nx1), dtype=np.float32) - 0.5) * 0.80) * STEP_CLIFF, BASE_Y + 0.8, BASE_Y + BASE_H - 0.8)
    u1 = np.clip((wx1 / BASE_W * MASK_W).astype(np.int32), 0, MASK_W - 1)
    v1 = np.clip(((wz1 - BASE_Y) / BASE_H * MASK_H).astype(np.int32), 0, MASK_H - 1)

    sl1 = slope4[v1, u1]
    p_cliff = (
        clear_ok[v1, u1]
        * np.clip((sl1 - 0.38) / 0.32, 0.0, 1.0)
        * np.clip((elev4[v1, u1] - 0.06) / 0.09, 0.0, 1.0)
        * (0.55 + 0.45 * np.clip(w_mtn[v1, u1] + w_hills[v1, u1] * 0.7 + w_desert[v1, u1] * 0.6, 0.0, 1.0))
    )
    k1 = (p_cliff > 0.32) & (rng.random((nz1, nx1), dtype=np.float32) < p_cliff * 0.48)
    sx1, sz1 = wx1[k1], wz1[k1]
    e1 = _sample_elev8(sx1, sz1)
    sy1 = _shape_relief_h(e1) - 0.12
    yaw1 = aspect4[v1[k1], u1[k1]] + (rng.random(sx1.size, dtype=np.float32) - 0.5) * 0.36
    sc1 = 0.38 + 0.28 * rng.random(sx1.size, dtype=np.float32)
    sy_sc1 = sc1 * (0.36 + 0.18 * rng.random(sx1.size, dtype=np.float32))

    all_x_list.append(sx1)
    all_y_list.append(sy1)
    all_z_list.append(sz1)
    all_k_list.append(np.ones(sx1.size, dtype=np.uint8))
    all_yaw_list.append(yaw1)
    all_sxz_list.append(sc1)
    all_sy_list.append(sy_sc1)
    all_tilt_x_list.append(np.zeros(sx1.size, dtype=np.float32))
    all_tilt_z_list.append(np.zeros(sx1.size, dtype=np.float32))

    # --- 3. Fine Foothill Scree, Cliff-Foot Talus & Coastal Headland Boulder Clusters (Kind 2) ---
    STEP_BLD = 0.96
    nx2, nz2 = int(BASE_W / STEP_BLD), int(BASE_H / STEP_BLD)
    gxi2, gzi2 = np.meshgrid(np.arange(nx2, dtype=np.float32), np.arange(nz2, dtype=np.float32))
    wx2 = ((gxi2 + 0.5 + (rng.random((nz2, nx2), dtype=np.float32) - 0.5) * 0.84) * STEP_BLD) % BASE_W
    wz2 = np.clip(BASE_Y + (gzi2 + 0.5 + (rng.random((nz2, nx2), dtype=np.float32) - 0.5) * 0.84) * STEP_BLD, BASE_Y + 0.8, BASE_Y + BASE_H - 0.8)
    u2 = np.clip((wx2 / BASE_W * MASK_W).astype(np.int32), 0, MASK_W - 1)
    v2 = np.clip(((wz2 - BASE_Y) / BASE_H * MASK_H).astype(np.int32), 0, MASK_H - 1)

    sl2 = slope4[v2, u2]
    # Include foothill slope-inflection feet (sl2 = 0.14..0.55) + coastal cliff shoulders so heightmap fold lines are broken up with 3D rocks!
    foothill_p = (
        clear_ok[v2, u2]
        * np.clip((sl2 - 0.14) / 0.28, 0.0, 1.0)
        * np.clip((1.35 - sl2) / 0.45, 0.35, 1.0)
        * (0.42 + 0.58 * np.clip(w_hills[v2, u2] + w_mtn[v2, u2] + w_desert[v2, u2] * 0.5, 0.0, 1.0))
        * (1.0 - np.clip(valley[v2, u2] * 1.4, 0.0, 0.85))
    )
    coast_scree_p = coast_clear_ok[v2, u2] * np.clip(0.32 + sl2 * 1.15, 0.0, 0.82) * (1.0 - np.clip(valley[v2, u2] * 1.6, 0.0, 0.90))
    p_bld = np.maximum(foothill_p, coast_scree_p * 0.65)
    k2 = (p_bld > 0.24) & (rng.random((nz2, nx2), dtype=np.float32) < p_bld * 0.44)
    sx2, sz2 = wx2[k2], wz2[k2]
    e2 = _sample_elev8(sx2, sz2)
    sy2 = _shape_relief_h(e2) - 0.045
    yaw2 = rng.random(sx2.size, dtype=np.float32) * (2.0 * math.pi)
    sc2 = 0.28 + 0.24 * rng.random(sx2.size, dtype=np.float32)
    sy_sc2 = sc2 * (0.58 + 0.30 * rng.random(sx2.size, dtype=np.float32))

    all_x_list.append(sx2)
    all_y_list.append(sy2)
    all_z_list.append(sz2)
    all_k_list.append(np.full(sx2.size, 2, dtype=np.uint8))
    all_yaw_list.append(yaw2)
    all_sxz_list.append(sc2)
    all_sy_list.append(sy_sc2)
    all_tilt_x_list.append(np.zeros(sx2.size, dtype=np.float32))
    all_tilt_z_list.append(np.zeros(sx2.size, dtype=np.float32))

    sel_x = np.concatenate(all_x_list)
    sel_y = np.concatenate(all_y_list)
    sel_z = np.concatenate(all_z_list)
    kind = np.concatenate(all_k_list)
    yaw = np.concatenate(all_yaw_list)
    sc_xz = np.concatenate(all_sxz_list)
    sc_y = np.concatenate(all_sy_list)

    # Duplicate wrap strips on dateline edges
    wrap_lo = sel_x < WRAP_EDGE_LO
    wrap_hi = sel_x > WRAP_EDGE_HI
    all_x = np.concatenate([sel_x, sel_x[wrap_lo] + BASE_W, sel_x[wrap_hi] - BASE_W])
    all_y = np.concatenate([sel_y, sel_y[wrap_lo], sel_y[wrap_hi]])
    all_z = np.concatenate([sel_z, sel_z[wrap_lo], sel_z[wrap_hi]])
    all_k = np.concatenate([kind, kind[wrap_lo], kind[wrap_hi]])
    all_yaw = np.concatenate([yaw, yaw[wrap_lo], yaw[wrap_hi]])
    all_sxz = np.concatenate([sc_xz, sc_xz[wrap_lo], sc_xz[wrap_hi]])
    all_sy = np.concatenate([sc_y, sc_y[wrap_lo], sc_y[wrap_hi]])

    n_crag = int(np.sum(all_k == 0))
    n_cliff = int(np.sum(all_k == 1))
    n_bld = int(np.sum(all_k == 2))
    print(f"[stage3b] Total 3D rock formations: crags={n_crag}, cliffs={n_cliff}, boulders={n_bld} (sum={all_x.size})")

    cx = np.floor(all_x / CHUNK_SIZE).astype(np.int32)
    cz = np.floor(all_z / CHUNK_SIZE).astype(np.int32)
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

    cy = np.cos(yaw_s) * sxz_s
    sy_rot = np.sin(yaw_s) * sxz_s
    buf12 = np.zeros((all_x.size, 12), dtype=np.float32)
    buf12[:, 0] = cy
    buf12[:, 2] = sy_rot
    buf12[:, 3] = ax_s
    buf12[:, 5] = sy_s
    buf12[:, 7] = ay_s
    buf12[:, 8] = -sy_rot
    buf12[:, 10] = cy
    buf12[:, 11] = az_s

    change = np.nonzero(np.diff(sk_s) != 0)[0] + 1
    starts = np.concatenate([[0], change])
    ends = np.concatenate([change, [all_x.size]])
    n_chunks = int(starts.size)

    out_bin = ASSETS_DIR / "world_rocks.bin"
    with open(out_bin, "wb") as f:
        f.write(b"MDRK")
        f.write(struct.pack("<IIII", n_crag, n_cliff, n_bld, n_chunks))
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
                    float(xs_c.min()) - 1.4,
                    float(ys_c.min()) - 0.8,
                    float(zs_c.min()) - 1.4,
                    float(xs_c.max()) + 1.4,
                    float(ys_c.max()) + 1.8,
                    float(zs_c.max()) + 1.4,
                )
            )
            f.write(buf12[s_i:e_i].tobytes())

    print(f"[stage3b] Saved {out_bin.name}: {n_chunks} spatial chunks ({out_bin.stat().st_size / (1024*1024):.2f} MB)")


if __name__ == "__main__":
    build_rocks()
