extends RefCounted
## Historical decisions, milestones, journal entries, and Opium Crisis state machine.

const Data = preload("res://scripts/game_data.gd")
const CommonEvents = preload("res://scripts/data/common_events.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const ColonizationEngine = preload("res://scripts/sim/colonization_engine.gd")


static func enact_decision(sim, decision_id: String) -> bool:
	sim.last_error = ""
	var spec: Dictionary = {}
	for d in Data.DECISIONS:
		if d.id == decision_id:
			spec = d
			break
	if spec.is_empty():
		sim.last_error = "未知的国家决议。"
		return false
	if decision_id in sim.completed_decisions:
		sim.last_error = "该历史决议已执行。"
		return false
	var eligible: bool = ("ALL" in spec.countries) or (sim.player in spec.countries) or (("UNRECOGNIZED" in spec.countries) and not sim.is_decentralized() and not sim.is_recognized())
	if not eligible:
		sim.last_error = "当前国家不适用该决议。"
		return false
	if decision_id == "gain_recognition" and (sim.prestige < 60 or sim.industry_levels() < 6 or sim.army < 20):
		sim.last_error = "寻求列强承认需威望>=60、工业>=6级且常备军>=20。"
		return false
	if decision_id == "eradicate_opium_trade":
		var oc_chk: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
		if float(oc_chk.get("addiction_level", 0.0)) <= 0.01:
			sim.last_error = "当前国内已无鸦片流毒困扰，无需重颁禁烟令。"
			return false
	var req_tech: String = str(spec.get("tech", ""))
	if req_tech != "" and req_tech not in sim.completed_tech:
		sim.last_error = "需要科技：%s。" % Data.TECHS[req_tech].name
		return false
	var cm: float = float(spec.get("cost_money", 0.0))
	var ca: float = float(spec.get("cost_auth", 0.0))
	if sim.treasury < cm or sim.authority < ca:
		sim.last_error = "需要国库£%d与%d权威。" % [int(cm), int(ca)]
		return false
	sim.treasury -= cm
	sim.authority -= ca
	sim.completed_decisions.append(decision_id)
	var cap: String = sim.capital_region()
	match decision_id:
		"world_fair":
			for c_id in sim.companies:
				sim.company_prosperity[c_id] = minf(100.0, float(sim.company_prosperity.get(c_id, 30.0)) + 12.0)
			if sim.research != "":
				sim.research_progress += 5.0
		"build_suez":
			if sim.owners.get("STATE_LOWER_EGYPT", "") == sim.player and sim.buildings.has("STATE_LOWER_EGYPT"):
				sim.buildings["STATE_LOWER_EGYPT"]["monument_canal"] = int(sim.buildings["STATE_LOWER_EGYPT"].get("monument_canal", 0)) + 1
				sim.topology_rev += 1
			if sim.relations.has("EGY"):
				PoliticsEngine._shift_rel(sim, "EGY", 15)
				sim.country_leverage["EGY"] = minf(100.0, float(sim.country_leverage.get("EGY", 0.0)) + 20.0)
		"build_panama":
			if sim.owners.get("STATE_PANAMA", "") == sim.player and sim.buildings.has("STATE_PANAMA"):
				sim.buildings["STATE_PANAMA"]["monument_canal"] = int(sim.buildings["STATE_PANAMA"].get("monument_canal", 0)) + 1
				sim.topology_rev += 1
			if sim.relations.has("CLM"):
				PoliticsEngine._shift_rel(sim, "CLM", 12)
				sim.country_leverage["CLM"] = minf(100.0, float(sim.country_leverage.get("CLM", 0.0)) + 18.0)
		"zollverein_pact":
			PoliticsEngine.shift_approval(sim, "工业家", 2)
			for ally in ["BAV", "HAN", "SAX", "WUR", "BAD", "HES", "OLD"]:
				if sim.relations.has(ally):
					PoliticsEngine._shift_rel(sim, ally, 20)
					sim.country_leverage[ally] = minf(100.0, float(sim.country_leverage.get(ally, 0.0)) + 20.0)
		"charter_meiji_oath":
			PoliticsEngine.shift_approval(sim, "工业家", 2)
			PoliticsEngine.shift_approval(sim, "知识分子", 2)
			if sim.research != "":
				sim.research_progress += 5.0
			if sim.reform != "":
				sim.reform_progress += 4.0
		"abolish_serfdom":
			if "serfdom" in sim.passed_laws:
				sim.enact_law_immediate("tenant_farmers")
			sim.apply_sol_shock(0.60, 12, "diplomacy_engine.gd@L1073")
			sim.radicals = maxf(0.0, sim.radicals - 25000.0)
			PoliticsEngine.shift_approval(sim, "地主", -2)
		"scramble_conference":
			var done_c: Array = []
			for rid_c in sim.colonies.keys():
				sim.colonies[rid_c] = float(sim.colonies[rid_c]) + 45.0
				if float(sim.colonies[rid_c]) >= 100.0:
					done_c.append(rid_c)
			for rid_done in done_c:
				sim.colonies.erase(rid_done)
				ColonizationEngine._finish_colony(sim, str(rid_done))
		"imperial_crown":
			sim.authority = minf(100.0, sim.authority + 20.0)
			sim.radicals *= 0.60
			sim.loyalists += 25000.0
		"pacific_railway":
			if sim.buildings.has(cap):
				sim.buildings[cap]["rail"] = int(sim.buildings[cap].get("rail", 0)) + 1
				sim.topology_rev += 1
			PoliticsEngine.shift_approval(sim, "工业家", 1)
			sim.loyalists += 10000.0
		"establish_gold_standard":
			PoliticsEngine.shift_approval(sim, "工业家", 2)
			PoliticsEngine.shift_approval(sim, "小市民", 1)
			sim.loyalists += 8000.0
			for c_id in sim.companies:
				sim.company_prosperity[c_id] = minf(100.0, float(sim.company_prosperity.get(c_id, 30.0)) + 8.0)
		"metric_system_reform":
			PoliticsEngine.shift_approval(sim, "知识分子", 1)
			if sim.research != "":
				sim.research_progress += 8.0
		"transoceanic_telegraph":
			sim.influence = minf(100.0, sim.influence + 35.0)
			for partner in ["GBR", "FRA", "USA"]:
				if partner != sim.player and sim.relations.has(partner):
					PoliticsEngine._shift_rel(sim, partner, 8)
		"gain_recognition":
			sim.recognized_override = true
			if sim.countries.has(sim.player):
				sim.countries[sim.player]["recognized"] = true
			PoliticsEngine.shift_approval(sim, "知识分子", 2)
			PoliticsEngine.shift_approval(sim, "工业家", 1)
		"build_kiel_canal":
			if sim.buildings.has(cap):
				sim.buildings[cap]["port"] = int(sim.buildings[cap].get("port", 0)) + 1
				sim.topology_rev += 1
			if sim.relations.has("DEN"):
				PoliticsEngine._shift_rel(sim, "DEN", 10)
		"berlin_colonial_congress":
			sim.infamy = maxf(0.0, sim.infamy - 8.0)
			sim.influence = minf(100.0, sim.influence + 20.0)
			var done_bc: Array = []
			for rid_bc in sim.colonies.keys():
				sim.colonies[rid_bc] = float(sim.colonies[rid_bc]) + 30.0
				if float(sim.colonies[rid_bc]) >= 100.0:
					done_bc.append(rid_bc)
			for rid_done in done_bc:
				sim.colonies.erase(rid_done)
				ColonizationEngine._finish_colony(sim, str(rid_done))
		"south_pole_expedition":
			PoliticsEngine.shift_approval(sim, "知识分子", 2)
			PoliticsEngine.shift_approval(sim, "武装力量", 1)
			if sim.research != "":
				sim.research_progress += 6.0
		"gold_standard_act":
			PoliticsEngine.shift_approval(sim, "小市民", 2)
			sim.loyalists += 10000.0
			sim.radicals = maxf(0.0, sim.radicals - 10000.0)
		"enact_compulsory_schooling":
			sim.enact_law_immediate("schools")
			PoliticsEngine.sync_institutions_to_laws(sim, false)
			var max_s: int = PoliticsEngine.institution_max_level(sim, "schools")
			if max_s > 0:
				sim.institution_built["schools"] = true
				sim.institution_levels["schools"] = mini(max_s, int(sim.institution_levels.get("schools", 0)) + 1)
		"eradicate_opium_trade":
			var oc_e: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			oc_e["stage"] = "resolved_ban"
			oc_e["addiction_level"] = 0.0
			sim.opium_crisis = oc_e
			sim.loyalists += 28000.0
			sim.radicals = maxf(0.0, sim.radicals - 35000.0)
			sim.authority = clampf(sim.authority + 10.0, 0.0, 100.0)
			sim.prestige_bonus += 8.0
			if sim.has_method("apply_sol_pressure"):
				sim.apply_sol_pressure("opium_addiction", 1, 1.0, 1.0, 0.0)
			sim.log_entry("重颁严厉禁烟令", "朝廷动用国库与地方保甲雷厉缉私戒烟，鸦片烟毒与白银外流彻底肃清，生产与军纪逐步恢复。")
			sim.recalculate()
			# 识字率经教育接入渐进上升，不直接加成
	sim.log_entry("执行国家决议：" + spec.name, spec.desc)
	sim.recalculate()
	return true


static func has_claimed_milestone(sim, milestone_id: String) -> bool:
	if milestone_id == "industrial_dawn":
		return sim.objective_claimed
	if sim._claimed_milestones.has(milestone_id):
		return true
	for m in Data.ERA_MILESTONES:
		if m.id == milestone_id:
			for entry in sim.journal:
				if str(entry.get("title", "")) == str(m.title):
					sim._claimed_milestones[milestone_id] = true
					return true
			break
	return false


static func milestone_status(sim, milestone_id: String) -> Dictionary:
	match milestone_id:
		"industrial_dawn":
			var ind: int = sim.industry_levels()
			return {"done": sim.objective_claimed, "ratio": clampf(float(ind) / 20.0, 0.0, 1.0), "progress_text": "已领奖" if sim.objective_claimed else ("%d/20级" % ind)}
		"iron_arteries":
			var rails: int = sim.building_count("rail")
			var done_r: bool = has_claimed_milestone(sim, "iron_arteries")
			return {"done": done_r, "ratio": clampf(float(rails) / 4.0, 0.0, 1.0), "progress_text": "已达成" if done_r else ("%d/4级铁路" % rails)}
		"enlightened_realm":
			var done_l: bool = has_claimed_milestone(sim, "enlightened_realm")
			return {"done": done_l, "ratio": clampf(sim.literacy / 55.0, 0.0, 1.0), "progress_text": "已达成" if done_l else ("%.1f%%/55%%" % sim.literacy)}
		"great_power_zenith":
			var done_g: bool = has_claimed_milestone(sim, "great_power_zenith")
			var gdp_m: float = sim.gdp / 1000000.0
			var r_val: float = minf(clampf(gdp_m / 450.0, 0.0, 1.0), clampf(float(sim.prestige) / 100.0, 0.0, 1.0))
			return {"done": done_g, "ratio": r_val, "progress_text": "已达成" if done_g else ("£%.0fM · 威望%d" % [gdp_m, sim.prestige])}
		_:
			return {"done": false, "ratio": 0.0, "progress_text": ""}


static func check_milestones(sim) -> void:
	if not sim.objective_claimed and "mechanization" in sim.completed_tech and sim.industry_levels() >= 20:
		sim.objective_claimed = true
		sim._claimed_milestones["industrial_dawn"] = true
		PoliticsEngine.shift_approval(sim, "工业家", 1)
		sim.loyalists += 8000.0
		sim.log_entry("时代进程达成：机械工场时代", "工业建筑达到20级并掌握机械化工坊，确立近代制造业主体地位。")
	if not has_claimed_milestone(sim, "iron_arteries") and "railways" in sim.completed_tech and sim.building_count("rail") >= 4:
		sim._claimed_milestones["iron_arteries"] = true
		PoliticsEngine.shift_approval(sim, "工业家", 2)
		sim.loyalists += 8000.0
		sim.log_entry("时代进程达成：铁道干线成网", "全国铁路网达到4级并贯通内陆原料产区与海港运输动脉。")
	if not has_claimed_milestone(sim, "enlightened_realm") and "schools" in sim.passed_laws and sim.literacy >= 55.0:
		sim._claimed_milestones["enlightened_realm"] = true
		PoliticsEngine.shift_approval(sim, "知识分子", 2)
		sim.loyalists += 10000.0
		sim.log_entry("时代进程达成：公共教育普及", "公共教育普及带动国民识字率突破55%，高素质技工与市民阅读阶层成型。")
	if not has_claimed_milestone(sim, "great_power_zenith") and (sim.gdp / 1000000.0) >= 450.0 and sim.prestige >= 100:
		sim._claimed_milestones["great_power_zenith"] = true
		for group in Data.GROUPS:
			PoliticsEngine.shift_approval(sim, group.name, 1)
		sim.loyalists += 20000.0
		sim.log_entry("时代进程达成：工业强权巅峰", "帝国经济突破 £450M 并居世界声望前列，主导全球经贸秩序。")
	for je in Data.JOURNAL_ENTRIES:
		var cs: Array = je.countries
		if not ("ALL" in cs or sim.player in cs) or je.id in sim.completed_journals:
			continue
		var st: Dictionary = journal_entry_status(sim, je.id)
		if float(st.get("ratio", 0.0)) >= 1.0:
			sim.completed_journals.append(je.id)
			_apply_journal_reward(sim, je)


static func _apply_journal_reward(sim, je: Dictionary) -> void:
	match str(je.id):
		"je_tanzimat":
			sim.radicals = maxf(0.0, sim.radicals - 25000.0)
			sim.loyalists += 20000.0
			for g in Data.GROUPS:
				PoliticsEngine.shift_approval(sim, g.name, 1)
		"je_meiji":
			if not sim.is_recognized():
				sim.recognized_override = true
				if sim.countries.has(sim.player):
					sim.countries[sim.player]["recognized"] = true
			PoliticsEngine.shift_approval(sim, "工业家", 2)
			PoliticsEngine.shift_approval(sim, "知识分子", 2)
		"je_german_unif":
			sim.loyalists += 25000.0
			for ally in ["BAV", "HAN", "SAX", "WUR", "BAD"]:
				if sim.relations.has(ally):
					PoliticsEngine._shift_rel(sim, ally, 25)
					sim.country_leverage[ally] = minf(100.0, float(sim.country_leverage.get(ally, 0.0)) + 30.0)
		"je_risorgimento":
			sim.radicals = 0.0
			sim.loyalists += 25000.0
			PoliticsEngine.shift_approval(sim, "武装力量", 2)
			PoliticsEngine.shift_approval(sim, "知识分子", 2)
		"je_divided_monarchists":
			sim.authority = minf(100.0, sim.authority + 20.0)
			sim.radicals = maxf(0.0, sim.radicals - 25000.0)
			sim.loyalists += 15000.0
		"je_pedro_legacy":
			sim.apply_sol_shock(1.00, 12, "diplomacy_engine.gd@L1250")
			sim.loyalists += 15000.0
			if sim.relations.has("GBR"):
				PoliticsEngine._shift_rel(sim, "GBR", 15)
		"je_caudillismo":
			sim.loyalists += 15000.0
			sim.radicals = maxf(0.0, sim.radicals - 20000.0)
			PoliticsEngine.shift_approval(sim, "知识分子", 2)
		"je_great_game":
			sim.authority = minf(100.0, sim.authority + 15.0)
			sim.influence = minf(100.0, sim.influence + 20.0)
			for c_adj in ["PER", "KAB", "KOK", "KHI"]:
				if sim.relations.has(c_adj):
					sim.country_leverage[c_adj] = minf(100.0, float(sim.country_leverage.get(c_adj, 0.0)) + 20.0)
		"je_pivot_empire":
			sim.loyalists += 20000.0
			sim.radicals = maxf(0.0, sim.radicals - 20000.0)
			for sub_c in sim.subject_ids():
				PoliticsEngine._shift_rel(sim, sub_c, 15)
		"je_manifest_destiny":
			PopEngine.grant_population(sim, 1.2)
			sim.loyalists += 20000.0
		"je_self_strengthen":
			var max_sch: int = PoliticsEngine.institution_max_level(sim, "schools")
			if max_sch > 0:
				sim.institution_built["schools"] = true
				sim.institution_levels["schools"] = mini(max_sch, int(sim.institution_levels.get("schools", 0)) + 1)
			if sim.relations.has("GBR"):
				PoliticsEngine._shift_rel(sim, "GBR", 10)
		"je_canals":
			sim.influence = minf(100.0, sim.influence + 20.0)
			PoliticsEngine.shift_approval(sim, "小市民", 2)
		"je_springtime":
			sim.radicals = maxf(0.0, sim.radicals - 35000.0)
			PoliticsEngine.shift_approval(sim, "知识分子", 2)
			PoliticsEngine.shift_approval(sim, "小市民", 2)
		"je_greek_revival":
			PoliticsEngine.shift_approval(sim, "小市民", 2)
			sim.loyalists += 12000.0
			sim.influence = minf(100.0, sim.influence + 15.0)
		"je_hindustan_modern":
			PoliticsEngine.shift_approval(sim, "工业家", 2)
			PoliticsEngine.shift_approval(sim, "小市民", 1)
			sim.apply_sol_shock(0.50, 12, "diplomacy_engine.gd@L1292")
		"je_silk_silver":
			PoliticsEngine.shift_approval(sim, "小市民", 2)
			PoliticsEngine.shift_approval(sim, "地主", 1)
			sim.loyalists += 15000.0
		"je_atlantic_abolition":
			PopEngine.grant_population(sim, 0.0, 1.03)
			sim.apply_sol_shock(0.50, 12, "diplomacy_engine.gd@L1299")
			sim.radicals = maxf(0.0, sim.radicals - 15000.0)
		"je_trade_hegemon":
			sim.influence = minf(100.0, sim.influence + 20.0)
			PoliticsEngine.shift_approval(sim, "工业家", 2)
			PoliticsEngine.shift_approval(sim, "小市民", 1)
		"je_scramble_africa":
			sim.influence = minf(100.0, sim.influence + 25.0)
			var max_c: int = PoliticsEngine.institution_max_level(sim, "colonial")
			if max_c > 0:
				sim.institution_built["colonial"] = true
				sim.institution_levels["colonial"] = mini(max_c, int(sim.institution_levels.get("colonial", 0)) + 1)
		"je_taiping_reform":
			var max_sch_t: int = PoliticsEngine.institution_max_level(sim, "schools")
			if max_sch_t > 0:
				sim.institution_built["schools"] = true
				sim.institution_levels["schools"] = mini(max_sch_t, int(sim.institution_levels.get("schools", 0)) + 2)
			sim.loyalists += 40000.0
			sim.radicals = maxf(0.0, sim.radicals - 30000.0)
		"je_house_divided":
			sim.loyalists += 60000.0
			sim.radicals = maxf(0.0, sim.radicals - 45000.0)
			PoliticsEngine.shift_approval(sim, "工业家", 2)
		"je_eastern_question":
			sim.influence = minf(100.0, sim.influence + 25.0)
			PoliticsEngine.shift_approval(sim, "武装力量", 2)
		"je_world_exhibition":
			for g in Data.GROUPS:
				PoliticsEngine.shift_approval(sim, g.name, 1)
			for c_id in sim.companies:
				sim.company_prosperity[c_id] = minf(100.0, float(sim.company_prosperity.get(c_id, 30.0)) + 12.0)
		"je_oil_black_gold":
			PoliticsEngine.shift_approval(sim, "工业家", 2)
			for c_id in sim.companies:
				sim.company_prosperity[c_id] = minf(100.0, float(sim.company_prosperity.get(c_id, 30.0)) + 10.0)
		"je_opium_crisis":
			var oc_j: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			if str(oc_j.get("stage", "")) in ["chi_banned", "war_active", ""]:
				oc_j["stage"] = "resolved_ban"
			oc_j["addiction_level"] = 0.0
			sim.opium_crisis = oc_j
			sim.prestige_bonus += 10.0
			sim.authority = minf(100.0, sim.authority + 10.0)
			sim.loyalists += 25000.0
			if sim.active_event.is_empty() and str(oc_j.get("stage", "")) == "resolved_ban":
				var ev_vic := CommonEvents.get_by_id("opium_chi_victory_ban")
				if not ev_vic.is_empty():
					sim.active_event = CommonEvents.build_payload(sim, ev_vic, {"partner": "GBR"})
		"je_opium_war_gbr":
			sim.prestige_bonus += 8.0
			sim.trade_advantage += 10.0
			PoliticsEngine.shift_approval(sim, "工业家", 1)
	sim.log_entry("历史纪略达成：" + je.name, je.reward)


static func journal_entry_status(sim, je_id: String) -> Dictionary:
	var je_spec: Dictionary = {}
	for je in Data.JOURNAL_ENTRIES:
		if je.id == je_id:
			je_spec = je
			break
	var cs: Array = je_spec.get("countries", [])
	var eligible: bool = not je_spec.is_empty() and (("ALL" in cs) or (sim.player in cs))
	var done: bool = je_id in sim.completed_journals
	var ratio: float = 1.0 if done else 0.0
	var text: String = "已达成" if done else ""
	if not done and not eligible:
		ratio = 0.0
		if cs.is_empty():
			text = "非当前国家适用"
		else:
			var target_names: Array[String] = []
			for i in range(mini(3, cs.size())):
				target_names.append(sim.country_name(str(cs[i])))
			var suffix: String = " 等" if cs.size() > 3 else ""
			text = "限 %s%s 专属触发" % ["、".join(target_names), suffix]
	elif not done:
		match je_id:
			"je_tanzimat":
				var r_cnt: int = mini(sim.reform_law_count(), 4)
				var u_cnt: int = mini(sim.building_count("university"), 1)
				var rl_cnt: int = mini(sim.building_count("rail"), 1)
				ratio = (float(r_cnt) / 4.0 + float(u_cnt) + float(rl_cnt)) / 3.0
				text = "改革法令%d/4 · 大学%d/1 · 铁路%d/1" % [r_cnt, u_cnt, rl_cnt]
			"je_meiji":
				var s: float = (1.0 if "mechanization" in sim.completed_tech else 0.0) + (1.0 if "railways" in sim.completed_tech else 0.0) + (1.0 if ("free_trade" in sim.passed_laws or "schools" in sim.passed_laws) else 0.0) + clampf(sim.trade_capacity / 60.0, 0.0, 1.0)
				ratio = s / 4.0
				text = "工业化进度 %.0f%%" % (ratio * 100.0)
			"je_german_unif":
				var s_g: float = (1.0 if "nationalism" in sim.completed_tech else 0.0) + (1.0 if "railways" in sim.completed_tech else 0.0) + clampf(float(sim.army) / 60.0, 0.0, 1.0)
				ratio = s_g / 3.0
				text = "统一条件 %.0f%%（军力%d/60）" % [ratio * 100.0, sim.army]
			"je_risorgimento":
				var s_i: float = clampf(float(sim.prestige) / 55.0, 0.0, 1.0) + (1.0 if "nationalism" in sim.completed_tech else 0.0) + (1.0 if (sim.building_count("rail") >= 1 or sim.building_count("arms") >= 2) else 0.0)
				ratio = s_i / 3.0
				text = "威望%d/55 · 统一进度 %.0f%%" % [sim.prestige, ratio * 100.0]
			"je_divided_monarchists":
				var s_f: float = (1.0 if (sim.agitators.get("active", []).size() >= 1 or "suffrage" in sim.passed_laws) else 0.0) + (1.0 if ("suffrage" in sim.passed_laws or "governance" in sim.passed_laws) else 0.0) + clampf(sim.authority / 55.0, 0.0, 1.0)
				ratio = s_f / 3.0
				text = "宪政稳定 %.0f%%" % (ratio * 100.0)
			"je_pedro_legacy":
				var s_b: float = (1.0 if "abolition" in sim.passed_laws else 0.0) + clampf(float(sim.building_count("coffee_plantation")) / 8.0, 0.0, 1.0)
				ratio = s_b / 2.0
				text = "%s · 咖啡园%d/8" % ["已废奴" if "abolition" in sim.passed_laws else "未废奴", sim.building_count("coffee_plantation")]
			"je_caudillismo":
				ratio = clampf(float(sim.reform_law_count()) / 3.0, 0.0, 1.0)
				text = "已颁改革法律 %d/3" % sim.reform_law_count()
			"je_great_game":
				var s_gg: float = (1.0 if not sim.power_bloc.is_empty() else 0.0) + clampf(float(sim.building_count("rail") + sim.building_count("barracks")) / 5.0, 0.0, 1.0)
				ratio = s_gg / 2.0
				text = "%s · 铁路营垒%d/5" % ["已建集团" if not sim.power_bloc.is_empty() else "待建集团", sim.building_count("rail") + sim.building_count("barracks")]
			"je_pivot_empire":
				var s_p: float = (1.0 if (sim.building_count("rail") >= 1 or sim.building_count("opium_plantation") >= 3) else 0.0) + clampf(sim.treasury / 250000.0, 0.0, 1.0)
				ratio = s_p / 2.0
				text = "南亚秩序与基建 %.0f%%" % (ratio * 100.0)
			"je_manifest_destiny":
				var s_u: float = clampf(float(sim.building_count("rail")) / 2.0, 0.0, 1.0) + clampf(float(sim.industry_levels()) / 18.0, 0.0, 1.0) + (1.0 if (sim.prestige >= 145 or sim.owned_region_ids().size() >= 25) else 0.0)
				ratio = s_u / 3.0
				text = "铁路%d/2 · 工业%d/18" % [sim.building_count("rail"), sim.industry_levels()]
			"je_self_strengthen":
				var s_c: float = (1.0 if "mechanization" in sim.completed_tech else 0.0) + (1.0 if "steam_navy" in sim.completed_tech else 0.0) + clampf(float(sim.reform_law_count()) / 2.0, 0.0, 1.0)
				ratio = s_c / 3.0
				text = "自强进度 %.0f%%" % (ratio * 100.0)
			"je_canals":
				ratio = 1.0 if ("build_suez" in sim.completed_decisions or "build_panama" in sim.completed_decisions) else 0.0
				text = "需执行苏伊士/巴拿马运河决议"
			"je_springtime":
				var s_sp: float = (1.0 if sim.building_count("university") >= 1 else 0.0) + (1.0 if ("suffrage" in sim.passed_laws or "governance" in sim.passed_laws) else 0.0)
				ratio = s_sp / 2.0
				text = "大学%d/1 · 宪政%s" % [mini(sim.building_count("university"), 1), "已立" if ("suffrage" in sim.passed_laws or "governance" in sim.passed_laws) else "未立"]
			"je_greek_revival":
				var s_gr: float = clampf(float(sim.prestige) / 45.0, 0.0, 1.0) + (1.0 if ("nationalism" in sim.completed_tech or "steam_navy" in sim.completed_tech) else 0.0) + (1.0 if (sim.building_count("rail") >= 1 or sim.building_count("port") >= 2) else 0.0)
				ratio = s_gr / 3.0
				text = "威望%d/45 · 港口%d/2" % [sim.prestige, mini(sim.building_count("port"), 2)]
			"je_hindustan_modern":
				var ct_sum: int = sim.building_count("cotton") + sim.building_count("textile")
				var s_hi: float = (1.0 if sim.building_count("rail") >= 1 else 0.0) + clampf(float(ct_sum) / 4.0, 0.0, 1.0) + clampf(sim.trade_capacity / 35.0, 0.0, 1.0)
				ratio = s_hi / 3.0
				text = "铁路%d/1 · 棉纺%d/4" % [mini(sim.building_count("rail"), 1), mini(ct_sum, 4)]
			"je_silk_silver":
				var stp_sum: int = sim.building_count("silk_plantation") + sim.building_count("tea_plantation") + sim.building_count("porcelain_kiln")
				var s_ss: float = clampf(float(stp_sum) / 5.0, 0.0, 1.0) + (1.0 if sim.building_count("port") >= 2 else 0.0) + clampf(sim.trade_used / 20.0, 0.0, 1.0)
				ratio = s_ss / 3.0
				text = "丝茶瓷%d/5 · 商贸%.0f/20" % [mini(stp_sum, 5), minf(sim.trade_used, 20.0)]
			"je_atlantic_abolition":
				var s_aa: float = (1.0 if "abolition" in sim.passed_laws else 0.0) + (1.0 if ("migration" in sim.passed_laws or "schools" in sim.passed_laws) else 0.0) + clampf(sim.sol / 11.5, 0.0, 1.0)
				ratio = s_aa / 3.0
				text = "%s · 生活%.1f/11.5" % ["已废奴" if "abolition" in sim.passed_laws else "未废奴", sim.sol]
			"je_trade_hegemon":
				var pg_c: int = sim.active_prestige_goods().size()
				var s_th: float = (1.0 if pg_c >= 1 else 0.0) + clampf(sim.trade_advantage / 60.0, 0.0, 1.0) + clampf(float(sim.trade_pacts.size()) / 2.0, 0.0, 1.0)
				ratio = s_th / 3.0
				text = "名牌%d/1 · 优势%.0f/60 · 商约%d/2" % [mini(pg_c, 1), sim.trade_advantage, mini(sim.trade_pacts.size(), 2)]
			"je_scramble_africa":
				var s_af: float = (1.0 if "quinine" in sim.completed_tech else 0.0) + (1.0 if sim.active_colonial_law() in ["colonization", "colonial_exploitation"] else 0.0) + clampf(float(sim.navy) / 24.0, 0.0, 1.0)
				ratio = s_af / 3.0
				text = "%s · 殖民法%s · 海军%d/24" % ["已研奎宁" if "quinine" in sim.completed_tech else "缺奎宁", "就绪" if sim.active_colonial_law() in ["colonization", "colonial_exploitation"] else "待立", sim.navy]
			"je_taiping_reform":
				var rad_ok: bool = sim.radicals < sim.population * 35000.0
				var s_tr: float = (1.0 if rad_ok else 0.0) + clampf(float(sim.industry_levels()) / 10.0, 0.0, 1.0) + (1.0 if ("schools" in sim.passed_laws or sim.building_count("rail") >= 2) else 0.0)
				ratio = s_tr / 3.0
				text = "激进可控:%s · 工业%d/10" % ["是" if rad_ok else "否", sim.industry_levels()]
			"je_house_divided":
				var heavy_us: int = sim.building_count("steel") + sim.building_count("rail")
				var s_hd: float = (1.0 if "abolition" in sim.passed_laws else 0.0) + clampf(float(heavy_us) / 8.0, 0.0, 1.0)
				ratio = s_hd / 2.0
				text = "%s · 钢轨%d/8" % ["已废奴" if "abolition" in sim.passed_laws else "待废奴", heavy_us]
			"je_eastern_question":
				var s_eq: float = clampf(float(sim.navy) / 24.0, 0.0, 1.0) + clampf(sim.influence / 40.0, 0.0, 1.0)
				ratio = s_eq / 2.0
				text = "舰队%d/24 · 影响力%.0f/40" % [sim.navy, sim.influence]
			"je_world_exhibition":
				var s_ve: float = (1.0 if ("conveyor_assembly" in sim.completed_tech or sim.building_count("power_plant") >= 1 or sim.building_count("auto_factory") >= 1) else 0.0) + (1.0 if "world_fair" in sim.completed_decisions else 0.0)
				ratio = s_ve / 2.0
				text = "电气汽车:%s · 世博:%s" % ["已建" if ("conveyor_assembly" in sim.completed_tech or sim.building_count("power_plant") >= 1 or sim.building_count("auto_factory") >= 1) else "待达", "已办" if "world_fair" in sim.completed_decisions else "待办"]
			"je_oil_black_gold":
				var oils: int = sim.building_count("oil_well")
				var s_ob: float = (1.0 if "combustion_engine" in sim.completed_tech else 0.0) + clampf(float(oils) / 3.0, 0.0, 1.0)
				ratio = s_ob / 2.0
				text = "内燃机:%s · 油井%d/3" % ["已研" if "combustion_engine" in sim.completed_tech else "未研", oils]
			"je_opium_crisis":
				var oc_s: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
				var st_oc: String = str(oc_s.get("stage", ""))
				var hk_lost_j: bool = _region_has_treaty_port_for(sim, "STATE_SHAOZHOU", "GBR")
				var b_wks: int = int(oc_s.get("ban_weeks", 0))
				var add_j: float = clampf(float(oc_s.get("addiction_level", 0.0)), 0.0, 1.0)
				if st_oc in ["resolved_ban", "resolved_pacified"] and not hk_lost_j and add_j <= 0.01:
					ratio = 1.0
					text = "禁烟护港成功"
				elif st_oc == "resolved_gbr_win" or hk_lost_j:
					ratio = 0.0
					text = "香港已割作条约港 · 需振作图强"
				elif st_oc == "chi_appeased":
					ratio = 0.0
					text = "弛禁烟毒深重(产能-12%/军力-20%) · 可颁【重颁严厉禁烟令】"
				elif st_oc == "chi_monopoly":
					ratio = 0.15
					text = "官营缓兵(尚存烟毒) · 可颁【重颁严厉禁烟令】"
				elif st_oc in ["chi_banned", "war_ultimatum", "war_active"]:
					ratio = clampf(float(b_wks) / 260.0, 0.02, 1.0 if (b_wks >= 260 and add_j <= 0.01 and not hk_lost_j) else 0.99)
					text = "禁烟护疆 %d/260周" % mini(260, b_wks)
				else:
					ratio = 0.0
					text = "静候虎门危机裁断"
			"je_opium_war_gbr":
				var oc_g: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
				var st_g: String = str(oc_g.get("stage", ""))
				var hk_held_g: bool = _region_has_treaty_port_for(sim, "STATE_SHAOZHOU", "GBR")
				if hk_held_g or st_g in ["resolved_gbr_win", "resolved_pacified"]:
					ratio = 1.0
					text = "已占香港条约港" if hk_held_g else "已立对华和睦商约"
				elif st_g == "war_active":
					ratio = 0.65
					text = "远东对华博弈/战事进行中"
				else:
					ratio = 0.10
					text = "等待远东对华方略抉择"
			_:
				ratio = 0.0
	return {"done": done, "eligible": eligible, "ratio": clampf(ratio, 0.0, 1.0), "progress_text": text}


static func _region_has_treaty_port_for(sim, rid: String, owner_cid: String = "") -> bool:
	for sp_id in sim.region_splits:
		var sp = sim.region_splits[sp_id]
		if not (sp is Dictionary):
			continue
		if str(sp.get("parent", "")) != rid or not bool(sp.get("is_treaty_port", false)):
			continue
		var sp_own: String = str(sim.owners.get(str(sp_id), sp.get("owner", "")))
		if owner_cid == "" or sp_own == owner_cid:
			return true
	return false


static func tick_opium_crisis(sim) -> void:
	if not sim.countries.has("CHI") or not sim.countries.has("GBR"):
		return
	if sim.is_country_extinct("CHI") or sim.is_country_extinct("GBR"):
		return
	var oc: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
	var stage: String = str(oc.get("stage", ""))
	var hk_lost: bool = _region_has_treaty_port_for(sim, "STATE_SHAOZHOU", "GBR")
	var shaozhou_own: String = str(sim.owners.get("STATE_SHAOZHOU", ""))

	if sim.player == "CHI":
		if stage == "" and sim.week >= 20 and shaozhou_own == "CHI" and not hk_lost:
			if sim.active_event.is_empty():
				var ev1 := CommonEvents.get_by_id("opium_chi_crisis")
				if not ev1.is_empty():
					sim.active_event = CommonEvents.build_payload(sim, ev1, {"partner": "GBR"})
					oc["stage"] = "chi_pending"
					sim.opium_crisis = oc
		elif stage == "chi_banned":
			oc["ban_weeks"] = int(oc.get("ban_weeks", 0)) + 1
			var deadline: int = int(oc.get("deadline_week", 999999))
			if not bool(oc.get("gbr_responded", false)) and sim.week >= deadline and sim.active_event.is_empty():
				oc["gbr_responded"] = true
				var pacifist: bool = bool(oc.get("force_gbr_backdown", false)) if oc.has("force_gbr_backdown") else (randf() < 0.28)
				if pacifist:
					oc["stage"] = "war_ultimatum_pacified"
					var ev_bd := CommonEvents.get_by_id("opium_chi_gbr_backed_down")
					if not ev_bd.is_empty():
						sim.active_event = CommonEvents.build_payload(sim, ev_bd, {"partner": "GBR"})
				else:
					oc["stage"] = "war_ultimatum"
					var ev_ul := CommonEvents.get_by_id("opium_chi_gbr_war_ultimatum")
					if not ev_ul.is_empty():
						sim.active_event = CommonEvents.build_payload(sim, ev_ul, {"partner": "GBR"})
			sim.opium_crisis = oc
		elif stage == "war_active":
			oc["ban_weeks"] = int(oc.get("ban_weeks", 0)) + 1
			if not sim.conflict.state.is_empty() and str(sim.conflict.state.get("target", "")) == "GBR":
				oc["war_started"] = true
			elif hk_lost:
				oc["stage"] = "resolved_gbr_win"
				oc["war_started"] = false
			elif bool(oc.get("war_started", false)) and sim.conflict.state.is_empty():
				oc["stage"] = "chi_banned"
				oc["war_started"] = false
				oc["ban_weeks"] = int(oc.get("ban_weeks", 0)) + 40
				sim.prestige_bonus += 12.0
				sim.loyalists += 25000.0
				sim.log_entry("击退远征舰队 · 保全香港", "大清成功抵御不列颠远征军锋芒，保住广东东部深港海疆并重振禁烟大计。")
			sim.opium_crisis = oc
		elif stage in ["chi_appeased", "chi_monopoly"]:
			var add_lvl: float = clampf(float(oc.get("addiction_level", 0.0)), 0.0, 1.0)
			if add_lvl > 0.0:
				sim.radicals += 900.0 * add_lvl
				sim.loyalists = maxf(0.0, sim.loyalists - 350.0 * add_lvl)
	elif sim.player == "GBR":
		if stage == "" and sim.week >= 20 and shaozhou_own == "CHI" and not hk_lost:
			if sim.active_event.is_empty():
				var ev_g := CommonEvents.get_by_id("opium_gbr_crisis")
				if not ev_g.is_empty():
					sim.active_event = CommonEvents.build_payload(sim, ev_g, {"partner": "CHI"})
					oc["stage"] = "gbr_pending"
					sim.opium_crisis = oc
		elif stage == "war_active":
			if hk_lost:
				oc["stage"] = "resolved_gbr_win"
				oc["war_started"] = false
			elif not sim.conflict.state.is_empty() and str(sim.conflict.state.get("target", "")) == "CHI":
				oc["war_started"] = true
			elif bool(oc.get("war_started", false)) and sim.conflict.state.is_empty():
				oc["stage"] = "resolved_pacified"
				oc["war_started"] = false
			sim.opium_crisis = oc
	else:
		if stage == "" and sim.week >= 20 and shaozhou_own == "CHI" and not hk_lost:
			var roll: float = randf()
			if roll < 0.65:
				sim.create_treaty_port("STATE_SHAOZHOU", "GBR", "香港")
				oc["stage"] = "resolved_gbr_win"
				sim.log_entry("东方变局：《南京条约》签订", "大清禁烟战败并签订城下之约，将广东东部『香港』1省割让予不列颠设立条约港。")
			elif roll < 0.85:
				oc["stage"] = "chi_appeased"
				oc["addiction_level"] = 0.75
				sim.log_entry("东方变局：清廷弛禁妥协", "大清内廷选择弛禁征税妥协，保住香港免战而国内白银剧泄、国势愈疲。")
			else:
				oc["stage"] = "resolved_pacified"
				sim.log_entry("东方变局：英伦议会否决对华用兵", "威斯敏斯特和平派赢得投票，英国撤回远征舰队并放弃争夺香港条约港。")
			sim.opium_crisis = oc
