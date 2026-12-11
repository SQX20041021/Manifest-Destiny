#!/usr/bin/env python3
"""Generate detailed historical 1836 vector flags (SVG -> 240x160 PNG via Godot ThorVG).

Outputs:
  tools/cache/flags_svg/<TAG>.svg
  assets/flags/<TAG>.png (via tools/bake_flags.gd)
"""
from __future__ import annotations

import math
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SVG_DIR = ROOT / "tools" / "cache" / "flags_svg"
OUT_DIR = ROOT / "assets" / "flags"
GODOT = ROOT / ".tools" / "Godot_v4.5.1-stable_win64_console.exe"

W, H = 240.0, 160.0

SHARED_DEFS = """
  <defs>
    <linearGradient id="gold" x1="0" y1="0" x2="0.8" y2="1">
      <stop offset="0%" stop-color="#f7de7a"/>
      <stop offset="48%" stop-color="#dfb23b"/>
      <stop offset="100%" stop-color="#9e7418"/>
    </linearGradient>
    <linearGradient id="silver" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#f5f3ee"/>
      <stop offset="100%" stop-color="#b9b6ae"/>
    </linearGradient>
    <linearGradient id="silk" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#ffffff" stop-opacity="0.09"/>
      <stop offset="45%" stop-color="#ffffff" stop-opacity="0.0"/>
      <stop offset="100%" stop-color="#000000" stop-opacity="0.11"/>
    </linearGradient>
  </defs>
"""


def svg_wrap(body: str, clip_id: str = "") -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {int(W)} {int(H)}">\n'
        f"{SHARED_DEFS}\n{body}\n"
        f'<rect width="{W}" height="{H}" fill="url(#silk)"/>\n'
        "</svg>\n"
    )


def rect(x: float, y: float, w: float, h: float, fill: str, **kw) -> str:
    extra = " ".join(f'{k.replace("_", "-")}="{v}"' for k, v in kw.items())
    return f'<rect x="{x:.2f}" y="{y:.2f}" width="{w:.2f}" height="{h:.2f}" fill="{fill}" {extra}/>'


def tri_v(a: str, b: str, c: str) -> str:
    w3 = W / 3.0
    return rect(0, 0, w3 + 0.5, H, a) + rect(w3, 0, w3 + 0.5, H, b) + rect(w3 * 2, 0, w3, H, c)


def tri_h(a: str, b: str, c: str) -> str:
    h3 = H / 3.0
    return rect(0, 0, W, h3 + 0.5, a) + rect(0, h3, W, h3 + 0.5, b) + rect(0, h3 * 2, W, h3, c)


def bi_h(a: str, b: str) -> str:
    return rect(0, 0, W, H * 0.5 + 0.5, a) + rect(0, H * 0.5, W, H * 0.5, b)


def bi_v(a: str, b: str) -> str:
    return rect(0, 0, W * 0.5 + 0.5, H, a) + rect(W * 0.5, 0, W * 0.5, H, b)


def star_pts(cx: float, cy: float, n: int, r_out: float, r_in: float, rot_deg: float = -90.0) -> str:
    pts = []
    for i in range(n * 2):
        ang = math.radians(rot_deg + i * (180.0 / n))
        r = r_out if i % 2 == 0 else r_in
        pts.append(f"{cx + math.cos(ang) * r:.2f},{cy + math.sin(ang) * r:.2f}")
    return " ".join(pts)


def star(cx: float, cy: float, r_out: float, fill: str = "#f5efe0", n: int = 5, r_in: float | None = None, rot: float = -90.0, stroke: str = "none") -> str:
    ri = r_in if r_in is not None else r_out * 0.39
    st = f' stroke="{stroke}" stroke-width="0.9"' if stroke != "none" else ""
    return f'<polygon points="{star_pts(cx, cy, n, r_out, ri, rot)}" fill="{fill}"{st}/>'


def nordic_cross(bg: str, outer: str, inner: str | None = None) -> str:
    cx = W * 0.36
    cy = H * 0.5
    ow = 30.0
    s = rect(0, 0, W, H, bg) + rect(0, cy - ow * 0.5, W, ow, outer) + rect(cx - ow * 0.5, 0, ow, H, outer)
    if inner:
        iw = 15.0
        s += rect(0, cy - iw * 0.5, W, iw, inner) + rect(cx - iw * 0.5, 0, iw, H, inner)
    return s


def union_jack(x: float, y: float, w: float, h: float, uid: str) -> str:
    sw_w = max(4.0, h * 0.18)
    sr_w = sw_w * 0.48
    cw_w = max(5.5, h * 0.27)
    cr_w = cw_w * 0.60
    cx, cy = x + w * 0.5, y + h * 0.5
    return (
        f'<clipPath id="{uid}"><rect x="{x:.2f}" y="{y:.2f}" width="{w:.2f}" height="{h:.2f}"/></clipPath>'
        f'<g clip-path="url(#{uid})">'
        + rect(x, y, w, h, "#163063")
        + f'<line x1="{x:.2f}" y1="{y:.2f}" x2="{x+w:.2f}" y2="{y+h:.2f}" stroke="#f3ede0" stroke-width="{sw_w:.2f}"/>'
        + f'<line x1="{x:.2f}" y1="{y+h:.2f}" x2="{x+w:.2f}" y2="{y:.2f}" stroke="#f3ede0" stroke-width="{sw_w:.2f}"/>'
        + f'<line x1="{x:.2f}" y1="{y:.2f}" x2="{x+w:.2f}" y2="{y+h:.2f}" stroke="#b82428" stroke-width="{sr_w:.2f}"/>'
        + f'<line x1="{x:.2f}" y1="{y+h:.2f}" x2="{x+w:.2f}" y2="{y:.2f}" stroke="#b82428" stroke-width="{sr_w:.2f}"/>'
        + rect(x, cy - cw_w * 0.5, w, cw_w, "#f3ede0")
        + rect(cx - cw_w * 0.5, y, cw_w, h, "#f3ede0")
        + rect(x, cy - cr_w * 0.5, w, cr_w, "#b82428")
        + rect(cx - cr_w * 0.5, y, cr_w, h, "#b82428")
        + "</g>"
    )


def crown_svg(cx: float, cy: float, s: float = 1.0, velvet: str = "#9e1f24") -> str:
    return (
        f'<g transform="translate({cx:.2f},{cy:.2f}) scale({s:.3f})">'
        # Velvet cap
        f'<path d="M -14,2 C -15,-12 -5,-15 0,-11 C 5,-15 15,-12 14,2 Z" fill="{velvet}" stroke="#231911" stroke-width="0.9"/>'
        # Pearled golden arches & band
        '<path d="M -16,4 L 16,4 L 14,10 L -14,10 Z" fill="url(#gold)" stroke="#231911" stroke-width="0.9"/>'
        '<path d="M -15,4 C -15,-8 -4,-13 0,-14 C 4,-13 15,-8 15,4" fill="none" stroke="url(#gold)" stroke-width="2.4"/>'
        '<path d="M 0,4 L 0,-14" stroke="url(#gold)" stroke-width="2.2"/>'
        # Orb & cross on apex
        '<circle cx="0" cy="-16.5" r="2.6" fill="url(#gold)" stroke="#231911" stroke-width="0.7"/>'
        '<rect x="-1.1" y="-23" width="2.2" height="5.5" fill="url(#gold)" stroke="#231911" stroke-width="0.5"/>'
        '<rect x="-3.2" y="-21.4" width="6.4" height="2" fill="url(#gold)" stroke="#231911" stroke-width="0.5"/>'
        # Gems on circlet
        '<circle cx="-8" cy="7" r="1.4" fill="#b82428"/>'
        '<circle cx="0" cy="7" r="1.6" fill="#21559c"/>'
        '<circle cx="8" cy="7" r="1.4" fill="#267347"/>'
        '<circle cx="-11" cy="-2" r="1.1" fill="#f7f2e4"/>'
        '<circle cx="11" cy="-2" r="1.1" fill="#f7f2e4"/>'
        '<circle cx="-6" cy="-8" r="1.1" fill="#f7f2e4"/>'
        '<circle cx="6" cy="-8" r="1.1" fill="#f7f2e4"/>'
        "</g>"
    )


def wreath_svg(cx: float, cy: float, r: float = 28.0, color_l: str = "#2b6e39", color_r: str = "#387c42", berries: str = "#b82a2a") -> str:
    parts = [f'<g transform="translate({cx:.2f},{cy:.2f})">']
    for side in (-1, 1):
        for i in range(9):
            t = i / 8.0
            ang = math.radians(108 + side * (-20 - t * 112))
            ang = math.radians(82 - i * 16.5) if side == 1 else math.radians(98 + i * 16.5)
            lx = math.cos(ang) * r
            ly = math.sin(ang) * r * 0.92
            rot = math.degrees(ang) + (50 if side == 1 else 130)
            col = color_r if side == 1 else color_l
            parts.append(
                f'<ellipse cx="{lx:.1f}" cy="{ly:.1f}" rx="4.4" ry="2.2" transform="rotate({rot:.1f} {lx:.1f} {ly:.1f})" '
                f'fill="{col}" stroke="#1a2618" stroke-width="0.6"/>'
            )
            if i % 3 == 1:
                parts.append(f'<circle cx="{lx*0.87:.1f}" cy="{ly*0.87:.1f}" r="1.5" fill="{berries}"/>')
    parts.append('<path d="M -5,26 L 0,21 L 5,26 L 3,32 L 0,28 L -3,32 Z" fill="#b82428" stroke="#1e1510" stroke-width="0.6"/>')
    parts.append("</g>")
    return "".join(parts)


def eagle_svg(cx: float, cy: float, scale: float = 1.0, body_col: str = "#181614", wing_col: str = "#181614", gold_col: str = "url(#gold)", double_head: bool = False) -> str:
    heads = (
        # Twin heads facing left & right with halo & gold beaks
        f'<path d="M -3,-16 C -6,-26 -14,-28 -18,-25 C -14,-23 -11,-22 -9,-19 C -7,-16 -5,-12 -2,-10 Z" fill="{body_col}"/>'
        f'<path d="M -18,-25 L -23,-23 L -17,-21 Z" fill="{gold_col}"/>'
        f'<circle cx="-13" cy="-24" r="1.2" fill="#f3ede0"/>'
        f'<path d="M 3,-16 C 6,-26 14,-28 18,-25 C 14,-23 11,-22 9,-19 C 7,-16 5,-12 2,-10 Z" fill="{body_col}"/>'
        f'<path d="M 18,-25 L 23,-23 L 17,-21 Z" fill="{gold_col}"/>'
        f'<circle cx="13" cy="-24" r="1.2" fill="#f3ede0"/>'
        if double_head else
        f'<path d="M -2,-14 C -4,-25 -1,-31 6,-31 C 11,-31 15,-27 12,-23 C 8,-22 5,-20 5,-14 Z" fill="{body_col}"/>'
        f'<path d="M 12,-27 L 19,-25 L 12,-23 Z" fill="{gold_col}"/>'
        f'<circle cx="8" cy="-26" r="1.2" fill="#f3ede0"/>'
    )
    # Feathered spread wings + splayed legs + ornate tail
    return (
        f'<g transform="translate({cx:.2f},{cy:.2f}) scale({scale:.3f})" stroke="#110e0c" stroke-width="0.65">'
        # Left wing
        f'<path d="M -5,-12 C -20,-32 -44,-34 -56,-22 L -46,-17 L -54,-11 L -42,-7 L -49,-2 L -36,1 L -41,6 L -28,6 L -12,0 Z" fill="{wing_col}"/>'
        # Right wing
        f'<path d="M 5,-12 C 20,-32 44,-34 56,-22 L 46,-17 L 54,-11 L 42,-7 L 49,-2 L 36,1 L 41,6 L 28,6 L 12,0 Z" fill="{wing_col}"/>'
        # Gold wing clover stems
        f'<path d="M -8,-8 C -22,-22 -36,-22 -42,-16" fill="none" stroke="{gold_col}" stroke-width="2.1"/>'
        f'<path d="M 8,-8 C 22,-22 36,-22 42,-16" fill="none" stroke="{gold_col}" stroke-width="2.1"/>'
        # Tail plumage
        f'<path d="M -6,12 L -14,31 L -6,27 L 0,35 L 6,27 L 14,31 L 6,12 Z" fill="{body_col}"/>'
        # Torso
        f'<ellipse cx="0" cy="-2" rx="12" ry="16" fill="{body_col}"/>'
        # Claws
        f'<path d="M -9,12 L -22,22 M -22,22 L -27,20 M -22,22 L -24,27 M 9,12 L 22,22 M 22,22 L 27,20 M 22,22 L 24,27" stroke="{gold_col}" stroke-width="2.4" fill="none"/>'
        + heads
        + "</g>"
    )


def flag_gbr() -> str:
    return union_jack(0, 0, W, H, "gbr_clip")


def flag_usa() -> str:
    sh = H / 13.0
    stripes = "".join(rect(0, i * sh, W, sh + 0.5, "#ad2426" if i % 2 == 0 else "#f3ede0") for i in range(13))
    cw, ch = W * 0.42, sh * 7.0
    canton = rect(0, 0, cw, ch, "#1b3362")
    stars = []
    # 1836: 25 stars in clean 5x5 grid
    for r in range(5):
        for c in range(5):
            sx = (c + 0.65) * (cw / 5.3)
            sy = (r + 0.65) * (ch / 5.3)
            stars.append(star(sx, sy, 4.1, "#f7f3e8"))
    return stripes + canton + "".join(stars)


def flag_fra() -> str:
    return tri_v("#193975", "#f4eee0", "#b82927")


def flag_pru() -> str:
    bg = rect(0, 0, W, H, "#f3eee2") + rect(0, 0, W, 10, "#1c1a17") + rect(0, H - 10, W, 10, "#1c1a17")
    eagle = eagle_svg(W * 0.5, H * 0.55, 1.32, "#171513", "#171513", "url(#gold)", False)
    # Prussian sword/scepter (right wing) + royal orb (left wing) + FR breast cipher
    regalia = (
        f'<g transform="translate({W*0.5:.1f},{H*0.55:.1f}) scale(1.32)">'
        '<line x1="-24" y1="22" x2="-36" y2="-4" stroke="url(#gold)" stroke-width="2.2"/>'
        '<circle cx="-36" cy="-5" r="2.6" fill="url(#gold)"/>'
        '<circle cx="26" cy="20" r="4.5" fill="#1e4d8c" stroke="url(#gold)" stroke-width="1.3"/>'
        '<line x1="26" y1="15" x2="26" y2="10" stroke="url(#gold)" stroke-width="1.5"/>'
        '<line x1="23.5" y1="12.5" x2="28.5" y2="12.5" stroke="url(#gold)" stroke-width="1.3"/>'
        '<ellipse cx="0" cy="-2" rx="6.5" ry="9" fill="#171513" stroke="url(#gold)" stroke-width="1.1"/>'
        '<path d="M -3.8,2 L -3.8,-6 L -0.4,-6 M -3.8,-2.2 L -1.0,-2.2 M 0.8,2 L 0.8,-6 L 3.0,-6 C 4.3,-6 4.3,-2.4 2.8,-2.4 L 0.8,-2.4 M 2.4,-2.4 L 4.3,2" fill="none" stroke="#f2d672" stroke-width="1.05" stroke-linecap="round" stroke-linejoin="round"/>'
        '</g>'
    )
    return bg + eagle + regalia + crown_svg(W * 0.5 + 2, H * 0.17, 0.92, "#9e1f24")


def flag_aus() -> str:
    bg = bi_h("#1a1816", "#e6b835")
    eagle = eagle_svg(W * 0.5, H * 0.54, 1.24, "#151412", "#151412", "url(#gold)", True)
    # Austrian red-white-red chest shield + sword + orb + Rudolf Imperial Crown
    shield = (
        f'<g transform="translate({W*0.5:.1f},{H*0.54:.1f}) scale(1.24)">'
        '<line x1="-22" y1="20" x2="-34" y2="-5" stroke="#d9d6cf" stroke-width="2.0"/>'
        '<line x1="-22" y1="20" x2="-28" y2="26" stroke="url(#gold)" stroke-width="2.2"/>'
        '<circle cx="24" cy="20" r="4.2" fill="url(#gold)" stroke="#1e1710" stroke-width="0.9"/>'
        '<path d="M -8,-11 L 8,-11 L 8,1 C 8,9 0,13 0,13 C 0,13 -8,9 -8,1 Z" fill="#b82528" stroke="url(#gold)" stroke-width="1.4"/>'
        '<rect x="-7.4" y="-3" width="14.8" height="4.8" fill="#f4eee0"/>'
        '</g>'
    )
    return bg + eagle + shield + crown_svg(W * 0.5, H * 0.17, 0.96, "#9a1d24")


def flag_rus() -> str:
    return tri_h("#f4eee0", "#1c4287", "#b82724")


def flag_alk() -> str:
    # 1806 Russian-American Company ensign: white upper half with Imperial black double-headed eagle
    # over St. Andrew's scroll above blue and red bands.
    bg = (
        rect(0, 0, W, H * 0.5 + 0.5, "#f4eee0")
        + rect(0, H * 0.5, W, H * 0.25 + 0.5, "#1c4287")
        + rect(0, H * 0.75, W, H * 0.25, "#b82724")
    )
    scroll = '<path d="M 38,67 Q 74,60 110,67 L 107,74 Q 74,68 41,74 Z" fill="#2b589c" stroke="#181512" stroke-width="0.65"/>'
    eagle = eagle_svg(74.0, 41.0, 0.54, "#171513", "#171513", "url(#gold)", True)
    shield = '<path d="M 69,36 L 79,36 L 79,44 C 79,49 74,52 74,52 C 74,52 69,49 69,44 Z" fill="#b82426" stroke="url(#gold)" stroke-width="0.9"/>'
    return bg + scroll + eagle + shield + crown_svg(74.0, 17.5, 0.44, "#9a1d24")


def flag_chi() -> str:
    # Qing Imperial Yellow Dragon Banner: golden yellow silk, waves below, intricate scaled Azure Dragon chasing flaming red pearl
    bg = rect(0, 0, W, H, "#e4ad26")
    # Auspicious blue-emerald crashing waves at bottom-left
    waves = (
        '<path d="M 0,160 L 0,136 Q 28,124 54,136 T 108,136 T 162,138 T 216,136 L 240,132 L 240,160 Z" fill="#1d4f8a" opacity="0.88"/>'
        '<path d="M 0,160 L 0,145 Q 32,135 64,146 T 128,146 T 192,147 L 240,144 L 240,160 Z" fill="#2c75ad"/>'
        '<path d="M 0,152 Q 25,144 50,152 T 100,152 T 150,152 T 200,152 L 240,150" fill="none" stroke="#f2ead4" stroke-width="1.6"/>'
    )
    # Sinuous Imperial Azure Dragon
    dragon = (
        '<g stroke="#0e2242" stroke-width="1.1">'
        # Tail & winding spine body
        '<path d="M 198,32 C 186,48 164,34 152,58 C 142,80 172,96 156,116 C 142,134 106,126 94,104 C 82,82 110,60 92,42 C 78,28 56,42 50,56 '
        'C 66,54 78,46 84,58 C 94,76 66,94 82,118 C 96,140 144,148 168,124 C 190,102 162,82 170,64 C 178,48 196,58 212,42 L 222,22 L 208,28 Z" fill="#1d498e"/>'
        # Dorsal golden spines along crest
        '<path d="M 152,58 L 146,49 L 156,52 M 162,82 L 173,77 L 166,90 M 148,125 L 154,136 L 140,130 M 96,118 L 88,127 L 86,114 M 88,52 L 97,44 L 98,56" fill="#dfb33b"/>'
        # Dragon claws & legs
        '<path d="M 104,104 L 116,120 L 126,118 M 116,120 L 114,130 M 116,120 L 124,128" fill="none" stroke="#183e7a" stroke-width="3.2" stroke-linecap="round"/>'
        '<path d="M 158,72 L 136,68 L 128,58 M 136,68 L 124,72 M 136,68 L 132,78" fill="none" stroke="#183e7a" stroke-width="3.2" stroke-linecap="round"/>'
        # Horned dragon head + whiskers + mane
        '<path d="M 48,46 C 42,32 54,24 68,26 L 80,22 L 72,33 L 82,36 L 71,44 L 78,56 L 62,56 L 52,64 L 44,54 Z" fill="#1a4385"/>'
        '<path d="M 60,26 L 52,10 M 67,25 L 68,11" stroke="#c89b2b" stroke-width="2.3" stroke-linecap="round"/>'
        '<path d="M 45,50 C 32,48 24,54 20,62 M 46,55 C 34,60 28,68 26,75" fill="none" stroke="#1a4385" stroke-width="1.5"/>'
        '<circle cx="57" cy="40" r="3.1" fill="#f7eed2"/>'
        '<circle cx="56" cy="40" r="1.5" fill="#18120c"/>'
        # Yellow belly scales accents
        '<path d="M 92,102 C 102,118 130,126 150,114" fill="none" stroke="#f0c850" stroke-width="2.4" stroke-dasharray="3 3"/>'
        '</g>'
    )
    pearl = (
        '<circle cx="24" cy="24" r="9.0" fill="#b82422" stroke="#1a120d" stroke-width="0.9"/>'
        '<path d="M 24,14 C 28,8 34,13 30,19 M 34,24 C 40,21 38,30 32,29 M 16,17 C 11,12 19,8 21,14" fill="none" stroke="#d95a26" stroke-width="1.8" stroke-linecap="round"/>'
    )
    return bg + waves + dragon + pearl


def flag_jap() -> str:
    return rect(0, 0, W, H, "#f5efe1") + '<circle cx="120" cy="80" r="44" fill="#b82428"/>'


def flag_brz() -> str:
    # Empire of Brazil (1822-1889): green field, gold diamond, blue globe w/ Order of Christ cross & Southern Cross stars, Imperial Crown, coffee/tobacco boughs
    bg = rect(0, 0, W, H, "#236c37")
    loz = '<polygon points="120,16 218,80 120,144 22,80" fill="#e6b832" stroke="#182a1a" stroke-width="0.8"/>'
    # Coffee & Tobacco branches flanking the shield
    boughs = wreath_svg(120, 88, 36.0, "#1c5e2d", "#2d753b", "#b82428")
    # Blue Celestial Shield with white/gold Cross of the Order of Christ & Southern Cross stars
    shield = (
        '<g transform="translate(120,86)">'
        '<path d="M -22,-25 L 22,-25 L 22,4 C 22,22 0,31 0,31 C 0,31 -22,22 -22,4 Z" fill="#1c7a42" stroke="url(#gold)" stroke-width="2.0"/>'
        '<circle cx="0" cy="1" r="19" fill="#183f82" stroke="url(#gold)" stroke-width="1.6"/>'
        # Armillary ring
        '<ellipse cx="0" cy="1" rx="18" ry="6" fill="none" stroke="url(#gold)" stroke-width="2.1" transform="rotate(-22)"/>'
        '<circle cx="0" cy="1" r="11" fill="none" stroke="url(#gold)" stroke-width="1.4"/>'
        # White Cross of the Order of Christ
        '<rect x="-2.2" y="-12" width="4.4" height="26" fill="#f3eee0"/>'
        '<rect x="-12" y="-1.5" width="24" height="4.4" fill="#f3eee0"/>'
        '<rect x="-1.1" y="-10.5" width="2.2" height="23" fill="#b82428"/>'
        '<rect x="-10.5" y="-0.4" width="21" height="2.2" fill="#b82428"/>'
        '</g>'
    )
    # Stars ringing globe
    ring_stars = "".join(
        star(120 + 20.5 * math.cos(a), 87 + 20.5 * math.sin(a), 2.5, "#f7f3e8")
        for a in [i * (2 * math.pi / 12) for i in range(12)]
    )
    return bg + loz + boughs + shield + ring_stars + crown_svg(120, 42, 1.05, "#236c37")


def flag_spa() -> str:
    # Spain 1:2:1 + Pillars of Hercules + Crown + Bourbon/Castile-Leon Coat of Arms
    bg = rect(0, 0, W, H, "#e4b22c") + rect(0, 0, W, 40, "#b52524") + rect(0, 120, W, 40, "#b52524")
    pillars = (
        '<g transform="translate(80,82)">'
        '<rect x="-32" y="-18" width="5.5" height="36" fill="#dad5c8" stroke="#221912" stroke-width="0.7"/>'
        '<rect x="26.5" y="-18" width="5.5" height="36" fill="#dad5c8" stroke="#221912" stroke-width="0.7"/>'
        '<path d="M -34,4 Q 0,16 34,4" fill="none" stroke="#b52524" stroke-width="2.4"/>'
        # Quartered oval/heater shield: Castile, Leon, Aragon, Navarre, Bourbon escutcheon
        '<path d="M -20,-22 L 20,-22 L 20,6 C 20,22 0,29 0,29 C 0,29 -20,22 -20,6 Z" fill="#f3eee0" stroke="#1e1710" stroke-width="1.1"/>'
        '<rect x="-19" y="-21" width="19" height="19" fill="#b52524"/>'  # Castile
        '<rect x="-13" y="-16" width="7" height="9" fill="url(#gold)"/>'
        '<rect x="0" y="-21" width="19" height="19" fill="#f3eee0"/>'  # Leon
        '<circle cx="9.5" cy="-11.5" r="4.8" fill="#8f2964"/>'
        '<path d="M -19,-2 L 0,-2 L 0,24 C -9,20 -19,12 -19,4 Z" fill="#e4b22c"/>'  # Aragon bars
        '<rect x="-15" y="-2" width="3" height="22" fill="#b52524"/>'
        '<rect x="-9" y="-2" width="3" height="24" fill="#b52524"/>'
        '<path d="M 0,-2 L 19,-2 L 19,4 C 19,12 9,20 0,24 Z" fill="#b52524"/>'  # Navarre
        '<ellipse cx="0" cy="-2" rx="6.5" ry="8" fill="#1e4b8c" stroke="url(#gold)" stroke-width="1.0"/>'  # Bourbon center
        '<circle cx="0" cy="-2" r="2.1" fill="#f0c850"/>'
        '</g>'
    )
    return bg + pillars + crown_svg(80, 48, 0.90, "#9e1f24")


def flag_por() -> str:
    bg = bi_v("#1d4a8c", "#f4eee1")
    shield = (
        '<g transform="translate(120,86)">'
        '<path d="M -22,-28 L 22,-28 L 22,5 C 22,25 0,34 0,34 C 0,34 -22,25 -22,5 Z" fill="#b82426" stroke="#1e1510" stroke-width="1.1"/>'
        '<path d="M -14,-20 L 14,-20 L 14,3 C 14,17 0,23 0,23 C 0,23 -14,17 -14,3 Z" fill="#f4eee1" stroke="#b89028" stroke-width="0.9"/>'
        # 5 blue Quinas
        '<rect x="-3" y="-6" width="6" height="8" fill="#1d4a8c"/><rect x="-3" y="-17" width="6" height="8" fill="#1d4a8c"/>'
        '<rect x="-3" y="5" width="6" height="8" fill="#1d4a8c"/><rect x="-11" y="-6" width="6" height="8" fill="#1d4a8c"/>'
        '<rect x="5" y="-6" width="6" height="8" fill="#1d4a8c"/>'
        # 7 gold castles on red border
        + "".join(rect(px - 2.2, py - 2.2, 4.4, 4.4, "url(#gold)") for px, py in [(-18, -23), (0, -25), (18, -23), (-18, -4), (18, -4), (-14, 16), (14, 16)])
        + '</g>'
    )
    return bg + shield + crown_svg(120, 42, 1.0, "#9e1f24")


def flag_mex() -> str:
    bg = tri_v("#1f683a", "#f4eee1", "#b52524")
    wreath = wreath_svg(120, 84, 29.0, "#246c3c", "#358046", "#c42e28")
    emblem = (
        '<g transform="translate(120,83)">'
        '<path d="M -16,13 Q 0,21 16,13 Z" fill="#2c7ab8"/>'
        '<path d="M -8,13 L 8,13 L 5,7 L -5,7 Z" fill="#825b3a"/>'
        '<ellipse cx="-4.5" cy="2" rx="4.2" ry="5.5" fill="#2c7a3e" stroke="#163c1e" stroke-width="0.6"/>'
        '<ellipse cx="4.5" cy="1.5" rx="4.2" ry="5.5" fill="#2c7a3e" stroke="#163c1e" stroke-width="0.6"/>'
        # Spread-wing golden eagle perched on cactus holding green serpent
        '<path d="M -4,-3 L -22,-18 L -18,-9 L -24,-9 L -15,-2 L -20,1 L -8,3 Z" fill="#6b4420" stroke="#1d140c" stroke-width="0.7"/>'
        '<path d="M 4,-3 L 22,-18 L 18,-9 L 24,-9 L 15,-2 L 20,1 L 8,3 Z" fill="#6b4420" stroke="#1d140c" stroke-width="0.7"/>'
        '<ellipse cx="0" cy="-3" rx="6.0" ry="9.5" fill="#7c5228" stroke="#1d140c" stroke-width="0.8"/>'
        '<circle cx="-1" cy="-14" r="4.2" fill="#855a2e" stroke="#1d140c" stroke-width="0.7"/>'
        '<path d="M 3,-15 L 8,-13 L 4,-11 Z" fill="#d9a82e"/>'
        '<path d="M 6,-13 C 14,-15 16,-7 10,-2 C 5,2 12,8 17,4" fill="none" stroke="#246c38" stroke-width="2.1" stroke-linecap="round"/>'
        '<circle cx="0" cy="-15" r="0.9" fill="#f4eee1"/>'
        '</g>'
    )
    return bg + wreath + emblem


def flag_tur() -> str:
    bg = rect(0, 0, W, H, "#b82124")
    cres = '<circle cx="88" cy="80" r="36" fill="#f5efe2"/><circle cx="98" cy="80" r="29" fill="#b82124"/>'
    st = star(142, 80, 21.0, "#f5efe2", 8, 8.8, 0.0)
    return bg + cres + st


def flag_egy() -> str:
    # 1836 Ottoman Eyalet of Egypt: Crimson silk with crisp White Crescent enclosing 3 vertical/clustered white stars
    bg = rect(0, 0, W, H, "#a61e26")
    cres = '<circle cx="92" cy="80" r="38" fill="#f5efe2"/><circle cx="104" cy="80" r="31" fill="#a61e26"/>'
    stars = star(136, 56, 8.5, "#f5efe2") + star(150, 80, 9.0, "#f5efe2") + star(136, 104, 8.5, "#f5efe2")
    return bg + cres + stars


def flag_per() -> str:
    # Qajar Persia 1836: Emerald-green border + Pure white field + Radiant Sun behind Sword-bearing Crowned Lion
    bg = rect(0, 0, W, H, "#1e6e38") + rect(14, 14, W - 28, H - 28, "#f5efe2")
    rays = []
    for i in range(13):
        ang = math.radians(-165 + i * 13.75)
        x2, y2 = 122 + math.cos(ang) * 44, 72 + math.sin(ang) * 44
        rays.append(f'<line x1="122" y1="72" x2="{x2:.1f}" y2="{y2:.1f}" stroke="#e2a628" stroke-width="2.3"/>')
    sun = '<circle cx="122" cy="70" r="22" fill="#f2ca46" stroke="#b87a14" stroke-width="1.2"/>'
    # Golden Qajar Lion passant left holding curved steel Shamshir sword
    lion = (
        '<g transform="translate(122,92)" stroke="#2d1e0a" stroke-width="0.9">'
        '<path d="M 4,-8 C 20,-24 22,-36 10,-46 C 18,-36 16,-24 0,-8 Z" fill="#d8dde4" stroke="#2a303a" stroke-width="0.7"/>'  # Curved blade
        '<path d="M 4,-14 C 16,-14 26,-6 24,8 L 28,24 L 22,24 L 18,11 L 4,11 L 6,24 L 0,24 L -3,10 L -14,10 L -16,24 L -22,24 L -21,6 L -28,-4 C -28,-14 -16,-18 -4,-14 Z" fill="url(#gold)"/>'
        '<path d="M 22,0 C 32,-12 34,-26 24,-34" fill="none" stroke="#b87e16" stroke-width="2.8" stroke-linecap="round"/>'  # Curled tail
        '<circle cx="-22" cy="-12" r="9.5" fill="#b87a1a"/>'  # Mane
        '<path d="M -29,-16 L -34,-12 L -29,-8 L -22,-8 C -17,-8 -16,-16 -22,-18 Z" fill="url(#gold)"/>'  # Profile muzzle
        '<circle cx="-25" cy="-13" r="1.1" fill="#2d1e0a"/>'
        '<path d="M -26,-21 L -22,-27 L -18,-21 Z" fill="url(#gold)"/>'  # Crown
        '</g>'
    )
    return bg + "".join(rays) + sun + lion


def flag_pap() -> str:
    # Papal States 1808-1870: Yellow & White vertical split + Crossed Gold/Silver Keys & Triple Tiara
    bg = bi_v("#e5b92a", "#f6f2e6")
    emblem = (
        '<g transform="translate(180,82)">'
        # Crossed keys (gold & silver)
        '<g transform="rotate(38)"><rect x="-2.2" y="-32" width="4.4" height="58" fill="url(#gold)" stroke="#2a2010" stroke-width="0.8"/><circle cx="0" cy="26" r="7.5" fill="none" stroke="url(#gold)" stroke-width="3.2"/><rect x="2" y="-30" width="7" height="8" fill="url(#gold)" stroke="#2a2010" stroke-width="0.7"/></g>'
        '<g transform="rotate(-38)"><rect x="-2.2" y="-32" width="4.4" height="58" fill="url(#silver)" stroke="#2a2010" stroke-width="0.8"/><circle cx="0" cy="26" r="7.5" fill="none" stroke="url(#silver)" stroke-width="3.2"/><rect x="-9" y="-30" width="7" height="8" fill="url(#silver)" stroke="#2a2010" stroke-width="0.7"/></g>'
        # Red cord tying keys
        '<path d="M -12,18 Q 0,8 12,18" fill="none" stroke="#b52524" stroke-width="2.6"/>'
        # Papal Triple Tiara
        '<path d="M -11,-10 C -13,-28 -7,-40 0,-42 C 7,-40 13,-28 11,-10 Z" fill="#f7f4ec" stroke="#2a2010" stroke-width="0.9"/>'
        '<rect x="-12" y="-14" width="24" height="4.5" fill="url(#gold)" stroke="#2a2010" stroke-width="0.7"/>'
        '<rect x="-11" y="-23" width="22" height="4" fill="url(#gold)" stroke="#2a2010" stroke-width="0.7"/>'
        '<rect x="-9.5" y="-32" width="19" height="3.8" fill="url(#gold)" stroke="#2a2010" stroke-width="0.7"/>'
        '<line x1="0" y1="-42" x2="0" y2="-50" stroke="url(#gold)" stroke-width="2.0"/><line x1="-3.5" y1="-47" x2="3.5" y2="-47" stroke="url(#gold)" stroke-width="1.8"/>'
        '</g>'
    )
    return bg + emblem


def flag_sic() -> str:
    # Kingdom of the Two Sicilies: White field + Royal multi-quarter Bourbon/Farnese/Medici shield + Golden Fleece + Crown
    bg = rect(0, 0, W, H, "#f5f1e6")
    fleece = '<circle cx="102" cy="84" r="39" fill="none" stroke="url(#gold)" stroke-width="3.6" stroke-dasharray="4 3"/>'
    shield = (
        '<g transform="translate(102,86)">'
        '<path d="M -25,-30 L 25,-30 L 25,6 C 25,28 0,38 0,38 C 0,38 -25,28 -25,6 Z" fill="#f7f3e8" stroke="#1c1610" stroke-width="1.2"/>'
        # Quarters
        '<rect x="-24" y="-29" width="24" height="26" fill="#e5b82c"/>'  # Farnese gold
        '<rect x="0" y="-29" width="24" height="26" fill="#b52524"/>'   # Austria red/white/red
        '<rect x="0" y="-19" width="24" height="7" fill="#f5f1e6"/>'
        '<path d="M -24,-3 L 0,-3 L 0,34 C -12,28 -24,18 -24,6 Z" fill="#1c4a8c"/>'  # Burgundy/France
        '<path d="M 0,-3 L 24,-3 L 24,6 C 24,18 12,28 0,34 Z" fill="#b52524"/>'  # Two Sicilies/Aragon
        '<rect x="6" y="-3" width="4" height="28" fill="#e5b82c"/>'
        '<rect x="14" y="-3" width="4" height="22" fill="#e5b82c"/>'
        # Central Blue Bourbon Anjou escutcheon with 3 fleurs-de-lis
        '<ellipse cx="0" cy="-1" rx="8.5" ry="11" fill="#183f82" stroke="#b52524" stroke-width="1.6"/>'
        '<circle cx="-3" cy="-4" r="1.8" fill="url(#gold)"/><circle cx="3" cy="-4" r="1.8" fill="url(#gold)"/><circle cx="0" cy="3" r="1.8" fill="url(#gold)"/>'
        '</g>'
    )
    return bg + fleece + shield + crown_svg(102, 42, 0.96, "#9e1f24")


def flag_sar() -> str:
    # Sardinia-Piedmont: Royal Savoy Blue field + Red canton + White Savoy Cross + Royal Crown
    bg = rect(0, 0, W, H, "#1b4488")
    canton = rect(14, 14, 84, 58, "#b82426", stroke="#f5efe2", stroke_width="2.5")
    cross = rect(14, 37, 84, 12, "#f5efe2") + rect(50, 14, 12, 58, "#f5efe2")
    return bg + canton + cross + crown_svg(56, 20, 0.56, "#9e1f24")


def flag_bav() -> str:
    # Bavaria: Crisp 45-degree blue and white diamond lozenges (Rautenflagge) + small subtle crowned shield
    bg = rect(0, 0, W, H, "#f4f1ea")
    tiles = []
    dw, dh = 40.0, 26.0
    for row in range(-2, 9):
        for col in range(-2, 9):
            if (row + col) % 2 == 0:
                cx = col * dw + (dh * 0.5 if row % 2 else 0.0)
                cy = row * dh
                pts = f"{cx:.1f},{cy-dh*0.5:.1f} {cx+dw*0.5:.1f},{cy:.1f} {cx:.1f},{cy+dh*0.5:.1f} {cx-dw*0.5:.1f},{cy:.1f}"
                tiles.append(f'<polygon points="{pts}" fill="#3289c8"/>')
    return bg + "".join(tiles)


def flag_han() -> str:
    # Kingdom of Hanover: Gold-over-White + Red Shield w/ White Saxon Steed & Crown
    bg = bi_h("#e5b92a", "#f5f1e6")
    shield = (
        '<g transform="translate(120,86)">'
        '<path d="M -21,-22 L 21,-22 L 21,5 C 21,22 0,30 0,30 C 0,30 -21,22 -21,5 Z" fill="#b82426" stroke="url(#gold)" stroke-width="2.0"/>'
        # White jumping Saxon horse silhouette
        '<path d="M -12,12 C -8,6 -4,0 2,-2 L 8,-10 L 14,-8 L 11,-2 L 15,2 L 8,14 L 5,14 L 7,4 L -2,6 L -8,15 Z" fill="#f5f1e6"/>'
        '</g>'
    )
    return bg + shield + crown_svg(120, 46, 0.85, "#9e1f24")


def flag_kor() -> str:
    # Joseon Royal Standard (Eo-gi): Crimson center + Gold/Dark-Blue outer frame + Gold Bagua trigrams + Taegeuk Swirl
    bg = rect(0, 0, W, H, "#dfa82e") + rect(10, 10, W - 20, H - 20, "#a82022", stroke="#182a4e", stroke_width="2.0")
    taegeuk = (
        '<g transform="translate(120,80)">'
        '<circle r="32" fill="#b82428"/>'
        '<path d="M 0,32 A 32,32 0 0,1 0,-32 A 16,16 0 0,1 0,0 A 16,16 0 0,0 0,32 Z" fill="#1e498c"/>'
        '<circle r="32" fill="none" stroke="#e6b832" stroke-width="1.6"/>'
        '<circle r="33" fill="none" stroke="#18120c" stroke-width="0.9"/>'
        '</g>'
    )
    # 4 corner Golden Bagua trigrams
    tris = []
    corners = [(48, 36, -32, (1, 1, 1)), (192, 36, 32, (1, 0, 1)), (48, 124, 32, (0, 1, 0)), (192, 124, -32, (0, 0, 0))]
    for x, y, rot, bars in corners:
        part = [f'<g transform="translate({x},{y}) rotate({rot})">']
        for bi_idx, solid in enumerate(bars):
            yy = (bi_idx - 1) * 7.5
            if solid:
                part.append(f'<rect x="-15" y="{yy-2:.1f}" width="30" height="4" fill="#f3cd56"/>')
            else:
                part.append(f'<rect x="-15" y="{yy-2:.1f}" width="13" height="4" fill="#f3cd56"/><rect x="2" y="{yy-2:.1f}" width="13" height="4" fill="#f3cd56"/>')
        part.append("</g>")
        tris.append("".join(part))
    return bg + taegeuk + "".join(tris)


def flag_sia() -> str:
    # Siam (1836–1893): Crimson field + Caparisoned White Elephant on Dais
    bg = rect(0, 0, W, H, "#a92026")
    dais = rect(58, 124, 124, 8, "url(#gold)", stroke="#281a0e", stroke_width="0.8")
    elephant = (
        '<g transform="translate(118,84)" stroke="#231c15" stroke-width="0.9">'
        '<path d="M -38,6 C -42,-16 -24,-30 10,-30 C 34,-30 46,-18 46,2 C 46,16 38,24 38,38 L 28,38 L 28,16 L 12,16 L 12,38 L 2,38 L 2,14 '
        'L -14,14 L -14,38 L -24,38 L -24,14 C -36,16 -46,22 -48,34 C -54,32 -52,18 -40,8 Z" fill="#f5efe2"/>'
        # Royal saddle rug & crown caparison
        '<path d="M -18,-30 L 22,-30 L 22,-4 L -18,-4 Z" fill="#b82428" stroke="url(#gold)" stroke-width="2.0"/>'
        '<path d="M -36,-20 L -29,-34 L -22,-20 Z" fill="url(#gold)"/>'  # Crown
        '<path d="M -42,-2 C -46,8 -56,10 -58,4" fill="none" stroke="#f5efe2" stroke-width="3.2" stroke-linecap="round"/>'  # Tusk
        '</g>'
    )
    return bg + dais + elephant


def flag_bur() -> str:
    # Konbaung Burma: Ivory White field + Green/Gold Circle Medallion + Dancing Peacock
    bg = rect(0, 0, W, H, "#f5efe1")
    disc = '<circle cx="120" cy="80" r="46" fill="#2d7a47" opacity="0.16" stroke="#c89b2b" stroke-width="1.6"/>'
    # Peacock fan tail + blue-green body
    feathers = "".join(
        f'<line x1="120" y1="92" x2="{120 + math.cos(math.radians(a))*46:.1f}" y2="{92 + math.sin(math.radians(a))*46:.1f}" stroke="#277542" stroke-width="2.2"/>'
        f'<circle cx="{120 + math.cos(math.radians(a))*47:.1f}" cy="{92 + math.sin(math.radians(a))*47:.1f}" r="3.4" fill="#c89e2e"/>'
        f'<circle cx="{120 + math.cos(math.radians(a))*47:.1f}" cy="{92 + math.sin(math.radians(a))*47:.1f}" r="1.6" fill="#1e498c"/>'
        for a in range(-168, -10, 14)
    )
    body = '<path d="M 112,114 C 110,96 116,80 120,66 C 122,56 128,54 130,60 L 125,65 C 126,82 132,96 128,114 Z" fill="#1d5b9c" stroke="#102232" stroke-width="0.9"/>'
    return bg + disc + feathers + body


def flag_tib() -> str:
    # Tibet: Gold border, alternating Crimson & Blue sun rays over white snow mountain peak & emerald/gold lions
    bg = rect(0, 0, W, H, "#1d4285")
    rays = []
    for i in range(12):
        ang1 = math.radians(-180 + i * 15)
        ang2 = math.radians(-180 + (i + 1) * 15)
        if i % 2 == 0:
            p1 = f"{120 + math.cos(ang1)*220:.1f},{108 + math.sin(ang1)*220:.1f}"
            p2 = f"{120 + math.cos(ang2)*220:.1f},{108 + math.sin(ang2)*220:.1f}"
            rays.append(f'<polygon points="120,108 {p1} {p2}" fill="#b82428"/>')
    sun = '<circle cx="120" cy="108" r="26" fill="#e6b932"/>'
    mtn = '<polygon points="10,160 120,76 230,160" fill="#f5f1e6" stroke="#1d3562" stroke-width="1.4"/>'
    lions = (
        '<circle cx="96" cy="128" r="10" fill="#2c7542" stroke="#f5f1e6" stroke-width="1.2"/>'
        '<circle cx="144" cy="128" r="10" fill="#2c7542" stroke="#f5f1e6" stroke-width="1.2"/>'
        '<circle cx="120" cy="116" r="6" fill="#e6b932" stroke="#b82428" stroke-width="1.5"/>'
    )
    border = '<path d="M 0,0 L 240,0 L 240,160 L 0,160 Z M 8,8 L 8,152 L 232,152 L 232,8 Z" fill="#e6b932" fill-rule="evenodd"/>'
    return bg + "".join(rays) + sun + mtn + lions + border


def flag_bhu() -> str:
    # Bhutan: Gold top-left, Burnt-Orange bottom-right, White Thunder Dragon across diagonal
    bg = f'<polygon points="0,0 {W},0 0,{H}" fill="#e6b528"/><polygon points="{W},0 {W},{H} 0,{H}" fill="#cf5724"/>'
    dragon = (
        '<path d="M 48,118 C 68,116 86,92 104,96 C 122,100 132,70 150,74 C 166,78 178,52 192,42 '
        'C 180,38 172,48 164,58 C 148,54 134,82 114,78 C 96,74 84,102 64,104 Z" fill="#f5efe2" stroke="#1f1a14" stroke-width="1.2"/>'
        '<circle cx="70" cy="112" r="5" fill="#f5efe2" stroke="#1f1a14" stroke-width="0.9"/>'
        '<circle cx="128" cy="84" r="5" fill="#f5efe2" stroke="#1f1a14" stroke-width="0.9"/>'
    )
    return bg + dragon


def flag_nep() -> str:
    # Nepal double-pennant banner on rich slate-parchment ground
    bg = rect(0, 0, W, H, "#162436")
    outer = '<polygon points="48,12 186,78 106,78 194,148 48,148" fill="#1b3c7c"/>'
    inner = '<polygon points="56,22 164,73 92,73 176,140 56,140" fill="#b52329"/>'
    moon = '<circle cx="88" cy="58" r="11" fill="#f5efe2"/><circle cx="88" cy="54" r="9.5" fill="#b52329"/>'
    sun = star(88, 114, 15.0, "#f5efe2", 12, 8.2)
    return bg + outer + inner + moon + sun


def flag_pan() -> str:
    # Sikh Empire: Saffron silk with dark navy border + Circular Chakkar + Crossed Sabres + Center emblem
    bg = rect(0, 0, W, H, "#e59c24") + rect(8, 8, W - 16, H - 16, "none", stroke="#182032", stroke_width="4")
    ring = '<circle cx="120" cy="80" r="34" fill="none" stroke="#182032" stroke-width="5.5"/><circle cx="120" cy="80" r="24" fill="none" stroke="#182032" stroke-width="2.0"/>'
    swords = (
        '<line x1="88" y1="112" x2="152" y2="48" stroke="#182032" stroke-width="3.6" stroke-linecap="round"/>'
        '<line x1="152" y1="112" x2="88" y2="48" stroke="#182032" stroke-width="3.6" stroke-linecap="round"/>'
        '<rect x="117" y="42" width="6" height="76" fill="#182032"/>'
    )
    return bg + swords + ring


def flag_dai() -> str:
    # Dai Nam Imperial Long Tinh banner: Imperial Yellow + Blue border tassels + Red Crimson Sun Disc
    return rect(0, 0, W, H, "#dfb22b") + rect(10, 10, W - 20, H - 20, "none", stroke="#1d5694", stroke_width="6") + '<circle cx="120" cy="80" r="40" fill="#ba2426"/>'


def flag_arg() -> str:
    bg = tri_h("#6caad9", "#f4f1ea", "#6caad9")
    return bg + sun_of_may(120, 80, 21.0)


def flag_uru() -> str:
    sh = H / 9.0
    stripes = "".join(rect(0, i * sh, W, sh + 0.5, "#f4f1ea" if i % 2 == 0 else "#1c4ea0") for i in range(9))
    canton = rect(0, 0, W * 0.40, sh * 5.0, "#f4f1ea")
    return stripes + canton + sun_of_may(W * 0.20, sh * 2.5, 21.0)


def sun_of_may(cx: float, cy: float, r: float) -> str:
    rays = []
    for i in range(16):
        ang = math.radians(i * 22.5)
        x2, y2 = cx + math.cos(ang) * r, cy + math.sin(ang) * r
        rays.append(f'<line x1="{cx:.1f}" y1="{cy:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" stroke="#d99f22" stroke-width="{2.2 if i%2==0 else 1.4}"/>')
    return (
        "".join(rays)
        + f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{r*0.56:.1f}" fill="#f0c23a" stroke="#9e6d14" stroke-width="0.9"/>'
        + f'<circle cx="{cx-3.1:.1f}" cy="{cy-2.2:.1f}" r="1.0" fill="#704a10"/><circle cx="{cx+3.1:.1f}" cy="{cy-2.2:.1f}" r="1.0" fill="#704a10"/>'
        + f'<path d="M {cx-3.2:.1f},{cy+2.6:.1f} Q {cx:.1f},{cy+4.5:.1f} {cx+3.2:.1f},{cy+2.6:.1f}" fill="none" stroke="#704a10" stroke-width="0.9" stroke-linecap="round"/>'
    )


def flag_bic() -> str:
    # British Raj / East India Company Red Ensign + Golden 5-Pointed Radiant Star of India
    bg = rect(0, 0, W, H, "#b22226") + union_jack(0, 0, 114, 84, "bic_uj")
    star_in = (
        '<g transform="translate(178,94)">'
        + "".join(f'<line x1="0" y1="0" x2="{math.cos(math.radians(a))*34:.1f}" y2="{math.sin(math.radians(a))*34:.1f}" stroke="url(#gold)" stroke-width="2.0"/>' for a in range(0, 360, 15))
        + '<circle r="21" fill="#1e5294" stroke="url(#gold)" stroke-width="2.2"/>'
        + star(0, 0, 14.0, "#f6f2e8", 5, 5.5)
        + crown_svg(0, -32, 0.50, "#9e1f24")
        + '</g>'
    )
    return bg + star_in


def ensign_colonial(bg_col: str, uid: str, badge_svg: str) -> str:
    return rect(0, 0, W, H, bg_col) + union_jack(0, 0, 114, 84, uid) + badge_svg


def flag_ont() -> str:
    badge = (
        '<g transform="translate(178,92)">'
        '<path d="M -20,-24 L 20,-24 L 20,4 C 20,21 0,29 0,29 C 0,29 -20,21 -20,4 Z" fill="#1d6836" stroke="url(#gold)" stroke-width="1.8"/>'
        '<rect x="-19" y="-23" width="38" height="14" fill="#f4efe1"/>'
        '<rect x="-19" y="-18" width="38" height="4" fill="#b82426"/><rect x="-2" y="-23" width="4" height="14" fill="#b82426"/>'
        '<circle cx="-7" cy="4" r="4.5" fill="#e6b832"/><circle cx="7" cy="4" r="4.5" fill="#e6b832"/><circle cx="0" cy="14" r="4.5" fill="#e6b832"/>'
        + crown_svg(0, -30, 0.45) + '</g>'
    )
    return ensign_colonial("#a92026", "ont_uj", badge)


def flag_que() -> str:
    badge = (
        '<g transform="translate(178,92)">'
        '<path d="M -20,-24 L 20,-24 L 20,4 C 20,21 0,29 0,29 C 0,29 -20,21 -20,4 Z" fill="#f4efe1" stroke="url(#gold)" stroke-width="1.8"/>'
        '<rect x="-19" y="-23" width="38" height="12" fill="#1d4c8c"/>'
        '<circle cx="-8" cy="-17" r="3" fill="#f2c84a"/><circle cx="8" cy="-17" r="3" fill="#f2c84a"/>'
        '<rect x="-19" y="-11" width="38" height="12" fill="#b82426"/><rect x="-12" y="-7" width="24" height="4" fill="url(#gold)"/>'
        '<circle cx="0" cy="12" r="5.5" fill="#236c37"/>'
        + crown_svg(0, -30, 0.45) + '</g>'
    )
    return ensign_colonial("#15356a", "que_uj", badge)


def flag_hbc() -> str:
    # Hudson's Bay Company Red Ensign with vector 'H · B · C' cipher
    badge = (
        '<g transform="translate(178,96)">'
        '<path d="M -26,-11 L -26,11 M -16,-11 L -16,11 M -26,0 L -16,0" fill="none" stroke="#f5efe2" stroke-width="2.6" stroke-linecap="round"/>'
        '<circle cx="-9" cy="0" r="1.6" fill="#f5efe2"/>'
        '<path d="M -2,-11 L -2,11 M -2,-11 L 5,-11 C 9,-11 9,-1 4,-1 L -2,-1 L 5,-1 C 10,-1 10,11 4,11 L -2,11" fill="none" stroke="#f5efe2" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>'
        '<circle cx="14" cy="0" r="1.6" fill="#f5efe2"/>'
        '<path d="M 28,-8 C 23,-13 18,-9 18,0 C 18,9 23,13 28,8" fill="none" stroke="#f5efe2" stroke-width="2.6" stroke-linecap="round"/>'
        '</g>'
    )
    return ensign_colonial("#a92026", "hbc_uj", badge)


def flag_saf() -> str:
    badge = (
        '<g transform="translate(178,92)">'
        '<circle r="24" fill="#f4efe1" stroke="url(#gold)" stroke-width="1.8"/>'
        '<path d="M -13,-16 L 13,-16 L 13,3 C 13,15 0,20 0,20 C 0,20 -13,15 -13,3 Z" fill="#b82426" stroke="#1c1610" stroke-width="0.9"/>'
        '<rect x="-12" y="-15" width="24" height="8" fill="#1d4a8c"/><circle cx="0" cy="-11" r="2.8" fill="url(#gold)"/>'
        '<circle cx="-5" cy="4" r="2.6" fill="url(#gold)"/><circle cx="5" cy="4" r="2.6" fill="url(#gold)"/>'
        '</g>'
    )
    return ensign_colonial("#15356a", "saf_uj", badge)


def flag_nsw() -> str:
    badge = (
        '<g transform="translate(178,92)">'
        '<circle r="24" fill="#f4efe1" stroke="url(#gold)" stroke-width="1.8"/>'
        '<rect x="-22" y="-4" width="44" height="8" fill="#b82426"/><rect x="-4" y="-22" width="8" height="44" fill="#b82426"/>'
        + star(0, -13, 4.2, "#f0c23a", 8, 2.0) + star(0, 13, 4.2, "#f0c23a", 8, 2.0)
        + star(-13, 0, 4.2, "#f0c23a", 8, 2.0) + star(13, 0, 4.2, "#f0c23a", 8, 2.0)
        + '</g>'
    )
    return ensign_colonial("#15356a", "nsw_uj", badge)


def flag_ion() -> str:
    badge = (
        '<rect x="6" y="6" width="228" height="148" fill="none" stroke="#b82426" stroke-width="8"/>'
        '<g transform="translate(178,94)">'
        '<circle r="26" fill="#b82426" stroke="url(#gold)" stroke-width="2.0"/>'
        '<ellipse cx="0" cy="2" rx="14" ry="8" fill="url(#gold)"/>'
        '<path d="M -12,-2 C -8,-18 10,-20 14,-8 L 4,-4 Z" fill="url(#gold)"/>'
        '<rect x="-12" y="8" width="12" height="7" fill="#f5efe2"/>'
        '</g>'
    )
    return rect(0, 0, W, H, "#15356a") + union_jack(8, 8, 110, 80, "ion_uj") + badge


def flag_wal() -> str:
    bg = rect(0, 0, W, H, "#e6b932")
    eagle = eagle_svg(W * 0.5, H * 0.54, 1.15, "#1d1a16", "#1d1a16", "#d49824", False)
    cross = '<rect x="131" y="29" width="2.4" height="14" fill="url(#gold)"/><rect x="126" y="33" width="12" height="2.4" fill="url(#gold)"/>'
    return bg + eagle + crown_svg(120, 32, 0.72) + cross


def flag_mol() -> str:
    bg = rect(0, 0, W, H, "#1e4b8c") + rect(0, 0, 74, 52, "#b82426")
    # Crowned Aurochs bull head + flanking star, sun, crescent
    aurochs = (
        '<g transform="translate(120,88)">'
        '<path d="M -18,-18 L -11,-8 L 11,-8 L 18,-18 C 14,-2 10,16 0,24 C -10,16 -14,-2 -18,-18 Z" fill="#82562a" stroke="#22170e" stroke-width="1.0"/>'
        '<path d="M -18,-18 C -22,-26 -14,-30 -10,-20 M 18,-18 C 22,-26 14,-30 10,-20" fill="none" stroke="#f5efe2" stroke-width="2.8" stroke-linecap="round"/>'
        '<circle cx="-6" cy="-2" r="2.2" fill="#f5efe2"/><circle cx="6" cy="-2" r="2.2" fill="#f5efe2"/>'
        '</g>'
    )
    acc = star(120, 48, 8.0, "url(#gold)", 8, 3.8) + '<circle cx="84" cy="72" r="8" fill="#e6b932"/><circle cx="156" cy="72" r="8" fill="#f5efe2"/><circle cx="152" cy="72" r="6" fill="#1e4b8c"/>'
    return bg + aurochs + acc + crown_svg(120, 26, 0.74)


def flag_ser() -> str:
    bg = tri_h("#b82426", "#1c4892", "#f5efe2")
    eagle = eagle_svg(W * 0.5, H * 0.54, 0.85, "#f5efe2", "#f5efe2", "#e6b932", True)
    shield = '<path d="M 111,76 L 129,76 L 129,92 C 129,102 120,106 120,106 C 120,106 111,102 111,92 Z" fill="#b82426" stroke="#f5efe2" stroke-width="1.2"/><rect x="118" y="77" width="4" height="27" fill="#f5efe2"/><rect x="112" y="88" width="16" height="4" fill="#f5efe2"/>'
    return bg + eagle + shield + crown_svg(120, 38, 0.74)


def flag_gre() -> str:
    sh = H / 9.0
    stripes = "".join(rect(0, i * sh, W, sh + 0.5, "#1f5ca8" if i % 2 == 0 else "#f5efe2") for i in range(9))
    canton = rect(0, 0, sh * 5.0 * 1.15, sh * 5.0, "#1f5ca8")
    cw = sh * 5.0
    cx = cw * 1.15 * 0.5
    cross = rect(0, cw * 0.39, cw * 1.15, cw * 0.22, "#f5efe2") + rect(cx - cw * 0.11, 0, cw * 0.22, cw, "#f5efe2")
    return stripes + canton + cross + crown_svg(cx, cw * 0.5, 0.65, "#1f5ca8")


def flag_burgundy_cross() -> str:
    # Spanish colonial Burgundy saltire (Cuba / Philippines 1836)
    bg = rect(0, 0, W, H, "#f4efe1")
    lines = (
        f'<line x1="0" y1="0" x2="{W}" y2="{H}" stroke="#b22226" stroke-width="18"/>'
        f'<line x1="0" y1="{H}" x2="{W}" y2="0" stroke="#b22226" stroke-width="18"/>'
    )
    knots = []
    for t in (0.18, 0.34, 0.66, 0.82):
        for sx, sy in ((W * t, H * t), (W * t, H * (1 - t))):
            knots.append(f'<circle cx="{sx:.1f}" cy="{sy:.1f}" r="9.5" fill="#b22226"/>')
    return bg + lines + "".join(knots) + crown_svg(120, 80, 1.0, "#9e1f24")


def flag_tun() -> str:
    # Tunis Beylik flag (Blue-Red-Green-Red-Blue bands with Crescent & Stars)
    h5 = H / 5.0
    bg = rect(0, 0, W, h5 + 0.5, "#1c4a8c") + rect(0, h5, W, h5 * 3 + 0.5, "#b82426") + rect(0, h5 * 4, W, h5, "#236c37")
    cres = '<circle cx="114" cy="80" r="24" fill="#f5efe2"/><circle cx="122" cy="80" r="19" fill="#b82426"/>'
    return bg + cres + star(136, 80, 10.0, "#f5efe2", 6, 4.5)


def flag_mor() -> str:
    # Alaouite Morocco Crimson with Gold Seal / Star
    bg = rect(0, 0, W, H, "#b22226")
    # Green/Gold interlaced Seal
    pts = star_pts(120, 80, 5, 36.0, 14.0)
    seal = f'<polygon points="{pts}" fill="none" stroke="url(#gold)" stroke-width="5.2"/><polygon points="{pts}" fill="none" stroke="#226c38" stroke-width="2.4"/>'
    return bg + seal


def flag_oma() -> str:
    bg = rect(0, 0, W, H, "#a61e26")
    # Subtle Omani Khanjar & crossed swords seal at center
    swords = (
        '<line x1="92" y1="108" x2="148" y2="52" stroke="#f5efe2" stroke-width="3.2" stroke-linecap="round"/>'
        '<line x1="148" y1="108" x2="92" y2="52" stroke="#f5efe2" stroke-width="3.2" stroke-linecap="round"/>'
        '<path d="M 115,52 L 125,52 L 123,78 Q 123,98 138,104 Q 117,102 117,76 Z" fill="#f5efe2" stroke="#221912" stroke-width="0.9"/>'
    )
    return bg + swords


def flag_hyd() -> str:
    bg = rect(0, 0, W, H, "#e5b82c") + rect(0, 0, W, 24, "#246c38") + rect(0, H - 24, W, 24, "#246c38")
    cres = '<circle cx="120" cy="82" r="32" fill="#f5efe2" stroke="#182616" stroke-width="0.8"/><circle cx="128" cy="78" r="24" fill="#e5b82c"/>'
    return bg + cres + crown_svg(120, 38, 0.72, "#246c38")


def flag_bhw() -> str:
    bg = rect(0, 0, W, H, "#236c37") + rect(14, 14, W - 28, H - 28, "none", stroke="#e5b82c", stroke_width="3")
    return bg + '<circle cx="120" cy="80" r="28" fill="#f5efe2"/><circle cx="127" cy="80" r="22" fill="#236c37"/>' + star(136, 80, 10.0, "#f5efe2")


def flag_andean(bg_svg: str, emblem_kind: str) -> str:
    oval = '<ellipse cx="120" cy="80" rx="22" ry="26" fill="#f5efe2" stroke="url(#gold)" stroke-width="2.4"/>'
    if emblem_kind == "clm":
        em = oval + rect(102, 62, 36, 12, "#1c4a8c") + rect(102, 74, 36, 12, "#b82426") + rect(102, 86, 36, 12, "#e5b82c")
    elif emblem_kind == "vnz":
        em = oval + rect(104, 62, 16, 16, "#b82426") + rect(120, 62, 16, 16, "#e5b82c") + rect(104, 78, 32, 20, "#1c4a8c")
    elif emblem_kind == "ecu":
        em = oval + '<polygon points="104,96 120,66 136,96" fill="#3a7c58"/>' + '<circle cx="120" cy="64" r="6" fill="#e5b82c"/>'
    elif emblem_kind == "bol":
        em = oval + '<polygon points="104,96 120,66 136,96" fill="#9a5d2e"/>' + '<circle cx="120" cy="63" r="5" fill="#e5b82c"/>'
    elif emblem_kind == "npu":
        em = wreath_svg(120, 82, 27.0) + '<path d="M 103,60 L 137,60 L 137,82 C 137,96 120,104 120,104 C 120,104 103,96 103,82 Z" fill="#f5efe2" stroke="url(#gold)" stroke-width="1.8"/><rect x="104" y="61" width="16" height="16" fill="#5da8d9"/><rect x="120" y="61" width="16" height="16" fill="#f5efe2"/><rect x="104" y="77" width="32" height="20" fill="#b82426"/>'
    elif emblem_kind == "spu":
        em = sun_of_may(84, 54, 15.0) + star(142, 46, 8.0, "#f5efe2") + star(164, 46, 8.0, "#f5efe2") + star(153, 62, 8.0, "#f5efe2") + star(153, 30, 8.0, "#f5efe2")
    elif emblem_kind == "uca":
        em = '<polygon points="94,98 120,54 146,98" fill="#5da8d9" stroke="url(#gold)" stroke-width="2.0"/><polygon points="104,94 120,76 136,94" fill="#2b6e39"/><circle cx="120" cy="69" r="5" fill="#b82426"/>'
    elif emblem_kind == "prg":
        em = wreath_svg(120, 80, 22.0) + '<circle cx="120" cy="80" r="14" fill="#f5efe2" stroke="#1c4a8c" stroke-width="1.8"/>' + star(120, 80, 8.5, "#e5b82c")
    else:
        em = oval
    return bg_svg + em


FLAGS: dict[str, str] = {
    "GBR": flag_gbr(),
    "USA": flag_usa(),
    "FRA": flag_fra(),
    "PRU": flag_pru(),
    "AUS": flag_aus(),
    "RUS": flag_rus(),
    "CHI": flag_chi(),
    "JAP": flag_jap(),
    "BRZ": flag_brz(),
    "SPA": flag_spa(),
    "SPC": flag_burgundy_cross(),
    "POR": flag_por(),
    "MEX": flag_mex(),
    "TUR": flag_tur(),
    "EGY": flag_egy(),
    "PER": flag_per(),
    "PAP": flag_pap(),
    "SIC": flag_sic(),
    "SAR": flag_sar(),
    "ITA": tri_v("#246c3a", "#f4eee1", "#b82426") + '<path d="M 105,62 L 135,62 L 135,84 C 135,98 120,105 120,105 C 120,105 105,98 105,84 Z" fill="#b82426" stroke="#1e498c" stroke-width="3"/><rect x="116" y="64" width="8" height="36" fill="#f4eee1"/><rect x="107" y="77" width="26" height="8" fill="#f4eee1"/>' + crown_svg(120, 50, 0.72),
    "NET": tri_h("#ad2828", "#f4eee1", "#1e498c"),
    "DEI": tri_h("#ad2828", "#f4eee1", "#1e498c"),
    "BEL": tri_v("#191716", "#e5b832", "#b82426"),
    "SWE": nordic_cross("#1e4e96", "#e6b832"),
    "DEN": nordic_cross("#b82426", "#f4eee1"),
    "NOR": nordic_cross("#b82426", "#f4eee1", "#1b3a76"),
    "FIN": nordic_cross("#f4eee1", "#1e4e96"),
    "SWI": rect(0, 0, W, H, "#b82426") + rect(104, 34, 32, 92, "#f5efe2") + rect(74, 64, 92, 32, "#f5efe2"),
    "BAV": flag_bav(),
    "HAN": flag_han(),
    "SAX": bi_h("#f4eee1", "#227542") + '<path d="M 102,58 L 138,58 L 138,84 C 138,100 120,108 120,108 C 120,108 102,100 102,84 Z" fill="#e5b832" stroke="#181614" stroke-width="1.2"/><rect x="103" y="68" width="34" height="7" fill="#181614"/><rect x="103" y="82" width="34" height="7" fill="#181614"/><line x1="103" y1="59" x2="137" y2="96" stroke="#227542" stroke-width="7"/>' + crown_svg(120, 46, 0.7),
    "WUR": bi_h("#191816", "#b82426"),
    "BAD": tri_h("#e5b832", "#b82426", "#e5b832"),
    "BRA": bi_h("#1d4c8c", "#e5b832") + crown_svg(120, 74, 0.85, "#1d4c8c"),
    "GRE": flag_gre(),
    "SER": flag_ser(),
    "WAL": flag_wal(),
    "MOL": flag_mol(),
    "HUN": tri_h("#b82426", "#f4eee1", "#236c37") + crown_svg(120, 78, 0.85, "#b82426"),
    "POL": bi_h("#f4eee1", "#b82426") + '<path d="M 103,60 L 137,60 L 137,84 C 137,100 120,108 120,108 C 120,108 103,100 103,84 Z" fill="#b82426" stroke="url(#gold)" stroke-width="1.5"/>' + eagle_svg(120, 82, 0.40, "#f4eee1", "#f4eee1", "url(#gold)"),
    "CRO": tri_h("#b82426", "#f4eee1", "#1d4c8c") + '<path d="M 105,62 L 135,62 L 135,84 C 135,98 120,105 120,105 C 120,105 105,98 105,84 Z" fill="#f4eee1" stroke="#1c1610" stroke-width="1.0"/><rect x="106" y="63" width="14" height="14" fill="#b82426"/><rect x="120" y="77" width="14" height="14" fill="#b82426"/>' + crown_svg(120, 50, 0.65),
    "LUX": tri_h("#c2322c", "#f4eee1", "#4fa2d4"),
    "TUS": tri_h("#b82426", "#f4eee1", "#b82426") + '<path d="M 103,60 L 137,60 L 137,84 C 137,100 120,108 120,108 C 120,108 103,100 103,84 Z" fill="#e5b832" stroke="#1c1610" stroke-width="1.0"/><circle cx="120" cy="69" r="3" fill="#1d4c8c"/><circle cx="111" cy="76" r="2.6" fill="#b82426"/><circle cx="129" cy="76" r="2.6" fill="#b82426"/><circle cx="115" cy="86" r="2.6" fill="#b82426"/><circle cx="125" cy="86" r="2.6" fill="#b82426"/>' + crown_svg(120, 46, 0.72),
    "MOD": tri_h("#1c3f7c", "#f4eee1", "#1c3f7c") + eagle_svg(120, 84, 0.62, "#f4eee1", "#f4eee1", "url(#gold)") + crown_svg(120, 44, 0.68),
    "PAR": bi_h("#e5b832", "#1d4c8c"),
    "BIC": flag_bic(),
    "ALK": flag_alk(),
    "ONT": flag_ont(),
    "QUE": flag_que(),
    "HBC": flag_hbc(),
    "SAF": flag_saf(),
    "NSW": flag_nsw(),
    "ION": flag_ion(),
    "PHI": flag_burgundy_cross(),
    "CUB": flag_burgundy_cross(),
    "KOR": flag_kor(),
    "SIA": flag_sia(),
    "BUR": flag_bur(),
    "DAI": flag_dai(),
    "TIB": flag_tib(),
    "BHU": flag_bhu(),
    "NEP": flag_nep(),
    "PAN": flag_pan(),
    "HYD": flag_hyd(),
    "BHW": flag_bhw(),
    "ARG": flag_arg(),
    "URU": flag_uru(),
    "CHL": bi_h("#f4eee1", "#b82426") + rect(0, 0, 80, 80, "#193a78") + star(40, 40, 21.0, "#f4eee1"),
    "TEX": rect(0, 0, 80, H, "#193a78") + rect(80, 0, 160, 80, "#f4eee1") + rect(80, 80, 160, 80, "#b82426") + star(40, 80, 23.0, "#f4eee1"),
    "CLM": flag_andean(tri_h("#e6b82e", "#1c4a8c", "#b82426"), "clm"),
    "VNZ": flag_andean(tri_h("#e6b82e", "#1c4a8c", "#b82426"), "vnz") + "".join(star(120 + (i - 3) * 15, 76 + abs(i - 3) * 2.5, 4.2, "#f5efe2") for i in range(7)),
    "ECU": flag_andean(tri_h("#e6b82e", "#1c4a8c", "#b82426"), "ecu"),
    "BOL": flag_andean(tri_h("#b82426", "#e6b82e", "#236c37"), "bol"),
    "NPU": flag_andean(tri_v("#b82426", "#f4eee1", "#b82426"), "npu"),
    "SPU": flag_andean(rect(0, 0, 80, H, "#b82426") + rect(80, 0, 160, 80, "#236c37") + rect(80, 80, 160, 80, "#f4eee1"), "spu"),
    "UCA": flag_andean(tri_h("#357ac0", "#f4eee1", "#357ac0"), "uca"),
    "PRG": flag_andean(tri_h("#b82426", "#f4eee1", "#1c4a8c"), "prg"),
    "HAI": bi_h("#193a78", "#b82426") + rect(88, 56, 64, 48, "#f4eee1") + '<polygon points="120,62 110,96 130,96" fill="#236c37"/><circle cx="120" cy="66" r="8" fill="#287c3e"/>',
    "MOR": flag_mor(),
    "OMA": flag_oma(),
    "TUN": flag_tun(),
    "HAW": "".join(rect(0, i * 20, W, 20.5, ["#f4eee1", "#b82426", "#1c4892"][i % 3]) for i in range(8)) + union_jack(0, 0, 108, 80, "haw_uj"),
    "BGM": tri_h("#236c37", "#e6b82e", "#b82426") + '<path d="M 100,82 C 102,68 124,66 132,74 L 138,94 L 128,94 L 126,84 L 110,84 L 106,94 L 98,94 Z" fill="url(#gold)" stroke="#24180c" stroke-width="0.9"/>' + crown_svg(112, 62, 0.56),
    "SHW": tri_h("#236c37", "#e6b82e", "#b82426") + star(120, 80, 18.0, "url(#gold)", 6, 8.0),
    "SOK": rect(0, 0, W, H, "#1f6838") + '<rect x="14" y="14" width="212" height="132" fill="none" stroke="url(#gold)" stroke-width="3"/><circle cx="120" cy="80" r="26" fill="none" stroke="url(#gold)" stroke-width="3.2"/>' + star(120, 80, 14.0, "url(#gold)", 8, 6.0),
    "MAD": bi_v("#f4eee1", "#b82426") + '<circle cx="120" cy="80" r="24" fill="url(#gold)" stroke="#1e1510" stroke-width="1.2"/><path d="M 105,89 L 105,71 L 111,71 C 115,71 115,79 111,79 L 105,79 M 110,79 L 115,89 M 122,89 L 122,71 L 128,81 L 134,71 L 134,89" fill="none" stroke="#b82426" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/><circle cx="118" cy="80" r="1.4" fill="#b82426"/>' + crown_svg(120, 44, 0.70),
    "ZUL": bi_h("#7a2e22", "#d8a846") + '<ellipse cx="120" cy="80" rx="18" ry="30" fill="#241c16" stroke="#f5efe2" stroke-width="2.0"/><line x1="94" y1="110" x2="146" y2="50" stroke="#dad5c8" stroke-width="2.4"/><line x1="146" y1="110" x2="94" y2="50" stroke="#dad5c8" stroke-width="2.4"/>',
    "CAM": tri_h("#1c4892", "#b82426", "#1c4892") + '<path d="M 90,104 L 90,82 L 100,82 L 100,66 L 108,66 L 116,52 L 124,52 L 132,66 L 140,66 L 140,82 L 150,82 L 150,104 Z" fill="#f5efe2" stroke="#1e1810" stroke-width="0.9"/>',
    "RYU": rect(0, 0, W, H, "#f4eee1") + '<circle cx="120" cy="80" r="38" fill="#1d4488" stroke="url(#gold)" stroke-width="2.5"/><path d="M 120,42 A 38,38 0 0,1 153,99 A 19,19 0 0,1 120,80 Z" fill="#b82426"/><path d="M 153,99 A 38,38 0 0,1 87,99 A 19,19 0 0,1 120,80 Z" fill="#e6b832"/>',
}


def main() -> int:
    SVG_DIR.mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for tag, inner in FLAGS.items():
        (SVG_DIR / f"{tag}.svg").write_text(svg_wrap(inner), encoding="utf-8")
    print(f"[build_flags] Generated {len(FLAGS)} vector SVG flags in {SVG_DIR}")
    cmd = [str(GODOT), "--headless", "--script", "res://tools/bake_flags.gd"]
    res = subprocess.run(cmd, cwd=str(ROOT), capture_output=True, text=True)
    sys.stdout.write(res.stdout)
    sys.stderr.write(res.stderr)
    return res.returncode


if __name__ == "__main__":
    raise SystemExit(main())
