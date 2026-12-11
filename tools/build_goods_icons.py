#!/usr/bin/env python3
"""Build 43 cohesive 128x128 19th-century oil-painting commodity plates in assets/ui/goods/<gid>.png.

Sources:
  * 9 custom-generated chiaroscuro oil plates cached in tools/cache/ai_goods_plates/
  * 34 curated public-domain museum oil paintings & period objects fetched cleanly via
    Wikimedia Commons batch API (tools/cache/goods_paintings/), harmonized via painterly
    brushstroke / chiaroscuro varnish & vignette grading so all 43 share one cohesive
    Victoria 3 / Dutch Golden Age oil-painting look with antique brass museum framing.
"""
from __future__ import annotations

import json
import time
import urllib.parse
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "tools" / "cache"
AI_CACHE = CACHE / "ai_goods_plates"
MUSEUM_CACHE = CACHE / "goods_paintings"
OUT_DIR = ROOT / "assets" / "ui" / "goods"

UA = "ManifestDestinyArtBuilder/1.0 (https://github.com/local/manifest-destiny; local-dev)"

# mode: ("ai_single", rel) | ("ai_quad", rel, col, row) | ("commons", wiki_title, crop_box_norm, brush_pass, vignette_strength)
# crop_box_norm = (cx, cy, zoom_span) around which a square crop of side = min(w,h)*zoom_span is taken.
GOODS_SOURCES: dict[str, tuple] = {
    # ── 9 Custom Chiaroscuro Studio Oil Paintings ──────────────────────────
    "grain":  ("ai_single", "grain.jpg"),
    "wood":   ("ai_quad", "batch01_grid.jpg", 0, 0),
    "coal":   ("ai_quad", "batch01_grid.jpg", 1, 0),
    "iron":   ("ai_quad", "batch01_grid.jpg", 0, 1),
    "copper": ("ai_quad", "batch01_grid.jpg", 1, 1),
    "steel":  ("ai_quad", "batch02_grid.jpg", 0, 0),
    "lead":   ("ai_quad", "batch02_grid.jpg", 1, 0),
    "sulfur": ("ai_quad", "batch02_grid.jpg", 0, 1),
    "oil":    ("ai_quad", "batch02_grid.jpg", 1, 1),

    # ── 34 Curated Museum & 19th-Century Oil Paintings ─────────────────────
    "tools":       ("commons", "File:Johann Hamza blacksmiths forge 1900.jpg", (0.52, 0.56, 0.86), False, 0.38),
    "engines":     ("commons", "File:Steam locomotive gear (JŽ 06-018; Slovenia).jpg", (0.50, 0.52, 0.88), True,  0.52),
    "fabric":      ("commons", "File:Loom 2, Lesbos (Skala Sykamias).jpg", (0.50, 0.52, 0.86), True,  0.48),
    "clothes":     ("commons", "File:Portrait of man with embroidered waistcoat, by Julie Philipault.jpg", (0.48, 0.78, 0.58), False, 0.44),
    "silk":        ("commons", "File:Paris - Cathédrale Notre-Dame - Trésor de la cathédrale - Ornements sacerdotaux -3.JPG", (0.50, 0.50, 0.86), True,  0.44),
    "dye":         ("commons", "File:Naturally dyed skeins.jpg", (0.50, 0.50, 0.86), True,  0.46),
    "porcelain":   ("commons", "File:Hermann Dudley Murphy Roses and Delphinium in Blue and White Porcelain Vase.jpg", (0.50, 0.68, 0.66), False, 0.48),
    "glass":       ("commons", "File:Pieter Claesz. (1597-98 - 1660) - Still Life with Roemer and Silver Tazza - 985A - Gemäldegalerie.jpg", (0.46, 0.52, 0.76), False, 0.36),
    "paper":       ("commons", "File:Jan Vermeulen - Still Life with Books, a Globe and Musical Instruments - 662 - Mauritshuis.jpg", (0.34, 0.64, 0.62), False, 0.36),
    "furniture":   ("commons", "File:Vincent van Gogh - De stoel van Gauguin - Google Art Project.jpg", (0.50, 0.54, 0.82), False, 0.46),
    "rubber":      ("commons", "File:Hevea brasiliensis - Köhler–s Medizinal-Pflanzen-071.jpg", (0.48, 0.44, 0.80), True,  0.52),
    "electricity": ("commons", "File:An Experiment on a Bird in an Air Pump by Joseph Wright of Derby, 1768.jpg", (0.50, 0.46, 0.62), False, 0.34),
    "automobiles": ("commons", "File:1916 Ford Model T touring car.JPG", (0.50, 0.52, 0.82), True,  0.54),
    "fertilizer":  ("commons", "File:Jean-François Millet - The Sower - Google Art Project.jpg", (0.50, 0.48, 0.84), False, 0.36),
    "explosives":  ("commons", "File:Egbert van der Poel - View of Delft after the Explosion of 1654 - WGA17990.jpg", (0.44, 0.68, 0.66), False, 0.42),
    "fine_art":    ("commons", "File:François Eisen - Self-portrait of the artist in his studio, holding a mahl-stick.jpg", (0.48, 0.48, 0.78), False, 0.38),
    "telephones":  ("commons", "File:Telefon BW 2012-02-18 13-44-32.JPG", (0.50, 0.50, 0.86), True,  0.54),
    "radios":      ("commons", "File:Paragon RA-10 Radio Receiver, 1920 - National Electronics Museum - DSC00230.JPG", (0.48, 0.76, 0.56), True,  0.50),
    "ships":       ("commons", "File:Het IJ voor Amsterdam met het fregat 'De Ploeg'. Rijksmuseum SK-C-91.jpeg", (0.54, 0.52, 0.72), False, 0.42),
    "steamers":    ("commons", "File:Antonio Jacobsen - Steamship Seguranca, 1902.jpg", (0.52, 0.54, 0.74), False, 0.42),
    "arms":        ("commons", "File:Musee-historique-lausanne-img 0086.jpg", (0.50, 0.50, 0.86), True,  0.56),
    "ammunition":  ("commons", "File:Gunpowder horn India Louvre R436.jpg", (0.50, 0.52, 0.84), True,  0.56),
    "artillery":   ("commons", "File:Dos de mayo, por Joaquín Sorolla.jpg", (0.48, 0.62, 0.72), False, 0.38),
    "fish":        ("commons", "File:Abraham van Beyeren - Fish Still Life - 678 - Mauritshuis.jpg", (0.48, 0.56, 0.78), False, 0.38),
    "livestock":   ("commons", "File:Paulus Potter - Cattle, Sheep, and Goats at Pasture near an Over-shot Watermill.jpg", (0.48, 0.62, 0.66), False, 0.42),
    "fruit":       ("commons", "File:Jan Davidsz. de Heem (1606-1683-1684) - Still Life with Fruit - 724342 - National Trust.jpg", (0.48, 0.52, 0.82), False, 0.36),
    "groceries":   ("commons", "File:Siméon Chardin - Still-life, The Kitchen Table - NG 959 - National Galleries of Scotland.jpg", (0.48, 0.54, 0.80), False, 0.38),
    "wine":        ("commons", "File:Joris van Son - 'Pronk' still life of grapes, cherries, walnuts and a peeled lemon, with oysters on a pewter plate, and a glass roemer, wine glass and gilt goblet, all on a draped table.jpg", (0.52, 0.54, 0.78), False, 0.38),
    "liquor":      ("commons", "File:Jean-Baptiste Siméon Chardin (1699-1779) (imitator of) - Still Life with Bottle, Glass and Loaf - NG1258 - National Gallery.jpg", (0.50, 0.52, 0.84), False, 0.38),
    "sugar":       ("commons", "File:'Maui Sugar Plantation' by Jules Tavernier, 1885.jpg", (0.50, 0.52, 0.80), False, 0.42),
    "coffee":      ("commons", "File:Albert Anker - Stillleben mit Kaffeekanne, Milchkrug, Tasse, Brot und Kartoffeln (1902).jpg", (0.46, 0.52, 0.78), False, 0.38),
    "tea":         ("commons", "File:Teapot and cup (Théière et tasse) by Pierre-Auguste Renoir.jpg", (0.50, 0.52, 0.84), False, 0.48),
    "tobacco":     ("commons", "File:04. Still Life with Glasses and Tobacco Willem Claesz. Heda.jpg", (0.52, 0.56, 0.78), False, 0.36),
    "opium":       ("commons", "File:Odilon Redon - Der rote Mohn - nach 1895.jpeg", (0.50, 0.48, 0.84), False, 0.44),
}


def _batch_resolve_and_fetch(needed: list[tuple[str, str]]) -> None:
    MUSEUM_CACHE.mkdir(parents=True, exist_ok=True)
    to_fetch: list[tuple[str, str]] = []
    for gid, title in needed:
        cached = MUSEUM_CACHE / f"{gid}.jpg"
        if not cached.exists() or cached.stat().st_size < 2500:
            to_fetch.append((gid, title))
    if not to_fetch:
        return

    # Query Wikimedia Commons in a single batch (max 50 titles per call -> avoids 429)
    titles_str = "|".join(t for _, t in to_fetch)
    api_url = "https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode({
        "action": "query",
        "titles": titles_str,
        "prop": "imageinfo",
        "iiprop": "url",
        "iiurlwidth": "480",
        "format": "json",
    })
    req = urllib.request.Request(api_url, headers={"User-Agent": UA})
    data = json.loads(urllib.request.urlopen(req, timeout=30).read())
    q = data.get("query", {})
    norm_map = {n["from"]: n["to"] for n in q.get("normalized", [])}
    pages_by_title: dict[str, dict] = {}
    for p in q.get("pages", {}).values():
        if "imageinfo" in p:
            pages_by_title[p["title"]] = p["imageinfo"][0]

    for gid, raw_title in to_fetch:
        resolved_title = norm_map.get(raw_title, raw_title)
        info = pages_by_title.get(resolved_title) or pages_by_title.get(raw_title)
        if not info:
            raise RuntimeError(f"Commons missing imageinfo for {gid}: {raw_title}")
        img_url = info.get("thumburl") or info["url"]
        for attempt in range(4):
            try:
                blob = urllib.request.urlopen(urllib.request.Request(img_url, headers={"User-Agent": UA}), timeout=30).read()
                (MUSEUM_CACHE / f"{gid}.jpg").write_bytes(blob)
                print(f"  fetched {gid} <- {resolved_title}")
                break
            except Exception as e:
                if attempt == 3:
                    raise RuntimeError(f"Failed downloading {gid} ({img_url}): {e}")
                time.sleep(1.5 * (attempt + 1))
        time.sleep(0.18)


def _crop_quadrant(path: Path, col: int, row: int) -> Image.Image:
    im = Image.open(path).convert("RGB")
    w, h = im.size
    hw, hh = w // 2, h // 2
    # Trim 4.2% around outer & center cross edges so the dark grid border is completely excluded
    mx = int(hw * 0.045)
    my = int(hh * 0.045)
    x0 = col * hw + mx
    y0 = row * hh + my
    x1 = (col + 1) * hw - mx
    y1 = (row + 1) * hh - my
    return im.crop((x0, y0, x1, y1))


def _crop_subject(im: Image.Image, cx: float, cy: float, span: float) -> Image.Image:
    w, h = im.size
    side = int(min(w, h) * span)
    half = side // 2
    px = int(np.clip(w * cx, half, max(half, w - half)))
    py = int(np.clip(h * cy, half, max(half, h - half)))
    return im.crop((px - half, py - half, px + half, py + half))


def _oil_brush_stylize(im_256: Image.Image) -> Image.Image:
    """Turn museum photography into rich painterly oil canvas brushwork matching Old Master plates."""
    # Multi-scale edge-preserving painterly pass + textured impasto relief
    broad = im_256.filter(ImageFilter.ModeFilter(size=5))
    med = im_256.filter(ImageFilter.MedianFilter(size=3))
    arr_b = np.asarray(broad, dtype=np.float32)
    arr_m = np.asarray(med, dtype=np.float32)
    arr_o = np.asarray(im_256, dtype=np.float32)

    # Blend broad painterly patches with crisp highlight strokes
    lum = (0.299 * arr_o[:, :, 0] + 0.587 * arr_o[:, :, 1] + 0.114 * arr_o[:, :, 2]) / 255.0
    detail_w = np.clip((lum - 0.55) * 1.4, 0.08, 0.45)[:, :, None]
    painted = arr_b * 0.52 + arr_m * (0.48 - detail_w) + arr_o * detail_w

    # Warm shadow suppression (if light photography studio backdrop exists near borders)
    S = painted.shape[0]
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    r2 = ((xx - S * 0.5) / (S * 0.52)) ** 2 + ((yy - S * 0.5) / (S * 0.52)) ** 2
    border_fade = np.clip(r2 - 0.48, 0.0, 1.0)
    # Suppress blown-out white museum studio paper background softly toward dark studio umber
    whiteness = np.clip((lum - 0.72) * 3.2, 0.0, 1.0) * np.clip(0.30 + 0.70 * border_fade, 0.0, 1.0)
    studio_dark = np.array([28.0, 24.0, 20.0], dtype=np.float32)
    painted = painted * (1.0 - whiteness[:, :, None] * 0.78) + studio_dark * (whiteness[:, :, None] * 0.78)

    out = Image.fromarray(np.clip(painted, 0, 255).astype(np.uint8), "RGB")
    out = ImageEnhance.Color(out).enhance(1.16)
    return out


def _chiaroscuro_grade_and_frame(im: Image.Image, vignette_k: float, is_ai: bool) -> Image.Image:
    S = 256
    sq = im.convert("RGB").resize((S, S), Image.Resampling.LANCZOS)
    arr = np.asarray(sq, dtype=np.float32)

    if not is_ai:
        # Warm museum oil-varnish glaze + chiaroscuro radial spotlight + woven canvas texture
        arr[:, :, 0] = arr[:, :, 0] * 1.04 + 4.0
        arr[:, :, 1] = arr[:, :, 1] * 0.99 + 1.5
        arr[:, :, 2] = arr[:, :, 2] * 0.87

        yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
        dist2 = ((xx - S * 0.5) / (S * 0.54)) ** 2 + ((yy - S * 0.48) / (S * 0.54)) ** 2
        vig = np.clip(1.0 - np.clip(dist2 - 0.35, 0.0, 1.4) * vignette_k, 0.24, 1.0)

        # Subtle linen canvas weave & impasto brush grain
        weave = (np.sin(xx * 1.6) * 0.5 + np.sin(yy * 1.6) * 0.5) * 2.2
        arr = arr * vig[:, :, None] + weave[:, :, None]

        # Lift deep blacks slightly to match aged oil canvas (#141210), gentle contrast punch
        arr = np.clip((arr - 128.0) * 1.10 + 128.0, 10.0, 248.0)

    out_im = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).convert("RGBA")
    out_im = ImageEnhance.Sharpness(out_im).enhance(1.12)

    # Consistent subtle antique brass museum frame (downsamples crisply to 128x128 & 36x36)
    draw = ImageDraw.Draw(out_im)
    draw.rectangle([0, 0, S - 1, S - 1], outline=(16, 18, 20, 255), width=3)
    draw.line([(3, 3), (S - 4, 3)], fill=(214, 184, 122, 235), width=2)
    draw.line([(3, 3), (3, S - 4)], fill=(214, 184, 122, 235), width=2)
    draw.line([(3, S - 4), (S - 4, S - 4)], fill=(128, 100, 56, 235), width=2)
    draw.line([(S - 4, 3), (S - 4, S - 4)], fill=(128, 100, 56, 235), width=2)
    draw.rectangle([5, 5, S - 6, S - 6], outline=(24, 22, 18, 220), width=2)

    return out_im.resize((128, 128), Image.Resampling.LANCZOS)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    needed_commons = [(gid, spec[1]) for gid, spec in GOODS_SOURCES.items() if spec[0] == "commons"]
    _batch_resolve_and_fetch(needed_commons)

    built = 0
    for gid, spec in GOODS_SOURCES.items():
        kind = spec[0]
        if kind == "ai_single":
            raw = Image.open(AI_CACHE / spec[1]).convert("RGB")
            plate = _chiaroscuro_grade_and_frame(_crop_subject(raw, 0.5, 0.5, 0.96), 0.10, is_ai=True)
        elif kind == "ai_quad":
            raw = _crop_quadrant(AI_CACHE / spec[1], spec[2], spec[3])
            plate = _chiaroscuro_grade_and_frame(raw, 0.10, is_ai=True)
        else:
            _, _title, crop_norm, brush_pass, vig = spec
            raw = Image.open(MUSEUM_CACHE / f"{gid}.jpg").convert("RGB")
            cropped = _crop_subject(raw, crop_norm[0], crop_norm[1], crop_norm[2]).resize((256, 256), Image.Resampling.LANCZOS)
            if brush_pass:
                cropped = _oil_brush_stylize(cropped)
            plate = _chiaroscuro_grade_and_frame(cropped, vig, is_ai=False)

        plate.save(OUT_DIR / f"{gid}.png", optimize=True)
        built += 1

    # Also emit contact sheet for quick visual audit
    imgs = [Image.open(OUT_DIR / f"{gid}.png") for gid in sorted(GOODS_SOURCES.keys())]
    cols, rows = 9, 5
    sheet = Image.new("RGBA", (cols * 136, rows * 136), (18, 22, 24, 255))
    for i, im in enumerate(imgs):
        sheet.paste(im, ((i % cols) * 136 + 4, (i // cols) * 136 + 4))
    sheet.save(CACHE / "goods_contact_sheet.png")
    print(f"== Built {built} oil-painting commodity plates in {OUT_DIR.relative_to(ROOT)} ==")


if __name__ == "__main__":
    main()
