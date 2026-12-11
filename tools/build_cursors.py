#!/usr/bin/env python3
"""Procedural Victorian Brass & Imperial Enamel cursor suite generator.

Generates high-DPI 128x128 master RGBA cursors under `assets/ui/cursors/`
matching the sculpted brushed-brass, ivory, forest-obsidian, and wax-crimson
ledger visual language of Manifest Destiny.

Outputs:
  assets/ui/cursors/cursor_arrow.png
  assets/ui/cursors/cursor_hand.png
  assets/ui/cursors/cursor_drag.png
  assets/ui/cursors/cursor_cross.png
  assets/ui/cursors/cursor_forbidden.png

Run:
  python tools/build_cursors.py
"""
from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "tools" / "cache"
OUT_DIR = ROOT / "assets" / "ui" / "cursors"
SHARP_MOD = CACHE / "ui_sharp" / "node_modules" / "sharp"

RENDER_SZ = 256  # 2x supersampled bevel computation
FINAL_SZ = 128   # HiDPI master saved to assets/ui/cursors/

CURSOR_META = {
    "cursor_arrow.png": {"shape": "CURSOR_ARROW", "hotspot": [13, 9]},
    "cursor_hand.png": {"shape": "CURSOR_POINTING_HAND", "hotspot": [23, 12]},
    "cursor_drag.png": {"shape": "CURSOR_DRAG", "hotspot": [64, 64]},
    "cursor_cross.png": {"shape": "CURSOR_CROSS", "hotspot": [64, 64]},
    "cursor_forbidden.png": {"shape": "CURSOR_FORBIDDEN", "hotspot": [13, 9]},
}


def _rasterize_svg(name: str, svg_body: str, size: int = RENDER_SZ) -> Image.Image:
    """Rasterize an SVG layer cleanly via Node sharp (librsvg) into RGBA."""
    if not shutil.which("node") or not SHARP_MOD.exists():
        raise RuntimeError(
            "Node/sharp is required under tools/cache/ui_sharp to rasterize cursor SVGs."
        )
    CACHE.mkdir(parents=True, exist_ok=True)
    svg_path = CACHE / f"cursor_tmp_{name}.svg"
    png_path = CACHE / f"cursor_tmp_{name}_{size}.png"
    svg_path.write_text(svg_body, encoding="utf-8")
    payload = {"svg": str(svg_path), "out": str(png_path), "w": int(size), "h": int(size)}
    js = (
        "const sharp=require(process.argv[1]);const fs=require('fs');"
        "const j=JSON.parse(process.argv[2]);"
        "sharp(fs.readFileSync(j.svg),{density:144})"
        ".resize(j.w,j.h,{fit:'fill'}).png().toFile(j.out)"
        ".then(()=>console.log('ok')).catch(e=>{console.error(e.message);process.exit(1)});"
    )
    proc = subprocess.run(
        ["node", "-e", js, str(SHARP_MOD), json.dumps(payload)],
        capture_output=True,
        text=True,
        timeout=60,
    )
    if proc.returncode != 0 or not png_path.exists():
        raise RuntimeError(f"sharp SVG rasterization failed for {name}: {proc.stderr.strip()}")
    return Image.open(png_path).convert("RGBA")


def _sculpt_layer(
    mask_im: Image.Image,
    top_rgb: tuple[float, float, float],
    bot_rgb: tuple[float, float, float],
    bevel: float = 0.34,
    diag_grad: float = 0.35,
    specular: float = 0.0,
) -> np.ndarray:
    """Shade an antialiased RGBA silhouette with directional 3D metallic/enamel bevels."""
    arr = np.array(mask_im, dtype=np.float32)
    h, w = arr.shape[:2]
    a = arr[:, :, 3] / 255.0
    pad = np.pad(a, 2, mode="edge")
    # 2px Sobel-like diagonal gradient for smooth top-left highlight / bottom-right shadow
    gx = (pad[2:-2, 4:] - pad[2:-2, :-4]) * 0.55 + (pad[1:-3, 3:-1] - pad[3:-1, 1:-3]) * 0.45
    gy = (pad[4:, 2:-2] - pad[:-4, 2:-2]) * 0.55 + (pad[3:-1, 3:-1] - pad[1:-3, 1:-3]) * 0.45
    bevel_map = np.clip((gx + gy) * 0.85, -1.0, 1.0)

    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    xx = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :]
    t = np.clip(yy * (1.0 - diag_grad) + xx * diag_grad, 0.0, 1.0)[:, :, None]

    top = np.array(top_rgb, dtype=np.float32)[None, None, :]
    bot = np.array(bot_rgb, dtype=np.float32)[None, None, :]
    base = top * (1.0 - t) + bot * t

    lit = base * (1.0 + bevel * bevel_map[:, :, None])
    if specular > 0.0:
        rim_spec = np.clip(bevel_map, 0.0, 1.0) ** 2.2
        lit = lit + specular * 255.0 * rim_spec[:, :, None]

    return np.concatenate([np.clip(lit, 0.0, 255.0), arr[:, :, 3:4]], axis=2)


def _comp(dst: np.ndarray, src: np.ndarray) -> np.ndarray:
    """Straight-alpha composite src (float32 0..255) over dst."""
    sa = src[:, :, 3:4] / 255.0
    da = dst[:, :, 3:4] / 255.0
    oa = sa + da * (1.0 - sa)
    safe = np.maximum(oa, 1e-4)
    rgb = (src[:, :, :3] * sa + dst[:, :, :3] * da * (1.0 - sa)) / safe
    return np.concatenate([np.clip(rgb, 0.0, 255.0), np.clip(oa * 255.0, 0.0, 255.0)], axis=2)


def _add_rim_and_shadow(
    fg: np.ndarray,
    rim_rgb: tuple[float, float, float] = (18.0, 14.0, 10.0),
    rim_px: int = 3,
    rim_strength: float = 0.94,
    shadow_offset: tuple[int, int] = (5, 7),
    shadow_blur: float = 4.6,
    shadow_alpha: float = 0.54,
) -> np.ndarray:
    """Wrap composed cursor art in a crisp dark obsidian rim + soft drop shadow."""
    h, w = fg.shape[:2]
    a = fg[:, :, 3] / 255.0

    # Morphological dilation via ImageFilter.MaxFilter cleanly rounds the ink perimeter
    a_u8 = np.clip(a * 255.0, 0.0, 255.0).astype(np.uint8)
    k = rim_px * 2 + 1
    dil_img = Image.fromarray(a_u8, "L").filter(ImageFilter.MaxFilter(k))
    dil = np.array(dil_img, dtype=np.float32) / 255.0
    rim_a = np.clip(dil * rim_strength, 0.0, 1.0) * 255.0

    rim_layer = np.zeros((h, w, 4), dtype=np.float32)
    rim_layer[:, :, :3] = np.array(rim_rgb, dtype=np.float32)[None, None, :]
    rim_layer[:, :, 3] = rim_a

    # Soft drop shadow derived from dilated contour
    sh_src = Image.fromarray(np.clip(dil * 255.0, 0, 255).astype(np.uint8), "L")
    ox, oy = shadow_offset
    shifted = Image.new("L", (w, h), 0)
    shifted.paste(sh_src, (ox, oy))
    blurred = shifted.filter(ImageFilter.GaussianBlur(radius=shadow_blur))
    sh_a = np.array(blurred, dtype=np.float32) * shadow_alpha

    sh_layer = np.zeros((h, w, 4), dtype=np.float32)
    sh_layer[:, :, :3] = np.array([8.0, 9.0, 11.0], dtype=np.float32)[None, None, :]
    sh_layer[:, :, 3] = sh_a

    out = _comp(sh_layer, rim_layer)
    out = _comp(out, fg)
    return out


def _finalize(rgba_256: np.ndarray, out_name: str) -> Path:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    im = Image.fromarray(np.clip(rgba_256, 0, 255).astype(np.uint8), "RGBA")
    im = im.resize((FINAL_SZ, FINAL_SZ), Image.Resampling.LANCZOS)
    p = OUT_DIR / out_name
    im.save(p)
    return p


def _svg_wrap(inner: str) -> str:
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">{inner}</svg>'


# ------------------------------------------------------------------ 1. ARROW
def build_arrow() -> Path:
    """Victorian faceted spear pointer: ivory left blade, forest-obsidian right blade, brass filigree collar & ruby pommel."""
    # Unified solid sculpted brass backing so facets & collar never produce hairline seams
    brass_plate = _rasterize_svg("arrow_brass", _svg_wrap("""
      <!-- Spearhead perimeter + flared Victorian crossguard + tapered scepter handle -->
      <path d="
        M 13 9
        L 81 55
        Q 64 62 52.5 68.5
        L 63.0 95.5
        C 65.5 101.5 59.0 109.0 53.0 103.5
        L 38.5 74.0
        Q 28 79.5 19 91
        Z" fill="#fff"/>
      <circle cx="58.5" cy="99.5" r="8.4" fill="#fff"/>
    """))
    ivory_left = _rasterize_svg("arrow_ivory", _svg_wrap("""
      <polygon points="16.0,13.5 41.2,68.2 22.6,83.8" fill="#fff"/>
    """))
    obsidian_right = _rasterize_svg("arrow_obsidian", _svg_wrap("""
      <polygon points="17.2,13.6 73.2,53.6 43.8,66.8" fill="#fff"/>
    """))
    grip_inlay = _rasterize_svg("arrow_grip_inlay", _svg_wrap("""
      <polygon points="41.4,72.2 48.8,69.0 56.2,90.4 50.2,93.0" fill="#fff"/>
    """))
    gem = _rasterize_svg("arrow_gem", _svg_wrap("""
      <circle cx="58.5" cy="99.5" r="4.7" fill="#fff"/>
    """))
    gem_hl = _rasterize_svg("arrow_gem_hl", _svg_wrap("""
      <circle cx="56.7" cy="97.6" r="1.5" fill="#fff"/>
    """))

    fg = _sculpt_layer(brass_plate, (246, 222, 160), (150, 114, 56), bevel=0.44, diag_grad=0.32, specular=0.18)
    fg = _comp(fg, _sculpt_layer(obsidian_right, (50, 80, 72), (18, 32, 28), bevel=0.36, diag_grad=0.25))
    fg = _comp(fg, _sculpt_layer(ivory_left, (252, 245, 228), (208, 192, 156), bevel=0.30, diag_grad=0.35, specular=0.12))
    fg = _comp(fg, _sculpt_layer(grip_inlay, (30, 50, 44), (16, 28, 24), bevel=0.26))
    fg = _comp(fg, _sculpt_layer(gem, (196, 56, 46), (104, 22, 18), bevel=0.40, diag_grad=0.4))
    fg = _comp(fg, _sculpt_layer(gem_hl, (255, 228, 216), (242, 184, 170), bevel=0.0))

    full = _add_rim_and_shadow(fg, rim_px=3, shadow_offset=(5, 7), shadow_blur=4.4, shadow_alpha=0.52)
    return _finalize(full, "cursor_arrow.png")


# ------------------------------------------------------------------ 2. HAND
def build_hand() -> Path:
    """Victorian ivory-gloved pointing hand angled top-left with emerald & gold cuff."""
    glove = _rasterize_svg("hand_glove", _svg_wrap("""
      <path d="
        M 20 15
        C 18 10 26 7.5 30 13
        L 47 45
        C 51 41 59 42.5 61.5 49
        C 66 45.5 74 47.5 76 54
        C 81 52 88.5 55.5 87.5 63.5
        L 86.5 87
        L 53 99
        L 41 87
        C 32 82 22 73.5 23.5 64
        C 25 57.5 32.5 58.5 38.5 64.5
        L 32.5 49
        Z" fill="#fff"/>
    """))
    creases = _rasterize_svg("hand_creases", _svg_wrap("""
      <!-- Delicate curved finger tuck shadows -->
      <path d="M 47 46 Q 51 54 53 60" fill="none" stroke="#fff" stroke-width="2.1" stroke-linecap="round"/>
      <path d="M 61.5 50 Q 65 57 66.5 62" fill="none" stroke="#fff" stroke-width="2.0" stroke-linecap="round"/>
      <path d="M 75.5 55 Q 78 61 78.5 66" fill="none" stroke="#fff" stroke-width="1.9" stroke-linecap="round"/>
      <!-- Short sculpted Victorian back-of-glove ribs near cuff -->
      <path d="M 49 74 L 54 87" fill="none" stroke="#fff" stroke-width="1.5" stroke-linecap="round" opacity="0.72"/>
      <path d="M 59.5 73 L 64.5 85" fill="none" stroke="#fff" stroke-width="1.5" stroke-linecap="round" opacity="0.72"/>
      <path d="M 70 72 L 74.5 83" fill="none" stroke="#fff" stroke-width="1.5" stroke-linecap="round" opacity="0.72"/>
    """))
    cuff_cloth = _rasterize_svg("hand_cuff_cloth", _svg_wrap("""
      <path d="M 49 95 L 89 81 L 97.5 107 Q 77 118 55.5 115 Z" fill="#fff"/>
    """))
    cuff_brass = _rasterize_svg("hand_cuff_brass", _svg_wrap("""
      <path d="M 46.5 93 L 90 78 L 92 85.0 L 49.5 100.0 Z" fill="#fff"/>
      <path d="M 54 111 L 96.5 97 L 99.5 107 Q 79 118 56.5 116 Z" fill="#fff"/>
      <circle cx="83.5" cy="93.5" r="3.4" fill="#fff"/>
    """))
    tip_glint = _rasterize_svg("hand_tip", _svg_wrap("""
      <circle cx="24.0" cy="13.2" r="2.3" fill="#fff"/>
    """))

    fg = _sculpt_layer(glove, (252, 244, 226), (198, 180, 148), bevel=0.34, diag_grad=0.35, specular=0.10)
    fg = _comp(fg, _sculpt_layer(creases, (108, 88, 62), (72, 58, 40), bevel=0.0, diag_grad=0.0))
    fg = _comp(fg, _sculpt_layer(cuff_cloth, (36, 70, 61), (18, 37, 32), bevel=0.28))
    fg = _comp(fg, _sculpt_layer(cuff_brass, (244, 218, 152), (148, 112, 56), bevel=0.42, specular=0.18))
    fg = _comp(fg, _sculpt_layer(tip_glint, (255, 251, 240), (242, 226, 188), bevel=0.0))

    full = _add_rim_and_shadow(fg, rim_px=3, shadow_offset=(5, 7), shadow_blur=4.4, shadow_alpha=0.52)
    return _finalize(full, "cursor_hand.png")


# ------------------------------------------------------------------ 3. DRAG
def build_drag() -> Path:
    """Four-way Admiralty brass compass-rose panning cursor (hotspot centered at 64, 64)."""
    # Diagonal secondary barbs + dark bezel ring
    diag_spurs = _rasterize_svg("drag_spurs", _svg_wrap("""
      <polygon points="34,34 56,50 50,56" fill="#fff"/>
      <polygon points="94,34 78,56 72,50" fill="#fff"/>
      <polygon points="94,94 72,78 78,72" fill="#fff"/>
      <polygon points="34,94 50,72 56,78" fill="#fff"/>
    """))
    dial_bg = _rasterize_svg("drag_dial", _svg_wrap("""
      <circle cx="64" cy="64" r="29" fill="#fff"/>
    """))
    dial_ring = _rasterize_svg("drag_dial_ring", _svg_wrap("""
      <circle cx="64" cy="64" r="27" fill="none" stroke="#fff" stroke-width="4.0"/>
    """))
    # Bisected compass-rose cardinal blades: sunlit facet vs shaded bronze facet
    bright_facets = _rasterize_svg("drag_bright", _svg_wrap("""
      <polygon points="64,10 64,64 52,44" fill="#fff"/>
      <polygon points="10,64 64,64 44,52" fill="#fff"/>
      <polygon points="118,64 64,64 84,52" fill="#fff"/>
      <polygon points="64,118 64,64 52,84" fill="#fff"/>
    """))
    dark_facets = _rasterize_svg("drag_dark", _svg_wrap("""
      <polygon points="64,10 76,44 64,64" fill="#fff"/>
      <polygon points="10,64 44,76 64,64" fill="#fff"/>
      <polygon points="118,64 64,64 84,76" fill="#fff"/>
      <polygon points="64,118 64,64 76,84" fill="#fff"/>
    """))
    hub = _rasterize_svg("drag_hub", _svg_wrap("""
      <circle cx="64" cy="64" r="10.5" fill="#fff"/>
    """))
    jewel = _rasterize_svg("drag_jewel", _svg_wrap("""
      <circle cx="64" cy="64" r="6.2" fill="#fff"/>
    """))
    jewel_hl = _rasterize_svg("drag_jewel_hl", _svg_wrap("""
      <circle cx="61.8" cy="61.8" r="2.0" fill="#fff"/>
    """))

    fg = _sculpt_layer(dial_bg, (32, 52, 47), (16, 28, 25), bevel=0.22)
    fg = _comp(fg, _sculpt_layer(diag_spurs, (186, 152, 86), (112, 84, 42), bevel=0.35))
    fg = _comp(fg, _sculpt_layer(dial_ring, (226, 198, 134), (138, 106, 54), bevel=0.38))
    fg = _comp(fg, _sculpt_layer(dark_facets, (176, 138, 72), (108, 80, 38), bevel=0.32))
    fg = _comp(fg, _sculpt_layer(bright_facets, (252, 232, 174), (214, 178, 104), bevel=0.38, specular=0.16))
    fg = _comp(fg, _sculpt_layer(hub, (246, 222, 160), (154, 118, 58), bevel=0.42))
    fg = _comp(fg, _sculpt_layer(jewel, (194, 58, 48), (108, 24, 20), bevel=0.36))
    fg = _comp(fg, _sculpt_layer(jewel_hl, (255, 226, 214), (240, 180, 165), bevel=0.0))

    full = _add_rim_and_shadow(fg, rim_px=3, shadow_offset=(4, 6), shadow_blur=4.2, shadow_alpha=0.52)
    return _finalize(full, "cursor_drag.png")


# ------------------------------------------------------------------ 4. CROSS
def build_cross() -> Path:
    """Imperial brass astrolabe & surveying reticle with crisp open aiming aperture (hotspot centered 64, 64)."""
    brass_ring = _rasterize_svg("cross_brass", _svg_wrap("""
      <!-- Clean sculpted sextant ring -->
      <circle cx="64" cy="64" r="34" fill="none" stroke="#fff" stroke-width="6.0"/>
      <!-- 4 cardinal outward mounting spears + inward calibrated hairlines leaving r<12 clear -->
      <polygon points="64,8 70.5,31 57.5,31" fill="#fff"/>
      <polygon points="64,120 70.5,97 57.5,97" fill="#fff"/>
      <polygon points="8,64 31,57.5 31,70.5" fill="#fff"/>
      <polygon points="120,64 97,57.5 97,70.5" fill="#fff"/>
      <!-- Diagonal degree vernier lugs -->
      <line x1="35" y1="35" x2="40" y2="40" stroke="#fff" stroke-width="3.2" stroke-linecap="round"/>
      <line x1="93" y1="35" x2="88" y2="40" stroke="#fff" stroke-width="3.2" stroke-linecap="round"/>
      <line x1="35" y1="93" x2="40" y2="88" stroke="#fff" stroke-width="3.2" stroke-linecap="round"/>
      <line x1="93" y1="93" x2="88" y2="88" stroke="#fff" stroke-width="3.2" stroke-linecap="round"/>
      <!-- Tapered inward reticle needles -->
      <polygon points="62,33 66,33 64.9,52 63.1,52" fill="#fff"/>
      <polygon points="62,95 66,95 64.9,76 63.1,76" fill="#fff"/>
      <polygon points="33,62 33,66 52,64.9 52,63.1" fill="#fff"/>
      <polygon points="95,62 95,66 76,64.9 76,63.1" fill="#fff"/>
    """))
    crimson_tips = _rasterize_svg("cross_crimson", _svg_wrap("""
      <circle cx="64" cy="64" r="1.9" fill="#fff"/>
    """))

    fg = _sculpt_layer(brass_ring, (248, 224, 162), (160, 124, 64), bevel=0.40, specular=0.18)
    fg = _comp(fg, _sculpt_layer(crimson_tips, (226, 78, 66), (146, 36, 28), bevel=0.25))

    full = _add_rim_and_shadow(fg, rim_px=3, shadow_offset=(4, 5), shadow_blur=4.0, shadow_alpha=0.52)
    return _finalize(full, "cursor_cross.png")


# ------------------------------------------------------------------ 5. FORBIDDEN
def build_forbidden() -> Path:
    """Muted wrought-iron spear pointer paired with a wax-crimson barred seal badge (hotspot 13, 9)."""
    iron_body = _rasterize_svg("forb_iron", _svg_wrap("""
      <polygon points="13,9 65,43 41,51 20,69" fill="#fff"/>
    """))
    iron_rim = _rasterize_svg("forb_iron_rim", _svg_wrap("""
      <path d="M 13 9 L 65 43 L 41 51 L 20 69 Z M 15.5 13 L 22.8 63.5 L 39.5 49 L 59.5 42 Z" fill-rule="evenodd" fill="#fff"/>
    """))
    wax_badge = _rasterize_svg("forb_badge", _svg_wrap("""
      <circle cx="80" cy="82" r="25" fill="#fff"/>
    """))
    wax_ring = _rasterize_svg("forb_ring", _svg_wrap("""
      <circle cx="80" cy="82" r="24" fill="none" stroke="#fff" stroke-width="5.4"/>
      <line x1="63.5" y1="65.5" x2="96.5" y2="98.5" stroke="#fff" stroke-width="6.2" stroke-linecap="round"/>
    """))

    fg = _sculpt_layer(iron_body, (96, 104, 106), (42, 48, 50), bevel=0.30)
    fg = _comp(fg, _sculpt_layer(iron_rim, (168, 154, 126), (92, 82, 64), bevel=0.34))
    fg = _comp(fg, _sculpt_layer(wax_badge, (176, 48, 40), (98, 22, 18), bevel=0.34, specular=0.08))
    fg = _comp(fg, _sculpt_layer(wax_ring, (242, 214, 150), (168, 130, 68), bevel=0.40, specular=0.16))

    full = _add_rim_and_shadow(fg, rim_px=3, shadow_offset=(5, 7), shadow_blur=4.4, shadow_alpha=0.54)
    return _finalize(full, "cursor_forbidden.png")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    builders = [build_arrow, build_hand, build_drag, build_cross, build_forbidden]
    for fn in builders:
        out_p = fn()
        meta = CURSOR_META[out_p.name]
        print(f"built {out_p.relative_to(ROOT)} ({meta['shape']}, hotspot={meta['hotspot']})")


if __name__ == "__main__":
    main()
