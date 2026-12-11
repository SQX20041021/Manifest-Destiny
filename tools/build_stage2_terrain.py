"""Stage 2 Terrain Pipeline: CC0 Real Photo-Scanned PBR Atlases + 8K Hydraulically Eroded DEM.

1. Downloads 9 CC0 1.0 Public Domain PBR materials from ambientCG into ``tools/cache/cc0_pbr/``
   and compiles 4096x2048 (4x2 1024px padded tiles, exact [64..960]/1024 inner rect) atlases:
   - ``assets/terrain/terrain_albedo.png``  (RGB, color-harmonized to painterly Victoria 3 palette)
   - ``assets/terrain/terrain_normal.png``  (RGB, OpenGL tangent-space normals)
   - ``assets/terrain/terrain_ormh.png``    (RGB: R=AO, G=Roughness, B=Height for height-blend splatting)
   - ``assets/terrain/terrain_detail_normal.png`` (1024x1024 seamless micro-detail rock/soil normal)

2. Builds an 8192x3616 physically eroded 16-bit DEM (``assets/world_dem.png``) from the aligned
   4K base DEM (``tools/cache/world_dem_4k_base.png``), injecting slope-aligned tectonic ridges,
   multi-pass D8 stream-power hydraulic erosion, thermal talus relaxation, and river-valley carving.
"""

from __future__ import annotations

import json
import math
from pathlib import Path
import shutil
import struct
import urllib.request
import zipfile

import cv2
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None

PROJECT_ROOT = Path(__file__).resolve().parent.parent
CACHE_DIR = PROJECT_ROOT / "tools" / "cache" / "cc0_pbr"
TERRAIN_DIR = PROJECT_ROOT / "assets" / "terrain"

TILE_SIZE = 1024
TILE_INNER = 896
TILE_PAD = 64  # 64 + 896 + 64 = 1024 -> exact inner UV [0.0625 .. 0.9375]

# 8 biome slots + 1 micro-detail normal, all CC0 1.0 from ambientCG
# Calibrated directly against official Victoria 3 1080p RGB land distributions (warm olive-ochre earth, muted moss, dark alpine granite, sunlit apricot Sahara!)
CC0_SLOTS = [
    # (slot_name, ambientcg_id, target_mean_rgb, sat_scale, contrast_scale, normal_gain)
    ("plains",   "Grass004",   (0.368, 0.352, 0.222), 0.62, 1.14, 1.05),
    ("forest",   "Ground037",  (0.218, 0.242, 0.148), 0.68, 1.16, 1.15),
    ("jungle",   "Moss002",    (0.180, 0.245, 0.138), 0.64, 1.16, 1.15),
    ("hills",    "Ground068",  (0.368, 0.336, 0.238), 0.72, 1.20, 1.25),
    ("mountain", "Rock051",    (0.355, 0.340, 0.312), 0.72, 1.26, 1.35),
    ("snow",     "Snow008A",   (0.745, 0.775, 0.815), 0.82, 1.15, 1.10),
    ("desert",   "Ground093C", (0.678, 0.548, 0.408), 0.88, 1.20, 1.25),
    ("tundra",   "Ground079S", (0.382, 0.342, 0.268), 0.74, 1.18, 1.20),
]
DETAIL_ASSET_ID = "Rock063"


def _fetch_ambientcg_zips(asset_ids: list[str]) -> dict[str, Path]:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    missing = [aid for aid in asset_ids if not (CACHE_DIR / f"{aid}_1K-JPG").exists()]
    if missing:
        print(f"[stage2] Querying ambientCG API for {len(missing)} CC0 materials: {missing}")
        url = f"https://ambientcg.com/api/v2/full_json?id={','.join(missing)}&include=downloadData"
        req = urllib.request.Request(url, headers={"User-Agent": "ManifestDestinyAssetBuilder/1.0"})
        with urllib.request.urlopen(req, timeout=30) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        dl_map: dict[str, str] = {}
        for a in data.get("foundAssets", []):
            aid = a["assetId"]
            dls = (
                a.get("downloadFolders", {})
                .get("default", {})
                .get("downloadFiletypeCategories", {})
                .get("zip", {})
                .get("downloads", [])
            )
            chosen = None
            for d in dls:
                if d.get("attribute") == "1K-JPG":
                    chosen = d.get("fullDownloadPath")
                    break
            if not chosen and dls:
                chosen = dls[0].get("fullDownloadPath")
            if chosen:
                dl_map[aid] = chosen

        for aid in missing:
            dl_url = dl_map.get(aid)
            if not dl_url:
                raise RuntimeError(f"Could not find download URL for ambientCG asset {aid}")
            zip_path = CACHE_DIR / f"{aid}_1K-JPG.zip"
            out_dir = CACHE_DIR / f"{aid}_1K-JPG"
            print(f"  downloading {aid} ({dl_url})...")
            req = urllib.request.Request(dl_url, headers={"User-Agent": "ManifestDestinyAssetBuilder/1.0"})
            with urllib.request.urlopen(req, timeout=60) as r, open(zip_path, "wb") as f:
                shutil.copyfileobj(r, f)
            out_dir.mkdir(parents=True, exist_ok=True)
            with zipfile.ZipFile(zip_path, "r") as zf:
                zf.extractall(out_dir)
            zip_path.unlink(missing_ok=True)

    return {aid: CACHE_DIR / f"{aid}_1K-JPG" for aid in asset_ids}


def _find_map(folder: Path, suffixes: tuple[str, ...]) -> Path | None:
    files = list(folder.glob("*"))
    for suf in suffixes:
        for fp in files:
            if suf.lower() in fp.name.lower() and fp.suffix.lower() in (".jpg", ".jpeg", ".png"):
                return fp
    return None


def _load_rgb(path: Path, size: int) -> np.ndarray:
    with Image.open(path) as im:
        im_r = im.convert("RGB").resize((size, size), Image.Resampling.LANCZOS)
        return np.asarray(im_r, dtype=np.float32) / 255.0


def _load_gray(path: Path | None, size: int, default_val: float) -> np.ndarray:
    if path is None:
        return np.full((size, size), default_val, dtype=np.float32)
    with Image.open(path) as im:
        im_r = im.convert("L").resize((size, size), Image.Resampling.LANCZOS)
        return np.asarray(im_r, dtype=np.float32) / 255.0


def _blur_wrap_xy(arr: np.ndarray, sigma: float) -> np.ndarray:
    pad = max(8, min(arr.shape[0] // 2, int(round(sigma * 3.0))))
    if arr.ndim == 3:
        padded = np.pad(arr, ((pad, pad), (pad, pad), (0, 0)), mode="wrap")
    else:
        padded = np.pad(arr, ((pad, pad), (pad, pad)), mode="wrap")
    b = cv2.GaussianBlur(padded, (0, 0), sigmaX=sigma, sigmaY=sigma)
    return b[pad : pad + arr.shape[0], pad : pad + arr.shape[1]]


def _blur_wrap_x(arr: np.ndarray, sigma: float) -> np.ndarray:
    pad = max(8, min(arr.shape[1] // 2, int(round(sigma * 3.2))))
    padded = np.hstack([arr[:, -pad:], arr, arr[:, :pad]])
    b = cv2.GaussianBlur(padded, (0, 0), sigmaX=sigma, sigmaY=sigma)
    return b[:, pad : pad + arr.shape[1]]


def _harmonize_albedo(
    rgb: np.ndarray,
    target_mean: tuple[float, float, float],
    sat_scale: float,
    contrast_scale: float,
) -> np.ndarray:
    """Shift mean color to V3's painterly earthy palette while preserving 100% of photographic detail."""
    # Remove low-frequency illumination bias so tiling never shows repeating bright/dark blobs
    low = _blur_wrap_xy(rgb, rgb.shape[1] * 0.14)
    glob_mean = np.maximum(rgb.mean(axis=(0, 1), keepdims=True), 1e-4)
    even = rgb * (0.58 + 0.42 * (glob_mean / np.maximum(low, 0.05)))

    # Desaturate slightly toward V3 painterly warmth
    lum = (even[:, :, 0] * 0.299 + even[:, :, 1] * 0.587 + even[:, :, 2] * 0.114)[:, :, None]
    desat = lum + (even - lum) * sat_scale

    # Contrast around local mean
    m = np.maximum(desat.mean(axis=(0, 1), keepdims=True), 1e-4)
    contr = m + (desat - m) * contrast_scale

    # Multiplicative + gentle additive shift to target_mean RGB
    t = np.array(target_mean, dtype=np.float32)[None, None, :]
    cur_m = np.maximum(contr.mean(axis=(0, 1), keepdims=True), 1e-4)
    ratio = np.clip(t / cur_m, 0.35, 2.8)
    out = contr * (0.72 * ratio + 0.28) + (t - cur_m * (0.72 * ratio + 0.28)) * 0.65
    return np.clip(out, 0.02, 0.96)


def _scale_normal(nrm_01: np.ndarray, gain: float) -> np.ndarray:
    n = nrm_01 * 2.0 - 1.0
    n[:, :, 0] *= gain
    n[:, :, 1] *= gain
    n[:, :, 2] = np.maximum(n[:, :, 2], 0.18)
    inv = 1.0 / np.sqrt(np.maximum(np.sum(n * n, axis=2, keepdims=True), 1e-6))
    n *= inv
    return np.clip(n * 0.5 + 0.5, 0.0, 1.0)


def _pad_periodic(arr: np.ndarray) -> np.ndarray:
    return np.pad(arr, ((TILE_PAD, TILE_PAD), (TILE_PAD, TILE_PAD), (0, 0)), mode="wrap")


def build_cc0_pbr_atlases() -> None:
    asset_ids = [s[1] for s in CC0_SLOTS] + [DETAIL_ASSET_ID]
    folders = _fetch_ambientcg_zips(asset_ids)

    atlas_a = np.empty((TILE_SIZE * 2, TILE_SIZE * 4, 3), dtype=np.uint8)
    atlas_n = np.empty((TILE_SIZE * 2, TILE_SIZE * 4, 3), dtype=np.uint8)
    atlas_ormh = np.empty((TILE_SIZE * 2, TILE_SIZE * 4, 3), dtype=np.uint8)

    print("[stage2] Packing 4096x2048 CC0 PBR Atlas Triple (Albedo + NormalGL + ORMH)...")
    for idx, (slot_name, aid, t_mean, sat_s, con_s, n_gain) in enumerate(CC0_SLOTS):
        col = idx % 4
        row = idx // 4
        folder = folders[aid]
        p_col = _find_map(folder, ("_Color",))
        p_nrm = _find_map(folder, ("_NormalGL", "_NormalDX"))
        p_rgh = _find_map(folder, ("_Roughness",))
        p_ao = _find_map(folder, ("_AmbientOcclusion", "_AO"))
        p_dsp = _find_map(folder, ("_Displacement", "_Height"))

        assert p_col is not None and p_nrm is not None, f"Missing Color/NormalGL in {folder}"
        alb = _harmonize_albedo(_load_rgb(p_col, TILE_INNER), t_mean, sat_s, con_s)
        nrm = _load_rgb(p_nrm, TILE_INNER)
        if "_normaldx" in p_nrm.name.lower():
            nrm[:, :, 1] = 1.0 - nrm[:, :, 1]
        nrm = _scale_normal(nrm, n_gain)

        rgh = np.clip(_load_gray(p_rgh, TILE_INNER, 0.82), 0.32, 0.98)
        ao = np.clip(_load_gray(p_ao, TILE_INNER, 1.0), 0.35, 1.0)
        dsp = _load_gray(p_dsp, TILE_INNER, 0.5)
        # Normalize height map to full [0..1] range (2..98 percentile) for crisp height-blend splatting
        lo_h, hi_h = float(np.percentile(dsp, 2)), float(np.percentile(dsp, 98))
        if hi_h > lo_h + 1e-4:
            dsp = np.clip((dsp - lo_h) / (hi_h - lo_h), 0.0, 1.0)
        # If no AO map was included, synthesize subtle cavity AO from height map
        if p_ao is None:
            ao = np.clip(0.72 + 0.28 * dsp, 0.55, 1.0)

        ormh = np.stack([ao, rgh, dsp], axis=2)

        y0, y1 = row * TILE_SIZE, (row + 1) * TILE_SIZE
        x0, x1 = col * TILE_SIZE, (col + 1) * TILE_SIZE
        atlas_a[y0:y1, x0:x1, :] = np.round(_pad_periodic(alb) * 255.0).astype(np.uint8)
        atlas_n[y0:y1, x0:x1, :] = np.round(_pad_periodic(nrm) * 255.0).astype(np.uint8)
        atlas_ormh[y0:y1, x0:x1, :] = np.round(_pad_periodic(ormh) * 255.0).astype(np.uint8)
        print(f"  - slot {idx} ({slot_name:8s} <- {aid:10s}): AO={'yes' if p_ao else 'syn'} Rgh={rgh.mean():.2f}")

    TERRAIN_DIR.mkdir(parents=True, exist_ok=True)
    Image.fromarray(atlas_a, mode="RGB").save(TERRAIN_DIR / "terrain_albedo.png", optimize=True)
    Image.fromarray(atlas_n, mode="RGB").save(TERRAIN_DIR / "terrain_normal.png", optimize=True)
    Image.fromarray(atlas_ormh, mode="RGB").save(TERRAIN_DIR / "terrain_ormh.png", optimize=True)

    # Save 1024x1024 seamless micro-detail normal map
    det_folder = folders[DETAIL_ASSET_ID]
    p_det_n = _find_map(det_folder, ("_NormalGL", "_NormalDX"))
    assert p_det_n is not None
    det_n = _load_rgb(p_det_n, 1024)
    if "_normaldx" in p_det_n.name.lower():
        det_n[:, :, 1] = 1.0 - det_n[:, :, 1]
    det_n = _scale_normal(det_n, 1.15)
    Image.fromarray(np.round(det_n * 255.0).astype(np.uint8), mode="RGB").save(
        TERRAIN_DIR / "terrain_detail_normal.png", optimize=True
    )

    # Save compact preview for visual QA
    Image.fromarray(atlas_a, mode="RGB").resize((1024, 512), Image.Resampling.LANCZOS).save(
        CACHE_DIR / "atlas_albedo_preview.png"
    )
    Image.fromarray(atlas_ormh, mode="RGB").resize((1024, 512), Image.Resampling.LANCZOS).save(
        CACHE_DIR / "atlas_ormh_preview.png"
    )

    # Attribution record
    lines = [
        "Terrain PBR textures sourced from ambientCG (https://ambientcg.com),",
        "licensed under Creative Commons CC0 1.0 Universal (Public Domain).",
        "Assets used:",
    ]
    for slot_name, aid, *_ in CC0_SLOTS:
        lines.append(f"  - {slot_name}: {aid} (ambientCG CC0)")
    lines.append(f"  - micro_detail_normal: {DETAIL_ASSET_ID} (ambientCG CC0)")
    (TERRAIN_DIR / "CC0_ATTRIBUTION.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("[stage2] Saved 4K CC0 PBR atlases + terrain_detail_normal.png + CC0_ATTRIBUTION.txt")


# --- 8K Physically Eroded DEM (Hydraulic Stream-Power + Thermal Talus + River Gorges) ---

def _periodic_value_noise_2d(h: int, w: int, py: int, px: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    grid = rng.random((py, px), dtype=np.float32)
    # Periodic wrap-seamless upsample via OpenCV cubic with 2-px wrapped pad
    g_pad = np.pad(grid, ((2, 2), (2, 2)), mode="wrap")
    up = cv2.resize(g_pad, (w + int(round(4 * w / px)), h + int(round(4 * h / py))), interpolation=cv2.INTER_CUBIC)
    ox = int(round(2 * w / px))
    oy = int(round(2 * h / py))
    return np.clip(up[oy : oy + h, ox : ox + w], 0.0, 1.0)


def _ridged_field(h: int, w: int, seed: int) -> np.ndarray:
    """Fast multi-octave ridged multifractal tectonic fracture field at 8K."""
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    # Periods tuned for 8192x3616 so alpine ridges span 12..96 px (~2..18 km)
    octaves = [(72, 160), (144, 320), (288, 640), (576, 1280)]
    for i, (py, px) in enumerate(octaves):
        n = _periodic_value_noise_2d(h, w, py, px, seed + i * 97) * 2.0 - 1.0
        r = 1.0 - np.sqrt(n * n + 0.018)
        r = r * r
        acc += r * amp
        norm += amp
        amp *= 0.50
    return acc / norm


def _rasterize_river_carve(h: int, w: int) -> np.ndarray:
    bin_path = PROJECT_ROOT / "assets" / "world_rivers.bin"
    carve = np.zeros((h, w), dtype=np.float32)
    if not bin_path.exists():
        return carve
    data = bin_path.read_bytes()
    if data[:4] != b"MDR1":
        return carve
    poly_count = struct.unpack_from("<I", data, 4)[0]
    off = 8
    sx = float(w) / 1600.0
    sy = float(h) / 706.25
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
            py = max(0, min(h - 1, int(round((wz - 147.0) * sy))))
            pts.append((px, py))
            if hw > max_hw:
                max_hw = hw
        # Draw anti-aliased river channel mask (strength scaled by river tier)
        strength = min(1.0, 0.35 + max_hw * 4.5)
        thickness = max(2, int(round(max_hw * sx * 2.4)))
        for i in range(len(pts) - 1):
            ax, ay = pts[i]
            bx, by = pts[i + 1]
            if abs(ax - bx) > w // 2:
                continue
            cv2.line(carve, (ax, ay), (bx, by), float(strength), thickness=thickness, lineType=cv2.LINE_AA)
    return _blur_wrap_x(carve, 3.2)


def _hydraulic_thermal_erode(
    elev: np.ndarray,
    land_mask: np.ndarray,
    iters: int = 14,
) -> tuple[np.ndarray, np.ndarray]:
    """Vectorized D8 stream-power hydraulic erosion + thermal talus relaxation.

    Produces sharp dendritic mountain gullies, crisp knife-edge aretes, and smooth scree aprons.
    Returns (eroded_elev, erosion_delta_signed).
    """
    h0 = elev.copy()
    z = elev.copy()
    H, W = z.shape
    # Neighbor offsets (dy, dx, inv_dist)
    nbrs = [
        (-1, 0, 1.0), (1, 0, 1.0), (0, -1, 1.0), (0, 1, 1.0),
        (-1, -1, 0.7071), (-1, 1, 0.7071), (1, -1, 0.7071), (1, 1, 0.7071),
    ]

    # Run flow-weighted hydraulic incision + thermal scree relaxation
    water = np.ones((H, W), dtype=np.float32) * land_mask
    for it in range(iters):
        # Compute local slope to steepest downhill neighbor & flow accumulation transfer
        max_slope = np.zeros((H, W), dtype=np.float32)
        best_dir = np.full((H, W), -1, dtype=np.int8)
        mean_n = np.zeros((H, W), dtype=np.float32)

        for di, (dy, dx, inv_d) in enumerate(nbrs):
            # Roll horizontally (wrap), clamp vertically via slice copy
            shifted = np.roll(z, -dx, axis=1)
            if dy == -1:
                shifted = np.vstack([shifted[0:1, :], shifted[:-1, :]])
            elif dy == 1:
                shifted = np.vstack([shifted[1:, :], shifted[-1:, :]])
            mean_n += shifted * (0.125)
            slope = (z - shifted) * inv_d
            better = slope > max_slope
            max_slope = np.where(better, slope, max_slope)
            best_dir = np.where(better, di, best_dir)

        # Accumulate downhill water along steepest descent (simulates dendritic drainage network!)
        next_water = np.full((H, W), 0.35, dtype=np.float32) * land_mask
        for di, (dy, dx, _inv_d) in enumerate(nbrs):
            flow_here = np.where(best_dir == di, water, 0.0)
            # Push flow into neighbor (dy, dx)
            pushed = np.roll(flow_here, dx, axis=1)
            if dy == 1:
                pushed = np.vstack([np.zeros((1, W), dtype=np.float32), pushed[:-1, :]])
            elif dy == -1:
                pushed = np.vstack([pushed[1:, :], np.zeros((1, W), dtype=np.float32)])
            next_water += pushed
        water = np.minimum(next_water * 0.86, 18.0)

        # Stream-power incision: K * sqrt(drainage) * slope^1.15 (carves crisp V-valleys in uplands!)
        upland_w = np.clip((z - 0.035) / 0.14, 0.0, 1.0) * land_mask
        incision = 0.055 * np.sqrt(np.maximum(water, 0.0)) * np.power(np.maximum(max_slope, 0.0), 1.12) * upland_w
        incision = np.minimum(incision, max_slope * 0.36)

        # Thermal talus scree relaxation on oversteepened slopes (deposits smooth concave aprons)
        talus_thresh = 0.014
        excess = np.maximum(0.0, (z - mean_n) - talus_thresh)
        thermal_relax = excess * 0.24 * land_mask

        # Ridge preservation boost: convex peaks with tiny drainage resist erosion, sharpening aretes!
        convex = np.maximum(0.0, z - mean_n)
        ridge_lift = convex * np.clip(1.0 - water * 0.45, 0.0, 1.0) * 0.05 * upland_w

        z = np.clip(z - incision - thermal_relax + ridge_lift, 0.0, 1.0)
        z *= land_mask

    delta = z - h0  # negative = incised gully, positive = sharpened arete/deposition
    return z, delta


def build_8k_eroded_dem() -> None:
    dem_path = PROJECT_ROOT / "assets" / "world_dem.png"
    base_backup = PROJECT_ROOT / "tools" / "cache" / "world_dem_4k_base.png"
    water_path = PROJECT_ROOT / "assets" / "world_water.png"

    # Always preserve original 4K base DEM for clean idempotent re-runs
    if not base_backup.exists():
        shutil.copy2(dem_path, base_backup)
        print(f"[stage2] Backed up original 4K DEM -> {base_backup}")

    with Image.open(base_backup) as im_d:
        d4 = np.asarray(im_d.convert("RGBA"))
    with Image.open(water_path) as im_w:
        w4 = np.asarray(im_w.convert("RGBA"))

    h4, w4_w, _ = d4.shape
    H8, W8 = 8192 // 2, 8192  # Wait: keep exact 4096x1808 aspect ratio -> 8192 x 3616!
    W8, H8 = w4_w * 2, h4 * 2
    print(f"[stage2] Building {W8}x{H8} physically eroded 16-bit DEM from {w4_w}x{h4} base...")

    elev4 = (d4[:, :, 0].astype(np.float32) * 256.0 + d4[:, :, 1].astype(np.float32)) / 65535.0
    shore4 = d4[:, :, 2].astype(np.float32) / 255.0
    ridge4 = d4[:, :, 3].astype(np.float32) / 255.0
    lake4 = w4[:, :, 0].astype(np.float32) / 255.0
    ocean4 = w4[:, :, 1].astype(np.float32) / 255.0

    # Cubic upsample to 8192x3616
    elev8 = np.clip(cv2.resize(elev4, (W8, H8), interpolation=cv2.INTER_CUBIC), 0.0, 1.0)
    shore8 = np.clip(cv2.resize(shore4, (W8, H8), interpolation=cv2.INTER_LINEAR), 0.0, 1.0)
    ridge8_base = np.clip(cv2.resize(ridge4, (W8, H8), interpolation=cv2.INTER_LINEAR), 0.0, 1.0)
    lake8 = np.clip(cv2.resize(lake4, (W8, H8), interpolation=cv2.INTER_LINEAR), 0.0, 1.0)
    ocean8 = np.clip(cv2.resize(ocean4, (W8, H8), interpolation=cv2.INTER_LINEAR), 0.0, 1.0)

    land_mask = (ocean8 < 0.55).astype(np.float32)
    coast_soft = np.clip((_blur_wrap_x(land_mask, 4.0) - 0.15) / 0.75, 0.0, 1.0)
    lake_calm = np.clip(1.0 - lake8 * 2.2, 0.0, 1.0)

    # 1. Inject fine tectonic ridge folding strictly into mountains & foothills (never flattens lowlands or coasts!)
    print("  1/4 Synthesizing 8K tectonic ridged multifractal structure...")
    rf1 = _ridged_field(H8, W8, seed=2026)
    rf2 = _ridged_field(H8, W8, seed=4091)
    # Domain-warp rf1 slightly for sweeping geological folded strata
    mtn_gate = np.clip((elev8 - 0.055) / 0.24, 0.0, 1.0) * coast_soft * lake_calm
    hill_gate = np.clip((elev8 - 0.020) / 0.09, 0.0, 1.0) * coast_soft * lake_calm
    gy, gx = np.gradient(elev8)
    base_slope = np.hypot(gx, gy)
    slope_gate = np.clip(base_slope * 22.0 + ridge8_base * 0.65, 0.0, 1.25)

    # Sculpt crisp tectonic spines & secondary spurs into upland massifs
    tectonic_delta = ((rf1 - 0.44) * 0.095 * mtn_gate + (rf2 - 0.46) * 0.032 * hill_gate) * (0.45 + 0.55 * slope_gate)
    elev_sculpted = np.clip(elev8 + tectonic_delta, 0.0, 1.0) * land_mask

    # 2. Carve natural 8K river valleys & gorges along world_rivers.bin
    print("  2/4 Carving 8K river valleys from world_rivers.bin...")
    river_carve = _rasterize_river_carve(H8, W8)
    gorge_depth = river_carve * (0.012 + 0.068 * np.clip(elev_sculpted * 2.4, 0.0, 1.0)) * coast_soft * lake_calm
    elev_sculpted = np.maximum(0.0, elev_sculpted - gorge_depth)

    # 3. Vectorized D8 stream-power hydraulic erosion + thermal talus relaxation
    print("  3/4 Running 14-pass vectorized 8K hydraulic + thermal erosion...")
    elev_eroded, ero_delta = _hydraulic_thermal_erode(elev_sculpted, land_mask * lake_calm, iters=14)
    # Restore flat lake surfaces cleanly so lakes stay completely level
    elev_eroded = elev_eroded * lake_calm + elev8 * (1.0 - lake_calm)
    elev_eroded *= land_mask

    # 4. Compute rich geological ridge/gully/curvature mask for Channel A
    print("  4/4 Packing 8192x3616 16-bit eroded DEM & saving QA hillshade previews...")
    elev_lp = _blur_wrap_x(elev_eroded, 5.0)
    hp_curv = elev_eroded - elev_lp
    gy2, gx2 = np.gradient(elev_eroded)
    slp2 = np.hypot(gx2, gy2)
    # Channel A: [0..1] ridge & erosion intensity (high = exposed sharp ridge/cliff, low = lowland/basin)
    ridge_out = np.clip(
        0.22 * ridge8_base
        + np.maximum(0.0, hp_curv) * 16.0
        + slp2 * 7.5
        + np.maximum(0.0, -ero_delta) * 14.0
        + np.maximum(0.0, elev_eroded - 0.30) * 0.45,
        0.0,
        1.0,
    ) * land_mask * lake_calm

    h16 = np.round(np.clip(elev_eroded, 0.0, 1.0) * 65535.0).astype(np.uint16)
    out_rgba = np.empty((H8, W8, 4), dtype=np.uint8)
    out_rgba[:, :, 0] = (h16 >> 8).astype(np.uint8)
    out_rgba[:, :, 1] = (h16 & 0xFF).astype(np.uint8)
    out_rgba[:, :, 2] = np.round(np.clip(shore8, 0.0, 1.0) * 255.0).astype(np.uint8)
    out_rgba[:, :, 3] = np.round(np.clip(ridge_out, 0.0, 1.0) * 255.0).astype(np.uint8)

    Image.fromarray(out_rgba, mode="RGBA").save(dem_path, compress_level=4)
    print(f"[stage2] Saved 8K eroded DEM -> {dem_path} ({dem_path.stat().st_size // (1024*1024)} MB)")

    # Save shaded-relief QA crops for Norway (lon 6..16, lat 53..62 -> x~4230..4460, y~380..620) & Alps/Italy
    for name, (x0, y0, x1, y1) in [
        ("norway", (4200, 340, 4560, 660)),
        ("italy_alps", (4150, 920, 4580, 1280)),
    ]:
        crop_z = np.power(elev_eroded[y0:y1, x0:x1], 1.32) * 5.2
        cy, cx = np.gradient(crop_z, 0.195, 0.195)
        nx, ny, nz = -cx, -cy, np.ones_like(crop_z)
        inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
        ndotl = np.clip((nx * 0.57 + ny * 0.63 + nz * 0.52) * inv, 0.0, 1.0)
        hs = np.round(ndotl * 255.0).astype(np.uint8)
        Image.fromarray(hs, mode="L").save(CACHE_DIR / f"dem8k_{name}_hillshade.png")
    print("[stage2] Saved 8K hillshade QA previews in tools/cache/cc0_pbr/")


def main() -> int:
    import sys
    args = set(sys.argv[1:])
    if "--dem-only" not in args:
        build_cc0_pbr_atlases()
    if "--pbr-only" not in args:
        build_8k_eroded_dem()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
