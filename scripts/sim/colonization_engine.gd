extends RefCounted
## Whole-state colonization engine: access/claims/malaria/climate rules, expedition launch, sequential state advancement, and abandonment.

const Data = preload("res://scripts/game_data.gd")
const CommonEvents = preload("res://scripts/data/common_events.gd")
const ProvinceAtlas = preload("res://scripts/data/province_atlas.gd")


static func _map_lat_to_real_lat(map_lat: float) -> float:
	# Convert Vic3 map latitude (~0.972 * wgs84_lat - 12.59) back to true WGS84 latitude
	return clampf((map_lat + 12.59) / 0.972, -85.0, 85.0)



static func region_malaria_tier(sim, region_id: String) -> int:
	var rm: Dictionary = sim.regions_meta.get(region_id, {})
	if rm.is_empty():
		return 0
	if rm.has("malaria"):
		return clampi(int(rm.malaria), 0, 2)
	var terrain: String = str(rm.get("terrain", ""))
	if terrain != "热带雨林":
		return 0
	var center: Array = rm.get("center", [0.0, 45.0])
	var lon: float = float(center[0])
	var lat: float = _map_lat_to_real_lat(float(center[1]))
	if absf(lat) > 18.0:
		return 0
	if (lon >= 5.0 and lon <= 35.0 and lat >= -14.0 and lat <= 8.0) or (lon <= -48.0 and lat >= -14.0 and lat <= 6.0):
		return 2
	return 1



static func _is_africa_interior(rmeta: Dictionary) -> bool:
	var c: Array = rmeta.get("center", [0.0, 45.0])
	var lon: float = float(c[0])
	var lat: float = _map_lat_to_real_lat(float(c[1]))
	return lon >= -18.0 and lon <= 52.0 and lat >= -26.0 and lat <= 28.0 and not bool(rmeta.get("coastal", false))



static func _is_sub_saharan_malaria_zone(rmeta: Dictionary) -> bool:
	var c: Array = rmeta.get("center", [0.0, 45.0])
	var lon: float = float(c[0])
	var lat: float = _map_lat_to_real_lat(float(c[1]))
	return lon >= -20.0 and lon <= 52.0 and lat >= -20.0 and lat <= 20.0



static func colonial_competitors(sim, rid: String) -> Array:
	var out: Array = []
	for cid_v in sim.ai_ledgers.keys():
		var cid: String = str(cid_v)
		var cols: Dictionary = sim.DiplomacyEngine._diplo_view(sim, cid).get("colonies", {})
		if not cols.has(rid):
			continue
		var prog: float = float(cols[rid])
		out.append({"cid": cid, "progress": prog, "score": sim.DiplomacyEngine.ai_power(sim, cid) * 0.4 + prog * 0.6})
	return out



static func _colony_market_access(sim, rid: String) -> float:
	# 补给线市场接入：陆邻据点取最优邻接本土州，跨海据点取首都。
	var best: float = -1.0
	for nb in sim.regions_meta.get(rid, {}).get("neighbors", []):
		var nrid: String = str(nb)
		if str(sim.owners.get(nrid, "")) == sim.player and sim.market_access.has(nrid):
			best = maxf(best, float(sim.market_access[nrid]))
	if best < 0.0:
		var cap: String = sim.capital_region()
		best = float(sim.market_access.get(cap, 1.0))
	return best



static func is_colonizable_owner(sim, cid: String) -> bool:
	if cid == "" or cid == sim.player or not sim.countries.has(cid):
		return false
	var c: Dictionary = sim.countries[cid]
	if bool(c.get("playable", false)) or str(c.get("subject_of", "")) != "":
		return false
	return bool(c.get("decentralized", false)) or bool(c.get("colonizable", false))


## 已完成殖民并入版图的地块永久登记，不再回到「可殖民」池（修复反复殖民）。
static func is_region_colonized(sim, region_id: String) -> bool:
	var reg: Dictionary = sim.get("colonized_regions") if sim.get("colonized_regions") is Dictionary else {}
	return reg.has(region_id)


static func mark_region_colonized(sim, region_id: String, cid: String) -> void:
	if not (sim.get("colonized_regions") is Dictionary):
		sim.set("colonized_regions", {})
	var reg: Dictionary = sim.get("colonized_regions")
	reg[region_id] = {"by": cid, "week": int(sim.week)}


## 地块宣称：任何松散部落地块只要带 claims，就是宣称国的专属殖民权。
## 未在地块上宣称的国家（包括其宗主）一律不得殖民该地块。
static func region_claims(sim, region_id: String) -> Array:
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	if not is_colonizable_owner(sim, str(sim.owners.get(region_id, ""))):
		return []
	var out: Array = []
	for c_v in Array(rmeta.get("claims", [])):
		var c: String = str(c_v)
		if c != "" and sim.countries.has(c) and not (c in out):
			out.append(c)
	return out


static func region_claim_allows(sim, region_id: String, cid: String = "") -> bool:
	var who: String = cid if cid != "" else str(sim.player)
	var claims: Array = region_claims(sim, region_id)
	if claims.is_empty():
		return true
	return who in claims


static func region_claim_names(sim, region_id: String) -> String:
	var out: String = ""
	for c_v in region_claims(sim, region_id):
		var nm: String = sim.country_name(str(c_v))
		out = out + ("、" if out != "" else "") + nm
	return out


static func _active_colonial_mode(sim) -> String:
	var law_mode: String = sim.active_colonial_law()
	if law_mode != "":
		return law_mode
	for c_id in sim.companies:
		if str(sim.company_charters.get(c_id, "")) == "colonial":
			return "frontier_colonization"
	return ""


static func colony_province_count(rmeta: Dictionary, rid_override: String = "") -> int:
	var rid: String = rid_override if rid_override != "" else str(rmeta.get("id", ""))
	if rid != "" and ProvinceAtlas.has_region(rid):
		return ProvinceAtlas.get_passable_count(rid)
	var pop: float = clampf(float(rmeta.get("population", 0.25)), 0.02, 5.0)
	var area_v: float = float(rmeta.get("area", 0.0))
	var area_bonus: float = clampf(sqrt(maxf(0.0, area_v)) * 0.85, 0.0, 10.0) if area_v > 0.0 else clampf(float(rmeta.get("arable_land", 15)) * 0.14, 0.0, 8.0)
	return clampi(int(round(20.0 + sqrt(pop) * 7.5 + area_bonus)), 20, 36)


static func _colony_origin_geo(sim, region_id: String, colonizer_cid: String) -> Array:
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	var rc: Array = rmeta.get("center", [0.0, 0.0])
	var rx: float = float(rc[0]) if rc.size() >= 1 else 0.0
	var ry: float = float(rc[1]) if rc.size() >= 2 else 0.0
	var best_n: Array = []
	var best_d2: float = 1e18
	for nb in ProvinceAtlas.passable_neighbors_for_sim(sim, region_id):
		var nrid: String = str(nb)
		if str(sim.owners.get(nrid, "")) == colonizer_cid and sim.regions_meta.has(nrid):
			var nc: Array = sim.regions_meta[nrid].get("center", rc)
			if nc.size() >= 2:
				var dx: float = float(nc[0]) - rx
				var dy: float = float(nc[1]) - ry
				var d2: float = dx * dx + dy * dy
				if d2 < best_d2:
					best_d2 = d2
					best_n = nc
	if not best_n.is_empty():
		return [lerpf(rx, float(best_n[0]), 0.55), lerpf(ry, float(best_n[1]), 0.55)]
	var cap_rid: String = str(sim.capital_region()) if colonizer_cid == sim.player else str(sim.countries.get(colonizer_cid, {}).get("default_region", ""))
	if cap_rid != "" and sim.regions_meta.has(cap_rid):
		var cc: Array = sim.regions_meta[cap_rid].get("center", rc)
		if cc.size() >= 2:
			var v := Vector2(float(cc[0]) - rx, float(cc[1]) - ry)
			if v.length_squared() > 0.01:
				var vn := v.normalized()
				return [rx + vn.x * 1.4, ry + vn.y * 1.1]
	return [rx, ry - 0.8]


static func _sync_colony_state_from_pct(sim, rid: String, pct: float, owner_cid: String = "") -> Dictionary:
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var total_p: int = maxi(1, colony_province_count(rmeta, rid))
	var raw_p: float = clampf(pct / 100.0, 0.0, 0.999) * float(total_p)
	var prev_cs: Dictionary = sim.colony_states.get(rid, {})
	var claimed_p: int = clampi(int(floor(raw_p)), 0, maxi(1, total_p - 1))
	var tile_prog: float = clampf((raw_p - float(claimed_p)) * 100.0, 0.0, 99.9)
	var own_s: String = owner_cid if owner_cid != "" else str(prev_cs.get("owner_cid", sim.player))
	var origin: Array = prev_cs.get("origin", [])
	if origin.size() < 2 or str(prev_cs.get("owner_cid", "")) != own_s:
		origin = _colony_origin_geo(sim, rid, own_s)
	var cs: Dictionary = {
		"total_provinces": total_p,
		"claimed_provinces": claimed_p,
		"tile_progress": tile_prog,
		"origin": origin,
		"owner_cid": own_s,
	}
	sim.colony_states[rid] = cs
	return cs


static func _colony_climate_mult(rmeta: Dictionary) -> float:
	var terrain: String = str(rmeta.get("terrain", ""))
	var center: Array = rmeta.get("center", [0.0, 45.0])
	var lat: float = absf(_map_lat_to_real_lat(float(center[1]))) if center.size() >= 2 else 35.0
	if terrain in ["沙漠", "荒漠", "冻土", "苔原", "冰原"] or lat >= 58.0:
		return 0.62
	if terrain in ["高原", "山地", "热带雨林", "沼泽"]:
		return 0.78
	if terrain in ["草原", "丘陵", "疏林"]:
		return 0.90
	return 1.00


static var _ps_index_sim_id: int = 0
static var _ps_index_topo_rev: int = -1
static var _ps_index_meta_n: int = -1
static var _ps_index_cache: Dictionary = {}
static var _ps_name_cache: Dictionary = {}


static func _state_siblings_index(sim) -> Dictionary:
	var sid: int = sim.get_instance_id()
	var rev: int = int(sim.topology_rev)
	var mn: int = sim.regions_meta.size()
	if sid == _ps_index_sim_id and rev == _ps_index_topo_rev and mn == _ps_index_meta_n and not _ps_index_cache.is_empty():
		return _ps_index_cache
	var idx: Dictionary = {}
	var nms: Dictionary = {}
	for rid_v in sim.regions_meta:
		var rid: String = str(rid_v)
		var rm: Dictionary = sim.regions_meta[rid_v]
		var ps: String = str(rm.get("parent_state", ""))
		if ps == "":
			ps = rid
		if not idx.has(ps):
			idx[ps] = []
		(idx[ps] as Array).append(rid)
		if not nms.has(ps):
			var nm: String = str(rm.get("name", rid))
			if nm.find("属") < 0 and nm.find("（") < 0:
				nms[ps] = nm
	_ps_index_sim_id = sid
	_ps_index_topo_rev = rev
	_ps_index_meta_n = mn
	_ps_index_cache = idx
	_ps_name_cache = nms
	return idx


static func state_parent_id(sim, region_id: String) -> String:
	if region_id == "":
		return ""
	var ps: String = str(sim.regions_meta.get(region_id, {}).get("parent_state", ""))
	return ps if ps != "" else region_id


static func state_display_name(sim, parent_state_id: String, fallback_rid: String = "") -> String:
	var idx: Dictionary = _state_siblings_index(sim)
	if _ps_name_cache.has(parent_state_id):
		return str(_ps_name_cache[parent_state_id])
	var group: Array = idx.get(parent_state_id, [])
	var fallback_nm := ""
	if not group.is_empty():
		fallback_nm = str(sim.regions_meta.get(str(group[0]), {}).get("name", str(group[0])))
	var raw: String = fallback_nm if fallback_nm != "" else str(sim.regions_meta.get(fallback_rid, {}).get("name", fallback_rid))
	var shu_i: int = raw.find("属")
	if shu_i >= 0 and shu_i + 1 < raw.length():
		raw = raw.substr(shu_i + 1)
	var par_i: int = raw.find("（")
	if par_i > 0:
		raw = raw.substr(0, par_i)
	_ps_name_cache[parent_state_id] = raw
	return raw


static func colonizable_state_siblings(sim, region_id: String, cid: String = "") -> Array[String]:
	var out: Array[String] = []
	var ps: String = state_parent_id(sim, region_id)
	if ps == "":
		return out
	var eff_cid: String = cid if cid != "" else str(sim.player)
	var group: Array = _state_siblings_index(sim).get(ps, [])
	var scored: Array = []
	for rid_v in group:
		var rid: String = str(rid_v)
		if is_region_colonized(sim, rid):
			continue
		var owner_id: String = str(sim.owners.get(rid, ""))
		if not is_colonizable_owner(sim, owner_id):
			continue
		if not region_claim_allows(sim, rid, eff_cid):
			continue
		if ProvinceAtlas.is_fully_impassable(rid):
			continue
		var rm: Dictionary = sim.regions_meta.get(rid, {})
		if colony_province_count(rm, rid) <= 0:
			continue
		var is_adj := false
		for nb in ProvinceAtlas.passable_neighbors_for_sim(sim, rid):
			if str(sim.owners.get(str(nb), "")) == eff_cid:
				is_adj = true
				break
		var tier: int = 2 if is_adj else (1 if bool(rm.get("coastal", false)) else 0)
		scored.append({
			"rid": rid,
			"tier": tier,
			"clicked": 1 if rid == region_id else 0,
			"pop": float(rm.get("population", 0.1)),
		})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.tier) != int(b.tier):
			return int(a.tier) > int(b.tier)
		if int(a.clicked) != int(b.clicked):
			return int(a.clicked) > int(b.clicked)
		if absf(float(a.pop) - float(b.pop)) > 1e-4:
			return float(a.pop) > float(b.pop)
		return str(a.rid) < str(b.rid)
	)
	for s_it in scored:
		out.append(str(s_it.rid))
	return out


static func active_colony_state_siblings(sim, region_id: String) -> Array[String]:
	var out: Array[String] = []
	var ps: String = state_parent_id(sim, region_id)
	if ps == "":
		return out
	for crid_v in sim.colonies.keys():
		var crid: String = str(crid_v)
		if state_parent_id(sim, crid) == ps:
			out.append(crid)
	out.sort()
	return out


static func state_colony_summary(sim, region_id: String) -> Dictionary:
	var ps: String = state_parent_id(sim, region_id)
	var st_name: String = state_display_name(sim, ps, region_id)
	var active_rids: Array[String] = active_colony_state_siblings(sim, region_id)
	var tot_p := 0
	var clm_p := 0
	var max_ten := 0.0
	var any_paused := false
	var primary_rid: String = region_id
	var best_prog := -1.0
	var active_tile_prog := 0.0
	for crid in active_rids:
		var rm: Dictionary = sim.regions_meta.get(crid, {})
		var cs: Dictionary = sim.colony_states.get(crid, {}) if sim.colony_states is Dictionary else {}
		var tp: int = maxi(1, int(cs.get("total_provinces", colony_province_count(rm, crid))))
		var raw_c = sim.colonies.get(crid, 0.0)
		var pct: float = float(raw_c.get("progress", 0.0)) if raw_c is Dictionary else float(raw_c)
		var cp: int = int(cs.get("claimed_provinces", -1))
		if cp < 0:
			cp = clampi(int(floor(clampf(pct / 100.0, 0.0, 0.999) * float(tp))), 1 if pct >= 0.5 else 0, maxi(1, tp - 1))
		var tprog: float = float(cs.get("tile_progress", clampf((pct / 100.0 * float(tp) - float(cp)) * 100.0, 0.0, 99.9)))
		tot_p += tp
		clm_p += clampi(cp, 0, tp)
		max_ten = maxf(max_ten, float(sim.colonial_tension.get(crid, 0.0)))
		if bool(cs.get("paused_interest", false)):
			any_paused = true
		var score_p: float = float(cp) * 100.0 + tprog + (0.01 if crid == region_id else 0.0)
		if score_p > best_prog:
			best_prog = score_p
			primary_rid = crid
			active_tile_prog = tprog
	if active_rids.is_empty():
		var sibs: Array[String] = colonizable_state_siblings(sim, region_id)
		for sr_id_s in sibs:
			tot_p += colony_province_count(sim.regions_meta.get(sr_id_s, {}), sr_id_s)
		if not sibs.is_empty():
			primary_rid = sibs[0]
	var whole_prog: float = clampf(((float(clm_p) + active_tile_prog / 100.0) / float(maxi(1, tot_p))) * 100.0, 0.0, 99.9) if not active_rids.is_empty() else 0.0
	return {
		"parent_state": ps,
		"state_name": st_name,
		"active_rids": active_rids,
		"primary_rid": primary_rid,
		"claimed_provinces": clm_p,
		"total_provinces": tot_p,
		"progress": whole_prog,
		"tile_progress": active_tile_prog,
		"paused_interest": any_paused,
		"max_tension": max_ten,
		"parts_count": active_rids.size() if not active_rids.is_empty() else colonizable_state_siblings(sim, region_id).size(),
	}


static func active_state_colony_summaries(sim) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (sim.colonies is Dictionary) or (sim.colonies as Dictionary).is_empty():
		return out
	var seen_ps: Dictionary = {}
	for crid_v in sim.colonies.keys():
		var crid: String = str(crid_v)
		var ps: String = state_parent_id(sim, crid)
		if seen_ps.has(ps):
			continue
		seen_ps[ps] = true
		out.append(state_colony_summary(sim, crid))
	return out


static func state_colonization_access(sim, region_id: String, mode_override: String = "", check_interest: bool = true, cid: String = "") -> Dictionary:
	var ps: String = state_parent_id(sim, region_id)
	var st_name: String = state_display_name(sim, ps, region_id)
	var sibs: Array[String] = colonizable_state_siblings(sim, region_id, cid)
	if sibs.is_empty():
		var fb: Dictionary = region_colonization_access(sim, region_id, mode_override, check_interest, cid)
		fb["parent_state"] = ps
		fb["state_name"] = st_name
		fb["parts"] = []
		fb["entry_rid"] = region_id
		return fb
	var best_ok: Dictionary = {}
	var best_entry := ""
	var best_tier := -1
	var first_block: Dictionary = {}
	for sib in sibs:
		var a: Dictionary = region_colonization_access(sim, sib, mode_override, check_interest, cid)
		if bool(a.get("ok", false)):
			var t: int = 2 if str(a.get("mode", "")) == "adjacent" else 1
			if t > best_tier or (t == best_tier and sib == region_id):
				best_tier = t
				best_ok = a
				best_entry = sib
		elif first_block.is_empty() or (str(a.get("mode", "")) == "blocked_interest" and str(first_block.get("mode", "")) != "blocked_interest"):
			first_block = a
	if not best_ok.is_empty():
		var res_ok: Dictionary = best_ok.duplicate()
		res_ok["parent_state"] = ps
		res_ok["state_name"] = st_name
		res_ok["parts"] = sibs
		res_ok["entry_rid"] = best_entry
		return res_ok
	var res_blk: Dictionary = first_block.duplicate() if not first_block.is_empty() else region_colonization_access(sim, region_id, mode_override, check_interest, cid)
	res_blk["parent_state"] = ps
	res_blk["state_name"] = st_name
	res_blk["parts"] = sibs
	res_blk["entry_rid"] = sibs[0]
	return res_blk


static func colonial_growth_pool(sim) -> Dictionary:
	var mode: String = _active_colonial_mode(sim)
	if mode == "":
		return {"pool": 0.0, "active": 0, "per_colony": 0.0, "inc_pop": 0.0}
	var inc_pop_m := 0.0
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) == sim.player and not sim.colonial_states.has(rid_v):
			var r_p: float = float(sim.region_pops.get(rid_v, {}).get("pop_m", sim.regions_meta.get(rid_v, {}).get("population", 0.1)))
			inc_pop_m += r_p
	# 19世纪真实拓殖速率标定：1836开局温带陆邻边疆约5-7年/州，荒漠/极地约8-12年，
	# 后期随殖民机构、奎宁/防疟与文明使命科技逐步提速至1880年代瓜分非洲节奏。
	var pop_fac: float = clampf(0.88 + sqrt(maxf(inc_pop_m, 0.1)) * 0.085, 0.88, 1.95)
	var base_rate: float = 10.5 if mode == "frontier_colonization" else (6.4 if mode == "colonial_exploitation" else 8.2)
	var mult: float = pop_fac
	var col_inst: int = int(sim.institution_levels.get("colonial", 0))
	mult *= (1.0 + float(col_inst) * 0.18)
	if "civilizing_mission" in sim.completed_tech:
		mult *= 1.30
	mult *= 1.0 + sim.tech_mod("colon")
	if "colonial_offices" in sim.power_bloc.get("principles", []):
		mult *= 1.20
	for cid_comp in sim.companies:
		if str(sim.company_charters.get(cid_comp, "")) == "colonial":
			mult *= 1.20
			break
	var total_pool: float = base_rate * mult
	# 按完整州（parent_state）合并计额，避免同一州的多个分属部落地块重复摊薄殖民成长池
	var active_states: Dictionary = {}
	for col_rid in sim.colonies:
		var crid_s := str(col_rid)
		var ps_c := state_parent_id(sim, crid_s)
		if active_states.has(ps_c):
			continue
		var acc_c: Dictionary = state_colonization_access(sim, crid_s, mode, true)
		if bool(acc_c.get("ok", false)):
			active_states[ps_c] = true
	var active_n: int = active_states.size()
	# 与 AI 列强同口径的分摊曲线：多线并行增加边际负担但不会令每条线彻底停摆
	var split_div: float = 1.0 + maxf(0.0, float(maxi(1, active_n) - 1)) * 0.65
	var per_col: float = total_pool / split_div
	return {"pool": total_pool, "active": active_n, "per_colony": per_col, "inc_pop": inc_pop_m}


static func region_colonization_access(sim, region_id: String, mode_override: String = "", check_interest: bool = true, cid: String = "") -> Dictionary:
	var mode: String = mode_override if mode_override != "" else _active_colonial_mode(sim)
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	if rmeta.is_empty():
		return {"ok": false, "mode": "none", "sr": "", "sr_name": "", "reason": "未知的地区。"}
	var sr_id: String = Data.strategic_region_for(rmeta)
	var sr_name: String = Data.strategic_region_name(sr_id)
	if is_region_colonized(sim, region_id):
		return {"ok": false, "mode": "blocked_colonized", "sr": sr_id, "sr_name": sr_name, "reason": "该地块已完成殖民并入版图，不可重复殖民。"}
	if not region_claim_allows(sim, region_id, cid):
		return {"ok": false, "mode": "blocked_claim", "sr": sr_id, "sr_name": sr_name, "reason": "该地块由%s专属宣称，其他国家不得殖民。" % region_claim_names(sim, region_id)}
	if ProvinceAtlas.is_fully_impassable(region_id):
		return {"ok": false, "mode": "blocked_impassable", "sr": sr_id, "sr_name": sr_name, "reason": "该地区全境为不可通行无人区，无法建立殖民据点。"}
	if mode == "":
		return {"ok": false, "mode": "none", "sr": sr_id, "sr_name": sr_name, "reason": "需先颁布《边疆拓殖》《殖民移民》或《殖民剥削》法案（或授予特许公司殖民宪章）。"}
	if check_interest and not sim.has_active_interest(sr_id):
		return {"ok": false, "mode": "blocked_interest", "sr": sr_id, "sr_name": sr_name, "reason": "需先在【%s】战略区宣告并激活国家利益，方可开展殖民。" % sr_name}
	var eff_own: String = cid if cid != "" else str(sim.player)
	var nbs: Array = ProvinceAtlas.passable_neighbors_for_sim(sim, region_id)
	var is_adj := false
	for nb in nbs:
		if str(sim.owners.get(str(nb), "")) == eff_own:
			is_adj = true
			break
	if not is_adj:
		# 同州已有我方领土时，视作同州陆邻通达，避免整州殖民因局部地形隔离而中途停滞
		var ps_a: String = state_parent_id(sim, region_id)
		for sib_rid_v in _state_siblings_index(sim).get(ps_a, []):
			if str(sim.owners.get(str(sib_rid_v), "")) == eff_own:
				is_adj = true
				break
	if is_adj:
		return {"ok": true, "mode": "adjacent", "sr": sr_id, "sr_name": sr_name, "reason": "陆邻"}
	if mode == "frontier_colonization":
		return {"ok": false, "mode": "blocked_frontier", "sr": sr_id, "sr_name": sr_name, "reason": "《边疆拓殖法》仅允许向与本国陆地接壤的松散部落地区推进。"}
	var is_coastal: bool = bool(rmeta.get("coastal", false))
	if not is_coastal:
		return {"ok": false, "mode": "blocked_interior", "sr": sr_id, "sr_name": sr_name, "reason": "该内陆地区尚未与我方领土接壤，须先开拓沿海或邻接据点。"}
	var player_has_coast := false
	for rid_own in sim.buildings:
		if bool(sim.regions_meta.get(rid_own, {}).get("coastal", false)):
			player_has_coast = true
			break
	if not player_has_coast or sim.convoys < 2.0:
		return {"ok": false, "mode": "blocked_naval", "sr": sr_id, "sr_name": sr_name, "reason": "跨海殖民需要至少一处本土港口海岸与充足商船运力。"}
	return {"ok": true, "mode": "coastal", "sr": sr_id, "sr_name": sr_name, "reason": "沿海"}


static func colonizable_regions(sim) -> Array:
	var out: Array = []
	var mode := _active_colonial_mode(sim)
	var seen_ps: Dictionary = {}
	for rid_v in sim.regions_meta:
		var rid: String = str(rid_v)
		if is_region_colonized(sim, rid):
			continue
		var owner_id: String = str(sim.owners.get(rid, ""))
		if not is_colonizable_owner(sim, owner_id):
			continue
		var ps: String = state_parent_id(sim, rid)
		if seen_ps.has(ps):
			continue
		seen_ps[ps] = true
		if not active_colony_state_siblings(sim, rid).is_empty():
			continue
		var acc := state_colonization_access(sim, rid, mode if mode != "" else "colonization", mode != "")
		var parts: Array = Array(acc.get("parts", []))
		if parts.is_empty():
			continue
		if mode != "" and not bool(acc.get("ok", false)):
			continue
		var entry_rid: String = str(acc.get("entry_rid", parts[0]))
		var rm: Dictionary = sim.regions_meta.get(entry_rid, sim.regions_meta[rid])
		var sr_id: String = Data.strategic_region_for(rm)
		var tot_pop := 0.0
		var tot_provs := 0
		var max_ten := 0.0
		var max_mal := 0
		for p_rid_v in parts:
			var p_rid: String = str(p_rid_v)
			var prm: Dictionary = sim.regions_meta.get(p_rid, {})
			tot_pop += float(prm.get("population", 0.3))
			tot_provs += colony_province_count(prm, p_rid)
			max_ten = maxf(max_ten, float(sim.colonial_tension.get(p_rid, 0.0)))
			max_mal = maxi(max_mal, region_malaria_tier(sim, p_rid))
		var e_own: String = str(sim.owners.get(entry_rid, owner_id))
		out.append({
			"id": entry_rid,
			"parent_state": ps,
			"name": str(acc.get("state_name", state_display_name(sim, ps, entry_rid))),
			"parts": parts,
			"parts_count": parts.size(),
			"owner": e_own,
			"owner_name": sim.country_name(e_own),
			"claim": region_claim_names(sim, entry_rid),
			"claim_ok": region_claim_allows(sim, entry_rid),
			"resource": str(rm.get("resource", "")),
			"pop": tot_pop,
			"reach": str(acc.get("reason", "")),
			"tension": max_ten,
			"malaria_tier": max_mal,
			"sr": sr_id,
			"sr_name": Data.strategic_region_name(sr_id),
			"total_provinces": tot_provs,
		})
	out.sort_custom(func(a, b):
		var a_adj := 1 if str(a.get("reach", "")) == "陆邻" else 0
		var b_adj := 1 if str(b.get("reach", "")) == "陆邻" else 0
		if a_adj != b_adj:
			return a_adj > b_adj
		return float(a.pop) > float(b.pop)
	)
	return out


static func colonizable_regions_needing_interest(sim) -> Array:
	var out: Array = []
	var mode := _active_colonial_mode(sim)
	if mode == "":
		return out
	var seen_ps: Dictionary = {}
	for rid_v in sim.regions_meta:
		var rid: String = str(rid_v)
		if is_region_colonized(sim, rid):
			continue
		var owner_id: String = str(sim.owners.get(rid, ""))
		if not is_colonizable_owner(sim, owner_id):
			continue
		var ps: String = state_parent_id(sim, rid)
		if seen_ps.has(ps):
			continue
		seen_ps[ps] = true
		if not active_colony_state_siblings(sim, rid).is_empty():
			continue
		var acc_no_int := state_colonization_access(sim, rid, mode, false)
		if not bool(acc_no_int.get("ok", false)):
			continue
		var parts: Array = Array(acc_no_int.get("parts", []))
		if parts.is_empty():
			continue
		var entry_rid: String = str(acc_no_int.get("entry_rid", parts[0]))
		var rm: Dictionary = sim.regions_meta.get(entry_rid, sim.regions_meta[rid])
		var sr_id: String = Data.strategic_region_for(rm)
		if sim.has_active_interest(sr_id):
			continue
		var tot_pop := 0.0
		var tot_provs := 0
		var max_mal := 0
		for p_rid_v in parts:
			var p_rid: String = str(p_rid_v)
			var prm: Dictionary = sim.regions_meta.get(p_rid, {})
			tot_pop += float(prm.get("population", 0.3))
			tot_provs += colony_province_count(prm, p_rid)
			max_mal = maxi(max_mal, region_malaria_tier(sim, p_rid))
		var e_own: String = str(sim.owners.get(entry_rid, owner_id))
		out.append({
			"id": entry_rid,
			"parent_state": ps,
			"name": str(acc_no_int.get("state_name", state_display_name(sim, ps, entry_rid))),
			"parts": parts,
			"parts_count": parts.size(),
			"owner": e_own,
			"owner_name": sim.country_name(e_own),
			"resource": str(rm.get("resource", "")),
			"pop": tot_pop,
			"reach": str(acc_no_int.get("reason", "")),
			"malaria_tier": max_mal,
			"sr": sr_id,
			"sr_name": Data.strategic_region_name(sr_id),
			"sr_status": sim.interest_status(sr_id),
			"total_provinces": tot_provs,
		})
	out.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
	return out


static func start_colonization(sim, region_id: String) -> bool:
	sim.last_error = ""
	var mode := _active_colonial_mode(sim)
	if mode == "":
		sim.last_error = "开展殖民开拓需先颁布殖民事务法案（边疆拓殖/殖民移民/殖民剥削）或授予殖民宪章。"
		return false
	if not sim.regions_meta.has(region_id):
		sim.last_error = "未知的地区。"
		return false
	if not region_claim_allows(sim, region_id):
		sim.last_error = "该地块由%s专属宣称，其他国家不得殖民。" % region_claim_names(sim, region_id)
		return false
	var cur_owner: String = str(sim.owners.get(region_id, ""))
	if is_region_colonized(sim, region_id) and colonizable_state_siblings(sim, region_id).is_empty():
		sim.last_error = "该州已完成殖民并入版图，不可重复殖民。"
		return false
	if not is_colonizable_owner(sim, cur_owner) and colonizable_state_siblings(sim, region_id).is_empty():
		sim.last_error = "该地区不可作为殖民开拓目标。"
		return false
	var acc := state_colonization_access(sim, region_id, mode, true)
	if not bool(acc.get("ok", false)):
		sim.last_error = str(acc.get("reason", "该州暂不满足殖民通达条件。"))
		return false
	var all_parts: Array = Array(acc.get("parts", []))
	var to_enroll: Array[String] = []
	for p_v in all_parts:
		var p_rid: String = str(p_v)
		if not sim.colonies.has(p_rid):
			to_enroll.append(p_rid)
	if to_enroll.is_empty():
		sim.last_error = "该州正在殖民拓殖中。"
		return false
	if sim.influence < 15.0 or sim.treasury < 12000.0:
		sim.last_error = "设立殖民点需要15影响力与£12,000经费。"
		return false
	var entry_rid: String = str(acc.get("entry_rid", to_enroll[0]))
	if not (entry_rid in to_enroll):
		entry_rid = to_enroll[0]
	var entry_rmeta: Dictionary = sim.regions_meta.get(entry_rid, {})
	var entry_tot: int = colony_province_count(entry_rmeta, entry_rid)
	if entry_tot <= 0:
		sim.last_error = "该地区没有可通行土地，无法建立殖民据点。"
		return false
	sim.influence -= 15.0
	sim.treasury -= 12000.0
	var ps: String = str(acc.get("parent_state", state_parent_id(sim, region_id)))
	var st_name: String = str(acc.get("state_name", state_display_name(sim, ps, entry_rid)))
	var whole_tot_p := 0
	for p_rid in to_enroll:
		var prm: Dictionary = sim.regions_meta.get(p_rid, {})
		var tp: int = maxi(1, colony_province_count(prm, p_rid))
		whole_tot_p += tp
		var is_entry: bool = (p_rid == entry_rid)
		var origin_geo: Array = _colony_origin_geo(sim, p_rid, sim.player)
		sim.colony_states[p_rid] = {
			"total_provinces": tp,
			"claimed_provinces": 1 if is_entry else 0,
			"tile_progress": 0.0,
			"origin": origin_geo,
			"owner_cid": sim.player,
			"state_group": ps,
			"queued_sibling": not is_entry,
		}
		sim.colonies[p_rid] = clampf(ceil((100.0 / float(tp)) * 4.0) / 4.0, 0.25, 99.9) if is_entry else 0.25
		sim.colonial_tension[p_rid] = float(sim.colonial_tension.get(p_rid, 0.0))
	sim.topology_rev += 1
	sim.world_state_rev += 1
	var part_note: String = ("（全州 %d 处部落地 · %s · 1/%d格）" % [to_enroll.size(), str(acc.reason), whole_tot_p]) if to_enroll.size() > 1 else ("（%s · %s · 1/%d格）" % [sim.country_name(str(sim.owners.get(entry_rid, cur_owner))), str(acc.reason), whole_tot_p])
	sim.log_entry("派出殖民探险队", "已向%s%s立稳首批殖民据点，将自动按微地块逐格完成全州整合。" % [st_name, part_note])
	return true


static func abandon_colony(sim, region_id: String) -> bool:
	sim.last_error = ""
	var active_sibs: Array[String] = active_colony_state_siblings(sim, region_id)
	if active_sibs.is_empty():
		sim.last_error = "该州没有进行中的殖民进程。"
		return false
	var ps: String = state_parent_id(sim, region_id)
	var st_name: String = state_display_name(sim, ps, region_id)
	for crid in active_sibs:
		sim.colonies.erase(crid)
		sim.colony_states.erase(crid)
		sim.colonial_tension.erase(crid)
		sim.colonial_pressure.erase(crid)
	sim.topology_rev += 1
	sim.world_state_rev += 1
	sim.log_entry("撤出殖民据点", "已主动停止并撤出对%s全州的殖民拓殖活动。" % st_name)
	return true


static func _finish_colony(sim, rid: String, target_cid: String = "") -> void:
	var cid: String = target_cid if target_cid != "" else str(sim.player)
	var prev_owner: String = str(sim.owners.get(rid, ""))
	sim.colony_states.erase(rid)
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	# 转移失败时保留据点进度，绝不能把已完成的殖民直接抹成「未殖民」。
	if not sim.transfer_region(rid, cid):
		if not sim.colonies.has(rid):
			sim.colonies[rid] = 99.0
		sim.last_error = "殖民整合失败：目标地区归属无法写入，请稍后重试。"
		return
	sim.colonies.erase(rid)
	sim.colony_states.erase(rid)
	mark_region_colonized(sim, rid, cid)
	# 殖民完成视作真实领土扩张：计入开疆威望、港口基建，并清掉所有竞争国对此地的旧据点条目
	for led_v in sim.ai_ledgers.values():
		if led_v is Dictionary:
			var d_c: Dictionary = (led_v as Dictionary).get("diplo", {})
			if d_c.has("colonies"):
				(d_c["colonies"] as Dictionary).erase(rid)
			if d_c.has("colony_origins"):
				(d_c["colony_origins"] as Dictionary).erase(rid)
	if cid == sim.player:
		sim.prestige_bonus += 1.5
		if bool(rmeta.get("coastal", false)) and int(sim.buildings.get(rid, {}).get("port", 0)) <= 0:
			if not sim.buildings.has(rid):
				sim.buildings[rid] = {}
			sim.buildings[rid]["port"] = 1
		sim.colonial_states[rid] = 156
	else:
		sim.DiplomacyEngine._transfer_ai_econ_share(sim, [rid], prev_owner, cid)
		if sim.countries.has(cid):
			var cm_f: Dictionary = sim.countries[cid]
			var r_pop_f: float = maxf(0.03, float(rmeta.get("population", 0.15)))
			cm_f["blds"] = float(cm_f.get("blds", 1.0)) + maxf(0.8, r_pop_f * 2.2)
			cm_f["prestige"] = float(cm_f.get("prestige", 10.0)) + 1.5
	sim.log_entry("殖民拓殖完成", "%s全境微地块整合完毕并入%s版图（领土扩张），作为未整合殖民地需三年行政整合。" % [str(rmeta.get("name", rid)), sim.country_name(cid)])


# 列强殖民竞争：以外交影响力施压，暂时压制对手在同一边疆全州的推进。
static func press_colonial_claim(sim, rid: String) -> bool:
	sim.last_error = ""
	var active_sibs: Array[String] = active_colony_state_siblings(sim, rid)
	if active_sibs.is_empty() and not sim.colonial_states.has(rid):
		sim.last_error = "请先在该州建立殖民据点。"
		return false
	if float(sim.influence) < 15.0:
		sim.last_error = "外交施压需要 15 点影响力。"
		return false
	var check_rids: Array[String] = active_sibs if not active_sibs.is_empty() else [rid]
	var rivals: Array = []
	for cr in check_rids:
		rivals.append_array(colonial_competitors(sim, cr))
	if rivals.is_empty():
		sim.last_error = "该州暂无列强竞争，无需施压。"
		return false
	sim.influence -= 15.0
	for cr in check_rids:
		sim.colonial_pressure[cr] = int(sim.colonial_pressure.get(cr, 0)) + 26
	var rname: String = state_display_name(sim, state_parent_id(sim, rid), rid)
	sim.log_entry("殖民外交施压", "就%s向列强提出优先权利要求，未来半年对手推进受阻。" % rname)
	return true


# 殖民会议：一次性为所有存在竞争的据点争取国际承认。
static func colonial_congress(sim) -> bool:
	sim.last_error = ""
	if float(sim.influence) < 35.0:
		sim.last_error = "召开殖民会议需要 35 点影响力。"
		return false
	var contested: Array = []
	for rid in sim.colonies.keys():
		if not colonial_competitors(sim, str(rid)).is_empty():
			contested.append(str(rid))
	if contested.is_empty():
		sim.last_error = "当前没有需要仲裁的殖民争端。"
		return false
	sim.influence -= 35.0
	var finished_congress: Array = []
	for rid2 in contested:
		sim.colonial_pressure[rid2] = int(sim.colonial_pressure.get(rid2, 0)) + 52
		var nxt_p: float = clampf(float(sim.colonies[rid2]) + 12.0, 0.0, 100.0)
		sim.colonies[rid2] = nxt_p
		_sync_colony_state_from_pct(sim, str(rid2), nxt_p)
		if nxt_p >= 100.0:
			finished_congress.append(rid2)
	for rid_done in finished_congress:
		sim.colonies.erase(rid_done)
		_finish_colony(sim, str(rid_done))
	if not finished_congress.is_empty():
		sim.recalculate()
	sim.log_entry("殖民地仲裁会议", "列强会议承认我方对 %d 处边疆的优先权利，与会各方暂缓争夺。" % contested.size())
	return true


static func tick_colonies(sim, step_frac: float = 1.0) -> void:
	var frac: float = clampf(step_frac, 0.05, 1.0)
	var is_week_tick: bool = step_frac >= 0.99 or posmod(int(sim.day), 7) == 0
	# 未整合殖民地的行政整合期、外交利益激活计时与外交施压（按周扣减）
	var integrated: Array = []
	if is_week_tick:
		for di_sr in sim.declared_interests.keys():
			var di_rem: int = int(sim.declared_interests[di_sr])
			if di_rem > 0:
				sim.declared_interests[di_sr] = di_rem - 1
				if di_rem - 1 == 0:
					for pcr_v in sim.colony_states.keys():
						var pcr := str(pcr_v)
						if Data.strategic_region_for(sim.regions_meta.get(pcr, {})) == str(di_sr):
							sim.colony_states[pcr]["paused_interest"] = false
					sim.world_state_rev += 1
					sim.log_entry("战略利益正式生效", "我方在【%s】宣告的国家利益已完全确立，当地殖民与外交投送全面解锁。" % Data.strategic_region_name(str(di_sr)))
		for cs_rid in sim.colonial_states.keys():
			var rem: int = int(sim.colonial_states[cs_rid]) - 1
			if rem <= 0:
				integrated.append(str(cs_rid))
			else:
				sim.colonial_states[cs_rid] = rem
		for done_rid in integrated:
			sim.colonial_states.erase(done_rid)
			sim.log_entry("殖民地完成整合", "%s结束未整合状态，全面纳入行政与税制。" % str(sim.regions_meta.get(done_rid, {}).get("name", done_rid)))
		for cp_rid in sim.colonial_pressure.keys():
			var cp_rem: int = int(sim.colonial_pressure[cp_rid]) - 1
			if cp_rem <= 0:
				sim.colonial_pressure.erase(cp_rid)
			else:
				sim.colonial_pressure[cp_rid] = cp_rem
	# AI 列强的殖民推进与竞争独立于玩家据点结算（即使玩家无殖民进程）。
	sim.DiplomacyEngine._tick_ai_colonies(sim, frac)
	if sim.colonies.is_empty():
		return
	# 每周复核现行殖民法：法律被废除则全部据点停滞，不再凭空推进。
	var mode: String = _active_colonial_mode(sim)
	if mode == "":
		return
	var base_tension: float = 0.55 if mode == "frontier_colonization" else (2.2 if mode == "colonial_exploitation" else 0.85)
	var pool_info: Dictionary = colonial_growth_pool(sim)
	var per_colony_pool: float = float(pool_info.get("per_colony", 0.0))
	if per_colony_pool <= 0.0:
		return
	var has_quinine: bool = "quinine" in sim.completed_tech
	var has_prev: bool = "malaria_prevention" in sim.completed_tech
	var finished: Array = []
	var uprising_rid := ""
	# 按完整州（parent_state）分组推进：先清理失效项，再以每州 1 条活跃前沿波次自动顺延拓殖全州，无需重复点击。
	var by_state: Dictionary = {}
	for rid_v in sim.colonies.keys():
		var rid: String = str(rid_v)
		if is_region_colonized(sim, rid):
			sim.colonies.erase(rid)
			sim.colony_states.erase(rid)
			continue
		if not is_colonizable_owner(sim, str(sim.owners.get(rid, ""))):
			sim.colonies.erase(rid)
			sim.colony_states.erase(rid)
			sim.colonial_tension.erase(rid)
			sim.topology_rev += 1
			sim.world_state_rev += 1
			sim.log_entry("殖民据点失效", "%s的法律归属已变化，原有殖民据点自动撤销。" % str(sim.regions_meta.get(rid, {}).get("name", rid)))
			continue
		var ps_g: String = state_parent_id(sim, rid)
		if not by_state.has(ps_g):
			by_state[ps_g] = []
		(by_state[ps_g] as Array).append(rid)

	for ps_k in by_state.keys():
		var group: Array = by_state[ps_k]
		if group.is_empty():
			continue
		# 整州复核战略利益与通达性：失去利益或邻接/航运通达即原地冻结（已占微地块保留）。
		var st_acc: Dictionary = state_colonization_access(sim, str(group[0]), mode, true)
		if not bool(st_acc.get("ok", false)):
			var paused_val := str(st_acc.get("mode", "")) == "blocked_interest"
			for g_rid_v in group:
				var g_rid: String = str(g_rid_v)
				if not sim.colony_states.has(g_rid):
					_sync_colony_state_from_pct(sim, g_rid, float(sim.colonies[g_rid]))
				if sim.colony_states.has(g_rid):
					sim.colony_states[g_rid]["paused_interest"] = paused_val
			continue

		# 选取本州当前可达且进度最靠前的活跃前沿地块执行推进（前一块完工并入版图后，相邻分属地块自动接棒）
		var rid: String = ""
		var best_rank := -1.0
		for g_rid_v in group:
			var g_rid: String = str(g_rid_v)
			if sim.colony_states.has(g_rid):
				sim.colony_states[g_rid]["paused_interest"] = false
			var r_acc: Dictionary = region_colonization_access(sim, g_rid, mode, true)
			if not bool(r_acc.get("ok", false)):
				continue
			var g_pct: float = float(sim.colonies.get(g_rid, 0.0))
			var g_clm: int = int(sim.colony_states.get(g_rid, {}).get("claimed_provinces", 0))
			var r_rank: float = float(g_clm) * 100.0 + g_pct + (20.0 if str(r_acc.get("mode", "")) == "adjacent" else 0.0)
			if r_rank > best_rank:
				best_rank = r_rank
				rid = g_rid
		if rid == "":
			continue

		var cur_pct: float = float(sim.colonies[rid])
		var cs: Dictionary = sim.colony_states.get(rid, {})
		if cs.is_empty():
			cs = _sync_colony_state_from_pct(sim, rid, cur_pct)
		cs["paused_interest"] = false
		var tot_p: int = maxi(1, int(cs.get("total_provinces", colony_province_count(sim.regions_meta.get(rid, {}), rid))))
		var cl_p: int = clampi(int(cs.get("claimed_provinces", 1)), 0, tot_p)
		var t_prog: float = float(cs.get("tile_progress", 0.0))
		if bool(cs.get("queued_sibling", false)) and cl_p == 0:
			# 自动接棒进入本州下一分属部落地块：立即以新接壤边境为起点立稳首格据点
			cl_p = 1
			cs["claimed_provinces"] = 1
			cs["queued_sibling"] = false
			cs["origin"] = _colony_origin_geo(sim, rid, sim.player)
			cur_pct = clampf(ceil((100.0 / float(tot_p)) * 4.0) / 4.0, 0.25, 99.9)
			sim.colonies[rid] = cur_pct
			sim.topology_rev += 1
			sim.world_state_rev += 1
		else:
			var exp_pct: float = clampf(((float(cl_p) + t_prog / 100.0) / float(tot_p)) * 100.0, 0.0, 99.9)
			if absf(cur_pct - exp_pct) > 0.35:
				cs = _sync_colony_state_from_pct(sim, rid, cur_pct)
				tot_p = int(cs.total_provinces)
				cl_p = int(cs.claimed_provinces)
				t_prog = float(cs.tile_progress)

		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		var r_pop: float = clampf(float(rmeta.get("population", 0.3)), 0.05, 2.5)
		var resist := 1.0 + r_pop * 0.28
		var m_tier: int = region_malaria_tier(sim, rid)
		var m_mult: float = 1.0
		if m_tier == 1:
			if has_prev:
				m_mult = 1.0
			elif has_quinine:
				m_mult = 0.72
			else:
				m_mult = 0.14
		elif m_tier == 2:
			if has_prev:
				m_mult = 0.92
			elif has_quinine:
				m_mult = 0.28
			else:
				m_mult = 0.05
		elif _is_africa_interior(rmeta) and not has_quinine and not has_prev and sim.week < 1560:
			m_mult = 0.16
		var climate_mult: float = _colony_climate_mult(rmeta)
		# 市场通达：补给线（邻接本土州或首都）的市场接入度阻尼殖民速度。
		var ma: float = clampf(_colony_market_access(sim, rid), 0.58, 1.0)
		var access_mult: float = 0.75 + 0.25 * ma
		var size_pace: float = clampf(sqrt(float(tot_p) / 22.0), 0.72, 2.10)
		var tile_gain: float = minf(8.5 * size_pace * frac, (per_colony_pool * size_pace * m_mult * climate_mult * access_mult * frac) / resist)
		var prev_t: float = float(sim.colonial_tension.get(rid, 0.0))
		var tension_gain: float = base_tension * resist * frac
		# 殖民竞争：同一目标若有列强竞争，落后方拓殖推进大幅减速并抬升紧张度，
		# 但已占领的微地块属于既成领土扩张，绝不反复倒退回退给土著！
		var competitors: Array = colonial_competitors(sim, rid)
		if not competitors.is_empty():
			var p_score: float = sim.DiplomacyEngine.ai_power(sim, sim.player) * 0.4 + cur_pct * 0.6
			var best_ai: float = 0.0
			for c_v in competitors:
				best_ai = maxf(best_ai, float(c_v.get("score", 0.0)))
			if best_ai > p_score:
				var damp: float = 0.65 if sim.colonial_pressure.has(rid) else clampf(0.28 - (best_ai - p_score) * 0.0025, 0.08, 0.28)
				tile_gain *= damp
				tension_gain += 1.5 * frac * float(competitors.size())
			else:
				# 即使处于领先地位，有对手竞逐也会小幅放缓推进并推高边疆紧张
				tile_gain *= 0.85
				tension_gain += 0.6 * frac * float(competitors.size())

		t_prog += maxf(0.0, tile_gain)
		var claimed_step := false
		while t_prog >= 100.0 and cl_p < tot_p:
			t_prog -= 100.0
			cl_p += 1
			claimed_step = true
		if claimed_step:
			sim.topology_rev += 1
			sim.world_state_rev += 1

		cs["total_provinces"] = tot_p
		cs["claimed_provinces"] = cl_p
		cs["tile_progress"] = t_prog
		sim.colony_states[rid] = cs
		var next_t: float = minf(100.0, prev_t + tension_gain)
		sim.colonial_tension[rid] = next_t
		if cl_p >= tot_p:
			sim.colonies[rid] = 100.0
			finished.append(rid)
		else:
			sim.colonies[rid] = clampf(((float(cl_p) + t_prog / 100.0) / float(tot_p)) * 100.0, 0.0, 99.9)
			if next_t >= 100.0 and uprising_rid == "":
				uprising_rid = rid
	for rid_f in finished:
		sim.colonies.erase(rid_f)
		_finish_colony(sim, str(rid_f))
	if uprising_rid != "" and not (uprising_rid in finished):
		var uname: String = str(sim.regions_meta.get(uprising_rid, {}).get("name", uprising_rid))
		if sim.active_event.is_empty():
			var ev_up: Dictionary = CommonEvents.get_by_id("native_uprising")
			if not ev_up.is_empty():
				sim.colonial_tension[uprising_rid] = 65.0
				sim.active_event = {
					"id": "native_uprising",
					"title": "%s：%s" % [str(ev_up.get("title", "")), uname],
					"tag": str(ev_up.get("tag", "")),
					"body": "%s地区殖民紧张度突破临界，当地部族已集结武力反抗边疆据点。\n\n%s" % [uname, str(ev_up.get("body", "")).replace("{partner}", uname)],
					"a": str(ev_up.get("a", "")),
					"a_effect": str(ev_up.get("a_effect", "")),
					"b": str(ev_up.get("b", "")),
					"b_effect": str(ev_up.get("b_effect", "")),
					"partner_cid": "",
					"partner_name": uname,
					"region_id": uprising_rid,
				}
		elif str(sim.active_event.get("id", "")) != "native_uprising" or str(sim.active_event.get("region_id", "")) != uprising_rid:
			sim.colonial_tension[uprising_rid] = 25.0
			# 边疆驻军就地弹压小规模部族冲突（耗费军费与少量兵员），绝不倒扣已有殖民进度
			sim.treasury -= 2500.0
			sim.manpower_pool = maxf(0.0, sim.manpower_pool - 600.0)
			sim.log_entry("边疆驻军弹压冲突", "%s边疆部族骚乱已被前线驻军弹压（支出 £2,500），原有拓殖阵地固守未失。" % uname)
	if not finished.is_empty():
		sim.recalculate()
