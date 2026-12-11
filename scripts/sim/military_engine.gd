extends RefCounted
## Military engine: historical commanders & rulers, army/fleet formations, A* land & sea pathfinding, frontline battles, and naval missions.

const Data = preload("res://scripts/game_data.gd")
const ProvinceAtlas = preload("res://scripts/data/province_atlas.gd")

const SEA_NODES := {
	"nyc": Vector2(-72.82, 29.84),
	"carib": Vector2(-78.17, 4.27),
	"mid_atl": Vector2(-34.11, 24.67),
	"channel": Vector2(-4.14, 40.95),
	"north_sea": Vector2(2.95, 48.53),
	"baltic": Vector2(19.28, 51.96),
	"gibraltar": Vector2(-6.56, 23.77),
	"med_mid": Vector2(14.42, 23.72),
	"suez": Vector2(32.39, 19.73),
	"aden": Vector2(45.93, -1.15),
	"pernambuco": Vector2(-34.14, -23.18),
	"rio": Vector2(-39.25, -36.71),
	"cape_town": Vector2(18.12, -50.16),
	"horn": Vector2(-66.49, -73.22),
	"valparaiso": Vector2(-73.08, -40.69),
	"san_fran": Vector2(-125.28, 28.8),
	"hawaii": Vector2(-157.76, 5.23),
	"madagascar": Vector2(48.15, -37.76),
	"bombay": Vector2(71.62, 6.0),
	"malacca": Vector2(100.56, -10.02),
	"canton": Vector2(114.19, 7.71),
	"yokohama": Vector2(141.98, 23.82),
	"panama": Vector2(-80.36, -3.15),
	"finisterre": Vector2(-12.5, 32.5),
	"ceylon": Vector2(80.5, -6.5),
	"singapore": Vector2(106.5, -13.5),
	"indochina_offshore": Vector2(112.5, -5.0),
}

const SEA_EDGES := [
	["nyc", "mid_atl"], ["mid_atl", "channel"], ["channel", "north_sea"], ["north_sea", "baltic"],
	["channel", "finisterre"], ["finisterre", "gibraltar"], ["gibraltar", "med_mid"],
	["nyc", "carib"], ["carib", "mid_atl"], ["carib", "pernambuco"], ["pernambuco", "rio"],
	["pernambuco", "cape_town"], ["mid_atl", "cape_town"], ["rio", "horn"], ["horn", "valparaiso"],
	["valparaiso", "san_fran"], ["san_fran", "hawaii"], ["hawaii", "yokohama"],
	["cape_town", "madagascar"], ["madagascar", "aden"], ["madagascar", "bombay"],
	["aden", "bombay"], ["bombay", "ceylon"], ["ceylon", "malacca"],
	["malacca", "singapore"], ["singapore", "indochina_offshore"], ["indochina_offshore", "canton"],
	["canton", "yokohama"],
]

const SUEZ_EDGES := [["med_mid", "suez"], ["suez", "aden"]]
const PANAMA_EDGES := [["carib", "panama"], ["panama", "valparaiso"]]

const COUNTRY_SEA_PORTS := {
	"USA": "nyc", "ONT": "nyc", "QUE": "nyc", "NBS": "nyc", "HBC": "nyc",
	"GBR": "channel", "FRA": "channel", "BEL": "channel",
	"PRU": "baltic", "RUS": "baltic", "SWE": "baltic", "FIN": "baltic", "KRA": "baltic",
	"NET": "north_sea", "DEN": "north_sea", "NOR": "north_sea", "HAN": "north_sea", "HAM": "north_sea", "BRE": "north_sea", "LUB": "north_sea", "OLD": "north_sea", "MEC": "north_sea",
	"SPA": "gibraltar", "POR": "gibraltar", "MOR": "gibraltar",
	"AUS": "med_mid", "TUR": "med_mid", "SAR": "med_mid", "SIC": "med_mid", "PAP": "med_mid", "TUS": "med_mid", "MOD": "med_mid", "LUC": "med_mid", "GRE": "med_mid", "ION": "med_mid", "SER": "med_mid", "WAL": "med_mid", "MOL": "med_mid", "EGY": "med_mid", "TUN": "med_mid", "CON": "med_mid", "TRI": "med_mid",
	"BRZ": "rio", "ARG": "rio", "URU": "rio", "PAR": "rio",
	"MEX": "carib", "CLM": "carib", "TEX": "carib", "VNZ": "carib", "HAI": "carib", "UCA": "carib", "CUB": "carib",
	"CHL": "valparaiso", "NPU": "valparaiso", "SPU": "valparaiso", "BOL": "valparaiso", "ECU": "valparaiso",
	"SAF": "cape_town", "ZUL": "cape_town", "ASH": "cape_town", "BEN": "cape_town", "OYO": "cape_town", "TRN": "cape_town", "ORA": "cape_town",
	"OMA": "aden", "LAH": "aden", "ZAI": "aden", "KAT": "aden", "MAH": "aden", "SHW": "aden", "GJM": "aden", "BGM": "aden", "MAD": "madagascar",
	"BIC": "bombay", "PER": "bombay", "PAN": "bombay", "MYS": "bombay", "HYD": "bombay", "TRA": "bombay", "SIN": "bombay", "AWA": "bombay", "GWA": "bombay", "IND": "bombay", "NAG": "bombay", "KAB": "bombay", "HER": "bombay",
	"SIA": "malacca", "DEI": "malacca", "BUR": "malacca", "JOH": "malacca", "CAM": "malacca", "BRU": "malacca", "ACE": "malacca",
	"CHI": "canton", "DAI": "canton", "PHI": "canton", "RYU": "canton",
	"JAP": "yokohama", "KOR": "yokohama",
	"ALK": "san_fran", "NSW": "hawaii", "TAS": "hawaii", "HAW": "hawaii",
}

# 仅保留真正狭窄的近岸渡口海峡（<25km）；宽阔海域（英吉利海峡、朝鲜海峡、台湾海峡、直布罗陀、马六甲、曼德海峡等）
# 必须动用真实海军舰队跨海航渡与两栖登陆，禁止陆军徒步踏海！
const STRAIT_CROSSINGS := [
	["STATE_ZEALAND", "STATE_SCANIA"],
	["STATE_ZEALAND", "STATE_JUTLAND"],
	["STATE_EASTERN_THRACE", "STATE_HUDAVENDIGAR"],
	["STATE_CALABRIA", "STATE_SICILY"],
	["STATE_KYUSHU", "STATE_CHUGOKU"],
	["STATE_SHIKOKU", "STATE_CHUGOKU"],
	["STATE_SHIKOKU", "STATE_KANSAI"],
	["STATE_GUANGDONG__hainan__CHI", "STATE_GUANGDONG__CHI"],
	["STATE_CEYLON__GBR", "STATE_MADRAS__DEN"],
]

const UNIT_SPECS := {
	"infantry": {"name": "线列/近代步兵", "offense": 18.0, "defense": 22.0, "morale": 1.0, "speed": 1.0, "cost": 3500},
	"artillery": {"name": "野战重炮兵", "offense": 30.0, "defense": 14.0, "morale": 0.9, "speed": 0.85, "cost": 5500},
	"cavalry": {"name": "机动骑兵侦察", "offense": 20.0, "defense": 14.0, "morale": 1.05, "speed": 1.30, "cost": 4500},
	"frigates": {"name": "蒸汽护卫舰", "offense": 16.0, "defense": 16.0, "convoy": 1.2, "cost": 5000},
	"ironclads": {"name": "铁甲主力战舰", "offense": 32.0, "defense": 30.0, "convoy": 1.5, "cost": 8500},
}

const TERRAIN_COMBAT := {
	"平原": {"width": 30, "def_mod": 1.00, "move": 1.00},
	"农田": {"width": 28, "def_mod": 1.04, "move": 1.00},
	"森林": {"width": 22, "def_mod": 1.16, "move": 0.82},
	"沙漠": {"width": 24, "def_mod": 0.96, "move": 0.78},
	"丘陵": {"width": 18, "def_mod": 1.24, "move": 0.74},
	"山地": {"width": 12, "def_mod": 1.38, "move": 0.62},
	"高原": {"width": 14, "def_mod": 1.32, "move": 0.66},
	"丛林": {"width": 14, "def_mod": 1.28, "move": 0.65},
}

# 行军日历：每一跳(相邻州/海域节点)都必须消耗真实天数，军团不会瞬间抵达。
# 天数由地形通行度、部队速度、铁路与道路政令共同修正。
const MARCH_BASE_DAYS := 14.0
const MARCH_MIN_DAYS := 5.0
const MARCH_MAX_DAYS := 34.0
const SEA_TRANSPORT_BASE_DAYS := 28.0
const SEA_TRANSPORT_MAX_DAYS := 150.0
const FLEET_BASE_DAYS := 11.0
const FLEET_MIN_DAYS := 5.0
const FLEET_MAX_DAYS := 28.0

const FLEET_MISSIONS := {
	"patrol": {"name": "近海巡航护卫", "short": "巡航", "desc": "拦截敌方破交舰队，保障领海通行顺畅。"},
	"escort_convoys": {"name": "护航贸易船队", "short": "护航", "desc": "抵消封锁惩戒并保护跨洋贸易船队配额。"},
	"raid_convoys": {"name": "海上破交袭扰", "short": "破交", "desc": "袭击敌国海运商船，压低敌方补给与战意。"},
	"blockade": {"name": "沿海港湾封锁", "short": "封锁", "desc": "封锁敌方港口节点，提升海上封锁优势并压低敌战分。"},
	"naval_invasion": {"name": "两栖登陆突击", "short": "登陆", "desc": "护送远征兵力跨越海域抢滩敌方沿海州。"},
}

# ---- 兵源守恒（任务#10）：每个营 1000 人；sim.manpower_pool 以"人"为单位。 ----
const MANPOWER_PER_BATTALION := 1000.0
const RECRUIT_MANPOWER := {"army": 4000.0, "navy": 0.0}
const PERSONS_PER_POP_M := 1000000.0


# 征募批次的人力成本（人），供 simulation._apply_recruitment / expand_army 接线调用。
static func recruitment_manpower_cost(kind: String) -> float:
	return float(RECRUIT_MANPOWER.get(kind, 0.0))


# 从兵源池抽取 persons 人；不足返回 false 且不产生任何副作用。
static func consume_manpower(sim, persons: float) -> bool:
	if not is_finite(persons) or persons < 0.0:
		return false
	if persons == 0.0:
		return true
	var pool_v = sim.get("manpower_pool")
	if pool_v == null:
		# 兼容没有兵源字段的旧对象（正式 Simulation 恒有该字段）。
		return true
	if float(pool_v) < persons:
		return false
	sim.manpower_pool = float(pool_v) - persons
	return true


# 战争死亡（人）：永久扣兵源池，并按军团驻地实力比例扣地区 pop_m 与全国人口（百万）。
# 驻地未建档的份额按各建档地区人口比例分摊，保证 sum(pop_m) 与 population 同步守恒。
static func return_casualties(sim, persons: float) -> void:
	if not is_finite(persons) or persons <= 0.0:
		return
	var pool_v = sim.get("manpower_pool")
	if pool_v != null:
		sim.manpower_pool = maxf(0.0, float(pool_v) - persons)
	var loss_m: float = persons / PERSONS_PER_POP_M
	var rp_v = sim.get("region_pops")
	if rp_v != null and not (rp_v as Dictionary).is_empty():
		var rp: Dictionary = rp_v
		var weights: Dictionary = {}
		var total_w := 0.0
		for a in sim.armies:
			var rid_a: String = str(a.get("state", ""))
			if rid_a == "":
				continue
			var w: float = maxf(1.0, float(a.get("strength", 0.0)))
			weights[rid_a] = float(weights.get(rid_a, 0.0)) + w
			total_w += w
		var remaining: float = loss_m
		if total_w > 0.0:
			for rid_w in weights:
				if not rp.has(rid_w):
					continue
				remaining -= _drain_region_pop(rp, str(rid_w), loss_m * float(weights[rid_w]) / total_w)
		if remaining > 1e-12:
			var tot_pm := 0.0
			for rid_p in rp:
				tot_pm += maxf(0.0, float(rp[rid_p].get("pop_m", 0.0)))
			if tot_pm > 0.0:
				for rid_p2 in rp:
					var pm2: float = maxf(0.0, float(rp[rid_p2].get("pop_m", 0.0)))
					if pm2 > 0.0:
						_drain_region_pop(rp, str(rid_p2), remaining * pm2 / tot_pm)
	sim.population = maxf(0.0, float(sim.population) - loss_m)


static func _drain_region_pop(rp: Dictionary, rid: String, loss_m: float) -> float:
	var rec: Dictionary = rp[rid]
	var old: float = maxf(0.0, float(rec.get("pop_m", 0.0)))
	var new_pm: float = maxf(minf(0.01, old), old - loss_m)
	rec["pop_m"] = new_pm
	return old - new_pm


static func _supply_friendlies(sim) -> Array:
	var friendlies: Array = [sim.player]
	for cid_al in sim.alliances:
		friendlies.append(str(cid_al))
	for cid_dp in sim.defensive_pacts:
		friendlies.append(str(cid_dp))
	for cid_sub in sim.subject_ids():
		friendlies.append(str(cid_sub))
	return friendlies


# 前线战力：只统计实际位于目标国控制州、或位于与目标州陆路相邻的己方/盟国控制州的军团。
# 行军中的军团按其当前驻地（最近一次抵达的州）计入；garrison 姿态不参与前线。
# strength/battalions/offense/defense 均含补给折扣；morale 按原始实力加权平均。
# 军团是否位于前线：驻扎在敌方地区，或驻扎在与敌方地区接壤的己方/盟友地区。
# 主战斗与占领(front_line_strength)共用同一门控，保证两套口径一致。
static func _army_at_front(sim, rid_a: String, enemy_regions: Dictionary, friendlies: Array) -> bool:
	if enemy_regions.has(rid_a):
		return true
	if str(sim.owners.get(rid_a, "")) in friendlies:
		for nb in _build_land_neighbors(sim, rid_a):
			if enemy_regions.has(str(nb)):
				return true
	return false


static func front_line_strength(sim, target_cid: String) -> Dictionary:
	var out := {"strength": 0.0, "battalions": 0.0, "morale": 0.0, "offense": 0.0, "defense": 0.0, "armies": 0}
	if target_cid == "" or target_cid == str(sim.player):
		return out
	var enemy_regions: Dictionary = {}
	for rid_o in sim.owners:
		if str(sim.owners[rid_o]) == target_cid:
			enemy_regions[str(rid_o)] = true
	if enemy_regions.is_empty():
		return out
	var friendlies: Array = _supply_friendlies(sim)
	var raw_total := 0.0
	var morale_sum := 0.0
	for a in sim.armies:
		if str(a.get("posture", "advance")) == "garrison":
			continue
		var rid_a: String = str(a.get("state", ""))
		if not _army_at_front(sim, rid_a, enemy_regions, friendlies):
			continue
		var sup: float = clampf(float(a.get("supplies", 1.0)), 0.0, 1.0)
		var raw: float = maxf(0.0, float(a.get("strength", 0.0)))
		var eff: float = raw * sup
		var st: Dictionary = army_combat_stats(sim, a)
		out["strength"] = float(out["strength"]) + eff
		out["battalions"] = float(out["battalions"]) + eff / MANPOWER_PER_BATTALION
		out["offense"] = float(out["offense"]) + float(st.offense) * sup
		out["defense"] = float(out["defense"]) + float(st.defense) * sup
		out["armies"] = int(out["armies"]) + 1
		raw_total += raw
		morale_sum += float(a.get("morale", 1.0)) * raw
	out["morale"] = morale_sum / raw_total if raw_total > 0.0 else 0.0
	return out


static func _default_ideology_id_for_ig(gname: String) -> String:
	match gname:
		"工业家": return "market_liberal"
		"地主": return "traditionalist"
		"知识分子": return "reformer"
		"乡村民众": return "pacifist"
		"武装力量": return "jingoist"
		"工会": return "reformer"
		"小市民": return "protectionist"
		"虔信者": return "traditionalist"
		_: return "reformer"


static func init_characters(sim) -> void:
	var cid: String = str(sim.player)
	if Data.HISTORICAL_RULERS.has(cid):
		sim.ruler = Data.HISTORICAL_RULERS[cid].duplicate(true)
	else:
		var cmeta: Dictionary = sim.countries.get(cid, {})
		var is_company: bool = str(cmeta.get("country_type", "")) == "company" or str(cmeta.get("government", "")) == "特许公司"
		var r_title: String = "公司总督" if is_company else ("总统" if "republic" in sim.passed_laws else ("最高苏维埃主席" if "council_republic" in sim.passed_laws else "国家元首"))
		var r_suffix: String = "总督" if is_company else "执政官"
		sim.ruler = {
			"id": "ruler_" + cid.to_lower(),
			"name": "%s%s" % [str(cmeta.get("name", cid)), r_suffix],
			"title": r_title,
			"ig": "工业家" if is_company else "小市民",
			"trait": "特许商贸总管" if is_company else "稳健治国",
			"ideology": "特许商贸" if is_company else "温和宪政",
			"auth_mod": 4.0,
			"leg_mod": 4,
			"pop_growth": 0.0,
		}
	if not sim.ruler.has("age"):
		sim.ruler["age"] = 34 + (absi(cid.hash()) % 22)
	if not sim.ruler.has("ideology_id"):
		sim.ruler["ideology_id"] = _default_ideology_id_for_ig(str(sim.ruler.get("ig", "小市民")))

	sim.ig_leaders = {}
	for ig_spec in Data.GROUPS:
		var gname: String = str(ig_spec.name)
		var base_ld: Dictionary = Data.HISTORICAL_IG_LEADERS.get(gname, {})
		var ld_id: String = _default_ideology_id_for_ig(gname)
		var ld_spec: Dictionary = Data.LEADER_IDEOLOGIES.get(ld_id, {})
		sim.ig_leaders[gname] = {
			"name": str(base_ld.get("name", gname + "代表")),
			"age": 35 + absi((gname + cid).hash()) % 20,
			"trait": str(base_ld.get("trait", "实用主义")),
			"ideology_id": ld_id,
			"ideology": str(ld_spec.get("name", base_ld.get("ideology", "温和派"))),
			"pop_bonus": 0.04,
		}

	sim.commanders = {}
	var gen_assigned := false
	var adm_assigned := false
	for spec in Data.HISTORICAL_COMMANDERS:
		var ctrs: Array = spec.get("countries", [])
		if cid in ctrs:
			var cmd: Dictionary = spec.duplicate(true)
			var is_first: bool = (cmd.role == "general" and not gen_assigned) or (cmd.role == "admiral" and not adm_assigned)
			cmd["recruited"] = is_first
			cmd["assigned_to"] = ("army_1" if cmd.role == "general" else "fleet_1") if is_first else ""
			if not cmd.has("age"):
				cmd["age"] = 33 + absi(str(cmd.id).hash()) % 20
			if cmd.role == "general" and is_first:
				gen_assigned = true
			elif cmd.role == "admiral" and is_first:
				adm_assigned = true
			sim.commanders[str(cmd.id)] = cmd
	if not gen_assigned:
		var g_id: String = "cmd_gen_" + cid.to_lower()
		sim.commanders[g_id] = {
			"id": g_id, "name": "%s野战参谋长" % str(sim.countries.get(cid, {}).get("name", cid)),
			"role": "general", "rank": 2, "age": 38, "countries": [cid], "trait": "常规战术统领",
			"offense": 0.14, "defense": 0.14, "morale": 0.12, "speed": 0.10, "convoy_raid": 0.0,
			"bio": "统率本国常备野战军团的核心参谋军官。", "recruited": true, "assigned_to": "army_1",
		}
	if not adm_assigned:
		var a_id: String = "cmd_adm_" + cid.to_lower()
		sim.commanders[a_id] = {
			"id": a_id, "name": "%s联合舰队提督" % str(sim.countries.get(cid, {}).get("name", cid)),
			"role": "admiral", "rank": 2, "age": 41, "countries": [cid], "trait": "海防巡弋司令",
			"offense": 0.12, "defense": 0.15, "morale": 0.12, "speed": 0.14, "convoy_raid": 0.14,
			"bio": "负责本国领海防卫与远洋护航行动的海军司令。", "recruited": true, "assigned_to": "fleet_1",
		}
	# Keep a few mercenary/volunteer historical officers in reserve pool for smaller powers
	var pool_count := 0
	for cid_k in sim.commanders:
		pool_count += 1
	if pool_count < 4:
		sim.commanders["cmd_staff_art"] = {
			"id": "cmd_staff_art", "name": "弗朗茨·炮兵参谋团", "role": "general", "rank": 1, "age": 39, "countries": [cid],
			"trait": "精准炮火校射", "offense": 0.18, "defense": 0.10, "morale": 0.10, "speed": 0.08, "convoy_raid": 0.0,
			"bio": "聘自欧陆兵学院的重炮与要塞攻防顾问团。", "recruited": false, "assigned_to": "",
		}


static func init_forces(sim) -> void:
	var cap: String = sim.capital_region()
	var total_battalions: int = maxi(4, int(sim.army))
	var first_gen := ""
	var first_adm := ""
	for cmd_id in sim.commanders:
		var cmd: Dictionary = sim.commanders[cmd_id]
		if bool(cmd.get("recruited", false)):
			if cmd.get("role", "") == "general" and str(cmd.get("assigned_to", "")) == "army_1":
				first_gen = cmd_id
			elif cmd.get("role", "") == "admiral" and str(cmd.get("assigned_to", "")) == "fleet_1":
				first_adm = cmd_id

	var inf_t0: int = maxi(0, best_unlocked_unit_tier(sim, "infantry") - 1) if best_unlocked_unit_tier(sim, "infantry") >= 1 else 0
	var art_t0: int = 0
	var cav_t0: int = 0
	var frig_t0: int = 0
	var iron_t0: int = 0
	var inf1: int = maxi(3, int(round(float(total_battalions) * 0.62)))
	var art1: int = maxi(1, int(round(float(total_battalions) * 0.22)))
	var cav1: int = maxi(0, total_battalions - inf1 - art1)
	var armies: Array = []
	if total_battalions >= 20 and sim.buildings.size() >= 3:
		var a1_inf := maxi(2, int(round(float(inf1) * 0.60)))
		var a1_art := maxi(1, int(round(float(art1) * 0.65)))
		var a1_cav := maxi(0, int(round(float(cav1) * 0.50)))
		var a1_str := float(a1_inf + a1_art + a1_cav) * 1000.0
		armies.append({
			"id": "army_1", "name": "第一主力野战军", "state": cap, "target_state": "",
			"path": [], "progress": 0.0, "commander_id": first_gen, "posture": "advance",
			"units": {"infantry": a1_inf, "artillery": a1_art, "cavalry": a1_cav},
			"unit_tiers": {"infantry": best_unlocked_unit_tier(sim, "infantry"), "artillery": best_unlocked_unit_tier(sim, "artillery"), "cavalry": best_unlocked_unit_tier(sim, "cavalry")},
			"strength": a1_str, "max_strength": a1_str, "morale": 1.0, "organization": 1.0, "supplies": 1.0,
			"mobilization_options": {"supplies_basic": true},
		})
		var sec_state: String = _pick_secondary_army_state(sim, cap)
		var a2_inf := maxi(2, inf1 - a1_inf)
		var a2_art := maxi(1, art1 - a1_art)
		var a2_cav := maxi(1, cav1 - a1_cav)
		var a2_str := float(a2_inf + a2_art + a2_cav) * 1000.0
		armies.append({
			"id": "army_2", "name": "第二机动防卫军团", "state": sec_state, "target_state": "",
			"path": [], "progress": 0.0, "commander_id": "", "posture": "defend",
			"units": {"infantry": a2_inf, "artillery": a2_art, "cavalry": a2_cav},
			"unit_tiers": {"infantry": inf_t0, "artillery": art_t0, "cavalry": cav_t0},
			"strength": a2_str, "max_strength": a2_str, "morale": 1.0, "organization": 1.0, "supplies": 1.0,
			"mobilization_options": {"supplies_basic": true},
		})
	else:
		var str1 := float(inf1 + art1 + cav1) * 1000.0
		armies.append({
			"id": "army_1", "name": "国家第一军团", "state": cap, "target_state": "",
			"path": [], "progress": 0.0, "commander_id": first_gen, "posture": "advance",
			"units": {"infantry": inf1, "artillery": art1, "cavalry": cav1},
			"unit_tiers": {"infantry": best_unlocked_unit_tier(sim, "infantry"), "artillery": best_unlocked_unit_tier(sim, "artillery"), "cavalry": best_unlocked_unit_tier(sim, "cavalry")},
			"strength": str1, "max_strength": str1, "morale": 1.0, "organization": 1.0, "supplies": 1.0,
			"mobilization_options": {"supplies_basic": true},
		})
	sim.armies = armies

	var home_coast: String = _pick_home_coastal_region(sim, cap)
	var home_node: String = str(COUNTRY_SEA_PORTS.get(sim.player, nearest_sea_node(sim, home_coast if home_coast != "" else cap)))
	var total_ships: int = maxi(2, int(sim.navy))
	var iron_cnt: int = int(floor(float(total_ships) * (0.28 if "ironclad" in sim.completed_tech else 0.10)))
	var frig_cnt: int = maxi(1, total_ships - iron_cnt)
	var f1_str := float(frig_cnt + iron_cnt) * 100.0
	var fleets: Array = [{
		"id": "fleet_1", "name": "第一主力远洋舰队", "home_region": home_coast if home_coast != "" else cap,
		"node": home_node, "target_node": "", "path": [], "progress": 0.0,
		"commander_id": first_adm, "mission": "patrol", "inv_target_region": "",
		"units": {"frigates": frig_cnt, "ironclads": iron_cnt},
		"unit_tiers": {"frigates": maxi(frig_t0, best_unlocked_unit_tier(sim, "frigates")), "ironclads": maxi(iron_t0, best_unlocked_unit_tier(sim, "ironclads"))},
		"strength": f1_str, "max_strength": f1_str, "morale": 1.0,
	}]
	sim.fleets = fleets
	sim.battles = []
	sim.naval_battles = []
	sim.region_devastation = {}


static func _pick_secondary_army_state(sim, cap: String) -> String:
	var best_rid: String = cap
	var best_score: float = -1.0
	for rid in sim.buildings:
		if rid == cap:
			continue
		var score: float = float(sim.buildings[rid].get("barracks", 0)) * 5.0 + float(sim.regions_meta.get(rid, {}).get("population", 0.1))
		if bool(sim.regions_meta.get(rid, {}).get("coastal", false)):
			score += 1.5
		if score > best_score:
			best_score = score
			best_rid = rid
	return best_rid


static func _pick_home_coastal_region(sim, cap: String) -> String:
	if bool(sim.regions_meta.get(cap, {}).get("coastal", false)):
		return cap
	var best_rid := ""
	var best_ports := -1
	for rid in sim.buildings:
		var rm: Dictionary = sim.regions_meta.get(rid, {})
		if bool(rm.get("coastal", false)):
			var sc: int = int(sim.buildings[rid].get("naval_base", 0)) * 4 + int(sim.buildings[rid].get("port", 0))
			if sc > best_ports:
				best_ports = sc
				best_rid = rid
	return best_rid


static func _wrap_dx(a: Vector2, b: Vector2) -> float:
	var dx: float = absf(a.x - b.x)
	return minf(dx, 360.0 - dx)


static func _geo_dist(a: Vector2, b: Vector2) -> float:
	return sqrt(pow(_wrap_dx(a, b), 2.0) + pow(a.y - b.y, 2.0))


static func _region_vec(sim, rid: String) -> Vector2:
	var c: Array = sim.regions_meta.get(rid, {}).get("center", [0.0, 0.0])
	return Vector2(float(c[0]) if c.size() >= 1 else 0.0, float(c[1]) if c.size() >= 2 else 0.0)


static func _build_land_neighbors(sim, rid: String) -> Array:
	if ProvinceAtlas.is_fully_impassable(rid):
		return []
	var nbrs: Array = []
	for nb in ProvinceAtlas.passable_neighbors_for_sim(sim, rid):
		var ns := str(nb)
		if sim.regions_meta.has(ns) and ns != rid and not ProvinceAtlas.is_fully_impassable(ns) and not (ns in nbrs):
			nbrs.append(ns)
	for pair in STRAIT_CROSSINGS:
		if pair[0] == rid and sim.regions_meta.has(pair[1]) and not ProvinceAtlas.is_fully_impassable(pair[1]) and not (pair[1] in nbrs):
			nbrs.append(pair[1])
		elif pair[1] == rid and sim.regions_meta.has(pair[0]) and not ProvinceAtlas.is_fully_impassable(pair[0]) and not (pair[0] in nbrs):
			nbrs.append(pair[0])
	return nbrs


static func find_land_path(sim, start_rid: String, end_rid: String, max_nodes: int = 4000, avoid: Dictionary = {}) -> Array:
	if start_rid == "" or end_rid == "" or not sim.regions_meta.has(start_rid) or not sim.regions_meta.has(end_rid):
		return []
	if start_rid == end_rid:
		return [start_rid]
	var target_pos: Vector2 = _region_vec(sim, end_rid)
	var came_from: Dictionary = {start_rid: ""}
	var g_score: Dictionary = {start_rid: 0.0}
	var open_heap: Array = [{"id": start_rid, "f": _geo_dist(_region_vec(sim, start_rid), target_pos)}]
	var closed: Dictionary = {}
	var expanded := 0

	while not open_heap.is_empty() and expanded < max_nodes:
		var best_idx := 0
		var best_f := float(open_heap[0].f)
		for i in range(1, open_heap.size()):
			var f_v: float = float(open_heap[i].f)
			if f_v < best_f:
				best_f = f_v
				best_idx = i
		var cur: String = str(open_heap[best_idx].id)
		open_heap.remove_at(best_idx)
		if cur == end_rid:
			var path: Array = []
			var step := cur
			var chain: Dictionary = {}
			while step != "" and not chain.has(step):
				chain[step] = true
				path.push_front(step)
				step = str(came_from.get(step, ""))
			if step != "":
				return []
			return path
		if closed.has(cur):
			continue
		closed[cur] = true
		expanded += 1
		var cur_pos: Vector2 = _region_vec(sim, cur)
		var cur_g: float = float(g_score[cur])

		for nxt in _build_land_neighbors(sim, cur):
			if closed.has(nxt):
				continue
			if nxt != end_rid and avoid.has(nxt):
				continue
			var rm_nxt: Dictionary = sim.regions_meta.get(nxt, {})
			var t_spec: Dictionary = TERRAIN_COMBAT.get(str(rm_nxt.get("terrain", "平原")), {"move": 1.0})
			var move_spd: float = maxf(0.45, float(t_spec.get("move", 1.0)))
			var step_cost: float = maxf(1.0, _geo_dist(cur_pos, _region_vec(sim, nxt))) / move_spd
			# Mild diplomacy preference: prefer friendly / domestic / target territory when comparable
			var owner_n: String = str(sim.owners.get(nxt, ""))
			if owner_n != "" and owner_n != sim.player and nxt != end_rid:
				if not (owner_n in sim.alliances or owner_n in sim.defensive_pacts or str(sim.conflict.state.get("target", "")) == owner_n):
					step_cost *= 1.18
			var cand_g: float = cur_g + step_cost
			if not g_score.has(nxt) or cand_g < float(g_score[nxt]):
				came_from[nxt] = cur
				g_score[nxt] = cand_g
				open_heap.append({"id": nxt, "f": cand_g + _geo_dist(_region_vec(sim, nxt), target_pos)})
	return []


static func nearest_sea_node(sim, region_id: String) -> String:
	var pos: Vector2 = _region_vec(sim, region_id)
	var best_node := "channel"
	var best_d := 1e12
	for node_id in SEA_NODES:
		var d: float = _geo_dist(pos, SEA_NODES[node_id])
		if d < best_d:
			best_d = d
			best_node = node_id
	return best_node


static func find_sea_path(start_node: String, end_node: String, suez_open: bool = false, panama_open: bool = false) -> Array:
	if not SEA_NODES.has(start_node) or not SEA_NODES.has(end_node):
		return []
	if start_node == end_node:
		return [start_node]
	var adj: Dictionary = {}
	for k in SEA_NODES:
		adj[k] = []
	for edge in SEA_EDGES:
		adj[edge[0]].append(edge[1])
		adj[edge[1]].append(edge[0])
	if suez_open:
		for edge in SUEZ_EDGES:
			adj[edge[0]].append(edge[1])
			adj[edge[1]].append(edge[0])
	if panama_open:
		for edge in PANAMA_EDGES:
			adj[edge[0]].append(edge[1])
			adj[edge[1]].append(edge[0])

	var target_pos: Vector2 = SEA_NODES[end_node]
	var came_from: Dictionary = {start_node: ""}
	var g_score: Dictionary = {start_node: 0.0}
	var open_heap: Array = [{"id": start_node, "f": _geo_dist(SEA_NODES[start_node], target_pos)}]
	var closed: Dictionary = {}

	while not open_heap.is_empty():
		var best_idx := 0
		var best_f := float(open_heap[0].f)
		for i in range(1, open_heap.size()):
			var f_v: float = float(open_heap[i].f)
			if f_v < best_f:
				best_f = f_v
				best_idx = i
		var cur: String = str(open_heap[best_idx].id)
		open_heap.remove_at(best_idx)
		if cur == end_node:
			var path: Array = []
			var step := cur
			while step != "":
				path.push_front(step)
				step = str(came_from.get(step, ""))
			return path
		if closed.has(cur):
			continue
		closed[cur] = true
		for nxt in adj.get(cur, []):
			if closed.has(nxt):
				continue
			var cand_g: float = float(g_score[cur]) + maxf(1.0, _geo_dist(SEA_NODES[cur], SEA_NODES[nxt]))
			if not g_score.has(nxt) or cand_g < float(g_score[nxt]):
				came_from[nxt] = cur
				g_score[nxt] = cand_g
				open_heap.append({"id": nxt, "f": cand_g + _geo_dist(SEA_NODES[nxt], target_pos)})
	return []


static func _find_army(sim, army_id: String) -> int:
	for i in sim.armies.size():
		if str(sim.armies[i].get("id", "")) == army_id:
			return i
	return -1


static func _find_fleet(sim, fleet_id: String) -> int:
	for i in sim.fleets.size():
		if str(sim.fleets[i].get("id", "")) == fleet_id:
			return i
	return -1


# 一跳陆路行军所需天数：地形越差、速度越慢、无铁路 → 耗时越长。
static func army_hop_days(sim, a: Dictionary, from_rid: String, to_rid: String) -> float:
	var rm_next: Dictionary = sim.regions_meta.get(to_rid, {})
	var t_spec: Dictionary = TERRAIN_COMBAT.get(str(rm_next.get("terrain", "平原")), {"move": 1.0})
	var stats: Dictionary = army_combat_stats(sim, a)
	var rail_b: float = 1.28 if ("railways" in sim.completed_tech or int(sim.buildings.get(from_rid, {}).get("rail", 0)) > 0) else 1.0
	var dec_b: float = 1.15 if ("road_maintenance" in sim.region_decrees.get(from_rid, [])) else 1.0
	var eff: float = maxf(0.35, float(t_spec.get("move", 1.0)) * float(stats.get("speed", 1.0)) * rail_b * dec_b)
	var winter: float = float(sim.cold_level()) if sim.has_method("cold_level") else 0.0
	var ph: float = float(sim.season_phase()) if sim.has_method("season_phase") else 0.0
	var seasonal: float = clampf((1.0 + cos(ph * TAU)) * 0.5, 0.0, 1.0)
	var slow: float = 1.0 + maxf(winter * 0.28, seasonal * 0.13)
	return clampf((MARCH_BASE_DAYS / eff) * slow, MARCH_MIN_DAYS, MARCH_MAX_DAYS * 1.3)


# 跨洋航渡按两州经纬度距离估算天数，避免过去"一跳即达"的瞬移观感。
static func sea_transport_days(sim, from_rid: String, to_rid: String) -> float:
	var c1: Array = sim.regions_meta.get(from_rid, {}).get("center", [0.0, 0.0])
	var c2: Array = sim.regions_meta.get(to_rid, {}).get("center", [0.0, 0.0])
	var lon1: float = float(c1[0]) if c1.size() > 0 else 0.0
	var lat1: float = float(c1[1]) if c1.size() > 1 else 0.0
	var lon2: float = float(c2[0]) if c2.size() > 0 else 0.0
	var lat2: float = float(c2[1]) if c2.size() > 1 else 0.0
	var dx: float = absf(lon2 - lon1)
	if dx > 180.0:
		dx = 360.0 - dx
	var dy: float = absf(lat2 - lat1)
	var dist: float = sqrt(dx * dx + dy * dy * 2.0)
	return clampf(SEA_TRANSPORT_BASE_DAYS + dist * 0.85, SEA_TRANSPORT_BASE_DAYS, SEA_TRANSPORT_MAX_DAYS)


static func fleet_hop_days(sim) -> float:
	var mult: float = 1.0
	if "steam_navy" in sim.completed_tech:
		mult *= 1.25
	if "dreadnoughts" in sim.completed_tech:
		mult *= 1.20
	return clampf(FLEET_BASE_DAYS / mult, FLEET_MIN_DAYS, FLEET_MAX_DAYS)


static func _set_march_order(sim, a: Dictionary, cur_rid: String, target_rid: String, path: Array, by_sea: bool, sea_hops: int = 1) -> void:
	var total: float = 0.0
	var from: String = cur_rid
	var first_hi: int = path.size() - maxi(1, sea_hops) if by_sea else path.size()
	for hi in range(path.size()):
		var rid: String = str(path[hi])
		if by_sea and hi >= first_hi:
			total += sea_transport_days(sim, from, rid)
		else:
			total += army_hop_days(sim, a, from, rid)
		from = rid
	var first_need: float = sea_transport_days(sim, cur_rid, str(path[0])) if (by_sea and first_hi <= 0) else army_hop_days(sim, a, cur_rid, str(path[0]))
	a["target_state"] = target_rid
	a["path"] = path
	a["progress"] = 0.0
	a["step_days"] = 0.0
	a["days_per_hop"] = first_need
	a["march_days_left"] = total
	a["eta_day"] = float(sim.day) + total
	a["by_sea"] = by_sea
	a["sea_hops"] = sea_hops if by_sea else 0


static func march_army(sim, army_id: String, target_rid: String, force_sea: bool = false) -> bool:
	sim.last_error = ""
	var idx := _find_army(sim, army_id)
	if idx < 0 or not sim.regions_meta.has(target_rid):
		sim.last_error = "无效的军团或目标州。"
		return false
	var a: Dictionary = sim.armies[idx]
	var cur_rid: String = str(a.get("state", ""))
	if cur_rid == target_rid:
		a["target_state"] = ""
		a["path"] = []
		a["progress"] = 0.0
		a["step_days"] = 0.0
		a["days_per_hop"] = 0.0
		a["march_days_left"] = 0.0
		a["eta_day"] = 0.0
		a["by_sea"] = false
		a["trail"] = []
		return true
	var prev_target: String = str(a.get("target_state", ""))
	var trail: Dictionary = {}
	if prev_target == target_rid:
		for t_rid in a.get("trail", []):
			trail[str(t_rid)] = true
	else:
		a["trail"] = []
	trail.erase(cur_rid)
	trail.erase(target_rid)
	var full_path: Array = [] if force_sea else find_land_path(sim, cur_rid, target_rid, 4000, trail)
	var target_coastal: bool = bool(sim.regions_meta.get(target_rid, {}).get("coastal", false))
	var units_sea: Dictionary = a.get("units", {})
	var batt_n: int = int(units_sea.get("infantry", 0)) + int(units_sea.get("artillery", 0)) + int(units_sea.get("cavalry", 0))
	var sea_cap: int = 6 + int(sim.navy) * 2
	var prefer_sea := force_sea
	if not prefer_sea and full_path.size() >= 2:
		if target_coastal and int(sim.navy) > 0 and batt_n <= sea_cap and full_path.size() > 5:
			var enemy_cid_m: String = str(sim.conflict.state.get("target", ""))
			var friendlies_m: Array = _supply_friendlies(sim)
			var neutral_hops := 0
			for hi_p in range(1, full_path.size() - 1):
				var ow_h: String = str(sim.owners.get(str(full_path[hi_p]), ""))
				if ow_h != "" and ow_h != enemy_cid_m and not (ow_h in friendlies_m):
					neutral_hops += 1
			if neutral_hops >= 2:
				prefer_sea = true
		if not prefer_sea:
			full_path.remove_at(0)
			_set_march_order(sim, a, cur_rid, target_rid, full_path, false)
			return true
	# 跨洋远征：先陆路集结到己方港口，再登船航渡登陆；按舰队规模限制可投送营数。
	var friendlies_sea: Array = _supply_friendlies(sim)
	var target_own_sea: String = str(sim.owners.get(target_rid, ""))
	var active_enemy_sea: String = str(sim.conflict.state.get("target", "")) if (sim.conflict != null and not sim.conflict.state.is_empty()) else ""
	var is_hostile_landing: bool = (target_own_sea != "" and not (target_own_sea in friendlies_sea))
	if not target_coastal:
		if full_path.size() >= 2:
			full_path.remove_at(0)
			_set_march_order(sim, a, cur_rid, target_rid, full_path, false)
			return true
		sim.last_error = "无可达陆路且 %s 为内陆州域，无法直接海上登陆。" % str(sim.regions_meta[target_rid].get("name", target_rid))
		return false
	if is_hostile_landing and target_own_sea != active_enemy_sea:
		sim.last_error = "跨海投送仅可调防己方/盟友沿海州，或向当前外交博弈/交战敌国的沿海州发动两栖登陆。"
		return false
	if int(sim.navy) <= 0 or (sim.fleets is Array and (sim.fleets as Array).is_empty()):
		sim.last_error = "缺乏现役舰队与海上运力，无法向 %s 投送部队。" % str(sim.regions_meta[target_rid].get("name", target_rid))
		return false
	if is_hostile_landing and float(sim.convoys) <= 0.0 and int(sim.navy) < 2:
		sim.last_error = "缺乏远洋运输船队，无法保障对 %s 的跨海登陆补给。" % str(sim.regions_meta[target_rid].get("name", target_rid))
		return false
	if batt_n > sea_cap:
		sim.last_error = "舰队单次仅可投送 %d 营，该军团有 %d 营；请先扩充海军或分编部队。" % [sea_cap, batt_n]
		return false
	var coast_rid: String = _pick_embark_region(sim, cur_rid)
	if coast_rid == "":
		if full_path.size() >= 2:
			full_path.remove_at(0)
			_set_march_order(sim, a, cur_rid, target_rid, full_path, false)
			return true
		sim.last_error = "无可达陆路且缺乏出海口岸，无法向 %s 行军。" % str(sim.regions_meta[target_rid].get("name", target_rid))
		return false
	var sea_path: Array = []
	if coast_rid != cur_rid:
		var to_coast: Array = find_land_path(sim, cur_rid, coast_rid, 4000, trail)
		if to_coast.size() < 2:
			if full_path.size() >= 2:
				full_path.remove_at(0)
				_set_march_order(sim, a, cur_rid, target_rid, full_path, false)
				return true
			sim.last_error = "陆路无法抵达登船港口 %s。" % str(sim.regions_meta.get(coast_rid, {}).get("name", coast_rid))
			return false
		to_coast.remove_at(0)
		sea_path = to_coast
	else:
		# 已在港口：仍保留一跳「登船集结」阶段，避免整段航程被压成一次瞬移。
		sea_path.append(cur_rid)
	sea_path.append(target_rid)
	a["embark_state"] = coast_rid
	a["evacuating"] = false
	if is_hostile_landing:
		a["amphibious_target"] = target_rid
		# 若已有舰队正在掩护该目标州则自动关联，否则优先匹配待命/登陆舰队
		var linked_fid: String = str(a.get("amphibious_fleet_id", ""))
		if _find_fleet(sim, linked_fid) < 0:
			linked_fid = ""
		if linked_fid == "":
			for f_chk in sim.fleets:
				if str(f_chk.get("mission", "")) == "naval_invasion" and str(f_chk.get("inv_target_region", "")) == target_rid:
					linked_fid = str(f_chk.get("id", ""))
					break
		a["amphibious_fleet_id"] = linked_fid
	else:
		a["amphibious_target"] = ""
		a["amphibious_fleet_id"] = ""
	_set_march_order(sim, a, cur_rid, target_rid, sea_path, true, 1)
	return true


static func pick_enemy_coastal_target(sim, enemy_cid: String = "") -> String:
	var ecid: String = enemy_cid
	if ecid == "" and sim.conflict != null and not sim.conflict.state.is_empty():
		ecid = str(sim.conflict.state.get("target", ""))
	if ecid == "":
		return ""
	var goal_r: String = str(sim.conflict.state.get("goal_region", "")) if (sim.conflict != null and not sim.conflict.state.is_empty()) else ""
	if goal_r != "" and str(sim.owners.get(goal_r, "")) == ecid and bool(sim.regions_meta.get(goal_r, {}).get("coastal", false)):
		return goal_r
	var best_r := ""
	var best_pop := -1.0
	for rid_v in sim.owners:
		var rid: String = str(rid_v)
		if str(sim.owners[rid_v]) != ecid:
			continue
		var rm: Dictionary = sim.regions_meta.get(rid, {})
		if not bool(rm.get("coastal", false)):
			continue
		var p: float = float(rm.get("population", 0.1))
		if p > best_pop:
			best_pop = p
			best_r = rid
	return best_r


static func launch_naval_invasion(sim, army_id: String, fleet_id: String, target_rid: String) -> bool:
	sim.last_error = ""
	var a_idx: int = _find_army(sim, army_id)
	if a_idx < 0:
		sim.last_error = "找不到指定的两栖登陆陆军军团。"
		return false
	var f_idx: int = _find_fleet(sim, fleet_id)
	if f_idx < 0:
		if not (sim.fleets is Array) or (sim.fleets as Array).is_empty():
			sim.last_error = "缺乏现役海军舰队护航，无法发动跨海两栖登陆。"
			return false
		f_idx = 0
		fleet_id = str(sim.fleets[0].get("id", ""))
	var resolved_target: String = target_rid
	if resolved_target == "":
		resolved_target = pick_enemy_coastal_target(sim)
	if resolved_target == "" or not sim.regions_meta.has(resolved_target):
		sim.last_error = "未找到可实施两栖登陆的敌方沿海州域。"
		return false
	if not bool(sim.regions_meta[resolved_target].get("coastal", false)):
		sim.last_error = "目标州域 %s 为内陆地区，无法发动两栖登陆。" % str(sim.regions_meta[resolved_target].get("name", resolved_target))
		return false
	var f: Dictionary = sim.fleets[f_idx]
	var fstats: Dictionary = fleet_combat_stats(sim, f)
	if int(fstats.get("ships", 0)) <= 0:
		sim.last_error = "所选护航舰队当前无可用舰艇。"
		return false
	var tgt_node: String = nearest_sea_node(sim, resolved_target)
	if not order_fleet(sim, fleet_id, tgt_node, "naval_invasion", resolved_target):
		return false
	sim.armies[a_idx]["amphibious_fleet_id"] = fleet_id
	sim.armies[a_idx]["amphibious_target"] = resolved_target
	if not march_army(sim, army_id, resolved_target, true):
		return false
	var a: Dictionary = sim.armies[a_idx]
	var tnm: String = str(sim.regions_meta[resolved_target].get("name", resolved_target))
	sim.log_entry("联合两栖登陆", "已下令「%s」在「%s」炮火护航下跨海突击 %s（预计 %.0f 天抵滩）。" % [
		str(a.get("name", army_id)), str(f.get("name", fleet_id)), tnm, float(a.get("march_days_left", 0.0))
	])
	return true


static func evacuate_stranded_armies(sim) -> int:
	if sim == null or not (sim.armies is Array):
		return 0
	var friendlies: Array = _supply_friendlies(sim)
	var active_enemy: String = str(sim.conflict.state.get("target", "")) if (sim.conflict != null and not sim.conflict.state.is_empty()) else ""
	var cap: String = sim.capital_region() if sim.has_method("capital_region") else ""
	var evacuated := 0
	for a in sim.armies:
		if not (a is Dictionary):
			continue
		a["amphibious_target"] = ""
		a["amphibious_fleet_id"] = ""
		a["landing_penalty_weeks"] = 0
		a["naval_support_weeks"] = 0
		var st_rid: String = str(a.get("state", ""))
		var st_own: String = str(sim.owners.get(st_rid, ""))
		if st_own != "" and not (st_own in friendlies) and st_own != active_enemy:
			# 战后滞留境外：优先陆路归国，否则由海路自动撤回最近的本土港口或首都
			var home_dest: String = cap
			var st_pos: Vector2 = _region_vec(sim, st_rid)
			var best_d := 1e18
			for h_rid in sim.buildings.keys():
				if str(sim.owners.get(h_rid, "")) != str(sim.player):
					continue
				var rm_h: Dictionary = sim.regions_meta.get(h_rid, {})
				var is_port_h: bool = bool(rm_h.get("coastal", false)) or int(sim.buildings[h_rid].get("port", 0)) > 0
				if is_port_h or str(h_rid) == cap:
					var d_h: float = _geo_dist(st_pos, _region_vec(sim, str(h_rid)))
					if d_h < best_d:
						best_d = d_h
						home_dest = str(h_rid)
			if home_dest != "" and home_dest != st_rid:
				var land_p: Array = find_land_path(sim, st_rid, home_dest, 4000, {})
				if land_p.size() >= 2:
					land_p.remove_at(0)
					_set_march_order(sim, a, st_rid, home_dest, land_p, false)
				else:
					_set_march_order(sim, a, st_rid, home_dest, [home_dest], true, 1)
				a["evacuating"] = true
				evacuated += 1
	# 和平后自动将封锁/两栖登陆任务中的舰队转入常规巡弋，避免无谓消耗
	if active_enemy == "" and sim.fleets is Array:
		for f in sim.fleets:
			if f is Dictionary and str(f.get("mission", "")) in ["blockade", "naval_invasion", "raid_convoys"]:
				f["mission"] = "patrol"
				f["inv_target_region"] = ""
	if evacuated > 0:
		sim.log_entry("远征军撤回归国", "战事已息，%d 支滞留境外的远征军团已奉命经陆海通道撤回本土驻防。" % evacuated)
	return evacuated


static func set_army_posture(sim, army_id: String, posture: String) -> bool:
	if posture not in ["advance", "defend", "garrison"]:
		sim.last_error = "无效的军团作战姿态。"
		return false
	var idx := _find_army(sim, army_id)
	if idx < 0:
		sim.last_error = "找不到该军团。"
		return false
	sim.armies[idx]["posture"] = posture
	return true


static func order_fleet(sim, fleet_id: String, target_node: String, mission: String, inv_rid: String = "") -> bool:
	sim.last_error = ""
	var idx := _find_fleet(sim, fleet_id)
	if idx < 0:
		sim.last_error = "无效的海军舰队。"
		return false
	if not FLEET_MISSIONS.has(mission):
		sim.last_error = "无效的舰队任务。"
		return false
	if mission == "naval_invasion":
		if inv_rid == "" or not sim.regions_meta.has(inv_rid):
			sim.last_error = "两栖突击必须指定有效目标州域。"
			return false
		if not bool(sim.regions_meta[inv_rid].get("coastal", false)):
			sim.last_error = "内陆州域无法实施海军登陆。"
			return false
	var resolved_node: String = target_node
	if mission == "naval_invasion" and inv_rid != "" and sim.regions_meta.has(inv_rid):
		resolved_node = nearest_sea_node(sim, inv_rid)
	if not SEA_NODES.has(resolved_node):
		sim.last_error = "目标海域节点不存在。"
		return false
	var f: Dictionary = sim.fleets[idx]
	var cur_node: String = str(f.get("node", "channel"))
	var suez_open: bool = ("build_suez" in sim.completed_decisions)
	var panama_open: bool = ("build_panama" in sim.completed_decisions)
	var path: Array = find_sea_path(cur_node, resolved_node, suez_open, panama_open)
	if path.size() >= 2:
		path.remove_at(0)
	else:
		path = []
	f["mission"] = mission
	f["target_node"] = resolved_node if not path.is_empty() else ""
	f["path"] = path
	f["progress"] = 0.0
	var fleet_hop: float = fleet_hop_days(sim)
	f["step_days"] = 0.0
	f["days_per_hop"] = fleet_hop if not path.is_empty() else 0.0
	f["march_days_left"] = fleet_hop * float(path.size())
	f["eta_day"] = float(sim.day) + float(f["march_days_left"])
	f["inv_target_region"] = inv_rid if mission == "naval_invasion" else ""
	return true


static func recruit_commander(sim, cmd_id: String) -> bool:
	sim.last_error = ""
	if not sim.commanders.has(cmd_id):
		sim.last_error = "不存在该历史名将。"
		return false
	var cmd: Dictionary = sim.commanders[cmd_id]
	if bool(cmd.get("recruited", false)):
		return true
	if sim.treasury < 15000.0:
		sim.last_error = "授衔招募历史名将需要 £15,000 军政经费。"
		return false
	sim.treasury -= 15000.0
	cmd["recruited"] = true
	sim.log_entry("名将授衔", "已正式授衔任命 %s（%s），可即刻指派统领主力军团或远洋舰队。" % [str(cmd.name), str(cmd.trait)])
	return true


static func assign_commander(sim, formation_id: String, cmd_id: String) -> bool:
	sim.last_error = ""
	if not sim.commanders.has(cmd_id):
		sim.last_error = "找不到将领档案。"
		return false
	var cmd: Dictionary = sim.commanders[cmd_id]
	var a_idx := -1
	var f_idx := -1
	if cmd.role == "general":
		a_idx = _find_army(sim, formation_id)
		if a_idx < 0:
			sim.last_error = "陆军将领只能配属陆军军团。"
			return false
	elif cmd.role == "admiral":
		f_idx = _find_fleet(sim, formation_id)
		if f_idx < 0:
			sim.last_error = "海军上将只能配属海军舰队。"
			return false
	else:
		sim.last_error = "未知将领职衔类型。"
		return false
	if not bool(cmd.get("recruited", false)):
		if not recruit_commander(sim, cmd_id):
			return false
	# Unassign any previous holder of this formation and clear commander's old assignment
	var old_form: String = str(cmd.get("assigned_to", ""))
	if old_form != "":
		for a in sim.armies:
			if a.id == old_form:
				a["commander_id"] = ""
		for f in sim.fleets:
			if f.id == old_form:
				f["commander_id"] = ""

	if cmd.role == "general":
		var prev_cid: String = str(sim.armies[a_idx].get("commander_id", ""))
		if prev_cid != "" and sim.commanders.has(prev_cid):
			sim.commanders[prev_cid]["assigned_to"] = ""
		sim.armies[a_idx]["commander_id"] = cmd_id
		cmd["assigned_to"] = formation_id
		return true
	else:
		var prev_fid: String = str(sim.fleets[f_idx].get("commander_id", ""))
		if prev_fid != "" and sim.commanders.has(prev_fid):
			sim.commanders[prev_fid]["assigned_to"] = ""
		sim.fleets[f_idx]["commander_id"] = cmd_id
		cmd["assigned_to"] = formation_id
		return true


static func expand_formation_unit(sim, formation_id: String, unit_type: String) -> bool:
	sim.last_error = ""
	if not UNIT_SPECS.has(unit_type):
		sim.last_error = "未知兵种或舰艇类型。"
		return false
	var spec: Dictionary = UNIT_SPECS[unit_type]
	var cost: float = float(spec.cost)
	if unit_type in ["frigates", "ironclads"]:
		if unit_type == "frigates" and not ("steam_navy" in sim.completed_tech):
			sim.last_error = "建造蒸汽护卫舰需要“蒸汽舰队”科技。"
			return false
		if unit_type == "ironclads" and not ("ironclad" in sim.completed_tech):
			sim.last_error = "建造铁甲战舰需要“铁甲舰”科技。"
			return false
		var f_idx := _find_fleet(sim, formation_id)
		if f_idx < 0:
			sim.last_error = "找不到目标舰队。"
			return false
		if sim.treasury < cost:
			sim.last_error = "建造 1 艘%s需要 £%d。" % [str(spec.name), int(cost)]
			return false
		if sim.recruitment.size() >= 40:
			sim.last_error = "征募与造船队列已达上限（40 项），请等待部分订单完工。"
			return false
		sim.treasury -= cost
		var f: Dictionary = sim.fleets[f_idx]
		sim.recruitment.append({
			"kind": "navy",
			"weeks_left": 4,
			"formation_id": formation_id,
			"unit_type": unit_type,
			"count": 1,
			"cost": cost,
		})
		sim.log_entry("造船下水订单", "已拨款 £%d 订造 1 艘%s并指定配属「%s」，预计 4 周后完工入列。" % [int(cost), str(spec.name), str(f.get("name", formation_id))])
		sim.recalculate()
		return true
	else:
		var a_idx := _find_army(sim, formation_id)
		if a_idx < 0:
			sim.last_error = "找不到目标陆军军团。"
			return false
		if sim.treasury < cost:
			sim.last_error = "整编%s营需要 £%d。" % [str(spec.name), int(cost)]
			return false
		if not consume_manpower(sim, MANPOWER_PER_BATTALION):
			sim.last_error = "兵源不足，无法整编新的%s营。" % str(spec.name)
			return false
		sim.treasury -= cost
		var a: Dictionary = sim.armies[a_idx]
		a.units[unit_type] = int(a.units.get(unit_type, 0)) + 1
		var tot: int = int(a.units.get("infantry", 0)) + int(a.units.get("artillery", 0)) + int(a.units.get("cavalry", 0))
		a["max_strength"] = float(tot) * 1000.0
		a["strength"] = minf(float(a["max_strength"]), float(a.get("strength", 0.0)) + 1000.0)
		sim.army += 1
		sim.recalculate()
		return true


static func transfer_formation_units(sim, from_id: String, to_id: String, unit_type: String, count: int = 1) -> bool:
	sim.last_error = ""
	if from_id == "" or to_id == "" or from_id == to_id or count <= 0 or not UNIT_SPECS.has(unit_type):
		sim.last_error = "无效的兵力调拨参数。"
		return false
	if unit_type in ["frigates", "ironclads"]:
		var f_from := _find_fleet(sim, from_id)
		var f_to := _find_fleet(sim, to_id)
		if f_from < 0 or f_to < 0:
			sim.last_error = "跨编队调拨舰船需在两支现役舰队之间进行。"
			return false
		var ff: Dictionary = sim.fleets[f_from]
		var ft: Dictionary = sim.fleets[f_to]
		var have: int = int(ff.units.get(unit_type, 0))
		var ff_total: int = int(ff.units.get("frigates", 0)) + int(ff.units.get("ironclads", 0))
		if have < count or ff_total - count < 1:
			sim.last_error = "源舰队该型舰艇不足或需至少保留 1 艘旗舰。"
			return false
		var per_str: float = clampf(float(ff.get("strength", 100.0)) / maxf(1.0, float(ff.get("max_strength", 100.0))), 0.1, 1.0) * 100.0
		ff.units[unit_type] = have - count
		ft.units[unit_type] = int(ft.units.get(unit_type, 0)) + count
		ff["max_strength"] = float(ff_total - count) * 100.0
		ff["strength"] = clampf(float(ff.get("strength", 0.0)) - per_str * float(count), 0.0, float(ff["max_strength"]))
		var ft_total: int = int(ft.units.get("frigates", 0)) + int(ft.units.get("ironclads", 0))
		ft["max_strength"] = float(ft_total) * 100.0
		ft["strength"] = minf(float(ft["max_strength"]), float(ft.get("strength", 0.0)) + per_str * float(count))
		sim.log_entry("舰队调拨", "已从「%s」调派 %d 艘%s至「%s」。" % [str(ff.get("name", from_id)), count, str(UNIT_SPECS[unit_type].name), str(ft.get("name", to_id))])
		sim.recalculate()
		return true
	var a_from := _find_army(sim, from_id)
	var a_to := _find_army(sim, to_id)
	if a_from < 0 or a_to < 0:
		sim.last_error = "跨军团调拨部队需在两支现役陆军军团之间进行。"
		return false
	var af: Dictionary = sim.armies[a_from]
	var at: Dictionary = sim.armies[a_to]
	var have_a: int = int(af.units.get(unit_type, 0))
	var af_total: int = int(af.units.get("infantry", 0)) + int(af.units.get("artillery", 0)) + int(af.units.get("cavalry", 0))
	if have_a < count or af_total - count < 1:
		sim.last_error = "源军团该兵种不足或需至少保留 1 个编制营。"
		return false
	var per_astr: float = clampf(float(af.get("strength", 1000.0)) / maxf(1.0, float(af.get("max_strength", 1000.0))), 0.1, 1.0) * 1000.0
	af.units[unit_type] = have_a - count
	at.units[unit_type] = int(at.units.get(unit_type, 0)) + count
	af["max_strength"] = float(af_total - count) * 1000.0
	af["strength"] = clampf(float(af.get("strength", 0.0)) - per_astr * float(count), 0.0, float(af["max_strength"]))
	var at_total: int = int(at.units.get("infantry", 0)) + int(at.units.get("artillery", 0)) + int(at.units.get("cavalry", 0))
	at["max_strength"] = float(at_total) * 1000.0
	at["strength"] = minf(float(at["max_strength"]), float(at.get("strength", 0.0)) + per_astr * float(count))
	# 跨编队转调导致接收军团组织度小幅整训下滑（-10%）
	at["organization"] = maxf(0.15, float(at.get("organization", 1.0)) - 0.10)
	sim.log_entry("陆军整编调拨", "已从「%s」抽调 %d 个%s营编入「%s」（接收军团组织度-10%）。" % [str(af.get("name", from_id)), count, str(UNIT_SPECS[unit_type].name), str(at.get("name", to_id))])
	sim.recalculate()
	return true


static func best_unlocked_unit_tier(sim, unit_type: String) -> int:
	var tiers: Array = Data.UNIT_TIERS.get(unit_type, [])
	var best: int = 0
	for ti in range(tiers.size()):
		var req: String = str(tiers[ti].get("tech", ""))
		if req == "" or (req in sim.completed_tech):
			best = ti
	return best


static func formation_unit_tier_info(sim, formation: Dictionary, unit_type: String) -> Dictionary:
	var tiers: Array = Data.UNIT_TIERS.get(unit_type, [])
	if tiers.is_empty():
		return {
			"tier": 0, "max_unlocked": 0, "can_upgrade": false, "at_max_tier": true,
			"name": unit_type, "short": unit_type, "off": 18.0, "def": 18.0, "spd": 1.0, "raid": 1.0,
			"goods": {}, "next_tier": 0, "next_name": "", "next_short": "", "next_tech": "", "upgrade_cost": 0,
		}
	var best_unlk: int = best_unlocked_unit_tier(sim, unit_type)
	var u_tiers: Dictionary = formation.get("unit_tiers", {})
	var cur_t: int = clampi(int(u_tiers.get(unit_type, best_unlk)), 0, tiers.size() - 1)
	if not u_tiers.has(unit_type):
		u_tiers[unit_type] = cur_t
		formation["unit_tiers"] = u_tiers
	var spec: Dictionary = tiers[cur_t]
	var at_max: bool = (cur_t >= tiers.size() - 1)
	var nxt_t: int = mini(tiers.size() - 1, cur_t + 1)
	var nxt_spec: Dictionary = tiers[nxt_t]
	var nxt_req: String = str(nxt_spec.get("tech", ""))
	var can_upg: bool = (cur_t < best_unlk)
	var cnt: int = maxi(1, int(formation.get("units", {}).get(unit_type, 1)))
	var upg_cost: int = cnt * (1800 if unit_type in ["frigates", "ironclads"] else 1200)
	return {
		"tier": cur_t,
		"max_unlocked": best_unlk,
		"can_upgrade": can_upg,
		"at_max_tier": at_max,
		"name": str(spec.get("name", unit_type)),
		"short": str(spec.get("short", unit_type)),
		"off": float(spec.get("off", 18.0)),
		"def": float(spec.get("def", 18.0)),
		"spd": float(spec.get("spd", 1.0)),
		"raid": float(spec.get("raid", 1.0)),
		"goods": spec.get("goods", {}),
		"next_tier": nxt_t,
		"next_name": str(nxt_spec.get("name", "")),
		"next_short": str(nxt_spec.get("short", "")),
		"next_tech": nxt_req,
		"upgrade_cost": upg_cost,
	}


static func upgrade_formation_unit_tier(sim, formation_id: String, unit_type: String) -> bool:
	sim.last_error = ""
	if not Data.UNIT_TIERS.has(unit_type):
		sim.last_error = "未知的兵种或舰种类型。"
		return false
	var is_navy: bool = unit_type in ["frigates", "ironclads"]
	var idx: int = _find_fleet(sim, formation_id) if is_navy else _find_army(sim, formation_id)
	if idx < 0:
		sim.last_error = "未找到指定的军团或舰队编制。"
		return false
	var form: Dictionary = sim.fleets[idx] if is_navy else sim.armies[idx]
	var info: Dictionary = formation_unit_tier_info(sim, form, unit_type)
	if bool(info.get("at_max_tier", false)):
		sim.last_error = "该编制已列装最高代际装备「%s」。" % str(info.get("name", ""))
		return false
	if not bool(info.get("can_upgrade", false)):
		var req_tid: String = str(info.get("next_tech", ""))
		var req_tname: String = str(Data.TECHS.get(req_tid, {}).get("name", req_tid))
		sim.last_error = "换装「%s」需要先完成科技「%s」。" % [str(info.get("next_name", "")), req_tname]
		return false
	var cost: float = float(info.get("upgrade_cost", 1200))
	if sim.treasury < cost:
		sim.last_error = "换装「%s」需要 £%d 军费。" % [str(info.get("next_name", "")), int(cost)]
		return false
	sim.treasury -= cost
	var u_tiers: Dictionary = form.get("unit_tiers", {})
	var new_t: int = int(info.get("tier", 0)) + 1
	u_tiers[unit_type] = new_t
	form["unit_tiers"] = u_tiers
	if is_navy:
		form["morale"] = maxf(0.25, float(form.get("morale", 1.0)) - 0.15)
	else:
		form["organization"] = maxf(0.15, float(form.get("organization", 1.0)) - 0.20)
	var new_info: Dictionary = formation_unit_tier_info(sim, form, unit_type)
	sim.log_entry("兵种换装升级", "已斥资 £%d 为「%s」列装【%s】（由于新式装备磨合，%s暂时下降）。" % [
		int(cost), str(form.get("name", formation_id)), str(new_info.get("name", "")),
		"舰队士气-15%" if is_navy else "军团组织度-20%"
	])
	sim.recalculate()
	return true


static var _cap_land_cache: Dictionary = {}


static func is_overseas_state(sim, rid: String) -> bool:
	if rid == "" or not sim.regions_meta.has(rid):
		return false
	var cap: String = sim.capital_region()
	if cap == "" or rid == cap or not sim.regions_meta.has(cap):
		return false
	var friendlies: Array = _supply_friendlies(sim)
	var q: Array = [cap]
	var reach: Dictionary = {cap: true}
	var head: int = 0
	while head < q.size() and head < 1200:
		var cur: String = str(q[head])
		head += 1
		if cur == rid:
			return false
		for nb in sim.regions_meta.get(cur, {}).get("neighbors", []):
			var nbs: String = str(nb)
			if reach.has(nbs) or not sim.regions_meta.has(nbs):
				continue
			if nbs == rid or (str(sim.owners.get(nbs, "")) in friendlies):
				reach[nbs] = true
				q.append(nbs)
	return not reach.has(rid)


static func army_supply_breakdown(sim, a: Dictionary) -> Dictionary:
	var st_rid: String = str(a.get("state", ""))
	if st_rid == "":
		return {
			"is_overseas": false, "in_friendly": true, "convoy_need": 0.0, "convoy_ratio": 1.0,
			"raid_loss": 0.0, "shortage_loss": 0.0, "base_land_q": 1.0, "target_quality": 1.0,
			"live_supply": 1.0, "penalty_pct": 0, "status_label": "陆路补给 100%",
		}
	var units: Dictionary = a.get("units", {})
	var battalions: int = maxi(1, int(units.get("infantry", 0)) + int(units.get("artillery", 0)) + int(units.get("cavalry", 0)))
	var overseas: bool = is_overseas_state(sim, st_rid)
	var friendlies: Array = _supply_friendlies(sim)
	var own: String = str(sim.owners.get(st_rid, ""))
	var in_friendly: bool = (own == "" or (own in friendlies))
	var pos: Vector2 = _region_vec(sim, st_rid)
	var best: float = _geo_dist(pos, _region_vec(sim, sim.capital_region()))
	for rid in sim.buildings.keys():
		if str(sim.owners.get(rid, "")) not in friendlies:
			continue
		var bm: Dictionary = sim.buildings.get(rid, {})
		if int(bm.get("rail", 0)) > 0 or int(bm.get("port", 0)) > 0:
			best = minf(best, _geo_dist(pos, _region_vec(sim, str(rid))))
	var base_q: float = 1.0 - clampf(best / 140.0, 0.0, 0.45)
	if not in_friendly:
		base_q -= 0.20
	if "railways" in sim.completed_tech:
		base_q += 0.08
	if int(sim.buildings.get(st_rid, {}).get("rail", 0)) > 0:
		base_q += 0.07
	base_q -= float(sim.cold_level()) * 0.12 if sim.has_method("cold_level") else 0.0
	var sph: float = float(sim.season_phase()) if sim.has_method("season_phase") else 0.0
	base_q -= clampf((1.0 + cos(sph * TAU)) * 0.5, 0.0, 1.0) * 0.06
	base_q = clampf(base_q, 0.25, 1.0)

	var convoy_need: float = roundf(float(battalions) * 2.5) if overseas else 0.0
	var convoy_ratio: float = 1.0
	if overseas:
		var tot_conv: float = float(sim.convoys)
		var used_conv: float = float(sim.convoys_used)
		if tot_conv <= 0.0:
			convoy_ratio = 0.12
		else:
			convoy_ratio = clampf(tot_conv / maxf(1.0, used_conv + convoy_need * 0.65), 0.15, 1.0)

	var raid_loss: float = 0.0
	var has_war: bool = (sim.conflict != null and not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war")
	if overseas and has_war:
		var enemy_cid: String = str(sim.conflict.state.get("target", ""))
		var enemy_navy: float = float(sim.countries.get(enemy_cid, {}).get("navy", 0))
		if enemy_navy > 0.0:
			var escort_pow: float = 0.0
			for f in sim.fleets:
				var mis: String = str(f.get("mission", "patrol"))
				var fst: Dictionary = fleet_combat_stats(sim, f)
				if mis == "escort_convoys":
					escort_pow += float(fst.get("defense", 0.0)) * 1.45
				elif mis == "naval_invasion" or mis == "blockade":
					escort_pow += float(fst.get("defense", 0.0)) * 1.10
				elif mis == "patrol":
					escort_pow += float(fst.get("defense", 0.0)) * 0.85
			var raw_raid: float = (enemy_navy * 17.0) / maxf(25.0, enemy_navy * 17.0 + escort_pow)
			raid_loss = clampf(raw_raid * 0.45, 0.0, 0.45)

	var shortage_loss: float = 0.0
	var sh_map: Dictionary = sim.good_shortages if sim.get("good_shortages") is Dictionary else {}
	for gk_s in ["arms", "ammunition", "artillery", "grain"]:
		if sh_map.has(gk_s):
			shortage_loss += float(sh_map[gk_s]) * 0.08
	shortage_loss = clampf(shortage_loss, 0.0, 0.24)

	var target_q: float = clampf(base_q * (0.45 + 0.55 * convoy_ratio) - raid_loss - shortage_loss, 0.20, 1.0)
	var live_sup: float = clampf(float(a.get("supplies", target_q)), 0.20, 1.0)
	var sup_mult: float = 0.60 + 0.40 * clampf(live_sup, 0.25, 1.0)
	var pen_pct: int = maxi(0, int(roundf((1.0 - sup_mult) * 100.0)))
	var sup_pct: int = int(roundf(live_sup * 100.0))
	var status_lbl: String = "陆路补给 %d%%" % sup_pct
	if overseas:
		if raid_loss >= 0.12:
			status_lbl = "⚠跨海破交 %d%%" % sup_pct
		elif convoy_ratio < 0.85:
			status_lbl = "⚠船队不足 %d%%" % sup_pct
		else:
			status_lbl = "跨海护航 %d%%" % sup_pct
	else:
		if not in_friendly:
			status_lbl = "敌境远征 %d%%" % sup_pct
		elif shortage_loss >= 0.08:
			status_lbl = "⚠军需短缺 %d%%" % sup_pct

	return {
		"is_overseas": overseas,
		"in_friendly": in_friendly,
		"convoy_need": convoy_need,
		"convoy_ratio": convoy_ratio,
		"raid_loss": raid_loss,
		"shortage_loss": shortage_loss,
		"base_land_q": base_q,
		"target_quality": target_q,
		"live_supply": live_sup,
		"penalty_pct": pen_pct,
		"status_label": status_lbl,
	}


# 补给线：距最近补给源（首都 / 己方铁路或港口）越远质量越低，跨海船队覆盖率、敌舰破交与铁路条件共同修正。
static func supply_quality(sim, a: Dictionary) -> float:
	return float(army_supply_breakdown(sim, a).get("target_quality", 1.0))


static func _pick_embark_region(sim, rid: String) -> String:
	var rm: Dictionary = sim.regions_meta.get(rid, {})
	if bool(rm.get("coastal", false)) or int(sim.buildings.get(rid, {}).get("port", 0)) > 0:
		return rid
	var pos: Vector2 = _region_vec(sim, rid)
	var best := ""
	var best_d := 1e18
	for crid in sim.regions_meta.keys():
		if str(sim.owners.get(crid, "")) != sim.player:
			continue
		var crm: Dictionary = sim.regions_meta.get(crid, {})
		if not (bool(crm.get("coastal", false)) or int(sim.buildings.get(crid, {}).get("port", 0)) > 0):
			continue
		var d: float = _geo_dist(pos, _region_vec(sim, str(crid)))
		if d < best_d:
			best_d = d
			best = str(crid)
	return best


static func _frontline_regions(sim, enemy_cid: String, max_n: int = 3) -> Array:
	var friendlies: Array = _supply_friendlies(sim)
	var out: Array = []
	var seen: Dictionary = {}
	for rid in sim.regions_meta.keys():
		if str(sim.owners.get(rid, "")) != enemy_cid:
			continue
		for nb in _build_land_neighbors(sim, str(rid)):
			if str(sim.owners.get(nb, "")) in friendlies:
				if not seen.has(rid):
					seen[rid] = true
					out.append(str(rid))
				break
		if out.size() >= max_n:
			break
	if out.is_empty():
		var fb: String = _pick_frontline_region(sim, enemy_cid)
		if fb != "":
			out.append(fb)
	return out


static func army_mobilization_modifiers(sim, a: Dictionary) -> Dictionary:
	var res := {
		"power": 1.0,
		"advance": 1.0,
		"losses": 1.0,
		"morale_recovery": 0.0,
		"recovery_rate": 0.0,
		"mobilization_speed": 1.0
	}
	var m_opts: Dictionary = a.get("mobilization_options", {})
	for opt_id in m_opts:
		if not bool(m_opts[opt_id]):
			continue
		var opt: Dictionary = Data.MOBILIZATION_OPTIONS.get(opt_id, {})
		var u_mod: Dictionary = opt.get("unit_modifier", {})
		var g_costs: Dictionary = opt.get("goods_cost", {})
		var eff: float = 1.0
		for gk in g_costs:
			if sim.good_shortages.has(gk):
				eff = minf(eff, maxf(0.25, 1.0 - float(sim.good_shortages[gk]) * 0.65))
		res.power *= (1.0 + (float(u_mod.get("power", 1.0)) - 1.0) * eff)
		res.advance *= (1.0 + (float(u_mod.get("advance", 1.0)) - 1.0) * eff)
		res.losses *= (1.0 + (float(u_mod.get("losses", 1.0)) - 1.0) * eff)
		res.morale_recovery += float(u_mod.get("morale_recovery", 0.0)) * eff
		res.recovery_rate += float(u_mod.get("recovery_rate", 0.0)) * eff
		res.mobilization_speed *= (1.0 + (float(u_mod.get("mobilization_speed", 1.0)) - 1.0) * eff)
	return res


static func set_army_mobilization_option(sim, army_id: String, option_id: String, enabled: bool) -> bool:
	var ai: int = _find_army(sim, army_id)
	if ai < 0:
		sim.last_error = "未找到指定军团。"
		return false
	var a: Dictionary = sim.armies[ai]
	if not Data.MOBILIZATION_OPTIONS.has(option_id):
		sim.last_error = "未知的动员选项。"
		return false
	var opt_spec: Dictionary = Data.MOBILIZATION_OPTIONS[option_id]
	var req_tech: String = str(opt_spec.get("requires_tech", ""))
	if enabled and req_tech != "" and not (req_tech in sim.completed_tech):
		sim.last_error = "启用该动员选项需要先研发科技「%s」。" % req_tech
		return false
	var m_opts: Dictionary = a.get("mobilization_options", {})
	var cur_val: bool = bool(m_opts.get(option_id, false))
	if cur_val == enabled:
		return true
	var group: String = str(opt_spec.get("group", ""))
	if enabled and group in ["supplies", "transport", "medical"]:
		for other_id in Data.MOBILIZATION_OPTIONS:
			if other_id != option_id and str(Data.MOBILIZATION_OPTIONS[other_id].get("group", "")) == group:
				m_opts[other_id] = false
	if not enabled and option_id == "supplies_basic":
		var has_other_sup: bool = false
		for sup_id in ["supplies_extra", "supplies_luxurious"]:
			if bool(m_opts.get(sup_id, false)):
				has_other_sup = true
				break
		if not has_other_sup:
			sim.last_error = "军队必须至少配置一种基础口粮补给。"
			return false
	m_opts[option_id] = enabled
	a["mobilization_options"] = m_opts
	var old_org: float = float(a.get("organization", 1.0))
	a["organization"] = maxf(0.15, old_org - 0.20)
	sim.log_entry("调整动员编制", "军团「%s」调整动员选项【%s】，组织度因编制更迭暂时降至 %.0f%%。" % [str(a.get("name", army_id)), str(opt_spec.get("name", option_id)), a["organization"] * 100.0])
	return true


const _MOB_GROUP_ORDER := {
	"supplies": ["supplies_basic", "supplies_extra", "supplies_luxurious"],
	"supplements": ["supplements_tobacco", "supplements_liquor", "supplements_opium"],
	"transport": ["transport_forced_march", "transport_rail"],
	"medical": ["medical_first_aid", "medical_field_hospitals"],
}


static func cycle_mobilization_group(sim, army_id: String, group_id: String) -> bool:
	sim.last_error = ""
	var ai: int = _find_army(sim, army_id)
	if ai < 0:
		sim.last_error = "未找到指定军团。"
		return false
	if not _MOB_GROUP_ORDER.has(group_id):
		sim.last_error = "未知的动员补给分组。"
		return false
	var a: Dictionary = sim.armies[ai]
	var m_opts: Dictionary = a.get("mobilization_options", {})
	var order: Array = _MOB_GROUP_ORDER[group_id]
	var unlocked: Array = []
	for oid in order:
		var spec: Dictionary = Data.MOBILIZATION_OPTIONS.get(oid, {})
		var req: String = str(spec.get("requires_tech", ""))
		if req == "" or (req in sim.completed_tech):
			unlocked.append(str(oid))
	if unlocked.is_empty():
		var first_id: String = str(order[0])
		var req_t: String = str(Data.MOBILIZATION_OPTIONS.get(first_id, {}).get("requires_tech", ""))
		var req_name: String = str(Data.TECHS.get(req_t, {}).get("name", req_t))
		sim.last_error = "该组动员补给需先完成科技「%s」。" % req_name
		return false
	var cur_active: String = ""
	for oid_c in order:
		if bool(m_opts.get(oid_c, false)):
			cur_active = str(oid_c)
			break
	if group_id == "supplies":
		var cur_idx: int = unlocked.find(cur_active)
		var next_id: String = str(unlocked[(cur_idx + 1) % unlocked.size()])
		return set_army_mobilization_option(sim, army_id, next_id, true)
	else:
		if cur_active == "":
			return set_army_mobilization_option(sim, army_id, str(unlocked[0]), true)
		var cur_idx2: int = unlocked.find(cur_active)
		if cur_idx2 >= 0 and cur_idx2 + 1 < unlocked.size():
			for oid_cl in order:
				m_opts[oid_cl] = false
			a["mobilization_options"] = m_opts
			return set_army_mobilization_option(sim, army_id, str(unlocked[cur_idx2 + 1]), true)
		else:
			for oid_off in order:
				m_opts[oid_off] = false
			a["mobilization_options"] = m_opts
			var old_org: float = float(a.get("organization", 1.0))
			a["organization"] = maxf(0.15, old_org - 0.10)
			sim.log_entry("调整动员编制", "军团「%s」已停用【%s】附加配给。" % [str(a.get("name", army_id)), group_id])
			sim.recalculate()
			return true


static func army_combat_stats(sim, a: Dictionary) -> Dictionary:
	var units: Dictionary = a.get("units", {})
	var inf: float = float(units.get("infantry", 0))
	var art: float = float(units.get("artillery", 0))
	var cav: float = float(units.get("cavalry", 0))
	var t_inf: Dictionary = formation_unit_tier_info(sim, a, "infantry")
	var t_art: Dictionary = formation_unit_tier_info(sim, a, "artillery")
	var t_cav: Dictionary = formation_unit_tier_info(sim, a, "cavalry")
	var off: float = inf * float(t_inf.get("off", 18.0)) + art * float(t_art.get("off", 30.0)) + cav * float(t_cav.get("off", 20.0))
	var defs: float = inf * float(t_inf.get("def", 22.0)) + art * float(t_art.get("def", 14.0)) + cav * float(t_cav.get("def", 14.0))
	var cav_spd_bonus: float = maxf(0.20, float(t_cav.get("spd", 1.30)) - 1.0)
	var spd: float = 1.0 + (cav / maxf(1.0, inf + art + cav)) * cav_spd_bonus
	# 科技树通用陆军加成：组织、后勤、兵器工艺逐项累积
	var army_mult: float = (1.0 + sim.tech_mod("army")) * (1.0 + float(sim.mil_wage_spec().get("mil_pow", 0.0)))
	if sim.opium_crisis is Dictionary:
		var op_lvl: float = clampf(float(sim.opium_crisis.get("addiction_level", 0.0)), 0.0, 1.0)
		if op_lvl > 0.0:
			army_mult *= (1.0 - 0.20 * op_lvl)
	if "defensive_cooperation" in sim.power_bloc.get("principles", []):
		var dc_mult: float = float(sim.bloc_principle_mult("defensive_cooperation")) if sim.has_method("bloc_principle_mult") else 1.0
		defs *= 1.0 + 0.10 * dc_mult
		off *= 1.0 + 0.04 * dc_mult
	off *= army_mult
	defs *= army_mult
	var mor: float = float(a.get("morale", 1.0)) * (1.0 + sim.tech_mod("morale"))

	var cmd_id: String = str(a.get("commander_id", ""))
	if cmd_id != "" and sim.commanders.has(cmd_id):
		var cmd: Dictionary = sim.commanders[cmd_id]
		off *= 1.0 + float(cmd.get("offense", 0.0))
		defs *= 1.0 + float(cmd.get("defense", 0.0))
		spd *= 1.0 + float(cmd.get("speed", 0.0))
	var m_mods: Dictionary = army_mobilization_modifiers(sim, a)
	off *= float(m_mods.get("power", 1.0))
	defs *= float(m_mods.get("power", 1.0))
	spd *= float(m_mods.get("advance", 1.0))
	mor += float(m_mods.get("morale_recovery", 0.0)) * 0.5
	var org: float = clampf(float(a.get("organization", 1.0)), 0.15, 1.0)
	var org_eff: float = 0.40 + 0.60 * org
	off *= org_eff
	defs *= org_eff
	# 两栖抢滩修正：有舰队抵近支援时享受舰炮压制加成；强行无护航抢滩则短期承受滩头进攻惩罚
	if int(a.get("naval_support_weeks", 0)) > 0:
		off *= 1.15
		defs *= 1.08
	elif int(a.get("landing_penalty_weeks", 0)) > 0:
		off *= 0.72
	var str_ratio: float = clampf(float(a.get("strength", 1000.0)) / maxf(1000.0, float(a.get("max_strength", 1000.0))), 0.25, 1.0)
	var supply_mult: float = 0.60 + 0.40 * clampf(float(a.get("supplies", 1.0)), 0.25, 1.0)
	return {"offense": off * str_ratio * supply_mult, "defense": defs * str_ratio * supply_mult, "speed": spd, "morale": mor * supply_mult, "battalions": int(inf + art + cav), "supply": clampf(float(a.get("supplies", 1.0)), 0.25, 1.0)}


static func fleet_combat_stats(sim, f: Dictionary) -> Dictionary:
	var units: Dictionary = f.get("units", {})
	var frig: float = float(units.get("frigates", 0))
	var iron: float = float(units.get("ironclads", 0))
	var t_frig: Dictionary = formation_unit_tier_info(sim, f, "frigates")
	var t_iron: Dictionary = formation_unit_tier_info(sim, f, "ironclads")
	var tech_m: float = 1.0 + sim.tech_mod("navy")
	var off: float = (frig * float(t_frig.get("off", 16.0)) + iron * float(t_iron.get("off", 32.0))) * tech_m
	var defs: float = (frig * float(t_frig.get("def", 16.0)) + iron * float(t_iron.get("def", 30.0))) * tech_m
	var raid: float = (frig * float(t_frig.get("raid", 1.2)) + iron * float(t_iron.get("raid", 1.5))) * tech_m
	var cmd_id: String = str(f.get("commander_id", ""))
	if cmd_id != "" and sim.commanders.has(cmd_id):
		var cmd: Dictionary = sim.commanders[cmd_id]
		off *= 1.0 + float(cmd.get("offense", 0.0))
		defs *= 1.0 + float(cmd.get("defense", 0.0))
		raid *= 1.0 + float(cmd.get("convoy_raid", 0.0))
	var str_ratio: float = clampf(float(f.get("strength", 100.0)) / maxf(100.0, float(f.get("max_strength", 100.0))), 0.25, 1.0)
	return {"offense": off * str_ratio, "defense": defs * str_ratio, "raid": raid * str_ratio, "ships": int(frig + iron)}


static func tick_military(sim, step_frac: float = 1.0) -> Dictionary:
	var summary := {"battle_warscore_delta": 0.0, "raid_bonus": 0.0, "blockade_bonus": 0.0, "escort_power": 0.0}
	var frac: float = clampf(step_frac, 0.05, 1.0)
	var is_week_end: bool = (frac >= 0.99 or posmod(int(sim.day), 7) == 0)
	var has_logistics: bool = "logistics" in sim.completed_tech
	# 每次推进代表 step_frac 周 = frac*7 个日历天；行军以"天"为单位结算。
	var elapsed_days: float = frac * 7.0
	# 补员与给养共用同一份友好领土判定。
	var supply_friendlies: Array = _supply_friendlies(sim)

	# 1. Advance armies along planned paths — 按日历天推进，不再瞬间改驻地。
	var landing_naval_events: Array = []
	for a in sim.armies:
		if is_week_end:
			if int(a.get("naval_support_weeks", 0)) > 0:
				a["naval_support_weeks"] = int(a["naval_support_weeks"]) - 1
			if int(a.get("landing_penalty_weeks", 0)) > 0:
				a["landing_penalty_weeks"] = int(a["landing_penalty_weeks"]) - 1
		var path: Array = a.get("path", [])
		if not path.is_empty():
			var next_rid: String = str(path[0])
			var cur_rid: String = str(a.get("state", ""))
			var by_sea: bool = bool(a.get("by_sea", false))
			var sea_hops: int = maxi(1, int(a.get("sea_hops", 1)))
			var is_sea_hop: bool = by_sea and path.size() <= sea_hops
			var need: float = sea_transport_days(sim, cur_rid, next_rid) if is_sea_hop else army_hop_days(sim, a, cur_rid, next_rid)
			a["days_per_hop"] = need
			var step_days: float = float(a.get("step_days", 0.0)) + elapsed_days
			if step_days >= need:
				var next_own: String = str(sim.owners.get(next_rid, ""))
				var is_hostile_sea_landing: bool = is_sea_hop and (next_own != "") and not (next_own in supply_friendlies) and not bool(a.get("evacuating", false))
				if is_hostile_sea_landing:
					var tgt_node_l: String = nearest_sea_node(sim, next_rid)
					var enemy_n_pow: float = float(sim.countries.get(next_own, {}).get("navy", 0)) * 18.0
					var escort_pow_l: float = 0.0
					var has_naval_gunfire := false
					var paired_fid: String = str(a.get("amphibious_fleet_id", ""))
					for f_es in sim.fleets:
						var f_es_id: String = str(f_es.get("id", ""))
						var f_es_mis: String = str(f_es.get("mission", "patrol"))
						var f_es_node: String = str(f_es.get("node", ""))
						var f_es_st: Dictionary = fleet_combat_stats(sim, f_es)
						var at_zone: bool = (f_es_node == tgt_node_l) or (str(f_es.get("inv_target_region", "")) == next_rid) or (paired_fid != "" and f_es_id == paired_fid)
						if f_es_mis == "naval_invasion" and at_zone:
							escort_pow_l += float(f_es_st.get("offense", 0.0)) * 1.35 + float(f_es_st.get("defense", 0.0)) * 0.65
							has_naval_gunfire = true
						elif f_es_mis in ["blockade", "escort_convoys"] and at_zone:
							escort_pow_l += float(f_es_st.get("offense", 0.0)) * 0.90 + float(f_es_st.get("defense", 0.0)) * 0.60
						elif f_es_mis == "patrol" and f_es_node == tgt_node_l:
							escort_pow_l += float(f_es_st.get("defense", 0.0)) * 0.65
					if enemy_n_pow >= 45.0 and escort_pow_l < enemy_n_pow * 0.48:
						# 制海权不足：登陆船队在近海被敌方主力舰队拦截击退，返回登船港！
						var str_now_i: float = float(a.get("strength", 1000.0))
						var sea_cas: float = clampf(str_now_i * 0.10, 150.0, 2500.0)
						a["strength"] = maxf(250.0, str_now_i - sea_cas)
						return_casualties(sim, sea_cas)
						if sim.conflict != null and sim.conflict.has_method("record_battle_casualties"):
							sim.conflict.record_battle_casualties(sea_cas, 0.0)
						a["morale"] = maxf(0.20, float(a.get("morale", 1.0)) - 0.22)
						a["organization"] = maxf(0.15, float(a.get("organization", 1.0)) - 0.22)
						a["path"] = []
						a["target_state"] = ""
						a["by_sea"] = false
						a["amphibious_target"] = ""
						a["step_days"] = 0.0
						a["progress"] = 0.0
						a["days_per_hop"] = 0.0
						a["march_days_left"] = 0.0
						a["eta_day"] = 0.0
						landing_naval_events.append({
							"fleet_id": paired_fid if paired_fid != "" else "transport",
							"node": tgt_node_l,
							"target_region": next_rid,
							"attacker_power": roundf(escort_pow_l * 10.0) / 10.0,
							"defender_power": roundf(enemy_n_pow * 10.0) / 10.0,
							"progress": clampf(escort_pow_l / maxf(1.0, enemy_n_pow) * 0.5, 0.05, 0.45),
							"intercepted": true,
							"day": int(sim.day),
						})
						var tnm_i: String = str(sim.regions_meta.get(next_rid, {}).get("name", next_rid))
						sim.log_entry("跨海登陆遭拦截", "「%s」在驶向 %s 近海时因缺乏足够护航舰队（制海权不足），遭敌海军拦截击退，损失 %.0f 人被迫退回登船港。" % [str(a.get("name", "军团")), tnm_i, sea_cas])
						continue
					# 抢滩成功：区分舰炮支援两栖突击 vs 无护航强行抢滩
					var tnm_l: String = str(sim.regions_meta.get(next_rid, {}).get("name", next_rid))
					if has_naval_gunfire:
						a["naval_support_weeks"] = 4
						a["landing_penalty_weeks"] = 0
						a["organization"] = maxf(0.25, float(a.get("organization", 1.0)) - 0.06)
						summary.battle_warscore_delta += 2.2
						sim.log_entry("两栖抢滩成功", "在护航舰队舰炮压制下，「%s」成功抢滩登陆 %s，建立稳固滩头阵地！" % [str(a.get("name", "军团")), tnm_l])
					else:
						a["landing_penalty_weeks"] = 3
						a["naval_support_weeks"] = 0
						var beach_cas: float = clampf(float(a.get("strength", 1000.0)) * 0.04, 80.0, 900.0)
						a["strength"] = maxf(250.0, float(a.get("strength", 1000.0)) - beach_cas)
						return_casualties(sim, beach_cas)
						a["organization"] = maxf(0.20, float(a.get("organization", 1.0)) - 0.16)
						a["morale"] = maxf(0.25, float(a.get("morale", 1.0)) - 0.10)
						sim.log_entry("强行跨海抢滩", "「%s」在缺乏专项登陆舰队掩护下强行登陆 %s，付出滩头伤亡 %.0f 人（3周内进攻战力受阻）。" % [str(a.get("name", "军团")), tnm_l, beach_cas])
				var trail_arr: Array = a.get("trail", [])
				if trail_arr.size() >= 64:
					trail_arr = trail_arr.slice(trail_arr.size() - 63)
				trail_arr.append(cur_rid)
				a["trail"] = trail_arr
				a["state"] = next_rid
				path.remove_at(0)
				a["path"] = path
				a["step_days"] = 0.0
				a["progress"] = 0.0
				if path.is_empty():
					a["target_state"] = ""
					a["by_sea"] = false
					a["evacuating"] = false
					a["days_per_hop"] = 0.0
			else:
				a["step_days"] = step_days
				a["progress"] = clampf(step_days / maxf(need, 0.01), 0.0, 1.0)
			# 兼容旧存档：缺少 march_days_left 时按剩余跳数粗估。
			var left: float = float(a.get("march_days_left", -1.0))
			if left < 0.0:
				left = need * float(a.get("path", []).size())
			left = maxf(0.0, left - elapsed_days)
			var still_moving: bool = not (a.get("path", []) as Array).is_empty()
			a["march_days_left"] = left if still_moving else 0.0
			a["eta_day"] = float(sim.day) + float(a["march_days_left"])
		else:
			# 只有友好领土上补给充足的驻军才能补员，且必须从兵源池实抽；抽不到不补。
			var stationed_owner: String = str(sim.owners.get(str(a.get("state", "")), ""))
			var m_mods_st: Dictionary = army_mobilization_modifiers(sim, a)
			if stationed_owner in supply_friendlies and float(a.get("supplies", 1.0)) >= 0.35:
				var mx: float = float(a.get("max_strength", 1000.0))
				var cur_str: float = float(a.get("strength", mx))
				var wage_rec_mult: float = 1.0 + float(sim.mil_wage_spec().get("manpower_rec", 0.0))
				var rec_rate: float = 0.045 * (1.25 if has_logistics else 1.0) * (1.0 + float(m_mods_st.get("recovery_rate", 0.0))) * maxf(0.4, wage_rec_mult) * frac
				var need: float = minf(mx - cur_str, mx * rec_rate)
				if need > 0.0 and consume_manpower(sim, need):
					a["strength"] = cur_str + need
			var wage_mor_mult: float = 1.0 + float(sim.mil_wage_spec().get("morale_rec", 0.0))
			a["morale"] = minf(1.0, float(a.get("morale", 1.0)) + maxf(0.02, (0.08 + float(m_mods_st.get("morale_recovery", 0.0)) * 0.25) * wage_mor_mult) * frac)
			var cur_org: float = float(a.get("organization", 1.0))
			a["organization"] = minf(1.0, cur_org + 0.06 * frac)

	# 1b. 补给线：驻于本国/同盟/附庸领土内或正在奉命撤回国内途中可免受孤军断粮减员；深入敌境则逐周损耗。
	for a_sup in sim.armies:
		var rid_s: String = str(a_sup.get("state", ""))
		var own_s: String = str(sim.owners.get(rid_s, ""))
		var in_supply: bool = (own_s in supply_friendlies) or bool(a_sup.get("evacuating", false))
		var sup_v: float = float(a_sup.get("supplies", 1.0))
		if in_supply:
			sup_v = minf(1.0, sup_v + 0.20 * frac)
		else:
			var is_overseas_e: bool = is_overseas_state(sim, rid_s)
			var drain_rate: float = 0.18 if (is_overseas_e and float(sim.convoys) <= 0.0) else 0.14
			sup_v = maxf(0.0, sup_v - drain_rate * frac)
		a_sup["supplies"] = sup_v
		if sup_v < 0.35 and not bool(a_sup.get("evacuating", false)):
			# 断粮：士气下滑并出现非战斗减员；减员同样是死亡，扣人口/兵源。
			a_sup["morale"] = maxf(0.15, float(a_sup.get("morale", 1.0)) - 0.12 * frac)
			var mx_sup: float = float(a_sup.get("max_strength", 1000.0))
			var str_before: float = float(a_sup.get("strength", 0.0))
			var str_after: float = maxf(0.0, str_before - mx_sup * 0.04 * frac)
			a_sup["strength"] = str_after
			if str_before > str_after:
				return_casualties(sim, str_before - str_after)
	# 补给线按驻地与铁路条件逐周演化；置于补员判定之后，当周判定仍用当周状态。
	if is_week_end:
		for a in sim.armies:
			a["supplies"] = lerpf(float(a.get("supplies", 1.0)), supply_quality(sim, a), 0.30)

	# 2. Advance fleets & resolve naval missions (保留近 7 日内的海上拦截战报，避免按日步进被次日清空)
	var kept_nb: Array = []
	if sim.naval_battles is Array:
		for prev_nb in sim.naval_battles:
			if prev_nb is Dictionary and bool(prev_nb.get("intercepted", false)) and int(sim.day) - int(prev_nb.get("day", -999)) <= 7:
				kept_nb.append(prev_nb)
	for ev_nb in landing_naval_events:
		kept_nb.append(ev_nb)
	sim.naval_battles = kept_nb
	var enemy_cid: String = str(sim.conflict.state.get("target", ""))
	var has_war: bool = not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war"
	var enemy_navy_pow: float = float(sim.countries.get(enemy_cid, {}).get("navy", 5)) * 18.0
	for f in sim.fleets:
		var fpath: Array = f.get("path", [])
		if not fpath.is_empty():
			var fneed: float = fleet_hop_days(sim)
			f["days_per_hop"] = fneed
			var f_step: float = float(f.get("step_days", 0.0)) + elapsed_days
			if f_step >= fneed:
				f["node"] = str(fpath[0])
				fpath.remove_at(0)
				f["path"] = fpath
				f["step_days"] = 0.0
				f["progress"] = 0.0
				if fpath.is_empty():
					f["target_node"] = ""
			else:
				f["step_days"] = f_step
				f["progress"] = clampf(f_step / maxf(fneed, 0.01), 0.0, 1.0)
			var f_left: float = maxf(0.0, float(f.get("march_days_left", fneed * float(fpath.size()))) - elapsed_days)
			var f_moving: bool = not (f.get("path", []) as Array).is_empty()
			f["march_days_left"] = f_left if f_moving else 0.0
			f["eta_day"] = float(sim.day) + float(f["march_days_left"])
		var fstats: Dictionary = fleet_combat_stats(sim, f)
		var fmx: float = float(f.get("max_strength", 200.0))
		f["strength"] = minf(fmx, float(f.get("strength", fmx)) + fmx * 0.035 * frac)
		f["morale"] = minf(1.0, float(f.get("morale", 1.0)) + 0.06 * frac)

		var mis: String = str(f.get("mission", "patrol"))
		if has_war and fpath.is_empty():
			if mis == "raid_convoys":
				summary.raid_bonus += clampf(float(fstats.raid) / maxf(40.0, enemy_navy_pow), 0.1, 1.8) * frac
			elif mis == "blockade":
				summary.blockade_bonus += clampf(float(fstats.offense) / maxf(45.0, enemy_navy_pow), 0.15, 2.2) * frac
				sim.conflict.set_blockade(true)
			elif mis == "escort_convoys":
				summary.escort_power += float(fstats.defense) * frac
			elif mis == "naval_invasion":
				var inv_rid: String = str(f.get("inv_target_region", ""))
				if inv_rid != "" and str(sim.owners.get(inv_rid, "")) == enemy_cid and bool(sim.regions_meta.get(inv_rid, {}).get("coastal", false)):
					var naval_roll: float = clampf(float(fstats.offense) / maxf(30.0, enemy_navy_pow * 0.85), 0.15, 1.8)
					sim.naval_battles.append({
						"fleet_id": str(f.id),
						"node": str(f.node),
						"target_region": inv_rid,
						"attacker_power": roundf(float(fstats.offense) * 10.0) / 10.0,
						"defender_power": roundf(enemy_navy_pow * 10.0) / 10.0,
						"progress": clampf(naval_roll * 0.52, 0.05, 0.98),
					})
					if naval_roll >= 1.15 and is_week_end and int(sim.week) % 4 == 0:
						# Establish amphibious beachhead or inflict heavy coast shock
						summary.battle_warscore_delta += 2.6
						sim.region_devastation[inv_rid] = minf(100.0, float(sim.region_devastation.get(inv_rid, 0.0)) + 6.0)
				else:
					summary.raid_bonus += 0.35 * frac

	# 封锁状态按舰队任务重算：只要有博弈存续（谈判/战争/收尾），封锁标志必须由
	# 处于封锁任务的舰队支撑——舰队改派、沉没或博弈结束后封锁自然解除，
	# 避免状态粘滞导致敌战分压力与封锁军费被永久收取。
	var fleet_blockading := false
	if not sim.conflict.state.is_empty():
		for f in sim.fleets:
			if str(f.get("mission", "patrol")) == "blockade":
				fleet_blockading = true
				break
	if not fleet_blockading and bool(sim.conflict.state.get("blockade", false)):
		sim.conflict.set_blockade(false)

	# 3. Active Frontline Land Battles during active war
	var next_battles: Array = []
	if has_war:
		var enemy_army_total: float = float(sim.countries.get(enemy_cid, {}).get("army", 10))
		var front_rid: String = _pick_frontline_region(sim, enemy_cid)
		var existing: Dictionary = sim.battles[0].duplicate(true) if not sim.battles.is_empty() else {}
		if existing.is_empty() or str(existing.get("enemy", "")) != enemy_cid:
			existing = {
				"id": "battle_" + enemy_cid.to_lower(),
				"region": front_rid,
				"region_name": str(sim.regions_meta.get(front_rid, {}).get("name", front_rid)),
				"enemy": enemy_cid,
				"terrain": str(sim.regions_meta.get(front_rid, {}).get("terrain", "平原")),
				"att_prog": 50.0,
				"att_cas": 0,
				"def_cas": 0,
				"weeks": 0,
			}
		var terr_spec: Dictionary = TERRAIN_COMBAT.get(str(existing.get("terrain", "平原")), {"width": 24, "def_mod": 1.0})
		var width_cap: int = int(terr_spec.get("width", 24))
		var own_off := 0.0
		var own_def := 0.0
		var total_batt := 0
		var combat_armies: Array = []
		# 主战斗只计入前线军团（与 occupation/front_line_strength 同一口径），
		# 后方留守的军团不再隔空参战；无军团抵达前线时保留原回退逻辑。
		var battle_enemy_regions: Dictionary = {}
		for rid_o in sim.owners:
			if str(sim.owners[rid_o]) == enemy_cid:
				battle_enemy_regions[str(rid_o)] = true
		for a in sim.armies:
			if str(a.get("posture", "advance")) == "garrison":
				continue
			if not _army_at_front(sim, str(a.get("state", "")), battle_enemy_regions, supply_friendlies):
				continue
			combat_armies.append(a)
			var st: Dictionary = army_combat_stats(sim, a)
			own_off += float(st.offense)
			own_def += float(st.defense)
			total_batt += int(st.battalions)
		if total_batt == 0 and not sim.armies.is_empty():
			combat_armies = [sim.armies[0]]
			var fallback_st := army_combat_stats(sim, sim.armies[0])
			own_off = float(fallback_st.offense)
			own_def = float(fallback_st.defense)
			total_batt = int(fallback_st.battalions)

		var b_rid: String = str(existing.get("region", front_rid))
		var b_tmods: Dictionary = Data.region_trait_mods(sim.regions_meta.get(b_rid, {}), b_rid)
		var width_eff: float = minf(1.0, float(width_cap) / maxf(8.0, float(total_batt)))
		var att_pow: float = (own_off * 0.72 + own_def * 0.28) * (0.55 + 0.45 * width_eff)
		var def_pow: float = maxf(25.0, enemy_army_total * 21.0 * (float(terr_spec.get("def_mod", 1.0)) + float(b_tmods.get("def_mod", 0.0))))
		var adv_ratio: float = clampf((att_pow - def_pow) / maxf(att_pow + def_pow, 40.0), -0.45, 0.45)

		if is_week_end:
			existing["weeks"] = int(existing.get("weeks", 0)) + 1
		existing["width"] = width_cap
		existing["att_power"] = roundf(att_pow)
		existing["def_power"] = roundf(def_pow)
		existing["att_prog"] = clampf(float(existing.get("att_prog", 50.0)) + adv_ratio * 24.0 * frac, 0.0, 100.0)

		var loss_mult_sum := 0.0
		for a_lm in combat_armies:
			loss_mult_sum += float(army_mobilization_modifiers(sim, a_lm).get("losses", 1.0))
		var avg_loss_mult: float = clampf((loss_mult_sum / float(combat_armies.size())) if not combat_armies.is_empty() else 1.0, 0.45, 2.0)
		var att_loss: int = maxi(1, int(roundf(clampf(def_pow * 1.45 * avg_loss_mult, 180.0, 3600.0) * frac)))
		var def_loss: int = maxi(1, int(roundf(clampf(att_pow * 1.55, 180.0, 3800.0) * frac)))
		existing["att_cas"] = int(existing.get("att_cas", 0)) + att_loss
		existing["def_cas"] = int(existing.get("def_cas", 0)) + def_loss
		# 战斗伤亡落地：我方死亡永久扣人口/兵源，并累加到 conflict 伤亡统计。
		return_casualties(sim, float(att_loss))
		if sim.conflict != null and sim.conflict.has_method("record_battle_casualties"):
			sim.conflict.record_battle_casualties(float(att_loss), float(def_loss))
		# Spread mild casualty attrition across participating combat armies
		var per_army_str_loss: float = (float(att_loss) * 0.28) / maxf(1.0, float(combat_armies.size()))
		for a_c in combat_armies:
			a_c["strength"] = maxf(250.0, float(a_c.get("strength", 1000.0)) - per_army_str_loss)
		sim.region_devastation[b_rid] = minf(100.0, float(sim.region_devastation.get(b_rid, 0.0)) + 2.2 * frac)

		if float(existing["att_prog"]) >= 96.0:
			summary.battle_warscore_delta += 4.5
			existing["att_prog"] = 58.0
			existing["region"] = _pick_frontline_region(sim, enemy_cid, b_rid)
			existing["region_name"] = str(sim.regions_meta.get(existing["region"], {}).get("name", existing["region"]))
		elif float(existing["att_prog"]) <= 4.0:
			summary.battle_warscore_delta -= 4.0
			existing["att_prog"] = 44.0
		else:
			summary.battle_warscore_delta += adv_ratio * 1.6 * frac
		next_battles.append(existing)
	# 3b. 多战线：按接壤边境段拆分，军团就近归建，各战线独立推进与累积伤亡。
	# battles[0] 仍保留为主战线，供所有旧接口与存档兼容。
	var new_fronts: Array = []
	var mf_enemy: String = str(sim.conflict.state.get("target", ""))
	var mf_enemy_army: float = float(sim.countries.get(mf_enemy, {}).get("army", 10))
	if has_war:
		var fregs: Array = _frontline_regions(sim, enemy_cid, 3)
		var prev_fronts: Dictionary = {}
		for pf in sim.fronts:
			prev_fronts[str(pf.get("id", ""))] = pf
		var assign: Array = []
		for ax in sim.armies:
			var apos: Vector2 = _region_vec(sim, str(ax.get("state", "")))
			var bi: int = 0
			var bd: float = 1e18
			for fj in range(fregs.size()):
				var dj: float = _geo_dist(apos, _region_vec(sim, str(fregs[fj])))
				if dj < bd:
					bd = dj
					bi = fj
			assign.append(bi)
		for fi in range(fregs.size()):
			var frid: String = str(fregs[fi])
			var fid: String = "front_%d_%s" % [fi, mf_enemy.to_lower()]
			var f: Dictionary = prev_fronts.get(fid, {}).duplicate(true)
			if f.is_empty() or str(f.get("enemy", "")) != mf_enemy:
				f = {"id": fid, "enemy": mf_enemy, "att_prog": 50.0, "att_cas": 0, "def_cas": 0, "weeks": 0}
			f["region"] = frid
			f["region_name"] = str(sim.regions_meta.get(frid, {}).get("name", frid))
			f["terrain"] = str(sim.regions_meta.get(frid, {}).get("terrain", "平原"))
			var f_spec: Dictionary = TERRAIN_COMBAT.get(str(f["terrain"]), {"width": 24, "def_mod": 1.0})
			var f_width: int = int(f_spec.get("width", 24))
			var f_off := 0.0
			var f_def := 0.0
			var f_batt := 0
			var f_cmd: String = "未指派"
			for ai2 in range(sim.armies.size()):
				if int(assign[ai2]) != fi or str(sim.armies[ai2].get("posture", "advance")) == "garrison":
					continue
				var fs: Dictionary = army_combat_stats(sim, sim.armies[ai2])
				f_off += float(fs.offense)
				f_def += float(fs.defense)
				f_batt += int(fs.battalions)
				var cid2: String = str(sim.armies[ai2].get("commander_id", ""))
				if cid2 != "" and sim.commanders.has(cid2):
					f_cmd = str(sim.commanders[cid2].get("name", f_cmd))
			if f_batt == 0 and not sim.armies.is_empty():
				var fb0: Dictionary = army_combat_stats(sim, sim.armies[0])
				f_off = float(fb0.offense) * 0.45
				f_def = float(fb0.defense) * 0.45
				# GDScript 整数除法会截断：营数取半改为四舍五入。
				f_batt = maxi(1, int(roundf(float(fb0.battalions) * 0.5)))
			var f_we: float = minf(1.0, float(f_width) / maxf(8.0, float(f_batt)))
			var f_att: float = (f_off * 0.72 + f_def * 0.28) * (0.55 + 0.45 * f_we)
			var f_share: float = 1.0 / maxf(1.0, float(fregs.size()))
			var f_enemy: float = maxf(25.0, mf_enemy_army * 21.0 * float(f_spec.get("def_mod", 1.0))) * f_share
			var f_adv: float = clampf((f_att - f_enemy) / maxf(f_att + f_enemy, 40.0), -0.45, 0.45)
			if is_week_end:
				f["weeks"] = int(f.get("weeks", 0)) + 1
			f["width"] = f_width
			f["att_power"] = roundf(f_att)
			f["def_power"] = roundf(f_enemy)
			f["commander"] = f_cmd
			f["battalions"] = f_batt
			f["att_prog"] = clampf(float(f.get("att_prog", 50.0)) + f_adv * 24.0 * frac, 0.0, 100.0)
			f["att_cas"] = int(f.get("att_cas", 0)) + maxi(1, int(roundf(clampf(f_enemy * 1.10, 60.0, 2200.0) * frac)))
			f["def_cas"] = int(f.get("def_cas", 0)) + maxi(1, int(roundf(clampf(f_att * 1.15, 60.0, 2300.0) * frac)))
			if fi > 0:
				sim.region_devastation[frid] = minf(100.0, float(sim.region_devastation.get(frid, 0.0)) + 1.1 * frac)
			new_fronts.append(f)
	sim.fronts = new_fronts
	sim.battles = next_battles

	# 4. Peace-time devastation recovery
	if not has_war:
		var to_erase: Array = []
		for rid_d in sim.region_devastation:
			var nv: float = float(sim.region_devastation[rid_d]) - 1.5 * frac
			if nv <= 0.2:
				to_erase.append(rid_d)
			else:
				sim.region_devastation[rid_d] = nv
		for er in to_erase:
			sim.region_devastation.erase(er)

	return summary


static func _pick_frontline_region(sim, enemy_cid: String, avoid_rid: String = "") -> String:
	for rid in sim.regions_meta:
		if str(sim.owners.get(rid, "")) == enemy_cid and rid != avoid_rid:
			for nb in _build_land_neighbors(sim, rid):
				if str(sim.owners.get(nb, "")) == sim.player:
					return rid
	for rid in sim.regions_meta:
		if str(sim.owners.get(rid, "")) == enemy_cid and rid != avoid_rid:
			return rid
	return sim.capital_region()
