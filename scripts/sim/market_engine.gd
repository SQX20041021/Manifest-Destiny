extends RefCounted
## Weekly market equilibrium, infrastructure access, trade clearance, and national budget calculations.

const Data = preload("res://scripts/game_data.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const ForexEngine = preload("res://scripts/sim/forex_engine.gd")
const NationalitiesEngine = preload("res://scripts/sim/nationalities_engine.gd")
const ProvinceAtlas = preload("res://scripts/data/province_atlas.gd")

const _MINE_BUILDINGS := ["coal", "iron", "copper", "lead_mine", "sulfur_mine", "gold_fields", "gold_mine", "silver_mine"]
const _FARM_BUILDINGS := [
	"farm", "rice_farm", "maize_farm", "millet_farm", "rye_farm", "ranch",
	"coffee_plantation", "tea_plantation", "sugar_plantation", "tobacco_plantation",
	"cotton", "silk_plantation", "vineyard", "orchard", "dye_plantation",
	"rubber_plantation", "opium_plantation", "banana_plantation",
]
const _COLONIAL_EXTRACT_BUILDINGS := [
	"coffee_plantation", "tea_plantation", "sugar_plantation", "tobacco_plantation",
	"cotton", "rubber_plantation", "opium_plantation", "banana_plantation",
	"coal", "iron", "copper", "gold_fields", "gold_mine", "silver_mine",
]
const _LUXURY_SOFT_GOODS := {
	"wine": true, "tea": true, "coffee": true, "opium": true, "fine_art": true,
	"porcelain": true, "silk": true, "tobacco": true, "sugar": true, "groceries": true, "fruit": true,
}
const _PRIORITY_RELIEF_GOODS := {
	"grain": true, "clothes": true, "wood": true, "fabric": true, "coal": true,
	"iron": true, "copper": true, "tools": true, "sulfur": true, "lead": true,
	"rubber": true, "oil": true, "fertilizer": true,
}

static var _good_keys: Array[String] = []
static var _good_index: Dictionary = {}
static var _static_world_reg_cache: Dictionary = {}
static var _market_conn_cache_key: String = ""
static var _market_conn_cache_res: Dictionary = {}


const _PRE_INVENTION_GATED := {
	"automobiles": {"tech": ["combustion_engine", "conveyor_assembly"], "blds": ["auto_factory"], "era_week": 99999},
	"radios": {"tech": ["radio"], "blds": ["electrics_factory", "electrics_industry"], "era_week": 99999},
	"telephones": {"tech": ["telephone", "electricity"], "blds": ["electrics_factory", "electrics_industry"], "era_week": 99999},
	"electricity": {"tech": ["electricity"], "blds": ["power_plant"], "era_week": 99999},
	"rubber": {"tech": ["rubber_mastication", "vulcanization", "electricity"], "blds": ["rubber_plantation"], "era_week": 1820},
	"oil": {"tech": ["pumpjacks", "electricity"], "blds": ["oil_well", "whaling"], "era_week": 1600},
}


static func is_good_invented(sim, gk: String) -> bool:
	if not _PRE_INVENTION_GATED.has(gk):
		return true
	var gate: Dictionary = _PRE_INVENTION_GATED[gk]
	for t in gate.get("tech", []):
		if str(t) in sim.completed_tech:
			return true
	for b in gate.get("blds", []):
		if sim.building_count(str(b)) > 0:
			return true
	for r_v in sim.buildings.values():
		if r_v is Dictionary:
			for b2 in gate.get("blds", []):
				if int(r_v.get(str(b2), 0)) > 0:
					return true
	if int(sim.week) >= int(gate.get("era_week", 99999)):
		return true
	var gs: Dictionary = sim.goods.get(gk, {}) if sim.goods is Dictionary else {}
	if float(gs.get("world_supply", 0.0)) > 0.05 or float(gs.get("supply", 0.0)) > 0.05:
		return true
	return false


static func evaluate_canal_tolls(sim, world_trade_scale: float) -> Dictionary:
	var p_income: float = 0.0
	var breakdown: Array = []
	for spec_v in Data.CANALS:
		var spec: Dictionary = spec_v
		var cid_c: String = str(spec.get("id", ""))
		var dec_id: String = str(spec.get("decision", ""))
		var is_open: bool = dec_id in sim.completed_decisions
		var cap_s: float = float(spec.get("scale_cap", 1.8))
		var total_toll: float = float(spec.get("base_toll", 2000.0)) * clampf(world_trade_scale, 0.85, cap_s)
		var unique_owners: Array[String] = []
		var ep_list: Array = Array(spec.get("endpoints", []))
		if bool(spec.get("split_by_parent", false)) and not ep_list.is_empty():
			var ps_id: String = str(ep_list[0])
			for rid_v in sim.regions_meta:
				var rid_s: String = str(rid_v)
				if rid_s == ps_id or str(sim.regions_meta[rid_s].get("parent_state", "")) == ps_id:
					var ow_s: String = str(sim.owners.get(rid_s, ""))
					if ow_s != "" and not (ow_s in unique_owners):
						unique_owners.append(ow_s)
		else:
			for ep_v in ep_list:
				var ow_e: String = str(sim.owners.get(str(ep_v), ""))
				if ow_e != "" and not (ow_e in unique_owners):
					unique_owners.append(ow_e)
		# Each unique endpoint sovereign receives equal share (1/N); 1 country holding both ends gets 1.0x (never 2x!)
		var n_own: int = unique_owners.size()
		var share_each: float = (1.0 / float(n_own)) if n_own > 0 else 0.0
		var p_share: float = share_each if (str(sim.player) in unique_owners) else 0.0
		var p_earn: float = (total_toll * p_share) if is_open else 0.0
		p_income += p_earn
		if is_open and n_own > 0:
			for ow_c in unique_owners:
				if ow_c != str(sim.player) and sim.ai_ledgers is Dictionary:
					if sim.ai_ledgers.has(ow_c) and sim.ai_ledgers[ow_c] is Dictionary:
						sim.ai_ledgers[ow_c]["canal_toll"] = total_toll * share_each
		breakdown.append({
			"id": cid_c,
			"name": str(spec.get("name", cid_c)),
			"open": is_open,
			"total_toll": roundf(total_toll),
			"owners": unique_owners,
			"player_share": p_share,
			"player_income": roundf(p_earn),
		})
	return {"player_income": p_income, "breakdown": breakdown}


static func _ensure_good_tables() -> void:
	if not _good_keys.is_empty():
		return
	_good_keys.clear()
	for g in Data.GOODS:
		_good_index[str(g)] = _good_keys.size()
		_good_keys.append(str(g))


static func method_inputs(sim, region_id: String, building_id: String) -> Dictionary:
	var inputs: Dictionary = {}
	var pm: String = sim.production_methods.get(region_id, {}).get(building_id, "basic")
	var pm_info: Dictionary = Data.sector_pm_info(building_id, pm)
	var in_mult: float = float(pm_info.get("in_mult", 1.0))
	var base_in: Dictionary = Data.BUILDINGS[building_id].input
	for g in base_in:
		inputs[g] = float(base_in[g]) * in_mult
	var extra: Dictionary = pm_info.get("extra", {})
	if not extra.is_empty():
		for eg in extra:
			inputs[eg] = inputs.get(eg, 0.0) + float(extra[eg])
	elif pm == "steam":
		inputs["coal"] = inputs.get("coal", 0.0) + 5.0
	elif pm == "electric":
		inputs["coal"] = inputs.get("coal", 0.0) + 2.0
		inputs["electricity"] = inputs.get("electricity", 0.0) + 4.5
		if Data.BUILDINGS[building_id].group == "工业":
			inputs["copper"] = inputs.get("copper", 0.0) + 1.5
	elif pm == "assembly":
		inputs["coal"] = inputs.get("coal", 0.0) + 2.5
		inputs["electricity"] = inputs.get("electricity", 0.0) + 7.5
		inputs["steel"] = inputs.get("steel", 0.0) + 3.5
		if Data.BUILDINGS[building_id].group == "工业":
			inputs["copper"] = inputs.get("copper", 0.0) + 2.0
	return inputs


static func method_output(sim, region_id: String, building_id: String) -> Dictionary:
	var outputs: Dictionary = Data.BUILDINGS[building_id].out.duplicate()
	var pm: String = sim.production_methods.get(region_id, {}).get(building_id, "basic")
	var pm_info: Dictionary = Data.sector_pm_info(building_id, pm)
	var mult: float = float(pm_info.get("out_mult", 1.0))
	if mult != 1.0:
		for good in outputs:
			outputs[good] *= mult
	return outputs


static var _topo_cache: Dictionary = {}
static var _last_trade_fp: Dictionary = {}
static var _world_mkt_cache: Dictionary = {}
static var _world_country_io_cache: Dictionary = {}
static var _world_need_goods: Array = []


static func _apply_market_eq(sim_goods: Dictionary, m_res: Dictionary) -> void:
	var eq_sup: PackedFloat64Array = m_res.get("supply", PackedFloat64Array())
	var eq_dem: PackedFloat64Array = m_res.get("demand", PackedFloat64Array())
	var eq_pri: PackedFloat64Array = m_res.get("prices", PackedFloat64Array())
	var eq_ful: PackedFloat64Array = m_res.get("fulfill", PackedFloat64Array())
	for g_idx in range(_good_keys.size()):
		var gk: String = _good_keys[g_idx]
		if g_idx < eq_sup.size():
			sim_goods[gk].supply = float(eq_sup[g_idx])
		if g_idx < eq_dem.size():
			sim_goods[gk].demand = float(eq_dem[g_idx])
		if g_idx < eq_pri.size():
			sim_goods[gk].price = float(eq_pri[g_idx])
			sim_goods[gk].change = (sim_goods[gk].price / maxf(1.0, sim_goods[gk].base) - 1.0) * 100.0
		if g_idx < eq_ful.size():
			sim_goods[gk]["fulfillment"] = float(eq_ful[g_idx])


static func recalculate(sim, update_shortage: bool = false) -> void:
	var sim_goods: Dictionary = {}
	for key in Data.GOODS:
		var item: Dictionary = Data.GOODS[key].duplicate()
		item.supply = 0.0
		item.demand = item.need * sim.population
		item.world_price = item.base
		item.price = item.base
		sim_goods[key] = item
	sim.goods = sim_goods

	var jobs_total: int = 0
	var trade_cap: float = 20.0
	var admin_levels: float = 0.0
	var university_levels: float = 0.0

	var has_mech: bool = "mechanization" in sim.completed_tech
	var has_elec: bool = "electricity" in sim.completed_tech
	var has_chem: bool = "chemistry" in sim.completed_tech
	var has_phone: bool = "telephone" in sim.completed_tech
	var free_trade: bool = "free_trade" in sim.passed_laws
	var tech_prod: float = (1.10 if has_mech else 1.0) * (1.06 if has_elec else 1.0) * (1.05 if has_chem else 1.0)
	if "atmospheric_engine" in sim.completed_tech:
		tech_prod *= 1.04
	if "bessemer" in sim.completed_tech:
		tech_prod *= 1.04
	if "combustion_engine" in sim.completed_tech:
		tech_prod *= 1.05
	if "rotary_valve_engine" in sim.completed_tech:
		tech_prod *= 1.035
	if "rubber_vulcanization" in sim.completed_tech:
		tech_prod *= 1.03
	if "arc_process" in sim.completed_tech:
		tech_prod *= 1.04
	if "land_reform" in sim.passed_laws:
		tech_prod *= 1.03
	if "homestead_act" in sim.passed_laws:
		# 宅地法：垦户自营农庄带来的农业/轻工产出增益
		tech_prod *= 1.03
	# 科技树通用产出加成（车床、平炉、流水线等逐项累积，高位收敛至拟真 19 世纪全要素生产率斜率）
	var ind_m: float = sim.tech_mod("ind") * 0.65
	tech_prod *= 1.0 + minf(0.18, ind_m) + maxf(0.0, ind_m - 0.18) * 0.45
	var oc_prod: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
	var opium_lvl: float = clampf(float(oc_prod.get("addiction_level", 0.0)), 0.0, 1.0)
	if opium_lvl > 0.0:
		tech_prod *= (1.0 - 0.12 * opium_lvl)
	var has_dynamite: bool = "dynamite" in sim.completed_tech

	var mapi: float = 0.78
	if "stock_exchange" in sim.completed_tech:
		mapi += 0.04
	if "railways" in sim.completed_tech:
		mapi += 0.04
	if has_phone:
		mapi += 0.04
	if "mass_communication" in sim.completed_tech:
		mapi += 0.04
	if free_trade:
		mapi += 0.04
	if "traditionalism" in sim.passed_laws:
		mapi -= 0.10
	if "market_unification" in sim.power_bloc.get("principles", []):
		var mu_lv: int = int(sim.bloc_principle_level("market_unification")) if sim.has_method("bloc_principle_level") else 1
		if mu_lv >= 2:
			mapi += 0.02 * float(mu_lv - 1)
	sim.mapi_score = clampf(mapi, 0.65, 0.98)
	var comp_mults: Dictionary = {}
	for company in sim.companies:
		if not Data.COMPANIES.has(company):
			continue
		var spec_b: String = Data.COMPANIES[company].building
		var prosp: float = float(sim.company_prosperity.get(company, 30.0))
		var ch_id: String = str(sim.company_charters.get(company, ""))
		var ch_bonus: float = float(Data.COMPANY_CHARTERS.get(ch_id, {}).get("output", 0.0))
		comp_mults[spec_b] = comp_mults.get(spec_b, 1.0) * (1.10 + clampf(prosp / 100.0, 0.0, 1.0) * 0.12 + ch_bonus)

	sim.market_access = {}
	sim.isolated_regions = {}
	sim.market_connection_mode = {}
	# 本周贸易流由此重算（上周成交流已由 _settle_week 在周界快照到 trade_flows_prev）。
	# 注意：不得在此处改写 trade_flows_prev——UI 预览会随时触发 recalculate，
	# 在此快照会破坏结算幂等性（连续两次 recalculate 会用第一次的空输出覆盖快照）。
	sim.trade_flows = {}

	var conn_info: Dictionary = _compute_market_connected_regions(sim)
	var connected_regs: Dictionary = conn_info.get("connected", {})
	var overseas_regs: Dictionary = conn_info.get("overseas", {})
	var mkt_cap_rid: String = str(conn_info.get("market_capital", sim.market_capital_region() if sim.has_method("market_capital_region") else sim.capital_region()))
	var convoy_ratio: float = 1.0
	if sim.convoys_used > sim.convoys and sim.convoys_used > 1.0:
		convoy_ratio = clampf(sim.convoys / maxf(sim.convoys_used, 1.0), 0.15, 1.0)

	# Single pass over buildings: compute infra/jobs/capacities and market access
	for region_id in sim.buildings:
		var bmap: Dictionary = sim.buildings[region_id]
		var pmap_r: Dictionary = sim.production_methods.get(region_id, {})
		var r_tmods: Dictionary = Data.region_trait_mods(sim.regions_meta.get(region_id, {}), str(region_id))
		var infra: float = 10.0
		var usage: float = 0.0
		for building_id in bmap:
			var count: int = bmap[building_id]
			if count <= 0:
				continue
			var bspec_r: Dictionary = Data.BUILDINGS[building_id]
			var pm_r: String = str(pmap_r.get(building_id, "basic"))
			var pm_out_r: float = float(Data.sector_pm_info(str(building_id), pm_r).get("out_mult", 1.0))
			jobs_total += count * int(bspec_r.jobs)
			usage += float(count) * 2.0
			match building_id:
				"rail":
					infra += 25.0 * float(count) * pm_out_r
				"port":
					infra += 10.0 * float(count) * pm_out_r
				"trade_center":
					var tc_tp: float = sim.economy_of_scale_mult(count) * (1.0 + float(r_tmods.get("maritime_tp", 0.0)))
					trade_cap += 40.0 * float(count) * tc_tp * pm_out_r
				"government_admin":
					admin_levels += float(count) * pm_out_r
				"university":
					university_levels += float(count) * pm_out_r

		if not connected_regs.has(region_id):
			sim.isolated_regions[region_id] = true
			sim.market_access[region_id] = 0.0
			sim.market_connection_mode[region_id] = "isolated"
			continue

		if region_id == mkt_cap_rid:
			sim.market_connection_mode[region_id] = "capital"
		elif overseas_regs.has(region_id):
			sim.market_connection_mode[region_id] = "sea"
		else:
			sim.market_connection_mode[region_id] = "land"

		infra = maxf(2.0, infra + float(r_tmods.get("infra", 0.0)))
		var base_access: float = clampf(infra / maxf(usage, 1.0), 0.6, 1.0)
		var mapi_blend: float = lerpf(sim.mapi_score, 1.0, 0.60 if bmap.get("rail", 0) > 0 else 0.15)
		var access: float = clampf(base_access * mapi_blend + float(r_tmods.get("mapi", 0.0)), 0.55, 1.0)
		if has_phone:
			access = minf(1.0, access * 1.1)
		if "road_maintenance" in sim.region_decrees.get(region_id, []):
			access = minf(1.0, access * 1.12)
		if overseas_regs.has(region_id) and convoy_ratio < 1.0:
			access *= convoy_ratio
		sim.market_access[region_id] = access

	sim.jobs = jobs_total
	var bur_wage_mult: float = 1.0 + float(sim.gov_wage_spec().get("bur_mod", 0.0))
	sim.bureaucracy = (85.0 + float(admin_levels) * 35.0 + (30.0 if "civil_service" in sim.passed_laws else 0.0) + (18.0 if "elected_bureaucrats" in sim.passed_laws else 0.0) + (25.0 if has_phone else 0.0) + sim.tech_mod("admin") * 30.0) * bur_wage_mult
	var b_upkeep := 0.0
	for lid in sim.passed_laws:
		b_upkeep += float(Data.LAWS.get(str(lid), {}).get("inst_cost", 0.0))
	for inst_id in sim.institution_levels:
		var lvl: int = int(sim.institution_levels.get(inst_id, 0))
		if lvl > 0:
			b_upkeep += float(lvl) * float(Data.INSTITUTIONS.get(inst_id, {}).get("cost", 10.0))
	sim.bureaucracy_upkeep = b_upkeep
	var base_waste: float = 0.0
	if sim.bureaucracy < b_upkeep and b_upkeep > 0.0:
		base_waste = clampf(((b_upkeep - sim.bureaucracy) / b_upkeep) * 0.75, 0.0, 0.65)
	if opium_lvl > 0.0:
		base_waste = clampf(base_waste + 0.10 * opium_lvl, 0.0, 0.70)
	sim.tax_waste_ratio = base_waste
	var school_lvl: int = int(sim.institution_levels.get("schools", 0))
	sim.innovation = (float(university_levels) * 5.0) * (1.0 + float(school_lvl) * 0.05) + (12.0 if "academic_reform" in sim.completed_decisions else 0.0)
	var lit_v: float = float(sim.literacy) * 100.0 if float(sim.literacy) <= 1.0 else float(sim.literacy)
	sim.innovation_cap = 50.0 + clampf(lit_v, 0.0, 100.0) * 1.5
	sim.tech_spread = (20.0 + clampf(lit_v, 0.0, 100.0) * 0.45 + maxf(0.0, (50.0 + sim.innovation) - sim.innovation_cap) * 0.30) * (1.0 + float(school_lvl) * 0.05)
	if free_trade:
		trade_cap *= 1.3
	trade_cap += float(sim.open_market_targets.size()) * 8.0
	sim.trade_capacity = trade_cap * (1.0 - sim.cold_level() * 0.3)

	_ensure_good_tables()
	var n_goods: int = _good_keys.size()
	var base_prices := PackedFloat64Array(); base_prices.resize(n_goods)
	var pop_demands := PackedFloat64Array(); pop_demands.resize(n_goods)
	var use_pop_needs: bool = not sim.pop_needs_demand.is_empty()
	for g_idx in range(n_goods):
		var gk: String = _good_keys[g_idx]
		base_prices[g_idx] = float(sim_goods[gk].base)
		var pd_val: float = float(sim.pop_needs_demand.get(gk, sim_goods[gk].demand)) if use_pop_needs else float(sim_goods[gk].demand)
		if not is_good_invented(sim, gk):
			pd_val = 0.0
		pop_demands[g_idx] = maxf(0.0, pd_val)
		sim_goods[gk].demand = pop_demands[g_idx]

	var con_levels: int = sim.building_count("construction")
	var mobilized_w: bool = not sim.conflict.state.is_empty() and bool(sim.conflict.state.get("mobilized", false))
	var army_dem_f: float = float(sim.army) * (2.2 if mobilized_w else 1.25)
	if army_dem_f > 0.0:
		if _good_index.has("arms"): pop_demands[_good_index["arms"]] += army_dem_f * 2.20 + float(sim.population) * 1.10
		if _good_index.has("ammunition"): pop_demands[_good_index["ammunition"]] += army_dem_f * 0.65
		if _good_index.has("grain"): pop_demands[_good_index["grain"]] += army_dem_f * 0.50
		if _good_index.has("clothes"): pop_demands[_good_index["clothes"]] += army_dem_f * 0.35
		if _good_index.has("artillery") and ("mechanization" in sim.completed_tech or sim.army >= 10):
			pop_demands[_good_index["artillery"]] += army_dem_f * 0.85
	if sim.armies is Array:
		for a_f in sim.armies:
			if not a_f is Dictionary: continue
			var u_tiers_a: Dictionary = a_f.get("unit_tiers", {})
			var units_a: Dictionary = a_f.get("units", {})
			for ut_a in ["infantry", "artillery", "cavalry"]:
				var ut_lv: int = int(u_tiers_a.get(ut_a, 0))
				var ut_cnt: float = float(units_a.get(ut_a, 0))
				var ut_arr: Array = Data.UNIT_TIERS.get(ut_a, [])
				if ut_lv > 1 and ut_cnt > 0.0 and ut_lv < ut_arr.size():
					var ut_goods: Dictionary = ut_arr[ut_lv].get("goods", {})
					for gk_u in ut_goods:
						if _good_index.has(gk_u):
							pop_demands[_good_index[gk_u]] += ut_cnt * float(ut_goods[gk_u]) * (0.28 if mobilized_w else 0.12)
			if mobilized_w:
				var a_str: float = float(a_f.get("strength", 1000.0))
				var m_opts: Dictionary = a_f.get("mobilization_options", {})
				for opt_id in m_opts:
					if not bool(m_opts[opt_id]): continue
					var opt_spec: Dictionary = Data.MOBILIZATION_OPTIONS.get(opt_id, {})
					var g_costs: Dictionary = opt_spec.get("goods_cost", {})
					for gk in g_costs:
						var cost_per_man: float = float(g_costs[gk])
						if _good_index.has(gk):
							pop_demands[_good_index[gk]] += a_str * cost_per_man * 0.12
	var navy_dem_f: float = float(sim.navy) * (1.5 if mobilized_w else 0.65)
	if navy_dem_f > 0.0:
		if _good_index.has("ships"): pop_demands[_good_index["ships"]] += navy_dem_f * 0.42
		if _good_index.has("ammunition"): pop_demands[_good_index["ammunition"]] += navy_dem_f * 0.18
		if _good_index.has("coal"): pop_demands[_good_index["coal"]] += navy_dem_f * 0.35
		if _good_index.has("fabric"): pop_demands[_good_index["fabric"]] += navy_dem_f * 0.20
		if _good_index.has("steamers") and ("steam_navy" in sim.completed_tech or "steam_ships" in sim.completed_tech):
			pop_demands[_good_index["steamers"]] += navy_dem_f * 0.24
	if sim.fleets is Array:
		for f_f in sim.fleets:
			if not f_f is Dictionary: continue
			var u_tiers_f: Dictionary = f_f.get("unit_tiers", {})
			var units_f: Dictionary = f_f.get("units", {})
			for ut_f in ["frigates", "ironclads"]:
				var ut_flv: int = int(u_tiers_f.get(ut_f, 0))
				var ut_fcnt: float = float(units_f.get(ut_f, 0))
				var ut_farr: Array = Data.UNIT_TIERS.get(ut_f, [])
				if ut_flv > 1 and ut_fcnt > 0.0 and ut_flv < ut_farr.size():
					var ut_fgoods: Dictionary = ut_farr[ut_flv].get("goods", {})
					for gk_fu in ut_fgoods:
						if _good_index.has(gk_fu):
							pop_demands[_good_index[gk_fu]] += ut_fcnt * float(ut_fgoods[gk_fu]) * (0.28 if mobilized_w else 0.12)

	var gov_dem_before: float = 0.0
	for g_before in range(n_goods):
		gov_dem_before += pop_demands[g_before]

	# 政府机构的实物消耗：运转吃办公纸张/家具，建造吃木材/铁/工具/玻璃。
	# 与军队需求走同一条传导路径——需求进市场、价格随之上行，机构支出与建造费再被价格反噬。
	var inst_lv_total: int = 0
	for inst_id_d in sim.institution_levels:
		if bool(sim.institution_built.get(inst_id_d, false)):
			inst_lv_total += int(sim.institution_levels.get(inst_id_d, 0))
	if inst_lv_total > 0:
		var office_scale: float = float(inst_lv_total) * maxf(0.3, float(sim.population) / 15.0)
		if _good_index.has("paper"):
			pop_demands[_good_index["paper"]] += office_scale * 6.0
		if _good_index.has("furniture"):
			pop_demands[_good_index["furniture"]] += office_scale * 1.2
		if _good_index.has("clothes"):
			pop_demands[_good_index["clothes"]] += office_scale * 0.7
	var inst_build_n: int = int(sim.institution_build_queue.size())
	if inst_build_n > 0:
		var mat_scale: float = float(inst_build_n) * 20.0
		if _good_index.has("wood"):
			pop_demands[_good_index["wood"]] += mat_scale * 0.55
		if _good_index.has("tools"):
			pop_demands[_good_index["tools"]] += mat_scale * 0.22
		if _good_index.has("glass"):
			pop_demands[_good_index["glass"]] += mat_scale * 0.10
		if _good_index.has("iron"):
			pop_demands[_good_index["iron"]] += mat_scale * 0.13

	# 政府雇员工资与士兵军饷：人口结算走 C++ 内核，工资字段无法透传，
	# 因此在需求侧落地——雇员拿到钱后按民生结构消费，钱不会凭空消失。
	var wage_demand: float = float(sim.weekly_economic_reference.get("wage_bill", 0.0)) * 0.001
	if wage_demand > 0.0:
		if _good_index.has("grain"):
			pop_demands[_good_index["grain"]] += wage_demand * 0.42
		if _good_index.has("clothes"):
			pop_demands[_good_index["clothes"]] += wage_demand * 0.26
		if _good_index.has("furniture"):
			pop_demands[_good_index["furniture"]] += wage_demand * 0.12
		if _good_index.has("groceries"):
			pop_demands[_good_index["groceries"]] += wage_demand * 0.20

	# 铸币税不是凭空入库：增发的货币代表政府额外采购军粮、被服与军械，
	# 必须进入商品需求侧推高价格，通胀才有真实来源（用上一结算周的铸币额）。
	var mint_spend: float = maxf(0.0, float(sim.weekly_economic_reference.get("minting_income", 0.0))) * 0.001
	if mint_spend > 0.0:
		if _good_index.has("grain"):
			pop_demands[_good_index["grain"]] += mint_spend * 0.40
		if _good_index.has("clothes"):
			pop_demands[_good_index["clothes"]] += mint_spend * 0.30
		if _good_index.has("arms"):
			pop_demands[_good_index["arms"]] += mint_spend * 0.30

	var gov_dem_after: float = 0.0
	for g_after in range(n_goods):
		gov_dem_after += pop_demands[g_after]
	sim.gov_demand_injected = maxf(0.0, gov_dem_after - gov_dem_before)

	var gov_q_active: bool = (not sim.gov_construction_paused) and _has_queue_track(sim.queue, false)
	var priv_q_active: bool = _has_queue_track(sim.queue, true)
	var any_q_active: bool = gov_q_active or priv_q_active
	var con_pm_counts := {"basic": 0, "steam": 0, "electric": 0, "assembly": 0}
	for rid_c in sim.buildings:
		var c_lv: int = int(sim.buildings[rid_c].get("construction", 0))
		if c_lv > 0:
			var c_pm: String = str(sim.production_methods.get(rid_c, {}).get("construction", "basic"))
			if not con_pm_counts.has(c_pm):
				c_pm = "basic"
			con_pm_counts[c_pm] = int(con_pm_counts[c_pm]) + c_lv
	var mat_keys := ["wood", "tools"]
	if any_q_active or con_levels > 0:
		var act_mult: float = 1.0 if any_q_active else 0.35
		if con_levels == 0:
			var base_sc: float = 0.45 * act_mult
			pop_demands[_good_index["wood"]] += 22.0 * base_sc
			pop_demands[_good_index["tools"]] += 8.0 * base_sc
		else:
			if con_pm_counts["basic"] > 0:
				var w_b: float = float(con_pm_counts["basic"]) * 5.0 * act_mult
				pop_demands[_good_index["wood"]] += 2.2 * w_b
				pop_demands[_good_index["fabric"]] += 1.0 * w_b
				if _good_index.has("steel"):
					pop_demands[_good_index["steel"]] += 0.30 * w_b
				if _good_index.has("glass"):
					pop_demands[_good_index["glass"]] += 0.35 * w_b
				if not ("fabric" in mat_keys): mat_keys.append("fabric")
			if con_pm_counts["steam"] > 0:
				var w_s: float = float(con_pm_counts["steam"]) * 6.5 * act_mult
				pop_demands[_good_index["wood"]] += 1.4 * w_s
				pop_demands[_good_index["iron"]] += 1.6 * w_s
				pop_demands[_good_index["tools"]] += 1.0 * w_s
				if _good_index.has("steel"):
					pop_demands[_good_index["steel"]] += 0.75 * w_s
				if _good_index.has("glass"):
					pop_demands[_good_index["glass"]] += 0.55 * w_s
				if not ("iron" in mat_keys): mat_keys.append("iron")
			if con_pm_counts["electric"] > 0:
				var w_e: float = float(con_pm_counts["electric"]) * 8.0 * act_mult
				pop_demands[_good_index["steel"]] += 1.8 * w_e
				pop_demands[_good_index["glass"]] += 1.2 * w_e
				pop_demands[_good_index["tools"]] += 1.2 * w_e
				if _good_index.has("explosives"):
					pop_demands[_good_index["explosives"]] += 0.8 * w_e
					if not ("explosives" in mat_keys): mat_keys.append("explosives")
				for mk in ["steel", "glass"]:
					if not (mk in mat_keys): mat_keys.append(mk)
			if con_pm_counts["assembly"] > 0:
				var w_a: float = float(con_pm_counts["assembly"]) * 9.5 * act_mult
				pop_demands[_good_index["steel"]] += 2.0 * w_a
				pop_demands[_good_index["glass"]] += 1.4 * w_a
				pop_demands[_good_index["tools"]] += 1.5 * w_a
				if _good_index.has("explosives"):
					pop_demands[_good_index["explosives"]] += 1.0 * w_a
					if not ("explosives" in mat_keys): mat_keys.append("explosives")
				if _good_index.has("electricity"):
					pop_demands[_good_index["electricity"]] += 1.2 * w_a
					if not ("electricity" in mat_keys): mat_keys.append("electricity")
				for mk in ["steel", "glass"]:
					if not (mk in mat_keys): mat_keys.append(mk)

	# 真实工商业与农牧维护性中间需求：钢制农具/机械零部件、船坞/铁路钢件、早期农用矿肥、印染染料、铅管铅字、矿山爆破炸药与民用五金玻璃
	var ind_maint_lv := 0
	var agri_maint_lv := 0
	var urban_maint_lv := 0
	var mine_maint_lv := 0
	var textile_dye_lv := 0
	var lead_user_lv := 0
	var has_chem_base := false
	var has_dye_base := false
	var has_lead_base := false
	for rid_m2 in sim.buildings:
		var bm_m2: Dictionary = sim.buildings[rid_m2]
		if not (bm_m2 is Dictionary):
			continue
		ind_maint_lv += int(bm_m2.get("tools", 0)) + int(bm_m2.get("shipyard", 0)) + int(bm_m2.get("rail", 0)) + int(bm_m2.get("arms", 0)) + int(bm_m2.get("engines", 0))
		urban_maint_lv += int(bm_m2.get("urban_center", 0)) + int(bm_m2.get("port", 0)) + int(bm_m2.get("trade_center", 0))
		textile_dye_lv += int(bm_m2.get("textile", 0)) + int(bm_m2.get("porcelain_kiln", 0))
		lead_user_lv += int(bm_m2.get("glassworks", 0)) + int(bm_m2.get("paper_mill", 0)) + int(bm_m2.get("chemical_plant", 0)) + int(bm_m2.get("urban_center", 0))
		if int(bm_m2.get("chemical_plant", 0)) > 0 or int(bm_m2.get("explosives_factory", 0)) > 0:
			has_chem_base = true
		if int(bm_m2.get("dye_plantation", 0)) > 0 or int(bm_m2.get("synthetics_plant", 0)) > 0:
			has_dye_base = true
		if int(bm_m2.get("lead_mine", 0)) > 0:
			has_lead_base = true
		for m_k in _MINE_BUILDINGS:
			mine_maint_lv += int(bm_m2.get(m_k, 0))
		for f_k in _FARM_BUILDINGS:
			agri_maint_lv += int(bm_m2.get(f_k, 0))
	if ind_maint_lv > 0 or urban_maint_lv > 0:
		if _good_index.has("steel"):
			# 五金农具、车轴钢箍、锅炉与铁道构件：随工业/城镇基础形成稳定的刚性钢材市场
			pop_demands[_good_index["steel"]] += float(ind_maint_lv) * 2.4 + float(urban_maint_lv) * 0.9 + float(sim.population) * 1.4
		if _good_index.has("engines") and (sim.building_count("engines") > 0 or "atmospheric_engine" in sim.completed_tech or "mechanization" in sim.completed_tech):
			# 矿井抽水蒸汽机、内河汽轮与工坊动力锅炉对发动机的早期工业需求
			pop_demands[_good_index["engines"]] += float(ind_maint_lv) * 0.55 + float(urban_maint_lv) * 0.35
		if _good_index.has("coal"):
			pop_demands[_good_index["coal"]] += float(urban_maint_lv) * 2.8 + float(ind_maint_lv) * 1.6
		if _good_index.has("glass"):
			pop_demands[_good_index["glass"]] += float(urban_maint_lv) * 1.6
		if _good_index.has("furniture"):
			pop_demands[_good_index["furniture"]] += float(urban_maint_lv) * 1.8
	if textile_dye_lv > 0 and has_dye_base and _good_index.has("dye"):
		# 纺织染整与瓷窑彩釉用染料
		pop_demands[_good_index["dye"]] += float(textile_dye_lv) * 2.2
	if lead_user_lv > 0 and has_lead_base and _good_index.has("lead"):
		# 铅晶玻璃、活字铅版、铅室法硫酸与市政铅管
		pop_demands[_good_index["lead"]] += float(lead_user_lv) * 2.4 + float(con_levels) * 1.5
	if (mine_maint_lv > 0 or con_levels > 0) and has_chem_base and _good_index.has("explosives"):
		# 矿井开凿与基建采石用黑火药/工业炸药
		pop_demands[_good_index["explosives"]] += float(mine_maint_lv) * 1.15 + float(con_levels) * 1.6
	if agri_maint_lv > 0 and (has_chem_base or "chemistry" in sim.completed_tech):
		if _good_index.has("fertilizer"):
			pop_demands[_good_index["fertilizer"]] += float(agri_maint_lv) * 1.35

	for g_pre in range(n_goods):
		var gk_pre: String = _good_keys[g_pre]
		if not is_good_invented(sim, gk_pre):
			pop_demands[g_pre] = 0.0
			sim_goods[gk_pre].demand = 0.0

	var bld_fp_now: int = _compute_topo_fingerprint(sim)
	var prev_flows_ro: Dictionary = sim.trade_flows_prev
	var m_res: Dictionary = _solve_domestic_market_and_va(sim, base_prices, pop_demands, tech_prod, has_elec, has_dynamite, comp_mults, update_shortage, bld_fp_now, prev_flows_ro)
	var pre_fulf_arr: PackedFloat64Array = m_res.get("fulfill", PackedFloat64Array())
	_apply_market_eq(sim_goods, m_res)
	_clear_world_trade_fast(sim, sim_goods, free_trade, prev_flows_ro)
	var need_recouple := false
	for g_rc_i in range(n_goods):
		var gk_rc: String = _good_keys[g_rc_i]
		var f_pre: float = float(pre_fulf_arr[g_rc_i]) if g_rc_i < pre_fulf_arr.size() else 1.0
		var imp_now: float = float(sim.trade_flows.get(gk_rc, {}).get("import", 0.0))
		var imp_prv: float = float(prev_flows_ro.get(gk_rc, {}).get("import", 0.0))
		if (f_pre < 0.92 and imp_now > imp_prv + 15.0) or (f_pre < 0.25 and imp_now > imp_prv + 2.0):
			need_recouple = true
			break
	if need_recouple:
		var recouple_flows: Dictionary = sim.trade_flows.duplicate(true)
		m_res = _solve_domestic_market_and_va(sim, base_prices, pop_demands, tech_prod, has_elec, has_dynamite, comp_mults, update_shortage, bld_fp_now, recouple_flows)
		_apply_market_eq(sim_goods, m_res)
		_clear_world_trade_fast(sim, sim_goods, free_trade, recouple_flows)
	var prev_sh: Dictionary = sim.good_shortages.duplicate()
	var next_sh: Dictionary = {}
	var next_fulf: Dictionary = {}
	var warns: Array = []
	for g_idx in range(n_goods):
		var gk: String = _good_keys[g_idx]
		if not is_good_invented(sim, gk):
			sim_goods[gk].demand = 0.0
			sim_goods[gk].supply = 0.0
			sim_goods[gk].price = sim_goods[gk].base
			sim_goods[gk].change = 0.0
			next_fulf[gk] = 1.0
			sim_goods[gk]["fulfillment"] = 1.0
			sim_goods[gk]["shortage"] = 0.0
			continue
		var dv := maxf(0.0, float(sim_goods[gk].demand))
		var sv := maxf(0.0, float(sim_goods[gk].supply))
		var cov_r := sv / dv if dv > 1.0 else 1.0
		var fulf_v := clampf(cov_r, 0.0, 1.0)
		next_fulf[gk] = fulf_v
		sim_goods[gk]["fulfillment"] = fulf_v
		var prev_sev := clampf(float(prev_sh.get(gk, 0.0)), 0.0, 1.0)
		var post_sev := prev_sev
		if dv > 1.0 and sv < dv * 0.72:
			var gap := clampf((dv * 0.75 - sv) / dv, 0.02, 1.0)
			post_sev = clampf(prev_sev + 0.08 + gap * 0.34, 0.0, 1.0)
		else:
			post_sev = maxf(0.0, prev_sev - 0.14)
		if update_shortage:
			if post_sev > 0.005:
				next_sh[gk] = post_sev
		elif prev_sev > 0.005:
			next_sh[gk] = prev_sev
		var disp_sev := post_sev if update_shortage else maxf(post_sev, prev_sev)
		sim_goods[gk]["shortage"] = disp_sev
		var is_soft_lux := _LUXURY_SOFT_GOODS.has(gk)
		if dv > 2.0 and (disp_sev >= 0.12 or cov_r < 0.70):
			var aff_blds := 0
			for rid_w in sim.buildings:
				for bid_w in sim.buildings[rid_w]:
					if int(sim.buildings[rid_w][bid_w]) > 0 and float(Data.BUILDINGS.get(str(bid_w), {}).get("input", {}).get(gk, 0.0)) > 0.0:
						aff_blds += int(sim.buildings[rid_w][bid_w])
			if (not is_soft_lux) or aff_blds > 0:
				warns.append({
					"good": gk,
					"name": str(sim_goods[gk].get("name", gk)),
					"coverage": cov_r,
					"severity": disp_sev,
					"affected": aff_blds,
				})
	sim.good_fulfillment = next_fulf
	sim.good_shortages = next_sh
	warns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.severity) > float(b.severity))
	sim.shortage_warnings = warns

	var eff_val: float = 1.0
	if any_q_active:
		var worst_ratio: float = 1.0
		var sum_ratio: float = 0.0
		var mat_cnt: int = 0
		for mg in mat_keys:
			if sim_goods.has(mg):
				var dem_v: float = float(sim_goods[mg].demand)
				if dem_v > 0.0:
					var cov: float = clampf(float(sim_goods[mg].supply) / dem_v, 0.05, 1.0)
					worst_ratio = minf(worst_ratio, cov)
					sum_ratio += cov
					mat_cnt += 1
		if mat_cnt > 0:
			var blended: float = (sum_ratio / float(mat_cnt)) * 0.6 + worst_ratio * 0.4
			if blended < 0.72:
				eff_val = clampf(0.10 + (blended / 0.72) * 0.90, 0.10, 1.0)
	sim.construction_efficiency = eff_val
	_compute_budget(sim, m_res)


static func _compute_topo_fingerprint(sim) -> int:
	var h: int = 17
	for rid in sim.buildings:
		var rb: Dictionary = sim.buildings[rid]
		var rh: int = str(rid).hash()
		var pop_m: float = float(sim.region_pops.get(rid, {}).get("pop_m", sim.regions_meta.get(rid, {}).get("population", 0.05)))
		h = (h * 131 + int(round(pop_m * 100.0))) & 0x7FFFFFFF
		for bid in rb:
			var c: int = int(rb[bid])
			if c > 0:
				h = (h * 131 + rh + str(bid).hash() * 17 + c * 31) & 0x7FFFFFFF
		var pm: Dictionary = sim.production_methods.get(rid, {})
		for pbid in pm:
			h = (h * 37 + str(pm[pbid]).hash() + str(pbid).hash()) & 0x7FFFFFFF
		var dv := int(round(float(sim.region_devastation.get(rid, 0.0)) * 10.0))
		if dv != 0:
			h = (h * 19 + rh + dv) & 0x7FFFFFFF
		for dec in sim.region_decrees.get(rid, []):
			h = (h * 41 + rh + str(dec).hash()) & 0x7FFFFFFF
	return h


static func _solve_domestic_market_and_va(
	sim,
	base_prices: PackedFloat64Array,
	pop_demands: PackedFloat64Array,
	tech_prod: float,
	has_elec: bool,
	has_dynamite: bool,
	comp_mults: Dictionary,
	_update_shortage: bool = false,
	bld_fp_override: int = -1,
	flow_ref_in: Dictionary = {}
) -> Dictionary:
	var n_goods: int = _good_keys.size()
	var colonial_law: String = sim.active_colonial_law()
	var comp_sig := ""
	if not comp_mults.is_empty():
		var ckeys := comp_mults.keys()
		ckeys.sort()
		for ck in ckeys:
			comp_sig += "%s:%.2f;" % [str(ck), float(comp_mults[ck])]
	var bld_fp: int = bld_fp_override if bld_fp_override >= 0 else _compute_topo_fingerprint(sim)
	var law_keys := PackedStringArray()
	for lw in sim.passed_laws:
		law_keys.append(str(lw))
	law_keys.sort()
	var laws_sig := "|".join(law_keys)
	var iso_keys := PackedStringArray()
	for ik in sim.isolated_regions.keys():
		iso_keys.append(str(ik))
	iso_keys.sort()
	var iso_sig := "|".join(iso_keys)
	var topo_key := "%d|%d|%d|%d|%d|%.3f|%s|%s|%s|%s|%s|%d|%s" % [
		sim.get_instance_id(), bld_fp, int(sim.world_state_rev), int(sim.topology_rev),
		sim.completed_tech.size(), tech_prod,
		str(has_elec), str(has_dynamite), colonial_law, laws_sig, comp_sig, sim.subsidized_buildings.hash(), iso_sig
	]

	var reg_ids: Array
	var n_reg: int
	var sub_va := PackedFloat64Array()
	var civ_va := PackedFloat64Array()
	var p_b_reg: PackedInt32Array
	var p_b_lvl: PackedFloat64Array
	var p_b_in_mult: PackedFloat64Array
	var p_b_acc: PackedFloat64Array
	var p_b_wage: PackedFloat64Array
	var p_out_off: PackedInt32Array
	var p_out_good: PackedInt32Array
	var p_out_amt: PackedFloat64Array
	var p_in_off: PackedInt32Array
	var p_in_good: PackedInt32Array
	var p_in_amt: PackedFloat64Array
	var b_meta_keys: Array

	var can_use_cache: bool = (_topo_cache.get("key", "") == topo_key)
	if can_use_cache:
		reg_ids = _topo_cache.reg_ids
		n_reg = int(_topo_cache.n_reg)
		sim.region_labor_factor = {}
		sim.region_acceptance_profile = (_topo_cache.get("region_acceptance_profile", {}) as Dictionary).duplicate(true)
		var ref_prof_map: Dictionary = sim.weekly_economic_reference.get("region_profits", {})
		var ref_va_map: Dictionary = sim.weekly_economic_reference.get("region_va", {})
		var reg_jobs_arr: PackedFloat64Array = _topo_cache.reg_jobs_tot
		var reg_part_c: float = PopEngine.labor_participation(sim)
		var reg_labor_arr := PackedFloat64Array()
		reg_labor_arr.resize(n_reg)
		sub_va.resize(n_reg)
		civ_va.resize(n_reg)
		for r_c in range(reg_ids.size()):
			var rid_c: String = str(reg_ids[r_c])
			var rp_c: Dictionary = sim.region_pops.get(rid_c, {})
			var reg_pm_c: float
			if rp_c.is_empty():
				var fb_c: float = maxf(0.01, float(sim.regions_meta.get(rid_c, {}).get("population", 0.05)))
				sub_va[r_c] = fb_c * 2800.0
				civ_va[r_c] = fb_c * 420.0
				reg_pm_c = maxf(0.02, fb_c)
			else:
				sub_va[r_c] = float(rp_c.get("sub_va", 0.0))
				civ_va[r_c] = float(rp_c.get("civic_va", 0.0))
				reg_pm_c = maxf(0.02, float(rp_c.get("pop_m", sim.regions_meta.get(rid_c, {}).get("population", 0.05))))
			var lab_sup_c: float = reg_pm_c * reg_part_c
			var lab_rat_c: float = (float(reg_jobs_arr[r_c]) / 1000000.0) / maxf(lab_sup_c, 0.01)
			var sup_f_c: float = clampf(0.72 + 0.42 * lab_rat_c, 0.60, 1.70)
			var prev_prof_c: float = float(ref_prof_map.get(rid_c, 0.0))
			var prev_va_c: float = float(ref_va_map.get(rid_c, 0.0))
			var pm_c: float = prev_prof_c / maxf(prev_va_c, 1.0)
			var pay_f_c: float = clampf(0.85 + 0.60 * pm_c, 0.35, 1.50)
			var lf_c: float = clampf(sup_f_c * pay_f_c, 0.50, 1.80)
			sim.region_labor_factor[rid_c] = lf_c
			reg_labor_arr[r_c] = lf_c
		p_b_reg = _topo_cache.b_reg
		p_b_lvl = _topo_cache.b_lvl
		p_b_in_mult = _topo_cache.b_in_mult
		p_b_acc = _topo_cache.b_acc.duplicate()
		var base_wage_arr: PackedFloat64Array = _topo_cache.b_base_wage
		p_b_wage = PackedFloat64Array()
		p_b_wage.resize(_topo_cache.b_meta_keys.size())
		p_out_off = _topo_cache.out_off
		p_out_good = _topo_cache.out_good
		p_out_amt = _topo_cache.out_amt
		p_in_off = _topo_cache.in_off
		p_in_good = _topo_cache.in_good
		p_in_amt = _topo_cache.in_amt
		b_meta_keys = _topo_cache.b_meta_keys
		for bi_c in range(b_meta_keys.size()):
			var b_rid_c: String = str(b_meta_keys[bi_c][0])
			if sim.isolated_regions.has(b_rid_c):
				p_b_acc[bi_c] = 0.0
			else:
				p_b_acc[bi_c] = clampf(float(sim.market_access.get(b_rid_c, 1.0)), 0.0, 1.0)
			p_b_wage[bi_c] = float(base_wage_arr[bi_c]) * float(reg_labor_arr[p_b_reg[bi_c]])
	else:
		sim.region_labor_factor = {}
		sim.region_acceptance_profile = {}
		reg_ids = sim.buildings.keys()
		n_reg = maxi(1, reg_ids.size())
		sub_va.resize(n_reg)
		civ_va.resize(n_reg)
		var reg_jobs_tot_arr := PackedFloat64Array()
		reg_jobs_tot_arr.resize(n_reg)
		var b_reg_list: Array[int] = []
		var b_lvl_list: Array[float] = []
		var b_in_mult_list: Array[float] = []
		var b_acc_list: Array[float] = []
		var b_wage_list: Array[float] = []
		var b_base_wage_list: Array[float] = []
		var out_off: Array[int] = [0]
		var out_good: Array[int] = []
		var out_amt: Array[float] = []
		var in_off: Array[int] = [0]
		var in_good: Array[int] = []
		var in_amt: Array[float] = []
		b_meta_keys = []
		var has_companies: bool = not comp_mults.is_empty()

		for r in range(reg_ids.size()):
			var rid: String = str(reg_ids[r])
			var rp: Dictionary = sim.region_pops.get(rid, {})
			if rp.is_empty():
				var fallback_pm: float = maxf(0.01, float(sim.regions_meta.get(rid, {}).get("population", 0.05)))
				sub_va[r] = fallback_pm * 2800.0
				civ_va[r] = fallback_pm * 420.0
			else:
				sub_va[r] = float(rp.get("sub_va", 0.0))
				civ_va[r] = float(rp.get("civic_va", 0.0))

			var bmap: Dictionary = sim.buildings.get(rid, {})
			var pmap: Dictionary = sim.production_methods.get(rid, {})
			var region_res: String = str(sim.regions_meta.get(rid, {}).get("resource", ""))
			var r_tmods_topo: Dictionary = Data.region_trait_mods(sim.regions_meta.get(rid, {}), rid)
			var is_iso_r: bool = sim.isolated_regions.has(rid)
			var acc: float = 0.0 if is_iso_r else clampf(float(sim.market_access.get(rid, 1.0)), 0.0, 1.0)
			var rail_bonus: float = 1.06 if int(bmap.get("rail", 0)) > 0 else 1.0
			var prod_no_acc: float = tech_prod

			var reg_jobs_tot: float = 0.0
			for bid_j in bmap:
				var cnt_j: int = int(bmap[bid_j])
				if cnt_j > 0 and Data.BUILDINGS.has(bid_j):
					reg_jobs_tot += float(cnt_j) * float(Data.BUILDINGS[bid_j].jobs)
			var reg_pm: float = maxf(0.02, float(rp.get("pop_m", sim.regions_meta.get(rid, {}).get("population", 0.05))))
			# 岗位=劳动者位置：劳力供给与岗位容量上限都按劳动参与率（含 women_wf 通道）折算，
			# 与 pop_engine 内核的劳力池口径一致。
			var reg_part: float = PopEngine.labor_participation(sim)
			var max_reg_jobs: float = maxf(25000.0, reg_pm * reg_part * 1000000.0)
			var reg_staff_scale: float = clampf(max_reg_jobs / reg_jobs_tot, 0.18, 1.0) if reg_jobs_tot > max_reg_jobs else 1.0
			# 劳动力市场闭环：工资 = 劳动力供需 × 建筑利润支付能力。
			# 供需：岗位/劳力（稀缺涨薪、过剩压薪）；支付能力：上一期利润占增加值比重（盈利涨薪、亏损压薪），
			# 滞后一期避免瞬时工资-利润反馈振荡。同一系数作用于建筑工资成本与居民工资收入。
			var labor_supply: float = reg_pm * reg_part
			var labor_ratio: float = (reg_jobs_tot / 1000000.0) / maxf(labor_supply, 0.01)
			var supply_factor: float = clampf(0.72 + 0.42 * labor_ratio, 0.60, 1.70)
			var prev_prof: float = float(sim.weekly_economic_reference.get("region_profits", {}).get(rid, 0.0))
			var prev_va: float = float(sim.weekly_economic_reference.get("region_va", {}).get(rid, 0.0))
			var profit_margin: float = prev_prof / maxf(prev_va, 1.0)
			var pay_factor: float = clampf(0.85 + 0.60 * profit_margin, 0.35, 1.50)
			var labor_factor: float = clampf(supply_factor * pay_factor, 0.50, 1.80)
			reg_jobs_tot_arr[r] = reg_jobs_tot
			sim.region_labor_factor[rid] = labor_factor
			var acc_prof: Dictionary = NationalitiesEngine.region_acceptance_profile(sim, rid)
			sim.region_acceptance_profile[rid] = acc_prof
			var acc_wage_m: float = clampf(float(acc_prof.get("wage_mult", 1.0)), 0.45, 1.05)

			for bid in bmap:
				var count: int = int(bmap[bid])
				if count <= 0 or not Data.BUILDINGS.has(bid):
					continue
				var spec: Dictionary = Data.BUILDINGS[bid]
				var raw_out: Dictionary = spec.out
				var raw_in: Dictionary = spec.input
				if raw_out.is_empty() and raw_in.is_empty():
					continue

				var pm: String = str(pmap.get(bid, "basic"))
				var pm_spec: Dictionary = Data.sector_pm_info(str(bid), pm)
				var out_mult: float = float(pm_spec.get("out_mult", 1.0))
				if str(spec.get("group", "")) == "农业":
					out_mult *= sim.agricultural_yield_factor(str(rid)) if sim.has_method("agricultural_yield_factor") else 1.0
				var in_mult: float = float(pm_spec.get("in_mult", 1.0))
				var aff_mult: float = 1.0 + Data.RESOURCE_AFFINITY_BONUS if Data.has_resource_affinity(region_res, str(bid)) else 1.0
				var comp_mult: float = float(comp_mults.get(bid, 1.0)) if has_companies else 1.0
				var mine_mult: float = 1.12 if (has_dynamite and str(bid) in _MINE_BUILDINGS) else 1.0
				# 规模经济与州级地理特质吞吐加成：同时放大投入与产出，不扭曲人工工资成本。
				var eos_mult: float = sim.economy_of_scale_mult(count) if not raw_out.is_empty() else 1.0
				var trait_tp: float = 0.0
				if str(bid) in _MINE_BUILDINGS:
					trait_tp += float(r_tmods_topo.get("mining_tp", 0.0))
				elif str(bid) in _FARM_BUILDINGS or str(spec.get("group", "")) == "农业":
					trait_tp += float(r_tmods_topo.get("agri_tp", 0.0))
				elif str(bid) in ["port", "shipyard", "fishing", "whaling", "trade_center"]:
					trait_tp += float(r_tmods_topo.get("maritime_tp", 0.0))
				elif str(spec.get("group", "")) == "工业":
					trait_tp += float(r_tmods_topo.get("industrial_tp", 0.0))
					if str(bid) == "steel":
						trait_tp += float(r_tmods_topo.get("steel_tp", 0.0))
				# 规模经济、铁路货运、公司吞吐与州级地理特质加成：按真实工业吞吐口径同时放大投入与产出，避免无原料凭空翻倍增加值。
				var tp_mult: float = maxf(0.5, eos_mult * rail_bonus * comp_mult * (1.0 + trait_tp))
				# 法律不再直接加成产出：重农主义经农业税起作用，殖民剥削经劳动力成本起作用
				var dev_factor: float = clampf(1.0 - float(sim.region_devastation.get(rid, 0.0)) * 0.0045, 0.55, 1.0)
				var eff_w: float = float(count) * prod_no_acc * aff_mult * mine_mult * dev_factor * reg_staff_scale * tp_mult
				for g in raw_out:
					var gidx: int = int(_good_index.get(str(g), -1))
					if gidx >= 0:
						out_good.append(gidx)
						out_amt.append(float(raw_out[g]) * out_mult * eff_w)
				out_off.append(out_good.size())

				var extras: Dictionary = {}
				var custom_extra: Dictionary = pm_spec.get("extra", {})
				if not custom_extra.is_empty():
					for eg in custom_extra:
						extras[eg] = float(custom_extra[eg])
				else:
					if pm == "steam":
						extras["coal"] = 5.0
					elif pm == "electric":
						extras["coal"] = 2.0
						extras["electricity"] = 4.5
						if str(spec.group) == "工业":
							extras["copper"] = 1.5
					elif pm == "assembly":
						extras["coal"] = 2.5
						extras["electricity"] = 7.5
						extras["steel"] = 3.5
						if str(spec.group) == "工业":
							extras["copper"] = 2.0

				var tp_tech_in: float = 1.0 + maxf(0.0, tech_prod - 1.10) * 0.70
				for g in raw_in:
					var amt: float = float(raw_in[g]) * in_mult
					if extras.has(g):
						amt += float(extras[g])
						extras.erase(g)
					var gidx: int = int(_good_index.get(str(g), -1))
					if gidx >= 0 and amt > 0.0:
						in_good.append(gidx)
						in_amt.append(amt * float(count) * tp_mult * tp_tech_in)
				for eg in extras:
					var eamt: float = float(extras[eg])
					var gidx: int = int(_good_index.get(str(eg), -1))
					if gidx >= 0 and eamt > 0.0:
						in_good.append(gidx)
						in_amt.append(eamt * float(count) * tp_mult * tp_tech_in)
				in_off.append(in_good.size())

				b_reg_list.append(r)
				b_lvl_list.append(0.0 if is_iso_r else float(count))
				b_in_mult_list.append(reg_staff_scale)
				b_acc_list.append(acc)
				var wage_unit: float = 0.015 * acc_wage_m
				# 殖民剥削经由压低殖民地劳动力成本体现（伴随紧张度），非凭空产出加成
				if colonial_law == "colonial_exploitation" and str(bid) in _COLONIAL_EXTRACT_BUILDINGS and not bool(sim.regions_meta.get(rid, {}).get("incorporated", true)):
					wage_unit *= 0.72
				var base_w_v: float = float(count) * float(spec.jobs) * wage_unit * reg_staff_scale
				b_base_wage_list.append(base_w_v)
				b_wage_list.append(base_w_v * labor_factor)
				b_meta_keys.append([rid, bid])

		p_b_reg = PackedInt32Array(b_reg_list)
		p_b_lvl = PackedFloat64Array(b_lvl_list)
		p_b_in_mult = PackedFloat64Array(b_in_mult_list)
		p_b_acc = PackedFloat64Array(b_acc_list)
		p_b_wage = PackedFloat64Array(b_wage_list)
		p_out_off = PackedInt32Array(out_off)
		p_out_good = PackedInt32Array(out_good)
		p_out_amt = PackedFloat64Array(out_amt)
		p_in_off = PackedInt32Array(in_off)
		p_in_good = PackedInt32Array(in_good)
		p_in_amt = PackedFloat64Array(in_amt)
		_topo_cache = {
			"key": topo_key,
			"reg_ids": reg_ids,
			"n_reg": n_reg,
			"reg_jobs_tot": reg_jobs_tot_arr,
			"b_reg": p_b_reg,
			"b_lvl": p_b_lvl,
			"b_in_mult": p_b_in_mult,
			"b_acc": p_b_acc,
			"b_base_wage": PackedFloat64Array(b_base_wage_list),
			"b_wage": p_b_wage,
			"out_off": p_out_off,
			"out_good": p_out_good,
			"out_amt": p_out_amt,
			"in_off": p_in_off,
			"in_good": p_in_good,
			"in_amt": p_in_amt,
			"b_meta_keys": b_meta_keys,
			"region_acceptance_profile": sim.region_acceptance_profile.duplicate(true),
		}

	var empty_sp := PackedFloat64Array(); empty_sp.resize(n_goods); empty_sp.fill(0.0)
	var base_sup := PackedFloat64Array(); base_sup.resize(n_goods); base_sup.fill(0.0)
	var exp_dem := PackedFloat64Array(); exp_dem.resize(n_goods); exp_dem.fill(0.0)
	var imp_sup := PackedFloat64Array(); imp_sup.resize(n_goods)
	var sh_prev := PackedFloat64Array(); sh_prev.resize(n_goods)
	var flow_src: Dictionary = flow_ref_in if not flow_ref_in.is_empty() else sim.trade_flows_prev
	for g_i in range(n_goods):
		var gk_i: String = _good_keys[g_i]
		imp_sup[g_i] = maxf(0.0, float(flow_src.get(gk_i, {}).get("import", 0.0)))
		exp_dem[g_i] = maxf(0.0, float(flow_src.get(gk_i, {}).get("export", 0.0))) * 0.85
		sh_prev[g_i] = float(sim.good_shortages.get(gk_i, 0.0))

	var params := {
		"n_goods": n_goods,
		"n_regions": n_reg,
		"n_bld": b_meta_keys.size(),
		"n_iters": 16,
		"va_scale": 2.2,
		"base_prices": base_prices,
		"pop_demands": pop_demands,
		"prev_prices": base_prices,
		"stockpiles": empty_sp,
		"base_supply": base_sup,
		"export_demand": exp_dem,
		"import_supply": imp_sup,
		"shortage_prev": sh_prev,
		"b_reg": p_b_reg,
		"b_lvl": p_b_lvl,
		"b_in_mult": p_b_in_mult,
		"b_acc": p_b_acc,
		"b_wage_rate": p_b_wage,
		"out_off": p_out_off,
		"out_good": p_out_good,
		"out_amt": p_out_amt,
		"in_off": p_in_off,
		"in_good": p_in_good,
		"in_amt": p_in_amt,
		"subsistence_va": sub_va,
		"civic_va": civ_va,
	}

	var kernel := PopEngine.get_native_kernel()
	var res: Dictionary = kernel.call(&"solve_market_and_gdp", params) if kernel != null else _solve_market_gd_fallback(params)
	var reg_va: PackedFloat64Array = res.get("reg_va", PackedFloat64Array())
	var reg_gdp: PackedFloat64Array = res.get("reg_gdp", PackedFloat64Array())
	var b_eff_arr: PackedFloat64Array = res.get("b_eff", PackedFloat64Array())
	var b_prof_arr: PackedFloat64Array = res.get("b_profit", PackedFloat64Array())
	var b_short_arr: PackedFloat64Array = res.get("b_shortage", PackedFloat64Array())
	sim.building_efficiencies = {}
	sim.building_profits = {}
	sim.building_shortage_penalties = {}
	sim.region_profits = {}
	sim.region_after_tax_profit = {}
	sim.region_roi = {}
	var region_tax: Dictionary = {}
	var roi_profit: Dictionary = {}
	var roi_capital: Dictionary = {}
	var total_subsidy: float = 0.0
	for bi in range(b_meta_keys.size()):
		var b_key: Array = b_meta_keys[bi]
		var brid: String = str(b_key[0])
		var bbid: String = str(b_key[1])
		if not sim.building_efficiencies.has(brid):
			sim.building_efficiencies[brid] = {}
			sim.building_profits[brid] = {}
			sim.building_shortage_penalties[brid] = {}
		var beff_v: float = float(b_eff_arr[bi]) if bi < b_eff_arr.size() else 1.0
		var bacc_v: float = 0.0 if sim.isolated_regions.has(brid) else (clampf(float(p_b_acc[bi]), 0.35, 1.0) if bi < p_b_acc.size() else 1.0)
		var bprof_v: float = float(b_prof_arr[bi]) if bi < b_prof_arr.size() else 0.0
		var bshort_v: float = float(b_short_arr[bi]) if bi < b_short_arr.size() else maxf(0.0, 1.0 - beff_v)
		if sim.is_building_subsidized(brid, bbid):
			beff_v = maxf(beff_v, clampf(0.95 * (1.0 - bshort_v), 0.0, 1.0))
			if bprof_v < 0.0:
				var sub_pay: float = minf(absf(bprof_v), 25000.0)
				total_subsidy += sub_pay
				bprof_v = 0.0
		var tension_drag: float = 1.0 - clampf(float(sim.ethnic_tension.get(brid, 0.0)) * 0.18, 0.0, 0.18) if sim.get("ethnic_tension") is Dictionary else 1.0
		var colonial_drag: float = 0.82 if (sim.get("colonial_states") is Dictionary and sim.colonial_states.has(brid)) else 1.0
		sim.building_efficiencies[brid][bbid] = beff_v * bacc_v * tension_drag * colonial_drag
		sim.building_profits[brid][bbid] = bprof_v
		sim.building_shortage_penalties[brid][bbid] = bshort_v
		sim.region_profits[brid] = float(sim.region_profits.get(brid, 0.0)) + bprof_v
		var tax_r: float = sim.region_sector_tax(brid, sim.building_tax_sector(bbid))
		var tax_paid: float = maxf(0.0, bprof_v) * tax_r
		var after_tax: float = bprof_v - tax_paid
		sim.region_after_tax_profit[brid] = float(sim.region_after_tax_profit.get(brid, 0.0)) + after_tax
		region_tax[brid] = float(region_tax.get(brid, 0.0)) + tax_paid
		# ROI 只衡量生产性资本回报：无产出的公共基建不计入，避免拉低投资信号
		if not Data.BUILDINGS.get(bbid, {}).get("out", {}).is_empty():
			var lvl_cap: int = int(sim.buildings.get(brid, {}).get(bbid, 0))
			roi_profit[brid] = float(roi_profit.get(brid, 0.0)) + after_tax
			roi_capital[brid] = float(roi_capital.get(brid, 0.0)) + float(lvl_cap) * float(Data.BUILDINGS.get(bbid, {}).get("cost", 4000))
	var total_ent_tax := 0.0
	for rid_t in region_tax:
		total_ent_tax += float(region_tax[rid_t])
	sim.enterprise_tax_revenue = total_ent_tax
	for rid_r in roi_profit:
		sim.region_roi[rid_r] = float(roi_profit[rid_r]) / maxf(1.0, float(roi_capital.get(rid_r, 0.0)))
	sim.subsidy_cost = total_subsidy
	sim.region_va = {}
	sim.region_gdp = {}
	for r in range(reg_ids.size()):
		var rid: String = str(reg_ids[r])
		if r < reg_va.size():
			sim.region_va[rid] = float(reg_va[r])
		if r < reg_gdp.size():
			sim.region_gdp[rid] = float(reg_gdp[r])
	return res


static func _solve_market_gd_fallback(params: Dictionary) -> Dictionary:
	var n_goods: int = int(params.n_goods)
	var n_reg: int = int(params.n_regions)
	var n_bld: int = int(params.n_bld)
	var n_iters: int = int(params.n_iters)
	var va_scale: float = float(params.va_scale)
	var base_p: PackedFloat64Array = params.base_prices
	var pop_d: PackedFloat64Array = params.pop_demands
	var b_reg: PackedInt32Array = params.b_reg
	var b_lvl: PackedFloat64Array = params.b_lvl
	var b_in_mult: PackedFloat64Array = params.b_in_mult
	var b_acc: PackedFloat64Array = params.b_acc
	var b_wage: PackedFloat64Array = params.b_wage_rate
	var out_off: PackedInt32Array = params.out_off
	var out_good: PackedInt32Array = params.out_good
	var out_amt: PackedFloat64Array = params.out_amt
	var in_off: PackedInt32Array = params.in_off
	var in_good: PackedInt32Array = params.in_good
	var in_amt: PackedFloat64Array = params.in_amt
	var sub_va: PackedFloat64Array = params.subsistence_va
	var civ_va: PackedFloat64Array = params.civic_va

	var sh_prev: PackedFloat64Array = params.get("shortage_prev", PackedFloat64Array())
	var base_sup: PackedFloat64Array = params.get("base_supply", PackedFloat64Array())
	var exp_dem: PackedFloat64Array = params.get("export_demand", PackedFloat64Array())
	var imp_sup: PackedFloat64Array = params.get("import_supply", PackedFloat64Array())
	var prices := base_p.duplicate()
	var supply := PackedFloat64Array(); supply.resize(n_goods)
	var demand := pop_d.duplicate()
	var shortage := PackedFloat64Array(); shortage.resize(n_goods); shortage.fill(1.0)
	var shortage_sev := PackedFloat64Array(); shortage_sev.resize(n_goods)
	var fulfill := PackedFloat64Array(); fulfill.resize(n_goods); fulfill.fill(1.0)
	var fulfill_out := PackedFloat64Array(); fulfill_out.resize(n_goods); fulfill_out.fill(1.0)
	for g_s in range(n_goods):
		shortage_sev[g_s] = clampf(float(sh_prev[g_s]), 0.0, 1.0) if g_s < sh_prev.size() else 0.0
	var b_eff := PackedFloat64Array(); b_eff.resize(maxi(1, n_bld)); b_eff.fill(1.0)
	var b_shortage := PackedFloat64Array(); b_shortage.resize(maxi(1, n_bld)); b_shortage.fill(0.0)
	var b_profit := PackedFloat64Array(); b_profit.resize(maxi(1, n_bld)); b_profit.fill(0.0)
	var b_util := PackedFloat64Array(); b_util.resize(maxi(1, n_bld)); b_util.fill(1.0)
	var b_in_val_tot := PackedFloat64Array(); b_in_val_tot.resize(maxi(1, n_bld)); b_in_val_tot.fill(0.0)
	for bi_t in range(n_bld):
		var tv := 0.0
		for k_t in range(in_off[bi_t], in_off[bi_t + 1]):
			var gk_t := in_good[k_t]
			tv += maxf(0.0, in_amt[k_t]) * maxf(1.0, base_p[gk_t])
		b_in_val_tot[bi_t] = tv
	var reg_va := PackedFloat64Array(); reg_va.resize(n_reg); reg_va.fill(0.0)
	var reg_gdp := PackedFloat64Array(); reg_gdp.resize(n_reg); reg_gdp.fill(0.0)

	for it in range(n_iters):
		for g in range(n_goods):
			supply[g] = maxf(0.0, float(base_sup[g])) if g < base_sup.size() else 0.0
			demand[g] = maxf(0.0, pop_d[g]) + (maxf(0.0, float(exp_dem[g])) if g < exp_dem.size() else 0.0)
		for b in range(n_bld):
			var lv := maxf(0.0, b_lvl[b])
			if lv <= 0.0:
				b_eff[b] = 0.0
				b_shortage[b] = 0.0
				continue
			var eff_short := 1.0
			var b_sev := 0.0
			var tot_iv := maxf(1.0, b_in_val_tot[b])
			var max_sev := 0.0
			var dom_sev := 0.0
			var w_sev := 0.0
			for k in range(in_off[b], in_off[b + 1]):
				var gid_k := in_good[k]
				var f_g := fulfill[gid_k]
				var phys_gap := clampf(1.0 - f_g, 0.0, 1.0)
				var live_short := 1.0 if f_g <= 0.02 else (clampf((0.72 - f_g) / 0.70, 0.0, 0.82) if f_g < 0.72 else 0.0)
				var s_k := 1.0 if f_g <= 0.02 else maxf(live_short, minf(phys_gap * 1.25, shortage_sev[gid_k] * 0.85))
				var w_share := (maxf(0.0, in_amt[k]) * maxf(1.0, base_p[gid_k])) / tot_iv
				max_sev = maxf(max_sev, s_k)
				w_sev += w_share * s_k
				if w_share >= 0.25:
					dom_sev = maxf(dom_sev, s_k)
			b_sev = maxf(dom_sev, 0.15 * max_sev + 0.85 * w_sev)
			if b_sev > 0.01:
				eff_short = clampf(1.0 - b_sev, 0.0, 1.0)
			if it >= 1 and out_off[b + 1] > out_off[b]:
				var est_out := 0.0
				for ko in range(out_off[b], out_off[b + 1]):
					est_out += maxf(0.0, out_amt[ko]) * prices[out_good[ko]]
				est_out *= clampf(b_acc[b], 0.0, 1.0)
				var est_in := 0.0
				var im_u := maxf(0.1, b_in_mult[b])
				for ki in range(in_off[b], in_off[b + 1]):
					est_in += maxf(0.0, in_amt[ki]) * im_u * prices[in_good[ki]]
				var est_wage := b_wage[b] if b < b_wage.size() else 0.0
				var margin_r := est_out / maxf(1.0, est_in * 0.92 + est_wage * 0.35)
				b_util[b] = b_util[b] * 0.55 + clampf(margin_r, 0.24, 1.0) * 0.45
			var run_eff := eff_short * b_util[b]
			b_eff[b] = run_eff
			b_shortage[b] = clampf(maxf(b_sev, 1.0 - eff_short), 0.0, 1.0)
			var dem_eff: float = maxf(0.35, run_eff)
			var im: float = maxf(0.1, b_in_mult[b]) * dem_eff
			for k in range(in_off[b], in_off[b + 1]):
				demand[in_good[k]] += maxf(0.0, in_amt[k]) * im
			var om: float = run_eff * clampf(b_acc[b], 0.0, 1.0)
			for k in range(out_off[b], out_off[b + 1]):
				supply[out_good[k]] += maxf(0.0, out_amt[k]) * om
		var max_dp := 0.0
		for g in range(n_goods):
			var bp := maxf(1.0, base_p[g])
			var s_eff := supply[g] + (maxf(0.0, float(imp_sup[g])) if g < imp_sup.size() else 0.0)
			var denom := maxf(maxf(s_eff, demand[g]), 1.0)
			var tgt_p := bp * clampf(1.0 + 0.75 * (demand[g] - s_eff) / denom, 0.25, 1.75)
			var np := prices[g] * 0.35 + tgt_p * 0.65
			max_dp = maxf(max_dp, absf(np - prices[g]))
			prices[g] = np
			if demand[g] > s_eff * 1.10 and demand[g] > 1.0:
				var ratio := s_eff / demand[g]
				shortage[g] = clampf((ratio - 0.05) * 1.12, 0.04, 1.0)
			else:
				shortage[g] = 1.0
			if demand[g] > 1.0 and s_eff < demand[g]:
				var raw_f := clampf(s_eff / demand[g], 0.0, 1.0)
				fulfill[g] = (fulfill[g] * 0.25) if s_eff <= 0.01 else (fulfill[g] * 0.40 + raw_f * 0.60)
			else:
				fulfill[g] = fulfill[g] * 0.40 + 0.60
		if it >= 8 and max_dp < 0.015:
			break
	for g_u in range(n_goods):
		fulfill_out[g_u] = clampf(fulfill[g_u], 0.0, 1.0)
		var prev_s := clampf(float(sh_prev[g_u]), 0.0, 1.0) if g_u < sh_prev.size() else 0.0
		var s_eff_u := supply[g_u] + (maxf(0.0, float(imp_sup[g_u])) if g_u < imp_sup.size() else 0.0)
		if demand[g_u] > 1.0 and s_eff_u < demand[g_u] * 0.72:
			var gap := clampf((demand[g_u] * 0.75 - s_eff_u) / demand[g_u], 0.02, 0.75)
			shortage_sev[g_u] = clampf(prev_s + 0.06 + gap * 0.28, 0.0, 1.0)
		else:
			shortage_sev[g_u] = maxf(0.0, prev_s - 0.14)

	var tot_b_va := 0.0; var tot_g := 0.0; var tot_i := 0.0
	for b in range(n_bld):
		var eff := b_eff[b]
		if eff <= 0.0:
			continue
		var om: float = eff * clampf(b_acc[b], 0.0, 1.0)
		var g_out := 0.0
		for k in range(out_off[b], out_off[b + 1]):
			g_out += maxf(0.0, out_amt[k]) * om * prices[out_good[k]]
		var i_cost := 0.0
		var im: float = maxf(0.1, b_in_mult[b]) * eff
		for k in range(in_off[b], in_off[b + 1]):
			i_cost += maxf(0.0, in_amt[k]) * im * prices[in_good[k]]
		b_profit[b] = g_out - i_cost - (b_wage[b] * eff if b < b_wage.size() else 0.0)
		var bva := maxf(0.0, g_out - i_cost) * va_scale
		reg_va[b_reg[b]] += bva
		tot_b_va += bva; tot_g += g_out * va_scale; tot_i += i_cost * va_scale

	var tot_gdp := 0.0; var tot_s := 0.0; var tot_c := 0.0
	for r in range(n_reg):
		var wk := reg_va[r] + sub_va[r] + civ_va[r]
		reg_va[r] = wk
		reg_gdp[r] = wk * 52.0
		tot_gdp += reg_gdp[r]
		tot_s += sub_va[r] * 52.0
		tot_c += civ_va[r] * 52.0
	return {
		"prices": prices, "supply": supply, "demand": demand, "shortage": shortage, "shortage_sev": shortage_sev, "fulfill": fulfill_out,
		"b_eff": b_eff, "b_profit": b_profit, "b_shortage": b_shortage, "reg_va": reg_va, "reg_gdp": reg_gdp,
		"total_gdp": tot_gdp, "building_gdp": tot_b_va * 52.0,
		"subsistence_gdp": tot_s, "civic_gdp": tot_c,
		"gross_output_yr": tot_g * 52.0, "input_cost_yr": tot_i * 52.0,
	}


static func _world_physical_market(sim) -> Dictionary:
	var era_yr: int = 1836 + int(floor(float(sim.week) / 52.0))
	var tech_mask: int = 0
	if ("automobile" in sim.completed_tech) or ("conveyor_assembly" in sim.completed_tech) or era_yr >= 1895: tech_mask |= 1
	if ("radio" in sim.completed_tech) or era_yr >= 1900: tech_mask |= 2
	if ("telephone" in sim.completed_tech) or era_yr >= 1878: tech_mask |= 4
	if ("electricity" in sim.completed_tech) or era_yr >= 1882: tech_mask |= 8
	if ("pumpjacks" in sim.completed_tech) or ("combustion_engine" in sim.completed_tech) or era_yr >= 1859: tech_mask |= 16
	if ("rubber_vulcanization" in sim.completed_tech) or era_yr >= 1844: tech_mask |= 32
	if ("steam_ships" in sim.completed_tech) or ("steam_navy" in sim.completed_tech) or era_yr >= 1840: tech_mask |= 64
	if ("chemistry" in sim.completed_tech) or ("dynamite" in sim.completed_tech) or era_yr >= 1845: tech_mask |= 128

	var q_bucket: int = int(sim.week / 13)
	var war_tgt: String = str(sim.conflict.state.get("target", "")) if (sim.conflict != null and not sim.conflict.state.is_empty()) else ""
	var ckey: String = "%d|%d|%d|%d|%d|%d|%s|%d|%s|%d" % [
		sim.get_instance_id(), q_bucket, sim.buildings.size(), sim.owners.size(), int(sim.owners_rev), int(sim.world_state_rev),
		str(sim.player), sim.embargoes.size(), war_tgt, tech_mask,
	]
	if _world_mkt_cache.get("key", "") == ckey:
		return _world_mkt_cache

	if _world_need_goods.is_empty():
		var bundle_goods: Dictionary = {}
		for bspec in Data.POP_NEEDS_BUNDLES.values():
			for bg in bspec.get("goods", {}):
				bundle_goods[str(bg)] = true
		for g_k in Data.GOODS:
			var gs := str(g_k)
			var nd := float(Data.GOODS[g_k].get("need", 0.0))
			if nd > 0.0 and bundle_goods.has(gs):
				_world_need_goods.append([gs, nd, gs in ["grain", "wood", "fish", "clothes", "fabric", "coal"]])

	var base_key: String = "%d|%d|%d|%d|%d|%d" % [sim.get_instance_id(), q_bucket, sim.buildings.size(), sim.owners.size(), int(sim.owners_rev), int(sim.world_state_rev)]
	if _world_country_io_cache.get("key", "") != base_key:
		var all_goods_k: Array = Data.GOODS.keys()
		if _static_world_reg_cache.is_empty():
			var res_to_good := {
				"茶叶": "tea", "茶": "tea", "咖啡": "coffee", "蔗糖": "sugar", "糖": "sugar",
				"棉花": "fabric", "丝绸": "silk", "生丝": "silk", "烟草": "tobacco", "鸦片": "opium",
				"染料": "dye", "木材": "wood", "煤炭": "coal", "煤": "coal", "铁矿": "iron", "铁": "iron",
				"铜矿": "copper", "铜": "copper", "铅矿": "lead", "硫磺": "sulfur",
				"渔业": "fish", "捕鱼": "fish", "畜牧": "livestock", "水果": "fruit",
			}
			for r_id_v in sim.regions_meta:
				var rmeta0: Dictionary = sim.regions_meta[r_id_v]
				var pm0: float = maxf(0.02, float(rmeta0.get("population", 0.1)))
				var sb0 = rmeta0.get("starting_buildings", {})
				var has_sb: bool = (sb0 is Dictionary and not sb0.is_empty())
				var b_sup: Dictionary = {}
				var b_dem: Dictionary = {}
				if has_sb:
					for bid_v0 in sb0:
						var bid0 := str(bid_v0)
						var lv0 := float(int(sb0[bid_v0]))
						if lv0 <= 0.0 or not Data.BUILDINGS.has(bid0):
							continue
						var bspec0: Dictionary = Data.BUILDINGS[bid0]
						var out0: Dictionary = bspec0.get("out", {})
						for og0 in out0:
							b_sup[og0] = float(b_sup.get(og0, 0.0)) + float(out0[og0]) * lv0
						var in0: Dictionary = bspec0.get("input", {})
						for ig0 in in0:
							b_dem[ig0] = float(b_dem.get(ig0, 0.0)) + float(in0[ig0]) * lv0
				var rg_res0: String = str(rmeta0.get("resource", ""))
				_static_world_reg_cache[str(r_id_v)] = {
					"pm": pm0,
					"has_sb": has_sb,
					"b_sup": b_sup,
					"b_dem": b_dem,
					"res_g": str(res_to_good.get(rg_res0, "")),
				}

		var tot_sup: Dictionary = {}
		var tot_dem: Dictionary = {}
		var tot_exp: Dictionary = {}
		var tot_abs: Dictionary = {}
		for g_v in all_goods_k:
			var gk := str(g_v)
			tot_sup[gk] = 0.0
			tot_dem[gk] = 0.0
			tot_exp[gk] = 0.0
			tot_abs[gk] = 0.0

		var c_sup_by_cid: Dictionary = {}
		var c_dem_by_cid: Dictionary = {}
		var c_is_dec: Dictionary = {}
		var c_pop_m: Dictionary = {}

		for rid_v in sim.regions_meta:
			var rid := str(rid_v)
			var ocid: String = str(sim.owners.get(rid, ""))
			if ocid == "":
				continue
			var cmeta: Dictionary = sim.countries.get(ocid, {})
			if cmeta.is_empty() or bool(cmeta.get("extinct", false)):
				continue
			var is_dec: bool = bool(cmeta.get("decentralized", false))
			var is_rec: bool = bool(cmeta.get("recognized", false))
			var tt: int = int(cmeta.get("tech_tier", 4))
			var sreg: Dictionary = _static_world_reg_cache.get(rid, {})
			var pm: float = float(sreg.get("pm", maxf(0.02, float(sim.regions_meta[rid_v].get("population", 0.1)))))
			if not c_sup_by_cid.has(ocid):
				c_sup_by_cid[ocid] = {}
				c_dem_by_cid[ocid] = {}
				c_is_dec[ocid] = is_dec
				c_pop_m[ocid] = 0.0
			var csup: Dictionary = c_sup_by_cid[ocid]
			var cdem: Dictionary = c_dem_by_cid[ocid]
			c_pop_m[ocid] = float(c_pop_m[ocid]) + pm

			var ind_scale: float = 1.0 if is_dec else clampf(1.0 + float(q_bucket * 13) * (0.0020 if tt == 1 else (0.0011 if is_rec else 0.0004)), 1.0, 2.8)
			if bool(sreg.get("has_sb", false)):
				var b_sup_m: Dictionary = sreg["b_sup"]
				for og in b_sup_m:
					csup[og] = float(csup.get(og, 0.0)) + float(b_sup_m[og]) * ind_scale
				var b_dem_m: Dictionary = sreg["b_dem"]
				for ig in b_dem_m:
					cdem[ig] = float(cdem.get(ig, 0.0)) + float(b_dem_m[ig]) * ind_scale
			else:
				csup["grain"] = float(csup.get("grain", 0.0)) + pm * (12.0 if is_dec else 18.0)
				csup["wood"] = float(csup.get("wood", 0.0)) + pm * (2.2 if is_dec else 2.6)
				if not is_dec:
					csup["fabric"] = float(csup.get("fabric", 0.0)) + pm * 5.2 * ind_scale
					csup["tools"] = float(csup.get("tools", 0.0)) + pm * 3.1 * ind_scale
					csup["clothes"] = float(csup.get("clothes", 0.0)) + pm * 7.0
				var gk_r: String = str(sreg.get("res_g", ""))
				if gk_r != "":
					var r_amt: float = pm * (5.5 if is_dec else 9.0)
					if gk_r == "fabric" and not is_dec:
						r_amt = pm * 16.0 * ind_scale
					csup[gk_r] = float(csup.get(gk_r, 0.0)) + r_amt

		# Aggregate consumer demand once per country instead of per region (1199 -> ~300)
		for ocid_k in c_sup_by_cid:
			var csup_m: Dictionary = c_sup_by_cid[ocid_k]
			var cdem_m: Dictionary = c_dem_by_cid[ocid_k]
			var dec_flag: bool = bool(c_is_dec.get(ocid_k, false))
			var c_pm: float = float(c_pop_m.get(ocid_k, 0.0))
			var cmeta_k: Dictionary = sim.countries.get(ocid_k, {})
			var sol_sc: float = clampf(float(cmeta_k.get("sol", 8.0)) / 9.5, 0.45, 2.2)
			var pop_scale_staple: float = (0.45 if dec_flag else 0.78) * sol_sc * c_pm
			var pop_scale_disc: float = (0.35 if dec_flag else 0.76) * pow(sol_sc, 1.35) * c_pm
			for n_entry in _world_need_goods:
				var g_k := str(n_entry[0])
				var psc := pop_scale_staple if bool(n_entry[2]) else pop_scale_disc
				cdem_m[g_k] = float(cdem_m.get(g_k, 0.0)) + float(n_entry[1]) * psc
			for gk_v in all_goods_k:
				var gk := str(gk_v)
				var sv := float(csup_m.get(gk, 0.0))
				var dv := float(cdem_m.get(gk, 0.0))
				tot_sup[gk] = float(tot_sup[gk]) + sv
				tot_dem[gk] = float(tot_dem[gk]) + dv
				if not dec_flag:
					tot_exp[gk] = float(tot_exp[gk]) + maxf(0.0, sv - dv) * 0.85
					tot_abs[gk] = float(tot_abs[gk]) + maxf(0.0, dv - sv) + dv * 0.08

		_world_country_io_cache = {
			"key": base_key,
			"c_sup": c_sup_by_cid,
			"c_dem": c_dem_by_cid,
			"c_dec": c_is_dec,
			"tot_sup": tot_sup,
			"tot_dem": tot_dem,
			"tot_exp": tot_exp,
			"tot_abs": tot_abs,
		}

	var w_sup: Dictionary = (_world_country_io_cache.get("tot_sup", {}) as Dictionary).duplicate()
	var w_dem: Dictionary = (_world_country_io_cache.get("tot_dem", {}) as Dictionary).duplicate()
	var acc_exp: Dictionary = (_world_country_io_cache.get("tot_exp", {}) as Dictionary).duplicate()
	var acc_abs: Dictionary = (_world_country_io_cache.get("tot_abs", {}) as Dictionary).duplicate()
	var cache_sup: Dictionary = _world_country_io_cache.get("c_sup", {})
	var cache_dem: Dictionary = _world_country_io_cache.get("c_dem", {})
	var cache_dec: Dictionary = _world_country_io_cache.get("c_dec", {})

	var p_cid := str(sim.player)
	if cache_sup.has(p_cid):
		var psup: Dictionary = cache_sup[p_cid]
		var pdem: Dictionary = cache_dem[p_cid]
		var p_dec: bool = bool(cache_dec.get(p_cid, false))
		for gk_v in Data.GOODS.keys():
			var gk := str(gk_v)
			var sv := float(psup.get(gk, 0.0))
			var dv := float(pdem.get(gk, 0.0))
			w_sup[gk] = maxf(0.0, float(w_sup[gk]) - sv)
			w_dem[gk] = maxf(0.0, float(w_dem[gk]) - dv)
			if not p_dec:
				acc_exp[gk] = maxf(0.0, float(acc_exp[gk]) - maxf(0.0, sv - dv) * 0.85)
				acc_abs[gk] = maxf(0.0, float(acc_abs[gk]) - (maxf(0.0, dv - sv) + dv * 0.08))

	var excl_cids: Array[String] = []
	for em_v in sim.embargoes:
		var ems := str(em_v)
		if ems != "" and ems != p_cid and not (ems in excl_cids):
			excl_cids.append(ems)
	if war_tgt != "" and war_tgt != p_cid and not (war_tgt in excl_cids):
		excl_cids.append(war_tgt)
	for ex_cid in excl_cids:
		if not cache_sup.has(ex_cid) or bool(cache_dec.get(ex_cid, false)):
			continue
		var esup: Dictionary = cache_sup[ex_cid]
		var edem: Dictionary = cache_dem[ex_cid]
		for gk_v in Data.GOODS.keys():
			var gk := str(gk_v)
			var sv := float(esup.get(gk, 0.0))
			var dv := float(edem.get(gk, 0.0))
			acc_exp[gk] = maxf(0.0, float(acc_exp[gk]) - maxf(0.0, sv - dv) * 0.85)
			acc_abs[gk] = maxf(0.0, float(acc_abs[gk]) - (maxf(0.0, dv - sv) + dv * 0.08))

	var gated := {
		"automobiles": (tech_mask & 1) != 0,
		"radios": (tech_mask & 2) != 0,
		"telephones": (tech_mask & 4) != 0,
		"electricity": (tech_mask & 8) != 0,
		"oil": (tech_mask & 16) != 0,
		"rubber": (tech_mask & 32) != 0,
		"steamers": (tech_mask & 64) != 0,
		"fertilizer": (tech_mask & 128) != 0,
		"explosives": (tech_mask & 128) != 0,
	}
	for gg in gated:
		if not bool(gated[gg]):
			w_sup[gg] = 0.0
			acc_exp[gg] = 0.0
			w_dem[gg] = 0.0
			acc_abs[gg] = 0.0

	_world_mkt_cache = {
		"key": ckey,
		"supply": w_sup,
		"demand": w_dem,
		"exportable": acc_exp,
		"absorbable": acc_abs,
	}
	return _world_mkt_cache


static func _clear_world_trade_fast(sim, sim_goods: Dictionary, free_trade: bool, flow_ref_in: Dictionary = {}) -> void:
	sim.tariff_revenue = 0.0
	sim.subvention_cost = 0.0
	sim.trade_used = 0.0
	sim.prestige_trade_income = 0.0
	sim.trade_balance_val = 0.0

	# Active Prestige Goods from Charters of Commerce
	var prestige_list: Array = sim.active_prestige_goods()
	var prestige_goods_set: Dictionary = {}
	for pg in prestige_list:
		var pg_g: String = str(pg.get("good", ""))
		if pg_g != "":
			prestige_goods_set[pg_g] = pg

	# --- Convoys / Merchant Marine & Trade Advantage (World Market + Charters of Commerce) ---
	var port_lv: float = 0.0
	var shipyard_lv: float = 0.0
	var steamer_lv: float = 0.0
	var canal_lv: float = 0.0
	var trade_centers: float = 0.0
	for rid in sim.owned_region_ids():
		var b: Dictionary = sim.buildings.get(rid, {})
		var pm_c: Dictionary = sim.production_methods.get(rid, {})
		if int(b.get("port", 0)) > 0:
			port_lv += float(b.get("port", 0)) * float(Data.sector_pm_info("port", str(pm_c.get("port", "basic"))).get("out_mult", 1.0))
		if int(b.get("shipyard", 0)) > 0:
			shipyard_lv += float(b.get("shipyard", 0)) * float(Data.sector_pm_info("shipyard", str(pm_c.get("shipyard", "basic"))).get("out_mult", 1.0))
		if int(b.get("steamer_shipyard", 0)) > 0:
			steamer_lv += float(b.get("steamer_shipyard", 0)) * float(Data.sector_pm_info("steamer_shipyard", str(pm_c.get("steamer_shipyard", "basic"))).get("out_mult", 1.0))
		if int(b.get("monument_canal", 0)) > 0:
			canal_lv += float(b.get("monument_canal", 0)) * float(Data.sector_pm_info("monument_canal", str(pm_c.get("monument_canal", "basic"))).get("out_mult", 1.0))
		if int(b.get("trade_center", 0)) > 0:
			trade_centers += float(b.get("trade_center", 0)) * float(Data.sector_pm_info("trade_center", str(pm_c.get("trade_center", "basic"))).get("out_mult", 1.0))

	var raw_convoys: float = 35.0 + port_lv * 22.0 + shipyard_lv * 16.0 + steamer_lv * 28.0 + canal_lv * 45.0
	if "steam_navy" in sim.completed_tech:
		raw_convoys *= 1.20
	if "steam_ships" in sim.completed_tech:
		raw_convoys *= 1.25
	if "build_suez" in sim.completed_decisions:
		raw_convoys += 35.0
	if "build_panama" in sim.completed_decisions:
		raw_convoys += 40.0
	for cid_comp in sim.companies:
		var ch_id: String = str(sim.company_charters.get(cid_comp, ""))
		if ch_id != "" and Data.COMPANY_CHARTERS.has(ch_id):
			raw_convoys += float(Data.COMPANY_CHARTERS[ch_id].get("convoy", 0.0))
	var cold_mult: float = clampf(1.0 - sim.cold_level() * 0.14, 0.72, 1.0)
	var blockade_mult: float = 0.76 if sim.conflict.is_active() else 1.0
	sim.convoys = roundf(maxf(20.0, raw_convoys * cold_mult * blockade_mult))
	sim.convoys_used = 0.0

	var mon_std: Dictionary = Data.MONETARY_STANDARDS.get(sim.monetary_standard, Data.MONETARY_STANDARDS.get("bimetallism", {}))
	var mon_st: Dictionary = Data.MONETARY_STANCES[clampi(int(sim.monetary_stance) + 2, 0, Data.MONETARY_STANCES.size() - 1)]
	var adv: float = 12.0 + float(sim.prestige) * 0.24 + trade_centers * 4.5 + canal_lv * 12.0 + float(mon_std.get("trade_adv", 0.0))
	if free_trade:
		adv += 18.0
	if "steam_ships" in sim.completed_tech:
		adv += 15.0
	if "stock_exchange" in sim.completed_tech:
		adv += 10.0
	if "central_banking" in sim.completed_tech:
		adv += 12.0
	if "build_suez" in sim.completed_decisions:
		adv += 20.0
	if "build_panama" in sim.completed_decisions:
		adv += 22.0
	if "zollverein_pact" in sim.completed_decisions:
		adv += 18.0
	if "metric_system_reform" in sim.completed_decisions:
		adv += 10.0
	if "transoceanic_telegraph" in sim.completed_decisions:
		adv += 14.0
	adv += float(prestige_goods_set.size()) * 4.0
	for cid_comp in sim.companies:
		var ch_id: String = str(sim.company_charters.get(cid_comp, ""))
		if ch_id != "" and Data.COMPANY_CHARTERS.has(ch_id):
			adv += float(Data.COMPANY_CHARTERS[ch_id].get("adv", 0.0))
	var bloc_id: String = str(sim.power_bloc.get("identity", ""))
	if bloc_id != "" and Data.BLOC_IDENTITIES.has(bloc_id):
		adv += float(Data.BLOC_IDENTITIES[bloc_id].get("adv", 0.0))
	if "market_unification" in sim.power_bloc.get("principles", []):
		var mu_m: float = float(sim.bloc_principle_mult("market_unification")) if sim.has_method("bloc_principle_mult") else 1.0
		adv += 14.0 * mu_m
		raw_convoys *= 1.0 + 0.15 * mu_m
		sim.convoys = roundf(maxf(20.0, raw_convoys * cold_mult * blockade_mult))
	adv += sim.tech_mod("trade") * 100.0
	adv += float(mini(sim.trade_pacts.size(), 6)) * 6.0
	adv += float(mini(sim.treaty_ports.size(), 4)) * 9.0
	adv -= float(mini(sim.embargoes.size(), 5)) * 4.0
	# 事件持久标记（如世博会贸易代表团）的贸易声誉加成：直接写 trade_advantage
	# 会被本重算吞掉，故走标记-消费模式。
	adv += sim.trade_adv_bonus
	sim.trade_advantage = roundf(maxf(5.0, adv))

	var reach_mult: float = 1.0 + float(mini(sim.trade_pacts.size(), 6)) * 0.08 + float(mini(sim.treaty_ports.size(), 4)) * 0.06
	if bloc_id == "trade_league" or "market_unification" in sim.power_bloc.get("principles", []):
		var mu_r: float = float(sim.bloc_principle_mult("market_unification")) if ("market_unification" in sim.power_bloc.get("principles", []) and sim.has_method("bloc_principle_mult")) else 1.0
		reach_mult += 0.16 * mu_r
	reach_mult -= float(mini(sim.embargoes.size(), 4)) * 0.07
	reach_mult = clampf(reach_mult, 0.55, 2.2)
	var is_isolationist: bool = "isolationism" in sim.passed_laws
	var effective_cap: float = 0.0 if is_isolationist else maxf(0.0, sim.trade_capacity * reach_mult * (0.85 + minf(sim.trade_advantage, 120.0) / 400.0))
	sim.trade_capacity = effective_cap
	var adv_price_edge: float = clampf((sim.trade_advantage - 25.0) * 0.0012, -0.04, 0.12)

	# --- Dynamic Global World Prices & Real World Supply/Demand (Zero Martian Goods) ---
	var wm_data: Dictionary = _world_physical_market(sim)
	var wm_sup: Dictionary = wm_data.get("supply", {})
	var wm_dem: Dictionary = wm_data.get("demand", {})
	var wm_exp: Dictionary = wm_data.get("exportable", {})
	var wm_abs: Dictionary = wm_data.get("absorbable", {})
	var active_ind_inputs: Dictionary = {}
	for rid_ai in sim.buildings:
		var bmap_ai: Dictionary = sim.buildings[rid_ai]
		for bid_ai in bmap_ai:
			if int(bmap_ai[bid_ai]) <= 0 or not Data.BUILDINGS.has(bid_ai):
				continue
			for in_g_ai in Data.BUILDINGS[bid_ai].get("input", {}):
				active_ind_inputs[str(in_g_ai)] = true
	var conflict_war: bool = sim.conflict.is_active()
	var global_war_int: float = _global_war_intensity(sim)
	var drift_map: Dictionary = sim.econ_ledger.get("world_good_drift", {}) if (sim.econ_ledger is Dictionary and sim.econ_ledger.get("world_good_drift", null) is Dictionary) else {}
	var per_good_max: float = maxf(effective_cap * 0.18, effective_cap / maxf(float(Data.GOODS.size()) * 0.35, 1.0))
	var candidates: Array = []

	for good in sim_goods:
		var market: Dictionary = sim_goods[good]
		var base_p: float = float(market.base)
		var macro_drift: float = clampf(float(drift_map.get(good, 0.0)), -0.26, 0.32)
		var w_sup_g: float = maxf(0.0, float(wm_sup.get(good, 0.0)))
		var w_dem_g: float = maxf(0.0, float(wm_dem.get(good, 0.0)))
		var w_exp_cap: float = maxf(0.0, float(wm_exp.get(good, 0.0)))
		var w_abs_cap: float = maxf(0.0, float(wm_abs.get(good, 0.0)))
		var w_imbal: float = 0.0
		var w_tot := maxf(w_sup_g, w_dem_g)
		if w_tot > 1.0:
			w_imbal = clampf(0.65 * (w_dem_g - w_sup_g) / w_tot, -0.45, 0.85)
		elif w_dem_g > 0.0:
			w_imbal = 0.65
		var war_bump: float = 0.0
		if good in ["arms", "ammunition", "artillery", "explosives", "steamers", "ships", "steel"]:
			war_bump = (0.14 if conflict_war else 0.0) + global_war_int * 0.14
		elif good in ["coal", "iron", "oil", "rubber"]:
			war_bump = global_war_int * 0.06
		var w_factor: float = clampf(1.0 + w_imbal + macro_drift + war_bump, 0.42, 2.40)
		var wp: float = base_p * w_factor
		market.world_price = wp
		market.world_supply = w_sup_g
		market.world_demand = w_dem_g
		market.world_balance = roundf(w_sup_g - w_dem_g)
		sim.world_prices[good] = wp

		var flow_src_w: Dictionary = flow_ref_in if not flow_ref_in.is_empty() else sim.trade_flows_prev
		var prev_exp_damped: float = maxf(0.0, float(flow_src_w.get(good, {}).get("export", 0.0))) * 0.85
		var dom_demand: float = maxf(0.0, float(market.demand) - prev_exp_damped)
		market.demand = dom_demand
		var is_pg: bool = prestige_goods_set.has(good)
		var domestic: float = base_p * (1.0 + clampf((dom_demand - market.supply) / maxf(maxf(dom_demand, market.supply), 1.0), -0.75, 0.75))
		var fx_rate: float = clampf(float(sim.currency_value), 0.55, 1.35)
		var fx_edge: float = clampf(float(mon_st.get("export_edge", 0.0)) + (1.0 - fx_rate) * 0.45, -0.18, 0.25)
		# 关税先算：进口到岸价 = 世界价/汇率 × (1+税率)，税率进入进口决策本身。
		var rate_g: float = 0.0 if free_trade else float(Data.TARIFF_RATES[int(sim.tariffs.get(good, 1))])
		if sim.trade_pacts.size() > 0 or bloc_id == "trade_league":
			rate_g *= 0.65
		if "mercantilism" in sim.passed_laws:
			rate_g *= 1.15
		var imp_wp_fx: float = wp / fx_rate * (1.0 + rate_g)
		var gap: float = (imp_wp_fx - domestic) / maxf(imp_wp_fx, 0.1)
		var ex_wp: float = wp * (1.12 if is_pg else 1.0) * (1.0 + fx_edge)
		var ex_gap: float = (ex_wp - domestic) / maxf(ex_wp, 0.1)
		var sub_mode: int = int(sim.subventions.get(good, 0))
		var trade_dir: String = ""
		var desired: float = 0.0
		var edge: float = absf(gap)
		var score_mult: float = 1.0
		var dir_elast: float = 1.0
		if (ex_gap > 0.035 or (sub_mode == 1 and ex_gap > -0.06) or (is_pg and ex_gap > -0.02)) and market.supply > dom_demand and w_abs_cap > 0.25:
			trade_dir = "export"
			desired = minf(w_abs_cap, maxf(0.0, (market.supply - dom_demand) * (0.88 if (sub_mode == 1 or is_pg) else 0.68)))
			edge = absf(ex_gap) + (0.08 if sub_mode == 1 else 0.0) + (0.10 if is_pg else 0.0)
			if is_pg:
				score_mult *= 12.0
		elif (gap < -0.035 or (sub_mode == -1 and gap < 0.06)) and dom_demand > market.supply and w_exp_cap > 0.25:
			trade_dir = "import"
			var is_act_in: bool = active_ind_inputs.has(good)
			var imp_cov_tgt: float = 0.95 if (is_act_in and market.supply < dom_demand * 0.75) else (0.85 if sub_mode == -1 else 0.72)
			desired = maxf(0.0, (dom_demand - market.supply) * imp_cov_tgt)
			# 进口量对到岸价弹性：到岸价相对国内价越贵，进口意愿越低（关税抑制进口并分流全球出口商）；且严格受世界实际可出口盈余约束。
			var price_adv: float = (domestic - imp_wp_fx) / maxf(domestic, 0.1)
			var import_elast: float = clampf(0.55 + 1.6 * price_adv, 0.12, 1.35)
			dir_elast = clampf(0.28 + 0.72 * (import_elast / 1.15), 0.15, 1.0)
			var w_exp_bid: float = w_exp_cap * dir_elast
			desired = minf(w_exp_bid, desired * import_elast)
			edge += (0.08 if sub_mode == -1 else 0.0)
			var deficit_ratio: float = clampf((dom_demand - market.supply) / maxf(dom_demand, 1.0), 0.0, 1.0)
			score_mult = 1.0 + 2.4 * deficit_ratio
			if deficit_ratio >= 0.25:
				score_mult *= (1.0 + 8.0 * deficit_ratio)
			if _PRIORITY_RELIEF_GOODS.has(good):
				score_mult *= 1.45
			if (is_act_in or good == "grain") and market.supply < dom_demand * 0.65:
				score_mult *= (18.0 if is_act_in else 6.0)
		if desired > 0.25:
			var is_ind_urg: bool = (trade_dir == "import" and (active_ind_inputs.has(good) or good == "grain") and market.supply < dom_demand * 0.55)
			candidates.append({
				"good": good,
				"dir": trade_dir,
				"desired": desired,
				"sub_mode": sub_mode,
				"is_pg": is_pg,
				"ind_urgent": is_ind_urg,
				"rate": rate_g,
				"elast": dir_elast,
				"score": minf(desired, per_good_max * 1.45) * base_p * maxf(edge, 0.20 if is_ind_urg else 0.05) * score_mult
			})
		sim.trade_flows[good] = {"import": 0.0, "export": 0.0, "world_price": wp, "prestige_good": is_pg}

	candidates.sort_custom(func(a, b): return a.score > b.score)
	var rem_cap: float = effective_cap
	var rem_conv: float = sim.convoys
	var top_goods_moved: Array = []

	for cand in candidates:
		var good: String = cand.good
		var market: Dictionary = sim_goods[good]
		var wp: float = market.world_price
		var sub_mode: int = cand.sub_mode
		var is_pg: bool = bool(cand.get("is_pg", false))
		var conv_per_unit: float = 0.38 if sim.treaty_ports.size() == 0 else 0.32
		var max_by_conv: float = rem_conv / conv_per_unit
		var pg_quota: float = 1.30 if (is_pg and cand.dir == "export") else 1.0
		var urg_quota: float = 2.80 if bool(cand.get("ind_urgent", false)) else 1.0
		var dir_quota: float = float(cand.get("elast", 1.0)) if cand.dir == "import" else 1.0
		var limit: float = minf(rem_cap, minf(max_by_conv, per_good_max * (1.35 if sub_mode != 0 else 1.0) * pg_quota * urg_quota * dir_quota))
		var qty: float = minf(cand.desired, limit)
		if qty <= 0.1:
			continue

		var flow: Dictionary = sim.trade_flows[good]
		# 结算使用候选阶段算好的同一税率：关税收入 = 实际成交额 × 税率。
		var rate: float = float(cand.get("rate", 0.0))

		var moved_val: float = qty * wp
		if cand.dir == "import":
			flow.import = qty
			market.supply += qty
			var eff_wp: float = wp * (1.0 - adv_price_edge * 0.5) / clampf(float(sim.currency_value), 0.55, 1.35)
			moved_val = qty * eff_wp
			sim.trade_balance_val -= moved_val
			if sub_mode == -1:
				sim.subvention_cost += moved_val * 0.12
			else:
				sim.tariff_revenue += moved_val * rate
		else:
			flow.export = qty
			market.supply -= qty
			var eff_wp_ex: float = wp * (1.0 + adv_price_edge) * (1.12 if is_pg else 1.0)
			moved_val = qty * eff_wp_ex
			sim.trade_balance_val += moved_val
			if is_pg:
				sim.prestige_trade_income += qty * wp * 0.08
			if sub_mode == 1:
				sim.subvention_cost += moved_val * 0.12
			elif not free_trade:
				sim.tariff_revenue += moved_val * (rate * 0.45)

		sim.trade_used += qty
		sim.convoys_used += qty * conv_per_unit
		rem_cap = maxf(0.0, rem_cap - qty)
		rem_conv = maxf(0.0, rem_conv - qty * conv_per_unit)
		top_goods_moved.append({"good": good, "dir": cand.dir, "qty": qty, "val": moved_val, "pg": is_pg})

	sim.convoys_used = roundf(sim.convoys_used)

	for good in sim_goods:
		var market: Dictionary = sim_goods[good]
		market.price = market.base * (1.0 + clampf((market.demand - market.supply) / maxf(maxf(market.demand, market.supply), 1.0), -0.75, 0.75))
		market.change = (market.price / market.base - 1.0) * 100.0

	# --- Active Bilateral Partner Routing Table with Signed Net Trade Balance ---
	var partner_pool := ["GBR", "FRA", "USA", "PRU", "RUS", "CHI", "BRZ", "BIC", "TUR", "NET", "AUS", "JAP", "SPA", "POR", "BEL", "SAR", "SWE", "EGY", "SIA", "ARG", "MEX"]
	for extra_list in [sim.trade_pacts, sim.treaty_ports, sim.power_bloc.get("members", [])]:
		for extra_cid in extra_list:
			if str(extra_cid) not in partner_pool:
				partner_pool.append(str(extra_cid))
	var ranked_partners: Array = []
	for pid in partner_pool:
		if pid == sim.player or not sim.countries.has(pid) or (pid in sim.embargoes) or sim.is_country_extinct(pid):
			continue
		var rel: float = float(sim.relations.get(pid, 0))
		var pact_bonus: float = 45.0 if (pid in sim.trade_pacts) else 0.0
		var port_bonus: float = 35.0 if (pid in sim.treaty_ports) else 0.0
		var bloc_bonus: float = 40.0 if (pid in sim.power_bloc.get("members", [])) else 0.0
		var same_cur: bool = sim.shares_currency_with(pid)
		var zone_bonus: float = 25.0 if same_cur else 0.0
		var prest: float = float(sim.countries[pid].get("prestige", 10))
		var affinity: float = maxf(2.0, prest * 0.35 + rel * 0.6 + pact_bonus + port_bonus + bloc_bonus + zone_bonus)
		ranked_partners.append({"cid": pid, "name": str(sim.countries[pid].get("name", pid)), "score": affinity, "pact": (pid in sim.trade_pacts), "port": (pid in sim.treaty_ports), "bloc": (pid in sim.power_bloc.get("members", [])), "same_currency": same_cur})
	ranked_partners.sort_custom(func(a, b): return a.score > b.score)

	var exp_moves: Array = []
	var imp_moves: Array = []
	var tot_exp_val: float = 0.0
	var tot_imp_val: float = 0.0
	var tot_exp_qty: float = 0.0
	var tot_imp_qty: float = 0.0
	for mv in top_goods_moved:
		if str(mv.get("dir", "export")) == "export":
			exp_moves.append(mv)
			tot_exp_val += float(mv.get("val", 0.0))
			tot_exp_qty += float(mv.get("qty", 0.0))
		else:
			imp_moves.append(mv)
			tot_imp_val += float(mv.get("val", 0.0))
			tot_imp_qty += float(mv.get("qty", 0.0))
	exp_moves.sort_custom(func(a, b): return float(a.val) > float(b.val))
	imp_moves.sort_custom(func(a, b): return float(a.val) > float(b.val))

	# Split partner pool weights cleanly across export-leaning vs import-leaning bilateral pairs so
	# countries supplying our imports naturally register trade deficits (逆差) when imports > exports!
	var built_partners: Array = []
	var partner_cap: int = mini(6, ranked_partners.size())
	if partner_cap > 0:
		var exp_weights: Array[float] = []
		var imp_weights: Array[float] = []
		var exp_wsum: float = 0.0
		var imp_wsum: float = 0.0
		for idx in range(partner_cap):
			var rp_w: Dictionary = ranked_partners[idx]
			var pid_w: String = str(rp_w.cid)
			var base_w: float = maxf(4.0, float(rp_w.score))
			var c_meta_w: Dictionary = sim.countries.get(pid_w, {})
			var c_gdp_w: float = maxf(1.0, float(c_meta_w.get("gdp", 5.0)))
			var is_ind_w: bool = int(c_meta_w.get("tech_tier", 3)) <= 2
			# Industrial majors export finished goods to us when we run import bias; agrarian/regional partners absorb exports
			var e_bias: float = 0.62 + 0.55 * float((idx + 1) % 2) + (0.28 if (pid_w in sim.treaty_ports) else 0.0) + (0.20 if not is_ind_w else 0.0)
			var i_bias: float = 0.55 + 0.65 * float(idx % 2) + (0.35 if is_ind_w else 0.0) + clampf(c_gdp_w / 120.0, 0.0, 0.35)
			var ew: float = base_w * e_bias
			var iw: float = base_w * i_bias
			exp_weights.append(ew)
			imp_weights.append(iw)
			exp_wsum += ew
			imp_wsum += iw
		for idx in range(partner_cap):
			var rp: Dictionary = ranked_partners[idx]
			var cid_p: String = str(rp.cid)
			var ew_share: float = exp_weights[idx] / maxf(exp_wsum, 0.001)
			var iw_share: float = imp_weights[idx] / maxf(imp_wsum, 0.001)
			var p_exp_val: float = tot_exp_val * ew_share
			var p_imp_val: float = tot_imp_val * iw_share
			var p_exp_qty: float = tot_exp_qty * ew_share
			var p_imp_qty: float = tot_imp_qty * iw_share
			var net_bal: float = p_exp_val - p_imp_val
			var is_net_exp: bool = net_bal >= 0.0
			var main_mv: Dictionary = {}
			if is_net_exp and not exp_moves.is_empty():
				main_mv = exp_moves[idx % exp_moves.size()]
			elif not is_net_exp and not imp_moves.is_empty():
				main_mv = imp_moves[idx % imp_moves.size()]
			elif not top_goods_moved.is_empty():
				main_mv = top_goods_moved[idx % top_goods_moved.size()]
			else:
				main_mv = {"good": "grain", "dir": "export" if is_net_exp else "import"}
			if sim.ai_ledgers is Dictionary:
				if not sim.ai_ledgers.has(cid_p) or not (sim.ai_ledgers[cid_p] is Dictionary):
					sim.ai_ledgers[cid_p] = {}
				sim.ai_ledgers[cid_p]["exports_to"] = roundf(p_exp_val)
				sim.ai_ledgers[cid_p]["imports_from"] = roundf(p_imp_val)
			built_partners.append({
				"cid": cid_p,
				"name": rp.name,
				"good": str(main_mv.get("good", "grain")),
				"dir": "export" if is_net_exp else "import",
				"volume": roundf(p_exp_qty if is_net_exp else p_imp_qty),
				"value": roundf(p_exp_val + p_imp_val),
				"exports_to": roundf(p_exp_val),
				"imports_from": roundf(p_imp_val),
				"net_balance": roundf(net_bal),
				"pact": rp.pact,
				"port": rp.port,
				"bloc": rp.bloc,
				"same_currency": bool(rp.get("same_currency", false)),
				"score": rp.score,
			})
	sim.trade_partners = built_partners


static func _compute_budget(sim, market_va: Dictionary = {}) -> void:
	var b_gdp: float = float(market_va.get("building_gdp", 0.0))
	var s_gdp: float = float(market_va.get("subsistence_gdp", 0.0))
	var c_gdp: float = float(market_va.get("civic_gdp", 0.0))
	var trade_gdp: float = maxf(0.0, sim.trade_used * 18.0 + sim.prestige_trade_income * 1.2) * 52.0
	sim.gdp = maxf(50000.0, b_gdp + s_gdp + c_gdp + trade_gdp)
	sim.gdp_breakdown = {
		"total": sim.gdp,
		"building": b_gdp,
		"subsistence": s_gdp,
		"civic": c_gdp,
		"trade": trade_gdp,
		"gross_output": float(market_va.get("gross_output_yr", 0.0)),
		"input_cost": float(market_va.get("input_cost_yr", 0.0)),
	}
	if sim.countries.has(sim.player):
		sim.countries[sim.player]["gdp"] = sim.gdp / 1000000.0

	var tax_mult: float = 1.0
	var active_tax_law: String = sim.active_law_in_group("tax")
	if active_tax_law == "land_tax":
		tax_mult = 0.88
	elif active_tax_law == "taxation":
		tax_mult = 1.14
	elif active_tax_law == "graduated_taxation":
		tax_mult = 1.24
	elif active_tax_law == "consumption_based_taxation":
		tax_mult = 0.42
	if "central_banking" in sim.completed_tech:
		tax_mult += 0.10
	if "monetary_standard" in sim.completed_tech:
		tax_mult += 0.06

	# 外资收益按东道国实际财政能力计：东道国财政基座×利润份额按建筑等级摊分，
	# 记为应收份额 fi_claim_by_cid，周结算由对方国库 ai_pay 实付（见 simulation），
	# 不再按世界商品价格凭空估算收益。
	var fi_claim_by_cid: Dictionary = {}
	var fi_income: float = 0.0
	var host_levels: Dictionary = {}
	for rid_h in sim.owners:
		var hc: String = str(sim.owners[rid_h])
		if hc == "" or hc == sim.player:
			continue
		var bl: int = 0
		var scen_regs: Dictionary = Data.COUNTRY_SCENARIOS.get(hc, {}).get("regions", {})
		if scen_regs.has(rid_h):
			for bid_s in scen_regs[rid_h]:
				bl += int(scen_regs[rid_h][bid_s])
		if bl <= 0:
			var pop_h: float = float(sim.regions_meta.get(rid_h, {}).get("population", 0.2))
			bl = maxi(3, int(round(pop_h * 10.0)) + 2)
		var fi_h: Dictionary = sim.foreign_investments.get(rid_h, {})
		for bid_fh in fi_h:
			bl += int(fi_h[bid_fh])
		host_levels[hc] = int(host_levels.get(hc, 0)) + bl
	for rid_fi in sim.foreign_investments:
		var host_cid: String = str(sim.owners.get(rid_fi, ""))
		if host_cid == "" or host_cid == sim.player:
			continue
		var bmap_fi: Dictionary = sim.foreign_investments[rid_fi]
		var fi_pool: float = sim.country_fiscal_base(host_cid) * 0.42
		var per_level: float = fi_pool / maxf(1.0, float(host_levels.get(host_cid, 1)))
		for bid_fi in bmap_fi:
			var fi_lvls: float = float(int(bmap_fi[bid_fi]))
			if fi_lvls <= 0.0:
				continue
			var fi_claim: float = fi_lvls * per_level * 0.55
			fi_income += fi_claim
			fi_claim_by_cid[host_cid] = float(fi_claim_by_cid.get(host_cid, 0.0)) + fi_claim
	if "foreign_investment" in sim.power_bloc.get("principles", []):
		var fi_bm: float = 1.0 + 0.25 * (float(sim.bloc_principle_mult("foreign_investment")) if sim.has_method("bloc_principle_mult") else 1.0)
		fi_income *= fi_bm
		for fc in fi_claim_by_cid:
			fi_claim_by_cid[fc] = float(fi_claim_by_cid[fc]) * fi_bm
	sim.econ_ledger["fi_claim_by_cid"] = fi_claim_by_cid
	sim.foreign_investment_income = fi_income

	# Subject tributes
	var trib: float = 0.0
	var bloc_id: String = str(sim.power_bloc.get("identity", ""))
	var trib_mult: float = 1.0
	if bloc_id == "sovereign_empire":
		trib_mult += 0.20
	if "exploitation_of_members" in sim.power_bloc.get("principles", []):
		var ex_bm: float = float(sim.bloc_principle_mult("exploitation_of_members")) if sim.has_method("bloc_principle_mult") else 1.0
		trib_mult += 0.30 * ex_bm
	for sub_cid in sim.subject_ids():
		var sbase: float = sim.country_fiscal_base(str(sub_cid))
		var stype: String = str(sim.countries.get(sub_cid, {}).get("subject_type", ""))
		var tier: int = int(sim.subject_autonomy.get(sub_cid, Data.SUBJECT_TYPES.get(stype, {}).get("tier", 1)))
		var tier_id: String = str(Data.SUBJECT_TIER_ORDER[clampi(tier, 0, Data.SUBJECT_TIER_ORDER.size() - 1)])
		var tier_rate: float = float(Data.SUBJECT_TYPES.get(tier_id, {}).get("tribute_rate", 0.75))
		trib += sbase * 0.4 * tier_rate * trib_mult
	sim.subject_tribute_income = trib

	# Canal tolls: paid only to endpoint controlling nations; a single country holding both ends earns 1.0x (never 2x!)
	var world_trade_scale: float = clampf(sim.gdp / 6000000.0, 0.65, 2.2)
	var canal_res: Dictionary = evaluate_canal_tolls(sim, world_trade_scale)
	var c_inc: float = float(canal_res.get("player_income", 0.0))
	var suez_open: bool = ("build_suez" in sim.completed_decisions)
	sim.canal_income = c_inc
	sim.canal_breakdown = canal_res.get("breakdown", [])

	var st_total := 0.0
	var st_paid_total := 0.0
	var st_bypass_convoy := 0.0
	var st_list: Array = []
	var route_mode: String = str(sim.strait_routing_mode) if str(sim.strait_routing_mode) in ["auto", "direct", "avoid_heavy"] else "auto"
	var player_trade_scale: float = clampf(float(sim.convoys_used) / 160.0, 0.25, 2.5)
	for st in Data.STRAITS:
		var st_id: String = str(st.id)
		var pol_id: String = str(sim.strait_policies.get(st_id, "standard_toll"))
		var pol_spec: Dictionary = Data.STRAIT_POLICIES.get(pol_id, Data.STRAIT_POLICIES["standard_toll"])
		var toll_mult: float = float(pol_spec.get("toll_mult", 1.0))
		var traf_mult: float = float(pol_spec.get("traffic_mult", 1.0))
		var divert_fac: float = float(pol_spec.get("divert_factor", 0.0))
		var max_divert: float = float(st.get("bypass_max_divert", 0.35))
		var bypass_convoy_k: float = float(st.get("bypass_convoy_extra", 0.28))
		var bypass_nm: String = str(st.get("bypass_name", "外海绕行航线"))
		# Global shipping naturally diverts around punitive tolls (prevents infinite toll extraction),
		# yet normal/low tolls keep ~88%-100% of ships transiting directly through the strait!
		var global_divert: float = 1.0 if pol_id == "military_closure" else clampf(max_divert * divert_fac, 0.0, 0.78)
		var strait_pass_ratio: float = 0.15 if pol_id == "military_closure" else clampf(1.0 - global_divert, 0.22, 1.0)
		var ctrl_count := 0
		var primary_owner := ""
		var ctrl_owners: Array = []
		for srid in st.get("regions", []):
			var ow: String = str(sim.owners.get(str(srid), ""))
			if ow != "" and not (ow in ctrl_owners):
				ctrl_owners.append(ow)
			if primary_owner == "" and ow != "":
				primary_owner = ow
			if ow == sim.player or (ow != "" and str(sim.countries.get(ow, {}).get("subject_of", "")) == sim.player):
				ctrl_count += 1
				primary_owner = ow
		var ctrl_frac: float = float(ctrl_count) / maxf(1.0, float(st.get("regions", []).size()))
		var raw_traffic: float = float(st.get("base_traffic", 250.0)) * traf_mult * world_trade_scale
		if st_id == "bab_el_mandeb" and suez_open:
			raw_traffic *= float(st.get("suez_boost", 2.0))
		var eff_traffic: float = raw_traffic * strait_pass_ratio
		var eff_rate: float = float(st.get("rate", 8.0)) * toll_mult
		var gross_st: float = eff_traffic * eff_rate
		var own_st: float = gross_st * ctrl_frac
		st_total += own_st
		# Player maritime exposure to foreign-controlled straits: trade-off between paying strait tolls vs longer bypass convoys
		var p_divert := 0.0
		var p_toll := 0.0
		var p_extra_convoy := 0.0
		if ctrl_frac < 0.99:
			var foreign_share: float = 1.0 - ctrl_frac
			if pol_id == "military_closure":
				p_divert = 1.0
			elif pol_id == "heavy_toll":
				p_divert = 0.0 if route_mode == "direct" else (minf(0.84, max_divert + 0.24) if route_mode == "avoid_heavy" else max_divert)
			elif pol_id == "standard_toll":
				p_divert = 0.0 if route_mode == "direct" else (max_divert * 0.12 if route_mode == "auto" else max_divert * 0.20)
			else:
				p_divert = 0.0
			var base_p_flow: float = float(st.get("base_traffic", 250.0)) * 0.095 * player_trade_scale * foreign_share
			p_toll = base_p_flow * (1.0 - p_divert) * eff_rate
			p_extra_convoy = base_p_flow * p_divert * bypass_convoy_k * 0.35
			st_paid_total += p_toll
			st_bypass_convoy += p_extra_convoy
		st_list.append({
			"id": st_id, "name": str(st.name), "node": str(st.node),
			"owner": primary_owner, "controllers": ctrl_owners,
			"controlled": ctrl_count > 0, "ctrl_frac": ctrl_frac,
			"policy": pol_id, "traffic": eff_traffic, "effective_rate": eff_rate,
			"income": own_st, "potential": gross_st,
			"bypass_name": bypass_nm, "bypass_divert_ratio": global_divert,
			"strait_pass_ratio": strait_pass_ratio, "player_divert_ratio": p_divert,
			"player_toll_paid": p_toll, "player_extra_convoy": p_extra_convoy,
		})
	sim.strait_income = st_total
	sim.strait_toll_paid = st_paid_total
	sim.strait_bypass_convoy_extra = st_bypass_convoy
	sim.convoys_used += st_bypass_convoy
	sim.strait_breakdown = st_list

	# War reparations
	var rep_inc: float = 0.0
	for rep_cid in sim.war_reparations:
		rep_inc += float(sim.war_reparations[rep_cid].get("amount", 0.0))
	sim.reparation_income = rep_inc

	var sub_tax_eff: float = 0.36 if active_tax_law == "land_tax" else (0.18 if active_tax_law == "consumption_based_taxation" else 0.26)
	var taxable_gdp_yr: float = b_gdp + c_gdp + trade_gdp + s_gdp * sub_tax_eff

	# Consumption taxes (taxing household purchases & formal/informal retail coverage)
	var c_tax_raw: float = 0.0
	for cg in sim.consumption_taxes:
		if sim.goods.has(cg):
			var gspec: Dictionary = sim.goods[cg]
			var avail_sup: float = maxf(0.0, float(gspec.supply))
			var house_dem: float = maxf(0.0, float(sim.pop_needs_demand.get(cg, gspec.demand)))
			var tax_vol: float = house_dem * clampf(avail_sup / maxf(house_dem, 0.1), 0.18, 1.0)
			c_tax_raw += tax_vol * float(gspec.price) * 0.18
	if active_tax_law == "consumption_based_taxation":
		c_tax_raw = maxf(taxable_gdp_yr / 52.0 * 0.032, c_tax_raw * 1.45)
	sim.consumption_tax_revenue = c_tax_raw * (1.0 - sim.tax_waste_ratio * 0.5)

	# 5-Tier Taxation + Disaggregated Tax Base Breakdown
	var tier_idx: int = clampi(int(sim.tax_level), 0, Data.TAX_TIERS.size() - 1)
	var tier_spec: Dictionary = Data.TAX_TIERS[tier_idx]
	var tier_rate: float = float(tier_spec.get("rate", 0.130))
	var direct_tax_raw: float = (taxable_gdp_yr / 52.0) * tier_rate * tax_mult
	sim.tax_waste_amount = direct_tax_raw * sim.tax_waste_ratio
	var direct_tax_net: float = direct_tax_raw - sim.tax_waste_amount

	var land_share := 0.14
	var pc_share := 0.24
	var inc_share := 0.52
	var div_share := 0.10
	match active_tax_law:
		"land_tax":
			land_share = 0.62; pc_share = 0.22; inc_share = 0.16; div_share = 0.0
		"taxation":
			land_share = 0.08; pc_share = 0.20; inc_share = 0.58; div_share = 0.14
		"graduated_taxation":
			land_share = 0.04; pc_share = 0.10; inc_share = 0.42; div_share = 0.44
		"consumption_based_taxation":
			land_share = 0.35; pc_share = 0.40; inc_share = 0.25; div_share = 0.0
	sim.tax_breakdown = {
		"land": direct_tax_net * land_share,
		"per_capita": direct_tax_net * pc_share,
		"income": direct_tax_net * inc_share,
		"dividend": direct_tax_net * div_share,
		"consumption": sim.consumption_tax_revenue,
		"waste": sim.tax_waste_amount,
		"law_id": active_tax_law,
		"tier_short": str(tier_spec.get("short", "适中")),
	}

	var mon_std: Dictionary = Data.MONETARY_STANDARDS.get(sim.monetary_standard, Data.MONETARY_STANDARDS["bimetallism"])
	var mon_st: Dictionary = Data.MONETARY_STANCES[clampi(int(sim.monetary_stance) + 2, 0, Data.MONETARY_STANCES.size() - 1)]
	var has_dyn: bool = "dynamite" in sim.completed_tech or "nitroglycerin" in sim.completed_tech
	var gold_out_val := 0.0
	var silver_out_val := 0.0
	var fd_lv: int = 0
	for rid_m in sim.owned_region_ids():
		var bmap_m: Dictionary = sim.buildings.get(rid_m, {})
		var beff_m: Dictionary = sim.building_efficiencies.get(rid_m, {})
		var acc_m: float = clampf(float(sim.market_access.get(rid_m, 0.85)), 0.45, 1.0)
		var res_m: String = str(sim.regions_meta.get(rid_m, {}).get("resource", ""))
		var pm_m: Dictionary = sim.production_methods.get(rid_m, {})
		var gf_cnt: int = int(bmap_m.get("gold_fields", 0))
		if gf_cnt > 0:
			var eff_gf: float = float(beff_m.get("gold_fields", 0.88 * acc_m))
			var aff_gf: float = 1.0 + Data.RESOURCE_AFFINITY_BONUS if Data.has_resource_affinity(res_m, "gold_fields") else 1.0
			var pm_gf: float = float(Data.sector_pm_info("gold_fields", str(pm_m.get("gold_fields", "basic"))).get("out_mult", 1.0))
			gold_out_val += float(gf_cnt) * float(Data.BUILDINGS.get("gold_fields", {}).get("minting", 2400.0)) * pm_gf * eff_gf * aff_gf
		var gm_cnt: int = int(bmap_m.get("gold_mine", 0))
		if gm_cnt > 0:
			var eff_gm: float = float(beff_m.get("gold_mine", 0.85 * acc_m))
			var aff_gm: float = 1.0 + Data.RESOURCE_AFFINITY_BONUS if Data.has_resource_affinity(res_m, "gold_mine") else 1.0
			var pm_gm: float = float(Data.sector_pm_info("gold_mine", str(pm_m.get("gold_mine", "basic"))).get("out_mult", 1.0))
			gold_out_val += float(gm_cnt) * 4200.0 * pm_gm * (1.15 if has_dyn else 1.0) * eff_gm * aff_gm
		var sm_cnt: int = int(bmap_m.get("silver_mine", 0))
		if sm_cnt > 0:
			var eff_sm: float = float(beff_m.get("silver_mine", 0.86 * acc_m))
			var aff_sm: float = 1.0 + Data.RESOURCE_AFFINITY_BONUS if Data.has_resource_affinity(res_m, "silver_mine") else 1.0
			var pm_sm: float = float(Data.sector_pm_info("silver_mine", str(pm_m.get("silver_mine", "basic"))).get("out_mult", 1.0))
			silver_out_val += float(sm_cnt) * 3400.0 * pm_sm * (1.12 if has_dyn else 1.0) * eff_sm * aff_sm
		fd_lv += int(bmap_m.get("financial_district", 0))

	sim.bullion_weekly_gold = gold_out_val
	sim.bullion_weekly_silver = silver_out_val

	var res_target: float = maxf(60000.0, sim.gdp * 0.065)
	var std_req_scale: float = 0.35 if sim.monetary_standard == "fiat_paper" else (0.55 if sim.monetary_standard == "commodity_coinage" else 1.0)
	var weighted_res: float = sim.gold_reserve * float(mon_std.gold_weight) + sim.silver_reserve * float(mon_std.silver_weight)
	sim.reserve_target = res_target * std_req_scale
	sim.reserve_ratio = clampf(weighted_res / maxf(sim.reserve_target, 1.0), 0.0, 2.5)

	var mint_tech_mult: float = (1.12 if "central_banking" in sim.completed_tech else 1.0) * (1.06 if sim.has_law("free_trade") else 1.0)
	var bullion_mint: float = (gold_out_val * float(mon_std.gold_weight) + silver_out_val * float(mon_std.silver_weight) + (gold_out_val + silver_out_val) * 0.30) * float(mon_std.seigniorage_eff)
	# 偏差发行：发行率 = 基础率 + (真实GDP增速 − 货币增速) 纠偏 + 立场调节。
	# 立场只改发行率；发行额记入台账，由 simulation 货币块更新货币存量，
	# 不再直接扣补金银准备。铸币税 = 实际发行额 × 铸币效率。
	var m_stock: float = float(sim.econ_ledger.get("money_stock", 0.0))
	if m_stock <= 0.0:
		m_stock = maxf(50000.0, sim.gdp * 0.30)
	var prev_gdp_ref: float = float(sim.econ_ledger.get("gdp_snapshot", sim.gdp))
	# 周 GDP 噪声很大（开局短缺与完工瞬态可达 ±5%/周），将周增速限幅在 ±0.3%（年化 ±15.6%）并适度阻尼纠偏，
	# 避免单周瞬态噪声压倒央行货币立场（紧缩反超宽松）。
	var g_real: float = clampf((sim.gdp - prev_gdp_ref) / maxf(prev_gdp_ref, 1.0), -0.003, 0.003)
	var m_growth_prev: float = float(sim.econ_ledger.get("money_growth", 0.0))
	var issue_deviation: float = g_real - m_growth_prev
	var issue_rate: float = clampf(0.0012 + 0.25 * issue_deviation + float(mon_st.issue_mult) * 0.0042, -0.006, 0.02)
	var issuance: float = m_stock * issue_rate
	sim.econ_ledger["issuance"] = issuance
	sim.econ_ledger["money_stock"] = m_stock
	var gdp_circ_mint: float = issuance * float(mon_std.seigniorage_eff)
	var bank_fee_mint: float = float(fd_lv) * minf(1600.0, (sim.gdp / 1000000.0) * 80.0) * clampf(sim.reserve_ratio, 0.25, 1.2)
	sim.minting_income = maxf(-15000.0, (bullion_mint + gdp_circ_mint + bank_fee_mint) * mint_tech_mult)

	# 税后利润分红闭环：税后利润 = 国有分红 + 私人分红 + 外资分红 + 留存。
	# 分红按税后利润的派息率×所有权份额拆分；投资池由私人分红+留存供给（见 simulation），
	# 不再按税前利润计提，也不再对国有分红打 0.15 折。
	var div_payout: float = 0.55
	var gov_div_raw: float = 0.0
	var div_private: float = 0.0
	var div_foreign: float = 0.0
	var retained_total: float = 0.0
	var retained_private: float = 0.0
	for rid_gd in sim.buildings:
		var b_map_gd: Dictionary = sim.buildings[rid_gd]
		var priv_gd: Dictionary = sim.private_levels.get(rid_gd, {})
		var for_owners: Dictionary = sim.foreign_capital.get(rid_gd, {})
		var prof_gd: Dictionary = sim.building_profits.get(rid_gd, {})
		for bid_gd in b_map_gd:
			var tot_gd: int = int(b_map_gd[bid_gd])
			if tot_gd <= 0:
				continue
			var for_levels: int = 0
			var fo_map: Dictionary = for_owners.get(bid_gd, {})
			for oc in fo_map:
				for_levels += int(fo_map[oc])
			var priv_lv: int = clampi(int(priv_gd.get(bid_gd, 0)), 0, tot_gd)
			var for_lv: int = clampi(for_levels, 0, tot_gd - priv_lv)
			var state_gd: int = maxi(0, tot_gd - priv_lv - for_lv)
			var gp: float = float(prof_gd.get(bid_gd, 0.0))
			if gp > 0.0:
				var gp_after: float = gp * (1.0 - sim.region_sector_tax(rid_gd, sim.building_tax_sector(bid_gd)))
				var payout: float = gp_after * div_payout
				var ret_i: float = gp_after - payout
				gov_div_raw += payout * (float(state_gd) / float(tot_gd))
				div_private += payout * (float(priv_lv) / float(tot_gd))
				div_foreign += payout * (float(for_lv) / float(tot_gd))
				retained_total += ret_i
				retained_private += ret_i * (float(priv_lv) / float(tot_gd))
	sim.gov_dividend_income = gov_div_raw
	sim.econ_ledger["dividend_state"] = gov_div_raw
	sim.econ_ledger["dividend_private"] = div_private
	sim.econ_ledger["dividend_foreign"] = div_foreign
	sim.econ_ledger["retained"] = retained_total
	sim.econ_ledger["retained_private"] = retained_private

	# 财政入账用「实际到账」：赔款与岁贡由对方国库实付，付不起就收不到。
	# 周结算尚未建立 AI 账本时（开局第一周）暂按应收款计，避免收入断档。
	var ledger_ready: bool = not sim.ai_ledgers.is_empty()
	var trib_eff: float = float(sim.subject_tribute_received) if ledger_ready else trib
	var rep_eff: float = minf(float(sim.reparation_received), rep_inc) if ledger_ready else rep_inc
	var fi_eff: float = float(sim.econ_ledger.get("fi_received", fi_income)) if ledger_ready else fi_income
	sim.zone_seigniorage_income = ForexEngine.compute_zone_seigniorage(sim)
	sim.income = direct_tax_net + sim.consumption_tax_revenue + sim.tariff_revenue + sim.enterprise_tax_revenue + fi_eff + trib_eff + c_inc + st_total + rep_eff + sim.prestige_trade_income + sim.minting_income + sim.gov_dividend_income + sim.zone_seigniorage_income + float(sim.stock_dividend_income)

	# Proportional national fiscal structure grounded in live market goods prices
	var pop_scale: float = clampf(sim.population / 14.0, 0.08, 3.8)
	var admin_levels: int = sim.building_count("government_admin")
	var con_levels: int = sim.building_count("construction")
	sim._refresh_construction_capacity()
	var paper_px: float = _good_price_ratio(sim, "paper")
	var mil_px: float = (_good_price_ratio(sim, "arms") + _good_price_ratio(sim, "ammunition") + _good_price_ratio(sim, "artillery")) / 3.0
	var nav_px: float = (_good_price_ratio(sim, "ships") + _good_price_ratio(sim, "steamers") + _good_price_ratio(sim, "coal")) / 3.0
	var gw_mult: float = float(sim.gov_wage_spec().get("mult", 1.0))
	var mw_mult: float = float(sim.mil_wage_spec().get("mult", 1.0))
	var exp: float = maxf(180.0, (taxable_gdp_yr / 52.0) * 0.105 + float(admin_levels) * 340.0 * (0.60 * gw_mult + 0.40 * paper_px))
	exp += float(sim.jobs) * 0.008 + float(con_levels) * 340.0
	if not sim.gov_construction_paused and _has_queue_track(sim.queue, false):
		var c_mat_cost: float = clampf((_good_price_ratio(sim, "wood") + _good_price_ratio(sim, "iron") + _good_price_ratio(sim, "tools")) / 3.0, 0.70, 1.65)
		# 材料费按本周 gov 轨道实际消耗 CP 计费，按拟真工业建材单价（£240/CP）实付。
		exp += sim.construction_gov_cp_used * 240.0 * c_mat_cost
	exp += sim.subvention_cost + sim.subsidy_cost + sim.strait_toll_paid
	# 国债利息：未偿余额 × 票面周息，进入财政支出（借新还旧越重，利息越高）。
	sim.debt_interest = float(sim.bond_debt) * float(sim.bond_interest_rate())
	exp += sim.debt_interest

	var law_costs := {
		"schools": 900.0, "church_schools": 450.0, "labor": 650.0,
		"health": 800.0, "charity_hospitals": 380.0,
		"police": 550.0, "local_police": 260.0, "militarized_police": 700.0,
		"welfare": 650.0, "poor_laws": 320.0, "civil_service": 420.0,
		"colonization": 450.0, "frontier_colonization": 300.0, "colonial_exploitation": 350.0,
		"rights_of_women": 320.0, "army": 450.0, "national_militia": 180.0,
	}
	var law_exp := 0.0
	for law_id in law_costs:
		if law_id in sim.passed_laws:
			law_exp += float(law_costs[law_id])
	var inst_scale: float = pop_scale * (0.75 + 0.25 * paper_px)
	# 福利拨款单独记账：这笔钱不是烧掉，而是直接转入居民补贴（见 pop_engine 的 welfare_mult）。
	var welfare_weekly: float = float(int(sim.institution_levels.get("welfare", 0))) * float(Data.INSTITUTIONS.get("welfare", {}).get("weekly", 280.0))
	sim.welfare_transfer = welfare_weekly * inst_scale
	var inst_budget: float = 0.0
	for inst_id in sim.institution_levels:
		# 机构经费按各署每周拨款额计；社会保障署为直接现金转移（已计入 welfare_transfer），不重复计入编制工资。
		var inst_weekly: float = float(Data.INSTITUTIONS.get(inst_id, {}).get("weekly", 220.0))
		var inst_amt: float = float(int(sim.institution_levels[inst_id])) * inst_weekly
		if inst_id != "welfare":
			inst_budget += inst_amt
		law_exp += inst_amt
	# 机构预算的六成是编制工资（首都官僚/职员），四成是办公、纸张与差旅耗材；受公务员薪俸档位缩放。
	var base_inst_wages: float = inst_budget * inst_scale * 0.6
	sim.institution_wage_bill = base_inst_wages * gw_mult
	sim.institution_jobs = int(base_inst_wages / 1.6)
	exp += law_exp * inst_scale + base_inst_wages * (gw_mult - 1.0)
	if "logistics" in sim.completed_tech:
		exp = maxf(140.0, exp - 450.0 * clampf(pop_scale, 0.25, 1.8))
	var mil_total: float = (float(sim.army) * 26.0) * (0.55 + 0.45 * mil_px) + (float(sim.navy) * 44.0) * (0.55 + 0.45 * nav_px)
	if not sim.conflict.state.is_empty() and sim.conflict.state.get("mobilized", false):
		mil_total += (float(sim.army) * 30.0) * mil_px + (float(sim.navy) * 42.0) * nav_px
	# 军费拆两笔：军需品采购已由 pop_demands 形成市场需要，军饷则直接成为士兵职业收入（受军饷档位缩放）。
	var mil_goods_cost: float = mil_total * 0.65
	sim.military_wage_bill = mil_total * 0.35 * mw_mult
	exp += mil_goods_cost + sim.military_wage_bill

	var credit_base: float = maxf(250000.0, sim.gdp * 0.08) * float(mon_std.credit_mult)
	credit_base *= clampf(0.75 + 0.25 * minf(sim.reserve_ratio, 1.2), 0.65, 1.15)
	# 事件持久标记（债券人关切三选项）的信用额度修正：直接写 credit_limit
	# 会被本重算覆盖（×1.12/×0.90/×1.06 均为死效果），故走标记-消费模式。
	credit_base *= clampf(sim.credit_limit_mult, 0.5, 2.0)
	if "monetary_standard" in sim.completed_tech:
		credit_base *= 1.10
	if "banking" in sim.completed_tech:
		# 近代商业银行 tech（此前 desc 承诺信用限额+10% 但无任何实现）。
		credit_base *= 1.10
	if "gold_standard_act" in sim.completed_decisions or "establish_gold_standard" in sim.completed_decisions:
		# 两个金本位决策（gold_standard_act / establish_gold_standard）任一兑现
		# 信用扩张；此前 establish_gold_standard 的描述效果完全无消费者。
		credit_base *= 1.15
	sim.credit_limit = clampf(credit_base, 180000.0, 250000000.0)
	var int_rate: float = 0.0018 if ("gold_standard_act" in sim.completed_decisions or "establish_gold_standard" in sim.completed_decisions) else (0.0020 if "central_banking" in sim.completed_tech else 0.0025)
	int_rate *= float(mon_std.interest_mult) * float(mon_st.interest_mult) * (1.0 + maxf(0.0, float(sim.inflation_rate) - 0.02) * 3.5)
	# 国库透支利息与国债票息并存：字段累计为「总债务利息」，两笔各入一次支出。
	var overdraft_int: float = absf(minf(sim.treasury, 0.0)) * int_rate
	sim.debt_interest += overdraft_int
	exp += overdraft_int
	exp += float(sim.bankrolls.size()) * 950.0 * clampf(pop_scale, 0.4, 2.0)
	var tp_exp := 0.0
	if sim.treaty_payments is Dictionary:
		for tp_cid_v in sim.treaty_payments.keys():
			var tp_e: Dictionary = sim.treaty_payments[tp_cid_v]
			if int(tp_e.get("weeks_left", 0)) > 0:
				tp_exp += maxf(0.0, float(tp_e.get("weekly", 0.0)))
	sim.treaty_payment_expense = tp_exp
	exp += tp_exp
	exp += sim.decree_weekly_cost() + sim.relief_cost
	var oc_exp: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
	var op_drain_lvl: float = clampf(float(oc_exp.get("addiction_level", 0.0)), 0.0, 1.0)
	if op_drain_lvl > 0.0:
		exp += 18000.0 * op_drain_lvl

	sim.expenses = exp
	sim.balance = sim.income - sim.expenses


static func _global_war_intensity(sim) -> float:
	var w_score := 0.0
	if sim.conflict != null and not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war":
		w_score += 0.35
	if sim.ai_ledgers is Dictionary:
		for aid_w in sim.ai_ledgers:
			var led_w = sim.ai_ledgers[aid_w]
			if not (led_w is Dictionary):
				continue
			var p_w: Dictionary = (led_w as Dictionary).get("diplo", {}).get("play", {})
			if p_w.is_empty() or str(p_w.get("phase", "")) != "war":
				continue
			var tgt_w: String = str(p_w.get("target", ""))
			var g_a: float = float(sim.countries.get(str(aid_w), {}).get("gdp", 1.0))
			var g_b: float = float(sim.countries.get(tgt_w, {}).get("gdp", 1.0))
			w_score += 0.28 if (g_a >= 8.0 or g_b >= 8.0) else 0.10
	return clampf(w_score, 0.0, 1.0)


static func _market_hash_u(seed_a: int, seed_b: int, salt: int) -> float:
	var x: int = abs(((seed_a * 1103515245 + seed_b * 214013 + salt * 7919) ^ (seed_b * 1664525 + salt * 1013904223)) & 0x7fffffff)
	return float(x % 100000) / 100000.0


static func tick_world_price_dynamics(sim) -> void:
	if sim == null:
		return
	if not (sim.econ_ledger is Dictionary):
		sim.econ_ledger = {}
	var wk: int = int(sim.week)
	# 1. Non-periodic global macro business cycle (AR(1) + occasional boom/slump impulses)
	var cyc: float = float(sim.econ_ledger.get("world_macro_cycle", 0.0))
	var z_c: float = (_market_hash_u(9137, wk, 11) + _market_hash_u(9137, wk, 29) + _market_hash_u(9137, wk, 53) - 1.5) * 1.15
	var jump_u: float = _market_hash_u(4421, wk, 71)
	var jump: float = 0.0
	if jump_u < 0.016:
		# Rare global commercial crisis / credit tightening
		jump = -0.055 - _market_hash_u(4421, wk, 83) * 0.055
	elif jump_u > 0.982:
		# Rare global railway/industrial investment boom
		jump = 0.045 + _market_hash_u(4421, wk, 97) * 0.045
	var war_drag: float = -_global_war_intensity(sim) * 0.008
	cyc = clampf(cyc * 0.962 + z_c * 0.014 + jump + war_drag, -0.24, 0.28)
	sim.econ_ledger["world_macro_cycle"] = cyc

	# 2. Per-good aperiodic Ornstein-Uhlenbeck drift with sector cyclicality & harvest/supply shocks
	var drift_map: Dictionary = sim.econ_ledger.get("world_good_drift", {}) if (sim.econ_ledger.get("world_good_drift", null) is Dictionary) else {}
	const CYCLICAL_GOODS := {
		"steel": 1.15, "coal": 1.00, "iron": 1.05, "tools": 0.95, "engines": 1.20,
		"wood": 0.75, "glass": 0.70, "copper": 0.90, "lead": 0.80, "sulfur": 0.75,
		"oil": 1.10, "rubber": 1.05, "automobiles": 1.25, "radios": 1.15,
		"silk": 0.90, "clothes": 0.72, "furniture": 0.85, "porcelain": 0.75,
	}
	const AGRI_GOODS := {
		"grain": true, "fabric": true, "tea": true, "coffee": true, "sugar": true,
		"tobacco": true, "silk": true, "wine": true, "fruit": true, "opium": true, "livestock": true,
	}
	for gk_v in Data.GOODS.keys():
		var gk: String = str(gk_v)
		var gh: int = abs(gk.hash())
		var prev_d: float = float(drift_map.get(gk, 0.0))
		var z_g: float = (_market_hash_u(gh, wk, 13) + _market_hash_u(gh, wk, 37) + _market_hash_u(gh, wk, 67) - 1.5) * 1.15
		var cyc_beta: float = float(CYCLICAL_GOODS.get(gk, 0.35))
		var shock_g: float = z_g * 0.016
		var ev_u: float = _market_hash_u(gh, wk, 109)
		if AGRI_GOODS.has(gk):
			if ev_u < 0.022:
				# Poor harvest / crop blight raises global price
				shock_g += 0.065 + _market_hash_u(gh, wk, 131) * 0.065
			elif ev_u > 0.980:
				# Bumper crop depresses global price
				shock_g -= 0.055 + _market_hash_u(gh, wk, 149) * 0.045
		else:
			if ev_u < 0.014:
				# Mine flood / factory strike / shipping bottleneck
				shock_g += 0.050 + _market_hash_u(gh, wk, 163) * 0.050
			elif ev_u > 0.986:
				# New seam discovery / capacity wave
				shock_g -= 0.045 + _market_hash_u(gh, wk, 179) * 0.040
		var next_d: float = clampf(prev_d * 0.915 + cyc * cyc_beta * 0.065 + shock_g, -0.26, 0.32)
		drift_map[gk] = next_d
	sim.econ_ledger["world_good_drift"] = drift_map


static func _good_price_ratio(sim, good_id: String) -> float:
	if sim.goods.has(good_id):
		var bp: float = maxf(1.0, float(Data.GOODS.get(good_id, {}).get("base", 20.0)))
		return clampf(float(sim.goods[good_id].price) / bp, 0.55, 1.85)
	return 1.0


static func _has_queue_track(queue_arr: Array, is_private: bool) -> bool:
	for item in queue_arr:
		if bool(item.get("private", false)) == is_private:
			return true
	return false


const PILLAR_INDUSTRIES := {
	"heavy_industry": {"id": "heavy_industry", "name": "重工业", "color": Color(0.20, 0.38, 0.64, 1.0)},
	"light_industry": {"id": "light_industry", "name": "轻工业", "color": Color(0.84, 0.50, 0.18, 1.0)},
	"mining_energy": {"id": "mining_energy", "name": "矿业能源", "color": Color(0.48, 0.34, 0.58, 1.0)},
	"agriculture": {"id": "agriculture", "name": "农牧业", "color": Color(0.70, 0.74, 0.30, 1.0)},
	"plantation": {"id": "plantation", "name": "种植园", "color": Color(0.20, 0.62, 0.44, 1.0)},
	"forestry_fishery": {"id": "forestry_fishery", "name": "林渔业", "color": Color(0.22, 0.44, 0.28, 1.0)},
	"maritime_trade": {"id": "maritime_trade", "name": "商贸航运", "color": Color(0.16, 0.58, 0.68, 1.0)},
	"administration": {"id": "administration", "name": "政务服务", "color": Color(0.76, 0.72, 0.64, 1.0)},
}

const _PILLAR_BUILDING_SECTOR := {
	"steel": "heavy_industry", "iron": "mining_energy", "arms": "heavy_industry",
	"artillery_factory": "heavy_industry", "ammunition_factory": "heavy_industry",
	"engines": "heavy_industry", "chemical_plant": "heavy_industry",
	"explosives_factory": "heavy_industry", "auto_factory": "heavy_industry",
	"electrics_factory": "heavy_industry", "power_plant": "heavy_industry",
	"construction": "heavy_industry", "monument_eiffel": "heavy_industry",
	"textile": "light_industry", "furniture_workshop": "light_industry",
	"paper_mill": "light_industry", "glassworks": "light_industry",
	"tools": "light_industry", "food_industries": "light_industry",
	"distillery": "light_industry", "porcelain_kiln": "light_industry",
	"arts_academy": "light_industry", "synthetics_plant": "light_industry",
	"coal": "mining_energy", "copper": "mining_energy", "gold_fields": "mining_energy",
	"gold_mine": "mining_energy", "silver_mine": "mining_energy",
	"lead_mine": "mining_energy", "sulfur_mine": "mining_energy", "oil_well": "mining_energy",
	"farm": "agriculture", "rice_farm": "agriculture", "maize_farm": "agriculture",
	"millet_farm": "agriculture", "rye_farm": "agriculture", "ranch": "agriculture",
	"orchard": "agriculture", "manor_house": "agriculture",
	"cotton": "plantation", "banana_plantation": "plantation", "vineyard": "plantation",
	"sugar_plantation": "plantation", "coffee_plantation": "plantation",
	"tea_plantation": "plantation", "tobacco_plantation": "plantation",
	"dye_plantation": "plantation", "silk_plantation": "plantation",
	"rubber_plantation": "plantation", "opium_plantation": "plantation",
	"logging": "forestry_fishery", "fishing": "forestry_fishery", "whaling": "forestry_fishery",
	"port": "maritime_trade", "shipyard": "maritime_trade", "steamer_shipyard": "maritime_trade",
	"trade_center": "maritime_trade", "rail": "maritime_trade",
	"financial_district": "maritime_trade", "urban_center": "maritime_trade",
	"skyscraper": "maritime_trade", "monument_canal": "maritime_trade",
	"government_admin": "administration", "university": "administration",
	"barracks": "administration", "naval_base": "maritime_trade",
	"conscription_center": "administration",
}


static func build_world_region_gdp_map(sim) -> Dictionary:
	var out: Dictionary = {}
	if sim == null or not (sim.regions_meta is Dictionary):
		return out
	var by_owner: Dictionary = {}
	var owner_weight_sum: Dictionary = {}
	for rid_v in sim.regions_meta.keys():
		var rid: String = str(rid_v)
		if sim.region_gdp.has(rid) and float(sim.region_gdp[rid]) > 0.0:
			out[rid] = float(sim.region_gdp[rid])
			continue
		var rmeta: Dictionary = sim.regions_meta[rid]
		var oid: String = str(sim.owners.get(rid, ""))
		var rp: Dictionary = sim.region_pops.get(rid, {})
		var pop_m: float = maxf(0.015, float(rp.get("pop_m", rmeta.get("population", 0.05))))
		var sb: Dictionary = rmeta.get("starting_buildings", {})
		var b_lvl := 0.0
		for lv in sb.values():
			b_lvl += float(lv)
		var is_cap := false
		if oid != "" and Data.CAPITAL_REGIONS.get(oid, "") == rid:
			is_cap = true
		var wt: float = pop_m * (1.0 + b_lvl * 0.22 + (0.30 if is_cap else 0.0))
		if not by_owner.has(oid):
			by_owner[oid] = []
		by_owner[oid].append({"rid": rid, "wt": wt, "pop_m": pop_m})
		owner_weight_sum[oid] = float(owner_weight_sum.get(oid, 0.0)) + wt

	for oid_v in by_owner.keys():
		var oid: String = str(oid_v)
		var items: Array = by_owner[oid]
		var wsum: float = maxf(0.001, float(owner_weight_sum.get(oid, 1.0)))
		var cm: Dictionary = sim.countries.get(oid, {})
		var is_dec: bool = bool(cm.get("decentralized", false))
		var cgdp_m: float = float(cm.get("gdp", 0.0))
		if oid == sim.player and sim.gdp > 0.0:
			cgdp_m = sim.gdp / 1000000.0
		var total_gdp: float = cgdp_m * 1000000.0
		for item in items:
			var rid: String = str(item.rid)
			var pop_m: float = float(item.pop_m)
			if total_gdp > 1000.0:
				var share: float = total_gdp * (float(item.wt) / wsum)
				out[rid] = maxf(share, pop_m * (900000.0 if is_dec else 1400000.0))
			else:
				out[rid] = pop_m * (1200000.0 if is_dec else 2200000.0)
	return out


static func region_pillar_industry(sim, rid: String) -> Dictionary:
	var scores := {
		"heavy_industry": 0.0,
		"light_industry": 0.0,
		"mining_energy": 0.0,
		"agriculture": 0.0,
		"plantation": 0.0,
		"forestry_fishery": 0.0,
		"maritime_trade": 0.0,
		"administration": 0.0,
	}
	var rmeta: Dictionary = sim.regions_meta.get(rid, {}) if sim != null else {}
	var oid: String = str(sim.owners.get(rid, "")) if sim != null else ""
	var cm: Dictionary = sim.countries.get(oid, {}) if sim != null else {}
	var is_dec: bool = bool(cm.get("decentralized", false))
	var tech_tier: int = int(cm.get("tech_tier", 3))
	var bmap: Dictionary = {}
	if sim != null:
		var live_b: Dictionary = sim.buildings.get(rid, {})
		if not live_b.is_empty():
			bmap = live_b
		else:
			var sb = rmeta.get("starting_buildings", {})
			if sb is Dictionary:
				bmap = sb

	var total_score := 0.0
	for bid_v in bmap.keys():
		var bid: String = str(bid_v)
		var lvl: float = float(bmap[bid_v])
		if lvl <= 0.0:
			continue
		var sec: String = str(_PILLAR_BUILDING_SECTOR.get(bid, ""))
		if sec == "":
			if bid.ends_with("_plantation"):
				sec = "plantation"
			elif bid.ends_with("_farm"):
				sec = "agriculture"
			elif bid.ends_with("_mine"):
				sec = "mining_energy"
			else:
				sec = "light_industry"
		var bspec: Dictionary = Data.BUILDINGS.get(bid, {})
		var val_wt := 120.0
		var out_d: Dictionary = bspec.get("out", {})
		if not out_d.is_empty():
			val_wt = 0.0
			for gk in out_d:
				val_wt += float(out_d[gk]) * float(Data.GOODS.get(str(gk), {}).get("base", 20.0))
		elif bspec.has("minting"):
			val_wt = float(bspec.get("minting", 1800.0)) * 0.45
		elif sec == "maritime_trade":
			val_wt = 480.0
		elif sec == "heavy_industry":
			val_wt = 620.0
		elif sec == "administration":
			val_wt = 110.0
		if sec in ["heavy_industry", "light_industry"]:
			val_wt *= (1.15 + clampf(float(4 - tech_tier), 0.0, 3.0) * 0.10)
		var sc: float = lvl * val_wt
		scores[sec] = float(scores.get(sec, 0.0)) + sc
		total_score += sc

	if total_score <= 1.0:
		var res: String = str(rmeta.get("resource", ""))
		var fallback_sec := "administration"
		if res in ["煤炭", "铁矿", "白银", "黄金", "石油", "铜矿", "铅矿", "硫磺"]:
			fallback_sec = "mining_energy"
		elif res in ["木材", "渔业"]:
			fallback_sec = "forestry_fishery"
		elif res in ["棉花", "丝绸", "橡胶", "茶叶", "咖啡", "烟草", "蔗糖", "鸦片"]:
			fallback_sec = "plantation"
		elif res == "港口":
			fallback_sec = "maritime_trade"
		elif res == "谷物" or (not is_dec and int(rmeta.get("arable_land", 0)) >= 12):
			fallback_sec = "agriculture"
		elif is_dec and int(rmeta.get("arable_land", 0)) >= 18:
			fallback_sec = "agriculture"
		var spec_fb: Dictionary = PILLAR_INDUSTRIES[fallback_sec].duplicate()
		spec_fb["intensity"] = 0.35 if fallback_sec != "administration" else 0.15
		return spec_fb

	var best_sec := "agriculture"
	var best_val := -1.0
	for sk in scores.keys():
		var sv: float = float(scores[sk])
		if sv > best_val:
			best_val = sv
			best_sec = str(sk)
	var out_spec: Dictionary = PILLAR_INDUSTRIES[best_sec].duplicate()
	out_spec["intensity"] = clampf(sqrt(total_score / 9500.0), 0.25, 1.0)
	return out_spec


static func _compute_market_connected_regions(sim) -> Dictionary:
	var connected: Dictionary = {}
	var overseas: Dictionary = {}
	if sim == null or not (sim.buildings is Dictionary) or sim.buildings.is_empty():
		return {"connected": connected, "overseas": overseas, "market_capital": ""}
	var port_cnt: int = 0
	for rid_pc in sim.buildings:
		port_cnt += int(sim.buildings[rid_pc].get("port", 0))
	var mkt_cap: String = str(sim.market_capital_region()) if sim.has_method("market_capital_region") else (str(sim.capital_region()) if sim.has_method("capital_region") else "")
	if mkt_cap == "" or not sim.buildings.has(mkt_cap):
		for rid_k in sim.buildings.keys():
			mkt_cap = str(rid_k)
			break
	if mkt_cap == "":
		return {"connected": connected, "overseas": overseas, "market_capital": ""}
	var sub_sig := ""
	if sim.countries is Dictionary:
		var s_parts: Array[String] = []
		for cid_v in sim.countries:
			if str(sim.countries[cid_v].get("subject_of", "")) == str(sim.player):
				s_parts.append(str(cid_v))
		s_parts.sort()
		sub_sig = ",".join(s_parts)
	var ckey := "%d|%d|%d|%s|%s|%d|%d|%d|%s" % [sim.get_instance_id(), int(sim.topology_rev), int(sim.world_state_rev), str(sim.player), mkt_cap, sim.buildings.size(), port_cnt, 1 if float(sim.convoys) > 0.0 else 0, sub_sig]
	if ckey == _market_conn_cache_key and not _market_conn_cache_res.is_empty():
		return _market_conn_cache_res

	var market_owners: Dictionary = {str(sim.player): true}
	if sim.countries is Dictionary:
		for cid_v in sim.countries.keys():
			var cmeta: Dictionary = sim.countries[cid_v]
			if str(cmeta.get("subject_of", "")) == str(sim.player):
				market_owners[str(cid_v)] = true

	var queue: Array[String] = [mkt_cap]
	var head := 0
	connected[mkt_cap] = true
	while head < queue.size():
		var cur: String = queue[head]
		head += 1
		var nbs: Array = ProvinceAtlas.passable_neighbors_for_sim(sim, cur)
		for nb_v in nbs:
			var nb: String = str(nb_v)
			if connected.has(nb):
				continue
			var nb_own: String = str(sim.owners.get(nb, ""))
			if sim.buildings.has(nb) or market_owners.has(nb_own):
				connected[nb] = true
				queue.append(nb)

	# 海运航线桥梁：只有当「市场中心所在的连续陆板块」拥有至少 1 座沿海港口且全国船队 > 0 时，
	# 才可通过海运抵达同样拥有沿海港口的海外州域，并沿当地陆路向外辐射；
	# 若市场中心迁至内陆孤岛或目标块无港口/船队归零，则无法到达，接入度严格为 0%！
	var cap_has_port := false
	for r_c_v in connected.keys():
		var r_c: String = str(r_c_v)
		if sim.buildings.has(r_c) and int(sim.buildings[r_c].get("port", 0)) > 0:
			var rm_c: Dictionary = sim.regions_meta.get(r_c, {}) if sim.regions_meta is Dictionary else {}
			if bool(rm_c.get("coastal", true)):
				cap_has_port = true
				break
	if cap_has_port and float(sim.convoys) > 0.0:
		var sea_queue: Array[String] = []
		for r_all_v in sim.buildings.keys():
			var r_all: String = str(r_all_v)
			if connected.has(r_all):
				continue
			if int(sim.buildings[r_all].get("port", 0)) > 0:
				var rm_a: Dictionary = sim.regions_meta.get(r_all, {}) if sim.regions_meta is Dictionary else {}
				if bool(rm_a.get("coastal", true)):
					connected[r_all] = true
					overseas[r_all] = true
					sea_queue.append(r_all)
		var shead := 0
		while shead < sea_queue.size():
			var cur_s: String = sea_queue[shead]
			shead += 1
			var nbs_s: Array = ProvinceAtlas.passable_neighbors_for_sim(sim, cur_s)
			for nb_sv in nbs_s:
				var nb_s: String = str(nb_sv)
				if connected.has(nb_s):
					continue
				var nb_s_own: String = str(sim.owners.get(nb_s, ""))
				if sim.buildings.has(nb_s) or market_owners.has(nb_s_own):
					connected[nb_s] = true
					overseas[nb_s] = true
					sea_queue.append(nb_s)

	var res := {"connected": connected, "overseas": overseas, "market_capital": mkt_cap}
	_market_conn_cache_key = ckey
	_market_conn_cache_res = res
	return res


static func region_sol_value(sim, rid: String) -> float:
	if sim == null:
		return 8.0
	var rp_s: Dictionary = sim.region_pops.get(rid, {})
	if rp_s.has("sol"):
		return float(rp_s["sol"])
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var oid: String = str(sim.owners.get(rid, rmeta.get("owner", "")))
	var cm: Dictionary = sim.countries.get(oid, {})
	var is_dec: bool = bool(cm.get("decentralized", false))
	var base_sol: float = float(sim.sol) if oid == str(sim.player) else float(cm.get("sol", 4.6 if is_dec else 8.2))
	var cap_b: float = 0.85 if (oid != "" and Data.CAPITAL_REGIONS.get(oid, "") == rid) else 0.0
	var sb = rmeta.get("starting_buildings", {})
	var b_sum := 0.0
	if sb is Dictionary:
		for lv in (sb as Dictionary).values():
			b_sum += maxf(0.0, float(lv))
	var urb_b: float = minf(1.8, sqrt(b_sum) * 0.22)
	var dev_pen: float = float(sim.region_devastation.get(rid, 0.0)) * 0.04
	var h: int = int(abs(rid.hash())) % 100
	var jitter: float = (float(h) / 99.0 - 0.5) * 0.70
	return clampf(base_sol + cap_b + urb_b - dev_pen + jitter, 3.0, 22.0)

