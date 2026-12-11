extends RefCounted
class_name FinanceEngine

const Data = preload("res://scripts/game_data.gd")

const MARKET_HISTORY_CAP := 5200
const EXCHANGE_FOUND_TREASURY := 180000.0
const EXCHANGE_FOUND_AUTHORITY := 25.0


static func _good_fulfill(sim, gid: String) -> float:
	if sim.good_fulfillment is Dictionary and sim.good_fulfillment.has(gid):
		return clampf(float(sim.good_fulfillment.get(gid, 1.0)), 0.0, 1.0)
	var sev: float = float(sim.goods.get(gid, {}).get("shortage", 0.0))
	return clampf(1.0 - sev, 0.0, 1.0)


static func _good_price_ratio(sim, gid: String) -> float:
	var base_p: float = maxf(1.0, float(Data.GOODS.get(gid, {}).get("base", 20.0)))
	var wp: float = float(sim.world_prices.get(gid, base_p))
	var gp: float = float(sim.goods.get(gid, {}).get("price", wp))
	return clampf((gp * 0.45 + wp * 0.55) / base_p, 0.40, 2.25)


static func _region_pop_m(sim, rid: String) -> float:
	var live_v: Variant = sim.region_pops.get(rid, null)
	if live_v is Dictionary and live_v.has("pop_m"):
		return maxf(0.01, float(live_v.get("pop_m", 0.01)))
	return maxf(0.01, float(sim.regions_meta.get(rid, {}).get("population", 0.4)))


static func _country_gdp_m(sim, cid: String) -> float:
	if cid == sim.player:
		var live_g: float = float(sim.gdp) / 1000000.0
		if live_g > 0.05:
			return live_g
	return maxf(0.05, float(sim.countries.get(cid, {}).get("gdp", 2.0)))


static func _country_literacy(sim, cid: String) -> float:
	if cid == sim.player:
		var lit_pct: float = float(sim.literacy)
		if lit_pct > 1.0:
			lit_pct *= 0.01
		return clampf(lit_pct, 0.0, 1.0)
	var cm: Dictionary = sim.countries.get(cid, {})
	if cm.has("literacy"):
		return clampf(float(cm.get("literacy", 0.25)), 0.0, 1.0)
	var tt: int = int(cm.get("tech_tier", 3))
	return 0.55 if tt <= 1 else (0.36 if tt == 2 else 0.18)


static func _country_capital_region(sim, cid: String) -> String:
	if cid == sim.player:
		return str(sim.capital_region())
	var cap_d: String = str(Data.CAPITAL_REGIONS.get(cid, ""))
	if cap_d != "" and str(sim.owners.get(cap_d, "")) == cid:
		return cap_d
	for rid in sim.owners:
		if str(sim.owners[rid]) == cid:
			return str(rid)
	return ""


static func _is_at_war_with(sim, target_cid: String) -> bool:
	if target_cid == "" or target_cid == sim.player:
		return false
	if sim.conflict == null or sim.conflict.state.is_empty():
		return false
	if str(sim.conflict.state.get("phase", "")) != "war":
		return false
	if str(sim.conflict.state.get("target", "")) == target_cid:
		return true
	return target_cid in sim.play_def_allies


static func _region_has_exchange(sim, rid: String) -> bool:
	for ex_id in sim.stock_exchanges:
		var ex: Dictionary = sim.stock_exchanges[ex_id]
		if str(ex.get("region", "")) == rid:
			return true
	return false


static func country_exchanges(sim, cid: String = "") -> Array[Dictionary]:
	var target: String = cid if cid != "" else str(sim.player)
	var out: Array[Dictionary] = []
	for ex_id in sim.stock_exchanges:
		var ex: Dictionary = sim.stock_exchanges[ex_id]
		var rid: String = str(ex.get("region", ""))
		var owner_c: String = str(sim.owners.get(rid, ex.get("owner", "")))
		if owner_c == target:
			out.append(ex)
	return out


static func _det_noise(seed_int: int, week_num: int, span: float) -> float:
	var x: int = abs(((seed_int * 1103515245 + week_num * 214013 + 12345) ^ (week_num * 1664525 + seed_int * 3571)) & 0x7fffffff)
	var u: float = float(x % 100000) / 100000.0
	return (u * 2.0 - 1.0) * span


static func _det_normal(seed_int: int, week_num: int, salt: int = 0) -> float:
	# Irwin-Hall (n=3) approx N(0, 1) with deterministic aperiodic hashing (zero sine periodicity)
	var s: float = 0.0
	for k in range(3):
		var h: int = abs(((seed_int * 1103515245 + week_num * (214013 + k * 7919) + (salt + k) * 1013904223) ^ ((week_num + 17) * (1664525 + k * 3571))) & 0x7fffffff)
		s += float(h % 100000) / 100000.0
	return (s - 1.5) * 2.0


static func _det_unit(seed_int: int, week_num: int, salt: int) -> float:
	var h: int = abs(((seed_int * 1664525 + week_num * 1013904223 + salt * 7919) ^ (seed_int * 214013 + week_num * 3571)) & 0x7fffffff)
	return float(h % 100000) / 100000.0


static func _active_war_countries(sim) -> Dictionary:
	var out: Dictionary = {}
	if sim.conflict != null and not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war":
		out[str(sim.conflict.state.get("player", sim.player))] = true
		out[str(sim.conflict.state.get("target", ""))] = true
		for al in sim.play_allies:
			out[str(al)] = true
		for dal in sim.play_def_allies:
			out[str(dal)] = true
	if sim.ai_ledgers is Dictionary:
		for aid_w in sim.ai_ledgers:
			var led_w = sim.ai_ledgers[aid_w]
			if not (led_w is Dictionary):
				continue
			var play_w: Dictionary = (led_w as Dictionary).get("diplo", {}).get("play", {})
			if play_w.is_empty() or str(play_w.get("phase", "")) != "war":
				continue
			out[str(aid_w)] = true
			out[str(play_w.get("target", ""))] = true
			for al_a in Array(play_w.get("att_allies", [])):
				out[str(al_a)] = true
			for al_d in Array(play_w.get("def_allies", [])):
				out[str(al_d)] = true
	return out


static func _seed_series(base_val: float, seed_id: String, points: int = 12, pct_jitter: float = 0.025) -> Array:
	var arr: Array = []
	var cur: float = maxf(1.0, base_val)
	var h: int = abs(seed_id.hash())
	for i in range(points):
		var delta: float = _det_noise(h, i - points, pct_jitter)
		cur = maxf(1.0, cur * (1.0 + delta * 0.5))
		arr.append(snappedf(cur, 0.01))
	arr[arr.size() - 1] = snappedf(maxf(1.0, base_val), 0.01)
	return arr


static func init_exchanges_and_markets(sim) -> void:
	sim.stock_exchanges = {}
	sim.ai_companies = {}
	sim.stock_listings = {}
	sim.stock_portfolio = {}
	sim.stock_dividend_income = 0.0
	sim.market_shocks = {
		"war_shock": 0.0,
		"shortage_shock": 0.0,
		"fx_shock": 0.0,
		"global_sentiment": 1.0,
		"active_alerts": [],
		"summary": "1836 伦敦、阿姆斯特丹、巴黎、纽约、维也纳与法兰克福市场开盘平稳",
	}

	for ex_id in Data.STARTING_STOCK_EXCHANGES:
		var spec: Dictionary = Data.STARTING_STOCK_EXCHANGES[ex_id]
		var rid: String = str(spec.get("region", ""))
		var owner_c: String = str(sim.owners.get(rid, spec.get("origin_country", "")))
		var base_idx: float = float(spec.get("index_base", 1000.0))
		sim.stock_exchanges[ex_id] = {
			"id": str(ex_id),
			"name": str(spec.get("name", ex_id)),
			"short_name": str(spec.get("short_name", spec.get("name", ex_id))),
			"region": rid,
			"owner": owner_c,
			"founded_year": int(spec.get("founded_year", 1836)),
			"founded_week": 0,
			"tier": int(spec.get("tier", 1)),
			"open_foreign": bool(spec.get("open_foreign", true)),
			"liquidity": float(spec.get("liquidity", 1.0)),
			"prestige": int(spec.get("prestige", 8)),
			"index": base_idx,
			"prev_index": base_idx,
			"index_history": _seed_series(base_idx, str(ex_id), 12, 0.014),
			"volume_wk": 1200 * int(spec.get("tier", 1)),
			"regime": "expansion",
			"regime_weeks": 0,
			"sentiment": 1.0,
			"volatility": 0.014 if bool(spec.get("open_foreign", true)) else 0.009,
			"ret_ema": 0.0,
			"desc": str(spec.get("desc", "")),
		}

	for ai_id in Data.STARTING_AI_COMPANIES:
		var spec: Dictionary = Data.STARTING_AI_COMPANIES[ai_id]
		var ex_id: String = str(spec.get("exchange", "lse"))
		if not sim.stock_exchanges.has(ex_id):
			continue
		var hq_rid: String = str(spec.get("hq", ""))
		var owner_c: String = str(sim.owners.get(hq_rid, spec.get("country", "")))
		var base_p: float = float(spec.get("base_price", 100.0))
		var total_sh: int = int(spec.get("total_shares", 10000))
		var pub_flt: int = int(spec.get("public_float", 4000))
		var payout_r: float = float(spec.get("payout_ratio", 0.55))
		var goods_arr: Array = spec.get("goods", []).duplicate()
		var sectors_arr: Array = spec.get("sectors", []).duplicate()

		var gdp_m: float = _country_gdp_m(sim, owner_c)
		var gdp_live_ready: bool = (owner_c != sim.player) or (float(sim.gdp) > 1000.0)
		var ann_earnings: float = clampf(base_p * float(total_sh) * 0.055 * clampf(0.8 + gdp_m / 90.0, 0.7, 1.8), 18000.0, 260000.0)
		var net_wk: float = ann_earnings / 52.0
		var div_sh_wk: float = (net_wk * payout_r) / float(maxi(1, total_sh))

		sim.ai_companies[ai_id] = {
			"id": str(ai_id),
			"name": str(spec.get("name", ai_id)),
			"country": owner_c,
			"exchange": ex_id,
			"hq": hq_rid,
			"sectors": sectors_arr,
			"goods": goods_arr,
		}
		var lst_d: Dictionary = {
			"id": str(ai_id),
			"ticker": str(spec.get("ticker", str(ai_id).to_upper())),
			"name": str(spec.get("name", ai_id)),
			"country": owner_c,
			"exchange_id": ex_id,
			"hq": hq_rid,
			"is_player_company": false,
			"company_id": "",
			"sectors": sectors_arr,
			"goods": goods_arr,
			"war_beta": float(spec.get("war_beta", 0.0)),
			"shortage_beta": float(spec.get("shortage_beta", 0.70)),
			"payout_ratio": payout_r,
			"total_shares": total_sh,
			"public_float": pub_flt,
			"state_shares": 0,
			"base_price": base_p,
			"price": base_p,
			"prev_price": base_p,
			"fair_value": base_p,
			"net_profit_wk": net_wk,
			"profit_ema_wk": net_wk,
			"init_gdp_m": (maxf(0.5, gdp_m) if gdp_live_ready else -1.0),
			"prev_gdp_m": (gdp_m if gdp_live_ready else -1.0),
			"book_value_per_share": snappedf(base_p * 0.35, 0.01),
			"ret_ema": 0.0,
			"idio_shock": 0.0,
			"idio_weeks": 0,
			"dividend_per_share_wk": div_sh_wk,
			"dividend_yield_ann": (div_sh_wk * 52.0) / maxf(1.0, base_p),
			"history": _seed_series(base_p, str(ai_id), 12, 0.022),
			"ipo_week": 0,
			"desc": str(spec.get("desc", "")),
		}
		var init_outl: Dictionary = compute_listing_outlook(sim, str(ai_id), lst_d, {}, false)
		lst_d["expected_growth_ann"] = float(init_outl.get("expected_growth_ann", 0.02))
		lst_d["forward_pe"] = float(init_outl.get("forward_pe", 11.5))
		lst_d["outlook_score"] = float(init_outl.get("outlook_score", 0.1))
		lst_d["outlook_rating"] = str(init_outl.get("outlook_rating", "中性观望"))
		lst_d["outlook_reason"] = str(init_outl.get("outlook_reason", ""))
		sim.stock_listings[ai_id] = lst_d


static func max_companies_for(sim, cid: String = "") -> int:
	var target: String = cid if cid != "" else str(sim.player)
	var r_tier: String = str(sim.country_rank_info(target).get("tier", "minor"))
	var base_cap: int = 3 if r_tier == "great" else (2 if r_tier == "major" else 1)
	var gdp_m: float = _country_gdp_m(sim, target)
	if target == sim.player:
		if "banking_law" in sim.passed_laws:
			base_cap += 1
		if "mutual_funds" in sim.completed_tech:
			base_cap += 1
		if "corporate_charters" in sim.completed_tech:
			base_cap += 1
		if gdp_m >= 120.0:
			base_cap += 1
		if gdp_m >= 260.0:
			base_cap += 1
		if gdp_m >= 500.0:
			base_cap += 1
		if sim.active_law_in_group("economic_system") == "traditionalism":
			base_cap = maxi(1, base_cap - 1)
	else:
		var cm: Dictionary = sim.countries.get(target, {})
		var laws_arr: Array = cm.get("laws", [])
		if "banking_law" in laws_arr:
			base_cap += 1
		if int(cm.get("tech_tier", 3)) <= 1 and int(sim.week) >= 1500:
			base_cap += 1
		if gdp_m >= 120.0:
			base_cap += 1
		if "traditionalism" in laws_arr:
			base_cap = maxi(1, base_cap - 1)
	return clampi(base_cap, 1, 9)


static func company_listing_id(sim, company_id: String) -> String:
	for tid in sim.stock_listings:
		var l: Dictionary = sim.stock_listings[tid]
		if bool(l.get("is_player_company", false)) and str(l.get("company_id", "")) == company_id:
			return str(tid)
	return ""


static func player_company_net_profit(sim, company_id: String) -> Dictionary:
	var spec: Dictionary = Data.COMPANIES.get(company_id, {})
	var bid: String = str(spec.get("building", ""))
	var hold: Dictionary = sim.company_holdings.get(company_id, {})
	var owned: int = maxi(0, int(hold.get("owned_levels", 0)))
	var hq_rid: String = str(hold.get("hq", sim.capital_region()))
	var prosp: float = float(sim.company_prosperity.get(company_id, 0.0))
	var charter: String = str(sim.company_charters.get(company_id, ""))

	var total_levels: int = 0
	var profit_sum: float = 0.0
	var eff_weighted: float = 0.0
	if bid != "":
		for rid in sim.buildings:
			if str(sim.owners.get(rid, "")) != sim.player:
				continue
			var lv: int = int(sim.buildings[rid].get(bid, 0))
			if lv <= 0:
				continue
			total_levels += lv
			profit_sum += float(sim.building_profits.get(rid, {}).get(bid, 0.0))
			eff_weighted += float(sim.building_efficiencies.get(rid, {}).get(bid, 1.0)) * float(lv)

	var avg_eff: float = (eff_weighted / float(total_levels)) if total_levels > 0 else 0.0
	var bspec: Dictionary = Data.BUILDINGS.get(bid, {})
	var sector_goods: Array = []
	var gross_per_lvl: float = 0.0
	var cost_per_lvl: float = 0.0
	for gk in bspec.get("out", {}):
		var gks: String = str(gk)
		sector_goods.append(gks)
		var p_g: float = float(sim.goods.get(gks, {}).get("price", Data.GOODS.get(gks, {}).get("base", 20.0)))
		gross_per_lvl += float(bspec["out"][gk]) * p_g * avg_eff
	for ik in bspec.get("input", {}):
		var iks: String = str(ik)
		if not (iks in sector_goods):
			sector_goods.append(iks)
		var p_i: float = float(sim.goods.get(iks, {}).get("price", Data.GOODS.get(iks, {}).get("base", 20.0)))
		cost_per_lvl += float(bspec["input"][ik]) * p_i * avg_eff

	var share_ratio: float = clampf(float(owned) / float(maxi(1, total_levels)), 0.0, 1.0) if (owned > 0 and total_levels > 0) else 0.0
	var gross_rev_wk: float = gross_per_lvl * float(owned)
	var est_op_cost_wk: float = cost_per_lvl * float(owned) + float(owned) * 180.0
	var base_net_wk: float = profit_sum * share_ratio if total_levels > 0 else 0.0
	if bid in ["trade_center", "port", "rail", "financial_district"] and owned > 0 and avg_eff > 0.20:
		var comm_per_lvl: float = clampf(float(sim.trade_used) * 1.35, 180.0, 950.0) if bid == "trade_center" else 280.0
		gross_rev_wk = maxf(gross_rev_wk, float(owned) * comm_per_lvl * avg_eff)
		if base_net_wk <= 0.0:
			base_net_wk = gross_rev_wk - est_op_cost_wk
	elif absf(base_net_wk) < 0.01 and owned > 0 and total_levels > 0:
		base_net_wk = gross_rev_wk - est_op_cost_wk

	var charter_mult: float = 1.12 if charter == "monopoly" else (1.06 if charter in ["trade", "industrial", "colonial"] else 1.0)
	var prosp_mult: float = clampf(0.88 + (prosp / 100.0) * 0.28, 0.72, 1.28)
	var net_profit_wk: float = base_net_wk * charter_mult * prosp_mult
	var payout_ratio: float = 0.55
	var dividend_wk: float = maxf(0.0, net_profit_wk * payout_ratio)
	var listed_tid: String = company_listing_id(sim, company_id)

	return {
		"company_id": company_id,
		"bid": bid,
		"hq": hq_rid,
		"owned_levels": owned,
		"total_levels": total_levels,
		"eff": avg_eff,
		"prosperity": prosp,
		"gross_rev_wk": gross_rev_wk,
		"op_cost_wk": maxf(0.0, gross_rev_wk - net_profit_wk) if gross_rev_wk > net_profit_wk else est_op_cost_wk,
		"net_profit_wk": net_profit_wk,
		"dividend_wk": dividend_wk,
		"payout_ratio": payout_ratio,
		"charter": charter,
		"goods": sector_goods,
		"listed_ticker": listed_tid,
	}


static func can_found_exchange(sim, rid: String, cid: String = "") -> Dictionary:
	var target: String = cid if cid != "" else str(sim.player)
	var is_p: bool = (target == sim.player)
	var checks: Array[Dictionary] = []
	var reasons: Array[String] = []

	var owner_ok: bool = sim.regions_meta.has(rid) and str(sim.owners.get(rid, "")) == target
	checks.append({"label": "目标州归属本国统治", "ok": owner_ok, "detail": str(sim.regions_meta.get(rid, {}).get("name", rid))})
	if not owner_ok:
		reasons.append("目标地区不属于本国。")

	var not_dup: bool = not _region_has_exchange(sim, rid)
	checks.append({"label": "该州尚未设立证券交易所", "ok": not_dup, "detail": "一州仅限一所交易所"})
	if not not_dup:
		reasons.append("该州已存在证券交易所。")

	var owned_ex_arr: Array[Dictionary] = country_exchanges(sim, target)
	var ex_n: int = owned_ex_arr.size()
	var gdp_m: float = _country_gdp_m(sim, target)
	var tech_cb: bool = ("central_banking" in sim.completed_tech) if is_p else false
	var tech_mf: bool = ("mutual_funds" in sim.completed_tech) if is_p else false
	var cap_ok: bool = (ex_n == 0) or (ex_n == 1 and gdp_m >= 100.0 and tech_cb and tech_mf) or (ex_n == 2 and gdp_m >= 260.0 and tech_cb and tech_mf)
	checks.append({
		"label": "本国交易所配额（首家/£100M双枢/£260M三枢）",
		"ok": cap_ok,
		"detail": "现有 %d 所 · GDP £%.1fM" % [ex_n, gdp_m],
	})
	if not cap_ok:
		if ex_n >= 3:
			reasons.append("单一国家最多设立 3 所全国性证券交易所。")
		elif ex_n == 2:
			reasons.append("设立第 3 所证券交易所须 GDP≥£260M 且完成《中央银行体制》与《互助储蓄与投资银行》。")
		else:
			reasons.append("设立第 2 所证券交易所须 GDP≥£100M 且完成《中央银行体制》与《互助储蓄与投资银行》。")

	var rank_tier: String = str(sim.country_rank_info(target).get("tier", "minor"))
	var rank_ok: bool = (rank_tier in ["great", "major"]) or gdp_m >= 25.0
	checks.append({
		"label": "国际地位（列强/主要强权 或 GDP≥£25M）",
		"ok": rank_ok,
		"detail": "%s · £%.1fM" % [str(sim.country_rank_info(target).get("label", rank_tier)), gdp_m],
	})
	if not rank_ok:
		reasons.append("须达到列强/主要强权地位或经济总量 ≥ £25M。")

	var has_se: bool = ("stock_exchange" in sim.completed_tech) if is_p else true
	var has_bk: bool = ("banking" in sim.completed_tech) if is_p else true
	var tech_ok: bool = has_se and has_bk
	checks.append({
		"label": "金融科技：《证券交易所》+《近代商业银行》",
		"ok": tech_ok,
		"detail": ("已齐备" if tech_ok else "尚缺对应时代金融科技"),
	})
	if not tech_ok:
		reasons.append("必须研发《证券交易所》与《近代商业银行》。")

	var has_blaw: bool = ("banking_law" in sim.passed_laws) if is_p else ("banking_law" in sim.countries.get(target, {}).get("laws", []))
	var econ_law: String = sim.active_law_in_group("economic_system") if is_p else ""
	var trade_law: String = sim.active_law_in_group("trade_policy") if is_p else ""
	var law_ok: bool = has_blaw and econ_law != "traditionalism" and trade_law != "isolationism"
	checks.append({
		"label": "金融商法：《股份有限法》且非传统农本/闭关",
		"ok": law_ok,
		"detail": ("《股份有限法》生效" if has_blaw else "需颁布《股份有限法》"),
	})
	if not law_ok:
		reasons.append("须颁布《股份有限法》，且不得实行《传统农本经济》或《闭关锁国》。")

	var fd_lv: int = int(sim.buildings.get(rid, {}).get("financial_district", 0)) if is_p else int(sim.regions_meta.get(rid, {}).get("starting_buildings", {}).get("financial_district", 0))
	var pop_m: float = _region_pop_m(sim, rid)
	var is_cap: bool = (rid == _country_capital_region(sim, target))
	var pop_req: float = 0.5 if is_cap else 1.0
	var lit_v: float = _country_literacy(sim, target)
	var urban_ok: bool = (fd_lv >= 2) and (pop_m >= pop_req) and (lit_v >= 0.35)
	checks.append({
		"label": "州基础设施（金融街区≥2 · 人口≥%.1fM · 识字率≥35%%）" % pop_req,
		"ok": urban_ok,
		"detail": "金融街区 %d 级 · 人口 %.2fM · 识字 %.0f%%" % [fd_lv, pop_m, lit_v * 100.0],
	})
	if not urban_ok:
		reasons.append("该州需建成 ≥2 级金融交易所、达到城镇人口门槛且全国识字率 ≥ 35%。")

	var res_ok: bool = true
	if is_p:
		res_ok = (float(sim.treasury) >= EXCHANGE_FOUND_TREASURY) and (float(sim.authority) >= EXCHANGE_FOUND_AUTHORITY)
		checks.append({
			"label": "设立资本：国库 £180,000 + 国家权威 25",
			"ok": res_ok,
			"detail": "国库 £%s · 权威 %.0f" % [String.num(float(sim.treasury), 0), float(sim.authority)],
		})
		if not res_ok:
			reasons.append("国库不足 £180,000 或国家权威低于 25。")

	return {
		"ok": owner_ok and not_dup and cap_ok and rank_ok and tech_ok and law_ok and urban_ok and res_ok,
		"reasons": reasons,
		"checks": checks,
		"cost_treasury": EXCHANGE_FOUND_TREASURY,
		"cost_authority": EXCHANGE_FOUND_AUTHORITY,
	}


static func found_exchange(sim, rid: String) -> bool:
	sim.last_error = ""
	var chk: Dictionary = can_found_exchange(sim, rid, sim.player)
	if not bool(chk.get("ok", false)):
		var rs: Array = chk.get("reasons", [])
		sim.last_error = str(rs[0]) if not rs.is_empty() else "尚不满足设立全国证券交易所的严格条件。"
		return false
	sim.treasury -= EXCHANGE_FOUND_TREASURY
	sim.authority -= EXCHANGE_FOUND_AUTHORITY

	var rm: Dictionary = sim.regions_meta.get(rid, {})
	var cname: String = str(rm.get("city", rm.get("name", rid)))
	var slug: String = rid.to_lower().replace("state_", "").replace("__", "_")
	var ex_id: String = "ex_" + slug
	if sim.stock_exchanges.has(ex_id):
		ex_id += "_%d" % int(sim.week)

	var fd_lv: int = int(sim.buildings.get(rid, {}).get("financial_district", 2))
	var open_f: bool = sim.active_law_in_group("trade_policy") != "isolationism"
	var liq: float = clampf(0.95 + float(fd_lv) * 0.06, 0.90, 1.50)
	var cur_yr: int = 1836 + int(int(sim.week) / 52)
	sim.stock_exchanges[ex_id] = {
		"id": ex_id,
		"name": "%s证券交易所" % cname,
		"short_name": "%s交易所" % cname,
		"region": rid,
		"owner": str(sim.player),
		"founded_year": cur_yr,
		"founded_week": int(sim.week),
		"tier": 2,
		"open_foreign": open_f,
		"liquidity": liq,
		"prestige": 12,
		"index": 1000.0,
		"prev_index": 1000.0,
		"index_history": [1000.0],
		"volume_wk": 1500,
		"regime": "expansion",
		"regime_weeks": 0,
		"sentiment": 1.0,
		"volatility": 0.015 if open_f else 0.010,
		"ret_ema": 0.0,
		"desc": "经《股份有限法》授权于%s正式设立的近代股份证券交易所，可承销本国与合格国际企业 IPO。" % str(rm.get("name", cname)),
	}
	sim.log_entry("设立证券交易所", "耗资 £180,000 与 25 权威在%s（%s）正式开市《%s证券交易所》！" % [str(rm.get("name", rid)), sim.country_name(sim.player), cname])
	sim.recalculate(false, false)
	return true


static func toggle_exchange_foreign_open(sim, ex_id: String) -> bool:
	sim.last_error = ""
	if not sim.stock_exchanges.has(ex_id):
		sim.last_error = "未找到该证券交易所。"
		return false
	var ex: Dictionary = sim.stock_exchanges[ex_id]
	var rid: String = str(ex.get("region", ""))
	var owner_c: String = str(sim.owners.get(rid, ex.get("owner", "")))
	if owner_c != sim.player:
		sim.last_error = "仅有主权国家能变更本国领土内交易所的外资准入政策。"
		return false
	if sim.authority < 5.0:
		sim.last_error = "调整交易所外资准入法令需要 5 权威。"
		return false
	sim.authority -= 5.0
	var new_open: bool = not bool(ex.get("open_foreign", true))
	ex["open_foreign"] = new_open
	var base_liq: float = 0.88 + float(int(ex.get("tier", 1))) * 0.14
	ex["liquidity"] = base_liq * (1.16 if new_open else 0.86)
	sim.stock_exchanges[ex_id] = ex
	sim.log_entry(
		"交易所外资政策调整",
		"【%s】现已%s。" % [str(ex.get("name", ex_id)), ("向国际投资者与外国企业挂牌开放（流动性上升，外盘传导增强）" if new_open else "关闭外资通道，仅限本国投资者交易（风险隔离）")]
	)
	sim.recalculate(false, false)
	return true


static func eligible_ipo_exchanges(sim, cid: String = "") -> Array[Dictionary]:
	var target: String = cid if cid != "" else str(sim.player)
	var out: Array[Dictionary] = []
	for ex_id in sim.stock_exchanges:
		var ex: Dictionary = sim.stock_exchanges[ex_id]
		var rid: String = str(ex.get("region", ""))
		var owner_c: String = str(sim.owners.get(rid, ex.get("owner", "")))
		var is_dom: bool = (owner_c == target)
		if not is_dom:
			if not bool(ex.get("open_foreign", false)):
				continue
			if target == sim.player:
				if _is_at_war_with(sim, owner_c) or (owner_c in sim.embargoes):
					continue
		out.append({
			"id": str(ex_id),
			"name": str(ex.get("name", ex_id)),
			"short_name": str(ex.get("short_name", ex_id)),
			"owner": owner_c,
			"domestic": is_dom,
			"liquidity": float(ex.get("liquidity", 1.0)),
			"open_foreign": bool(ex.get("open_foreign", false)),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a["domestic"]) != bool(b["domestic"]):
			return bool(a["domestic"])
		return float(a["liquidity"]) > float(b["liquidity"])
	)
	return out


static func can_ipo_company(sim, company_id: String, ex_id: String = "") -> Dictionary:
	if not (company_id in sim.companies):
		return {"ok": false, "reason": "必须先设立该特许公司。", "exchange_id": ""}
	if company_listing_id(sim, company_id) != "":
		return {"ok": false, "reason": "该公司已在证券交易所完成 IPO 挂牌。", "exchange_id": ""}
	var hold: Dictionary = sim.company_holdings.get(company_id, {})
	var owned: int = int(hold.get("owned_levels", 0))
	if owned < 3:
		return {"ok": false, "reason": "公司需至少控股 3 级对应产业建筑（当前 %d 级）方可申请 IPO。" % owned, "exchange_id": ""}
	var prosp: float = float(sim.company_prosperity.get(company_id, 0.0))
	if prosp < 45.0:
		return {"ok": false, "reason": "公司繁荣度需达到 45%% 以上（当前 %.0f%%）方可公开发行股票。" % prosp, "exchange_id": ""}
	var inst_ok: bool = ("banking_law" in sim.passed_laws) or ("stock_exchange" in sim.completed_tech) or ("joint_stock_companies" in sim.completed_tech)
	if not inst_ok:
		return {"ok": false, "reason": "需颁布《股份有限法》或掌握《证券交易所》/《股份公司》科技。", "exchange_id": ""}

	var elig: Array[Dictionary] = eligible_ipo_exchanges(sim, sim.player)
	if elig.is_empty():
		return {"ok": false, "reason": "当前无本国交易所或对外开放的非敌对国际交易所可挂牌。", "exchange_id": ""}
	var chosen: String = ex_id
	if chosen == "":
		chosen = str(elig[0].get("id", ""))
	else:
		var found := false
		for ed in elig:
			if str(ed.get("id", "")) == chosen:
				found = true
				break
		if not found:
			return {"ok": false, "reason": "所选交易所尚未向本国企业开放上市通道。", "exchange_id": ""}
	return {"ok": true, "reason": "", "exchange_id": chosen}


static func ipo_company(sim, company_id: String, ex_id: String = "") -> bool:
	sim.last_error = ""
	var chk: Dictionary = can_ipo_company(sim, company_id, ex_id)
	if not bool(chk.get("ok", false)):
		sim.last_error = str(chk.get("reason", "无法办理公司 IPO。"))
		return false
	var chosen_ex: String = str(chk.get("exchange_id", ""))
	var ex: Dictionary = sim.stock_exchanges.get(chosen_ex, {})
	var spec: Dictionary = Data.COMPANIES.get(company_id, {})
	var prof: Dictionary = player_company_net_profit(sim, company_id)
	var owned: int = maxi(1, int(prof.get("owned_levels", 3)))
	var prosp: float = float(prof.get("prosperity", 50.0))
	var net_wk: float = float(prof.get("net_profit_wk", 0.0))
	var ann_net: float = maxf(0.0, net_wk * 52.0)

	var liq: float = clampf(float(ex.get("liquidity", 1.0)), 0.8, 1.5)
	var book_val: float = float(owned) * 14000.0 * (0.75 + prosp / 150.0)
	var equity_val: float = maxf(25000.0, (book_val + ann_net * 6.5) * (0.90 + liq * 0.15))
	var total_sh: int = 10000
	var pub_flt: int = 4000
	var share_p: float = clampf(equity_val / float(total_sh), 12.0, 2500.0)
	var net_proceeds: float = share_p * float(pub_flt) * 0.45
	var pool_gain: float = snappedf(net_proceeds * 0.80, 1.0)
	var stamp_tax: float = snappedf(net_proceeds * 0.20, 1.0)
	sim.investment_pool += pool_gain
	sim.treasury += stamp_tax

	var ex_suf: String = chosen_ex.substr(0, 1).to_upper()
	var c_abbr: String = company_id.replace("_", "").substr(0, 3).to_upper()
	var tid: String = "ipo_" + company_id
	var ticker: String = "%s.%s" % [c_abbr, ex_suf]
	var bid: String = str(spec.get("building", ""))
	var war_b: float = 0.35 if bid in ["arms", "artillery_factory", "ammunition_factory", "shipyard", "steel"] else (-0.15 if bid in ["textile", "vineyard", "furniture_workshop", "porcelain_kiln"] else 0.10)
	var div_sh_wk: float = float(prof.get("dividend_wk", 0.0)) / float(total_sh)

	var ipo_rec: Dictionary = {
		"id": tid,
		"ticker": ticker,
		"name": str(spec.get("name", company_id)),
		"country": str(sim.player),
		"exchange_id": chosen_ex,
		"hq": str(prof.get("hq", sim.capital_region())),
		"is_player_company": true,
		"company_id": company_id,
		"sectors": [bid] if bid != "" else [],
		"goods": prof.get("goods", []).duplicate(),
		"war_beta": war_b,
		"shortage_beta": 0.80,
		"payout_ratio": float(prof.get("payout_ratio", 0.55)),
		"total_shares": total_sh,
		"public_float": pub_flt,
		"state_shares": 0,
		"base_price": snappedf(share_p, 0.01),
		"price": snappedf(share_p, 0.01),
		"prev_price": snappedf(share_p, 0.01),
		"fair_value": snappedf(share_p, 0.01),
		"net_profit_wk": net_wk,
		"profit_ema_wk": net_wk,
		"prev_prosperity": float(prof.get("prosperity", sim.company_prosperity.get(company_id, 50.0))),
		"dividend_per_share_wk": div_sh_wk,
		"dividend_yield_ann": (div_sh_wk * 52.0) / maxf(1.0, share_p),
		"history": _seed_series(share_p, tid, 8, 0.012),
		"ipo_week": int(sim.week),
		"desc": "%s于【%s】公开发行股票挂牌，募资直接充实国内产业投资池。" % [str(spec.get("name", company_id)), str(ex.get("name", chosen_ex))],
	}
	var ipo_war: bool = (sim.conflict != null and not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war")
	var ipo_outl: Dictionary = compute_listing_outlook(sim, tid, ipo_rec, prof, ipo_war)
	ipo_rec["expected_growth_ann"] = float(ipo_outl.get("expected_growth_ann", 0.05))
	ipo_rec["forward_pe"] = float(ipo_outl.get("forward_pe", 12.0))
	ipo_rec["outlook_score"] = float(ipo_outl.get("outlook_score", 0.2))
	ipo_rec["outlook_rating"] = str(ipo_outl.get("outlook_rating", "乐观增持"))
	ipo_rec["outlook_reason"] = str(ipo_outl.get("outlook_reason", ""))
	sim.stock_listings[tid] = ipo_rec
	sim.log_entry("公司 IPO 挂牌", "【%s】（代码 %s）在%s成功 IPO 上市！首日发行价 £%.2f，私人投资池获注资 £%s，国库实收印花税 £%s。" % [
		str(spec.get("name", company_id)),
		ticker,
		str(ex.get("name", chosen_ex)),
		share_p,
		String.num(pool_gain, 0),
		String.num(stamp_tax, 0),
	])
	sim.recalculate(false, false)
	return true


static func can_trade_stock(sim, ticker: String, delta_shares: int) -> Dictionary:
	if delta_shares == 0:
		return {"ok": false, "reason": "交易股数不可为零。", "fee_rate": 0.005, "total_cost": 0.0}
	if not sim.stock_listings.has(ticker):
		return {"ok": false, "reason": "未找到该证券代码。", "fee_rate": 0.005, "total_cost": 0.0}
	var l: Dictionary = sim.stock_listings[ticker]
	var ex_id: String = str(l.get("exchange_id", ""))
	var ex: Dictionary = sim.stock_exchanges.get(ex_id, {})
	if ex.is_empty():
		return {"ok": false, "reason": "对应证券交易所已关闭或无效。", "fee_rate": 0.005, "total_cost": 0.0}
	var ex_owner: String = str(sim.owners.get(str(ex.get("region", "")), ex.get("owner", "")))
	var is_dom: bool = (ex_owner == sim.player)

	if not is_dom:
		if sim.active_law_in_group("trade_policy") == "isolationism":
			return {"ok": false, "reason": "《闭关锁国》法令禁止参与境外证券交易。", "fee_rate": 0.012, "total_cost": 0.0}
		if not bool(ex.get("open_foreign", false)):
			return {"ok": false, "reason": "【%s】现行关闭外资通道，仅限东道国（%s）投资者买卖。" % [str(ex.get("name", ex_id)), sim.country_name(ex_owner)], "fee_rate": 0.012, "total_cost": 0.0}
		if _is_at_war_with(sim, ex_owner) or (ex_owner in sim.embargoes):
			return {"ok": false, "reason": "与东道国处于交战或禁运状态，境外证券清算已冻结。", "fee_rate": 0.012, "total_cost": 0.0}

	var fee_rate: float = 0.005 if is_dom else (0.008 if (ex_owner in sim.trade_pacts or ex_owner in sim.investment_rights or sim.suzerain_id(ex_owner) == sim.player) else 0.012)
	var price: float = maxf(1.0, float(l.get("price", 10.0)))
	var held: int = int(sim.stock_portfolio.get(ticker, {}).get("shares", 0))
	var pub_flt: int = int(l.get("public_float", 4000))

	if delta_shares > 0:
		if held + delta_shares > pub_flt:
			return {"ok": false, "reason": "主权持股上限不得超过流通股本 %d 股（已持 %d 股）。" % [pub_flt, held], "fee_rate": fee_rate, "total_cost": 0.0}
		var gross: float = price * float(delta_shares)
		var total_cost: float = gross * (1.0 + fee_rate)
		if float(sim.treasury) < total_cost:
			return {"ok": false, "reason": "国库现金不足以支付买股价款与佣金（需 £%s）。" % String.num(total_cost, 0), "fee_rate": fee_rate, "total_cost": total_cost}
		return {"ok": true, "reason": "", "fee_rate": fee_rate, "total_cost": total_cost}
	else:
		var sell_n: int = -delta_shares
		if held < sell_n:
			return {"ok": false, "reason": "持仓不足（现持有 %d 股）。" % held, "fee_rate": fee_rate, "total_cost": 0.0}
		var proceeds: float = price * float(sell_n) * (1.0 - fee_rate)
		return {"ok": true, "reason": "", "fee_rate": fee_rate, "total_cost": -proceeds}


static func buy_stock(sim, ticker: String, shares: int) -> bool:
	sim.last_error = ""
	if shares <= 0:
		sim.last_error = "买入股数必须为正整数。"
		return false
	var chk: Dictionary = can_trade_stock(sim, ticker, shares)
	if not bool(chk.get("ok", false)):
		sim.last_error = str(chk.get("reason", "买股委托被拒。"))
		return false
	var l: Dictionary = sim.stock_listings[ticker]
	var price: float = maxf(1.0, float(l.get("price", 10.0)))
	var total_cost: float = float(chk.get("total_cost", price * float(shares)))
	sim.treasury -= total_cost

	var pos: Dictionary = sim.stock_portfolio.get(ticker, {"shares": 0, "avg_cost": price, "invested": 0.0})
	var old_sh: int = int(pos.get("shares", 0))
	var old_inv: float = float(pos.get("invested", 0.0))
	var new_sh: int = old_sh + shares
	var new_inv: float = old_inv + total_cost
	pos["shares"] = new_sh
	pos["invested"] = new_inv
	pos["avg_cost"] = new_inv / float(maxi(1, new_sh))
	sim.stock_portfolio[ticker] = pos

	l["state_shares"] = new_sh
	var impact: float = clampf(float(shares) / float(maxi(1000, int(l.get("public_float", 4000)))) * 0.03, 0.0, 0.04)
	l["price"] = snappedf(clampf(price * (1.0 + impact), 5.0, 9999.0), 0.01)
	sim.stock_listings[ticker] = l
	var ex_id: String = str(l.get("exchange_id", ""))
	if sim.stock_exchanges.has(ex_id):
		sim.stock_exchanges[ex_id]["volume_wk"] = int(sim.stock_exchanges[ex_id].get("volume_wk", 0)) + shares

	sim.log_entry("主权证券买入", "以 £%.2f/股 买入【%s】(%s) %d 股，共计花费 £%s。" % [price, str(l.get("name", ticker)), str(l.get("ticker", ticker)), shares, String.num(total_cost, 0)])
	sim.recalculate(false, false)
	return true


static func sell_stock(sim, ticker: String, shares: int) -> bool:
	sim.last_error = ""
	if shares <= 0:
		sim.last_error = "卖出股数必须为正整数。"
		return false
	var chk: Dictionary = can_trade_stock(sim, ticker, -shares)
	if not bool(chk.get("ok", false)):
		sim.last_error = str(chk.get("reason", "卖股委托被拒。"))
		return false
	var l: Dictionary = sim.stock_listings[ticker]
	var price: float = maxf(1.0, float(l.get("price", 10.0)))
	var proceeds: float = -float(chk.get("total_cost", -price * float(shares)))
	sim.treasury += proceeds

	var pos: Dictionary = sim.stock_portfolio.get(ticker, {})
	var old_sh: int = int(pos.get("shares", 0))
	var new_sh: int = maxi(0, old_sh - shares)
	if new_sh == 0:
		sim.stock_portfolio.erase(ticker)
	else:
		var remain_ratio: float = float(new_sh) / float(maxi(1, old_sh))
		pos["shares"] = new_sh
		pos["invested"] = float(pos.get("invested", 0.0)) * remain_ratio
		sim.stock_portfolio[ticker] = pos

	l["state_shares"] = new_sh
	var impact: float = clampf(float(shares) / float(maxi(1000, int(l.get("public_float", 4000)))) * 0.03, 0.0, 0.04)
	l["price"] = snappedf(clampf(price * (1.0 - impact), 5.0, 9999.0), 0.01)
	sim.stock_listings[ticker] = l
	var ex_id: String = str(l.get("exchange_id", ""))
	if sim.stock_exchanges.has(ex_id):
		sim.stock_exchanges[ex_id]["volume_wk"] = int(sim.stock_exchanges[ex_id].get("volume_wk", 0)) + shares

	sim.log_entry("主权证券减持", "以 £%.2f/股 卖出【%s】(%s) %d 股，国库实收 £%s。" % [price, str(l.get("name", ticker)), str(l.get("ticker", ticker)), shares, String.num(proceeds, 0)])
	sim.recalculate(false, false)
	return true


static func disband_company(sim, company_id: String) -> bool:
	sim.last_error = ""
	if not (company_id in sim.companies):
		sim.last_error = "未找到该公司。"
		return false
	var c_name: String = str(Data.COMPANIES.get(company_id, {}).get("name", company_id))
	var tid: String = company_listing_id(sim, company_id)
	if tid != "" and sim.stock_listings.has(tid):
		var l: Dictionary = sim.stock_listings[tid]
		var pos: Dictionary = sim.stock_portfolio.get(tid, {})
		var sh: int = int(pos.get("shares", 0))
		if sh > 0:
			var refund: float = float(sh) * float(l.get("price", 10.0)) * 0.90
			sim.treasury += refund
			sim.stock_portfolio.erase(tid)
		sim.stock_listings.erase(tid)
	sim.companies.erase(company_id)
	sim.company_holdings.erase(company_id)
	sim.company_prosperity.erase(company_id)
	var cph_v = sim.get("company_prosperity_history")
	if cph_v is Dictionary:
		cph_v.erase(company_id)
	sim.company_charters.erase(company_id)
	sim.log_entry("解散特许公司", "已依法清算并解散【%s】，释放特许公司名额。" % c_name)
	sim.recalculate(false, false)
	return true


static func _append_history(arr: Array, val: float) -> void:
	arr.append(snappedf(val, 0.01))
	while arr.size() > MARKET_HISTORY_CAP:
		arr.remove_at(0)


static func compute_listing_outlook(sim, tid: String, l: Dictionary, pinfo: Dictionary = {}, war_active: bool = false) -> Dictionary:
	## Forward-looking investor expectations: prices future earnings growth,
	## expansion pipeline (queued construction / investment pool), prosperity & profit momentum,
	## sector supply-demand pricing power, tech/charter moat, and macro/war order book.
	var is_pl: bool = bool(l.get("is_player_company", false))
	var ex_id: String = str(l.get("exchange_id", ""))
	var ex: Dictionary = sim.stock_exchanges.get(ex_id, {})
	var ex_open: bool = bool(ex.get("open_foreign", false))
	var ex_liq: float = clampf(float(ex.get("liquidity", 1.0)), 0.85, 1.35)
	var owner_c: String = str(l.get("country", ex.get("owner", "")))
	var net_wk: float = float(pinfo.get("net_profit_wk", l.get("net_profit_wk", 1000.0)))
	var ema_prev: float = float(l.get("profit_ema_wk", net_wk))
	var earn_mom: float = clampf((net_wk - ema_prev) / maxf(250.0, absf(ema_prev)), -0.35, 0.45)

	var war_b: float = float(l.get("war_beta", 0.0))
	var short_b: float = float(l.get("shortage_beta", 0.70))
	var g_list: Array = pinfo.get("goods", l.get("goods", []))
	var pr_acc: float = 0.0
	var fl_acc: float = 0.0
	for gk in g_list:
		pr_acc += _good_price_ratio(sim, str(gk))
		fl_acc += _good_fulfill(sim, str(gk))
	var n_g: int = maxi(1, g_list.size())
	var avg_pr: float = pr_acc / float(n_g) if not g_list.is_empty() else 1.0
	var avg_fl: float = fl_acc / float(n_g) if not g_list.is_empty() else 1.0

	var drivers: Array[String] = []
	var growth_ann: float = 0.025
	var moat_mult: float = 1.0

	if is_pl:
		var cid_p: String = str(l.get("company_id", ""))
		var bid: String = str(pinfo.get("bid", Data.COMPANIES.get(cid_p, {}).get("building", "")))
		var owned_lv: int = maxi(1, int(pinfo.get("owned_levels", 1)))
		var queued_lv: int = 0
		if bid != "":
			for q_it in sim.queue:
				if str(q_it.get("kind", "build")) != "refit" and str(q_it.get("building", "")) == bid:
					queued_lv += 1
		var hold: Dictionary = sim.company_holdings.get(cid_p, {})
		var exp_fund: float = float(hold.get("expansion_fund", 0.0))
		var b_cost: float = maxf(2000.0, float(Data.BUILDINGS.get(bid, {}).get("cost", 8500.0)))
		var exp_prog: float = clampf(exp_fund / b_cost, 0.0, 1.0)
		var pipe_boost: float = clampf(float(queued_lv) * 0.055 / sqrt(float(owned_lv)), 0.0, 0.22) + exp_prog * 0.045
		growth_ann += pipe_boost
		if queued_lv >= 1:
			drivers.append("在建扩产+%d级" % queued_lv)
		elif exp_prog >= 0.55:
			drivers.append("自主扩建蓄能%.0f%%" % (exp_prog * 100.0))

		var prosp: float = float(pinfo.get("prosperity", sim.company_prosperity.get(cid_p, 50.0)))
		var prev_prosp: float = float(l.get("prev_prosperity", prosp))
		var prosp_delta: float = prosp - prev_prosp
		var prosp_boost: float = clampf((prosp - 45.0) * 0.0018 + prosp_delta * 0.015, -0.09, 0.14)
		growth_ann += prosp_boost
		if prosp >= 85.0:
			moat_mult *= 1.12
			drivers.append("名牌精品溢价")
		elif prosp_delta >= 0.6:
			drivers.append("繁荣度上行")
		elif prosp < 25.0:
			drivers.append("繁荣度偏弱")

		var charter: String = str(pinfo.get("charter", sim.company_charters.get(cid_p, "")))
		if charter == "monopoly":
			moat_mult *= 1.18
			growth_ann += 0.035
			drivers.append("皇家专营护城河")
		elif charter == "industrial":
			moat_mult *= 1.12
			growth_ann += 0.030
			drivers.append("工业垄断特许")
		elif charter in ["trade", "colonial"]:
			moat_mult *= 1.08
			growth_ann += 0.020
			drivers.append("跨境特许扩张")

		var tech_hits: int = 0
		for tk in ["mechanization", "railways", "bessemer", "electricity", "stock_exchange", "mutual_funds", "conveyor_assembly"]:
			if tk in sim.completed_tech:
				tech_hits += 1
		if tech_hits >= 2:
			growth_ann += minf(0.06, float(tech_hits) * 0.012)
			if drivers.size() < 3:
				drivers.append("近代技术红利")

		if float(sim.investment_pool) >= 80000.0:
			growth_ann += 0.025
		if float(pinfo.get("eff", 1.0)) < 0.72:
			growth_ann -= (0.75 - float(pinfo.get("eff", 1.0))) * 0.30
			drivers.append("开工不足承压")
	else:
		var gdp_m: float = _country_gdp_m(sim, owner_c)
		var prev_gdp_m: float = float(l.get("prev_gdp_m", gdp_m))
		var gdp_trend: float = clampf((gdp_m - prev_gdp_m) / maxf(1.0, prev_gdp_m) * 26.0, -0.10, 0.14)
		var cmeta: Dictionary = sim.countries.get(owner_c, {})
		var tt: int = int(cmeta.get("tech_tier", 3))
		var tech_tail: float = 0.035 if tt <= 1 else (0.018 if tt == 2 else -0.010)
		growth_ann += gdp_trend + tech_tail
		if gdp_trend >= 0.03:
			drivers.append("母国经济扩张")
		elif tt <= 1:
			drivers.append("工业强国技术领先")

	# Shared sector pricing power, physical fulfillment, earnings trend, war & monetary discount
	var price_tail: float = clampf((avg_pr - 1.0) * 0.24, -0.10, 0.12)
	growth_ann += price_tail + earn_mom * 0.28
	if avg_pr >= 1.12:
		drivers.append("产品高景气提价")
	elif avg_pr <= 0.86:
		drivers.append("行业供给过剩压价")

	if avg_fl < 0.88:
		var short_drag: float = (0.90 - avg_fl) * short_b * 0.38
		growth_ann -= short_drag
		drivers.append("原料短缺压制预期")

	if earn_mom >= 0.06:
		drivers.append("盈利加速超预期")
	elif earn_mom <= -0.08:
		drivers.append("盈利环比转弱")

	if war_active:
		var war_exp: float = war_b * 0.16
		growth_ann += war_exp
		if war_b >= 0.15:
			drivers.append("战时军工订单看增")
		elif war_b <= -0.12:
			drivers.append("战时航运外贸承压")

	var inf_r: float = float(sim.inflation_rate)
	var fx_v: float = float(sim.currency_value)
	var discount_mult: float = clampf(1.0 - maxf(0.0, inf_r - 0.025) * 2.4 + (fx_v - 1.0) * 0.16, 0.72, 1.18)
	if inf_r >= 0.05:
		drivers.append("高通胀抬升贴现率")
	if ex_open:
		moat_mult *= 1.08

	growth_ann = clampf(growth_ann, -0.24, 0.42)
	var base_pe: float = (11.0 if is_pl else 11.5) * ex_liq
	var forward_pe: float = clampf(base_pe * (1.0 + growth_ann * 2.15) * moat_mult * discount_mult, 4.5, 28.0)
	var score: float = clampf(growth_ann / 0.22, -1.0, 1.0)
	var rating: String = "中性观望"
	if growth_ann >= 0.14:
		rating = "强力看涨"
	elif growth_ann >= 0.05:
		rating = "乐观增持"
	elif growth_ann <= -0.12:
		rating = "悲观看空"
	elif growth_ann <= -0.04:
		rating = "谨慎减持"

	if drivers.is_empty():
		drivers.append("现金流稳健分红可期")
	elif drivers.size() > 3:
		drivers.resize(3)

	return {
		"expected_growth_ann": snappedf(growth_ann, 0.001),
		"forward_pe": snappedf(forward_pe, 0.1),
		"outlook_score": snappedf(score, 0.01),
		"outlook_rating": rating,
		"outlook_reason": " · ".join(drivers),
	}


static func tick_markets(sim) -> void:
	if sim.stock_exchanges.is_empty():
		init_exchanges_and_markets(sim)

	var wk: int = int(sim.week)
	var war_cids: Dictionary = _active_war_countries(sim)
	var player_war_active: bool = (sim.conflict != null and not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war")
	var global_cycle: float = float(sim.econ_ledger.get("world_macro_cycle", 0.0)) if (sim.econ_ledger is Dictionary) else 0.0

	# 1. Sync exchange sovereignty & update per-exchange market regimes, sentiment & GARCH-like volatility
	var open_ret_sum: float = 0.0
	var open_n: int = 0
	var open_panic_cnt: int = 0
	for ex_id0 in sim.stock_exchanges:
		var ex0: Dictionary = sim.stock_exchanges[ex_id0]
		if bool(ex0.get("open_foreign", false)):
			var h0: Array = ex0.get("index_history", [])
			if h0.size() >= 2:
				var p0: float = maxf(1.0, float(h0[h0.size() - 2]))
				var p1: float = float(h0[h0.size() - 1])
				open_ret_sum += (p1 - p0) / p0
				open_n += 1
			if str(ex0.get("regime", "expansion")) == "panic":
				open_panic_cnt += 1
	var contagion_ret: float = clampf((open_ret_sum / float(maxi(1, open_n))) * 0.42, -0.08, 0.08)

	var key_goods := ["coal", "iron", "steel", "tools", "engines", "paper", "grain", "clothes"]
	var fulf_sum: float = 0.0
	var worst_gid: String = ""
	var worst_fulf: float = 1.0
	for gk in key_goods:
		var fv: float = _good_fulfill(sim, gk)
		fulf_sum += fv
		if fv < worst_fulf:
			worst_fulf = fv
			worst_gid = gk
	var avg_fulf: float = fulf_sum / float(key_goods.size())
	var shortage_shock: float = clampf(-(1.0 - avg_fulf) * 0.42, -0.35, 0.0)
	var fx_shock: float = clampf((float(sim.currency_value) - 1.0) * 0.12 - maxf(0.0, float(sim.inflation_rate) - 0.025) * 1.4, -0.25, 0.18)

	var regime_alerts: Array[String] = []
	var sent_acc: float = 0.0
	var sent_cnt: int = 0
	var any_ex_war: bool = false
	for ex_id in sim.stock_exchanges:
		var ex: Dictionary = sim.stock_exchanges[ex_id]
		var rid: String = str(ex.get("region", ""))
		if rid != "" and sim.owners.has(rid):
			ex["owner"] = str(sim.owners[rid])
		var ex_owner: String = str(ex.get("owner", ""))
		var ex_open: bool = bool(ex.get("open_foreign", false))
		var ex_war: bool = war_cids.has(ex_owner)
		if ex_war:
			any_ex_war = true
		var cur_idx: float = maxf(50.0, float(ex.get("index", 1000.0)))
		ex["prev_index"] = cur_idx

		var ex_h: int = abs(str(ex_id).hash())
		var regime: String = str(ex.get("regime", "expansion"))
		var r_wks: int = int(ex.get("regime_weeks", 0)) + 1
		var ex_sent: float = float(ex.get("sentiment", 1.0))
		var ex_vol: float = float(ex.get("volatility", 0.014 if ex_open else 0.009))
		var ex_ret_ema: float = float(ex.get("ret_ema", 0.0))

		# Host fiscal stress check (sovereign deficit / default pressure)
		var host_stress: float = 0.0
		if ex_owner == sim.player:
			if float(sim.treasury) < -float(sim.credit_limit) * 0.45:
				host_stress += 0.25
			if int(sim.bankruptcy_weeks) > 0:
				host_stress += 0.55
		else:
			var hm: Dictionary = sim.countries.get(ex_owner, {})
			if float(hm.get("treasury", 0.0)) < -float(hm.get("gdp", 1.0)) * 1000000.0 * 0.08:
				host_stress += 0.22

		# Markov regime transitions driven by real macro/war/valuation triggers (irregular non-periodic durations!)
		var u_tr: float = _det_unit(ex_h, wk, 31)
		if regime == "expansion":
			var p_boom: float = 0.012 + maxf(0.0, global_cycle) * 0.06 + (0.010 if ex_sent > 1.08 else 0.0)
			var p_corr: float = 0.008 + (0.045 if ex_war else 0.0) + maxf(0.0, -global_cycle) * 0.05 + host_stress * 0.05 + (0.035 if (ex_open and open_panic_cnt > 0) else 0.0)
			if r_wks >= 10:
				if u_tr < p_corr:
					regime = "panic" if (ex_war or host_stress > 0.35 or (ex_open and open_panic_cnt > 0 and u_tr < p_corr * 0.55)) else "correction"
					r_wks = 0
				elif u_tr > 1.0 - p_boom and not ex_war:
					regime = "boom"
					r_wks = 0
		elif regime == "boom":
			# Overheating mania eventually snaps into correction or sharp panic (railway/credit mania bust)
			var overheat: float = maxf(0.0, ex_sent - 1.22) * 0.28 + float(maxi(0, r_wks - 14)) * 0.004
			var p_bust: float = 0.018 + overheat + (0.09 if ex_war else 0.0) + maxf(0.0, -global_cycle) * 0.08 + host_stress * 0.08
			if r_wks >= 8 and u_tr < p_bust:
				regime = "panic" if (ex_sent > 1.30 or ex_war or u_tr < p_bust * 0.45) else "correction"
				r_wks = 0
			elif r_wks >= 16 and u_tr > 0.96:
				regime = "consolidation"
				r_wks = 0
		elif regime == "panic":
			# Panics are violent & relatively shorter (4-22 weeks), then settle into correction/recovery
			var p_calm: float = 0.06 + float(maxi(0, r_wks - 4)) * 0.015 + maxf(0.0, 0.78 - ex_sent) * 0.25
			if r_wks >= 4 and u_tr < p_calm:
				regime = "correction" if (ex_war or global_cycle < -0.08) else "consolidation"
				r_wks = 0
		elif regime == "correction":
			var p_rec: float = 0.035 + float(maxi(0, r_wks - 8)) * 0.008 + maxf(0.0, global_cycle) * 0.06 - (0.02 if ex_war else 0.0)
			var p_pan: float = 0.008 + (0.03 if ex_war else 0.0) + host_stress * 0.05
			if r_wks >= 6 and u_tr < p_pan:
				regime = "panic"
				r_wks = 0
			elif r_wks >= 6 and u_tr > 1.0 - clampf(p_rec, 0.02, 0.22):
				regime = "expansion"
				r_wks = 0
		else: # consolidation
			var p_exp: float = 0.05 + maxf(0.0, global_cycle) * 0.08
			var p_dip: float = 0.012 + (0.04 if ex_war else 0.0)
			if r_wks >= 6 and u_tr < p_dip:
				regime = "correction"
				r_wks = 0
			elif r_wks >= 6 and u_tr > 1.0 - clampf(p_exp, 0.03, 0.20):
				regime = "expansion"
				r_wks = 0

		var tgt_sent: float = 1.02
		var tgt_vol: float = 0.013 if ex_open else 0.009
		match regime:
			"boom":
				tgt_sent = 1.32 + maxf(0.0, global_cycle) * 0.35
				tgt_vol = 0.024 if ex_open else 0.016
			"panic":
				tgt_sent = 0.68 - host_stress * 0.12
				tgt_vol = 0.044 if ex_open else 0.028
			"correction":
				tgt_sent = 0.86
				tgt_vol = 0.022 if ex_open else 0.015
			"consolidation":
				tgt_sent = 0.99
				tgt_vol = 0.010 if ex_open else 0.007
			_:
				tgt_sent = 1.05 + global_cycle * 0.35
				tgt_vol = 0.014 if ex_open else 0.009
		if ex_war:
			tgt_sent -= 0.08
			tgt_vol += 0.010
		if ex_open:
			tgt_sent += contagion_ret * 1.4
		var z_ex: float = _det_normal(ex_h, wk, 7)
		ex_sent = clampf(lerpf(ex_sent, tgt_sent, 0.09) + z_ex * ex_vol * 0.65, 0.52, 1.68)
		# GARCH-like volatility clustering: large recent moves keep volatility elevated
		ex_vol = clampf(lerpf(ex_vol, tgt_vol, 0.18) + absf(ex_ret_ema) * 0.22, 0.006, 0.068)

		ex["regime"] = regime
		ex["regime_weeks"] = r_wks
		ex["sentiment"] = ex_sent
		ex["volatility"] = ex_vol
		ex["volume_wk"] = int(maxf(400.0, float(ex.get("liquidity", 1.0)) * 1200.0 * (0.85 + ex_vol * 28.0)))
		sim.stock_exchanges[ex_id] = ex
		sent_acc += ex_sent
		sent_cnt += 1
		if regime == "panic" and regime_alerts.size() < 2:
			regime_alerts.append("%s陷入恐慌抛售" % str(ex.get("short_name", ex_id)))
		elif regime == "boom" and ex_sent >= 1.24 and regime_alerts.size() < 2:
			regime_alerts.append("%s出现投机热潮" % str(ex.get("short_name", ex_id)))

	var war_shock: float = -0.14 if player_war_active else (-0.06 if any_ex_war else 0.0)
	var alerts: Array[String] = []
	for ra in regime_alerts:
		alerts.append(ra)
	if player_war_active or any_ex_war:
		alerts.append("战争风险溢价：军工与煤铁股逆势抗跌，外贸及消费板块承压")
	if avg_fulf < 0.88:
		var wname: String = str(Data.GOODS.get(worst_gid, {}).get("name", worst_gid))
		alerts.append("原材料实物短缺冲击（%s满足度 %.0f%%）：实体工厂开工率下行拉低预期分红" % [wname, worst_fulf * 100.0])
	if float(sim.inflation_rate) >= 0.04:
		alerts.append("通胀与汇率折价冲击（年化 %.1f%%）：实际无风险贴现率上行" % (float(sim.inflation_rate) * 100.0))
	if absf(contagion_ret) >= 0.015:
		alerts.append("外资开放市场联动共振（%+.1f%%）" % (contagion_ret * 100.0))
	var sent: float = clampf((sent_acc / float(maxi(1, sent_cnt))) + shortage_shock * 0.35 + fx_shock * 0.25, 0.48, 1.60)
	sim.market_shocks = {
		"war_shock": war_shock,
		"shortage_shock": shortage_shock,
		"fx_shock": fx_shock,
		"open_contagion": contagion_ret,
		"global_sentiment": sent,
		"active_alerts": alerts,
		"summary": ("，".join(alerts) if not alerts.is_empty() else "全球主要交易所行情分化运行，实体盈利稳步释放"),
	}

	# 2. Update every listed company's Net Profit, Compounding Book Value, Forward Outlook & Realistic Stock Price
	var ex_sum_ratio: Dictionary = {}
	var ex_count: Dictionary = {}
	for tid in sim.stock_listings:
		var l: Dictionary = sim.stock_listings[tid]
		var ex_id: String = str(l.get("exchange_id", ""))
		var ex: Dictionary = sim.stock_exchanges.get(ex_id, {})
		var ex_open: bool = bool(ex.get("open_foreign", false))
		var ex_owner: String = str(ex.get("owner", ""))
		var ex_sent: float = float(ex.get("sentiment", 1.0))
		var ex_vol: float = float(ex.get("volatility", 0.014 if ex_open else 0.009))
		var owner_c: String = str(l.get("country", ex_owner))
		var hq_r: String = str(l.get("hq", ""))
		if not bool(l.get("is_player_company", false)) and hq_r != "" and sim.owners.has(hq_r):
			var live_hq_own: String = str(sim.owners[hq_r])
			if live_hq_own != "" and live_hq_own != owner_c:
				var old_gdp_m: float = maxf(0.5, _country_gdp_m(sim, owner_c))
				var new_gdp_m: float = maxf(0.5, _country_gdp_m(sim, live_hq_own))
				var prev_init_g: float = float(l.get("init_gdp_m", old_gdp_m))
				if prev_init_g > 0.0:
					l["init_gdp_m"] = maxf(0.5, prev_init_g * (new_gdp_m / old_gdp_m))
				l["prev_gdp_m"] = new_gdp_m
				owner_c = live_hq_own
				l["country"] = owner_c
		var host_war: bool = war_cids.has(owner_c) or war_cids.has(ex_owner)
		var total_sh: int = maxi(1, int(l.get("total_shares", 10000)))
		var payout_r: float = float(l.get("payout_ratio", 0.55))
		var cur_p: float = maxf(2.0, float(l.get("price", l.get("base_price", 80.0))))
		var base_p: float = maxf(2.0, float(l.get("base_price", 80.0)))
		l["prev_price"] = cur_p

		var net_wk: float = float(l.get("net_profit_wk", 1000.0))
		var war_b: float = float(l.get("war_beta", 0.0))
		var short_b: float = float(l.get("shortage_beta", 0.70))
		var tid_h: int = abs(str(tid).hash())

		# Rare idiosyncratic corporate news shock (earnings beat, contract, strike, mine mishap)
		var idio_s: float = float(l.get("idio_shock", 0.0))
		var idio_w: int = int(l.get("idio_weeks", 0))
		if idio_w > 0:
			idio_w -= 1
			idio_s *= 0.84
			if idio_w == 0:
				idio_s = 0.0
		else:
			var u_id: float = _det_unit(tid_h, wk, 59)
			if u_id < 0.011:
				idio_s = -(0.08 + _det_unit(tid_h, wk, 61) * 0.14)
				idio_w = 4 + int(_det_unit(tid_h, wk, 67) * 8.0)
			elif u_id > 0.988:
				idio_s = 0.08 + _det_unit(tid_h, wk, 73) * 0.15
				idio_w = 5 + int(_det_unit(tid_h, wk, 79) * 9.0)
		l["idio_shock"] = idio_s
		l["idio_weeks"] = idio_w

		var pinfo: Dictionary = {}
		if bool(l.get("is_player_company", false)):
			var cid_p: String = str(l.get("company_id", ""))
			if cid_p in sim.companies:
				pinfo = player_company_net_profit(sim, cid_p)
				l["country"] = str(sim.player)
				net_wk = float(pinfo.get("net_profit_wk", net_wk)) * (1.0 + idio_s * 0.5)
				var outl_p: Dictionary = compute_listing_outlook(sim, str(tid), l, pinfo, host_war)
				var g_ann_p: float = float(outl_p.get("expected_growth_ann", 0.0))
				var fpe_p: float = float(outl_p.get("forward_pe", 10.0))
				var fwd_net_p: float = maxf(0.0, net_wk * (1.0 + g_ann_p * 0.60))
				var book_p: float = float(pinfo.get("owned_levels", 1)) * 11000.0 / float(total_sh)
				var prev_bv_p: float = float(l.get("book_value_per_share", book_p))
				var ret_add_p: float = (net_wk * (1.0 - payout_r)) / float(total_sh)
				var bv_p: float = maxf(2.0, lerpf(prev_bv_p + ret_add_p * 0.55, book_p, 0.12))
				l["book_value_per_share"] = snappedf(bv_p, 0.01)
				var fv_p: float = maxf(8.0, bv_p + (fwd_net_p * 52.0 / float(total_sh)) * fpe_p)
				l["fair_value"] = fv_p
				l["expected_growth_ann"] = g_ann_p
				l["forward_pe"] = fpe_p
				l["outlook_score"] = float(outl_p.get("outlook_score", 0.0))
				l["outlook_rating"] = str(outl_p.get("outlook_rating", "中性观望"))
				l["outlook_reason"] = str(outl_p.get("outlook_reason", ""))
				l["prev_prosperity"] = float(pinfo.get("prosperity", sim.company_prosperity.get(cid_p, 50.0)))
		else:
			# AI company earnings compound organically with host GDP growth, industrial capital stock & real goods markets
			var g_list: Array = l.get("goods", [])
			var pr_acc: float = 0.0
			var fl_acc: float = 0.0
			for gk in g_list:
				pr_acc += _good_price_ratio(sim, str(gk))
				fl_acc += _good_fulfill(sim, str(gk))
			var n_g: int = maxi(1, g_list.size())
			var avg_pr: float = pr_acc / float(n_g)
			var avg_fl: float = fl_acc / float(n_g)
			var gdp_m: float = _country_gdp_m(sim, owner_c)
			var raw_init_gdp: float = float(l.get("init_gdp_m", -1.0))
			if raw_init_gdp <= 0.0:
				raw_init_gdp = maxf(0.5, gdp_m)
				l["init_gdp_m"] = raw_init_gdp
				l["prev_gdp_m"] = gdp_m
			var init_gdp_m: float = maxf(0.5, raw_init_gdp)
			var gdp_scale: float = clampf(pow(gdp_m / init_gdp_m, 0.85), 0.35, 18.0)
			var margin_m: float = clampf(0.55 + (avg_pr - 0.75) * 0.72, 0.25, 2.25)
			var physical_m: float = clampf(1.0 - short_b * (1.0 - avg_fl), 0.15, 1.08)
			var war_m: float = clampf(1.0 + war_b * (1.0 if host_war else 0.0) * 0.75, 0.45, 1.80)
			var cyc_m: float = clampf(1.0 + global_cycle * 0.55 + idio_s, 0.45, 1.85)
			var base_wk_earn: float = (base_p * float(total_sh) * 0.055 / 52.0)
			var max_wk_earn: float = maxf(45000.0, base_wk_earn * gdp_scale * 6.0)
			var target_net_wk: float = clampf(base_wk_earn * gdp_scale * margin_m * physical_m * war_m * cyc_m, -base_wk_earn * 1.5, max_wk_earn)
			net_wk = lerpf(net_wk, target_net_wk, 0.24)
			l["net_profit_wk"] = net_wk
			# Retained earnings genuinely compound into book value per share (no frozen 1836 floor!)
			var prev_bv: float = float(l.get("book_value_per_share", base_p * 0.35))
			var ret_per_sh: float = (net_wk * (1.0 - payout_r)) / float(total_sh)
			var next_bv: float = maxf(base_p * 0.12, prev_bv * 0.9992 + ret_per_sh * 0.65)
			l["book_value_per_share"] = snappedf(next_bv, 0.01)

			var outl_ai: Dictionary = compute_listing_outlook(sim, str(tid), l, {}, host_war)
			var g_ann_ai: float = float(outl_ai.get("expected_growth_ann", 0.0))
			var fpe_ai: float = float(outl_ai.get("forward_pe", 11.5))
			var fwd_net_ai: float = maxf(0.0, net_wk * (1.0 + g_ann_ai * 0.60))
			var fv_ai: float = maxf(5.0, next_bv + (fwd_net_ai * 52.0 / float(total_sh)) * fpe_ai)
			l["fair_value"] = fv_ai
			l["expected_growth_ann"] = g_ann_ai
			l["forward_pe"] = fpe_ai
			l["outlook_score"] = float(outl_ai.get("outlook_score", 0.0))
			l["outlook_rating"] = str(outl_ai.get("outlook_rating", "中性观望"))
			l["outlook_reason"] = str(outl_ai.get("outlook_reason", ""))
			l["prev_gdp_m"] = gdp_m

		var prev_ema: float = float(l.get("profit_ema_wk", net_wk))
		l["profit_ema_wk"] = lerpf(prev_ema, net_wk, 0.16)
		var div_sh_wk: float = maxf(0.0, net_wk * payout_r) / float(total_sh)
		l["net_profit_wk"] = net_wk
		l["dividend_per_share_wk"] = div_sh_wk

		# Realistic equity return = gentle fundamental valuation pull + price momentum + regime/macro + GARCH stochastic shock
		var fair_v: float = maxf(5.0, float(l.get("fair_value", base_p)))
		var sector_war_m: float = 1.0 + (war_b * 0.16 if host_war else 0.0)
		var macro_anchor: float = fair_v * ex_sent * clampf(sector_war_m + shortage_shock * short_b * 0.25 + fx_shock * 0.28, 0.45, 1.85)
		var val_gap: float = clampf((macro_anchor - cur_p) / maxf(cur_p, 1.0), -0.45, 0.55)
		var pull_speed: float = 0.075 if ex_open else 0.055
		var prev_ret_ema: float = float(l.get("ret_ema", 0.0))
		var momentum_ret: float = clampf(prev_ret_ema * 0.32, -0.024, 0.024)
		var z_stock: float = _det_normal(tid_h, wk, 19)
		var beta_vol: float = 0.78 + absf(war_b) * 0.45 + short_b * 0.20
		var shock_ret: float = z_stock * ex_vol * beta_vol + idio_s * 0.14 + (contagion_ret * 0.32 if ex_open else 0.0)
		var weekly_ret: float = clampf(val_gap * pull_speed + momentum_ret + shock_ret, -0.18, 0.20)
		var next_p: float = clampf(cur_p * (1.0 + weekly_ret), 2.5, 100000.0)
		l["ret_ema"] = lerpf(prev_ret_ema, weekly_ret, 0.28)
		l["price"] = snappedf(next_p, 0.01)
		l["dividend_yield_ann"] = (div_sh_wk * 52.0) / maxf(1.0, next_p)
		var hist: Array = l.get("history", [])
		_append_history(hist, next_p)
		l["history"] = hist
		sim.stock_listings[tid] = l

		ex_sum_ratio[ex_id] = float(ex_sum_ratio.get(ex_id, 0.0)) + (next_p / base_p)
		ex_count[ex_id] = int(ex_count.get(ex_id, 0)) + 1

	# 3. Update Stock Exchange Indices (genuine constituent price index with smooth secular compounding)
	for ex_id in sim.stock_exchanges:
		var ex: Dictionary = sim.stock_exchanges[ex_id]
		var cnt: int = int(ex_count.get(ex_id, 0))
		var old_idx: float = maxf(50.0, float(ex.get("index", 1000.0)))
		var ex_sent_i: float = float(ex.get("sentiment", 1.0))
		var raw_idx: float = 1000.0 * ex_sent_i
		if cnt > 0:
			raw_idx = 1000.0 * (float(ex_sum_ratio.get(ex_id, float(cnt))) / float(cnt))
		else:
			var owner_ex: String = str(ex.get("owner", ""))
			if owner_ex != "":
				var gdp_b: float = _country_gdp_m(sim, owner_ex)
				raw_idx = 1000.0 * ex_sent_i * (0.85 + log(1.0 + gdp_b / 25.0) * 0.22)
		var new_idx: float = clampf(lerpf(old_idx, raw_idx, 0.58), 50.0, 999999.0)
		var ex_wk_ret: float = (new_idx - old_idx) / maxf(1.0, old_idx)
		ex["ret_ema"] = lerpf(float(ex.get("ret_ema", 0.0)), ex_wk_ret, 0.30)
		ex["index"] = snappedf(new_idx, 0.01)
		var i_hist: Array = ex.get("index_history", [])
		_append_history(i_hist, new_idx)
		ex["index_history"] = i_hist
		sim.stock_exchanges[ex_id] = ex

	# 5. Compute Sovereign Portfolio Weekly Dividend Income
	var div_total: float = 0.0
	for tid in sim.stock_portfolio:
		var pos: Dictionary = sim.stock_portfolio[tid]
		var sh: int = int(pos.get("shares", 0))
		if sh <= 0 or not sim.stock_listings.has(tid):
			continue
		var l: Dictionary = sim.stock_listings[tid]
		var ex_id: String = str(l.get("exchange_id", ""))
		var ex_owner: String = str(sim.stock_exchanges.get(ex_id, {}).get("owner", ""))
		var gross_div: float = float(sh) * float(l.get("dividend_per_share_wk", 0.0))
		# Foreign-exchange dividend pays 10% withholding tax unless in trade pact or subject
		var keep: float = 1.0 if (ex_owner == sim.player or ex_owner in sim.trade_pacts or sim.suzerain_id(ex_owner) == sim.player) else 0.90
		div_total += maxf(0.0, gross_div * keep)
	sim.stock_dividend_income = snappedf(div_total, 0.01)
