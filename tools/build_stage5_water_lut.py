"""Stage 5 & 6 Assets Builder:
1. Bakes ``assets/world_bathymetry.png`` (4096x1808 RGB):
   - R: Physical ocean depth [0=coastline shoal .. 1=deep abyssal plain] via wrap-aware multi-scale
        distance transform + oceanic basin/shelf ridge topography (perfectly aligned 1:1 to world_water.png!).
   - G: Coastal wave exposure / fetch [0=sheltered island bay/fjord .. 1=open ocean surf].
   - B: Estuarine silt & nutrient plume bleeding softly from river valleys into coastal waters.
2. Bakes ``assets/terrain/terrain_color_lut.png`` (1024x32 lossless RGB = 32x32x32 3D Color Grading LUT):
   - Victoria 3 signature warm golden sunlit highlights, cool slate-blue shadows, warm olive-sage
     countryside balance, and jewel-like deep Prussian-teal oceans.
3. Bakes ``assets/terrain/paper_map_parchment.png`` (1024x1024 seamless RGB):
   - R: Fine antique linen/parchment fiber weave
   - G: Organic watercolor ink-bleed dissolve noise for the Stage 6 2D paper-map <-> 3D diorama transition
   - B: Soft hand-drawn cartographic stipple / foxing grain
"""

from __future__ import annotations

from pathlib import Path
import cv2
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None

PROJECT_ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = PROJECT_ROOT / "assets"
TERRAIN_DIR = ASSETS_DIR / "terrain"

W = 4096
H = 1808


def _blur_wrap_x(arr: np.ndarray, sigma: float) -> np.ndarray:
    pad = max(8, min(arr.shape[1] // 2, int(round(sigma * 3.0))))
    padded = np.hstack([arr[:, -pad:], arr, arr[:, :pad]])
    b = cv2.GaussianBlur(padded, (0, 0), sigmaX=sigma, sigmaY=sigma)
    return b[:, pad : pad + arr.shape[1]]


def _fbm_wrap_x(h: int, w: int, octaves: list[tuple[int, int, float]], seed: int = 42) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    wsum = 0.0
    for gh, gw, wt in octaves:
        grid = rng.random((gh, gw), dtype=np.float32)
        # Wrap horizontally before cubic upscale so seam at lon +/-180 is 100% invisible!
        grid_p = np.hstack([grid[:, -2:], grid, grid[:, :2]])
        up = cv2.resize(grid_p, (int(round(w * (gw + 4) / gw)), h), interpolation=cv2.INTER_CUBIC)
        px_pad = int(round(w * 2 / gw))
        acc += up[:, px_pad : px_pad + w] * wt
        wsum += wt
    return np.clip(acc / max(wsum, 1e-6), 0.0, 1.0)


def build_bathymetry() -> None:
    print("[stage5] Baking 4096x1808 multi-scale physical ocean bathymetry, wave exposure & estuary plumes...")
    with Image.open(ASSETS_DIR / "world_water.png") as im_w:
        wd = np.asarray(im_w.convert("RGBA"), dtype=np.float32) / 255.0
    with Image.open(ASSETS_DIR / "world_dem.png") as im_d:
        d_raw = np.asarray(im_d.convert("RGBA"))
    elev8 = (d_raw[:, :, 0].astype(np.float32) * 256.0 + d_raw[:, :, 1].astype(np.float32)) / 65535.0
    elev4 = cv2.resize(elev8, (W, H), interpolation=cv2.INTER_AREA)
    del d_raw, elev8

    ocean_mask = (wd[:, :, 1] > 0.35).astype(np.uint8)
    valley = wd[:, :, 3]

    # Wrap-around horizontal padding for exact Euclidean distance across date line
    pad_x = 320
    om_pad = np.hstack([ocean_mask[:, -pad_x:], ocean_mask, ocean_mask[:, :pad_x]])
    dist_pad = cv2.distanceTransform(om_pad, cv2.DIST_L2, 5)
    dist_px = dist_pad[:, pad_x : pad_x + W].astype(np.float32)

    # Multi-scale continental shelf + abyssal slope depth profile
    # 0..10 px: narrow crystal littoral shoals
    # 10..65 px: continental shelf drop-off
    # 65..260 px: deep abyssal basins
    shoal_d = np.clip(dist_px / 12.0, 0.0, 1.0)
    shelf_d = np.clip((dist_px - 3.0) / 56.0, 0.0, 1.0)
    abyss_d = np.clip((dist_px - 20.0) / 210.0, 0.0, 1.0)

    # Organic seabed ridges, sandbanks & basins (prevents sterile concentric contour halos!)
    bathy_noise = _fbm_wrap_x(H, W, [(14, 32, 0.45), (36, 80, 0.32), (90, 200, 0.16), (220, 480, 0.07)], seed=1836)
    shoal_n = _fbm_wrap_x(H, W, [(120, 260, 0.55), (280, 620, 0.45)], seed=1870)

    # Smooth land coastal slope: steep fjord/mountain coasts drop into deep water immediately!
    land_h_blur = _blur_wrap_x(elev4, 4.5)
    steep_drop = np.clip(land_h_blur * 7.5, 0.0, 0.42)

    depth = (
        np.power(shoal_d, 0.85) * 0.22
        + np.power(shelf_d, 0.78) * 0.44
        + np.power(abyss_d, 0.82) * 0.34
    )
    # Apply natural seabed topography & steep fjord drop-off strictly in water
    depth = depth + (bathy_noise - 0.5) * 0.24 * np.clip(dist_px / 8.0, 0.0, 1.0) + (shoal_n - 0.5) * 0.07 * (1.0 - shelf_d)
    depth = depth + steep_drop * (1.0 - abyss_d) * np.clip(dist_px / 3.0, 0.0, 1.0)
    depth = np.clip(depth, 0.0, 1.0) * ocean_mask.astype(np.float32)

    # Channel G: Coastal wave exposure / fetch (low in tight island archipelagos like Aegean & fjords, high on open coasts!)
    open_water_wide = _blur_wrap_x(ocean_mask.astype(np.float32), 28.0)
    open_water_mid = _blur_wrap_x(ocean_mask.astype(np.float32), 8.0)
    exposure = np.clip((open_water_wide * 0.65 + open_water_mid * 0.35 - 0.22) / 0.62, 0.10, 1.0)
    exposure = exposure * (0.78 + 0.22 * bathy_noise)

    # Channel B: River estuary silt / mineral plume spilling gently off delta mouths into coastal waters
    river_seed = np.clip((valley - 0.16) / 0.45, 0.0, 1.0) * (1.0 - ocean_mask.astype(np.float32))
    plume = _blur_wrap_x(river_seed, 7.5) * 2.4 + _blur_wrap_x(river_seed, 18.0) * 1.2
    plume = np.clip(plume, 0.0, 1.0) * ocean_mask.astype(np.float32) * np.clip(1.0 - dist_px / 38.0, 0.0, 1.0)

    out = np.empty((H, W, 3), dtype=np.uint8)
    out[:, :, 0] = np.round(np.clip(depth, 0.0, 1.0) * 255.0).astype(np.uint8)
    out[:, :, 1] = np.round(np.clip(exposure, 0.0, 1.0) * 255.0).astype(np.uint8)
    out[:, :, 2] = np.round(np.clip(plume, 0.0, 1.0) * 255.0).astype(np.uint8)
    out_p = ASSETS_DIR / "world_bathymetry.png"
    Image.fromarray(out, mode="RGB").save(out_p, optimize=True)
    print(f"[stage5] Saved {out_p.name} ({out_p.stat().st_size // 1024} KB)")


def build_v3_color_lut() -> None:
    print("[stage5] Baking 1024x32 (32x32x32) Victoria 3 Painterly Color Grading LUT...")
    N = 32
    # Horizontal strip: width = N * N = 1024, height = N = 32
    # Slice b in [0..N-1], x within slice = r in [0..N-1], y = g in [0..N-1]
    lut = np.empty((N, N * N, 3), dtype=np.float32)
    coords = np.linspace(0.0, 1.0, N, dtype=np.float32)
    rr, gg = np.meshgrid(coords, coords)  # shape (N, N)
    for bi, b_val in enumerate(coords):
        r = rr.copy()
        g = gg.copy()
        b = np.full_like(r, b_val)

        lum = 0.299 * r + 0.587 * g + 0.114 * b

        # 1. Signature Victoria 3 painterly filmic contrast (rich deep umber mountain shadows + warm sunlit ochre crests!)
        s_r = r + 0.036 * np.sin((r - 0.5) * np.pi) * (1.0 - np.abs(2.0 * r - 1.0) * 0.42)
        s_g = g + 0.032 * np.sin((g - 0.5) * np.pi) * (1.0 - np.abs(2.0 * g - 1.0) * 0.42)
        s_b = b + 0.028 * np.sin((b - 0.5) * np.pi) * (1.0 - np.abs(2.0 * b - 1.0) * 0.42)
        r, g, b = s_r, s_g, s_b

        # 2. Authentic Victoria 3 oil-painting split-toning: warm antique-parchment sunlit mids/highs + rich neutral-warm shadows (NOT icy blue!)
        shadow_w = np.clip((0.42 - lum) / 0.42, 0.0, 1.0) ** 1.35
        mid_w = np.clip(1.0 - np.abs(lum - 0.48) * 2.2, 0.0, 1.0)
        hi_w = np.clip((lum - 0.48) / 0.52, 0.0, 1.0) ** 1.15
        r = r - 0.002 * shadow_w + 0.020 * mid_w + 0.028 * hi_w
        g = g - 0.004 * shadow_w + 0.010 * mid_w + 0.014 * hi_w
        b = b + 0.004 * shadow_w - 0.014 * mid_w - 0.018 * hi_w

        # 3. Harmonize green plains toward Victoria 3 warm antique ochre-olive while preserving jewel-like turquoise/teal coastal seas!
        green_excess = np.clip((g - np.maximum(r, b)) * 2.8, 0.0, 1.0) * np.clip((g - b) * 3.0, 0.0, 1.0)
        blue_teal = np.clip((b - r) * 2.6, 0.0, 1.0)
        r = r + 0.068 * green_excess * (0.30 + 0.70 * lum) - 0.008 * blue_teal
        g = g - 0.014 * green_excess + 0.016 * blue_teal
        b = b - 0.020 * green_excess + 0.006 * blue_teal

        # 4. Refined low-saturation tabletop diorama harmony (matches Vic3 Jiangnan reference exact gamut!)
        lum2 = 0.299 * r + 0.587 * g + 0.114 * b
        sat_boost = 0.90 - 0.08 * green_excess - 0.03 * blue_teal
        r = lum2 + (r - lum2) * sat_boost
        g = lum2 + (g - lum2) * sat_boost
        b = lum2 + (b - lum2) * sat_boost

        lut[:, bi * N : (bi + 1) * N, 0] = np.clip(r, 0.0, 1.0)
        lut[:, bi * N : (bi + 1) * N, 1] = np.clip(g, 0.0, 1.0)
        lut[:, bi * N : (bi + 1) * N, 2] = np.clip(b, 0.0, 1.0)

    TERRAIN_DIR.mkdir(parents=True, exist_ok=True)
    out_p = TERRAIN_DIR / "terrain_color_lut.png"
    Image.fromarray(np.round(lut * 255.0).astype(np.uint8), mode="RGB").save(out_p, optimize=True)
    print(f"[stage5] Saved {out_p.name} ({out_p.stat().st_size // 1024} KB)")


def build_parchment_dissolve() -> None:
    print("[stage6] Baking 1024x1024 seamless antique parchment weave & organic watercolor dissolve mask...")
    S = 1024
    rng = np.random.default_rng(1837)

    def tile_noise(grid_n: int) -> np.ndarray:
        g = rng.random((grid_n, grid_n), dtype=np.float32)
        gp = np.pad(g, ((2, 2), (2, 2)), mode="wrap")
        up_sz = int(round(S * (grid_n + 4) / grid_n))
        up = cv2.resize(gp, (up_sz, up_sz), interpolation=cv2.INTER_CUBIC)
        p = int(round(S * 2 / grid_n))
        return up[p : p + S, p : p + S]

    # R: fine antique laid-paper linen weave
    xs = np.linspace(0.0, 2.0 * np.pi * 96.0, S, endpoint=False, dtype=np.float32)
    ys = np.linspace(0.0, 2.0 * np.pi * 64.0, S, endpoint=False, dtype=np.float32)
    weave = 0.5 + 0.16 * np.sin(xs)[None, :] + 0.12 * np.sin(ys)[:, None]
    fiber = tile_noise(64) * 0.45 + tile_noise(192) * 0.35 + tile_noise(384) * 0.20
    parch_r = np.clip(weave * 0.45 + fiber * 0.55, 0.0, 1.0)

    # G: rich organic multi-octave watercolor cloud noise for paper->3D dissolve
    dissolve_g = (
        tile_noise(8) * 0.42
        + tile_noise(20) * 0.28
        + tile_noise(48) * 0.18
        + tile_noise(128) * 0.12
    )
    dissolve_g = np.clip((dissolve_g - dissolve_g.min()) / max(dissolve_g.max() - dissolve_g.min(), 1e-5), 0.0, 1.0)

    # B: subtle antique cartographic foxing / parchment aging stain
    stain_b = np.clip(tile_noise(12) * 0.6 + tile_noise(32) * 0.4, 0.0, 1.0)

    out = np.empty((S, S, 3), dtype=np.uint8)
    out[:, :, 0] = np.round(parch_r * 255.0).astype(np.uint8)
    out[:, :, 1] = np.round(dissolve_g * 255.0).astype(np.uint8)
    out[:, :, 2] = np.round(stain_b * 255.0).astype(np.uint8)
    out_p = TERRAIN_DIR / "paper_map_parchment.png"
    Image.fromarray(out, mode="RGB").save(out_p, optimize=True)
    print(f"[stage6] Saved {out_p.name} ({out_p.stat().st_size // 1024} KB)")


def main() -> int:
    build_bathymetry()
    build_v3_color_lut()
    build_parchment_dissolve()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
