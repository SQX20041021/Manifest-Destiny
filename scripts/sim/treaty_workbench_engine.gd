extends RefCounted
## Global country statistics ledger, goods producer leaderboards, and Victoria 3 multi-clause Treaty Workbench.

const Data = preload("res://scripts/game_data.gd")


# ══════════════════════════════════════════════════════════════════════
# 全球列国统计排名总览 (Global Country Statistics & Rankings Ledger)
# ══════════════════════════════════════════════════════════════════════

const RANKING_METRICS := ["gdp", "gdp_pc", "prestige", "population", "sol", "literacy", "military"]


static func world_country_statistics(sim, sort_by: String = "gdp", include_subjects: bool = true, sort_desc: bool = true) -> Dictionary:
	var sort_is_name: bool = (sort_by == "name")
	var metric: String = sort_by if (sort_by in RANKING_METRICS) else "gdp"
	if sim.world_ranks.is_empty():
		sim.DiplomacyEngine.refresh_world_prestige_and_ranks(sim)
	var rows: Array[Dictionary] = []
	var world_gdp := 0.0
	var world_pop := 0.0
	var weighted_sol := 0.0
	var weighted_lit := 0.0

	for cid_v in sim.countries:
		var cid: String = str(cid_v)
		var cm: Dictionary = sim.countries[cid]
		if sim.is_country_extinct(cid):
			continue
		var suz: String = str(cm.get("subject_of", ""))
		if not include_subjects and suz != "" and cid != sim.player:
			continue
		var is_p: bool = (cid == sim.player)
		var is_dec: bool = bool(cm.get("decentralized", false))
		var gdp_v: float = maxf(10000.0, float(sim.gdp)) if is_p else maxf(10000.0, float(cm.get("gdp", 0.05)) * 1000000.0)
		var pop_v: float = maxf(0.01, float(sim.population)) if is_p else maxf(0.01, float(cm.get("population", 0.05)))
		var gdp_pc_v: float = gdp_v / maxf(pop_v * 1000000.0, 1000.0)
		var pre_v: int = int(sim.prestige) if is_p else int(cm.get("prestige", 2 if is_dec else 0))
		var sol_v: float = float(sim.sol) if is_p else float(cm.get("sol", 4.8 if is_dec else 8.0))
		var raw_lit: float = float(sim.literacy) if is_p else float(cm.get("literacy", 0.05 if is_dec else 0.25))
		var lit_v: float = raw_lit * 100.0 if (not is_p and raw_lit <= 1.0) else raw_lit
		var army_v: int = int(sim.army) if is_p else int(cm.get("army", 0))
		var navy_v: int = int(sim.navy) if is_p else int(cm.get("navy", 0))
		var mil_v: int = army_v + navy_v
		var rinfo: Dictionary = sim.DiplomacyEngine.country_rank_info(sim, cid)

		world_gdp += gdp_v
		world_pop += pop_v
		weighted_sol += sol_v * pop_v
		weighted_lit += lit_v * pop_v

		rows.append({
			"cid": cid,
			"name": str(cm.get("name", cid)),
			"is_player": is_p,
			"decentralized": is_dec,
			"recognized": sim.is_recognized(cid),
			"suzerain": suz,
			"rank_info": rinfo,
			"primary_culture_name": sim.primary_cultures_text(cid) if sim.has_method("primary_cultures_text") else "-",
			"religion_name": sim.state_religion_text(cid) if sim.has_method("state_religion_text") else "-",
			"gdp": gdp_v,
			"gdp_pc": gdp_pc_v,
			"prestige": pre_v,
			"population": pop_v,
			"sol": sol_v,
			"literacy": lit_v,
			"army": army_v,
			"navy": navy_v,
			"military": mil_v,
		})

	# Compute player's global rank across all 7 dimensions
	var player_ranks: Dictionary = {}
	for m_key in RANKING_METRICS:
		var p_val := 0.0
		for r_it in rows:
			if bool(r_it.is_player):
				p_val = float(r_it.get(m_key, 0.0))
				break
		var better := 0
		for r_it2 in rows:
			if not bool(r_it2.is_player) and float(r_it2.get(m_key, 0.0)) > p_val:
				better += 1
		player_ranks[m_key] = better + 1

	# First sort descending by active metric to assign global descending metric_rank & bar scaling
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: float = float(a.get(metric, 0.0))
		var vb: float = float(b.get(metric, 0.0))
		if absf(va - vb) > 0.0001:
			return va > vb
		if float(a.get("prestige", 0)) != float(b.get("prestige", 0)):
			return float(a.get("prestige", 0)) > float(b.get("prestige", 0))
		return str(a.get("name", "")) < str(b.get("name", ""))
	)

	var max_val := 1.0
	if not rows.is_empty():
		max_val = maxf(0.001, float(rows[0].get(metric, 1.0)))

	var player_row: Dictionary = {}
	for i in range(rows.size()):
		var r_d: Dictionary = rows[i]
		r_d["metric_rank"] = i + 1
		r_d["bar_ratio"] = clampf(float(r_d.get(metric, 0.0)) / max_val, 0.02, 1.0)
		r_d["gdp_share"] = float(r_d.gdp) / maxf(world_gdp, 1.0)
		r_d["pop_share"] = float(r_d.population) / maxf(world_pop, 0.01)
		if bool(r_d.is_player):
			player_row = r_d

	if sort_is_name:
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var na: String = str(a.get("name", ""))
			var nb: String = str(b.get("name", ""))
			return (na > nb) if sort_desc else (na < nb)
		)
	elif not sort_desc:
		rows.reverse()

	return {
		"rows": rows,
		"total_countries": rows.size(),
		"sort_by": "name" if sort_is_name else metric,
		"sort_desc": sort_desc,
		"max_val": max_val,
		"world_gdp": maxf(world_gdp, 1.0),
		"world_pop": maxf(world_pop, 0.01),
		"avg_gdp_pc": world_gdp / maxf(world_pop * 1000000.0, 1000.0),
		"avg_sol": weighted_sol / maxf(world_pop, 0.01),
		"avg_literacy": weighted_lit / maxf(world_pop, 0.01),
		"player_row": player_row,
		"player_ranks": player_ranks,
	}


# ══════════════════════════════════════════════════════════════════════
# 多条款条约工作台 (Victoria 3 Multi-Clause Diplomatic Treaty Workbench)
# ══════════════════════════════════════════════════════════════════════

const TREATY_WORKBENCH_ARTICLES := [
	# 一、互惠共缔条款 (mutual)
	{"id": "trade_pact", "cat": "mutual", "name": "互惠通商条约", "inf": 15.0, "cash": 0.0, "accept": -6, "rel": 8, "lev": 15.0, "icon": "sail_ship", "desc": "互减双边关税壁垒，扩大贸易路线配额并提升杠杆+15"},
	{"id": "defensive_pact", "cat": "mutual", "name": "共同防御协定", "inf": 20.0, "cash": 0.0, "accept": -16, "rel": 8, "lev": 12.0, "icon": "shield", "desc": "任一方遭受侵略或外交博弈时协同防御（提升杠杆+12）"},
	{"id": "alliance", "cat": "mutual", "name": "全面攻守同盟", "inf": 30.0, "cash": 0.0, "accept": -30, "rel": 12, "lev": 20.0, "icon": "sword", "desc": "结成全面军事同盟，自动参战并提供主力支援（威望+2）"},
	# 二、向对方索取特权 (demand)
	{"id": "investment_rights", "cat": "demand", "name": "索取跨境投资权", "inf": 18.0, "cash": 0.0, "accept": -18, "rel": 0, "lev": 18.0, "icon": "factory", "desc": "准许我方资本赴对方核心州兴建工矿铁路并汇回红利"},
	{"id": "treaty_port", "cat": "demand", "name": "租借条约口岸特权", "inf": 25.0, "cash": 0.0, "accept": -32, "rel": -6, "lev": 14.0, "icon": "ship", "desc": "在对方海岸开辟通商专港绕过关税壁垒（威望+4）"},
	{"id": "tariff_concession", "cat": "demand", "name": "单方零关税特惠", "inf": 14.0, "cash": 0.0, "accept": -20, "rel": -4, "lev": 16.0, "icon": "coin", "desc": "迫使对方对我方工业品免征进口税（开放其市场并提升杠杆+16）"},
	{"id": "tribute_transfer", "cat": "demand", "name": "索取财政贡金 £8K", "inf": 15.0, "cash": -8000.0, "accept": -26, "rel": -8, "lev": 8.0, "icon": "treasury", "desc": "由对方国库向我方一次性划拨 £8,000 现金补偿"},
	{"id": "call_obligation", "cat": "demand", "name": "兑现对方所欠人情", "inf": 0.0, "cash": 0.0, "accept": 35, "rel": 0, "lev": 0.0, "icon": "wax_seal", "desc": "消耗对方所欠我方 1 份外交人情，强制提升条约接受度 +35"},
	# 三、我方提供筹码与补偿 (offer)
	{"id": "grant_investment_rights", "cat": "offer", "name": "授予对方跨境投资权", "inf": 12.0, "cash": 0.0, "accept": 18, "rel": 8, "lev": 10.0, "icon": "factory", "desc": "准许对方资本赴我方州域兴建工矿铁路并分享红利（接受意愿+18）"},
	{"id": "guarantee_independence", "cat": "offer", "name": "承诺保障独立主权", "inf": 12.0, "cash": 0.0, "accept": 16, "rel": 10, "lev": 15.0, "icon": "shield", "desc": "正式承诺庇护其主权独立（接受意愿+16，威望+1）"},
	{"id": "bankroll", "cat": "offer", "name": "承诺每周财政资助", "inf": 10.0, "cash": 0.0, "accept": 22, "rel": 8, "lev": 10.0, "icon": "banknote", "desc": "启动每周国库资助条约（接受意愿+22，持续积累人情）"},
	{"id": "weekly_payment", "cat": "offer", "name": "每周支付金额", "inf": 4.0, "cash": 0.0, "accept": 16, "rel": 10, "lev": 10.0, "icon": "coin", "desc": "由我方国库每周向对方支付约定金额（为期 52 周），金额越高接受度越高"},
	{"id": "offer_obligation", "cat": "offer", "name": "许诺我方外交人情", "inf": 5.0, "cash": 0.0, "accept": 18, "rel": 8, "lev": 12.0, "icon": "diploma", "desc": "向对方许诺外交照拂与政治声援（接受意愿+18，关系+8）"},
	{"id": "assume_debt", "cat": "offer", "name": "代偿对方主权外债", "inf": 8.0, "cash": 12000.0, "accept": 28, "rel": 15, "lev": 18.0, "icon": "bank", "desc": "出资 £12,000 为对方清偿或冲抵主权债务（接受意愿+28，杠杆+18）"},
]


static func treaty_workbench_articles() -> Array:
	return TREATY_WORKBENCH_ARTICLES


static func get_treaty_article_spec(article_id: String) -> Dictionary:
	for a in TREATY_WORKBENCH_ARTICLES:
		if str(a.get("id", "")) == article_id:
			return a
	return {}


static func is_treaty_clause_active(sim, target_cid: String, article_id: String) -> bool:
	match article_id:
		"trade_pact":
			return target_cid in sim.trade_pacts
		"defensive_pact":
			return (target_cid in sim.defensive_pacts) or (target_cid in sim.alliances)
		"alliance":
			return target_cid in sim.alliances
		"investment_rights":
			return target_cid in sim.investment_rights
		"grant_investment_rights":
			return target_cid in sim.granted_investment_rights
		"treaty_port":
			return target_cid in sim.treaty_ports
		"tariff_concession":
			return target_cid in sim.open_market_targets
		"guarantee_independence":
			return target_cid in sim.guarantees
		"bankroll":
			return target_cid in sim.bankrolls
		"weekly_payment":
			return sim.treaty_payments.has(target_cid) and int(sim.treaty_payments[target_cid].get("weeks_left", 0)) > 0
		_:
			return false


static func is_treaty_clause_available(sim, target_cid: String, article_id: String) -> Dictionary:
	if is_treaty_clause_active(sim, target_cid, article_id):
		return {"ok": false, "reason": "已生效"}
	if article_id == "call_obligation":
		if int(sim.obligations.get(target_cid, 0)) <= 0:
			return {"ok": false, "reason": "对方未欠人情"}
	if article_id == "offer_obligation":
		var cd_w: int = int(sim.event_cooldowns.get("offer_ob_" + target_cid, -999))
		if sim.week - cd_w < 26 and cd_w >= 0:
			return {"ok": false, "reason": "许诺人情冷却中"}
	return {"ok": true, "reason": "可加入草案"}


static func treaty_acceptance_probability(net_acc: int) -> float:
	if net_acc >= 30:
		return 1.0
	if net_acc >= 0:
		return clampf(0.50 + (float(net_acc) / 30.0) * 0.48, 0.50, 0.98)
	if net_acc > -30:
		return clampf(0.05 + (float(net_acc + 30) / 30.0) * 0.45, 0.05, 0.49)
	if net_acc > -60:
		return clampf(0.05 * (float(net_acc + 60) / 30.0), 0.01, 0.05)
	return 0.0


static func treaty_clause_acceptance(sim, target_cid: String, article_id: String, options: Dictionary = {}) -> int:
	var spec: Dictionary = get_treaty_article_spec(article_id)
	if spec.is_empty():
		return 0
	var base: int = int(spec.get("accept", 0))
	if article_id == "weekly_payment":
		var w_amt_0: float = clampf(float(options.get("weekly_payment", 1000.0)), 500.0, 20000.0)
		base = int(round(10.0 + sqrt(w_amt_0 / 500.0) * 15.0))
	if target_cid == "" or not sim.countries.has(target_cid):
		return base
	var cm: Dictionary = sim.countries[target_cid]
	var t_gdp: float = maxf(0.5, float(cm.get("gdp", 2.0)))
	var t_pres: float = float(cm.get("prestige", 20.0))
	var t_rec: bool = bool(cm.get("recognized", true))
	var my_pow: float = maxf(5.0, sim.DiplomacyEngine.ai_power(sim, sim.player))
	var th_pow: float = maxf(5.0, sim.DiplomacyEngine.ai_power(sim, target_cid))
	var pow_ratio: float = my_pow / th_pow
	var t_led: Dictionary = sim.ai_ledger(target_cid) if sim.has_method("ai_ledger") else {}
	var t_debt: float = float(t_led.get("debt", 0.0))
	var t_tr: float = float(t_led.get("treasury", t_gdp * 12000.0))
	var poor_or_indebted: bool = (t_debt > t_gdp * 15000.0) or (t_tr < t_gdp * 6000.0)
	var is_gp: bool = (t_pres >= 120.0) or (t_gdp >= 35.0)
	var in_war: bool = not sim.DiplomacyEngine.active_wars_for_country(sim, target_cid).is_empty()
	var d_val: float = float(base)
	match article_id:
		"weekly_payment":
			var gdp_scale: float = clampf(1.20 - log(maxf(t_gdp, 1.0)) * 0.08, 0.72, 1.20)
			d_val = d_val * gdp_scale
			if poor_or_indebted:
				d_val += 8.0
			if in_war:
				d_val += 6.0
		"bankroll", "assume_debt":
			if poor_or_indebted:
				d_val += 10.0
			if in_war:
				d_val += 8.0
			if is_gp:
				d_val -= 6.0
		"tribute_transfer":
			if poor_or_indebted:
				d_val -= 10.0
			if is_gp:
				d_val -= 14.0
			elif pow_ratio >= 1.8:
				d_val += 6.0
		"treaty_port", "tariff_concession":
			if is_gp:
				d_val -= 16.0
			elif not t_rec:
				d_val += 4.0 if pow_ratio >= 1.6 else -6.0
			if str(cm.get("subject_of", "")) == sim.player:
				d_val += 12.0
		"investment_rights":
			if not t_rec or poor_or_indebted:
				d_val += 6.0
			elif is_gp:
				d_val -= 6.0
		"grant_investment_rights":
			if is_gp:
				d_val += 8.0
			elif not t_rec:
				d_val -= 4.0
		"trade_pact":
			if int(cm.get("tech_tier", 3)) <= 2:
				d_val += 5.0
			if in_war:
				d_val += 3.0
		"guarantee_independence":
			if is_gp:
				d_val -= 12.0
			elif pow_ratio >= 1.4 or in_war:
				d_val += 12.0
		"defensive_pact", "alliance":
			if in_war:
				d_val += 14.0
			elif pow_ratio >= 1.4:
				d_val += 8.0
			elif th_pow > my_pow * 1.8:
				d_val -= 8.0
		"call_obligation":
			d_val += clampf(float(int(sim.obligations.get(target_cid, 0)) - 1) * 5.0, 0.0, 15.0)
	return int(round(d_val))


static func evaluate_treaty_draft(sim, target_cid: String, clauses: Array, options: Dictionary = {}) -> Dictionary:
	var out := {
		"can_ratify": false,
		"error": "",
		"warning": "",
		"target_cid": target_cid,
		"valid_clauses": [],
		"clause_names": [],
		"base_score": 0,
		"clause_score": 0,
		"net_acceptance": 0,
		"accept_prob": 0.0,
		"guaranteed": false,
		"raw_inf_cost": 0.0,
		"inf_cost": 0.0,
		"discount_pct": 0,
		"cash_cost": 0.0,
		"weekly_payment_cost": 0.0,
		"rel_delta": 0,
		"lev_delta": 0.0,
		"factors": [],
	}
	if target_cid == "" or target_cid == sim.player or not sim.countries.has(target_cid):
		out["error"] = "请先选择一个有效的主权缔约对象国。"
		return out
	if sim.is_country_extinct(target_cid):
		out["error"] = "%s政权已消亡，无法缔结条约。" % sim.country_name(target_cid)
		return out
	if bool(sim.countries[target_cid].get("decentralized", false)):
		out["error"] = "%s属于松散部落（未建制政体），无法签署主权条约。" % sim.country_name(target_cid)
		return out
	if sim.DiplomacyEngine._has_conflict_with_player(sim, target_cid):
		out["error"] = "当前正与%s处于外交博弈或交战状态，无法缔结条约。" % sim.country_name(target_cid)
		return out
	if int(sim.truces.get(target_cid, 0)) > 0:
		out["error"] = "与%s尚处停战期（剩余 %d 周），暂不可签署新联合条约。" % [sim.country_name(target_cid), int(sim.truces[target_cid])]
		return out

	var att_d: Dictionary = sim.ai_attitude(target_cid)
	var att_tier: int = clampi(int(att_d.get("tier", 2)), 0, 5)
	var att_scores := [-45, -18, 0, 18, 26, 32]
	var att_score: int = int(att_scores[att_tier])
	var rel: int = int(sim.relations.get(target_cid, 0))
	var rel_score: int = int(round(float(rel) * 0.42))
	var lev: float = float(sim.country_leverage.get(target_cid, 0.0))
	var lev_score: int = int(round(lev * 0.32))
	var my_pow: float = sim.DiplomacyEngine.ai_power(sim, sim.player)
	var their_pow: float = maxf(5.0, sim.DiplomacyEngine.ai_power(sim, target_cid))
	var pow_score: int = clampi(int(round((my_pow - their_pow) / their_pow * 9.0)), -12, 18)
	var infamy_pen: int = -int(round(float(sim.infamy) * 0.35))

	var cul_bonus := 0
	var my_prims: Array[String] = sim.primary_cultures() if sim.has_method("primary_cultures") else []
	var th_prims: Array[String] = sim.primary_cultures(target_cid) if sim.has_method("primary_cultures") else []
	if not my_prims.is_empty() and not th_prims.is_empty():
		if Data.culture_heritage(my_prims[0]) == Data.culture_heritage(th_prims[0]):
			cul_bonus += 4
	if sim.has_method("state_religion") and sim.state_religion() == sim.state_religion(target_cid):
		cul_bonus += 3

	var valid_clauses: Array[String] = []
	var clause_names: Array[String] = []
	var raw_inf := 0.0
	var cash_cost := 0.0
	var clause_score := 0
	var rel_delta := 0
	var lev_delta := 0.0
	var factors: Array[Dictionary] = [
		{"label": "AI 态度 (%s)" % str(att_d.get("label", "中立")), "val": att_score},
		{"label": "双边关系 (%+d)" % rel, "val": rel_score},
		{"label": "外交杠杆 (%.0f%%)" % lev, "val": lev_score},
		{"label": "综合国力与军威对比", "val": pow_score},
	]
	if cul_bonus != 0:
		factors.append({"label": "文化与国教亲缘", "val": cul_bonus})
	if infamy_pen != 0:
		factors.append({"label": "我方国际恶名 (%.0f)" % sim.infamy, "val": infamy_pen})

	var wp_cost := 0.0
	for raw_cid_a in clauses:
		var aid: String = str(raw_cid_a)
		if aid in valid_clauses:
			continue
		if aid == "defensive_pact" and ("alliance" in clauses):
			continue
		var spec: Dictionary = get_treaty_article_spec(aid)
		if spec.is_empty():
			continue
		var chk: Dictionary = is_treaty_clause_available(sim, target_cid, aid)
		if not bool(chk.get("ok", false)):
			continue
		valid_clauses.append(aid)
		var c_name_s: String = str(spec.get("name", aid))
		if aid == "weekly_payment":
			var w_amt: float = clampf(float(options.get("weekly_payment", 1000.0)), 500.0, 20000.0)
			wp_cost = w_amt
			c_name_s = "每周支付 £%d" % int(round(w_amt))
		clause_names.append(c_name_s)
		raw_inf += float(spec.get("inf", 0.0))
		var c_cash: float = float(spec.get("cash", 0.0))
		if c_cash < 0.0:
			var t_led: Dictionary = sim.ai_ledger(target_cid)
			# 和解金只从对方实际国库支付（上限65%）：原先保底 2500 会让对方
			# 付不起的部分凭空入账（铸币）。无账本/无现金的对手则拿不到现金条款。
			var t_bal: float = float(t_led.get("treasury", 0.0)) if not t_led.is_empty() else 0.0
			c_cash = -minf(absf(c_cash), round(maxf(0.0, t_bal * 0.65)))
		cash_cost += c_cash
		var acc_v: int = treaty_clause_acceptance(sim, target_cid, aid, options)
		clause_score += acc_v
		rel_delta += int(spec.get("rel", 0))
		lev_delta += float(spec.get("lev", 0.0))
		factors.append({"label": "条款: " + c_name_s, "val": acc_v})

	var complexity_pen: int = -maxi(0, valid_clauses.size() - 1) * 3
	if complexity_pen != 0:
		factors.append({"label": "多条款议程复杂度 (%d款)" % valid_clauses.size(), "val": complexity_pen})

	var base_score: int = att_score + rel_score + lev_score + pow_score + infamy_pen + cul_bonus + complexity_pen
	var net_acc: int = base_score + clause_score
	var accept_prob: float = treaty_acceptance_probability(net_acc)
	var guaranteed: bool = (net_acc >= 30)
	var inf_mult: float = float(sim.infamy_tier().get("treaty_cost_mult", 1.0))
	var scaled_raw_inf: float = round(raw_inf * inf_mult)
	var discount_pct: int = 15 if valid_clauses.size() >= 2 else 0
	var final_inf: float = round(scaled_raw_inf * (0.85 if discount_pct > 0 else 1.0))

	out["valid_clauses"] = valid_clauses
	out["clause_names"] = clause_names
	out["base_score"] = base_score
	out["clause_score"] = clause_score
	out["net_acceptance"] = net_acc
	out["accept_prob"] = accept_prob
	out["guaranteed"] = guaranteed
	out["raw_inf_cost"] = scaled_raw_inf
	out["inf_cost"] = final_inf
	out["discount_pct"] = discount_pct
	out["cash_cost"] = cash_cost
	out["weekly_payment_cost"] = wp_cost
	out["rel_delta"] = rel_delta
	out["lev_delta"] = lev_delta
	out["factors"] = factors

	if valid_clauses.is_empty():
		out["error"] = "请在左侧勾选至少 1 项条约条款以拟定联合条约草案。"
		return out
	var non_ob_cnt := 0
	for vc in valid_clauses:
		if vc != "call_obligation":
			non_ob_cnt += 1
	if non_ob_cnt <= 0:
		out["error"] = "兑现外交人情需搭配至少 1 项实质性双边或索取条款。"
		return out
	if sim.influence < final_inf:
		out["error"] = "外交影响力不足（需 %.0f，当前 %.0f）。" % [final_inf, sim.influence]
		return out
	var req_treasury: float = maxf(0.0, cash_cost) + (3000.0 if ("bankroll" in valid_clauses) else 0.0) + (wp_cost * 2.0 if wp_cost > 0.0 else 0.0)
	if req_treasury > 0.0 and sim.treasury < req_treasury:
		out["error"] = "国库资金不足以履约（需 £%d，当前 £%d）。" % [int(round(req_treasury)), int(round(sim.treasury))]
		return out

	if not guaranteed:
		out["warning"] = "接受度低于 +30，递交后预计 %d%% 概率通过（≥+30 必定通过）。" % int(round(accept_prob * 100.0))
	out["can_ratify"] = true
	return out


static func _ensure_treaty_port(sim, target_cid: String) -> bool:
	for region_id in sim.owners:
		if str(sim.owners[region_id]) != sim.player:
			continue
		var meta: Dictionary = sim.regions_meta.get(str(region_id), {})
		if bool(meta.get("is_treaty_port", false)) and str(meta.get("treaty_port_host", "")) == target_cid:
			return true
	var best_region: String = ""
	if target_cid == "CHI" and str(sim.owners.get("STATE_SHAOZHOU", "")) == "CHI":
		best_region = "STATE_SHAOZHOU"
	else:
		var best_population := -1.0
		for region_id in sim.owners:
			if str(sim.owners[region_id]) != target_cid:
				continue
			var region: String = str(region_id)
			var meta: Dictionary = sim.regions_meta.get(region, {})
			if bool(meta.get("coastal", false)) and not bool(meta.get("is_treaty_port", false)) and not sim.has_treaty_port_in_state(region):
				var population: float = float(meta.get("population", 0.0))
				if population > best_population:
					best_population = population
					best_region = region
	if best_region == "":
		return false
	return sim.create_treaty_port(best_region, sim.player) != ""


static func ratify_treaty_draft(sim, target_cid: String, clauses: Array, options: Dictionary = {}) -> Dictionary:
	sim.last_error = ""
	var ev: Dictionary = evaluate_treaty_draft(sim, target_cid, clauses, options)
	if not bool(ev.get("can_ratify", false)):
		sim.last_error = str(ev.get("error", "无法签署该条约草案。"))
		return {"ok": false, "rejected": false, "error": sim.last_error, "eval": ev}

	var valid_clauses: Array = ev.get("valid_clauses", [])
	var inf_cost: float = float(ev.get("inf_cost", 0.0))
	var cash_cost: float = float(ev.get("cash_cost", 0.0))
	var wp_cost: float = float(ev.get("weekly_payment_cost", 0.0))
	var net_acc: int = int(ev.get("net_acceptance", 0))
	var accept_prob: float = float(ev.get("accept_prob", 1.0))
	var roll: float = float(options.get("roll", -1.0))
	if roll < 0.0:
		roll = randf()
	var accepted: bool = (net_acc >= 30) or (roll < accept_prob)
	if not accepted:
		var fail_inf: float = round(inf_cost * 0.30)
		sim.influence = maxf(0.0, sim.influence - fail_inf)
		sim.relations[target_cid] = clampi(int(sim.relations.get(target_cid, 0)) - 3, -100, 100)
		var rej_msg: String = "%s拒绝了该联合条约草案（通过率 %d%%，接受度 %+d；折损影响力 %.0f，关系-3）。" % [
			sim.country_name(target_cid), int(round(accept_prob * 100.0)), net_acc, fail_inf
		]
		sim.last_error = rej_msg
		sim.log_entry("联合条约提案遭拒", rej_msg)
		return {
			"ok": false,
			"rejected": true,
			"accept_prob": accept_prob,
			"net_acceptance": net_acc,
			"error": rej_msg,
			"eval": ev,
		}

	if "treaty_port" in valid_clauses and not _ensure_treaty_port(sim, target_cid):
		sim.last_error = "无法割让条约港。"
		return {"ok": false, "rejected": false, "error": sim.last_error, "eval": ev}

	var t_led: Dictionary = sim.ai_ledger(target_cid)

	sim.influence = maxf(0.0, sim.influence - inf_cost)
	if absf(cash_cost) > 0.01:
		sim.treasury -= cash_cost
		if not t_led.is_empty():
			if cash_cost > 0.0:
				t_led["treasury"] = float(t_led.get("treasury", 0.0)) + cash_cost
			else:
				t_led["treasury"] = maxf(0.0, float(t_led.get("treasury", 0.0)) + cash_cost)

	sim.embargoes.erase(target_cid)

	for aid_v in valid_clauses:
		var aid: String = str(aid_v)
		match aid:
			"trade_pact":
				if not (target_cid in sim.trade_pacts):
					sim.trade_pacts.append(target_cid)
			"defensive_pact":
				if not (target_cid in sim.defensive_pacts) and not (target_cid in sim.alliances):
					sim.defensive_pacts.append(target_cid)
			"alliance":
				sim.defensive_pacts.erase(target_cid)
				if not (target_cid in sim.alliances):
					sim.alliances.append(target_cid)
					sim.DiplomacyEngine._add_prestige_bonus(sim, 2.0)
			"investment_rights":
				if not (target_cid in sim.investment_rights):
					sim.investment_rights.append(target_cid)
			"grant_investment_rights":
				if not (target_cid in sim.granted_investment_rights):
					sim.granted_investment_rights.append(target_cid)
			"weekly_payment":
				if wp_cost > 0.0:
					sim.treaty_payments[target_cid] = {"weekly": wp_cost, "weeks_left": 52}
			"treaty_port":
				if not (target_cid in sim.treaty_ports):
					sim.treaty_ports.append(target_cid)
				if not sim._claimed_milestones.has("tp_" + target_cid):
					sim._claimed_milestones["tp_" + target_cid] = true
					sim.DiplomacyEngine._add_prestige_bonus(sim, 4.0)
			"tariff_concession":
				if not (target_cid in sim.open_market_targets):
					sim.open_market_targets.append(target_cid)
			"call_obligation":
				var rem_ob: int = maxi(0, int(sim.obligations.get(target_cid, 0)) - 1)
				if rem_ob <= 0:
					sim.obligations.erase(target_cid)
				else:
					sim.obligations[target_cid] = rem_ob
			"guarantee_independence":
				if not (target_cid in sim.guarantees):
					sim.guarantees.append(target_cid)
				var g_ms: String = "guarantee_" + target_cid
				if not sim._claimed_milestones.has(g_ms):
					sim._claimed_milestones[g_ms] = true
					sim.DiplomacyEngine._add_prestige_bonus(sim, 1.0)
			"bankroll":
				if not (target_cid in sim.bankrolls):
					sim.bankrolls.append(target_cid)
			"offer_obligation":
				sim.event_cooldowns["offer_ob_" + target_cid] = sim.week
			"assume_debt":
				if not t_led.is_empty():
					var cur_d: float = float(t_led.get("debt", 0.0))
					var cut_d: float = minf(cur_d, 12000.0)
					t_led["debt"] = maxf(0.0, cur_d - cut_d)

	var rel_delta: int = int(ev.get("rel_delta", 0))
	var lev_delta: float = float(ev.get("lev_delta", 0.0))
	sim.relations[target_cid] = clampi(int(sim.relations.get(target_cid, 0)) + rel_delta, -100, 100)
	sim.country_leverage[target_cid] = clampf(float(sim.country_leverage.get(target_cid, 0.0)) + lev_delta, 0.0, 100.0)

	var c_names: Array = ev.get("clause_names", [])
	var summary_s: String = "、".join(c_names)
	var treaty_title := "《%s—%s %d款联合条约》" % [sim.country_name(), sim.country_name(target_cid), valid_clauses.size()]
	sim.log_entry("联合条约正式签署", "与%s全权代表签署%s（条款：%s；耗影响力 %.0f，接受度 %+d）。" % [sim.country_name(target_cid), treaty_title, summary_s, inf_cost, int(ev.get("net_acceptance", 0))])
	sim.recalculate()
	return {
		"ok": true,
		"treaty_title": treaty_title,
		"clauses": valid_clauses,
		"clause_names": c_names,
		"inf_cost": inf_cost,
		"cash_cost": cash_cost,
		"net_acceptance": int(ev.get("net_acceptance", 0)),
	}


const _FULL_GOOD_PROD_BUILDINGS := {
	"grain": {"farm": 32.0, "rice_farm": 38.0, "maize_farm": 34.0, "millet_farm": 28.0, "rye_farm": 30.0},
	"fish": {"fishing": 28.0, "whaling": 18.0},
	"wood": {"logging": 32.0},
	"coal": {"coal": 34.0},
	"iron": {"iron": 30.0},
	"fabric": {"cotton": 30.0, "ranch": 10.0},
	"clothes": {"textile": 32.0},
	"furniture": {"furniture_workshop": 28.0},
	"paper": {"paper_mill": 28.0},
	"glass": {"glassworks": 26.0},
	"tools": {"tools": 30.0},
	"steel": {"steel": 32.0},
	"engines": {"engines": 24.0},
	"ships": {"shipyard": 24.0},
	"arms": {"arms": 26.0},
	"artillery": {"artillery_factory": 22.0},
	"ammunition": {"ammunition_factory": 26.0},
	"groceries": {"food_industries": 32.0},
	"liquor": {"distillery": 26.0, "rye_farm": 8.0},
	"tea": {"tea_plantation": 26.0},
	"coffee": {"coffee_plantation": 26.0},
	"sugar": {"sugar_plantation": 28.0},
	"tobacco": {"tobacco_plantation": 26.0},
	"opium": {"opium_plantation": 26.0},
	"silk": {"silk_plantation": 22.0},
	"dye": {"dye_plantation": 24.0, "synthetics_plant": 18.0},
	"wine": {"vineyard": 24.0},
	"fruit": {"orchard": 24.0, "banana_plantation": 28.0},
	"livestock": {"ranch": 26.0, "whaling": 10.0},
	"porcelain": {"porcelain_kiln": 22.0, "glassworks": 8.0},
	"fine_art": {"arts_academy": 16.0},
	"sulfur": {"sulfur_mine": 28.0},
	"lead": {"lead_mine": 28.0},
	"fertilizer": {"chemical_plant": 28.0, "ranch": 6.0},
	"explosives": {"explosives_factory": 24.0, "chemical_plant": 8.0},
	"rubber": {"rubber_plantation": 28.0},
	"oil": {"oil_well": 32.0, "whaling": 12.0},
	"steamers": {"steamer_shipyard": 24.0, "shipyard": 6.0},
	"electricity": {"power_plant": 36.0},
	"automobiles": {"auto_factory": 22.0},
	"telephones": {"electrics_industry": 20.0},
	"radios": {"electrics_industry": 16.0},
}


static func world_goods_producers_leaderboard(sim) -> Dictionary:
	var bmaps: Dictionary = {}
	for cid in sim.countries:
		var cm: Dictionary = sim.countries[cid]
		if bool(cm.get("decentralized", false)) or sim.is_country_extinct(str(cid)):
			continue
		bmaps[str(cid)] = sim.DiplomacyEngine._country_building_map(sim, str(cid), cm)

	var active_pgs: Array = sim.active_prestige_goods() if sim.has_method("active_prestige_goods") else []
	var rows: Array = []
	var top1_cnt: int = 0
	var top3_cnt: int = 0
	var total_player_pts: float = 0.0

	for gk_v in Data.GOODS.keys():
		var gk: String = str(gk_v)
		var g_spec: Dictionary = Data.GOODS[gk]
		var bweights: Dictionary = _FULL_GOOD_PROD_BUILDINGS.get(gk, {})
		var g_scores: Array = []
		var world_out: float = 0.0
		var g_mult: float = 1.35 if sim.DiplomacyEngine._ADV_PROD_GOODS.has(gk) else 0.70

		for cid_k in bmaps:
			var sb: Dictionary = bmaps[cid_k]
			var out_v: float = 0.0
			for bk in bweights:
				out_v += float(sb.get(bk, 0.0)) * float(bweights[bk])
			if cid_k == str(sim.player):
				var p_mkt_sup: float = float(sim.goods.get(gk, {}).get("supply", 0.0))
				out_v = maxf(out_v, p_mkt_sup)
			if out_v > 0.05:
				g_scores.append({"cid": cid_k, "v": out_v})
				world_out += out_v

		g_scores.sort_custom(func(a, b):
			if absf(float(a.v) - float(b.v)) > 0.01:
				return float(a.v) > float(b.v)
			return str(a.cid) < str(b.cid)
		)

		var top_list: Array = []
		var p_rank: int = 0
		var p_out: float = 0.0
		var p_pts: float = 0.0
		for idx in range(g_scores.size()):
			var sc: Dictionary = g_scores[idx]
			var sc_cid: String = str(sc.cid)
			var sc_v: float = float(sc.v)
			var rk: int = idx + 1
			var base_p_award: float = 20.0 if rk == 1 else (12.0 if rk == 2 else (6.0 if rk == 3 else 0.0))
			var pts: float = roundf(base_p_award * g_mult)
			var sh_pct: float = (sc_v / maxf(1.0, world_out)) * 100.0
			if rk <= 5:
				top_list.append({
					"rank": rk,
					"cid": sc_cid,
					"name": sim.country_name(sc_cid),
					"output": roundf(sc_v * 10.0) / 10.0,
					"share": roundf(sh_pct * 10.0) / 10.0,
					"prestige": int(pts),
					"is_player": (sc_cid == str(sim.player)),
				})
			if sc_cid == str(sim.player):
				p_rank = rk
				p_out = sc_v
				p_pts = pts
				if rk == 1:
					top1_cnt += 1
				if rk <= 3:
					top3_cnt += 1
					total_player_pts += pts

		var p_share: float = (p_out / maxf(1.0, world_out)) * 100.0 if world_out > 0.0 else 0.0
		var mkt_d: Dictionary = sim.goods.get(gk, {})
		var base_price: float = float(g_spec.get("base", 20.0))
		var cur_price: float = float(mkt_d.get("price", base_price))
		var change_pct: float = ((cur_price / maxf(1.0, base_price)) - 1.0) * 100.0
		rows.append({
			"good": gk,
			"name": str(g_spec.get("name", gk)),
			"category": str(g_spec.get("category", "industrial")),
			"base_price": base_price,
			"player_price": cur_price,
			"price_change_pct": change_pct,
			"world_output": roundf(world_out * 10.0) / 10.0,
			"top_producers": top_list,
			"player_rank": p_rank,
			"player_output": roundf(p_out * 10.0) / 10.0,
			"player_share": roundf(p_share * 10.0) / 10.0,
			"player_prestige": int(p_pts),
			"is_prestige_good": (gk in active_pgs),
		})

	rows.sort_custom(func(a, b):
		var ra: int = int(a.get("player_rank", 0))
		var rb: int = int(b.get("player_rank", 0))
		var ea: int = ra if (ra > 0 and ra <= 3) else 99
		var eb: int = rb if (rb > 0 and rb <= 3) else 99
		if ea != eb:
			return ea < eb
		var wa: float = float(a.get("world_output", 0.0)) * float(a.get("base_price", 20.0))
		var wb: float = float(b.get("world_output", 0.0)) * float(b.get("base_price", 20.0))
		if absf(wa - wb) > 0.1:
			return wa > wb
		return str(a.get("good", "")) < str(b.get("good", ""))
	)

	return {
		"rows": rows,
		"player_top1_count": top1_cnt,
		"player_top3_count": top3_cnt,
		"player_prod_prestige": int(roundf(total_player_pts)),
		"total_goods": rows.size(),
	}
