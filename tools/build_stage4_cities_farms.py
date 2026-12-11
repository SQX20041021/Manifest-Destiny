"""Stage 4 Cities, Architecture & Shaped Farmland Pipeline.

1. Downloads 4 CC0 1.0 architectural PBR materials from ambientCG into ``tools/cache/cc0_pbr/``:
   - Bricks105        -> Slot (0,0) Victorian brick & cut-stone ashlar masonry
   - RoofingTiles014B -> Slot (1,0) Weathered roof tiles & slate shingles
   - PavingStones151  -> Slot (0,1) European cobblestone streets & plazas
   - Ground048        -> Slot (1,1) Plowed agricultural soil & dirt roads
   Packs 2048x2048 ``assets/terrain/bldg_pbr_albedo.png`` (neutral-normalized luminance-preserving
   detail albedo so vertex color tinting stays true-to-hue!) + ``assets/terrain/bldg_pbr_normal.png``.

2. Bakes ``assets/world_farmland_mask.png`` (4096x1808 RGBA):
   - R: Temperate/European enclosed rectangular field density (anchored to populated arable states & valleys)
   - G: Irrigated paddy / Nile delta alluvial field density
   - B: Urban cobblestone street-grid & suburb footprint around every city (scaled by population)
   - A: Smooth topographic field orientation angle [0..1] -> [0..PI]
"""

from __future__ import annotations

import json
import math
from pathlib import Path
import shutil
import time
import urllib.request
import zipfile

import cv2
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None

PROJECT_ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = PROJECT_ROOT / "assets"
TERRAIN_DIR = ASSETS_DIR / "terrain"
CACHE_DIR = PROJECT_ROOT / "tools" / "cache" / "cc0_pbr"

TILE_SIZE = 1024
TILE_INNER = 896
TILE_PAD = 64

MASK_W = 4096
MASK_H = 1808
BASE_W = 1600.0
BASE_H = 706.25
BASE_Y = 147.0
MAX_RELIEF_H = 4.4


def _shape_relief_h(elev: np.ndarray) -> np.ndarray:
    e = np.clip(elev, 0.0, 1.0)
    return (e * 0.30 + np.power(e, 1.32) * 0.70) * MAX_RELIEF_H

ARCH_SLOTS = [
    ("masonry",     "Bricks105",        1.18, 1.35),
    ("roof_tiles",  "RoofingTiles014B", 1.24, 1.45),
    ("cobblestone", "PavingStones046",  1.15, 1.30),
    ("plowed_soil", "Ground048",        1.16, 1.20),
]


def _folder_valid(folder: Path) -> bool:
    return (
        folder.exists()
        and _find_map(folder, ("_Color",)) is not None
        and _find_map(folder, ("_NormalGL", "_NormalDX")) is not None
    )


def _fetch_zips(asset_ids: list[str]) -> dict[str, Path]:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    missing = [aid for aid in asset_ids if not _folder_valid(CACHE_DIR / f"{aid}_1K-JPG")]
    if missing:
        print(f"[stage4] Querying ambientCG API for {len(missing)} architectural CC0 materials: {missing}")
        url = f"https://ambientcg.com/api/v2/full_json?id={','.join(missing)}&include=downloadData"
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 ManifestDestinyAssetBuilder/1.0"})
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
            chosen = next((d.get("fullDownloadPath") for d in dls if d.get("attribute") == "1K-JPG"), None)
            if not chosen and dls:
                chosen = dls[0].get("fullDownloadPath")
            if chosen:
                dl_map[aid] = chosen
        for aid in missing:
            dl_url = dl_map[aid]
            zip_path = CACHE_DIR / f"{aid}_1K-JPG.zip"
            out_dir = CACHE_DIR / f"{aid}_1K-JPG"
            ok = False
            for attempt in range(1, 4):
                print(f"  downloading {aid} (attempt {attempt})...")
                try:
                    req = urllib.request.Request(dl_url, headers={"User-Agent": "Mozilla/5.0 ManifestDestinyAssetBuilder/1.0"})
                    with urllib.request.urlopen(req, timeout=90) as r, open(zip_path, "wb") as f:
                        shutil.copyfileobj(r, f)
                    if not zipfile.is_zipfile(zip_path):
                        raise zipfile.BadZipFile(f"{zip_path.name} is not a valid zip (size={zip_path.stat().st_size})")
                    if out_dir.exists():
                        shutil.rmtree(out_dir, ignore_errors=True)
                    out_dir.mkdir(parents=True, exist_ok=True)
                    with zipfile.ZipFile(zip_path, "r") as zf:
                        zf.extractall(out_dir)
                    zip_path.unlink(missing_ok=True)
                    if _folder_valid(out_dir):
                        ok = True
                        break
                except Exception as exc:
                    print(f"    retry warning for {aid}: {exc}")
                    zip_path.unlink(missing_ok=True)
                    time.sleep(1.5 * attempt)
            if not ok:
                raise RuntimeError(f"Failed to download valid CC0 material {aid} from {dl_url}")
            time.sleep(0.6)
    return {aid: CACHE_DIR / f"{aid}_1K-JPG" for aid in asset_ids}


def _find_map(folder: Path, suffixes: tuple[str, ...]) -> Path | None:
    for suf in suffixes:
        for fp in folder.glob("*"):
            if suf.lower() in fp.name.lower() and fp.suffix.lower() in (".jpg", ".jpeg", ".png"):
                return fp
    return None


def _load_rgb(path: Path, size: int) -> np.ndarray:
    with Image.open(path) as im:
        return np.asarray(im.convert("RGB").resize((size, size), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0


def _pad_periodic(arr: np.ndarray) -> np.ndarray:
    return np.pad(arr, ((TILE_PAD, TILE_PAD), (TILE_PAD, TILE_PAD), (0, 0)), mode="wrap")


def _blur_wrap_x(arr: np.ndarray, sigma: float) -> np.ndarray:
    pad = max(6, min(arr.shape[1] // 2, int(round(sigma * 3.0))))
    padded = np.hstack([arr[:, -pad:], arr, arr[:, :pad]])
    b = cv2.GaussianBlur(padded, (0, 0), sigmaX=sigma, sigmaY=sigma)
    return b[:, pad : pad + arr.shape[1]]


def build_arch_pbr_atlas() -> None:
    folders = _fetch_zips([s[1] for s in ARCH_SLOTS])
    atlas_a = np.empty((TILE_SIZE * 2, TILE_SIZE * 2, 3), dtype=np.uint8)
    atlas_n = np.empty((TILE_SIZE * 2, TILE_SIZE * 2, 3), dtype=np.uint8)

    print("[stage4] Packing 2048x2048 CC0 Architectural PBR Atlas (Masonry / Roofs / Cobble / Soil)...")
    for idx, (slot_name, aid, con_s, n_gain) in enumerate(ARCH_SLOTS):
        col = idx % 2
        row = idx // 2
        folder = folders[aid]
        p_col = _find_map(folder, ("_Color",))
        p_nrm = _find_map(folder, ("_NormalGL", "_NormalDX"))
        assert p_col is not None and p_nrm is not None
        rgb = _load_rgb(p_col, TILE_INNER)
        # Normalize luminance around 0.78 neutral so multiplying by building vertex color preserves exact authored architecture hues!
        lum = rgb[:, :, 0] * 0.299 + rgb[:, :, 1] * 0.587 + rgb[:, :, 2] * 0.114
        mean_l = max(float(lum.mean()), 0.1)
        # Retain 30% original color nuance + 70% neutral detail modulation
        norm_rgb = (rgb / mean_l) * 0.78
        neutral = (lum / mean_l)[:, :, None] * 0.78
        if slot_name in ("masonry", "roof_tiles"):
            detail_alb = neutral * 0.75 + norm_rgb * 0.25
        else:
            detail_alb = norm_rgb * 0.72 + neutral * 0.28
        m = detail_alb.mean(axis=(0, 1), keepdims=True)
        detail_alb = np.clip(m + (detail_alb - m) * con_s, 0.18, 1.0)

        nrm = _load_rgb(p_nrm, TILE_INNER)
        if "_normaldx" in p_nrm.name.lower():
            nrm[:, :, 1] = 1.0 - nrm[:, :, 1]
        nv = nrm * 2.0 - 1.0
        nv[:, :, 0] *= n_gain
        nv[:, :, 1] *= n_gain
        nv[:, :, 2] = np.maximum(nv[:, :, 2], 0.18)
        nv /= np.sqrt(np.maximum(np.sum(nv * nv, axis=2, keepdims=True), 1e-6))
        nrm_out = np.clip(nv * 0.5 + 0.5, 0.0, 1.0)

        y0, y1 = row * TILE_SIZE, (row + 1) * TILE_SIZE
        x0, x1 = col * TILE_SIZE, (col + 1) * TILE_SIZE
        atlas_a[y0:y1, x0:x1, :] = np.round(_pad_periodic(detail_alb) * 255.0).astype(np.uint8)
        atlas_n[y0:y1, x0:x1, :] = np.round(_pad_periodic(nrm_out) * 255.0).astype(np.uint8)
        print(f"  - slot ({col},{row}) {slot_name:11s} <- {aid}")

    Image.fromarray(atlas_a, mode="RGB").save(TERRAIN_DIR / "bldg_pbr_albedo.png", optimize=True)
    Image.fromarray(atlas_n, mode="RGB").save(TERRAIN_DIR / "bldg_pbr_normal.png", optimize=True)

    # Append architectural CC0 credits to attribution file
    attr_p = TERRAIN_DIR / "CC0_ATTRIBUTION.txt"
    existing = attr_p.read_text(encoding="utf-8") if attr_p.exists() else ""
    if "Bricks105" not in existing:
        extra = "\nArchitectural PBR assets (ambientCG CC0 1.0):\n" + "\n".join(
            f"  - {s[0]}: {s[1]} (ambientCG CC0)" for s in ARCH_SLOTS
        ) + "\n"
        attr_p.write_text(existing + extra, encoding="utf-8")
    print("[stage4] Saved bldg_pbr_albedo.png & bldg_pbr_normal.png")


def build_farmland_and_urban_mask() -> None:
    print("[stage4] Baking 4096x1808 shaped farmland & urban cobblestone footprint mask...")
    with Image.open(ASSETS_DIR / "world_dem.png") as im_d:
        d_raw = np.asarray(im_d.convert("RGBA"))
    with Image.open(ASSETS_DIR / "world_biomes_a.png") as im_a:
        ba = np.asarray(im_a.convert("RGBA"), dtype=np.float32) / 255.0
    with Image.open(ASSETS_DIR / "world_biomes_b.png") as im_b:
        bb = np.asarray(im_b.convert("RGBA"), dtype=np.float32) / 255.0
    with Image.open(ASSETS_DIR / "world_water.png") as im_w:
        wd = np.asarray(im_w.convert("RGBA"), dtype=np.float32) / 255.0
    with Image.open(ASSETS_DIR / "world_forest_mask.png") as im_f:
        fm = np.asarray(im_f.convert("RGB"), dtype=np.float32) / 255.0

    elev8 = (d_raw[:, :, 0].astype(np.float32) * 256.0 + d_raw[:, :, 1].astype(np.float32)) / 65535.0
    elev4 = cv2.resize(elev8, (MASK_W, MASK_H), interpolation=cv2.INTER_AREA)
    del d_raw, elev8

    world_h4 = _shape_relief_h(elev4)
    gy, gx = np.gradient(world_h4, BASE_H / float(MASK_H), BASE_W / float(MASK_W))
    slope4 = np.hypot(gx, gy)

    # Smooth topographic contour orientation angle (aligns farm strips organically with slopes & river valleys!)
    sm_gx = _blur_wrap_x(gx, 8.0)
    sm_gy = _blur_wrap_x(gy, 8.0)
    ang = (np.arctan2(sm_gy, sm_gx) % math.pi) / math.pi  # [0..1]

    v_norm = (np.arange(MASK_H, dtype=np.float32) + 0.5) / float(MASK_H)
    real_lat = (79.453125 * (1.0 - 2.0 * v_norm) + 10.0)[:, None]
    abs_lat = np.abs(real_lat)

    ocean = wd[:, :, 1]
    lake = wd[:, :, 0]
    wetland = wd[:, :, 2]
    valley = wd[:, :, 3]
    forest_cov = np.clip(fm[:, :, 0] + fm[:, :, 1] + fm[:, :, 2], 0.0, 1.0)

    # Rasterize city agricultural rings & urban cobblestone bases from assets/data/world.json
    city_farm_euro = np.zeros((MASK_H, MASK_W), dtype=np.float32)
    city_farm_paddy = np.zeros((MASK_H, MASK_W), dtype=np.float32)
    urban_base = np.zeros((MASK_H, MASK_W), dtype=np.float32)

    sx = float(MASK_W) / BASE_W
    sy = float(MASK_H) / BASE_H
    world_json = ASSETS_DIR / "data" / "world.json"
    cities_json = ASSETS_DIR / "data" / "world_cities.json"
    cities_by_reg: dict[str, list[dict]] = {}
    if cities_json.exists():
        cities_by_reg = json.loads(cities_json.read_text(encoding="utf-8")).get("by_region", {})
    if world_json.exists():
        wdata = json.loads(world_json.read_text(encoding="utf-8"))
        for r in wdata.get("regions", []):
            rid = str(r.get("id", ""))
            pop_m = float(r.get("population", 0.25))
            arable = float(r.get("arable_land", 40))
            cont = str(r.get("continent", ""))
            crop = str(r.get("grain_crop", ""))
            pop_tier = math.log10(max(pop_m, 0.04) / 0.04)
            # Use EVERY real-world city position inside this region (primary + secondary cities!)
            city_list = cities_by_reg.get(rid, [])
            if not city_list and r.get("center"):
                city_list = [{"pos": r["center"], "primary": True, "tier": 2}]
            for ci_idx, citem in enumerate(city_list):
                pos = citem.get("pos")
                if not pos or len(pos) < 2:
                    continue
                lon, wlat = float(pos[0]), float(pos[1])
                wx = ((lon + 180.0) / 360.0) * BASE_W
                wz = BASE_Y + (0.5 - wlat / (2.0 * 79.453125)) * BASE_H
                px = int(round(wx * sx)) % MASK_W
                py = max(0, min(MASK_H - 1, int(round((wz - BASE_Y) * sy))))

                is_nile = (28.0 < lon < 34.5 and 10.0 < wlat < 23.0)
                is_paddy = (crop in ("rice", "millet")) or (cont == "asia" and lon > 68.0 and wlat < 36.0) or is_nile
                is_pri = bool(citem.get("primary", ci_idx == 0))
                ctier = int(citem.get("tier", 1))
                scale_f = 1.0 if is_pri else (0.72 if ctier >= 2 else 0.52)

                # 1. Urban cobblestone plaza & street base strictly under EACH real city!
                urb_r_u = min(1.85, max(0.38, (0.42 + pop_tier * 0.56) * scale_f))
                urb_r_px = max(3, int(round(urb_r_u * sx)))
                cv2.circle(urban_base, (px, py), urb_r_px, 1.0, thickness=-1, lineType=cv2.LINE_AA)

                # 2. Rich Victoria 3 rural countryside field patchwork around towns & fertile valleys (cleanly framed by forests!)
                farm_r_u = min(6.60, max(2.25, (2.55 + pop_tier * 1.25 + math.sqrt(max(arable, 4.0)) * 0.16) * (1.0 if is_pri else 0.72)))
                farm_r_px = max(6, int(round(farm_r_u * sx)))
                farm_strength = min(0.98, (0.74 + pop_tier * 0.14) * (1.0 if is_pri else 0.84))
                dst = city_farm_paddy if is_paddy else city_farm_euro
                cv2.circle(dst, (px, py), farm_r_px, float(farm_strength), thickness=-1, lineType=cv2.LINE_AA)

    city_farm_euro = np.clip(_blur_wrap_x(city_farm_euro, 3.6) * 1.08, 0.0, 1.0)
    city_farm_paddy = np.clip(_blur_wrap_x(city_farm_paddy, 3.6) * 1.08, 0.0, 1.0)
    urban_base = np.clip(_blur_wrap_x(urban_base, 1.8) * 1.15, 0.0, 1.0)

    # Physical arability gate: include sea-level coastal plains & river deltas (Nile, Normandy, Holland, Lazio, Po, Bengal)!
    # NOTE: Never gate on elev4 > 0.002 — flat fertile floodplains & deltas have DEM elevation 0.000!
    land_ok = ((ocean < 0.25) & (lake < 0.20)).astype(np.float32)
    cross_k = np.array([[0, 1, 0], [1, 1, 1], [0, 1, 0]], dtype=np.uint8)
    land_eroded = cv2.erode(land_ok, cross_k, iterations=1).astype(np.float32)
    slope_ok = np.clip((0.38 - slope4) / 0.18, 0.0, 1.0)
    elev_ok = np.clip((0.28 - elev4) / 0.12, 0.0, 1.0)
    snow_ok = np.clip(1.0 - bb[:, :, 1] * 2.0, 0.0, 1.0)
    lat_ok = np.clip((63.0 - abs_lat) / 9.0, 0.0, 1.0)
    wet_ok = np.clip(1.0 - wetland * 0.65, 0.28, 1.0)
    forest_clear = np.clip(1.0 - forest_cov * 1.15, 0.06, 1.0)
    alluvial = np.clip((valley - 0.10) / 0.28, 0.0, 1.0)

    # Explicit fertile Nile Delta & Nile Valley oasis boost (matches Victoria 3 steam_14.jpg!)
    u_norm = (np.arange(MASK_W, dtype=np.float32) + 0.5) / float(MASK_W)
    lon_grid = (-180.0 + 360.0 * u_norm)[None, :]
    wlat_grid = (79.453125 * (1.0 - 2.0 * v_norm))[:, None]
    nile_box = (
        (lon_grid > 28.5) & (lon_grid < 33.6) & (wlat_grid > 12.0) & (wlat_grid < 23.0)
    ).astype(np.float32)
    nile_fertile = nile_box * np.clip(alluvial * 1.35 + ba[:, :, 0] * 0.85, 0.0, 1.0) * land_ok

    desert_ok = np.clip(1.0 - bb[:, :, 2] * 1.50 * (1.0 - np.clip(alluvial * 1.55 + nile_fertile * 1.4, 0.0, 1.0)), 0.0, 1.0)

    arable_gate = land_eroded * slope_ok * elev_ok * snow_ok * lat_ok * wet_ok * forest_clear * desert_ok
    plains_w = np.clip(ba[:, :, 0] * 1.38 + ba[:, :, 3] * 0.48 + alluvial * 1.20 + nile_fertile * 1.2, 0.0, 1.0)

    # Combine rural agricultural belts + fertile Nile/Po/North-China/Western-Europe alluvial basins
    euro_f = np.clip((city_farm_euro * 1.02 + alluvial * 0.34 * (1.0 - city_farm_paddy)) * plains_w * arable_gate, 0.0, 1.0)
    paddy_f = np.clip((city_farm_paddy * 1.04 + alluvial * 0.72 * (city_farm_paddy > 0.03) + nile_fertile * 0.92) * plains_w * arable_gate, 0.0, 1.0)
    euro_f *= (1.0 - nile_fertile * 0.90)
    # Keep urban cobblestone strictly on dry land
    urban_f = np.clip(urban_base * land_ok * (1.0 - np.clip((slope4 - 0.55) / 0.35, 0.0, 0.85)), 0.0, 1.0)
    # Clear farm fields right inside urban cobblestone cores
    euro_f *= (1.0 - urban_f * 0.88)
    paddy_f *= (1.0 - urban_f * 0.88)

    out_rgba = np.empty((MASK_H, MASK_W, 4), dtype=np.uint8)
    out_rgba[:, :, 0] = np.round(euro_f * 255.0).astype(np.uint8)
    out_rgba[:, :, 1] = np.round(paddy_f * 255.0).astype(np.uint8)
    out_rgba[:, :, 2] = np.round(urban_f * 255.0).astype(np.uint8)
    out_rgba[:, :, 3] = np.round(np.clip(ang, 0.0, 1.0) * 255.0).astype(np.uint8)

    out_p = ASSETS_DIR / "world_farmland_mask.png"
    Image.fromarray(out_rgba, mode="RGBA").save(out_p, optimize=True)
    print(f"[stage4] Saved {out_p.name} ({out_p.stat().st_size // 1024} KB)")


def main() -> int:
    build_arch_pbr_atlas()
    build_farmland_and_urban_mask()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
