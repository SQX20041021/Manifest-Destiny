#!/usr/bin/env python3
"""Generate seamless 512x512 high-frequency painterly plains micro-detail Albedo + Normal maps.

Designed for dual-scale golden-angle stochastic tiling in map_3d_terrain.gdshader:
- Crisp fine grass blades, wild scrub tufts, warm dry-straw flecks & tiny pale gravel specks
- Matching tangent-space Detail Normal map catching grazing sunlight across flat meadows
- Strictly zero-mean / neutral-luma normalized (~0.50 mid-grey) so it modulates underlying biome colors cleanly!
"""

from __future__ import annotations

from pathlib import Path
import cv2
import numpy as np
from PIL import Image

PROJECT_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = PROJECT_ROOT / "assets" / "terrain"
SZ = 512


def _periodic_fbm(sz: int, freqs: list[tuple[int, float]], seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((sz, sz), dtype=np.float32)
    w_sum = 0.0
    for f, w in freqs:
        g = rng.random((f, f), dtype=np.float32)
        # Pad by wrapping edges for 100% seamless tileable bicubic upsampling
        g_pad = np.pad(g, ((1, 2), (1, 2)), mode="wrap")
        up = cv2.resize(g_pad, (sz + int(round(3 * sz / f)), sz + int(round(3 * sz / f))), interpolation=cv2.INTER_CUBIC)
        off = int(round(sz / f))
        acc += up[off : off + sz, off : off + sz] * w
        w_sum += w
    return acc / max(w_sum, 1e-6)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(18360919)

    # 1. Multi-scale organic soil & grass clump heightfield (100% tileable)
    clump_lo = _periodic_fbm(SZ, [(8, 0.45), (16, 0.35), (32, 0.20)], seed=101)
    clump_hi = _periodic_fbm(SZ, [(32, 0.35), (64, 0.40), (128, 0.25)], seed=202)
    grain_fine = _periodic_fbm(SZ, [(96, 0.45), (192, 0.55)], seed=303)

    # 2. Painterly crisp fine directional wild-grass stalks, dry earth crevices & gravel flecks (breaks up smooth brush blur!)
    blades_h = np.zeros((SZ, SZ), dtype=np.float32)
    blades_warm = np.zeros((SZ, SZ), dtype=np.float32)
    blades_dark = np.zeros((SZ, SZ), dtype=np.float32)
    n_blades = 24000
    xs = rng.uniform(0, SZ, n_blades)
    ys = rng.uniform(0, SZ, n_blades)
    lens = rng.uniform(2.0, 6.5, n_blades)
    angs = rng.uniform(0.0, 2.0 * np.pi, n_blades)
    kinds = rng.random(n_blades)

    for i in range(n_blades):
        x0, y0 = float(xs[i]), float(ys[i])
        dx = float(np.cos(angs[i]) * lens[i])
        dy = float(np.sin(angs[i]) * lens[i])
        k = float(kinds[i])
        p0 = (int(round(x0)), int(round(y0)))
        p1 = (int(round(x0 + dx)), int(round(y0 + dy)))
        # Draw wrapped across tile boundaries
        for ox in (-SZ, 0, SZ):
            for oy in (-SZ, 0, SZ):
                ax, ay = p0[0] + ox, p0[1] + oy
                bx, by = p1[0] + ox, p1[1] + oy
                if (-10 <= ax <= SZ + 10 or -10 <= bx <= SZ + 10) and (-10 <= ay <= SZ + 10 or -10 <= by <= SZ + 10):
                    if k < 0.28:
                        cv2.line(blades_dark, (ax, ay), (bx, by), 0.72, thickness=1, lineType=cv2.LINE_AA)
                        cv2.line(blades_h, (ax, ay), (bx, by), 0.32, thickness=1, lineType=cv2.LINE_AA)
                    elif k < 0.50:
                        cv2.line(blades_warm, (ax, ay), (bx, by), 0.80, thickness=1, lineType=cv2.LINE_AA)
                        cv2.line(blades_h, (ax, ay), (bx, by), 0.85, thickness=1, lineType=cv2.LINE_AA)
                    else:
                        cv2.line(blades_h, (ax, ay), (bx, by), 0.62, thickness=1, lineType=cv2.LINE_AA)

    # 3. Crisp scattered pale mineral gravel specks, chalk pebbles & dry soil crumbs
    pebbles = np.zeros((SZ, SZ), dtype=np.float32)
    n_peb = 4200
    pxs = rng.integers(0, SZ, n_peb)
    pys = rng.integers(0, SZ, n_peb)
    prs = rng.choice([1, 1, 1, 2], size=n_peb)
    for i in range(n_peb):
        cx, cy, r = int(pxs[i]), int(pys[i]), int(prs[i])
        val = float(rng.uniform(0.55, 1.0))
        for ox in (-SZ, 0, SZ):
            for oy in (-SZ, 0, SZ):
                ax, ay = cx + ox, cy + oy
                if -4 <= ax <= SZ + 4 and -4 <= ay <= SZ + 4:
                    cv2.circle(pebbles, (ax, ay), r, val, thickness=-1, lineType=cv2.LINE_AA)

    # Combine seamless micro-heightfield
    h_field = (
        clump_lo * 0.24
        + clump_hi * 0.30
        + grain_fine * 0.16
        + blades_h * 0.22
        + pebbles * 0.16
    )
    h_field = (h_field - h_field.mean()) / max(float(h_field.std()), 1e-4)
    h_field = np.clip(0.5 + h_field * 0.18, 0.0, 1.0)

    # Build high-micro-contrast neutral-centered Detail Albedo (0.50 = neutral, crisp dry-grass/gravel grain!)
    alb = np.full((SZ, SZ, 3), 0.50, dtype=np.float32)
    # Organic soil/tuft micro-luminance contrast (sharper micro-grain breaks flat meaty plains!)
    micro_c = (clump_hi - 0.5) * 0.34 + (grain_fine - 0.5) * 0.28 + (blades_h - 0.35) * 0.20
    alb[:, :, 0] += micro_c
    alb[:, :, 1] += micro_c * 1.03
    alb[:, :, 2] += micro_c * 0.84
    # Deep crisp scrub/grass root crevices
    alb[:, :, 0] -= blades_dark * 0.22
    alb[:, :, 1] -= blades_dark * 0.17
    alb[:, :, 2] -= blades_dark * 0.24
    # Warm dry golden-straw flecks & parched grass tips
    alb[:, :, 0] += blades_warm * 0.23
    alb[:, :, 1] += blades_warm * 0.17
    alb[:, :, 2] -= blades_warm * 0.05
    # Crisp pale limestone gravel & dusty earth crumbs
    alb[:, :, 0] += pebbles * 0.28
    alb[:, :, 1] += pebbles * 0.24
    alb[:, :, 2] += pebbles * 0.17

    # Re-center RGB channels strictly around 0.50 so overall biome color never drifts!
    for ch in range(3):
        alb[:, :, ch] = np.clip(alb[:, :, ch] - alb[:, :, ch].mean() + 0.50, 0.10, 0.92)

    # Compute crisp periodic tangent-space Detail Normal via central difference (wrapped!)
    hx = (np.roll(h_field, -1, axis=1) - np.roll(h_field, 1, axis=1)) * 0.5
    hy = (np.roll(h_field, -1, axis=0) - np.roll(h_field, 1, axis=0)) * 0.5
    strength = 6.4
    nx = -hx * strength
    ny = -hy * strength
    nz = np.ones_like(nx)
    inv_l = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nrm = np.stack([nx * inv_l * 0.5 + 0.5, ny * inv_l * 0.5 + 0.5, nz * inv_l * 0.5 + 0.5], axis=2)

    out_alb = OUT_DIR / "plains_detail_albedo.png"
    out_nrm = OUT_DIR / "plains_detail_normal.png"
    Image.fromarray(np.round(alb * 255.0).astype(np.uint8), mode="RGB").save(out_alb, optimize=True)
    Image.fromarray(np.round(np.clip(nrm, 0.0, 1.0) * 255.0).astype(np.uint8), mode="RGB").save(out_nrm, optimize=True)
    print(f"[detail] Saved {out_alb.name} ({out_alb.stat().st_size // 1024} KB) & {out_nrm.name} ({out_nrm.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
