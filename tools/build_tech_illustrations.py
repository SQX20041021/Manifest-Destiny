#!/usr/bin/env python3
"""
Builds assets/ui/tech_atlas.png (14 columns x 13 rows of 96x72 Victorian
illustrations = 1344x936) with a dedicated, visually distinct painting+emblem
tile for every one of the 178 technologies in scripts/data/tech_data.gd.
"""

from pathlib import Path
import math
import re
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parent.parent
TECH_GD = ROOT / "scripts" / "data" / "tech_data.gd"
OUT_ATLAS = ROOT / "assets" / "ui" / "tech_atlas.png"
GOODS_DIR = ROOT / "assets" / "ui" / "goods"
BLD_DIR = ROOT / "assets" / "ui" / "buildings"
ICONS_DIR = ROOT / "assets" / "ui" / "icons"

TILE_W = 96
TILE_H = 72
COLS = 14
ROWS = 13


def parse_techs():
    text = TECH_GD.read_text(encoding="utf-8")
    entries = re.findall(r'\t"([a-z0-9_]+)":\s*(\{[^\n]+\})', text)
    out = {}
    for tid, body in entries:
        mf = re.search(r'"field":\s*"([^"]+)"', body)
        me = re.search(r'"era":\s*(\d+)', body)
        mi = re.search(r'"icon":\s*"([^"]+)"', body)
        mn = re.search(r'"name":\s*"([^"]+)"', body)
        out[tid] = {
            "id": tid,
            "field": mf.group(1) if mf else "生产",
            "era": int(me.group(1)) if me else 1,
            "icon": mi.group(1) if mi else "gear",
            "name": mn.group(1) if mn else tid,
        }
    return out


# Specific plate (goods:<name> or bld:<name>), crop mode, primary icon, motif tag
TECH_ART = {
    # ── 生产 (58) ──
    "sericulture": ("goods:silk", "center", "wheat", "silk"),
    "enclosure": ("bld:bld_grain", "lower", "farm", "fence"),
    "manufacturies": ("bld:bld_textile", "center", "hammer", "workshop"),
    "cotton_gin": ("goods:fabric", "left", "factory", "roller"),
    "distillation": ("goods:liquor", "center", "gear", "alembic"),
    "shaft_mining": ("bld:bld_mine", "lower", "mine", "shaft"),
    "lathe": ("goods:tools", "left", "gear", "lathe"),
    "prospecting": ("goods:coal", "right", "spyglass", "pick_compass"),
    "steelworking": ("goods:iron", "center", "anvil", "crucible"),
    "atmospheric_engine": ("bld:bld_mine", "upper", "clockwork", "beam_pump"),
    "bessemer": ("goods:steel", "left", "anvil", "converter"),
    "canneries": ("goods:groceries", "center", "factory", "tin_can"),
    "crystal_glass": ("goods:glass", "center", "spyglass", "prism"),
    "fractional_distillation": ("goods:oil", "center", "gear", "fraction_tower"),
    "intensive_agriculture": ("goods:grain", "right", "wheat", "plow"),
    "mechanical_tools": ("goods:tools", "right", "hammer", "caliper"),
    "baking_powder": ("goods:sugar", "center", "factory", "flask"),
    "chemistry": ("goods:dye", "center", "gear", "retort"),
    "mechanization": ("bld:bld_machine", "lower", "clockwork", "gear_train"),
    "nitroglycerin": ("goods:explosives", "left", "warning", "bottle_spark"),
    "railways": ("bld:bld_rail", "center", "rail", "locomotive"),
    "water_tube_boiler": ("goods:engines", "left", "clockwork", "boiler_tubes"),
    "steam_ships": ("goods:steamers", "center", "ship", "steamer_hull"),
    "dynamite": ("goods:explosives", "right", "mine", "dynamite"),
    "improved_fertilizer": ("goods:fertilizer", "left", "farm", "granules"),
    "open_hearth": ("bld:bld_steel", "center", "factory", "furnace_arch"),
    "reinforced_concrete": ("goods:iron", "lower", "hammer", "rebar"),
    "rotary_valve_engine": ("bld:bld_machine", "upper", "gear", "flywheel"),
    "rubber_mastication": ("goods:rubber", "left", "factory", "milling_roll"),
    "shift_work": ("bld:bld_textile", "upper", "clockwork", "clock_dial"),
    "steam_donkey": ("goods:wood", "center", "tree", "winch"),
    "steel_railway_cars": ("goods:steel", "right", "rail", "railcar"),
    "vacuum_canning": ("goods:fish", "center", "factory", "vacuum_gauge"),
    "aniline": ("goods:dye", "right", "gear", "benzene"),
    "electricity": ("goods:electricity", "center", "clockwork", "lightning"),
    "pumpjacks": ("bld:bld_oil", "center", "mine", "derrick"),
    "threshing_machines": ("bld:bld_grain", "upper", "farm", "thresher"),
    "rubber_vulcanization": ("goods:rubber", "right", "gear", "tire_ring"),
    "art_silk": ("goods:silk", "right", "factory", "spindle"),
    "automatic_bottle_blowers": ("goods:glass", "right", "factory", "bottle_mold"),
    "combustion_engine": ("goods:automobiles", "left", "gear", "piston"),
    "conveyor_assembly": ("goods:automobiles", "center", "factory", "conveyor"),
    "arc_process": ("bld:bld_power", "left", "gear", "arc_bolt"),
    "electrical_capacitors": ("goods:electricity", "left", "clockwork", "capacitor"),
    "mechanized_farming": ("goods:grain", "lower", "farm", "tractor"),
    "nitrogen_fixation": ("goods:fertilizer", "right", "farm", "ammonia_tank"),
    "plastics": ("goods:clothes", "left", "factory", "polymer"),
    "pneumatic_tools": ("goods:tools", "upper", "hammer", "pneumatic"),
    "steam_turbine": ("bld:bld_power", "right", "gear", "turbine"),
    "telephone": ("goods:telephones", "center", "gear", "telephone"),
    "electric_railways": ("bld:bld_rail", "upper", "rail", "catenary"),
    "pasteurization": ("goods:livestock", "center", "farm", "thermometer"),
    "radio": ("goods:radios", "left", "globe", "antenna"),
    "arc_welding": ("bld:bld_steel", "upper", "anvil", "weld_arc"),
    "compression_ignition": ("goods:engines", "right", "gear", "diesel_cyl"),
    "dough_rollers": ("goods:groceries", "left", "wheat", "rollers"),
    "flash_freezing": ("goods:meat", "center", "factory", "snowflake"),
    "oil_turbine": ("bld:bld_oil", "upper", "ship", "prop_turbine"),

    # ── 社会 (61) ──
    "rationalism": ("goods:paper", "center", "book", "dividers"),
    "urbanization": ("bld:bld_commerce", "lower", "people", "town_skyline"),
    "education": ("bld:bld_civic", "center", "book", "open_book"),
    "bureaucracy": ("goods:paper", "left", "quill", "ledger_stack"),
    "democracy": ("goods:fine_art", "left", "congress", "ballot"),
    "urban_planning": ("bld:bld_commerce", "upper", "compass", "street_grid"),
    "centralization": ("bld:bld_monument", "center", "crown", "hub_rays"),
    "empiricism": ("goods:glass", "left", "spyglass", "microscope"),
    "international_relations": ("goods:luxury_clothes", "left", "diploma", "handshake_globe"),
    "international_trade": ("goods:tea", "center", "sail_ship", "trade_compass"),
    "law_enforcement": ("goods:clothes", "right", "shield", "constable"),
    "mass_communication": ("goods:paper", "right", "newspaper", "printing_press"),
    "medicine": ("goods:opium", "center", "book", "caduceus"),
    "romanticism": ("goods:fine_art", "center", "quill", "lyre_laurel"),
    "colonization": ("goods:coffee", "center", "globe", "sextant_map"),
    "currency_standards": ("goods:porcelain", "left", "coin", "coin_scale"),
    "stock_exchange": ("bld:bld_commerce", "center", "bank", "stock_chart"),
    "banking": ("bld:bld_precious", "center", "bank", "vault_door"),
    "central_archives": ("goods:paper", "upper", "scroll", "archive_cabinet"),
    "central_banking": ("goods:paper", "lower", "banknote", "bank_pillars"),
    "corporate_charters": ("goods:fine_art", "right", "wax_seal", "charter_seal"),
    "dialectics": ("goods:wine", "center", "book", "dual_rings"),
    "egalitarianism": ("goods:grain", "left", "scales", "equal_scales"),
    "modern_sewerage": ("bld:bld_civic", "lower", "people", "aqueduct"),
    "nationalism": ("goods:fine_art", "upper", "flag", "banner_crest"),
    "pharmaceuticals": ("goods:opium", "left", "book", "mortar_pestle"),
    "postal_savings": ("goods:paper", "left", "banknote", "post_horn"),
    "psychiatry": ("bld:bld_civic", "upper", "book", "mind_lamp"),
    "realism": ("goods:luxury_furniture", "center", "quill", "palette"),
    "joint_stock_companies": ("bld:bld_commerce", "left", "bank", "share_cert"),
    "labor_movement": ("bld:bld_steel", "lower", "hammer", "gear_fist"),
    "organized_sports": ("goods:meat", "left", "trophy", "laurel_cup"),
    "quinine": ("goods:tea", "right", "globe", "quinine_flask"),
    "anarchism": ("goods:tobacco", "left", "flag", "broken_chain"),
    "camera": ("goods:glass", "lower", "spyglass", "camera_lens"),
    "civilizing_mission": ("goods:fruit", "center", "globe", "tropics_sun"),
    "corporatism": ("goods:luxury_furniture", "left", "scales", "guild_wheel"),
    "human_rights": ("goods:luxury_clothes", "center", "liberty", "torch_scroll"),
    "identification_documents": ("goods:paper", "right", "wax_seal", "passport_seal"),
    "mutual_funds": ("goods:coffee", "right", "treasury", "gold_coins"),
    "pan_nationalism": ("bld:bld_monument", "upper", "crown", "imperial_eagle"),
    "philosophical_pragmatism": ("goods:furniture", "center", "book", "pendulum"),
    "socialism": ("goods:coal", "lower", "laurel", "red_star_gear"),
    "steel_frame_buildings": ("bld:bld_monument", "left", "factory", "steel_truss"),
    "feminism": ("goods:clothes", "center", "scales", "suffrage_ribbon"),
    "investment_banks": ("bld:bld_precious", "left", "bank", "ingot_graph"),
    "central_planning": ("bld:bld_civic", "left", "congress", "blueprint_grid"),
    "corporate_governance": ("goods:luxury_furniture", "right", "bank", "board_seal"),
    "elevators": ("bld:bld_monument", "right", "gear", "elevator_cage"),
    "film": ("goods:electricity", "right", "spyglass", "film_reel"),
    "monetary_standard": ("bld:bld_precious", "upper", "coin", "gold_bullion"),
    "malaria_prevention": ("goods:opium", "right", "globe", "syringe"),
    "multilateral_alliances": ("goods:wine", "right", "globe", "treaty_ribbon"),
    "political_agitation": ("goods:paper", "center", "newspaper", "megaphone"),
    "mass_propaganda": ("goods:radios", "right", "newspaper", "poster_rays"),
    "welfare_state": ("goods:groceries", "right", "people", "hearth_shield"),
    "modern_urbanism": ("bld:bld_monument", "lower", "rail", "metro_arch"),
    "national_accounting": ("goods:paper", "upper", "treasury", "ledgers_bar"),
    "mass_education": ("bld:bld_civic", "right", "book", "academy_dome"),
    "broadcasting": ("goods:radios", "center", "globe", "broadcast_waves"),
    "consumer_society": ("goods:automobiles", "right", "banknote", "shop_arc"),

    # ── 军事 (59) ──
    "navigation": ("bld:bld_port", "center", "compass", "compass_rose"),
    "standing_army": ("goods:arms", "left", "sword", "crossed_rifles"),
    "admiralty": ("bld:bld_port", "upper", "anchor", "admiralty_anchor"),
    "army_reserves": ("goods:clothes", "left", "shield", "bugle_drum"),
    "drydocks": ("bld:bld_shipyard", "lower", "anchor", "hull_cradle"),
    "gunsmithing": ("goods:arms", "center", "anvil", "flintlock"),
    "mandatory_service": ("goods:grain", "upper", "scroll", "conscript_roll"),
    "military_drill": ("goods:arms", "right", "sword", "bayonet_line"),
    "paddle_steamer": ("goods:ships", "left", "ship", "paddle_wheel"),
    "artillery": ("goods:artillery", "left", "cannon", "field_cannon"),
    "line_infantry": ("goods:artillery", "center", "flag", "line_rank"),
    "napoleonic_warfare": ("goods:artillery", "right", "crown", "corps_arrows"),
    "field_works": ("goods:wood", "right", "hammer", "gabion_trench"),
    "general_staff": ("goods:paper", "left", "diploma", "map_pins"),
    "hydraulic_cranes": ("bld:bld_shipyard", "upper", "gear", "jib_crane"),
    "logistics": ("goods:grain", "center", "rail", "supply_wagon"),
    "percussion_cap": ("goods:ammunition", "left", "cannon", "percussion"),
    "power_of_the_purse": ("goods:paper", "lower", "treasury", "navy_ledger"),
    "screw_frigate": ("goods:ships", "center", "ship", "screw_prop"),
    "shell_gun": ("goods:artillery", "lower", "cannon", "explosive_shell"),
    "rifling": ("goods:arms", "upper", "sword", "rifled_spiral"),
    "triage": ("goods:opium", "lower", "shield", "red_cross"),
    "steam_navy": ("goods:steamers", "right", "ship", "steam_warship"),
    "breech_artillery": ("goods:artillery", "upper", "cannon", "breech_block"),
    "telegraph": ("goods:electricity", "upper", "globe", "morse_key"),
    "enlistment_offices": ("bld:bld_civic", "left", "flag", "recruiting_gate"),
    "gantry_cranes": ("bld:bld_shipyard", "center", "ship", "gantry"),
    "floating_harbor": ("bld:bld_port", "lower", "anchor", "floating_dock"),
    "ironclad": ("goods:steamers", "left", "shield", "ironclad_ram"),
    "jeune_ecole": ("goods:ships", "right", "ship", "torpedo_run"),
    "modern_nursing": ("goods:fabric", "center", "book", "medic_lamp"),
    "repeaters": ("goods:ammunition", "center", "sword", "cartridge_clip"),
    "handcranked_mg": ("goods:ammunition", "right", "cannon", "gatling"),
    "military_statistics": ("goods:paper", "center", "scales", "stats_chart"),
    "monitor": ("goods:steel", "lower", "shield", "turret_monitor"),
    "torpedo_boats": ("goods:ships", "upper", "ship", "torpedo"),
    "bolt_action_rifle": ("goods:arms", "lower", "sword", "bolt_rifle"),
    "concrete_dockyards": ("bld:bld_shipyard", "left", "anchor", "concrete_basin"),
    "destroyer": ("goods:steamers", "upper", "ship", "destroyer"),
    "landing_craft": ("bld:bld_maritime", "center", "ship", "landing_bow"),
    "sea_lane_strategies": ("bld:bld_port", "right", "compass", "sea_route"),
    "submarine": ("goods:oil", "right", "anchor", "submarine"),
    "trench_works": ("goods:wood", "lower", "shield", "barbed_trench"),
    "war_propaganda": ("goods:paper", "upper", "flag", "war_poster"),
    "wargaming": ("goods:luxury_furniture", "upper", "compass", "hex_table"),
    "machine_guns": ("goods:ammunition", "upper", "cannon", "maxim_gun"),
    "defense_in_depth": ("goods:steel", "upper", "shield", "bunker_layers"),
    "pre_dreadnought": ("goods:steel", "center", "ship", "pre_dread"),
    "dreadnoughts": ("bld:bld_shipyard", "right", "anchor", "dreadnought"),
    "military_aviation": ("goods:oil", "left", "globe", "biplane"),
    "carrier_fleet": ("bld:bld_port", "left", "anchor", "carrier_deck"),
    "battleship": ("goods:steamers", "lower", "cannon", "twin_turrets"),
    "chemical_warfare": ("goods:explosives", "center", "warning", "gas_mask"),
    "concrete_fortifications": ("bld:bld_mine", "center", "shield", "casemate"),
    "flamethrowers": ("goods:oil", "lower", "warning", "flame_jet"),
    "nco_training": ("goods:clothes", "upper", "medal", "chevrons"),
    "stormtroopers": ("goods:arms", "upper", "sword", "dagger_helm"),
    "mobile_armor": ("goods:automobiles", "upper", "shield", "tank_treads"),
    "modern_battlefleet": ("bld:bld_maritime", "upper", "anchor", "fleet_formation"),
}

FIELD_TINT = {
    "生产": (212, 168, 92),   # Warm Industrial Amber-Brass
    "军事": (214, 102, 86),   # Crimson Gunpowder Steel
    "社会": (118, 178, 198),  # Royal Academic Teal-Blue
}


def load_source_plate(spec: str, crop_mode: str) -> Image.Image:
    kind, name = spec.split(":", 1)
    if kind == "goods":
        p = GOODS_DIR / f"{name}.png"
    else:
        p = BLD_DIR / f"{name}.png"
    if not p.exists():
        p = ROOT / "assets" / "harbor.jpg"
    im = Image.open(p).convert("RGB")
    w, h = im.size
    target_aspect = TILE_W / float(TILE_H)
    # Trim 4px outer border off goods plates if square so we don't duplicate thin borders
    if kind == "goods" and w >= 120:
        im = im.crop((4, 4, w - 4, h - 4))
        w, h = im.size

    crop_h = int(min(h, w / target_aspect))
    crop_w = int(min(w, crop_h * target_aspect))
    # Sub-crop with slight offset based on crop_mode so adjacent techs sharing a plate differ distinctly
    if crop_mode == "upper":
        x0 = (w - crop_w) // 2
        y0 = 0
    elif crop_mode == "lower":
        x0 = (w - crop_w) // 2
        y0 = max(0, h - crop_h)
    elif crop_mode == "left":
        cw = max(64, int(crop_w * 0.84))
        ch = int(cw / target_aspect)
        x0, y0 = 0, (h - ch) // 2
        crop_w, crop_h = cw, ch
    elif crop_mode == "right":
        cw = max(64, int(crop_w * 0.84))
        ch = int(cw / target_aspect)
        x0, y0 = max(0, w - cw), (h - ch) // 2
        crop_w, crop_h = cw, ch
    else:
        x0 = (w - crop_w) // 2
        y0 = (h - crop_h) // 2

    cropped = im.crop((x0, y0, min(w, x0 + crop_w), min(h, y0 + crop_h)))
    if crop_mode in ("right", "lower"):
        # Mirror occasionally on left/right variants for visual diversity? Keep text/architecture upright,
        # instead pan slight zoom without flipping buildings upside down
        pass
    return cropped.resize((TILE_W, TILE_H), Image.Resampling.LANCZOS)


def draw_motif(draw: ImageDraw.ImageDraw, motif: str, cx: float, cy: float, col: tuple, dark: tuple):
    def line(p1, p2, width=2):
        draw.line([p1, p2], fill=col, width=width)

    def poly(pts, fill=col, outline=dark):
        draw.polygon(pts, fill=fill, outline=outline)

    # Subtle patent/technical engraving emblem in center-right / focal spot
    m_hash = sum(ord(ch) for ch in motif)
    if motif in ("locomotive", "railcar", "catenary"):
        draw.rounded_rectangle([cx - 16, cy - 8, cx + 10, cy + 5], radius=2, fill=dark, outline=col, width=2)
        draw.rectangle([cx + 4, cy - 14, cx + 14, cy - 7], fill=col)
        draw.rectangle([cx - 13, cy - 15, cx - 8, cy - 8], fill=col)
        for wx in (-10, -2, 6):
            draw.ellipse([cx + wx - 4, cy + 3, cx + wx + 4, cy + 11], fill=dark, outline=col, width=2)
        if motif == "catenary":
            line((cx - 18, cy - 17), (cx + 18, cy - 17), 2)
            line((cx, cy - 17), (cx - 4, cy - 8), 2)
    elif motif in ("gear_train", "flywheel", "lathe", "turbine", "prop_turbine", "caliper", "spindle", "piston", "diesel_cyl", "rollers", "conveyor"):
        r = 12
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=col, width=2)
        draw.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], fill=col, outline=dark)
        for i in range(8):
            a = i * math.pi / 4.0
            x1 = cx + math.cos(a) * (r - 1)
            y1 = cy + math.sin(a) * (r - 1)
            x2 = cx + math.cos(a) * (r + 4)
            y2 = cy + math.sin(a) * (r + 4)
            line((x1, y1), (x2, y2), 3)
        if motif in ("turbine", "prop_turbine", "flywheel"):
            draw.ellipse([cx + 7, cy - 10, cx + 19, cy + 2], outline=col, width=2)
        elif motif in ("piston", "diesel_cyl"):
            draw.rectangle([cx + 8, cy - 12, cx + 16, cy + 8], fill=dark, outline=col, width=2)
    elif motif in ("lightning", "arc_bolt", "capacitor", "telephone", "antenna", "broadcast_waves", "morse_key"):
        pts = [(cx + 2, cy - 15), (cx - 8, cy + 1), (cx - 1, cy + 1), (cx - 4, cy + 15), (cx + 9, cy - 2), (cx + 2, cy - 2)]
        poly(pts, fill=col, outline=dark)
        if motif in ("broadcast_waves", "antenna"):
            for rr in (10, 16):
                draw.arc([cx - rr, cy - rr, cx + rr, cy + rr], start=300, end=60, fill=col, width=2)
        elif motif == "telephone":
            draw.arc([cx - 14, cy - 14, cx + 14, cy + 6], start=190, end=350, fill=col, width=3)
    elif motif in ("dreadnought", "battleship", "twin_turrets", "ironclad_ram", "steamer_hull", "paddle_wheel", "destroyer", "pre_dread", "submarine", "torpedo", "carrier_deck", "fleet_formation", "screw_prop", "floating_dock", "landing_bow"):
        hull = [(cx - 18, cy + 3), (cx + 18, cy + 3), (cx + 14, cy + 11), (cx - 15, cy + 11)]
        poly(hull, fill=dark, outline=col)
        draw.rectangle([cx - 8, cy - 5, cx + 5, cy + 3], fill=dark, outline=col, width=2)
        line((cx - 11, cy - 2), (cx - 19, cy - 6), 2)
        line((cx + 5, cy - 2), (cx + 16, cy - 6), 2)
        line((cx - 2, cy - 14), (cx - 2, cy - 5), 2)
        if motif == "submarine":
            draw.ellipse([cx - 17, cy, cx + 17, cy + 10], fill=dark, outline=col, width=2)
            draw.line([(cx, cy - 11), (cx, cy)], fill=col, width=2)
            draw.line([(cx, cy - 11), (cx + 4, cy - 11)], fill=col, width=2)
        elif motif in ("carrier_deck", "biplane"):
            line((cx - 18, cy - 6), (cx + 18, cy - 6), 3)
    elif motif == "biplane":
        line((cx - 17, cy - 5), (cx + 17, cy - 5), 3)
        line((cx - 14, cy + 3), (cx + 14, cy + 3), 2)
        line((cx, cy - 9), (cx, cy + 8), 3)
        line((cx - 8, cy - 5), (cx - 8, cy + 3), 1)
        line((cx + 8, cy - 5), (cx + 8, cy + 3), 1)
    elif motif in ("field_cannon", "breech_block", "explosive_shell", "maxim_gun", "gatling", "flintlock", "bolt_rifle", "cartridge_clip", "crossed_rifles", "line_rank", "bayonet_line", "dagger_helm"):
        draw.ellipse([cx - 9, cy - 3, cx + 5, cy + 11], fill=dark, outline=col, width=2)
        line((cx - 14, cy - 2), (cx + 15, cy - 8), 4)
        line((cx - 10, cy + 7), (cx + 12, cy + 10), 2)
    elif motif in ("tank_treads", "bunker_layers", "casemate", "barbed_trench", "gabion_trench"):
        draw.rounded_rectangle([cx - 15, cy - 3, cx + 15, cy + 10], radius=5, fill=dark, outline=col, width=2)
        draw.rectangle([cx - 7, cy - 10, cx + 7, cy - 3], fill=dark, outline=col, width=2)
        line((cx + 7, cy - 7), (cx + 18, cy - 8), 3)
    elif motif in ("red_cross", "medic_lamp", "syringe", "caduceus", "mortar_pestle", "quinine_flask"):
        draw.ellipse([cx - 13, cy - 13, cx + 13, cy + 13], fill=dark, outline=col, width=2)
        draw.rectangle([cx - 3, cy - 8, cx + 3, cy + 8], fill=col)
        draw.rectangle([cx - 8, cy - 3, cx + 8, cy + 3], fill=col)
    elif motif in ("gold_bullion", "gold_coins", "coin_scale", "ingot_graph", "vault_door", "stock_chart", "bank_pillars", "navy_ledger"):
        poly([(cx - 14, cy + 9), (cx - 10, cy + 1), (cx + 10, cy + 1), (cx + 14, cy + 9)], fill=col, outline=dark)
        poly([(cx - 10, cy + 1), (cx - 6, cy - 7), (cx + 6, cy - 7), (cx + 10, cy + 1)], fill=col, outline=dark)
    elif motif in ("open_book", "ledger_stack", "archive_cabinet", "printing_press", "microscope", "camera_lens", "film_reel", "academy_dome"):
        draw.rectangle([cx - 14, cy - 10, cx - 1, cy + 9], fill=dark, outline=col, width=2)
        draw.rectangle([cx + 1, cy - 10, cx + 14, cy + 9], fill=dark, outline=col, width=2)
        line((cx - 11, cy - 4), (cx - 4, cy - 4), 1)
        line((cx - 11, cy + 1), (cx - 4, cy + 1), 1)
        line((cx + 4, cy - 4), (cx + 11, cy - 4), 1)
        line((cx + 4, cy + 1), (cx + 11, cy + 1), 1)
    elif motif in ("ballot", "charter_seal", "passport_seal", "treaty_ribbon", "torch_scroll", "suffrage_ribbon", "conscript_roll"):
        draw.rounded_rectangle([cx - 12, cy - 12, cx + 12, cy + 12], radius=3, fill=dark, outline=col, width=2)
        draw.ellipse([cx - 6, cy - 6, cx + 6, cy + 6], fill=col, outline=dark, width=1)
    elif motif in ("steel_truss", "elevator_cage", "metro_arch", "aqueduct", "town_skyline", "street_grid", "blueprint_grid", "workshop", "recruiting_gate"):
        for bx in (-9, -1, 7):
            draw.rectangle([cx + bx - 2, cy - 9 + abs(bx) // 2, cx + bx + 3, cy + 8], fill=dark, outline=col, width=1)
    elif motif in ("converter", "furnace_arch", "crucible", "rebar", "weld_arc", "dynamite", "bottle_spark", "flame_jet", "gas_mask"):
        poly([(cx, cy - 10), (cx - 7, cy + 2), (cx - 3, cy + 9), (cx + 4, cy + 9), (cx + 7, cy + 2)], fill=dark, outline=col)
        poly([(cx, cy - 5), (cx - 3, cy + 4), (cx + 3, cy + 4)], fill=col, outline=dark)
    elif motif in ("plow", "thresher", "tractor", "grain", "fence", "granules", "ammonia_tank", "silk", "roller", "rollers"):
        line((cx - 8, cy + 7), (cx + 8, cy - 7), 2)
        line((cx - 5, cy + 8), (cx - 5, cy - 5), 2)
        line((cx + 4, cy + 8), (cx + 4, cy - 5), 2)
        draw.ellipse([cx - 8, cy - 7, cx - 2, cy - 1], outline=col, width=1)
    elif motif in ("derrick", "shaft", "pick_compass", "beam_pump", "boiler_tubes", "fraction_tower", "alembic", "retort", "benzene", "polymer", "tin_can", "vacuum_gauge", "flask", "prism"):
        poly([(cx, cy - 10), (cx - 7, cy + 9), (cx + 7, cy + 9)], fill=dark, outline=col)
        line((cx - 4, cy + 1), (cx + 4, cy + 1), 1)
    elif motif in ("sextant_map", "trade_compass", "handshake_globe", "sea_route", "tropics_sun", "compass_rose", "hex_table", "map_pins"):
        draw.ellipse([cx - 9, cy - 9, cx + 9, cy + 9], outline=col, width=1)
        line((cx - 9, cy), (cx + 9, cy), 1)
        line((cx, cy - 9), (cx, cy + 9), 1)
        draw.ellipse([cx - 6, cy - 4, cx + 6, cy + 4], outline=col, width=1)
    elif motif in ("equal_scales", "guild_wheel", "stats_chart", "ledgers_bar", "board_seal"):
        line((cx, cy - 9), (cx, cy + 8), 2)
        line((cx - 8, cy - 5), (cx + 8, cy - 5), 2)
        poly([(cx - 8, cy - 5), (cx - 11, cy + 2), (cx - 5, cy + 2)], fill=dark, outline=col)
        poly([(cx + 8, cy - 5), (cx + 5, cy + 2), (cx + 11, cy + 2)], fill=dark, outline=col)
    elif motif in ("banner_crest", "imperial_eagle", "red_star_gear", "war_poster", "megaphone", "poster_rays", "chevrons", "bugle_drum", "broken_chain", "constable"):
        draw.polygon([(cx, cy - 10), (cx + 8, cy - 5), (cx + 6, cy + 6), (cx, cy + 10), (cx - 6, cy + 6), (cx - 8, cy - 5)], fill=dark, outline=col)
        line((cx - 4, cy), (cx, cy - 5), 2)
        line((cx, cy - 5), (cx + 4, cy), 2)
    else:
        r = 8 + (m_hash % 3)
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=col, width=1)
        poly([(cx, cy - r - 1), (cx + 4, cy), (cx, cy + r + 1), (cx - 4, cy)], fill=dark, outline=col)
        draw.ellipse([cx - 2, cy - 2, cx + 2, cy + 2], fill=col)


def build():
    techs = parse_techs()
    tids = sorted(techs.keys())
    print(f"Building tech atlas for {len(tids)} technologies ({COLS}x{ROWS})...")
    assert len(tids) == 178, f"Expected 178 techs, got {len(tids)}"

    atlas = Image.new("RGBA", (COLS * TILE_W, ROWS * TILE_H), (18, 22, 24, 255))

    # Subtle vignette mask (keeps oil-painting warmth bright in the center)
    vig = Image.new("L", (TILE_W, TILE_H), 255)
    vd = ImageDraw.Draw(vig)
    for ring in range(12):
        v = int(145 + (ring / 12.0) * 110)
        vd.rectangle([ring, ring, TILE_W - 1 - ring, TILE_H - 1 - ring], outline=v)

    icons_cache = {}
    for idx, tid in enumerate(tids):
        t = techs[tid]
        spec, crop_mode, icon_name, motif = TECH_ART.get(
            tid, ("bld:bld_civic", "center", t["icon"], tid)
        )
        base_rgb = load_source_plate(spec, crop_mode)

        # Normalize oversaturated greens/cyans slightly so every plate fits the 19th-century oil palette
        base_rgb = ImageEnhance.Color(base_rgb).enhance(0.88)
        tint = FIELD_TINT.get(t["field"], (210, 175, 110))
        hshift = ((idx * 37) % 21) - 10
        grad_rgb = (
            max(0, min(255, tint[0] + hshift)),
            max(0, min(255, tint[1] + hshift // 2)),
            max(0, min(255, tint[2] - hshift // 2)),
        )
        tint_layer = Image.new("RGB", (TILE_W, TILE_H), grad_rgb)
        painted = Image.blend(base_rgb, tint_layer, 0.22)
        painted = ImageEnhance.Contrast(painted).enhance(1.14)
        painted = ImageEnhance.Brightness(painted).enhance(1.04)

        dark_bg = Image.new("RGB", (TILE_W, TILE_H), (18, 20, 22))
        tile = Image.composite(painted, dark_bg, vig).convert("RGBA")

        # Compact bottom-right Victorian brass patent emblem (leaves >78% of oil painting clear!)
        ov = Image.new("RGBA", (TILE_W, TILE_H), (0, 0, 0, 0))
        od = ImageDraw.Draw(ov)

        mcx, mcy = TILE_W - 18, TILE_H - 17
        od.ellipse([mcx - 13, mcy - 13, mcx + 13, mcy + 13], fill=(16, 20, 22, 186), outline=(224, 194, 122, 232), width=2)
        draw_motif(od, motif, mcx, mcy, (242, 218, 158, 240), (26, 30, 32, 225))

        # Subtle icon seal top-right
        ip = ICONS_DIR / f"{icon_name}.png"
        if ip.exists():
            if icon_name not in icons_cache:
                icons_cache[icon_name] = Image.open(ip).convert("RGBA").resize((15, 15), Image.Resampling.LANCZOS)
            ic_im = icons_cache[icon_name]
            od.ellipse([TILE_W - 22, 4, TILE_W - 4, 22], fill=(18, 22, 24, 184), outline=(198, 164, 99, 205), width=1)
            ov.alpha_composite(ic_im, (TILE_W - 20, 5))

        tile = Image.alpha_composite(tile, ov)

        bd = ImageDraw.Draw(tile)
        bd.rectangle([0, 0, TILE_W - 1, TILE_H - 1], outline=(198, 164, 99, 255), width=1)
        bd.rectangle([1, 1, TILE_W - 2, TILE_H - 2], outline=(24, 22, 18, 180), width=1)

        col = idx % COLS
        row = idx // COLS
        atlas.paste(tile, (col * TILE_W, row * TILE_H))

    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_ATLAS, "PNG", optimize=True)
    print(f"Saved {OUT_ATLAS} ({atlas.size[0]}x{atlas.size[1]}, {len(tids)} unique tiles)")


if __name__ == "__main__":
    build()
