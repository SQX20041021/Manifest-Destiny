"""High-resolution antique parchment paper-map renderer for the 8192x3616 isotropic world atlas."""

from __future__ import annotations

import colorsys
import math
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

Image.MAX_IMAGE_PIXELS = None

from world_spec import ATLAS_SIZE, EXTENT, OUT_ATLAS, lonlat_to_px

OVERLORD_COLOR_SUBJECT_TYPES = {"vassal", "colony", "dominion"}


def effective_color_owner(cid: str, countries: dict[str, dict]) -> str:
    """Resolve effective map fill color owner: vassal/colony/dominion adopt overlord color; protectorate keeps own."""
    cur = str(cid or "")
    seen: set[str] = set()
    while cur and cur not in seen:
        seen.add(cur)
        meta = countries.get(cur) or {}
        ov = str(meta.get("subject_of") or "")
        stype = str(meta.get("subject_type") or "")
        if not ov or ov not in countries or stype not in OVERLORD_COLOR_SUBJECT_TYPES:
            break
        cur = ov
    return cur


def _neighbor_diff_mask(arr: np.ndarray, both_positive: bool = False) -> np.ndarray:
    """Boolean mask of 4-connected pixels differing in label (with horizontal antimeridian wrap)."""
    h, w = arr.shape
    diff = np.zeros((h, w), dtype=bool)
    lr = arr[:, 1:] != arr[:, :-1]
    wrap = arr[:, 0] != arr[:, -1]
    ud = arr[1:, :] != arr[:-1, :]
    if both_positive:
        lr &= (arr[:, 1:] > 0) & (arr[:, :-1] > 0)
        wrap &= (arr[:, 0] > 0) & (arr[:, -1] > 0)
        ud &= (arr[1:, :] > 0) & (arr[:-1, :] > 0)
    diff[:, 1:] |= lr
    diff[:, :-1] |= lr
    diff[:, 0] |= wrap
    diff[:, -1] |= wrap
    diff[1:, :] |= ud
    diff[:-1, :] |= ud
    return diff


def _hex_to_rgb(hex_color: str) -> tuple[int, int, int]:
    h = hex_color.lstrip("#")
    if len(h) != 6:
        return (138, 133, 118)
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def _saturate_rim(rgb: tuple[int, int, int]) -> np.ndarray:
    """Deepened antique ink wash for country perimeter shading."""
    r, g, b = rgb[0] / 255.0, rgb[1] / 255.0, rgb[2] / 255.0
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    s = min(0.76, max(0.28, s * 1.15 + 0.08))
    v = min(0.66, max(0.32, v * 0.72))
    rr, gg, bb = colorsys.hsv_to_rgb(h, s, v)
    return np.array([rr, gg, bb], dtype=np.float32)


def _dec_edge_rim(rgb: tuple[int, int, int]) -> np.ndarray:
    """Clean country-hued thin border ribbon over warm parchment for decentralized polities."""
    r, g, b = rgb[0] / 255.0, rgb[1] / 255.0, rgb[2] / 255.0
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    s = min(0.74, max(0.28, s * 1.06 + 0.05))
    v = min(0.76, max(0.46, v * 0.88))
    rr, gg, bb = colorsys.hsv_to_rgb(h, s, v)
    return np.array([rr, gg, bb], dtype=np.float32)


def _pastel_interior(rgb: tuple[int, int, int]) -> np.ndarray:
    """Warm parchment-harmonized pastel wash for sovereign country interiors."""
    r, g, b = rgb[0] / 255.0, rgb[1] / 255.0, rgb[2] / 255.0
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    if s > 0.05:
        s = max(0.14, min(0.48, s * 0.54))
    v = max(0.60, min(0.86, 0.56 + v * 0.28))
    rr, gg, bb = colorsys.hsv_to_rgb(h, s, v)
    parchment = np.array([224.0 / 255.0, 214.0 / 255.0, 193.0 / 255.0], dtype=np.float32)
    base = np.array([rr, gg, bb], dtype=np.float32)
    return parchment * 0.18 + base * 0.82


def _blur_wrap_x(arr: np.ndarray, sigma: float, pad_x: int = 64) -> np.ndarray:
    """Gaussian blur with periodic horizontal wrap across the antimeridian."""
    px = min(pad_x, arr.shape[1])
    padded = np.hstack([arr[:, -px:], arr, arr[:, :px]])
    blurred = cv2.GaussianBlur(padded, (0, 0), sigmaX=sigma, sigmaY=sigma)
    return blurred[:, px : px + arr.shape[1]]


def _dilate_wrap_x(mask: np.ndarray, ksize: int = 2, pad_x: int = 4) -> np.ndarray:
    """Binary dilation with periodic horizontal wrap across x=0 / x=W-1."""
    px = min(pad_x, mask.shape[1])
    u8 = mask.astype(np.uint8)
    padded = np.hstack([u8[:, -px:], u8, u8[:, :px]])
    dil = cv2.dilate(padded, np.ones((ksize, ksize), np.uint8), iterations=1)
    return dil[:, px : px + mask.shape[1]] > 0


def _load_relief(w: int, h: int, source_dir: Path | None = None) -> tuple[np.ndarray, np.ndarray]:
    """Compute multi-directional land relief shading [0..1] and normalized elevation [0..1] from heightmap.png."""
    hm_path = (source_dir / "map_data" / "heightmap.png") if source_dir else None
    if hm_path is None or not hm_path.exists():
        return np.full((h, w), 0.5, dtype=np.float32), np.zeros((h, w), dtype=np.float32)
    with Image.open(hm_path) as im:
        raw = np.asarray(im)
    if raw.shape == (h * 2, w * 2):
        # 2x2 downsample in int32 strip-wise to avoid giant float32 allocations
        dem = np.empty((h, w), dtype=np.float32)
        scale = 1.0 / (4.0 * 65535.0)
        for y0 in range(0, h, 512):
            y1 = min(h, y0 + 512)
            s = raw[y0 * 2 : y1 * 2, :]
            dem[y0:y1, :] = (
                s[0::2, 0::2].astype(np.float32)
                + s[0::2, 1::2]
                + s[1::2, 0::2]
                + s[1::2, 1::2]
            ) * scale
    elif raw.shape != (h, w):
        dem = np.asarray(Image.fromarray(raw.astype(np.float32)).resize((w, h), Image.Resampling.BILINEAR), dtype=np.float32) / 65535.0
    else:
        dem = raw.astype(np.float32) / 65535.0
    del raw

    dem_s = _blur_wrap_x(dem, 1.2, pad_x=12)
    del dem
    out = np.empty((h, w), dtype=np.float32)
    for y0 in range(0, h, 512):
        y1 = min(h, y0 + 512)
        pad_t = max(0, y0 - 1)
        pad_b = min(h, y1 + 1)
        dem_sl = dem_s[pad_t:pad_b, :]
        gy, gx = np.gradient(dem_sl)
        gx[:, 0] = 0.5 * (dem_sl[:, 1] - dem_sl[:, -1])
        gx[:, -1] = 0.5 * (dem_sl[:, 0] - dem_sl[:, -2])
        sl0 = y0 - pad_t
        sl1 = sl0 + (y1 - y0)
        sx = -15.5 * gx[sl0:sl1, :]
        sy = -15.5 * gy[sl0:sl1, :]
        denom = np.hypot(sx, sy) * 0.65 + 1.0
        s1 = (sx * 0.707 + sy * 0.707 + 0.58) / denom
        s2 = (sx * 0.92 + sy * 0.38 + 0.58) / denom
        out[y0:y1, :] = np.clip(s1 * 0.68 + s2 * 0.32, 0.12, 0.94)
    return out, np.clip(dem_s, 0.0, 1.0)


def _load_font(candidates: list[str], size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for fp in candidates:
        if Path(fp).exists():
            try:
                return ImageFont.truetype(fp, size=size)
            except OSError:
                pass
    return ImageFont.load_default()


def _draw_compass_rose(draw: ImageDraw.ImageDraw, cx: float, cy: float, radius: float) -> None:
    ink_dark = (128, 117, 100)
    ink_light = (184, 174, 155)
    ring_col = (158, 148, 130)
    for k in range(16):
        ang = k * math.pi / 8.0
        r_out = radius * (1.28 if k % 4 == 0 else (0.98 if k % 2 == 0 else 0.72))
        draw.line([(cx, cy), (cx + math.cos(ang) * r_out, cy + math.sin(ang) * r_out)], fill=(192, 182, 163), width=1)
    draw.ellipse([cx - radius, cy - radius, cx + radius, cy + radius], outline=ring_col, width=2)
    draw.ellipse([cx - radius * 0.84, cy - radius * 0.84, cx + radius * 0.84, cy + radius * 0.84], outline=ring_col, width=1)
    for k in range(4):
        ang = k * math.pi / 2.0 - math.pi / 2.0
        a_left = ang - 0.16
        a_right = ang + 0.16
        tip = (cx + math.cos(ang) * radius * 0.92, cy + math.sin(ang) * radius * 0.92)
        p_l = (cx + math.cos(a_left) * radius * 0.22, cy + math.sin(a_left) * radius * 0.22)
        p_r = (cx + math.cos(a_right) * radius * 0.22, cy + math.sin(a_right) * radius * 0.22)
        draw.polygon([(cx, cy), p_l, tip], fill=ink_dark)
        draw.polygon([(cx, cy), tip, p_r], fill=ink_light)
    draw.ellipse([cx - radius * 0.08, cy - radius * 0.08, cx + radius * 0.08, cy + radius * 0.08], fill=ink_dark)


def _draw_ocean_decor(sea_u8: np.ndarray) -> np.ndarray:
    img = Image.fromarray(sea_u8, mode="RGB")
    draw = ImageDraw.Draw(img)
    w, h = img.size

    grat_col = (156, 168, 164)
    major_col = (142, 154, 150)
    for lon in range(-165, 180, 15):
        pts = [lonlat_to_px(float(lon), EXTENT[3]), lonlat_to_px(float(lon), EXTENT[1])]
        draw.line(pts, fill=major_col if lon % 45 == 0 else grat_col, width=2 if lon == 0 else 1)

    for lat in range(-60, 76, 15):
        pts = [lonlat_to_px(EXTENT[0], float(lat)), lonlat_to_px(EXTENT[2], float(lat))]
        is_eq = lat == 0
        draw.line(pts, fill=major_col if is_eq else grat_col, width=2 if is_eq else 1)
    for special_lat in (23.436, -23.436):
        pts = [lonlat_to_px(EXTENT[0], special_lat), lonlat_to_px(EXTENT[2], special_lat)]
        draw.line(pts, fill=(152, 164, 160), width=1)

    for cx, cy, rad in (
        (*lonlat_to_px(-138.0, 4.0), 108.0),
        (*lonlat_to_px(-36.0, 2.0), 96.0),
        (*lonlat_to_px(76.0, -28.0), 92.0),
    ):
        _draw_compass_rose(draw, cx, cy, rad)

    serif_italic = _load_font(["C:/Windows/Fonts/georgiai.ttf", "C:/Windows/Fonts/timesi.ttf"], 54)
    serif_sub = _load_font(["C:/Windows/Fonts/georgiai.ttf", "C:/Windows/Fonts/timesi.ttf"], 36)
    watermark_f = _load_font(["C:/Windows/Fonts/georgiai.ttf", "C:/Windows/Fonts/times.ttf"], 72)
    zh_f = _load_font(["C:/Windows/Fonts/STKAITI.TTF", "C:/Windows/Fonts/simkai.ttf"], 34)

    wm_x, wm_y = lonlat_to_px(48.0, -48.0)
    draw.text((wm_x, wm_y), "MAP OF THE WORLD", fill=(166, 178, 174), font=watermark_f, anchor="mm")

    oceans = [
        (-36.0, 31.0, "ATLANTIC OCEAN", "大 西 洋", serif_italic),
        (-20.0, -25.0, "SOUTH ATLANTIC", "南 大 西 洋", serif_sub),
        (-148.0, 22.0, "PACIFIC OCEAN", "太 平 洋", serif_italic),
        (-136.0, -26.0, "SOUTH PACIFIC", "南 太 平 洋", serif_sub),
        (78.0, -16.0, "INDIAN OCEAN", "印 度 洋", serif_italic),
        (4.0, 76.0, "ARCTIC OCEAN", "北 冰 洋", serif_sub),
        (10.0, -52.0, "SOUTHERN OCEAN", "南 大 洋", serif_sub),
    ]
    for lon, lat, en, zh, fnt in oceans:
        ox, oy = lonlat_to_px(lon, lat)
        draw.text((ox, oy - 18), en, fill=(108, 122, 120), font=fnt, anchor="mm")
        draw.text((ox, oy + 26), zh, fill=(116, 130, 128), font=zh_f, anchor="mm")

    return np.array(img, dtype=np.uint8, copy=True)


def _rasterize_regions_vector(doc: dict, w: int, h: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Sub-pixel vector rasterizer for smoothed world.json polygons + antialiased land alpha."""
    regions = doc.get("regions", [])
    countries = doc.get("countries", {})
    true_owners = sorted({r["owner"] for r in regions})
    t_idx_map = {cid: i + 1 for i, cid in enumerate(true_owners)}
    color_owners = sorted({effective_color_owner(r["owner"], countries) for r in regions})
    c_idx_map = {cid: i + 1 for i, cid in enumerate(color_owners)}
    region_grid = np.full((h, w), -1, dtype=np.int32)
    owner_arr = np.zeros((h, w), dtype=np.int32)
    true_owner_arr = np.zeros((h, w), dtype=np.int32)
    land_aa = np.zeros((h, w), dtype=np.uint8)
    SHIFT = 4
    SCALE = float(1 << SHIFT)

    for r_i, reg in enumerate(regions):
        cidx = c_idx_map[effective_color_owner(reg["owner"], countries)]
        tidx = t_idx_map[reg["owner"]]
        polys = reg.get("polygons", [])
        holes = reg.get("holes", [])
        ext_arrs = []
        for p in polys:
            if len(p) < 3:
                continue
            pts_px = [lonlat_to_px(pt[0], pt[1]) for pt in p]
            ext_arrs.append(np.round(np.array(pts_px, dtype=np.float64) * SCALE).astype(np.int32))
        if not ext_arrs:
            continue
        hole_arrs = []
        for hr in holes:
            if len(hr) < 3:
                continue
            hpts_px = [lonlat_to_px(pt[0], pt[1]) for pt in hr]
            hole_arrs.append(np.round(np.array(hpts_px, dtype=np.float64) * SCALE).astype(np.int32))

        xs = np.concatenate([a[:, 0] for a in ext_arrs])
        ys = np.concatenate([a[:, 1] for a in ext_arrs])
        x0 = max(0, int(xs.min() >> SHIFT) - 2)
        y0 = max(0, int(ys.min() >> SHIFT) - 2)
        x1 = min(w, int((xs.max() >> SHIFT)) + 3)
        y1 = min(h, int((ys.max() >> SHIFT)) + 3)
        bw, bh = x1 - x0, y1 - y0
        if bw <= 0 or bh <= 0:
            continue

        ox_s = x0 << SHIFT
        oy_s = y0 << SHIFT
        local_exts = [a - np.array([ox_s, oy_s], dtype=np.int32) for a in ext_arrs]
        local_holes = [a - np.array([ox_s, oy_s], dtype=np.int32) for a in hole_arrs]

        # Exact binary coverage mask (sub-pixel aligned via shift=4)
        m_bin = np.zeros((bh, bw), dtype=np.uint8)
        cv2.fillPoly(m_bin, local_exts, 255, lineType=cv2.LINE_8, shift=SHIFT)
        if local_holes:
            cv2.fillPoly(m_bin, local_holes, 0, lineType=cv2.LINE_8, shift=SHIFT)
        mc = m_bin > 0
        owner_arr[y0:y1, x0:x1][mc] = cidx
        true_owner_arr[y0:y1, x0:x1][mc] = tidx
        region_grid[y0:y1, x0:x1][mc] = r_i

        # Sub-pixel antialiased land coverage mask for silk-smooth coastlines
        m_aa = np.zeros((bh, bw), dtype=np.uint8)
        cv2.fillPoly(m_aa, local_exts, 255, lineType=cv2.LINE_AA, shift=SHIFT)
        if local_holes:
            cv2.fillPoly(m_aa, local_holes, 0, lineType=cv2.LINE_AA, shift=SHIFT)
        sub_aa = land_aa[y0:y1, x0:x1]
        np.maximum(sub_aa, m_aa, out=sub_aa)

    return owner_arr, true_owner_arr, region_grid, land_aa


def _extract_vector_border_chains(doc: dict) -> tuple[list[np.ndarray], list[np.ndarray], list[np.ndarray], list[np.ndarray]]:
    """Extract exact shared-edge polylines (in 8192x3616 float pixel coords) by border class."""
    from collections import defaultdict

    regions = doc.get("regions", [])
    countries = doc.get("countries", {})
    eff_own = [effective_color_owner(r["owner"], countries) for r in regions]
    true_own = [str(r["owner"]) for r in regions]
    dec_flag = [bool((countries.get(eff_own[i]) or {}).get("decentralized", False)) for i in range(len(regions))]

    edge_map: dict[tuple[tuple[int, int], tuple[int, int]], list] = {}
    Q = 16.0
    for r_i, reg in enumerate(regions):
        rings = list(reg.get("polygons", [])) + list(reg.get("holes", []))
        for ring in rings:
            n = len(ring)
            if n < 3:
                continue
            pts = [lonlat_to_px(pt[0], pt[1]) for pt in ring]
            for k in range(n):
                p0 = pts[k]
                p1 = pts[(k + 1) % n]
                if abs(p0[0] - p1[0]) > 2048.0:
                    continue
                q0 = (int(round(p0[0] * Q)), int(round(p0[1] * Q)))
                q1 = (int(round(p1[0] * Q)), int(round(p1[1] * Q)))
                if q0 == q1:
                    continue
                ek = (q0, q1) if q0 < q1 else (q1, q0)
                rec = edge_map.get(ek)
                if rec is None:
                    edge_map[ek] = [q0, q1, p0, p1, r_i, -1]
                elif rec[5] < 0 and rec[4] != r_i:
                    rec[5] = r_i

    buckets: dict[str, list[tuple[tuple[int, int], tuple[int, int], tuple[float, float], tuple[float, float]]]] = {
        "coast": [],
        "sov": [],
        "subj": [],
        "dec": [],
    }
    for rec in edge_map.values():
        q0, q1, p0, p1, ra, rb = rec
        if rb < 0:
            buckets["coast"].append((q0, q1, p0, p1))
        elif eff_own[ra] != eff_own[rb]:
            if dec_flag[ra] and dec_flag[rb]:
                buckets["dec"].append((q0, q1, p0, p1))
            else:
                buckets["sov"].append((q0, q1, p0, p1))
        elif true_own[ra] != true_own[rb]:
            buckets["subj"].append((q0, q1, p0, p1))

    def _chain(edges: list) -> list[np.ndarray]:
        if not edges:
            return []
        adj: dict[tuple[int, int], list[int]] = defaultdict(list)
        for ei, (q0, q1, _p0, _p1) in enumerate(edges):
            adj[q0].append(ei)
            adj[q1].append(ei)
        used = bytearray(len(edges))
        out_polys: list[np.ndarray] = []

        def _walk(start_q: tuple[int, int], first_ei: int) -> None:
            e0 = edges[first_ei]
            used[first_ei] = 1
            if e0[0] == start_q:
                pts_c = [e0[2], e0[3]]
                cur = e0[1]
            else:
                pts_c = [e0[3], e0[2]]
                cur = e0[0]
            while True:
                nxt = -1
                for cand in adj[cur]:
                    if not used[cand]:
                        nxt = cand
                        break
                if nxt < 0:
                    break
                used[nxt] = 1
                en = edges[nxt]
                if en[0] == cur:
                    pts_c.append(en[3])
                    cur = en[1]
                else:
                    pts_c.append(en[2])
                    cur = en[0]
                if cur == start_q:
                    break
            if len(pts_c) >= 2:
                out_polys.append(np.array(pts_c, dtype=np.float32))

        for q, inc in adj.items():
            if len(inc) != 2:
                for ei in inc:
                    if not used[ei]:
                        _walk(q, ei)
        for ei in range(len(edges)):
            if not used[ei]:
                _walk(edges[ei][0], ei)
        return out_polys

    return _chain(buckets["coast"]), _chain(buckets["sov"]), _chain(buckets["subj"]), _chain(buckets["dec"])


def _draw_aa_polylines(
    img_rgb: np.ndarray,
    chains: list[np.ndarray],
    color_rgb: tuple[float, float, float],
    alpha: float,
    thickness: int = 1,
    dash_on: float = 0.0,
    dash_off: float = 0.0,
) -> None:
    """Blend crisp sub-pixel antialiased vector strokes (solid or arc-length dashed) onto img_rgb."""
    if not chains or alpha <= 0.0:
        return
    h, w, _ = img_rgb.shape
    mask = np.zeros((h, w), dtype=np.uint8)
    SHIFT = 4
    SCALE = float(1 << SHIFT)
    if dash_on > 0.0 and dash_off > 0.0:
        period = dash_on + dash_off
        draw_segs: list[np.ndarray] = []
        for ch in chains:
            if len(ch) < 2:
                continue
            acc = 0.0
            cur_dash: list[tuple[float, float]] = []
            for i in range(len(ch) - 1):
                x0, y0 = float(ch[i, 0]), float(ch[i, 1])
                x1, y1 = float(ch[i + 1, 0]), float(ch[i + 1, 1])
                dx, dy = x1 - x0, y1 - y0
                seg_l = math.hypot(dx, dy)
                if seg_l < 1e-4:
                    continue
                pos = 0.0
                while pos < seg_l - 1e-4:
                    phase = acc % period
                    if phase < dash_on:
                        step = min(seg_l - pos, dash_on - phase)
                        t0 = pos / seg_l
                        t1 = (pos + step) / seg_l
                        p_a = (x0 + dx * t0, y0 + dy * t0)
                        p_b = (x0 + dx * t1, y0 + dy * t1)
                        if not cur_dash:
                            cur_dash.append(p_a)
                        cur_dash.append(p_b)
                        pos += step
                        acc += step
                        if (acc % period) >= dash_on - 1e-4:
                            if len(cur_dash) >= 2:
                                draw_segs.append(np.round(np.array(cur_dash, dtype=np.float64) * SCALE).astype(np.int32))
                            cur_dash = []
                    else:
                        step = min(seg_l - pos, period - phase)
                        pos += step
                        acc += step
            if len(cur_dash) >= 2:
                draw_segs.append(np.round(np.array(cur_dash, dtype=np.float64) * SCALE).astype(np.int32))
        if draw_segs:
            cv2.polylines(mask, draw_segs, False, 255, thickness=thickness, lineType=cv2.LINE_AA, shift=SHIFT)
    else:
        int_chains = [np.round(ch.astype(np.float64) * SCALE).astype(np.int32) for ch in chains if len(ch) >= 2]
        if int_chains:
            cv2.polylines(mask, int_chains, False, 255, thickness=thickness, lineType=cv2.LINE_AA, shift=SHIFT)

    nz = mask > 0
    if not np.any(nz):
        return
    w_a = (mask[nz].astype(np.float32) * (alpha / 255.0))[:, None]
    col = np.array(color_rgb, dtype=np.float32)[None, :]
    dst = img_rgb[nz].astype(np.float32)
    img_rgb[nz] = np.clip(dst * (1.0 - w_a) + col * w_a, 0.0, 255.0).astype(np.uint8)


def render_atlas(
    doc: dict,
    out_path: Path = OUT_ATLAS,
    *,
    region_grid: np.ndarray | None = None,
    lake_mask: np.ndarray | None = None,
    source_dir: Path | None = None,
) -> Path:
    """Render 8192x3616 isotropic parchment paper atlas aligned pixel-for-pixel with world geometry."""
    w, h = ATLAS_SIZE
    regions = doc.get("regions", [])
    countries = doc.get("countries", {})

    true_owner_ids = sorted({r["owner"] for r in regions})
    true_to_idx = {cid: i + 1 for i, cid in enumerate(true_owner_ids)}
    owner_ids = sorted({effective_color_owner(r["owner"], countries) for r in regions})
    owner_to_idx = {cid: i + 1 for i, cid in enumerate(owner_ids)}

    k_cnt = len(owner_ids) + 1
    interior_lut = np.zeros((k_cnt, 3), dtype=np.float32)
    rim_lut = np.zeros((k_cnt, 3), dtype=np.float32)
    is_dec = np.zeros(k_cnt, dtype=bool)
    dec_buff = np.array([0.885, 0.835, 0.725], dtype=np.float32)
    for cid, idx in owner_to_idx.items():
        cmeta = countries.get(cid) or {}
        dec = bool(cmeta.get("decentralized", False))
        is_dec[idx] = dec
        hx = cmeta.get("color") or "#8a8576"
        rgb = _hex_to_rgb(hx)
        if dec:
            edge_rgb = _dec_edge_rim(rgb)
            interior_lut[idx] = dec_buff
            rim_lut[idx] = dec_buff * 0.22 + edge_rgb * 0.78
        else:
            interior_lut[idx] = _pastel_interior(rgb)
            rim_lut[idx] = _saturate_rim(rgb)

    # Always rasterize from smoothed vector polygons for 1:1 sub-pixel alignment with world.json
    owner_arr, true_owner_arr, region_grid, land_aa = _rasterize_regions_vector(doc, w, h)

    land_mask = owner_arr > 0
    if lake_mask is None:
        # Auto-detect inland lakes as water components disconnected from the global ocean (respecting horizontal wrap)
        water_u8 = (~land_mask).astype(np.uint8)
        num_cc, cc_labels, cc_stats, _ = cv2.connectedComponentsWithStats(water_u8, connectivity=4)
        if num_cc > 2:
            # Find the global ocean label (largest area water component) and any component touching its antimeridian wrap
            areas = cc_stats[1:, cv2.CC_STAT_AREA]
            ocean_lbl = int(np.argmax(areas)) + 1
            ocean_set = {ocean_lbl}
            # Propagate horizontal antimeridian wrap connectivity
            left_col = cc_labels[:, 0]
            right_col = cc_labels[:, -1]
            changed = True
            while changed:
                changed = False
                for r_i in range(h):
                    la, lb = int(left_col[r_i]), int(right_col[r_i])
                    if la > 0 and lb > 0:
                        if la in ocean_set and lb not in ocean_set:
                            ocean_set.add(lb)
                            changed = True
                        elif lb in ocean_set and la not in ocean_set:
                            ocean_set.add(la)
                            changed = True
            is_ocean = np.isin(cc_labels, list(ocean_set))
            lake_mask = (~land_mask) & (~is_ocean)
        else:
            lake_mask = np.zeros((h, w), dtype=bool)
    sea_only = ~(land_mask | lake_mask)

    # 1. Sovereign interior shaded perimeter gradient (strictly inside exact country geometry, wrapped horizontally)
    diff_owner = _neighbor_diff_mask(owner_arr, both_positive=False)
    d_grid = is_dec[owner_arr]
    sov_rim_seed = (diff_owner & land_mask & (~d_grid)).astype(np.uint8) * 255
    sov_rim_tight = _blur_wrap_x(sov_rim_seed, 2.8, pad_x=24).astype(np.float32) / 255.0
    sov_rim_wide = _blur_wrap_x(sov_rim_seed, 7.6, pad_x=48).astype(np.float32) / 255.0
    del sov_rim_seed
    rim_weight = np.clip(sov_rim_tight * 1.45 + sov_rim_wide * 1.25, 0.0, 1.0)
    del sov_rim_tight, sov_rim_wide
    np.power(rim_weight, 0.78, out=rim_weight)

    dec_rim_seed = (diff_owner & land_mask & d_grid).astype(np.uint8) * 255
    dec_rim_blur = _blur_wrap_x(dec_rim_seed, 1.65, pad_x=16)
    del dec_rim_seed
    rim_weight[d_grid] = np.clip((dec_rim_blur[d_grid].astype(np.float32) / 255.0 - 0.03) * 3.6, 0.0, 1.0)
    del dec_rim_blur

    # 2. Ocean parchment seaward coastal drop-shadow & bathymetric halo (strictly outside exact land_mask!)
    not_sea_u8 = (~sea_only).astype(np.uint8) * 255
    halo_tight = _blur_wrap_x(not_sea_u8, 3.2, pad_x=24).astype(np.float32) / 255.0
    halo_mid = _blur_wrap_x(not_sea_u8, 8.8, pad_x=56).astype(np.float32) / 255.0
    halo_far = _blur_wrap_x(not_sea_u8, 22.0, pad_x=112).astype(np.float32) / 255.0
    del not_sea_u8

    deep_sea = np.array([174.0, 187.0, 184.0], dtype=np.float32)
    shelf_mid = np.array([183.0, 193.0, 188.0], dtype=np.float32)
    coast_shadow_mid = np.array([154.0, 165.0, 160.0], dtype=np.float32)
    coast_shadow_near = np.array([130.0, 141.0, 136.0], dtype=np.float32)
    sea_u8 = np.empty((h, w, 3), dtype=np.uint8)
    for y0 in range(0, h, 512):
        y1 = min(h, y0 + 512)
        ht = np.clip(halo_tight[y0:y1, :, None] * 1.45, 0.0, 1.0)
        hm = np.clip(halo_mid[y0:y1, :, None] * 1.15, 0.0, 1.0)
        hf = halo_far[y0:y1, :, None]
        s_rgb = deep_sea * (1.0 - hf) + shelf_mid * hf
        s_rgb = s_rgb * (1.0 - hm * 0.58) + coast_shadow_mid * (hm * 0.58)
        s_rgb = s_rgb * (1.0 - ht * 0.68) + coast_shadow_near * (ht * 0.68)
        sea_u8[y0:y1] = np.clip(s_rgb, 0, 255).astype(np.uint8)
    del halo_tight, halo_mid, halo_far
    sea_decorated_u8 = _draw_ocean_decor(sea_u8)
    del sea_u8

    # 3-6. Strip-wise blend into output uint8 buffer to keep RAM below 400 MB
    relief, elev = _load_relief(w, h, source_dir)
    rng = np.random.default_rng(1836)
    coarse_noise = rng.normal(0.0, 0.011, size=(h // 4, w // 4)).astype(np.float32)
    cn_wrap = np.hstack([coarse_noise[:, -4:], coarse_noise, coarse_noise[:, :4]])
    fine_noise = cv2.resize(cn_wrap, (w + 32, h), interpolation=cv2.INTER_LINEAR)[:, 16 : 16 + w]
    del coarse_noise, cn_wrap

    riv_path = (source_dir / "map_data" / "rivers.png") if source_dir else None
    riv_raw = np.asarray(Image.open(riv_path)) if (riv_path is not None and riv_path.exists()) else None
    if riv_raw is not None and riv_raw.shape != (h, w):
        riv_raw = None
    riv_major_wide = None
    if riv_raw is not None:
        riv_major = (riv_raw >= 6) & (riv_raw <= 15) & land_mask
        riv_major_wide = _dilate_wrap_x(riv_major, ksize=2) & land_mask
        del riv_major

    river_ink = np.array([144.0 / 255.0, 165.0 / 255.0, 166.0 / 255.0], dtype=np.float32)

    out_u8 = sea_decorated_u8  # reuse buffer in-place for final image
    for y0 in range(0, h, 512):
        y1 = min(h, y0 + 512)
        o_sl = owner_arr[y0:y1]
        rw = rim_weight[y0:y1, :, None]
        blk = interior_lut[o_sl] * (1.0 - rw) + rim_lut[o_sl] * rw

        rel_sl = relief[y0:y1]
        el_sl = elev[y0:y1]
        # Non-flat interior fill: directional hillshade + gentle elevation height modulation
        elev_mod = 1.03 - np.clip((el_sl - 0.08) / 0.55, 0.0, 1.0) * 0.12
        shade = (0.82 + rel_sl * 0.32) * elev_mod
        dec_sl = d_grid[y0:y1]
        if np.any(dec_sl):
            shade = shade.copy()
            shade[dec_sl] = (0.95 + rel_sl[dec_sl] * 0.09) * (0.98 + 0.02 * elev_mod[dec_sl])
        blk *= shade[..., None]
        blk += fine_noise[y0:y1, :, None] * 0.9
        np.clip(blk, 0.0, 1.0, out=blk)

        lm = land_mask[y0:y1]
        if riv_raw is not None:
            rminor = (riv_raw[y0:y1] <= 5) & lm
            rmajor = riv_major_wide[y0:y1]
            blk[rminor] = blk[rminor] * 0.48 + river_ink * 0.52
            blk[rmajor] = blk[rmajor] * 0.30 + river_ink * 0.70

        blk_u8 = np.clip(blk * 255.0, 0, 255).astype(np.uint8)
        aa_sl = land_aa[y0:y1]
        full_land = aa_sl == 255
        out_u8[y0:y1][full_land] = blk_u8[full_land]
        fringe = (aa_sl > 0) & (aa_sl < 255)
        if np.any(fringe):
            # Dilate valid land color 1px into fractional coastline fringe to prevent dark bleed
            if not np.all(lm[fringe]):
                # Pull nearest land pixel color for partial-coverage coastline pixels
                land_only = np.where(lm[..., None], blk_u8, 0)
                dil_blk = cv2.dilate(land_only, np.ones((3, 3), np.uint8), iterations=1)
                src_col = np.where(lm[..., None], blk_u8, dil_blk)[fringe].astype(np.float32)
            else:
                src_col = blk_u8[fringe].astype(np.float32)
            fa = (aa_sl[fringe].astype(np.float32) / 255.0)[:, None]
            sea_col = out_u8[y0:y1][fringe].astype(np.float32)
            out_u8[y0:y1][fringe] = np.clip(sea_col * (1.0 - fa) + src_col * fa, 0.0, 255.0).astype(np.uint8)

    del rim_weight, relief, elev, fine_noise, riv_raw, riv_major_wide, land_aa
    if np.any(lake_mask):
        out_u8[lake_mask] = np.array([175, 188, 185], dtype=np.uint8)

    # 7. Crisp antialiased sub-pixel vectorized coastline & sovereign borders (NO internal state borders!)
    coast_chains, sov_chains, subj_chains, dec_chains = _extract_vector_border_chains(doc)
    _draw_aa_polylines(out_u8, coast_chains, (68.0, 62.0, 52.0), alpha=0.76, thickness=1)
    _draw_aa_polylines(out_u8, subj_chains, (58.0, 48.0, 38.0), alpha=0.72, thickness=1, dash_on=5.0, dash_off=3.0)
    _draw_aa_polylines(out_u8, sov_chains, (46.0, 38.0, 31.0), alpha=0.86, thickness=1)
    _draw_aa_polylines(out_u8, dec_chains, (116.0, 102.0, 84.0), alpha=0.65, thickness=1, dash_on=5.0, dash_off=5.0)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(out_u8, mode="RGB").save(out_path, optimize=False, compress_level=4)
    return out_path
