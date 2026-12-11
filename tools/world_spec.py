"""Authoritative cartographic constants, scenario mappings, and asset discovery for the 1836 world compiler."""

from __future__ import annotations

import colorsys
import os
import re
from pathlib import Path

MAP_WIDTH = 8192
MAP_HEIGHT = 3616
ATLAS_SIZE = (MAP_WIDTH, MAP_HEIGHT)

# Exact 1:1 isotropic extent matched to the 8192 x 3616 map projection (zero vertical warp).
EXTENT = [-180.0, -79.453125, 180.0, 79.453125]
LON_SPAN = EXTENT[2] - EXTENT[0]  # 360.0
LAT_SPAN = EXTENT[3] - EXTENT[1]  # 158.90625

BASE_W = 1600.0
BASE_H = 706.25
BASE_Y = 147.0

ROOT = Path(__file__).resolve().parent.parent
OUT_JSON = ROOT / "assets" / "data" / "world.json"
OUT_NOTES = ROOT / "assets" / "data" / "world_notes.txt"
OUT_ATLAS = ROOT / "assets" / "world_atlas.png"
SCENARIOS_GD = ROOT / "scripts" / "data" / "scenarios_data.gd"

APP_ID = "529340"


def px_to_lonlat(px: float, py: float) -> tuple[float, float]:
    """Convert raw map pixel coordinates (8192 x 3616) into isotropic geographic (lon, lat)."""
    lon = EXTENT[0] + (px / MAP_WIDTH) * LON_SPAN
    lat = EXTENT[3] - (py / MAP_HEIGHT) * LAT_SPAN
    return (lon, lat)


def lonlat_to_px(lon: float, lat: float, scale: int = 1) -> tuple[float, float]:
    """Convert isotropic geographic (lon, lat) into atlas pixel coordinates."""
    w = MAP_WIDTH // scale
    h = MAP_HEIGHT // scale
    x = (lon - EXTENT[0]) / LON_SPAN * w
    y = (EXTENT[3] - lat) / LAT_SPAN * h
    return (x, y)


def locate_game_root(override: str | None = None) -> Path:
    """Locate the installed historical map & scenario source directory."""
    candidates: list[Path] = []
    if override:
        candidates.append(Path(override))
    env_override = os.environ.get("WORLD_SOURCE_DIR")
    if env_override:
        candidates.append(Path(env_override))

    vdf_candidates = [
        Path(r"D:\Program Files (x86)\Steam\steamapps\libraryfolders.vdf"),
        Path(r"C:\Program Files (x86)\Steam\steamapps\libraryfolders.vdf"),
        Path(r"E:\Program Files (x86)\Steam\steamapps\libraryfolders.vdf"),
    ]
    for vdf in vdf_candidates:
        if vdf.exists():
            txt = vdf.read_text(encoding="utf-8", errors="ignore")
            for p_raw in re.findall(r'"path"\s*"([^"]+)"', txt):
                lib = Path(p_raw.replace("\\\\", "\\"))
                manifest = lib / "steamapps" / f"appmanifest_{APP_ID}.acf"
                if manifest.exists():
                    mt = manifest.read_text(encoding="utf-8", errors="ignore")
                    m_dir = re.search(r'"installdir"\s*"([^"]+)"', mt)
                    if m_dir:
                        candidates.append(lib / "steamapps" / "common" / m_dir.group(1) / "game")
                # Fallback scan for any installed folder inside steamapps/common
                common = lib / "steamapps" / "common"
                if common.is_dir():
                    for sub in common.iterdir():
                        gdir = sub / "game"
                        if (gdir / "map_data" / "provinces.png").exists():
                            candidates.append(gdir)

    for cand in candidates:
        if (cand / "map_data" / "provinces.png").exists() and (cand / "common" / "history" / "states" / "00_states.txt").exists():
            return cand
    raise FileNotFoundError(
        "Unable to locate map source directory with map_data/provinces.png and common/history/states/00_states.txt. "
        "Pass --source-dir or set WORLD_SOURCE_DIR."
    )


def parse_color_hex(expr: str) -> str:
    """Convert rgb / hsv / hsv360 color literal string to #rrggbb hex."""
    s = expr.split("#", 1)[0].strip()
    lower = s.lower()
    m_br = re.search(r"\{([^}]*)\}", s)
    body = m_br.group(1) if m_br else re.sub(r"^(hsv360|hsv|rgb)\b", "", s, flags=re.I)
    nums = [float(x) for x in re.findall(r"[-+]?\d*\.?\d+", body)]
    if len(nums) < 3:
        return "#8a8576"
    if lower.startswith("hsv360"):
        h = (nums[0] % 360.0) / 360.0
        sat = max(0.0, min(1.0, nums[1] / 100.0))
        val = max(0.0, min(1.0, nums[2] / 100.0))
        r, g, b = colorsys.hsv_to_rgb(h, sat, val)
        return f"#{int(round(r * 255)):02x}{int(round(g * 255)):02x}{int(round(b * 255)):02x}"
    if lower.startswith("hsv"):
        h = nums[0] % 1.0
        sat = max(0.0, min(1.0, nums[1]))
        val = max(0.0, min(1.0, nums[2]))
        r, g, b = colorsys.hsv_to_rgb(h, sat, val)
        return f"#{int(round(r * 255)):02x}{int(round(g * 255)):02x}{int(round(b * 255)):02x}"
    # Bare { r g b } or rgb { r g b }
    if all(x <= 1.0 for x in nums[:3]) and "." in body:
        r, g, b = [max(0, min(255, int(round(x * 255)))) for x in nums[:3]]
    else:
        r, g, b = [max(0, min(255, int(round(x)))) for x in nums[:3]]
    return f"#{r:02x}{g:02x}{b:02x}"


# Major powers and culturally prominent 1836 regimes
FEATURED_MAJORS = {
    "GBR", "FRA", "PRU", "AUS", "RUS", "CHI", "USA", "TUR",
    "SPA", "POR", "NET", "BEL", "SWE", "DEN", "SAR", "SIC", "PAP",
    "BIC", "BRZ", "MEX", "JAP", "KOR", "EGY", "PER", "SIA", "DAI",
    "ARG", "CHL", "CLM", "UCA", "BAV", "HAN", "SAX", "SWI", "GRE",
    "SER", "WAL", "MOL", "PAN", "DEI", "PHI", "ONT", "QUE", "HBC",
    "NSW", "SAF", "ETH", "SOK", "MOR", "ZUL",
}

COUNTRY_NAME_OVERRIDES = {
    "CHI": "大清",
    "TUR": "奥斯曼帝国",
    "BIC": "东印度公司",
    "GBR": "大不列颠",
    "FRA": "法兰西",
    "PRU": "普鲁士",
    "AUS": "奥地利",
    "RUS": "俄罗斯",
    "USA": "美利坚",
    "SAR": "撒丁-皮埃蒙特",
    "PAP": "教宗国",
    "JAP": "日本幕府",
    "KOR": "朝鲜",
    "ONT": "上加拿大",
    "QUE": "下加拿大",
    "ORG": "英属哥伦比亚",
    "HBC": "哈得孙湾公司",
    "ALK": "俄美公司",
    "SAF": "开普殖民地",
    "NSW": "新南威尔士",
    "DEI": "荷属东印度",
    "BRA": "布伦瑞克",
    "BRZ": "巴西",
    "CLM": "新格拉纳达",
    "NPU": "北秘鲁",
    "SPU": "南秘鲁",
    "IQU": "伊基查",
    "KAB": "喀布尔",
    "KAN": "坎大哈",
    "HER": "赫拉特",
    "SHW": "绍阿",
    "BGM": "贝格姆德尔",
    "TGR": "提格雷",
    "GJM": "戈贾姆",
    "UCA": "中美洲联邦",
}

TAG_SHORT_ZH = {
    "GBR": "英", "FRA": "法", "PRU": "普", "AUS": "奥", "RUS": "俄", "CHI": "清",
    "USA": "美", "TUR": "奥斯曼", "SPA": "西", "POR": "葡", "NET": "荷", "DEN": "丹",
    "SWE": "瑞", "NOR": "挪", "BIC": "东印", "BRZ": "巴", "MEX": "墨", "HBC": "哈湾",
    "ALK": "俄美",
    "ONT": "上加", "QUE": "下加", "ORG": "英哥", "SAF": "开普", "DEI": "荷印", "EGY": "埃", "PER": "波",
    "PAN": "旁", "SIN": "信", "KAL": "卡", "AFG": "阿", "KAB": "喀", "ARG": "阿",
    "CHL": "智", "BOL": "玻", "NPU": "北秘", "SPU": "南秘", "CLM": "新格", "VEN": "委",
    "BAV": "巴伐", "HAN": "汉诺", "SAX": "萨克", "WUR": "符腾", "BAD": "巴登", "HES": "黑森",
    "HEK": "卡塞尔", "OLD": "奥登", "SAR": "撒丁", "SIC": "西西里", "PAP": "教宗", "TUS": "托斯",
    "MOD": "摩德", "PAR": "帕尔", "LUC": "卢卡", "GRE": "希", "SER": "塞", "WAL": "瓦",
    "MOL": "摩", "SWI": "瑞", "OMA": "阿曼", "YEM": "也门", "ZAN": "桑", "ETH": "埃塞",
    "SOK": "索", "MOR": "摩洛", "ALD": "阿", "TUN": "突", "TRI": "的",
}

REGION_CITY_OVERRIDES = {
    "STATE_ALASKA__ALK": "新阿尔汉格尔斯克",
}

# Migrate curated scenario tags from earlier script drafts to official 1836 tags
CURATED_TAG_MIGRATIONS = {
    "BRA": "BRZ",
    "BRUWD": "BRA",
    "EIC": "BIC",
    "CAF": "UCA",
    "NGD": "CLM",
    "WAC": "WAL",
    "SIH": "PAN",
    "HKA": "HEK",
    "PARM": "PRM",
    "TRP": "TRI",
    "OUD": "AWA",
    "BDA": "BAR",
    "CAP": "SAF",
    "CAN": "ONT",
    "AFG": "KAB",
    "ETH": "BGM",
    "PEU": "NPU",
    "WALD": "WLD",
    "MON": "MNT",
}

CONTINENT_BY_FILE = {
    "00_west_europe.txt": "europe",
    "01_south_europe.txt": "europe",
    "02_east_europe.txt": "europe",
    "03_north_africa.txt": "mideast_africa",
    "04_subsaharan_africa.txt": "mideast_africa",
    "05_north_america.txt": "americas",
    "06_central_america.txt": "americas",
    "07_south_america.txt": "americas",
    "08_middle_east.txt": "mideast_africa",
    "09_central_asia.txt": "asia",
    "10_india.txt": "asia",
    "11_east_asia.txt": "asia",
    "12_indonesia.txt": "asia",
    "13_australasia.txt": "asia",
    "14_siberia.txt": "asia",
    "15_russia.txt": "europe",
}

CONTINENT_ZH = {
    "europe": "欧洲",
    "mideast_africa": "中东与非洲",
    "asia": "亚洲与大洋洲",
    "americas": "美洲",
}

TERRAIN_ZH = {
    "plains": "平原",
    "farmlands": "耕地",
    "forest": "森林",
    "hills": "丘陵",
    "mountains": "高山",
    "desert": "荒漠",
    "savanna": "稀树草原",
    "jungle": "雨林",
    "tundra": "冻原",
    "wetlands": "湿地",
    "snow": "雪原",
    "lakes": "湖泊",
}

RESOURCE_TO_ZH = {
    "building_coal_mine": "煤炭",
    "building_oil_rig": "石油",
    "bg_coal_mining": "煤炭",
    "bg_oil_extraction": "石油",
    "building_iron_mine": "铁矿",
    "building_copper_mine": "铁矿",
    "building_lead_mine": "铁矿",
    "building_sulfur_mine": "铁矿",
    "building_gold_mine": "黄金",
    "building_gold_field": "黄金",
    "building_silver_mine": "白银",
    "bg_iron_mining": "铁矿",
    "building_logging_camp": "木材",
    "building_rubber_plantation": "橡胶",
    "bg_logging": "木材",
    "bg_rubber": "橡胶",
    "building_fishing_wharf": "港口",
    "building_whaling_station": "港口",
    "bg_fishing": "港口",
    "building_silk_plantation": "丝绸",
    "building_tea_plantation": "丝绸",
    "building_dye_plantation": "丝绸",
    "bg_silk_plantations": "丝绸",
    "building_cotton_plantation": "棉花",
    "building_sugar_plantation": "棉花",
    "building_coffee_plantation": "棉花",
    "building_tobacco_plantation": "棉花",
    "bg_cotton_plantations": "棉花",
    "building_opium_plantation": "谷物",
    "building_vineyard": "谷物",
    "building_banana_plantation": "谷物",
    "building_wheat_farm": "谷物",
    "building_rye_farm": "谷物",
    "building_rice_farm": "谷物",
    "building_maize_farm": "谷物",
    "building_millet_farm": "谷物",
    "building_livestock_ranch": "谷物",
}

RESOURCE_PRIORITY = [
    "白银", "黄金", "煤炭", "铁矿", "石油", "橡胶", "丝绸", "棉花", "木材", "港口", "谷物",
]

BUILDING_MAP = {
    "building_wheat_farm": "farm",
    "building_rye_farm": "rye_farm",
    "building_rice_farm": "rice_farm",
    "building_maize_farm": "maize_farm",
    "building_millet_farm": "millet_farm",
    "building_livestock_ranch": "ranch",
    "building_banana_plantation": "banana_plantation",
    "building_vineyard": "vineyard",
    "building_sugar_plantation": "sugar_plantation",
    "building_coffee_plantation": "coffee_plantation",
    "building_tea_plantation": "tea_plantation",
    "building_tobacco_plantation": "tobacco_plantation",
    "building_dye_plantation": "dye_plantation",
    "building_silk_plantation": "silk_plantation",
    "building_opium_plantation": "opium_plantation",
    "building_rubber_plantation": "rubber_plantation",
    "building_cotton_plantation": "cotton",
    "building_logging_camp": "logging",
    "building_fishing_wharf": "fishing",
    "building_whaling_station": "whaling",
    "building_coal_mine": "coal",
    "building_iron_mine": "iron",
    "building_copper_mine": "copper",
    "building_lead_mine": "lead_mine",
    "building_sulfur_mine": "sulfur_mine",
    "building_gold_mine": "gold_mine",
    "building_gold_field": "gold_fields",
    "building_silver_mine": "silver_mine",
    "building_oil_rig": "oil_well",
    "building_tooling_workshop": "tools",
    "building_textile_mill": "textile",
    "building_steel_mill": "steel",
    "building_motor_industry": "engines",
    "building_arms_industry": "arms",
    "building_artillery_foundry": "artillery_factory",
    "building_munition_plant": "ammunition_factory",
    "building_shipyard": "shipyard",
    "building_railway": "rail",
    "building_port": "port",
    "building_trade_center": "trade_center",
    "building_construction_sector": "construction",
    "building_glassworks": "glassworks",
    "building_paper_mill": "paper_mill",
    "building_furniture_manufactory": "furniture_workshop",
    "building_food_industry": "food_industries",
    "building_chemical_plant": "chemical_plant",
    "building_explosives_factory": "explosives_factory",
    "building_university": "university",
    "building_government_administration": "government_admin",
    "building_barrack": "barracks",
    "building_naval_base": "naval_base",
    "building_naval_administration": "naval_base",
    "building_naval_fortification": "naval_base",
    "building_art_academy": "arts_academy",
}

LAW_MAP = {
    # Governance
    "law_monarchy": "monarchy",
    "law_presidential_republic": "presidential_republic",
    "law_parliamentary_republic": "governance",
    "law_theocracy": "theocracy",
    "law_chiefdom": "monarchy",
    # Distribution of power
    "law_autocracy": "autocracy",
    "law_oligarchy": "oligarchy",
    "law_elder_council": "oligarchy",
    "law_landed_voting": "landed_voting",
    "law_wealth_voting": "wealth_voting",
    "law_census_voting": "wealth_voting",
    "law_universal_suffrage": "suffrage",
    # Citizenship
    "law_national_supremacy": "national_supremacy",
    "law_subjecthood": "national_supremacy",
    "law_ethnostate": "national_supremacy",
    "law_racial_segregation": "racial_segregation",
    "law_cultural_exclusion": "racial_segregation",
    "law_multicultural": "citizenship",
    # Church & State
    "law_state_religion": "state_religion",
    "law_freedom_of_conscience": "freedom_of_conscience",
    "law_total_separation": "church",
    "law_state_atheism": "church",
    # Bureaucracy
    "law_hereditary_bureaucrats": "hereditary_bureaucrats",
    "law_appointed_bureaucrats": "civil_service",
    "law_elected_bureaucrats": "civil_service",
    # Army
    "law_peasant_levies": "peasant_levies",
    "law_national_militia": "national_militia",
    "law_professional_army": "army",
    "law_mass_conscription": "army",
    # Economic system
    "law_traditionalism": "traditionalism",
    "law_agrarianism": "agrarianism",
    "law_interventionism": "interventionism",
    "law_laissez_faire": "investment",
    # Trade
    "law_mercantilism": "mercantilism",
    "law_protectionism": "protectionism",
    "law_free_trade": "free_trade",
    "law_isolationism": "isolationism",
    # Taxation
    "law_land_based_taxation": "land_tax",
    "law_consumption_based_taxation": "land_tax",
    "law_per_capita_based_taxation": "per_capita_tax",
    "law_proportional_taxation": "taxation",
    "law_graduated_taxation": "taxation",
    # Land reform
    "law_serfdom": "serfdom",
    "law_tenant_farmers": "tenant_farmers",
    "law_homesteading": "land_reform",
    "law_commercialized_agriculture": "land_reform",
    # Colonization
    "law_no_colonial_affairs": "no_colonial_affairs",
    "law_frontier_colonization": "frontier_colonization",
    "law_colonial_resettlement": "colonization",
    "law_colonial_exploitation": "colonial_exploitation",
    # Policing
    "law_no_police": "no_police",
    "law_local_police": "local_police",
    "law_dedicated_police": "police",
    "law_militarized_police": "militarized_police",
    # Education
    "law_no_schools": "no_schools",
    "law_religious_schools": "church_schools",
    "law_public_schools": "schools",
    "law_private_schools": "schools",
    # Health
    "law_no_health_system": "no_health",
    "law_charitable_health_system": "charity_hospitals",
    "law_public_health_insurance": "health",
    "law_private_health_insurance": "health",
    # Free speech
    "law_censorship": "state_censorship",
    "law_outlawed_dissent": "state_censorship",
    "law_right_of_assembly": "censorship",
    "law_protected_speech": "censorship",
    # Labor rights
    "law_no_workers_rights": "no_workers_protections",
    "law_regulatory_bodies": "labor",
    "law_worker_protections": "labor",
    # Women's rights
    "law_legal_guardianship": "legal_guardianship",
    "law_propertied_women": "legal_guardianship",
    "law_women_own_property": "rights_of_women",
    "law_womens_suffrage": "rights_of_women",
    # Welfare
    "law_no_social_security": "no_welfare",
    "law_poor_laws": "poor_laws",
    "law_wage_subsidies": "welfare",
    "law_old_age_pension": "welfare",
    # Migration
    "law_closed_borders": "closed_borders",
    "law_migration_controls": "closed_borders",
    "law_no_migration_controls": "migration",
    # Slavery
    "law_slave_trade": "slave_trade",
    "law_debt_slavery": "legacy_slavery",
    "law_legacy_slavery": "legacy_slavery",
    "law_colonial_slavery": "legacy_slavery",
    "law_slavery_banned": "abolition",
}

TECH_TIER_MAP = {
    1: ["education", "mechanization", "railways", "nationalism", "atmospheric_engine", "stock_exchange", "romanticism", "empiricism"],
    2: ["education", "mechanization", "nationalism", "atmospheric_engine", "empiricism"],
    3: ["education", "nationalism", "empiricism"],
    4: ["education"],
    5: [],
    6: [],
    7: [],
}

TECH_ID_MAP = {
    "railways": "railways",
    "atmospheric_engine": "atmospheric_engine",
    "empiricism": "empiricism",
    "stock_exchange": "stock_exchange",
    "banking": "central_banking",
    "line_infantry": "line_infantry",
    "quinine": "quinine",
    "human_rights": "human_rights",
    "mass_communication": "mass_communication",
    "academia": "education",
    "romanticism": "romanticism",
    "urban_planning": "urbanization",
    "mechanized_farming": "mechanization",
}


# Strategic Victoria 3 province-level partitions inside large states to support
# 20th/21st-century border splits (DMZ, Oder-Neisse, Kaliningrad, Israel/Palestine,
# Golan/Hatay, Kashmir LoC/LAC, Punjab, Donbas/Transnistria/Budjak, Sakhalin/Kurils,
# Outer Manchuria, Ulster, Trieste, Cyprus, Sudan/South Sudan, Somalia/Djibouti, etc.)
# while preserving primary STATE_* region IDs for 1836 & regression compatibility.
MODERN_STATE_PARTITIONS = {
    "STATE_SEOUL": [
        ("gangwon_north", "江原北界", {0xE0D3E4, 0x709080, 0x71770E}),
    ],
    "STATE_SARIWON": [
        ("south_dmz", "三八线南缘", {0x92D8ED}),
    ],
    "STATE_POMERANIA": [
        ("vorpommern", "前波美拉尼亚", lambda lon, lat, h: lon < 14.35),
    ],
    "STATE_BRANDENBURG": [
        ("neumark", "诺伊马克", lambda lon, lat, h: lon >= 14.75),
    ],
    "STATE_LOWER_SILESIA": [
        ("lausitz", "西劳西茨", lambda lon, lat, h: lon < 14.95),
    ],
    "STATE_EAST_PRUSSIA": [
        ("memel", "梅梅尔", lambda lon, lat, h: lat >= 48.20),
        ("kaliningrad", "加里宁格勒", lambda lon, lat, h: 47.55 <= lat < 48.20),
    ],
    "STATE_SCHLESWIG_HOLSTEIN": [
        ("north", "北石勒苏益格", lambda lon, lat, h: lat >= 48.00),
    ],
    "STATE_ELBE": [
        ("altmark", "阿尔特马克", lambda lon, lat, h: lon >= 10.40),
    ],
    "STATE_SAXONY": [
        ("thuringia", "图林根", lambda lon, lat, h: lon < 11.60),
    ],
    "STATE_ALSACE_LORRAINE": [
        ("lorraine", "摩泽尔洛林", lambda lon, lat, h: lon < 7.05),
    ],
    "STATE_ISTRIA": [
        ("trieste", "的里雅斯特", {0x108021}),
    ],
    "STATE_TYROL": [
        ("trentino", "特伦蒂诺", {0xF0E0C0, 0xF061C0}),
    ],
    "STATE_ULSTER": [
        ("donegal", "多尼戈尔", lambda lon, lat, h: lon < -7.45),
    ],
    "STATE_PALESTINE": [
        ("gaza", "加沙地带", {0x136A0C}),
        ("west_bank", "约旦河西岸", {0xC9CBC0, 0xE05060, 0x0EC997}),
    ],
    "STATE_SYRIA": [
        ("golan", "戈兰高地", {0xE011E0}),
    ],
    "STATE_ALEPPO": [
        ("hatay", "哈塔伊", {0xE01160}),
    ],
    "STATE_CYPRUS": [
        ("north", "北塞浦路斯", {0x40B020}),
    ],
    "STATE_KASHMIR": [
        ("gilgit_azad", "吉尔吉特-克什米尔", lambda lon, lat, h: lon < 74.85),
        ("aksai_chin", "阿克赛钦", lambda lon, lat, h: lon >= 78.20),
        ("ladakh", "拉达克", lambda lon, lat, h: 76.90 <= lon < 78.20),
    ],
    "STATE_PUNJAB": [
        ("east", "东旁遮普", lambda lon, lat, h: lon >= 74.05),
    ],
    "STATE_EAST_BENGAL": [
        ("chittagong", "吉大港山地", lambda lon, lat, h: lon >= 91.50),
    ],
    "STATE_WEST_BENGAL": [
        ("siliguri", "北孟加拉走廊", lambda lon, lat, h: lat >= 13.50),
    ],
    "STATE_ASSAM": [
        ("arunachal", "藏南", lambda lon, lat, h: lat >= 14.00 and lon >= 93.30),
    ],
    "STATE_CHERSON": [
        ("left_bank", "赫尔松左岸", lambda lon, lat, h: lon >= 33.00),
    ],
    "STATE_KHARKOV": [
        ("donbas", "顿巴斯", lambda lon, lat, h: lon >= 37.10),
    ],
    "STATE_CRIMEA": [
        ("sevastopol", "塞瓦斯托波尔", {0xB0DFDF}),
    ],
    "STATE_BESSARABIA": [
        ("budjak", "布贾克", lambda lon, lat, h: lat < 37.10),
        ("transnistria", "德涅斯特左岸", {0x53D7E0, 0x8ACA9B, 0xFC9EFE, 0x1E1DEF}),
    ],
    "STATE_EAST_GALICIA": [
        ("bukovina_north", "北布科维纳", lambda lon, lat, h: lat < 40.30),
    ],
    "STATE_SAKHALIN": [
        ("south", "南库页岛", lambda lon, lat, h: lon < 145.50 and lat < 42.25),
        ("south_kurils", "南千岛(北方四岛)", lambda lon, lat, h: 145.50 <= lon < 147.50),
        ("kurils", "千岛群岛", lambda lon, lat, h: lon >= 147.50),
    ],
    "STATE_OUTER_MANCHURIA": [
        ("primorye", "滨海(海参崴)", lambda lon, lat, h: lat < 36.20),
    ],
    "STATE_GUANGDONG": [
        ("hainan", "海南", lambda lon, lat, h: lat < 7.80),
    ],
    "STATE_ERITREA": [
        ("djibouti", "吉布提", lambda lon, lat, h: lon >= 42.00 and lat < 0.10),
    ],
    "STATE_SOMALILAND": [
        ("south", "南索马里", lambda lon, lat, h: lat < -5.20),
    ],
    "STATE_BLUE_NILE": [
        ("south_sudan", "上尼罗", lambda lon, lat, h: lat < -0.50),
    ],
    "STATE_KORDOFAN": [
        ("south_sudan", "加扎勒河", lambda lon, lat, h: lat < -0.90),
    ],
    "STATE_BOSNIA": [
        ("srpska", "塞族波斯尼亚东缘", lambda lon, lat, h: lon >= 18.25 and lat >= 33.80),
    ],
}

# Reassign individual Victoria 3 province hexes to a more appropriate parent state_region
# before partitioning/instancing (empty: 0xB03161 Hong Kong already belongs to STATE_SHAOZHOU).
PROVINCE_STATE_REASSIGN: dict[int, str] = {}
