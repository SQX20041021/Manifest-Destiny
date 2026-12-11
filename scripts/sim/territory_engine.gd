extends RefCounted
## Territory topology engine: region ownership transfers, split/merge consolidation, treaty ports, and strait policies.

const Data = preload("res://scripts/game_data.gd")
const EmpireData = preload("res://scripts/data/empire_data.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const ProvinceAtlas = preload("res://scripts/data/province_atlas.gd")


static func _merge_region_metadata_only(sim, keep_rid: String, abs_rid: String) -> void:
	if not sim.regions_meta.has(keep_rid) or not sim.regions_meta.has(abs_rid) or keep_rid == abs_rid:
		return
	var km: Dictionary = sim.regions_meta[keep_rid]
	var am: Dictionary = sim.regions_meta[abs_rid]
	km["population"] = float(km.get("population", 0.0)) + float(am.get("population", 0.0))
	km["arable_land"] = int(km.get("arable_land", 0)) + int(am.get("arable_land", 0))
	if km.has("geo_area") or am.has("geo_area"):
		km["geo_area"] = float(km.get("geo_area", 0.0)) + float(am.get("geo_area", 0.0))
	if bool(am.get("coastal", false)):
		km["coastal"] = true
	var k_res: Dictionary = km.get("resources", {}).duplicate()
	var a_res: Dictionary = am.get("resources", {})
	for rk_v in a_res:
		var rk := str(rk_v)
		k_res[rk] = int(k_res.get(rk, 0)) + int(a_res[rk_v])
	km["resources"] = k_res
	var k_claims: Array = Array(km.get("claims", [])).duplicate()
	for cl_v in am.get("claims", []):
		if not (cl_v in k_claims):
			k_claims.append(cl_v)
	km["claims"] = k_claims

	var k_nbrs: Array = Array(km.get("neighbors", [])).duplicate()
	k_nbrs.erase(abs_rid)
	for nb_v in am.get("neighbors", []):
		var nb_s := str(nb_v)
		if nb_s != keep_rid and nb_s != abs_rid and not (nb_s in k_nbrs):
			k_nbrs.append(nb_s)
	km["neighbors"] = k_nbrs
	for other_rid_v in sim.regions_meta:
		var other_rid := str(other_rid_v)
		if other_rid == keep_rid or other_rid == abs_rid:
			continue
		var om: Dictionary = sim.regions_meta[other_rid]
		var onb: Array = om.get("neighbors", [])
		var idx_abs := onb.find(abs_rid)
		if idx_abs >= 0:
			var upd_nb := onb.duplicate()
			upd_nb.erase(abs_rid)
			if other_rid != keep_rid and not (keep_rid in upd_nb):
				upd_nb.append(keep_rid)
			om["neighbors"] = upd_nb
	sim.regions_meta.erase(abs_rid)
	var p_state: String = str(km.get("parent_state", ""))
	if p_state != "":
		var k_own: String = str(sim.owners.get(keep_rid, ""))
		var diff_own_sib := 0
		for r_id_v in sim.regions_meta:
			var rm_v = sim.regions_meta[r_id_v]
			if rm_v is Dictionary and str(rm_v.get("parent_state", "")) == p_state:
				if str(sim.owners.get(str(r_id_v), "")) != k_own:
					diff_own_sib += 1
		if diff_own_sib == 0:
			var kn: String = str(km.get("name", ""))
			var par_i: int = kn.find("（")
			if par_i > 0 and kn.ends_with("）"):
				km["name"] = kn.substr(0, par_i)
				km["base_name"] = km["name"]


static func _absorb_region_runtime(sim, keep_rid: String, abs_rid: String) -> void:
	if str(sim.owners.get(keep_rid, "")) == sim.player:
		if sim.buildings.has(abs_rid):
			if not sim.buildings.has(keep_rid):
				sim.buildings[keep_rid] = {}
			var kb: Dictionary = sim.buildings[keep_rid]
			for b_k in sim.buildings[abs_rid]:
				kb[b_k] = int(kb.get(b_k, 0)) + int(sim.buildings[abs_rid][b_k])
		if sim.private_levels.has(abs_rid):
			if not sim.private_levels.has(keep_rid):
				sim.private_levels[keep_rid] = {}
			var kp: Dictionary = sim.private_levels[keep_rid]
			for p_k in sim.private_levels[abs_rid]:
				kp[p_k] = int(kp.get(p_k, 0)) + int(sim.private_levels[abs_rid][p_k])
		if sim.foreign_capital.has(abs_rid):
			if not sim.foreign_capital.has(keep_rid):
				sim.foreign_capital[keep_rid] = {}
			var kf: Dictionary = sim.foreign_capital[keep_rid]
			for fb_k in sim.foreign_capital[abs_rid]:
				if not kf.has(fb_k):
					kf[fb_k] = {}
				var kfc: Dictionary = kf[fb_k]
				for fc_c in sim.foreign_capital[abs_rid][fb_k]:
					kfc[fc_c] = int(kfc.get(fc_c, 0)) + int(sim.foreign_capital[abs_rid][fb_k][fc_c])
		if sim.region_pops.has(abs_rid) and sim.region_pops.has(keep_rid):
			var rp_k: Dictionary = sim.region_pops[keep_rid]
			var rp_a: Dictionary = sim.region_pops[abs_rid]
			rp_k["pop_m"] = float(rp_k.get("pop_m", 0.0)) + float(rp_a.get("pop_m", 0.0))
			rp_k["rad"] = float(rp_k.get("rad", 0.0)) + float(rp_a.get("rad", 0.0))
			rp_k["loy"] = float(rp_k.get("loy", 0.0)) + float(rp_a.get("loy", 0.0))
			rp_k["sub_va"] = float(rp_k.get("sub_va", 0.0)) + float(rp_a.get("sub_va", 0.0))
			rp_k["civic_va"] = float(rp_k.get("civic_va", 0.0)) + float(rp_a.get("civic_va", 0.0))
			var sk_arr: Array = rp_k.get("strata", [])
			var sa_arr: Array = rp_a.get("strata", [])
			for si in range(mini(sk_arr.size(), sa_arr.size())):
				sk_arr[si] = float(sk_arr[si]) + float(sa_arr[si])
	for a_v in sim.armies:
		var a_d: Dictionary = a_v
		if str(a_d.get("state", "")) == abs_rid:
			a_d["state"] = keep_rid
		if str(a_d.get("home_state", "")) == abs_rid:
			a_d["home_state"] = keep_rid
	for q_v in sim.queue:
		if q_v is Dictionary and str(q_v.get("region", "")) == abs_rid:
			q_v["region"] = keep_rid
	if sim.colonial_states.has(abs_rid):
		sim.colonial_states[keep_rid] = mini(int(sim.colonial_states.get(keep_rid, 999)), int(sim.colonial_states[abs_rid]))
		sim.colonial_states.erase(abs_rid)
	sim.owners.erase(abs_rid)
	sim.buildings.erase(abs_rid)
	sim.private_levels.erase(abs_rid)
	sim.foreign_capital.erase(abs_rid)
	sim.production_methods.erase(abs_rid)
	sim.subsidized_buildings.erase(abs_rid)
	sim.region_decrees.erase(abs_rid)
	sim.state_labor.erase(abs_rid)
	sim.region_labor_factor.erase(abs_rid)
	sim.region_pops.erase(abs_rid)
	sim.region_va.erase(abs_rid)
	sim.region_gdp.erase(abs_rid)
	sim.colonies.erase(abs_rid)
	sim.colony_states.erase(abs_rid)
	sim.colonial_tension.erase(abs_rid)
	sim.colonial_pressure.erase(abs_rid)


static func consolidate_split_states(sim) -> int:
	var merged := 0
	var progressed := true
	while progressed:
		progressed = false
		for sp_id_v in sim.region_splits.keys():
			var sp_id := str(sp_id_v)
			var sp: Dictionary = sim.region_splits[sp_id]
			var pid: String = str(sp.get("parent", ""))
			if not sim.owners.has(pid) or not sim.owners.has(sp_id):
				continue
			if str(sim.owners[sp_id]) != str(sim.owners[pid]):
				continue
			_absorb_region_runtime(sim, pid, sp_id)
			_merge_region_metadata_only(sim, pid, sp_id)
			sim.region_splits.erase(sp_id)
			sim.initial_owners.erase(sp_id)
			var has_other_child := false
			for sp2 in sim.region_splits.values():
				if sp2 is Dictionary and str(sp2.get("parent", "")) == pid:
					has_other_child = true
					break
			if not has_other_child and sim.regions_meta.has(pid):
				var pm: Dictionary = sim.regions_meta[pid]
				if pm.has("base_name"):
					pm["name"] = str(pm["base_name"])
				if not EmpireData.HISTORICAL_TREATY_PORT_REGIONS.has(pid):
					pm.erase("is_treaty_port")
					pm.erase("treaty_port_name")
					pm.erase("treaty_port_host")
			merged += 1
			progressed = true
			break

	# Merge static 1836 split sub-states when owned by the same sovereign country
	var split_parents_active: Dictionary = {}
	for sp_v in sim.region_splits.values():
		if sp_v is Dictionary:
			split_parents_active[str(sp_v.get("parent", ""))] = true
	var by_ps_own: Dictionary = {}
	for rid_v in sim.owners.keys():
		var rid := str(rid_v)
		if sim.region_splits.has(rid) or sim.colonies.has(rid):
			continue
		var rm: Dictionary = sim.regions_meta.get(rid, {})
		var ps: String = str(rm.get("parent_state", ""))
		if ps == "" or not sim._split_parent_allow.has(ps):
			continue
		var own: String = str(sim.owners[rid])
		if own == "" or sim.is_decentralized(own):
			continue
		var gk := "%s|%s" % [ps, own]
		if not by_ps_own.has(gk):
			by_ps_own[gk] = []
		(by_ps_own[gk] as Array).append(rid)

	for gk_v in by_ps_own:
		var group: Array = by_ps_own[gk_v]
		if group.size() < 2:
			continue
		var keep_rid := ""
		var best_score := -1.0
		for gr_v in group:
			var gr := str(gr_v)
			var pop_g: float = float(sim.regions_meta.get(gr, {}).get("population", 0.0))
			var sc_g := pop_g + (100000.0 if split_parents_active.has(gr) else 0.0) + (50000.0 if gr == sim.capital_region() else 0.0)
			if sc_g > best_score:
				best_score = sc_g
				keep_rid = gr
		if keep_rid == "":
			continue
		for gr_v in group:
			var abs_rid := str(gr_v)
			if abs_rid == keep_rid or split_parents_active.has(abs_rid):
				continue
			if str(sim.initial_owners.get(abs_rid, "")) == str(sim.initial_owners.get(keep_rid, "")):
				continue
			_absorb_region_runtime(sim, keep_rid, abs_rid)
			_merge_region_metadata_only(sim, keep_rid, abs_rid)
			sim.merged_regions[abs_rid] = keep_rid
			merged += 1

	if merged > 0:
		sim.world_state_rev += 1
		sim.topology_rev += 1
		sim.owners_rev += 1
		sim.conflict.set_display_names(sim.countries, sim.regions_meta)
	return merged


static func _assign_region_owner(sim, region_id: String, new_owner: String, defer_consolidate: bool = false) -> void:
	sim.world_state_rev += 1
	sim.owners_rev += 1
	var prev_owner: String = str(sim.owners.get(region_id, ""))
	sim.owners[region_id] = new_owner
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	if new_owner == sim.player:
		if not sim.buildings.has(region_id) or sim.buildings[region_id].is_empty():
			var sb: Dictionary = {}
			var s_regs: Dictionary = Data.COUNTRY_SCENARIOS.get(sim.player, {}).get("regions", {})
			if s_regs.has(region_id) and not s_regs[region_id].is_empty():
				sb = s_regs[region_id].duplicate()
			else:
				sb = sim._default_region_buildings(str(rmeta.get("resource", "")))
			sim.buildings[region_id] = sb
		if not sim.private_levels.has(region_id):
			sim.private_levels[region_id] = {}
		if not sim.production_methods.has(region_id):
			sim.production_methods[region_id] = {}
		if sim.foreign_investments.has(region_id):
			var fi_map: Dictionary = sim.foreign_investments[region_id]
			for fi_bid in fi_map:
				var fi_lvl: int = int(fi_map[fi_bid])
				if fi_lvl > 0 and Data.BUILDINGS.has(fi_bid):
					sim.buildings[region_id][fi_bid] = int(sim.buildings[region_id].get(fi_bid, 0)) + fi_lvl
			sim.foreign_investments.erase(region_id)
		PopEngine.ensure_region_pop(sim, region_id)
	else:
		sim.buildings.erase(region_id)
		sim.private_levels.erase(region_id)
		sim.production_methods.erase(region_id)
		sim.foreign_capital.erase(region_id)
		sim.subsidized_buildings.erase(region_id)
		sim.region_decrees.erase(region_id)
		sim.state_labor.erase(region_id)
		sim.region_labor_factor.erase(region_id)
		sim.region_pops.erase(region_id)
		sim.region_va.erase(region_id)
		sim.region_gdp.erase(region_id)
		sim.colonial_states.erase(region_id)
		sim.colonial_pressure.erase(region_id)
		for qi in range(sim.queue.size() - 1, -1, -1):
			if str(sim.queue[qi].get("region", "")) == region_id:
				sim._refund_project(sim.queue[qi], 0.8)
				sim.queue.remove_at(qi)
		# 失去领土时将和平驻扎/总部设于该州的我方军团自动撤回首都，防止军团滞留他国境域
		if prev_owner == sim.player and new_owner != sim.player:
			var fallback_cap: String = sim.capital_region()
			var at_war_new: bool = (sim.conflict != null and not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war" and str(sim.conflict.state.get("target", "")) == new_owner)
			if fallback_cap != "" and fallback_cap != region_id:
				for a_rel in sim.armies:
					if str(a_rel.get("hq_region", "")) == region_id:
						a_rel["hq_region"] = fallback_cap
					if not at_war_new and str(a_rel.get("region", "")) == region_id:
						a_rel["region"] = fallback_cap
						a_rel["target_region"] = ""
						a_rel["path"] = []
	sim.colonial_tension.erase(region_id)
	sim.colonies.erase(region_id)
	# 修复循环判定 Bug：owners[region_id] 已改写，旧代码调 is_country_extinct(prev_owner) 会因 0 地块直接返回 true，导致永远跳过 _mark_country_extinct！
	if prev_owner != "" and prev_owner != new_owner and prev_owner != sim.player and sim.countries.has(prev_owner) and not bool(sim.countries[prev_owner].get("extinct", false)):
		var still_has := false
		for rk_chk in sim.owners:
			if str(sim.owners[rk_chk]) == prev_owner:
				still_has = true
				break
		if not still_has:
			DiplomacyEngine._mark_country_extinct(sim, prev_owner, new_owner)
	DiplomacyEngine.sync_dynamic_country_names(sim)
	if not defer_consolidate:
		consolidate_split_states(sim)


static func borders_country(sim, other_cid: String) -> bool:
	if other_cid == "" or other_cid == sim.player:
		return false
	for rid_b in sim.owners:
		if str(sim.owners[rid_b]) != sim.player:
			continue
		for nb_b in sim.regions_meta.get(str(rid_b), {}).get("neighbors", []):
			if str(sim.owners.get(str(nb_b), "")) == other_cid:
				return true
	return false


static func transfer_region(sim, region_id: String, new_owner: String) -> bool:
	sim.last_error = ""
	if not sim.owners.has(region_id) or not sim.countries.has(new_owner):
		sim.last_error = "无效的地区或目标国家。"
		return false
	var prev_owner: String = str(sim.owners.get(region_id, ""))
	if prev_owner == new_owner:
		return true
	var player_affected: bool = (prev_owner == sim.player) or (new_owner == sim.player) or (str(sim.countries.get(prev_owner, {}).get("subject_of", "")) == sim.player) or (str(sim.countries.get(new_owner, {}).get("subject_of", "")) == sim.player)
	_assign_region_owner(sim, region_id, new_owner)
	if player_affected:
		PopEngine.step_pops(sim, false)
		sim.recalculate()
		sim._cached_clout_key = ""
		sim._recompute_group_clouts()
	return true


static func transfer_regions(sim, region_ids: Array, new_owner: String) -> int:
	sim.last_error = ""
	if not sim.countries.has(new_owner):
		sim.last_error = "无效的目标国家。"
		return 0
	var count := 0
	var player_affected: bool = (new_owner == sim.player) or (str(sim.countries.get(new_owner, {}).get("subject_of", "")) == sim.player)
	for rid_v in region_ids:
		var rid: String = str(rid_v)
		if sim.owners.has(rid) and str(sim.owners[rid]) != new_owner:
			var prev_own_r: String = str(sim.owners[rid])
			if prev_own_r == sim.player or str(sim.countries.get(prev_own_r, {}).get("subject_of", "")) == sim.player:
				player_affected = true
			_assign_region_owner(sim, rid, new_owner, true)
			count += 1
	if count > 0:
		consolidate_split_states(sim)
		if player_affected:
			PopEngine.step_pops(sim, false)
			sim.recalculate()
			sim._cached_clout_key = ""
			sim._recompute_group_clouts()
	return count


static func has_treaty_port_in_state(sim, rid: String) -> bool:
	if bool(sim.regions_meta.get(rid, {}).get("is_treaty_port", false)):
		return true
	for sp_v in sim.region_splits.values():
		var sp_d: Dictionary = sp_v
		if bool(sp_d.get("is_treaty_port", false)):
			var p_s: String = str(sp_d.get("parent", ""))
			var a_s: String = str(sp_d.get("atlas_pid", ""))
			if p_s == rid or a_s == rid:
				return true
	return false


static func set_strait_policy(sim, strait_id: String, policy_id: String) -> bool:
	sim.last_error = ""
	if not Data.STRAIT_POLICIES.has(policy_id):
		sim.last_error = "无效的海峡通行政策。"
		return false
	var st_spec: Dictionary = {}
	for st in Data.STRAITS:
		if str(st.get("id", "")) == strait_id:
			st_spec = st
			break
	if st_spec.is_empty():
		sim.last_error = "未找到指定海峡。"
		return false
	var player_controls := false
	for srid_v in st_spec.get("regions", []):
		var ow: String = str(sim.owners.get(str(srid_v), ""))
		if ow == sim.player or (ow != "" and str(sim.countries.get(ow, {}).get("subject_of", "")) == sim.player):
			player_controls = true
			break
	if not player_controls:
		sim.last_error = "我方尚未控制该海峡沿岸要冲，无法变更通行规则。"
		return false
	sim.strait_policies[strait_id] = policy_id
	sim.world_state_rev += 1
	sim.recalculate(false, false)
	var st_short: String = str(st_spec.get("short_name", st_spec.get("name", strait_id)))
	var pol_nm: String = str(Data.STRAIT_POLICIES[policy_id].get("name", policy_id))
	sim.log_entry("调整海峡规制", "%s 通行政策调整为【%s】。" % [st_short, pol_nm])
	return true


static func set_strait_routing_mode(sim, mode_id: String) -> bool:
	sim.last_error = ""
	if not Data.STRAIT_ROUTING_MODES.has(mode_id):
		sim.last_error = "无效的海运绕行策略。"
		return false
	if sim.strait_routing_mode == mode_id:
		return true
	sim.strait_routing_mode = mode_id
	sim.recalculate()
	var nm: String = str(Data.STRAIT_ROUTING_MODES[mode_id].get("name", mode_id))
	sim.log_entry("调整远洋绕行策略", "商船海峡通行策略调整为【%s】。" % nm)
	return true


static func get_strait_detail(sim, strait_id: String) -> Dictionary:
	var st_spec: Dictionary = {}
	for st in Data.STRAITS:
		if str(st.get("id", "")) == strait_id:
			st_spec = st
			break
	if st_spec.is_empty():
		return {}
	var pol_id: String = str(sim.strait_policies.get(strait_id, "standard_toll"))
	var pol_spec: Dictionary = Data.STRAIT_POLICIES.get(pol_id, Data.STRAIT_POLICIES["standard_toll"])
	var bd_entry: Dictionary = {}
	for b_v in sim.strait_breakdown:
		if b_v is Dictionary and str(b_v.get("id", "")) == strait_id:
			bd_entry = b_v
			break
	var world_trade_scale: float = clampf(sim.gdp / 6000000.0, 0.65, 2.2)
	var suez_open: bool = ("build_suez" in sim.completed_decisions)
	var toll_mult: float = float(pol_spec.get("toll_mult", 1.0))
	var traf_mult: float = float(pol_spec.get("traffic_mult", 1.0))
	var ctrl_count := 0
	var banks: Array = []
	var regs: Array = st_spec.get("regions", [])
	for srid_v in regs:
		var srid: String = str(srid_v)
		var ow: String = str(sim.owners.get(srid, ""))
		var is_ours: bool = (ow == sim.player) or (ow != "" and str(sim.countries.get(ow, {}).get("subject_of", "")) == sim.player)
		if is_ours:
			ctrl_count += 1
		banks.append({
			"region_id": srid,
			"region_name": str(sim.regions_meta.get(srid, {}).get("name", srid)),
			"owner_id": ow,
			"owner_name": sim.country_name(ow) if ow != "" else "无主",
			"color": str(sim.countries.get(ow, {}).get("color", "7d8c78")),
			"is_ours": is_ours,
		})
	var ctrl_frac: float = float(ctrl_count) / maxf(1.0, float(regs.size()))
	var eff_traffic: float = float(bd_entry.get("traffic", float(st_spec.get("base_traffic", 250.0)) * traf_mult * world_trade_scale * (float(st_spec.get("suez_boost", 1.0)) if (strait_id == "bab_el_mandeb" and suez_open) else 1.0)))
	var eff_rate: float = float(bd_entry.get("effective_rate", float(st_spec.get("rate", 8.0)) * toll_mult))
	var potential: float = float(bd_entry.get("potential", eff_traffic * eff_rate))
	var own_inc: float = float(bd_entry.get("income", potential * ctrl_frac))
	var goods_rows: Array = []
	var g_keys: Array = st_spec.get("goods", [])
	for gi in range(g_keys.size()):
		var gk: String = str(g_keys[gi])
		var g_data: Dictionary = sim.goods.get(gk, Data.GOODS.get(gk, {}))
		var g_name: String = Data.good_display_name(gk)
		var g_px: float = float(g_data.get("price", Data.GOODS.get(gk, {}).get("base", 20.0)))
		var g_vol: float = eff_traffic * (0.28 - float(gi) * 0.035) * 1.8
		goods_rows.append({
			"id": gk,
			"name": g_name,
			"price": g_px,
			"weekly_volume": maxf(5.0, g_vol),
			"duty_share": own_inc / maxf(1.0, float(g_keys.size())),
		})
	return {
		"id": strait_id,
		"name": str(st_spec.get("name", strait_id)),
		"short_name": str(st_spec.get("short_name", st_spec.get("name", strait_id))),
		"convention": str(st_spec.get("convention", "《国际航运惯例》")),
		"desc": str(st_spec.get("desc", "")),
		"node_name": str({
			"baltic": "波罗的海航道",
			"med_mid": "地中海—黑海航道",
			"gibraltar": "直布罗陀—大西洋航道",
			"malacca": "马六甲—南中国海航道",
			"aden": "红海—亚丁湾航道",
			"persian_gulf": "波斯湾—印度洋航道",
		}.get(str(st_spec.get("node", "")), str(st_spec.get("node", "")))),
		"geo": st_spec.get("geo", [0.0, 0.0]),
		"policy_id": pol_id,
		"policy_name": str(pol_spec.get("name", pol_id)),
		"merchant_rule": str(pol_spec.get("merchant_rule", "")),
		"warship_rule": str(pol_spec.get("warship_rule", "")),
		"wartime_rule": str(pol_spec.get("wartime_rule", "")),
		"diplomacy_note": str(pol_spec.get("diplomacy_note", "")),
		"player_controls": ctrl_count > 0,
		"ctrl_frac": ctrl_frac,
		"banks": banks,
		"traffic": eff_traffic,
		"effective_rate": eff_rate,
		"potential_income": potential,
		"player_income": own_inc,
		"bypass_name": str(bd_entry.get("bypass_name", st_spec.get("bypass_name", "外海替代航线"))),
		"bypass_divert_ratio": float(bd_entry.get("bypass_divert_ratio", 0.0)),
		"strait_pass_ratio": float(bd_entry.get("strait_pass_ratio", 1.0)),
		"player_toll_paid": float(bd_entry.get("player_toll_paid", 0.0)),
		"player_divert_ratio": float(bd_entry.get("player_divert_ratio", 0.0)),
		"routing_mode": str(sim.strait_routing_mode),
		"goods": goods_rows,
	}


static func create_treaty_port(sim, parent_rid: String, new_owner: String, custom_port_name: String = "", preferred_prov_idx: int = -1, defer_population: bool = false) -> String:
	sim.last_error = ""
	if not sim.regions_meta.has(parent_rid) or not sim.owners.has(parent_rid) or not sim.countries.has(new_owner):
		sim.last_error = "条约港割让参数无效：目标州域或国家不存在。"
		return ""
	var orig_owner: String = str(sim.owners.get(parent_rid, ""))
	var src_meta: Dictionary = sim.regions_meta[parent_rid]
	if not bool(src_meta.get("is_treaty_port", false)) and has_treaty_port_in_state(sim, parent_rid):
		sim.last_error = "该地区已存在条约港，每个地区只能设立一个条约港。"
		return ""
	# 若该地块本身已是条约港飞地，或仅剩 1 块可通行省份，则直接移交主权并标记条约港
	var cur_passable: int = ProvinceAtlas.get_passable_count(parent_rid) if ProvinceAtlas.has_region(parent_rid) else 0
	if bool(src_meta.get("is_treaty_port", false)) or (ProvinceAtlas.has_region(parent_rid) and cur_passable <= 1):
		if orig_owner != new_owner:
			_assign_region_owner(sim, parent_rid, new_owner)
		src_meta["is_treaty_port"] = true
		if not src_meta.has("treaty_port_name"):
			src_meta["treaty_port_name"] = custom_port_name if custom_port_name != "" else str(src_meta.get("base_name", src_meta.get("name", parent_rid)))
		src_meta["coastal"] = true
		src_meta["resource"] = "港口"
		if not defer_population:
			PopEngine.step_pops(sim, false)
			sim.recalculate()
		sim.topology_rev += 1
		sim.world_state_rev += 1
		sim.owners_rev += 1
		return parent_rid

	var atlas_pid: String = parent_rid if ProvinceAtlas.has_region(parent_rid) else str(src_meta.get("parent_state", parent_rid))
	var excluded_indices: Array = []
	for sp_v in sim.region_splits.values():
		var sp_d: Dictionary = sp_v
		if str(sp_d.get("mode", "")) == "treaty_port" and str(sp_d.get("atlas_pid", sp_d.get("parent", ""))) == atlas_pid:
			if sp_d.has("prov_idx"):
				excluded_indices.append(int(sp_d["prov_idx"]))

	var pick: Dictionary = ProvinceAtlas.pick_treaty_port_province(atlas_pid, excluded_indices, preferred_prov_idx)
	if pick.is_empty() or int(pick.get("remaining_passable", 0)) <= 0:
		# 无可再拆分的独立省格时的安全回退：非真实省份测试区走传统小比例割分
		if not ProvinceAtlas.has_region(atlas_pid):
			var fb_id: String = split_region(sim, parent_rid, new_owner, custom_port_name, "ew", 0.20)
			if fb_id != "" and sim.regions_meta.has(fb_id):
				sim.regions_meta[fb_id]["is_treaty_port"] = true
				sim.regions_meta[fb_id]["treaty_port_host"] = orig_owner
			return fb_id
		_assign_region_owner(sim, parent_rid, new_owner)
		src_meta["is_treaty_port"] = true
		if not defer_population:
			PopEngine.step_pops(sim, false)
			sim.recalculate()
		return parent_rid

	var tp_slot: int = excluded_indices.size()
	var child_id: String = "%s__tp_%d" % [parent_rid, tp_slot]
	while sim.regions_meta.has(child_id):
		child_id += "_x"

	var port_name: String = custom_port_name.strip_edges()
	if port_name == "":
		var name_list: Array = EmpireData.TREATY_PORT_NAMES.get(parent_rid, EmpireData.TREATY_PORT_NAMES.get(atlas_pid, []))
		if tp_slot < name_list.size():
			port_name = str(name_list[tp_slot])
		elif not name_list.is_empty():
			port_name = "%s%d港" % [str(name_list[0]), tp_slot + 1]
		else:
			var base_rn: String = str(src_meta.get("base_name", src_meta.get("name", parent_rid)))
			port_name = base_rn + ("港" if not base_rn.ends_with("港") else "")
			if tp_slot > 0:
				port_name += str(tp_slot + 1)

	var short_owner: String = DiplomacyEngine.country_short_name(sim, new_owner)
	var full_label: String = "%s属%s" % [short_owner, port_name]
	var child_share: float = clampf(float(pick.get("area_share", 0.04)), 0.02, 0.14)
	var parent_share: float = 1.0 - child_share
	var orig_pop: float = maxf(0.02, float(src_meta.get("population", 0.1)))
	var orig_arable: int = maxi(2, int(src_meta.get("arable_land", 25)))
	var orig_area: float = maxf(0.01, float(src_meta.get("geo_area", 1.0)))
	var cgeo: Vector2 = pick.get("center_geo", Vector2.ZERO)

	var child_meta: Dictionary = src_meta.duplicate(true)
	child_meta["id"] = child_id
	child_meta["name"] = full_label
	child_meta["base_name"] = port_name
	child_meta["parent_state"] = parent_rid
	child_meta["coastal"] = true
	child_meta["is_treaty_port"] = true
	child_meta["treaty_port_name"] = port_name
	child_meta["treaty_port_host"] = orig_owner
	child_meta["resource"] = "港口"
	child_meta["geo_area"] = orig_area * child_share
	src_meta["geo_area"] = orig_area * parent_share
	child_meta["population"] = maxf(0.01, orig_pop * child_share)
	child_meta["arable_land"] = maxi(1, int(round(float(orig_arable) * child_share)))
	child_meta["center"] = [cgeo.x, cgeo.y]
	var c_nbrs: Array = [parent_rid]
	child_meta["neighbors"] = c_nbrs
	sim.regions_meta[child_id] = child_meta

	src_meta["population"] = maxf(0.01, orig_pop * parent_share)
	src_meta["arable_land"] = maxi(1, orig_arable - int(child_meta["arable_land"]))
	var p_nbrs: Array = src_meta.get("neighbors", []).duplicate()
	if not (child_id in p_nbrs):
		p_nbrs.append(child_id)
	src_meta["neighbors"] = p_nbrs

	var tp_order: int = sim.region_splits.size()
	sim.region_splits[child_id] = {
		"parent": parent_rid,
		"child": child_id,
		"label": full_label,
		"axis": "tp",
		"mode": "treaty_port",
		"prov_idx": int(pick.get("prov_idx", -1)),
		"atlas_pid": atlas_pid,
		"ratio": child_share,
		"owner": new_owner,
		"is_treaty_port": true,
		"port_name": port_name,
		"host_cid": orig_owner,
		"order": tp_order,
	}

	sim.owners[child_id] = new_owner
	sim.initial_owners[child_id] = orig_owner
	sim.world_state_rev += 1
	sim.topology_rev += 1
	sim.owners_rev += 1

	if sim.region_pops.has(parent_rid):
		var rp_src: Dictionary = sim.region_pops[parent_rid]
		var rp_child: Dictionary = rp_src.duplicate(true)
		rp_src["pop_m"] = maxf(0.01, float(rp_src.get("pop_m", orig_pop)) * parent_share)
		rp_src["rad"] = float(rp_src.get("rad", 0.0)) * parent_share
		rp_src["loy"] = float(rp_src.get("loy", 0.0)) * parent_share
		rp_src["sub_va"] = float(rp_src.get("sub_va", 0.0)) * parent_share
		rp_src["civic_va"] = float(rp_src.get("civic_va", 0.0)) * parent_share
		var st_src: Array = rp_src.get("strata", [])
		var st_ch: Array = []
		for si in range(st_src.size()):
			var sv: float = float(st_src[si])
			st_src[si] = sv * parent_share
			st_ch.append(sv * child_share)
		if new_owner == sim.player:
			rp_child["pop_m"] = maxf(0.01, float(rp_child.get("pop_m", orig_pop)) * child_share)
			rp_child["rad"] = float(rp_child.get("rad", 0.0)) * child_share
			rp_child["loy"] = float(rp_child.get("loy", 0.0)) * child_share
			rp_child["sub_va"] = float(rp_child.get("sub_va", 0.0)) * child_share
			rp_child["civic_va"] = float(rp_child.get("civic_va", 0.0)) * child_share
			rp_child["strata"] = st_ch
			sim.region_pops[child_id] = rp_child

	if new_owner == sim.player:
		sim.buildings[child_id] = {"port": 1, "trade_center": 1}
		sim.private_levels[child_id] = {}
		sim.production_methods[child_id] = sim.production_methods.get(parent_rid, {}).duplicate()
		if orig_owner != "" and orig_owner != sim.player:
			if not (orig_owner in sim.treaty_ports):
				sim.treaty_ports.append(orig_owner)
			if not (orig_owner in sim.open_market_targets):
				sim.open_market_targets.append(orig_owner)
			if not (orig_owner in sim.trade_pacts):
				sim.trade_pacts.append(orig_owner)
	else:
		sim.buildings.erase(child_id)
		sim.private_levels.erase(child_id)
		sim.production_methods.erase(child_id)
		if sim.ai_ledgers.has(new_owner) and orig_owner != "" and orig_owner != new_owner:
			var nd_ai: Dictionary = sim.ai_ledgers[new_owner]
			if not nd_ai.has("diplo") or not (nd_ai["diplo"] is Dictionary):
				nd_ai["diplo"] = {}
			var tp_ai: Array = nd_ai["diplo"].get("treaty_ports", [])
			if not (orig_owner in tp_ai):
				tp_ai.append(orig_owner)
			nd_ai["diplo"]["treaty_ports"] = tp_ai

	sim.conflict.set_display_names(sim.countries, sim.regions_meta)
	DiplomacyEngine.sync_split_state_names(sim)
	if not defer_population:
		PopEngine.step_pops(sim, false)
		sim.recalculate()
		sim._cached_clout_key = ""
		sim._recompute_group_clouts()
	sim.log_entry("开辟条约港", "%s自%s（%s）割让真实港口省份「%s」归%s设立条约港飞地！" % [sim.country_name(orig_owner), str(src_meta.get("name", parent_rid)), sim.country_name(orig_owner), full_label, sim.country_name(new_owner)])
	return child_id


static func split_region(sim, region_id: String, new_owner: String, split_label: String = "", axis: String = "ns", ratio: float = 0.5) -> String:
	sim.last_error = ""
	if not sim.regions_meta.has(region_id) or not sim.owners.has(region_id) or not sim.countries.has(new_owner):
		sim.last_error = "划界分割参数无效：目标地区或国家不存在。"
		return ""
	var norm_axis: String = "ew" if axis == "ew" else "ns"
	var child_share: float = clampf(ratio, 0.2, 0.8)
	var parent_share: float = 1.0 - child_share
	var src_meta: Dictionary = sim.regions_meta[region_id]
	var child_id: String = "%s__dyn_%d" % [region_id, sim.region_splits.size()]
	while sim.regions_meta.has(child_id):
		child_id += "_x"

	var orig_pop: float = maxf(0.02, float(src_meta.get("population", 0.1)))
	var orig_arable: int = maxi(2, int(src_meta.get("arable_land", 25)))
	var src_center: Array = src_meta.get("center", [0.0, 0.0])
	var cx: float = float(src_center[0]) if src_center.size() >= 1 else 0.0
	var cy: float = float(src_center[1]) if src_center.size() >= 2 else 0.0
	var dx: float = 0.65 if norm_axis == "ew" else 0.0
	var dy: float = 0.45 if norm_axis == "ns" else 0.0

	var child_name: String = split_label.strip_edges()
	if child_name == "":
		child_name = "%s（%s分区）" % [str(src_meta.get("name", region_id)), "东" if norm_axis == "ew" else "南"]

	var child_meta: Dictionary = src_meta.duplicate(true)
	child_meta["id"] = child_id
	child_meta["base_name"] = str(src_meta.get("base_name", src_meta.get("name", region_id)))
	var orig_area: float = maxf(0.01, float(src_meta.get("geo_area", 1.0)))
	child_meta["geo_area"] = orig_area * child_share
	src_meta["geo_area"] = orig_area * parent_share
	child_meta["name"] = child_name
	child_meta["parent_state"] = str(src_meta.get("parent_state", region_id))
	child_meta["population"] = maxf(0.01, orig_pop * child_share)
	child_meta["arable_land"] = maxi(1, int(round(float(orig_arable) * child_share)))
	child_meta["center"] = [cx + dx, cy - dy]
	var child_nbrs: Array = src_meta.get("neighbors", []).duplicate()
	if not (region_id in child_nbrs):
		child_nbrs.append(region_id)
	child_meta["neighbors"] = child_nbrs
	sim.regions_meta[child_id] = child_meta

	src_meta["population"] = maxf(0.01, orig_pop * parent_share)
	src_meta["arable_land"] = maxi(1, orig_arable - int(child_meta["arable_land"]))
	src_meta["center"] = [cx - dx, cy + dy]
	var par_nbrs: Array = src_meta.get("neighbors", []).duplicate()
	if not (child_id in par_nbrs):
		par_nbrs.append(child_id)
	src_meta["neighbors"] = par_nbrs

	sim.region_splits[child_id] = {
		"parent": region_id,
		"child": child_id,
		"label": child_name,
		"axis": norm_axis,
		"ratio": child_share,
		"owner": new_owner,
	}

	var src_owner: String = str(sim.owners[region_id])
	sim.initial_owners[child_id] = src_owner
	sim.owners[child_id] = new_owner
	sim.world_state_rev += 1
	sim.owners_rev += 1

	if src_owner == sim.player and sim.buildings.has(region_id):
		var src_blds: Dictionary = sim.buildings[region_id]
		var par_blds: Dictionary = {}
		var chd_blds: Dictionary = {}
		for bid in src_blds:
			var total_lvl: int = int(src_blds[bid])
			if total_lvl <= 0:
				continue
			var par_lvl: int = maxi(1, int(round(float(total_lvl) * parent_share))) if total_lvl >= 2 else 1
			var chd_lvl: int = total_lvl - par_lvl
			if total_lvl == 1 and child_share > 0.55:
				par_lvl = 0
				chd_lvl = 1
			if par_lvl > 0:
				par_blds[bid] = par_lvl
			if chd_lvl > 0:
				chd_blds[bid] = chd_lvl
		sim.buildings[region_id] = par_blds
		var par_priv: Dictionary = {}
		var chd_priv: Dictionary = {}
		var src_priv: Dictionary = sim.private_levels.get(region_id, {})
		for bid_p in src_priv:
			var pv: int = mini(int(src_priv[bid_p]), int(par_blds.get(bid_p, 0)) + int(chd_blds.get(bid_p, 0)))
			var pp: int = mini(pv, int(par_blds.get(bid_p, 0)))
			var cp: int = mini(pv - pp, int(chd_blds.get(bid_p, 0)))
			if pp > 0:
				par_priv[bid_p] = pp
			if cp > 0:
				chd_priv[bid_p] = cp
		sim.private_levels[region_id] = par_priv
		if sim.foreign_capital.has(region_id):
			var par_fc: Dictionary = {}
			var src_fc: Dictionary = sim.foreign_capital[region_id]
			for bid_fc in src_fc:
				var max_par_fc: int = maxi(0, int(par_blds.get(bid_fc, 0)) - int(par_priv.get(bid_fc, 0)))
				if max_par_fc <= 0:
					continue
				var out_c: Dictionary = {}
				var used_fc: int = 0
				for fc_cid in src_fc[bid_fc]:
					var allow: int = mini(int(src_fc[bid_fc][fc_cid]), max_par_fc - used_fc)
					if allow > 0:
						out_c[fc_cid] = allow
						used_fc += allow
				if not out_c.is_empty():
					par_fc[bid_fc] = out_c
			if par_fc.is_empty():
				sim.foreign_capital.erase(region_id)
			else:
				sim.foreign_capital[region_id] = par_fc
		if new_owner == sim.player:
			sim.buildings[child_id] = chd_blds if not chd_blds.is_empty() else {"farm": 1}
			sim.private_levels[child_id] = chd_priv if not chd_blds.is_empty() else {}
			sim.production_methods[child_id] = sim.production_methods.get(region_id, {}).duplicate()
		if sim.region_pops.has(region_id):
			var rp_src: Dictionary = sim.region_pops[region_id]
			var rp_child: Dictionary = rp_src.duplicate(true)
			rp_src["pop_m"] = float(rp_src.get("pop_m", orig_pop)) * parent_share
			rp_src["rad"] = float(rp_src.get("rad", 0.0)) * parent_share
			rp_src["loy"] = float(rp_src.get("loy", 0.0)) * parent_share
			rp_src["sub_va"] = float(rp_src.get("sub_va", 0.0)) * parent_share
			rp_src["civic_va"] = float(rp_src.get("civic_va", 0.0)) * parent_share
			var st_src: Array = rp_src.get("strata", [])
			var st_ch: Array = []
			for i in range(st_src.size()):
				var sv: float = float(st_src[i])
				st_src[i] = sv * parent_share
				st_ch.append(sv * child_share)
			if new_owner == sim.player:
				rp_child["pop_m"] = maxf(0.01, float(rp_child.get("pop_m", orig_pop)) * child_share)
				rp_child["rad"] = float(rp_child.get("rad", 0.0)) * child_share
				rp_child["loy"] = float(rp_child.get("loy", 0.0)) * child_share
				rp_child["sub_va"] = float(rp_child.get("sub_va", 0.0)) * child_share
				rp_child["civic_va"] = float(rp_child.get("civic_va", 0.0)) * child_share
				rp_child["strata"] = st_ch
				sim.region_pops[child_id] = rp_child
	elif new_owner == sim.player:
		_assign_region_owner(sim, child_id, new_owner)

	sim.conflict.set_display_names(sim.countries, sim.regions_meta)
	DiplomacyEngine.sync_split_state_names(sim)
	PopEngine.step_pops(sim, false)
	sim.recalculate()
	sim._cached_clout_key = ""
	sim._recompute_group_clouts()
	sim.log_entry("划界分治", "%s已沿%s线划出%s，归属%s管辖。" % [str(src_meta.get("name", region_id)), "东西向" if norm_axis == "ns" else "南北向", child_name, sim.country_name(new_owner)])
	return child_id


