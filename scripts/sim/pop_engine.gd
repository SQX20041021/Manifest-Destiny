extends RefCounted
## Native-accelerated 15-profession demographic, stratification, literacy, SoL, and AI batch engine.

const Data = preload("res://scripts/game_data.gd")
const NationalitiesEngine = preload("res://scripts/sim/nationalities_engine.gd")

const NUM_PROFS := 15
const NUM_IGS := 8

const PROF_SPECS := [
	[10.0, 4.0, 0.85, 0.50, 0.65, 1, 2, 0.85, 7, 0.15], # 0 academics
	[20.0, 5.0, 0.65, 0.00, 0.55, 2, 1, 0.90, 5, 0.10], # 1 aristocrats
	[10.0, 4.0, 0.55, 0.50, 0.45, 1, 2, 0.55, 7, 0.45], # 2 bureaucrats
	[20.0, 5.0, 0.75, 0.00, 0.60, 2, 0, 0.92, 7, 0.08], # 3 capitalists
	[10.0, 3.0, 0.78, 0.50, 0.45, 1, 5, 0.88, 1, 0.12], # 4 clergymen
	[ 7.0, 1.5, 0.35, 0.50, 0.20, 0, 7, 0.50, 2, 0.50], # 5 clerks
	[10.0, 3.0, 0.80, 0.50, 0.55, 1, 0, 0.60, 7, 0.40], # 6 engineers
	[10.0, 2.0, 0.16, 0.50, 0.02, 0, 6, 0.82, 5, 0.18], # 7 farmers
	[ 5.0, 1.0, 0.08, 0.50, 0.00, 0, 3, 0.75, 6, 0.25], # 8 laborers
	[ 7.0, 1.5, 0.24, 0.50, 0.12, 0, 3, 0.85, 7, 0.15], # 9 machinists
	[10.0, 5.0, 0.60, 0.50, 0.50, 1, 4, 0.88, 1, 0.12], # 10 officers
	[ 5.0, 0.2, 0.03, 0.25, 0.00, 0, 6, 0.72, 5, 0.28], # 11 peasants
	[10.0, 3.0, 0.32, 0.50, 0.22, 1, 7, 0.82, 0, 0.18], # 12 shopkeepers
	[ 1.0, 0.0, 0.00, 0.00, 0.00, 0, 6, 0.00, 6, 0.00], # 13 slaves
	[ 7.0, 1.5, 0.14, 0.50, 0.02, 0, 4, 0.90, 3, 0.10], # 14 soldiers
]

static var _prof_index: Dictionary = {}
static var _native_kernel: RefCounted = null
static var _native_checked: bool = false
static var _ai_baseline_cache: Dictionary = {}


static func get_native_kernel() -> RefCounted:
	if not _native_checked:
		_native_checked = true
		if ClassDB.class_exists(&"NativeSimKernel"):
			var inst = ClassDB.instantiate(&"NativeSimKernel")
			if inst != null and int(inst.call(&"ping")) == 20261114:
				_native_kernel = inst
	return _native_kernel


static func _ensure_prof_index() -> void:
	if not _prof_index.is_empty():
		return
	for idx in range(Data.PROF_ORDER.size()):
		_prof_index[Data.PROF_ORDER[idx]] = idx


static func ensure_region_pop(sim, region_id: String) -> Dictionary:
	_ensure_prof_index()
	if sim.region_pops.has(region_id):
		return sim.region_pops[region_id]
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	var owner_cid: String = str(sim.owners.get(region_id, sim.player))
	var cmeta: Dictionary = sim.countries.get(owner_cid, sim.countries.get(sim.player, {}))
	var pm: float = maxf(0.012, float(rmeta.get("population", 0.1)))
	var c_lit: float = float(cmeta.get("literacy", 0.25))
	if c_lit > 1.0:
		c_lit *= 0.01
	var c_sol: float = clampf(float(cmeta.get("sol", 8.5)), 2.5, 22.0)
	var is_inc: bool = bool(rmeta.get("incorporated", true))
	var strata: Array = []
	strata.resize(NUM_PROFS)
	strata.fill(0.0)
	var rec := {
		"pop_m": pm,
		"lit": clampf(c_lit * (1.0 if is_inc else 0.72), 0.03, 0.95),
		"sol": c_sol,
		"rad": pm * 14000.0,
		"loy": pm * 11000.0,
		"qual": clampf(0.18 + c_lit * 0.5, 0.12, 0.95),
		"sub_va": 0.0,
		"civic_va": 0.0,
		"strata": strata,
		"cultures": rmeta.get("cultures", []).duplicate(true),
		"religions": rmeta.get("religions", []).duplicate(true),
		"slave_share": float(rmeta.get("slave_share", 0.0)),
	}
	sim.region_pops[region_id] = rec
	return rec


static func sync_population_meta(sim) -> void:
	for rid_v in sim.region_pops:
		var rid: String = str(rid_v)
		if sim.regions_meta.has(rid):
			sim.regions_meta[rid]["population"] = maxf(0.001, float(sim.region_pops[rid_v].get("pop_m", 0.001)))


static func init_player_pops(sim) -> void:
	for region_id in sim.buildings:
		ensure_region_pop(sim, str(region_id))
	step_pops(sim, true)


static func grant_population(sim, delta_m: float = 0.0, factor: float = 1.0) -> void:
	var rids: Array = sim.buildings.keys()
	var tot := 0.0
	for rid in rids:
		var rp: Dictionary = ensure_region_pop(sim, str(rid))
		tot += maxf(0.01, float(rp.get("pop_m", 0.05)))
	if tot <= 0.0:
		return
	var new_tot: float = maxf(0.01, tot * factor + delta_m)
	var ratio: float = new_tot / tot
	for rid in rids:
		var rp: Dictionary = sim.region_pops[str(rid)]
		rp["pop_m"] = maxf(0.01, float(rp.get("pop_m", 0.05)) * ratio)
	sim.population = new_tot
	sync_population_meta(sim)


const _AI_GDP_MARKET_SCALE := 0.48
const _AI_GDP_UNREC_SCALE := 0.72

static func _calibrate_ai_gdp(raw_gdp: float, is_rec: bool, is_dec: bool) -> float:
	if is_dec:
		return maxf(0.05, raw_gdp * 0.45)
	return maxf(0.05, raw_gdp * (_AI_GDP_MARKET_SCALE if is_rec else _AI_GDP_UNREC_SCALE))

static var _needs_mat_cache := PackedFloat64Array()
static var _pop_need_scale := PackedFloat64Array()
static var _needs_mat_in_bundle: PackedByteArray = PackedByteArray()
static var _needs_mat_goods: Array[String] = []


static func _ensure_needs_matrix(good_keys: Array) -> PackedFloat64Array:
	var n_g := good_keys.size()
	if not _needs_mat_cache.is_empty() and _needs_mat_goods.size() == n_g:
		return _needs_mat_cache
	_needs_mat_goods.clear()
	for gk in good_keys:
		_needs_mat_goods.append(str(gk))
	_needs_mat_cache = PackedFloat64Array()
	_needs_mat_cache.resize(35 * n_g)
	_needs_mat_cache.fill(0.0)
	_pop_need_scale = PackedFloat64Array()
	_pop_need_scale.resize(n_g)
	_needs_mat_in_bundle = PackedByteArray()
	_needs_mat_in_bundle.resize(n_g)
	_needs_mat_in_bundle.fill(0)
	for band in range(35):
		var prof: Dictionary = Data.sol_needs_profile(float(band + 1))
		var basket: Dictionary = prof.get("basket", {})
		var row := band * n_g
		for gi in range(n_g):
			var w := float(basket.get(_needs_mat_goods[gi], 0.0))
			_needs_mat_cache[row + gi] = w
			if w > 0.0001:
				_needs_mat_in_bundle[gi] = 1
	# Calibrate physical unit conversion so 1836 reference SoL=10 consumption matches building scale cleanly
	for gi in range(n_g):
		var gk_s: String = _needs_mat_goods[gi]
		var base_need := float(Data.GOODS.get(gk_s, {}).get("need", 0.0))
		var ref10 := _needs_mat_cache[9 * n_g + gi]
		var ref16 := _needs_mat_cache[15 * n_g + gi]
		if ref10 > 0.002:
			var cal_m := 1.48 if gk_s == "grain" else (1.18 if gk_s == "clothes" else (0.95 if (gk_s in ["wine", "tea", "coffee", "porcelain", "groceries", "fruit"]) else 1.15))
			_pop_need_scale[gi] = (base_need * cal_m) / ref10
		elif ref16 > 0.001:
			_pop_need_scale[gi] = (maxf(base_need, 0.22) * 0.92) / ref16
		else:
			_pop_need_scale[gi] = 0.0
	return _needs_mat_cache


static func _consumer_basket_cost(sim) -> float:
	const WEIGHTS := {
		"grain": 0.31, "clothes": 0.21, "fish": 0.06, "groceries": 0.06, "wood": 0.08,
		"coal": 0.06, "furniture": 0.08, "liquor": 0.06, "sugar": 0.04, "tea": 0.04,
	}
	var sum_w := 0.0
	var acc := 0.0
	for g in WEIGHTS:
		var w: float = WEIGHTS[g]
		sum_w += w
		if sim.goods.has(g):
			var gm: Dictionary = sim.goods[g]
			acc += w * (float(gm.get("price", 1.0)) / maxf(1.0, float(gm.get("base", 1.0))))
		else:
			acc += w
	var base_idx: float = clampf(acc / maxf(0.01, sum_w), 0.65, 1.85)
	var infl_adj: float = 1.0 + clampf(float(sim.inflation_rate) * 2.2, -0.08, 0.45)
	return clampf(base_idx * infl_adj, 0.60, 2.10)


static func _ig_vote_multipliers(sim) -> PackedFloat64Array:
	var m := PackedFloat64Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
	# IG_ORDER: 0 industrialists, 1 landowners, 2 intelligentsia, 3 unions, 4 army, 5 devout, 6 rural, 7 pb
	if sim.has_law("autocracy"):
		m[1] *= 1.45; m[4] *= 1.20; m[0] *= 0.78; m[2] *= 0.72; m[3] *= 0.68
	elif sim.has_law("oligarchy"):
		m[1] *= 1.32; m[0] *= 1.24; m[3] *= 0.70
	elif sim.has_law("landed_voting"):
		m[1] *= 1.30; m[6] *= 1.15; m[0] *= 1.10
	elif sim.has_law("wealth_voting"):
		m[0] *= 1.40; m[7] *= 1.28; m[1] *= 1.10; m[3] *= 0.65
	elif sim.has_law("suffrage"):
		m[3] *= 1.45; m[2] *= 1.25; m[6] *= 1.25; m[7] *= 1.20; m[1] *= 0.72
	if sim.has_law("state_religion") or sim.has_law("theocracy"):
		m[5] *= 1.35
	elif sim.has_law("church"):
		m[5] *= 0.72; m[2] *= 1.18
	if sim.has_law("serfdom"):
		m[1] *= 1.32; m[6] *= 0.65
	if sim.has_law("abolition"):
		m[2] *= 1.10; m[3] *= 1.12; m[1] *= 0.85
	if sim.has_law("labor") or ("socialism" in sim.completed_tech):
		m[3] *= 1.22
	for i in range(Data.IG_ORDER.size()):
		var st: int = int(sim.ig_stance.get(Data.IG_ORDER[i], 0))
		if st == 1:
			m[i] *= 1.22
		elif st == -1:
			m[i] *= 0.74
	return m


## 劳动参与率：岗位是「劳动者」位置而非含家属人口。
## 劳力池 = 人口 × 参与率（女性参政法案提高参与率），家属人口按 dep_ratio 反推。
static func labor_participation(sim) -> float:
	var women: float = 0.10 if sim.has_law("rights_of_women") else 0.0
	return clampf((0.44 if sim.has_law("serfdom") else 0.48) + women, 0.30, 0.75)


static func _scalar_env(sim) -> Dictionary:
	var school_lvl: int = int(sim.institution_levels.get("schools", 0))
	var health_lvl: int = int(sim.institution_levels.get("health", 0))
	var police_lvl: int = int(sim.institution_levels.get("police", 0))

	var tax_rate: float = [0.065, 0.095, 0.130, 0.165, 0.210][clampi(int(sim.tax_level), 0, 4)]
	if sim.has_law("graduated_taxation"):
		tax_rate -= 0.025
	elif sim.has_law("consumption_based_taxation"):
		tax_rate -= 0.032
	elif sim.has_law("taxation"):
		tax_rate -= 0.015
	elif sim.has_law("land_tax"):
		tax_rate += 0.01

	var edu_acc: float = 0.07
	if sim.has_law("schools"):
		edu_acc += 0.26
	elif sim.has_law("church_schools"):
		edu_acc += 0.16
	edu_acc += float(school_lvl) * 0.085
	if "education" in sim.completed_tech:
		edu_acc += 0.06
	if "empiricism" in sim.completed_tech:
		edu_acc += 0.05

	var health_acc: float = 0.05
	if sim.has_law("health"):
		health_acc += 0.28
	elif sim.has_law("charity_hospitals"):
		health_acc += 0.14
	health_acc += float(health_lvl) * 0.06
	if "medicine" in sim.completed_tech:
		health_acc += 0.10

	# 福利效果由实际财政转移支付驱动：国库拨多少，居民才拿到多少补贴。
	# 法案只提供制度框架（最低救济），真正的补贴强度取决于社会保障署的拨款规模，
	# 这样「福利支出」与「居民收入」是同一笔钱，不会凭空消失。
	var wf_transfer: float = float(sim.get("welfare_transfer"))
	var wf_base: float = maxf(1.0, float(sim.population) * 1650.0 * 0.55)
	var welfare_m: float = clampf(wf_transfer / wf_base, 0.0, 1.0)
	# 法案只给最基本的制度性救济（象征性下限），真正的补贴强度完全由拨款决定。
	if sim.has_law("welfare"):
		welfare_m = maxf(welfare_m, 0.05)
	elif sim.has_law("poor_laws"):
		welfare_m = maxf(welfare_m, 0.02)

	var women_wf := 0.0
	if sim.has_law("rights_of_women"):
		women_wf = 0.10

	var tech_pb := 0.0
	for tid in ["mechanization", "electricity", "chemistry", "bessemer", "combustion_engine"]:
		if tid in sim.completed_tech:
			tech_pb += 0.16

	var wage_m := 1.0
	if "urbanization" in sim.completed_tech:
		wage_m += 0.06
	if sim.has_law("labor"):
		wage_m += 0.10
	if sim.has_law("investment"):
		wage_m += 0.06
	if sim.has_law("council_republic"):
		wage_m += 0.12

	var pol_sup := float(police_lvl) * 0.15
	if sim.has_law("militarized_police"):
		pol_sup += 0.45
	elif sim.has_law("police"):
		pol_sup += 0.30
	elif sim.has_law("local_police"):
		pol_sup += 0.12

	var sp: Dictionary = sim.sol_pressure_state() if sim.has_method("sol_pressure_state") else {"income_mult": 1.0, "cost_mult": 1.0, "health_add": 0.0}

	var div_tax_r: float = tax_rate * 0.72
	if sim.has_law("graduated_taxation"):
		div_tax_r = tax_rate * 1.45
	elif sim.has_law("consumption_based_taxation"):
		div_tax_r = tax_rate * 0.35
	elif sim.has_law("land_tax"):
		div_tax_r = tax_rate * 0.25

	return {
		"tax_rate": clampf(tax_rate, 0.04, 0.45),
		"div_tax_rate": clampf(div_tax_r, 0.02, 0.55),
		"basket_cost": _consumer_basket_cost(sim) * float(sp.cost_mult),
		"edu_access": clampf(edu_acc, 0.06, 0.98),
		"health_access": clampf(health_acc + float(sp.health_add), 0.0, 0.96),
		"pop_tech_mult": 1.0 - clampf(float(sim.tech_mod("pop")), 0.0, 0.45) * 0.80,
		"welfare_mult": clampf(welfare_m, 0.0, 1.0),
		"women_wf": women_wf,
		"labor_participation": labor_participation(sim),
		"tech_prod_bonus": tech_pb,
		"wage_mult": wage_m * float(sp.income_mult),
		"police_suppress": pol_sup,
		"legitimacy": float(sim.legitimacy()),
		"gov_wage_bill": float(sim.get("institution_wage_bill")),
		"military_wage_bill": float(sim.get("military_wage_bill")),
		"population": float(sim.population),
		"serfdom": 1 if sim.has_law("serfdom") else 0,
		"abolition": 1 if sim.has_law("abolition") else 0,
		"sub_self_ratio": clampf(0.72 + (0.08 if (sim.has_law("serfdom") or sim.has_law("traditionalism")) else 0.0) - (0.08 if "mechanization" in sim.completed_tech else 0.0) - (0.06 if "urbanization" in sim.completed_tech else 0.0), 0.25, 0.85),
	}


static func step_pops(sim, init_only: bool = false) -> void:
	_ensure_prof_index()
	var rids: Array = sim.buildings.keys()
	var n_reg: int = rids.size()
	if n_reg == 0:
		return

	var pop_m := PackedFloat64Array(); pop_m.resize(n_reg)
	var arable := PackedFloat64Array(); arable.resize(n_reg)
	var slave_share := PackedFloat64Array(); slave_share.resize(n_reg)
	var reg_lit := PackedFloat64Array(); reg_lit.resize(n_reg)
	var reg_sol := PackedFloat64Array(); reg_sol.resize(n_reg)
	var reg_rad := PackedFloat64Array(); reg_rad.resize(n_reg)
	var reg_loy := PackedFloat64Array(); reg_loy.resize(n_reg)
	var reg_va := PackedFloat64Array(); reg_va.resize(n_reg)
	var inc_arr := PackedInt32Array(); inc_arr.resize(n_reg)
	var job_slots := PackedFloat64Array(); job_slots.resize(n_reg * NUM_PROFS); job_slots.fill(0.0)
	var strata_curr := PackedFloat64Array(); strata_curr.resize(n_reg * NUM_PROFS); strata_curr.fill(0.0)
	# 政策因果通道（按州）：赈济实付转移点数 / 居民减税幅度 / 兴学教育接入加成
	var reg_relief_pts := PackedFloat64Array(); reg_relief_pts.resize(n_reg); reg_relief_pts.fill(0.0)
	var reg_hh_cut := PackedFloat64Array(); reg_hh_cut.resize(n_reg); reg_hh_cut.fill(0.0)
	var reg_edu_b := PackedFloat64Array(); reg_edu_b.resize(n_reg); reg_edu_b.fill(0.0)

	var abolish_slavery: bool = sim.has_law("abolition")
	var rp_rad_sum := 0.0
	var rp_loy_sum := 0.0
	var rp_sol_wsum := 0.0
	var rp_lit_wsum := 0.0
	var rp_pop_sum := 0.0
	for rid in rids:
		var rp_pre: Dictionary = ensure_region_pop(sim, str(rid))
		var p_m: float = maxf(0.01, float(rp_pre.get("pop_m", 0.05)))
		rp_rad_sum += float(rp_pre.get("rad", 0.0))
		rp_loy_sum += float(rp_pre.get("loy", 0.0))
		rp_sol_wsum += float(rp_pre.get("sol", 8.5)) * p_m
		rp_lit_wsum += float(rp_pre.get("lit", 0.25)) * p_m
		rp_pop_sum += p_m
	if not init_only and rp_pop_sum > 0.0:
		var rad_ext: float = sim.radicals - rp_rad_sum
		var loy_ext: float = sim.loyalists - rp_loy_sum
		var sol_ext: float = sim.sol - (rp_sol_wsum / rp_pop_sum)
		var lit_pct: float = sim.literacy * 100.0 if sim.literacy <= 1.0 else sim.literacy
		var lit_ext: float = clampf(lit_pct / 100.0, 0.02, 0.98) - (rp_lit_wsum / rp_pop_sum)
		if absf(rad_ext) > 1.0 or absf(loy_ext) > 1.0 or absf(sol_ext) > 0.005 or absf(lit_ext) > 0.0005:
			for rid in rids:
				var rp_s: Dictionary = sim.region_pops[str(rid)]
				var w_share: float = maxf(0.01, float(rp_s.get("pop_m", 0.05))) / rp_pop_sum
				if absf(rad_ext) > 1.0:
					rp_s["rad"] = clampf(float(rp_s.get("rad", 0.0)) + rad_ext * w_share, 0.0, float(rp_s.get("pop_m", 0.05)) * 550000.0)
				if absf(loy_ext) > 1.0:
					rp_s["loy"] = clampf(float(rp_s.get("loy", 0.0)) + loy_ext * w_share, 0.0, float(rp_s.get("pop_m", 0.05)) * 750000.0)
				if absf(sol_ext) > 0.005:
					rp_s["sol"] = clampf(float(rp_s.get("sol", 8.5)) + sol_ext, 1.0, 30.0)
				if absf(lit_ext) > 0.0005:
					rp_s["lit"] = clampf(float(rp_s.get("lit", 0.25)) + lit_ext, 0.02, 0.98)

	for r in range(n_reg):
		var rid: String = str(rids[r])
		var rp: Dictionary = ensure_region_pop(sim, rid)
		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		pop_m[r] = maxf(0.01, float(rp.get("pop_m", rmeta.get("population", 0.05))))
		arable[r] = maxf(4.0, float(rmeta.get("arable_land", 25)))
		slave_share[r] = 0.0 if abolish_slavery else float(rp.get("slave_share", rmeta.get("slave_share", 0.0)))
		reg_lit[r] = float(rp.get("lit", 0.25))
		reg_sol[r] = float(rp.get("sol", 8.5))
		reg_rad[r] = float(rp.get("rad", 0.0))
		reg_loy[r] = float(rp.get("loy", 0.0))
		reg_va[r] = float(sim.region_va.get(rid, 0.0))
		inc_arr[r] = 1 if bool(rmeta.get("incorporated", true)) else 0
		reg_relief_pts[r] = float(rp.get("relief_wk", 0.0)) / (pop_m[r] * 1650.0)
		reg_hh_cut[r] = maxf(0.0, -sim.region_household_tax_mod(rid))
		reg_edu_b[r] = float(rp.get("decree_edu", 0.0))

		var bmap: Dictionary = sim.buildings.get(rid, {})
		var pmap: Dictionary = sim.production_methods.get(rid, {})
		var base_off := r * NUM_PROFS
		for bid in bmap:
			var lvl: int = int(bmap[bid])
			if lvl <= 0 or not Data.BUILDINGS.has(bid):
				continue
			# 岗位 = 劳动者位置（不含家属）：内核按劳力池分配劳动者，再按 dep_ratio 反推家属人口。
			var j_m: float = float(lvl) * float(Data.BUILDINGS[bid].jobs) / 1000000.0
			var pm: String = str(pmap.get(bid, "basic"))
			var shares: Dictionary = Data.building_prof_shares(str(bid), pm)
			for prof_key in shares:
				var pidx: int = int(_prof_index.get(prof_key, -1))
				if pidx >= 0:
					job_slots[base_off + pidx] += j_m * float(shares[prof_key])
		var cur_st: Array = rp.get("strata", [])
		if cur_st.size() == NUM_PROFS:
			for p in range(NUM_PROFS):
				strata_curr[base_off + p] = float(cur_st[p])

	var good_keys: Array = Data.GOODS.keys()
	good_keys.sort()
	var n_g: int = good_keys.size()
	var needs_mat := _ensure_needs_matrix(good_keys)
	var g_eff := PackedFloat64Array(); g_eff.resize(n_g)
	var g_base := PackedFloat64Array(); g_base.resize(n_g)
	var cons_tax_r := 0.22 if sim.has_law("consumption_based_taxation") else 0.14
	var fx_sq := clampf(0.85 + 0.15 / maxf(float(sim.currency_value), 0.35), 0.85, 1.35)
	for gi in range(n_g):
		var gk: String = str(good_keys[gi])
		var g_rec: Dictionary = sim.goods.get(gk, Data.GOODS.get(gk, {}))
		var bp := maxf(1.0, float(g_rec.get("base", 20.0)))
		var cur_p := maxf(1.0, float(g_rec.get("price", bp)))
		var sev := float(sim.good_shortages.get(gk, 0.0))
		var fulf := clampf(float(sim.good_fulfillment.get(gk, 1.0)), 0.0, 1.0)
		var phys_gap := maxf(0.0, 1.0 - fulf)
		var ctax := cons_tax_r if (gk in sim.consumption_taxes) else 0.0
		g_base[gi] = bp
		g_eff[gi] = cur_p * (1.0 + ctax + sev * 0.22 + phys_gap * 0.55) * fx_sq
	var reg_profit := PackedFloat64Array(); reg_profit.resize(n_reg)
	var reg_wage := PackedFloat64Array(); reg_wage.resize(n_reg)
	var reg_acc_qual := PackedFloat64Array(); reg_acc_qual.resize(n_reg)
	var reg_acc_pol := PackedFloat64Array(); reg_acc_pol.resize(n_reg)
	var reg_acc_rad := PackedFloat64Array(); reg_acc_rad.resize(n_reg)
	var env_base: Dictionary = _scalar_env(sim)
	for r_idx in range(n_reg):
		var rid_e: String = str(rids[r_idx])
		reg_profit[r_idx] = float(sim.region_profits.get(rid_e, 0.0))
		var m_acc := clampf(float(sim.market_access.get(rid_e, sim.mapi_score)), 0.35, 1.0)
		var lab_f: float = float(sim.region_labor_factor.get(rid_e, 1.0))
		var ap_r: Dictionary = NationalitiesEngine.region_acceptance_profile(sim, rid_e)
		sim.region_acceptance_profile[rid_e] = ap_r
		var aw: float = clampf(float(ap_r.get("wage_mult", 1.0)), 0.45, 1.05)
		reg_acc_qual[r_idx] = clampf(float(ap_r.get("qual_mult", 1.0)), 0.40, 1.10)
		reg_acc_pol[r_idx] = clampf(float(ap_r.get("pol_mult", 1.0)), 0.08, 1.05)
		reg_acc_rad[r_idx] = clampf(float(ap_r.get("rad_mult", 1.0)), 0.75, 2.00)
		reg_wage[r_idx] = float(env_base.wage_mult) * (0.86 + 0.14 * m_acc) * lab_f * aw

	var params: Dictionary = env_base
	params["n_regions"] = n_reg
	params["n_goods"] = n_g
	params["needs_mat"] = needs_mat
	params["goods_eff_prices"] = g_eff
	params["goods_base"] = g_base
	params["reg_profit"] = reg_profit
	params["reg_wage_mult"] = reg_wage
	params["reg_acc_qual"] = reg_acc_qual
	params["reg_acc_pol"] = reg_acc_pol
	params["reg_acc_rad"] = reg_acc_rad
	params["pop_m"] = pop_m
	params["arable"] = arable
	params["slave_share"] = slave_share
	params["reg_lit"] = reg_lit
	params["reg_sol"] = reg_sol
	params["reg_rad"] = reg_rad
	params["reg_loy"] = reg_loy
	params["reg_va"] = reg_va
	params["job_slots"] = job_slots
	params["strata_curr"] = strata_curr
	params["reg_relief_points"] = reg_relief_pts
	params["reg_hh_tax_cut"] = reg_hh_cut
	params["reg_edu_bonus"] = reg_edu_b
	params["ig_vote_mult"] = _ig_vote_multipliers(sim)
	params["incorporated"] = inc_arr
	params["init_only"] = 1 if init_only else 0

	var kernel := get_native_kernel()
	var res: Dictionary = kernel.call(&"step_regions_pops", params) if kernel != null else _step_pops_gd_fallback(params)
	if res.is_empty():
		return

	var pop_next: PackedFloat64Array = res.get("pop_next", pop_m)
	var strata_next: PackedFloat64Array = res.get("strata_next", strata_curr)
	var lit_next: PackedFloat64Array = res.get("lit_next", reg_lit)
	var sol_next: PackedFloat64Array = res.get("sol_next", reg_sol)
	var rad_next: PackedFloat64Array = res.get("rad_next", reg_rad)
	var loy_next: PackedFloat64Array = res.get("loy_next", reg_loy)
	var qual_next: PackedFloat64Array = res.get("qual_next", PackedFloat64Array())
	var sub_va: PackedFloat64Array = res.get("subsistence_va", PackedFloat64Array())
	var civ_va: PackedFloat64Array = res.get("civic_va", PackedFloat64Array())

	var qual_sum := 0.0
	for r in range(n_reg):
		var rid: String = str(rids[r])
		var rp: Dictionary = sim.region_pops[rid]
		rp["pop_m"] = float(pop_next[r])
		rp["lit"] = float(lit_next[r])
		rp["sol"] = float(sol_next[r])
		rp["rad"] = float(rad_next[r])
		rp["loy"] = float(loy_next[r])
		if r < qual_next.size():
			rp["qual"] = float(qual_next[r])
			qual_sum += float(qual_next[r]) * float(pop_next[r])
		if r < sub_va.size():
			rp["sub_va"] = float(sub_va[r])
		if r < civ_va.size():
			rp["civic_va"] = float(civ_va[r])
		var st_arr: Array = []
		st_arr.resize(NUM_PROFS)
		var base_off := r * NUM_PROFS
		for p in range(NUM_PROFS):
			st_arr[p] = float(strata_next[base_off + p])
		rp["strata"] = st_arr
		if abolish_slavery:
			rp["slave_share"] = 0.0

	var prof_totals: PackedFloat64Array = res.get("prof_totals", PackedFloat64Array())
	sim.pop_strata_totals = {}
	for p in range(mini(prof_totals.size(), NUM_PROFS)):
		sim.pop_strata_totals[Data.PROF_ORDER[p]] = float(prof_totals[p])

	# 工资台账：各职业实际工资收入（市场工资 + 政府/军饷），与政府工资单实付额。
	var wage_by_strata: PackedFloat64Array = res.get("wage_income_by_strata", PackedFloat64Array())
	var wbs: Dictionary = {}
	for p_w in range(mini(wage_by_strata.size(), NUM_PROFS)):
		wbs[Data.PROF_ORDER[p_w]] = float(wage_by_strata[p_w])
	sim.econ_ledger["wage_income_by_strata"] = wbs
	sim.econ_ledger["gov_wage_paid"] = float(res.get("gov_wage_paid", 0.0))
	sim.econ_ledger["mil_wage_paid"] = float(res.get("mil_wage_paid", 0.0))
	sim.econ_ledger["wage_bill_paid"] = float(res.get("gov_wage_paid", 0.0)) + float(res.get("mil_wage_paid", 0.0))

	var ig_pow: PackedFloat64Array = res.get("ig_power", PackedFloat64Array())
	sim.ig_pop_power = {}
	for i in range(mini(ig_pow.size(), NUM_IGS)):
		sim.ig_pop_power[Data.IG_ORDER[i]] = float(ig_pow[i])

	var tot_m: float = maxf(0.01, float(res.get("total_pop_m", sim.population)))
	sim.workforce_pop = float(res.get("workforce_m", tot_m * 0.48))
	sim.dependents_pop = float(res.get("dependents_m", tot_m * 0.52))
	sim.qualifications_avg = clampf(qual_sum / tot_m, 0.10, 1.0)
	sim.sol_lower = float(res.get("sol_lower", 6.0))
	sim.sol_middle = float(res.get("sol_middle", 11.0))
	sim.sol_upper = float(res.get("sol_upper", 17.0))

	var raw_pdem: PackedFloat64Array = res.get("pop_demands", PackedFloat64Array())
	if raw_pdem.size() == n_g:
		var new_pd: Dictionary = {}
		var art_mult := clampf(sim.sol / 10.0, 0.65, 1.55)
		var blocked_pool: float = 0.0
		var fallback_lux := ["fine_art", "porcelain", "silk", "furniture", "wine"]
		var has_auto_tech: bool = ("combustion_engine" in sim.completed_tech) or ("conveyor_assembly" in sim.completed_tech) or sim.building_count("auto_factory") > 0
		var has_radio_tech: bool = ("radio" in sim.completed_tech) or sim.building_count("electrics_factory") > 0
		var has_tel_tech: bool = ("telephone" in sim.completed_tech) or ("electricity" in sim.completed_tech) or sim.building_count("electrics_factory") > 0
		var has_elec_tech: bool = ("electricity" in sim.completed_tech) or sim.building_count("power_plant") > 0
		var has_rub_tech: bool = ("rubber_mastication" in sim.completed_tech) or ("vulcanization" in sim.completed_tech) or ("electricity" in sim.completed_tech) or sim.building_count("rubber_plantation") > 0 or int(sim.week) >= 1820
		var has_oil_tech: bool = ("pumpjacks" in sim.completed_tech) or ("electricity" in sim.completed_tech) or sim.building_count("oil_well") > 0 or sim.building_count("whaling") > 0 or int(sim.week) >= 1600
		for gi_p in range(n_g):
			var gk_p: String = str(good_keys[gi_p])
			if gi_p < _needs_mat_in_bundle.size() and _needs_mat_in_bundle[gi_p] == 1:
				var pscale := float(_pop_need_scale[gi_p]) if gi_p < _pop_need_scale.size() else 120.0
				if gk_p in ["wine", "tea", "coffee", "porcelain", "fine_art"]:
					pscale *= art_mult
				var dem_v: float = maxf(0.0, float(raw_pdem[gi_p]) * pscale)
				var uninvented := (
					(gk_p == "automobiles" and not has_auto_tech)
					or (gk_p == "radios" and not has_radio_tech)
					or (gk_p == "telephones" and not has_tel_tech)
					or (gk_p == "electricity" and not has_elec_tech)
					or (gk_p == "rubber" and not has_rub_tech)
					or (gk_p == "oil" and not has_oil_tech)
				)
				if uninvented:
					blocked_pool += dem_v
					new_pd[gk_p] = 0.0
				else:
					new_pd[gk_p] = dem_v
			else:
				new_pd[gk_p] = 0.0
		if blocked_pool > 0.01:
			var share_f: float = blocked_pool / float(fallback_lux.size())
			for fl_k in fallback_lux:
				if new_pd.has(fl_k):
					new_pd[fl_k] = float(new_pd[fl_k]) + share_f
		sim.pop_needs_demand = new_pd

	var st_econ: PackedFloat64Array = res.get("strata_econ", PackedFloat64Array())
	var t_names := ["lower", "middle", "upper"]
	var econ_sum: Dictionary = {}
	for ti in range(3):
		var pop_t := float(st_econ[ti * 4 + 0]) if st_econ.size() >= 12 else 0.0
		var inc_t := float(st_econ[ti * 4 + 1]) if st_econ.size() >= 12 else 0.0
		var exp_t := float(st_econ[ti * 4 + 2]) if st_econ.size() >= 12 else 0.0
		var tax_t := float(st_econ[ti * 4 + 3]) if st_econ.size() >= 12 else 0.0
		var surp_pct := ((inc_t - tax_t - exp_t) / maxf(exp_t, 1.0)) * 100.0
		econ_sum[t_names[ti]] = {
			"pop_m": pop_t,
			"sol": sim.sol_lower if ti == 0 else (sim.sol_middle if ti == 1 else sim.sol_upper),
			"income_wk": inc_t,
			"expense_wk": exp_t,
			"tax_wk": tax_t,
			"surplus_pct": clampf(surp_pct, -80.0, 220.0),
		}
	var births_wk := float(res.get("births_wk", tot_m * 0.0005))
	var deaths_wk := float(res.get("deaths_wk", tot_m * 0.00038))
	var promo_wk := float(res.get("promo_wk", 0.0))
	var lit_dwk := float(res.get("lit_delta_wk", 0.0))
	econ_sum["demo"] = {
		"birth_yr_pct": (births_wk / tot_m) * 52.0 * 100.0,
		"death_yr_pct": (deaths_wk / tot_m) * 52.0 * 100.0,
		"net_yr_pct": ((births_wk - deaths_wk) / tot_m) * 52.0 * 100.0,
		"migration_yr_pct": 0.0, "actual_yr_pct": 0.0,
		"promo_yr_pct": (promo_wk / tot_m) * 52.0 * 100.0,
		"lit_yr_delta": lit_dwk * 52.0 * 100.0,
		"basket_ratio": float(env_base.basket_cost),
	}
	sim.pop_economy_summary = econ_sum

	if init_only:
		sim.population = tot_m
		var nat_sol: float = float(res.get("nat_sol", sim.sol))
		var nat_lit: float = float(res.get("nat_lit", sim.literacy))
		sim.sol = nat_sol
		if sim.literacy <= 1.0:
			sim.literacy = clampf(nat_lit, 2.0, 98.0)
		else:
			sim.literacy = clampf(sim.literacy * 0.65 + nat_lit * 0.35, 2.0, 98.0)
		sim.radicals = float(res.get("radicals_total", sim.radicals))
		sim.loyalists = float(res.get("loyalists_total", sim.loyalists))
		sim.region_migration = {}
		for rid_v in rids:
			var rid_s: String = str(rid_v)
			var att_i := region_migration_attraction(sim, rid_s)
			sim.region_migration[rid_s] = {"score": roundf(float(att_i.score) * 10.0) / 10.0, "net_k": 0.0, "policy": str(_migration_law_factor(sim).label)}
	else:
		var pop_before_m: float = float(sim.population)
		_apply_regional_decrees_to_pops(sim, rids)
		_step_migration(sim, rids)
		tot_m = 0.0
		var sum_sol_w := 0.0
		var sum_lit_w := 0.0
		var sum_rad := 0.0
		var sum_loy := 0.0
		for rid in rids:
			var rp_fin: Dictionary = sim.region_pops[str(rid)]
			var pm_f: float = maxf(0.01, float(rp_fin.get("pop_m", 0.05)))
			tot_m += pm_f
			sum_sol_w += float(rp_fin.get("sol", 8.0)) * pm_f
			sum_lit_w += float(rp_fin.get("lit", 0.25)) * pm_f
			sum_rad += float(rp_fin.get("rad", 0.0))
			sum_loy += float(rp_fin.get("loy", 0.0))
		sim.population = maxf(0.01, tot_m)
		sim.pop_week_delta_m = float(sim.population) - pop_before_m
		sim.pop_natural_delta_m = births_wk - deaths_wk
		if sim.pop_economy_summary is Dictionary and sim.pop_economy_summary.has("demo"):
			var dm_fix: Dictionary = sim.pop_economy_summary["demo"]
			dm_fix["migration_yr_pct"] = ((sim.pop_week_delta_m - sim.pop_natural_delta_m) / maxf(sim.population, 0.01)) * 52.0 * 100.0
			dm_fix["actual_yr_pct"] = (sim.pop_week_delta_m / maxf(sim.population, 0.01)) * 52.0 * 100.0
			sim.pop_economy_summary["demo"] = dm_fix
		sim.sol = sum_sol_w / sim.population
		sim.literacy = clampf((sum_lit_w / sim.population) * 100.0, 2.0, 98.0)
		sim.radicals = sum_rad
		sim.loyalists = sum_loy
		sync_population_meta(sim)


static func _apply_regional_decrees_to_pops(sim, rids: Array) -> void:
	sim.relief_cost = 0.0
	if sim.region_decrees.is_empty() and sim.region_devastation.is_empty():
		for rid_clr in rids:
			var rp_clr: Dictionary = sim.region_pops.get(str(rid_clr), {})
			if not rp_clr.is_empty():
				rp_clr["relief_wk"] = 0.0
				rp_clr["decree_edu"] = 0.0
		return
	for rid_v in rids:
		var rid: String = str(rid_v)
		var rp: Dictionary = sim.region_pops[rid]
		var pm: float = maxf(0.01, float(rp.get("pop_m", 0.05)))
		var decs: Array = sim.region_decrees.get(rid, [])
		if "emergency_relief" in decs:
			# 赈济 = 实付转移：按缺口计算所需拨款，但只从国库实际支付得起的部分；
			# 实付额计入居民收入（relief_wk → 下周内核 welf_gain），relief_cost == 实付。
			var floor_sol: float = float(Data.DECREES["emergency_relief"].get("sol_floor", 8.0))
			var cur_sol: float = float(rp.get("sol", 8.0))
			rp["relief_wk"] = 0.0
			if cur_sol < floor_sol:
				var gap: float = floor_sol - cur_sol
				var desired: float = gap * pm * 1500.0
				# 救济预算用「含本周待入账 balance」的投影现金：step_pops 跑在
				# treasury += balance 之前，只看 treasury 会用过期余额错误压缩救济。
				var avail: float = maxf(0.0, float(sim.treasury) + float(sim.balance) - sim.relief_cost)
				var paid: float = minf(desired, avail)
				if paid > 0.0 and desired > 0.0:
					var frac: float = paid / desired
					rp["relief_wk"] = paid
					sim.relief_cost += paid
					rp["rad"] = maxf(0.0, float(rp.get("rad", 0.0)) - pm * 1200.0 * frac)
		else:
			rp["relief_wk"] = 0.0
		if "violent_suppression" in decs:
			rp["rad"] = maxf(0.0, float(rp.get("rad", 0.0)) * 0.96 - pm * 1500.0)
		if "promote_social_mobility" in decs:
			# 兴学育才：并入本州教育接入（内核 edu_access），识字率经就学目标渐进收敛，
			# 不再直接改写识字率。
			rp["decree_edu"] = float(Data.DECREES["promote_social_mobility"].get("edu_bonus", 0.15))
		else:
			rp["decree_edu"] = 0.0
		# 居民减税经由内核 tax_frac 下降起作用（reg_hh_tax_cut），不再直接加成 SoL。
		if "promote_national_values" in decs:
			var cults: Array = rp.get("cultures", []).duplicate(true)
			if cults.size() >= 2 and cults[0] is Array and cults[1] is Array:
				var c0: Array = cults[0].duplicate()
				var c1: Array = cults[1].duplicate()
				if c0.size() >= 2 and c1.size() >= 2:
					var shift: float = minf(float(c1[1]), 0.004)
					if shift > 0.0:
						c0[1] = float(c0[1]) + shift
						c1[1] = float(c1[1]) - shift
						cults[0] = c0
						cults[1] = c1
						rp["cultures"] = cults
		var dev: float = float(sim.region_devastation.get(rid, 0.0))
		if dev > 1.0:
			rp["pop_m"] = maxf(0.01, pm * (1.0 - dev * 0.000018))


static func _migration_law_factor(sim) -> Dictionary:
	if sim.has_law("closed_borders"):
		return {"domestic": 0.20, "external": 0.0, "label": "闭关锁国"}
	elif sim.has_law("migration_controls"):
		var open_cit: bool = sim.has_law("citizenship") or sim.has_law("cultural_exclusion")
		return {"domestic": 0.75, "external": 0.65 if open_cit else 0.35, "label": "移民管制"}
	return {"domestic": 1.15, "external": 1.25, "label": "自由移民"}


static func _is_new_world_region(rid: String, rmeta: Dictionary) -> bool:
	var cont: String = str(rmeta.get("continent", ""))
	if cont in ["americas", "north_america", "south_america", "oceania"]:
		return true
	return rid.begins_with("STATE_NEW_SOUTH_WALES") or rid.begins_with("STATE_VICTORIA") or rid.begins_with("STATE_QUEENSLAND") or rid.begins_with("STATE_SOUTH_AUSTRALIA") or rid.begins_with("STATE_WESTERN_AUSTRALIA") or rid.begins_with("STATE_NORTHERN_TERRITORY") or rid.begins_with("STATE_TASMANIA") or rid.begins_with("STATE_NORTH_ISLAND") or rid.begins_with("STATE_SOUTH_ISLAND")


static func region_migration_attraction(sim, rid: String) -> Dictionary:
	var rp: Dictionary = ensure_region_pop(sim, rid)
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var pm: float = maxf(0.02, float(rp.get("pop_m", 0.1)))
	var sol_v: float = float(rp.get("sol", 8.5))
	var arable: float = maxf(4.0, float(rmeta.get("arable_land", 25)))
	var land_room: float = clampf((arable - pm * 10.0) * 0.25, -4.0, 9.0)
	var dev: float = float(sim.region_devastation.get(rid, 0.0))
	var cit_bonus: float = 4.0 if sim.has_law("citizenship") else (2.5 if sim.has_law("cultural_exclusion") else -1.5)
	var cont_bonus: float = 3.5 if _is_new_world_region(rid, rmeta) else 0.0
	# 移民吸引力由真实条件决定（生活水平/土地/文化/区位/工资岗位）；政策经由迁移成本调控流量。
	# 工资拉力：高工资/岗位紧缺地区吸引劳工迁入，形成劳动力空间均衡。
	var wage_pull: float = clampf((float(sim.region_labor_factor.get(rid, 1.0)) - 1.0) * 10.0, -6.0, 8.0)
	var score: float = clampf(sol_v * 2.1 + land_room + cit_bonus + cont_bonus + wage_pull - dev * 0.22, 0.0, 60.0)
	return {"score": score, "land_room": land_room, "decree_bonus": 0.0, "cit_bonus": cit_bonus, "wage_pull": wage_pull}


static func build_world_migration_map(sim) -> Dictionary:
	var out: Dictionary = {}
	if sim == null or not (sim.regions_meta is Dictionary):
		return out
	var owner_pop_sum: Dictionary = {}
	for rid_v in sim.regions_meta.keys():
		var rid: String = str(rid_v)
		var oid: String = str(sim.owners.get(rid, ""))
		var pm: float = maxf(0.015, float(sim.region_pops.get(rid, {}).get("pop_m", sim.regions_meta[rid].get("population", 0.05))))
		owner_pop_sum[oid] = float(owner_pop_sum.get(oid, 0.0)) + pm

	for rid_v in sim.regions_meta.keys():
		var rid: String = str(rid_v)
		if sim.region_migration.has(rid) and sim.region_migration[rid] is Dictionary:
			out[rid] = sim.region_migration[rid]
			continue
		var rmeta: Dictionary = sim.regions_meta[rid]
		var oid: String = str(sim.owners.get(rid, ""))
		var cm: Dictionary = sim.countries.get(oid, {})
		var is_dec: bool = bool(cm.get("decentralized", false))
		var rp: Dictionary = sim.region_pops.get(rid, {})
		var pm: float = maxf(0.02, float(rp.get("pop_m", rmeta.get("population", 0.1))))
		var owner_pop: float = maxf(pm, float(owner_pop_sum.get(oid, pm)))
		var cgdp_m: float = float(cm.get("gdp", 0.0))
		var gdp_pc: float = cgdp_m / maxf(owner_pop, 0.05)
		var est_sol: float = float(rp.get("sol", 0.0))
		if est_sol <= 0.1:
			est_sol = 5.4 if is_dec else clampf(7.2 + log(maxf(gdp_pc, 0.18) / 0.45) * 2.4, 5.5, 16.5)
		var arable: float = maxf(4.0, float(rmeta.get("arable_land", 25)))
		var land_room: float = clampf((arable - pm * 10.0) * 0.25, -4.0, 9.0)
		var dev: float = float(sim.region_devastation.get(rid, 0.0))
		var cont_bonus: float = 3.5 if _is_new_world_region(rid, rmeta) else 0.0
		var scen_laws: Array = Data.COUNTRY_SCENARIOS.get(oid, {}).get("laws", [])
		var cit_bonus := 0.5
		if is_dec:
			cit_bonus = -3.0
		elif "citizenship" in scen_laws:
			cit_bonus = 4.0
		elif "cultural_exclusion" in scen_laws:
			cit_bonus = 2.5
		var sb = rmeta.get("starting_buildings", {})
		var b_lvl := 0.0
		if sb is Dictionary:
			for lv in sb.values():
				b_lvl += float(lv)
		var ind_pull: float = clampf(b_lvl * 0.35, 0.0, 6.0)
		var max_sc := 12.0 if is_dec else 60.0
		var score: float = clampf(est_sol * 2.1 + land_room + cit_bonus + cont_bonus + ind_pull - dev * 0.22, 1.0, max_sc)
		out[rid] = {"score": roundf(score * 10.0) / 10.0, "net_k": 0.0, "policy": "自由移民" if not is_dec else "部族自治"}
	return out


static func _step_migration(sim, rids: Array) -> void:
	if rids.is_empty():
		return
	var law_fac := _migration_law_factor(sim)
	var dom_f: float = float(law_fac.domestic)
	var ext_f: float = float(law_fac.external)
	var scores: Dictionary = {}
	var avg_score := 0.0
	var top_rid := str(rids[0])
	var top_score := -1.0
	for rid_v in rids:
		var rid: String = str(rid_v)
		var att: Dictionary = region_migration_attraction(sim, rid)
		var sc: float = float(att.score)
		scores[rid] = sc
		avg_score += sc
		if sc > top_score:
			top_score = sc
			top_rid = rid
	avg_score /= maxf(1.0, float(rids.size()))

	var net_delta_m: Dictionary = {}
	var outflows: Dictionary = {}
	var inflows: Dictionary = {}
	var total_out := 0.0
	var total_in := 0.0
	for rid_v in rids:
		var rid: String = str(rid_v)
		var rp: Dictionary = sim.region_pops[rid]
		var pm: float = maxf(0.01, float(rp.get("pop_m", 0.05)))
		var diff: float = float(scores[rid]) - avg_score
		var dom_shift: float = clampf(diff * 0.00018 * dom_f * pm, -pm * 0.008, pm * 0.012)
		# 移民安置补助降低迁入成本 → 放大净流入，而非直接抬高吸引力
		if dom_shift > 0.0 and "greener_grass" in sim.region_decrees.get(rid, []):
			var mig_cut: float = float(Data.DECREES["greener_grass"].get("mig_cost_cut", 0.5))
			dom_shift = minf(dom_shift * (1.0 + mig_cut), pm * 0.018)
		if dom_shift < 0.0:
			var available: float = minf(-dom_shift, maxf(0.0, pm - 0.01))
			outflows[rid] = available
			total_out += available
		elif dom_shift > 0.0:
			inflows[rid] = dom_shift
			total_in += dom_shift

	# 先限制来源余量，再按两侧较小总量等额配对；补助只能改变流量，不能造人。
	var moved_m: float = minf(total_out, total_in)
	for rid_v in rids:
		var rid: String = str(rid_v)
		var delta_m := 0.0
		if total_out > 0.0:
			delta_m -= float(outflows.get(rid, 0.0)) / total_out * moved_m
		if total_in > 0.0:
			delta_m += float(inflows.get(rid, 0.0)) / total_in * moved_m
		var rp: Dictionary = sim.region_pops[rid]
		rp["pop_m"] = float(rp.get("pop_m", 0.05)) + delta_m
		net_delta_m[rid] = delta_m

	# Maintain and advance Mass Migration Target waves
	if ext_f <= 0.0:
		sim.mass_migrations = []
	else:
		var active_waves: Array = []
		for w_v in sim.mass_migrations:
			var w: Dictionary = w_v.duplicate()
			var trid: String = str(w.get("target_region", ""))
			if not sim.region_pops.has(trid):
				continue
			var origin_cid: String = str(w.get("origin_cid", ""))
			if origin_cid == sim.player or not sim.countries.has(origin_cid) or bool(sim.countries[origin_cid].get("extinct", false)):
				continue
			var origin: Dictionary = sim.countries[origin_cid]
			var source_m: float = maxf(0.0, float(origin.get("population", 0.0)))
			var rem: int = int(w.get("remaining_weeks", 0)) - 1
			var weekly_m: float = minf(maxf(0.0, source_m - 0.01), maxf(0.0, float(w.get("weekly_m", 0.0045)) * ext_f))
			if weekly_m <= 0.0:
				continue
			# 所有移民潮共用来源国剩余人口，扣减与目的地入账必须等量。
			origin["population"] = source_m - weekly_m
			var trp: Dictionary = sim.region_pops[trid]
			trp["pop_m"] = float(trp.get("pop_m", 0.1)) + weekly_m
			net_delta_m[trid] = float(net_delta_m.get(trid, 0.0)) + weekly_m
			var c_tag: String = str(w.get("culture", "north_german"))
			var cults: Array = trp.get("cultures", []).duplicate()
			var found_c := false
			for idx in cults.size():
				var entry = cults[idx]
				if entry is Array and entry.size() >= 2 and str(entry[0]) == c_tag:
					var uc: Array = entry.duplicate()
					uc[1] = minf(0.95, float(uc[1]) + 0.003)
					cults[idx] = uc
					found_c = true
					break
			if not found_c and cults.size() < 4:
				cults.append([c_tag, 0.018])
			if not cults.is_empty():
				trp["cultures"] = cults
			if rem > 0:
				w["remaining_weeks"] = rem
				w["absorbed_k"] = float(w.get("absorbed_k", 0.0)) + weekly_m * 1000.0
				active_waves.append(w)
		# Trigger new historical / economic mass migration wave when high-pull state qualifies
		var check_nw_tick: bool = (sim.week > 0) and (sim.week % 24 == 3)
		var check_ow_tick: bool = (sim.week > 0) and (sim.week % 52 == 3)
		if (check_nw_tick or check_ow_tick) and ext_f >= 0.35 and active_waves.size() < 2:
			var mm_rid: String = ""
			var mm_score: float = -1.0
			var mm_is_nw: bool = false
			var mm_sol: float = 8.5
			var mm_cont: String = ""
			var mm_rmeta: Dictionary = {}
			var p_cont: String = str(sim.countries.get(sim.player, {}).get("continent", ""))
			var p_is_nw: bool = (p_cont in ["americas", "north_america", "south_america", "oceania"]) or (sim.player in ["NSW", "SAS", "WAS", "TAS", "NZL", "AST"])
			for c_rid_v in rids:
				var c_rid: String = str(c_rid_v)
				var c_dev: float = float(sim.region_devastation.get(c_rid, 0.0))
				if c_dev >= 10.0:
					continue
				var c_already: bool = false
				for ew in active_waves:
					if str(ew.get("target_region", "")) == c_rid:
						c_already = true
						break
				if c_already:
					continue
				var c_rmeta: Dictionary = sim.regions_meta.get(c_rid, {})
				var c_cont: String = str(c_rmeta.get("continent", ""))
				var c_arable: float = float(c_rmeta.get("arable_land", 25.0))
				var c_is_nw: bool = _is_new_world_region(c_rid, c_rmeta) and (p_is_nw or c_arable >= 30.0)
				var c_cadence_ok: bool = check_nw_tick if c_is_nw else check_ow_tick
				var c_cap: int = 2 if c_is_nw else 1
				if not c_cadence_ok or active_waves.size() >= c_cap:
					continue
				var c_att: Dictionary = region_migration_attraction(sim, c_rid)
				var c_sc: float = float(c_att.get("score", 0.0))
				var c_lr: float = float(c_att.get("land_room", 0.0))
				var c_rp: Dictionary = sim.region_pops.get(c_rid, {})
				var c_sol: float = float(c_rp.get("sol", 8.5))
				var c_ok: bool = (c_sc >= 28.0 and c_sol >= 9.5 and c_lr >= 1.5) if c_is_nw else (c_sc >= 38.0 and c_sol >= 13.5 and c_lr >= 4.0)
				if c_ok and c_sc > mm_score:
					mm_rid = c_rid
					mm_score = c_sc
					mm_is_nw = c_is_nw
					mm_sol = c_sol
					mm_cont = c_cont
					mm_rmeta = c_rmeta
			if mm_rid != "":
				var origins := [
					{"cid": "PRU", "culture": "north_german", "culture_zh": "北德意志", "religion": "protestant", "label": "德意志拓荒移民潮"},
					{"cid": "GBR", "culture": "irish", "culture_zh": "爱尔兰", "religion": "catholic", "label": "爱尔兰跨洋迁徙潮"},
					{"cid": "CHI", "culture": "han", "culture_zh": "华南劳工", "religion": "mahayana", "label": "华工契约海外移民潮"},
					{"cid": "SAR", "culture": "north_italian", "culture_zh": "北意大利", "religion": "catholic", "label": "亚平宁工匠移民潮"},
					{"cid": "AUS", "culture": "south_german", "culture_zh": "奥匈各族", "religion": "catholic", "label": "中欧迁徙移民潮"},
					{"cid": "RUS", "culture": "russian", "culture_zh": "东欧移民", "religion": "orthodox", "label": "东欧垦殖移民潮"},
					{"cid": "FRA", "culture": "french", "culture_zh": "法兰西", "religion": "catholic", "label": "法兰西海外移民潮"},
					{"cid": "SPA", "culture": "spanish", "culture_zh": "伊比利亚", "religion": "catholic", "label": "伊比利亚拓殖潮"},
					{"cid": "SWE", "culture": "swedish", "culture_zh": "斯堪的纳维亚", "religion": "protestant", "label": "北欧拓荒移民潮"},
					{"cid": "TUR", "culture": "greek", "culture_zh": "黎凡特", "religion": "orthodox", "label": "地中海东岸移民潮"},
				]
				var min_sol_gap: float = 1.0 if mm_is_nw else 2.0
				var prims: Array[String] = NationalitiesEngine.primary_cultures(sim, sim.player)
				var valid_origins: Array = []
				for min_pop_req in [2.0, 1.5, 0.5]:
					for cand in origins:
						var ocid: String = str(cand.cid)
						if ocid == sim.player or not sim.countries.has(ocid):
							continue
						var o_c: Dictionary = sim.countries[ocid]
						if bool(o_c.get("extinct", false)):
							continue
						if float(o_c.get("population", 0.0)) < float(min_pop_req):
							continue
						if mm_sol < float(o_c.get("sol", 8.0)) + min_sol_gap:
							continue
						var acc_sc: int = 50 if prims.is_empty() else NationalitiesEngine.culture_acceptance_score(sim, str(cand.culture), sim.player, mm_rid)
						if acc_sc < 30:
							continue
						var cand_copy: Dictionary = cand.duplicate()
						cand_copy["acceptance"] = acc_sc
						valid_origins.append(cand_copy)
					if not valid_origins.is_empty():
						break
				if not valid_origins.is_empty():
					var pick: Dictionary = valid_origins[absi(int(sim.week / 20) + sim.player.length()) % valid_origins.size()]
					var nw_scale: float = clampf(float(sim.population) / 16.0, 0.85, 2.2) if mm_is_nw else 1.0
					var raw_flow: float = clampf((mm_score - 18.0) * (0.00028 * nw_scale), 0.0020, 0.0105) if mm_is_nw else clampf((mm_score - 16.0) * 0.00014, 0.0014, 0.0024)
					var origin_pop: float = maxf(0.1, float(sim.countries.get(str(pick.cid), {}).get("population", 1.0)))
					var drain_cap: float = maxf(0.0012, origin_pop * (0.00032 if mm_is_nw else 0.00028))
					var flow_m: float = minf(raw_flow, drain_cap)
					var dur_weeks: int = 20 if mm_is_nw else 12
					var target_nm: String = str(mm_rmeta.get("name", mm_rid))
					var origin_nm: String = sim.country_name(str(pick.cid))
					var wave_id: String = "mm_%d_%s" % [sim.week, mm_rid]
					active_waves.append({
						"id": wave_id,
						"target_region": mm_rid,
						"target_name": target_nm,
						"origin_cid": pick.cid,
						"origin_name": origin_nm,
						"culture": pick.culture,
						"culture_zh": pick.culture_zh,
						"religion": pick.religion,
						"label": pick.label,
						"remaining_weeks": dur_weeks,
						"total_weeks": dur_weeks,
						"started_week": sim.week,
						"attraction": roundf(mm_score * 10.0) / 10.0,
						"acceptance": int(pick.get("acceptance", 50)),
						"weekly_m": flow_m,
						"absorbed_k": 0.0,
					})
					if sim.week > 0:
						var wk_k: float = flow_m * 1000.0 * ext_f
						sim.pending_migration_notices.append({
							"id": wave_id,
							"target_region": mm_rid,
							"target_name": target_nm,
							"origin_cid": str(pick.cid),
							"origin_name": origin_nm,
							"culture": str(pick.culture),
							"culture_zh": str(pick.culture_zh),
							"label": str(pick.label),
							"weekly_k": wk_k,
							"weeks": dur_weeks,
							"week": sim.week,
						})
						sim.log_entry("大规模移民目标", "源自%s的大批%s民众因高生活水准涌入『%s』（约 +%.1f千/周 · 预计 %d 周）。" % [origin_nm, str(pick.culture_zh), target_nm, wk_k, dur_weeks])
		sim.mass_migrations = active_waves

	sim.region_migration = {}
	for rid_v in rids:
		var rid: String = str(rid_v)
		sim.region_migration[rid] = {
			"score": roundf(float(scores.get(rid, 0.0)) * 10.0) / 10.0,
			"net_k": roundf(float(net_delta_m.get(rid, 0.0)) * 1000.0 * 10.0) / 10.0,
			"policy": str(law_fac.label),
		}


static func init_world_ai_baselines(sim) -> void:
	if _ai_baseline_cache.is_empty():
		_build_ai_baseline_cache()
	for cid in sim.countries:
		if cid == sim.player or bool(sim.countries[cid].get("extinct", false)):
			continue
		var base: Dictionary = _ai_baseline_cache.get(cid, {})
		if base.is_empty():
			continue
		var c: Dictionary = sim.countries[cid]
		c["gdp"] = float(base.gdp_m)
		c["blds"] = float(base.blds)
		c["tech_tier"] = int(base.tech_tier)
		c["treasury"] = float(base.treasury)
		c["flags"] = int(base.flags)


static func _build_ai_baseline_cache() -> void:
	var meta := Data.get_world_meta()
	var c_dict: Dictionary = meta.get("countries", {})
	var reg_blds: Dictionary = {}
	var reg_coast: Dictionary = {}
	for r in meta.get("regions", []):
		var own: String = str(r.get("owner", ""))
		var sb: Dictionary = r.get("starting_buildings", {})
		var lvl_sum := 0
		for bid in sb:
			lvl_sum += int(sb[bid])
		reg_blds[own] = float(reg_blds.get(own, 0.0)) + float(lvl_sum)
		if bool(r.get("coastal", false)):
			reg_coast[own] = true

	var cids: Array = c_dict.keys()
	var n: int = cids.size()
	if n == 0:
		return
	var pop_m := PackedFloat64Array(); pop_m.resize(n)
	var blds := PackedFloat64Array(); blds.resize(n)
	var ttier := PackedFloat64Array(); ttier.resize(n)
	var trs := PackedFloat64Array(); trs.resize(n)
	var sol_arr := PackedFloat64Array(); sol_arr.resize(n)
	var lit_arr := PackedFloat64Array(); lit_arr.resize(n)
	var flg := PackedInt32Array(); flg.resize(n)

	for i in range(n):
		var cid: String = str(cids[i])
		var cm: Dictionary = c_dict[cid]
		var pm: float = maxf(0.01, float(cm.get("population", 0.1)))
		var is_rec: bool = bool(cm.get("recognized", false))
		var is_dec: bool = bool(cm.get("decentralized", false))
		var tier_v := 4 if not is_rec else (1 if cid in ["GBR", "FRA", "PRU", "USA", "BEL", "NET", "AUS", "SWE", "SWI"] else 2)
		if is_dec:
			tier_v = 5
		var b_cnt: float = float(reg_blds.get(cid, 0.0))
		if b_cnt <= 0.0 and not is_dec:
			b_cnt = maxf(1.0, pm * (3.5 if is_rec else 1.1))
		pop_m[i] = pm
		blds[i] = b_cnt
		ttier[i] = float(tier_v)
		trs[i] = clampf(pm * 4200.0 + b_cnt * 600.0, 25000.0, 380000.0)
		sol_arr[i] = clampf(float(cm.get("sol", 8.0)), 3.0, 22.0)
		var lv: float = float(cm.get("literacy", 0.2))
		lit_arr[i] = lv * 0.01 if lv > 1.0 else lv
		flg[i] = (1 if is_rec else 0) | (2 if is_dec else 0) | (4 if reg_coast.get(cid, false) else 0)

	var params := {
		"n": n, "pop_m": pop_m, "blds": blds, "tech_tier": ttier,
		"treasury": trs, "sol": sol_arr, "lit": lit_arr, "flags": flg,
	}
	var kernel := get_native_kernel()
	var res: Dictionary = kernel.call(&"step_ai_countries", params) if kernel != null else _step_ai_gd_fallback(params)
	var gdp_out: PackedFloat64Array = res.get("gdp_m", PackedFloat64Array())
	var trs_out: PackedFloat64Array = res.get("treasury", trs)
	var pres_out: PackedFloat64Array = res.get("prestige", PackedFloat64Array())

	for i in range(n):
		var cid: String = str(cids[i])
		var raw_gdp: float = float(gdp_out[i]) if i < gdp_out.size() else 10.0
		var rec_b: bool = (int(flg[i]) & 1) != 0
		var dec_b: bool = (int(flg[i]) & 2) != 0
		_ai_baseline_cache[cid] = {
			"gdp_m": _calibrate_ai_gdp(raw_gdp, rec_b, dec_b),
			"blds": float(blds[i]),
			"tech_tier": int(ttier[i]),
			"treasury": float(trs_out[i]) if i < trs_out.size() else 50000.0,
			"flags": int(flg[i]),
			"prestige": float(pres_out[i]) if i < pres_out.size() else 10.0,
		}


static func _ai_growth_profile(cid: String, is_rec: bool, is_dec: bool, _tt: int, week: int) -> Dictionary:
	if is_dec:
		var y_dec: float = float(week) / 52.0
		return {
			"pop_wk": 0.000048,
			"bld_wk": 0.00003,
			"prod_mult": clampf(pow(1.0006, y_dec), 1.0, 3.5),
		}
	var years: float = float(week) / 52.0
	if cid == "USA":
		return {
			"pop_wk": 0.00046,
			"bld_wk": 0.00034,
			"prod_mult": clampf(pow(1.0085, years), 1.0, 4.5),
		}
	if cid == "JAP":
		var j_pop: float = 0.00007 if week < 1664 else 0.00018
		var j_bld: float = 0.00005 if week < 1664 else 0.00036
		var j_pm: float = pow(1.0011, minf(years, 32.0)) * pow(1.0085, maxf(0.0, years - 32.0))
		return {
			"pop_wk": j_pop,
			"bld_wk": j_bld,
			"prod_mult": clampf(j_pm, 1.0, 4.5),
		}
	if cid == "CHI":
		return {
			"pop_wk": 0.000055,
			"bld_wk": 0.00004,
			"prod_mult": clampf(pow(1.0010, years), 1.0, 3.5),
		}
	if cid == "GBR":
		return {
			"pop_wk": 0.000155,
			"bld_wk": 0.00020,
			"prod_mult": clampf(pow(1.0052, years), 1.0, 4.5),
		}
	if cid == "FRA":
		return {
			"pop_wk": 0.000055,
			"bld_wk": 0.00016,
			"prod_mult": clampf(pow(1.0044, years), 1.0, 4.5),
		}
	if cid == "AUS":
		return {
			"pop_wk": 0.00014,
			"bld_wk": 0.00015,
			"prod_mult": clampf(pow(1.0040, years), 1.0, 4.5),
		}
	if cid in ["PRU", "SAX", "BAV", "HAN", "WUR", "BAD", "HES", "HAM", "BRE", "LUB", "BEL", "SWI"]:
		return {
			"pop_wk": 0.00019,
			"bld_wk": 0.00024,
			"prod_mult": clampf(pow(1.0072, years), 1.0, 4.5),
		}
	if cid in ["NET", "SWE", "DEN", "NOR", "FIN"]:
		return {
			"pop_wk": 0.00015,
			"bld_wk": 0.00018,
			"prod_mult": clampf(pow(1.0050, years), 1.0, 4.5),
		}
	if cid in ["RUS", "POL"]:
		return {
			"pop_wk": 0.00022,
			"bld_wk": 0.00013,
			"prod_mult": clampf(pow(1.0042, years), 1.0, 4.5),
		}
	if cid in ["ONT", "QUE", "NSW", "SAF", "NBS", "NVS", "ARG", "CHL", "URU", "TEX", "HBC", "CAN", "AST"]:
		return {
			"pop_wk": 0.00034,
			"bld_wk": 0.00028,
			"prod_mult": clampf(pow(1.0065, years), 1.0, 4.5),
		}
	if cid in ["BRZ", "MEX", "CLM", "VNZ", "PEU", "NPU", "SPU", "BOL", "ECU", "UCA", "PRG", "CUB"]:
		return {
			"pop_wk": 0.00024,
			"bld_wk": 0.00014,
			"prod_mult": clampf(pow(1.0034, years), 1.0, 4.5),
		}
	if cid in ["SAR", "SIC", "SPA", "POR", "PAP", "TUS", "GRE"]:
		return {
			"pop_wk": 0.00012,
			"bld_wk": 0.00012,
			"prod_mult": clampf(pow(1.0036, years), 1.0, 4.5),
		}
	if cid == "BIC":
		return {
			"pop_wk": 0.00010,
			"bld_wk": 0.00006,
			"prod_mult": clampf(pow(1.0016, years), 1.0, 4.0),
		}
	if cid in ["TUR", "EGY", "PER", "DEI"]:
		return {
			"pop_wk": 0.00010,
			"bld_wk": 0.00008,
			"prod_mult": clampf(pow(1.0020, years), 1.0, 4.0),
		}
	var pop_d: float = 0.00014 if is_rec else 0.00009
	var bld_d: float = 0.00012 if is_rec else 0.00006
	var tc: float = 0.0035 if is_rec else 0.0014
	return {
		"pop_wk": pop_d,
		"bld_wk": bld_d,
		"prod_mult": clampf(pow(1.0 + tc, years), 1.0, 4.5),
	}


static func _ai_border_neighbors(sim) -> Dictionary:
	var adj: Dictionary = {}
	if not (sim.owners is Dictionary) or not (sim.regions_meta is Dictionary):
		return adj
	for rid in sim.owners:
		var ow: String = str(sim.owners[rid])
		if ow == "":
			continue
		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		for nb in rmeta.get("neighbors", []):
			var no: String = str(sim.owners.get(str(nb), ""))
			if no == "" or no == ow:
				continue
			if not adj.has(ow):
				adj[ow] = {}
			adj[ow][no] = true
	return adj


static func _ai_relation_score(sim, a: String, b: String) -> int:
	if a == sim.player:
		return int(sim.relations.get(b, 0))
	if b == sim.player:
		return int(sim.relations.get(a, 0))
	var d_a: Dictionary = sim.ai_ledgers.get(a, {}).get("diplo", {})
	var rel_map: Dictionary = d_a.get("rel", {}) if d_a is Dictionary else {}
	if rel_map.has(b):
		return clampi(int(rel_map[b]), -100, 100)
	var d_b: Dictionary = sim.ai_ledgers.get(b, {}).get("diplo", {})
	var rev_map: Dictionary = d_b.get("rel", {}) if d_b is Dictionary else {}
	if rev_map.has(a):
		return clampi(int(rev_map[a]), -100, 100)
	var fwd: Dictionary = Data.RELATION_SEEDS.get(a, {})
	if fwd.has(b):
		return clampi(int(fwd[b]), -100, 100)
	var rev: Dictionary = Data.RELATION_SEEDS.get(b, {})
	if rev.has(a):
		return clampi(int(rev[a]), -100, 100)
	return 0


static func _ai_rivals_set(sim, cid: String) -> Dictionary:
	var out: Dictionary = {}
	if cid == sim.player:
		for r_v in sim.rivals:
			out[str(r_v)] = true
		return out
	for r_v in Array(Data.INITIAL_DIPLOMACY.get(cid, {}).get("rivals", [])):
		out[str(r_v)] = true
	var d_v: Dictionary = sim.ai_ledgers.get(cid, {}).get("diplo", {})
	if d_v is Dictionary:
		for r_v in Array(d_v.get("rivals", [])):
			out[str(r_v)] = true
	if cid in sim.rivals:
		out[str(sim.player)] = true
	for other_v in sim.countries:
		var other: String = str(other_v)
		if other == cid or other == sim.player or bool(sim.countries[other].get("extinct", false)):
			continue
		if cid in Array(Data.INITIAL_DIPLOMACY.get(other, {}).get("rivals", [])):
			out[other] = true
			continue
		var od_v: Dictionary = sim.ai_ledgers.get(other, {}).get("diplo", {})
		if od_v is Dictionary and cid in Array(od_v.get("rivals", [])):
			out[other] = true
	return out


static func _country_forces(sim, cid: String) -> Vector2i:
	if cid == sim.player:
		return Vector2i(int(sim.army), int(sim.navy))
	var cm: Dictionary = sim.countries.get(cid, {})
	return Vector2i(int(cm.get("army", 5)), int(cm.get("navy", 0)))


static func _step_ai_military(sim, cids: Array) -> void:
	var border_map: Dictionary = _ai_border_neighbors(sim)
	var player_tag: String = str(sim.player)
	var player_play_target: String = str(sim.conflict.state.get("target", "")) if not sim.conflict.state.is_empty() else ""
	var player_in_war: bool = player_play_target != "" and str(sim.conflict.state.get("phase", "")) == "war"

	for cid_v in cids:
		var cid: String = str(cid_v)
		var c: Dictionary = sim.countries[cid]
		if not bool(c.get("recognized", false)):
			continue

		var g_v: float = maxf(float(c.get("gdp", 10.0)), 0.1)
		var p_v: float = maxf(float(c.get("population", 1.0)), 0.05)
		var trs_v: float = float(c.get("treasury", 0.0))
		var sol_v: float = float(c.get("sol", 8.5))
		var al_m: Dictionary = sim.ai_ledgers.get(cid, {})
		var d_m: Dictionary = al_m.get("diplo", {}) if (al_m is Dictionary and al_m.get("diplo") is Dictionary) else {}
		var debt_v: float = float(al_m.get("debt", 0.0)) if al_m is Dictionary else 0.0
		var debt_ratio: float = debt_v / maxf(g_v * 1e6, 1e5)

		var play_d: Dictionary = d_m.get("play", {}) if d_m.get("play") is Dictionary else {}
		var in_war: bool = (player_in_war and player_play_target == cid) or (not play_d.is_empty() and str(play_d.get("phase", "")) == "war")
		var in_crisis: bool = (not play_d.is_empty()) or (player_play_target == cid)

		var econ_bad: bool = (trs_v < 0.0) or (debt_ratio > 0.45) or (sol_v < 5.5)
		var econ_ok: bool = (not econ_bad) and (debt_ratio <= 0.35) and (sol_v >= 6.0)
		var econ_mult := 1.0
		if econ_bad:
			econ_mult = clampf(0.72 - maxf(0.0, debt_ratio - 0.45) * 0.45 - (0.12 if trs_v < 0.0 else 0.0) - (0.12 if sol_v < 5.5 else 0.0), 0.35, 0.72)
		elif trs_v > g_v * 4000.0 and debt_ratio < 0.15:
			econ_mult = 1.08

		var pop_cap_a: float = maxf(2.0, p_v * 3.5)
		var gdp_cap_a: float = maxf(2.0, sqrt(maxf(g_v, 0.5)) * 5.2 + p_v * 0.55)
		var afford_a: int = clampi(int(round(minf(pop_cap_a, gdp_cap_a) * econ_mult)), 2, 240)

		var is_coastal: bool = (int(c.get("flags", 0)) & 4) != 0 or int(c.get("navy", 0)) > 0
		var nav_mult: float = 1.45 if (cid in ["GBR", "FRA", "USA", "JAP"]) else 0.90
		var afford_n: int = clampi(int(round(minf(maxf(1.0, p_v * 2.5), sqrt(maxf(g_v, 1.0)) * 3.6 * nav_mult) * econ_mult)), 2, 180) if (is_coastal and g_v > 12.0) else (2 if is_coastal else 0)

		var rivals_map: Dictionary = _ai_rivals_set(sim, cid)
		var nbs_map: Dictionary = border_map.get(cid, {})
		var prev_obs: Dictionary = d_m.get("arms_obs", {}) if d_m.has("arms_obs") else (c.get("_arms_obs", {}) if c.get("_arms_obs") is Dictionary else {})
		var new_obs: Dictionary = {}

		var candidates: Dictionary = {}
		for k in rivals_map:
			candidates[k] = true
		for k in nbs_map:
			candidates[k] = true
		if player_play_target == cid:
			candidates[player_tag] = true
		var play_tgt_s: String = str(play_d.get("target", ""))
		if play_tgt_s != "":
			candidates[play_tgt_s] = true

		var has_threat := false
		var max_threat_a := 0.0
		var max_rise_a := 0
		var has_naval_threat := false
		var max_threat_n := 0.0
		var max_rise_n := 0

		for tid_v in candidates:
			var tid: String = str(tid_v)
			if tid == "" or tid == cid or not sim.countries.has(tid):
				continue
			if tid != player_tag and bool(sim.countries[tid].get("extinct", false)):
				continue
			var is_rival: bool = rivals_map.has(tid)
			var is_play_foe: bool = (tid == play_tgt_s) or (player_play_target == cid and tid == player_tag)
			var rel_v: int = _ai_relation_score(sim, cid, tid)
			var is_hostile_nb: bool = nbs_map.has(tid) and rel_v <= -20
			if not (is_rival or is_hostile_nb or is_play_foe):
				continue

			var tf: Vector2i = _country_forces(sim, tid)
			var has_prev: bool = prev_obs.has(tid)
			var obs: Dictionary = prev_obs.get(tid, {}) if has_prev else {}
			var prev_ta: int = int(obs.get("a", tf.x))
			var prev_tn: int = int(obs.get("n", tf.y))
			var rise_a: int = maxi(0, tf.x - prev_ta) if has_prev else 0
			var rise_n: int = maxi(0, tf.y - prev_tn) if has_prev else 0
			new_obs[tid] = {"a": tf.x, "n": tf.y}

			var weight: float = 1.0 if (is_rival or is_play_foe) else clampf(0.65 + float(-rel_v - 20) / 220.0, 0.65, 0.95)
			has_threat = true
			max_threat_a = maxf(max_threat_a, float(tf.x) * weight)
			max_rise_a = maxi(max_rise_a, rise_a)
			var t_coastal: bool = (tid == player_tag and int(sim.navy) > 0) or ((int(sim.countries[tid].get("flags", 0)) & 4) != 0) or int(sim.countries[tid].get("navy", 0)) > 0
			if t_coastal:
				has_naval_threat = true
				max_threat_n = maxf(max_threat_n, float(tf.y) * weight)
				max_rise_n = maxi(max_rise_n, rise_n)

		if not d_m.is_empty():
			d_m["arms_obs"] = new_obs
		else:
			c["_arms_obs"] = new_obs

		# Army: arms-race expansion / unaffordable abandonment / bad-economy downsizing
		var cur_a: int = int(c.get("army", 5))
		if econ_bad and not in_war:
			if cur_a > afford_a:
				var cut_a: int = clampi(int(ceil(float(cur_a - afford_a) * 0.25)), 1, 8)
				c["army"] = maxi(2, cur_a - cut_a)
				c["treasury"] = trs_v + float(cur_a - int(c["army"])) * 1200.0
		elif econ_ok and has_threat and cur_a < 240:
			var pressure_a: bool = (max_rise_a > 0) or (max_threat_a > float(cur_a) * 1.05) or in_crisis
			var abandon_a: bool = (max_threat_a > float(afford_a) * 1.85) and (cur_a >= int(round(float(afford_a) * 0.75))) and not in_war
			if pressure_a and not abandon_a:
				var desired_a: int = mini(afford_a, int(round(maxf(max_threat_a, float(cur_a + max_rise_a)))))
				if desired_a > cur_a:
					var a_step: int = clampi(maxi(max_rise_a, int(ceil(float(desired_a - cur_a) * (0.25 if (max_rise_a > 0 or in_crisis) else 0.16)))), 1, 8)
					var next_a: int = mini(desired_a, cur_a + a_step)
					c["army"] = next_a
					c["treasury"] = maxf(0.0, float(c.get("treasury", 0.0)) - float(next_a - cur_a) * 900.0)
		elif not has_threat and not in_war and cur_a > maxi(5, int(round(float(afford_a) * 1.25))):
			var trim_a: int = clampi(int(ceil(float(cur_a - afford_a) * 0.12)), 1, 3)
			c["army"] = maxi(afford_a, cur_a - trim_a)

		# Navy: arms-race expansion / unaffordable abandonment / bad-economy downsizing
		if is_coastal:
			var cur_n: int = int(c.get("navy", 2))
			if econ_bad and not in_war:
				if cur_n > afford_n:
					var cut_n: int = clampi(int(ceil(float(cur_n - afford_n) * 0.25)), 1, 6)
					c["navy"] = maxi(1, cur_n - cut_n)
			elif econ_ok and g_v > 12.0 and has_naval_threat and cur_n < 180:
				var pressure_n: bool = (max_rise_n > 0) or (max_threat_n > float(cur_n) * 1.05) or in_crisis
				var abandon_n: bool = (max_threat_n > float(afford_n) * 1.85) and (cur_n >= int(round(float(afford_n) * 0.75))) and not in_war
				if pressure_n and not abandon_n:
					var desired_n: int = mini(afford_n, int(round(maxf(max_threat_n, float(cur_n + max_rise_n)))))
					if desired_n > cur_n:
						var n_step: int = clampi(maxi(max_rise_n, int(ceil(float(desired_n - cur_n) * 0.22))), 1, 6)
						c["navy"] = mini(desired_n, cur_n + n_step)
			elif not has_naval_threat and not in_war and cur_n > maxi(2, int(round(float(afford_n) * 1.25))):
				var trim_n: int = clampi(int(ceil(float(cur_n - afford_n) * 0.12)), 1, 2)
				c["navy"] = maxi(afford_n, cur_n - trim_n)


static var _ai_base_rate_cache: Dictionary = {}


static func step_world_ai(sim) -> void:
	var cids: Array = []
	for cid in sim.countries:
		if cid == sim.player or bool(sim.countries[cid].get("extinct", false)):
			continue
		cids.append(cid)
	var n: int = cids.size()
	if n == 0:
		return

	var pop_m := PackedFloat64Array(); pop_m.resize(n)
	var blds := PackedFloat64Array(); blds.resize(n)
	var ttier := PackedFloat64Array(); ttier.resize(n)
	var trs := PackedFloat64Array(); trs.resize(n)
	var sol_arr := PackedFloat64Array(); sol_arr.resize(n)
	var lit_arr := PackedFloat64Array(); lit_arr.resize(n)
	var flg := PackedInt32Array(); flg.resize(n)
	var pg_arr := PackedFloat64Array(); pg_arr.resize(n)
	var pmul_arr := PackedFloat64Array(); pmul_arr.resize(n)

	var wk_i: int = int(sim.week)
	var years: float = float(wk_i) / 52.0
	var war_cids: Dictionary = {}
	if sim.conflict != null and not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war":
		war_cids[str(sim.conflict.state.get("target", ""))] = true
	if sim.ai_ledgers is Dictionary:
		for aid_w in sim.ai_ledgers:
			var led_w = sim.ai_ledgers[aid_w]
			if led_w is Dictionary:
				var pw: Dictionary = (led_w as Dictionary).get("diplo", {}).get("play", {})
				if not pw.is_empty() and str(pw.get("phase", "")) == "war":
					war_cids[str(aid_w)] = true
					war_cids[str(pw.get("target", ""))] = true
	for i in range(n):
		var cid_s: String = str(cids[i])
		var c: Dictionary = sim.countries[cid_s]
		var pm: float = maxf(0.01, float(c.get("population", 0.1)))
		var is_rec: bool = bool(c.get("recognized", false))
		var is_dec: bool = bool(c.get("decentralized", false))
		var tt: int = int(c.get("tech_tier", 5 if is_dec else (2 if is_rec else 4)))
		var pop_wk: float
		var bld_wk: float
		var prod_mult: float
		if cid_s == "JAP" and not is_dec:
			pop_wk = 0.00007 if wk_i < 1664 else 0.00018
			bld_wk = 0.00005 if wk_i < 1664 else 0.00036
			prod_mult = clampf(pow(1.0011, minf(years, 32.0)) * pow(1.0085, maxf(0.0, years - 32.0)), 1.0, 4.5)
		else:
			var rkey: String = "%s|%d|%d" % [cid_s, 1 if is_rec else 0, 1 if is_dec else 0]
			var br: Array = _ai_base_rate_cache.get(rkey, [])
			if br.is_empty():
				var prof0: Dictionary = _ai_growth_profile(cid_s, is_rec, is_dec, tt, 52)
				br = [float(prof0.pop_wk), float(prof0.bld_wk), float(prof0.prod_mult)]
				_ai_base_rate_cache[rkey] = br
			pop_wk = float(br[0])
			bld_wk = float(br[1])
			prod_mult = clampf(pow(float(br[2]), years), 1.0, 4.5)
		var cur_b: float = maxf(0.5 if is_dec else 1.0, float(c.get("blds", pm * (0.6 if is_dec else 2.0))))
		var cur_trs: float = float(c.get("treasury", 50000.0))
		var lv: float = float(c.get("literacy", 0.06 if is_dec else 0.2))
		var cur_lit: float = lv * 0.01 if lv > 1.0 else lv
		var at_war: bool = war_cids.has(cid_s)
		# Active AI Treasury-to-Capital Reinvestment WITH realistic industrial capital depreciation:
		# AI aggressively invests all surplus treasury above a lean buffer (no cash hoarding!),
		# while real factory/railway wear (~1.8%-2.5%/yr) absorbs replacement capex so net GDP follows 19th-c. history.
		var gdp_m_cur: float = maxf(0.05, float(c.get("gdp", pm * (0.45 if is_dec else 1.1))))
		var gdp_ann: float = gdp_m_cur * 1000000.0
		var wk_gdp: float = gdp_ann / 52.0
		if not is_dec:
			var is_ind_tier: bool = is_rec and tt <= 2
			var is_trad: bool = "traditionalism" in Array(c.get("laws", []))
			var dep_wk: float = (0.00023 if tt == 1 else 0.00019) if (is_ind_tier and not is_trad) else (0.00015 if is_rec else 0.00008)
			if at_war:
				# Wartime mobilization absorbs fiscal headroom & slows civilian replacement investment
				cur_trs -= wk_gdp * 0.028
				cur_b = maxf(1.0, cur_b * (1.0 - dep_wk * 0.65))
			else:
				var reserve_floor: float
				var deploy_rate: float
				var unit_cost: float
				var max_wk_capex: float
				if is_ind_tier and not is_trad:
					reserve_floor = maxf(50000.0, gdp_ann * (0.008 if tt == 1 else 0.011))
					deploy_rate = 0.22 if tt == 1 else 0.18
					unit_cost = 19500.0 if tt == 1 else 24000.0
					max_wk_capex = wk_gdp * (0.105 if tt == 1 else 0.088)
				elif is_rec:
					reserve_floor = maxf(60000.0, gdp_ann * 0.015)
					deploy_rate = 0.15
					unit_cost = 28000.0
					max_wk_capex = wk_gdp * 0.072
				else:
					reserve_floor = maxf(90000.0, gdp_ann * 0.025)
					deploy_rate = 0.08 if not is_trad else 0.055
					unit_cost = 48000.0 if not is_trad else 60000.0
					max_wk_capex = wk_gdp * (0.040 if not is_trad else 0.024)
				# Realistic capital depreciation & modest private artisanal reinvestment (no double-counted free growth!)
				cur_b = maxf(1.0, cur_b * (1.0 + bld_wk * 0.50 - dep_wk))
				var deployable: float = cur_trs - reserve_floor
				if deployable > 8000.0:
					var capex: float = clampf(deployable * deploy_rate, 0.0, max_wk_capex)
					if capex > 1000.0:
						cur_trs -= capex
						cur_b += capex / unit_cost
						cur_lit = minf(0.98, cur_lit + clampf((capex / maxf(wk_gdp, 1000.0)) * 0.00038, 0.0, 0.00012))
			# Mild capital deepening productivity bonus (kept within realistic historical TFP bounds)
			var cap_intensity: float = cur_b / maxf(pm, 0.05)
			var cap_tfp: float = clampf(1.0 + maxf(0.0, log(1.0 + cap_intensity / 12.0) - 0.80) * 0.08, 0.99, 1.09)
			prod_mult = clampf(prod_mult * cap_tfp, 1.0, 4.8)
		else:
			cur_b = cur_b * (1.0 + bld_wk) + 0.001
		c["blds"] = clampf(cur_b if is_finite(cur_b) else 1.0, 0.5, 1e7)
		pop_m[i] = pm
		blds[i] = float(c["blds"])
		ttier[i] = float(tt)
		trs[i] = cur_trs
		sol_arr[i] = float(c.get("sol", 4.5 if is_dec else 8.5))
		lit_arr[i] = cur_lit
		var coast_bit: int = int(c.get("flags", 0)) & 4
		flg[i] = (1 if is_rec else 0) | (2 if is_dec else 0) | coast_bit
		pg_arr[i] = pop_wk
		pmul_arr[i] = prod_mult

	var params := {
		"n": n, "pop_m": pop_m, "blds": blds, "tech_tier": ttier,
		"treasury": trs, "sol": sol_arr, "lit": lit_arr, "flags": flg,
		"pop_growth_wk": pg_arr, "prod_mult": pmul_arr,
	}
	var kernel := get_native_kernel()
	var res: Dictionary = kernel.call(&"step_ai_countries", params) if kernel != null else _step_ai_gd_fallback(params)
	var pop_o: PackedFloat64Array = res.get("pop_m", pop_m)
	var trs_o: PackedFloat64Array = res.get("treasury", trs)
	var sol_o: PackedFloat64Array = res.get("sol", sol_arr)
	var lit_o: PackedFloat64Array = res.get("lit", lit_arr)
	var gdp_o: PackedFloat64Array = res.get("gdp_m", PackedFloat64Array())

	for i in range(n):
		var c: Dictionary = sim.countries[cids[i]]
		var p_next: float = float(pop_o[i])
		var t_next: float = float(trs_o[i])
		var s_next: float = float(sol_o[i])
		var l_next: float = float(lit_o[i])
		c["population"] = clampf(p_next if is_finite(p_next) else float(c.get("population", 0.1)), 0.001, 5000.0)
		c["treasury"] = clampf(t_next if is_finite(t_next) else float(c.get("treasury", 0.0)), -1e11, 1e11)
		c["sol"] = clampf(s_next if is_finite(s_next) else float(c.get("sol", 8.0)), 1.0, 60.0)
		c["literacy"] = clampf(l_next if is_finite(l_next) else float(c.get("literacy", 0.2)), 0.0, 1.0)
		if i < gdp_o.size():
			var rec_step: bool = (int(flg[i]) & 1) != 0
			var dec_step: bool = bool(c.get("decentralized", false))
			var g_cal: float = _calibrate_ai_gdp(float(gdp_o[i]), rec_step, dec_step)
			c["gdp"] = clampf(g_cal if is_finite(g_cal) else float(c.get("gdp", 0.5)), 0.01, 1e7)
	if (sim.week + 1) % 104 == 0:
		_step_ai_military(sim, cids)


static func _step_pops_gd_fallback(params: Dictionary) -> Dictionary:
	var n_reg: int = int(params.get("n_regions", 0))
	var pop_m: PackedFloat64Array = params.pop_m
	var arable: PackedFloat64Array = params.arable
	var slave_sh: PackedFloat64Array = params.slave_share
	var reg_lit: PackedFloat64Array = params.reg_lit
	var reg_sol: PackedFloat64Array = params.reg_sol
	var reg_rad: PackedFloat64Array = params.reg_rad
	var reg_loy: PackedFloat64Array = params.reg_loy
	var reg_va: PackedFloat64Array = params.reg_va
	var job_slots: PackedFloat64Array = params.job_slots
	var strata_curr: PackedFloat64Array = params.strata_curr
	var ig_vote_mult: PackedFloat64Array = params.ig_vote_mult
	var inc_arr: PackedInt32Array = params.incorporated

	var tax_rate: float = float(params.tax_rate)
	var div_tax_rate: float = float(params.get("div_tax_rate", tax_rate * 0.72))
	var basket_cost: float = clampf(float(params.basket_cost), 0.55, 2.20)
	var edu_access: float = float(params.edu_access)
	var health_access: float = float(params.health_access)
	var welfare_mult: float = float(params.welfare_mult)
	var tech_pb: float = float(params.tech_prod_bonus)
	var wage_mult: float = float(params.wage_mult)
	var pol_sup: float = float(params.police_suppress)
	var leg_norm: float = clampf(float(params.legitimacy) / 100.0, 0.0, 1.0)
	var serfdom: bool = int(params.serfdom) != 0
	var abolition: bool = int(params.abolition) != 0
	var init_only: bool = int(params.init_only) != 0
	var sub_self_ratio: float = clampf(float(params.get("sub_self_ratio", 0.72)), 0.25, 0.85)
	var part_rate: float = clampf(float(params.get("labor_participation", 0.48)), 0.30, 0.75)
	var n_goods: int = int(params.get("n_goods", 0))
	var needs_mat: PackedFloat64Array = params.get("needs_mat", PackedFloat64Array())
	var goods_eff: PackedFloat64Array = params.get("goods_eff_prices", PackedFloat64Array())
	var goods_base: PackedFloat64Array = params.get("goods_base", PackedFloat64Array())
	var reg_profit: PackedFloat64Array = params.get("reg_profit", PackedFloat64Array())
	var reg_wage: PackedFloat64Array = params.get("reg_wage_mult", PackedFloat64Array())
	var reg_acc_qual: PackedFloat64Array = params.get("reg_acc_qual", PackedFloat64Array())
	var reg_acc_pol: PackedFloat64Array = params.get("reg_acc_pol", PackedFloat64Array())
	var reg_acc_rad: PackedFloat64Array = params.get("reg_acc_rad", PackedFloat64Array())
	var reg_relief: PackedFloat64Array = params.get("reg_relief_points", PackedFloat64Array())
	var reg_hh: PackedFloat64Array = params.get("reg_hh_tax_cut", PackedFloat64Array())
	var reg_edu: PackedFloat64Array = params.get("reg_edu_bonus", PackedFloat64Array())
	var has_needs: bool = (n_goods > 0 and needs_mat.size() >= 35 * n_goods and goods_eff.size() >= n_goods and goods_base.size() >= n_goods)
	# 政府/军饷工资单：两遍结算——先按全国实数汇总官僚/职员/士兵劳动者，再按实数摊薪，
	# 实付 == 工资单（无代理分母、无 clamp），与 gross_wealth/inc_wk 同口径。
	var gov_wage_bill: float = float(params.get("gov_wage_bill", 0.0))
	var mil_wage_bill: float = float(params.get("military_wage_bill", 0.0))

	var band_live := PackedFloat64Array(); band_live.resize(35); band_live.fill(1.0)
	var band_base := PackedFloat64Array(); band_base.resize(35); band_base.fill(1.0)
	if has_needs:
		for b_i in range(35):
			var row_o := b_i * n_goods
			var cl := 0.0; var cb := 0.0
			for g_i in range(n_goods):
				var w_i := float(needs_mat[row_o + g_i])
				if w_i > 0.0:
					cl += w_i * float(goods_eff[g_i])
					cb += w_i * maxf(1.0, float(goods_base[g_i]))
			band_live[b_i] = maxf(1.0, cl)
			band_base[b_i] = maxf(1.0, cb)

	var pop_next := PackedFloat64Array(); pop_next.resize(n_reg)
	var strata_next := PackedFloat64Array(); strata_next.resize(n_reg * NUM_PROFS)
	var lit_next := PackedFloat64Array(); lit_next.resize(n_reg)
	var sol_next := PackedFloat64Array(); sol_next.resize(n_reg)
	var rad_next := PackedFloat64Array(); rad_next.resize(n_reg)
	var loy_next := PackedFloat64Array(); loy_next.resize(n_reg)
	var qual_next := PackedFloat64Array(); qual_next.resize(n_reg)
	var sub_va_next := PackedFloat64Array(); sub_va_next.resize(n_reg)
	var civ_va_next := PackedFloat64Array(); civ_va_next.resize(n_reg)
	var prof_tot := PackedFloat64Array(); prof_tot.resize(NUM_PROFS); prof_tot.fill(0.0)
	var ig_power := PackedFloat64Array(); ig_power.resize(NUM_IGS); ig_power.fill(0.0)
	var pop_demands := PackedFloat64Array(); pop_demands.resize(maxi(1, n_goods)); pop_demands.fill(0.0)
	var strata_econ := PackedFloat64Array(); strata_econ.resize(12); strata_econ.fill(0.0)
	var wage_income := PackedFloat64Array(); wage_income.resize(NUM_PROFS); wage_income.fill(0.0)

	var total_pop_m := 0.0; var sum_wf := 0.0; var sum_dep := 0.0
	var sum_sol_w := 0.0; var sum_lit_w := 0.0; var sum_rad := 0.0; var sum_loy := 0.0
	var sum_births := 0.0; var sum_deaths := 0.0; var sum_promo := 0.0; var sum_lit_delta := 0.0
	var tier_sol_w := [0.0, 0.0, 0.0]; var tier_pop := [0.0, 0.0, 0.0]
	const FILL_ORDER := [3, 1, 6, 0, 2, 10, 4, 12, 9, 5, 14, 7, 8]
	var move_rate: float = 1.0 if init_only else (0.045 if serfdom else 0.11)

	# ── 第一遍：岗位=劳动者位置。劳力池=pm×参与率，按岗位分配劳动者，
	#    再按 dep_ratio 反推含家属的职业人口；汇总全国官僚/职员/士兵实数。 ──
	var ctx_pm := PackedFloat64Array(); ctx_pm.resize(n_reg)
	var ctx_arab := PackedFloat64Array(); ctx_arab.resize(n_reg)
	var ctx_sol := PackedFloat64Array(); ctx_sol.resize(n_reg)
	var ctx_lit := PackedFloat64Array(); ctx_lit.resize(n_reg)
	var ctx_rad := PackedFloat64Array(); ctx_rad.resize(n_reg)
	var ctx_loy := PackedFloat64Array(); ctx_loy.resize(n_reg)
	var ctx_inc := PackedInt32Array(); ctx_inc.resize(n_reg)
	var ctx_edu := PackedFloat64Array(); ctx_edu.resize(n_reg)
	var ctx_pcapva := PackedFloat64Array(); ctx_pcapva.resize(n_reg)
	var ctx_pmult := PackedFloat64Array(); ctx_pmult.resize(n_reg)
	var ctx_wm := PackedFloat64Array(); ctx_wm.resize(n_reg)
	var ctx_peascap := PackedFloat64Array(); ctx_peascap.resize(n_reg)
	var ctx_pol := PackedFloat64Array(); ctx_pol.resize(n_reg)
	var ctx_radm := PackedFloat64Array(); ctx_radm.resize(n_reg)
	var nat_w25 := 0.0
	var nat_w14 := 0.0

	for r in range(n_reg):
		var pm: float = maxf(0.01, pop_m[r])
		var arab: float = maxf(4.0, arable[r])
		var cur_lit: float = clampf(reg_lit[r], 0.02, 0.99)
		var cur_sol: float = clampf(reg_sol[r], 1.0, 28.0)
		var slv_t: float = 0.0 if abolition else clampf(slave_sh[r], 0.0, 0.65)
		var r_va: float = maxf(0.0, reg_va[r])
		var is_inc: bool = inc_arr[r] != 0
		var local_edu: float = clampf(edu_access + (float(reg_edu[r]) if r < reg_edu.size() else 0.0), 0.06, 0.98)
		var acc_qual: float = clampf(float(reg_acc_qual[r]), 0.35, 1.10) if r < reg_acc_qual.size() else 1.0
		var acc_pol: float = clampf(float(reg_acc_pol[r]), 0.08, 1.05) if r < reg_acc_pol.size() else 1.0
		var acc_rad: float = clampf(float(reg_acc_rad[r]), 0.75, 2.00) if r < reg_acc_rad.size() else 1.0

		var qual_idx: float = clampf((0.15 + cur_lit * 0.55 + local_edu * 0.25 + (0.08 if is_inc else -0.10)) * acc_qual, 0.08, 1.0)
		qual_next[r] = qual_idx
		var tgt: Array[float] = []; tgt.resize(NUM_PROFS); tgt.fill(0.0)
		tgt[13] = pm * slv_t
		var free_pool: float = maxf(0.002, pm - tgt[13])
		var labor_pool: float = free_pool * part_rate
		var assigned_w := 0.0
		var base_off := r * NUM_PROFS
		for p in FILL_ORDER:
			var req: float = maxf(0.0, job_slots[base_off + p])
			var gate: float = PROF_SPECS[p][4]
			var fill_m: float = 1.0 if gate <= 0.01 else clampf(qual_idx / gate, 0.22, 1.0)
			var want_w: float = minf(req * fill_m, maxf(0.0, labor_pool - assigned_w))
			var dep_r: float = float(PROF_SPECS[p][3])
			tgt[p] = want_w / maxf(0.05, 1.0 - dep_r)
			assigned_w += want_w
		var rem_w: float = maxf(0.0, labor_pool - assigned_w)
		var peas_w_cap: float = maxf(0.005, arab * (0.062 if serfdom else 0.048)) * 0.75
		var peas_w: float = minf(rem_w, peas_w_cap)
		tgt[11] += peas_w / 0.75
		tgt[8] += maxf(0.0, rem_w - peas_w) / 0.5

		var has_prev: bool = (not init_only) and strata_curr.size() >= n_reg * NUM_PROFS
		var sum_c := 0.0
		for p in range(NUM_PROFS):
			var prev_p: float = strata_curr[base_off + p] if has_prev else tgt[p]
			var np: float = maxf(0.0, prev_p + (tgt[p] - prev_p) * move_rate)
			strata_next[base_off + p] = np
			sum_c += np
		var norm_f: float = pm / sum_c if sum_c > 1e-6 else 1.0
		for p in range(NUM_PROFS):
			var cnt: float = strata_next[base_off + p] * norm_f
			strata_next[base_off + p] = cnt
			prof_tot[p] += cnt
			if has_prev and p != 11 and p != 13:
				var prev_c := maxf(0.0, strata_curr[base_off + p])
				if cnt > prev_c:
					sum_promo += (cnt - prev_c)
		nat_w25 += strata_next[base_off + 2] * 0.5 + strata_next[base_off + 5] * 0.5
		nat_w14 += strata_next[base_off + 14] * 0.5

		ctx_pm[r] = pm; ctx_arab[r] = arab; ctx_sol[r] = cur_sol; ctx_lit[r] = cur_lit
		ctx_rad[r] = maxf(0.0, reg_rad[r]); ctx_loy[r] = maxf(0.0, reg_loy[r])
		ctx_inc[r] = 1 if is_inc else 0
		ctx_edu[r] = local_edu
		ctx_pcapva[r] = r_va / pm
		var r_prof: float = float(reg_profit[r]) if r < reg_profit.size() else (r_va * 0.25)
		ctx_wm[r] = clampf(float(reg_wage[r]), 0.28, 2.6) if r < reg_wage.size() else wage_mult
		ctx_pmult[r] = clampf(0.76 + (r_prof / maxf(500.0, r_va + 500.0)) * 0.65, 0.28, 1.58)
		ctx_peascap[r] = peas_w_cap
		ctx_pol[r] = acc_pol
		ctx_radm[r] = acc_rad

	# 全国实数分母：每个官僚/职员/士兵劳动者拿到的 SoL 点数（£/周 ÷ 人数 ÷ 1650）。
	var gov_per_w := 0.0
	if nat_w25 > 1e-9:
		gov_per_w = gov_wage_bill / nat_w25 / 1650.0
	var mil_per_w := 0.0
	if nat_w14 > 1e-9:
		mil_per_w = mil_wage_bill / nat_w14 / 1650.0
	var gov_paid: float = gov_per_w * nat_w25 * 1650.0
	var mil_paid: float = mil_per_w * nat_w14 * 1650.0

	# ── 第二遍：就业/工资/收入结算。work_frac = 实雇/该职业劳动者数（全职业）。 ──
	for r in range(n_reg):
		var pm: float = ctx_pm[r]
		var arab: float = ctx_arab[r]
		var cur_sol: float = ctx_sol[r]
		var cur_lit: float = ctx_lit[r]
		var cur_rad: float = ctx_rad[r]
		var cur_loy: float = ctx_loy[r]
		var is_inc: bool = ctx_inc[r] != 0
		var local_edu: float = ctx_edu[r]
		var per_cap_va: float = ctx_pcapva[r]
		var r_wm: float = ctx_wm[r]
		var profit_mult: float = ctx_pmult[r]
		var peas_w_cap: float = ctx_peascap[r]
		var base_off := r * NUM_PROFS
		var hh_cut: float = float(reg_hh[r]) if r < reg_hh.size() else 0.0
		var relief_pts: float = float(reg_relief[r]) if r < reg_relief.size() else 0.0
		var eff_tax: float = maxf(0.02, tax_rate - hh_cut)
		var eff_div: float = maxf(0.02, div_tax_rate - hh_cut)
		var r_sol_w := 0.0; var r_lit_tw := 0.0

		for p in range(NUM_PROFS):
			var cnt: float = strata_next[base_off + p]
			var sp: Array = PROF_SPECS[p]
			var dep_r: float = float(sp[3])
			var workers: float = cnt * (1.0 - dep_r)
			sum_wf += workers; sum_dep += cnt - workers
			var tier: int = int(sp[5])
			var work_frac := 1.0
			if p == 11:
				work_frac = clampf(peas_w_cap / maxf(workers, 1e-9), 0.0, 1.0) if workers > 1e-9 else 1.0
			elif p != 13:
				var employed: float = minf(workers, maxf(0.0, job_slots[base_off + p]))
				work_frac = clampf(employed / maxf(workers, 1e-9), 0.0, 1.0) if workers > 1e-9 else 1.0
			var w_gain: float = float(sp[1]) * r_wm * (0.85 + 0.35 * tech_pb) * work_frac
			var va_sq: float = minf(8.5, sqrt(maxf(0.0, per_cap_va)) * 0.026)
			var div_gain := 0.0
			if p == 1 or p == 3:
				div_gain = va_sq * 1.18 * profit_mult
			elif p == 7 or p == 12:
				div_gain = va_sq * 0.56 * profit_mult
			elif p != 11 and p != 13:
				div_gain = va_sq * 0.34 * (0.65 + 0.35 * profit_mult)
			var cur_band := clampi(int(round(cur_sol + (float(tier) - 0.5) * 3.5)) - 1, 0, 34)
			var live_ratio := (band_live[cur_band] / band_base[cur_band]) if has_needs else basket_cost
			var mkt_ratio := (sub_self_ratio + (1.0 - sub_self_ratio) * live_ratio) if p == 11 else live_ratio
			var tax_frac := (eff_tax * 0.42) if (p == 13 or p == 11) else (eff_div if tier == 2 else eff_tax)
			var welf_gain := welfare_mult * (1.85 if (tier == 0 and p != 13) else (0.45 if tier == 1 else 0.0))
			if p != 13:
				welf_gain += relief_pts
			# 政府编制工资与军饷：按全国实数摊到每个劳动者再折算为全人口（含家属）人均，实付==工资单。
			var gov_wage_gain := 0.0
			if p == 2 or p == 5:
				gov_wage_gain = gov_per_w * (1.0 - dep_r)
			if p == 14:
				gov_wage_gain += mil_per_w * (1.0 - dep_r)
			var gross_w: float = float(sp[0]) * 0.72 + w_gain * 1.15 + div_gain + welf_gain + gov_wage_gain
			if p == 13:
				gross_w = 2.8
			elif p == 11:
				gross_w = 6.9 + minf(2.2, va_sq * 0.58) + welfare_mult * 0.65 + relief_pts - (0.65 if serfdom else 0.0)
			var after_tax := gross_w * (1.0 - tax_frac * 0.45)
			var psol := 2.8 if p == 13 else clampf(after_tax / clampf(mkt_ratio, 0.55, 1.95) + health_access * 0.90, 1.5, 32.0)
			r_sol_w += psol * cnt
			tier_sol_w[tier] += psol * cnt
			tier_pop[tier] += cnt
			var inc_wk := cnt * (gross_w * 1650.0)
			var exp_wk := cnt * (cur_sol * 1450.0 * mkt_ratio)
			wage_income[p] += cnt * (w_gain * 1.15 + gov_wage_gain) * 1650.0
			var t4 := tier * 4
			strata_econ[t4 + 0] += cnt
			strata_econ[t4 + 1] += inc_wk
			strata_econ[t4 + 2] += exp_wk
			# 实际税率是 tax_frac*0.45（见上方 after_tax 公式），面板若按 tax_frac 全额
			# 报告会把阶层税负夸大约2.2倍，盈余百分比随之失真。
			strata_econ[t4 + 3] += inc_wk * tax_frac * 0.45
			if has_needs and cnt > 1e-6:
				var p_band := clampi(int(round(psol)) - 1, 0, 34)
				var mult_p := (1.0 - sub_self_ratio) if p == 11 else (0.32 if p == 13 else ((0.45 + 0.55 * work_frac) if p == 8 else 1.0))
				var c_mult := cnt * mult_p
				var row_o := p_band * n_goods
				for gi_n in range(n_goods):
					pop_demands[gi_n] += float(needs_mat[row_o + gi_n]) * c_mult
			var p_edu: float = maxf(float(sp[2]) * 0.75, minf(0.98, 0.07 + float(sp[2]) * 0.45 + local_edu * 0.92 + (0.04 if is_inc else -0.06)))
			r_lit_tw += p_edu * cnt
			if p != 13:
				var raw_p: float = cnt * 1000.0 * (1.0 if is_inc else 0.25) * (3.8 if tier == 2 else (1.85 if tier == 1 else 0.55)) * clampf(psol / 8.0, 0.35, 3.2) * ctx_pol[r]
				ig_power[int(sp[6])] += raw_p * float(sp[7]) * ig_vote_mult[int(sp[6])]
				ig_power[int(sp[8])] += raw_p * float(sp[9]) * ig_vote_mult[int(sp[8])]

		var r_sol_t: float = r_sol_w / pm
		var r_lit_t: float = clampf(r_lit_tw / pm, 0.04, 0.96)
		var n_sol: float = clampf(cur_sol * 0.45 + r_sol_t * 0.55, 2.0, 32.0) if init_only else clampf(cur_sol + (r_sol_t - cur_sol) * 0.055, 2.0, 32.0)
		var lit_k: float = 0.0024 if r_lit_t >= cur_lit else 0.0004
		var n_lit: float = maxf(cur_lit, cur_lit * 0.7 + r_lit_t * 0.3) if init_only else clampf(cur_lit + (r_lit_t - cur_lit) * lit_k, 0.02, 0.98)
		sum_lit_delta += (n_lit - cur_lit) * pm
		var n_pm: float = pm
		# 出生/死亡遥测在 init 遍也累计（与 native 一致，供 reset 后的人口面板展示）；
		# 实际人口增长仍仅在非 init 遍生效。
		var br: float = clampf(0.00052 - (n_sol - 8.0) * 0.000018, 0.00024, 0.00076)
		var mr: float = clampf(0.00047 - (n_sol - 7.0) * 0.000015 - health_access * 0.00013, 0.00018, 0.00075)
		# 疫苗、下水道、公共卫生等科技累积降低死亡率（最多 -36%）
		mr *= float(params.get("pop_tech_mult", 1.0))
		sum_births += pm * br
		sum_deaths += pm * mr
		if not init_only:
			n_pm = maxf(0.01, pm * (1.0 + br - mr))
		var exp_sol: float = 6.2 + n_lit * 4.8
		var n_rad := cur_rad; var n_loy := cur_loy
		if not init_only:
			var rcap := pm * 550000.0
			var acc_r_m := ctx_radm[r]
			var griev := pm * maxf(0.0, acc_r_m - 1.05) * 1100.0
			var r_in := pm * (maxf(0.0, exp_sol - n_sol) * 950.0 + maxf(0.0, cur_sol - n_sol) * 18000.0 + (maxf(0.0, tax_rate - 0.16) * 4500.0) + maxf(0.0, 0.45 - leg_norm) * 1400.0) * acc_r_m + griev
			var r_out := pm * (maxf(0.0, n_sol - exp_sol) * 320.0 + pol_sup * 260.0 + health_access * 140.0) + cur_rad * 0.006
			n_rad = clampf(cur_rad + r_in - r_out, 0.0, rcap)
			var l_in := pm * (maxf(0.0, n_sol - exp_sol * 0.92) * 520.0 + maxf(0.0, n_sol - cur_sol) * 14000.0 + (280.0 if leg_norm > 0.70 else 0.0))
			n_loy = clampf(cur_loy + l_in - cur_loy * 0.007 - pm * maxf(0.0, cur_sol - n_sol) * 10000.0, 0.0, rcap)
		var p_cnt := strata_next[base_off + 11]
		var civ_cnt := strata_next[base_off + 0] + strata_next[base_off + 2] + strata_next[base_off + 4] + strata_next[base_off + 5] + strata_next[base_off + 12]
		sub_va_next[r] = p_cnt * 3400.0 * (0.85 + 0.15 * minf(2.0, arab / 25.0)) * (1.0 if is_inc else 0.72)
		civ_va_next[r] = civ_cnt * 7600.0 * (0.90 + 0.25 * tech_pb)
		pop_next[r] = n_pm; lit_next[r] = n_lit; sol_next[r] = n_sol; rad_next[r] = n_rad; loy_next[r] = n_loy
		total_pop_m += n_pm; sum_sol_w += n_sol * n_pm; sum_lit_w += n_lit * n_pm; sum_rad += n_rad; sum_loy += n_loy

	var dp: float = maxf(0.001, total_pop_m)
	return {
		"pop_next": pop_next, "strata_next": strata_next, "lit_next": lit_next, "sol_next": sol_next,
		"rad_next": rad_next, "loy_next": loy_next, "qual_next": qual_next,
		"subsistence_va": sub_va_next, "civic_va": civ_va_next, "prof_totals": prof_tot, "ig_power": ig_power,
		"pop_demands": pop_demands, "strata_econ": strata_econ,
		"wage_income_by_strata": wage_income, "gov_wage_paid": gov_paid, "mil_wage_paid": mil_paid,
		"total_pop_m": total_pop_m, "workforce_m": sum_wf, "dependents_m": sum_dep,
		"nat_sol": sum_sol_w / dp, "nat_lit": (sum_lit_w / dp) * 100.0,
		"sol_lower": tier_sol_w[0] / tier_pop[0] if tier_pop[0] > 1e-5 else 6.0,
		"sol_middle": tier_sol_w[1] / tier_pop[1] if tier_pop[1] > 1e-5 else 11.0,
		"sol_upper": tier_sol_w[2] / tier_pop[2] if tier_pop[2] > 1e-5 else 17.0,
		"radicals_total": sum_rad, "loyalists_total": sum_loy,
		"births_wk": sum_births, "deaths_wk": sum_deaths,
		"promo_wk": sum_promo, "lit_delta_wk": sum_lit_delta / dp,
	}


static func _step_ai_gd_fallback(params: Dictionary) -> Dictionary:
	var n: int = int(params.n)
	var pop_in: PackedFloat64Array = params.pop_m
	var bld_in: PackedFloat64Array = params.blds
	var tech_in: PackedFloat64Array = params.tech_tier
	var trs_in: PackedFloat64Array = params.treasury
	var sol_in: PackedFloat64Array = params.sol
	var lit_in: PackedFloat64Array = params.lit
	var flg_in: PackedInt32Array = params.flags
	var pg_in: PackedFloat64Array = params.get("pop_growth_wk", PackedFloat64Array())
	var pmul_in: PackedFloat64Array = params.get("prod_mult", PackedFloat64Array())
	var pg_len: int = pg_in.size()
	var pmul_len: int = pmul_in.size()

	var p_o := PackedFloat64Array(); p_o.resize(n)
	var t_o := PackedFloat64Array(); t_o.resize(n)
	var s_o := PackedFloat64Array(); s_o.resize(n)
	var l_o := PackedFloat64Array(); l_o.resize(n)
	var g_o := PackedFloat64Array(); g_o.resize(n)
	var pr_o := PackedFloat64Array(); pr_o.resize(n)
	for i in range(n):
		var pm := maxf(0.01, pop_in[i])
		var bc := maxf(0.0, bld_in[i])
		var tt := clampi(int(tech_in[i]), 1, 5)
		var is_rec := (flg_in[i] & 1) != 0
		var is_dec := (flg_in[i] & 2) != 0
		var pg_wk := float(pg_in[i]) if i < pg_len else (0.000048 if is_dec else (0.00014 + float(5 - tt) * 0.00002))
		var pmul := clampf(float(pmul_in[i]), 0.5, 6.0) if i < pmul_len else 1.0
		var base_teff := 1.45 - 0.16 * float(tt - 1)
		var teff := base_teff * pmul
		var b_gdp_m := bc * 0.072 * teff * (0.55 if is_dec else 1.0)
		var s_gdp_m := pm * (0.18 if is_dec else (0.24 * base_teff * (0.65 + 0.35 * pmul)))
		var gm := maxf(0.05, b_gdp_m + s_gdp_m)
		var wk := gm * 1000000.0 / 52.0
		var tax := wk * (0.055 if is_dec else 0.108)
		var exp := wk * (0.054 if is_dec else 0.104) + 60.0
		t_o[i] = maxf(-gm * 200000.0, trs_in[i] + (tax - exp))
		var cal_scale := 0.45 if is_dec else (0.38 if is_rec else 0.72)
		var gdp_pc := (gm * cal_scale) / pm
		var stgt := clampf(4.2 if is_dec else (4.2 + sqrt(maxf(0.05, gdp_pc)) * 4.8 + (0.6 if is_rec else 0.0) + maxf(0.0, float(4 - tt)) * 0.55), 3.5, 22.0)
		s_o[i] = clampf(sol_in[i] + (stgt - sol_in[i]) * 0.0045, 1.0, 26.0)
		var ltgt := clampf(0.06 if is_dec else (0.10 + float(5 - tt) * 0.13 + (0.08 if is_rec else 0.0) + minf(0.28, maxf(0.0, pmul - 1.0) * 0.18)), 0.03, 0.94)
		var lit_k := 0.00055 if ltgt >= lit_in[i] else 0.00008
		l_o[i] = clampf(lit_in[i] + (ltgt - lit_in[i]) * lit_k, 0.02, 0.96)
		p_o[i] = pm * (1.0 + pg_wk)
		g_o[i] = gm
		pr_o[i] = 3.0 if is_dec else maxf(6.0, gm * 0.65 + sqrt(p_o[i]) * 4.5 + (18.0 if is_rec else 5.0))
	return {"pop_m": p_o, "treasury": t_o, "sol": s_o, "lit": l_o, "gdp_m": g_o, "prestige": pr_o}
