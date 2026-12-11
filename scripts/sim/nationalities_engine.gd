extends RefCounted
## 民族构成、国家主流文化与官方国教、公民身份/宗教接纳度五档体系、地块文化本土（Homelands）、同化与分离主义。

const Data = preload("res://scripts/game_data.gd")


# 公民身份法律 → 制度性歧视系数（0 平权，1 全面排斥）。
static func discrimination(sim) -> float:
	if sim.has_law("citizenship"):
		return 0.05
	if sim.has_law("cultural_exclusion"):
		return 0.35
	if sim.has_law("racial_segregation"):
		return 0.70
	if sim.has_law("national_supremacy"):
		return 0.95
	return 0.55


static func country_law_in_group(sim, cid: String, group_id: String, default_law: String) -> String:
	var target: String = cid if cid != "" else str(sim.player)
	if target == str(sim.player):
		var act: String = str(sim.active_law_in_group(group_id))
		return act if act != "" else default_law
	var overrides: Dictionary = sim.get("country_laws_overrides") if sim.get("country_laws_overrides") is Dictionary else {}
	var o_raw = overrides.get(target, [])
	var o_list: Array = o_raw.get("laws", []) if (o_raw is Dictionary and o_raw.get("laws", []) is Array) else (o_raw if o_raw is Array else [])
	for lid in o_list:
		if Data.law_group_id(str(lid)) == group_id:
			return str(lid)
	var scen_list: Array = Data.COUNTRY_SCENARIOS.get(target, {}).get("laws", [])
	for lid2 in scen_list:
		if Data.law_group_id(str(lid2)) == group_id:
			return str(lid2)
	var c_list = sim.countries.get(target, {}).get("laws", [])
	if c_list is Array:
		for lid3 in c_list:
			if Data.law_group_id(str(lid3)) == group_id:
				return str(lid3)
	return default_law


static func minority_share(rp: Dictionary) -> float:
	var cults: Array = rp.get("cultures", [])
	if cults.size() < 2:
		return 0.0
	var total := 0.0
	var main := 0.0
	for e in cults:
		if e is Array and e.size() >= 2:
			var v: float = maxf(0.0, float(e[1]))
			total += v
			main = maxf(main, v)
	if total <= 0.0:
		return 0.0
	return clampf(1.0 - main / total, 0.0, 1.0)


static func dominant_culture(rp: Dictionary) -> String:
	var cults: Array = rp.get("cultures", [])
	var best := ""
	var best_v := -1.0
	for e in cults:
		if e is Array and e.size() >= 2 and float(e[1]) > best_v:
			best_v = float(e[1])
			best = str(e[0])
	return best


static func dominant_religion(rp: Dictionary) -> String:
	var rels: Array = rp.get("religions", [])
	var best := ""
	var best_v := -1.0
	for e in rels:
		if e is Array and e.size() >= 2 and float(e[1]) > best_v:
			best_v = float(e[1])
			best = str(e[0])
	return best


static func minority_culture(rp: Dictionary) -> String:
	var cults: Array = rp.get("cultures", [])
	var dom := dominant_culture(rp)
	var best := ""
	var best_v := -1.0
	for e in cults:
		if e is Array and e.size() >= 2 and str(e[0]) != dom and float(e[1]) > best_v:
			best_v = float(e[1])
			best = str(e[0])
	return best


# 解析任意国家的主流文化列表（默认本国）
static func primary_cultures(sim, cid: String = "") -> Array[String]:
	var target: String = cid if cid != "" else str(sim.player)
	var out: Array[String] = []
	var cmeta: Dictionary = sim.countries.get(target, {})
	var raw_prims = cmeta.get("primary_cultures", [])
	if raw_prims is Array:
		for c_v in raw_prims:
			var cs: String = str(c_v)
			if cs != "" and not (cs in out):
				out.append(cs)
	if out.is_empty() and Data.COUNTRY_PRIMARY_CULTURES.has(target):
		for c_h in Data.COUNTRY_PRIMARY_CULTURES[target]:
			var chs: String = str(c_h)
			if chs != "" and not (chs in out):
				out.append(chs)
	if out.is_empty():
		var cap: String = sim.capital_region() if target == str(sim.player) else str(Data.CAPITAL_REGIONS.get(target, cmeta.get("default_region", "")))
		var cap_rp: Dictionary = sim.region_pops.get(cap, sim.regions_meta.get(cap, {}))
		var dom: String = dominant_culture(cap_rp)
		if dom != "":
			out.append(dom)
	if out.is_empty():
		for rid_v in sim.owners:
			var rid_s: String = str(rid_v)
			if str(sim.owners.get(rid_s, "")) == target:
				var rp_any: Dictionary = sim.region_pops.get(rid_s, sim.regions_meta.get(rid_s, {}))
				var dom2: String = dominant_culture(rp_any)
				if dom2 != "":
					out.append(dom2)
					break
	return out


# 解析任意国家的官方国教/主流宗教（默认本国）
static func state_religion(sim, cid: String = "") -> String:
	var target: String = cid if cid != "" else str(sim.player)
	var cmeta: Dictionary = sim.countries.get(target, {})
	var raw_rel: String = str(cmeta.get("religion", cmeta.get("state_religion", "")))
	if raw_rel != "" and raw_rel != "null":
		return raw_rel
	if Data.COUNTRY_STATE_RELIGIONS.has(target):
		return str(Data.COUNTRY_STATE_RELIGIONS[target])
	var cap: String = sim.capital_region() if target == str(sim.player) else str(Data.CAPITAL_REGIONS.get(target, cmeta.get("default_region", "")))
	var cap_rp: Dictionary = sim.region_pops.get(cap, sim.regions_meta.get(cap, {}))
	var dom_r: String = dominant_religion(cap_rp)
	if dom_r != "":
		return dom_r
	for rid_v in sim.owners:
		var rid_s: String = str(rid_v)
		if str(sim.owners.get(rid_s, "")) == target:
			var rp_any: Dictionary = sim.region_pops.get(rid_s, sim.regions_meta.get(rid_s, {}))
			var dom2: String = dominant_religion(rp_any)
			if dom2 != "":
				return dom2
	return "protestant"


static func primary_cultures_text(sim, cid: String = "") -> String:
	var prims: Array[String] = primary_cultures(sim, cid)
	if prims.is_empty():
		return "本土文化"
	var names: Array[String] = []
	for c_id in prims:
		names.append(Data.culture_name(c_id))
	return "、".join(names)


static func state_religion_text(sim, cid: String = "") -> String:
	return Data.religion_name(state_religion(sim, cid))


# 初始化或查询某个州域的『文化本土（Cultural Homelands）』
static func region_homelands(sim, rid: String) -> Array[String]:
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var out: Array[String] = []
	var existing = rmeta.get("homelands", [])
	if existing is Array and not existing.is_empty():
		for h_v in existing:
			var hs: String = str(h_v)
			if hs != "" and not (hs in out):
				out.append(hs)
		return out
	# 基于 1836 初始人口构成确定该州历史文化本土：首位主导文化 + 占比 >= 18% 的世居文化
	var src_cults: Array = rmeta.get("cultures", sim.region_pops.get(rid, {}).get("cultures", []))
	var best_c := ""
	var best_v := -1.0
	for entry in src_cults:
		if entry is Array and entry.size() >= 2:
			var cid_s: String = str(entry[0])
			var sh: float = float(entry[1])
			if sh > best_v:
				best_v = sh
				best_c = cid_s
			if sh >= 0.18 and cid_s != "" and not (cid_s in out):
				out.append(cid_s)
	if best_c != "" and not (best_c in out):
		out.insert(0, best_c)
	if sim.regions_meta.has(rid):
		sim.regions_meta[rid]["homelands"] = out.duplicate()
	return out


static func region_homelands_text(sim, rid: String, max_items: int = 3) -> String:
	var h_list: Array[String] = region_homelands(sim, rid)
	if h_list.is_empty():
		return "未测定本土"
	var names: Array[String] = []
	for i in range(mini(max_items, h_list.size())):
		names.append(Data.culture_name(h_list[i]))
	if h_list.size() > max_items:
		names.append("等%d族" % h_list.size())
	return "、".join(names)


static func is_homeland_of(sim, rid: String, culture_id: String) -> bool:
	if rid == "" or culture_id == "":
		return false
	return culture_id in region_homelands(sim, rid)


static var _base_cache_sig: String = ""
static var _base_homelands_cache: Dictionary = {}
static var _base_country_prims_cache: Dictionary = {}
static var _base_country_rel_cache: Dictionary = {}


static func init_all_homelands_and_country_cultures(sim) -> void:
	var sig := "%d|%d" % [sim.regions_meta.size(), sim.countries.size()]
	if _base_cache_sig != sig:
		_base_homelands_cache = {}
		_base_country_prims_cache = {}
		_base_country_rel_cache = {}
		var first_reg: Dictionary = {}
		for rid_o in sim.owners:
			var ow := str(sim.owners[rid_o])
			if ow != "" and not first_reg.has(ow):
				first_reg[ow] = str(rid_o)
		for rid_v in sim.regions_meta.keys():
			var rid_s: String = str(rid_v)
			var hl: Array[String] = region_homelands(sim, rid_s)
			_base_homelands_cache[rid_s] = hl.duplicate()
		for cid_v in sim.countries.keys():
			var cid_s: String = str(cid_v)
			var cmeta: Dictionary = sim.countries[cid_s]
			var prims: Array[String] = []
			var raw_prims = cmeta.get("primary_cultures", [])
			if raw_prims is Array:
				for c_v in raw_prims:
					var cs: String = str(c_v)
					if cs != "" and not (cs in prims):
						prims.append(cs)
			if prims.is_empty() and Data.COUNTRY_PRIMARY_CULTURES.has(cid_s):
				for c_h in Data.COUNTRY_PRIMARY_CULTURES[cid_s]:
					var chs: String = str(c_h)
					if chs != "" and not (chs in prims):
						prims.append(chs)
			if prims.is_empty():
				var cap: String = sim.capital_region() if cid_s == str(sim.player) else str(Data.CAPITAL_REGIONS.get(cid_s, cmeta.get("default_region", "")))
				var cap_rp: Dictionary = sim.region_pops.get(cap, sim.regions_meta.get(cap, {}))
				var dom: String = dominant_culture(cap_rp)
				if dom == "" and first_reg.has(cid_s):
					var fr_id: String = str(first_reg[cid_s])
					dom = dominant_culture(sim.region_pops.get(fr_id, sim.regions_meta.get(fr_id, {})))
				if dom != "":
					prims.append(dom)
			if not prims.is_empty():
				cmeta["primary_cultures"] = prims
				_base_country_prims_cache[cid_s] = prims.duplicate()
			var s_rel: String = str(cmeta.get("religion", cmeta.get("state_religion", "")))
			if s_rel == "" or s_rel == "null":
				if Data.COUNTRY_STATE_RELIGIONS.has(cid_s):
					s_rel = str(Data.COUNTRY_STATE_RELIGIONS[cid_s])
				else:
					var cap_r: String = sim.capital_region() if cid_s == str(sim.player) else str(Data.CAPITAL_REGIONS.get(cid_s, cmeta.get("default_region", "")))
					s_rel = dominant_religion(sim.region_pops.get(cap_r, sim.regions_meta.get(cap_r, {})))
					if s_rel == "" and first_reg.has(cid_s):
						var fr_r: String = str(first_reg[cid_s])
						s_rel = dominant_religion(sim.region_pops.get(fr_r, sim.regions_meta.get(fr_r, {})))
					if s_rel == "":
						s_rel = "protestant"
			cmeta["religion"] = s_rel
			_base_country_rel_cache[cid_s] = s_rel
		_base_cache_sig = sig
		return

	for rid_v in sim.regions_meta.keys():
		var rid_s: String = str(rid_v)
		if _base_homelands_cache.has(rid_s):
			var hl_c: Array = _base_homelands_cache[rid_s]
			sim.regions_meta[rid_s]["homelands"] = hl_c.duplicate()
		else:
			region_homelands(sim, rid_s)
	for cid_v in sim.countries.keys():
		var cid_s: String = str(cid_v)
		var cmeta: Dictionary = sim.countries[cid_s]
		if _base_country_prims_cache.has(cid_s):
			cmeta["primary_cultures"] = (_base_country_prims_cache[cid_s] as Array).duplicate()
		else:
			var prims_fb: Array[String] = primary_cultures(sim, cid_s)
			if not prims_fb.is_empty():
				cmeta["primary_cultures"] = prims_fb
		if _base_country_rel_cache.has(cid_s):
			cmeta["religion"] = str(_base_country_rel_cache[cid_s])
		else:
			var s_rel_fb: String = state_religion(sim, cid_s)
			if s_rel_fb != "":
				cmeta["religion"] = s_rel_fb


# ── Victoria 3 文化接纳度与宗教接纳度分值计算（0..100）────────────────────────
static func culture_acceptance_score(sim, culture_id: String, cid: String = "", rid: String = "") -> int:
	var target: String = cid if cid != "" else str(sim.player)
	var prims: Array[String] = primary_cultures(sim, target)
	if culture_id == "" or (culture_id in prims):
		return 100
	var cit_law: String = country_law_in_group(sim, target, "citizenship", "racial_segregation")
	var c_her: String = Data.culture_heritage(culture_id)
	var c_lang: String = Data.culture_language_group(culture_id)
	var same_heritage := false
	var same_lang := false
	for p_c in prims:
		if Data.culture_heritage(p_c) == c_her:
			same_heritage = true
		if Data.culture_language_group(p_c) == c_lang:
			same_lang = true
	var score := 50
	match cit_law:
		"national_supremacy":
			if same_heritage and same_lang:
				score = 45
			elif same_heritage:
				score = 30
			else:
				score = 10
		"racial_segregation":
			if same_heritage and same_lang:
				score = 70
			elif same_heritage:
				score = 62
			else:
				score = 22
		"cultural_exclusion":
			if same_heritage and same_lang:
				score = 82
			elif same_heritage:
				score = 72
			else:
				score = 45
		"citizenship":
			if same_heritage and same_lang:
				score = 96
			elif same_heritage:
				score = 90
			else:
				score = 82
		_:
			score = 65 if same_heritage else 30
	if rid != "" and is_homeland_of(sim, rid, culture_id):
		score += 10
	return clampi(score, 0, 100)


static func religion_acceptance_delta(sim, religion_id: String, cid: String = "") -> int:
	var target: String = cid if cid != "" else str(sim.player)
	var s_rel: String = state_religion(sim, target)
	var rel_law: String = country_law_in_group(sim, target, "church_and_state", "state_religion")
	if religion_id == "":
		return 0
	if rel_law == "church":
		return 5
	var same_family: bool = (Data.religion_family(religion_id) == Data.religion_family(s_rel))
	if rel_law == "freedom_of_conscience":
		if religion_id == s_rel:
			return 5
		if same_family:
			return 0
		return -5
	# state_religion (国教体制)
	if religion_id == s_rel:
		return 10
	if same_family:
		return -5
	return -15


static func religion_acceptance_score(sim, religion_id: String, cid: String = "") -> int:
	var target: String = cid if cid != "" else str(sim.player)
	var s_rel: String = state_religion(sim, target)
	var rel_law: String = country_law_in_group(sim, target, "church_and_state", "state_religion")
	if religion_id == "" or rel_law == "church" or religion_id == s_rel:
		return 100
	var same_family: bool = (Data.religion_family(religion_id) == Data.religion_family(s_rel))
	if rel_law == "freedom_of_conscience":
		return 82 if same_family else 54
	return 55 if same_family else 25


static func combined_acceptance_score(sim, culture_id: String, religion_id: String = "", cid: String = "", rid: String = "") -> int:
	var c_score: int = culture_acceptance_score(sim, culture_id, cid, rid)
	if religion_id == "":
		return c_score
	var r_delta: int = religion_acceptance_delta(sim, religion_id, cid)
	var prims: Array[String] = primary_cultures(sim, cid)
	var s_rel: String = state_religion(sim, cid)
	if (culture_id in prims) and (religion_id == s_rel or r_delta >= 0):
		return 100
	return clampi(c_score + r_delta, 0, 100)


static func acceptance_tier_info(score: int) -> Dictionary:
	var best: Dictionary = Data.ACCEPTANCE_TIERS[0]
	for t_spec in Data.ACCEPTANCE_TIERS:
		if score >= int(t_spec.get("min_score", 0)):
			best = t_spec
	return best


# 按州计算加权文化+宗教接纳度分布：直接驱动差异化薪资、职业资质上限、政治权重与激进倾向
static func region_acceptance_profile(sim, rid: String, cid: String = "") -> Dictionary:
	var target: String = cid if cid != "" else str(sim.player)
	var rp: Dictionary = sim.region_pops.get(rid, {})
	if rp.is_empty():
		rp = sim.regions_meta.get(rid, {})
	var cults = rp.get("cultures", [])
	if not (cults is Array) or (cults as Array).is_empty():
		return {
			"wage_mult": 1.0, "pol_mult": 1.0, "qual_mult": 1.0, "rad_mult": 0.85,
			"avg_score": 100, "dominant_tier": 5, "tier_shares": [0.0, 0.0, 0.0, 0.0, 1.0],
		}
	var dom_rel: String = dominant_religion(rp)
	var w_tot := 0.0
	var wage_sum := 0.0
	var pol_sum := 0.0
	var qual_sum := 0.0
	var rad_sum := 0.0
	var score_sum := 0.0
	var shares: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	for e in cults:
		var c_id := ""
		var sh := 0.0
		if e is Array and e.size() >= 2:
			c_id = str(e[0])
			sh = maxf(0.0, float(e[1]))
		if c_id == "" or sh <= 0.0:
			continue
		var sc: int = combined_acceptance_score(sim, c_id, dom_rel, target, rid)
		var ti: Dictionary = acceptance_tier_info(sc)
		var tidx: int = clampi(int(ti.get("tier", 3)) - 1, 0, 4)
		w_tot += sh
		wage_sum += sh * float(ti.get("wage_mult", 1.0))
		pol_sum += sh * float(ti.get("pol_mult", 1.0))
		qual_sum += sh * float(ti.get("qual_mult", 1.0))
		rad_sum += sh * float(ti.get("rad_mult", 1.0))
		score_sum += sh * float(sc)
		shares[tidx] += sh
	if w_tot <= 0.0:
		return {
			"wage_mult": 1.0, "pol_mult": 1.0, "qual_mult": 1.0, "rad_mult": 0.85,
			"avg_score": 100, "dominant_tier": 5, "tier_shares": [0.0, 0.0, 0.0, 0.0, 1.0],
		}
	var best_t := 5
	var best_s := -1.0
	for k in range(5):
		shares[k] = shares[k] / w_tot
		if shares[k] > best_s:
			best_s = shares[k]
			best_t = k + 1
	return {
		"wage_mult": clampf(wage_sum / w_tot, 0.45, 1.05),
		"pol_mult": clampf(pol_sum / w_tot, 0.08, 1.05),
		"qual_mult": clampf(qual_sum / w_tot, 0.40, 1.10),
		"rad_mult": clampf(rad_sum / w_tot, 0.75, 2.00),
		"avg_score": clampi(int(round(score_sum / w_tot)), 0, 100),
		"dominant_tier": best_t,
		"tier_shares": shares,
	}


# 全国 I-V 接纳度分层台账：汇总各阶层人口、加权薪资系数、预估生活水平、准入职类与代表族群
static func national_acceptance_stratification(sim, cid: String = "") -> Array[Dictionary]:
	var target: String = cid if cid != "" else str(sim.player)
	var tier_pop: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var tier_sol_w: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var tier_cults: Array = [{}, {}, {}, {}, {}]
	var tot_pop := 0.0
	for rid_v in sim.owners:
		var rid_s: String = str(rid_v)
		if str(sim.owners.get(rid_s, "")) != target:
			continue
		var rp: Dictionary = sim.region_pops.get(rid_s, sim.regions_meta.get(rid_s, {}))
		var pm: float = maxf(0.001, float(rp.get("pop_m", sim.regions_meta.get(rid_s, {}).get("population", 0.05))))
		var r_sol: float = float(rp.get("sol", float(sim.sol)))
		var r_prof: Dictionary = region_acceptance_profile(sim, rid_s, target)
		var r_avg_w: float = float(r_prof.get("wage_mult", 1.0))
		var dom_rel: String = dominant_religion(rp)
		var r_culs = rp.get("cultures", [])
		tot_pop += pm
		if r_culs is Array and not (r_culs as Array).is_empty():
			var sh_sum := 0.0
			for cp in r_culs:
				if cp is Array and cp.size() >= 2:
					sh_sum += maxf(0.0, float(cp[1]))
			sh_sum = maxf(sh_sum, 0.001)
			for cp2 in r_culs:
				if cp2 is Array and cp2.size() >= 2:
					var ck: String = str(cp2[0])
					var cp_m: float = pm * maxf(0.0, float(cp2[1])) / sh_sum
					if cp_m <= 0.0:
						continue
					var sc: int = combined_acceptance_score(sim, ck, dom_rel, target, rid_s)
					var ti: Dictionary = acceptance_tier_info(sc)
					var idx: int = clampi(int(ti.get("tier", 3)) - 1, 0, 4)
					var tw: float = float(ti.get("wage_mult", 1.0))
					var c_sol: float = clampf(r_sol + (tw - r_avg_w) * 4.8, 2.0, 28.0)
					tier_pop[idx] += cp_m
					tier_sol_w[idx] += c_sol * cp_m
					var cmap: Dictionary = tier_cults[idx]
					cmap[ck] = float(cmap.get(ck, 0.0)) + cp_m
		else:
			tier_pop[4] += pm
			tier_sol_w[4] += r_sol * pm

	tot_pop = maxf(tot_pop, 0.001)
	var rows: Array[Dictionary] = []
	for idx in range(4, -1, -1):
		var spec: Dictionary = Data.ACCEPTANCE_TIERS[idx]
		var pm_t: float = tier_pop[idx]
		var c_items: Array = []
		var cmap_i: Dictionary = tier_cults[idx]
		for ck in cmap_i:
			c_items.append({"id": str(ck), "pop": float(cmap_i[ck])})
		c_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.pop) > float(b.pop))
		var top_names: Array[String] = []
		for ci in range(mini(3, c_items.size())):
			top_names.append(Data.culture_name(str(c_items[ci].id)))
		rows.append({
			"tier": int(spec.get("tier", idx + 1)),
			"id": str(spec.get("id", "")),
			"name": str(spec.get("name", "")),
			"short": str(spec.get("short", "")),
			"color": str(spec.get("color", "dfc07a")),
			"wage_mult": float(spec.get("wage_mult", 1.0)),
			"pol_mult": float(spec.get("pol_mult", 1.0)),
			"qual_mult": float(spec.get("qual_mult", 1.0)),
			"rad_mult": float(spec.get("rad_mult", 1.0)),
			"max_strata": int(spec.get("max_strata", 2)),
			"job_access": str(spec.get("job_access", "")),
			"desc": str(spec.get("desc", "")),
			"pop_m": pm_t,
			"share": clampf(pm_t / tot_pop, 0.0, 1.0),
			"est_sol": (tier_sol_w[idx] / pm_t) if pm_t > 0.0001 else clampf(float(sim.sol) * float(spec.get("wage_mult", 1.0)), 2.5, 22.0),
			"cultures": top_names,
		})
	return rows


static func unaccepted_share(sim, rp: Dictionary, rid: String = "", cid: String = "") -> float:
	var cults: Array = rp.get("cultures", [])
	if cults.is_empty():
		return 0.0
	var target: String = cid if cid != "" else str(sim.player)
	var prims: Array[String] = primary_cultures(sim, target)
	if prims.is_empty():
		return minority_share(rp)
	var dom_rel: String = dominant_religion(rp)
	var total := 0.0
	var unacc_weighted := 0.0
	for e in cults:
		if e is Array and e.size() >= 2:
			var c_id: String = str(e[0])
			var v: float = maxf(0.0, float(e[1]))
			total += v
			if c_id in prims:
				continue
			var sc: int = combined_acceptance_score(sim, c_id, dom_rel, target, rid)
			if sc < 80:
				var deficit: float = clampf(float(85 - sc) / 75.0, 0.08, 1.0)
				unacc_weighted += v * deficit
	if total <= 0.0:
		return 0.0
	return clampf(unacc_weighted / total, 0.0, 1.0)


static func _assimilate_toward_primary(sim, rp: Dictionary, shift: float, rid: String = "") -> void:
	var cults: Array = rp.get("cultures", []).duplicate(true)
	if cults.is_empty() or shift <= 0.0:
		return
	var prims: Array[String] = primary_cultures(sim)
	var target_c: String = prims[0] if not prims.is_empty() else dominant_culture(rp)
	if target_c == "":
		return
	var tgt_i := -1
	var min_i := -1
	var min_v := -1.0
	for i in range(cults.size()):
		if cults[i] is Array and cults[i].size() >= 2:
			var cname: String = str(cults[i][0])
			if cname == target_c:
				tgt_i = i
			elif not (cname in prims) and float(cults[i][1]) > min_v:
				min_v = float(cults[i][1])
				min_i = i
	if min_i < 0:
		return
	var src_c: String = str(cults[min_i][0])
	# Victoria 3 规则：居住在自身『文化本土（Homeland）』的族群具有深厚乡土根基，极难被强行同化
	var eff_shift: float = shift
	if rid != "" and is_homeland_of(sim, rid, src_c):
		eff_shift *= 0.15
	var take: float = minf(eff_shift, maxf(0.0, float(cults[min_i][1]) - 0.002))
	if take <= 0.0:
		return
	var cm: Array = cults[min_i].duplicate()
	cm[1] = float(cm[1]) - take
	cults[min_i] = cm
	if tgt_i >= 0:
		var ct: Array = cults[tgt_i].duplicate()
		ct[1] = float(ct[1]) + take
		cults[tgt_i] = ct
	else:
		cults.append([target_c, take])
	rp["cultures"] = cults


static func tension_of(sim, rid: String) -> float:
	var rp: Dictionary = sim.region_pops.get(rid, {})
	if rp.is_empty():
		return 0.0
	var disc: float = discrimination(sim)
	var sol_v: float = float(rp.get("sol", 8.0))
	var poverty: float = clampf((9.0 - sol_v) / 9.0, 0.0, 1.0)
	var dev: float = clampf(float(sim.region_devastation.get(rid, 0.0)) / 100.0, 0.0, 1.0)
	var unacc: float = unaccepted_share(sim, rp, rid)
	# 如果该州的非主流主导文化正处于自己的『文化本土』却受歧视，民族自治/分离意识更强烈
	var dom_c: String = dominant_culture(rp)
	var prims: Array[String] = primary_cultures(sim)
	var homeland_nat_mult := 1.0
	if dom_c != "" and not (dom_c in prims) and is_homeland_of(sim, rid, dom_c):
		var dom_sc: int = culture_acceptance_score(sim, dom_c, sim.player, rid)
		if dom_sc < 60:
			homeland_nat_mult = 1.25
	var base: float = unacc * disc * (0.55 + poverty * 0.45) * homeland_nat_mult
	return clampf(base + dev * 0.25 - (1.0 - disc) * 0.12, 0.0, 1.0)


# 全国文化与宗教构成、接纳度等级与本土州数汇总
static func national_culture_religion_breakdown(sim, cid: String = "") -> Dictionary:
	var target: String = cid if cid != "" else str(sim.player)
	var prims: Array[String] = primary_cultures(sim, target)
	var s_rel: String = state_religion(sim, target)
	var cul_pop: Dictionary = {}
	var rel_pop: Dictionary = {}
	var homeland_counts: Dictionary = {}
	var tot_pop := 0.0

	for rid_v in sim.owners:
		var rid_s: String = str(rid_v)
		if str(sim.owners.get(rid_s, "")) != target:
			continue
		for h_c in region_homelands(sim, rid_s):
			homeland_counts[h_c] = int(homeland_counts.get(h_c, 0)) + 1
		var rp: Dictionary = sim.region_pops.get(rid_s, sim.regions_meta.get(rid_s, {}))
		var w_pop: float = maxf(0.001, float(rp.get("pop_m", sim.regions_meta.get(rid_s, {}).get("population", 0.05))))
		tot_pop += w_pop
		var r_culs = rp.get("cultures", [])
		if r_culs is Array:
			for cp in r_culs:
				if cp is Array and cp.size() >= 2:
					var ck: String = str(cp[0])
					cul_pop[ck] = float(cul_pop.get(ck, 0.0)) + float(cp[1]) * w_pop
		elif r_culs is Dictionary:
			for ck2 in r_culs:
				cul_pop[str(ck2)] = float(cul_pop.get(str(ck2), 0.0)) + float(r_culs[ck2]) * w_pop
		var r_rels = rp.get("religions", [])
		if r_rels is Array:
			for rp_it in r_rels:
				if rp_it is Array and rp_it.size() >= 2:
					var rk: String = str(rp_it[0])
					rel_pop[rk] = float(rel_pop.get(rk, 0.0)) + float(rp_it[1]) * w_pop
		elif r_rels is Dictionary:
			for rk2 in r_rels:
				rel_pop[str(rk2)] = float(rel_pop.get(str(rk2), 0.0)) + float(r_rels[rk2]) * w_pop

	tot_pop = maxf(tot_pop, 0.01)
	var accepted_pop := 0.0
	var full_acc_pop := 0.0
	var weighted_score_sum := 0.0
	var cul_rows: Array[Dictionary] = []
	for ck_v in cul_pop:
		var ck_s: String = str(ck_v)
		var pm: float = float(cul_pop[ck_s])
		var sh: float = clampf(pm / tot_pop, 0.0, 1.0)
		var sc: int = culture_acceptance_score(sim, ck_s, target)
		var t_info: Dictionary = acceptance_tier_info(sc)
		var is_prim: bool = ck_s in prims
		if sc >= 60:
			accepted_pop += pm
		if sc >= 80:
			full_acc_pop += pm
		weighted_score_sum += pm * float(sc)
		var her_k: String = Data.culture_heritage(ck_s)
		cul_rows.append({
			"id": ck_s,
			"name": Data.culture_name(ck_s),
			"pop_m": pm,
			"share": sh,
			"score": sc,
			"tier": int(t_info.get("tier", 3)),
			"tier_name": str(t_info.get("name", "文化疏离")),
			"tier_short": str(t_info.get("short", "III·文化疏离")),
			"color": str(t_info.get("color", "dfc07a")),
			"is_primary": is_prim,
			"homeland_count": int(homeland_counts.get(ck_s, 0)),
			"heritage": her_k,
			"heritage_name": str(Data.HERITAGE_NAMES.get(her_k, "本土传统")),
		})
	cul_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.pop_m) > float(b.pop_m)
	)

	var rel_rows: Array[Dictionary] = []
	for rk_v in rel_pop:
		var rk_s: String = str(rk_v)
		var rpm: float = float(rel_pop[rk_s])
		var rsh: float = clampf(rpm / tot_pop, 0.0, 1.0)
		var rsc: int = religion_acceptance_score(sim, rk_s, target)
		var rdelta: int = religion_acceptance_delta(sim, rk_s, target)
		var rt_info: Dictionary = acceptance_tier_info(rsc)
		var fam_k: String = Data.religion_family(rk_s)
		rel_rows.append({
			"id": rk_s,
			"name": Data.religion_name(rk_s),
			"pop_m": rpm,
			"share": rsh,
			"score": rsc,
			"delta": rdelta,
			"tier": int(rt_info.get("tier", 3)),
			"tier_name": "官方国教" if rk_s == s_rel else str(rt_info.get("name", "宽容信仰")),
			"color": str(rt_info.get("color", "7bb0c4")),
			"is_state_religion": rk_s == s_rel,
			"family": fam_k,
			"family_name": str(Data.RELIGION_FAMILY_NAMES.get(fam_k, "传统信仰")),
		})
	rel_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.pop_m) > float(b.pop_m)
	)

	var main_her_k: String = Data.culture_heritage(prims[0]) if not prims.is_empty() else "european"
	return {
		"primary_cultures": prims,
		"primary_culture_names": primary_cultures_text(sim, target),
		"state_religion": s_rel,
		"state_religion_name": Data.religion_name(s_rel),
		"heritage": main_her_k,
		"heritage_name": str(Data.HERITAGE_NAMES.get(main_her_k, "本土传统")),
		"accepted_pop_share": clampf(accepted_pop / tot_pop, 0.0, 1.0),
		"full_accepted_share": clampf(full_acc_pop / tot_pop, 0.0, 1.0),
		"avg_acceptance": clampi(int(round(weighted_score_sum / tot_pop)), 0, 100),
		"cultures": cul_rows,
		"religions": rel_rows,
	}


# 安抚：以国库拨款与政治资本换取少数族群权益改善，直接压低该州紧张度并推进同化。
static func conciliate(sim, rid: String) -> bool:
	sim.last_error = ""
	if not sim.region_pops.has(rid) or str(sim.owners.get(rid, "")) != sim.player:
		sim.last_error = "只能安抚本国州域。"
		return false
	if sim.authority < 8.0:
		sim.last_error = "安抚少数族群需要 8 点国家权威。"
		return false
	if sim.treasury < 6000.0:
		sim.last_error = "安抚拨款需要 £6,000。"
		return false
	sim.authority -= 8.0
	sim.treasury -= 6000.0
	var rp: Dictionary = sim.region_pops[rid]
	_assimilate_toward_primary(sim, rp, 0.035, rid)
	rp["conciliate_weeks"] = int(rp.get("conciliate_weeks", 0)) + 52
	sim.log_entry("族群安抚", "%s 拨付安置与平权经费，族群紧张缓和。" % str(sim.regions_meta.get(rid, {}).get("name", rid)))
	return true


static func tick(sim) -> void:
	var disc: float = discrimination(sim)
	var edu: float = clampf(float(sim.literacy) / 100.0, 0.0, 1.0)
	var leg: float = float(sim.legitimacy()) / 100.0
	# 同化速率：平权法律与教育共同推进，排斥法律下几乎停滞。
	var assim: float = clampf((1.0 - disc) * 0.0022 + edu * 0.0012, 0.0, 0.0045)
	sim.ethnic_assimilation = assim
	var new_tension: Dictionary = {}
	var movements: Array = []
	var tension_sum := 0.0
	var counted := 0
	var unrest_peak := 0.0
	for rid in sim.buildings.keys():
		var rid_s: String = str(rid)
		if not sim.region_pops.has(rid_s) or str(sim.owners.get(rid_s, "")) != sim.player:
			continue
		var rp: Dictionary = sim.region_pops[rid_s]
		var t: float = tension_of(sim, rid_s)
		# 近期安抚提供临时缓和（每周递减）；事件拒绝请愿的 agitate_weeks 反向加热。
		var cw: int = int(rp.get("conciliate_weeks", 0))
		if cw > 0:
			t = maxf(0.0, t - 0.28)
			rp["conciliate_weeks"] = cw - 1
		var aw: int = int(rp.get("agitate_weeks", 0))
		if aw > 0:
			t = minf(1.0, t + 0.15)
			rp["agitate_weeks"] = aw - 1
		new_tension[rid_s] = t
		tension_sum += t
		counted += 1
		unrest_peak = maxf(unrest_peak, t)

		# 同化：未受接纳文化缓慢融入国家主体文化（本土文化享有强抗同化保护）
		if assim > 0.0001:
			var dec_list: Array = sim.region_decrees.get(rid_s, []) if sim.get("region_decrees") is Dictionary else []
			var dec_mult: float = 1.45 if ("promote_national_values" in dec_list) else 1.0
			_assimilate_toward_primary(sim, rp, assim * 0.12 * dec_mult, rid_s)

		# 紧张度转化为激进派（按该州人口加权）
		if t > 0.30:
			sim.radicals += maxf(0.01, float(rp.get("pop_m", 0.1))) * (t - 0.30) * 2600.0
		# 分离主义：高紧张 + 低合法性时形成有名称的运动
		if t > 0.55 and leg < 0.58:
			movements.append({
				"rid": rid_s,
				"name": str(sim.regions_meta.get(rid_s, {}).get("name", rid_s)),
				"culture": minority_culture(rp),
				"strength": t,
				"weeks": int(sim.week),
			})
	sim.ethnic_tension = new_tension
	sim.separatist_movements = movements
	if counted > 0:
		sim.ethnic_tension_avg = tension_sum / float(counted)
	else:
		sim.ethnic_tension_avg = 0.0
	# 高度动荡按月登记一次经济冲击（物价上涨、收入受损），走 SoL 驱动通道而非直接改生活水平。
	if unrest_peak > 0.60 and int(sim.week) % 4 == 0:
		sim.apply_sol_pressure("ethnic_unrest", 4, 1.0 - unrest_peak * 0.045, 1.0 + unrest_peak * 0.035, -unrest_peak * 0.02)
