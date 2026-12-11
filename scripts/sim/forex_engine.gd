extends RefCounted
## Foreign Exchange Reserves & Multi-Country Currency Zones (Monetary Unions) Engine.

const Data = preload("res://scripts/game_data.gd")


static func init_forex_and_zones(sim) -> void:
	sim.currency_zones = {}
	var alive_cids: Dictionary = {}
	for r_own in sim.owners.values():
		alive_cids[str(r_own)] = true
	alive_cids[str(sim.player)] = true
	var subjects_by_leader: Dictionary = {}
	for cid in sim.countries:
		var scid: String = str(cid)
		var meta: Dictionary = sim.countries[scid]
		if bool(meta.get("extinct", false)) or bool(meta.get("decentralized", false)) or not alive_cids.has(scid):
			continue
		var suz: String = str(meta.get("subject_of", ""))
		if suz != "":
			if not subjects_by_leader.has(suz):
				subjects_by_leader[suz] = []
			(subjects_by_leader[suz] as Array).append(scid)

	var assigned: Dictionary = {}
	for zid in Data.STARTING_CURRENCY_ZONES:
		var spec: Dictionary = Data.STARTING_CURRENCY_ZONES[zid]
		var leader: String = str(spec.get("leader", ""))
		if leader == "" or not sim.countries.has(leader) or bool(sim.countries[leader].get("extinct", false)) or not alive_cids.has(leader):
			continue
		var members: Array[String] = []
		for mc in spec.get("seed_members", []):
			var mcid: String = str(mc)
			if sim.countries.has(mcid) and not assigned.has(mcid) and alive_cids.has(mcid) and not bool(sim.countries[mcid].get("extinct", false)) and not bool(sim.countries[mcid].get("decentralized", false)):
				members.append(mcid)
				assigned[mcid] = zid
		if not (leader in members):
			members.push_front(leader)
			assigned[leader] = zid
		# Automatically include any living subjects of the zone leader not yet assigned
		for scid in subjects_by_leader.get(leader, []):
			if not assigned.has(scid):
				members.append(scid)
				assigned[scid] = zid
		var lmeta: Dictionary = sim.countries.get(leader, {})
		var lstd: String = str(sim.monetary_standard) if leader == sim.player else Data.starting_monetary_standard(leader, bool(lmeta.get("recognized", true)))
		sim.currency_zones[zid] = {
			"id": zid,
			"name": str(spec.get("name", zid)),
			"currency": str(spec.get("currency", "GBP")),
			"symbol": str(spec.get("symbol", "£")),
			"leader": leader,
			"members": members,
			"standard": lstd,
		}

	# Initialize live exchange rates for all 10 major international currencies
	sim.forex_rates = {}
	sim.forex_flows = {}
	for code in Data.WORLD_CURRENCY_ORDER:
		var cspec: Dictionary = Data.WORLD_CURRENCIES[code]
		var issuer: String = str(cspec.get("issuer", ""))
		var std_id: String = str(cspec.get("standard", "bimetallism"))
		var base_rate := 1.00
		match std_id:
			"gold_standard": base_rate = 1.06
			"bimetallism": base_rate = 1.01
			"silver_standard": base_rate = 0.96
			_: base_rate = 0.92
		if issuer == sim.player:
			base_rate = float(sim.currency_value)
		sim.forex_rates[code] = base_rate
		sim.forex_flows[code] = 0.0

	# Seed realistic initial foreign exchange holdings based on player GDP & trade prominence
	sim.forex_reserves = {}
	var own_cur: String = country_currency_code(sim, sim.player)
	var pmeta: Dictionary = sim.countries.get(sim.player, {})
	var base_gdpm: float = maxf(2.0, float(pmeta.get("gdp", 10.0)))
	var fx_pool: float = clampf(base_gdpm * 5200.0, 24000.0, 520000.0)
	var weights := {
		"GBP": 0.30, "FRF": 0.18, "USD": 0.14, "THL": 0.10, "MXN": 0.08,
		"NLG": 0.06, "TAEL": 0.05, "RUB": 0.04, "FLN": 0.03, "JPY": 0.02,
	}
	var wsum: float = 0.0
	for code in Data.WORLD_CURRENCY_ORDER:
		if code == own_cur:
			continue
		wsum += float(weights.get(code, 0.02))
	wsum = maxf(0.01, wsum)
	for code in Data.WORLD_CURRENCY_ORDER:
		if code == own_cur:
			continue
		var amt: float = roundf(fx_pool * (float(weights.get(code, 0.02)) / wsum) / 100.0) * 100.0
		sim.forex_reserves[code] = maxf(0.0, amt)
	sim.zone_seigniorage_income = compute_zone_seigniorage(sim)


static func country_zone_id(sim, cid: String) -> String:
	for zid in sim.currency_zones:
		var z: Dictionary = sim.currency_zones[zid]
		if cid in z.get("members", []):
			return str(zid)
	return ""


static func country_currency_code(sim, cid: String) -> String:
	var zid: String = country_zone_id(sim, cid)
	if zid != "" and sim.currency_zones.has(zid):
		return str(sim.currency_zones[zid].get("currency", Data.country_home_currency_code(cid)))
	return Data.country_home_currency_code(cid)


static func player_zone(sim) -> Dictionary:
	var zid: String = country_zone_id(sim, sim.player)
	if zid != "" and sim.currency_zones.has(zid):
		return sim.currency_zones[zid]
	return {}


static func shares_currency(sim, cid_a: String, cid_b: String) -> bool:
	var za: String = country_zone_id(sim, cid_a)
	return za != "" and za == country_zone_id(sim, cid_b)


static func spot_rate(sim, code: String) -> float:
	return clampf(float(sim.forex_rates.get(code, 1.0)) / maxf(0.45, float(sim.currency_value)), 0.65, 1.45)


static func _live_currency_standard(sim, code: String) -> String:
	for zid in sim.currency_zones:
		var z: Dictionary = sim.currency_zones[zid]
		if str(z.get("currency", "")) == code:
			return str(z.get("standard", Data.WORLD_CURRENCIES.get(code, {}).get("standard", "bimetallism")))
	return str(Data.WORLD_CURRENCIES.get(code, {}).get("standard", "bimetallism"))


static func _remove_member_from_zone(sim, zid: String, cid: String) -> void:
	if zid == "" or not sim.currency_zones.has(zid):
		return
	var z: Dictionary = sim.currency_zones[zid]
	var mems: Array = Array(z.get("members", []))
	mems.erase(cid)
	z["members"] = mems
	if mems.is_empty():
		sim.currency_zones.erase(zid)
		return
	if str(z.get("leader", "")) == cid or not (str(z.get("leader", "")) in mems):
		var best_m: String = str(mems[0])
		var best_p: float = -1.0
		for mc in mems:
			var mcid: String = str(mc)
			var mp: float = float(sim.prestige) if mcid == sim.player else float(sim.countries.get(mcid, {}).get("prestige", 0.0))
			if mp > best_p:
				best_p = mp
				best_m = mcid
		z["leader"] = best_m
		if best_m == sim.player:
			z["standard"] = sim.monetary_standard
		elif sim.countries.has(best_m):
			z["standard"] = Data.starting_monetary_standard(best_m, bool(sim.countries[best_m].get("recognized", true)))


static func total_forex_value(sim) -> float:
	var tot: float = 0.0
	for code in sim.forex_reserves:
		var hold: float = maxf(0.0, float(sim.forex_reserves[code]))
		var r: float = float(sim.forex_rates.get(str(code), 1.0))
		tot += hold * r
	return tot


# 该货币代码是否为当前活跃货币区的本币（覆盖玩家自建货币区的运行时代码）。
static func _is_live_zone_currency(sim, code: String) -> bool:
	if code == "":
		return false
	for zid_v in sim.currency_zones:
		var z: Dictionary = sim.currency_zones[zid_v]
		if z is Dictionary and str(z.get("currency", "")) == code:
			return true
	return false


static func zone_combined_prestige(sim, zid: String) -> float:
	if not sim.currency_zones.has(zid):
		return 0.0
	var tot: float = 0.0
	for mc in sim.currency_zones[zid].get("members", []):
		var cid: String = str(mc)
		if cid == sim.player:
			tot += float(sim.prestige)
		elif sim.countries.has(cid) and not sim.is_country_extinct(cid):
			tot += float(sim.countries[cid].get("prestige", 10.0))
	return tot


static func compute_zone_seigniorage(sim) -> float:
	var pz: Dictionary = player_zone(sim)
	if pz.is_empty() or str(pz.get("leader", "")) != sim.player:
		return 0.0
	var mem_val: float = 0.0
	for mc in pz.get("members", []):
		var cid: String = str(mc)
		if cid == sim.player or not sim.countries.has(cid) or sim.is_country_extinct(cid):
			continue
		var cmeta: Dictionary = sim.countries[cid]
		var mgdp: float = maxf(0.5, float(cmeta.get("gdp", 2.0)))
		var mpres: float = maxf(5.0, float(cmeta.get("prestige", 10.0)))
		mem_val += mgdp * 120.0 + mpres * 6.0
	var std_spec: Dictionary = Data.MONETARY_STANDARDS.get(sim.monetary_standard, Data.MONETARY_STANDARDS["bimetallism"])
	var seig_eff: float = float(std_spec.get("seigniorage_eff", 1.0))
	return roundf(clampf(mem_val * seig_eff, 0.0, 28000.0))


static func tick_forex(sim) -> void:
	# 1. Clean extinct countries from zones & update zone standards AFTER leadership sync
	for zid in sim.currency_zones.keys():
		var z: Dictionary = sim.currency_zones[zid]
		var alive: Array[String] = []
		for mc in z.get("members", []):
			var mcid: String = str(mc)
			if mcid == sim.player or (sim.countries.has(mcid) and not sim.is_country_extinct(mcid)):
				if not (mcid in alive):
					alive.append(mcid)
		z["members"] = alive
		if alive.is_empty():
			sim.currency_zones.erase(zid)
			continue
		var ldr: String = str(z.get("leader", ""))
		if not (ldr in alive):
			var best_m: String = alive[0]
			var best_p: float = -1.0
			for mcid in alive:
				var mp: float = float(sim.prestige) if mcid == sim.player else float(sim.countries.get(mcid, {}).get("prestige", 0.0))
				if mp > best_p:
					best_p = mp
					best_m = mcid
			ldr = best_m
			z["leader"] = ldr
		if ldr == sim.player:
			z["standard"] = sim.monetary_standard
		elif ldr != "" and sim.countries.has(ldr):
			z["standard"] = Data.starting_monetary_standard(ldr, bool(sim.countries[ldr].get("recognized", true)))

	# 2. Update live exchange rates for major world currencies (skip extinct issuers)
	# Driven by issuer economic momentum, fiscal solvency, active wars, and non-periodic AR(1) FX flow drift.
	var wk_i: int = int(sim.week)
	var active_war_issuers: Dictionary = {}
	if sim.conflict != null and not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war":
		active_war_issuers[str(sim.conflict.state.get("player", sim.player))] = true
		active_war_issuers[str(sim.conflict.state.get("target", ""))] = true
	for aid_fx in sim.ai_ledgers:
		var led_fx = sim.ai_ledgers[aid_fx]
		if led_fx is Dictionary:
			var p_fx: Dictionary = (led_fx as Dictionary).get("diplo", {}).get("play", {})
			if not p_fx.is_empty() and str(p_fx.get("phase", "")) == "war":
				active_war_issuers[str(aid_fx)] = true
				active_war_issuers[str(p_fx.get("target", ""))] = true
	if not (sim.econ_ledger is Dictionary):
		sim.econ_ledger = {}
	var fx_drift_map: Dictionary = sim.econ_ledger.get("fx_drift", {}) if (sim.econ_ledger.get("fx_drift", null) is Dictionary) else {}
	var fx_prev_gdp: Dictionary = sim.econ_ledger.get("fx_prev_gdp", {}) if (sim.econ_ledger.get("fx_prev_gdp", null) is Dictionary) else {}
	for ci in range(Data.WORLD_CURRENCY_ORDER.size()):
		var code: String = Data.WORLD_CURRENCY_ORDER[ci]
		var cspec: Dictionary = Data.WORLD_CURRENCIES[code]
		var issuer: String = str(cspec.get("issuer", ""))
		if issuer == sim.player:
			sim.forex_rates[code] = clampf(float(sim.currency_value), 0.35, 1.65)
			continue
		if not sim.countries.has(issuer) or sim.is_country_extinct(issuer):
			sim.forex_rates[code] = clampf(lerpf(float(sim.forex_rates.get(code, 0.75)), 0.72, 0.12), 0.55, 1.45)
			continue
		var cur_r: float = float(sim.forex_rates.get(code, 1.0))
		var imeta: Dictionary = sim.countries.get(issuer, {})
		var std_id: String = _live_currency_standard(sim, code)
		var std_base := 1.05 if std_id == "gold_standard" else (1.01 if std_id == "bimetallism" else (0.96 if std_id == "silver_standard" else 0.90))
		var pres_adj: float = clampf((float(imeta.get("prestige", 50.0)) - 120.0) / 2500.0, -0.05, 0.08)
		var zid: String = country_zone_id(sim, issuer)
		var zone_bonus: float = minf(0.05, float(sim.currency_zones.get(zid, {}).get("members", []).size()) * 0.005)
		var cur_gdp_m: float = maxf(0.1, float(imeta.get("gdp", 2.0)))
		var prev_gdp_m: float = maxf(0.1, float(fx_prev_gdp.get(code, cur_gdp_m)))
		var growth_adj: float = clampf(((cur_gdp_m - prev_gdp_m) / prev_gdp_m) * 4.5, -0.04, 0.05)
		fx_prev_gdp[code] = lerpf(prev_gdp_m, cur_gdp_m, 0.12)
		var trs_i: float = float(imeta.get("treasury", 0.0))
		var fiscal_adj: float = clampf(trs_i / maxf(cur_gdp_m * 1000000.0 * 0.12, 120000.0) * 0.02, -0.06, 0.03)
		var war_pen: float = (-0.025 if std_id == "gold_standard" else -0.048) if active_war_issuers.has(issuer) else 0.0
		var h1: int = abs((code.hash() * 1103515245 + wk_i * 214013 + ci * 7919 + 12345) & 0x7fffffff)
		var h2: int = abs((code.hash() * 1664525 + wk_i * 1013904223 + ci * 3571 + 98765) & 0x7fffffff)
		var z_fx: float = (float(h1 % 10000) / 10000.0 + float(h2 % 10000) / 10000.0 - 1.0) * 0.0085
		var prev_drift: float = float(fx_drift_map.get(code, 0.0))
		var next_drift: float = clampf(prev_drift * 0.90 + z_fx, -0.065, 0.065)
		fx_drift_map[code] = next_drift
		var target_r: float = clampf(std_base + pres_adj + zone_bonus + growth_adj + fiscal_adj + war_pen + next_drift, 0.50, 1.50)
		sim.forex_rates[code] = clampf(lerpf(cur_r, target_r, 0.15), 0.50, 1.50)
	sim.econ_ledger["fx_drift"] = fx_drift_map
	sim.econ_ledger["fx_prev_gdp"] = fx_prev_gdp

	# 3. Trade-driven weekly FX inflows & outflows
	sim.forex_flows = {}
	for code in Data.WORLD_CURRENCY_ORDER:
		sim.forex_flows[code] = 0.0
	var own_cur: String = country_currency_code(sim, sim.player)
	for p in sim.trade_partners:
		if not (p is Dictionary):
			continue
		var pcid: String = str(p.get("cid", ""))
		if sim.is_country_extinct(pcid):
			continue
		var pcur: String = country_currency_code(sim, pcid)
		# 自建货币区的 "CUR_<player>" 代码不在静态 WORLD_CURRENCIES 表里：
		# 只要它作为某个活跃货币区的本币存在就承认之，否则该区成员的贸易 FX 流被静默丢弃。
		if pcur == own_cur or (not Data.WORLD_CURRENCIES.has(pcur) and not _is_live_zone_currency(sim, pcur)):
			continue
		var has_split: bool = p.has("exports_to") or p.has("imports_from") or p.has("net_balance")
		var net_val: float = float(p.get("net_balance", 0.0))
		if not p.has("net_balance"):
			if p.has("exports_to") or p.has("imports_from"):
				net_val = float(p.get("exports_to", 0.0)) - float(p.get("imports_from", 0.0))
			else:
				net_val = float(p.get("value", 0.0)) * (1.0 if str(p.get("dir", "export")) == "export" else -1.0)
		var tval: float = absf(net_val)
		# 出口结余上限对齐贸易对手的实际贵金属结算上限（simulation 的 specie 结算
		# 每对每周最多 ±800）：无对手方付款支撑的外汇结余会被 sell_forex 无中生有铸钱。
		var fx_delta: float = clampf(tval * 0.14, 0.0, 800.0)
		var cur_hold: float = float(sim.forex_reserves.get(pcur, 0.0))
		if net_val > 0.0:
			sim.forex_reserves[pcur] = cur_hold + fx_delta
			sim.forex_flows[pcur] = float(sim.forex_flows.get(pcur, 0.0)) + fx_delta
		elif net_val < 0.0:
			var due: float = fx_delta * 0.85
			var paid: float = minf(cur_hold, due)
			if paid > 0.0:
				sim.forex_reserves[pcur] = maxf(0.0, cur_hold - paid)
				sim.forex_flows[pcur] = float(sim.forex_flows.get(pcur, 0.0)) - paid
			var shortfall: float = due - paid
			if shortfall > 0.0:
				sim.treasury -= shortfall

	# 4. Currency zone passive leverage & non-leader FX anchoring (seigniorage flows cleanly through budget income)
	var pz: Dictionary = player_zone(sim)
	sim.zone_seigniorage_income = compute_zone_seigniorage(sim)
	if not pz.is_empty():
		var ldr: String = str(pz.get("leader", ""))
		if ldr == sim.player:
			for mc in pz.get("members", []):
				var mcid: String = str(mc)
				if mcid != sim.player and sim.countries.has(mcid):
					sim.country_leverage[mcid] = clampf(float(sim.country_leverage.get(mcid, 0.0)) + 0.35, 0.0, 100.0)
		else:
			var zcur: String = str(pz.get("currency", "GBP"))
			var ldr_rate: float = float(sim.forex_rates.get(zcur, 1.0))
			sim.currency_value = clampf(lerpf(float(sim.currency_value), ldr_rate, 0.12), 0.35, 1.65)


static func buy_forex(sim, code: String, amount: float = 25000.0) -> bool:
	if not Data.WORLD_CURRENCIES.has(code) or amount <= 0.0:
		return false
	if code == country_currency_code(sim, sim.player):
		sim.last_error = "该币种即为您当前所属货币区的本位流通货币。"
		return false
	if sim.treasury < amount:
		sim.last_error = "国库现款不足，无法购入 %s 外汇。" % UITheme_money_plain(amount)
		return false
	var spread: float = 0.005 if _live_currency_standard(sim, code) == sim.monetary_standard else 0.015
	var rate: float = spot_rate(sim, code)
	sim.treasury -= amount
	var units_add: float = (amount / rate) * (1.0 - spread)
	sim.forex_reserves[code] = float(sim.forex_reserves.get(code, 0.0)) + units_add
	sim.log_entry("央行购汇", "国库动用 %s 按 %.2f× 汇率购入 %s 外汇储备（净增 %s）。" % [UITheme_money_plain(amount), rate, str(Data.WORLD_CURRENCIES[code].name), UITheme_money_plain(units_add * rate)])
	return true


static func sell_forex(sim, code: String, amount: float = 25000.0) -> bool:
	if not Data.WORLD_CURRENCIES.has(code) or amount <= 0.0:
		return false
	var cur_hold: float = float(sim.forex_reserves.get(code, 0.0))
	if cur_hold < 100.0:
		sim.last_error = "该币种外汇储备不足，无法结汇。"
		return false
	var sell_amt: float = minf(amount, cur_hold)
	var rate: float = spot_rate(sim, code)
	var proceeds: float = sell_amt * rate * 0.985
	sim.forex_reserves[code] = maxf(0.0, cur_hold - sell_amt)
	sim.treasury += proceeds
	sim.log_entry("外汇结汇", "抛售 %s %s，折算回笼国库 %s。" % [UITheme_money_plain(sell_amt), str(Data.WORLD_CURRENCIES[code].name), UITheme_money_plain(proceeds)])
	return true


static func redeem_forex_gold(sim, code: String, amount: float = 25000.0) -> bool:
	if not Data.WORLD_CURRENCIES.has(code) or amount <= 0.0:
		return false
	if not bool(Data.WORLD_CURRENCIES[code].get("gold_redeemable", false)):
		sim.last_error = "该银本位货币不可直接向发行行兑换实体黄金。"
		return false
	var cur_hold: float = float(sim.forex_reserves.get(code, 0.0))
	if cur_hold < 100.0:
		sim.last_error = "外汇储备余额不足，无法兑金。"
		return false
	var amt: float = minf(amount, cur_hold)
	var gold_gain: float = amt * float(sim.forex_rates.get(code, 1.0)) * 0.97
	sim.forex_reserves[code] = maxf(0.0, cur_hold - amt)
	sim.gold_reserve += gold_gain
	sim.log_entry("外汇兑金", "凭 %s %s 汇票向海外清算行兑回实体黄金 %s 入库。" % [UITheme_money_plain(amt), str(Data.WORLD_CURRENCIES[code].name), UITheme_money_plain(gold_gain)])
	return true


static func create_currency_zone(sim, zone_name: String = "") -> bool:
	var cur_z: Dictionary = player_zone(sim)
	if not cur_z.is_empty() and str(cur_z.get("leader", "")) == sim.player:
		sim.last_error = "我国已主导「%s」。" % str(cur_z.get("name", "本国货币区"))
		return false
	if sim.authority < 25.0 or sim.influence < 20.0:
		sim.last_error = "建立货币区需要 25 权威点与 20 影响力。"
		return false
	var pmeta: Dictionary = sim.countries.get(sim.player, {})
	if float(sim.prestige) < 30.0 and not bool(pmeta.get("recognized", true)):
		sim.last_error = "需成为受承认国或拥有 30 以上国际威望方可主导货币区。"
		return false
	if not cur_z.is_empty():
		_remove_member_from_zone(sim, str(cur_z.get("id", "")), sim.player)
	sim.authority -= 25.0
	sim.influence -= 20.0
	var code: String = Data.country_home_currency_code(sim.player)
	var sym: String = str(Data.WORLD_CURRENCIES.get(code, {}).get("symbol", "¤"))
	var zname: String = zone_name if zone_name != "" else (str(Data.WORLD_CURRENCIES.get(code, {}).get("zone_name", sim.country_name() + "货币区")))
	var zid: String = str(Data.WORLD_CURRENCIES.get(code, {}).get("zone_id", "zone_" + sim.player.to_lower()))
	# Avoid duplicate currency codes across two active zones
	for ezid in sim.currency_zones:
		if str(sim.currency_zones[ezid].get("currency", "")) == code and str(sim.currency_zones[ezid].get("leader", "")) != sim.player:
			code = "CUR_" + sim.player
			sym = "¤"
			zid = "zone_" + sim.player.to_lower()
			break
	var members: Array[String] = [sim.player]
	for sub_cid in sim.subject_ids():
		var oz: String = country_zone_id(sim, sub_cid)
		if oz != "":
			_remove_member_from_zone(sim, oz, sub_cid)
		members.append(sub_cid)
	sim.currency_zones[zid] = {
		"id": zid, "name": zname, "currency": code, "symbol": sym,
		"leader": sim.player, "members": members, "standard": sim.monetary_standard,
	}
	if sim.forex_reserves.has(code):
		sim.treasury += float(sim.forex_reserves[code]) * spot_rate(sim, code)
		sim.forex_reserves.erase(code)
	sim.zone_seigniorage_income = compute_zone_seigniorage(sim)
	sim.log_entry("创立货币区", "我国正式设立『%s』（通用币种 %s），吸纳 %d 个成员国共建统一结算圈。" % [zname, sym, members.size()])
	return true


static func invite_currency_zone(sim, target_cid: String) -> bool:
	var pz: Dictionary = player_zone(sim)
	if pz.is_empty() or str(pz.get("leader", "")) != sim.player:
		sim.last_error = "需先成为货币区主导国，方可邀请他国共用本币。"
		return false
	if target_cid == sim.player or not sim.countries.has(target_cid) or sim.is_country_extinct(target_cid):
		return false
	if target_cid in pz.get("members", []):
		sim.last_error = "该国已在本货币区内。"
		return false
	if not sim.conflict.state.is_empty() and str(sim.conflict.state.get("target", "")) == target_cid:
		sim.last_error = "无法邀请交战国加入货币区。"
		return false
	if sim.influence < 15.0:
		sim.last_error = "邀请加入货币区需要 15 影响力。"
		return false
	var is_sub: bool = str(sim.countries[target_cid].get("subject_of", "")) == sim.player
	var in_bloc: bool = target_cid in sim.power_bloc.get("members", [])
	var is_ally: bool = target_cid in sim.alliances
	var rel: int = int(sim.relations.get(target_cid, 0))
	var lev: float = float(sim.country_leverage.get(target_cid, 0.0))
	if not (is_sub or in_bloc or is_ally or rel >= 30 or lev >= 40.0):
		sim.last_error = "需为属国/集团成员/盟友，或关系≥+30、杠杆≥40%。"
		return false
	var old_zid: String = country_zone_id(sim, target_cid)
	if old_zid != "" and sim.currency_zones.has(old_zid):
		var oz: Dictionary = sim.currency_zones[old_zid]
		if str(oz.get("leader", "")) == target_cid:
			var t_pres: float = float(sim.countries[target_cid].get("prestige", 0.0))
			if t_pres > float(sim.prestige) * 0.85 and not is_sub:
				sim.last_error = "%s 自身主导强势货币区，拒绝放弃独立币权。" % sim.country_name(target_cid)
				return false
		_remove_member_from_zone(sim, old_zid, target_cid)
	sim.influence -= 15.0
	var mems: Array = pz.get("members", [])
	mems.append(target_cid)
	pz["members"] = mems
	sim.relations[target_cid] = clampi(rel + 6, -100, 100)
	sim.zone_seigniorage_income = compute_zone_seigniorage(sim)
	sim.log_entry("货币区扩张", "%s 正式加入『%s』，与我国共用 %s 结算。" % [sim.country_name(target_cid), str(pz.get("name", "本国货币区")), str(pz.get("symbol", "£"))])
	return true


static func join_currency_zone(sim, zid: String) -> bool:
	if not sim.currency_zones.has(zid):
		return false
	var tz: Dictionary = sim.currency_zones[zid]
	if sim.player in tz.get("members", []):
		return false
	var ldr: String = str(tz.get("leader", ""))
	if not sim.conflict.state.is_empty() and str(sim.conflict.state.get("target", "")) == ldr:
		sim.last_error = "无法加入交战敌国的货币区。"
		return false
	var rel: int = int(sim.relations.get(ldr, 0))
	var ok_rel: bool = rel >= 5 or ldr == sim.suzerain_id() or (ldr in sim.alliances) or (ldr in sim.trade_pacts)
	if not ok_rel:
		sim.last_error = "需与主导国 %s 关系≥+5 或签有商约/同盟方可加入。" % sim.country_name(ldr)
		return false
	if sim.authority < 15.0:
		sim.last_error = "加入货币区需要 15 权威点。"
		return false
	var old_zid: String = country_zone_id(sim, sim.player)
	if old_zid != "":
		_remove_member_from_zone(sim, old_zid, sim.player)
	sim.authority -= 15.0
	var tm: Array = tz.get("members", [])
	tm.append(sim.player)
	tz["members"] = tm
	var zcur: String = str(tz.get("currency", ""))
	if zcur != "" and sim.forex_reserves.has(zcur):
		sim.treasury += float(sim.forex_reserves[zcur]) * spot_rate(sim, zcur)
		sim.forex_reserves.erase(zcur)
	sim.zone_seigniorage_income = compute_zone_seigniorage(sim)
	sim.log_entry("加入货币区", "我国正式并入『%s』，与 %s 等 %d 国共用 %s。" % [str(tz.get("name", zid)), sim.country_name(ldr), tm.size(), str(tz.get("symbol", "£"))])
	return true


static func leave_currency_zone(sim) -> bool:
	var pz: Dictionary = player_zone(sim)
	if pz.is_empty():
		sim.last_error = "我国目前实行独立货币，未加入任何货币区。"
		return false
	if str(pz.get("leader", "")) == sim.player:
		sim.last_error = "我国为该货币区主导国，如需改制请先加入他国货币区。"
		return false
	if sim.authority < 20.0:
		sim.last_error = "退出货币区恢复独立发行需 20 权威点。"
		return false
	sim.authority -= 20.0
	var zname: String = str(pz.get("name", "货币区"))
	_remove_member_from_zone(sim, str(pz.get("id", "")), sim.player)
	sim.zone_seigniorage_income = 0.0
	sim.log_entry("恢复货币独立", "我国退出『%s』，恢复本国独立币权与汇率自主。" % zname)
	return true


static func UITheme_money_plain(v: float) -> String:
	var av := absf(v)
	var pre := "-" if v < 0.0 else ""
	if av >= 1000000.0:
		return "%s£%.2fM" % [pre, av / 1000000.0]
	if av >= 1000.0:
		return "%s£%.1fK" % [pre, av / 1000.0]
	return "%s£%.0f" % [pre, av]
