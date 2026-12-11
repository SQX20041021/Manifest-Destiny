extends RefCounted
## Foreign diplomacy, trade treaties, power blocs, subjects, colonization, decisions, and historical journals.

const Data = preload("res://scripts/game_data.gd")
const EmpireData = preload("res://scripts/data/empire_data.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")
const ProvinceAtlas = preload("res://scripts/data/province_atlas.gd")
const ColonizationEngine = preload("res://scripts/sim/colonization_engine.gd")
const JournalEngine = preload("res://scripts/sim/journal_engine.gd")
const TreatyWorkbenchEngine = preload("res://scripts/sim/treaty_workbench_engine.gd")


static func suzerain_id(sim, country_id: String = "") -> String:
	var key: String = country_id if country_id != "" else str(sim.player)
	return str(sim.countries.get(key, {}).get("subject_of", ""))


const DYNAMIC_COMPANY_SPECS := {
	"ALK": {
		"charter_suz": "RUS",
		"any_non_suz": true,
		"comp_name": "俄美公司", "comp_gov": "特许公司", "comp_short": "俄美",
		"indep_name": "阿拉斯加", "indep_gov": "主权公国", "indep_short": "阿拉",
		"bare_region": "STATE_ALASKA__ALK", "bare_name": "阿拉斯加",
	},
	"BIC": {
		"charter_suz": "GBR",
		"any_non_suz": false,
		"comp_name": "东印度公司", "comp_gov": "特许公司", "comp_short": "东印",
		"indep_name": "印度", "indep_gov": "主权共和", "indep_short": "印",
		"bare_region": "", "bare_name": "",
	},
	"HBC": {
		"charter_suz": "GBR",
		"any_non_suz": false,
		"comp_name": "哈得孙湾公司", "comp_gov": "特许公司", "comp_short": "哈湾",
		"indep_name": "鲁珀特地", "indep_gov": "主权公国", "indep_short": "鲁珀",
		"bare_region": "", "bare_name": "",
	},
	# 俄勒冈作为英国附属（殖民领）时改称「英属哥伦比亚」；独立后回退为「俄勒冈」。
	"ORG": {
		"charter_suz": "GBR",
		"any_non_suz": true,
		"comp_name": "英属哥伦比亚", "comp_gov": "殖民总督制", "comp_short": "英哥",
		"indep_name": "俄勒冈", "indep_gov": "总统共和制", "indep_short": "俄勒",
		"bare_region": "", "bare_name": "",
	},
}


static func _is_chartered_state(sim, cid: String) -> bool:
	var spec: Dictionary = DYNAMIC_COMPANY_SPECS.get(cid, {})
	if spec.is_empty():
		return false
	var suz: String = str(sim.countries.get(cid, {}).get("subject_of", ""))
	if bool(spec.get("any_non_suz", false)):
		return suz == str(spec.get("charter_suz", ""))
	return suz != ""


static func effective_ruler(sim, cid: String = "") -> Dictionary:
	var key := cid if cid != "" else str(sim.player)
	if DYNAMIC_COMPANY_SPECS.has(key) and not _is_chartered_state(sim, key):
		var spec: Dictionary = DYNAMIC_COMPANY_SPECS[key]
		return {
			"id": "ruler_%s_indep" % key.to_lower(),
			"name": "%s执政官" % str(spec.indep_name),
			"title": "国家元首",
			"ig": "小市民",
			"trait": "稳健治国",
			"ideology": "温和宪政",
			"auth_mod": 4.0,
			"leg_mod": 4,
			"pop_growth": 0.0,
		}
	if Data.HISTORICAL_RULERS.has(key):
		return Data.HISTORICAL_RULERS[key].duplicate(true)
	if key == str(sim.player):
		return sim.ruler.duplicate(true)
	return {}


static func _active_gov_law(sim, cid: String) -> String:
	if cid == str(sim.player):
		var pg: String = sim.active_law_in_group("governance")
		return pg if pg != "" else "monarchy"
	var cm: Dictionary = sim.countries.get(cid, {})
	for lid in Array(cm.get("laws", [])):
		var ls: String = str(lid)
		if Data.law_group_id(ls) == "governance":
			return ls
	var gov_s: String = str(cm.get("government", ""))
	if "苏维埃" in gov_s or "公社" in gov_s or "工人" in gov_s:
		return "council_republic"
	if "神权" in gov_s or "教权" in gov_s or "哈里发" in gov_s or "教宗" in gov_s:
		return "theocracy"
	if "议会" in gov_s:
		return "governance"
	if "共和" in gov_s or "合众" in gov_s or "联邦" in gov_s:
		return "presidential_republic"
	return "monarchy"


static func _regime_display_name(sim, cid: String, cm: Dictionary, gov_law: String) -> String:
	if not cm.has("base_name"):
		cm["base_name"] = str(cm.get("name", cid))
	var base_nm: String = str(cm.get("base_name", cid))
	var lookup_key: String = cid
	if cid == "PRU":
		var pru_hd: Dictionary = sim.ai_ledgers.get("PRU", {}).get("diplo", {}).get("hist_done", {})
		if bool(pru_hd.get("german_empire", false)):
			lookup_key = "GER_EMPIRE"
		elif bool(pru_hd.get("north_german_fed", false)):
			if gov_law == "monarchy":
				return "北德意志邦联"
			lookup_key = "GER_EMPIRE"
	elif cid == "SAR":
		var sar_hd: Dictionary = sim.ai_ledgers.get("SAR", {}).get("diplo", {}).get("hist_done", {})
		if bool(sar_hd.get("kingdom_of_italy", false)):
			lookup_key = "ITA_KINGDOM"
	elif cid == "JAP":
		var jap_hd: Dictionary = sim.ai_ledgers.get("JAP", {}).get("diplo", {}).get("hist_done", {})
		if bool(jap_hd.get("meiji_restoration", false)):
			lookup_key = "JAP_EMPIRE"
	if EmpireData.DYNAMIC_REGIME_NAMES.has(lookup_key):
		var tbl: Dictionary = EmpireData.DYNAMIC_REGIME_NAMES[lookup_key]
		if tbl.has(gov_law):
			return str(tbl[gov_law])
	if not cm.has("base_gov_law"):
		var raw_gov: String = str(Data.get_world_meta().countries.get(cid, {}).get("government", cm.get("government", "")))
		var b_law: String = "monarchy"
		if "苏维埃" in raw_gov or "公社" in raw_gov:
			b_law = "council_republic"
		elif "神权" in raw_gov or "教权" in raw_gov or "哈里发" in raw_gov:
			b_law = "theocracy"
		elif "议会" in raw_gov:
			b_law = "governance"
		elif "共和" in raw_gov or "合众" in raw_gov:
			b_law = "presidential_republic"
		cm["base_gov_law"] = b_law
	if gov_law == str(cm.get("base_gov_law", "monarchy")):
		return base_nm
	if bool(cm.get("decentralized", false)):
		return base_nm
	var root_nm: String = base_nm
	for suf in ["联合王国", "大帝国", "帝国", "王国", "合众国", "人民共和国", "苏维埃共和国", "共和国", "苏丹国", "公国", "汗国", "教权国", "公社", "联邦"]:
		if root_nm.ends_with(suf) and root_nm.length() > suf.length():
			root_nm = root_nm.substr(0, root_nm.length() - suf.length())
			break
	match gov_law:
		"monarchy":
			return root_nm + "王国"
		"council_republic":
			return root_nm + "公社"
		"theocracy":
			return root_nm + "教权国"
		"presidential_republic", "governance":
			return root_nm + "共和国"
	return base_nm


static func sync_dynamic_country_names(sim) -> bool:
	var p_gov_law: String = _active_gov_law(sim, str(sim.player))
	var s_key := "%d|%s|%s|%s|%s|%s|%s|%s|%d" % [
		int(sim.world_state_rev),
		str(sim.player),
		suzerain_id(sim, "ALK"),
		suzerain_id(sim, "BIC"),
		suzerain_id(sim, "HBC"),
		suzerain_id(sim, "ORG"),
		str(sim.ruler.get("id", "")),
		p_gov_law,
		int(sim.passed_laws.size()),
	]
	if str(sim.get("_dyn_name_sync_key")) == s_key:
		return false
	var changed := false
	var charted_map: Dictionary = {}
	var old_tags: Dictionary = {}
	var new_tags: Dictionary = {}
	var active_cids: Dictionary = {}
	for cid in DYNAMIC_COMPANY_SPECS:
		if not sim.countries.has(cid):
			continue
		active_cids[cid] = true
		var spec: Dictionary = DYNAMIC_COMPANY_SPECS[cid]
		var cm: Dictionary = sim.countries[cid]
		var chartered := _is_chartered_state(sim, cid)
		charted_map[cid] = chartered
		old_tags[cid] = "（%s）" % str(spec.indep_short if chartered else spec.comp_short)
		new_tags[cid] = "（%s）" % str(spec.comp_short if chartered else spec.indep_short)
		var want_name: String = str(spec.comp_name if chartered else spec.indep_name)
		var want_gov: String = str(spec.comp_gov if chartered else spec.indep_gov)
		if not chartered:
			var g_law_c: String = _active_gov_law(sim, cid)
			if g_law_c in ["presidential_republic", "governance", "council_republic", "theocracy"]:
				cm["base_name"] = str(spec.indep_name)
				want_name = _regime_display_name(sim, cid, cm, g_law_c)
				want_gov = str(Data.LAWS.get(g_law_c, {}).get("name", want_gov))
		if str(cm.get("name", "")) != want_name or str(cm.get("government", "")) != want_gov:
			cm["name"] = want_name
			cm["government"] = want_gov
			changed = true

	# 通用政体国名联动：当国家政体法典在君主制/总统制/议会共和/苏维埃/神权间更迭时同步更新国号
	for cid_v in sim.countries:
		var cid_s: String = str(cid_v)
		if active_cids.has(cid_s):
			continue
		var cm_s: Dictionary = sim.countries[cid_s]
		if bool(cm_s.get("decentralized", false)):
			continue
		var gl: String = _active_gov_law(sim, cid_s)
		var want_nm: String = _regime_display_name(sim, cid_s, cm_s, gl)
		if want_nm != "" and str(cm_s.get("name", "")) != want_nm:
			cm_s["name"] = want_nm
			changed = true

	if not active_cids.is_empty():
		for rid_v in sim.regions_meta:
			var rid_s: String = str(rid_v)
			var ow_s: String = str(sim.owners.get(rid_s, ""))
			if not active_cids.has(ow_s):
				continue
			var rm_c: Dictionary = sim.regions_meta[rid_s]
			if bool(rm_c.get("is_treaty_port", false)):
				continue
			var spec_c: Dictionary = DYNAMIC_COMPANY_SPECS[ow_s]
			var chartered_c: bool = bool(charted_map.get(ow_s, false))
			var bare_rid: String = str(spec_c.get("bare_region", ""))
			var bare_nm: String = str(spec_c.get("bare_name", ""))
			var cur_nm: String = str(rm_c.get("name", ""))
			var base_c: String = str(rm_c.get("base_name", cur_nm)).strip_edges()
			if base_c == "":
				base_c = cur_nm.strip_edges()
			var p_i: int = base_c.find("（")
			if p_i > 0 and base_c.ends_with("）"):
				base_c = base_c.substr(0, p_i).strip_edges()
			rm_c["base_name"] = base_c
			var want_rnm: String = cur_nm
			if bare_rid != "" and rid_s == bare_rid:
				want_rnm = ("%s（%s）" % [bare_nm, str(spec_c.comp_short)]) if chartered_c else bare_nm
			elif "__" in rid_s or (str(old_tags.get(ow_s, "")) in cur_nm) or (str(new_tags.get(ow_s, "")) in cur_nm):
				want_rnm = "%s%s" % [base_c, str(new_tags[ow_s])]
			if want_rnm != "" and cur_nm != want_rnm:
				rm_c["name"] = want_rnm
				changed = true
		var p_str := str(sim.player)
		if active_cids.has(p_str):
			var want_r := effective_ruler(sim, p_str)
			if not want_r.is_empty() and str(sim.ruler.get("id", "")) != str(want_r.get("id", "")):
				if bool(charted_map.get(p_str, false)) or str(sim.ruler.get("title", "")) in ["公司总办", "公司总督", "印度总督"] or "公司" in str(sim.ruler.get("name", "")):
					sim.ruler = want_r
					changed = true
	if sync_split_state_names(sim):
		changed = true
	if changed:
		sim.world_state_rev += 1
		if sim.conflict != null:
			sim.conflict.set_display_names(sim.countries, sim.regions_meta)
	sim.set("_dyn_name_sync_key", "%d|%s|%s|%s|%s|%s|%s|%s|%d" % [
		int(sim.world_state_rev),
		str(sim.player),
		suzerain_id(sim, "ALK"),
		suzerain_id(sim, "BIC"),
		suzerain_id(sim, "HBC"),
		suzerain_id(sim, "ORG"),
		str(sim.ruler.get("id", "")),
		p_gov_law,
		int(sim.passed_laws.size()),
	])
	return changed


const SPLIT_SHORT_NAMES := {
	"CHI": "清", "QNG": "清", "TUR": "奥斯曼", "GBR": "英", "FRA": "法", "PRU": "普",
	"AUS": "奥", "RUS": "俄", "USA": "美", "SPA": "西班牙", "SPC": "卡洛斯派", "POR": "葡",
	"NET": "荷", "BEL": "比", "SWE": "瑞典", "DEN": "丹", "NOR": "挪威", "EGY": "埃及",
	"SER": "塞尔维亚", "BRZ": "巴西", "BRA": "布伦瑞克", "PRA": "大帕拉", "PNI": "皮拉蒂尼",
	"BIC": "东印度", "DEI": "荷印", "MEX": "墨", "ARG": "阿根廷", "JAP": "日本",
	"KOR": "朝鲜", "PER": "波斯", "SIK": "锡克", "SIC": "两西西里", "SAR": "撒丁",
	"PAP": "教宗", "SWI": "瑞士", "HBC": "哈德逊湾", "ALK": "俄美公司", "ABU": "特鲁西尔",
	"TRI": "的黎波里", "FZN": "费赞", "OMA": "阿曼", "MOR": "摩洛哥", "TUN": "突尼斯",
	"HYD": "海得拉巴", "DAI": "大南", "SIA": "暹罗", "BUR": "缅甸", "AFG": "阿富汗",
	"BKH": "布哈拉", "KHI": "希瓦", "KOK": "浩罕", "GRE": "希腊", "MON": "黑山",
	"MOL": "摩尔达维亚", "WAL": "瓦拉几亚", "FIN": "芬兰", "POL": "波兰",
	"ONT": "上加拿大", "QUE": "下加拿大", "NSW": "新南威尔士", "SAF": "开普", "ORG": "英哥",
	"COL": "哥伦比亚", "VNZ": "委内瑞拉", "PEU": "秘鲁", "BOL": "玻利维亚", "CHL": "智利",
}


static func country_short_name(sim, cid: String) -> String:
	if SPLIT_SHORT_NAMES.has(cid):
		if cid in DYNAMIC_COMPANY_SPECS and not _is_chartered_state(sim, cid):
			return str(DYNAMIC_COMPANY_SPECS[cid].get("indep_short", SPLIT_SHORT_NAMES[cid]))
		return str(SPLIT_SHORT_NAMES[cid])
	var nm: String = str(sim.countries.get(cid, {}).get("name", cid)).strip_edges()
	for sfx in ["联合王国", "大清帝国", "中华民国", "苏维埃共和国", "人民公社", "共和国", "苏丹国", "大公国", "酋长国", "王国", "帝国", "公国", "汗国", "自由邦", "联邦", "政权", "土邦"]:
		if nm.ends_with(sfx) and nm.length() > sfx.length() + 1:
			nm = nm.substr(0, nm.length() - sfx.length())
			break
	return nm if nm != "" else cid


static func sync_split_state_names(sim) -> bool:
	var groups: Dictionary = {}
	var changed := false
	for rid_v in sim.regions_meta:
		var rid: String = str(rid_v)
		var rm: Dictionary = sim.regions_meta[rid]
		if bool(rm.get("is_treaty_port", false)) and rm.has("treaty_port_name"):
			var tp_base: String = str(rm.get("treaty_port_name", rm.get("base_name", rid)))
			var tp_host: String = str(rm.get("treaty_port_host", ""))
			var tp_ow: String = str(sim.owners.get(rid, ""))
			var want_tp: String = tp_base if (tp_ow == "" or tp_ow == tp_host) else ("%s属%s" % [country_short_name(sim, tp_ow), tp_base])
			if str(rm.get("name", "")) != want_tp:
				rm["name"] = want_tp
				changed = true
			continue
		var ps: String = str(rm.get("parent_state", rid))
		var base: String = str(rm.get("base_name", "")).strip_edges()
		if base == "":
			base = str(rm.get("name", rid)).strip_edges()
			var p_idx: int = base.find("（")
			if p_idx > 0 and base.ends_with("）"):
				base = base.substr(0, p_idx).strip_edges()
			elif "属" in base and rm.get("base_name", "") == "":
				pass
			rm["base_name"] = base
		var gkey := "%s|%s" % [ps, base]
		if not groups.has(gkey):
			groups[gkey] = []
		(groups[gkey] as Array).append(rid)

	for gkey_v in groups:
		var rids: Array = groups[gkey_v]
		if rids.is_empty():
			continue
		var base_nm: String = str(sim.regions_meta[rids[0]].get("base_name", rids[0]))
		if rids.size() == 1:
			var r0_id: String = str(rids[0])
			if DYNAMIC_COMPANY_SPECS.has(str(sim.owners.get(r0_id, ""))):
				continue
			var r0: Dictionary = sim.regions_meta[r0_id]
			if str(r0.get("name", "")) != base_nm:
				r0["name"] = base_nm
				changed = true
			continue
		var best_rid: String = str(rids[0])
		var best_area: float = -1.0
		var best_pop: float = -1.0
		for r_v in rids:
			var rid_s: String = str(r_v)
			var rm_s: Dictionary = sim.regions_meta[rid_s]
			var ar: float = float(rm_s.get("geo_area", 0.0))
			var pp: float = float(rm_s.get("population", 0.0))
			if ar > best_area + 1e-5 or (absf(ar - best_area) <= 1e-5 and pp > best_pop):
				best_area = ar
				best_pop = pp
				best_rid = rid_s
		for r_v in rids:
			var rid_s: String = str(r_v)
			if DYNAMIC_COMPANY_SPECS.has(str(sim.owners.get(rid_s, ""))):
				continue
			var rm_s: Dictionary = sim.regions_meta[rid_s]
			var want_nm: String = base_nm
			if rid_s != best_rid:
				var ow: String = str(sim.owners.get(rid_s, ""))
				var sh: String = country_short_name(sim, ow)
				if sh == base_nm:
					want_nm = "%s（本土）" % base_nm
				elif base_nm in sh:
					want_nm = "%s属%s" % [sh, base_nm]
				else:
					want_nm = "%s属%s" % [sh, base_nm]
			if str(rm_s.get("name", "")) != want_nm:
				rm_s["name"] = want_nm
				changed = true
	return changed


static func subject_type_for_tier(tier: int) -> String:
	return str(Data.SUBJECT_TIER_ORDER[clampi(tier, 0, Data.SUBJECT_TIER_ORDER.size() - 1)])


static func tier_for_subject_type(stype: String) -> int:
	if Data.SUBJECT_TYPES.has(stype):
		return int(Data.SUBJECT_TYPES[stype].get("tier", 1))
	return 1


static func subject_tier(sim, sub_cid: String) -> int:
	if sim.subject_autonomy.has(sub_cid):
		return clampi(int(sim.subject_autonomy[sub_cid]), 0, 3)
	var stype: String = str(sim.countries.get(sub_cid, {}).get("subject_type", ""))
	return tier_for_subject_type(stype)


static func subject_type_id(sim, sub_cid: String) -> String:
	if sim.subject_autonomy.has(sub_cid):
		return subject_type_for_tier(int(sim.subject_autonomy[sub_cid]))
	var raw: String = str(sim.countries.get(sub_cid, {}).get("subject_type", ""))
	if Data.SUBJECT_TYPES.has(raw):
		return raw
	return "protectorate" if str(sim.countries.get(sub_cid, {}).get("subject_of", "")) != "" else ""


static func subject_type_name(stype: String) -> String:
	if Data.SUBJECT_TYPES.has(stype):
		return str(Data.SUBJECT_TYPES[stype].get("name", "附属国"))
	return "附属国"


static func subject_uses_overlord_color(stype: String) -> bool:
	return bool(Data.SUBJECT_TYPES.get(stype, {}).get("overlord_color", false))


static func effective_map_color_owner_from_countries(countries: Dictionary, cid: String, autonomy_overrides: Dictionary = {}) -> String:
	var cur: String = str(cid)
	var seen: Dictionary = {}
	while cur != "" and not seen.has(cur):
		seen[cur] = true
		var cmeta: Dictionary = countries.get(cur, {})
		var ov: String = str(cmeta.get("subject_of", ""))
		if ov == "" or not countries.has(ov):
			break
		var stype: String = subject_type_for_tier(int(autonomy_overrides[cur])) if autonomy_overrides.has(cur) else str(cmeta.get("subject_type", ""))
		if not subject_uses_overlord_color(stype):
			break
		cur = ov
	return cur


static func effective_map_color_owner(sim, cid: String) -> String:
	return effective_map_color_owner_from_countries(sim.countries, cid, sim.subject_autonomy)


static func subject_ids(sim, country_id: String = "") -> Array[String]:
	var key: String = country_id if country_id != "" else str(sim.player)
	var subs: Array[String] = []
	for cid in sim.countries:
		if str(sim.countries[cid].get("subject_of", "")) == key:
			subs.append(cid)
	subs.sort_custom(func(a: String, b: String) -> bool:
		return float(sim.countries[a].get("prestige", 0.0)) > float(sim.countries[b].get("prestige", 0.0))
	)
	return subs


static func _add_prestige_bonus(sim, delta: float) -> void:
	sim.prestige_bonus += delta
	sim.prestige = maxi(1, sim.prestige + int(round(delta)))


static func _has_conflict_with_player(sim, target_cid: String) -> bool:
	if not sim.conflict.state.is_empty() and str(sim.conflict.state.get("target", "")) == target_cid:
		return true
	for ledger_cid in sim.ai_ledgers:
		var diploma: Dictionary = sim.ai_ledgers[ledger_cid].get("diplo", {})
		var play: Dictionary = diploma.get("play", {})
		if play.is_empty() or str(play.get("target", "")) != sim.player:
			continue
		if str(ledger_cid) == target_cid or str(play.get("attacker_side", "")) == target_cid or str(play.get("defender_side", "")) == target_cid:
			return true
	return false


static func sign_treaty(sim, target_cid: String, kind: String) -> bool:
	sim.last_error = ""
	if target_cid == "" or target_cid == sim.player or not sim.countries.has(target_cid):
		sim.last_error = "无效的外交签约对象。"
		return false
	if sim.is_country_extinct(target_cid):
		sim.last_error = "%s政权已消亡，无法签署外交条约。" % sim.country_name(target_cid)
		return false
	if bool(sim.countries[target_cid].get("decentralized", false)):
		sim.last_error = "%s属于松散部落（未建制政体），无法缔结主权双边条约。" % sim.country_name(target_cid)
		return false
	if kind not in ["trade_pact", "investment_rights", "grant_investment_rights", "weekly_payment", "treaty_port", "embargo", "defensive_pact", "alliance", "guarantee_independence", "bankroll"]:
		sim.last_error = "无效的条约类型。"
		return false
	var is_revoking: bool = (
		(kind == "trade_pact" and target_cid in sim.trade_pacts)
		or (kind == "investment_rights" and target_cid in sim.investment_rights)
		or (kind == "grant_investment_rights" and target_cid in sim.granted_investment_rights)
		or (kind == "weekly_payment" and sim.treaty_payments.has(target_cid))
		or (kind == "treaty_port" and target_cid in sim.treaty_ports)
		or (kind == "defensive_pact" and target_cid in sim.defensive_pacts)
		or (kind == "alliance" and target_cid in sim.alliances)
		or (kind == "guarantee_independence" and target_cid in sim.guarantees)
		or (kind == "bankroll" and target_cid in sim.bankrolls)
		or (kind == "embargo" and target_cid in sim.embargoes)
	)
	if not is_revoking and kind != "embargo":
		if _has_conflict_with_player(sim, target_cid):
			sim.last_error = "当前正与%s处于外交博弈或交战状态，无法缔结友好条约。" % sim.country_name(target_cid)
			return false
		if int(sim.truces.get(target_cid, 0)) > 0:
			sim.last_error = "与%s尚处于停战协定期间（剩余 %d 周），不能签署新双边条约。" % [sim.country_name(target_cid), int(sim.truces[target_cid])]
			return false
	var inf_mult: float = float(sim.infamy_tier().get("treaty_cost_mult", 1.0))
	match kind:
		"trade_pact":
			if target_cid in sim.trade_pacts:
				sim.trade_pacts.erase(target_cid)
				sim.relations[target_cid] = maxi(-100, int(sim.relations.get(target_cid, 0)) - 8)
				sim.country_leverage[target_cid] = maxf(0.0, float(sim.country_leverage.get(target_cid, 0.0)) - 15.0)
				sim.log_entry("解除商约", "已终止与%s的互惠商业条约（关系-8）。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			var tp_inf: float = 15.0 * inf_mult
			if sim.influence < tp_inf:
				sim.last_error = "签署商业条约需要%.0f影响力。" % tp_inf
				return false
			if int(sim.relations.get(target_cid, 0)) < -20:
				sim.last_error = "关系低于 -20 时对方拒绝缔结商约。"
				return false
			if float(sim.infamy) >= 75.0:
				sim.last_error = "国际公敌状态（恶名 %.0f ≥ 75）下，%s拒绝缔结商约。" % [sim.infamy, sim.country_name(target_cid)]
				return false
			# 态度驱动：对方若已视我国为威胁（敌视/警惕），不会接受商约。
			var att_pact: Dictionary = sim.ai_attitude(target_cid)
			if int(att_pact.get("tier", 2)) <= 1:
				sim.last_error = "%s当前对我国%s，拒绝缔结商约；需先改善双边态度。" % [sim.country_name(target_cid), str(att_pact.get("label", "警惕"))]
				return false
			sim.influence -= tp_inf
			sim.embargoes.erase(target_cid)
			sim.trade_pacts.append(target_cid)
			sim.country_leverage[target_cid] = minf(100.0, float(sim.country_leverage.get(target_cid, 0.0)) + 15.0)
			sim.relations[target_cid] = mini(100, int(sim.relations.get(target_cid, 0)) + 8)
			sim.log_entry("商业条约缔结", "与%s签署互惠商约，降低关税壁垒并扩大双边贸易。" % sim.country_name(target_cid))
		"investment_rights":
			if target_cid in sim.investment_rights:
				sim.investment_rights.erase(target_cid)
				sim.country_leverage[target_cid] = maxf(0.0, float(sim.country_leverage.get(target_cid, 0.0)) - 18.0)
				sim.log_entry("终止投资协定", "已取消与%s的跨境投资特权。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			var fdi_inf: float = 20.0 * inf_mult
			if sim.influence < fdi_inf:
				sim.last_error = "获取跨境投资权需要%.0f影响力。" % fdi_inf
				return false
			sim.influence -= fdi_inf
			sim.investment_rights.append(target_cid)
			sim.country_leverage[target_cid] = minf(100.0, float(sim.country_leverage.get(target_cid, 0.0)) + 18.0)
			sim.log_entry("跨境投资协定", "获得在%s境内直接投资兴建工矿企业的特权。" % sim.country_name(target_cid))
		"grant_investment_rights":
			if target_cid in sim.granted_investment_rights:
				sim.granted_investment_rights.erase(target_cid)
				sim.log_entry("终止外资准入", "已撤销授予%s的境内投资特权。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			return false
		"weekly_payment":
			if sim.treaty_payments.has(target_cid):
				sim.treaty_payments.erase(target_cid)
				sim.log_entry("终止条约拨款", "已终止对%s的条约每周拨款。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			return false
		"treaty_port":
			if target_cid in sim.treaty_ports:
				sim.treaty_ports.erase(target_cid)
				sim.log_entry("撤销条约口岸", "已撤销在%s的条约口岸特权。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			var port_inf: float = 25.0 * inf_mult
			if sim.influence < port_inf:
				sim.last_error = "设立条约港需要%.0f影响力。" % port_inf
				return false
			sim.influence -= port_inf
			sim.embargoes.erase(target_cid)
			sim.treaty_ports.append(target_cid)
			if not sim._claimed_milestones.has("tp_" + target_cid):
				sim._claimed_milestones["tp_" + target_cid] = true
				_add_prestige_bonus(sim, 4.0)
			sim.log_entry("条约口岸开辟", "在%s海岸取得条约口岸贸易通商权（贸易优势上升）。" % sim.country_name(target_cid))
		"defensive_pact":
			if target_cid in sim.defensive_pacts:
				sim.defensive_pacts.erase(target_cid)
				sim.relations[target_cid] = maxi(-100, int(sim.relations.get(target_cid, 0)) - 10)
				sim.truces[target_cid] = maxi(int(sim.truces.get(target_cid, 0)), 12)
				sim.log_entry("解除防御同盟", "已终止与%s的共同防御条约（关系-10，双方进入12周外交冷却/停战期）。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			var def_inf: float = 20.0 * inf_mult
			if sim.influence < def_inf:
				sim.last_error = "缔结防御同盟需要 %.0f 影响力。" % def_inf
				return false
			if int(sim.relations.get(target_cid, 0)) < 10:
				sim.last_error = "双边关系达到 10 以上方可签署防御协定。"
				return false
			if float(sim.infamy) >= 50.0:
				sim.last_error = "我国恶名昭彰（%.0f ≥ 50），%s拒绝与我签署防御协定。" % [sim.infamy, sim.country_name(target_cid)]
				return false
			var att_def: Dictionary = sim.ai_attitude(target_cid)
			if int(att_def.get("tier", 2)) <= 1:
				sim.last_error = "%s对我国%s，不会签署防御协定。" % [sim.country_name(target_cid), str(att_def.get("label", "警惕"))]
				return false
			sim.influence -= def_inf
			sim.embargoes.erase(target_cid)
			sim.defensive_pacts.append(target_cid)
			sim.relations[target_cid] = mini(100, int(sim.relations.get(target_cid, 0)) + 8)
			sim.country_leverage[target_cid] = minf(100.0, float(sim.country_leverage.get(target_cid, 0.0)) + 12.0)
			sim.log_entry("防御同盟生效", "与%s签署互保防御协定，危机时刻可协同拒敌。" % sim.country_name(target_cid))
		"alliance":
			if target_cid in sim.alliances:
				sim.alliances.erase(target_cid)
				sim.relations[target_cid] = maxi(-100, int(sim.relations.get(target_cid, 0)) - 18)
				sim.truces[target_cid] = maxi(int(sim.truces.get(target_cid, 0)), 12)
				sim.log_entry("撕毁军事同盟", "已解除与%s的全面军事同盟（关系-18，进入12周外交冷却/停战期）。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			var ally_inf: float = 30.0 * inf_mult
			if sim.influence < ally_inf:
				sim.last_error = "缔结全面军事同盟需要 %.0f 影响力。" % ally_inf
				return false
			if int(sim.relations.get(target_cid, 0)) < 30:
				sim.last_error = "缔结全面同盟需要关系 >= 30。"
				return false
			if float(sim.infamy) >= 25.0:
				sim.last_error = "因我国恶名过高（%.0f ≥ 25 声名狼藉），%s拒绝缔结全面军事同盟。" % [sim.infamy, sim.country_name(target_cid)]
				return false
			var att_ally: Dictionary = sim.ai_attitude(target_cid)
			if int(att_ally.get("tier", 2)) < 3:
				sim.last_error = "%s对我国态度为「%s」，尚不足以缔结全面军事同盟（需「友好」及以上）。" % [sim.country_name(target_cid), str(att_ally.get("label", "中立"))]
				return false
			sim.influence -= ally_inf
			sim.embargoes.erase(target_cid)
			if target_cid in sim.defensive_pacts:
				sim.defensive_pacts.erase(target_cid)
			sim.alliances.append(target_cid)
			_add_prestige_bonus(sim, 2.0)
			sim.relations[target_cid] = mini(100, int(sim.relations.get(target_cid, 0)) + 12)
			sim.country_leverage[target_cid] = minf(100.0, float(sim.country_leverage.get(target_cid, 0.0)) + 20.0)
			sim.log_entry("全面同盟缔结", "与%s结成全面攻守军事同盟！列强联动威望 +2。" % sim.country_name(target_cid))
		"guarantee_independence":
			if target_cid in sim.guarantees:
				sim.guarantees.erase(target_cid)
				sim.relations[target_cid] = maxi(-100, int(sim.relations.get(target_cid, 0)) - 8)
				sim.log_entry("撤销独立保障", "已停止对%s的独立主权庇护承诺。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			var gua_inf: float = 15.0 * inf_mult
			if sim.influence < gua_inf:
				sim.last_error = "宣布保障独立需要 %.0f 影响力。" % gua_inf
				return false
			if int(sim.relations.get(target_cid, 0)) < -10:
				sim.last_error = "关系低于 -10 无法授予独立保障。"
				return false
			sim.influence -= gua_inf
			sim.embargoes.erase(target_cid)
			sim.guarantees.append(target_cid)
			var milestone: String = "guarantee_" + target_cid
			if not sim._claimed_milestones.has(milestone):
				sim._claimed_milestones[milestone] = true
				_add_prestige_bonus(sim, 1.0)
				sim.relations[target_cid] = mini(100, int(sim.relations.get(target_cid, 0)) + 10)
				sim.country_leverage[target_cid] = minf(100.0, float(sim.country_leverage.get(target_cid, 0.0)) + 15.0)
			sim.log_entry("独立主权保障", "宣布正式保障%s主权独立。" % sim.country_name(target_cid))
		"bankroll":
			if target_cid in sim.bankrolls:
				sim.bankrolls.erase(target_cid)
				sim.log_entry("停止财政资助", "已终止对%s的每周财政资助拨款。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			var br_inf: float = 10.0 * inf_mult
			if sim.influence < br_inf:
				sim.last_error = "启动财政资助条约需要 %.0f 影响力。" % br_inf
				return false
			if sim.treasury < 3000.0:
				sim.last_error = "启动财政资助需至少 £3,000 国库储备。"
				return false
			sim.influence -= br_inf
			sim.embargoes.erase(target_cid)
			sim.bankrolls.append(target_cid)
			sim.country_leverage[target_cid] = minf(100.0, float(sim.country_leverage.get(target_cid, 0.0)) + 10.0)
			sim.log_entry("财政资助条约", "开始每周向%s划拨资助款，稳定提升关系并积攒外债人情。" % sim.country_name(target_cid))
		"embargo":
			if target_cid in sim.embargoes:
				sim.embargoes.erase(target_cid)
				sim.log_entry("解除贸易禁运", "已恢复与%s的商船通商。" % sim.country_name(target_cid))
				sim.recalculate()
				return true
			if sim.influence < 10.0:
				sim.last_error = "实施贸易禁运需要10影响力。"
				return false
			sim.influence -= 10.0
			var had_pact: bool = target_cid in sim.trade_pacts
			sim.trade_pacts.erase(target_cid)
			sim.treaty_ports.erase(target_cid)
			sim.investment_rights.erase(target_cid)
			sim.granted_investment_rights.erase(target_cid)
			sim.treaty_payments.erase(target_cid)
			sim.defensive_pacts.erase(target_cid)
			sim.alliances.erase(target_cid)
			sim.guarantees.erase(target_cid)
			sim.bankrolls.erase(target_cid)
			sim.embargoes.append(target_cid)
			sim.relations[target_cid] = maxi(-100, int(sim.relations.get(target_cid, 0)) - 15)
			if had_pact:
				sim.country_leverage[target_cid] = maxf(0.0, float(sim.country_leverage.get(target_cid, 0.0)) - 15.0)
			sim.log_entry("贸易禁运生效", "已对%s实施全面商路封锁与禁运。" % sim.country_name(target_cid))
	sim.recalculate()
	return true


static func create_power_bloc(sim, identity: String, bloc_name: String = "") -> bool:
	sim.last_error = ""
	if not Data.BLOC_IDENTITIES.has(identity):
		sim.last_error = "无效的势力集团核心纲领。"
		return false
	if sim.influence < 25.0:
		sim.last_error = "组建势力集团需要25影响力。"
		return false
	if sim.prestige < 25 and subject_ids(sim).is_empty():
		sim.last_error = "组建势力集团需要25威望或拥有至少1个属国。"
		return false
	sim.influence -= 25.0
	var was_empty: bool = sim.power_bloc.is_empty()
	var b_name: String = bloc_name.strip_edges()
	if b_name == "":
		b_name = "%s%s" % [sim.country_name(), Data.BLOC_IDENTITIES[identity].name]
	var prev_members: Array = []
	for mem in Array(sim.power_bloc.get("members", subject_ids(sim))):
		var sm: String = str(mem)
		if sm != "" and sm != sim.player and not (sm in prev_members):
			prev_members.append(sm)
	var prev_principles: Array = Array(sim.power_bloc.get("principles", []))
	var prev_levels: Dictionary = (sim.power_bloc.get("principle_levels", {}) as Dictionary).duplicate(true) if sim.power_bloc.get("principle_levels") is Dictionary else {}
	for pk_init in prev_principles:
		if not prev_levels.has(str(pk_init)):
			prev_levels[str(pk_init)] = 1
	sim.power_bloc = {
		"name": b_name,
		"identity": identity,
		"leader": sim.player,
		"cohesion": maxf(70.0, float(sim.power_bloc.get("cohesion", 72.0))),
		"principles": prev_principles,
		"principle_levels": prev_levels,
		"members": prev_members,
	}
	if was_empty:
		_add_prestige_bonus(sim, 6.0)
	sim.log_entry("势力集团创立" if was_empty else "势力集团改组", "《%s》正式%s（%s）。" % [b_name, "宣告成立" if was_empty else "重整纲领", Data.BLOC_IDENTITIES[identity].name])
	sim.recalculate()
	return true


static func bloc_principle_level(sim, principle_id: String) -> int:
	if sim.power_bloc.is_empty():
		return 0
	var prins: Array = Array(sim.power_bloc.get("principles", []))
	if not (principle_id in prins):
		return 0
	var p_levels: Dictionary = sim.power_bloc.get("principle_levels", {}) if sim.power_bloc.get("principle_levels") is Dictionary else {}
	return clampi(int(p_levels.get(principle_id, 1)), 1, 3)


static func bloc_principle_mult(sim, principle_id: String) -> float:
	var lv: int = bloc_principle_level(sim, principle_id)
	if lv <= 0:
		return 0.0
	if lv == 1:
		return 1.0
	if lv == 2:
		return 1.55
	return 2.20


static func set_bloc_principle(sim, principle_id: String) -> bool:
	sim.last_error = ""
	if sim.power_bloc.is_empty() or not Data.BLOC_PRINCIPLES.has(principle_id):
		sim.last_error = "请先组建势力集团并选择有效信条。"
		return false
	var prins: Array = Array(sim.power_bloc.get("principles", []))
	var p_levels: Dictionary = (sim.power_bloc.get("principle_levels", {}) as Dictionary).duplicate(true) if sim.power_bloc.get("principle_levels") is Dictionary else {}
	if principle_id in prins:
		prins.erase(principle_id)
		p_levels.erase(principle_id)
		sim.power_bloc["principles"] = prins
		sim.power_bloc["principle_levels"] = p_levels
		sim.recalculate()
		return true
	if prins.size() >= 3:
		sim.last_error = "势力集团最多启用3项信条。"
		return false
	if sim.influence < 15.0:
		sim.last_error = "颁布集团信条需要15影响力。"
		return false
	sim.influence -= 15.0
	prins.append(principle_id)
	p_levels[principle_id] = 1
	sim.power_bloc["principles"] = prins
	sim.power_bloc["principle_levels"] = p_levels
	sim.log_entry("集团信条生效", "势力集团新增《%s》I 级信条。" % Data.BLOC_PRINCIPLES[principle_id].name)
	sim.recalculate()
	return true


static func upgrade_bloc_principle(sim, principle_id: String) -> bool:
	sim.last_error = ""
	if sim.power_bloc.is_empty() or not Data.BLOC_PRINCIPLES.has(principle_id):
		sim.last_error = "请先组建势力集团并启用该信条。"
		return false
	var prins: Array = Array(sim.power_bloc.get("principles", []))
	if not (principle_id in prins):
		sim.last_error = "只能晋升已启用的集团核心信条。"
		return false
	var cur_lv: int = bloc_principle_level(sim, principle_id)
	if cur_lv >= 3:
		sim.last_error = "《%s》已达最高 III 级信条。" % str(Data.BLOC_PRINCIPLES[principle_id].get("name", principle_id))
		return false
	var next_lv: int = cur_lv + 1
	var inf_cost: float = 20.0 if next_lv == 2 else 30.0
	var req_coh: float = 55.0 if next_lv == 2 else 70.0
	var cur_coh: float = float(sim.power_bloc.get("cohesion", 70.0))
	if cur_coh < req_coh:
		sim.last_error = "晋升至 %s 级信条需要集团凝聚力 ≥ %.0f（当前 %.0f）。" % ["II" if next_lv == 2 else "III", req_coh, cur_coh]
		return false
	if sim.influence < inf_cost:
		sim.last_error = "晋升至 %s 级信条需要 %.0f 影响力。" % ["II" if next_lv == 2 else "III", inf_cost]
		return false
	sim.influence -= inf_cost
	var p_levels: Dictionary = (sim.power_bloc.get("principle_levels", {}) as Dictionary).duplicate(true) if sim.power_bloc.get("principle_levels") is Dictionary else {}
	p_levels[principle_id] = next_lv
	sim.power_bloc["principle_levels"] = p_levels
	sim.power_bloc["cohesion"] = clampf(cur_coh - 5.0, 20.0, 100.0)
	var tier_arr: Array = Data.BLOC_PRINCIPLE_TIERS.get(principle_id, [])
	var tier_spec: Dictionary = tier_arr[clampi(next_lv - 1, 0, tier_arr.size() - 1)] if not tier_arr.is_empty() else {}
	var roman: String = "II" if next_lv == 2 else "III"
	sim.log_entry("集团信条晋升", "《%s》已晋升至 %s 级（%s；耗影响力 %.0f）。" % [
		str(Data.BLOC_PRINCIPLES[principle_id].get("name", principle_id)),
		roman,
		str(tier_spec.get("desc", "")),
		inf_cost,
	])
	sim.recalculate()
	return true


static func build_leverage(sim, target_cid: String) -> bool:
	sim.last_error = ""
	if target_cid == "" or target_cid == sim.player or not sim.countries.has(target_cid):
		sim.last_error = "无效的目标国家。"
		return false
	if sim.is_country_extinct(target_cid):
		sim.last_error = "%s政权已消亡，无法对其构建外交杠杆。" % sim.country_name(target_cid)
		return false
	if bool(sim.countries[target_cid].get("decentralized", false)):
		sim.last_error = "不能对松散部落构建主权外交杠杆。"
		return false
	if sim.influence < 15.0:
		sim.last_error = "扩大外交杠杆需要15影响力。"
		return false
	sim.influence -= 15.0
	var gain: float = 25.0 + (8.0 if target_cid in sim.trade_pacts else 0.0) + (10.0 if target_cid in sim.investment_rights else 0.0)
	if "multilateral_alliances" in sim.completed_tech:
		gain *= 1.2
	sim.country_leverage[target_cid] = minf(100.0, float(sim.country_leverage.get(target_cid, 0.0)) + gain)
	sim.log_entry("外交杠杆扩张", "对%s的外交杠杆提升至 %.0f%%。" % [sim.country_name(target_cid), float(sim.country_leverage[target_cid])])
	return true


static func invite_to_bloc(sim, target_cid: String) -> bool:
	sim.last_error = ""
	if sim.power_bloc.is_empty():
		sim.last_error = "尚未建立势力集团。"
		return false
	if target_cid == "" or target_cid == sim.player or not sim.countries.has(target_cid):
		sim.last_error = "无效的邀请对象。"
		return false
	if sim.is_country_extinct(target_cid):
		sim.last_error = "%s政权已消亡，无法加入势力集团。" % sim.country_name(target_cid)
		return false
	if bool(sim.countries[target_cid].get("decentralized", false)):
		sim.last_error = "松散部落无法加入势力集团，仅能通过殖民开拓吞并。"
		return false
	var members: Array = Array(sim.power_bloc.get("members", []))
	if target_cid in members:
		sim.last_error = "该国已在势力集团之内。"
		return false
	var lev: float = float(sim.country_leverage.get(target_cid, 0.0))
	var rel: int = int(sim.relations.get(target_cid, 0))
	if lev < 50.0 and rel < 40 and suzerain_id(sim, target_cid) != sim.player:
		sim.last_error = "邀请加入集团需要对其杠杆>=50或关系>=40。"
		return false
	if sim.influence < 20.0:
		sim.last_error = "邀请加入集团需要20影响力。"
		return false
	sim.influence -= 20.0
	members.append(target_cid)
	sim.power_bloc["members"] = members
	sim.power_bloc["cohesion"] = clampf(float(sim.power_bloc.get("cohesion", 70.0)) - 4.0, 20.0, 100.0)
	sim.relations[target_cid] = mini(100, rel + 10)
	sim.log_entry("纳入势力集团", "%s已正式加入『%s』。" % [sim.country_name(target_cid), str(sim.power_bloc.get("name", "势力集团"))])
	sim.recalculate()
	return true


static func foreign_invest(sim, target_cid: String, region_id: String, building_id: String) -> bool:
	sim.last_error = ""
	if target_cid == "" or target_cid == sim.player or not sim.countries.has(target_cid):
		sim.last_error = "无效的境外投资目标国。"
		return false
	if sim.is_country_extinct(target_cid):
		sim.last_error = "%s政权已消亡，无法进行境外投资。" % sim.country_name(target_cid)
		return false
	if bool(sim.countries[target_cid].get("decentralized", false)):
		sim.last_error = "无法向松散部落地区直接投资。"
		return false
	if sim.owners.get(region_id, "") != target_cid or not Data.BUILDINGS.has(building_id):
		sim.last_error = "所选地区不属于该目标国，或建筑类型无效。"
		return false
	var can_invest: bool = (target_cid in sim.investment_rights) or (target_cid in sim.power_bloc.get("members", [])) or (suzerain_id(sim, target_cid) == sim.player) or ("foreign_investment" in sim.power_bloc.get("principles", []))
	if not can_invest:
		sim.last_error = "需要对方投资协定、宗主关系或集团『跨境投资宪章』。"
		return false
	var req: String = str(Data.BUILDINGS[building_id].get("tech", ""))
	if req != "" and req not in sim.completed_tech:
		sim.last_error = "请先研究%s。" % Data.TECHS[req].name
		return false
	# 与入境外资对齐：目标区矿床/耕地容量满时拒绝（此前可无限堆叠到储量之外）。
	var cap_err: String = sim._construction_capacity_error(region_id, building_id)
	if cap_err != "":
		sim.last_error = cap_err
		return false
	var cost: float = float(Data.BUILDINGS[building_id].cost)
	for c_id in sim.companies:
		if str(sim.company_charters.get(c_id, "")) == "colonial":
			cost *= 0.80
			break
	var fi_lv_b: int = bloc_principle_level(sim, "foreign_investment")
	if fi_lv_b == 2:
		cost *= 0.90
	elif fi_lv_b >= 3:
		cost *= 0.82
	if sim.treasury < cost:
		sim.last_error = "国库资金不足（需要£%d）。" % int(round(cost))
		return false
	sim.treasury -= cost
	if not sim.foreign_investments.has(region_id):
		sim.foreign_investments[region_id] = {}
	sim.foreign_investments[region_id][building_id] = int(sim.foreign_investments[region_id].get(building_id, 0)) + 1
	sim.country_leverage[target_cid] = minf(100.0, float(sim.country_leverage.get(target_cid, 0.0)) + 8.0)
	sim.log_entry("跨境资本输出", "在%s的%s投资兴建1级%s，每周回流海外股息。" % [sim.country_name(target_cid), str(sim.regions_meta.get(region_id, {}).get("name", region_id)), Data.BUILDINGS[building_id].name])
	sim.recalculate()
	return true


static func change_subject_autonomy(sim, sub_cid: String, delta: int) -> bool:
	sim.last_error = ""
	if not (sub_cid in subject_ids(sim)) or delta not in [-1, 1]:
		sim.last_error = "仅可调整直接属国的自治层级。"
		return false
	var cur: int = subject_tier(sim, sub_cid)
	var nxt: int = clampi(cur + delta, 0, 3)
	if nxt == cur:
		sim.last_error = "该属国已处于最高/最低自治层级。"
		return false
	if sim.authority < 15.0:
		sim.last_error = "调整属国自治层级需要15权威。"
		return false
	sim.authority -= 15.0
	var nxt_type: String = subject_type_for_tier(nxt)
	sim.subject_autonomy[sub_cid] = nxt
	sim.world_state_rev += 1
	if sim.countries.has(sub_cid):
		sim.countries[sub_cid]["subject_type"] = nxt_type
	var cur_ld: float = float(sim.subject_liberty_desire.get(sub_cid, 35.0))
	if delta > 0:
		sim.subject_liberty_desire[sub_cid] = minf(100.0, cur_ld + 14.0)
	elif delta < 0:
		sim.subject_liberty_desire[sub_cid] = maxf(0.0, cur_ld - 14.0)
	if delta > 0 and sim.relations.has(sub_cid):
		sim.relations[sub_cid] = maxi(-100, int(sim.relations[sub_cid]) - 10)
	elif delta < 0 and sim.relations.has(sub_cid):
		sim.relations[sub_cid] = mini(100, int(sim.relations[sub_cid]) + 8)
	var color_note := "（地图涂色随宗主国）" if subject_uses_overlord_color(nxt_type) else "（保留自身地图涂色）"
	sync_dynamic_country_names(sim)
	sim.log_entry("属国体制调整", "%s的属邦地位已调整为『%s』%s。" % [sim.country_name(sub_cid), subject_type_name(nxt_type), color_note])
	sim.recalculate()
	return true


static func tick_subjects(sim) -> void:
	var ex_lv_ld: int = bloc_principle_level(sim, "exploitation_of_members")
	var ex_ld_cut: float = float(maxi(0, ex_lv_ld - 1)) * 4.5
	for sub_cid in subject_ids(sim):
		var tier: int = subject_tier(sim, sub_cid)
		var rel: float = float(sim.relations.get(sub_cid, 0))
		var sub_p: int = int(sim.countries.get(sub_cid, {}).get("prestige", 10))
		var lev: float = float(sim.country_leverage.get(sub_cid, 0.0))
		var target_ld: float = 28.0 + float(tier) * 10.0 - rel * 0.25 - clampf(float(sim.prestige - sub_p) * 0.12, -15.0, 20.0) + maxf(0.0, sim.infamy - 25.0) * 0.35 - lev * 0.12 - ex_ld_cut
		target_ld = clampf(target_ld, 0.0, 100.0)
		var cur_ld: float = float(sim.subject_liberty_desire.get(sub_cid, 35.0))
		var ld_inf_wk: float = float(sim.infamy_tier().get("ld_weekly", 0.0))
		sim.subject_liberty_desire[sub_cid] = clampf(lerpf(cur_ld, target_ld, 0.05) + ld_inf_wk, 0.0, 100.0)
	_tick_subject_rebellion(sim)
	tick_ai_plays(sim)
	tick_pacts(sim)


static func tick_pacts(sim) -> void:
	for br_cid_v in sim.bankrolls:
		var br_cid: String = str(br_cid_v)
		if not sim.countries.has(br_cid):
			continue
		if sim.relations.has(br_cid):
			sim.relations[br_cid] = mini(100, int(sim.relations[br_cid]) + 1)
		sim.country_leverage[br_cid] = minf(100.0, float(sim.country_leverage.get(br_cid, 0.0)) + 2.0)
		var cur_ob: int = int(sim.obligations.get(br_cid, 0))
		if sim.week % 10 == 0 and cur_ob < 3:
			sim.obligations[br_cid] = cur_ob + 1
	var expired_truces: Array = []
	for t_cid in sim.truces:
		var rem: int = int(sim.truces[t_cid]) - 1
		if rem <= 0:
			expired_truces.append(t_cid)
		else:
			sim.truces[t_cid] = rem
	for et in expired_truces:
		sim.truces.erase(et)


static func _mark_country_extinct(sim, cid: String, annexer: String = "") -> void:
	if cid == "" or cid == sim.player:
		return
	if sim.countries.has(cid):
		sim.countries[cid]["extinct"] = true
		sim.countries[cid]["subject_of"] = ""
		sim.countries[cid]["subject_type"] = ""
		sim.countries[cid]["gdp"] = 0.0
		sim.countries[cid]["population"] = 0.0
		sim.countries[cid]["blds"] = 0.0
		sim.countries[cid]["treasury"] = 0.0
		sim.countries[cid]["army"] = 0
		sim.countries[cid]["navy"] = 0
		sim.countries[cid]["prestige"] = 0
	var new_suz: String = ""
	if annexer != "" and annexer != cid and (annexer == sim.player or (sim.countries.has(annexer) and not bool(sim.countries[annexer].get("extinct", false)))):
		new_suz = annexer
	for s_k in sim.countries:
		if str(sim.countries[s_k].get("subject_of", "")) == cid:
			sim.countries[s_k]["subject_of"] = new_suz
			if new_suz == "":
				sim.countries[s_k]["subject_type"] = ""
			sim.subject_overrides[s_k] = new_suz
			if new_suz == sim.player and not sim.subject_autonomy.has(s_k):
				sim.subject_autonomy[s_k] = tier_for_subject_type(str(sim.countries[s_k].get("subject_type", "dominion")))
			elif new_suz != sim.player:
				sim.subject_autonomy.erase(s_k)
				sim.subject_liberty_desire.erase(s_k)
	sim.war_reparations.erase(cid)
	sim.trade_pacts.erase(cid)
	sim.defensive_pacts.erase(cid)
	sim.alliances.erase(cid)
	sim.guarantees.erase(cid)
	sim.bankrolls.erase(cid)
	sim.embargoes.erase(cid)
	sim.treaty_ports.erase(cid)
	sim.investment_rights.erase(cid)
	sim.granted_investment_rights.erase(cid)
	sim.treaty_payments.erase(cid)
	sim.open_market_targets.erase(cid)
	sim.rivals.erase(cid)
	sim.ongoing_diplomacy.erase(cid)
	sim.subject_autonomy.erase(cid)
	sim.subject_liberty_desire.erase(cid)
	sim.truces.erase(cid)
	sim.obligations.erase(cid)
	sim.ai_ledgers.erase(cid)
	if not sim.power_bloc.is_empty():
		var members: Array = sim.power_bloc.get("members", [])
		members.erase(cid)
		sim.power_bloc["members"] = members


static func annex_subject(sim, sub_cid: String) -> bool:
	sim.last_error = ""
	if not (sub_cid in subject_ids(sim)):
		sim.last_error = "只能兼并本国的直接附庸属国。"
		return false
	if subject_tier(sim, sub_cid) < 3:
		sim.last_error = "需先将属国调整为『附属国』层级方可执行和平兼并。"
		return false
	var ld: float = float(sim.subject_liberty_desire.get(sub_cid, 50.0))
	if ld > 25.0:
		sim.last_error = "属国独立倾向过高（%.0f > 25），请先改善关系并提升外交杠杆。" % ld
		return false
	if sim.relations.get(sub_cid, 0) < 40:
		sim.last_error = "兼并傀儡属国需要双边关系达到 40 以上。"
		return false
	if sim.influence < 40.0:
		sim.last_error = "执行属国兼并需要 40 影响力。"
		return false
	sim.influence -= 40.0
	sim.infamy = minf(120.0, sim.infamy + 8.0)
	var sub_rids: Array = []
	for rid in sim.owners.keys():
		if str(sim.owners[rid]) == sub_cid:
			sub_rids.append(str(rid))
	var cap_sub: String = str(sub_rids[0]) if not sub_rids.is_empty() else ""
	var gained: int = sim.transfer_regions(sub_rids, sim.player)
	_mark_country_extinct(sim, sub_cid, sim.player)
	sim.world_state_rev += 1
	sim._on_infamy_gain(8.0, cap_sub, sub_cid)
	_add_prestige_bonus(sim, 12.0)
	sim.log_entry("兼并附庸属国", "%s（共%d州）已正式并入国家直辖版图（威望+12，恶名+8）。" % [sim.country_name(sub_cid), gained])
	sim.recalculate()
	return true


static func sway_play_ally(sim, ally_cid: String) -> bool:
	sim.last_error = ""
	if sim.conflict.state.is_empty():
		sim.last_error = "当前没有正在进行的外交博弈。"
		return false
	if str(sim.conflict.state.get("phase", "")) != "negotiation":
		sim.last_error = "只能在战前外交谈判阶段游说盟友参战。"
		return false
	if str(sim.conflict.state.get("escalation_phase", "")) == "countdown":
		sim.last_error = "终局倒计时（Countdown）阶段交涉已锁定，无法继续游说第三方参战。"
		return false
	var target: String = str(sim.conflict.state.get("target", ""))
	if ally_cid == "" or ally_cid == sim.player or ally_cid == target or sim.is_decentralized(ally_cid) or sim.is_country_extinct(ally_cid):
		sim.last_error = "无效的拉拢盟友对象。"
		return false
	if ally_cid in sim.play_def_allies:
		sim.last_error = "该国已站在敌方防守阵营，无法拉拢。"
		return false
	if ally_cid in sim.play_allies:
		sim.last_error = "该国已加入我方外交阵营。"
		return false
	if sim.play_allies.size() >= 2:
		sim.last_error = "单场外交博弈最多拉拢 2 个强援盟友。"
		return false
	var in_bloc: bool = ally_cid in sim.power_bloc.get("members", [])
	var is_sub: bool = str(sim.countries.get(ally_cid, {}).get("subject_of", "")) == sim.player
	var has_mil_pact: bool = (ally_cid in sim.alliances) or (ally_cid in sim.defensive_pacts)
	var has_ob: bool = int(sim.obligations.get(ally_cid, 0)) > 0
	if not in_bloc and not is_sub and not has_mil_pact and not has_ob and int(sim.relations.get(ally_cid, 0)) < 25:
		sim.last_error = "拉拢该国参战需关系>=25、同盟条约、人情或同属势力集团。"
		return false
	var cur_m: float = float(sim.conflict.state.get("maneuvers", 100.0))
	if sim.conflict.state.has("maneuvers") and cur_m < 20.0:
		sim.last_error = "游说盟友参战需要 20 点博弈资源（Maneuvers），当前仅余 %.0f 点。" % cur_m
		return false
	var inf_cost: float = 0.0 if (has_mil_pact or has_ob) else 15.0
	if sim.influence < inf_cost:
		sim.last_error = "游说盟友参战需要 15 影响力。"
		return false
	if sim.conflict.state.has("maneuvers"):
		sim.conflict.state["maneuvers"] = maxf(0.0, cur_m - 20.0)
	sim.influence -= inf_cost
	if has_ob and not has_mil_pact:
		sim.obligations[ally_cid] = maxi(0, int(sim.obligations[ally_cid]) - 1)
		if int(sim.obligations[ally_cid]) == 0:
			sim.obligations.erase(ally_cid)
	sim.play_allies.append(ally_cid)
	sim.conflict.state["own_support"] = minf(100.0, float(sim.conflict.state.get("own_support", 100.0)) + 6.0)
	sim.log_entry("拉拢外援", "%s响应我方游说站在我方外交博弈阵营，联军战力大幅增强。" % sim.country_name(ally_cid))
	return true


static func apply_wargoal_outcome(sim, target_cid: String, wargoal_id: String, region_id: String = "", defer_population: bool = false) -> bool:
	var goal_region: String = region_id
	if goal_region == "" and not sim.conflict.state.is_empty():
		goal_region = str(sim.conflict.state.get("goal_region", ""))
	if goal_region != "" and str(sim.owners.get(goal_region, "")) == sim.player and not sim.buildings.has(goal_region):
		var rm: Dictionary = sim.regions_meta.get(goal_region, {})
		sim.buildings[goal_region] = sim._default_region_buildings(str(rm.get("resource", "")))
		sim.private_levels[goal_region] = {}
		sim.production_methods[goal_region] = {}
	match wargoal_id:
		"recognize", "force_recognition":
			sim.recognized_override = true
			if sim.countries.has(sim.player):
				sim.countries[sim.player]["recognized"] = true
			_add_prestige_bonus(sim, 15.0)
			sim.log_entry("外交承认", "%s在条约中被迫正式承认我国列强地位！" % sim.country_name(target_cid))
		"subjugate", "make_vassal":
			if target_cid != "" and target_cid != sim.player and sim.countries.has(target_cid):
				sim.countries[target_cid]["subject_of"] = sim.player
				sim.countries[target_cid]["subject_type"] = "vassal"
				sim.subject_overrides[target_cid] = sim.player
				sim.subject_autonomy[target_cid] = 3
				sim.world_state_rev += 1
				sim.subject_liberty_desire[target_cid] = 52.0
				sync_dynamic_country_names(sim)
				sim.log_entry("纳入附庸", "%s已成为我国的附属国，涂色随宗主国统一并按周缴纳岁贡。" % sim.country_name(target_cid))
		"make_puppet":
			if target_cid != "" and target_cid != sim.player and sim.countries.has(target_cid):
				sim.countries[target_cid]["subject_of"] = sim.player
				sim.countries[target_cid]["subject_type"] = "vassal"
				sim.subject_overrides[target_cid] = sim.player
				sim.subject_autonomy[target_cid] = 3
				sim.world_state_rev += 1
				sim.subject_liberty_desire[target_cid] = 65.0
				sync_dynamic_country_names(sim)
				_add_prestige_bonus(sim, 12.0)
				sim.log_entry("建立傀儡", "%s已被设立为完全受控的傀儡国，全权听命并按周交付两成岁贡！" % sim.country_name(target_cid))
		"make_dominion":
			if target_cid != "" and target_cid != sim.player and sim.countries.has(target_cid):
				sim.countries[target_cid]["subject_of"] = sim.player
				sim.countries[target_cid]["subject_type"] = "dominion"
				sim.subject_overrides[target_cid] = sim.player
				sim.subject_autonomy[target_cid] = 1
				sim.world_state_rev += 1
				sim.subject_liberty_desire[target_cid] = 35.0
				sync_dynamic_country_names(sim)
				_add_prestige_bonus(sim, 8.0)
				sim.log_entry("设立自治领", "%s已成为我国下辖自治领，享有部分内政自主权并缴纳一成岁贡。" % sim.country_name(target_cid))
		"reparations", "money_transfer":
			if target_cid != "" and not sim.war_reparations.has(target_cid):
				var rep_amt: float = sim.country_fiscal_base(target_cid)
				sim.war_reparations[target_cid] = {"weeks": 260, "amount": rep_amt}
				sim.log_entry("战争赔款", "%s承诺在未来五年每周向我国支付 £%d 战争赔款。" % [sim.country_name(target_cid), int(rep_amt)])
		"open_market":
			if target_cid != "":
				if not (target_cid in sim.open_market_targets):
					sim.open_market_targets.append(target_cid)
				if not (target_cid in sim.trade_pacts):
					sim.trade_pacts.append(target_cid)
				sim.log_entry("强迫开放市场", "%s已对我国解除贸易壁垒并开放通商特权。" % sim.country_name(target_cid))
		"take_treaty_port":
			if target_cid != "":
				var port_rid: String = region_id if region_id != "" else goal_region
				if port_rid == "" or str(sim.owners.get(port_rid, "")) != target_cid:
					sim.last_error = "条约港目标州已不存在或不再属于缔约方。"
					return false
				var carved_id: String = sim.create_treaty_port(port_rid, sim.player, "", -1, defer_population)
				if carved_id == "":
					sim.last_error = "无法割让条约港。"
					return false
				if not (target_cid in sim.treaty_ports):
					sim.treaty_ports.append(target_cid)
				if not (target_cid in sim.open_market_targets):
					sim.open_market_targets.append(target_cid)
				if not (target_cid in sim.trade_pacts):
					sim.trade_pacts.append(target_cid)
				_add_prestige_bonus(sim, 6.0)
				sim.world_state_rev += 1
				var p_title: String = str(sim.regions_meta.get(carved_id, {}).get("name", carved_id))
				sim.log_entry("开设通商口岸", "%s被迫割让%s作为独立条约港飞地，并向我方永久开放免税通商特权！" % [sim.country_name(target_cid), p_title])
		"annex_country":
			if target_cid != "" and target_cid != sim.player:
				var to_annex: Array = []
				for r_k in sim.owners:
					if str(sim.owners[r_k]) == target_cid:
						to_annex.append(str(r_k))
				for r_ann in to_annex:
					sim._assign_region_owner(r_ann, sim.player, true)
				sim.consolidate_split_states()
				if not defer_population:
					PopEngine.step_pops(sim, false)
				_mark_country_extinct(sim, target_cid, sim.player)
				_add_prestige_bonus(sim, 25.0)
				sim.world_state_rev += 1
				sim.log_entry("吞并全境", "%s政权已被彻底终结，其全部领土与下辖附庸已悉数并入我国！" % sim.country_name(target_cid))
		"ban_slavery":
			if target_cid != "" and sim.countries.has(target_cid):
				sim.countries[target_cid]["slavery_banned"] = true
				var t_laws: Array = Array(sim.countries[target_cid].get("laws", [])).duplicate()
				t_laws.erase("slave_trade")
				t_laws.erase("legacy_slavery")
				if not ("abolition" in t_laws):
					t_laws.append("abolition")
				sim.countries[target_cid]["laws"] = t_laws
				_add_prestige_bonus(sim, 8.0)
				sim.world_state_rev += 1
				sim.log_entry("强制废奴", "%s被迫废止奴隶制并颁布废奴法令，人道主义声望显著提升。" % sim.country_name(target_cid))
		"cut_down_to_size":
			if target_cid != "" and target_cid != sim.player:
				var rolled_back: int = 0
				for r_k in sim.owners:
					if str(sim.owners[r_k]) == target_cid:
						var orig_c: String = str(sim.initial_owners.get(r_k, ""))
						if orig_c != "" and orig_c != target_cid and orig_c != sim.player and sim.countries.has(orig_c):
							sim._assign_region_owner(r_k, orig_c)
							sim.countries[orig_c]["extinct"] = false
							if int(sim.countries[orig_c].get("army", 0)) <= 0:
								sim.countries[orig_c]["army"] = 4
							if float(sim.countries[orig_c].get("prestige", 0.0)) <= 0.0:
								sim.countries[orig_c]["prestige"] = 10.0
							rolled_back += 1
				for s_k in sim.countries:
					if str(sim.countries[s_k].get("subject_of", "")) == target_cid:
						var base_s: String = str(Data.get_world_meta().countries.get(s_k, {}).get("subject_of", ""))
						if base_s != target_cid:
							sim.countries[s_k]["subject_of"] = ""
							sim.subject_overrides[s_k] = ""
				_add_prestige_bonus(sim, 15.0)
				sim.world_state_rev += 1
				sim.log_entry("遏制扩张", "%s被迫交出近十年非法征服的 %d 处州域，霸权野心遭到沉重打击！" % [sim.country_name(target_cid), rolled_back])
		"humiliation":
			if target_cid != "" and sim.countries.has(target_cid):
				sim.countries[target_cid]["prestige"] = maxf(0.0, float(sim.countries[target_cid].get("prestige", 10.0)) - 25.0)
				_add_prestige_bonus(sim, 12.0)
				sim.truces[target_cid] = maxi(int(sim.truces.get(target_cid, 0)), 104)
				sim.log_entry("羞辱国家", "%s在国际条约中蒙受巨大羞辱：其威望骤跌25点，两年内无权对我发起博弈！" % sim.country_name(target_cid))
		"liberate_country":
			if target_cid != "":
				var liberated_cid: String = ""
				for r_k in sim.owners:
					if str(sim.owners[r_k]) == target_cid:
						var orig_c: String = str(sim.initial_owners.get(r_k, ""))
						if orig_c != "" and orig_c != target_cid and orig_c != sim.player and sim.countries.has(orig_c):
							liberated_cid = orig_c
							break
				if liberated_cid != "":
					for r_k in sim.owners:
						if str(sim.owners[r_k]) == target_cid and str(sim.initial_owners.get(r_k, "")) == liberated_cid:
							sim._assign_region_owner(r_k, liberated_cid)
					sim.countries[liberated_cid]["extinct"] = false
					sim.countries[liberated_cid]["subject_of"] = ""
					if int(sim.countries[liberated_cid].get("army", 0)) <= 0:
						sim.countries[liberated_cid]["army"] = 5
					if float(sim.countries[liberated_cid].get("prestige", 0.0)) <= 0.0:
						sim.countries[liberated_cid]["prestige"] = 12.0
					sim.subject_overrides[liberated_cid] = ""
					_add_prestige_bonus(sim, 14.0)
					sim.world_state_rev += 1
					sim.log_entry("解放国家", "被兼并的%s重获主权独立，国际社会对我国解放义举交口称赞！" % sim.country_name(liberated_cid))
		"liberate_subject":
			if target_cid != "":
				var target_sub: String = ""
				for s_k in sim.countries:
					if str(sim.countries[s_k].get("subject_of", "")) == target_cid:
						target_sub = s_k
						break
				if target_sub != "":
					sim.countries[target_sub]["subject_of"] = ""
					sim.subject_overrides[target_sub] = ""
					_add_prestige_bonus(sim, 10.0)
					sim.world_state_rev += 1
					sim.log_entry("解放附庸", "%s已摆脱%s的宗主羁绊，作为独立主权政体自立于万国！" % [sim.country_name(target_sub), sim.country_name(target_cid)])
		"return_state":
			var ret_rid: String = region_id if region_id != "" else goal_region
			if ret_rid != "" and str(sim.owners.get(ret_rid, "")) == target_cid:
				sim._assign_region_owner(ret_rid, sim.player)
				PopEngine.step_pops(sim, false)
			_add_prestige_bonus(sim, 6.0)
			sim.world_state_rev += 1
			var r_title: String = str(sim.regions_meta.get(ret_rid, {}).get("name", ret_rid))
			sim.log_entry("归还声索州", "%s承认我国历史法理声索，被占州域%s和平归还版图！" % [sim.country_name(target_cid), r_title])
		"transfer_subject":
			if target_cid != "":
				var target_sub: String = ""
				for s_k in sim.countries:
					if str(sim.countries[s_k].get("subject_of", "")) == target_cid:
						target_sub = s_k
						break
				if target_sub != "":
					var keep_tier: int = subject_tier(sim, target_sub)
					sim.countries[target_sub]["subject_of"] = sim.player
					sim.subject_overrides[target_sub] = sim.player
					sim.subject_autonomy[target_sub] = keep_tier
					sim.countries[target_sub]["subject_type"] = subject_type_for_tier(keep_tier)
					_add_prestige_bonus(sim, 12.0)
					sim.world_state_rev += 1
					sync_dynamic_country_names(sim)
					sim.log_entry("转移附庸", "%s对其属国%s的宗主权已依法移交我国管辖！" % [sim.country_name(target_cid), sim.country_name(target_sub)])
		"regime_change":
			if target_cid != "" and sim.countries.has(target_cid):
				var p_gov: String = sim.active_law_in_group("governance")
				if p_gov == "":
					p_gov = "monarchy"
				var gov_spec: Dictionary = Data.LAWS.get(p_gov, {})
				var gov_name: String = str(gov_spec.get("name", "立宪政体"))
				var t_laws: Array = Array(sim.countries[target_cid].get("laws", [])).duplicate()
				var cleaned_laws: Array = []
				for old_l in t_laws:
					if Data.law_group_id(str(old_l)) != "governance":
						cleaned_laws.append(old_l)
				cleaned_laws.append(p_gov)
				sim.countries[target_cid]["laws"] = cleaned_laws
				sim.countries[target_cid]["government"] = gov_name
				ai_set_relation(sim, sim.player, target_cid, mini(100, ai_relation(sim, sim.player, target_cid) + 30))
				_add_prestige_bonus(sim, 10.0)
				sim.world_state_rev += 1
				sync_dynamic_country_names(sim)
				sim.log_entry("政权更迭", "%s反动政府倒台，新内阁宣布颁布与我国相仿的「%s」政体！" % [sim.country_name(target_cid), gov_name])
		"increase_autonomy":
			var sub_cid: String = sim.player
			var cur_a: int = subject_tier(sim, sub_cid)
			if cur_a <= 0:
				if sim.countries.has(sub_cid):
					sim.countries[sub_cid]["subject_of"] = ""
					sim.countries[sub_cid]["subject_type"] = ""
				sim.subject_overrides[sub_cid] = ""
				sim.subject_autonomy.erase(sub_cid)
				_add_prestige_bonus(sim, 15.0)
				sim.world_state_rev += 1
				sync_dynamic_country_names(sim)
				sim.log_entry("赢得独立", "我国彻底摆脱宗主国%s的宗藩管辖，成为完全独立的主权国家！" % sim.country_name(target_cid))
			else:
				var nxt_a: int = clampi(cur_a - 1, 0, 3)
				sim.subject_autonomy[sub_cid] = nxt_a
				if sim.countries.has(sub_cid):
					sim.countries[sub_cid]["subject_type"] = subject_type_for_tier(nxt_a)
				_add_prestige_bonus(sim, 8.0)
				sim.world_state_rev += 1
				sync_dynamic_country_names(sim)
				sim.log_entry("提升自治", "我国摆脱宗主国%s的严密管辖，自治地位成功跃升为『%s』！" % [sim.country_name(target_cid), subject_type_name(subject_type_for_tier(nxt_a))])
		"reduce_autonomy":
			var sub_cid: String = target_cid
			var cur_a: int = subject_tier(sim, sub_cid)
			var nxt_a: int = clampi(cur_a + 1, 0, 3)
			sim.subject_autonomy[sub_cid] = nxt_a
			if sim.countries.has(sub_cid):
				sim.countries[sub_cid]["subject_type"] = subject_type_for_tier(nxt_a)
			_add_prestige_bonus(sim, 8.0)
			sim.world_state_rev += 1
			sync_dynamic_country_names(sim)
			sim.log_entry("削减自治", "属国%s的自治权遭到收紧，宗藩地位变更为『%s』，一体化程度进一步加深！" % [sim.country_name(target_cid), subject_type_name(subject_type_for_tier(nxt_a))])
	return true


static func intimidate_play(sim) -> Dictionary:
	sim.last_error = "战前威慑不战而降已取消，请通过正式战争或外交和约解决争端。"
	return {"success": false, "message": sim.last_error}


static func tick_world_ai(sim) -> void:
	PopEngine.step_world_ai(sim)
	tick_foreign_capital_inflow(sim)
	tick_ai_diplomacy(sim)


static func _foreign_investor_eligible(sim) -> Array:
	# 外国资本须持有投资权条约（互惠或授予对方投资权）或集团跨境投资宪章方可入境设厂
	var eligible: Array = []
	for cid in sim.granted_investment_rights:
		var cs_g: String = str(cid)
		if cs_g != sim.player and sim.countries.has(cs_g) and not bool(sim.countries[cs_g].get("decentralized", false)) and not (cs_g in eligible):
			eligible.append(cs_g)
	for cid in sim.investment_rights:
		var cs: String = str(cid)
		if cs != sim.player and sim.countries.has(cs) and not bool(sim.countries[cs].get("decentralized", false)) and not (cs in eligible):
			eligible.append(cs)
	if "foreign_investment" in sim.power_bloc.get("principles", []):
		for cid in sim.power_bloc.get("members", []):
			var cs: String = str(cid)
			if cs != sim.player and sim.countries.has(cs) and not (cs in eligible):
				eligible.append(cs)
	return eligible


static func tick_foreign_capital_inflow(sim) -> void:
	var eligible: Array = _foreign_investor_eligible(sim)
	# 1. 既有外资的税后股息回流持有国
	for rid in sim.foreign_capital:
		var prof_map: Dictionary = sim.building_profits.get(rid, {})
		var bmap: Dictionary = sim.buildings.get(rid, {})
		for bid in sim.foreign_capital[rid]:
			var owners: Dictionary = sim.foreign_capital[rid][bid]
			var tot_lvl: int = int(bmap.get(bid, 0))
			var gp: float = float(prof_map.get(bid, 0.0))
			if tot_lvl <= 0 or gp <= 0.0:
				continue
			var after_tax: float = gp * (1.0 - sim.region_sector_tax(rid, sim.building_tax_sector(bid)))
			for oc in owners:
				var cm: Dictionary = sim.countries.get(str(oc), {})
				if cm.is_empty():
					continue
				var div: float = after_tax * (float(int(owners[oc])) / float(tot_lvl)) * 0.5
				cm["treasury"] = float(cm.get("treasury", 0.0)) + div
	if eligible.is_empty():
		return
	var owned: Array = sim.buildings.keys()
	if owned.is_empty():
		return
	var ranked: Array = owned.duplicate()
	ranked.sort_custom(func(a, b): return float(sim.region_roi.get(str(a), 0.0)) > float(sim.region_roi.get(str(b), 0.0)))
	var options := ["textile", "tools", "farm", "coal", "iron", "logging", "steel"]
	# 2. 各合格外资国按税后ROI择优设厂（每季度）
	for cid_v in eligible:
		var cid: String = str(cid_v)
		var cm: Dictionary = sim.countries[cid]
		if float(cm.get("treasury", 0.0)) < 25000.0:
			continue
		var target_rid: String = ""
		for rid_v in ranked:
			var rid: String = str(rid_v)
			if float(sim.region_roi.get(rid, 0.0)) > 0.0005:
				target_rid = rid
				break
		if target_rid == "":
			continue
		var res_name: String = str(sim.regions_meta.get(target_rid, {}).get("resource", ""))
		var best_bid: String = ""
		var best_fit: float = -1e9
		for bid in options:
			if sim._construction_capacity_error(target_rid, bid) != "":
				continue
			# 外资只投供不应求的商品，避免加剧过剩压垮市价
			var demand_sig: float = 0.0
			for g_out in Data.BUILDINGS[bid].out:
				if sim.goods.has(g_out):
					demand_sig += float(sim.goods[g_out].change)
			if demand_sig <= 0.0:
				continue
			var fit: float = demand_sig * 0.5 + (18.0 if Data.has_resource_affinity(res_name, bid) else 0.0) - float(sim.buildings[target_rid].get(bid, 0)) * 2.0
			if fit > best_fit:
				best_fit = fit
				best_bid = bid
		if best_bid == "":
			continue
		var cost: float = float(Data.BUILDINGS[best_bid].cost)
		if float(cm.get("treasury", 0.0)) < cost:
			continue
		if sim.queue.size() >= 64:
			continue
		cm["treasury"] = float(cm.get("treasury", 0.0)) - cost
		# 外资设厂同样需工期：经建造队列渐进投产，避免即时供给冲击
		sim.queue.append({
			"region": target_rid,
			"region_name": str(sim.regions_meta.get(target_rid, {}).get("name", target_rid)),
			"building": best_bid,
			"progress": 0,
			"weeks": Data.BUILDINGS[best_bid].weeks,
			"cp_cost": Data.building_cp_cost(best_bid),
			"cp_done": 0.0,
			"private": true,
			"foreign": cid,
		})
		sim.log_entry("外资设厂", "%s资本依投资权条约在%s投资兴建%s，看中的是当地优厚的税后回报。" % [sim.country_name(cid), str(sim.regions_meta.get(target_rid, {}).get("name", target_rid)), str(Data.BUILDINGS[best_bid].name)])


static var _rank_cache_key: String = ""
static var _rank_cache_map: Dictionary = {}


static var _ai_sb_cache: Dictionary = {}
static var _ai_sb_totals: Dictionary = {}
static var _prod_goods_keys: Array[String] = []
static var _prod_goods_adv: PackedInt32Array = PackedInt32Array()
static var _ai_good_prod_rows: Dictionary = {}
static var _rank_gmat_cache_key: String = ""
static var _rank_gmat_cids: Array[String] = []
static var _rank_gmat_buf: PackedFloat64Array = PackedFloat64Array()

const _RANK_INF_CAP := {"great": 100.0, "major": 75.0, "minor": 55.0, "insignificant": 40.0, "unrecognized": 65.0, "subject": 40.0, "decentralized": 20.0}
const _TIER_PRESTIGE := {"hegemony": 85.0, "empire": 60.0, "kingdom": 40.0, "principality": 20.0, "grand_duchy": 20.0, "duchy": 15.0, "city_state": 10.0}
const _ADV_PROD_GOODS := {"steel": true, "engines": true, "tools": true, "arms": true, "ships": true, "glass": true, "paper": true, "fine_art": true, "clothes": true, "furniture": true}
const _PROD_GOOD_MAP := {
	"grain": ["farm", "rice_farm", "maize_farm", "millet_farm", "rye_farm"],
	"coal": ["coal"], "iron": ["iron"], "steel": ["steel"],
	"tools": ["tools"], "clothes": ["textile"], "furniture": ["furniture_workshop"],
	"glass": ["glassworks"], "paper": ["paper_mill"], "engines": ["engines"],
	"arms": ["arms", "artillery_factory"], "ships": ["shipyard"],
	"fabric": ["cotton"], "tea": ["tea_plantation"], "silk": ["silk_plantation"],
	"coffee": ["coffee_plantation"], "sugar": ["sugar_plantation"],
	"tobacco": ["tobacco_plantation"], "liquor": ["distillery"], "wine": ["vineyard"],
	"livestock": ["ranch"], "wood": ["logging"], "fish": ["fishing", "whaling"], "fruit": ["orchard", "banana_plantation"],
	"opium": ["opium_plantation"], "dye": ["dye_plantation"], "fine_art": ["arts_academy"],
	"groceries": ["food_industries"], "explosives": ["explosives_factory"],
}
const _HIST_BLOC_LEADERS := {"GBR": true, "RUS": true, "PRU": true, "AUS": true}


static func _ensure_ai_sb_cache() -> void:
	if not _ai_sb_cache.is_empty():
		return
	var meta: Dictionary = Data.get_world_meta()
	for r in meta.get("regions", []):
		var ow: String = str(r.get("owner", ""))
		if ow == "":
			continue
		var sb: Dictionary = r.get("starting_buildings", {})
		var d: Dictionary = _ai_sb_cache.get(ow, {})
		var tot := 0.0
		for bk in sb:
			var v: float = float(sb[bk])
			d[str(bk)] = float(d.get(str(bk), 0.0)) + v
			tot += v
		_ai_sb_cache[ow] = d
		_ai_sb_totals[ow] = float(_ai_sb_totals.get(ow, 0.0)) + tot
	_prod_goods_keys.clear()
	var adv_list: Array[int] = []
	for gk in _PROD_GOOD_MAP:
		_prod_goods_keys.append(str(gk))
		adv_list.append(1 if _ADV_PROD_GOODS.has(gk) else 0)
	_prod_goods_adv = PackedInt32Array(adv_list)
	var m_cnt: int = _prod_goods_keys.size()
	for ow_k in _ai_sb_cache:
		var sb_m: Dictionary = _ai_sb_cache[ow_k]
		var row := PackedFloat64Array()
		row.resize(m_cnt)
		for gi in range(m_cnt):
			var v := 0.0
			for bk in _PROD_GOOD_MAP[_prod_goods_keys[gi]]:
				if sb_m.has(bk):
					v += float(sb_m[bk])
			row[gi] = v
		_ai_good_prod_rows[str(ow_k)] = row


static func _country_building_map(sim, cid: String, cm: Dictionary) -> Dictionary:
	if cid == sim.player:
		var out: Dictionary = {}
		for rid in sim.buildings:
			var bdict: Dictionary = sim.buildings[rid]
			for bk in bdict:
				out[str(bk)] = float(out.get(str(bk), 0.0)) + float(bdict[bk])
		return out
	_ensure_ai_sb_cache()
	var base_map: Dictionary = _ai_sb_cache.get(cid, {})
	var base_tot: float = maxf(1.0, float(_ai_sb_totals.get(cid, 1.0)))
	var cur_b: float = float(cm.get("blds", base_tot))
	var scale: float = clampf(cur_b / base_tot, 0.75, 18.0)
	var scaled: Dictionary = {}
	for bk in base_map:
		scaled[bk] = float(base_map[bk]) * scale
	# Landmark wonders still held in historic capitals grant monumental prestige to AI holders too
	if str(sim.owners.get("STATE_HOME_COUNTIES", "")) == cid:
		scaled["monument_big_ben"] = maxf(float(scaled.get("monument_big_ben", 0.0)), 1.0)
	if str(sim.owners.get("STATE_BEIJING", "")) == cid:
		scaled["monument_forbidden_city"] = maxf(float(scaled.get("monument_forbidden_city", 0.0)), 1.0)
	if str(sim.owners.get("STATE_MOSCOW", "")) == cid:
		scaled["monument_kremlin"] = maxf(float(scaled.get("monument_kremlin", 0.0)), 1.0)
	return scaled


static func refresh_world_prestige_and_ranks(sim) -> void:
	if sim.countries.is_empty():
		return
	_ensure_ai_sb_cache()
	var kernel := PopEngine.get_native_kernel()
	if kernel != null and kernel.has_method(&"compute_world_prestige_ranks"):
		_refresh_world_prestige_native(sim, kernel)
		return
	_refresh_world_prestige_gd_fallback(sim)


static func _refresh_world_prestige_native(sim, kernel: RefCounted) -> void:
	var cids: Array[String] = []
	var cid_to_idx: Dictionary = {}
	for cid in sim.countries:
		var cid_s := str(cid)
		var cm: Dictionary = sim.countries[cid]
		if bool(cm.get("decentralized", false)):
			continue
		cid_to_idx[cid_s] = cids.size()
		cids.append(cid_s)
	var n: int = cids.size()
	if n == 0:
		return
	var m_goods: int = _prod_goods_keys.size()
	var gmat_key: String = "%d|%d" % [sim.get_instance_id(), n]
	if gmat_key != _rank_gmat_cache_key or _rank_gmat_cids != cids or _rank_gmat_buf.size() != n * m_goods:
		_rank_gmat_cache_key = gmat_key
		_rank_gmat_cids = cids.duplicate()
		_rank_gmat_buf.resize(n * m_goods)
		_rank_gmat_buf.fill(0.0)
		for i in range(n):
			var row: PackedFloat64Array = _ai_good_prod_rows.get(cids[i], PackedFloat64Array())
			if row.size() == m_goods:
				var base_off: int = i * m_goods
				for gi in range(m_goods):
					_rank_gmat_buf[base_off + gi] = row[gi]

	var player_cid: String = str(sim.player)
	var player_idx: int = int(cid_to_idx.get(player_cid, -1))
	var p_sb: Dictionary = {}
	if player_idx >= 0:
		for rid in sim.buildings:
			var bdict: Dictionary = sim.buildings[rid]
			for bk in bdict:
				p_sb[str(bk)] = float(p_sb.get(str(bk), 0.0)) + float(bdict[bk])
		var p_off: int = player_idx * m_goods
		for gi in range(m_goods):
			var pv := 0.0
			for bk in _PROD_GOOD_MAP[_prod_goods_keys[gi]]:
				if p_sb.has(bk):
					pv += float(p_sb[bk])
			_rank_gmat_buf[p_off + gi] = pv

	var bscales := PackedFloat64Array(); bscales.resize(n)
	var gdps := PackedFloat64Array(); gdps.resize(n)
	var own_mils := PackedFloat64Array(); own_mils.resize(n)
	var sub_of_idx := PackedInt32Array(); sub_of_idx.resize(n); sub_of_idx.fill(-1)
	var base_pts := PackedFloat64Array(); base_pts.resize(n)
	var is_rec := PackedInt32Array(); is_rec.resize(n)

	var own_big_ben: String = str(sim.owners.get("STATE_HOME_COUNTIES", ""))
	var own_forb: String = str(sim.owners.get("STATE_BEIJING", ""))
	var own_krem: String = str(sim.owners.get("STATE_MOSCOW", ""))
	var p_tier_tech := 0.0
	var p_arts_mon := 0.0
	var p_bloc := 0.0
	var p_mod := 0.0
	var p_pres_mult := 1.0 + float(sim.gov_wage_spec().get("pres_mod", 0.0))

	for i in range(n):
		var cid: String = cids[i]
		var cm: Dictionary = sim.countries[cid]
		var is_p: bool = (i == player_idx)
		var sb: Dictionary = p_sb if is_p else _ai_sb_cache.get(cid, {})
		var sc: float = 1.0
		if not is_p:
			var base_tot: float = maxf(1.0, float(_ai_sb_totals.get(cid, 1.0)))
			sc = clampf(float(cm.get("blds", base_tot)) / base_tot, 0.75, 18.0)
		bscales[i] = sc
		gdps[i] = maxf(0.05, sim.gdp / 1000000.0) if is_p else maxf(0.05, float(cm.get("gdp", 2.0)))
		var rec_b: bool = sim.is_recognized(cid)
		is_rec[i] = 1 if rec_b else 0
		var suz_s: String = str(cm.get("subject_of", ""))
		if suz_s != "" and cid_to_idx.has(suz_s):
			sub_of_idx[i] = int(cid_to_idx[suz_s])

		var t_list: Array = sim.completed_tech if is_p else Array(cm.get("tech", []))
		var n_tech: int = t_list.size()
		var tech_scale: float = 0.68 + minf(float(n_tech), 9.0) * 0.12
		var mil_ind: float = (float(sb.get("arms", 0.0)) * 3.0 + float(sb.get("artillery_factory", 0.0)) * 4.0 + float(sb.get("ammunition_factory", 0.0)) * 3.0 + float(sb.get("shipyard", 0.0)) * 1.5) * sc
		var army_v: float = float(sim.army) if is_p else float(cm.get("army", 5.0))
		var navy_v: float = float(sim.navy) if is_p else float(cm.get("navy", 2.0))
		var army_w: float = 2.8 * tech_scale
		var navy_w: float = 1.40 * tech_scale
		var reg_mil: bool = rec_b or ("line_infantry" in t_list) or ("military_science" in t_list)
		if not reg_mil:
			army_w *= 0.28
			navy_w *= 0.45
			mil_ind *= 0.35
		own_mils[i] = army_v * army_w + navy_v * navy_w + mil_ind

		var tier_v: float = float(_TIER_PRESTIGE.get(str(cm.get("tier", "principality")), 20.0))
		var tech_pts: float = float(n_tech) * 5.5 + (26.0 if "romanticism" in t_list else 0.0) + (12.0 if "stock_exchange" in t_list else 0.0) + (14.0 if "mechanization" in t_list else 0.0)
		var m_std_id: String = str(sim.monetary_standard) if is_p else Data.starting_monetary_standard(cid, rec_b)
		tech_pts += float(Data.MONETARY_STANDARDS.get(m_std_id, {}).get("prestige", 0.0))
		var arts_pts: float = (float(sb.get("arts_academy", 0.0)) * 9.0 + float(sb.get("university", 0.0)) * 3.5) * sc
		var mon_pts: float = 0.0
		for mbk in ["monument_big_ben", "monument_eiffel", "monument_statue_of_liberty", "monument_forbidden_city", "monument_kremlin", "monument_canal"]:
			var mlv: float = float(sb.get(mbk, 0.0)) * sc
			if not is_p:
				if mbk == "monument_big_ben" and own_big_ben == cid:
					mlv = maxf(mlv, 1.0)
				elif mbk == "monument_forbidden_city" and own_forb == cid:
					mlv = maxf(mlv, 1.0)
				elif mbk == "monument_kremlin" and own_krem == cid:
					mlv = maxf(mlv, 1.0)
			if mlv > 0.0:
				mon_pts += float(Data.BUILDINGS.get(mbk, {}).get("prestige_base", 30.0)) * minf(2.0, mlv)
		var bloc_pts: float = 0.0
		if is_p:
			if not sim.power_bloc.is_empty():
				bloc_pts = 35.0 + float(Array(sim.power_bloc.get("principles", [])).size()) * 4.0
		elif _HIST_BLOC_LEADERS.has(cid) and suz_s == "":
			bloc_pts = 35.0
		var mod_pts: float = sim.prestige_bonus if is_p else 0.0
		base_pts[i] = tier_v + tech_pts + arts_pts + mon_pts + bloc_pts + mod_pts
		if is_p:
			p_tier_tech = tier_v + tech_pts
			p_arts_mon = arts_pts + mon_pts
			p_bloc = bloc_pts
			p_mod = mod_pts

	var res: Dictionary = kernel.call(&"compute_world_prestige_ranks", {
		"n_countries": n,
		"n_goods": m_goods,
		"player_idx": player_idx,
		"player_pres_mult": p_pres_mult,
		"good_prod_mat": _rank_gmat_buf,
		"good_is_adv": _prod_goods_adv,
		"bscales": bscales,
		"gdps": gdps,
		"own_mils": own_mils,
		"sub_of_idx": sub_of_idx,
		"base_non_prod_pts": base_pts,
		"is_rec": is_rec,
	})
	var prestige_out: PackedFloat64Array = res.get("prestige_out", PackedFloat64Array())
	var rank_order: PackedInt32Array = res.get("rank_order", PackedInt32Array())
	if prestige_out.size() != n or rank_order.size() != n:
		_refresh_world_prestige_gd_fallback(sim)
		return
	var prod_pts_out: PackedFloat64Array = res.get("prod_pts_out", PackedFloat64Array())
	var sub_gdp_out: PackedFloat64Array = res.get("sub_gdp_out", PackedFloat64Array())
	var sub_mil_out: PackedFloat64Array = res.get("sub_mil_out", PackedFloat64Array())

	for i in range(n):
		var cid: String = cids[i]
		var tot: float = float(prestige_out[i])
		var p_int: int = int(round(tot))
		sim.countries[cid]["prestige"] = p_int
		if i == player_idx:
			var sub_factor: float = 0.50 if sub_of_idx[i] >= 0 else 1.0
			var rec_factor: float = 1.0 if is_rec[i] != 0 else 0.90
			var player_top_goods: Array = []
			var tg_idx: PackedInt32Array = res.get("player_top_good_idx", PackedInt32Array())
			var tg_rk: PackedInt32Array = res.get("player_top_good_rank", PackedInt32Array())
			var tg_pts: PackedFloat64Array = res.get("player_top_good_pts", PackedFloat64Array())
			for ti in range(tg_idx.size()):
				var g_k: String = _prod_goods_keys[int(tg_idx[ti])]
				var gname: String = str(Data.GOODS.get(g_k, {}).get("name", g_k))
				player_top_goods.append("%s #%d (+%.0f)" % [gname, int(tg_rk[ti]), float(tg_pts[ti])])
			sim.prestige = p_int
			sim.prestige_breakdown = {
				"gdp": (gdps[i] + float(sub_gdp_out[i])) * 5.0 * sub_factor * rec_factor,
				"military": (own_mils[i] + float(sub_mil_out[i])) * sub_factor * rec_factor,
				"producers": float(prod_pts_out[i]) * sub_factor * rec_factor,
				"subjects": (float(sub_gdp_out[i]) * 5.0 + float(sub_mil_out[i])) * sub_factor * rec_factor,
				"tier_tech": p_tier_tech * sub_factor * rec_factor,
				"monuments_arts": p_arts_mon * sub_factor * rec_factor,
				"bloc": p_bloc * sub_factor * rec_factor,
				"modifiers": p_mod * sub_factor * rec_factor,
				"top_goods": player_top_goods,
				"total": tot,
			}

	var rmap: Dictionary = {}
	var rec_indep_idx := 0
	var all_idx := 0
	for k in range(n):
		var oi: int = int(rank_order[k])
		var cid: String = cids[oi]
		var pr: float = float(prestige_out[oi])
		var rec: bool = is_rec[oi] != 0
		var has_suz: bool = sub_of_idx[oi] >= 0
		all_idx += 1
		if has_suz:
			var st_lbl: String = subject_type_name(subject_type_id(sim, cid))
			rmap[cid] = {"tier": "subject", "label": st_lbl, "short": st_lbl, "rank": all_idx, "score": pr, "prestige": pr}
		elif not rec:
			var un_lbl: String = "未获承认大国" if pr >= 140.0 else ("未获承认势力" if pr >= 45.0 else "未获承认政权")
			rmap[cid] = {"tier": "unrecognized", "label": un_lbl, "short": un_lbl, "rank": all_idx, "score": pr, "prestige": pr}
		else:
			rec_indep_idx += 1
			if rec_indep_idx <= 7 and pr >= 200.0:
				rmap[cid] = {"tier": "great", "label": "列强 #%d" % rec_indep_idx, "short": "列强", "rank": rec_indep_idx, "score": pr, "prestige": pr}
			elif rec_indep_idx <= 18 or pr >= 90.0:
				rmap[cid] = {"tier": "major", "label": "次强 #%d" % rec_indep_idx, "short": "次强", "rank": rec_indep_idx, "score": pr, "prestige": pr}
			elif rec_indep_idx <= 45 or pr >= 32.0:
				rmap[cid] = {"tier": "minor", "label": "地区强权 #%d" % rec_indep_idx, "short": "地区强权", "rank": rec_indep_idx, "score": pr, "prestige": pr}
			else:
				rmap[cid] = {"tier": "insignificant", "label": "微末政权 #%d" % rec_indep_idx, "short": "微末政权", "rank": rec_indep_idx, "score": pr, "prestige": pr}
	sim.world_ranks = rmap
	_rank_cache_map = rmap


static func _refresh_world_prestige_gd_fallback(sim) -> void:
	if sim.countries.is_empty():
		return
	_ensure_ai_sb_cache()
	var bmaps: Dictionary = {}
	var bscales: Dictionary = {}
	var gdps: Dictionary = {}
	var own_mils: Dictionary = {}
	var is_recs: Dictionary = {}
	var sub_ofs: Dictionary = {}
	var techs_by_c: Dictionary = {}
	var own_big_ben: String = str(sim.owners.get("STATE_HOME_COUNTIES", ""))
	var own_forb: String = str(sim.owners.get("STATE_BEIJING", ""))
	var own_krem: String = str(sim.owners.get("STATE_MOSCOW", ""))

	for cid in sim.countries:
		var cm: Dictionary = sim.countries[cid]
		if bool(cm.get("decentralized", false)):
			continue
		var is_p: bool = (cid == sim.player)
		var sb: Dictionary
		var sc: float = 1.0
		if is_p:
			sb = {}
			for rid in sim.buildings:
				var bdict: Dictionary = sim.buildings[rid]
				for bk in bdict:
					sb[str(bk)] = float(sb.get(str(bk), 0.0)) + float(bdict[bk])
		else:
			sb = _ai_sb_cache.get(cid, {})
			var base_tot: float = maxf(1.0, float(_ai_sb_totals.get(cid, 1.0)))
			sc = clampf(float(cm.get("blds", base_tot)) / base_tot, 0.75, 18.0)
		bmaps[cid] = sb
		bscales[cid] = sc
		gdps[cid] = maxf(0.05, sim.gdp / 1000000.0) if is_p else maxf(0.05, float(cm.get("gdp", 2.0)))
		is_recs[cid] = sim.is_recognized(cid)
		sub_ofs[cid] = str(cm.get("subject_of", ""))
		var t_list: Array = sim.completed_tech if is_p else Array(cm.get("tech", []))
		techs_by_c[cid] = t_list
		var n_tech: int = t_list.size()
		var tech_scale: float = 0.68 + minf(float(n_tech), 9.0) * 0.12
		var mil_ind: float = (float(sb.get("arms", 0.0)) * 3.0 + float(sb.get("artillery_factory", 0.0)) * 4.0 + float(sb.get("ammunition_factory", 0.0)) * 3.0 + float(sb.get("shipyard", 0.0)) * 1.5) * sc
		var army_v: float = float(sim.army) if is_p else float(cm.get("army", 5.0))
		var navy_v: float = float(sim.navy) if is_p else float(cm.get("navy", 2.0))
		var army_w: float = 2.8 * tech_scale
		var navy_w: float = 1.40 * tech_scale
		var reg_mil: bool = bool(is_recs[cid]) or ("line_infantry" in t_list) or ("military_science" in t_list)
		if not reg_mil:
			army_w *= 0.28
			navy_w *= 0.45
			mil_ind *= 0.35
		own_mils[cid] = army_v * army_w + navy_v * navy_w + mil_ind

	var prod_pts: Dictionary = {}
	var player_top_goods: Array = []
	for gk in _PROD_GOOD_MAP:
		var bkeys: Array = _PROD_GOOD_MAP[gk]
		var c0 := ""
		var v0 := 0.0
		var c1 := ""
		var v1 := 0.0
		var c2 := ""
		var v2 := 0.0
		for cid in bmaps:
			var sb: Dictionary = bmaps[cid]
			if sb.is_empty():
				continue
			var v := 0.0
			for bk in bkeys:
				if sb.has(bk):
					v += float(sb[bk])
			if v > 0.0:
				v *= float(bscales[cid])
				if v > v0:
					c2 = c1; v2 = v1
					c1 = c0; v1 = v0
					c0 = str(cid); v0 = v
				elif v > v1:
					c2 = c1; v2 = v1
					c1 = str(cid); v1 = v
				elif v > v2:
					c2 = str(cid); v2 = v
		if c0 == "":
			continue
		var g_mult: float = 1.35 if _ADV_PROD_GOODS.has(gk) else 0.70
		var winners := [c0, c1, c2]
		var w_vals := [v0, v1, v2]
		var base_pts := [20.0, 12.0, 6.0]
		for rk in range(3):
			var win_cid: String = winners[rk]
			if win_cid == "" or w_vals[rk] <= 0.0:
				break
			var pts: float = base_pts[rk] * g_mult
			prod_pts[win_cid] = float(prod_pts.get(win_cid, 0.0)) + pts
			if win_cid == sim.player:
				var gname: String = str(Data.GOODS.get(gk, {}).get("name", gk))
				player_top_goods.append("%s #%d (+%.0f)" % [gname, rk + 1, pts])

	var sub_gdp_map: Dictionary = {}
	var sub_mil_map: Dictionary = {}
	for scid in sub_ofs:
		var ov: String = str(sub_ofs[scid])
		if ov != "" and gdps.has(ov):
			sub_gdp_map[ov] = float(sub_gdp_map.get(ov, 0.0)) + float(gdps[scid]) * 0.50
			sub_mil_map[ov] = float(sub_mil_map.get(ov, 0.0)) + float(own_mils[scid]) * 0.25

	var final_scores: Array = []
	var pres_by_c: Dictionary = {}
	for cid in bmaps:
		var cm: Dictionary = sim.countries[cid]
		var is_p: bool = (cid == sim.player)
		var t_list: Array = techs_by_c[cid]
		var sb: Dictionary = bmaps[cid]
		var sc: float = float(bscales[cid])
		var gdp_m: float = float(gdps[cid])
		var sub_g: float = float(sub_gdp_map.get(cid, 0.0))
		var gdp_pts: float = (gdp_m + sub_g) * 5.0
		var own_m: float = float(own_mils[cid])
		var sub_m: float = float(sub_mil_map.get(cid, 0.0))
		var mil_pts: float = own_m + sub_m
		var p_pts: float = float(prod_pts.get(cid, 0.0))
		var tier_v: float = float(_TIER_PRESTIGE.get(str(cm.get("tier", "principality")), 20.0))
		var tech_pts: float = float(t_list.size()) * 5.5 + (26.0 if "romanticism" in t_list else 0.0) + (12.0 if "stock_exchange" in t_list else 0.0) + (14.0 if "mechanization" in t_list else 0.0)
		var m_std_id: String = str(sim.monetary_standard) if is_p else Data.starting_monetary_standard(cid, bool(is_recs[cid]))
		var m_std_pts: float = float(Data.MONETARY_STANDARDS.get(m_std_id, {}).get("prestige", 0.0))
		tech_pts += m_std_pts
		var arts_pts: float = (float(sb.get("arts_academy", 0.0)) * 9.0 + float(sb.get("university", 0.0)) * 3.5) * sc
		var mon_pts: float = 0.0
		for mbk in ["monument_big_ben", "monument_eiffel", "monument_statue_of_liberty", "monument_forbidden_city", "monument_kremlin", "monument_canal"]:
			var mlv: float = float(sb.get(mbk, 0.0)) * sc
			if not is_p:
				if mbk == "monument_big_ben" and own_big_ben == cid:
					mlv = maxf(mlv, 1.0)
				elif mbk == "monument_forbidden_city" and own_forb == cid:
					mlv = maxf(mlv, 1.0)
				elif mbk == "monument_kremlin" and own_krem == cid:
					mlv = maxf(mlv, 1.0)
			if mlv > 0.0:
				var p_base: float = float(Data.BUILDINGS.get(mbk, {}).get("prestige_base", 30.0))
				mon_pts += p_base * minf(2.0, mlv)
		var bloc_pts: float = 0.0
		if is_p:
			if not sim.power_bloc.is_empty():
				bloc_pts = 35.0 + float(Array(sim.power_bloc.get("principles", [])).size()) * 4.0
		elif _HIST_BLOC_LEADERS.has(cid) and str(sub_ofs[cid]) == "":
			bloc_pts = 35.0
		var mod_pts: float = sim.prestige_bonus if is_p else 0.0
		var sub_factor: float = 0.50 if str(sub_ofs[cid]) != "" else 1.0
		var rec_factor: float = 1.0 if bool(is_recs[cid]) else 0.90
		var tot: float = maxf(5.0, (gdp_pts + mil_pts + p_pts + tier_v + tech_pts + arts_pts + mon_pts + bloc_pts + mod_pts) * sub_factor * rec_factor)
		if is_p:
			tot = maxf(5.0, tot * (1.0 + float(sim.gov_wage_spec().get("pres_mod", 0.0))))
		pres_by_c[cid] = tot
		final_scores.append({"id": cid, "prestige": tot})
		var p_int: int = int(round(tot))
		cm["prestige"] = p_int
		if is_p:
			sim.prestige = p_int
			sim.prestige_breakdown = {
				"gdp": gdp_pts * sub_factor * rec_factor,
				"military": mil_pts * sub_factor * rec_factor,
				"producers": p_pts * sub_factor * rec_factor,
				"subjects": (sub_g * 5.0 + sub_m) * sub_factor * rec_factor,
				"tier_tech": (tier_v + tech_pts) * sub_factor * rec_factor,
				"monuments_arts": (arts_pts + mon_pts) * sub_factor * rec_factor,
				"bloc": bloc_pts * sub_factor * rec_factor,
				"modifiers": mod_pts * sub_factor * rec_factor,
				"top_goods": player_top_goods,
				"total": tot,
			}

	final_scores.sort_custom(func(a, b): return a.prestige > b.prestige)
	var rmap: Dictionary = {}
	var rec_indep_idx := 0
	var all_idx := 0
	for item in final_scores:
		var cid: String = str(item.id)
		var pr: float = float(item.prestige)
		var rec: bool = bool(is_recs[cid])
		var has_suz: bool = str(sub_ofs[cid]) != ""
		all_idx += 1
		if has_suz:
			var st_lbl: String = subject_type_name(subject_type_id(sim, cid))
			rmap[cid] = {"tier": "subject", "label": st_lbl, "short": st_lbl, "rank": all_idx, "score": pr, "prestige": pr}
		elif not rec:
			var un_lbl: String = "未获承认大国" if pr >= 140.0 else ("未获承认势力" if pr >= 45.0 else "未获承认政权")
			rmap[cid] = {"tier": "unrecognized", "label": un_lbl, "short": un_lbl, "rank": all_idx, "score": pr, "prestige": pr}
		else:
			rec_indep_idx += 1
			if rec_indep_idx <= 7 and pr >= 200.0:
				rmap[cid] = {"tier": "great", "label": "列强 #%d" % rec_indep_idx, "short": "列强", "rank": rec_indep_idx, "score": pr, "prestige": pr}
			elif rec_indep_idx <= 18 or pr >= 90.0:
				rmap[cid] = {"tier": "major", "label": "次强 #%d" % rec_indep_idx, "short": "次强", "rank": rec_indep_idx, "score": pr, "prestige": pr}
			elif rec_indep_idx <= 45 or pr >= 32.0:
				rmap[cid] = {"tier": "minor", "label": "地区强权 #%d" % rec_indep_idx, "short": "地区强权", "rank": rec_indep_idx, "score": pr, "prestige": pr}
			else:
				rmap[cid] = {"tier": "insignificant", "label": "微末政权 #%d" % rec_indep_idx, "short": "微末政权", "rank": rec_indep_idx, "score": pr, "prestige": pr}
	sim.world_ranks = rmap
	_rank_cache_map = rmap


static func country_rank_info(sim, cid: String = "") -> Dictionary:
	var target: String = cid if cid != "" else str(sim.player)
	var meta: Dictionary = sim.countries.get(target, {})
	if meta.is_empty():
		return {"tier": "insignificant", "label": "未知政体", "short": "未知", "rank": 0, "score": 0.0, "prestige": 0.0}
	if bool(meta.get("decentralized", false)):
		return {"tier": "decentralized", "label": "松散部落", "short": "部落", "rank": 0, "score": 0.0, "prestige": 2.0}
	if sim.world_ranks.is_empty():
		refresh_world_prestige_and_ranks(sim)
	return sim.world_ranks.get(target, {"tier": "minor", "label": "地区强权", "short": "地区强权", "rank": 99, "score": 10.0, "prestige": 10.0})


static func refresh_influence(sim) -> void:
	var rinfo: Dictionary = country_rank_info(sim, sim.player)
	var cap: float = float(_RANK_INF_CAP.get(str(rinfo.get("tier", "minor")), 55.0))
	if "nationalism" in sim.completed_tech:
		cap += 5.0
	if "mass_communication" in sim.completed_tech:
		cap += 10.0
	if "telephone" in sim.completed_tech:
		cap += 15.0
	cap += float(sim.rivals.size()) * 15.0
	if not sim.power_bloc.is_empty():
		cap += 15.0
	if "free_trade" in sim.passed_laws or "guaranteed_liberties" in sim.passed_laws:
		cap += 8.0
	var upkeep_raw := 0.0
	for cid in sim.ongoing_diplomacy:
		var m_kind: String = str(sim.ongoing_diplomacy[cid].get("kind", "improve"))
		upkeep_raw += 15.0 if m_kind == "improve" else 10.0
	upkeep_raw += float(sim.alliances.size()) * 15.0
	upkeep_raw += float(sim.defensive_pacts.size()) * 10.0
	upkeep_raw += float(sim.trade_pacts.size()) * 8.0
	upkeep_raw += float(sim.guarantees.size()) * 8.0
	upkeep_raw += float(sim.bankrolls.size()) * 12.0
	upkeep_raw += float(sim.colonies.size()) * 5.0
	var inf_mult := 1.0
	if sim.infamy >= 100.0:
		inf_mult = 1.65
	elif sim.infamy >= 50.0:
		inf_mult = 1.35
	elif sim.infamy >= 25.0:
		inf_mult = 1.15
	sim.influence_capacity = cap
	sim.influence_upkeep = upkeep_raw * inf_mult
	sim.influence_net = sim.influence_capacity - sim.influence_upkeep


static func toggle_diplomatic_mission(sim, target_cid: String, kind: String = "improve") -> bool:
	sim.last_error = ""
	if not sim.countries.has(target_cid) or target_cid == sim.player:
		sim.last_error = "无效的外交目标。"
		return false
	if sim.is_country_extinct(target_cid):
		sim.last_error = "%s政权已消亡，无法派遣外交使节。" % sim.country_name(target_cid)
		return false
	if bool(sim.countries[target_cid].get("decentralized", false)):
		sim.last_error = "无法与松散部落开展使节外交。"
		return false
	if kind not in ["improve", "damage"]:
		sim.last_error = "未知的外交使节行动。"
		return false
	refresh_influence(sim)
	var cur_mission: Dictionary = sim.ongoing_diplomacy.get(target_cid, {})
	if str(cur_mission.get("kind", "")) == kind:
		sim.ongoing_diplomacy.erase(target_cid)
		refresh_influence(sim)
		sim.log_entry("撤回外交使节", "已停止对%s的『%s』。" % [sim.country_name(target_cid), "改善关系" if kind == "improve" else "恶化关系"])
		return true
	var cur_rel: int = int(sim.relations.get(target_cid, 0))
	if kind == "improve":
		if int(sim.expulsions.get(target_cid, 0)) > 0:
			sim.last_error = "%s近期曾驱逐我方外交官，未来 %d 周内无法改善关系。" % [sim.country_name(target_cid), int(sim.expulsions[target_cid])]
			return false
		if cur_rel >= 50:
			sim.last_error = "双边关系已达常驻使节上限 (+50)，请改签条约继续深化信任。"
			return false
	elif cur_rel <= -50:
		sim.last_error = "双边敌意已达外交破局下限 (-50)。"
		return false
	var need_cost: float = 15.0 if kind == "improve" else 10.0
	var existing_credit: float = 0.0
	if not cur_mission.is_empty():
		existing_credit = 15.0 if str(cur_mission.get("kind", "")) == "improve" else 10.0
	if sim.influence_net + existing_credit < need_cost:
		sim.last_error = "可用影响力容量不足（需 %.0f，当前净余量 %.0f；可停用部分条约或宣称宿敌以释放容量）。" % [need_cost, sim.influence_net]
		return false
	sim.ongoing_diplomacy[target_cid] = {
		"kind": kind,
		"rel_float": float(cur_rel),
	}
	refresh_influence(sim)
	sim.log_entry(
		"派遣改善关系使节" if kind == "improve" else "发动外交抵制",
		"已对%s启动持续性『%s』使命（占用 %.0f 影响力容量，每日推进双边关系）。" % [sim.country_name(target_cid), "改善关系" if kind == "improve" else "恶化关系", need_cost]
	)
	return true


static func expel_diplomats(sim, target_cid: String) -> bool:
	sim.last_error = ""
	if not sim.countries.has(target_cid) or target_cid == sim.player or sim.is_country_extinct(target_cid):
		sim.last_error = "无效的外交目标。"
		return false
	if sim.influence < 15.0:
		sim.last_error = "影响力储备不足 15，无法下令驱逐外交官。"
		return false
	sim.influence = maxf(0.0, sim.influence - 15.0)
	sim.ongoing_diplomacy.erase(target_cid)
	sim.expulsions[target_cid] = 260
	var next_r: int = clampi(int(sim.relations.get(target_cid, 0)) - 20, -100, 100)
	sim.relations[target_cid] = next_r
	sim.infamy = minf(200.0, sim.infamy + 1.5)
	refresh_influence(sim)
	sim.log_entry("驱逐外交官", "已下令驱逐%s驻华使节，双边关系降至 %d，5年内禁止双方改善关系。" % [sim.country_name(target_cid), next_r])
	return true


static func toggle_rival(sim, target_cid: String) -> bool:
	sim.last_error = ""
	if not sim.countries.has(target_cid) or target_cid == sim.player:
		sim.last_error = "无效的宿敌目标。"
		return false
	if target_cid in sim.rivals:
		sim.rivals.erase(target_cid)
		refresh_influence(sim)
		sim.log_entry("解除宿敌", "已结束与%s的官方宿敌对立关系。" % sim.country_name(target_cid))
		return true
	if sim.rivals.size() >= 3:
		sim.last_error = "同时最多宣称 3 个宿敌。"
		return false
	var tmeta: Dictionary = sim.countries[target_cid]
	if bool(tmeta.get("decentralized", false)) or str(tmeta.get("subject_of", "")) != "" or sim.is_country_extinct(target_cid):
		sim.last_error = "仅可对独立正统政权宣称宿敌。"
		return false
	sim.rivals.append(target_cid)
	sim.ongoing_diplomacy.erase(target_cid)
	var next_r: int = clampi(int(sim.relations.get(target_cid, 0)) - 25, -100, 100)
	sim.relations[target_cid] = next_r
	refresh_influence(sim)
	sim.log_entry("宣称宿敌", "已将%s列为战略宿敌（+15 影响力容量上限，关系降至 %d）。" % [sim.country_name(target_cid), next_r])
	return true


static func tick_diplomacy_daily(sim, step_frac: float = 1.0 / 7.0) -> void:
	if sim.ongoing_diplomacy.is_empty():
		refresh_influence(sim)
		sim.influence = clampf(sim.influence + clampf(sim.influence_net, -25.0, 35.0) * 0.25 * step_frac, 0.0, 100.0)
		return
	var days: float = step_frac * 7.0
	var done_list: Array[String] = []
	for cid in sim.ongoing_diplomacy.keys():
		if not sim.countries.has(cid):
			done_list.append(str(cid))
			continue
		var m: Dictionary = sim.ongoing_diplomacy[cid]
		var kind: String = str(m.get("kind", "improve"))
		var cur_f: float = float(m.get("rel_float", float(sim.relations.get(cid, 0))))
		# 事件/条约写入整数关系值；只同步外部整数增量，保留使节的小数进度。
		cur_f = clampf(cur_f + float(int(sim.relations.get(cid, 0)) - int(round(cur_f))), -100.0, 100.0)
		if kind == "improve":
			if int(sim.expulsions.get(cid, 0)) > 0:
				done_list.append(str(cid))
				continue
			# 现实节奏：常驻使节互信积累约半年才 +1；既有商约、同集团、军事同盟可缩短到约三个月 +1。
			var bonus_d: float = 0.0
			if cid in sim.trade_pacts:
				bonus_d += 0.004
			if cid in sim.power_bloc.get("members", []):
				bonus_d += 0.003
			if cid in sim.alliances:
				bonus_d += 0.005
			if int(sim.relations.get(cid, 0)) < 50:
				cur_f = minf(50.0, cur_f + (0.0055 + bonus_d) * days)
			m["rel_float"] = cur_f
			sim.relations[cid] = clampi(int(round(cur_f)), -100, 100)
			if cur_f >= 49.99 or int(sim.relations[cid]) >= 50:
				sim.relations[cid] = maxi(int(sim.relations[cid]), 50)
				done_list.append(str(cid))
				sim.log_entry("改善关系完成", "与%s的双边友好使命已达上限 (+50)，使节已转入常驻维护。" % sim.country_name(str(cid)))
		else:
			# 破坏信任比修复更快：外交抵制约四个月 -1。
			if int(sim.relations.get(cid, 0)) > -50:
				cur_f = maxf(-50.0, cur_f - 0.008 * days)
			m["rel_float"] = cur_f
			sim.relations[cid] = clampi(int(round(cur_f)), -100, 100)
			if cur_f <= -49.99 or int(sim.relations[cid]) <= -50:
				sim.relations[cid] = mini(int(sim.relations[cid]), -50)
				done_list.append(str(cid))
				sim.log_entry("关系降至冰点", "与%s的双边外交关系已降至冷淡上限 (-50)。" % sim.country_name(str(cid)))
	for dc in done_list:
		sim.ongoing_diplomacy.erase(dc)
	refresh_influence(sim)
	sim.influence = clampf(sim.influence + clampf(sim.influence_net, -25.0, 35.0) * 0.25 * step_frac, 0.0, 100.0)


static func tick_expulsions(sim) -> void:
	for cid in sim.expulsions.keys():
		var rem: int = int(sim.expulsions[cid]) - 1
		if rem <= 0:
			sim.expulsions.erase(cid)
		else:
			sim.expulsions[cid] = rem


# ══════════════════════════════════════════════════════════════════════
# 任务#11：自主外交 / 殖民竞争 / 属国反抗
# AI 外交状态持久化于 sim.ai_ledgers[cid]["diplo"]（SaveCodec 已整体序列化
# ai_ledgers，无需改动存档层）。所有决策读取真实变量：关系（RELATION_SEEDS
# 基线+账本漂移）、实力（army+navy+prestige）、恶名、停战、陆邻/沿海通达。
# ══════════════════════════════════════════════════════════════════════

const AI_ACTOR_CAP := 42
const AI_LEDGER_CAP := 190
const AI_PLAY_CAP := 10
const AI_WAR_REL_THRESHOLD := -55
const AI_WAR_POWER_RATIO := 1.22
const AI_TRUCE_WEEKS := 156
const AI_PLAY_MAX_WEEKS := 40


static func _diplo_view(sim, cid: String) -> Dictionary:
	var led: Dictionary = sim.ai_ledgers.get(cid, {})
	return led.get("diplo", {})


static func _ensure_diplo(sim, cid: String) -> Dictionary:
	if cid == sim.player or not sim.countries.has(cid):
		return {}
	if not sim.ai_ledgers.has(cid):
		if sim.ai_ledgers.size() >= AI_LEDGER_CAP:
			return {}
		sim.ai_ledger(cid)
	var led: Dictionary = sim.ai_ledgers.get(cid, {})
	if led.is_empty():
		return {}
	if not led.has("diplo"):
		led["diplo"] = {"rel": {}}
	return led["diplo"]


static func ai_power(sim, cid: String) -> float:
	if cid == sim.player:
		return float(sim.army + sim.navy) + float(sim.prestige) * 0.25
	var cm: Dictionary = sim.countries.get(cid, {})
	return float(cm.get("army", 0)) + float(cm.get("navy", 0)) + float(cm.get("prestige", 10)) * 0.25


# 陆邻战争中陆军权重为主、海军按 0.28 折算（避免庞大舰队在纯陆地战役中压倒陆军强国）
static func _ai_theater_power(sim, cid: String, land_war: bool) -> float:
	if not land_war:
		return ai_power(sim, cid)
	if cid == sim.player:
		return float(sim.army) + float(sim.navy) * 0.28 + float(sim.prestige) * 0.20
	var cm: Dictionary = sim.countries.get(cid, {})
	return float(cm.get("army", 0)) + float(cm.get("navy", 0)) * 0.28 + float(cm.get("prestige", 10)) * 0.20


static func ai_relation(sim, a: String, b: String) -> int:
	if a == sim.player:
		return int(sim.relations.get(b, 0))
	if b == sim.player:
		return int(sim.relations.get(a, 0))
	var rel_map: Dictionary = _diplo_view(sim, a).get("rel", {})
	if rel_map.has(b):
		return clampi(int(rel_map[b]), -100, 100)
	var seeds: Dictionary = Data.RELATION_SEEDS
	var fwd: Dictionary = seeds.get(a, {})
	if fwd.has(b):
		return clampi(int(fwd[b]), -100, 100)
	var rev: Dictionary = seeds.get(b, {})
	if rev.has(a):
		return clampi(int(rev[a]), -100, 100)
	return 0


static func ai_set_relation(sim, a: String, b: String, v: int) -> void:
	var nv: int = clampi(v, -100, 100)
	if a == sim.player:
		sim.relations[b] = nv
		return
	if b == sim.player:
		sim.relations[a] = nv
		return
	var d: Dictionary = _ensure_diplo(sim, a)
	if d.is_empty():
		return
	if not d.has("rel"):
		d["rel"] = {}
	d["rel"][b] = nv


static func ai_infamy(sim, cid: String) -> float:
	if cid == sim.player:
		return sim.infamy
	return float(_diplo_view(sim, cid).get("infamy", 0.0))


static func ai_truce_left(sim, a: String, b: String) -> int:
	if a == sim.player or b == sim.player:
		var other: String = b if a == sim.player else a
		return int(sim.truces.get(other, 0))
	var ta: Dictionary = _diplo_view(sim, a).get("truces", {})
	var tb: Dictionary = _diplo_view(sim, b).get("truces", {})
	if ta.has(b) or tb.has(a):
		return maxi(int(ta.get(b, 0)), int(tb.get(a, 0)))
	# 历史停战基线随时间自然 expiry（无需为每对关系建账本）。
	var base_ab: int = int(Data.INITIAL_DIPLOMACY.get(a, {}).get("truces", {}).get(b, 0))
	var base_ba: int = int(Data.INITIAL_DIPLOMACY.get(b, {}).get("truces", {}).get(a, 0))
	return maxi(0, maxi(base_ab, base_ba) - sim.week)


static func ai_set_truce(sim, a: String, b: String, weeks: int) -> void:
	var w: int = clampi(weeks, 0, 520)
	if a == sim.player or b == sim.player:
		var other: String = b if a == sim.player else a
		sim.truces[other] = w
		return
	for pair in [[a, b], [b, a]]:
		var d: Dictionary = _ensure_diplo(sim, str(pair[0]))
		if d.is_empty():
			continue
		if not d.has("truces"):
			d["truces"] = {}
		d["truces"][str(pair[1])] = w


static func ai_rivals(sim, cid: String) -> Array:
	if cid == sim.player:
		return sim.rivals
	var out: Array = []
	for r_v in Array(Data.INITIAL_DIPLOMACY.get(cid, {}).get("rivals", [])):
		out.append(str(r_v))
	for r_v in Array(_diplo_view(sim, cid).get("rivals", [])):
		if not (str(r_v) in out):
			out.append(str(r_v))
	return out


static func ai_is_rival(sim, a: String, b: String) -> bool:
	return b in ai_rivals(sim, a)


const _AI_PACT_ARRAYS := {"trade_pact": "trade_pacts", "defensive_pact": "defensive_pacts", "alliance": "alliances", "guarantee_independence": "guarantees"}


static func ai_has_pact(sim, a: String, b: String, kinds: Array) -> bool:
	if a == sim.player or b == sim.player:
		var other: String = b if a == sim.player else a
		for k_v in kinds:
			var k_s: String = str(k_v)
			if k_s == "guarantee_independence":
				if a == sim.player and other in sim.guarantees:
					return true
				# b 为玩家：检查 AI 之 a 的初始保证名单里是否承诺保证玩家独立
				# （用 b 而非 other——other 在此处等于 a 自身，自检查恒为 false）。
				if b == sim.player and b in Array(Data.INITIAL_DIPLOMACY.get(a, {}).get("guarantees", [])) and not (a in sim.rivals):
					return true
				if b in Array(_diplo_view(sim, a).get("guarantees", [])):
					return true
				continue
			var arr_name: String = str(_AI_PACT_ARRAYS.get(k_s, ""))
			if arr_name != "" and other in sim.get(arr_name):
				return true
		return false
	var dp_a: Dictionary = Data.INITIAL_DIPLOMACY.get(a, {})
	var dp_b: Dictionary = Data.INITIAL_DIPLOMACY.get(b, {})
	for k_v in kinds:
		var k: String = str(k_v)
		if k == "guarantee_independence":
			if b in Array(dp_a.get("guarantees", [])) or b in Array(_diplo_view(sim, a).get("guarantees", [])):
				return true
			continue
		var arr_name2: String = str(_AI_PACT_ARRAYS.get(k, ""))
		if arr_name2 != "" and (b in Array(dp_a.get(arr_name2, [])) or a in Array(dp_b.get(arr_name2, []))):
			return true
		if str(_diplo_view(sim, a).get("pacts", {}).get(b, "")) == k or str(_diplo_view(sim, b).get("pacts", {}).get(a, "")) == k:
			return true
	return false


static func ai_set_pact(sim, a: String, b: String, kind: String) -> void:
	if not _AI_PACT_ARRAYS.has(kind):
		return
	if a == sim.player or b == sim.player:
		var other: String = b if a == sim.player else a
		var arr_name: String = str(_AI_PACT_ARRAYS[kind])
		var arr: Array = sim.get(arr_name)
		if not (other in arr):
			arr.append(other)
		if kind == "alliance":
			sim.defensive_pacts.erase(other)
		sim.embargoes.erase(other)
		return
	if kind == "guarantee_independence":
		var d_g: Dictionary = _ensure_diplo(sim, a)
		if not d_g.is_empty():
			if not d_g.has("guarantees"):
				d_g["guarantees"] = []
			if not (b in d_g["guarantees"]):
				d_g["guarantees"].append(b)
		return
	for pair in [[a, b], [b, a]]:
		var d: Dictionary = _ensure_diplo(sim, str(pair[0]))
		if d.is_empty():
			continue
		if not d.has("pacts"):
			d["pacts"] = {}
		d["pacts"][str(pair[1])] = kind


static func ai_set_colony(sim, cid: String, rid: String, progress: float) -> void:
	var d: Dictionary = _ensure_diplo(sim, cid)
	if d.is_empty():
		return
	if not d.has("colonies"):
		d["colonies"] = {}
	d["colonies"][rid] = clampf(progress, 0.0, 100.0)


static var _border_map_cache_sig: String = ""
static var _border_map_cache: Dictionary = {}
static var _owners_by_cid_sig: String = ""
static var _owners_by_cid_cache: Dictionary = {}
static var _init_guarantees_by_target: Dictionary = {}


static func _owners_by_country(sim) -> Dictionary:
	var sig: String = "%d|%d|%d" % [sim.get_instance_id(), int(sim.world_state_rev), sim.owners.size()]
	if sig == _owners_by_cid_sig:
		return _owners_by_cid_cache
	var out: Dictionary = {}
	for rid in sim.owners:
		var ow: String = str(sim.owners[rid])
		if ow == "":
			continue
		if not out.has(ow):
			out[ow] = []
		(out[ow] as Array).append(str(rid))
	_owners_by_cid_sig = sig
	_owners_by_cid_cache = out
	return out


static func _ensure_init_guarantees_index() -> void:
	if not _init_guarantees_by_target.is_empty():
		return
	for g_cid in Data.INITIAL_DIPLOMACY:
		var g_str: String = str(g_cid)
		for tgt in Array(Data.INITIAL_DIPLOMACY[g_cid].get("guarantees", [])):
			var ts: String = str(tgt)
			var arr: Array = _init_guarantees_by_target.get(ts, [])
			if not (g_str in arr):
				arr.append(g_str)
			_init_guarantees_by_target[ts] = arr


static func _border_map(sim) -> Dictionary:
	var sig: String = "%d|%d|%d" % [sim.get_instance_id(), int(sim.world_state_rev), sim.owners.size()]
	if sig == _border_map_cache_sig:
		return _border_map_cache
	var adj: Dictionary = {}
	for rid in sim.owners:
		var ow: String = str(sim.owners[rid])
		if ow == "":
			continue
		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		for nb in rmeta.get("neighbors", []):
			var no: String = str(sim.owners.get(str(nb), ""))
			if no == "" or no == ow:
				continue
			var m: Dictionary = adj.get(ow, {})
			m[no] = true
			adj[ow] = m
	_border_map_cache_sig = sig
	_border_map_cache = adj
	return adj


# 19 世纪大国战略倾向表（仅影响外交关系漂移、目标优先级、结盟/宿敌与和平并合意愿，
# 不强行脚本吞并——他国结盟、军力反超或玩家干预均可改写历史走向；观察者模式与 AI 共用同一张表）
const _AI_STRATEGIC_AMBITIONS := {
	"USA": {
		"start_week": 208,
		"desire_states": ["STATE_TEXAS__TEX", "STATE_TEXAS__MEX", "STATE_CALIFORNIA", "STATE_NEW_MEXICO__MEX", "STATE_ARIZONA__MEX", "STATE_NEVADA__MEX", "STATE_UTAH__MEX", "STATE_COLORADO__MEX"],
		"union_minors": ["TEX"],
		"rivals": ["MEX"],
		"allies": ["TEX"],
	},
	"FRA": {
		"start_week": 26,
		"desire_states": ["STATE_ALGIERS__MAS", "STATE_ORAN__MAS", "STATE_CONSTANTINE__CON", "STATE_CONSTANTINE__AIT", "STATE_TUNISIA", "STATE_ANNAM", "STATE_MEKONG"],
		"union_minors": [],
		"rivals": ["CON", "MAS", "AIT", "PRU", "AUS"],
		"allies": ["SAR"],
	},
	"RUS": {
		"start_week": 26,
		"desire_states": ["STATE_KUBAN__CIR", "STATE_NORTH_CAUCASUS__CIR", "STATE_DAGESTAN__CHC", "STATE_NORTH_CAUCASUS__CHC", "STATE_KHIVA__KHI", "STATE_FERGANA", "STATE_KIRGHIZIA__KOK", "STATE_AMUR", "STATE_OUTER_MANCHURIA", "STATE_OUTER_MANCHURIA__primorye"],
		"union_minors": [],
		"rivals": ["CIR", "CHC", "TUR", "KHI", "KOK", "BUK", "PER", "CHI"],
		"allies": [],
	},
	"BIC": {
		"start_week": 104,
		"desire_states": ["STATE_SINDH", "STATE_HILL_PUNJAB__PAN", "STATE_PUNJAB__PAN", "STATE_PASHTUNISTAN__PAN", "STATE_PEGU__BUR", "STATE_MANDALAY__BUR"],
		"union_minors": [],
		"rivals": ["PAN", "SIN", "BUR"],
		"allies": [],
	},
	"GBR": {
		"start_week": 156,
		"desire_states": ["STATE_SINDH", "STATE_PEGU__BUR", "STATE_ZULULAND__ZUL"],
		"union_minors": [],
		"rivals": ["BUR", "RUS"],
		"allies": ["POR", "TUR"],
	},
	"TUR": {
		"start_week": 104,
		"desire_states": ["STATE_ADANA__EGY", "STATE_ALEPPO", "STATE_SYRIA", "STATE_PALESTINE"],
		"union_minors": [],
		"rivals": ["EGY", "RUS", "GRE"],
		"allies": ["GBR"],
	},
	"SPA": {
		"start_week": 260,
		"desire_states": ["STATE_AL_RIF__MOR"],
		"union_minors": [],
		"rivals": ["MOR"],
		"allies": ["FRA", "POR"],
	},
	"PRU": {
		"start_week": 572,
		"desire_states": ["STATE_SCHLESWIG_HOLSTEIN__SCH", "STATE_SCHLESWIG_HOLSTEIN__HOL", "STATE_ALSACE_LORRAINE"],
		"union_minors": ["HAN", "SAX", "BRA", "BRE", "HAM", "LUB", "MEC", "MST", "OLD", "ANH", "HES", "HEK", "NAS", "LIP", "SCM", "SCW", "COB", "MEI", "WEI", "WLD", "FRM", "HOH", "SCH", "HOL"],
		"late_union_minors": ["BAV", "WUR", "BAD"],
		"rivals": ["AUS", "FRA", "DEN"],
		"allies": ["BAV", "SAX", "HAN", "WUR", "BAD"],
	},
	"AUS": {
		"start_week": 572,
		"desire_states": [],
		"union_minors": [],
		"rivals": ["PRU", "SAR", "TUR"],
		"allies": ["BAV", "WUR", "BAD"],
	},
	"SAR": {
		"start_week": 520,
		"desire_states": ["STATE_LOMBARDY", "STATE_VENETIA"],
		"union_minors": ["PAR", "MOD", "TUS", "LUC", "SIC", "PAP"],
		"rivals": ["AUS"],
		"allies": ["FRA", "TUS", "PAR", "MOD"],
	},
	"JAP": {
		"start_week": 1248,
		"desire_states": ["STATE_BUSAN", "STATE_PYONGYANG"],
		"union_minors": ["EZO", "RYU"],
		"rivals": [],
		"allies": ["EZO", "RYU"],
	},
}


static func ai_desired_states(sim, cid: String) -> Array:
	var amb: Dictionary = _AI_STRATEGIC_AMBITIONS.get(cid, {})
	if amb.is_empty() or int(sim.week) < int(amb.get("start_week", 0)):
		return []
	return Array(amb.get("desire_states", []))


static func _ai_holds_desired_state(sim, attacker: String, target: String) -> bool:
	for rid in ai_desired_states(sim, attacker):
		if str(sim.owners.get(str(rid), "")) == target:
			return true
	return false


static func _border_goal(sim, attacker: String, target: String) -> String:
	var desired: Array = ai_desired_states(sim, attacker)
	var cap_t: String = str(sim.countries.get(target, {}).get("default_region", ""))
	var best_rid: String = ""
	var best_sc: float = -1e9
	var target_rids: Array = _owners_by_country(sim).get(target, [])
	for rid_v in target_rids:
		var rid_s: String = str(rid_v)
		var rmeta: Dictionary = sim.regions_meta.get(rid_s, {})
		var adj_att_cnt := 0
		var adj_tgt_cnt := 0
		for nb in rmeta.get("neighbors", []):
			var nb_o: String = str(sim.owners.get(str(nb), ""))
			if nb_o == attacker:
				adj_att_cnt += 1
			elif nb_o == target:
				adj_tgt_cnt += 1
		if adj_att_cnt <= 0:
			continue
		var pop_r: float = float(rmeta.get("population", 0.2))
		var is_coastal: bool = bool(rmeta.get("coastal", false))
		var is_des: bool = rid_s in desired
		var claims: Array = rmeta.get("claims", [])
		var is_claim: bool = attacker in claims
		var sc: float = pop_r * 2.5 + float(rmeta.get("arable_land", 10)) * 0.15
		# 优先整并接壤面宽的边疆州，避免楔入敌国腹地制造飞地与锯齿版图
		sc += float(mini(adj_att_cnt, 4)) * 7.5
		if adj_tgt_cnt >= 4 and adj_att_cnt == 1 and not is_des and not is_claim:
			sc -= 14.0
		if is_coastal:
			sc += 6.0
		if is_des:
			sc += 80.0
		if is_claim:
			sc += 55.0
		elif not is_des and not is_coastal and pop_r >= 4.0:
			# 抑制列强在无战略诉求/无宣称时深入吞并超高人口内陆腹地（如清朝内陆省份）
			sc -= 40.0
		if rid_s == cap_t and target_rids.size() > 1:
			sc -= 22.0
		if sc > best_sc:
			best_sc = sc
			best_rid = rid_s
	# 非直接陆邻时，允许具备远洋海军投送能力的国家争夺沿海战略诉求州或未受承认国的沿海门户（禁止夺取孤立内陆飞地）
	if best_rid == "":
		var navy_att: float = float(sim.navy) if attacker == sim.player else float(sim.countries.get(attacker, {}).get("navy", 0))
		if navy_att >= 16.0:
			for drid in desired:
				var drid_s: String = str(drid)
				if str(sim.owners.get(drid_s, "")) == target and bool(sim.regions_meta.get(drid_s, {}).get("coastal", false)):
					return drid_s
			if not sim.is_recognized(target) or ai_relation(sim, attacker, target) <= AI_WAR_REL_THRESHOLD:
				var cap_a: String = str(sim.capital_region()) if attacker == sim.player else str(sim.countries.get(attacker, {}).get("default_region", ""))
				var ac: Array = sim.regions_meta.get(cap_a, {}).get("center", [0.0, 45.0])
				var best_sea_rid := ""
				var best_sea_d2 := 1e18
				for tr_v in target_rids:
					var tr_s: String = str(tr_v)
					var trm: Dictionary = sim.regions_meta.get(tr_s, {})
					if not bool(trm.get("coastal", false)):
						continue
					var tc: Array = trm.get("center", [0.0, 45.0])
					var dx: float = float(tc[0]) - float(ac[0])
					var dy: float = float(tc[1]) - float(ac[1])
					var d2: float = dx * dx + dy * dy
					if d2 < best_sea_d2:
						best_sea_d2 = d2
						best_sea_rid = tr_s
				if best_sea_rid != "":
					return best_sea_rid
	return best_rid


const _REGIONAL_WAR_ACTORS := {
	"SAR": true, "EGY": true, "PER": true, "PAN": true, "BUR": true,
	"SIA": true, "DAI": true, "MOR": true, "CHL": true, "ARG": true,
	"BOL": true, "CLM": true, "VNZ": true, "MEX": true, "JAP": true,
	"CHI": true, "GRE": true, "SER": true, "NET": true, "SWE": true,
	"DEN": true, "POR": true, "BEL": true, "BAV": true, "SIC": true,
	"PAP": true, "BIC": true, "DEI": true,
}


static func _is_isolationist_unrec(sim, cid: String) -> bool:
	if sim.is_recognized(cid):
		return false
	if cid in ["CHI", "JAP", "KOR"]:
		return true
	var laws: Array = sim.passed_laws if cid == sim.player else Array(sim.countries.get(cid, {}).get("laws", []))
	return "isolationism" in laws


static func _ai_actors(sim) -> Array:
	var out: Array = []
	for cid in sim.countries:
		if cid == sim.player:
			continue
		var cm: Dictionary = sim.countries[cid]
		if bool(cm.get("decentralized", false)) or sim.is_country_extinct(cid):
			continue
		var suz_s: String = str(cm.get("subject_of", ""))
		# 大型特许殖民领（如东印度公司 BIC、荷属东印度 DEI）拥有独立常备军并历史上主导边疆征战；其余小附庸不自行宣战
		if suz_s != "" and not (cid in ["BIC", "DEI"]):
			continue
		var tier: String = str(country_rank_info(sim, cid).get("tier", ""))
		var is_major_rec: bool = sim.is_recognized(cid) and (tier in ["great", "major"])
		var is_reg_actor: bool = _REGIONAL_WAR_ACTORS.has(cid) and int(cm.get("army", 0)) >= 8
		if is_major_rec or is_reg_actor:
			out.append(cid)
	out.sort_custom(func(a, b): return float(sim.countries[a].get("prestige", 0)) > float(sim.countries[b].get("prestige", 0)))
	if out.size() > AI_ACTOR_CAP:
		out.resize(AI_ACTOR_CAP)
	return out


static func _play_active_count(sim) -> int:
	var n := 0
	for cid_v in sim.ai_ledgers.keys():
		if not _diplo_view(sim, str(cid_v)).get("play", {}).is_empty():
			n += 1
	return n


static func _play_involves(sim, cid: String) -> bool:
	for cid_v in sim.ai_ledgers.keys():
		var p: Dictionary = _diplo_view(sim, str(cid_v)).get("play", {})
		if not p.is_empty() and (str(cid_v) == cid or str(p.get("target", "")) == cid):
			return true
	return false


static func _pact_partners(sim, cid: String, kinds: Array, guar_by_target: Dictionary = {}) -> Array:
	var out: Array = []
	var dp: Dictionary = Data.INITIAL_DIPLOMACY.get(cid, {})
	for k_v in kinds:
		var ks: String = str(k_v)
		if ks == "guarantee_independence":
			# Only countries guaranteeing `cid` defend `cid` (not vice versa).
			_ensure_init_guarantees_index()
			for g_str_v in _init_guarantees_by_target.get(cid, []):
				var g_str: String = str(g_str_v)
				if g_str != sim.player and g_str != cid and not (g_str in out):
					out.append(g_str)
			if not guar_by_target.is_empty():
				for g2_v in guar_by_target.get(cid, []):
					var g2: String = str(g2_v)
					if g2 != cid and not (g2 in out):
						out.append(g2)
			else:
				for g_v in sim.ai_ledgers.keys():
					var g2: String = str(g_v)
					if g2 != cid and cid in Array(_diplo_view(sim, g2).get("guarantees", [])):
						if not (g2 in out):
							out.append(g2)
			continue
		var arr_name: String = str(_AI_PACT_ARRAYS.get(ks, ""))
		if arr_name == "":
			continue
		for p_v in Array(dp.get(arr_name, [])):
			var ps: String = str(p_v)
			if ps != sim.player and not (ps in out):
				out.append(ps)
	for p_v in _diplo_view(sim, cid).get("pacts", {}):
		var pk: String = str(_diplo_view(sim, cid).get("pacts", {})[p_v])
		if pk in kinds and pk != "guarantee_independence" and str(p_v) != sim.player and not (str(p_v) in out):
			out.append(str(p_v))
	if cid != sim.player and ai_has_pact(sim, sim.player, cid, kinds):
		out.append(sim.player)
	return out


static func _player_accepts_pact(sim, a: String, kind: String) -> bool:
	var p_inf: float = float(sim.infamy)
	var rel: int = int(sim.relations.get(a, 0))
	var tier: int = int(sim.ai_attitude(a).get("tier", 2))
	match kind:
		"trade_pact":
			return p_inf < 75.0 and rel >= -20 and tier >= 2
		"defensive_pact":
			return p_inf < 50.0 and rel >= 10 and tier >= 2
		"alliance":
			return p_inf < 25.0 and rel >= 30 and tier >= 3
	return false


static func _apply_player_pact(sim, a: String, kind: String) -> void:
	var arr_name: String = str(_AI_PACT_ARRAYS[kind])
	var arr: Array = sim.get(arr_name)
	if not (a in arr):
		arr.append(a)
	if kind == "alliance":
		sim.defensive_pacts.erase(a)
	sim.embargoes.erase(a)
	var rel_gain: int = 12 if kind == "alliance" else 8
	var lev_gain: float = 20.0 if kind == "alliance" else (15.0 if kind == "trade_pact" else 12.0)
	sim.relations[a] = mini(100, int(sim.relations.get(a, 0)) + rel_gain)
	sim.country_leverage[a] = minf(100.0, float(sim.country_leverage.get(a, 0.0)) + lev_gain)
	var kind_name: String = {"trade_pact": "互惠商约", "defensive_pact": "防御协定", "alliance": "全面军事同盟"}[kind]
	sim.log_entry("AI主动缔约", "%s主动向我方提议并签署《%s》，双边关系与外交杠杆随之上升。" % [sim.country_name(a), kind_name])


static func tick_ai_diplomacy(sim) -> void:
	if sim.countries.is_empty():
		return
	var adj: Dictionary = _border_map(sim)
	var actors: Array = _ai_actors(sim)
	_tick_ai_diplomacy_actors(sim, actors, adj, true, true)


static func tick_ai_diplomacy_slice(sim, slice_idx: int, slice_count: int = 13) -> void:
	if sim.countries.is_empty():
		return
	var adj: Dictionary = _border_map(sim)
	var actors: Array = _ai_actors(sim)
	var sub_actors: Array = []
	var sc := maxi(1, slice_count)
	var si := posmod(slice_idx, sc)
	for idx in range(actors.size()):
		if idx % sc == si:
			sub_actors.append(actors[idx])
	_tick_ai_diplomacy_actors(sim, sub_actors, adj, si == 0, false)


static func _tick_ai_diplomacy_actors(sim, actors: Array, adj: Dictionary, run_global: bool, run_colonial: bool) -> void:
	var active_play_cids: Dictionary = {}
	var active_play_cnt: int = 0
	var live_guar_by_target: Dictionary = {}
	for l_cid_v in sim.ai_ledgers.keys():
		var l_cid: String = str(l_cid_v)
		var dv: Dictionary = _diplo_view(sim, l_cid)
		var lp: Dictionary = dv.get("play", {})
		if not lp.is_empty():
			active_play_cnt += 1
			active_play_cids[l_cid] = true
			var ltgt: String = str(lp.get("target", ""))
			if ltgt != "":
				active_play_cids[ltgt] = true
		for gt_v in Array(dv.get("guarantees", [])):
			var gt_s: String = str(gt_v)
			if not live_guar_by_target.has(gt_s):
				live_guar_by_target[gt_s] = []
			(live_guar_by_target[gt_s] as Array).append(l_cid)
	var rank_tier_cache: Dictionary = {}
	var guar_cnt_cache: Dictionary = {}
	var new_plays := 0
	var player_inf: float = float(sim.infamy)
	var player_pariah: bool = int(sim.infamy_tier().get("tier", 0)) >= 3
	# ── 恶名外交反制：若本国恶名达标，已有盟友会逐步撤回盟约 ──
	if run_global and player_inf >= 50.0:
		for al_cid in sim.alliances.duplicate():
			var al_s: String = str(al_cid)
			if suzerain_id(sim, al_s) == sim.player:
				continue
			sim.alliances.erase(al_s)
			sim.relations[al_s] = maxi(-100, int(sim.relations.get(al_s, 0)) - 12)
			sim.log_entry("同盟瓦解", "由于我国恶名昭彰（%.0f），%s宣布废除军事同盟以保全国际声誉。" % [player_inf, sim.country_name(al_s)])
	if run_global and player_inf >= 75.0:
		for dp_cid in sim.defensive_pacts.duplicate():
			var dp_s: String = str(dp_cid)
			if suzerain_id(sim, dp_s) == sim.player:
				continue
			sim.defensive_pacts.erase(dp_s)
			sim.relations[dp_s] = maxi(-100, int(sim.relations.get(dp_s, 0)) - 10)
			sim.log_entry("防御条约废止", "我国已成为国际公敌，%s被迫宣布终止共同防御协定。" % sim.country_name(dp_s))
	for a_v in actors:
		var a: String = str(a_v)
		var d: Dictionary = _ensure_diplo(sim, a)
		if d.is_empty():
			continue
		d["infamy"] = maxf(0.0, float(d.get("infamy", 0.0)) * 0.94 - 0.5)
		# AI 双方盟约与宿敌维护：清理失效宿敌、恶名>=50 或关系破裂的旧盟约，并动态维系禁运/资助
		var pacts_map: Dictionary = d.get("pacts", {})
		for pt_cid in pacts_map.keys():
			var pt_s: String = str(pt_cid)
			var pt_kind: String = str(pacts_map[pt_cid])
			var pt_rel: int = ai_relation(sim, a, pt_s)
			if not sim.countries.has(pt_s) or sim.is_country_extinct(pt_s):
				pacts_map.erase(pt_cid)
			elif pt_kind == "alliance" and ai_infamy(sim, pt_s) >= 50.0:
				pacts_map.erase(pt_cid)
				ai_set_relation(sim, a, pt_s, maxi(-100, pt_rel - 12))
			elif pt_kind in ["trade_pact", "defensive_pact", "alliance"] and (pt_rel <= -25 or ai_is_rival(sim, a, pt_s)):
				pacts_map.erase(pt_cid)
				if pt_s != sim.player:
					var dp_o: Dictionary = _ensure_diplo(sim, pt_s)
					if dp_o.has("pacts"):
						dp_o["pacts"].erase(a)
		var cur_rivals_a: Array = Array(d.get("rivals", []))
		if not cur_rivals_a.is_empty():
			var pa_rchk: float = ai_power(sim, a)
			var keep_rivals: Array = []
			for rv_c in cur_rivals_a:
				var rvs: String = str(rv_c)
				if not sim.countries.has(rvs) or sim.is_country_extinct(rvs):
					continue
				if str(sim.countries[rvs].get("subject_of", "")) != "":
					continue
				if ai_relation(sim, a, rvs) >= 5 or ai_power(sim, rvs) < pa_rchk * 0.22:
					continue
				keep_rivals.append(rvs)
			d["rivals"] = keep_rivals
		# 恶名关系自然疏远：恶名>=25 的国家会令地区/大国关系周期性下滑
		var a_inf_cur: float = ai_infamy(sim, a)
		if player_inf >= 25.0 and suzerain_id(sim, a) != sim.player and not (a in sim.alliances):
			var p_drop: int = 3 if player_inf >= 75.0 else (2 if player_inf >= 50.0 else 1)
			sim.relations[a] = maxi(-100, int(sim.relations.get(a, 0)) - p_drop)
		if not d.get("play", {}).is_empty() or active_play_cids.has(a):
			continue
		var pa: float = ai_power(sim, a)
		var a_tier: String = str(rank_tier_cache.get(a, ""))
		if a_tier == "":
			a_tier = str(country_rank_info(sim, a).get("tier", ""))
			rank_tier_cache[a] = a_tier
		var a_is_great: bool = (a_tier == "great")
		var cands: Dictionary = {sim.player: true}
		for nb_v in adj.get(a, {}):
			cands[str(nb_v)] = true
		for p_v in d.get("pacts", {}):
			cands[str(p_v)] = true
		for r_v in ai_rivals(sim, a):
			cands[str(r_v)] = true
		# 战略诉求州当前持有者与战略宿敌亦纳入评估，使拥有远洋海军的列强可发起真实跨海征服（如法占阿尔及利亚/越南、英占缅甸）
		for des_rid in ai_desired_states(sim, a):
			var des_ow: String = str(sim.owners.get(str(des_rid), ""))
			if des_ow != "" and des_ow != a:
				cands[des_ow] = true
		var amb_a: Dictionary = _AI_STRATEGIC_AMBITIONS.get(a, {})
		if not amb_a.is_empty() and int(sim.week) >= int(amb_a.get("start_week", 0)):
			for sr_v in Array(amb_a.get("rivals", [])):
				var sr_s: String = str(sr_v)
				if sr_s != "" and sr_s != a:
					cands[sr_s] = true
		var best_war: String = ""
		var best_goal: String = ""
		var best_wargoal: String = "conquer"
		var best_score: float = -1e9
		var best_pact_b: String = ""
		var best_pact_kind: String = ""
		var best_pact_score: float = -1e9
		var best_improve_b: String = ""
		var best_improve_sc: float = -1e9
		var best_bankroll_b: String = ""
		var best_bankroll_sc: float = -1e9
		var a_embargoes: Array = Array(d.get("embargoes", []))
		var a_inv_rights: Array = Array(d.get("investment_rights", []))
		var a_tech_tier: int = int(sim.countries.get(a, {}).get("tech_tier", 3))
		var a_gdp_m: float = float(sim.countries.get(a, {}).get("gdp", 1.0))
		var a_treasury: float = float(sim.countries.get(a, {}).get("treasury", 0.0))
		for b_v in cands:
			var b: String = str(b_v)
			if b == a or not sim.countries.has(b) or sim.is_country_extinct(b):
				continue
			var bm: Dictionary = sim.countries[b]
			if bool(bm.get("decentralized", false)):
				continue
			var suz_a: String = str(sim.countries[a].get("subject_of", ""))
			var suz_b: String = str(bm.get("subject_of", ""))
			if suz_b == a or suz_a == b:
				continue
			var rel_ab: int = ai_relation(sim, a, b)
			var rel_ba: int = ai_relation(sim, b, a)
			var b_inf_cur: float = ai_infamy(sim, b)
			var is_land_nb: bool = adj.get(a, {}).has(b)
			var pa_eff: float = _ai_theater_power(sim, a, is_land_nb)
			var pb: float = _ai_theater_power(sim, b, is_land_nb)
			var truce: int = ai_truce_left(sim, a, b)
			var obs_sym: bool = bool(sim.observer_mode)
			var pariah_target: bool = (b == sim.player and (player_pariah or (player_inf >= 50.0 and rel_ab <= -25)) and a_is_great)
			var ai_pariah: bool = (b != sim.player and a_is_great and b_inf_cur >= 50.0)
			var strategic_desire: bool = ((b != sim.player or obs_sym) and _ai_holds_desired_state(sim, a, b))
			var huge_unrec: bool = (b != sim.player and not sim.is_recognized(b) and float(bm.get("population", 0.0)) >= 60.0 and not strategic_desire)
			var war_rel_gate: int = -20 if (pariah_target or ai_pariah) else (-30 if strategic_desire else (-85 if huge_unrec else AI_WAR_REL_THRESHOLD))
			var war_pow_gate: float = 1.05 if (pariah_target or ai_pariah) else (1.08 if strategic_desire else AI_WAR_POWER_RATIO)
			var war_inf_cap: float = 25.0 if huge_unrec else (68.0 if (pariah_target or ai_pariah) else (55.0 if strategic_desire else 42.0))
			# ── 宣战评估：关系恶化 / 战略诉求 / 遏制高恶名霸权 + 战区实力优势（含盟友、宗主与恶名约束）+ 无停战 ──
			var a_iso: bool = _is_isolationist_unrec(sim, a)
			if not a_iso and truce <= 0 and rel_ab <= war_rel_gate and pa_eff >= pb * war_pow_gate and a_inf_cur < war_inf_cap:
				var def_coalition: float = pb
				var def_allies_cnt: int = 0
				if suz_b != "" and suz_b != a and sim.countries.has(suz_b) and not sim.is_country_extinct(suz_b):
					def_coalition += _ai_theater_power(sim, suz_b, is_land_nb) * 0.75
					var suz_b2: String = str(sim.countries[suz_b].get("subject_of", ""))
					if suz_b2 != "" and suz_b2 != a and suz_b2 != suz_b and sim.countries.has(suz_b2) and not sim.is_country_extinct(suz_b2):
						def_coalition += _ai_theater_power(sim, suz_b2, is_land_nb) * 0.55
				for ally_v in _pact_partners(sim, b, ["defensive_pact", "alliance", "guarantee_independence"], live_guar_by_target):
					var ally: String = str(ally_v)
					if ally == a or def_allies_cnt >= 2:
						continue
					var ally_p: float = _ai_theater_power(sim, ally, is_land_nb)
					if ai_relation(sim, ally, a) < 25 and ally_p > 5.0 and not ai_has_pact(sim, ally, a, ["alliance"]):
						def_coalition += ally_p * 0.50
						def_allies_cnt += 1
				var att_coalition: float = pa_eff
				for a_ally_v in _pact_partners(sim, a, ["alliance"]):
					var a_ally: String = str(a_ally_v)
					if a_ally == b:
						continue
					if ai_relation(sim, a_ally, b) < 20:
						att_coalition += _ai_theater_power(sim, a_ally, is_land_nb) * 0.45
				var player_conflict_busy: bool = not sim.conflict.state.is_empty() and (b == sim.player or a == str(sim.conflict.state.get("target", "")))
				var a_navy: float = float(sim.countries.get(a, {}).get("navy", 0))
				var is_open_mkt_tgt: bool = a_is_great and a_navy >= 18.0 and not sim.is_recognized(b) and ("isolationism" in Array(bm.get("laws", [])))
				var can_naval_war: bool = (a_navy >= 16.0) and (strategic_desire or is_open_mkt_tgt or (not sim.is_recognized(b) and pa_eff >= pb * 1.45))
				if att_coalition >= def_coalition * war_pow_gate and not player_conflict_busy and (is_land_nb or b == sim.player or can_naval_war):
					if not active_play_cids.has(b) and active_play_cnt + new_plays < AI_PLAY_CAP:
						var goal: String = _border_goal(sim, a, b)
						var wg_pick: String = _choose_ai_wargoal(sim, a, b, goal, is_land_nb, strategic_desire, pa_eff, pb, pariah_target or ai_pariah)
						if goal != "" or wg_pick in ["open_market", "humiliate", "vassalize"]:
							if goal == "":
								goal = _primary_region_for_war(sim, b)
							var g_pop: float = float(sim.regions_meta.get(goal, {}).get("population", 0.5))
							var est_inf: float = 5.0 if wg_pick in ["open_market", "humiliate"] else (7.0 if wg_pick == "vassalize" else ((6.0 + clampf(g_pop * 0.4, 0.0, 8.0)) if strategic_desire else (8.0 + clampf(g_pop * 1.4, 0.0, 24.0))))
							if (pariah_target or ai_pariah) or (a_inf_cur + est_inf <= (72.0 if strategic_desire else 58.0)):
								var inf_drag: float = 0.0 if (pariah_target or ai_pariah) else a_inf_cur * 0.65
								var score: float = float(-rel_ab) * 2.0 + minf(att_coalition / maxf(def_coalition, 1.0), 5.0) * 10.0 + (45.0 if pariah_target else 0.0) + (35.0 if ai_pariah else 0.0) + (30.0 if strategic_desire else 0.0) - inf_drag
								if score > best_score:
									best_score = score
									best_war = b
									best_goal = goal
									best_wargoal = wg_pick
			# ── 同盟升级 / 自主缔约：按双边关系与恶名审视择最优伙伴，每季至多一约 ──
			var pair_max_inf: float = maxf(a_inf_cur, b_inf_cur)
			if truce <= 0 and not ai_is_rival(sim, a, b) and pair_max_inf < 75.0:
				var kind: String = ""
				var kscore: float = float(rel_ab + rel_ba) - pair_max_inf * 0.85
				if ai_has_pact(sim, a, b, ["defensive_pact"]) and not ai_has_pact(sim, a, b, ["alliance"]) and rel_ab >= 60 and rel_ba >= 40 and pair_max_inf < 25.0:
					kind = "alliance"
					kscore += 40.0
				elif not ai_has_pact(sim, a, b, ["trade_pact", "defensive_pact", "alliance"]):
					if rel_ab >= 35 and rel_ba >= 15 and pair_max_inf < 50.0:
						kind = "defensive_pact"
					elif rel_ab >= 15 and rel_ba >= 0:
						kind = "trade_pact"
				if kind != "" and kscore > best_pact_score:
					best_pact_score = kscore
					best_pact_b = b
					best_pact_kind = kind
				# ── 独立保障：列强仅在遏制高恶名霸权或庇护高度友好的受承认邻邦时出具独立保障（单国至多 2 国，避免开局滥发锁死所有地区战争）──
				var near_infamous: bool = false
				for nb_inf_v in adj.get(b, {}):
					if ai_infamy(sim, str(nb_inf_v)) >= 45.0:
						near_infamous = true
						break
				var guar_rel_ok: bool = (rel_ab >= 5) if near_infamous else (sim.is_recognized(b) and rel_ab >= 35 and rel_ba >= 15)
				if kind == "" and a_is_great and b != sim.player and suz_b == "" and b_inf_cur < 25.0 and guar_rel_ok and pb < pa * 0.55 and not ai_has_pact(sim, a, b, ["guarantee_independence"]) and not (b == "MEX" and a in ["GBR", "FRA", "RUS", "PRU", "AUS"]):
					var g_cnt: int = int(guar_cnt_cache.get(a, -1))
					if g_cnt < 0:
						g_cnt = _pact_partners(sim, a, ["guarantee_independence"], live_guar_by_target).size()
						guar_cnt_cache[a] = g_cnt
					if g_cnt < 2:
						ai_set_pact(sim, a, b, "guarantee_independence")
						if not live_guar_by_target.has(b):
							live_guar_by_target[b] = []
						if not (a in (live_guar_by_target[b] as Array)):
							(live_guar_by_target[b] as Array).append(a)
						guar_cnt_cache[a] = g_cnt + 1
						sim.log_entry("AI独立保障", "%s宣布保障%s的主权独立，以遏制地区扩张。" % [sim.country_name(a), sim.country_name(b)])
			# ── 宿敌宣称 ──
			if rel_ab <= -40 and suz_b == "" and not ai_is_rival(sim, a, b) and ai_rivals(sim, a).size() < 3 and pb >= pa * 0.6 and pb <= pa * 1.6:
				var rd: Dictionary = _ensure_diplo(sim, a)
				if not rd.has("rivals"):
					rd["rivals"] = []
				if not (b in rd["rivals"]):
					rd["rivals"].append(b)
				if b == sim.player:
					sim.relations[a] = maxi(-100, int(sim.relations.get(a, 0)) - 10)
					sim.log_entry("AI宣称宿敌", "%s将我国列为战略宿敌，双边关系进一步恶化。" % sim.country_name(a))
				else:
					ai_set_relation(sim, a, b, maxi(-100, rel_ab - 10))
					ai_set_relation(sim, b, a, maxi(-100, rel_ba - 10))
					sim.log_entry("AI宣称宿敌", "%s将%s列为战略宿敌。" % [sim.country_name(a), sim.country_name(b)])
			# ── 贸易禁运与解禁：列强/主要强权对宿敌或高恶名公敌实施禁运，关系回暖则自动解禁 ──
			if a_is_great or a_tier == "major":
				if (ai_is_rival(sim, a, b) and rel_ab <= -50) or b_inf_cur >= 55.0:
					if not (b in a_embargoes) and a_embargoes.size() < 3 and not ai_has_pact(sim, a, b, ["trade_pact", "alliance"]):
						a_embargoes.append(b)
						if b == sim.player:
							sim.relations[a] = maxi(-100, int(sim.relations.get(a, 0)) - 6)
							sim.log_entry("AI贸易禁运", "%s宣布对我国实施贸易禁运，双边关税与航运受阻。" % sim.country_name(a))
						else:
							ai_set_relation(sim, a, b, maxi(-100, rel_ab - 5))
				elif (b in a_embargoes) and (rel_ab >= -10 or truce > 0) and b_inf_cur < 40.0:
					a_embargoes.erase(b)
			# ── 跨境投资权：先进工业列强与友好国缔结直接投资协定（计入真实资本流动）──
			if a_is_great and a_tech_tier <= 1 and a_gdp_m >= 20.0 and b != sim.player and rel_ab >= 25 and not ai_is_rival(sim, a, b) and not (b in a_inv_rights) and a_inv_rights.size() < 4:
				if not ("isolationism" in Array(bm.get("laws", []))):
					a_inv_rights.append(b)
					ai_set_relation(sim, a, b, mini(100, rel_ab + 3))
			# ── 主动改善友好关系与资助弱势缓冲国 ──
			if not ai_is_rival(sim, a, b) and b_inf_cur < 45.0 and not strategic_desire and rel_ab >= 5 and rel_ab < 75 and not (b in a_embargoes):
				var imp_sc: float = float(rel_ab) + (20.0 if ai_has_pact(sim, a, b, ["trade_pact", "defensive_pact", "alliance"]) else 0.0) + (15.0 if is_land_nb else 0.0)
				if imp_sc > best_improve_sc:
					best_improve_sc = imp_sc
					best_improve_b = b
			if a_is_great and a_treasury > 120000.0 and b != sim.player and suz_b == "" and not ai_is_rival(sim, a, b) and rel_ab >= 15 and pb < pa * 0.55 and b_inf_cur < 25.0:
				var bk_sc: float = float(rel_ab) + (25.0 if is_land_nb else 0.0) - pb * 0.2
				if bk_sc > best_bankroll_sc:
					best_bankroll_sc = bk_sc
					best_bankroll_b = b
		d["embargoes"] = a_embargoes
		d["investment_rights"] = a_inv_rights
		# 宿敌主动交恶（仅针对已确立宿敌）与友好国主动改善关系（非脚本化有机外交网络）
		for rv_d in Array(d.get("rivals", [])):
			var rvs_d: String = str(rv_d)
			if rvs_d != sim.player and sim.countries.has(rvs_d):
				var cur_rr: int = ai_relation(sim, a, rvs_d)
				if cur_rr > -85:
					ai_set_relation(sim, a, rvs_d, maxi(-85, cur_rr - 3))
		if best_improve_b != "":
			if best_improve_b == sim.player:
				if int(sim.relations.get(a, 0)) < 65:
					sim.relations[a] = mini(65, int(sim.relations.get(a, 0)) + 3)
			else:
				ai_set_relation(sim, a, best_improve_b, mini(80, ai_relation(sim, a, best_improve_b) + 4))
				ai_set_relation(sim, best_improve_b, a, mini(80, ai_relation(sim, best_improve_b, a) + 3))
		if best_bankroll_b != "" and sim.countries.has(best_bankroll_b):
			var sub_amt: float = clampf(a_treasury * 0.03, 3000.0, 22000.0)
			sim.countries[a]["treasury"] = maxf(0.0, a_treasury - sub_amt)
			sim.countries[best_bankroll_b]["treasury"] = float(sim.countries[best_bankroll_b].get("treasury", 0.0)) + sub_amt
			d["bankroll_target"] = best_bankroll_b
			ai_set_relation(sim, a, best_bankroll_b, mini(90, ai_relation(sim, a, best_bankroll_b) + 5))
			ai_set_relation(sim, best_bankroll_b, a, mini(90, ai_relation(sim, best_bankroll_b, a) + 6))
		if best_pact_b != "":
			if best_pact_b == sim.player:
				if _player_accepts_pact(sim, a, best_pact_kind):
					_apply_player_pact(sim, a, best_pact_kind)
			else:
				ai_set_pact(sim, a, best_pact_b, best_pact_kind)
				ai_set_relation(sim, a, best_pact_b, mini(100, ai_relation(sim, a, best_pact_b) + 6))
				ai_set_relation(sim, best_pact_b, a, mini(100, ai_relation(sim, best_pact_b, a) + 6))
				sim.log_entry("AI自主缔约", "%s与%s基于共同利益签署《%s》。" % [sim.country_name(a), sim.country_name(best_pact_b), {"trade_pact": "互惠商约", "defensive_pact": "防御协定", "alliance": "全面军事同盟"}[best_pact_kind]])
		if best_war != "":
			_start_ai_play(sim, a, best_war, best_goal, best_wargoal)
			active_play_cids[a] = true
			active_play_cids[best_war] = true
			new_plays += 1
	if run_colonial:
		_ai_colonial_selection(sim, actors, adj)
	if run_global:
		tick_ai_strategic_inclinations(sim)
		_tick_ai_subject_integration(sim)


static func _choose_ai_wargoal(sim, a: String, b: String, goal: String, is_land_nb: bool, strategic_desire: bool, pa_eff: float, pb: float, is_pariah: bool) -> String:
	var bm: Dictionary = sim.countries.get(b, {})
	if b == sim.player:
		return "conquer" if goal != "" else "humiliate"
	if strategic_desire and goal != "":
		return "conquer"
	var a_navy: float = float(sim.countries.get(a, {}).get("navy", 0))
	var b_laws: Array = Array(bm.get("laws", []))
	# 1) 强制开港通商：远洋列强针对闭关未承认国（鸦片战争/黑船来航式开埠）
	if not is_land_nb and a_navy >= 18.0 and not sim.is_recognized(b) and ("isolationism" in b_laws):
		return "open_market"
	# 2) 外交羞辱/遏制霸权：大国遏制同等强权或高恶名公敌（非领土诉求时优先赔款+解邦+削威望）
	if is_pariah and not strategic_desire and (not is_land_nb or pb >= pa_eff * 0.55):
		return "humiliate"
	var b_states: int = _ai_owned_state_count(sim, b)
	var b_tier: String = str(country_rank_info(sim, b).get("tier", ""))
	# 3) 确立保护国：强权对小型独立弱国（<=4州、非列强且非直接领土诉求）优先收编为保护国，降低恶名扩张成本
	if str(bm.get("subject_of", "")) == "" and b_tier != "great" and b_states > 0 and b_states <= 4 and pa_eff >= pb * 2.4 and not is_land_nb:
		return "vassalize"
	if goal != "":
		return "conquer"
	if b_tier == "great" or pb >= pa_eff * 0.60:
		return "humiliate"
	return "vassalize" if (str(bm.get("subject_of", "")) == "" and b_states <= 4) else "humiliate"


static func _try_ai_sway_play(sim, a: String, b: String, play: Dictionary) -> void:
	var att_allies: Array = Array(play.get("att_allies", []))
	var def_allies: Array = Array(play.get("def_allies", []))
	if att_allies.size() >= 2 and def_allies.size() >= 2:
		return
	var actors: Array = _ai_actors(sim)
	var best_att_c := ""
	var best_att_sc := 15.0
	var best_def_c := ""
	var best_def_sc := 15.0
	for c_v in actors:
		var c: String = str(c_v)
		if c == a or c == b or c == sim.player or c in att_allies or c in def_allies:
			continue
		if _play_involves(sim, c) or ai_power(sim, c) < 12.0:
			continue
		if str(sim.countries.get(c, {}).get("subject_of", "")) != "":
			continue
		var rel_ca: int = ai_relation(sim, c, a)
		var rel_cb: int = ai_relation(sim, c, b)
		if att_allies.size() < 2 and ai_truce_left(sim, c, b) <= 0 and rel_ca >= 20 and rel_cb <= -20 and not ai_has_pact(sim, c, b, ["alliance", "defensive_pact"]):
			var asc: float = float(rel_ca - rel_cb) * 0.6 + (25.0 if ai_is_rival(sim, c, b) else 0.0)
			if asc > best_att_sc:
				best_att_sc = asc
				best_att_c = c
		elif def_allies.size() < 2 and ai_truce_left(sim, c, a) <= 0 and rel_cb >= 15 and rel_ca <= -20 and not ai_has_pact(sim, c, a, ["alliance", "defensive_pact"]):
			var dsc: float = float(rel_cb - rel_ca) * 0.6 + (30.0 if ai_is_rival(sim, c, a) else 0.0) + (20.0 if ai_infamy(sim, a) >= 35.0 else 0.0)
			if dsc > best_def_sc:
				best_def_sc = dsc
				best_def_c = c
	if best_att_c != "":
		att_allies.append(best_att_c)
		play["att_allies"] = att_allies
		sim.log_entry("AI战前拉拢", "%s在外交危机谈判中成功游说%s站在己方阵营对抗%s。" % [sim.country_name(a), sim.country_name(best_att_c), sim.country_name(b)])
	if best_def_c != "":
		def_allies.append(best_def_c)
		play["def_allies"] = def_allies
		sim.log_entry("AI战前协防", "%s响应%s的外交求援，宣布介入这场对抗%s的危机。" % [sim.country_name(best_def_c), sim.country_name(b), sim.country_name(a)])


static func _tick_ai_subject_integration(sim) -> void:
	if int(sim.week) < 260:
		return
	var integrated_n := 0
	for sub_v in sim.countries.keys():
		if integrated_n >= 2:
			break
		var sub: String = str(sub_v)
		if sub == sim.player or sim.is_country_extinct(sub):
			continue
		var sm: Dictionary = sim.countries[sub]
		if bool(sm.get("decentralized", false)):
			continue
		var ov: String = str(sm.get("subject_of", ""))
		if ov == "" or ov == sim.player or not sim.countries.has(ov) or sim.is_country_extinct(ov):
			continue
		if _play_involves(sim, ov) or _play_involves(sim, sub) or ai_infamy(sim, ov) >= 35.0:
			continue
		var rel_os: int = ai_relation(sim, ov, sub)
		if rel_os < 55:
			continue
		var p_ov: float = ai_power(sim, ov)
		var p_sub: float = maxf(1.0, ai_power(sim, sub))
		if p_ov < p_sub * 3.0:
			continue
		var stype: String = str(sm.get("subject_type", "protectorate"))
		var tier: int = tier_for_subject_type(stype)
		if tier >= 2:
			# 保护国/自治领收紧自治权 -> 傀儡国
			if randf() < 0.08:
				sm["subject_type"] = subject_type_for_tier(tier - 1)
				ai_set_relation(sim, ov, sub, maxi(-20, rel_os - 15))
				ai_set_relation(sim, sub, ov, maxi(-20, ai_relation(sim, sub, ov) - 18))
				var dov: Dictionary = _ensure_diplo(sim, ov)
				dov["infamy"] = ai_infamy(sim, ov) + 3.0
				sim.world_state_rev += 1
				integrated_n += 1
				sim.log_entry("宗主收紧自治", "%s将附属国%s的自治层级收紧为「%s」。" % [sim.country_name(ov), sim.country_name(sub), subject_type_name(str(sm["subject_type"]))])
		elif tier <= 1 and int(sim.week) >= 520 and rel_os >= 72 and _ai_owned_state_count(sim, sub) <= 2:
			# 深度顺从的小型傀儡邦外交兼并入宗主国版图
			if randf() < 0.06:
				var moved_s: int = _ai_annex_minor(sim, ov, sub)
				if moved_s > 0:
					var dov2: Dictionary = _ensure_diplo(sim, ov)
					dov2["infamy"] = ai_infamy(sim, ov) + 6.0
					integrated_n += 1
					sim.log_entry("附庸外交兼并", "%s完成了对忠诚附庸%s的外交整合（并入 %d 州）。" % [sim.country_name(ov), sim.country_name(sub), moved_s])


static func _start_ai_play(sim, a: String, b: String, goal: String, wargoal: String = "conquer") -> void:
	var d: Dictionary = _ensure_diplo(sim, a)
	if d.is_empty():
		return
	var wg: String = wargoal if wargoal in ["conquer", "vassalize", "open_market", "humiliate"] else "conquer"
	var play: Dictionary = {
		"target": b, "region": goal, "wargoal": wg, "week": 0, "phase": "negotiation",
		"own_support": 100.0, "enemy_support": 100.0, "occupation": 0.0, "held_weeks": 0,
		"att_allies": [], "def_allies": [],
	}
	# 宗主自动协防附庸；盟约/防御协定触发参战倾向：防守方盟友按对侵略者关系决定是否加入。
	var suz_def: String = str(sim.countries.get(b, {}).get("subject_of", ""))
	if suz_def != "" and suz_def != a and sim.countries.has(suz_def) and not sim.is_country_extinct(suz_def):
		play["def_allies"].append(suz_def)
	for c_v in _pact_partners(sim, b, ["defensive_pact", "alliance", "guarantee_independence"]):
		var c: String = str(c_v)
		if c == a or c in play["def_allies"] or play["def_allies"].size() >= 2:
			continue
		if ai_relation(sim, c, a) < 25 and ai_power(sim, c) > 5.0 and not ai_has_pact(sim, c, a, ["alliance"]):
			play["def_allies"].append(c)
	for c_v in _pact_partners(sim, a, ["alliance"]):
		var c2: String = str(c_v)
		if c2 == b or play["att_allies"].size() >= 2:
			continue
		if ai_relation(sim, c2, b) < 25:
			play["att_allies"].append(c2)
	d["play"] = play
	d["infamy"] = ai_infamy(sim, a) + float(Data.WARGOALS.get("conquer", {}).get("infamy", 10.0)) * 0.45
	ai_set_relation(sim, a, b, maxi(-100, ai_relation(sim, a, b) - 15))
	if b != sim.player:
		ai_set_relation(sim, b, a, maxi(-100, ai_relation(sim, b, a) - 15))
	var rname: String = str(sim.regions_meta.get(goal, {}).get("name", goal))
	if b == sim.player:
		sim.log_entry("AI外交博弈", "%s就%s向我国发起外交博弈！四周谈判期内须备战或外交斡旋。" % [sim.country_name(a), rname])
	else:
		sim.log_entry("AI外交博弈", "%s就%s向%s发起外交博弈。" % [sim.country_name(a), rname, sim.country_name(b)])
		# 玩家与防守方有盟约/保障义务时，写入关系、杠杆与 play_allies。
		if ai_has_pact(sim, sim.player, b, ["defensive_pact", "alliance", "guarantee_independence"]):
			sim.relations[a] = maxi(-100, int(sim.relations.get(a, 0)) - 10)
			sim.country_leverage[b] = minf(100.0, float(sim.country_leverage.get(b, 0.0)) + 5.0)
			if not sim.conflict.state.is_empty() and str(sim.conflict.state.get("target", "")) == a and not (b in sim.play_allies) and sim.play_allies.size() < 2:
				sim.play_allies.append(b)
			sim.log_entry("盟约义务", "我国与%s存在盟约/保障义务，%s的侵略行径令双边关系恶化；我方外交立场倾向支援%s。" % [sim.country_name(b), sim.country_name(a), sim.country_name(b)])
		elif ai_has_pact(sim, sim.player, a, ["alliance"]):
			sim.country_leverage[a] = minf(100.0, float(sim.country_leverage.get(a, 0.0)) + 3.0)
			if not sim.conflict.state.is_empty() and str(sim.conflict.state.get("target", "")) == b and not (a in sim.play_allies) and sim.play_allies.size() < 2:
				sim.play_allies.append(a)


const HISTORICAL_1836_WARS := [
	{"id": "war_cabanagem_1836", "name": "格朗帕拉起义（卡巴纳任战争）", "attacker": "BRZ", "defender": "PRA", "civil_war": true},
	{"id": "war_ragamuffin_1836", "name": "破衫汉战争（巴西—皮拉蒂尼）", "attacker": "BRZ", "defender": "PNI", "civil_war": true},
	{"id": "war_tripoli_fezzan_1836", "name": "的黎波里—费赞远征战争", "attacker": "TRI", "defender": "FZN", "civil_war": true},
	{"id": "war_first_carlist_1836", "name": "第一次卡洛斯战争", "attacker": "SPA", "defender": "SPC", "civil_war": true},
]


static func _primary_region_for_war(sim, cid: String) -> String:
	var best_rid: String = ""
	var best_pop: float = -1.0
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) == cid:
			var rid_s: String = str(rid_v)
			var pop_v: float = float(sim.regions_meta.get(rid_s, {}).get("population", 0.0))
			if pop_v > best_pop:
				best_pop = pop_v
				best_rid = rid_s
	return best_rid


static func init_historical_1836_wars(sim) -> void:
	var p_str: String = str(sim.player)
	for w_v in HISTORICAL_1836_WARS:
		var w: Dictionary = w_v
		var atk: String = str(w.get("attacker", ""))
		var def_c: String = str(w.get("defender", ""))
		if not sim.countries.has(atk) or not sim.countries.has(def_c):
			continue
		if sim.is_country_extinct(atk) or sim.is_country_extinct(def_c):
			continue
		var def_goal: String = _primary_region_for_war(sim, def_c)
		var atk_goal: String = _primary_region_for_war(sim, atk)
		if def_goal == "" or atk_goal == "":
			continue
		ai_set_relation(sim, atk, def_c, -85)
		ai_set_relation(sim, def_c, atk, -85)
		if p_str == atk or p_str == def_c:
			var enemy_c: String = def_c if p_str == atk else atk
			var goal_r: String = def_goal if p_str == atk else atk_goal
			sim.relations[enemy_c] = -85
			if sim.conflict != null and sim.conflict.state.is_empty():
				sim.play_wargoal = "conquer"
				sim.play_wargoals = [{"type": "conquer", "region": goal_r, "primary": true}]
				sim.conflict.set_display_names(sim.countries, sim.regions_meta)
				sim.conflict.state = {
					"phase": "war",
					"player": p_str,
					"target": enemy_c,
					"goal_region": goal_r,
					"week": 0,
					"mobilized": true,
					"own_support": 100.0,
					"enemy_support": 100.0,
					"occupation": 0.0,
					"goal_enforced": false,
					"casualties": 0.0,
					"enemy_casualties": 0.0,
					"blockade": false,
					"stance": "balanced",
					"held_weeks": 0,
					"escalation_phase": "war",
					"maneuvers": 100.0,
					"mobilizing_days": 0.0,
					"war_name": str(w.get("name", "")),
					"civil_war": bool(w.get("civil_war", false)),
					"last_message": "1836年开局：%s激战正酣！" % str(w.get("name", "")),
				}
				continue
			# Second front for dual-war nations like BRZ (e.g. player BRZ has conflict vs PRA and AI play PRA->BRZ, or register opponent's play against player)
			var d_opp: Dictionary = _ensure_diplo(sim, enemy_c)
			if not d_opp.is_empty():
				d_opp["play"] = {
					"id": str(w.get("id", "")),
					"name": str(w.get("name", "")),
					"target": p_str,
					# 叛乱方的战争目标是自己的州域，不能指向政府方人口最多的本土州，
					# 否则叛军获胜会反向割走巴西领土。
					"region": def_goal if enemy_c == def_c else atk_goal,
					"attacker_side": atk,
					"defender_side": def_c,
					"phase": "war",
					"week": 0,
					"occupation": 0.0,
					"held_weeks": 0,
					"own_support": 100.0,
					"enemy_support": 100.0,
					"att_allies": [],
					"def_allies": [],
					"civil_war": bool(w.get("civil_war", false)),
				}
		else:
			var d_atk: Dictionary = _ensure_diplo(sim, atk)
			if not d_atk.is_empty():
				# If atk already has a war slot (e.g. BRZ vs PRA + BRZ vs PNI), attach the second war on the defender side targeting atk so BOTH wars run simultaneously!
				var host_cid: String = atk if (not (d_atk.get("play", {}) is Dictionary) or (d_atk.get("play", {}) as Dictionary).is_empty()) else def_c
				var d_host: Dictionary = d_atk if host_cid == atk else _ensure_diplo(sim, def_c)
				if not d_host.is_empty():
					d_host["play"] = {
						"id": str(w.get("id", "")),
						"name": str(w.get("name", "")),
						"target": def_c if host_cid == atk else atk,
						"region": def_goal if host_cid == atk else atk_goal,
						"attacker_side": atk,
						"defender_side": def_c,
						"phase": "war",
						"week": 0,
						"occupation": 0.0,
						"held_weeks": 0,
						"own_support": 100.0,
						"enemy_support": 100.0,
						"att_allies": [],
						"def_allies": [],
						"civil_war": bool(w.get("civil_war", false)),
					}


static func active_wars_for_country(sim, cid: String) -> Array:
	var out: Array = []
	if cid == "" or not sim.countries.has(cid):
		return out
	if sim.conflict != null and not sim.conflict.state.is_empty():
		var st: Dictionary = sim.conflict.state
		if str(st.get("phase", "")) == "war":
			var p_c: String = str(st.get("player", sim.player))
			var t_c: String = str(st.get("target", ""))
			if cid == p_c or cid == t_c:
				out.append({
					"id": str(st.get("id", "player_war")),
					"name": str(st.get("war_name", "外交战争")),
					"enemy": t_c if cid == p_c else p_c,
					"region": str(st.get("goal_region", "")),
					"player_involved": true,
				})
	for aid_v in sim.ai_ledgers.keys():
		var aid_s: String = str(aid_v)
		var led: Dictionary = sim.ai_ledgers[aid_v]
		if not (led is Dictionary):
			continue
		var d: Dictionary = led.get("diplo", {})
		if not (d is Dictionary):
			continue
		var play: Dictionary = d.get("play", {})
		if play.is_empty() or str(play.get("phase", "")) != "war":
			continue
		var tgt: String = str(play.get("target", ""))
		if cid == aid_s or cid == tgt:
			out.append({
				"id": str(play.get("id", aid_s + "_" + tgt)),
				"name": str(play.get("name", "区域战争")),
				"enemy": tgt if cid == aid_s else aid_s,
				"region": str(play.get("region", "")),
				"player_involved": false,
			})
	return out


static func tick_ai_plays(sim) -> void:
	var keys: Array = sim.ai_ledgers.keys()
	for cid_v in keys:
		var cid: String = str(cid_v)
		var led: Dictionary = sim.ai_ledgers.get(cid, {})
		var d: Dictionary = led.get("diplo", {})
		if d.is_empty():
			continue
		var tr: Dictionary = d.get("truces", {})
		for t_v in tr.keys():
			var rem: int = int(tr[t_v]) - 1
			if rem <= 0:
				tr.erase(t_v)
			else:
				tr[t_v] = rem
		if d.has("infamy"):
			d["infamy"] = maxf(0.0, float(d["infamy"]) - 0.15)
		var play: Dictionary = d.get("play", {})
		if not play.is_empty():
			_step_ai_play(sim, cid, d, play)


# 玩家被 AI 博弈针对时的实际战争实力估算：前线军团口径（与 conflict tick 的 army_power
# 一致），而非账面 army+navy——后方留守的军团不应为威慑背书，动员到前线的军团才作数。
static func _player_war_power(sim, aggressor: String) -> float:
	var fl: Dictionary = MilitaryEngine.front_line_strength(sim, aggressor)
	var front_army: float = float(fl.get("battalions", 0.0)) * clampf(float(fl.get("morale", 1.0)), 0.3, 1.2)
	# 开局历史内战常在首都驻军尚未机动到前线时爆发，此时不能把本土防御力算成 0，
	# 否则玩家（如巴西）会被判定毫无战力而必然败给叛乱政权。
	if front_army < 0.5:
		front_army = float(sim.army) * 0.65
	var army_tech: float = (1.10 if "line_infantry" in sim.completed_tech else 1.0) * (1.2 if "rifling" in sim.completed_tech else 1.0) * (1.14 if "repeaters" in sim.completed_tech else 1.0) * (1.14 if "general_staff" in sim.completed_tech else 1.0) * (1.16 if "breech_artillery" in sim.completed_tech else 1.0) * (1.12 if "trench_works" in sim.completed_tech else 1.0) * (1.22 if "machine_guns" in sim.completed_tech else 1.0) * (1.24 if "mobile_armor" in sim.completed_tech else 1.0)
	var law_mil: float = 1.18 if "army" in sim.passed_laws else (0.90 if "peasant_levies" in sim.passed_laws else 1.0)
	var navy_tech: float = (1.25 if "steam_navy" in sim.completed_tech else 1.0) * (1.3 if "ironclad" in sim.completed_tech else 1.0) * (1.25 if "dreadnoughts" in sim.completed_tech else 1.0)
	return front_army * army_tech * law_mil + float(sim.navy) * navy_tech * law_mil + float(sim.prestige) * 0.25


static func _step_ai_play(sim, a: String, d: Dictionary, play: Dictionary) -> void:
	var b: String = str(play.get("target", ""))
	if not sim.countries.has(b):
		d.erase("play")
		return
	play["week"] = int(play.get("week", 0)) + 1
	var goal_rid: String = str(play.get("region", ""))
	var land_war: bool = goal_rid != "" and _border_map(sim).get(a, {}).has(b)
	var atk: float = _ai_theater_power(sim, a, land_war)
	var def: float = _player_war_power(sim, a) if b == sim.player else _ai_theater_power(sim, b, land_war)
	# 内战账本挂在叛乱方时（1836 巴西—皮拉蒂尼），政府方享本土补给与常备军优势，
	# 避免叛乱方仅凭持平的账面数值反复「打赢」中央政权。
	if bool(play.get("civil_war", false)) and str(play.get("attacker_side", "")) == b:
		atk *= 0.85
		def *= 1.30
	for c_v in Array(play.get("att_allies", [])):
		atk += _ai_theater_power(sim, str(c_v), land_war) * 0.55
	for c_v in Array(play.get("def_allies", [])):
		def += _ai_theater_power(sim, str(c_v), land_war) * 0.55
	if str(play.get("phase", "")) == "negotiation":
		# 谈判第 2 周双方主动向中立列强/地区大国游说拉拢（与玩家 sway_play_ally 对齐）
		if int(play["week"]) == 2 and not bool(play.get("civil_war", false)):
			_try_ai_sway_play(sim, a, b, play)
		# 战前不战而降（防守方无条件割地屈服）已取消：必须经过真实战争或议和条约；
		# 弱势挑衅方在盟友威慑下仍可主动撤回己方诉求（backdown_attacker）。
		if def >= atk * 1.85:
			_resolve_ai_play(sim, a, d, play, "backdown_attacker")
		elif int(play["week"]) >= 4:
			play["phase"] = "war"
			sim.log_entry("AI谈判破裂", "%s与%s的外交博弈谈判破裂，战争爆发。" % [sim.country_name(a), sim.country_name(b)])
		return
	var adv: float = (atk - def) / maxf(atk + def, 1.0)
	var occ: float = clampf(float(play.get("occupation", 0.0)) + (6.0 + adv * 20.0) * 0.75, 0.0, 100.0)
	play["occupation"] = occ
	if occ >= 75.0:
		play["held_weeks"] = int(play.get("held_weeks", 0)) + 1
	else:
		play["held_weeks"] = 0
	play["own_support"] = clampf(float(play.get("own_support", 100.0)) - (4.0 + maxf(-adv, 0.0) * 6.0), 0.0, 100.0)
	play["enemy_support"] = clampf(float(play.get("enemy_support", 100.0)) - (3.5 + maxf(adv, 0.0) * 4.0 + occ * 0.04), 0.0, 100.0)
	if float(play["enemy_support"]) <= 0.0 or (occ >= 75.0 and int(play["held_weeks"]) >= 2):
		_resolve_ai_play(sim, a, d, play, "win")
	elif float(play["own_support"]) <= 0.0:
		_resolve_ai_play(sim, a, d, play, "lose")
	elif int(play["week"]) >= AI_PLAY_MAX_WEEKS:
		_resolve_ai_play(sim, a, d, play, "white")


static func _transfer_ai_econ_share(sim, rids: Array, from_cid: String, to_cid: String) -> void:
	if rids.is_empty() or from_cid == "" or to_cid == "" or from_cid == to_cid:
		return
	if from_cid == sim.player or to_cid == sim.player:
		return
	if not sim.countries.has(from_cid) or not sim.countries.has(to_cid):
		return
	var fm: Dictionary = sim.countries[from_cid]
	var tm: Dictionary = sim.countries[to_cid]
	var rem_pop: float = 0.0
	var rem_cnt: int = 0
	for rid_o in sim.owners:
		if str(sim.owners[rid_o]) == from_cid:
			rem_cnt += 1
			rem_pop += maxf(0.02, float(sim.regions_meta.get(str(rid_o), {}).get("population", 0.1)))
	var moved_pop: float = 0.0
	for rid_m in rids:
		moved_pop += maxf(0.02, float(sim.regions_meta.get(str(rid_m), {}).get("population", 0.1)))
	var frac: float = 1.0 if rem_cnt == 0 else clampf(moved_pop / maxf(0.05, rem_pop + moved_pop), 0.02, 0.95)
	var d_pop: float = float(fm.get("population", 0.0)) * frac
	var d_gdp: float = float(fm.get("gdp", 0.0)) * frac
	var d_bld: float = float(fm.get("blds", 0.0)) * frac
	fm["population"] = maxf(0.0, float(fm.get("population", 0.0)) - d_pop)
	fm["gdp"] = maxf(0.0, float(fm.get("gdp", 0.0)) - d_gdp)
	fm["blds"] = maxf(0.0, float(fm.get("blds", 0.0)) - d_bld)
	tm["population"] = float(tm.get("population", 0.0)) + d_pop * 0.95
	tm["gdp"] = float(tm.get("gdp", 0.0)) + d_gdp * 0.90
	tm["blds"] = float(tm.get("blds", 0.0)) + d_bld * 0.90
	if rem_cnt == 0:
		fm["extinct"] = true
		fm["army"] = 0
		fm["navy"] = 0


static func _resolve_ai_play(sim, a: String, d: Dictionary, play: Dictionary, outcome: String) -> void:
	var b: String = str(play.get("target", ""))
	var goal: String = str(play.get("region", ""))
	var rname: String = str(sim.regions_meta.get(goal, {}).get("name", goal))
	var custom_peace := false
	var is_cw: bool = bool(play.get("civil_war", false))
	# 历史内战以「政府方 / 叛乱方」而非账本持有者判定归属：
	# 开局巴西—皮拉蒂尼战争被挂在 PNI 账本上，旧逻辑只认 attacker_side == a，
	# 导致叛乱方无论胜负都能保持独立、甚至反向割走政府领土。
	var gov_side: String = str(play.get("attacker_side", a))
	var reb_side: String = str(play.get("defender_side", b))
	if gov_side == "" or not sim.countries.has(gov_side):
		gov_side = a
	if reb_side == "" or not sim.countries.has(reb_side):
		reb_side = b
	var cw_winner: String = a if outcome == "win" else b
	var cw_gov_won: bool = is_cw and gov_side != reb_side and (outcome == "white" or cw_winner == gov_side)
	if cw_gov_won:
		var cw_rids: Array = []
		for rid_cw in sim.owners:
			if str(sim.owners[rid_cw]) == reb_side:
				cw_rids.append(str(rid_cw))
		if not cw_rids.is_empty():
			sim.transfer_regions(cw_rids, gov_side)
			_transfer_ai_econ_share(sim, cw_rids, reb_side, gov_side)
		custom_peace = true
		sim.log_entry("内战平定", "%s在%s中获胜，%s的 %d 处州域重新并入版图。" % [sim.country_name(gov_side), str(play.get("name", "内战")), sim.country_name(reb_side), cw_rids.size()])
	if outcome == "win" and is_cw and gov_side != reb_side and cw_winner == reb_side:
		sim.log_entry("叛乱政权割据", "%s暂时击退%s，维持割据独立。" % [sim.country_name(reb_side), sim.country_name(gov_side)])
		d.erase("play")
		return
	if outcome == "win":
		var wg_res: String = str(play.get("wargoal", "conquer"))
		if wg_res == "vassalize" and not is_cw and b != sim.player and sim.countries.has(b) and not sim.is_country_extinct(b):
			sim.countries[b]["subject_of"] = a
			sim.countries[b]["subject_type"] = "protectorate"
			d["infamy"] = ai_infamy(sim, a) + 7.0
			ai_set_truce(sim, a, b, 260)
			sim.world_state_rev += 1
			custom_peace = true
			sim.log_entry("确立保护国", "%s迫使%s屈服，将其纳入保护国体系。" % [sim.country_name(a), sim.country_name(b)])
		elif wg_res == "open_market" and not is_cw and b != sim.player and sim.countries.has(b):
			var bm_om: Dictionary = sim.countries[b]
			var laws_om: Array = Array(bm_om.get("laws", [])).duplicate()
			laws_om.erase("isolationism")
			if not ("free_trade" in laws_om):
				laws_om.append("free_trade")
			bm_om["laws"] = laws_om
			var om_pay: float = sim.ai_pay(b, clampf(float(bm_om.get("gdp", 2.0)) * 2200.0, 8000.0, 45000.0))
			sim.countries[a]["treasury"] = float(sim.countries[a].get("treasury", 0.0)) + om_pay
			var inv_a: Array = Array(d.get("investment_rights", []))
			if not (b in inv_a):
				inv_a.append(b)
				d["investment_rights"] = inv_a
			d["infamy"] = ai_infamy(sim, a) + 4.5
			ai_set_truce(sim, a, b, 260)
			sim.world_state_rev += 1
			custom_peace = true
			sim.log_entry("强制开港通商", "%s迫使%s废除闭关锁国、开放通商口岸并赔偿军费 £%d。" % [sim.country_name(a), sim.country_name(b), int(om_pay)])
		elif wg_res == "humiliate" and not is_cw and sim.countries.has(b):
			var rep_amt: float = clampf(float(sim.countries[b].get("gdp", 2.0)) * 1800.0, 6000.0, 50000.0)
			if b == sim.player:
				var take_p: float = minf(maxf(0.0, float(sim.treasury)), rep_amt)
				sim.treasury -= take_p
				sim.countries[a]["treasury"] = float(sim.countries[a].get("treasury", 0.0)) + take_p
				sim.prestige_bonus -= 15.0
				sim.log_entry("外交屈辱和约", "%s迫使我国接受外交羞辱并支付赔款 £%d。" % [sim.country_name(a), int(take_p)])
			else:
				var paid_h: float = sim.ai_pay(b, rep_amt)
				sim.countries[a]["treasury"] = float(sim.countries[a].get("treasury", 0.0)) + paid_h
				sim.countries[b]["prestige"] = maxf(0.0, float(sim.countries[b].get("prestige", 20.0)) - 20.0)
				sim.countries[a]["prestige"] = float(sim.countries[a].get("prestige", 20.0)) + 15.0
				# 若战败大国握有外围小型附庸，顺带解放 1 个附属国以削弱其霸权
				var lib_name := ""
				for sub_l in sim.countries.keys():
					var sl: String = str(sub_l)
					if sl != sim.player and str(sim.countries[sl].get("subject_of", "")) == b and not sim.is_country_extinct(sl) and _ai_owned_state_count(sim, sl) <= 5:
						sim.countries[sl]["subject_of"] = ""
						sim.countries[sl]["subject_type"] = ""
						lib_name = sim.country_name(sl)
						break
				var lib_txt: String = "并解放附属国%s" % lib_name if lib_name != "" else ""
				sim.log_entry("遏制霸权和约", "%s迫使%s接受外交羞辱、赔偿军费 £%d%s。" % [sim.country_name(a), sim.country_name(b), int(paid_h), lib_txt])
			d["infamy"] = ai_infamy(sim, a) + 3.5
			ai_set_truce(sim, a, b, 260)
			sim.world_state_rev += 1
			custom_peace = true
		else:
			var ceded_rids: Array = []
			if goal != "" and str(sim.owners.get(goal, "")) == b and not is_cw:
				if sim.transfer_region(goal, a):
					ceded_rids.append(goal)
			# 战略诉求和约：若胜方对败方有多个战略诉求州且取得压倒性胜利，优先按陆邻连通次序割让（避免飞地）
			if a != sim.player and b != sim.player:
				var des_list: Array = ai_desired_states(sim, a)
				if not des_list.is_empty() and (float(play.get("occupation", 0.0)) >= 75.0 or _ai_theater_power(sim, a, true) >= _ai_theater_power(sim, b, true) * 1.45):
					var extra_cap: int = 7 if (a == "USA" and b == "MEX") else 2
					var extra_rids: Array = []
					var rem_des: Array = []
					for drid in des_list:
						var drid_s: String = str(drid)
						if drid_s != goal and str(sim.owners.get(drid_s, "")) == b:
							rem_des.append(drid_s)
					# 逐轮选择与胜方当前疆域（含已选割让州）接壤的诉求州，确保整片连贯割让
					var picked_set: Dictionary = {}
					if goal != "":
						picked_set[goal] = true
					for _step in range(extra_cap):
						var next_r := ""
						for cand_d in rem_des:
							var cs: String = str(cand_d)
							if picked_set.has(cs):
								continue
							var touches_a := false
							for nb_d in sim.regions_meta.get(cs, {}).get("neighbors", []):
								var nbs: String = str(nb_d)
								if picked_set.has(nbs) or str(sim.owners.get(nbs, "")) == a:
									touches_a = true
									break
							if touches_a:
								next_r = cs
								break
						if next_r == "":
							# 沿海允许回退，不割让孤立内陆飞地
							for cand_d2 in rem_des:
								var cs2: String = str(cand_d2)
								if not picked_set.has(cs2) and bool(sim.regions_meta.get(cs2, {}).get("coastal", false)):
									next_r = cs2
									break
						if next_r == "":
							break
						picked_set[next_r] = true
						extra_rids.append(next_r)
					var extra_ceded: int = sim.transfer_regions(extra_rids, a) if not extra_rids.is_empty() else 0
					if extra_ceded > 0:
						ceded_rids.append_array(extra_rids)
						if a == "USA" and b == "MEX":
							ai_set_relation(sim, "USA", "MEX", 15)
							ai_set_relation(sim, "MEX", "USA", 15)
							ai_set_truce(sim, "USA", "MEX", 260)
							custom_peace = true
							sim.log_entry("美墨和约", "美利坚在战争中取胜，墨西哥割让西部边疆 %d 州并缔结长期停战。" % (extra_ceded + 1))
						else:
							ai_set_truce(sim, a, b, 260 if not _ai_holds_desired_state(sim, a, b) else 156)
							if not _ai_holds_desired_state(sim, a, b):
								ai_set_relation(sim, a, b, maxi(-25, ai_relation(sim, a, b)))
								ai_set_relation(sim, b, a, maxi(-25, ai_relation(sim, b, a)))
							custom_peace = true
							sim.log_entry("战略和约", "%s在战争中取得压倒性胜利，迫使%s割让 %d 处争议地区。" % [sim.country_name(a), sim.country_name(b), extra_ceded + 1])
				elif not custom_peace and goal in des_list and not _ai_holds_desired_state(sim, a, b):
					ai_set_truce(sim, a, b, 260)
					ai_set_relation(sim, a, b, maxi(-25, ai_relation(sim, a, b)))
					ai_set_relation(sim, b, a, maxi(-25, ai_relation(sim, b, a)))
					custom_peace = true
			if not ceded_rids.is_empty():
				_transfer_ai_econ_share(sim, ceded_rids, b, a)
			var goal_meta: Dictionary = sim.regions_meta.get(goal, {})
			var goal_pop: float = float(goal_meta.get("population", 0.5))
			var is_claimed_or_des: bool = (goal in ai_desired_states(sim, a)) or (a in Array(goal_meta.get("claims", [])))
			var inf_gain: float = (6.0 + clampf(goal_pop * 0.4, 0.0, 8.0)) if is_claimed_or_des else (8.0 + clampf(goal_pop * 1.6, 0.0, 28.0))
			d["infamy"] = ai_infamy(sim, a) + inf_gain
			if b == sim.player:
				sim.relations[a] = maxi(-100, int(sim.relations.get(a, 0)) - 10)
				sim.log_entry("AI博弈获胜", "%s在外交博弈中压倒我国，%s被迫割让；双方进入停战。" % [sim.country_name(a), rname])
			else:
				sim.log_entry("AI博弈获胜", "%s迫使%s屈服，%s并入%s版图。" % [sim.country_name(a), sim.country_name(b), rname, sim.country_name(a)])
	elif outcome == "backdown_attacker":
		d["infamy"] = maxf(0.0, ai_infamy(sim, a) - 2.0)
		if b == sim.player:
			sim.prestige_bonus += 8.0
			sim.log_entry("AI主动退让", "%s面对我国与盟友的强大威慑，在倒计时阶段主动撤回诉求（Back Down），避免了战争。" % sim.country_name(a))
		else:
			sim.log_entry("AI主动退让", "%s面对%s的军力优势，主动撤回诉求，双方避免了战争。" % [sim.country_name(a), sim.country_name(b)])
	elif outcome == "lose":
		var indemnity: float = sim.ai_pay(a, 3000.0)
		if b == sim.player:
			sim.treasury += indemnity
			sim.log_entry("AI博弈失败", "%s对我国的冒险博弈以失败告终，支付赔款£%d并停战。" % [sim.country_name(a), int(indemnity)])
		else:
			var bled: Dictionary = _ensure_diplo(sim, b)
			if not bled.is_empty():
				var bl: Dictionary = sim.ai_ledgers.get(b, {})
				bl["treasury"] = float(bl.get("treasury", 0.0)) + indemnity
			sim.log_entry("AI博弈失败", "%s对%s的博弈失败，支付赔款并停战。" % [sim.country_name(a), sim.country_name(b)])
	else:
		sim.log_entry("AI白色和平", "%s与%s的战争博弈耗尽国力，达成白色和平。" % [sim.country_name(a), sim.country_name(b)])
	if not custom_peace:
		ai_set_truce(sim, a, b, AI_TRUCE_WEEKS)
		ai_set_relation(sim, a, b, maxi(-100, ai_relation(sim, a, b) - 20))
		if b != sim.player:
			ai_set_relation(sim, b, a, maxi(-100, ai_relation(sim, b, a) - 20))
	d.erase("play")


static func ai_colonial_geo_weight(sim, cid: String, rid: String, land_adj: bool) -> float:
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	if rmeta.is_empty():
		return 1.0
	var c: Array = rmeta.get("center", [0.0, 45.0])
	var lon: float = float(c[0])
	var lat: float = _map_lat_to_real_lat(float(c[1]))
	var w: float = 3.2 if land_adj else 1.0
	# 北美边疆（含德克萨斯/新墨西哥/大平原/太平洋西北/加拿大/阿拉斯加）：使用真实 WGS84 纬度，避免德州/西南诸州错落入南美！
	if lon < -50.0 and lat > 18.0:
		if rid.begins_with("STATE_ALASKA"):
			if cid in ["RUS", "ALK", "USA"]:
				w *= 2.6
			else:
				return 0.0
		elif cid in ["USA", "CAN", "HBC", "ONT", "QUE", "MEX", "RUS", "ALK"]:
			w *= 2.8
		elif cid == "GBR":
			w *= (1.4 if land_adj else 0.12)
		else:
			w *= 0.04
	# 南美 / 巴塔哥尼亚 / 亚马逊：南美本土国优先，外部列强受门罗主义与地理距离抑制
	elif lon < -30.0 and lat <= 18.0:
		if cid in ["ARG", "CHL", "BRZ", "PRG", "URU", "BOL", "PEU", "CLM", "VNZ", "ECU"]:
			w *= 3.4
		else:
			w *= 0.04
	# 南部非洲（开普/纳米比亚/贝专纳/德兰士瓦）：开普殖民地、英、葡、布尔诸国优先
	elif lon >= 10.0 and lon <= 38.0 and lat >= -38.0 and lat < -18.0:
		if cid in ["SAF", "GBR", "POR", "TRN", "ORA", "ZUL"]:
			w *= 2.6
		elif cid in ["PRU", "FRA", "NET", "BEL"]:
			w *= 0.9
		else:
			w *= 0.03
	# 其余非洲大陆（北非/西非/东非/刚果）：欧洲殖民列强与北非/东非强权为主，美洲与东亚国家不跨洋乱占
	elif lon >= -20.0 and lon <= 55.0 and lat >= -38.0 and lat <= 36.0:
		if cid in ["USA", "MEX", "BRZ", "ARG", "CHL", "JAP", "CHI", "NSW", "HBC", "CAN"]:
			w *= 0.02
		elif cid in ["GBR", "FRA", "POR", "BEL", "PRU", "SPA", "NET", "TUR", "EGY", "SAR", "OMA", "MOR", "ETH", "TRI", "TUN"]:
			w *= 1.5
		else:
			w *= 0.18
	# 澳大利亚与新西兰：澳新自治领与英国/法/荷优先
	elif lon >= 110.0 and lon <= 180.0 and lat <= -10.0:
		if cid in ["NSW", "SAS", "WAS", "VAN", "AST", "NZL", "GBR"]:
			w *= 3.0
		elif cid in ["FRA", "NET"]:
			w *= 0.95
		else:
			w *= 0.04
	# 东南亚群岛 / 巴布亚 / 太平洋岛屿
	elif lon >= 95.0 and lon <= 180.0 and lat > -10.0 and lat <= 18.0:
		if cid in ["DEI", "NET", "GBR", "SPA", "FRA", "USA", "JAP", "PRU"]:
			w *= 1.6
		else:
			w *= 0.06
	# 西伯利亚 / 远东 / 虾夷与库页岛
	elif lon >= 55.0 and lat >= 38.0:
		if cid in ["RUS", "JAP", "CHI"]:
			w *= 2.8
		else:
			w *= 0.02
	return w


static func _ai_colonial_selection(sim, actors: Array, adj: Dictionary) -> void:
	# Pre-collect colonizable frontier regions once instead of scanning all 1,199 states per actor.
	var col_pool: Array = []
	for rid in sim.regions_meta:
		var rid_s: String = str(rid)
		if sim.colonies.has(rid_s) or is_region_colonized(sim, rid_s):
			continue
		var owner: String = str(sim.owners.get(rid_s, ""))
		if not is_colonizable_owner(sim, owner):
			continue
		var rmeta: Dictionary = sim.regions_meta[rid_s]
		var nb_owns: Dictionary = {}
		for nb in rmeta.get("neighbors", []):
			var no: String = str(sim.owners.get(str(nb), ""))
			if no != "":
				nb_owns[no] = true
		col_pool.append({
			"rid": rid_s,
			"m_tier": region_malaria_tier(sim, rid_s),
			"coastal": bool(rmeta.get("coastal", false)),
			"af_interior": _is_africa_interior(rmeta),
			"sub_saharan": _is_sub_saharan_malaria_zone(rmeta),
			"pop": maxf(0.1, float(rmeta.get("population", 0.3))),
			"nb_owns": nb_owns,
		})
	if col_pool.is_empty():
		return
	var col_actors: Array = []
	# 纳入边疆大国与本土殖民自治领（澳/加/开普/荷属东印度/俄属北美），由其就近开拓陆邻边疆而非外洋列强乱切飞地
	for extra_c in ["USA", "RUS", "ARG", "CHL", "BRZ", "MEX", "NSW", "SAS", "WAS", "HBC", "ONT", "QUE", "SAF", "DEI", "ALK"]:
		if extra_c != sim.player and sim.countries.has(extra_c) and not sim.is_country_extinct(extra_c):
			col_actors.append(extra_c)
	for a_orig in actors:
		var as_o: String = str(a_orig)
		if not (as_o in col_actors):
			col_actors.append(as_o)
	const OVERSEAS_COLONIAL_POWERS := {
		"GBR": true, "FRA": true, "NET": true, "SPA": true, "POR": true,
		"BEL": true, "PRU": true, "SAR": true, "USA": true, "RUS": true, "JAP": true,
	}
	var contested_rids: Dictionary = {}
	for pr_k in sim.colonies.keys():
		contested_rids[str(pr_k)] = true
	for l_cid_k in sim.ai_ledgers.keys():
		var l_cols: Dictionary = _diplo_view(sim, str(l_cid_k)).get("colonies", {})
		for l_rk in l_cols.keys():
			contested_rids[str(l_rk)] = true
	var picked := 0
	for a_v in col_actors:
		if picked >= 18:
			break
		var a: String = str(a_v)
		var cm: Dictionary = sim.countries[a]
		var is_subj: bool = str(cm.get("subject_of", "")) != ""
		var navy_a: float = float(cm.get("navy", 0))
		var d: Dictionary = _ensure_diplo(sim, a)
		if d.is_empty():
			continue
		var cols: Dictionary = d.get("colonies", {})
		var max_ai_cols: int = 2 if (not is_subj and float(cm.get("gdp", 1.0)) >= 8.0) else 1
		if cols.size() >= max_ai_cols:
			continue
		var techs: Array = cm.get("tech", [])
		var has_q: bool = ("quinine" in techs) or ("malaria_prevention" in techs)
		var has_mp: bool = "malaria_prevention" in techs
		var can_overseas: bool = (not is_subj) and (navy_a >= 18.0) and (OVERSEAS_COLONIAL_POWERS.has(a) or sim.week >= 1820)
		var best1_rid := ""; var best1_sc := -1.0
		var best2_rid := ""; var best2_sc := -1.0
		for item in col_pool:
			var rid_s: String = str(item.rid)
			if cols.has(rid_s) or not region_claim_allows(sim, rid_s, a):
				continue
			var m_tier: int = int(item.m_tier)
			if m_tier == 2 and not has_q and sim.week < 2200:
				continue
			var land_adj: bool = (item.nb_owns as Dictionary).has(a)
			# 自治领/殖民地政府只开拓与自身陆邻的本土边疆，不跨洋远征
			if is_subj and not land_adj:
				continue
			# 1871 年瓜分非洲与奎宁普及前，限制外部列强直接跨洋深入热带疟疾非洲海岸/内陆（如尼日尔三角洲/喀麦隆）
			if bool(item.sub_saharan) and m_tier >= 1 and not has_q and sim.week < 1820:
				if not land_adj or sim.week < 1400:
					continue
			if bool(item.af_interior) and not has_q and sim.week < 1820:
				if not land_adj or sim.week < 1300:
					continue
			var reach: bool = land_adj or (bool(item.coastal) and can_overseas)
			if not reach:
				continue
			var geo_w: float = ai_colonial_geo_weight(sim, a, rid_s, land_adj)
			if geo_w <= 0.15 and not land_adj:
				continue
			var m_w: float = 1.0 if m_tier == 0 else ((0.75 if has_q else 0.30) if m_tier == 1 else (0.90 if has_mp else 0.18))
			var adj_pref: float = 2.2 if land_adj else 0.65
			var already_contested: bool = contested_rids.has(rid_s)
			var contest_pref: float = 0.28 if already_contested else 1.0
			var c_score: float = float(item.pop) * geo_w * m_w * adj_pref * contest_pref
			if c_score > best1_sc:
				best2_rid = best1_rid; best2_sc = best1_sc
				best1_rid = rid_s; best1_sc = c_score
			elif c_score > best2_sc:
				best2_rid = rid_s; best2_sc = c_score
		var candidates: Array = []
		if best1_rid != "":
			candidates.append({"rid": best1_rid, "score": best1_sc})
		if best2_rid != "":
			candidates.append({"rid": best2_rid, "score": best2_sc})
		var origins_d: Dictionary = d.get("colony_origins", {})
		for c_v in candidates:
			if cols.size() >= max_ai_cols:
				break
			var rid_p: String = str(c_v.rid)
			cols[rid_p] = 1.0
			contested_rids[rid_p] = true
			if not origins_d.has(rid_p):
				origins_d[rid_p] = _colony_origin_geo(sim, rid_p, a)
			picked += 1
			sim.log_entry("AI殖民扩张", "%s向%s派出殖民探险队，沿边疆稳步拓殖。" % [sim.country_name(a), str(sim.regions_meta.get(rid_p, {}).get("name", rid_p))])
		if not cols.is_empty():
			d["colonies"] = cols
			d["colony_origins"] = origins_d


static func _ai_annex_minor(sim, annexer: String, minor: String) -> int:
	if annexer == sim.player or minor == sim.player or annexer == minor:
		return 0
	if not sim.countries.has(annexer) or not sim.countries.has(minor):
		return 0
	var minor_rids: Array = []
	for rid in sim.owners.keys():
		if str(sim.owners[rid]) == minor:
			minor_rids.append(str(rid))
	var moved: int = sim.transfer_regions(minor_rids, annexer) if not minor_rids.is_empty() else 0
	if moved > 0:
		var am: Dictionary = sim.countries[annexer]
		var mm: Dictionary = sim.countries[minor]
		am["gdp"] = float(am.get("gdp", 0.0)) + float(mm.get("gdp", 0.0)) * 0.90
		am["population"] = float(am.get("population", 0.0)) + float(mm.get("population", 0.0)) * 0.95
		am["blds"] = float(am.get("blds", 0.0)) + float(mm.get("blds", 0.0)) * 0.90
		am["treasury"] = float(am.get("treasury", 0.0)) + maxf(0.0, float(mm.get("treasury", 0.0)) * 0.50)
		am["army"] = mini(260, int(am.get("army", 10)) + mini(10, int(mm.get("army", 0)) / 3))
		mm["extinct"] = true
		mm["gdp"] = 0.0
		mm["population"] = 0.0
		mm["blds"] = 0.0
		mm["army"] = 0
		mm["navy"] = 0
	return moved


static func _country_owns_state(sim, cid: String, base_state: String) -> bool:
	if str(sim.owners.get(base_state, "")) == cid:
		return true
	var pfx := base_state + "__"
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) == cid and str(rid_v).begins_with(pfx):
			return true
	return false


static func _ai_owned_state_count(sim, cid: String) -> int:
	var n := 0
	for rid in sim.owners:
		if str(sim.owners[rid]) == cid:
			n += 1
	return n


static func _has_rival_protector(sim, hegemon: String, minor: String) -> bool:
	for p_v in _pact_partners(sim, minor, ["defensive_pact", "alliance", "guarantee_independence"]):
		var p: String = str(p_v)
		if p == hegemon or p == minor or not sim.countries.has(p):
			continue
		if ai_relation(sim, p, hegemon) < 10 and ai_power(sim, p) >= ai_power(sim, hegemon) * 0.55:
			return true
	return false


# 和平并合评估：必须地理连通（陆邻或同海区沿海），避免德意统一过程出现零散飞地；并依据关系、实力与外部庇护判定。
static func _try_ai_peaceful_union(sim, hegemon: String, minor: String, min_rel: int = 30) -> bool:
	if hegemon == sim.player or minor == sim.player or hegemon == minor:
		return false
	if not sim.countries.has(hegemon) or not sim.countries.has(minor):
		return false
	if sim.is_country_extinct(hegemon) or sim.is_country_extinct(minor):
		return false
	var adj_u: Dictionary = _border_map(sim)
	var is_land_linked: bool = adj_u.get(hegemon, {}).has(minor)
	if not is_land_linked:
		# 仅允许岛屿/跨海邦国（如两西西里/撒丁/北海道虾夷）在双方皆临海时和平并合，杜绝内陆飞地
		var h_coast := false
		var m_coast := false
		for rid_u in sim.owners:
			var ow_u: String = str(sim.owners[rid_u])
			if ow_u == hegemon and bool(sim.regions_meta.get(str(rid_u), {}).get("coastal", false)):
				h_coast = true
			elif ow_u == minor and bool(sim.regions_meta.get(str(rid_u), {}).get("coastal", false)):
				m_coast = true
			if h_coast and m_coast:
				break
		if not (h_coast and m_coast) or not (hegemon in ["SAR", "JAP", "USA"]):
			return false
	var rel: int = ai_relation(sim, hegemon, minor)
	if rel < min_rel or _has_rival_protector(sim, hegemon, minor):
		return false
	var hg: float = float(sim.countries[hegemon].get("gdp", 1.0))
	var mg: float = maxf(0.2, float(sim.countries[minor].get("gdp", 0.5)))
	var hp: float = ai_power(sim, hegemon)
	var mp: float = maxf(1.0, ai_power(sim, minor))
	if hg < mg * 1.8 or hp < mp * 1.4:
		return false
	var gdp_ratio: float = hg / mg
	var accept_p: float = clampf(0.14 + float(rel - min_rel) * 0.006 + clampf((gdp_ratio - 2.0) * 0.025, 0.0, 0.16), 0.10, 0.45)
	if randf() >= accept_p:
		return false
	return _ai_annex_minor(sim, hegemon, minor) > 0


# AI 战略倾向与历史大势引导（非脚本强制）：
# 通过外交关系漂移、有机边境摩擦、结盟/宿敌倾向、自愿和平并合概率与有机国号宣告，使 AI 倾向历史方向并形成真实版图演变；
# 所有争议领土（阿尔及利亚、高加索、加州、旁遮普、伦巴第、外满洲等）均经由真实外交博弈与战争决胜，不强行划拨。
static func tick_ai_strategic_inclinations(sim) -> void:
	var wk: int = int(sim.week)
	if wk < 26:
		return
	var obs_sym: bool = bool(sim.observer_mode)

	# 1) 战略倾向驱动的外交关系自然漂移（拉拢潜在盟友/邦国，对争议领土持有者累积摩擦）
	for cid in _AI_STRATEGIC_AMBITIONS:
		if cid == sim.player or not sim.countries.has(cid) or sim.is_country_extinct(cid):
			continue
		var amb: Dictionary = _AI_STRATEGIC_AMBITIONS[cid]
		if wk < int(amb.get("start_week", 0)):
			continue
		var d: Dictionary = _ensure_diplo(sim, cid)
		if d.is_empty():
			continue
		var hd: Dictionary = d.get("hist_done", {})
		for ally_c in Array(amb.get("allies", [])):
			var ac: String = str(ally_c)
			if (ac != sim.player or obs_sym) and sim.countries.has(ac) and not sim.is_country_extinct(ac):
				var cur_r: int = ai_relation(sim, cid, ac)
				if cur_r < 65:
					ai_set_relation(sim, cid, ac, mini(65, cur_r + 4))
					if ac != sim.player:
						ai_set_relation(sim, ac, cid, mini(65, ai_relation(sim, ac, cid) + 4))
		for riv_c in Array(amb.get("rivals", [])):
			var rc: String = str(riv_c)
			if (rc == sim.player and not obs_sym) or not sim.countries.has(rc) or sim.is_country_extinct(rc):
				continue
			# 仅在仍存在真实战略争端时恶化关系（例如对方持有诉求州、或德奥尚未定鼎中欧）
			var has_dispute: bool = _ai_holds_desired_state(sim, cid, rc)
			if cid == "PRU" and rc == "AUS":
				has_dispute = not bool(hd.get("north_german_fed", false))
			elif cid == "PRU" and rc == "FRA":
				has_dispute = bool(hd.get("north_german_fed", false)) and _ai_holds_desired_state(sim, cid, rc)
			elif cid == "RUS" and rc == "TUR":
				has_dispute = wk >= 520
			elif cid == "RUS" and rc == "PER":
				has_dispute = wk >= 312
			elif cid == "RUS" and rc == "CHI":
				has_dispute = has_dispute and wk >= 572 and not bool(sim.countries["CHI"].get("recognized", false))
			elif cid == "RUS" and rc in ["KHI", "KOK", "BUK"]:
				has_dispute = wk >= 208
			elif cid == "TUR" and rc == "GRE":
				has_dispute = wk >= 312
			elif cid == "FRA" and rc == "PRU":
				has_dispute = wk >= 780
			elif cid == "FRA" and rc == "AUS":
				has_dispute = wk >= 624
			if has_dispute and ai_truce_left(sim, cid, rc) <= 0:
				var cur_rv: int = ai_relation(sim, cid, rc)
				if cur_rv > -80:
					ai_set_relation(sim, cid, rc, maxi(-80, cur_rv - 8))
					if rc != sim.player:
						ai_set_relation(sim, rc, cid, maxi(-80, ai_relation(sim, rc, cid) - 7))
			elif cid == "PRU" and rc == "AUS" and bool(hd.get("north_german_fed", false)):
				# 北德确立后，普奥倾向务实缓和而非无休止消耗
				var cur_pa: int = ai_relation(sim, "PRU", "AUS")
				if cur_pa < 25:
					ai_set_relation(sim, "PRU", "AUS", mini(25, cur_pa + 6))
					ai_set_relation(sim, "AUS", "PRU", mini(25, ai_relation(sim, "AUS", "PRU") + 6))

		# 2) 自愿和平并合评估（每季最多 2 个邦国，依赖关系与实力优势概率达成）
		var minors: Array = Array(amb.get("union_minors", [])).duplicate()
		if cid == "PRU" and bool(hd.get("north_german_fed", false)):
			minors.append_array(Array(amb.get("late_union_minors", [])))
		if cid == "JAP" and not bool(sim.countries["JAP"].get("recognized", false)):
			minors.clear()
		var merged_this_q := 0
		for m_v in minors:
			var m_cid: String = str(m_v)
			if m_cid == sim.player or not sim.countries.has(m_cid) or sim.is_country_extinct(m_cid):
				continue
			# 先通过外交拉拢提升好感
			var mr: int = ai_relation(sim, cid, m_cid)
			if mr < 60:
				ai_set_relation(sim, cid, m_cid, mini(60, mr + 5))
				ai_set_relation(sim, m_cid, cid, mini(60, ai_relation(sim, m_cid, cid) + 5))
			var min_rel_gate: int = 25 if cid in ["USA", "JAP"] else 35
			if merged_this_q < 2 and _try_ai_peaceful_union(sim, cid, m_cid, min_rel_gate):
				merged_this_q += 1
				sim.log_entry("外交整合", "%s与%s达成联邦并合协议，共同并入统一版图。" % [sim.country_name(cid), sim.country_name(m_cid)])

	# 2.5) 有机边境摩擦：强邻与积怨较深（rel<=-15）或弱小未受承认邻国若无盟约/停战，每季自然产生摩擦下滑，驱动真实地区战争
	var adj_bal: Dictionary = _border_map(sim)
	var friction_actors: Array = _ai_actors(sim)
	for fa_v in friction_actors:
		var fa: String = str(fa_v)
		if ai_infamy(sim, fa) >= 42.0 or _is_isolationist_unrec(sim, fa):
			continue
		var pa_f: float = _ai_theater_power(sim, fa, true)
		if pa_f < 25.0:
			continue
		var worst_nb := ""
		var worst_score := -1e9
		for nb_fv in adj_bal.get(fa, {}):
			var nb_f: String = str(nb_fv)
			if (nb_f == sim.player and not obs_sym) or not sim.countries.has(nb_f) or sim.is_country_extinct(nb_f):
				continue
			var nbm: Dictionary = sim.countries[nb_f]
			if bool(nbm.get("decentralized", false)):
				continue
			if str(nbm.get("subject_of", "")) == fa or str(sim.countries[fa].get("subject_of", "")) == nb_f:
				continue
			if ai_truce_left(sim, fa, nb_f) > 0 or ai_has_pact(sim, fa, nb_f, ["alliance", "defensive_pact", "trade_pact", "guarantee_independence"]):
				continue
			var rel_f: int = ai_relation(sim, fa, nb_f)
			var pb_f: float = _ai_theater_power(sim, nb_f, true)
			var weak_unrec_nb: bool = (not sim.is_recognized(nb_f) and float(nbm.get("population", 0.0)) < 50.0 and pa_f >= pb_f * 1.65 and rel_f <= 0)
			var hostile_nb: bool = (rel_f <= -15 and pa_f >= pb_f * 1.25)
			if weak_unrec_nb or hostile_nb:
				var fsc: float = float(-rel_f) + (20.0 if weak_unrec_nb else 0.0) + minf(pa_f / maxf(pb_f, 1.0), 4.0) * 5.0
				if fsc > worst_score:
					worst_score = fsc
					worst_nb = nb_f
		if worst_nb != "":
			var cur_fr: int = ai_relation(sim, fa, worst_nb)
			if cur_fr > -70:
				ai_set_relation(sim, fa, worst_nb, maxi(-70, cur_fr - 6))
				if worst_nb != sim.player:
					ai_set_relation(sim, worst_nb, fa, maxi(-70, ai_relation(sim, worst_nb, fa) - 4))

	# 3) 均势遏制：对高恶名扩张 AI，邻近列强自动降低好感以形成制衡
	for cid_b in sim.ai_ledgers.keys():
		var cb: String = str(cid_b)
		if cb == sim.player or ai_infamy(sim, cb) < 55.0:
			continue
		for nb_v in adj_bal.get(cb, {}):
			var nb: String = str(nb_v)
			if nb != sim.player and str(country_rank_info(sim, nb).get("tier", "")) == "great":
				ai_set_relation(sim, nb, cb, maxi(-90, ai_relation(sim, nb, cb) - 6))

	# 4) 有机国号与近代化里程碑（完全由实际疆域/经济实力触发，而非固定年份）
	if sim.player != "PRU" and sim.countries.has("PRU") and not sim.is_country_extinct("PRU"):
		var pr_d: Dictionary = _ensure_diplo(sim, "PRU")
		if not pr_d.is_empty():
			var pr_hd: Dictionary = pr_d.get("hist_done", {})
			var pr_st: int = _ai_owned_state_count(sim, "PRU")
			if not bool(pr_hd.get("north_german_fed", false)) and pr_st >= 28:
				pr_hd["north_german_fed"] = true
				pr_d["hist_done"] = pr_hd
				sim.countries["PRU"]["name"] = "北德意志邦联"
				sim.log_entry("北德意志邦联成立", "普鲁士在德意志诸邦中确立主导地位，组建北德意志邦联。")
			var has_south_ger: bool = _country_owns_state(sim, "PRU", "STATE_BAVARIA") or _country_owns_state(sim, "PRU", "STATE_WURTTEMBERG") or _country_owns_state(sim, "PRU", "STATE_BADEN")
			if not bool(pr_hd.get("german_empire", false)) and pr_st >= 40 and has_south_ger:
				pr_hd["german_empire"] = true
				pr_d["hist_done"] = pr_hd
				sim.countries["PRU"]["name"] = "德意志帝国"
				sim.log_entry("德意志帝国宣告成立", "南北德意志诸邦汇入统一帝国，中欧地缘格局迎来巨变。")

	if sim.player != "SAR" and sim.countries.has("SAR") and not sim.is_country_extinct("SAR"):
		var sa_d: Dictionary = _ensure_diplo(sim, "SAR")
		if not sa_d.is_empty():
			var sa_hd: Dictionary = sa_d.get("hist_done", {})
			if not bool(sa_hd.get("kingdom_of_italy", false)) and _ai_owned_state_count(sim, "SAR") >= 9:
				sa_hd["kingdom_of_italy"] = true
				sa_d["hist_done"] = sa_hd
				sim.countries["SAR"]["name"] = "意大利王国"
				sim.log_entry("意大利王国宣告成立", "撒丁-皮埃蒙特整合亚平宁多国，宣告建立统一的意大利王国。")

	if sim.player != "JAP" and sim.countries.has("JAP") and not sim.is_country_extinct("JAP"):
		var jp_d: Dictionary = _ensure_diplo(sim, "JAP")
		if not jp_d.is_empty():
			var jp_hd: Dictionary = jp_d.get("hist_done", {})
			var jc: Dictionary = sim.countries["JAP"]
			if wk >= 1248 and not bool(jp_hd.get("meiji_restoration", false)) and float(jc.get("gdp", 0.0)) >= 13.0:
				var meiji_p: float = clampf(0.08 + float(wk - 1248) / 2600.0, 0.08, 0.35)
				if randf() < meiji_p:
					jc["name"] = "大日本帝国"
					jc["recognized"] = true
					jc["tech_tier"] = mini(int(jc.get("tech_tier", 3)), 2)
					jc["army"] = maxi(int(jc.get("army", 14)), 28)
					jc["navy"] = maxi(int(jc.get("navy", 2)), 14)
					jp_hd["meiji_restoration"] = true
					jp_d["hist_done"] = jp_hd
					sim.log_entry("日本维新近代化", "日本完成政体与军制改革，跻身受承认近代列强。")


## 观察者模式外交与军事决策（与世界 AI 共用同一套战略倾向、关系漂移、和平并合、缔约与宣战评估逻辑，确保观察者与 AI 行为完全一致）
static func tick_observer_diplomacy(sim) -> void:
	if not bool(sim.observer_mode):
		return
	var p: String = str(sim.player)
	if p == "" or not sim.countries.has(p) or sim.is_country_extinct(p):
		return
	var pm: Dictionary = sim.countries[p]
	if bool(pm.get("decentralized", false)):
		return
	var wk: int = int(sim.week)
	var adj: Dictionary = _border_map(sim)
	var p_inf: float = float(sim.infamy)

	# 1) 战略倾向：盟友拉拢、争端关系漂移、自愿和平并合（美并德州、普并德邦、撒丁并意邦等）与有机国号宣告
	var amb: Dictionary = _AI_STRATEGIC_AMBITIONS.get(p, {})
	if not amb.is_empty() and wk >= int(amb.get("start_week", 0)):
		for ally_c in Array(amb.get("allies", [])):
			var ac: String = str(ally_c)
			if ac != p and sim.countries.has(ac) and not sim.is_country_extinct(ac):
				var cur_r: int = int(sim.relations.get(ac, 0))
				if cur_r < 65:
					sim.relations[ac] = mini(65, cur_r + 4)
		for riv_c in Array(amb.get("rivals", [])):
			var rc: String = str(riv_c)
			if rc == p or not sim.countries.has(rc) or sim.is_country_extinct(rc):
				continue
			var has_dispute: bool = _ai_holds_desired_state(sim, p, rc)
			if p == "PRU" and rc == "AUS":
				has_dispute = str(pm.get("name", "")) != "北德意志邦联" and str(pm.get("name", "")) != "德意志帝国"
			elif p == "PRU" and rc == "FRA":
				has_dispute = (str(pm.get("name", "")) == "北德意志邦联") and _ai_holds_desired_state(sim, p, rc)
			elif p == "RUS" and rc == "TUR":
				has_dispute = wk >= 520
			elif p == "RUS" and rc == "PER":
				has_dispute = wk >= 312
			elif p == "RUS" and rc == "CHI":
				has_dispute = has_dispute and wk >= 572 and not bool(sim.countries["CHI"].get("recognized", false))
			elif p == "RUS" and rc in ["KHI", "KOK", "BUK"]:
				has_dispute = wk >= 208
			elif p == "TUR" and rc == "GRE":
				has_dispute = wk >= 312
			if has_dispute and int(sim.truces.get(rc, 0)) <= 0:
				var cur_rv: int = int(sim.relations.get(rc, 0))
				if cur_rv > -80:
					sim.relations[rc] = maxi(-80, cur_rv - 8)

		var minors: Array = Array(amb.get("union_minors", [])).duplicate()
		if p == "PRU" and str(pm.get("name", "")) in ["北德意志邦联", "德意志帝国"]:
			minors.append_array(Array(amb.get("late_union_minors", [])))
		if p == "JAP" and not sim.is_recognized():
			minors.clear()
		var merged_q := 0
		for m_v in minors:
			var m_cid: String = str(m_v)
			if m_cid == p or not sim.countries.has(m_cid) or sim.is_country_extinct(m_cid):
				continue
			var mr: int = int(sim.relations.get(m_cid, 0))
			if mr < 60:
				sim.relations[m_cid] = mini(60, mr + 5)
				mr = int(sim.relations[m_cid])
			var min_rel_gate: int = 25 if p in ["USA", "JAP"] else 35
			if merged_q >= 2 or mr < min_rel_gate or _has_rival_protector(sim, p, m_cid):
				continue
			var is_linked: bool = adj.get(p, {}).has(m_cid)
			if not is_linked and p in ["SAR", "JAP", "USA"]:
				var p_coast := false; var m_coast := false
				for rid_u in sim.owners:
					var ow_u: String = str(sim.owners[rid_u])
					if ow_u == p and bool(sim.regions_meta.get(str(rid_u), {}).get("coastal", false)): p_coast = true
					elif ow_u == m_cid and bool(sim.regions_meta.get(str(rid_u), {}).get("coastal", false)): m_coast = true
					if p_coast and m_coast: break
				is_linked = p_coast and m_coast
			if not is_linked:
				continue
			var hg: float = float(sim.gdp) / 1000000.0
			var mg: float = maxf(0.2, float(sim.countries[m_cid].get("gdp", 0.5)))
			var hp: float = ai_power(sim, p)
			var mp: float = maxf(1.0, ai_power(sim, m_cid))
			if hg < mg * 1.8 or hp < mp * 1.4:
				continue
			var accept_p: float = clampf(0.14 + float(mr - min_rel_gate) * 0.006 + clampf((hg / mg - 2.0) * 0.025, 0.0, 0.16), 0.10, 0.45)
			if randf() < accept_p:
				var m_rids: Array = []
				for rid_m in sim.owners.keys():
					if str(sim.owners[rid_m]) == m_cid:
						m_rids.append(str(rid_m))
				if not m_rids.is_empty() and sim.transfer_regions(m_rids, p) > 0:
					merged_q += 1
					sim.log_entry("外交整合", "%s与%s达成联邦并合协议，共同并入统一版图。" % [sim.country_name(p), sim.country_name(m_cid)])

	# 有机国号宣告（观察者模式与 AI 统一口径）
	if p == "PRU":
		var pr_st: int = _ai_owned_state_count(sim, "PRU")
		if pr_st >= 28 and str(pm.get("name", "")) not in ["北德意志邦联", "德意志帝国"]:
			pm["name"] = "北德意志邦联"
			sim.world_state_rev += 1
			sim.log_entry("北德意志邦联成立", "普鲁士在德意志诸邦中确立主导地位，组建北德意志邦联。")
		var has_sg: bool = _country_owns_state(sim, "PRU", "STATE_BAVARIA") or _country_owns_state(sim, "PRU", "STATE_WURTTEMBERG") or _country_owns_state(sim, "PRU", "STATE_BADEN")
		if pr_st >= 40 and has_sg and str(pm.get("name", "")) != "德意志帝国":
			pm["name"] = "德意志帝国"
			sim.world_state_rev += 1
			sim.log_entry("德意志帝国宣告成立", "南北德意志诸邦汇入统一帝国，中欧地缘格局迎来巨变。")
	elif p == "SAR" and _ai_owned_state_count(sim, "SAR") >= 9 and str(pm.get("name", "")) != "意大利王国":
		pm["name"] = "意大利王国"
		sim.world_state_rev += 1
		sim.log_entry("意大利王国宣告成立", "撒丁-皮埃蒙特整合亚平宁多国，宣告建立统一的意大利王国。")
	elif p == "JAP" and wk >= 1248 and not sim.is_recognized() and float(sim.gdp) / 1000000.0 >= 13.0:
		if randf() < clampf(0.08 + float(wk - 1248) / 2600.0, 0.08, 0.35):
			pm["name"] = "大日本帝国"
			pm["recognized"] = true
			sim.world_state_rev += 1
			sim.log_entry("日本维新近代化", "日本完成政体与军制改革，跻身受承认近代列强。")

	# 2) 有机边境摩擦（与 AI 同口径）
	var p_iso: bool = _is_isolationist_unrec(sim, p)
	if wk >= 26 and p_inf < 42.0 and not p_iso:
		var pa_obs: float = _ai_theater_power(sim, p, true)
		if pa_obs >= 25.0:
			var worst_nb_p := ""
			var worst_sc_p := -1e9
			for nb_pv in adj.get(p, {}):
				var nb_p: String = str(nb_pv)
				if not sim.countries.has(nb_p) or sim.is_country_extinct(nb_p):
					continue
				var nbm_p: Dictionary = sim.countries[nb_p]
				if bool(nbm_p.get("decentralized", false)):
					continue
				if str(nbm_p.get("subject_of", "")) == p or str(pm.get("subject_of", "")) == nb_p:
					continue
				if int(sim.truces.get(nb_p, 0)) > 0 or ai_has_pact(sim, p, nb_p, ["alliance", "defensive_pact", "trade_pact", "guarantee_independence"]):
					continue
				var rel_p: int = int(sim.relations.get(nb_p, 0))
				var pb_p: float = _ai_theater_power(sim, nb_p, true)
				var weak_u: bool = (not sim.is_recognized(nb_p) and float(nbm_p.get("population", 0.0)) < 50.0 and pa_obs >= pb_p * 1.65 and rel_p <= 0)
				var host_u: bool = (rel_p <= -15 and pa_obs >= pb_p * 1.25)
				if weak_u or host_u:
					var fsc_p: float = float(-rel_p) + (20.0 if weak_u else 0.0) + minf(pa_obs / maxf(pb_p, 1.0), 4.0) * 5.0
					if fsc_p > worst_sc_p:
						worst_sc_p = fsc_p
						worst_nb_p = nb_p
			if worst_nb_p != "":
				var cur_fp: int = int(sim.relations.get(worst_nb_p, 0))
				if cur_fp > -70:
					sim.relations[worst_nb_p] = maxi(-70, cur_fp - 6)

	# 3) 自主缔约与宣战评估（完全复用与 AI 相同的候选集合、实力/联盟比与恶名门槛）
	var cands_p: Dictionary = {}
	for nb_v in adj.get(p, {}):
		cands_p[str(nb_v)] = true
	for r_v in sim.rivals:
		cands_p[str(r_v)] = true
	for des_rid in ai_desired_states(sim, p):
		var dow: String = str(sim.owners.get(str(des_rid), ""))
		if dow != "" and dow != p:
			cands_p[dow] = true
	if not amb.is_empty() and wk >= int(amb.get("start_week", 0)):
		for sr_v in Array(amb.get("rivals", [])):
			if str(sr_v) != "" and str(sr_v) != p:
				cands_p[str(sr_v)] = true
		for al_v in Array(amb.get("allies", [])):
			if str(al_v) != "" and str(al_v) != p:
				cands_p[str(al_v)] = true

	var best_war := ""
	var best_goal := ""
	var best_wg_p := "conquer"
	var best_war_sc := -1e9
	var best_pact_b := ""
	var best_pact_kind := ""
	var best_pact_sc := -1e9
	var best_imp_p := ""
	var best_imp_sc := -1e9
	var p_tier: String = str(country_rank_info(sim, p).get("tier", ""))
	var p_is_great: bool = (p_tier == "great")
	var can_start_war: bool = sim.conflict.state.is_empty() and sim.bankruptcy_weeks <= 0 and float(sim.treasury) > -float(sim.credit_limit) * 0.25 and (str(pm.get("subject_of", "")) == "" or p in ["BIC", "DEI"])

	# ── 观察者全面外交工具箱：宿敌维护、势力集团组建与扩容、附庸整合管理 ──
	var p_pow: float = ai_power(sim, p)
	for rv_p in sim.rivals.duplicate():
		var rvs_p: String = str(rv_p)
		if not sim.countries.has(rvs_p) or sim.is_country_extinct(rvs_p) or str(sim.countries[rvs_p].get("subject_of", "")) != "" or int(sim.relations.get(rvs_p, 0)) >= 5 or ai_power(sim, rvs_p) < p_pow * 0.22:
			sim.rivals.erase(rvs_p)
	if p_is_great and sim.power_bloc.is_empty() and float(sim.influence) >= 45.0 and wk >= 52:
		var bloc_id_p: String = "trade_league" if p in ["GBR", "USA", "NED"] else ("military_treaty" if p in ["PRU", "FRA"] else "sovereign_empire")
		create_power_bloc(sim, bloc_id_p)
	if not sim.power_bloc.is_empty() and float(sim.influence) >= 25.0:
		for m_cand in cands_p:
			var mc: String = str(m_cand)
			if mc == p or not sim.countries.has(mc) or sim.is_country_extinct(mc) or bool(sim.countries[mc].get("decentralized", false)):
				continue
			if mc in Array(sim.power_bloc.get("members", [])):
				continue
			if int(sim.relations.get(mc, 0)) >= 25 and not (mc in sim.rivals) and str(country_rank_info(sim, mc).get("tier", "")) != "great":
				if float(sim.country_leverage.get(mc, 0.0)) < 60.0:
					build_leverage(sim, mc)
				else:
					invite_to_bloc(sim, mc)
				break
	if wk >= 260 and p_inf < 35.0 and sim.conflict.state.is_empty():
		for sub_p in subject_ids(sim, p):
			var sub_rel: int = int(sim.relations.get(sub_p, 0))
			if sub_rel >= 60 and p_pow >= ai_power(sim, sub_p) * 3.0:
				var st_tier: int = subject_tier(sim, sub_p)
				if st_tier >= 2 and float(sim.influence) >= 25.0 and randf() < 0.12:
					change_subject_autonomy(sim, sub_p, -1)
					break
				elif st_tier <= 1 and wk >= 520 and sub_rel >= 72 and _ai_owned_state_count(sim, sub_p) <= 2 and float(sim.influence) >= 30.0 and randf() < 0.08:
					annex_subject(sim, sub_p)
					break

	for b_v in cands_p:
		var b: String = str(b_v)
		if b == p or not sim.countries.has(b) or sim.is_country_extinct(b):
			continue
		var bm: Dictionary = sim.countries[b]
		if bool(bm.get("decentralized", false)):
			continue
		if str(bm.get("subject_of", "")) == p or str(pm.get("subject_of", "")) == b:
			continue
		var rel_pb: int = int(sim.relations.get(b, 0))
		var b_inf: float = ai_infamy(sim, b)
		var is_land_nb: bool = adj.get(p, {}).has(b)
		var pa_eff: float = _ai_theater_power(sim, p, is_land_nb)
		var pb: float = _ai_theater_power(sim, b, is_land_nb)
		var truce: int = int(sim.truces.get(b, 0))
		var ai_pariah: bool = (p_is_great and b_inf >= 50.0)
		var strategic_desire: bool = _ai_holds_desired_state(sim, p, b)
		var huge_unrec: bool = (not sim.is_recognized(b) and float(bm.get("population", 0.0)) >= 60.0 and not strategic_desire)
		var war_rel_gate: int = -20 if ai_pariah else (-30 if strategic_desire else (-85 if huge_unrec else AI_WAR_REL_THRESHOLD))
		var war_pow_gate: float = 1.05 if ai_pariah else (1.08 if strategic_desire else AI_WAR_POWER_RATIO)
		var war_inf_cap: float = 25.0 if huge_unrec else (68.0 if ai_pariah else (55.0 if strategic_desire else 42.0))
		if not p_iso and can_start_war and truce <= 0 and rel_pb <= war_rel_gate and pa_eff >= pb * war_pow_gate and p_inf < war_inf_cap and not _play_involves(sim, b):
			var def_coal: float = pb
			var suz_bp: String = str(bm.get("subject_of", ""))
			if suz_bp != "" and suz_bp != p and sim.countries.has(suz_bp) and not sim.is_country_extinct(suz_bp):
				def_coal += _ai_theater_power(sim, suz_bp, is_land_nb) * 0.75
				var suz_bp2: String = str(sim.countries[suz_bp].get("subject_of", ""))
				if suz_bp2 != "" and suz_bp2 != p and suz_bp2 != suz_bp and sim.countries.has(suz_bp2) and not sim.is_country_extinct(suz_bp2):
					def_coal += _ai_theater_power(sim, suz_bp2, is_land_nb) * 0.55
			var def_cnt := 0
			for ally_v in _pact_partners(sim, b, ["defensive_pact", "alliance", "guarantee_independence"]):
				var ally: String = str(ally_v)
				if ally == p or def_cnt >= 2:
					continue
				var ally_p: float = _ai_theater_power(sim, ally, is_land_nb)
				if ai_relation(sim, ally, p) < 25 and ally_p > 5.0 and not (ally in sim.alliances):
					def_coal += ally_p * 0.50
					def_cnt += 1
			var att_coal: float = pa_eff
			for al_p in sim.alliances:
				var als: String = str(al_p)
				if als != b and ai_relation(sim, als, b) < 20:
					att_coal += _ai_theater_power(sim, als, is_land_nb) * 0.45
			var is_om_p: bool = p_is_great and float(sim.navy) >= 18.0 and not sim.is_recognized(b) and ("isolationism" in Array(bm.get("laws", [])))
			var can_naval: bool = (float(sim.navy) >= 16.0) and (strategic_desire or is_om_p or (not sim.is_recognized(b) and pa_eff >= pb * 1.45))
			if att_coal >= def_coal * war_pow_gate and (is_land_nb or can_naval):
				var goal: String = _border_goal(sim, p, b)
				var wg_p: String = _choose_ai_wargoal(sim, p, b, goal, is_land_nb, strategic_desire, pa_eff, pb, ai_pariah)
				if goal != "" or wg_p in ["open_market", "humiliate", "vassalize"]:
					if goal == "":
						goal = _primary_region_for_war(sim, b)
					var g_pop: float = float(sim.regions_meta.get(goal, {}).get("population", 0.5))
					var est_inf: float = 5.0 if wg_p in ["open_market", "humiliate"] else (7.0 if wg_p == "vassalize" else ((6.0 + clampf(g_pop * 0.4, 0.0, 8.0)) if strategic_desire else (8.0 + clampf(g_pop * 1.4, 0.0, 24.0))))
					if ai_pariah or (p_inf + est_inf <= (72.0 if strategic_desire else 58.0)):
						var sc: float = float(-rel_pb) * 2.0 + minf(att_coal / maxf(def_coal, 1.0), 5.0) * 10.0 + (35.0 if ai_pariah else 0.0) + (30.0 if strategic_desire else 0.0) - (0.0 if ai_pariah else p_inf * 0.65)
						if sc > best_war_sc:
							best_war_sc = sc
							best_war = b
							best_goal = goal
							best_wg_p = wg_p
		# 宿敌、禁运与解禁、友好改善、投资权、独立保障与自主缔约评估
		if rel_pb <= -40 and str(bm.get("subject_of", "")) == "" and not (b in sim.rivals) and sim.rivals.size() < 3 and pb >= p_pow * 0.55 and pb <= p_pow * 1.7:
			sim.rivals.append(b)
		if (p_is_great or p_tier == "major") and float(sim.influence) >= 15.0:
			if ((b in sim.rivals) and rel_pb <= -50) or b_inf >= 55.0:
				if not (b in sim.embargoes) and sim.embargoes.size() < 3 and not (b in sim.trade_pacts) and not (b in sim.alliances):
					sign_treaty(sim, b, "embargo")
			elif (b in sim.embargoes) and (rel_pb >= -10 or truce > 0) and b_inf < 40.0:
				sign_treaty(sim, b, "embargo")
		if not (b in sim.rivals) and b_inf < 45.0 and not strategic_desire and rel_pb >= 5 and rel_pb < 75 and not (b in sim.embargoes):
			var isc_p: float = float(rel_pb) + (20.0 if (b in sim.trade_pacts or b in sim.defensive_pacts or b in sim.alliances) else 0.0) + (15.0 if is_land_nb else 0.0)
			if isc_p > best_imp_sc:
				best_imp_sc = isc_p
				best_imp_p = b
		var pair_inf: float = maxf(p_inf, b_inf)
		if truce <= 0 and not (b in sim.rivals) and pair_inf < 75.0 and float(sim.influence) >= 20.0:
			var kind := ""
			var ksc: float = float(rel_pb) * 2.0 - pair_inf * 0.85
			if (b in sim.defensive_pacts) and not (b in sim.alliances) and rel_pb >= 60 and pair_inf < 25.0 and sim.alliances.size() < 2:
				kind = "alliance"
				ksc += 40.0
			elif not (b in sim.trade_pacts) and not (b in sim.defensive_pacts) and not (b in sim.alliances):
				if rel_pb >= 35 and pair_inf < 50.0 and sim.defensive_pacts.size() < 3:
					kind = "defensive_pact"
				elif rel_pb >= 15 and sim.trade_pacts.size() < 4:
					kind = "trade_pact"
			elif p_is_great and rel_pb >= 25 and not (b in sim.investment_rights) and sim.investment_rights.size() < 3 and not ("isolationism" in Array(bm.get("laws", []))):
				kind = "investment_rights"
				ksc -= 10.0
			elif p_is_great and rel_pb >= 35 and str(bm.get("subject_of", "")) == "" and pb < p_pow * 0.55 and not (b in sim.guarantees) and sim.guarantees.size() < 2 and b_inf < 25.0:
				kind = "guarantee_independence"
				ksc -= 15.0
			elif p_is_great and float(sim.treasury) > 160000.0 and rel_pb >= 20 and str(bm.get("subject_of", "")) == "" and pb < p_pow * 0.55 and not (b in sim.bankrolls) and sim.bankrolls.size() < 1:
				kind = "bankroll"
				ksc -= 20.0
			if kind != "" and ksc > best_pact_sc:
				best_pact_sc = ksc
				best_pact_b = b
				best_pact_kind = kind

	if best_imp_p != "":
		sim.relations[best_imp_p] = mini(80, int(sim.relations.get(best_imp_p, 0)) + 4)
	if best_pact_b != "":
		if best_pact_kind in ["investment_rights", "guarantee_independence", "bankroll"]:
			sign_treaty(sim, best_pact_b, best_pact_kind)
		else:
			_apply_player_pact(sim, best_pact_b, best_pact_kind)
	if best_war != "" and best_goal != "":
		var mapped_wg: String = "reparations" if best_wg_p == "humiliate" else best_wg_p
		if sim.start_play(best_war, best_goal, mapped_wg):
			# 若对目标国存在多处连贯战略诉求州（如美国昭昭天命对墨），同步追加次要割地目标，与 AI 战略和约一致
			var des_p: Array = ai_desired_states(sim, p)
			if mapped_wg == "conquer" and not des_p.is_empty():
				var extra_cap: int = 5 if (p == "USA" and best_war == "MEX") else 2
				var added_extra := 0
				for dr_v in des_p:
					if added_extra >= extra_cap:
						break
					var dr_s: String = str(dr_v)
					if dr_s != best_goal and str(sim.owners.get(dr_s, "")) == best_war:
						sim.play_wargoals.append({"type": "conquer", "region": dr_s, "primary": false})
						added_extra += 1


static func _tick_ai_colonies(sim, frac: float) -> void:
	var annex: Array = []
	var by_region: Dictionary = {}
	# 预收集每个殖民地块的竞争格局（不回退已有进度，仅按竞争强弱调制推进速率）
	var pre_best_score: Dictionary = {}
	var pre_competitor_cnt: Dictionary = {}
	for pr_v in sim.colonies.keys():
		var pr_s: String = str(pr_v)
		var p_sc0: float = ai_power(sim, sim.player) * 0.4 + float(sim.colonies[pr_v]) * 0.6
		pre_best_score[pr_s] = p_sc0
		pre_competitor_cnt[pr_s] = 1
	var active_col_cids: Array = []
	for cid_p0 in sim.ai_ledgers.keys():
		var cid0: String = str(cid_p0)
		var cols0: Dictionary = _diplo_view(sim, cid0).get("colonies", {})
		if cols0.is_empty():
			continue
		active_col_cids.append(cid0)
		var p_ai0: float = ai_power(sim, cid0) * 0.4
		for rid0_v in cols0.keys():
			var rid0: String = str(rid0_v)
			var sc0: float = p_ai0 + float(cols0[rid0_v]) * 0.6
			pre_best_score[rid0] = maxf(float(pre_best_score.get(rid0, 0.0)), sc0)
			pre_competitor_cnt[rid0] = int(pre_competitor_cnt.get(rid0, 0)) + 1

	for cid_v in active_col_cids:
		var cid: String = str(cid_v)
		var d: Dictionary = _diplo_view(sim, cid)
		var cols: Dictionary = d.get("colonies", {})
		if cols.is_empty():
			continue
		var origins_d: Dictionary = d.get("colony_origins", {})
		var cm: Dictionary = sim.countries.get(cid, {})
		var techs: Array = cm.get("tech", [])
		var era_mult: float = (1.25 if ("civilizing_mission" in techs) else 1.0) * (1.18 if sim.week >= 2080 else 1.0)
		var col_split: float = 1.0 + maxf(0.0, float(cols.size() - 1)) * 0.65
		var base_speed: float = (0.11 + minf(float(cm.get("navy", 0)), 120.0) * 0.0014 + minf(sqrt(maxf(0.2, float(cm.get("gdp", 1.0)))) * 0.024, 0.16)) * era_mult / col_split
		var stale: Array = []
		for rid_v in cols.keys():
			var rid: String = str(rid_v)
			var owner: String = str(sim.owners.get(rid, ""))
			if is_region_colonized(sim, rid) or not region_claim_allows(sim, rid, cid) or not is_colonizable_owner(sim, owner) or ProvinceAtlas.is_fully_impassable(rid):
				stale.append(rid)
				continue
			if not origins_d.has(rid):
				origins_d[rid] = _colony_origin_geo(sim, rid, cid)
			var rmeta_c: Dictionary = sim.regions_meta.get(rid, {})
			var is_land_adj_c: bool = false
			for nb_c in rmeta_c.get("neighbors", []):
				if str(sim.owners.get(str(nb_c), "")) == cid:
					is_land_adj_c = true
					break
			var speed: float = base_speed + ((0.13 * era_mult / col_split) if is_land_adj_c else 0.0)
			var m_tier: int = region_malaria_tier(sim, rid)
			var m_mult: float = 1.0
			if m_tier == 1:
				if "malaria_prevention" in techs:
					m_mult = 1.0
				elif "quinine" in techs:
					m_mult = 0.72
				else:
					m_mult = 0.14
			elif m_tier == 2:
				if "malaria_prevention" in techs:
					m_mult = 0.92
				elif "quinine" in techs:
					m_mult = 0.28
				else:
					m_mult = 0.05
			elif _is_africa_interior(rmeta_c) and not ("quinine" in techs) and not ("malaria_prevention" in techs) and sim.week < 1560:
				m_mult = 0.16
			var climate_mult_c: float = _colony_climate_mult(rmeta_c)
			# 竞争与施压仅放缓增速，绝不倒扣已有殖民进度（彻底消除地块反复拓殖回退）
			var my_score: float = ai_power(sim, cid) * 0.4 + float(cols[rid]) * 0.6
			var comp_damp: float = 1.0
			if int(pre_competitor_cnt.get(rid, 1)) >= 2:
				if my_score < float(pre_best_score.get(rid, my_score)) - 0.01:
					comp_damp = 0.20 if sim.colonies.has(rid) else 0.24
				else:
					comp_damp = 0.88
			var press_damp: float = 0.25 if sim.colonial_pressure.has(rid) else 1.0
			var ai_speed: float = speed * climate_mult_c * comp_damp * press_damp
			var old_pct_ai: float = float(cols[rid])
			var new_pct_ai: float = maxf(old_pct_ai, old_pct_ai + ai_speed * m_mult * frac)
			cols[rid] = new_pct_ai
			var tot_pa_step: int = colony_province_count(sim.regions_meta.get(rid, {}), rid)
			if tot_pa_step > 1 and int(floor(old_pct_ai / 100.0 * float(tot_pa_step))) != int(floor(new_pct_ai / 100.0 * float(tot_pa_step))):
				sim.topology_rev += 1
				sim.world_state_rev += 1
			var entry: Dictionary = {"cid": cid, "progress": new_pct_ai, "score": my_score}
			var lst: Array = by_region.get(rid, [])
			lst.append(entry)
			by_region[rid] = lst
			if new_pct_ai >= 100.0:
				annex.append([cid, rid])
		for rid_s in stale:
			cols.erase(rid_s)
			origins_d.erase(rid_s)
		if not origins_d.is_empty():
			d["colony_origins"] = origins_d

	for pair_v in annex:
		var pair: Array = pair_v
		var cid_a: String = str(pair[0])
		var rid_a: String = str(pair[1])
		var owner_a: String = str(sim.owners.get(rid_a, ""))
		if is_region_colonized(sim, rid_a) or not region_claim_allows(sim, rid_a, cid_a) or not is_colonizable_owner(sim, owner_a):
			continue
		var had_player_colony: bool = sim.colonies.has(rid_a)
		var rmeta_a: Dictionary = sim.regions_meta.get(rid_a, {})
		# 若有竞争列强已在大型边疆州站稳 >=30% 既有拓殖面积，完结时按实际份额分治拆州（双方均保留既有扩张地块，不清空已占领土）
		var runner_cid := ""
		var runner_pct := 0.0
		var tot_p_a: int = colony_province_count(rmeta_a, rid_a)
		if tot_p_a >= 8:
			if had_player_colony and float(sim.colonies.get(rid_a, 0.0)) >= 30.0:
				runner_cid = str(sim.player)
				runner_pct = float(sim.colonies.get(rid_a, 0.0))
			for e_r in by_region.get(rid_a, []):
				var rc_id: String = str((e_r as Dictionary).get("cid", ""))
				var rc_p: float = float((e_r as Dictionary).get("progress", 0.0))
				if rc_id != cid_a and rc_p >= 30.0 and rc_p > runner_pct:
					runner_cid = rc_id
					runner_pct = rc_p
		sim.colony_states.erase(rid_a)
		if not sim.transfer_region(rid_a, cid_a):
			continue
		mark_region_colonized(sim, rid_a, cid_a)
		# AI 殖民完成计入真实领土、人口、建筑与威望扩张（与军事征服同口径）
		_transfer_ai_econ_share(sim, [rid_a], owner_a, cid_a)
		if sim.countries.has(cid_a):
			var cm_a: Dictionary = sim.countries[cid_a]
			var r_pop_a: float = maxf(0.03, float(rmeta_a.get("population", 0.15)))
			cm_a["blds"] = float(cm_a.get("blds", 1.0)) + maxf(0.8, r_pop_a * 2.2)
			cm_a["prestige"] = float(cm_a.get("prestige", 10.0)) + 1.5
		if runner_cid != "" and runner_cid != cid_a and sim.owners.has(rid_a):
			var split_ratio: float = clampf(runner_pct / (100.0 + runner_pct), 0.25, 0.45)
			var carved_rid: String = sim.split_region(rid_a, runner_cid, country_short_name(sim, runner_cid), "ew", split_ratio)
			if carved_rid != "":
				mark_region_colonized(sim, carved_rid, runner_cid)
				if runner_cid == sim.player:
					sim.prestige_bonus += 1.0
					sim.colonial_states[carved_rid] = 156
				elif sim.countries.has(runner_cid):
					sim.countries[runner_cid]["prestige"] = float(sim.countries[runner_cid].get("prestige", 10.0)) + 1.0
		sim.colonies.erase(rid_a)
		# 清掉所有 AI 对该地块的账本条目，避免失败方下周继续推进同一块地。
		for led_v in sim.ai_ledgers.values():
			if led_v is Dictionary:
				var d_all: Dictionary = (led_v as Dictionary).get("diplo", {})
				if d_all.has("colonies"):
					(d_all["colonies"] as Dictionary).erase(rid_a)
				if d_all.has("colony_origins"):
					(d_all["colony_origins"] as Dictionary).erase(rid_a)
		if runner_cid != "":
			sim.log_entry("边疆殖民分治", "%s与%s完成%s边疆拓殖并按实控区域划界并入版图（领土扩张）。" % [sim.country_name(cid_a), sim.country_name(runner_cid), str(rmeta_a.get("name", rid_a))])
		elif had_player_colony:
			sim.log_entry("殖民竞争失败", "%s抢先完成对%s的殖民整合，我方据点被排挤出局。" % [sim.country_name(cid_a), str(rmeta_a.get("name", rid_a))])
		else:
			sim.log_entry("AI殖民完成", "%s已将%s并入其殖民版图（领土扩张）。" % [sim.country_name(cid_a), str(rmeta_a.get("name", rid_a))])


static func _tick_subject_rebellion(sim) -> void:
	var suz_power: float = float(sim.prestige + sim.army + sim.navy)
	for sub_v in subject_ids(sim):
		var sub: String = str(sub_v)
		var led: Dictionary = sim.ai_ledger(sub)
		if led.is_empty():
			continue
		if not led.has("diplo"):
			led["diplo"] = {}
		var d: Dictionary = led["diplo"]
		var prev: float = float(d.get("suz_power_prev", suz_power))
		var decline: bool = prev > 0.0 and suz_power < prev * 0.90
		d["suz_power_prev"] = suz_power
		var ld: float = float(sim.subject_liberty_desire.get(sub, 35.0))
		var last: int = int(d.get("rebel_week", -1000))
		if sim.week - last < 26:
			continue
		var tier: int = subject_tier(sim, sub)
		var rel: int = int(sim.relations.get(sub, 0))
		if ld >= 90.0 and (decline or sim.infamy >= 75.0):
			# 极端独立倾向：脱离宗主，守恒由 ai_pay/账本自然保持。
			var prev_name: String = sim.country_name(sub)
			sim.countries[sub]["subject_of"] = ""
			sim.countries[sub]["subject_type"] = ""
			sim.subject_autonomy.erase(sub)
			sim.subject_liberty_desire.erase(sub)
			sim.world_state_rev += 1
			sync_dynamic_country_names(sim)
			if not sim.power_bloc.is_empty():
				var members: Array = sim.power_bloc.get("members", [])
				members.erase(sub)
				sim.power_bloc["members"] = members
			sim.truces[sub] = AI_TRUCE_WEEKS
			d["rebel_week"] = sim.week
			sim.log_entry("属国独立", "%s独立倾向突破临界，趁宗主实力衰退正式脱离宗藩体系！双方进入%d周停战。" % [prev_name, AI_TRUCE_WEEKS])
		elif ld >= 70.0 and (decline or sim.infamy >= 50.0) and tier > 0:
			# 独立倾向事件：提高自治（向保护国层级），降低上贡率。
			var nxt: int = tier - 1
			sim.subject_autonomy[sub] = nxt
			sim.countries[sub]["subject_type"] = subject_type_for_tier(nxt)
			sim.subject_liberty_desire[sub] = maxf(0.0, ld - 6.0)
			sim.relations[sub] = maxi(-100, rel - 8)
			sim.world_state_rev += 1
			d["rebel_week"] = sim.week
			sim.log_entry("独立倾向高涨", "%s爆发独立请愿运动，被迫授予更高自治地位（%s），岁贡随之削减。" % [sim.country_name(sub), subject_type_name(subject_type_for_tier(nxt))])
		elif ld <= 15.0 and rel >= 40 and tier < 3:
			# 忠诚整合：向附属国层级收紧，提高上贡率。
			var nxt2: int = tier + 1
			sim.subject_autonomy[sub] = nxt2
			sim.countries[sub]["subject_type"] = subject_type_for_tier(nxt2)
			sim.subject_liberty_desire[sub] = minf(100.0, ld + 6.0)
			sim.relations[sub] = mini(100, rel + 6)
			sim.world_state_rev += 1
			d["rebel_week"] = sim.week
			sim.log_entry("属国忠诚整合", "%s忠诚稳固，宗藩关系收紧为『%s』，岁贡与一体化程度上升。" % [sim.country_name(sub), subject_type_name(subject_type_for_tier(nxt2))])


# ══════════════════════════════════════════════════════════════════════
# Delegated Sub-Engine Bridges (Colonization / Journal / Treaty Workbench)
# ══════════════════════════════════════════════════════════════════════

const RANKING_METRICS := TreatyWorkbenchEngine.RANKING_METRICS

static func _map_lat_to_real_lat(map_lat: float) -> float: return ColonizationEngine._map_lat_to_real_lat(map_lat)
static func region_malaria_tier(sim, region_id: String) -> int: return ColonizationEngine.region_malaria_tier(sim, region_id)
static func _is_africa_interior(rmeta: Dictionary) -> bool: return ColonizationEngine._is_africa_interior(rmeta)
static func _is_sub_saharan_malaria_zone(rmeta: Dictionary) -> bool: return ColonizationEngine._is_sub_saharan_malaria_zone(rmeta)
static func colonial_competitors(sim, rid: String) -> Array: return ColonizationEngine.colonial_competitors(sim, rid)
static func _colony_market_access(sim, rid: String) -> float: return ColonizationEngine._colony_market_access(sim, rid)
static func is_colonizable_owner(sim, cid: String) -> bool: return ColonizationEngine.is_colonizable_owner(sim, cid)
static func is_region_colonized(sim, region_id: String) -> bool: return ColonizationEngine.is_region_colonized(sim, region_id)
static func mark_region_colonized(sim, region_id: String, cid: String) -> void: ColonizationEngine.mark_region_colonized(sim, region_id, cid)
static func region_claims(sim, region_id: String) -> Array: return ColonizationEngine.region_claims(sim, region_id)
static func region_claim_allows(sim, region_id: String, cid: String = "") -> bool: return ColonizationEngine.region_claim_allows(sim, region_id, cid)
static func region_claim_names(sim, region_id: String) -> String: return ColonizationEngine.region_claim_names(sim, region_id)
static func colony_province_count(rmeta: Dictionary, region_id: String = "") -> int: return ColonizationEngine.colony_province_count(rmeta, region_id)
static func _colony_origin_geo(sim, region_id: String, cid: String = "") -> Array: return ColonizationEngine._colony_origin_geo(sim, region_id, cid)
static func _colony_climate_mult(rmeta: Dictionary) -> float: return ColonizationEngine._colony_climate_mult(rmeta)
static func state_parent_id(sim, region_id: String) -> String: return ColonizationEngine.state_parent_id(sim, region_id)
static func state_display_name(sim, parent_state_id: String, fallback_rid: String = "") -> String: return ColonizationEngine.state_display_name(sim, parent_state_id, fallback_rid)
static func colonizable_state_siblings(sim, region_id: String, cid: String = "") -> Array[String]: return ColonizationEngine.colonizable_state_siblings(sim, region_id, cid)
static func active_colony_state_siblings(sim, region_id: String) -> Array[String]: return ColonizationEngine.active_colony_state_siblings(sim, region_id)
static func state_colony_summary(sim, region_id: String) -> Dictionary: return ColonizationEngine.state_colony_summary(sim, region_id)
static func active_state_colony_summaries(sim) -> Array[Dictionary]: return ColonizationEngine.active_state_colony_summaries(sim)
static func state_colonization_access(sim, region_id: String, mode_override: String = "", check_interest: bool = true, cid: String = "") -> Dictionary: return ColonizationEngine.state_colonization_access(sim, region_id, mode_override, check_interest, cid)
static func colonial_growth_pool(sim) -> Dictionary: return ColonizationEngine.colonial_growth_pool(sim)
static func region_colonization_access(sim, region_id: String, mode_override: String = "", check_interest: bool = true, cid: String = "") -> Dictionary: return ColonizationEngine.region_colonization_access(sim, region_id, mode_override, check_interest, cid)
static func colonizable_regions(sim) -> Array: return ColonizationEngine.colonizable_regions(sim)
static func colonizable_regions_needing_interest(sim) -> Array: return ColonizationEngine.colonizable_regions_needing_interest(sim)
static func start_colonization(sim, region_id: String) -> bool: return ColonizationEngine.start_colonization(sim, region_id)
static func abandon_colony(sim, region_id: String) -> bool: return ColonizationEngine.abandon_colony(sim, region_id)
static func _finish_colony(sim, rid: String) -> void: ColonizationEngine._finish_colony(sim, rid)
static func press_colonial_claim(sim, rid: String) -> bool: return ColonizationEngine.press_colonial_claim(sim, rid)
static func colonial_congress(sim) -> bool: return ColonizationEngine.colonial_congress(sim)
static func tick_colonies(sim, step_frac: float = 1.0) -> void: ColonizationEngine.tick_colonies(sim, step_frac)

static func enact_decision(sim, decision_id: String) -> bool: return JournalEngine.enact_decision(sim, decision_id)
static func has_claimed_milestone(sim, milestone_id: String) -> bool: return JournalEngine.has_claimed_milestone(sim, milestone_id)
static func milestone_status(sim, milestone_id: String) -> Dictionary: return JournalEngine.milestone_status(sim, milestone_id)
static func check_milestones(sim) -> void: JournalEngine.check_milestones(sim)
static func journal_entry_status(sim, je_id: String) -> Dictionary: return JournalEngine.journal_entry_status(sim, je_id)
static func tick_opium_crisis(sim) -> void: JournalEngine.tick_opium_crisis(sim)

static func world_country_statistics(sim, sort_by: String = "gdp", include_subjects: bool = true, sort_desc: bool = true) -> Dictionary: return TreatyWorkbenchEngine.world_country_statistics(sim, sort_by, include_subjects, sort_desc)
static func treaty_workbench_articles() -> Array: return TreatyWorkbenchEngine.treaty_workbench_articles()
static func get_treaty_article_spec(article_id: String) -> Dictionary: return TreatyWorkbenchEngine.get_treaty_article_spec(article_id)
static func is_treaty_clause_active(sim, target_cid: String, article_id: String) -> bool: return TreatyWorkbenchEngine.is_treaty_clause_active(sim, target_cid, article_id)
static func is_treaty_clause_available(sim, target_cid: String, article_id: String) -> Dictionary: return TreatyWorkbenchEngine.is_treaty_clause_available(sim, target_cid, article_id)
static func treaty_acceptance_probability(score: int) -> float: return TreatyWorkbenchEngine.treaty_acceptance_probability(score)
static func treaty_clause_acceptance(sim, target_cid: String, article_id: String, options: Dictionary = {}) -> int: return TreatyWorkbenchEngine.treaty_clause_acceptance(sim, target_cid, article_id, options)
static func evaluate_treaty_draft(sim, target_cid: String, clauses: Array, options: Dictionary = {}) -> Dictionary: return TreatyWorkbenchEngine.evaluate_treaty_draft(sim, target_cid, clauses, options)
static func ratify_treaty_draft(sim, target_cid: String, clauses: Array, options: Dictionary = {}) -> Dictionary: return TreatyWorkbenchEngine.ratify_treaty_draft(sim, target_cid, clauses, options)
static func world_goods_producers_leaderboard(sim) -> Dictionary: return TreatyWorkbenchEngine.world_goods_producers_leaderboard(sim)
