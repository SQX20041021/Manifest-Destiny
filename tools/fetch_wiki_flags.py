#!/usr/bin/env python3
"""Fetch public-domain historical 1836 museum flags from Wikimedia Commons
and normalize them to 240x160 RGBA PNGs in assets/flags/<TAG>.png.

Caches Wikimedia renders in tools/cache/wikimedia_flags/<TAG>.png so repeated
runs do not re-download unchanged flags. Never scrapes gated wiki hosts.
"""
from __future__ import annotations

import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
CACHE_DIR = ROOT / "tools" / "cache" / "wikimedia_flags"
OUT_DIR = ROOT / "assets" / "flags"
W, H = 240, 160
UA = "ManifestDestinyFlagBuilder/1.0 (https://github.com/local/manifest-destiny; local-dev)"

# Ordered historical Commons candidates per nation tag (checked in batches via Commons API).
WIKI_FLAGS: dict[str, list[str]] = {
    "ARG": ["Flag of Argentina.svg"],
    "ALK": ["Flag of Russian-American Company.svg"],
    "AUS": ["Imperial Standard of the Austrian Empire (1815-1866).svg", "Flag of the Habsburg Monarchy.svg"],
    "BAD": ["Flagge Großherzogtum Baden (1891–1918).svg", "Flagge Großherzogtum Baden (1871–1891).svg"],
    "BAV": ["Flag of Bavaria (lozengy).svg", "Flag of Bavaria (striped).svg"],
    "BEL": ["Flag of Belgium.svg"],
    "BHU": ["Flag of Bhutan.svg"],
    "BHW": ["Flag of Bahawalpur.svg"],
    "BIC": ["Flag of the British East India Company (1801).svg"],
    "BOL": ["Flag of Bolivia (state).svg"],
    "BRA": ["Flagge Herzogtum Braunschweig.svg", "Flagge Herzogtum Braunschweig (1814-1830).svg"],
    "BRZ": ["Flag of Brazil (1822–1853).svg"],
    "BUR": ["National flag of Third Burmese Empire (Konbaung Dynasty).svg", "Royal Standard of Konbaung Dynasty (Peacock).svg"],
    "CAM": ["Flag of Cambodia (1863–1948).svg"],
    "CHI": ["Flag of China (1889–1912).svg"],
    "CHL": ["Flag of Chile.svg"],
    "CLM": ["Flag of New Granada.svg"],
    "CRO": ["Flag of the Triune Kingdom of Croatia, Slavonia and Dalmatia.svg"],
    "CUB": ["Flag of Spain (1785–1873, 1875–1931).svg", "Cross of Burgundy.svg"],
    "DAI": ["Long tinh flag.svg"],
    "DEI": ["Flag of the Netherlands.svg"],
    "DEN": ["Flag of Denmark.svg"],
    "ECU": ["Flag of Ecuador (1835–1845).svg"],
    "EGY": ["Flag of Egypt (1844–1867).svg"],
    "FIN": ["Flag of Finland.svg"],
    "FRA": ["Flag of France.svg"],
    "GBR": ["Flag of the United Kingdom.svg"],
    "GRE": ["Flag of Greece (1822-1978).svg"],
    "HAI": ["Flag of Haiti.svg"],
    "HAN": ["Flag of Hanover 1837-1866.svg"],
    "HAW": ["Flag of Hawaii.svg"],
    "HBC": ["Hudson's Bay Company Flag (1707-1801).svg"],
    "HUN": ["Flag of Hungary (1867-1918).svg"],
    "HYD": ["Flag of the State of Hyderabad (18th century-1900).svg", "Asafia flag of Hyderabad State.svg"],
    "ION": ["Flag of the United States of the Ionian Islands.svg"],
    "ITA": ["Flag of Italy (1861–1946).svg"],
    "JAP": ["Flag of Japan (1870–1999).svg"],
    "KOR": ["Flag of the king of Joseon.svg"],
    "LUX": ["Flag of Luxembourg.svg"],
    "MAD": ["Flag of the Merina Kingdom.svg"],
    "MEX": ["Flag of Mexico (1823-1864, 1867-1893).svg"],
    "MOD": ["State Flag of the Duchy of Modena and Reggio (1830-1859).svg"],
    "MOL": ["Flag of Moldavia.svg"],
    "MOR": ["Flag of Morocco (1666–1915).svg"],
    "NEP": ["Flag of Nepal.svg"],
    "NET": ["Flag of the Netherlands.svg"],
    "NOR": ["Flag of Norway.svg"],
    "NPU": ["Flag of Peru (1825–1884).svg"],
    "NSW": ["Flag of New South Wales.svg"],
    "OMA": ["Flag of Muscat.svg"],
    "ONT": ["Flag of Canada (1868–1921).svg"],
    "PAN": ["Flag of the Sikh Empire.svg"],
    "PAP": ["Flag of the Papal States (1825-1870).svg", "Flag of the Papal States (pre 1808).svg"],
    "PAR": ["Flag of the Duchy of Parma.svg"],
    "PER": ["Early 20th Century Qajar Flag.svg", "Flag of Persia (1907).svg"],
    "PHI": ["Flag of Spain (1785–1873, 1875–1931).svg"],
    "POL": ["Military ensign of Vistula Flotilla of Congress Poland.svg", "Banner of the Kingdom of Poland from the Sejm Chamber (November Uprising).svg"],
    "POR": ["Flag of Portugal (1830–1910).svg"],
    "PRG": ["Flag of Paraguay (1842–1954).svg"],
    "PRU": ["Flag of the Kingdom of Prussia (1803-1892).svg", "Flag of Prussia 1892-1918.svg"],
    "QUE": ["Flag of the Patriote movement (Lower Canada).svg"],
    "RUS": ["Flag of Russia.svg"],
    "RYU": ["Mitsudomoe.svg"],
    "SAF": ["Flag of the Cape Colony (1876–1910).svg"],
    "SAR": ["Flag of the Kingdom of Sardinia.svg"],
    "SAX": ["Flag of Saxony.svg"],
    "SER": ["Flag of Serbia (1835–1882).svg"],
    "SHW": ["Flag of Ethiopia (1897–1974).svg"],
    "SIA": ["Flag of Siam (1855).svg"],
    "SIC": ["Flag of the Kingdom of the Two Sicilies (1816).svg"],
    "SOK": ["Flag of the Sokoto Caliphate.svg"],
    "SPA": ["Flag of Spain (1785–1873, 1875–1931).svg"],
    "SPC": ["Cross of Burgundy.svg"],
    "SPU": ["Flag of South Peru.svg"],
    "SWE": ["Ensign of Sweden and Norway (1815–1844).svg"],
    "SWI": ["Flag of Switzerland.svg"],
    "TEX": ["Flag of Texas.svg"],
    "TIB": ["Flag of Tibet.svg"],
    "TUN": ["Flag of the Beylik of Tunis (1831–1881) and Tunisia (1881–1959).svg"],
    "TUR": ["Flag of the Ottoman Empire (1844–1922).svg"],
    "TUS": ["Flag of the Grand Duchy of Tuscany (1840).svg"],
    "UCA": ["Flag of the Federal Republic of Central America.svg"],
    "URU": ["Flag of Uruguay.svg"],
    "USA": ["Flag of the United States (1836–1837).svg"],
    "VNZ": ["Flag of Venezuela (1836–1859).svg"],
    "WAL": ["Flag of Wallachia.svg"],
    "WUR": ["Flagge Königreich Württemberg.svg"],
}


def api_get_json(params: dict[str, str]) -> dict:
    url = "https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode(params)
    for attempt in range(5):
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=25) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            if exc.code in (429, 503):
                wait = float(exc.headers.get("Retry-After") or (2.0 * (attempt + 1)))
                time.sleep(min(wait, 15.0))
                continue
            raise
    raise RuntimeError(f"Commons API retries exhausted: {url}")


def resolve_urls(needed_tags: list[str]) -> dict[str, tuple[str, str]]:
    all_titles: list[str] = []
    for tag in needed_tags:
        for cand in WIKI_FLAGS[tag]:
            ft = "File:" + cand
            if ft not in all_titles:
                all_titles.append(ft)

    info_by_title: dict[str, dict] = {}
    for i in range(0, len(all_titles), 40):
        batch = "|".join(all_titles[i:i + 40])
        data = api_get_json({
            "action": "query",
            "titles": batch,
            "prop": "imageinfo",
            "iiprop": "url|mime",
            "iiurlwidth": "320",
            "redirects": "1",
            "format": "json",
        })
        q = data.get("query", {})
        norm = {x["from"]: x["to"] for x in q.get("normalized", [])}
        red = {x["from"]: x["to"] for x in q.get("redirects", [])}
        for _, p in q.get("pages", {}).items():
            if "missing" not in p and "imageinfo" in p:
                info_by_title[p["title"]] = p["imageinfo"][0]
        for frm, to in {**norm, **red}.items():
            if to in info_by_title:
                info_by_title[frm] = info_by_title[to]
        for f1, t1 in norm.items():
            if t1 in red and red[t1] in info_by_title:
                info_by_title[f1] = info_by_title[red[t1]]
        time.sleep(0.25)

    out: dict[str, tuple[str, str]] = {}
    for tag in needed_tags:
        for cand in WIKI_FLAGS[tag]:
            ft = "File:" + cand
            if ft in info_by_title:
                ii = info_by_title[ft]
                u = ii.get("thumburl") or ii.get("url")
                if u:
                    out[tag] = (ft, u)
                    break
    return out


def download_png(url: str, dst: Path) -> None:
    for attempt in range(5):
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                dst.write_bytes(resp.read())
                return
        except urllib.error.HTTPError as exc:
            if exc.code in (429, 503):
                wait = float(exc.headers.get("Retry-After") or (2.5 * (attempt + 1)))
                time.sleep(min(wait, 20.0))
                continue
            raise
    raise RuntimeError(f"Download retries exhausted: {url}")


def normalize_flag(src_png: Path, dst_png: Path, tag: str) -> None:
    im = Image.open(src_png).convert("RGBA")
    sw, sh = im.size
    if sw <= 0 or sh <= 0:
        raise ValueError(f"Empty image {src_png}")
    aspect = float(sw) / float(sh)

    # Serrated-fringe rectangular standards (e.g. Joseon Eo-gi): the fringe makes corners
    # transparent, but the banner is rectangular. Cover-fill the plaque and center-crop the
    # fringe overflow so the field reads at a consistent size instead of contain-padding small.
    if tag in ("KOR",):
        scale = max(W / float(sw), H / float(sh))
        nw = max(1, int(round(sw * scale)))
        nh = max(1, int(round(sh * scale)))
        resized = im.resize((nw, nh), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        canvas.paste(resized, ((W - nw) // 2, (H - nh) // 2), resized)
        canvas.save(dst_png, "PNG")
        return

    # Corner transparency check (non-rectangular flags such as Nepal's double pennant)
    corners = [
        im.getpixel((0, 0))[3],
        im.getpixel((sw - 1, 0))[3],
        im.getpixel((0, sh - 1))[3],
        im.getpixel((sw - 1, sh - 1))[3],
    ]
    if tag == "NEP" or sum(1 for a in corners if a < 200) >= 2:
        scale = min(W / float(sw), H / float(sh))
        nw = max(1, int(round(sw * scale)))
        nh = max(1, int(round(sh * scale)))
        resized = im.resize((nw, nh), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        canvas.paste(resized, ((W - nw) // 2, (H - nh) // 2), resized)
        canvas.save(dst_png, "PNG")
        return

    # Square / near-square centered-emblem banners: extend left/right edges to 3:2 without squashing heraldry
    if aspect < 1.25 and tag in ("SWI", "PAP", "AUS", "RYU"):
        scale = H / float(sh)
        nw = max(1, min(W, int(round(sw * scale))))
        resized = im.resize((nw, H), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (W, H), (0, 0, 0, 255))
        x0 = (W - nw) // 2
        canvas.paste(resized, (x0, 0))
        if x0 > 0:
            left_col = resized.crop((0, 0, 1, H))
            right_col = resized.crop((nw - 1, 0, nw, H))
            for x in range(x0):
                canvas.paste(left_col, (x, 0))
            for x in range(x0 + nw, W):
                canvas.paste(right_col, (x, 0))
        canvas.save(dst_png, "PNG")
        return

    # Rectangular flags: clean LANCZOS resample onto 240x160 RGBA canvas (composited over opaque base)
    resized = im.resize((W, H), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (W, H), (245, 240, 230, 255))
    canvas.alpha_composite(resized)
    canvas.save(dst_png, "PNG")


def main() -> int:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    tags = sorted(WIKI_FLAGS.keys())
    to_fetch = [t for t in tags if not (CACHE_DIR / f"{t}.png").exists()]
    print(f"Configured Commons flags: {len(tags)} | Need download: {len(to_fetch)}")

    if to_fetch:
        urls = resolve_urls(to_fetch)
        missing = [t for t in to_fetch if t not in urls]
        if missing:
            print("WARNING unresolved:", missing, file=sys.stderr)
        for i, tag in enumerate(to_fetch):
            if tag not in urls:
                continue
            title, url = urls[tag]
            cache_file = CACHE_DIR / f"{tag}.png"
            print(f"[{i + 1}/{len(to_fetch)}] {tag} <- {title}")
            download_png(url, cache_file)
            time.sleep(0.35)

    baked = 0
    for tag in tags:
        cache_file = CACHE_DIR / f"{tag}.png"
        if not cache_file.exists():
            continue
        normalize_flag(cache_file, OUT_DIR / f"{tag}.png", tag)
        baked += 1

    print(f"Normalized {baked} Wikimedia Commons flags into {OUT_DIR}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
