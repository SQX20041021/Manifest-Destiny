#!/usr/bin/env python3
"""Fetch and prepare open-source UI art for the Manifest Destiny Godot 4 project.

Sources (all downloaded over verified HTTPS with urllib):
  * Kenney "Fantasy UI Borders" (CC0)  - ornate 9-slice frames / buttons / divider
  * Kenney "Game Icons" (CC0)          - people icon (white PNG)
  * game-icons.net (CC-BY 3.0)         - white-on-transparent strategy icon PNGs

Outputs (only these paths are written):
  assets/ui/*.png, assets/ui/icons/*.png, assets/ui/LICENSES.txt, assets/ui/manifest.json
  tools/cache/ui_*                   - downloaded zips, extracts, render helpers

SVG cells of the Kenney vector sheet are rasterized crisply with sharp (librsvg)
through Node when available; otherwise the pack's 2x PNGs are LANCZOS-upscaled.
Run:  python tools/fetch_ui.py
"""
import io
import json
import os
import re
import shutil
import ssl
import subprocess
import sys
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "tools" / "cache"
UI = ROOT / "assets" / "ui"
ICONS = UI / "icons"

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
CTX = ssl.create_default_context()  # verified HTTPS, system trust store

BRASS_TOP = (232, 206, 148)
BRASS_BOT = (176, 142, 82)
BRASS = (198, 164, 99)           # #c6a463
BRASS_DARK_TOP = (140, 114, 68)
BRASS_DARK_BOT = (94, 76, 44)

# ---------------------------------------------------------------- downloads
def http_get(url, referer=None, timeout=180):
    hdr = {"User-Agent": UA, "Accept": "*/*", "Accept-Language": "en-US,en;q=0.9"}
    if referer:
        hdr["Referer"] = referer
        hdr.update({"Sec-Fetch-Dest": "empty", "Sec-Fetch-Mode": "cors",
                    "Sec-Fetch-Site": "same-origin"})
    req = urllib_request(url, hdr)
    with urllib_open(req, timeout) as r:
        return r.read()


def urllib_request(url, hdr):
    import urllib.request
    return urllib.request.Request(url, headers=hdr)


def urllib_open(req, timeout):
    import urllib.request
    return urllib.request.urlopen(req, timeout=timeout, context=CTX)


def fetch(url, dest, referer=None):
    dest = Path(dest)
    if dest.exists() and dest.stat().st_size > 10000:
        print(f"  cached  {dest.name} ({dest.stat().st_size} bytes)")
        return dest
    print(f"  download {url}")
    blob = http_get(url, referer=referer, timeout=600)
    dest.write_bytes(blob)
    print(f"  saved   {dest.name} ({len(blob)} bytes)")
    return dest


def kenney_zip(slug):
    """Kenney serves zips through a signed-link JSON endpoint."""
    dest = CACHE / f"ui_kenney_{slug}.zip"
    if dest.exists() and dest.stat().st_size > 10000:
        print(f"  cached  {dest.name}")
        return dest
    hid = ("assets/" + slug).encode().hex()
    page = f"https://kenney.nl/assets/{slug}"
    meta = json.loads(http_get("https://kenney.nl/download-link/" + hid, referer=page))
    return fetch(meta["url"], dest, referer=page)


def ensure_sources():
    CACHE.mkdir(parents=True, exist_ok=True)
    packs = {}
    packs["borders"] = kenney_zip("fantasy-ui-borders")
    packs["kenney_icons"] = kenney_zip("game-icons")
    packs["game_icons"] = fetch(
        "https://game-icons.net/archives/ffffff/transparent/game-icons.net.png.zip",
        CACHE / "ui_game-icons-net-white-transparent.zip")
    ext = {}
    for key, zpath in packs.items():
        d = CACHE / ("ui_" + {"borders": "fantasy-ui-borders",
                              "kenney_icons": "game-icons",
                              "game_icons": "game-icons-net"}[key] + "_extracted")
        if not (d / ".extracted").exists():
            with zipfile.ZipFile(zpath) as z:
                z.extractall(d)
            (d / ".extracted").write_text("ok")
        ext[key] = d
    return packs, ext


# ---------------------------------------------------------------- svg render
def sharp_available():
    return shutil.which("node") and (CACHE / "ui_sharp" / "node_modules" / "sharp").exists()


def render_cell(svg_path, origin, size, scale, out):
    """Rasterize one cell of the Kenney vector sheet at `scale` (crisp vector)."""
    if sharp_available():
        payload = {
            "svg": str(svg_path), "density": 72.0 * scale,
            "left": round(origin[0] * scale), "top": round(origin[1] * scale),
            "width": round(size[0] * scale), "height": round(size[1] * scale),
            "out": str(out),
        }
        js = ("const sharp=require(process.argv[1]);const fs=require('fs');"
              "const j=JSON.parse(process.argv[2]);"
              "sharp(fs.readFileSync(j.svg),{density:j.density})"
              ".extract({left:j.left,top:j.top,width:j.width,height:j.height})"
              ".png().toFile(j.out).then(()=>console.log('ok'))"
              ".catch(e=>{console.error(e.message);process.exit(1)});")
        mod = str(CACHE / "ui_sharp" / "node_modules" / "sharp")
        r = subprocess.run(["node", "-e", js, mod, json.dumps(payload)],
                           capture_output=True, text=True, timeout=300)
        if r.returncode == 0 and Path(out).exists():
            return Image.open(out).convert("RGBA")
        print("  sharp failed, PNG fallback:", r.stderr.strip()[:200])
    return None


def png_fallback(ext_dir, category, prefix, idx, scale, size):
    p = ext_dir / "PNG" / "Double" / category / f"{prefix}{idx:03d}.png"
    im = Image.open(p).convert("RGBA")
    return im.resize((round(size[0] * scale), round(size[1] * scale)), Image.LANCZOS)


# Cell origins (top-left of the 48x48 content) in the 1080x1080 vector sheet,
# verified by pixel-exact alpha matching against the pack PNGs.
CELL = {
    ("Border", 1): (924, 226),
    ("Border", 14): (612, 164),
    ("Border", 24): (986, 40),
    ("Panel", 1): (414, 226),
    ("Divider", 4): (820, 592),
}
SHEET_SIZE = {"Border": (48, 48), "Panel": (48, 48), "Divider": (96, 14)}


def get_sprite(ext_dir, category, idx, scale, size):
    prefix = {"Border": "panel-border-", "Panel": "panel-",
              "Divider": "divider-"}[category]
    origin = CELL.get((category, idx))
    im = None
    if origin is not None:
        out = CACHE / f"ui_render_{category.lower()}_{idx:03d}_{scale:g}.png"
        im = render_cell(ext_dir / "Vector" / "fantasy-ui-borders.svg",
                         origin, SHEET_SIZE[category], scale, out)
    if im is None:
        im = png_fallback(ext_dir, category, prefix, idx, scale, size)
    if im.size != tuple(size):
        im = im.resize(tuple(size), Image.LANCZOS)
    return im


# ---------------------------------------------------------------- pixel ops
def alpha_extent(a):
    """Rows/cols from the edge until the row/col pattern equals the middle one."""
    a = a.astype(int)
    if a.max() <= 1:
        a = a * 255
    h, w = a.shape
    mr, mc = a[h // 2], a[:, w // 2]
    ry = max([y for y in range(h // 2)
              if np.abs(a[y] - mr).mean() > 8] or [-1]) + 1
    rx = max([x for x in range(w // 2)
              if np.abs(a[:, x] - mc).mean() > 8] or [-1]) + 1
    return int(ry), int(rx)


def gradient_tint(im, top, bot):
    a = np.array(im).astype(float)
    h, w = a.shape[:2]
    t = np.linspace(0, 1, h)[:, None, None]
    col = np.array(top)[None, None, :] * (1 - t) + np.array(bot)[None, None, :] * t
    rgb = col * np.ones((1, w, 1))
    return Image.fromarray(np.concatenate([rgb, a[:, :, 3:4]], axis=2).astype(np.uint8), "RGBA")


def flood_mask(mask, seed):
    """Connected component of True pixels containing seed (4-neighbour BFS)."""
    from collections import deque
    h, w = mask.shape
    seen = np.zeros_like(mask, bool)
    if not mask[seed[1], seed[0]]:
        return seen
    dq = deque([seed])
    seen[seed[1], seed[0]] = True
    while dq:
        x, y = dq.popleft()
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h and mask[ny, nx] and not seen[ny, nx]:
                seen[ny, nx] = True
                dq.append((nx, ny))
    return seen


def split_fill(im):
    """Return (line_mask, fill_mask): fill = connected white region at center."""
    a = np.array(im)
    mask = a[:, :, 3] > 100
    fill = flood_mask(mask, (im.width // 2, im.height // 2))
    return mask & ~fill, fill


def colorize(lines, fill, line_col, fill_col, fill_alpha=255):
    h, w = lines.shape
    out = np.zeros((h, w, 4), np.uint8)
    out[fill] = (*fill_col, fill_alpha)
    out[lines] = (*line_col, 255)
    return Image.fromarray(out, "RGBA")


def save(im, name):
    UI.mkdir(parents=True, exist_ok=True)
    p = UI / name
    im.save(p)
    return p


# ---------------------------------------------------------------- builders
def _sculpt_brass(im, top=BRASS_TOP, bot=BRASS_BOT, bevel=0.32, outline=True):
    """Apply directional metallic bevel + subtle dark bronze rim to antialiased brass art."""
    arr = np.array(im, dtype=np.float32)
    h, w = arr.shape[:2]
    a = arr[:, :, 3] / 255.0
    pad = np.pad(a, 1, mode="edge")
    # Directional top-left light minus bottom-right shadow bevel
    bevel_map = (pad[2:, 2:] - pad[:-2, :-2]) + 0.65 * (pad[2:, 1:-1] - pad[:-2, 1:-1])
    t = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None, None]
    base = np.array(top, dtype=np.float32)[None, None, :] * (1.0 - t) + np.array(bot, dtype=np.float32)[None, None, :] * t
    lit = base * (1.0 + bevel * np.clip(bevel_map, -1.0, 1.0)[:, :, None])
    # Warm specular sheen near inner midtones
    lit = np.clip(lit, 0.0, 255.0)
    out = np.zeros((h, w, 4), dtype=np.float32)
    out[:, :, :3] = lit
    out[:, :, 3] = arr[:, :, 3]
    if outline:
        # Add subtle 1px dark bronze shadow perimeter behind brass strokes
        dil = np.maximum.reduce([pad[:-2, 1:-1], pad[2:, 1:-1], pad[1:-1, :-2], pad[1:-1, 2:]])
        rim_a = np.clip(dil - a, 0.0, 1.0) * 0.85
        tot_a = a + rim_a * (1.0 - a)
        rim_col = np.array([22.0, 17.0, 11.0], dtype=np.float32)[None, None, :]
        safe_a = np.maximum(tot_a, 1e-4)[:, :, None]
        out[:, :, :3] = (out[:, :, :3] * a[:, :, None] + rim_col * (rim_a * (1.0 - a))[:, :, None]) / safe_a
        out[:, :, 3] = tot_a * 255.0
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


def _render_svg(name, svg_body, w, h):
    """Rasterize procedural vector art crisply using sharp (librsvg) or PIL fallback."""
    CACHE.mkdir(parents=True, exist_ok=True)
    svg_path = CACHE / f"ui_proc_{name}.svg"
    out_png = CACHE / f"ui_proc_{name}_{w}x{h}.png"
    svg_path.write_text(svg_body, encoding="utf-8")
    if sharp_available():
        payload = {"svg": str(svg_path), "out": str(out_png), "w": int(w), "h": int(h)}
        js = (
            "const sharp=require(process.argv[1]);const fs=require('fs');"
            "const j=JSON.parse(process.argv[2]);"
            "sharp(fs.readFileSync(j.svg),{density:144})"
            ".resize(j.w,j.h,{fit:'fill'}).png().toFile(j.out)"
            ".then(()=>console.log('ok')).catch(e=>{console.error(e.message);process.exit(1)});"
        )
        mod = str(CACHE / "ui_sharp" / "node_modules" / "sharp")
        r = subprocess.run(["node", "-e", js, mod, json.dumps(payload)],
                           capture_output=True, text=True, timeout=60)
        if r.returncode == 0 and out_png.exists():
            return Image.open(out_png).convert("RGBA")
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def _wood_grain_plate(w, h, top_rgb, bot_rgb, streak_amp=7.5, seed=1836):
    """Synthesize horizontal brushed timber grain shading for rich filled buttons."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    t = yy / max(1.0, float(h - 1))
    # Horizontal timber fibers with organic wave distortion
    warp = 2.6 * np.sin(xx * 0.055 + seed * 0.13) + 1.1 * np.cos(xx * 0.14 - yy * 0.09)
    fiber = (
        0.55 * np.sin((yy + warp) * 1.15)
        + 0.30 * np.sin((yy + warp * 0.6) * 2.45 + 1.1)
        + 0.15 * np.cos(xx * 0.19 + yy * 0.72)
    )
    rng = np.random.default_rng(seed)
    pores = rng.normal(0.0, 1.4, size=(h, max(1, (w + 2) // 3))).astype(np.float32)
    pores = np.repeat(pores, 3, axis=1)[:, :w]
    delta = fiber * streak_amp + pores
    # Gentle central dome luminosity so plates do not look flat
    dx = (xx / max(1.0, float(w - 1)) - 0.5) * 2.0
    dy = (t - 0.5) * 2.0
    dome = np.clip(1.0 - 0.24 * (dx * dx * 0.65 + dy * dy), 0.72, 1.06)
    base = np.array(top_rgb, dtype=np.float32)[None, None, :] * (1.0 - t[:, :, None]) + \
           np.array(bot_rgb, dtype=np.float32)[None, None, :] * t[:, :, None]
    out = np.clip(base * dome[:, :, None] + delta[:, :, None], 0.0, 255.0)
    return out


def _slate_grain_fill(w, h, top_rgb, bot_rgb, noise_amp=2.2, seed=42):
    """Synthesize desaturated slate-charcoal surface with fine tooth and soft perimeter vignette."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    t = yy / max(1.0, float(h - 1))
    dx = (xx / max(1.0, float(w - 1)) - 0.5) * 2.0
    dy = (t - 0.5) * 2.0
    vig = np.clip(1.0 - 0.12 * (dx * dx + dy * dy), 0.84, 1.02)
    rng = np.random.default_rng(seed)
    grain = rng.normal(0.0, noise_amp, size=(h, w)).astype(np.float32)
    base = np.array(top_rgb, dtype=np.float32)[None, None, :] * (1.0 - t[:, :, None]) + \
           np.array(bot_rgb, dtype=np.float32)[None, None, :] * t[:, :, None]
    return np.clip(base * vig[:, :, None] + grain[:, :, None], 0.0, 255.0)


def _composite_over(dst_rgba, src_rgba):
    """Alpha-composite src_rgba (float32 0..255) over dst_rgba (float32 0..255)."""
    sa = src_rgba[:, :, 3:4] / 255.0
    da = dst_rgba[:, :, 3:4] / 255.0
    oa = sa + da * (1.0 - sa)
    safe = np.maximum(oa, 1e-4)
    rgb = (src_rgba[:, :, :3] * sa + dst_rgba[:, :, :3] * da * (1.0 - sa)) / safe
    return np.concatenate([np.clip(rgb, 0.0, 255.0), np.clip(oa * 255.0, 0.0, 255.0)], axis=2)


def build_frames(ext):
    """Original procedural Victorian filigree frames over neutral charcoal-slate."""
    svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">
  <defs>
    <g id="corner">
      <path d="M 8 34 L 8 10 Q 8 8 10 8 L 34 8" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round"/>
      <path d="M 13 30 L 13 15 Q 13 13 15 13 L 30 13" fill="none" stroke="#fff" stroke-width="1.2" stroke-linecap="round"/>
      <path d="M 8 22 C 2 18 2 10 8 8 C 10 2 18 2 22 8" fill="none" stroke="#fff" stroke-width="1.9" stroke-linecap="round"/>
      <path d="M 14 25 C 18 20 20 18 25 14" fill="none" stroke="#fff" stroke-width="1.3" stroke-linecap="round"/>
      <circle cx="11" cy="11" r="2.2" fill="#fff"/>
      <circle cx="29" cy="10.5" r="1.4" fill="#fff"/>
      <circle cx="10.5" cy="29" r="1.4" fill="#fff"/>
    </g>
  </defs>
  <rect x="8" y="8" width="240" height="240" rx="4" fill="none" stroke="#fff" stroke-width="2.2"/>
  <rect x="13" y="13" width="230" height="230" rx="2" fill="none" stroke="#fff" stroke-width="1.0"/>
  <use href="#corner"/>
  <use href="#corner" transform="translate(256,0) scale(-1,1)"/>
  <use href="#corner" transform="translate(0,256) scale(1,-1)"/>
  <use href="#corner" transform="translate(256,256) scale(-1,-1)"/>
</svg>"""
    frame_alpha = _render_svg("panel_frame", svg, 256, 256)
    light = _sculpt_brass(frame_alpha, (238, 214, 156), (160, 128, 70), bevel=0.38, outline=True)
    save(light, "panel_frame.png")

    dark_lines = np.array(_sculpt_brass(frame_alpha, (214, 186, 126), (138, 108, 60), bevel=0.32, outline=True), dtype=np.float32)
    mask_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">
  <rect x="8" y="8" width="240" height="240" rx="4" fill="#fff"/>
</svg>"""
    mask_im = np.array(_render_svg("panel_mask", mask_svg, 256, 256), dtype=np.float32)[:, :, 3:4] / 255.0
    slate_rgb = _slate_grain_fill(256, 256, (44, 52, 54), (31, 37, 39), noise_amp=1.0, seed=1836)
    slate_rgba = np.concatenate([slate_rgb, mask_im * 244.0], axis=2)
    # Soft inner top sheen bevel
    slate_rgba[10:12, 14:242, :3] = np.clip(slate_rgba[10:12, 14:242, :3] + 18.0, 0, 255)
    comb = _composite_over(slate_rgba, dark_lines)
    save(Image.fromarray(np.clip(comb, 0, 255).astype(np.uint8), "RGBA"), "panel_frame_dark.png")
    return 36


def build_card_frame(ext):
    """Restrained thin aged-gold card border with tiny corner filigree (no heavy brackets)."""
    svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <g id="c">
      <path d="M 4 17 L 4 5.5 Q 4 4 5.5 4 L 17 4" fill="none" stroke="#fff" stroke-width="1.9" stroke-linecap="round"/>
      <path d="M 4 12 C 1 9 1 4.5 4.5 4 C 4.5 1 9 1 12 4" fill="none" stroke="#fff" stroke-width="1.35" stroke-linecap="round"/>
      <circle cx="6.2" cy="6.2" r="1.2" fill="#fff"/>
    </g>
  </defs>
  <rect x="4" y="4" width="120" height="120" rx="3" fill="none" stroke="#fff" stroke-width="1.5"/>
  <rect x="7" y="7" width="114" height="114" rx="2" fill="none" stroke="#fff" stroke-width="0.65"/>
  <use href="#c"/>
  <use href="#c" transform="translate(128,0) scale(-1,1)"/>
  <use href="#c" transform="translate(0,128) scale(1,-1)"/>
  <use href="#c" transform="translate(128,128) scale(-1,-1)"/>
</svg>"""
    card_alpha = _render_svg("card_frame", svg, 128, 128)
    card = _sculpt_brass(card_alpha, (232, 208, 152), (156, 124, 68), bevel=0.34, outline=True)
    save(card, "card_frame.png")
    return 20


def build_buttons(ext):
    """Generate filled forest-teal wood-grain buttons (normal, hover, pressed, active, primary, disabled)."""
    w, h = 128, 44
    plate_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 44">
  <path d="M 10 3 L 118 3 Q 125 3 125 10 L 125 34 Q 125 41 118 41 L 10 41 Q 3 41 3 34 L 3 10 Q 3 3 10 3 Z" fill="#fff"/>
</svg>"""
    rim_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 44">
  <path d="M 10 3 L 118 3 Q 125 3 125 10 L 125 34 Q 125 41 118 41 L 10 41 Q 3 41 3 34 L 3 10 Q 3 3 10 3 Z" fill="none" stroke="#fff" stroke-width="2.1"/>
  <path d="M 11 6 L 117 6 Q 122 6 122 11 L 122 33 Q 122 38 117 38 L 11 38 Q 6 38 6 33 L 6 11 Q 6 6 11 6 Z" fill="none" stroke="#fff" stroke-width="0.9"/>
</svg>"""
    plate_mask = np.array(_render_svg("btn_plate", plate_svg, w, h), dtype=np.float32)[:, :, 3:4] / 255.0
    rim_alpha = _render_svg("btn_rim", rim_svg, w, h)

    states = {
        # name: (rim_top, rim_bot, wood_top, wood_bot, bevel_top, bevel_bot, streak, rim_outline)
        "button_normal.png":          ((204, 174, 114), (138, 112, 66),  (38, 66, 59),  (23, 42, 37),  18.0, -14.0, 6.5, True),
        "button_hover.png":           ((246, 222, 162), (186, 150, 88),  (50, 88, 78),  (31, 56, 50),  26.0, -12.0, 7.5, True),
        "button_pressed.png":         ((154, 128, 78),  (108, 88, 52),   (22, 38, 34),  (28, 48, 43), -14.0,  10.0, 5.0, True),
        "button_active.png":          ((250, 226, 166), (198, 158, 92),  (92, 76, 40),  (56, 45, 22),  24.0, -14.0, 5.5, True),
        "button_secondary.png":       ((178, 152, 102), (118, 98, 60),   (39, 53, 53),  (25, 35, 36),  14.0, -11.0, 5.5, True),
        "button_secondary_hover.png": ((232, 206, 148), (170, 138, 82),  (50, 72, 70),  (32, 47, 47),  22.0, -10.0, 6.5, True),
        "button_disabled.png":        ((84, 82, 76),    (64, 62, 57),    (34, 38, 39),  (30, 34, 35),   1.5,  -1.5, 0.0, True),
    }
    for idx_s, (name, (rt, rb, wt, wb, btop, bbot, amp, ol)) in enumerate(states.items()):
        wood = _wood_grain_plate(w, h, wt, wb, streak_amp=amp, seed=1840 + idx_s)
        wood[4:6, 8:w - 8] = np.clip(wood[4:6, 8:w - 8] + btop, 0.0, 255.0)
        wood[h - 6:h - 4, 8:w - 8] = np.clip(wood[h - 6:h - 4, 8:w - 8] + bbot, 0.0, 255.0)
        plate_rgba = np.concatenate([wood, plate_mask * 250.0], axis=2)
        rim = np.array(_sculpt_brass(rim_alpha, rt, rb, bevel=0.35, outline=ol), dtype=np.float32)
        out = _composite_over(plate_rgba, rim)
        save(Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA"), name)

    # Hero fancy primary CTA buttons (button_primary.png / button_primary_hover.png) with corner scrolls
    pw, ph = 160, 48
    p_plate_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 48">
  <path d="M 14 4 L 146 4 Q 156 4 156 14 L 156 34 Q 156 44 146 44 L 14 44 Q 4 44 4 34 L 4 14 Q 4 4 14 4 Z" fill="#fff"/>
</svg>"""
    p_rim_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 48">
  <defs>
    <g id="bc">
      <path d="M 4 21 C 4 8 8 4 22 4" fill="none" stroke="#fff" stroke-width="2.8" stroke-linecap="round"/>
      <path d="M 4 16 C 1 11 2 5 6 4 C 7 1 13 1 17 4" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round"/>
      <path d="M 7.5 18 C 9 11 11 9 18 7.5" fill="none" stroke="#fff" stroke-width="1.3" stroke-linecap="round"/>
      <circle cx="7.5" cy="7.5" r="1.8" fill="#fff"/>
    </g>
  </defs>
  <rect x="4" y="4" width="152" height="40" rx="9" fill="none" stroke="#fff" stroke-width="2.3"/>
  <rect x="7" y="7" width="146" height="34" rx="6" fill="none" stroke="#fff" stroke-width="0.95"/>
  <use href="#bc"/>
  <use href="#bc" transform="translate(160,0) scale(-1,1)"/>
  <use href="#bc" transform="translate(0,48) scale(1,-1)"/>
  <use href="#bc" transform="translate(160,48) scale(-1,-1)"/>
</svg>"""
    p_mask = np.array(_render_svg("btn_p_plate", p_plate_svg, pw, ph), dtype=np.float32)[:, :, 3:4] / 255.0
    p_rim = _render_svg("btn_p_rim", p_rim_svg, pw, ph)
    for idx_p, (pname, rt, rb, wt, wb, btop) in enumerate((
        ("button_primary.png",       (240, 214, 152), (174, 138, 78),  (32, 78, 66), (19, 50, 42), 24.0),
        ("button_primary_hover.png", (254, 234, 180), (206, 168, 102), (44, 102, 86), (26, 68, 57), 34.0),
    )):
        wood = _wood_grain_plate(pw, ph, wt, wb, streak_amp=8.0, seed=1850 + idx_p)
        wood[5:8, 10:pw - 10] = np.clip(wood[5:8, 10:pw - 10] + btop, 0.0, 255.0)
        wood[ph - 8:ph - 5, 10:pw - 10] = np.clip(wood[ph - 8:ph - 5, 10:pw - 10] - 16.0, 0.0, 255.0)
        plate = np.concatenate([wood, p_mask * 252.0], axis=2)
        rim = np.array(_sculpt_brass(p_rim, rt, rb, bevel=0.38, outline=True), dtype=np.float32)
        out = _composite_over(plate, rim)
        save(Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA"), pname)

    return 14, h


def build_divider(ext):
    """Clean tapered brass rule plus unstretched center Victorian scroll ornament."""
    rule_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 16">
  <defs>
    <linearGradient id="fade" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0%" stop-color="#fff" stop-opacity="0"/>
      <stop offset="16%" stop-color="#fff" stop-opacity="0.9"/>
      <stop offset="50%" stop-color="#fff" stop-opacity="1"/>
      <stop offset="84%" stop-color="#fff" stop-opacity="0.9"/>
      <stop offset="100%" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
  </defs>
  <rect x="4" y="7.1" width="248" height="1.8" fill="url(#fade)"/>
  <circle cx="128" cy="8" r="2.2" fill="#fff"/>
</svg>"""
    div_im = _render_svg("divider_rule", rule_svg, 256, 16)
    save(_sculpt_brass(div_im, (238, 214, 156), (166, 132, 74), bevel=0.32, outline=True), "divider.png")

    orn_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 20">
  <defs>
    <g id="half">
      <path d="M 46 10 C 43 4.5 35 3.5 31 8 C 28 11.5 32 16 36.5 14 C 39.5 12.6 38 9 35 10" fill="none" stroke="#fff" stroke-width="2.1" stroke-linecap="round"/>
      <path d="M 35 7 C 27 5 18 10 8 10" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round"/>
      <path d="M 30 12.5 C 24 14 19 11 13 10.2" fill="none" stroke="#fff" stroke-width="1.1" stroke-linecap="round"/>
      <circle cx="8" cy="10" r="1.8" fill="#fff"/>
    </g>
  </defs>
  <use href="#half"/>
  <use href="#half" transform="translate(96,0) scale(-1,1)"/>
  <path d="M 48 5.2 L 51.2 10 L 48 14.8 L 44.8 10 Z" fill="#fff"/>
</svg>"""
    orn_im = _render_svg("divider_ornament", orn_svg, 96, 20)
    save(_sculpt_brass(orn_im, (244, 220, 162), (166, 130, 72), bevel=0.40, outline=True), "divider_ornament.png")


def build_corner(ext):
    svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96">
  <path d="M 10 72 L 10 14 Q 10 10 14 10 L 72 10" fill="none" stroke="#fff" stroke-width="3.0" stroke-linecap="round"/>
  <path d="M 10 38 C 2 30 2 14 12 10 C 14 2 30 2 38 10" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/>
  <path d="M 18 52 C 18 28 28 18 52 18" fill="none" stroke="#fff" stroke-width="1.5" stroke-linecap="round"/>
  <circle cx="15" cy="15" r="3.0" fill="#fff"/>
</svg>"""
    cim = _render_svg("corner_proc", svg, 96, 96)
    save(_sculpt_brass(cim, (242, 218, 162), (168, 134, 74), bevel=0.35, outline=True), "corner.png")


ICON_SET = [
    # (output name, author, original file name)
    ("factory", "delapouite", "factory"),
    ("mine", "delapouite", "mine-wagon"),
    ("farm", "delapouite", "barn"),
    ("wheat", "lorc", "wheat"),
    ("ship", "delapouite", "paddle-steamer"),
    ("sail_ship", "lorc", "galleon"),
    ("sword", "lorc", "broadsword"),
    ("shield", "lorc", "bordered-shield"),
    ("crown", "delapouite", "imperial-crown"),
    ("coin", "delapouite", "coins"),
    ("treasury", "delapouite", "gold-stack"),
    ("scroll", "lorc", "scroll-unfurled"),
    ("book", "lorc", "open-book"),
    ("globe", "delapouite", "earth-africa-europe"),
    ("gear", "lorc", "cog"),
    ("flag", "lorc", "flying-flag"),
    ("tree", "lorc", "oak"),
    ("rail", "delapouite", "steam-locomotive"),
    ("anchor", "lorc", "anchor"),
    ("cannon", "lorc", "cannon"),
    ("bank", "delapouite", "bank"),
    ("scales", "lorc", "scales"),
    ("newspaper", "delapouite", "newspaper"),
    ("spyglass", "lorc", "spyglass"),
    ("anvil", "lorc", "anvil"),
    ("compass", "lorc", "compass"),
    ("laurel", "lorc", "laurel-crown"),
    ("alert", "lorc", "bell-shield"),
    ("hammer", "lorc", "gear-hammer"),
    ("lock", "lorc", "padlock"),
]
AUTHORS = {"lorc": "Lorc", "delapouite": "Delapouite"}


GITHUB_ICONS = [
    ("quill", "lorc", "quill-ink"),
    ("clockwork", "lorc", "clockwork"),
    ("medal", "lorc", "medal"),
    ("diploma", "delapouite", "diploma"),
    ("trophy", "delapouite", "laurels-trophy"),
]


def _render_github_svg_icon(author, orig, out_png):
    svg_cache = CACHE / f"ui_github_{orig}.svg"
    url = f"https://raw.githubusercontent.com/game-icons/icons/master/{author}/{orig}.svg"
    if not svg_cache.exists() or svg_cache.stat().st_size < 100:
        try:
            blob = http_get(url, timeout=20).decode("utf-8", errors="ignore")
            if "<svg" in blob:
                svg_cache.write_text(blob, encoding="utf-8")
        except Exception as exc:
            print(f"  github svg warn ({orig}): {exc}")
            return None
    if not svg_cache.exists() or not sharp_available():
        return None
    svg_txt = svg_cache.read_text(encoding="utf-8")
    # Remove full-canvas black background path so icon silhouette sits on pure transparent alpha
    cleaned = re.sub(r'<path[^>]*d="M0\s+0h512v512H0z"[^>]*/?>', "", svg_txt)
    cleaned = re.sub(r'<rect[^>]*width="512"[^>]*height="512"[^>]*/?>', "", cleaned)
    cleaned = cleaned.replace('fill="#000"', 'fill="#ffffff"').replace('fill="#000000"', 'fill="#ffffff"')
    clean_svg = CACHE / f"ui_github_{orig}_clean.svg"
    clean_svg.write_text(cleaned, encoding="utf-8")
    payload = {"svg": str(clean_svg), "out": str(out_png)}
    js = ("const sharp=require(process.argv[1]);const fs=require('fs');"
          "const j=JSON.parse(process.argv[2]);"
          "sharp(fs.readFileSync(j.svg),{density:144}).resize(64,64).png().toFile(j.out)"
          ".then(()=>console.log('ok')).catch(e=>{console.error(e.message);process.exit(1)});")
    mod = str(CACHE / "ui_sharp" / "node_modules" / "sharp")
    r = subprocess.run(["node", "-e", js, mod, json.dumps(payload)],
                       capture_output=True, text=True, timeout=60)
    if r.returncode != 0 or not Path(out_png).exists():
        return None
    im = Image.open(out_png).convert("RGBA")
    arr = np.array(im)
    alpha = arr[:, :, 3]
    if alpha.min() >= 255 or alpha.max() <= 0 or (alpha > 100).mean() > 0.85:
        return None
    arr[alpha > 0, :3] = 255
    return Image.fromarray(arr, "RGBA")


def build_icons(ext, packs):
    ICONS.mkdir(parents=True, exist_ok=True)
    made = {}
    with zipfile.ZipFile(packs["game_icons"]) as z:
        for name, author, orig in ICON_SET:
            data = z.read(f"icons/ffffff/transparent/1x1/{author}/{orig}.png")
            im = Image.open(io.BytesIO(data)).convert("RGBA")
            im = im.resize((64, 64), Image.LANCZOS)
            a = np.array(im)
            a[a[:, :, 3] > 0, :3] = 255          # pure white on transparent
            save(Image.fromarray(a, "RGBA"), f"icons/{name}.png")
            made[name] = {"author": AUTHORS[author], "original": orig,
                          "pack": "game-icons.net", "license": "CC-BY-3.0"}
        for name, author, orig in GITHUB_ICONS:
            tmp_out = CACHE / f"ui_github_{orig}_64.png"
            im = _render_github_svg_icon(author, orig, tmp_out)
            src_pack = "github.com/game-icons/icons"
            if im is None:
                data = z.read(f"icons/ffffff/transparent/1x1/{author}/{orig}.png")
                im = Image.open(io.BytesIO(data)).convert("RGBA").resize((64, 64), Image.LANCZOS)
                a = np.array(im)
                a[a[:, :, 3] > 0, :3] = 255
                im = Image.fromarray(a, "RGBA")
                src_pack = "game-icons.net"
            save(im, f"icons/{name}.png")
            made[name] = {"author": AUTHORS[author], "original": orig,
                          "pack": src_pack, "license": "CC-BY-3.0"}
    # people / population: Kenney Game Icons (CC0), white 2x PNG
    p = ext["kenney_icons"] / "PNG" / "White" / "2x" / "massiveMultiplayer.png"
    im = Image.open(p).convert("RGBA").resize((64, 64), Image.LANCZOS)
    save(im, "icons/people.png")
    made["people"] = {"author": "Kenney", "original": "massiveMultiplayer",
                      "pack": "Kenney Game Icons", "license": "CC0"}
    return made


# ---------------------------------------------------------------- docs
def write_docs(made, frame_m, card_m, btn_m, btn_h):
    lic = """UI ART ASSETS - LICENSES AND ATTRIBUTION
========================================

1) Kenney - "Game Icons" (CC0 1.0 Universal)
   https://kenney.nl/assets/game-icons
   License: Creative Commons Zero (CC0)
   http://creativecommons.org/publicdomain/zero/1.0/
   Used for: icons/people.png (source sprite "massiveMultiplayer", white).

2) game-icons.net - CC-BY 3.0
   https://game-icons.net
   License: Creative Commons Attribution 3.0 Unported (CC BY 3.0)
   http://creativecommons.org/licenses/by/3.0/
   Full license text: https://creativecommons.org/licenses/by/3.0/legalcode
   Icons made by the following authors (per-icon credit also in manifest.json):
"""
    by_author = {}
    for name, info in made.items():
        if info["pack"] == "game-icons.net":
            by_author.setdefault(info["author"], []).append(
                f'{name} ("{info["original"]}")')
    for author, items in sorted(by_author.items()):
        lic += f"\n   Icons made by {author}:\n"
        for it in sorted(items):
            lic += f"     - {it}\n"
    for name, info in sorted(made.items()):
        if info["pack"] == "github.com/game-icons/icons":
            lic += f"\n   GitHub raw SVG ({info['author']}): {name} (\"{info['original']}\") - CC-BY 3.0\n"
    lic += """
   Attribution requirement (CC BY 3.0): keep this file with the assets and
   credit "Icons made by {author}" (Lorc / Delapouite, https://game-icons.net)
   in the game's credits screen or documentation.

3) Original Procedural Victorian UI Art (CC0 1.0 Universal)
   Generated procedurally via SVG + mathematical texture synthesis in tools/fetch_ui.py
   exclusively for Manifest Destiny.
   Used for: panel_frame.png, panel_frame_dark.png, card_frame.png, entry_bg.png,
   entry_bg_dark.png, header_frame.png, header_pattern.png, divider.png,
   divider_ornament.png, divider_fade.png, corner.png, chip_frame.png,
   button_normal.png, button_hover.png, button_pressed.png, button_active.png,
   button_secondary.png, button_secondary_hover.png, button_primary.png,
   button_primary_hover.png, button_disabled.png, round_button_wood.png,
   round_button_wood_hover.png, close_button.png, paper_card.png.

No other third-party material is included in assets/ui.
"""
    (UI / "LICENSES.txt").write_text(lic, encoding="utf-8")

    def entry(path, size, margins, source, notes=None):
        d = {"file": path, "size": list(size), "source": source}
        if margins:
            d["ninepatch_margin"] = dict(zip(("left", "top", "right", "bottom"), margins))
        if notes:
            d["notes"] = notes
        return d

    proc_src = {"pack": "Manifest Destiny Procedural UI", "license": "CC0"}
    files = {}
    files["panel_frame.png"] = entry(
        "panel_frame.png", (256, 256), (frame_m,) * 4,
        dict(proc_src, sprite="procedural filigree panel frame"),
        "Thin aged-gold double-line Victorian filigree frame, transparent interior.")
    files["panel_frame_dark.png"] = entry(
        "panel_frame_dark.png", (256, 256), (frame_m,) * 4,
        dict(proc_src, sprite="procedural slate panel frame"),
        "Neutral charcoal-slate textured fill with thin aged-gold filigree frame.")
    files["card_frame.png"] = entry(
        "card_frame.png", (128, 128), (card_m,) * 4,
        dict(proc_src, sprite="procedural fine card frame"),
        "Restrained thin aged-gold border with subtle corner curls, transparent center.")
    for n in ("button_normal.png", "button_hover.png", "button_pressed.png", "button_active.png",
              "button_secondary.png", "button_secondary_hover.png", "button_disabled.png"):
        desc = ("Recessed charcoal disabled button." if n == "button_disabled.png"
                else "Filled dark slate-teal wood-grain secondary button." if "secondary" in n
                else "Filled grained forest-green/bronze beveled button.")
        files[n] = entry(n, (128, btn_h), (btn_m,) * 4,
                         dict(proc_src, sprite="procedural timber plate button"), desc)
    for n in ("button_primary.png", "button_primary_hover.png"):
        files[n] = entry(n, (160, 48), (24, 16, 24, 16),
                         dict(proc_src, sprite="procedural hero brass-scroll button"),
                         "Primary CTA wood-grain button framed with sculpted gold corner scrolls.")
    files["divider.png"] = entry(
        "divider.png", (256, 16), (24, 6, 24, 6),
        dict(proc_src, sprite="procedural tapered brass rule"),
        "Tapered aged-gold hairline rule divider.")
    files["divider_ornament.png"] = entry(
        "divider_ornament.png", (96, 20), None,
        dict(proc_src, sprite="procedural gold scroll ornament"),
        "Uncropped center scroll filigree drawn unstretched at divider midpoint.")
    files["corner.png"] = entry(
        "corner.png", (96, 96), None,
        dict(proc_src, sprite="procedural Victorian scroll corner"),
        "Decorative corner flourish overlay; not a 9-slice.")
    for name, info in sorted(made.items()):
        src = {"pack": info["pack"], "license": info["license"],
               "author": info["author"], "original": info["original"]}
        if info["pack"] in ("game-icons.net", "github.com/game-icons/icons"):
            src["url"] = (
                f'https://raw.githubusercontent.com/game-icons/icons/master/{info["author"].lower()}/{info["original"]}.svg'
                if info["pack"] == "github.com/game-icons/icons"
                else f'https://game-icons.net/1x1/{info["author"].lower()}/originals/{info["original"]}.html'
            )
        else:
            src["url"] = "https://kenney.nl/assets/game-icons"
        files[f"icons/{name}.png"] = entry(f"icons/{name}.png", (64, 64), None, src,
                                           "White on transparent; tint in engine.")
    manifest = {
        "generated_by": "tools/fetch_ui.py",
        "engine": "Godot 4 (NinePatchRect / TextureRect / TextureButton)",
        "palette": {"brass": "#c5a56a", "brass_highlight": "#d8bc8a",
                    "brass_shadow": "#a8874f"},
        "files": files,
        "icon_map": {n: f"icons/{n}.png" for n in sorted(made)},
    }
    (UI / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")


GITHUB_SVG_ICONS = {
    "law": ("delapouite/banging-gavel", "Delapouite"),
    "warning": ("lorc/hazard-sign", "Lorc"),
    "wax_seal": ("lorc/wax-seal", "Lorc"),
    "congress": ("delapouite/congress", "Delapouite"),
    "banknote": ("delapouite/banknote", "Delapouite"),
    "liberty": ("delapouite/liberty-wing", "Delapouite"),
}


def _sculpted_panel(panel_png: Path, border_png: Path, out_size: tuple[int, int], fill_rgba: tuple[int, int, int, int]) -> Image.Image:
    p_im = Image.open(panel_png).convert("RGBA")
    b_im = Image.open(border_png).convert("RGBA")
    pw, ph = p_im.size
    pa = np.array(p_im)[:, :, 3].astype(np.float32) / 255.0
    ba = np.array(b_im)[:, :, 3].astype(np.float32) / 255.0

    yy = np.linspace(0.0, 1.0, ph, dtype=np.float32)[:, None]
    r = np.full((ph, pw), fill_rgba[0], dtype=np.float32) + (1.0 - yy) * 4.0
    g = np.full((ph, pw), fill_rgba[1], dtype=np.float32) + (1.0 - yy) * 5.0
    b = np.full((ph, pw), fill_rgba[2], dtype=np.float32) + (1.0 - yy) * 6.0
    fa = pa * (fill_rgba[3] / 255.0)

    # Metallic antique brass stroke gradient (#d8bc8a -> #c5a56a -> #a8874f)
    sr = 216.0 * (1.0 - yy) + 168.0 * yy
    sg = 188.0 * (1.0 - yy) + 135.0 * yy
    sb = 138.0 * (1.0 - yy) + 79.0 * yy

    out_a = ba + fa * (1.0 - ba)
    safe_a = np.maximum(out_a, 1e-4)
    out_r = (sr * ba + r * fa * (1.0 - ba)) / safe_a
    out_g = (sg * ba + g * fa * (1.0 - ba)) / safe_a
    out_b = (sb * ba + b * fa * (1.0 - ba)) / safe_a
    rgba = np.stack([
        np.clip(out_r, 0, 255),
        np.clip(out_g, 0, 255),
        np.clip(out_b, 0, 255),
        np.clip(out_a * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)
    base = Image.fromarray(rgba, mode="RGBA")
    ow, oh = out_size
    if (ow, oh) == (pw, ph):
        return base
    # Preserve crisp 18px corners while stretching straight middle span cleanly
    c = 18
    tl = base.crop((0, 0, c, c))
    tr = base.crop((pw - c, 0, pw, c))
    bl = base.crop((0, ph - c, c, ph))
    br = base.crop((pw - c, ph - c, pw, ph))
    top_m = base.crop((c, 0, pw - c, c)).resize((ow - 2 * c, c), Image.Resampling.BILINEAR)
    bot_m = base.crop((c, ph - c, pw - c, ph)).resize((ow - 2 * c, c), Image.Resampling.BILINEAR)
    left_m = base.crop((0, c, c, ph - c)).resize((c, oh - 2 * c), Image.Resampling.BILINEAR)
    right_m = base.crop((pw - c, c, pw, ph - c)).resize((c, oh - 2 * c), Image.Resampling.BILINEAR)
    mid_m = base.crop((c, c, pw - c, ph - c)).resize((ow - 2 * c, oh - 2 * c), Image.Resampling.BILINEAR)
    canvas = Image.new("RGBA", (ow, oh), (0, 0, 0, 0))
    canvas.paste(tl, (0, 0))
    canvas.paste(top_m, (c, 0))
    canvas.paste(tr, (ow - c, 0))
    canvas.paste(left_m, (0, c))
    canvas.paste(mid_m, (c, c))
    canvas.paste(right_m, (ow - c, c))
    canvas.paste(bl, (0, oh - c))
    canvas.paste(bot_m, (c, oh - c))
    canvas.paste(br, (ow - c, oh - c))
    return canvas


def _fetch_github_svg_or_zip(slug: str, zf: zipfile.ZipFile, out_png: Path) -> str:
    import io, re, subprocess, urllib.request
    svg_dir = Path(__file__).resolve().parent / "cache" / "ui_github_svg"
    svg_dir.mkdir(parents=True, exist_ok=True)
    svg_cache = svg_dir / f"{slug.replace('/', '_')}.svg"
    svg_bytes = None
    if svg_cache.exists() and svg_cache.stat().st_size > 40:
        svg_bytes = svg_cache.read_bytes()
    else:
        url = f"https://raw.githubusercontent.com/game-icons/icons/master/{slug}.svg"
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "ManifestDestinyUI/1.0"})
            with urllib.request.urlopen(req, timeout=8) as resp:
                if resp.status == 200:
                    svg_bytes = resp.read()
                    svg_cache.write_bytes(svg_bytes)
        except Exception:
            svg_bytes = None

    sharp_dir = Path(__file__).resolve().parent / "cache" / "ui_sharp"
    if svg_bytes and (sharp_dir / "node_modules" / "sharp").exists():
        svg_text = svg_bytes.decode("utf-8", errors="ignore")
        # Remove opaque dark backdrop rect/path so sharp renders pure white-on-transparent vector geometry
        svg_text = re.sub(r'<path\s+d="M0\s+0h512v512H0z"[^>]*/?>', "", svg_text, count=1)
        clean_svg = svg_dir / f"{slug.replace('/', '_')}_clean.svg"
        clean_svg.write_text(svg_text, encoding="utf-8")
        js = (
            "const sharp = require('sharp');"
            f"sharp({json.dumps(str(clean_svg))}, {{density: 192}})"
            ".resize(56, 56, {fit: 'contain', background: {r:0,g:0,b:0,alpha:0}})"
            ".extend({top:4,bottom:4,left:4,right:4,background:{r:0,g:0,b:0,alpha:0}})"
            f".png().toFile({json.dumps(str(out_png))}).then(()=>process.exit(0))"
            ".catch(e=>{console.error(e);process.exit(1);});"
        )
        res = subprocess.run(["node", "-e", js], cwd=str(sharp_dir), capture_output=True, text=True)
        if res.returncode == 0 and out_png.exists():
            return "github-svg"

    z_member = f"icons/ffffff/transparent/1x1/{slug}.png"
    with zf.open(z_member) as fh:
        raw_im = Image.open(io.BytesIO(fh.read())).convert("RGBA")
    resized = raw_im.resize((56, 56), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    canvas.paste(resized, (4, 4), resized)
    canvas.save(out_png)
    return "zip-fallback"


def build_enhanced_assets(ext: dict, packs: dict, made: list[str]) -> list[str]:
    # 1. Neutral slate chamfered chip / entry plates (replaces dark teal rects)
    for cname, top_rgb, bot_rgb, rim_t, rim_b in (
        ("chip_frame.png",    (42, 50, 52), (32, 39, 41), (180, 152, 98), (118, 96, 56)),
        ("entry_bg.png",      (44, 52, 54), (34, 40, 42), (146, 124, 82), (92, 76, 48)),
        ("entry_bg_dark.png", (31, 37, 39), (24, 29, 31), (112, 94, 62),  (74, 62, 40)),
    ):
        cw, ch = 96, 64
        c_mask_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 64">
  <path d="M 9 3 L 87 3 L 93 9 L 93 55 L 87 61 L 9 61 L 3 55 L 3 9 Z" fill="#fff"/>
</svg>"""
        c_rim_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 64">
  <path d="M 9 3 L 87 3 L 93 9 L 93 55 L 87 61 L 9 61 L 3 55 L 3 9 Z" fill="none" stroke="#fff" stroke-width="1.35"/>
</svg>"""
        cmask = np.array(_render_svg(f"m_{cname}", c_mask_svg, cw, ch), dtype=np.float32)[:, :, 3:4] / 255.0
        crim = _render_svg(f"r_{cname}", c_rim_svg, cw, ch)
        slate = _slate_grain_fill(cw, ch, top_rgb, bot_rgb, noise_amp=1.8, seed=71)
        slate[4:5, 10:cw - 10] = np.clip(slate[4:5, 10:cw - 10] + 14.0, 0, 255)
        plate = np.concatenate([slate, cmask * 238.0], axis=2)
        rim = np.array(_sculpt_brass(crim, rim_t, rim_b, bevel=0.30, outline=True), dtype=np.float32)
        Image.fromarray(np.clip(_composite_over(plate, rim), 0, 255).astype(np.uint8), "RGBA").save(UI / cname)

    # 2. Ornate arched filigree header frame (320x52) with transparent center & twin circular sockets
    hw, hh = 320, 52
    h_gold_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 52">
  <defs>
    <g id="cap">
      <circle cx="26" cy="26" r="18.2" fill="none" stroke="#fff" stroke-width="2.2"/>
      <path d="M 43 17 C 49 9 54 4.5 64 4.5" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/>
      <path d="M 43 35 C 49 43 54 47.5 64 47.5" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/>
      <path d="M 45 20 C 51 14 55 11.5 62 11.5" fill="none" stroke="#fff" stroke-width="1.0" stroke-linecap="round"/>
      <path d="M 45 32 C 51 38 55 40.5 62 40.5" fill="none" stroke="#fff" stroke-width="1.0" stroke-linecap="round"/>
      <path d="M 46 26 C 51 22 54 18 51 14 C 48 11 45 14 48 18" fill="none" stroke="#fff" stroke-width="1.4" stroke-linecap="round"/>
      <path d="M 46 26 C 51 30 54 34 51 38 C 48 41 45 38 48 34" fill="none" stroke="#fff" stroke-width="1.4" stroke-linecap="round"/>
      <circle cx="53" cy="26" r="1.6" fill="#fff"/>
    </g>
  </defs>
  <path d="M 64 4.5 L 256 4.5 M 64 47.5 L 256 47.5" fill="none" stroke="#fff" stroke-width="2.2"/>
  <path d="M 62 8.2 L 258 8.2 M 62 43.8 L 258 43.8" fill="none" stroke="#fff" stroke-width="0.95"/>
  <use href="#cap"/>
  <use href="#cap" transform="translate(320,0) scale(-1,1)"/>
</svg>"""
    hgold = _render_svg("hdr_gold", h_gold_svg, hw, hh)
    hslate = _slate_grain_fill(hw, hh, (26, 33, 34), (17, 22, 23), noise_amp=1.2, seed=108)
    yy, xx = np.mgrid[0:hh, 0:hw].astype(np.float32)
    d_l = np.sqrt((xx - 26.0) ** 2 + (yy - 26.0) ** 2)
    d_r = np.sqrt((xx - 294.0) ** 2 + (yy - 26.0) ** 2)
    soc_a = np.maximum(np.clip(18.0 - d_l, 0.0, 1.0), np.clip(18.0 - d_r, 0.0, 1.0))
    # Subtle dark bevel border directly behind the horizontal rail only (center stays transparent for damask)
    hplate = np.concatenate([hslate, (soc_a * 240.0)[:, :, None]], axis=2)
    hrim = np.array(_sculpt_brass(hgold, (242, 218, 160), (162, 128, 70), bevel=0.38, outline=True), dtype=np.float32)
    Image.fromarray(np.clip(_composite_over(hplate, hrim), 0, 255).astype(np.uint8), "RGBA").save(UI / "header_frame.png")

    # 3. Seamless tileable Victorian botanical acanthus/oak damask pattern (128x128)
    pat_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <g id="oak">
      <path d="M 0 0 C -3 -8 -10 -10 -6 -16 C -11 -20 -8 -27 -2 -29 C 0 -33 0 -33 2 -29 C 8 -27 11 -20 6 -16 C 10 -10 3 -8 0 0 Z" fill="#fff" fill-opacity="0.22" stroke="#fff" stroke-width="1.15"/>
      <path d="M 0 -2 L 0 -27" fill="none" stroke="#fff" stroke-width="0.95"/>
    </g>
    <g id="scroll">
      <path d="M 0 28 C -14 22 -18 8 -9 -2 C -3 -8 5 -7 7 -1 C 9 4 3 9 -2 6" fill="none" stroke="#fff" stroke-width="1.35" stroke-linecap="round"/>
      <path d="M 0 28 C 14 22 18 8 9 -2 C 3 -8 -5 -7 -7 -1 C -9 4 -3 9 2 6" fill="none" stroke="#fff" stroke-width="1.35" stroke-linecap="round"/>
      <path d="M -9 14 C -17 12 -22 6 -19 1" fill="none" stroke="#fff" stroke-width="1.05" stroke-linecap="round"/>
      <path d="M 9 14 C 17 12 22 6 19 1" fill="none" stroke="#fff" stroke-width="1.05" stroke-linecap="round"/>
      <circle cx="0" cy="-11" r="2.6" fill="#fff" fill-opacity="0.45"/>
      <circle cx="-13" cy="20" r="1.5" fill="#fff" fill-opacity="0.45"/>
      <circle cx="13" cy="20" r="1.5" fill="#fff" fill-opacity="0.45"/>
    </g>
    <g id="rosette">
      <use href="#oak"/>
      <use href="#oak" transform="scale(1,-1)"/>
      <use href="#scroll" transform="translate(0,-4)"/>
      <use href="#scroll" transform="translate(0,4) scale(1,-1)"/>
      <circle cx="0" cy="0" r="4.2" fill="#fff" fill-opacity="0.28" stroke="#fff" stroke-width="1.1"/>
    </g>
  </defs>
  <use href="#rosette" transform="translate(64,64)"/>
  <use href="#rosette" transform="translate(0,0)"/>
  <use href="#rosette" transform="translate(128,0)"/>
  <use href="#rosette" transform="translate(0,128)"/>
  <use href="#rosette" transform="translate(128,128)"/>
  <use href="#oak" transform="translate(64,0) rotate(90) scale(0.72)"/>
  <use href="#oak" transform="translate(64,0) rotate(-90) scale(0.72)"/>
  <use href="#oak" transform="translate(64,128) rotate(90) scale(0.72)"/>
  <use href="#oak" transform="translate(64,128) rotate(-90) scale(0.72)"/>
  <use href="#oak" transform="translate(0,64) rotate(0) scale(0.72)"/>
  <use href="#oak" transform="translate(0,64) rotate(180) scale(0.72)"/>
  <use href="#oak" transform="translate(128,64) rotate(0) scale(0.72)"/>
  <use href="#oak" transform="translate(128,64) rotate(180) scale(0.72)"/>
</svg>"""
    pat_im = np.array(_render_svg("hdr_pattern", pat_svg, 128, 128), dtype=np.float32)
    pat_im[:, :, 0] = 222.0
    pat_im[:, :, 1] = 204.0
    pat_im[:, :, 2] = 160.0
    pat_im[:, :, 3] = np.clip(pat_im[:, :, 3] * 0.52, 0.0, 132.0)
    Image.fromarray(pat_im.astype(np.uint8), "RGBA").save(UI / "header_pattern.png")

    # 4. Round green wood-grain medallions (72x72) & close medallion button (64x64)
    rw, rh = 72, 72
    ry, rx = np.mgrid[0:rh, 0:rw].astype(np.float32)
    rcx, rcy = rw * 0.5, rh * 0.5
    rdist = np.sqrt((rx - rcx) ** 2 + (ry - rcy) ** 2)
    for rname, wt, wb, rt, rb, core_shift in (
        ("round_button_wood.png",       (42, 78, 69), (21, 44, 39), (206, 178, 118), (134, 106, 60), 0.0),
        ("round_button_wood_hover.png", (56, 102, 88), (28, 58, 50), (248, 224, 162), (178, 142, 82), 14.0),
    ):
        wood = _wood_grain_plate(rw, rh, wt, wb, streak_amp=7.0, seed=901)
        disc_a = np.clip(31.5 - rdist, 0.0, 1.0)
        rim_ring_a = np.clip(34.0 - rdist, 0.0, 1.0) * (1.0 - np.clip(31.0 - rdist, 0.0, 1.0))
        drop_a = np.clip(35.8 - rdist, 0.0, 1.0) * (1.0 - np.clip(33.5 - rdist, 0.0, 1.0))
        # Radial wood dome illumination + subtle upper crescent specular
        dome = np.clip(1.08 - 0.34 * ((rdist / 31.5) ** 2) + 0.14 * np.clip(-(ry - rcy) / 31.5, 0.0, 1.0), 0.65, 1.25)
        wrgb = np.clip(wood * dome[:, :, None] + core_shift, 0.0, 255.0)
        base = np.concatenate([wrgb, disc_a[:, :, None] * 255.0], axis=2)
        drop_layer = np.zeros((rh, rw, 4), dtype=np.float32)
        drop_layer[:, :, :3] = (14.0, 12.0, 10.0)
        drop_layer[:, :, 3] = drop_a * 220.0
        base = _composite_over(drop_layer, base)
        ring_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 72 72">
  <circle cx="36" cy="36" r="32.2" fill="none" stroke="#fff" stroke-width="2.6"/>
  <circle cx="36" cy="36" r="28.8" fill="none" stroke="#fff" stroke-width="0.9"/>
</svg>"""
        ring_alpha = _render_svg(f"ring_{rname}", ring_svg, rw, rh)
        ring_brass = np.array(_sculpt_brass(ring_alpha, rt, rb, bevel=0.40, outline=True), dtype=np.float32)
        out = _composite_over(base, ring_brass)
        Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA").save(UI / rname)

    # Close button medallion (64x64) — single crisp rim centered cleanly in header socket
    cw_c = 64
    cy, cx = np.mgrid[0:cw_c, 0:cw_c].astype(np.float32)
    cdist = np.sqrt((cx - 32.0) ** 2 + (cy - 32.0) ** 2)
    cdisk = np.clip(25.0 - cdist, 0.0, 1.0)
    t_c = cy / float(cw_c - 1)
    c_fill = np.zeros((cw_c, cw_c, 4), dtype=np.float32)
    c_fill[:, :, 0] = 74.0 * (1.0 - t_c) + 46.0 * t_c
    c_fill[:, :, 1] = 32.0 * (1.0 - t_c) + 22.0 * t_c
    c_fill[:, :, 2] = 30.0 * (1.0 - t_c) + 21.0 * t_c
    c_fill[:, :, 3] = cdisk * 248.0
    c_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <circle cx="32" cy="32" r="25.0" fill="none" stroke="#fff" stroke-width="2.6"/>
  <path d="M 22.5 22.5 L 41.5 41.5 M 41.5 22.5 L 22.5 41.5" stroke="#fff" stroke-width="3.2" stroke-linecap="round"/>
</svg>"""
    c_brass = np.array(_sculpt_brass(_render_svg("close_btn", c_svg, cw_c, cw_c), (246, 224, 170), (172, 136, 76), bevel=0.38, outline=True), dtype=np.float32)
    Image.fromarray(np.clip(_composite_over(c_fill, c_brass), 0, 255).astype(np.uint8), "RGBA").save(UI / "close_button.png")

    # 5. Deckled / ragged-edge antique parchment card (160x160, ninepatch margin 24)
    # Top/bottom edges remain smooth for clean horizontal 9-slice stretching;
    # left/right edges inside the 24px margin carry organic horizontal tear fibers.
    pw_p, ph_p = 160, 160
    py, px = np.mgrid[0:ph_p, 0:pw_p].astype(np.float32)
    pad_tb = 6.0
    pad_lr = 10.0
    n_top = 0.35 * np.sin(px * (2.0 * np.pi / pw_p) + 0.4)
    n_bot = 0.35 * np.sin(px * (2.0 * np.pi / pw_p) + 2.1)
    n_lft = 2.4 * np.sin(py * 0.24 + 0.9) + 1.3 * np.cos(py * 0.63 + 2.1) + 0.65 * np.sin(py * 1.45 + 0.4)
    n_rgt = 2.4 * np.sin(py * 0.22 + 2.8) + 1.3 * np.cos(py * 0.59 + 0.7) + 0.65 * np.sin(py * 1.39 + 1.8)
    d_edge = np.minimum.reduce([
        py - (pad_tb + n_top),
        (ph_p - pad_tb + n_bot) - py,
        px - (pad_lr + n_lft),
        (pw_p - pad_lr + n_rgt) - px,
    ])
    paper_a = np.clip(d_edge * 0.9 + 0.5, 0.0, 1.0)
    shadow_a = np.clip((d_edge + 3.6) * 0.35, 0.0, 1.0) * (1.0 - paper_a)
    rng_p = np.random.default_rng(1848)
    fiber = rng_p.normal(0.0, 2.8, size=(ph_p, pw_p)).astype(np.float32)
    edge_burn = np.clip(1.0 - np.clip(d_edge / 16.0, 0.0, 1.0), 0.0, 1.0) * 16.0
    ty = py / float(ph_p - 1)
    pr = np.clip(226.0 - 10.0 * ty + fiber - edge_burn, 0.0, 255.0)
    pg = np.clip(213.0 - 12.0 * ty + fiber - edge_burn * 1.1, 0.0, 255.0)
    pb = np.clip(182.0 - 14.0 * ty + fiber - edge_burn * 1.3, 0.0, 255.0)
    paper_rgba = np.stack([pr, pg, pb, paper_a * 252.0], axis=2)
    shad_rgba = np.zeros((ph_p, pw_p, 4), dtype=np.float32)
    shad_rgba[:, :, :3] = (14.0, 12.0, 10.0)
    shad_rgba[:, :, 3] = shadow_a * 160.0
    paper_out = _composite_over(shad_rgba, paper_rgba)
    Image.fromarray(np.clip(paper_out, 0, 255).astype(np.uint8), "RGBA").save(UI / "paper_card.png")

    # 6. Soft tapered aged-gold fade divider
    df_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 192 16">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0%" stop-color="#fff" stop-opacity="0"/>
      <stop offset="22%" stop-color="#fff" stop-opacity="0.88"/>
      <stop offset="50%" stop-color="#fff" stop-opacity="1"/>
      <stop offset="78%" stop-color="#fff" stop-opacity="0.88"/>
      <stop offset="100%" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
  </defs>
  <rect x="6" y="7.2" width="180" height="1.6" fill="url(#g)"/>
  <path d="M 96 4.5 L 99.5 8 L 96 11.5 L 92.5 8 Z" fill="#fff"/>
</svg>"""
    df_im = _render_svg("div_fade", df_svg, 192, 16)
    _sculpt_brass(df_im, (230, 204, 148), (158, 126, 70), bevel=0.30, outline=True).save(UI / "divider_fade.png")

    manifest_path = UI / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    proc_meta = {"pack": "Manifest Destiny Procedural UI", "license": "CC0"}
    manifest["files"]["chip_frame.png"] = {
        "file": "chip_frame.png", "size": [96, 64],
        "source": dict(proc_meta, sprite="chamfered charcoal slate metric plaque"),
        "ninepatch_margin": {"left": 16, "top": 14, "right": 16, "bottom": 14},
        "notes": "Charcoal-slate metric plaque with brass chamfer rim. NinePatchRect.",
    }
    manifest["files"]["entry_bg.png"] = {
        "file": "entry_bg.png", "size": [96, 64],
        "source": dict(proc_meta, sprite="chamfered slate entry plate"),
        "ninepatch_margin": {"left": 16, "top": 14, "right": 16, "bottom": 14},
        "notes": "Beveled slate-charcoal entry plate for cards and rows.",
    }
    manifest["files"]["entry_bg_dark.png"] = {
        "file": "entry_bg_dark.png", "size": [96, 64],
        "source": dict(proc_meta, sprite="dark recessed slate entry plate"),
        "ninepatch_margin": {"left": 16, "top": 14, "right": 16, "bottom": 14},
        "notes": "Recessed dark charcoal plate for inset blocks and sub-rows.",
    }
    manifest["files"]["header_frame.png"] = {
        "file": "header_frame.png", "size": [320, 52],
        "source": dict(proc_meta, sprite="arched filigree header with medallion sockets"),
        "ninepatch_margin": {"left": 64, "top": 14, "right": 64, "bottom": 14},
        "notes": "Ornate arched header frame with transparent damask center and twin circular sockets. NinePatchRect.",
    }
    manifest["files"]["header_pattern.png"] = {
        "file": "header_pattern.png", "size": [128, 128],
        "source": dict(proc_meta, sprite="seamless botanical acanthus damask pattern"),
        "notes": "Tileable subtle damask filigree overlay for drawer and modal headers.",
    }
    manifest["files"]["round_button_wood.png"] = {
        "file": "round_button_wood.png", "size": [72, 72],
        "source": dict(proc_meta, sprite="circular green wood medallion"),
        "notes": "Circular grained forest-green wood medallion button.",
    }
    manifest["files"]["round_button_wood_hover.png"] = {
        "file": "round_button_wood_hover.png", "size": [72, 72],
        "source": dict(proc_meta, sprite="lit circular green wood medallion"),
        "notes": "Illuminated gold-rimmed hover state for circular wood medallion.",
    }
    manifest["files"]["close_button.png"] = {
        "file": "close_button.png", "size": [64, 64],
        "source": dict(proc_meta, sprite="wax/bronze close medallion"),
        "notes": "Sculpted circular close medallion button for header sockets.",
    }
    manifest["files"]["paper_card.png"] = {
        "file": "paper_card.png", "size": [160, 160],
        "source": dict(proc_meta, sprite="deckled vellum parchment card"),
        "ninepatch_margin": {"left": 24, "top": 24, "right": 24, "bottom": 24},
        "notes": "Ragged-edge antique parchment card for narrative events and chronicle.",
    }
    manifest["files"]["divider_fade.png"] = {
        "file": "divider_fade.png", "size": [192, 16],
        "source": dict(proc_meta, sprite="tapered brass fade rule"),
        "ninepatch_margin": {"left": 32, "top": 6, "right": 32, "bottom": 6},
        "notes": "Tapered diamond-finial brass rule divider fading softly at edges.",
    }

    (UI / "icons").mkdir(parents=True, exist_ok=True)
    gi_zip = Path(__file__).resolve().parent / "cache" / "ui_game-icons-net-white-transparent.zip"
    for p in packs.values():
        if "game-icons-net" in str(p):
            gi_zip = p
            break
    with zipfile.ZipFile(gi_zip) as zf:
        for name, (slug, author) in GITHUB_SVG_ICONS.items():
            out_icon = UI / "icons" / f"{name}.png"
            mode = _fetch_github_svg_or_zip(slug, zf, out_icon)
            print(f"  icon {name}.png <- {slug} ({mode})")
            manifest["files"][f"icons/{name}.png"] = {
                "file": f"icons/{name}.png",
                "size": [64, 64],
                "source": {
                    "pack": "game-icons.net (GitHub game-icons/icons)",
                    "license": "CC-BY-3.0",
                    "author": author,
                    "original": slug.split("/")[1],
                    "url": f"https://github.com/game-icons/icons/blob/master/{slug}.svg",
                },
                "notes": "White on transparent; tint in engine.",
            }
            manifest["icon_map"][name] = f"icons/{name}.png"
    manifest["icon_map"] = dict(sorted(manifest["icon_map"].items()))
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")

    lic_path = UI / "LICENSES.txt"
    lic_txt = lic_path.read_text(encoding="utf-8") if lic_path.exists() else ""
    extra_tag = "Procedural Victorian UI & GitHub SVG Vector Icons"
    if extra_tag not in lic_txt:
        lic_txt += (
            "\n------------------------------------------------------------------------\n"
            f"{extra_tag}:\n"
            "- All UI frames, buttons, medallions, damask pattern, dividers, and parchment cards: Original procedural SVG/raster art in tools/fetch_ui.py (CC0 1.0)\n"
            "- icons/{law,warning,wax_seal,congress,banknote,liberty}.png: game-icons/icons on GitHub (CC BY 3.0; Delapouite, Lorc)\n"
        )
        lic_path.write_text(lic_txt, encoding="utf-8")
    return made


# ---------------------------------------------------------------- verify
def verify():
    manifest = json.loads((UI / "manifest.json").read_text(encoding="utf-8"))
    ok = 0
    for rel, info in manifest["files"].items():
        p = UI / rel
        im = Image.open(p)
        im.load()
        assert im.mode == "RGBA", (rel, im.mode)
        assert list(im.size) == info["size"], (rel, im.size, info["size"])
        a = np.array(im)[:, :, 3]
        assert a.min() < 255, f"{rel}: no transparency"
        assert a.max() > 0, f"{rel}: fully transparent"
        ok += 1
    return ok


def main():
    print("== sources ==")
    packs, ext = ensure_sources()
    print("== frames / buttons / divider / corner ==")
    frame_m = build_frames(ext["borders"])
    card_m = build_card_frame(ext["borders"])
    btn_m, btn_h = build_buttons(ext["borders"])
    build_divider(ext["borders"])
    build_corner(ext["borders"])
    print("== icons ==")
    made = build_icons(ext, packs)
    write_docs(made, frame_m, card_m, btn_m, btn_h)
    print("== enhanced GitHub SVGs & Kenney frames ==")
    made = build_enhanced_assets(ext, packs, made)
    n = verify()
    print(f"== verified {n} PNGs ==")
    print(f"panel_frame 256x256 margin {frame_m}; buttons 128x{btn_h} margin {btn_m}; "
          f"divider 256x16 margin 16/6; corner 96x96; {len(made)} icons 64x64")
    print("sources: Kenney Fantasy UI Borders (CC0), Kenney Game Icons (CC0), "
          "game-icons.net (CC-BY 3.0)")


if __name__ == "__main__":
    main()