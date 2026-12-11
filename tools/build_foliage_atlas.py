"""Generate 1024x1024 Botanical Foliage Card Atlas (Albedo RGBA + Tangent Normal RGB).

Produces crisp, painterly Victoria 3-style alpha-cutout botanical leaf-spray cards
with real fine interior twigs and generous organic air gaps (叶间隙) so 3D trees
show visible branches, lacy leaf silhouettes, and dappled ground shadows instead
of solid geometric spheres/cones:

  - Slot (0,0): Broadleaf Oak / Camphor Leaf-Spray Cluster (airy sub-bunches + twigs)
  - Slot (1,0): Delicate Feathery Broadleaf / Willow / Asian Tree Spray (wider gaps)
  - Slot (0,1): Boreal Spruce / Pine Needle Bough (feathered radiating needle fans)
  - Slot (1,1): Tropical / Oasis Palm Frond (arching rachis + separated pinnae slits)

Outputs:
  - assets/terrain/foliage_cards_albedo.png (1024x1024 RGBA with dilated RGB bleed)
  - assets/terrain/foliage_cards_normal.png (1024x1024 RGB tangent normal map)
"""

from __future__ import annotations

import math
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

PROJECT_ROOT = Path(__file__).resolve().parent.parent
TERRAIN_DIR = PROJECT_ROOT / "assets" / "terrain"
TILE = 512
ATLAS = TILE * 2


def _rot_pt(x: float, y: float, cx: float, cy: float, ang: float) -> tuple[float, float]:
    ca, sa = math.cos(ang), math.sin(ang)
    dx, dy = x - cx, y - cy
    return cx + dx * ca - dy * sa, cy + dx * sa + dy * ca


def _draw_leaf(
    rgb: np.ndarray,
    alpha: np.ndarray,
    height: np.ndarray,
    cx: float,
    cy: float,
    length: float,
    width: float,
    angle: float,
    col_base: np.ndarray,
    col_tip: np.ndarray,
    z_layer: float,
    pointed: float = 0.72,
) -> None:
    """Rasterize a single organic pointed botanical leaf with curved height profile."""
    pad = int(math.ceil(max(length, width) * 1.25)) + 2
    x0 = max(0, int(cx) - pad)
    x1 = min(TILE, int(cx) + pad + 1)
    y0 = max(0, int(cy) - pad)
    y1 = min(TILE, int(cy) + pad + 1)
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    dx = xx - cx
    dy = yy - cy
    ca, sa = math.cos(-angle), math.sin(-angle)
    u = (dx * ca - dy * sa) / max(length, 1.0)  # [-1..+1] along leaf axis
    v = (dx * sa + dy * ca) / max(width, 1.0)   # [-1..+1] across leaf width

    # Pointed ovate silhouette: fuller toward base, tapering cleanly to tip
    u_cl = np.clip(u, -1.0, 1.0)
    env = np.sqrt(np.maximum(0.0, 1.0 - u_cl * u_cl)) * (1.0 - pointed * 0.32 * np.maximum(0.0, u_cl))
    env = np.where(np.abs(u) <= 1.0, env, 0.0)
    dist_edge = env - np.abs(v)
    # Soft anti-aliased leaf rim (~1.2 px)
    cov = np.clip(dist_edge * (width * 0.65), 0.0, 1.0)
    mask = cov > 0.02
    if not np.any(mask):
        return

    # Subtle 3D leaf camber + central midrib crease for realistic normal map
    camber = np.clip(1.0 - (v / np.maximum(env, 0.08)) ** 2, 0.0, 1.0)
    midrib = np.exp(-np.abs(v) * 6.5) * 0.14
    leaf_h = z_layer + camber * 0.24 - midrib * 0.08

    # Painterly color gradient from base to sunlit tip + subtle vein sheen
    t_tip = np.clip((u + 1.0) * 0.5, 0.0, 1.0)
    leaf_col = col_base[None, None, :] * (1.0 - t_tip[:, :, None]) + col_tip[None, None, :] * t_tip[:, :, None]
    leaf_col = leaf_col * (0.86 + 0.22 * camber[:, :, None] + 0.08 * midrib[:, :, None])

    cur_a = alpha[y0:y1, x0:x1]
    cur_h = height[y0:y1, x0:x1]
    # Layer front-to-back softly so upper leaves cleanly overlap lower leaves
    front = mask & ((leaf_h >= cur_h - 0.06) | (cur_a < 0.35))
    blend = np.where(front, cov, 0.0)
    if not np.any(blend > 0.01):
        return
    b3 = blend[:, :, None]
    rgb[y0:y1, x0:x1] = rgb[y0:y1, x0:x1] * (1.0 - b3) + leaf_col * b3
    alpha[y0:y1, x0:x1] = np.maximum(cur_a, blend)
    height[y0:y1, x0:x1] = np.where(blend > 0.35, np.maximum(cur_h, leaf_h), cur_h)


def _draw_twig(
    rgb: np.ndarray,
    alpha: np.ndarray,
    height: np.ndarray,
    p0: tuple[float, float],
    p1: tuple[float, float],
    r0: float,
    r1: float,
    col: np.ndarray,
    z_layer: float,
) -> None:
    """Draw a tapered woody branch/twig with smooth anti-aliasing."""
    min_x = max(0, int(min(p0[0], p1[0]) - max(r0, r1) - 3))
    max_x = min(TILE, int(max(p0[0], p1[0]) + max(r0, r1) + 4))
    min_y = max(0, int(min(p0[1], p1[1]) - max(r0, r1) - 3))
    max_y = min(TILE, int(max(p0[1], p1[1]) + max(r0, r1) + 4))
    if max_x <= min_x or max_y <= min_y:
        return
    yy, xx = np.mgrid[min_y:max_y, min_x:max_x].astype(np.float32)
    vx, vy = p1[0] - p0[0], p1[1] - p0[1]
    seg_l2 = max(vx * vx + vy * vy, 1e-4)
    t = np.clip(((xx - p0[0]) * vx + (yy - p0[1]) * vy) / seg_l2, 0.0, 1.0)
    px = p0[0] + t * vx
    py = p0[1] + t * vy
    dist = np.hypot(xx - px, yy - py)
    rad = r0 * (1.0 - t) + r1 * t
    cov = np.clip((rad - dist) * 0.9 + 0.5, 0.0, 1.0)
    mask = cov > 0.02
    if not np.any(mask):
        return
    cyl_h = z_layer + np.sqrt(np.maximum(0.0, 1.0 - np.clip(dist / np.maximum(rad, 0.5), 0.0, 1.0) ** 2)) * 0.16
    b3 = cov[:, :, None]
    rgb[min_y:max_y, min_x:max_x] = rgb[min_y:max_y, min_x:max_x] * (1.0 - b3) + col[None, None, :] * b3
    alpha[min_y:max_y, min_x:max_x] = np.maximum(alpha[min_y:max_y, min_x:max_x], cov)
    height[min_y:max_y, min_x:max_x] = np.where(cov > 0.35, np.maximum(height[min_y:max_y, min_x:max_x], cyl_h), height[min_y:max_y, min_x:max_x])


def _make_broadleaf_tile(rng: np.random.Generator, airy: bool = False) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Slot (0,0) lush oak/camphor or Slot (1,0) airy delicate Asian/willow leaf-cluster card with crooked sub-twigs & crisp gaps."""
    rgb = np.zeros((TILE, TILE, 3), dtype=np.float32)
    alpha = np.zeros((TILE, TILE), dtype=np.float32)
    height = np.zeros((TILE, TILE), dtype=np.float32)

    bark_dark = np.array([0.16, 0.115, 0.08], dtype=np.float32)
    bark_mid = np.array([0.24, 0.18, 0.125], dtype=np.float32)

    # Organic gnarled crooked woody branch forks (树杈) supporting lush separated botanical leaf bunches!
    fork_c = (TILE * 0.50, TILE * 0.75)
    _draw_twig(rgb, alpha, height, (TILE * 0.49, TILE * 0.94), fork_c, 6.2, 4.6, bark_dark, 0.48)

    crooked_twigs = [
        [fork_c, (TILE * 0.37, TILE * 0.63), (TILE * 0.24, TILE * 0.50), (TILE * 0.17, TILE * 0.38)],
        [fork_c, (TILE * 0.63, TILE * 0.61), (TILE * 0.76, TILE * 0.47), (TILE * 0.84, TILE * 0.35)],
        [fork_c, (TILE * 0.44, TILE * 0.52), (TILE * 0.39, TILE * 0.33), (TILE * 0.34, TILE * 0.18)],
        [fork_c, (TILE * 0.56, TILE * 0.50), (TILE * 0.64, TILE * 0.32), (TILE * 0.69, TILE * 0.19)],
        [(TILE * 0.37, TILE * 0.63), (TILE * 0.22, TILE * 0.66)],
        [(TILE * 0.63, TILE * 0.61), (TILE * 0.79, TILE * 0.64)],
    ]
    for pts in crooked_twigs:
        for i in range(len(pts) - 1):
            r0 = max(1.8, 4.4 - i * 1.0)
            r1 = max(1.2, r0 - 0.9)
            _draw_twig(rgb, alpha, height, pts[i], pts[i + 1], r0, r1, bark_mid if i > 0 else bark_dark, 0.50 + i * 0.02)

    # Lush cohesive botanical leaf sub-clusters perched directly on twig ends, leaving crisp open air gaps (叶间隙)
    # and visible dark forked interior branches between sub-clusters — holds crisp silhouette at every mip level!
    if airy:
        clusters = [
            (0.20, 0.42, 0.125, 72),
            (0.80, 0.40, 0.125, 72),
            (0.36, 0.22, 0.132, 78),
            (0.66, 0.23, 0.130, 76),
            (0.21, 0.64, 0.098, 46),
            (0.79, 0.62, 0.098, 46),
            (0.50, 0.38, 0.095, 40),
        ]
        leaf_scale = 0.70
    else:
        clusters = [
            (0.21, 0.42, 0.142, 92),
            (0.79, 0.40, 0.142, 92),
            (0.36, 0.22, 0.146, 98),
            (0.66, 0.23, 0.144, 96),
            (0.22, 0.64, 0.110, 62),
            (0.78, 0.62, 0.110, 62),
            (0.50, 0.38, 0.112, 60),
        ]
        leaf_scale = 0.80

    # Warm sun-baked Victoria 3 olive-moss / sage-ochre woodland palette (harmonizes 1:1 with warm meadow grass gamut!)
    palette_pairs = [
        (np.array([0.21, 0.27, 0.12], np.float32), np.array([0.36, 0.41, 0.19], np.float32)),
        (np.array([0.26, 0.31, 0.13], np.float32), np.array([0.43, 0.46, 0.21], np.float32)),
        (np.array([0.17, 0.23, 0.11], np.float32), np.array([0.31, 0.36, 0.17], np.float32)),
        (np.array([0.32, 0.35, 0.16], np.float32), np.array([0.49, 0.49, 0.23], np.float32)),
    ]

    for z_off, shade_mul in [(0.16, 0.62), (0.42, 0.88), (0.68, 1.12)]:
        for cx_f, cy_f, rad_f, n_tot in clusters:
            n_l = max(10, n_tot // 3)
            for _ in range(n_l):
                r_d = (rng.random() ** 0.65) * rad_f * TILE
                th = rng.random() * math.tau
                lx = float(np.clip(cx_f * TILE + math.cos(th) * r_d, 20.0, TILE - 20.0))
                ly = float(np.clip(cy_f * TILE + math.sin(th) * r_d, 20.0, TILE - 20.0))
                ang = math.atan2(ly - cy_f * TILE, lx - cx_f * TILE) + rng.normal(0.0, 0.62)
                l_len = rng.uniform(16.0, 25.0) * leaf_scale
                l_wid = l_len * rng.uniform(0.46, 0.68)
                c0, c1 = palette_pairs[int(rng.integers(0, len(palette_pairs)))]
                top_lift = 0.80 + 0.34 * (1.0 - ly / float(TILE))
                _draw_leaf(
                    rgb, alpha, height,
                    lx, ly, l_len, l_wid, ang,
                    np.clip(c0 * shade_mul * top_lift, 0.0, 1.0),
                    np.clip(c1 * shade_mul * top_lift, 0.0, 1.0),
                    z_off + rng.uniform(0.0, 0.16),
                    pointed=0.80,
                )

    # Forefront glimpses of dark woody forks emerging cleanly between lower leaf gaps
    _draw_twig(rgb, alpha, height, (TILE * 0.49, TILE * 0.90), fork_c, 5.2, 3.6, bark_dark, 0.76)
    _draw_twig(rgb, alpha, height, fork_c, (TILE * 0.39, TILE * 0.64), 3.4, 1.9, bark_dark, 0.72)
    _draw_twig(rgb, alpha, height, fork_c, (TILE * 0.61, TILE * 0.62), 3.3, 1.9, bark_dark, 0.72)
    return rgb, alpha, height


def _make_conifer_tile(rng: np.random.Generator) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Slot (0,1) Lush Feathered Boreal Spruce / Pine Needle Bough with dense sub-shoots & jagged pine gaps."""
    rgb = np.zeros((TILE, TILE, 3), dtype=np.float32)
    alpha = np.zeros((TILE, TILE), dtype=np.float32)
    height = np.zeros((TILE, TILE), dtype=np.float32)

    bark_c = np.array([0.20, 0.145, 0.095], dtype=np.float32)
    n_deep = np.array([0.14, 0.21, 0.12], dtype=np.float32)
    n_mid = np.array([0.22, 0.30, 0.16], dtype=np.float32)
    n_tip = np.array([0.34, 0.40, 0.22], dtype=np.float32)

    _draw_twig(rgb, alpha, height, (TILE * 0.50, TILE * 0.94), (TILE * 0.50, TILE * 0.08), 5.5, 1.8, bark_c, 0.35)

    # Multi-tier spruce boughs + drooping secondary needle shoots for rich authentic Scandinavian spruce silhouette!
    primary_boughs = [
        ((TILE * 0.50, TILE * 0.84), (TILE * 0.10, TILE * 0.72)),
        ((TILE * 0.50, TILE * 0.84), (TILE * 0.90, TILE * 0.72)),
        ((TILE * 0.50, TILE * 0.70), (TILE * 0.14, TILE * 0.56)),
        ((TILE * 0.50, TILE * 0.70), (TILE * 0.86, TILE * 0.56)),
        ((TILE * 0.50, TILE * 0.55), (TILE * 0.18, TILE * 0.42)),
        ((TILE * 0.50, TILE * 0.55), (TILE * 0.82, TILE * 0.42)),
        ((TILE * 0.50, TILE * 0.41), (TILE * 0.24, TILE * 0.29)),
        ((TILE * 0.50, TILE * 0.41), (TILE * 0.76, TILE * 0.29)),
        ((TILE * 0.50, TILE * 0.28), (TILE * 0.32, TILE * 0.18)),
        ((TILE * 0.50, TILE * 0.28), (TILE * 0.68, TILE * 0.18)),
        ((TILE * 0.50, TILE * 0.22), (TILE * 0.50, TILE * 0.07)),
    ]

    all_shoots = list(primary_boughs)
    for p0, p1 in primary_boughs[:-1]:
        b_ang = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
        b_len = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
        for frac in (0.32, 0.64):
            sx = p0[0] + (p1[0] - p0[0]) * frac
            sy = p0[1] + (p1[1] - p0[1]) * frac
            for side in (-1.0, 1.0):
                s_ang = b_ang + side * 0.56
                s_len = b_len * (0.34 if frac < 0.5 else 0.26)
                all_shoots.append(((sx, sy), (sx + math.cos(s_ang) * s_len, sy + math.sin(s_ang) * s_len)))

    for p0, p1 in all_shoots:
        _draw_twig(rgb, alpha, height, p0, p1, 2.8, 1.0, bark_c, 0.38)
        b_ang = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
        b_len = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
        steps = max(12, int(b_len / 5.5))
        for si in range(steps):
            t = (si + 0.5) / float(steps)
            bx = p0[0] + (p1[0] - p0[0]) * t
            by = p0[1] + (p1[1] - p0[1]) * t
            for side in (-1.0, 1.0):
                n_ang = b_ang + side * rng.uniform(0.38, 1.08)
                n_len = rng.uniform(22.0, 38.0) * (1.0 - 0.30 * t)
                n_wid = rng.uniform(5.2, 8.4)
                nx = float(np.clip(bx + math.cos(n_ang) * n_len * 0.45, 14.0, TILE - 14.0))
                ny = float(np.clip(by + math.sin(n_ang) * n_len * 0.45, 14.0, TILE - 14.0))
                top_lift = 0.82 + 0.34 * (1.0 - ny / float(TILE))
                c_b = (n_deep if rng.random() < 0.45 else n_mid) * top_lift
                c_t = n_tip * top_lift
                _draw_leaf(
                    rgb, alpha, height,
                    nx, ny, n_len * 0.54, n_wid, n_ang,
                    np.clip(c_b, 0.0, 1.0), np.clip(c_t, 0.0, 1.0),
                    0.32 + rng.uniform(0.0, 0.42),
                    pointed=0.92,
                )

    return rgb, alpha, height


def _make_palm_tile(rng: np.random.Generator) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Slot (1,1) Feathered Tropical / Oasis Palm Frond with crisp open pinnae slits."""
    rgb = np.zeros((TILE, TILE, 3), dtype=np.float32)
    alpha = np.zeros((TILE, TILE), dtype=np.float32)
    height = np.zeros((TILE, TILE), dtype=np.float32)

    stem_col = np.array([0.31, 0.32, 0.16], dtype=np.float32)
    leaf_b = np.array([0.22, 0.29, 0.13], dtype=np.float32)
    leaf_t = np.array([0.39, 0.43, 0.20], dtype=np.float32)

    # Arching central frond spine from bottom (0.50, 0.94) to top (0.50, 0.08)
    spine_pts = []
    for i in range(20):
        t = i / 19.0
        sx = TILE * (0.50 + 0.04 * math.sin(t * math.pi))
        sy = TILE * (0.94 - 0.86 * t)
        spine_pts.append((sx, sy))
    for i in range(len(spine_pts) - 1):
        t = i / float(len(spine_pts) - 1)
        _draw_twig(rgb, alpha, height, spine_pts[i], spine_pts[i + 1], 5.5 * (1.0 - 0.65 * t), 5.5 * (1.0 - 0.65 * (t + 0.05)), stem_col, 0.55)

    # 15 pairs of long slender feathered palm leaflets with distinct open slits between pinnae!
    for i in range(2, 18):
        t = i / 18.0
        bx, by = spine_pts[i]
        env = math.sin(t * math.pi) ** 0.72
        for side in (-1.0, 1.0):
            ang = (-math.pi * 0.5) + side * (0.88 + 0.28 * (1.0 - t) + rng.uniform(-0.08, 0.08))
            p_len = (58.0 + 96.0 * env) * rng.uniform(0.92, 1.06)
            p_wid = 8.5 + 3.5 * env
            lx = float(np.clip(bx + math.cos(ang) * p_len * 0.48, 12.0, TILE - 12.0))
            ly = float(np.clip(by + math.sin(ang) * p_len * 0.48, 12.0, TILE - 12.0))
            _draw_leaf(
                rgb, alpha, height,
                lx, ly, p_len * 0.50, p_wid, ang,
                leaf_b * rng.uniform(0.88, 1.06),
                leaf_t * rng.uniform(0.92, 1.10),
                0.42 + rng.uniform(0.0, 0.25),
                pointed=0.95,
            )

    return rgb, alpha, height


def _dilate_rgb_bleed(rgb: np.ndarray, alpha: np.ndarray, iters: int = 12) -> np.ndarray:
    """Propagate leaf colors outward into transparent pixels so GPU mipmapping NEVER produces dark borders."""
    out = rgb.copy()
    valid = (alpha > 0.15).astype(np.float32)
    kernel = np.array([[0.0, 1.0, 0.0], [1.0, 1.0, 1.0], [0.0, 1.0, 0.0]], dtype=np.float32)
    for _ in range(iters):
        w_sum = cv2.filter2D(valid, -1, kernel, borderType=cv2.BORDER_REPLICATE)
        need = (valid < 0.5) & (w_sum > 0.01)
        if not np.any(need):
            break
        for c in range(3):
            c_sum = cv2.filter2D(out[:, :, c] * valid, -1, kernel, borderType=cv2.BORDER_REPLICATE)
            out[:, :, c] = np.where(need, c_sum / np.maximum(w_sum, 1e-5), out[:, :, c])
        valid = np.where(need, 1.0, valid)
    return np.clip(out, 0.0, 1.0)


def _height_to_normal(height: np.ndarray, alpha: np.ndarray, strength: float = 5.5) -> np.ndarray:
    """Compute crisp tangent-space RGB normal map from botanical leaf heightfield."""
    h_smooth = cv2.GaussianBlur(height, (3, 3), 0.7)
    gx = cv2.Sobel(h_smooth, cv2.CV_32F, 1, 0, ksize=3) * strength
    gy = cv2.Sobel(h_smooth, cv2.CV_32F, 0, 1, ksize=3) * strength
    nx = -gx
    ny = -gy
    nz = np.ones_like(nx)
    inv_l = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-6)
    nrm = np.stack([nx * inv_l, ny * inv_l, nz * inv_l], axis=-1)
    # Neutral up-normal in empty areas
    nrm = np.where(alpha[:, :, None] > 0.08, nrm, np.array([0.0, 0.0, 1.0], dtype=np.float32))
    return np.clip(nrm * 0.5 + 0.5, 0.0, 1.0)


def main() -> int:
    TERRAIN_DIR.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(18360512)

    print("[foliage_atlas] Painting 1024x1024 botanical alpha-cutout leaf-spray atlas...")
    t00 = _make_broadleaf_tile(rng, airy=False)
    t10 = _make_broadleaf_tile(rng, airy=True)
    t01 = _make_conifer_tile(rng)
    t11 = _make_palm_tile(rng)

    atlas_rgb = np.zeros((ATLAS, ATLAS, 3), dtype=np.float32)
    atlas_a = np.zeros((ATLAS, ATLAS), dtype=np.float32)
    atlas_n = np.zeros((ATLAS, ATLAS, 3), dtype=np.float32)

    slots = [
        (0, 0, "broadleaf_oak", t00),
        (1, 0, "broadleaf_airy", t10),
        (0, 1, "conifer_bough", t01),
        (1, 1, "palm_frond", t11),
    ]
    for col, row, name, (rgb, alp, hgt) in slots:
        rgb_bleed = _dilate_rgb_bleed(rgb, alp, iters=16)
        nrm = _height_to_normal(hgt, alp, strength=5.2)
        y0, y1 = row * TILE, (row + 1) * TILE
        x0, x1 = col * TILE, (col + 1) * TILE
        atlas_rgb[y0:y1, x0:x1] = rgb_bleed
        atlas_a[y0:y1, x0:x1] = alp
        atlas_n[y0:y1, x0:x1] = nrm
        cov_pct = 100.0 * float((alp > 0.45).mean())
        print(f"  - slot ({col},{row}) {name:16s} alpha_coverage={cov_pct:.1f}%")

    rgba = np.concatenate([atlas_rgb, atlas_a[:, :, None]], axis=-1)
    out_alb = TERRAIN_DIR / "foliage_cards_albedo.png"
    out_nrm = TERRAIN_DIR / "foliage_cards_normal.png"
    Image.fromarray(np.round(np.clip(rgba, 0.0, 1.0) * 255.0).astype(np.uint8), mode="RGBA").save(out_alb, optimize=True)
    Image.fromarray(np.round(np.clip(atlas_n, 0.0, 1.0) * 255.0).astype(np.uint8), mode="RGB").save(out_nrm, optimize=True)
    print(f"[foliage_atlas] Saved {out_alb.name} ({out_alb.stat().st_size // 1024} KB) & {out_nrm.name} ({out_nrm.stat().st_size // 1024} KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
