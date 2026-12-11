extends RefCounted
## Observer / hands-off autonomous national AI controller (reforms, economy, construction, PMs, colonization, war, fiscal).

const Data = preload("res://scripts/game_data.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")

const _OBS_LAW_RANK := {
	"theocracy": 0, "monarchy": 1, "presidential_republic": 2, "council_republic": 3, "governance": 4,
	"autocracy": 0, "oligarchy": 1, "landed_voting": 2, "wealth_voting": 3, "suffrage": 4,
	"national_supremacy": 0, "racial_segregation": 1, "cultural_exclusion": 2, "citizenship": 3,
	"state_religion": 0, "freedom_of_conscience": 1, "church": 2,
	"hereditary_bureaucrats": 0, "civil_service": 1, "elected_bureaucrats": 2,
	"peasant_levies": 0, "national_militia": 1, "army": 2,
	"traditionalism": 0, "agrarianism": 1, "interventionism": 2, "investment": 3,
	"isolationism": 0, "mercantilism": 1, "protectionism": 2, "free_trade": 3,
	"consumption_based_taxation": 0, "land_tax": 1, "per_capita_tax": 2, "taxation": 3, "graduated_taxation": 4,
	"serfdom": 0, "tenant_farmers": 1, "land_reform": 2, "homestead_act": 3,
	"no_colonial_affairs": 0, "frontier_colonization": 1, "colonial_exploitation": 2, "colonization": 3,
	"traditional_credit": 0, "banking_law": 1,
	"no_police": 0, "local_police": 1, "militarized_police": 2, "police": 3,
	"no_schools": 0, "church_schools": 1, "schools": 2,
	"no_health": 0, "charity_hospitals": 1, "health": 2,
	"state_censorship": 0, "censorship": 1,
	"no_workers_protections": 0, "labor": 1,
	"legal_guardianship": 0, "rights_of_women": 1,
	"no_welfare": 0, "poor_laws": 1, "welfare": 2,
	"closed_borders": 0, "migration_controls": 1, "migration": 2,
	"slave_trade": 0, "legacy_slavery": 1, "abolition": 2,
}


static func _obs_law_rank(sim, lid: String) -> int:
	if _OBS_LAW_RANK.has(lid):
		return int(_OBS_LAW_RANK[lid])
	return int(Data.LAWS.get(lid, {}).get("tier", 0))


static func _obs_pm_inputs_affordable(sim, method: String) -> bool:
	var req: Array = []
	match method:
		"steam":
			req = ["coal", "tools"]
		"electric":
			req = ["electricity", "coal", "tools", "copper"]
		"assembly":
			req = ["steel", "oil", "engines", "electricity"]
		_:
			return true
	for gk in req:
		if not sim.goods.has(gk):
			continue
		var gspec: Dictionary = sim.goods[gk]
		var bp: float = maxf(1.0, float(gspec.get("base", 20.0)))
		if sim.good_shortages.has(gk) or float(gspec.get("price", bp)) / bp > 1.35:
			return false
	return true


static func _obs_construction_inputs_healthy(sim) -> bool:
	for gk in ["wood", "iron", "tools"]:
		if not sim.goods.has(gk):
			continue
		if sim.good_shortages.has(gk):
			return false
		var gs: Dictionary = sim.goods[gk]
		var bp: float = maxf(1.0, float(gs.get("base", 20.0)))
		if float(gs.get("price", bp)) / bp > 1.28:
			return false
	return true


static func _obs_target_cp(sim, is_rec: bool, gdp_m: float) -> float:
	var base_cp: float = (20.0 + sqrt(maxf(1.0, gdp_m)) * 11.0 + sim.population * 1.15) if is_rec else (12.0 + sqrt(maxf(1.0, gdp_m)) * 3.8)
	# 将闲置国库与投资池积极转化为建造产能，同时按真实 GDP 体量封顶（防止小体量经济体狂堆百级建造局把全国木铁工具吸干崩盘！）
	var cash_surplus: float = maxf(0.0, sim.treasury - maxf(140000.0, sim.gdp * 0.015)) + maxf(0.0, sim.investment_pool - maxf(140000.0, sim.gdp * 0.015)) * 0.55
	var econ_cap: float = maxf(180.0, gdp_m * 6.8) if is_rec else maxf(60.0, gdp_m * 2.5)
	var surplus_cp: float = minf(econ_cap * 0.45, cash_surplus / 160000.0 * 14.0)
	return clampf(base_cp + surplus_cp, 20.0 if is_rec else 12.0, minf(econ_cap, 1200.0 if is_rec else 280.0))


static func _obs_enqueue_best_building(sim, is_rec: bool, gdp_m: float) -> bool:
	if sim.bureaucracy < sim.bureaucracy_upkeep * 1.15 and sim.treasury >= float(Data.BUILDINGS.government_admin.cost):
		var p_ratio: float = 1.0
		if sim.goods.has("paper"):
			p_ratio = float(sim.goods.paper.price) / maxf(1.0, float(sim.goods.paper.base))
		if p_ratio < 1.45:
			var adm_rid := ""
			var adm_best := -1.0
			for rid_v in sim.owners:
				if str(sim.owners[rid_v]) != sim.player:
					continue
				var rid: String = str(rid_v)
				if sim._construction_capacity_error(rid, "government_admin") != "":
					continue
				var pop_r: float = float(sim.region_pops.get(rid, {}).get("pop_m", 0.1))
				var lv_r: int = int(sim.buildings.get(rid, {}).get("government_admin", 0))
				var sc_a: float = pop_r - float(lv_r) * 0.4
				if sc_a > adm_best:
					adm_best = sc_a
					adm_rid = rid
			if adm_rid != "" and sim.enqueue(adm_rid, "government_admin"):
				return true

	# 船队运力不足时优先扩建港口，保障海外贸易与补给线
	if sim.convoys < sim.convoys_used * 1.15 and sim.treasury >= float(Data.BUILDINGS.port.cost):
		var p_rid := ""
		var p_best := -1.0
		for rid_v in sim.owners:
			if str(sim.owners[rid_v]) != sim.player:
				continue
			var rid: String = str(rid_v)
			if not bool(sim.regions_meta.get(rid, {}).get("coastal", false)):
				continue
			if sim._construction_capacity_error(rid, "port") != "":
				continue
			var pop_p: float = float(sim.region_pops.get(rid, {}).get("pop_m", 0.1))
			var lv_p: int = int(sim.buildings.get(rid, {}).get("port", 0))
			var sc_p: float = pop_p - float(lv_p) * 0.6
			if sc_p > p_best:
				p_best = sc_p
				p_rid = rid
		if p_rid != "" and sim.enqueue(p_rid, "port"):
			return true

	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) != sim.player:
			continue
		var rid: String = str(rid_v)
		if float(sim.market_access.get(rid, 1.0)) >= 0.90:
			continue
		if ("railways" in sim.completed_tech) and sim.treasury >= float(Data.BUILDINGS.rail.cost) and sim._construction_capacity_error(rid, "rail") == "":
			if sim.enqueue(rid, "rail"):
				return true
		if bool(sim.regions_meta.get(rid, {}).get("coastal", false)) and sim.treasury >= float(Data.BUILDINGS.port.cost) and sim._construction_capacity_error(rid, "port") == "":
			if sim.enqueue(rid, "port"):
				return true

	if ("education" in sim.completed_tech) and (is_rec or sim.literacy >= 22.0) and (sim.balance > 1500.0 or sim.treasury > maxf(120000.0, sim.gdp * 0.015)) and sim.treasury >= float(Data.BUILDINGS.university.cost):
		var uni_tot: int = sim.building_count("university")
		var max_uni: int = maxi(3, int(gdp_m * 0.85))
		if sim.innovation < sim.innovation_cap * 0.88 and uni_tot < max_uni:
			var u_rid := ""
			var u_best := -1.0
			for rid_v in sim.owners:
				if str(sim.owners[rid_v]) != sim.player:
					continue
				var rid: String = str(rid_v)
				if sim._construction_capacity_error(rid, "university") != "":
					continue
				var pop_r: float = float(sim.region_pops.get(rid, {}).get("pop_m", 0.1))
				var lv_u: int = int(sim.buildings.get(rid, {}).get("university", 0))
				var sc_u: float = pop_r - float(lv_u) * 0.5
				if sc_u > u_best:
					u_best = sc_u
					u_rid = rid
			if u_rid != "" and sim.enqueue(u_rid, "university"):
				return true

	if sim.active_law_in_group("economic_system") == "investment":
		# 自由放任体制下政府仍可兴建基础设施（铁路/港口/金融区/行政/大学）并加速放开民间投资
		if sim.investment_pool > 25000.0:
			sim._auto_invest()
		if ("railways" in sim.completed_tech) and sim.treasury >= float(Data.BUILDINGS.rail.cost) * 1.5:
			var best_rail_r := ""
			var best_rail_s := -1e9
			for rid_v in sim.owners:
				if str(sim.owners[rid_v]) != sim.player:
					continue
				var rid: String = str(rid_v)
				if sim._construction_capacity_error(rid, "rail") != "":
					continue
				var r_lv: int = int(sim.buildings.get(rid, {}).get("rail", 0))
				var pop_r: float = float(sim.region_pops.get(rid, {}).get("pop_m", 0.2))
				if float(r_lv) < maxf(1.0, pop_r * 1.2):
					var rsc: float = pop_r * 2.0 - float(r_lv) * 1.2 + (1.0 - float(sim.market_access.get(rid, 1.0))) * 25.0
					if rsc > best_rail_s:
						best_rail_s = rsc
						best_rail_r = rid
			if best_rail_r != "" and sim.enqueue(best_rail_r, "rail"):
				return true
		return false

	const CAND_BIDS := [
		"tools", "iron", "coal", "steel", "textile", "logging", "farm", "rice_farm",
		"paper_mill", "furniture_workshop", "glassworks", "food_industries", "engines",
		"chemical_plant", "power_plant", "copper", "lead_mine", "sulfur_mine",
		"arms", "artillery_factory", "ammunition_factory", "explosives_factory",
		"shipyard", "steamer_shipyard", "auto_factory", "electrics_factory",
		"synthetic_plant", "oil_well", "gold_mine", "silver_mine",
		"cotton", "ranch", "fishing", "orchard", "vineyard", "distillery",
		"silk_plantation", "sugar_plantation", "tobacco_plantation",
		"coffee_plantation", "tea_plantation", "rubber_plantation",
	]
	const CONSTR_INPUTS := {
		"wood": true, "iron": true, "coal": true, "tools": true,
		"steel": true, "fabric": true, "glass": true, "explosives": true,
	}
	var best_rid := ""
	var best_bid := ""
	var best_score := -1e9
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) != sim.player:
			continue
		var rid: String = str(rid_v)
		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		var rname: String = str(rmeta.get("resource", ""))
		var pop_m: float = float(sim.region_pops.get(rid, {}).get("pop_m", 0.2))
		var bmap_r: Dictionary = sim.buildings.get(rid, {})
		var tot_lv_r: int = 0
		for lv_v in bmap_r.values():
			tot_lv_r += int(lv_v)
		# 劳动力裕度：避免在人口已饱和的小州盲目堆砌工厂
		var labor_head: float = clampf(pop_m * 18.0 - float(tot_lv_r) * 0.35, -12.0, 20.0)
		var roi_b: float = clampf(float(sim.region_roi.get(rid, 0.0)) * 450.0, -6.0, 16.0)
		var ma_r: float = float(sim.market_access.get(rid, 1.0))
		var ma_pen: float = 0.0 if ma_r >= 0.92 else -(0.92 - ma_r) * 40.0
		for bid in CAND_BIDS:
			if not Data.BUILDINGS.has(bid):
				continue
			var spec: Dictionary = Data.BUILDINGS[bid]
			var req_t: String = str(spec.get("tech", ""))
			if req_t != "" and not (req_t in sim.completed_tech):
				continue
			if sim.treasury < float(spec.get("cost", 999999.0)):
				continue
			if sim._construction_capacity_error(rid, bid) != "":
				continue
			var has_aff: bool = Data.has_resource_affinity(rname, bid)
			var csc: float = (24.0 if has_aff else 0.0) + labor_head * 0.9 + roi_b + ma_pen
			for g_out in spec.get("out", {}).keys():
				if sim.goods.has(g_out):
					var ch: float = float(sim.goods[g_out].change)
					var w_out: float = 1.65 if (CONSTR_INPUTS.has(g_out) and ch > 8.0) else 1.25
					csc += clampf(ch * w_out, -18.0, 48.0)
					csc += float(sim.good_shortages.get(g_out, 0.0)) * 32.0
			for g_in in spec.get("input", {}).keys():
				if sim.good_shortages.has(g_in):
					csc -= float(sim.good_shortages[g_in]) * 18.0
			var lv := int(bmap_r.get(bid, 0))
			# 善用规模经济：在具备资源亲和度与劳动力裕度的州适度集聚（<=12级），而非机械分散
			if lv > 0 and lv <= 12 and labor_head > 2.0:
				csc += float(lv) * (1.1 if has_aff else 0.45)
			elif lv > 12:
				csc -= float(lv - 12) * 1.4
			if csc > best_score:
				best_score = csc
				best_rid = rid
				best_bid = bid
	if best_rid != "" and best_bid != "":
		return sim.enqueue(best_rid, best_bid)
	return false


static func _obs_tick_pms(sim) -> void:
	const PM_STEPS := ["basic", "steam", "electric", "assembly"]
	const PRIO_BIDS := {
		"rail": 100, "port": 95, "tools": 90, "coal": 88, "iron": 88,
		"steel": 85, "logging": 80, "engines": 78, "paper_mill": 72,
		"chemical_plant": 70, "textile": 65, "glassworks": 62,
	}
	var cands: Array = []
	for rid_v in sim.buildings:
		var rid: String = str(rid_v)
		if str(sim.owners.get(rid, "")) != sim.player:
			continue
		var bmap: Dictionary = sim.buildings[rid]
		var pmap: Dictionary = sim.production_methods.get(rid, {})
		for bid_v in bmap:
			var bid: String = str(bid_v)
			var lv: int = int(bmap[bid])
			if bid == "construction" or lv <= 0:
				continue
			var cur_pm: String = str(pmap.get(bid, "basic"))
			var idx: int = PM_STEPS.find(cur_pm)
			if idx < 0 or idx >= PM_STEPS.size() - 1:
				continue
			var nxt_pm: String = PM_STEPS[idx + 1]
			var req_t: String = str(Data.PRODUCTION_METHODS.get(nxt_pm, {}).get("tech", ""))
			if req_t != "" and not (req_t in sim.completed_tech):
				continue
			if not _obs_pm_inputs_affordable(sim, nxt_pm):
				continue
			var prio: int = int(PRIO_BIDS.get(bid, 40)) + mini(lv * 3, 30)
			cands.append({"rid": rid, "bid": bid, "pm": nxt_pm, "prio": prio})
	if cands.is_empty():
		return
	cands.sort_custom(func(a, b): return int(a.prio) > int(b.prio))
	var cur_refits: int = sim.queued_refit_count()
	var max_new_refits: int = maxi(0, 12 - cur_refits)
	if max_new_refits <= 0:
		return
	var changed := 0
	for item in cands:
		var rid: String = str(item.rid)
		var bid: String = str(item.bid)
		if sim.queued_refit_index(rid, bid) >= 0:
			continue
		if sim.set_production_method(rid, bid, str(item.pm), false, true):
			changed += 1
			if changed >= mini(8, max_new_refits):
				break
	if changed > 0:
		sim.recalculate(false, false)


static func _obs_tick_construction(sim, is_rec: bool, gdp_m: float) -> void:
	if sim.gov_construction_paused:
		sim.gov_construction_paused = false
	var target_cp: float = _obs_target_cp(sim, is_rec, gdp_m)
	var in_peace: bool = sim.conflict == null or sim.conflict.state.is_empty() or str(sim.conflict.state.get("phase", "")) != "war"
	var healthy_credit: bool = is_rec and in_peace and sim.bankruptcy_weeks <= 0 and sim.treasury > -sim.credit_limit * 0.22
	var can_expand_con: bool = _obs_construction_inputs_healthy(sim) and ((sim.treasury > 35000.0 and (sim.balance > -sim.income * 0.06 or sim.treasury > maxf(180000.0, sim.gdp * 0.018))) or (healthy_credit and sim.balance > 2000.0))
	if sim.construction_points < target_cp and can_expand_con:
		var upgraded_con := 0
		if sim.week % 4 == 0 and (sim.balance > 1000.0 or sim.treasury > 140000.0):
			const PM_STEPS := ["basic", "steam", "electric", "assembly"]
			for rid_v in sim.buildings:
				var rid: String = str(rid_v)
				if int(sim.buildings[rid].get("construction", 0)) <= 0:
					continue
				if sim.queued_refit_index(rid, "construction") >= 0:
					continue
				var cur_cpm: String = str(sim.production_methods.get(rid, {}).get("construction", "basic"))
				var cidx: int = PM_STEPS.find(cur_cpm)
				if cidx >= 0 and cidx < PM_STEPS.size() - 1:
					var nxt_cpm: String = PM_STEPS[cidx + 1]
					var req_ct: String = str(Data.PRODUCTION_METHODS.get(nxt_cpm, {}).get("tech", ""))
					if (req_ct == "" or (req_ct in sim.completed_tech)) and _obs_pm_inputs_affordable(sim, nxt_cpm):
						if sim.set_production_method(rid, "construction", nxt_cpm, false, true):
							upgraded_con += 1
							if upgraded_con >= 3:
								break
		if upgraded_con > 0:
			sim.recalculate(false, false)
		var queued_con := 0
		for qp in sim.queue:
			if str(qp.get("kind", "build")) != "refit" and str(qp.get("building", "")) == "construction":
				queued_con += 1
		var cp_gap: float = maxf(0.0, target_cp - sim.construction_points)
		var max_q_con: int = clampi(int(ceil(cp_gap / 25.0)), 2, 8 if sim.treasury > 250000.0 else 4)
		var con_adds: int = mini(3 if sim.treasury > 400000.0 else 1, maxi(0, max_q_con - queued_con))
		for _ci in range(con_adds):
			if sim.treasury < float(Data.BUILDINGS.construction.cost):
				break
			var best_con_rid := ""
			var best_con_sc := -1e9
			for rid_v in sim.owners:
				if str(sim.owners[rid_v]) != sim.player:
					continue
				var rid: String = str(rid_v)
				var clv: int = int(sim.buildings.get(rid, {}).get("construction", 0))
				if clv >= 24 or sim._construction_capacity_error(rid, "construction") != "":
					continue
				var sc_c: float = float(sim.region_pops.get(rid, {}).get("pop_m", 0.2)) - float(clv) * 0.45
				if sc_c > best_con_sc:
					best_con_sc = sc_c
					best_con_rid = rid
			if best_con_rid != "":
				if not sim.enqueue(best_con_rid, "construction"):
					break
				# 建造产能不足时把新建造部门插到政府建造队列最前（先扩建建造局、再大举建厂，避免排队 5 年卡死！）
				if sim.construction_points < target_cp * 0.80 and sim.queue.size() >= 2:
					var con_item: Dictionary = sim.queue.pop_back()
					sim.queue.insert(0, con_item)
			else:
				break

	var gov_q := 0
	for qp in sim.queue:
		if not bool(qp.get("private", false)):
			gov_q += 1
	var proj_wk_cp: float = maxf(10.0, sim.max_project_weekly_cp() * 0.70)
	var want_gov: int = 2 if sim.treasury < -sim.credit_limit * 0.15 else clampi(int(ceil(sim.construction_gov_cp / proj_wk_cp)) + 4, 4, 36 if is_rec else 12)
	var can_queue_gov: bool = (sim.treasury > 20000.0 and (sim.balance > -sim.income * 0.14 or sim.treasury > maxf(140000.0, sim.gdp * 0.015))) or (healthy_credit and sim.treasury > -sim.credit_limit * 0.18 and sim.balance > -sim.income * 0.10)
	if gov_q < want_gov and can_queue_gov:
		var adds: int = mini(8 if sim.treasury > 300000.0 else 4, want_gov - gov_q)
		for _gi in range(adds):
			if sim.treasury <= -sim.credit_limit * 0.20 or (not healthy_credit and sim.treasury <= 20000.0):
				break
			if not _obs_enqueue_best_building(sim, is_rec, gdp_m):
				break


static func _obs_tick_market_and_finance(sim) -> void:
	# 1. 基础设施兜底补贴：市场接入偏低州的铁路自动补贴，避免货运中断拖累全州产出
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) != sim.player:
			continue
		var rid: String = str(rid_v)
		var bmap: Dictionary = sim.buildings.get(rid, {})
		if int(bmap.get("rail", 0)) > 0:
			var ma: float = float(sim.market_access.get(rid, 1.0))
			var is_sub: bool = sim.is_building_subsidized(rid, "rail")
			if ma < 0.94 and not is_sub and sim.treasury > 50000.0:
				sim.toggle_subsidy(rid, "rail")
			elif ma >= 0.99 and is_sub and sim.balance < 0.0:
				sim.toggle_subsidy(rid, "rail")
	# 2. 动态关税调节：短缺工业原料免税促进口，过剩商品适度征税增收（自由贸易法下跳过）
	if sim.week % 26 == 0 and not sim.has_law("free_trade"):
		const CORE_INPUTS := ["coal", "iron", "steel", "tools", "wood", "engines", "oil", "rubber", "paper"]
		for gk in CORE_INPUTS:
			if not sim.goods.has(gk):
				continue
			var gspec: Dictionary = sim.goods[gk]
			var bp: float = maxf(1.0, float(gspec.get("base", 20.0)))
			var ratio: float = float(gspec.get("price", bp)) / bp
			var cur_t: int = int(sim.tariffs.get(gk, 0))
			var want_t: int = 0 if ratio >= 1.12 else (1 if ratio <= 0.85 else cur_t)
			if want_t != cur_t:
				sim.set_tariff(gk, want_t)
	# 3. 成熟特许公司择机 IPO 上市，激活资本市场并反哺民间投资池
	if sim.week % 26 == 0 and not sim.companies.is_empty():
		for cid_v in sim.companies:
			var cid_s: String = str(cid_v)
			var chk: Dictionary = sim.can_ipo_company(cid_s)
			if bool(chk.get("ok", false)):
				sim.ipo_company(cid_s)
				break


static func _obs_tick_institutions_and_military(sim, is_rec: bool, gdp_m: float) -> void:
	for inst_id in ["colonial", "schools", "health", "police", "academies"]:
		var max_lv: int = sim.institution_max_level(inst_id)
		if max_lv <= 0:
			continue
		if not is_rec:
			max_lv = mini(max_lv, 2)
		var is_built_inst: bool = bool(sim.institution_built.get(inst_id, false))
		if not is_built_inst:
			var already_q := false
			for q in sim.institution_build_queue:
				if str(q.get("inst_id", "")) == inst_id:
					already_q = true
					break
			var bcost: float = float(Data.INSTITUTIONS.get(inst_id, {}).get("build_cost", 20000.0))
			if not already_q and (sim.balance > 2500.0 or sim.treasury > bcost + 80000.0) and sim.treasury > bcost + 25000.0 and sim.bureaucracy > sim.bureaucracy_upkeep + 12.0:
				if sim.build_institution(inst_id):
					break
		else:
			var cur_lv: int = int(sim.institution_levels.get(inst_id, 0))
			if cur_lv < max_lv and (sim.balance > maxf(2500.0, sim.income * 0.05) or sim.treasury > maxf(180000.0, sim.gdp * 0.02)) and sim.bureaucracy > sim.bureaucracy_upkeep + 15.0 and sim.authority >= 12.0:
				if sim.change_institution_level(inst_id, 1):
					break

	var tgt_army: int = clampi(int(round(sqrt(maxf(0.1, gdp_m)) * 4.8 + sim.population * 0.48)), 8, 280)
	var tgt_navy: int = clampi(int(round(sqrt(maxf(0.1, gdp_m)) * 2.8)), 4, 180)
	if sim.recruitment.size() < 3 and (sim.treasury > 120000.0 and (sim.balance > 3500.0 or sim.treasury > 350000.0)):
		if sim.army < tgt_army and sim.manpower_pool >= MilitaryEngine.recruitment_manpower_cost("army"):
			sim.expand_army()
		elif sim.navy < tgt_navy and ("steam_navy" in sim.completed_tech) and is_rec:
			sim.expand_navy()


static func _obs_tick_reforms(sim, is_rec: bool) -> void:
	if sim.reform != "":
		if sim.reform_amendment == "":
			var act_ch: Dictionary = PoliticsEngine.law_enactment_chances(sim, sim.reform)
			if float(act_ch.get("stall", 0.0)) >= 22.0 or sim.reform_stalls >= 1:
				if sim.treasury > 120000.0 and float(act_ch.get("success", 0.0)) < 35.0:
					sim.negotiate_law("funded")
				else:
					sim.negotiate_law("compromise")
		if sim.reform_stalls >= 2:
			var act_ch2: Dictionary = PoliticsEngine.law_enactment_chances(sim, sim.reform)
			if float(act_ch2.get("stall", 0.0)) > float(act_ch2.get("success", 0.0)) + 18.0 and not bool(act_ch2.get("has_sponsor", false)):
				sim.cancel_law()
		return
	if sim.authority < 25.0 or sim.week < sim._obs_next_reform_wk or sim.legitimacy() < 35:
		return
	var best_law := ""
	var best_score := -1e9
	for lid_v in Data.LAWS:
		var lid: String = str(lid_v)
		if sim.passed_laws.has(lid):
			continue
		if sim.week < int(sim._obs_law_id_cd.get(lid, 0)):
			continue
		var lg: String = Data.law_group_id(lid)
		if sim.week < int(sim._obs_law_group_cd.get(lg, 0)):
			continue
		var spec: Dictionary = Data.LAWS[lid]
		var inst_c: float = float(spec.get("inst_cost", 0.0))
		if inst_c > 0.0 and sim.bureaucracy < sim.bureaucracy_upkeep + inst_c * 1.1:
			continue
		if lid in ["schools", "health", "welfare", "labor"] and sim.balance < 3000.0:
			continue
		var cur_lid: String = sim.active_law_in_group(lg)
		var cur_tier: int = int(Data.LAWS.get(cur_lid, {}).get("tier", 0)) if cur_lid != "" else 0
		var cand_tier: int = int(spec.get("tier", 0))
		var cur_rank: int = _obs_law_rank(sim, cur_lid) if cur_lid != "" else -1
		var cand_rank: int = _obs_law_rank(sim, lid)
		var ch: Dictionary = PoliticsEngine.law_enactment_chances(sim, lid)
		if not bool(ch.get("has_sponsor", false)):
			continue
		var succ: float = float(ch.get("success", 0.0))
		var stall_v: float = float(ch.get("stall", 0.0))
		var mov: float = sim.law_movement_bonus(lid)
		if cand_tier < cur_tier:
			if mov < 22.0 or succ < 30.0:
				continue
		elif cand_tier == cur_tier:
			if cand_rank <= cur_rank:
				continue
			var cur_ch: Dictionary = PoliticsEngine.law_enactment_chances(sim, cur_lid) if cur_lid != "" else {}
			if succ < float(cur_ch.get("success", 0.0)) + 6.0:
				continue
		if not is_rec:
			if succ < 24.0 or stall_v > 32.0:
				continue
			if cand_tier >= 2 and cur_tier == 0 and sim.literacy < 35.0:
				continue
		else:
			var min_succ: float = 28.0 if (cand_tier >= 2 and lid in ["council_republic", "citizenship", "rights_of_women"]) else 18.0
			if succ < min_succ or stall_v > 42.0:
				continue
		var tier_adv: float = float(cand_tier - cur_tier) * 18.0
		var hist_bias: float = 0.0
		if lid in ["migration", "citizenship"] and not (sim.player in ["USA", "BRZ", "ARG", "ONT", "QUE", "NSW", "TEX", "CHL"]):
			hist_bias = -10.0
		var lscore: float = succ - stall_v * 0.65 + tier_adv + mov * 0.5 + hist_bias
		if lscore > best_score:
			best_score = lscore
			best_law = lid
	if best_law != "":
		sim.start_law(best_law)


static func _obs_pick_research(sim) -> void:
	const PRIO := {
		"railways": 1600.0, "mechanization": 1500.0, "bessemer": 1400.0,
		"chemistry": 1300.0, "atmospheric_engine": 1300.0, "water_tube_boiler": 1200.0,
		"rotary_valve_engine": 1500.0, "electricity": 2000.0, "combustion_engine": 1700.0,
		"conveyor_assembly": 1800.0, "steel_frame_buildings": 1400.0,
		"education": 1500.0, "empiricism": 1400.0, "central_banking": 1200.0,
		"stock_exchange": 1100.0, "medicine": 1200.0, "quinine": 1000.0,
		"malaria_prevention": 1300.0, "line_infantry": 1000.0, "rifling": 1100.0,
		"steam_navy": 900.0, "general_staff": 900.0,
	}
	var best_tech := ""
	var best_score := -1e9
	for tid_v in Data.TECHS:
		var tid: String = str(tid_v)
		if tid in sim.completed_tech or not sim.tech_prereqs_met(tid):
			continue
		var tspec: Dictionary = Data.TECHS[tid]
		var era_v: int = int(tspec.get("era", 1))
		var eff_c: float = maxf(1.0, sim.tech_effective_cost(tid))
		var spread_frac: float = float(sim.tech_spread_progress.get(tid, 0.0)) / eff_c
		var sc: float = -float(era_v) * 10000.0 + float(PRIO.get(tid, 0.0)) + spread_frac * 1200.0 - eff_c * 0.12
		if sc > best_score:
			best_score = sc
			best_tech = tid
	if best_tech != "":
		sim.click_research(best_tech)


static func _obs_choose_event(sim) -> void:
	var eid: String = str(sim.active_event.get("id", ""))
	var cat: String = str(sim.active_event.get("category", ""))
	var has_c: bool = str(sim.active_event.get("c", "")) != ""
	var max_opt: int = 3 if has_c else 2
	var rad_ratio: float = sim.radicals / maxf(10000.0, sim.population * 1000000.0)
	var opt: int = 0
	if eid == "credit_investment_invited":
		opt = 1 if (sim.is_recognized() and sim.treasury > 180000.0) else 0
	elif eid == "grain_price_spike":
		var gr_px: float = float(sim.goods.get("grain", {}).get("price", 20.0)) / maxf(1.0, float(sim.goods.get("grain", {}).get("base", 20.0)))
		opt = 1 if gr_px < 1.15 else (2 if (has_c and sim.treasury > 60000.0) else 0)
	elif eid == "strike_wave":
		opt = 0 if rad_ratio > 0.12 else (1 if sim.active_law_in_group("economic_system") == "investment" else (2 if (has_c and sim.authority >= 25.0) else 0))
	elif cat in ["law_advance", "law_debate", "law_stall"]:
		if sim.treasury < 30000.0 and has_c:
			opt = 2 if sim.authority >= 20.0 else 1
		elif sim.authority < 25.0:
			opt = 2 if (has_c and sim.treasury >= 45000.0) else 1
		else:
			opt = 0
	elif cat == "election":
		opt = 1 if (rad_ratio > 0.10 or sim.treasury < 25000.0) else 0
	else:
		if sim.treasury < 25000.0:
			opt = 2 if has_c else 1
		elif rad_ratio > 0.10:
			opt = 0
		else:
			opt = 0
	sim.choose_event(clampi(opt, 0, max_opt - 1))


static func _obs_tick_strategy(sim, is_rec: bool) -> void:
	const DEC_PRIO := [
		"gain_recognition", "zollverein_pact", "charter_meiji_oath",
		"abolish_serfdom", "pacific_railway", "metric_system_reform",
		"establish_gold_standard", "transoceanic_telegraph", "world_fair",
		"imperial_crown", "build_suez", "build_panama",
	]
	for did in DEC_PRIO:
		if did in sim.completed_decisions:
			continue
		var dspec: Dictionary = {}
		for dv in Data.DECISIONS:
			if str(dv.get("id", "")) == did:
				dspec = dv
				break
		if dspec.is_empty():
			continue
		var d_countries: Array = dspec.get("countries", [])
		var d_elig: bool = ("ALL" in d_countries) or (sim.player in d_countries) or (("UNRECOGNIZED" in d_countries) and not sim.is_decentralized() and not is_rec)
		if not d_elig:
			continue
		var req_dt: String = str(dspec.get("tech", ""))
		if req_dt != "" and not (req_dt in sim.completed_tech):
			continue
		if did == "gain_recognition" and (sim.prestige < 60 or sim.industry_levels() < 6 or sim.army < 20):
			continue
		var cm: float = float(dspec.get("cost_money", 0.0))
		var ca: float = float(dspec.get("cost_auth", 0.0))
		if sim.treasury >= cm + 120000.0 and sim.authority >= ca + 15.0:
			if sim.enact_decision(did):
				break

	if sim.companies.size() < sim.max_companies() and sim.treasury > 160000.0:
		var best_cid := ""
		var best_clv := 0
		for cid_v in Data.COMPANIES:
			var cid_s: String = str(cid_v)
			if cid_s in sim.companies or not sim.is_company_available_for(cid_s, sim.player):
				continue
			var cspec: Dictionary = Data.COMPANIES[cid_v]
			var tot_lv: int = sim.building_count(str(cspec.get("building", "")))
			if tot_lv >= int(cspec.get("threshold", 2)):
				var sc_c: int = tot_lv + (100 if sim.is_company_historical_for(cid_s, sim.player) else 0)
				if sc_c > best_clv:
					best_clv = sc_c
					best_cid = cid_s
		if best_cid != "":
			sim.establish_company(best_cid)

	if is_rec and ("monetary_standard" in sim.completed_tech) and sim.monetary_standard != "gold_standard" and sim.authority >= 40.0 and sim.gold_reserve >= sim.reserve_target * 0.65:
		sim.set_monetary_standard("gold_standard")


static func _obs_tick_colonization(sim) -> void:
	# 与世界 AI 同口径：每季主动宣告有价值的殖民战略区利益，使观察者模式与 AI 拥有同等殖民触达范围
	if (sim.week == 1 or posmod(sim.week, 13) == 4) and sim.active_colonial_law() != "" and sim.declared_interests.size() < sim.max_declared_interests():
		var has_q_i: bool = ("quinine" in sim.completed_tech) or ("malaria_prevention" in sim.completed_tech)
		var has_mp_i: bool = "malaria_prevention" in sim.completed_tech
		var best_sr := ""
		var best_sr_sc := -1e9
		for need_v in sim.colonizable_regions_needing_interest():
			var nd: Dictionary = need_v
			var nrid: String = str(nd.get("id", ""))
			var nsr: String = str(nd.get("sr", ""))
			if nsr == "" or str(nd.get("sr_status", "")) != "none":
				continue
			var nmt: int = int(nd.get("malaria_tier", sim.region_malaria_tier(nrid)))
			if nmt == 2 and not has_mp_i:
				continue
			if nmt == 1 and not has_q_i:
				continue
			var n_adj: bool = str(nd.get("reach", "")) == "陆邻"
			var ngw: float = DiplomacyEngine.ai_colonial_geo_weight(sim, sim.player, nrid, n_adj)
			if ngw <= 0.15 and not n_adj:
				continue
			var nsc: float = float(nd.get("pop", 0.3)) * ngw + (8.0 if n_adj else 0.0)
			if nsc > best_sr_sc:
				best_sr_sc = nsc
				best_sr = nsr
		if best_sr != "":
			sim.declare_interest(best_sr)
	# 集中殖民成长池，避免同时铺开 5 处殖民地导致单点速度被严重稀释而长期无法完结
	var max_cols: int = 3 if int(sim.institution_levels.get("colonial", 0)) >= 4 else 2
	if sim.active_colonial_law() == "" or sim.colonies.size() >= max_cols or sim.treasury <= 15000.0 or sim.influence < 12.0:
		return
	var contested_ai: Dictionary = {}
	for l_cid_k in sim.ai_ledgers.keys():
		var l_cols: Dictionary = DiplomacyEngine._diplo_view(sim, str(l_cid_k)).get("colonies", {})
		for l_rk in l_cols.keys():
			contested_ai[str(l_rk)] = true
	var has_q: bool = ("quinine" in sim.completed_tech) or ("malaria_prevention" in sim.completed_tech)
	var has_mp: bool = "malaria_prevention" in sim.completed_tech
	var best_col_rid := ""
	var best_col_sc := -1e9
	for cand_v in sim.colonizable_regions():
		var cand: Dictionary = cand_v
		var rid_c: String = str(cand.get("id", ""))
		var mt: int = int(cand.get("malaria_tier", sim.region_malaria_tier(rid_c)))
		if mt == 2 and not has_mp:
			continue
		if mt == 1 and not has_q:
			continue
		var is_land_adj: bool = str(cand.get("reach", "")) == "陆邻"
		var geo_w: float = DiplomacyEngine.ai_colonial_geo_weight(sim, sim.player, rid_c, is_land_adj)
		if geo_w <= 0.12 and not is_land_adj:
			continue
		var contest_pref: float = 0.28 if contested_ai.has(rid_c) else 1.0
		var sc_col: float = (float(cand.get("pop", 0.3)) * geo_w + (8.0 if is_land_adj else 0.0)) * contest_pref
		if sc_col > best_col_sc:
			best_col_sc = sc_col
			best_col_rid = rid_c
	if best_col_rid != "":
		sim.start_colonization(best_col_rid)


static func _obs_tick_war(sim) -> void:
	if sim.conflict == null or sim.conflict.state.is_empty():
		return
	var phase: String = str(sim.conflict.state.get("phase", ""))
	var target: String = str(sim.conflict.state.get("target", ""))
	var goal_rid: String = str(sim.conflict.state.get("goal_region", ""))
	if not bool(sim.conflict.state.get("mobilized", false)):
		sim.mobilize()
	if phase == "settlement":
		sim.sign_war_treaty()
		return
	# 谈判阶段主动游说中立/友好列强参战（与 AI _try_ai_sway_play 对齐）
	if phase == "negotiation" and sim.play_allies.size() < 2 and float(sim.influence) >= 20.0:
		var best_sway := ""
		var best_sway_sc := 15.0
		for cand_s in DiplomacyEngine._ai_actors(sim):
			var cs: String = str(cand_s)
			if cs == sim.player or cs == target or cs in sim.play_allies or cs in sim.play_def_allies:
				continue
			if int(sim.relations.get(cs, 0)) >= 20 and DiplomacyEngine.ai_relation(sim, cs, target) <= -15:
				var sw_sc: float = float(int(sim.relations.get(cs, 0)) - DiplomacyEngine.ai_relation(sim, cs, target))
				if sw_sc > best_sway_sc:
					best_sway_sc = sw_sc
					best_sway = cs
		if best_sway != "":
			DiplomacyEngine.sway_play_ally(sim, best_sway)
	# 达到执行战争目标条件时主动强制兑现和约（与 AI 获胜结算对齐）
	if phase == "war" and sim.conflict.can_enforce():
		var enf: Dictionary = sim.enforce_goal()
		if bool(enf.get("success", false)):
			return
	if target == "" or not sim.countries.has(target):
		return
	var land_war: bool = sim.borders_country(target)
	var own_p: float = DiplomacyEngine._ai_theater_power(sim, sim.player, land_war)
	var ene_p: float = DiplomacyEngine._ai_theater_power(sim, target, land_war)
	var stronger: bool = own_p >= ene_p * 0.95
	sim.set_stance("offensive" if stronger else "defensive")
	if sim.navy >= 10:
		sim.set_blockade(true)
	var c_wk: int = int(sim.conflict.state.get("week", 0))
	var should_reissue_orders: bool = (c_wk <= 2 or sim.week % 4 == 0)
	if not should_reissue_orders:
		return
	# 识别前线与目标州：陆邻战调往边境前线，跨海战优先调往沿海目标州执行海上登陆，避免无意义的跨大陆陆路寻路
	var enemy_regions: Dictionary = {}
	for rid_e in sim.owners:
		if str(sim.owners[rid_e]) == target:
			enemy_regions[str(rid_e)] = true
	var friendlies: Array = MilitaryEngine._supply_friendlies(sim)
	var fronts: Array = []
	var goal_coastal: bool = goal_rid != "" and bool(sim.regions_meta.get(goal_rid, {}).get("coastal", false))
	if land_war:
		fronts = MilitaryEngine._frontline_regions(sim, target, 4)
		if fronts.is_empty() and goal_rid != "" and sim.regions_meta.has(goal_rid):
			fronts = [goal_rid]
	else:
		if goal_coastal:
			fronts = [goal_rid]
		else:
			for rid_ec in enemy_regions:
				if bool(sim.regions_meta.get(rid_ec, {}).get("coastal", false)):
					fronts.append(rid_ec)
					if fronts.size() >= 2:
						break
	var desired_posture: String = "advance" if stronger else "defend"
	var sea_cap: int = 6 + int(sim.navy) * 2
	for i in range(sim.armies.size()):
		var a: Dictionary = sim.armies[i]
		var aid: String = str(a.get("id", ""))
		if aid == "":
			continue
		if str(a.get("posture", "")) != desired_posture:
			MilitaryEngine.set_army_posture(sim, aid, desired_posture)
		if not fronts.is_empty() and Array(a.get("path", [])).is_empty():
			var cur_r: String = str(a.get("state", ""))
			if MilitaryEngine._army_at_front(sim, cur_r, enemy_regions, friendlies):
				continue
			if not land_war:
				var u_d: Dictionary = a.get("units", {})
				var bn: int = int(u_d.get("infantry", 0)) + int(u_d.get("artillery", 0)) + int(u_d.get("cavalry", 0))
				if int(sim.navy) <= 0 or bn > sea_cap:
					continue
			var dest_r: String = str(fronts[i % fronts.size()])
			if cur_r != dest_r:
				if not land_war and not sim.fleets.is_empty():
					var esc_fid: String = str(sim.fleets[i % sim.fleets.size()].get("id", ""))
					MilitaryEngine.launch_naval_invasion(sim, aid, esc_fid, dest_r)
				else:
					MilitaryEngine.march_army(sim, aid, dest_r)
	# 跨海或沿海战争自动调度舰队执行两栖护航登陆与港口封锁
	if not sim.fleets.is_empty():
		var inv_dest: String = str(fronts[0]) if (not land_war and not fronts.is_empty()) else (goal_rid if goal_coastal else MilitaryEngine.pick_enemy_coastal_target(sim, target))
		var tgt_node: String = MilitaryEngine.nearest_sea_node(sim, inv_dest) if inv_dest != "" else (MilitaryEngine.nearest_sea_node(sim, goal_rid) if goal_rid != "" else "")
		if tgt_node == "":
			var cap_t: String = str(sim.countries.get(target, {}).get("default_region", ""))
			if cap_t != "":
				tgt_node = MilitaryEngine.nearest_sea_node(sim, cap_t)
		var any_sea_march := false
		for a_sm in sim.armies:
			if bool(a_sm.get("by_sea", false)) or str(a_sm.get("amphibious_target", "")) != "":
				any_sea_march = true
				break
		if tgt_node != "":
			for fi in range(sim.fleets.size()):
				var f: Dictionary = sim.fleets[fi]
				var fid: String = str(f.get("id", ""))
				if fid == "":
					continue
				var need_inv_mis: bool = (not land_war) and inv_dest != "" and (fi == 0 and any_sea_march or fi >= 1)
				var want_mission: String = "naval_invasion" if need_inv_mis else "blockade"
				var cur_m: String = str(f.get("mission", ""))
				var cur_tn: String = str(f.get("target_node", f.get("node", "")))
				if cur_m != want_mission or (cur_tn != tgt_node and Array(f.get("path", [])).is_empty()):
					MilitaryEngine.order_fleet(sim, fid, tgt_node, want_mission, inv_dest if want_mission == "naval_invasion" else "")


static func tick_observer_ai(sim) -> void:
	if not sim.observer_mode:
		return
	sim._defer_recalc = true
	sim._deferred_recalc_dirty = false
	sim._deferred_recalc_ranks = false
	# 1. 自动处置阻塞型交互事件、内战危机与待签和约
	if not sim.active_event.is_empty():
		_obs_choose_event(sim)
	if sim.civil_war_crisis is Dictionary and bool(sim.civil_war_crisis.get("pending_choice", false)):
		# "compromise" 不是合法选择（resolve_civil_war_crisis 只认
		# concede/switch_sides，其余落入 suppress→内战）：观察者 AI 默认让步，
		# 避免每场 AI 危机都自动升级为内战。
		sim.resolve_civil_war_crisis("concede")
	if not sim.pending_treaty.is_empty():
		var wt: Dictionary = sim.sign_war_treaty()
		if not bool(wt.get("success", false)):
			sim.pending_treaty = {}
	# 2. 冲突/外交博弈期自动动员、前线陆海军调度、强制执行目标与签约
	if not sim.conflict.state.is_empty():
		_obs_tick_war(sim)
	# 3. 科技科研空闲时择优接续高价值时代科技（兼顾传播进度加成）
	if sim.research == "":
		_obs_pick_research(sim)
	# 4. 财政税率、消费税与俸禄、私有化、建造容量、错峰调度外交宣战/并合/决议/生产方式/行政与殖民
	var gdp_m: float = sim.gdp / 1000000.0
	var is_rec: bool = sim.is_recognized()
	_obs_tick_fiscal(sim, is_rec, gdp_m)
	_obs_tick_privatize(sim)
	_obs_tick_construction(sim, is_rec, gdp_m)
	if sim.week == 1 or sim.week % 4 == 0:
		_obs_tick_colonization(sim)
	if sim.week % 4 == 2:
		_obs_tick_pms(sim)
	var q_mod: int = posmod(sim.week, 13)
	if q_mod == 1:
		DiplomacyEngine.tick_observer_diplomacy(sim)
	elif q_mod == 3:
		_obs_tick_strategy(sim, is_rec)
	elif q_mod == 7:
		_obs_tick_market_and_finance(sim)
	if sim.week > 0 and posmod(sim.week, 8) == 5:
		_obs_tick_institutions_and_military(sim, is_rec, gdp_m)
	# 5. 单向渐进、含冷却锁定的非反复立法 AI
	_obs_tick_reforms(sim, is_rec)
	sim._defer_recalc = false
	if sim._deferred_recalc_dirty:
		var do_ranks: bool = bool(sim._deferred_recalc_ranks)
		sim._deferred_recalc_dirty = false
		sim._deferred_recalc_ranks = false
		sim.recalculate(false, do_ranks)


static func _obs_tick_privatize(sim) -> void:
	if sim.week % 2 != 0 or sim.investment_pool <= 18000.0:
		return
	var econ_law: String = sim.active_law_in_group("economic_system")
	if not (econ_law in ["investment", "interventionism"]):
		return
	var max_priv: int = 4 if econ_law == "investment" else 2
	const NON_PRIV := {
		"government_admin": true, "construction": true, "port": true,
		"university": true, "barracks": true, "naval_base": true,
		"conscription_center": true, "urban_center": true,
		"manor_house": true, "financial_district": true, "skyscraper": true,
	}
	var done: int = 0
	for rid_v in sim.buildings:
		var rid: String = str(rid_v)
		if str(sim.owners.get(rid, "")) != sim.player:
			continue
		var bmap: Dictionary = sim.buildings[rid_v]
		var pmap: Dictionary = sim.private_levels.get(rid, {})
		var fmap: Dictionary = sim.foreign_capital.get(rid, {})
		for bid_v in bmap:
			var bid: String = str(bid_v)
			if NON_PRIV.has(bid):
				continue
			if bool(Data.BUILDINGS.get(bid, {}).get("monument", false)):
				continue
			var total_lv: int = int(bmap[bid_v])
			var fc_sum: int = 0
			var fc_owners: Dictionary = fmap.get(bid, {})
			for fc_v in fc_owners.values():
				fc_sum += int(fc_v)
			var state_lv: int = total_lv - int(pmap.get(bid, 0)) - fc_sum
			if state_lv <= 0:
				continue
			if sim.privatize(rid, bid):
				done += 1
				if done >= max_priv or sim.investment_pool <= 10000.0:
					return


static func _obs_tick_fiscal(sim, is_rec: bool, gdp_m: float = 10.0) -> void:
	if sim.week % 4 != 0:
		return
	var flush_trs: float = maxf(320000.0, sim.gdp * 0.030)
	var low_trs: float = maxf(40000.0, sim.gdp * 0.005)
	var target_cp: float = _obs_target_cp(sim, is_rec, gdp_m)
	var cp_ready: bool = sim.construction_points >= target_cp * 0.90
	# 工业化爬坡期维持中位税率（避免过早降税流失建厂资金，也避免无谓加税压伤居民生活水平与消费）
	var min_tax: int = 1 if cp_ready else 2
	var max_wage: int = 4 if (is_rec and cp_ready) else 3
	var dirty: bool = false
	if cp_ready and sim.treasury > flush_trs and sim.balance > maxf(1200.0, sim.income * 0.04):
		if not sim.consumption_taxes.is_empty():
			for cg in sim.consumption_taxes.duplicate():
				sim.set_consumption_tax(str(cg), false)
		if sim.tax_level > min_tax or (sim.treasury > maxf(650000.0, sim.gdp * 0.06) and sim.tax_level > 0):
			sim.tax_level -= 1
			dirty = true
		if sim.gov_wage_level < max_wage:
			sim.set_gov_wage_level(sim.gov_wage_level + 1)
		if sim.mil_wage_level < max_wage:
			sim.set_mil_wage_level(sim.mil_wage_level + 1)
	elif (not cp_ready and sim.treasury < flush_trs * 0.35 and sim.balance < sim.income * 0.02 and sim.tax_level < min_tax):
		sim.tax_level += 1
		dirty = true
	elif sim.treasury < low_trs and sim.balance < -sim.income * 0.04:
		if sim.gov_wage_level > 2:
			sim.set_gov_wage_level(sim.gov_wage_level - 1)
		if sim.mil_wage_level > 2:
			sim.set_mil_wage_level(sim.mil_wage_level - 1)
		var max_tax: int = 4 if sim.treasury < -sim.credit_limit * 0.12 else 3
		if sim.tax_level < max_tax:
			sim.tax_level += 1
			dirty = true
	if dirty:
		sim.recalculate()


