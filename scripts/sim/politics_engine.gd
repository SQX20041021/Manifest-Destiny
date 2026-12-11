extends RefCounted
## Domestic politics engine: laws, social movements, interest groups, agitators, and event resolutions.

const Data = preload("res://scripts/game_data.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")


static func shift_approval(sim, group_name: String, delta: int) -> void:
	if sim.group_approval.has(group_name):
		sim.group_approval[group_name] = clampi(int(sim.group_approval[group_name]) + delta, -10, 10)


static func _add_building(sim, cap: String, bid: String, count: int = 1) -> void:
	if sim.buildings.has(cap):
		sim.buildings[cap][bid] = int(sim.buildings[cap].get(bid, 0)) + count
		sim.topology_rev += 1


static func _shift_rel(sim, cid: String, delta: int) -> void:
	if sim.relations.has(cid):
		sim.relations[cid] = clampi(int(sim.relations[cid]) + delta, -100, 100)


static func movement_support(sim, movement: String) -> float:
	var base: float = sim.radicals / maxf(sim.population * 1000000.0, 1.0) * 100.0
	var ag_boost: float = float(sim.agitators.get("active", []).size()) * 4.5
	match movement:
		"labor":
			var soc: float = 10.0 if "socialism" in sim.completed_tech else 0.0
			return clampf(base + sim.group_approval.get("工会", 0) * 2.0 + (sim.literacy - 40.0) * 0.3 + soc + ag_boost, 0.0, 100.0)
		"reform":
			var gov: float = 8.0 if "governance" in sim.passed_laws else 0.0
			return clampf(base + sim.group_approval.get("知识分子", 0) * 2.0 + gov + ag_boost, 0.0, 100.0)
		"royalist":
			return clampf(12.0 + sim.group_approval.get("地主", 0) * 2.2 + (8.0 if "sovereign_empire" == str(sim.power_bloc.get("identity", "")) else 0.0), 0.0, 100.0)
		"national":
			return clampf(base * 0.8 + (12.0 if "nationalism" in sim.completed_tech else 0.0) + (15.0 if "pan_nationalism" in sim.completed_tech else 0.0) + ag_boost, 0.0, 100.0)
		"abolition":
			return clampf(0.0 if "abolition" in sim.passed_laws else (base + 14.0 + sim.group_approval.get("知识分子", 0) * 1.8 + ag_boost), 0.0, 100.0)
	return clampf(base, 0.0, 100.0)


static func movement_activism(sim, movement: String) -> float:
	if movement == "abolition" and ("abolition" in sim.passed_laws):
		return 0.0
	if sim.movement_activism.has(movement):
		return clampf(float(sim.movement_activism[movement]), 0.0, 100.0)
	return clampf(movement_support(sim, movement) + 4.0, 0.0, 100.0)


static func tick_movements(sim) -> void:
	var aligned_igs := {
		"labor": ["工会"],
		"reform": ["知识分子", "小市民"],
		"royalist": ["地主", "虔信者"],
		"national": ["武装力量", "小市民"],
		"abolition": ["知识分子", "工会"],
	}
	var police_lv: int = int(sim.institution_levels.get("police", 0))
	var home_lv: int = int(sim.institution_levels.get("home_affairs", 0))
	for mv in aligned_igs.keys():
		if mv == "abolition" and ("abolition" in sim.passed_laws):
			sim.movement_activism[mv] = 0.0
			continue
		var sup: float = movement_support(sim, mv)
		var cool: float = 0.0
		var heat: float = 0.0
		for ig in aligned_igs[mv]:
			var app: int = sim.effective_ig_approval(str(ig)) if sim.has_method("effective_ig_approval") else int(sim.group_approval.get(str(ig), 0))
			if app >= 5:
				# V4：利益集团满意度 >= +5 时逐步退出激烈政治运动
				cool += 10.0 + float(app - 5) * 2.5
			elif app < -2:
				heat += float(-app - 2) * 3.0
		var target_act: float = clampf(sup + heat - cool - float(police_lv) * 2.5 - float(home_lv) * 3.0, 0.0, 100.0)
		var cur_act: float = movement_activism(sim, mv)
		var next_act: float = clampf(lerpf(cur_act, target_act, 0.16), 0.0, 100.0)
		sim.movement_activism[mv] = next_act
		# V3 阈值后果：>50 持续产出激进派；>=75 触发革命危机预警
		if next_act > 50.0:
			var rad_add: float = (next_act - 50.0) * 26.0 * maxf(0.35, 1.0 - float(police_lv) * 0.08 - float(home_lv) * 0.07)
			sim.radicals += rad_add
		if next_act >= 75.0 and int(sim.week) % 13 == 0:
			var mv_names := {"labor": "劳工运动", "reform": "立宪改革运动", "royalist": "保皇复辟运动", "national": "民族主义运动", "abolition": "废奴运动"}
			sim.log_entry("社会革命预警", "「%s」激进活跃度已达 %.0f%%（≥75%%），激进派迅速膨胀，亟需安抚或立法回应！" % [str(mv_names.get(mv, mv)), next_act])


static func law_movement_bonus(sim, law: String) -> float:
	var mv_id: String = ""
	if law in ["labor", "welfare", "rights_of_women", "poor_laws", "council_republic", "graduated_taxation"]:
		mv_id = "labor"
	elif law in ["suffrage", "wealth_voting", "landed_voting", "governance", "presidential_republic", "schools", "church_schools", "free_trade", "taxation", "censorship", "land_reform", "homestead_act", "civil_service", "elected_bureaucrats", "consumption_based_taxation", "cultural_exclusion"]:
		mv_id = "reform"
	elif law in ["army", "police", "militarized_police", "church", "state_religion", "mercantilism", "monarchy", "autocracy", "state_censorship"]:
		mv_id = "royalist"
	elif law in ["citizenship", "migration", "migration_controls", "colonization", "frontier_colonization", "colonial_exploitation"]:
		mv_id = "national"
	elif law == "abolition":
		mv_id = "abolition"
	if mv_id == "":
		return 0.0
	var act: float = movement_activism(sim, mv_id)
	# V3：<25 惰性无效；>=25 对相关立法产生正面推动
	if act < 25.0:
		return 0.0
	return clampf((act - 20.0) * 0.22, 0.0, 14.0)


## 选举资格 → 席位/政治权重：现行权力分配法决定各集团把社会势力(clout)转化为议会席位的倍率。
## 普选按人口势力放大劳工/农民；财产/地产选举剥夺无产者席位；独裁/寡头/无选举法只留宫廷与军政渠道。
static func political_weights(sim) -> Dictionary:
	var franchise: String = sim.active_law_in_group("distribution_of_power")
	var raw: Dictionary = {}
	var total := 0.0
	for g in Data.GROUPS:
		var gname: String = str(g.name)
		var mult: float = 1.0
		match franchise:
			"suffrage":
				mult = float({"工会": 1.30, "乡村民众": 1.20, "知识分子": 1.05, "地主": 0.80}.get(gname, 1.0))
			"wealth_voting":
				mult = float({"工业家": 1.60, "小市民": 1.35, "知识分子": 1.10, "地主": 0.85, "工会": 0.25, "乡村民众": 0.30}.get(gname, 1.0))
			"landed_voting":
				mult = float({"地主": 1.70, "虔信者": 1.20, "小市民": 0.80, "工业家": 0.70, "知识分子": 0.70, "乡村民众": 0.50, "工会": 0.15}.get(gname, 1.0))
			"oligarchy":
				mult = float({"地主": 1.35, "工业家": 1.30, "小市民": 1.10}.get(gname, 0.50))
			_:
				# autocracy 或尚未立选举法：宫廷、军队与教廷渠道主导。
				mult = float({"地主": 1.45, "武装力量": 1.30, "虔信者": 1.10}.get(gname, 0.55))
		var w: float = maxf(0.5, float(sim.effective_group_clout(gname)) * mult)
		raw[gname] = w
		total += w
	for gname in raw:
		raw[gname] = float(raw[gname]) / maxf(total, 0.001)
	return raw


## 集团对某法的立场强度：主导集团按 LAWS.support（支持强度%，50=标准）折算，
## backers 次要支持(+0.5)，oppose 反对(-0.9)，其余中立(0)；若传入 sim，则叠加领袖意识形态修正。
static func law_stance(law: String, gname: String, sim = null) -> float:
	var spec: Dictionary = Data.LAWS.get(law, {})
	if spec.is_empty():
		return 0.0
	var base: float = 0.0
	if gname == str(spec.get("group", "")):
		base = clampf(float(spec.get("support", 50)) / 50.0, 0.4, 1.25)
	elif gname in spec.get("backers", []):
		base = 0.5
	elif gname in spec.get("oppose", []):
		base = -0.9
	if sim != null:
		var ld: Dictionary = sim.ig_leaders.get(gname, {})
		var id_id: String = str(ld.get("ideology_id", ""))
		var id_spec: Dictionary = Data.LEADER_IDEOLOGIES.get(id_id, {})
		if not id_spec.is_empty():
			if law in id_spec.get("supports", []):
				base = clampf(maxf(base + 0.55, 0.70), -1.0, 1.25)
			elif law in id_spec.get("opposes", []):
				if base > 0.0:
					base = clampf(base - 0.55, -0.35, 1.25)
				else:
					base = clampf(minf(base - 0.55, -0.70), -1.0, 1.25)
	return base


# 上议院：按各集团席位与对该法案的立场加权，返回 -1(全面封杀) .. +1(一致支持)。
static func upper_house_support(sim, law: String) -> float:
	var seats: Dictionary = sim.upper_house_seats()
	var total := 0.0
	var net := 0.0
	for gname in seats.keys():
		var s: float = float(seats[gname])
		total += s
		net += s * clampf(law_stance(law, str(gname), sim), -1.0, 1.0)
	if total <= 0.0:
		return 0.0
	return clampf(net / total, -1.0, 1.0)


static func law_stage_weeks(law: String) -> float:
	var spec: Dictionary = Data.LAWS.get(law, {})
	if spec.is_empty():
		return 18.0
	var scale: float = 1.05 if int(spec.get("tier", 1)) >= 2 else 0.85
	return maxf(10.0, float(spec.get("weeks", 18)) * scale)


static func law_enactment_chances(sim, law: String) -> Dictionary:
	if not Data.LAWS.has(law):
		return {
			"success": 0.0, "advance": 0.0, "debate": 0.0, "stall": 100.0,
			"has_sponsor": false, "gov_support_igs": [], "out_support_igs": [],
			"gov_oppose_igs": [], "out_oppose_igs": [], "gov_support_weight": 0.0,
			"gov_oppose_weight": 0.0, "opp_total_weight": 0.0, "movement_bonus": 0.0,
			"enactment_bonus": 0.0, "stage_weeks": 18.0, "est_total_weeks": 54.0,
			"blocker_reason": "无效法案",
		}
	var weights: Dictionary = political_weights(sim)
	var leg: int = legitimacy(sim)
	var uhs: float = upper_house_support(sim, law)
	var is_active: bool = (sim.reform == law)
	var amend: String = str(sim.reform_amendment) if is_active else ""
	var concession: float = clampf(float(sim.upper_house_concession), 0.0, 0.5) if is_active else 0.0
	var enact_bonus: float = clampf(float(sim.reform_enactment_bonus), -20.0, 35.0) if is_active else 0.0

	var gov_sup_igs: Array[String] = []
	var out_sup_igs: Array[String] = []
	var gov_opp_igs: Array[String] = []
	var out_opp_igs: Array[String] = []
	var gov_sup_w: float = 0.0
	var gov_opp_w: float = 0.0
	var opp_tot_w: float = 0.0
	var out_sup_contrib: float = 0.0
	var raw_success: float = 0.0
	var raw_stall: float = 0.0

	for g in Data.GROUPS:
		var gname: String = str(g.name)
		var stance: float = law_stance(law, gname, sim)
		if is_zero_approx(stance):
			continue
		var w_pct: float = float(weights.get(gname, 0.0)) * 100.0
		var clout_i: int = int(sim.effective_group_clout(gname))
		var app_eff: float = float(sim.effective_ig_approval(gname)) if sim.has_method("effective_ig_approval") else float(sim.group_approval.get(gname, 0))
		var in_gov: bool = gname in sim.government_igs
		if stance > 0.0:
			var conv: float = clampf(0.85 + app_eff * 0.035, 0.50, 1.20) * (1.20 if clout_i >= 20 else 1.0)
			if in_gov:
				gov_sup_w += w_pct
				gov_sup_igs.append(gname)
				raw_success += w_pct * stance * conv * 1.15
			else:
				out_sup_igs.append(gname)
				out_sup_contrib += w_pct * stance * conv * 0.12
		else:
			var opp_str: float = absf(stance) * (1.15 if clout_i >= 20 else 1.0)
			var anger: float = clampf(1.0 + maxf(0.0, -app_eff) * 0.06, 1.0, 1.45)
			opp_tot_w += w_pct
			if in_gov:
				gov_opp_w += w_pct
				gov_opp_igs.append(gname)
				raw_stall += w_pct * opp_str * anger * 0.90
			else:
				out_opp_igs.append(gname)
				raw_stall += w_pct * opp_str * anger * 0.98

	var mv_bonus: float = clampf(law_movement_bonus(sim, law) * 1.15, 0.0, 18.0)
	var ag_bonus: float = 0.0
	var ag_active: Array = sim.agitators.get("active", [])
	var ag_leaders: Dictionary = sim.agitators.get("leaders", {})
	for ag_id_v in ag_active:
		var ag_id: String = str(ag_id_v)
		var ag_f: Dictionary = _find_agitator(ag_id)
		if str(ag_f.get("law", "")) == law:
			ag_bonus += 8.0 if bool(ag_leaders.get(ag_id, false)) else 3.0
	var has_sponsor: bool = (gov_sup_w > 0.5) or (mv_bonus > 0.5) or (ag_bonus > 0.5)

	var amend_sup: float = 6.0 if amend == "funded" else (4.0 if amend == "compromise" else 0.0)
	var bloc_sup: float = 0.0
	if "creative_legislature" in sim.power_bloc.get("principles", []):
		var cl_mult: float = float(sim.bloc_principle_mult("creative_legislature")) if sim.has_method("bloc_principle_mult") else 1.0
		bloc_sup = 5.0 * cl_mult
	var bur_deficit: bool = float(sim.bureaucracy) < float(sim.bureaucracy_upkeep)
	raw_success += minf(5.0, out_sup_contrib) + mv_bonus + ag_bonus + enact_bonus + uhs * 12.0 + concession * 12.0 + amend_sup + bloc_sup + (-4.0 if bur_deficit else 0.0)
	var success_v: float = clampf(raw_success, 1.0, 4.0) if not has_sponsor else clampf(raw_success, 3.0, 82.0)

	if amend == "compromise":
		raw_stall *= 0.72
	elif amend == "gradual":
		raw_stall *= 0.80
	elif amend == "funded":
		raw_stall *= 0.92
	if bur_deficit:
		raw_stall += 8.0
	raw_stall += maxf(0.0, float(50 - leg)) * 0.25
	if not has_sponsor:
		raw_stall += 20.0
	var stall_v: float = clampf(raw_stall, 0.0, 78.0)

	if success_v + stall_v > 95.0:
		var scale_s: float = 95.0 / (success_v + stall_v)
		success_v *= scale_s
		stall_v *= scale_s
	var rem: float = maxf(0.0, 100.0 - success_v - stall_v)
	var advance_v: float = clampf(rem * (0.28 + clampf(float(leg - 40) / 150.0, 0.0, 0.22)), 0.0, rem * 0.55) if has_sponsor else 0.0
	var debate_v: float = maxf(0.0, 100.0 - success_v - stall_v - advance_v)

	var stage_w: float = law_stage_weeks(law)
	var leg_mult: float = 0.45 + clampf(float(leg - 25) / 75.0, 0.0, 1.0) * 0.70
	var bur_ratio: float = (float(sim.bureaucracy) - float(sim.bureaucracy_upkeep)) / maxf(20.0, float(sim.bureaucracy_upkeep))
	var bur_mult: float = clampf(1.0 + bur_ratio * 0.20, 0.70, 1.15)
	var gov_opp_drag: float = clampf(1.0 - gov_opp_w * 0.009, 0.55, 1.0)
	var bloc_spd: float = 1.12 if str(sim.power_bloc.get("identity", "")) == "ideological_union" else 1.0
	var tech_spd: float = 1.08 if "pan_nationalism" in sim.completed_tech else 1.0
	var uh_spd: float = clampf(1.0 + uhs * 0.20 + concession * 0.15, 0.75, 1.25)
	var est_spd: float = clampf(leg_mult * bur_mult * gov_opp_drag * bloc_spd * tech_spd * uh_spd, 0.28, 1.35)
	var est_total_weeks: float = roundf(stage_w * 3.0 / maxf(0.28, est_spd))

	var blocker: String = ""
	if not has_sponsor:
		blocker = "无在朝利益集团或政治运动支持（通过率极低）"
	elif not gov_opp_igs.is_empty():
		blocker = "在朝反对掣肘：" + "、".join(gov_opp_igs)
	elif not out_opp_igs.is_empty():
		blocker = "在野反对阻挠：" + "、".join(out_opp_igs)
	elif leg < 25:
		blocker = "内阁合法性低于 25%，审议停滞"

	return {
		"success": success_v,
		"advance": advance_v,
		"debate": debate_v,
		"stall": stall_v,
		"has_sponsor": has_sponsor,
		"gov_support_igs": gov_sup_igs,
		"out_support_igs": out_sup_igs,
		"gov_oppose_igs": gov_opp_igs,
		"out_oppose_igs": out_opp_igs,
		"gov_support_weight": gov_sup_w,
		"gov_oppose_weight": gov_opp_w,
		"opp_total_weight": opp_tot_w,
		"movement_bonus": mv_bonus,
		"enactment_bonus": enact_bonus,
		"stage_weeks": stage_w,
		"est_total_weeks": est_total_weeks,
		"blocker_reason": blocker,
	}


static func law_support(sim, law: String) -> float:
	if not Data.LAWS.has(law):
		return 0.0
	var ch: Dictionary = law_enactment_chances(sim, law)
	var sc: float = float(ch.success) * 0.90 + (100.0 - float(ch.stall)) * 0.30 - 15.0
	return clampf(sc, 2.0, 95.0)


## 组阁因果链：按政治权重×民意好感排序，政体主导集团优先入阁，凑足过半权重联盟。
static func seed_government_coalition(sim) -> void:
	var weights: Dictionary = political_weights(sim)
	var ranked: Array = []
	for g in Data.GROUPS:
		var gname: String = str(g.name)
		if not sim.group_approval.has(gname):
			continue
		var score: float = float(weights.get(gname, 0.0)) * (1.0 + float(sim.group_approval.get(gname, 0)) * 0.06)
		ranked.append({"name": gname, "score": score})
	ranked.sort_custom(func(a, b): return float(a.score) > float(b.score))
	sim.government_igs = []
	var coverage := 0.0
	var gov_law: String = sim.active_law_in_group("governance")
	var lead: String = str(Data.LAWS.get(gov_law, {}).get("group", ""))
	if lead != "" and sim.group_approval.has(lead) and float(weights.get(lead, 0.0)) >= 0.05:
		sim.government_igs.append(lead)
		coverage += float(weights.get(lead, 0.0))
	for e in ranked:
		if coverage >= 0.55 or sim.government_igs.size() >= 3:
			break
		var gname: String = str(e.name)
		if gname in sim.government_igs:
			continue
		sim.government_igs.append(gname)
		coverage += float(weights.get(gname, 0.0))
	if legitimacy(sim) < 60:
		var top_ig := ""
		var top_clout := -1
		for g in Data.GROUPS:
			var gname: String = str(g.name)
			if gname in sim.government_igs:
				continue
			var c_val: int = sim.effective_group_clout(gname)
			if c_val > top_clout:
				top_clout = c_val
				top_ig = gname
		if top_ig != "":
			sim.government_igs.append(top_ig)


static func legitimacy(sim) -> int:
	if sim.government_igs.is_empty():
		return 0
	var weights: Dictionary = political_weights(sim)
	var coverage := 0.0
	var app_sum := 0.0
	for gname in sim.government_igs:
		coverage += float(weights.get(str(gname), 0.0))
		app_sum += float(sim.effective_ig_approval(str(gname))) if sim.has_method("effective_ig_approval") else float(sim.group_approval.get(str(gname), 0))
	# 执政联盟掌握的政治权重份额是合法性的主干。
	var score: float = 12.0 + coverage * 62.0
	var avg_app: float = app_sum / float(sim.government_igs.size())
	score += avg_app * 2.2
	# 政体一致性：政体主导集团入阁则正统，被排除则法统受损。
	var gov_law: String = sim.active_law_in_group("governance")
	if gov_law != "":
		var lead: String = str(Data.LAWS.get(gov_law, {}).get("group", ""))
		if lead in sim.government_igs:
			score += 8.0 + float(weights.get(lead, 0.0)) * 18.0
		else:
			score -= 8.0
	score += float(sim.ruler.get("leg_mod", 0))
	# 联盟内部路线摩擦。
	if ("地主" in sim.government_igs) and ("工会" in sim.government_igs):
		score -= 12.0
	if ("地主" in sim.government_igs) and ("知识分子" in sim.government_igs):
		score -= 7.0
	if ("虔信者" in sim.government_igs) and ("知识分子" in sim.government_igs):
		score -= 7.0
	# 民意与治理绩效：激进派压过效忠派、底层生活困顿、财政失序都会侵蚀统治正当性。
	var rad_p: float = float(sim.radicals)
	var loy_p: float = float(sim.loyalists)
	var mood: float = 0.0
	if rad_p + loy_p > 1.0:
		mood += (loy_p - rad_p) / (rad_p + loy_p) * 12.0
	var sol_l: float = float(sim.sol_lower)
	if sol_l < 8.0:
		mood -= (8.0 - sol_l) * 1.6
	if sim.bankruptcy_weeks > 0:
		mood -= 14.0
	score += clampf(mood, -25.0, 10.0)
	# 事件带来的临时政治资本（承诺改革 / 驳回请愿等），随时间衰减。
	score += float(sim.get("legitimacy_boost"))
	if "creative_legislature" in sim.power_bloc.get("principles", []):
		var cl_lv: int = int(sim.bloc_principle_level("creative_legislature")) if sim.has_method("bloc_principle_level") else 1
		if cl_lv >= 2:
			score += 4.0 * float(cl_lv - 1)
	if has_elections(sim):
		var el: Dictionary = sim.get("election") if sim.get("election") is Dictionary else {}
		var m_party: String = str(el.get("mandate_party", ""))
		var m_weeks: int = int(el.get("mandate_weeks", 0))
		if m_party != "" and m_weeks > 0:
			var m_in_gov := false
			for p_v in sim.parties:
				if str(p_v.get("id", "")) == m_party:
					m_in_gov = bool(p_v.get("in_gov", false))
					break
			score += 10.0 if m_in_gov else -10.0
	return clampi(int(round(score)), 0, 100)


static func legitimacy_tier(sim) -> String:
	var leg: int = legitimacy(sim)
	if leg >= 90:
		return "正义内阁"
	if leg >= 75:
		return "正统政府"
	if leg >= 50:
		return "可议政府"
	if leg >= 25:
		return "微弱政权"
	return "非法内阁"


static func toggle_government_ig(sim, group_name: String) -> bool:
	sim.last_error = ""
	if not sim.group_approval.has(group_name):
		sim.last_error = "无效的利益集团。"
		return false
	var clout: int = int(sim.effective_group_clout(group_name))
	var app: int = int(sim.group_approval.get(group_name, 0))
	if group_name in sim.government_igs:
		if sim.government_igs.size() <= 1:
			sim.last_error = "执政内阁至少需要保留 1 个利益集团。"
			return false
		sim.government_igs.erase(group_name)
		shift_approval(sim, group_name, -2 if clout > 20 else -1)
		# V4：被逐出内阁时，该集团约 25% 的活跃政治拥护者转为激进派
		var exp_rad: float = maxf(6000.0, sim.population * 1_000_000.0 * (float(clout) / 100.0) * 0.05 * 0.25)
		sim.radicals += exp_rad
		sim.log_entry("改组执政联盟", "将『%s』移出执政内阁（激进派+%.0f），当前内阁合法性为 %d（%s）。" % [group_name, exp_rad, legitimacy(sim), legitimacy_tier(sim)])
	else:
		if clout < 4:
			sim.last_error = "『%s』势力过微（%d%% < 4%% 边缘门槛），暂无法入阁执政。" % [group_name, clout]
			return false
		if app <= -10:
			sim.last_error = "『%s』对现政府极度敌视（好感 %d ≤ -10），拒绝加入执政联盟。" % [group_name, app]
			return false
		sim.government_igs.append(group_name)
		shift_approval(sim, group_name, 1)
		sim.log_entry("改组执政联盟", "邀『%s』加入执政内阁，当前内阁合法性为 %d（%s）。" % [group_name, legitimacy(sim), legitimacy_tier(sim)])
	sim.recalculate()
	return true


static func institution_max_level(sim, inst_id: String) -> int:
	var spec: Dictionary = Data.INSTITUTIONS.get(inst_id, {})
	if spec.is_empty():
		return 0
	var active_law: String = sim.active_law_in_group(str(spec.law_group))
	var by_law: Dictionary = spec.get("max_by_law", {})
	return int(by_law.get(active_law, 0))


static func sync_institutions_to_laws(sim, seed_initial: bool = false) -> void:
	for inst_id in Data.INSTITUTIONS:
		var spec: Dictionary = Data.INSTITUTIONS[inst_id]
		var max_lvl: int = institution_max_level(sim, inst_id)
		var cur: int = int(sim.institution_levels.get(inst_id, 0))
		if seed_initial:
			cur = mini(int(spec.get("seed_level", 1)), max_lvl)
		sim.institution_levels[inst_id] = clampi(cur, 0, max_lvl)
		# 开局已按法律设立并有编制的机构，视为已落成。
		if int(sim.institution_levels[inst_id]) > 0:
			sim.institution_built[inst_id] = true


static func change_institution_level(sim, inst_id: String, delta: int) -> bool:
	sim.last_error = ""
	if not Data.INSTITUTIONS.has(inst_id) or delta not in [-1, 1]:
		sim.last_error = "无效的机构或调整幅度。"
		return false
	var cur: int = int(sim.institution_levels.get(inst_id, 0))
	var max_lvl: int = institution_max_level(sim, inst_id)
	var nxt: int = cur + delta
	if nxt < 0:
		sim.last_error = "机构等级已为最低（0级）。"
		return false
	if nxt > max_lvl:
		if max_lvl == 0:
			sim.last_error = "需先通过对应的社会法案方能设立该行政机构。"
		else:
			sim.last_error = "当前法律下该机构等级上限为 %d 级。" % max_lvl
		return false
	var inst_name: String = str(Data.INSTITUTIONS[inst_id].name)
	# 先决条件：机构必须已在首都建成，才能谈经费档位。
	if not bool(sim.institution_built.get(inst_id, false)):
		for q in sim.institution_build_queue:
			if str(q.get("inst_id", "")) == inst_id:
				sim.last_error = "%s正在首都施工（尚需 %d 周），落成后方可调整经费档位。" % [inst_name, int(q.get("weeks_left", 0))]
				return false
		sim.last_error = "%s尚未设立：需先通过对应法案，再在首都动工建造。" % inst_name
		return false
	# 扩编/精简都要走行政立法程序：消耗政治权威，扩编还受内阁合法性制约。
	if delta > 0:
		if sim.legitimacy() < 25:
			sim.last_error = "内阁合法性不足（%d%%），议会拒绝为%s扩编。" % [sim.legitimacy(), inst_name]
			return false
		if sim.authority < 6.0:
			sim.last_error = "扩编需 6 点权威推动行政立法程序，当前仅 %.0f。" % sim.authority
			return false
		sim.authority -= 6.0
	else:
		if sim.authority < 2.0:
			sim.last_error = "精简需 2 点权威下达行政命令，当前仅 %.0f。" % sim.authority
			return false
		sim.authority -= 2.0
	sim.institution_levels[inst_id] = nxt
	sim.recalculate()
	sim.log_entry("行政机构调整", "%s经费调整为 %d 档（上限 %d 档），消耗 %d 权威，拨款、编制与雇佣即时生效。" % [inst_name, nxt, max_lvl, 6 if delta > 0 else 2])
	return true


static func start_law(sim, law: String) -> bool:
	sim.last_error = ""
	if not Data.LAWS.has(law) or sim.reform != "" or law in sim.passed_laws:
		return false
	if sim.authority < 20.0:
		sim.last_error = "提出法律需要20权威（每周恢复2点）。"
		return false
	sim.authority -= 20.0
	sim.reform = law
	sim.reform_progress = 0.0
	sim.reform_amendment = ""
	sim.reform_stage = 0
	sim.reform_stalls = 0
	sim.reform_enactment_bonus = 0.0
	sim.upper_house_concession = 0.0
	var ch: Dictionary = law_enactment_chances(sim, law)
	var lname: String = str(Data.LAWS.get(law, {}).get("name", law))
	var gov_opps: Array = Array(ch.get("gov_oppose_igs", []))
	if not bool(ch.get("has_sponsor", true)):
		sim.log_entry("提交法案", "向议会提交《%s》；但当前执政联盟与社会运动均无主导支持者，推动将十分艰难。" % lname)
	elif not gov_opps.is_empty():
		sim.log_entry("提交法案", "向议会提交《%s》（通过率 %.0f%%）；在朝集团【%s】持反对立场，恐在内阁内部拖延阻挠。" % [lname, float(ch.get("success", 0.0)), "、".join(gov_opps)])
	else:
		sim.log_entry("提交法案", "向议会提交《%s》进入一读审议（基础通过率 %.0f%%）。" % [lname, float(ch.get("success", 0.0))])
	return true


static func cancel_law(sim) -> bool:
	sim.last_error = ""
	if sim.reform == "":
		sim.last_error = "当前议会没有正在审议的法案。"
		return false
	var old_law: String = sim.reform
	var spec: Dictionary = Data.LAWS.get(old_law, {})
	var sponsor: String = str(spec.get("group", ""))
	if sponsor != "":
		shift_approval(sim, sponsor, -1)
	sim.reform = ""
	sim.reform_progress = 0.0
	sim.reform_amendment = ""
	sim.reform_stage = 0
	sim.reform_stalls = 0
	sim.reform_enactment_bonus = 0.0
	sim.upper_house_concession = 0.0
	sim._obs_law_id_cd[old_law] = sim.week + 52
	sim.log_entry("撤回法案", "内阁主动撤回《%s》议案，暂停议会审议。" % str(spec.get("name", old_law)))
	sim.recalculate(false, false)
	return true


static func tick_reform(sim) -> void:
	if sim.reform == "":
		return
	if not Data.LAWS.has(sim.reform):
		sim.reform = ""
		sim.reform_progress = 0.0
		sim.reform_amendment = ""
		sim.reform_stage = 0
		sim.reform_stalls = 0
		sim.reform_enactment_bonus = 0.0
		sim.upper_house_concession = 0.0
		return
	var leg: int = legitimacy(sim)
	if leg < 25:
		if int(sim.week) % 8 == 0:
			sim.reform_stalls = mini(3, int(sim.reform_stalls) + 1)
			var frozen_law: Dictionary = Data.LAWS.get(sim.reform, {})
			if int(sim.reform_stalls) >= 3:
				var failed_law: String = sim.reform
				sim.log_entry("议案流产", "《%s》因政府长期合法性不足而流产（冻结停滞 3/3），改革派激进情绪上升。" % str(frozen_law.get("name", failed_law)))
				sim.radicals += 22000.0
				sim._obs_law_id_cd[failed_law] = sim.week + 208
				sim._obs_law_group_cd[Data.law_group_id(failed_law)] = sim.week + 104
				sim._obs_next_reform_wk = sim.week + 78
				sim.reform = ""
				sim.reform_progress = 0.0
				sim.reform_amendment = ""
				sim.reform_stage = 0
				sim.reform_stalls = 0
				sim.reform_enactment_bonus = 0.0
				sim.upper_house_concession = 0.0
			else:
				sim.log_entry("审议停摆", "内阁合法性不足（%d%% < 25%%），《%s》议案停滞（%d/3）。" % [leg, str(frozen_law.get("name", sim.reform)), int(sim.reform_stalls)])
		return
	var spec: Dictionary = Data.LAWS[sim.reform]
	var ch: Dictionary = law_enactment_chances(sim, sim.reform)
	var uhs: float = upper_house_support(sim, sim.reform)
	var concession: float = clampf(float(sim.upper_house_concession), 0.0, 0.5)
	var defection: float = 0.0
	if uhs < -0.15:
		var d_roll: int = (sim.week * 29 + int(sim.reform.length()) * 3) % 100
		if float(d_roll) < 12.0:
			defection = 0.10
			sim.log_entry("上议院倒戈", "数名反对派议员倒向政府，《%s》审议得以继续。" % str(spec.name))
	var leg_mult: float = 0.45 + clampf(float(leg - 25) / 75.0, 0.0, 1.0) * 0.70
	var bur_ratio: float = (float(sim.bureaucracy) - float(sim.bureaucracy_upkeep)) / maxf(20.0, float(sim.bureaucracy_upkeep))
	var bur_mult: float = clampf(1.0 + bur_ratio * 0.20, 0.70, 1.15)
	var gov_opp_drag: float = clampf(1.0 - float(ch.gov_oppose_weight) * 0.009, 0.55, 1.0)
	var bloc_spd: float = 1.12 if str(sim.power_bloc.get("identity", "")) == "ideological_union" else 1.0
	var tech_spd: float = 1.08 if "pan_nationalism" in sim.completed_tech else 1.0
	var uh_spd: float = clampf(1.0 + uhs * 0.20 + concession * 0.15 + defection, 0.75, 1.25)
	var law_spd: float = clampf(leg_mult * bur_mult * gov_opp_drag * bloc_spd * tech_spd * uh_spd, 0.28, 1.35)
	sim.reform_progress += law_spd
	var stage_len: float = float(ch.stage_weeks)
	if sim.reform_progress < stage_len:
		return

	# 上议院在末轮审议可行使否决权；修正案让步能显著降低封杀风险。
	if uhs < -0.40 and sim.reform_stage >= 2:
		var veto_roll: int = (sim.week * 13 + int(sim.reform.length()) * 7) % 100
		if float(veto_roll) < maxf(4.0, 22.0 - concession * 45.0):
			var vetoed_law: String = sim.reform
			sim.log_entry("上议院否决", "《%s》在上议院遭到封杀，改革派激进情绪上升。" % str(spec.name))
			sim.radicals += 18000.0
			sim._obs_law_id_cd[vetoed_law] = sim.week + 208
			sim._obs_law_group_cd[Data.law_group_id(vetoed_law)] = sim.week + 104
			sim._obs_next_reform_wk = sim.week + 78
			sim.reform = ""
			sim.reform_progress = 0.0
			sim.reform_amendment = ""
			sim.reform_stage = 0
			sim.reform_stalls = 0
			sim.reform_enactment_bonus = 0.0
			sim.upper_house_concession = 0.0
			return

	var p_success: float = float(ch.success)
	var p_advance: float = float(ch.advance)
	var p_debate: float = float(ch.debate)
	var roll: int = absi((sim.week * 37 + sim.reform_stage * 53 + sim.reform_stalls * 29 + absi(sim.reform.hash()) % 97) % 100)
	if float(roll) < p_success:
		sim.reform_stage += 1
		sim.reform_progress = 0.0
		if sim.reform_stage >= 3:
			var finished_law: String = sim.reform
			var f_tier: int = int(spec.get("tier", 1))
			sim.enact_law_immediate(finished_law)
			sync_institutions_to_laws(sim, false)
			sim._obs_law_group_cd[Data.law_group_id(finished_law)] = sim.week + 312
			sim._obs_law_id_cd[finished_law] = sim.week + 520
			sim._obs_next_reform_wk = sim.week + 104
			for g in Data.GROUPS:
				var gn: String = str(g.name)
				var g_st: float = law_stance(finished_law, gn, sim)
				if g_st >= 0.70:
					shift_approval(sim, gn, 3)
				elif g_st >= 0.40:
					shift_approval(sim, gn, 2)
				elif g_st <= -0.50:
					var big_opp: bool = int(sim.effective_group_clout(gn)) >= 15
					shift_approval(sim, gn, -4 if (f_tier >= 2 and big_opp) else -3)
			if finished_law == "abolition":
				sim.radicals += 80000.0
			else:
				sim.loyalists += 15000.0
			sim.log_entry("法律颁布", str(spec.name) + "正式生效（并替代同法律类别旧制）。")
			sim.reform = ""
			sim.reform_progress = 0.0
			sim.reform_amendment = ""
			sim.reform_stage = 0
			sim.reform_stalls = 0
			sim.reform_enactment_bonus = 0.0
			sim.upper_house_concession = 0.0
		else:
			sim.log_entry("阶段表决通过", "《%s》顺利通过第 %d/3 阶段表决，迈向下一轮审议。" % [str(spec.name), sim.reform_stage])
	elif float(roll) < p_success + p_advance:
		sim.reform_enactment_bonus = clampf(float(sim.reform_enactment_bonus) + 10.0, -20.0, 35.0)
		sim.reform_progress = stage_len * 0.20
		sim.log_entry("议会进展", "支持派凝聚共识，《%s》下轮通过率 +10%%。" % str(spec.name))
		if sim.week >= 4 and sim.active_event.is_empty() and sim.week >= int(sim.event_cooldowns.get("_law_ev_global", 0)):
			if sim.trigger_category_event("law_advance", {"law_id": sim.reform}):
				sim.event_cooldowns["_law_ev_global"] = sim.week + 24
	elif float(roll) < p_success + p_advance + p_debate:
		sim.reform_progress = stage_len * 0.15
		sim.reform_enactment_bonus = clampf(float(sim.reform_enactment_bonus) + (3.0 if leg >= 60 else -2.0), -20.0, 35.0)
		sim.log_entry("议会辩论", "围绕《%s》展开激烈辩论，议案正寻求折衷推进。" % str(spec.name))
		if sim.week >= 4 and sim.active_event.is_empty() and sim.week >= int(sim.event_cooldowns.get("_law_ev_global", 0)):
			if sim.trigger_category_event("law_debate", {"law_id": sim.reform}):
				sim.event_cooldowns["_law_ev_global"] = sim.week + 24
	else:
		sim.reform_stalls += 1
		sim.reform_progress = 0.0
		sim.reform_enactment_bonus = clampf(float(sim.reform_enactment_bonus) - 6.0, -20.0, 35.0)
		var gov_opps: Array = Array(ch.get("gov_oppose_igs", []))
		var out_opps: Array = Array(ch.get("out_oppose_igs", []))
		var top_blocker: String = ""
		var blocker_role: String = ""
		var top_bw: int = -1
		if not gov_opps.is_empty():
			blocker_role = "在朝内阁掣肘"
			for ig_n_v in gov_opps:
				var c_w: int = int(sim.effective_group_clout(str(ig_n_v)))
				if c_w > top_bw:
					top_bw = c_w
					top_blocker = str(ig_n_v)
		elif not out_opps.is_empty():
			blocker_role = "在野议会阻挠"
			for ig_n_v in out_opps:
				var c_w: int = int(sim.effective_group_clout(str(ig_n_v)))
				if c_w > top_bw:
					top_bw = c_w
					top_blocker = str(ig_n_v)
		sim.radicals += 8000.0
		if sim.reform_stalls >= 3:
			var stalled_law: String = sim.reform
			var sponsor_ig: String = str(spec.get("group", ""))
			if sponsor_ig != "":
				shift_approval(sim, sponsor_ig, -1)
			for g in Data.GROUPS:
				var gn: String = str(g.name)
				if law_stance(stalled_law, gn, sim) <= -0.50:
					shift_approval(sim, gn, 1)
			var reason_txt: String = "（%s：【%s】阻挠）" % [blocker_role, top_blocker] if top_blocker != "" else ""
			sim.log_entry("议案流产", "《%s》因连续三次受阻（3/3）而被搁置%s，改革派激进情绪上升。" % [str(spec.name), reason_txt])
			sim.radicals += 22000.0
			sim._obs_law_id_cd[stalled_law] = sim.week + 208
			sim._obs_law_group_cd[Data.law_group_id(stalled_law)] = sim.week + 104
			sim._obs_next_reform_wk = sim.week + 78
			sim.reform = ""
			sim.reform_progress = 0.0
			sim.reform_amendment = ""
			sim.reform_stage = 0
			sim.reform_stalls = 0
			sim.reform_enactment_bonus = 0.0
			sim.upper_house_concession = 0.0
		else:
			var stall_src: String = "【%s】%s" % [top_blocker, blocker_role] if top_blocker != "" else "议会程序"
			sim.log_entry("立法受阻", "《%s》遭到%s拖延（受阻 %d/3，通过率 -6%%）。" % [str(spec.name), stall_src, sim.reform_stalls])
			if sim.week >= 4 and sim.active_event.is_empty() and sim.week >= int(sim.event_cooldowns.get("_law_ev_global", 0)):
				if sim.trigger_category_event("law_stall", {"law_id": sim.reform}):
					sim.event_cooldowns["_law_ev_global"] = sim.week + 24


static func negotiate_law(sim, amendment: String) -> bool:
	sim.last_error = ""
	if sim.reform == "" or sim.reform_amendment != "":
		sim.last_error = "每项法律只能协商一次修正案。"
		return false
	if amendment not in ["gradual", "funded", "compromise"]:
		return false
	if amendment == "funded" and float(sim.treasury) < 5000.0:
		sim.last_error = "专项拨款修正案需要 £5,000 国库资金。"
		return false
	sim.reform_amendment = amendment
	match amendment:
		"compromise":
			sim.upper_house_concession = 0.30
		"gradual":
			sim.upper_house_concession = 0.18
		"funded":
			sim.upper_house_concession = 0.24
			sim.treasury -= 5000.0
	sim.log_entry("上议院协商", "以《%s》修正案换取上议院部分席位支持。" % str(Data.LAWS.get(sim.reform, {}).get("name", sim.reform)))
	return true


static func available_agitators(sim) -> Array:
	var active: Array = sim.agitators.get("active", [])
	var exiled: Array = sim.agitators.get("exiled", [])
	var cur_year: int = 1836 + int(sim.week / 52)
	var out: Array = []
	for ag in Data.AGITATORS:
		if ag.id in active or ag.id in exiled:
			continue
		if (sim.player in ag.countries) or cur_year >= int(ag.year):
			out.append(ag)
	return out


static func invite_agitator(sim, ag_id: String) -> bool:
	sim.last_error = ""
	var found := _find_agitator(ag_id)
	if found.is_empty():
		sim.last_error = "未找到该历史煽动者。"
		return false
	var active: Array = sim.agitators.get("active", [])
	if ag_id in active:
		sim.last_error = "该人物已在国内活动。"
		return false
	if active.size() >= 3:
		sim.last_error = "国内最多同时活跃3位知名煽动者。"
		return false
	var auth_cost: float = 10.0 if "censorship" in sim.passed_laws else 15.0
	if sim.authority < auth_cost:
		sim.last_error = "延揽煽动者需要%.0f权威。" % auth_cost
		return false
	sim.authority -= auth_cost
	var exiled: Array = sim.agitators.get("exiled", [])
	exiled.erase(ag_id)
	active.append(ag_id)
	sim.agitators["active"] = active
	sim.agitators["exiled"] = exiled
	shift_approval(sim, str(found.ig), 1)
	sim._cached_clout_key = ""
	sim.log_entry("煽动者入境", "%s（%s）响应号召展开游说，推动《%s》变革。" % [found.name, found.ideology, Data.LAWS.get(found.law, {}).get("name", found.law)])
	return true


static func exile_agitator(sim, ag_id: String) -> bool:
	sim.last_error = ""
	var active: Array = sim.agitators.get("active", [])
	if not (ag_id in active):
		sim.last_error = "该煽动者不在国内活跃名单中。"
		return false
	var found := _find_agitator(ag_id)
	active.erase(ag_id)
	var exiled: Array = sim.agitators.get("exiled", [])
	if not (ag_id in exiled):
		exiled.append(ag_id)
	var leaders: Dictionary = sim.agitators.get("leaders", {})
	leaders.erase(ag_id)
	sim.agitators["active"] = active
	sim.agitators["exiled"] = exiled
	sim.agitators["leaders"] = leaders
	sim.prestige_bonus += 2.0
	sim.prestige += 2
	sim.radicals += 8000.0
	if not found.is_empty():
		shift_approval(sim, str(found.ig), -2)
		sim.log_entry("驱逐煽动者", "已将%s驱逐出境（威望+2，激进派略有上升）。" % found.name)
	sim._cached_clout_key = ""
	return true


static func grant_agitator_leadership(sim, ag_id: String) -> bool:
	sim.last_error = ""
	var active: Array = sim.agitators.get("active", [])
	if not (ag_id in active):
		sim.last_error = "需先将该煽动者延揽入国内。"
		return false
	var leaders: Dictionary = sim.agitators.get("leaders", {})
	if leaders.has(ag_id):
		return true
	if sim.authority < 15.0:
		sim.last_error = "授予利益集团领袖地位需要15权威。"
		return false
	var found := _find_agitator(ag_id)
	sim.authority -= 15.0
	leaders[ag_id] = true
	sim.agitators["leaders"] = leaders
	if not found.is_empty():
		var ig_n: String = str(found.ig)
		shift_approval(sim, ig_n, 3)
		var ag_law: String = str(found.get("law", ""))
		var matched_id: String = ""
		for lid_k in Data.LEADER_IDEOLOGIES:
			if ag_law in Data.LEADER_IDEOLOGIES[lid_k].get("supports", []):
				matched_id = str(lid_k)
				break
		sim.ig_leaders[ig_n] = {
			"name": str(found.name),
			"age": 38,
			"trait": str(found.get("trait", "改革先锋")),
			"ideology_id": matched_id if matched_id != "" else "reformer",
			"ideology": str(found.get("ideology", "改革派")),
			"pop_bonus": 0.08,
		}
		refresh_parties(sim)
		sim.log_entry("任命集团领袖", "%s获任命为%s领袖，大幅增强其主张立法支持率。" % [found.name, ig_n])
	sim._cached_clout_key = ""
	return true


static func bolster_or_suppress_ig(sim, group_name: String, mode: int) -> bool:
	sim.last_error = ""
	if not sim.group_approval.has(group_name) or mode not in [-1, 0, 1]:
		sim.last_error = "无效的利益集团或姿态。"
		return false
	var cur: int = int(sim.ig_stance.get(group_name, 0))
	if cur == mode:
		return true
	if mode != 0:
		if sim.authority < 10.0:
			sim.last_error = "扶持或打压利益集团需要10权威。"
			return false
		sim.authority -= 10.0
	sim.ig_stance[group_name] = mode
	if mode == 1:
		shift_approval(sim, group_name, 1)
		sim.log_entry("扶持利益集团", "政府倾力扶持『%s』，其政治势权重提升。" % group_name)
	elif mode == -1:
		shift_approval(sim, group_name, -2)
		sim.log_entry("打压利益集团", "政府着手削弱『%s』的公共影响与动员。" % group_name)
	else:
		sim.log_entry("停止政党干预", "已恢复对『%s』的中立态度。" % group_name)
	sim._cached_clout_key = ""
	return true


static func recompute_group_clouts(sim) -> void:
	var ind_lvl: float = float(sim.industry_levels())
	var agri_lvl: float = float(
		sim.building_count("farm") + sim.building_count("cotton") + sim.building_count("sugar_plantation")
		+ sim.building_count("coffee_plantation") + sim.building_count("tea_plantation")
		+ sim.building_count("silk_plantation") + sim.building_count("ranch")
	)
	var uni_lvl: float = float(sim.building_count("university"))
	var bar_lvl: float = float(sim.building_count("barracks") + sim.building_count("naval_base"))
	var bias_map: Dictionary = Data.COUNTRY_SCENARIOS.get(sim.player, {}).get("group_bias", {})
	var ag_bonus: Dictionary = {}
	var leaders: Dictionary = sim.agitators.get("leaders", {})
	for ag_id in sim.agitators.get("active", []):
		var ag := _find_agitator(str(ag_id))
		if not ag.is_empty():
			var add_v: float = float(ag.pop) * (0.28 if leaders.has(ag_id) else 0.14)
			ag_bonus[ag.ig] = float(ag_bonus.get(ag.ig, 0.0)) + add_v
	var pop_pow_sum := 0.0
	for pk in sim.ig_pop_power:
		pop_pow_sum += maxf(0.0, float(sim.ig_pop_power[pk]))
	var raw: Dictionary = {}
	var total: float = 0.0
	for g in Data.GROUPS:
		var gname: String = g.name
		var base: float = float(g.clout) * float(bias_map.get(gname, 1.0))
		match gname:
			"工业家":
				base += ind_lvl * 0.45 + (5.0 if "free_trade" in sim.passed_laws else 0.0) + (5.0 if "investment" in sim.passed_laws else 0.0)
			"地主":
				base += agri_lvl * 0.32 + (4.5 if "serfdom" in sim.passed_laws else 0.0) + (3.0 if "hereditary_bureaucrats" in sim.passed_laws else 0.0) + (2.5 if "monarchy" in sim.passed_laws else 0.0) - (4.0 if "abolition" in sim.passed_laws else 0.0) - (4.5 if "suffrage" in sim.passed_laws else 0.0) - (3.0 if "elected_bureaucrats" in sim.passed_laws else 0.0) - (2.0 if "homestead_act" in sim.passed_laws else 0.0)
			"知识分子":
				base += sim.literacy * 0.14 + uni_lvl * 2.4 + (4.0 if "schools" in sim.passed_laws else 0.0)
			"乡村民众":
				base += agri_lvl * 0.25 + float(sim.building_count("logging")) * 0.25 + (3.5 if "agrarianism" in sim.passed_laws else 0.0) + (3.0 if "homestead_act" in sim.passed_laws else 0.0)
			"武装力量":
				base += float(sim.army + sim.navy) * 0.11 + bar_lvl * 1.5
			"工会":
				base += ind_lvl * 0.35 + (4.5 if "labor" in sim.passed_laws else 0.0) + (3.5 if "suffrage" in sim.passed_laws else 0.0) + (3.0 if "rights_of_women" in sim.passed_laws else 0.0)
			"小市民":
				base += sim.bureaucracy * 0.16 + (3.5 if "civil_service" in sim.passed_laws else 0.0) + (4.5 if "elected_bureaucrats" in sim.passed_laws else 0.0)
			"虔信者":
				base += (-2.5 if "schools" in sim.passed_laws else (1.8 if "church_schools" in sim.passed_laws else 1.5)) + (3.5 if "state_religion" in sim.passed_laws else 0.0) + (4.0 if "theocracy" in sim.passed_laws else 0.0) - (3.0 if "church" in sim.passed_laws else 0.0)
		if pop_pow_sum > 0.001:
			var pop_share_pts: float = maxf(0.0, float(sim.ig_pop_power.get(gname, 0.0))) / pop_pow_sum * 100.0
			base = base * 0.45 + pop_share_pts * 0.55
		base += float(ag_bonus.get(gname, 0.0))
		var st_mode: int = int(sim.ig_stance.get(gname, 0))
		if st_mode == 1:
			base = base * 1.25 + 4.0
		elif st_mode == -1:
			base = base * 0.72
		base = maxf(2.0, base)
		raw[gname] = base
		total += base
	sim._cached_clouts = {}
	var pct_sum := 0
	var largest_name := "地主"
	var largest_val := -1
	for g in Data.GROUPS:
		var gname: String = g.name
		var pct: int = maxi(1, int(round(float(raw[gname]) / maxf(total, 1.0) * 100.0)))
		sim._cached_clouts[gname] = pct
		pct_sum += pct
		if pct > largest_val:
			largest_val = pct
			largest_name = gname
	if pct_sum != 100 and sim._cached_clouts.has(largest_name):
		sim._cached_clouts[largest_name] = maxi(1, int(sim._cached_clouts[largest_name]) + (100 - pct_sum))


# 风味事件已全部移除；统一走 CommonEvents 的普遍事件。
static func choose_event(sim, option: int) -> bool:
	return sim.choose_event(option)


static func _find_agitator(ag_id: String) -> Dictionary:
	for ag in Data.AGITATORS:
		if ag.id == ag_id:
			return ag
	return {}


static func toggle_decree(sim, region_id: String, decree_id: String) -> bool:
	sim.last_error = ""
	if not sim.buildings.has(region_id):
		sim.last_error = "只能在直接管辖的本土/殖民州颁布地方政令。"
		return false
	if not Data.DECREES.has(decree_id):
		sim.last_error = "无效的地方政令类型。"
		return false
	var spec: Dictionary = Data.DECREES[decree_id]
	var cost: float = float(spec.get("auth", 15.0))
	var active: Array = sim.region_decrees.get(region_id, [])
	var rname: String = str(sim.regions_meta.get(region_id, {}).get("name", region_id))
	if decree_id in active:
		active.erase(decree_id)
		if active.is_empty():
			sim.region_decrees.erase(region_id)
		else:
			sim.region_decrees[region_id] = active
		sim.authority = minf(100.0, sim.authority + cost)
		sim.log_entry("撤销政令", "已解除%s的《%s》（返还%d权威）。" % [rname, str(spec.name), int(cost)])
		sim.recalculate()
		return true
	if sim.authority < cost:
		sim.last_error = "颁布《%s》需要 %d 权威值。" % [str(spec.name), int(cost)]
		return false
	sim.authority -= cost
	var next_arr: Array = active.duplicate()
	next_arr.append(decree_id)
	sim.region_decrees[region_id] = next_arr
	sim.log_entry("颁布地方政令", "在%s实施《%s》：%s" % [rname, str(spec.name), str(spec.desc)])
	sim.recalculate()
	return true


# ── 行政机构建造：立法允许 → 首都动工 → 落成后方可调档 ──────────

static func build_institution(sim, inst_id: String) -> bool:
	sim.last_error = ""
	if not Data.INSTITUTIONS.has(inst_id):
		sim.last_error = "无效的行政机构。"
		return false
	var spec: Dictionary = Data.INSTITUTIONS[inst_id]
	var inst_name: String = str(spec.get("name", inst_id))
	if bool(sim.institution_built.get(inst_id, false)):
		sim.last_error = "%s已经设立。" % inst_name
		return false
	for q in sim.institution_build_queue:
		if str(q.get("inst_id", "")) == inst_id:
			sim.last_error = "%s正在首都施工中（尚需 %d 周）。" % [inst_name, int(q.get("weeks_left", 0))]
			return false
	# 法律闸门：现行法案必须允许该机构存在（max_by_law > 0）。
	var max_lvl: int = institution_max_level(sim, inst_id)
	if max_lvl <= 0:
		var act_law: String = sim.active_law_in_group(str(spec.get("law_group", "")))
		var law_name: String = str(Data.LAWS.get(act_law, {}).get("name", "现行法律"))
		sim.last_error = "现行《%s》不允许设立%s：需先通过允许该类机构存在的法案。" % [law_name, inst_name]
		return false
	var cost: float = float(spec.get("build_cost", 20000.0))
	if sim.treasury < cost:
		sim.last_error = "在首都设立%s需 £%.0f，国库现款不足。" % [inst_name, cost]
		return false
	var weeks: int = maxi(1, int(spec.get("build_weeks", 8)))
	sim.treasury -= cost
	sim.institution_build_queue.append({"inst_id": inst_id, "weeks_left": weeks})
	sim.log_entry("机构动工", "%s已在首都动工兴建，耗资 £%.0f，预计 %d 周落成。" % [inst_name, cost, weeks])
	sim.recalculate(false, false)
	return true


static func tick_institution_builds(sim) -> void:
	if sim.institution_build_queue.is_empty():
		return
	var done: Array = []
	for i in range(sim.institution_build_queue.size()):
		var q: Dictionary = sim.institution_build_queue[i]
		q["weeks_left"] = int(q.get("weeks_left", 1)) - 1
		if int(q["weeks_left"]) <= 0:
			done.append(i)
	if done.is_empty():
		return
	for k in range(done.size() - 1, -1, -1):
		var idx: int = int(done[k])
		var inst_id: String = str(sim.institution_build_queue[idx].get("inst_id", ""))
		sim.institution_build_queue.remove_at(idx)
		if inst_id == "":
			continue
		var max_l: int = institution_max_level(sim, inst_id)
		var inst_name: String = str(Data.INSTITUTIONS.get(inst_id, {}).get("name", inst_id))
		if max_l <= 0:
			sim.institution_built.erase(inst_id)
			sim.institution_levels[inst_id] = 0
			sim.log_entry("机构停建", "现行法典已禁止设立%s，首都工程自动撤销。" % inst_name)
			continue
		sim.institution_built[inst_id] = true
		sim.institution_levels[inst_id] = clampi(maxi(1, int(sim.institution_levels.get(inst_id, 0))), 1, max_l)
		sim.log_entry("机构落成", "%s已在首都落成，初始编制定为 1 档。" % inst_name)
	sim.recalculate(false, false)


# ── 人物生命周期、继承人与领袖意识形态（Package B）──────────────────────────────

const _LEADER_NAME_POOLS := {
	"anglo": ["亚瑟·威尔逊", "爱德华·格雷", "查尔斯·福克斯", "托马斯·罗素", "罗伯特·皮尔", "亨利·帕默斯顿", "丹尼尔·韦伯斯特", "詹姆斯·波尔克"],
	"french": ["奥古斯特·蒂埃里", "莱昂·甘必大", "朱尔·费里", "阿道夫·梯也尔", "让·饶勒斯", "弗朗索瓦·基佐"],
	"german": ["奥托·冯·俾斯麦", "海因里希·布吕宁", "路德维希·温德霍斯特", "斐迪南·冯·施泰因", "奥古斯特·倍倍尔", "欧根·里希特"],
	"russian": ["谢尔盖·维特", "彼得·斯托雷平", "亚历山大·戈尔恰科夫", "米哈伊尔·斯佩兰斯基", "德米特里·米柳京"],
	"east_asian": ["李鸿章", "张之洞", "伊藤博文", "大隈重信", "严复", "西园寺公望", "梁启超"],
	"islamic": ["米德哈特帕夏", "易卜拉欣·希纳西", "阿里帕夏", "艾哈迈德·杰夫代特", "法特赫·阿里"],
	"general": ["卡洛斯·阿尔韦托", "路易斯·阿尔维斯", "奥古斯特·韦伯", "亨利·勒布朗", "弗朗茨·霍夫曼", "尼古拉·伊万诺夫"],
}


static func _culture_pool_for_country(cid: String) -> Array:
	if cid in ["USA", "GBR", "ONT", "QUE", "NSW", "SAF", "LIB"]:
		return _LEADER_NAME_POOLS["anglo"]
	if cid in ["FRA", "BEL", "SWI", "HAI"]:
		return _LEADER_NAME_POOLS["french"]
	if cid in ["PRU", "AUS", "BAV", "SAX", "HAN", "WUR", "BAD", "HES"]:
		return _LEADER_NAME_POOLS["german"]
	if cid in ["RUS", "FIN", "UBD"]:
		return _LEADER_NAME_POOLS["russian"]
	if cid in ["CHI", "JAP", "KOR", "DAI"]:
		return _LEADER_NAME_POOLS["east_asian"]
	if cid in ["TUR", "EGY", "PER", "TUN", "MOR", "HDJ"]:
		return _LEADER_NAME_POOLS["islamic"]
	return _LEADER_NAME_POOLS["general"]


static func _generate_person_name(sim, role_salt: String, seed_val: int) -> String:
	var pool: Array = _culture_pool_for_country(str(sim.player))
	var idx: int = absi(seed_val + role_salt.hash()) % pool.size()
	return str(pool[idx])


static func _pick_eligible_ideology(sim, gname: String, seed_val: int, avoid_id: String = "") -> String:
	var cur_year: int = 1836 + int(sim.week / 52)
	var keys: Array = Data.LEADER_IDEOLOGIES.keys()
	keys.sort()
	var cands: Array[String] = []
	for k_v in keys:
		var kid: String = str(k_v)
		var sp: Dictionary = Data.LEADER_IDEOLOGIES[kid]
		if cur_year < int(sp.get("min_year", 1836)):
			continue
		var req_t: String = str(sp.get("tech", ""))
		if req_t != "" and not (req_t in sim.completed_tech):
			continue
		if gname in sp.get("igs", []):
			cands.append(kid)
	if cands.is_empty():
		for k_v in keys:
			var kid2: String = str(k_v)
			var sp2: Dictionary = Data.LEADER_IDEOLOGIES[kid2]
			if cur_year >= int(sp2.get("min_year", 1836)) and (str(sp2.get("tech", "")) == "" or str(sp2.get("tech", "")) in sim.completed_tech):
				cands.append(kid2)
	if cands.is_empty():
		return "reformer"
	if cands.size() > 1 and avoid_id in cands:
		cands.erase(avoid_id)
	return str(cands[absi(seed_val) % cands.size()])


static func _generate_ig_leader_dict(sim, gname: String, seed_val: int, avoid_id: String = "") -> Dictionary:
	var id_id: String = _pick_eligible_ideology(sim, gname, seed_val, avoid_id)
	var id_spec: Dictionary = Data.LEADER_IDEOLOGIES.get(id_id, {})
	var age_v: int = 34 + (absi(seed_val * 7 + gname.hash()) % 22)
	return {
		"name": _generate_person_name(sim, gname, seed_val),
		"age": age_v,
		"trait": "议会能臣" if (absi(seed_val) % 2 == 0) else "群众演说家",
		"ideology_id": id_id,
		"ideology": str(id_spec.get("name", "温和改革派")),
		"pop_bonus": 0.04,
	}


static func sync_heir_state(sim, force_new: bool = false) -> void:
	var gov_law: String = sim.active_law_in_group("governance")
	if gov_law in ["monarchy", "theocracy"]:
		if sim.heir.is_empty() or force_new:
			var r_ig: String = str(sim.ruler.get("ig", "地主" if gov_law == "monarchy" else "虔信者"))
			var seed_h: int = int(sim.week) * 19 + str(sim.player).hash() + str(sim.ruler.get("name", "")).hash()
			var h_id_id: String = _pick_eligible_ideology(sim, r_ig, seed_h)
			var h_id_sp: Dictionary = Data.LEADER_IDEOLOGIES.get(h_id_id, {})
			sim.heir = {
				"id": "heir_%s_%d" % [str(sim.player).to_lower(), int(sim.week)],
				"name": _generate_person_name(sim, "heir", seed_h),
				"title": "王储" if gov_law == "monarchy" else "圣座继承人",
				"age": 16 + (absi(seed_h) % 14),
				"ig": r_ig,
				"ideology_id": h_id_id,
				"ideology": str(h_id_sp.get("name", "正统保守派")),
				"trait": "正统继承人",
				"auth_mod": 4.0 + float(absi(seed_h) % 6),
				"leg_mod": 4 + (absi(seed_h) % 4),
			}
	else:
		sim.heir = {}


static func tick_characters(sim) -> void:
	sync_heir_state(sim, false)
	if sim.week <= 0 or sim.week % 52 != 0:
		return
	var cur_gov: String = sim.active_law_in_group("governance")
	# 1. Age ruler & heir
	if not sim.ruler.is_empty():
		var r_age: int = int(sim.ruler.get("age", 42)) + 1
		sim.ruler["age"] = r_age
		if not sim.heir.is_empty():
			sim.heir["age"] = int(sim.heir.get("age", 18)) + 1
		if r_age >= 60:
			var r_chance: int = mini(80, (r_age - 58) * 4)
			var r_roll: int = absi((sim.week * 31 + str(sim.ruler.get("id", "ruler")).hash() * 17 + str(sim.player).hash()) % 100)
			if r_roll < r_chance:
				if cur_gov in ["monarchy", "theocracy"] and not sim.heir.is_empty():
					var old_name: String = str(sim.ruler.get("name", "先君"))
					var r_title: String = str(sim.ruler.get("title", "君主"))
					var new_ruler: Dictionary = sim.heir.duplicate(true)
					new_ruler["title"] = r_title
					new_ruler["pop_growth"] = 0.0
					sim.ruler = new_ruler
					sync_heir_state(sim, true)
					sim.log_entry("王位继承", "%s崩逝，继承人 %s（%d岁 · %s）登基继位。" % [old_name, str(sim.ruler.name), int(sim.ruler.age), str(sim.ruler.ideology)])
				else:
					var lead_ig: String = str(sim.government_igs[0]) if not sim.government_igs.is_empty() else "小市民"
					var ld_meta: Dictionary = sim.ig_leaders.get(lead_ig, {})
					var r_title2: String = "最高苏维埃主席" if cur_gov == "council_republic" else ("总理" if cur_gov == "governance" else "总统")
					sim.ruler = {
						"id": "ruler_%s_%d" % [str(sim.player).to_lower(), sim.week],
						"name": str(ld_meta.get("name", _generate_person_name(sim, lead_ig, sim.week))),
						"title": r_title2,
						"ig": lead_ig,
						"trait": str(ld_meta.get("trait", "务实执政")),
						"ideology_id": str(ld_meta.get("ideology_id", "reformer")),
						"ideology": str(ld_meta.get("ideology", "温和宪政")),
						"age": clampi(int(ld_meta.get("age", 46)), 32, 62),
						"auth_mod": 4.0,
						"leg_mod": 5,
						"pop_growth": 0.0,
					}
					sim.log_entry("元首更迭", "%s 接任%s，重塑内阁执政气象。" % [str(sim.ruler.name), r_title2])

	# 2. Age IG leaders
	for g in Data.GROUPS:
		var gname: String = str(g.name)
		if not sim.ig_leaders.has(gname):
			continue
		var ld: Dictionary = sim.ig_leaders[gname]
		var l_age: int = int(ld.get("age", 40)) + 1
		ld["age"] = l_age
		if l_age >= 60:
			var l_chance: int = mini(80, (l_age - 58) * 4)
			var l_roll: int = absi((sim.week * 31 + gname.hash() * 17 + str(sim.player).hash()) % 100)
			if l_roll < l_chance:
				var next_ld: Dictionary = _generate_ig_leader_dict(sim, gname, sim.week + l_roll, str(ld.get("ideology_id", "")))
				sim.ig_leaders[gname] = next_ld
				sim.log_entry("集团领袖更替", "『%s』原领袖退休，%s（%d岁 · %s）当选新任领袖。" % [gname, str(next_ld.name), int(next_ld.age), str(next_ld.ideology)])
				refresh_parties(sim)

	# 3. Age commanders & promote successors cleanly in place
	for cmd_id in sim.commanders.keys():
		var cmd: Dictionary = sim.commanders[cmd_id]
		var c_age: int = int(cmd.get("age", 38)) + 1
		cmd["age"] = c_age
		if c_age >= 62:
			var c_chance: int = mini(80, (c_age - 60) * 4)
			var c_roll: int = absi((sim.week * 31 + str(cmd_id).hash() * 17 + str(sim.player).hash()) % 100)
			if c_roll < c_chance:
				var old_cname: String = str(cmd.get("name", cmd_id))
				var new_cname: String = _generate_person_name(sim, str(cmd_id), sim.week + c_roll)
				cmd["name"] = new_cname
				cmd["age"] = 34 + (c_roll % 15)
				cmd["trait"] = "新锐参谋" if str(cmd.get("role", "general")) == "general" else "新锐舰队提督"
				cmd["offense"] = clampf(0.12 + float(c_roll % 10) * 0.01, 0.10, 0.22)
				cmd["defense"] = clampf(0.12 + float((c_roll * 3) % 10) * 0.01, 0.10, 0.22)
				sim.log_entry("将领退役", "%s 荣退，新锐军官 %s（%d岁）接掌指挥权。" % [old_cname, new_cname, int(cmd.age)])


static func replace_ig_leader(sim, gname: String) -> bool:
	sim.last_error = ""
	if not sim.group_approval.has(gname):
		sim.last_error = "无效的利益集团。"
		return false
	if sim.authority < 15.0:
		sim.last_error = "推动集团改选领袖需要 15 权威。"
		return false
	sim.authority -= 15.0
	var old_ld: Dictionary = sim.ig_leaders.get(gname, {})
	var seed_v: int = int(sim.week) * 23 + gname.hash() + int(old_ld.get("age", 40)) + str(old_ld.get("name", "")).hash()
	var next_ld: Dictionary = _generate_ig_leader_dict(sim, gname, seed_v, str(old_ld.get("ideology_id", "")))
	sim.ig_leaders[gname] = next_ld
	sim.log_entry("改选集团领袖", "『%s』推举 %s（%s）担任新领袖，该集团立法立场随之调整。" % [gname, str(next_ld.name), str(next_ld.ideology)])
	refresh_parties(sim)
	sim.recalculate(false, false)
	return true


# ── 政党聚落与定期大选（Package B）────────────────────────────────────────────

static func has_elections(sim) -> bool:
	return sim.active_law_in_group("distribution_of_power") in ["landed_voting", "wealth_voting", "suffrage"]


static func refresh_parties(sim) -> void:
	if not has_elections(sim):
		sim.parties = []
		return
	var pmap: Dictionary = {}
	var el: Dictionary = sim.get("election") if sim.get("election") is Dictionary else {}
	var mom_map: Dictionary = el.get("momentum", {})
	var vote_map: Dictionary = el.get("last_votes", {})
	var has_soc: bool = ("socialism" in sim.completed_tech) or ("labor_movement" in sim.completed_tech)
	var arch_keys: Array = Data.PARTY_ARCHETYPES.keys()
	arch_keys.sort()

	for g in Data.GROUPS:
		var gname: String = str(g.name)
		var cl: int = int(sim.effective_group_clout(gname))
		if cl < 4:
			continue
		var id_id: String = str(sim.ig_leaders.get(gname, {}).get("ideology_id", ""))
		var best_pid := "conservative"
		var best_score := -999
		for pk_v in arch_keys:
			var pid: String = str(pk_v)
			var arch: Dictionary = Data.PARTY_ARCHETYPES[pid]
			var sc: int = 0
			if gname in arch.get("core_igs", []):
				sc += 40
			if id_id != "" and id_id in arch.get("ideologies", []):
				sc += 35
			if pid == "social_democratic" and has_soc:
				sc += 10
			if sc > best_score:
				best_score = sc
				best_pid = pid
		if best_score <= 0:
			best_pid = "liberal" if gname in ["知识分子", "工业家"] else "conservative"
		if not pmap.has(best_pid):
			var arch_b: Dictionary = Data.PARTY_ARCHETYPES[best_pid]
			pmap[best_pid] = {
				"id": best_pid,
				"name": str(arch_b.get("name", best_pid)),
				"color": str(arch_b.get("color", "b8a472")),
				"icon": str(arch_b.get("icon", "congress")),
				"igs": [],
				"clout": 0,
				"votes": float(vote_map.get(best_pid, 0.0)),
				"momentum": float(mom_map.get(best_pid, 0.0)),
				"in_gov": false,
			}
		var p_entry: Dictionary = pmap[best_pid]
		var p_igs: Array = p_entry["igs"]
		p_igs.append(gname)
		p_entry["clout"] = int(p_entry["clout"]) + cl
		if gname in sim.government_igs:
			p_entry["in_gov"] = true

	var out: Array = []
	for pid_k in pmap.keys():
		out.append(pmap[pid_k])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: float = float(a.get("votes", 0.0))
		var vb: float = float(b.get("votes", 0.0))
		if absf(va - vb) > 0.01:
			return va > vb
		return int(a.get("clout", 0)) > int(b.get("clout", 0))
	)
	sim.parties = out


static func tick_elections(sim) -> void:
	refresh_parties(sim)
	var el: Dictionary = sim.get("election") if sim.get("election") is Dictionary else {}
	if not has_elections(sim):
		el["active"] = false
		el["weeks_left"] = 0
		el["mandate_weeks"] = 0
		sim.election = el
		return
	if int(el.get("next_week", 0)) <= 0:
		el["next_week"] = int(sim.week) + 208
	if int(el.get("mandate_weeks", 0)) > 0:
		el["mandate_weeks"] = maxi(0, int(el["mandate_weeks"]) - 1)
	if not bool(el.get("active", false)):
		if int(sim.week) >= int(el.get("next_week", 208)) and not sim.parties.is_empty():
			el["active"] = true
			el["weeks_left"] = 26
			var mom0: Dictionary = {}
			for p in sim.parties:
				mom0[str(p.get("id", ""))] = 0.0
			el["momentum"] = mom0
			sim.election = el
			refresh_parties(sim)
			sim.log_entry("大选揭幕", "议会任期届满，全国展开为期半年的大选竞选与民意动员。")
		else:
			sim.election = el
		return

	var rem: int = int(el.get("weeks_left", 0)) - 1
	el["weeks_left"] = maxi(0, rem)
	var mom: Dictionary = el.get("momentum", {})
	if rem > 0 and (rem % 4 == 0):
		var rad_ratio: float = clampf(sim.radicals / maxf(sim.population * 1_000_000.0, 1.0), 0.0, 0.35)
		for p in sim.parties:
			var pid: String = str(p.get("id", ""))
			var h: int = absi((int(sim.week) * 19 + pid.hash() * 13 + str(sim.player).hash()) % 21)
			var delta_m: float = float(h - 10)
			if bool(p.get("in_gov", false)):
				delta_m += clampf((sim.sol - 9.0) * 1.6, -6.0, 6.0) - rad_ratio * 24.0
			else:
				delta_m += rad_ratio * 18.0
			mom[pid] = clampf(float(mom.get(pid, 0.0)) + delta_m, -30.0, 40.0)
	el["momentum"] = mom
	if rem in [16, 8] and sim.active_event.is_empty() and not sim.parties.is_empty() and sim.week >= int(sim.event_cooldowns.get("_elec_ev_global", 0)):
		if sim.trigger_category_event("election", {}):
			sim.event_cooldowns["_elec_ev_global"] = sim.week + 10

	if rem <= 0:
		var weights: Dictionary = political_weights(sim)
		var raw_votes: Dictionary = {}
		var tot_v: float = 0.0
		for p in sim.parties:
			var pid: String = str(p.get("id", ""))
			var p_w: float = 0.0
			var app_sum: float = 0.0
			var p_igs: Array = p.get("igs", [])
			for ig in p_igs:
				p_w += float(weights.get(str(ig), 0.0))
				app_sum += float(sim.effective_ig_approval(str(ig))) if sim.has_method("effective_ig_approval") else float(sim.group_approval.get(str(ig), 0))
			var avg_app: float = app_sum / maxf(1.0, float(p_igs.size()))
			var m_val: float = float(mom.get(pid, 0.0))
			var score: float = maxf(0.01, p_w) * clampf(1.0 + m_val / 100.0, 0.65, 1.45) * clampf(1.0 + avg_app * 0.02, 0.80, 1.20)
			raw_votes[pid] = score
			tot_v += score
		var last_votes: Dictionary = {}
		var winner_id: String = ""
		var winner_pct: float = -1.0
		var winner_name: String = ""
		var winner_igs: Array = []
		for p in sim.parties:
			var pid: String = str(p.get("id", ""))
			var pct: float = (float(raw_votes.get(pid, 0.0)) / maxf(0.001, tot_v)) * 100.0
			last_votes[pid] = pct
			if pct > winner_pct:
				winner_pct = pct
				winner_id = pid
				winner_name = str(p.get("name", pid))
				winner_igs = Array(p.get("igs", []))
		el["active"] = false
		el["weeks_left"] = 0
		el["next_week"] = int(sim.week) + 208
		el["last_winner"] = winner_id
		el["last_votes"] = last_votes
		el["mandate_party"] = winner_id
		el["mandate_weeks"] = 208
		sim.election = el
		var cur_gov: String = sim.active_law_in_group("governance")
		if cur_gov in ["presidential_republic", "governance"] and not winner_igs.is_empty():
			var lead_ig: String = str(winner_igs[0])
			var ld_m: Dictionary = sim.ig_leaders.get(lead_ig, {})
			if str(sim.ruler.get("ig", "")) != lead_ig and not ld_m.is_empty():
				sim.ruler = {
					"id": "ruler_%s_el_%d" % [str(sim.player).to_lower(), int(sim.week)],
					"name": str(ld_m.get("name", "民选首脑")),
					"title": "总理" if cur_gov == "governance" else "总统",
					"ig": lead_ig,
					"trait": str(ld_m.get("trait", "民选任期")),
					"ideology_id": str(ld_m.get("ideology_id", "reformer")),
					"ideology": str(ld_m.get("ideology", "宪政胜选派")),
					"age": int(ld_m.get("age", 45)),
					"auth_mod": 4.0,
					"leg_mod": 6,
					"pop_growth": 0.0,
				}
		refresh_parties(sim)
		sim.log_entry("大选落幕", "『%s』以 %.1f%% 得票率赢得全国大选（民意授权有效 4 年）。" % [winner_name, winner_pct])
	else:
		sim.election = el
		refresh_parties(sim)


static func toggle_party_in_government(sim, party_id: String) -> bool:
	sim.last_error = ""
	refresh_parties(sim)
	var target_party: Dictionary = {}
	for p in sim.parties:
		if str(p.get("id", "")) == party_id:
			target_party = p
			break
	if target_party.is_empty():
		sim.last_error = "未找到该政党。"
		return false
	var p_igs: Array = target_party.get("igs", [])
	var currently_in: bool = bool(target_party.get("in_gov", false))
	if currently_in:
		var remain: Array = []
		for g_in in sim.government_igs:
			if not (g_in in p_igs):
				remain.append(g_in)
		if remain.is_empty():
			sim.last_error = "执政内阁至少需要保留 1 个利益集团。"
			return false
		sim.government_igs = remain
		for g_rm in p_igs:
			shift_approval(sim, str(g_rm), -1)
		sim.log_entry("整党退出内阁", "『%s』退出执政联盟，当前合法性 %d%%。" % [str(target_party.get("name", party_id)), legitimacy(sim)])
	else:
		var next_cab: Array = sim.government_igs.duplicate()
		for g_add in p_igs:
			if not (str(g_add) in next_cab):
				next_cab.append(str(g_add))
				shift_approval(sim, str(g_add), 1)
		sim.government_igs = next_cab
		sim.log_entry("整党联合入阁", "邀『%s』全党进入执政内阁，当前合法性 %d%%。" % [str(target_party.get("name", party_id)), legitimacy(sim)])
	refresh_parties(sim)
	sim.recalculate(false, false)
	return true


static func campaign_boost_party(sim, party_id: String) -> bool:
	sim.last_error = ""
	var el: Dictionary = sim.get("election") if sim.get("election") is Dictionary else {}
	if not bool(el.get("active", false)):
		sim.last_error = "仅能在大选竞选期间投入权威助选。"
		return false
	var last_boost_w: int = int(el.get("last_boost_week", -99))
	if int(sim.week) - last_boost_w < 8:
		sim.last_error = "竞选造势冷却中（需间隔 %d 周）。" % (8 - (int(sim.week) - last_boost_w))
		return false
	if sim.authority < 10.0:
		sim.last_error = "大选助选需要 10 点国家权威。"
		return false
	sim.authority -= 10.0
	var mom: Dictionary = el.get("momentum", {})
	mom[party_id] = clampf(float(mom.get(party_id, 0.0)) + 12.0, -30.0, 40.0)
	el["momentum"] = mom
	el["last_boost_week"] = int(sim.week)
	sim.election = el
	refresh_parties(sim)
	sim.log_entry("竞选造势", "投入政府宣传资源为政党提振 +12%% 选战势头。")
	return true


# ── 革命内战与民族分离起义（Package B）─────────────────────────────────────────

const _MV_CRISIS_MAP := {
	"labor": {"label": "工人革命运动", "law": "labor", "igs": ["工会"]},
	"reform": {"label": "自由立宪革命", "law": "suffrage", "igs": ["知识分子", "小市民"]},
	"royalist": {"label": "保皇复辟政变", "law": "monarchy", "igs": ["地主", "虔信者"]},
	"national": {"label": "民族主义运动", "law": "national_supremacy", "igs": ["武装力量", "小市民"]},
	"abolition": {"label": "废奴起义运动", "law": "abolition", "igs": ["知识分子", "工会"]},
}


static func _pick_seceding_regions(sim, cap_rid: String, prefer_rid: String = "") -> Array:
	var cands: Array = []
	for rid_v in sim.owners:
		var rid: String = str(rid_v)
		if str(sim.owners[rid]) == sim.player and rid != cap_rid:
			var tens: float = float(sim.ethnic_tension.get(rid, 0.0))
			var sol_v: float = float(sim.region_pops.get(rid, {}).get("sol", 10.0))
			var sc: float = tens * 100.0 + maxf(0.0, 12.0 - sol_v) * 4.0 + (200.0 if rid == prefer_rid else 0.0)
			cands.append({"rid": rid, "score": sc})
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.score), float(b.score)):
			return float(a.score) > float(b.score)
		return str(a.rid) < str(b.rid)
	)
	var limit: int = clampi(int(ceil(float(cands.size()) * 0.30)), 1, 3)
	var out: Array = []
	for i in range(mini(limit, cands.size())):
		out.append(str(cands[i].rid))
	return out


static func tick_civil_war_crisis(sim) -> void:
	var crisis: Dictionary = sim.get("civil_war_crisis") if sim.get("civil_war_crisis") is Dictionary else {}
	if bool(crisis.get("pending_choice", false)):
		return
	if not sim.conflict.state.is_empty():
		var enemy_cid: String = str(sim.conflict.state.get("target", ""))
		if enemy_cid.begins_with("REV_") or enemy_cid.begins_with("SEC_"):
			sim.civil_war_crisis = {}
			return

	var best_kind := ""
	var best_src := ""
	var best_label := ""
	var best_law := ""
	var best_cult := ""
	var best_sev := 0.0
	var best_igs: Array = []
	var prefer_rid := ""

	for mv in sim.movement_activism.keys():
		var mvs: String = str(mv)
		var act: float = float(sim.movement_activism[mvs])
		if act >= 75.0:
			var m_meta: Dictionary = _MV_CRISIS_MAP.get(mvs, {})
			var t_law: String = str(m_meta.get("law", ""))
			if t_law != "" and (t_law in sim.passed_laws):
				continue
			if act > best_sev:
				best_sev = act
				best_kind = "revolution"
				best_src = mvs
				best_label = str(m_meta.get("label", "社会革命"))
				best_law = t_law
				best_igs = Array(m_meta.get("igs", [])).duplicate()

	for sm_v in sim.separatist_movements:
		if not (sm_v is Dictionary):
			continue
		var s_str: float = float(sm_v.get("strength", 0.0)) * 100.0
		if s_str >= 62.0 and s_str > best_sev:
			best_sev = s_str
			best_kind = "secession"
			best_src = str(sm_v.get("rid", ""))
			best_cult = str(sm_v.get("culture", ""))
			best_label = "%s 民族分离起义" % str(sm_v.get("name", best_src))
			prefer_rid = best_src

	if best_kind == "":
		if bool(crisis.get("active", false)):
			var dec_prog: float = maxf(0.0, float(crisis.get("progress", 0.0)) - 6.0)
			if dec_prog <= 0.01:
				sim.civil_war_crisis = {}
			else:
				crisis["progress"] = dec_prog
				sim.civil_war_crisis = crisis
		return

	var cap_rid: String = sim.capital_region()
	var sec_regs: Array = _pick_seceding_regions(sim, cap_rid, prefer_rid)
	var home_lv: int = int(sim.institution_levels.get("home_affairs", 0))
	var police_lv: int = int(sim.institution_levels.get("police", 0))
	var base_rate: float = clampf((best_sev - 70.0) * 0.35, 3.0, 11.0)
	var damping: float = float(home_lv) * 1.2 + float(police_lv) * 0.8
	var delta_p: float = maxf(1.5, base_rate - damping)
	# 无可分离州（只占首都）时上限 85 且永不触发 pending_choice → 危机永久死锁。
	# 改为：进度触及 85 上限即视为待抉择（首都戒严式摊牌），与满进度路径同语义。
	var sec_capped: bool = sec_regs.is_empty()
	var max_cap: float = 85.0 if sec_capped else 100.0
	var next_prog: float = clampf(float(crisis.get("progress", 0.0)) + delta_p, 0.0, max_cap)
	var pending_now: bool = next_prog >= 100.0 or (sec_capped and next_prog >= max_cap)

	sim.civil_war_crisis = {
		"active": true,
		"pending_choice": pending_now,
		"kind": best_kind,
		"source_id": best_src,
		"label": best_label,
		"title": best_label,
		"target_law": best_law,
		"culture": best_cult,
		"progress": next_prog,
		"rebel_igs": best_igs,
		"seceding_regions": sec_regs,
	}
	if pending_now:
		sim.log_entry("内战危机爆发" if best_kind == "revolution" else "分离起义爆发", "『%s』已达临界爆发点，请立即决定内阁应对方案！" % best_label)


static func _alloc_rebel_tag(sim, prefix: String) -> String:
	var idx: int = 1
	while sim.countries.has("%s%d" % [prefix, idx]):
		idx += 1
	return "%s%d" % [prefix, idx]


# 危机让步直接颁布法律后，若同一法律仍在议会审议（在途 reform），必须清空全套
# 议案字段：否则 tick_reform 会继续推进一项已成法的议案，完结时二次发放支持度/
# 保守派效果并在 UI 上显示"现行生效仍在审议"。
static func _cancel_inflight_reform_for(sim, law_id: String) -> void:
	if str(sim.reform) != law_id:
		return
	sim.reform = ""
	sim.reform_progress = 0.0
	sim.reform_stage = 0
	sim.reform_stalls = 0
	sim.reform_amendment = ""
	sim.reform_enactment_bonus = 0.0
	sim.upper_house_concession = 0.0


static func resolve_civil_war_crisis(sim, choice: String) -> Dictionary:
	sim.last_error = ""
	var crisis: Dictionary = sim.get("civil_war_crisis") if sim.get("civil_war_crisis") is Dictionary else {}
	if crisis.is_empty() or not bool(crisis.get("active", false)):
		sim.last_error = "当前没有待处置的内战或分离危机。"
		return {"success": false, "message": sim.last_error}
	var kind: String = str(crisis.get("kind", "revolution"))
	var src_id: String = str(crisis.get("source_id", ""))
	var t_law: String = str(crisis.get("target_law", ""))
	var cult: String = str(crisis.get("culture", ""))
	var rebel_igs: Array = Array(crisis.get("rebel_igs", []))
	var cap_rid: String = sim.capital_region()

	var valid_regs: Array = []
	for r_v in Array(crisis.get("seceding_regions", [])):
		var rs: String = str(r_v)
		if rs != cap_rid and str(sim.owners.get(rs, "")) == sim.player:
			valid_regs.append(rs)
	if valid_regs.is_empty():
		valid_regs = _pick_seceding_regions(sim, cap_rid, src_id if kind == "secession" else "")

	match choice:
		"concede":
			if kind == "revolution" and t_law != "" and Data.LAWS.has(t_law):
				sim.enact_law_immediate(t_law)
				_cancel_inflight_reform_for(sim, t_law)
				sync_institutions_to_laws(sim, false)
				sim.prestige_bonus -= 10.0
				sim.movement_activism[src_id] = 15.0
				sim.radicals = maxf(0.0, sim.radicals * 0.65)
				sim.civil_war_crisis = {}
				sim.recalculate()
				var cmsg: String = "内阁迫于街头革命压力屈服让步，立即颁布《%s》（威望-10）。" % str(Data.LAWS[t_law].get("name", t_law))
				sim.log_entry("危机让步", cmsg)
				return {"success": true, "message": cmsg}
			if not valid_regs.is_empty():
				var tag_s: String = _alloc_rebel_tag(sim, "SEC_")
				var cname_s: String = "%s自治领" % (Data.culture_name(cult) if cult != "" else str(sim.regions_meta.get(str(valid_regs[0]), {}).get("name", tag_s)))
				var cmeta_s: Dictionary = _build_rebel_country_meta(sim, tag_s, cname_s, "5b8d63", valid_regs, cult, "自治领议会")
				cmeta_s["subject_of"] = sim.player
				cmeta_s["subject_type"] = "dominion"
				sim.countries[tag_s] = cmeta_s
				sim.dynamic_countries[tag_s] = cmeta_s.duplicate(true)
				sim.relations[tag_s] = 15
				sim.subject_overrides[tag_s] = sim.player
				sim.subject_autonomy[tag_s] = 1
				sim.subject_liberty_desire[tag_s] = 35.0
				for r_tr in valid_regs:
					sim._assign_region_owner(str(r_tr), tag_s)
				sim.prestige_bonus -= 8.0
				sim.radicals = maxf(0.0, sim.radicals * 0.75)
				sim.civil_war_crisis = {}
				PopEngine.step_pops(sim, false)
				sim.recalculate()
				var smsg: String = "向分离主义作出自治妥协：%s（%d 州）设立为自治领（威望-8）。" % [cname_s, valid_regs.size()]
				sim.log_entry("授予自治领地位", smsg)
				return {"success": true, "message": smsg}
			sim.radicals = maxf(0.0, sim.radicals * 0.75)
			sim.civil_war_crisis = {}
			return {"success": true, "message": "以行政妥协暂缓危机。"}

		"switch_sides":
			if kind != "revolution":
				sim.last_error = "仅政治革命危机支持倒向革命阵营。"
				return {"success": false, "message": sim.last_error}
			if t_law != "" and Data.LAWS.has(t_law):
				sim.enact_law_immediate(t_law)
				_cancel_inflight_reform_for(sim, t_law)
				sync_institutions_to_laws(sim, false)
			var next_gov: Array = []
			for rig in rebel_igs:
				var rs: String = str(rig)
				if sim.group_approval.has(rs) and not (rs in next_gov):
					next_gov.append(rs)
			if next_gov.is_empty():
				next_gov = ["工会", "知识分子"]
			for g in Data.GROUPS:
				var gn: String = str(g.name)
				if gn in next_gov:
					shift_approval(sim, gn, 4)
				else:
					shift_approval(sim, gn, -3)
			sim.government_igs = next_gov
			if sim.ig_leaders.has(str(next_gov[0])):
				var r_ld: Dictionary = sim.ig_leaders[str(next_gov[0])]
				sim.ruler = {
					"id": "ruler_%s_rev_%d" % [str(sim.player).to_lower(), int(sim.week)],
					"name": str(r_ld.get("name", "革命执政官")),
					"title": "革命临时首脑",
					"ig": str(next_gov[0]),
					"trait": "革命领袖",
					"ideology_id": str(r_ld.get("ideology_id", "radical")),
					"ideology": str(r_ld.get("ideology", "革命激进派")),
					"age": int(r_ld.get("age", 38)),
					"auth_mod": 6.0,
					"leg_mod": 5,
					"pop_growth": 0.0,
				}
			sim.movement_activism[src_id] = 5.0
			sim.radicals = maxf(0.0, sim.radicals * 0.55)
			sim.civil_war_crisis = {}
			refresh_parties(sim)
			sim.recalculate()
			var sw_msg: String = "我国倒向革命派并重组内阁，新秩序迅速确立！"
			sim.log_entry("革命变法成功", sw_msg)
			return {"success": true, "message": sw_msg}

		_:
			# "suppress": spawn rebel dynamic tag and immediately start annexation war
			if valid_regs.is_empty():
				sim.prestige_bonus -= 5.0
				sim.radicals = maxf(0.0, sim.radicals * 0.8)
				sim.movement_activism[src_id] = 40.0
				sim.civil_war_crisis = {}
				sim.recalculate()
				var fallback_msg: String = "首都全境戒严镇压暴动成功，但社会动荡与威望受损。"
				sim.log_entry("首都戒严平乱", fallback_msg)
				return {"success": true, "message": fallback_msg}
			var prefix: String = "REV_" if kind == "revolution" else "SEC_"
			var tag: String = _alloc_rebel_tag(sim, prefix)
			var r_cname: String = ("革命" + sim.country_name()) if kind == "revolution" else ("%s独立政府" % (Data.culture_name(cult) if cult != "" else "分离"))
			var r_col: String = "c6423c" if kind == "revolution" else "7aa35b"
			var r_meta: Dictionary = _build_rebel_country_meta(sim, tag, r_cname, r_col, valid_regs, cult, "革命军政府" if kind == "revolution" else "临时独立政府")
			sim.countries[tag] = r_meta
			sim.dynamic_countries[tag] = r_meta.duplicate(true)
			for r_tr2 in valid_regs:
				sim._assign_region_owner(str(r_tr2), tag)
			if not sim.conflict.state.is_empty():
				sim.conflict.reset()
				sim.play_allies = []
				sim.play_def_allies = []
				sim.pending_treaty = {}
				sim.battles = []
				sim.naval_battles = []
			sim.conflict.start_play(sim.player, tag, str(valid_regs[0]), sim.owners, sim.countries, sim.relations, sim.regions_meta)
			sim.conflict.state["phase"] = "war"
			sim.conflict.state["escalation_phase"] = "war"
			sim.conflict.state["week"] = sim.conflict.NEGOTIATION_WEEKS
			sim.conflict.state["mobilized"] = true
			sim.conflict.state["maneuvers"] = sim.calc_play_maneuvers(sim.player)
			sim.play_wargoal = "annex_country"
			sim.play_wargoals = [{"type": "annex_country", "region": str(valid_regs[0]), "primary": true}]
			sim.relations[tag] = -100
			sim.radicals = maxf(0.0, sim.radicals * 0.65)
			if kind == "revolution":
				sim.movement_activism[src_id] = 20.0
			sim.civil_war_crisis = {}
			PopEngine.step_pops(sim, false)
			sim.recalculate()
			var war_msg: String = "%s在 %d 州公开举兵反叛！我军已进入内战剿匪状态，须以武力统一叛区。" % [r_cname, valid_regs.size()]
			sim.log_entry("内战全面爆发", war_msg)
			return {"success": true, "message": war_msg}


static func _build_rebel_country_meta(sim, tag: String, cname: String, color_hex: String, regs: Array, cult: String, gov_name: String) -> Dictionary:
	var pop_sum: float = 0.0
	for r_v in regs:
		pop_sum += maxf(0.05, float(sim.regions_meta.get(str(r_v), {}).get("population", 0.2)))
	var prims: Array = []
	if cult != "":
		prims.append(cult)
	else:
		prims = Array(sim.countries.get(sim.player, {}).get("primary_cultures", [])).duplicate()
	var p_lit: float = float(sim.literacy)
	if p_lit > 1.0:
		p_lit /= 100.0
	return {
		"id": tag,
		"name": cname,
		"color": color_hex,
		"government": gov_name,
		"population": pop_sum,
		"gdp": maxf(2.0, pop_sum * 2.5),
		"sol": float(sim.sol),
		"literacy": clampf(p_lit, 0.05, 0.99),
		"army": maxi(4, int(round(float(sim.army) * 0.35))),
		"navy": int(round(float(sim.navy) * 0.25)),
		"treasury": maxf(25000.0, float(sim.treasury) * 0.25),
		"prestige": maxi(10, int(round(float(sim.prestige) * 0.40))),
		"blds": 10.0,
		"tech_tier": int(sim.countries.get(sim.player, {}).get("tech_tier", 1)),
		"recognized": sim.is_recognized(),
		"decentralized": false,
		"laws": sim.passed_laws.duplicate(),
		"primary_cultures": prims,
		"default_region": str(regs[0]) if not regs.is_empty() else "",
		"capital": str(regs[0]) if not regs.is_empty() else "",
		"dynamic": true,
	}
