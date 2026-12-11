extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const Data = preload("res://scripts/game_data.gd")
const CommonEvents = preload("res://scripts/data/common_events.gd")
const Flags = preload("res://scripts/ui/flags.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")
const CANTON := "STATE_GUANGDONG__CHI"

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func fresh(country: String = "CHI"):
	var sim = Simulation.new()
	sim.reset(country)
	return sim

func entry_by_id(entries: Array, id: String) -> Dictionary:
	for entry in entries:
		if entry.id == id:
			return entry.duplicate(true)
	return {}

func _inject(sim, eid: String, partner: String = "") -> void:
	var ev: Dictionary = CommonEvents.get_by_id(eid)
	sim.active_event = {
		"id": eid, "title": str(ev.get("title", "")), "tag": str(ev.get("tag", "")),
		"body": str(ev.get("body", "")).replace("{partner}", sim.country_name(partner)),
		"a": str(ev.get("a", "")), "a_effect": str(ev.get("a_effect", "")),
		"b": str(ev.get("b", "")), "b_effect": str(ev.get("b_effect", "")),
		"partner_cid": partner, "partner_name": sim.country_name(partner) if partner != "" else "",
	}


func test_flavour_events_removed() -> void:
	check(Data.EVENTS.is_empty(), "All flavour events removed from data")
	check(CommonEvents.EVENTS.size() >= 12, "Common event pool is populated (%d events)" % CommonEvents.EVENTS.size())
	for ev in CommonEvents.EVENTS:
		var evd: Dictionary = ev
		check(str(evd.get("cond", "")) != "", "Common event declares a trigger condition: %s" % str(evd.get("id", "")))
		check(str(evd.get("kind_a", "")) != "" and str(evd.get("kind_b", "")) != "", "Common event declares both outcomes: %s" % str(evd.get("id", "")))


func test_common_event_option_a_effects() -> void:
	var sim = fresh("GBR")
	sim.relations["FRA"] = 40
	_inject(sim, "credit_investment_invited", "FRA")
	var rel_before: int = int(sim.relations["FRA"])
	var rights_before: int = sim.investment_rights.size()
	check(sim.choose_event(0), "Common event option A resolves")
	check(sim.investment_rights.size() == rights_before + 1, "Option A grants an investment right")
	check(int(sim.relations["FRA"]) > rel_before, "Option A improves relations with the partner")
	check(sim.active_event.is_empty(), "Event cleared after a valid choice")
	check(sim.event_cooldowns.has("credit_investment_invited"), "Chosen event enters cooldown")


func test_common_event_option_b_and_validation() -> void:
	var sim = fresh("GBR")
	sim.relations["FRA"] = 40
	_inject(sim, "credit_investment_invited", "FRA")
	var rel_before: int = int(sim.relations["FRA"])
	check(sim.choose_event(1), "Common event option B resolves")
	check(int(sim.relations["FRA"]) < rel_before or sim.investment_rights.is_empty(), "Option B withholds the investment right and costs relations")
	_inject(sim, "credit_investment_invited", "FRA")
	var snap: Dictionary = sim.snapshot().duplicate(true)
	check(not sim.choose_event(2) and sim.snapshot() == snap, "Invalid option cannot mutate state")
	sim.active_event = {}
	var snap2: Dictionary = sim.snapshot().duplicate(true)
	check(not sim.choose_event(0) and sim.snapshot() == snap2, "No active event cannot mutate state")


func test_common_event_conditions_and_partners() -> void:
	var sim = fresh("GBR")
	sim.bond_debt = 0.0
	sim.credit_limit = 300000.0
	sim.treasury = 100000.0
	check(CommonEvents.credit_quality(sim) > 0.9, "Credit quality reflects the debt ratio")
	sim.credit_top_weeks = 52
	var ev: Dictionary = CommonEvents.get_by_id("credit_investment_invited")
	var friendly: Array = CommonEvents._friendly_candidates(sim)
	check(CommonEvents.cond_ok(sim, ev) == (not friendly.is_empty()), "Credit event only fires with a friendly neighbour")
	sim.credit_top_weeks = 0
	check(not CommonEvents.cond_ok(sim, ev), "Credit event needs roughly a year at top credit")
	# 冷门条件不应误触发
	var harvest: Dictionary = CommonEvents.get_by_id("harvest_windfall")
	sim.week = 20
	var expected_harvest: bool = sim.agricultural_yield_factor(sim.capital_region()) >= 1.10
	check(CommonEvents.cond_ok(sim, harvest) == expected_harvest, "Harvest event follows the seasonal yield factor")


func test_tanzimat_description_matches_four_reforms() -> void:
	var spec: Dictionary = entry_by_id(Data.JOURNAL_ENTRIES, "je_tanzimat")
	check(str(spec.get("desc", "")).contains("至少通过4项改革法律"), "Tanzimat description requires four reforms, not three")
	var sim = fresh("TUR")
	var reform_laws: Array = []
	for law_id in Data.LAWS:
		if int(Data.LAWS[law_id].get("tier", 0)) >= 2:
			reform_laws.append(law_id)
		if reform_laws.size() == 4:
			break
	sim.passed_laws = reform_laws.slice(0, 3)
	sim.buildings[sim.capital_region()]["university"] = 1
	sim.buildings[sim.capital_region()]["rail"] = 1
	var three: Dictionary = sim.journal_entry_status("je_tanzimat")
	check(float(three.ratio) < 1.0 and str(three.progress_text).contains("3/4"), "Three reforms do not complete Tanzimat even with university and railway")
	sim.passed_laws = reform_laws
	var four: Dictionary = sim.journal_entry_status("je_tanzimat")
	check(is_equal_approx(float(four.ratio), 1.0) and str(four.progress_text).contains("4/4"), "Four reforms complete Tanzimat prerequisites without lowering difficulty")

func test_recognition_description_matches_sixty_prestige() -> void:
	var spec: Dictionary = entry_by_id(Data.DECISIONS, "gain_recognition")
	check(str(spec.get("desc", "")).contains("威望>=60"), "Recognition description requires prestige 60, not 35")
	var sim = fresh()
	sim.completed_tech.append("nationalism")
	sim.buildings[sim.capital_region()]["tools"] = 6
	sim.army = 20
	sim.treasury = 100000.0
	sim.authority = 100.0
	for prestige in [35, 59]:
		sim.prestige = prestige
		var before: Dictionary = sim.snapshot().duplicate(true)
		check(not sim.enact_decision("gain_recognition"), "Recognition rejects prestige %d" % prestige)
		check(sim.last_error.contains("威望>=60") and sim.snapshot() == before, "Recognition rejection preserves state and reports the real threshold")
	sim.prestige = 60
	check(sim.enact_decision("gain_recognition"), "Recognition accepts prestige exactly 60 when other requirements are met")
	check(sim.recognized_override and sim.completed_decisions.has("gain_recognition"), "Recognition at 60 is enacted, not just advertised")

func test_russian_american_company_accuracy() -> void:
	var sim = fresh("ALK")
	var meta: Dictionary = sim.countries.get("ALK", {})
	check(sim.country_name("ALK") == "俄美公司" and str(meta.get("name", "")) == "俄美公司", "ALK uses historical Russian-American Company name 俄美公司")
	check(str(meta.get("capital", "")) == "新阿尔汉格尔斯克", "ALK 1836 capital is 新阿尔汉格尔斯克")
	check(str(meta.get("country_type", "")) == "company" and str(meta.get("government", "")) == "特许公司", "ALK is typed as chartered company (特许公司)")
	check(sim.suzerain_id("ALK") == "RUS" and sim.subject_type_id("ALK") == "colony", "ALK starts as Russian colony/chartered company subject")
	check(sim.effective_map_color_owner("ALK") == "RUS", "ALK adopts Russian Empire overlord map color")
	var ak: Dictionary = sim.regions_meta.get("STATE_ALASKA__ALK", {})
	var kuril: Dictionary = sim.regions_meta.get("STATE_SAKHALIN__kurils__ALK", {})
	check(str(ak.get("name", "")) == "阿拉斯加（俄美）", "Alaska RAC split uses 俄美 short tag")
	check(str(kuril.get("name", "")) == "千岛群岛（俄美）", "Kuril Islands RAC split uses 俄美 short tag")
	check(int(sim.buildings.get("STATE_ALASKA__ALK", {}).get("whaling", 0)) >= 1, "Alaska RAC starts with historical whaling station")
	check(str(sim.ruler.get("name", "")).contains("库普列亚诺夫") and str(sim.ruler.get("title", "")) == "公司总办", "ALK starts with Chief Manager Ivan Kupreyanov")
	check(MilitaryEngine.COUNTRY_SEA_PORTS.get("ALK", "") == "san_fran", "ALK maps to Pacific maritime sea node")
	check(Flags._flag_texture("ALK") != null, "ALK Russian-American Company baked flag texture loads cleanly")
	sim.countries["ALK"]["subject_of"] = ""
	sim.recalculate()
	check(sim.country_name("ALK") == "阿拉斯加" and str(sim.countries["ALK"].get("government", "")) == "主权公国", "ALK renames dynamically to 阿拉斯加 upon independence")
	check(str(sim.regions_meta.get("STATE_ALASKA__ALK", {}).get("name", "")) == "阿拉斯加" and str(sim.regions_meta.get("STATE_SAKHALIN__kurils__ALK", {}).get("name", "")) == "千岛群岛（阿拉）", "ALK region names drop （俄美） suffix upon independence")
	check(not ("公司" in str(sim.ruler.get("name", ""))) and str(sim.ruler.get("title", "")) == "国家元首", "ALK ruler title/name switches away from 公司总办 upon independence")
	sim.countries["ALK"]["subject_of"] = "RUS"
	sim.recalculate()
	check(sim.country_name("ALK") == "俄美公司" and str(sim.regions_meta.get("STATE_ALASKA__ALK", {}).get("name", "")) == "阿拉斯加（俄美）", "ALK reverts dynamically to 俄美公司 when chartered under RUS")
	check(str(sim.ruler.get("title", "")) == "公司总办", "ALK restores Company Chief Manager title when chartered under RUS")
	var bic = fresh("BIC")
	bic.countries["BIC"]["subject_of"] = ""
	bic.recalculate()
	check(bic.country_name("BIC") == "印度" and str(bic.regions_meta.get("STATE_WEST_BENGAL__BIC", {}).get("name", "")).contains("（印）"), "BIC generalizes dynamic company->sovereign renaming to 印度")
	var hbc = fresh("HBC")
	check(str(hbc.ruler.get("title", "")) == "公司总督", "Chartered companies without specific historical ruler fallback use 公司总督 title")
	hbc.countries["HBC"]["subject_of"] = ""
	hbc.recalculate()
	check(hbc.country_name("HBC") == "鲁珀特地" and str(hbc.regions_meta.get("STATE_MANITOBA__HBC", {}).get("name", "")).contains("（鲁珀）"), "HBC generalizes dynamic company->sovereign renaming to 鲁珀特地")

func test_static_country_id_references() -> void:
	var DataRef = preload("res://scripts/game_data.gd")
	var MilRef = preload("res://scripts/sim/military_engine.gd")
	var w_countries: Dictionary = DataRef.get_world_meta().countries
	for cid_p in MilRef.COUNTRY_SEA_PORTS.keys():
		check(w_countries.has(str(cid_p)), "M8: COUNTRY_SEA_PORTS entry '%s' exists in world.json" % str(cid_p))
	for cid_c in DataRef.CAPITAL_REGIONS.keys():
		check(w_countries.has(str(cid_c)), "M8: CAPITAL_REGIONS entry '%s' exists in world.json" % str(cid_c))


func test_british_columbia_accuracy() -> void:
	var sim = fresh("ORG")
	var meta: Dictionary = sim.countries.get("ORG", {})
	check(sim.country_name("ORG") == "英属哥伦比亚" and str(meta.get("name", "")) == "英属哥伦比亚", "ORG uses historical British Columbia name 英属哥伦比亚")
	check(str(meta.get("capital", "")) == "维多利亚", "ORG capital is updated to 维多利亚")
	check(sim.suzerain_id("ORG") == "GBR", "ORG remains British colonial subject")
	check(str(sim.regions_meta.get("STATE_BRITISH_COLUMBIA__ORG", {}).get("name", "")) == "北哥伦比亚（英哥）", "ORG North Columbia split uses 英哥 suffix")
	check(str(sim.regions_meta.get("STATE_IDAHO__ORG", {}).get("name", "")) == "爱达荷（英哥）", "ORG Idaho split uses 英哥 suffix")
	check(str(sim.regions_meta.get("STATE_OREGON", {}).get("name", "")) == "俄勒冈", "STATE_OREGON retains its geographic state name 俄勒冈")


func test_vic3_events_system() -> void:
	check(CommonEvents.EVENTS.size() >= 38, "Victoria 3 generic event catalog contains rich events (%d)" % CommonEvents.EVENTS.size())
	var seen_modes: Dictionary = {}
	for ev in CommonEvents.EVENTS:
		var m: String = str((ev as Dictionary).get("trigger_mode", ""))
		seen_modes[m] = true
	for req_m in ["periodic", "law_advance", "law_debate", "law_stall", "election", "scripted"]:
		check(seen_modes.has(req_m), "Event pool includes trigger_mode '%s'" % req_m)

	var sim = fresh("USA")
	sim.authority = 80.0
	sim.treasury = 120000.0
	sim.recalculate()
	check(sim.start_law("schools"), "Starts schools law for law event check")
	var bonus_before: float = float(sim.reform_enactment_bonus)
	check(sim.trigger_category_event("law_advance", {"law_id": "schools"}), "Law advance checkpoint event fires cleanly")
	if not sim.active_event.is_empty():
		for fld in ["title", "flavor", "body", "a", "a_effect", "b"]:
			check(not ("{" in str(sim.active_event.get(fld, ""))), "Event field '%s' resolves all placeholders cleanly" % fld)
		check(sim.valid_save(sim.snapshot()), "Active 3-option contextual event passes SaveCodec validation")
		check(sim.save_game("user://ev-v3-roundtrip.json"), "Saves campaign with active 3-option contextual event")
		var reloaded = fresh("USA")
		check(reloaded.load_game("user://ev-v3-roundtrip.json") and reloaded.active_event.get("id", "") == sim.active_event.get("id", ""), "3-option active event survives save/load roundtrip")
		var opt_pick: int = 2 if str(sim.active_event.get("c", "")) != "" else 0
		check(sim.choose_event(opt_pick), "Law event resolves option %d cleanly" % opt_pick)
		check(sim.active_event.is_empty(), "Law event clears after resolution")
		check(float(sim.reform_enactment_bonus) != bonus_before, "Law advance event measurably adjusts enactment bonus")

	var stall_ev: Dictionary = CommonEvents.get_by_id("law_stl_filibuster")
	sim.active_event = CommonEvents.build_payload(sim, stall_ev, {"law_id": "schools"})
	sim.reform_stalls = 2
	sim.authority = 60.0
	check(sim.choose_event(0), "3-option law stall event resolves option 0")
	check(sim.reform_stalls == 1, "Law stall closure option decrements stall counter")

	# Election campaign event test
	var el_sim = fresh("USA")
	el_sim.recalculate()
	el_sim.election["active"] = true
	el_sim.election["weeks_left"] = 16
	el_sim.week = 220
	check(el_sim.trigger_category_event("election", {}), "Election campaign event fires during active election")
	if not el_sim.active_event.is_empty():
		var mom_before: Dictionary = el_sim.election.get("momentum", {}).duplicate()
		var has_c_el: bool = str(el_sim.active_event.get("c", "")) != ""
		check(el_sim.choose_event(0 if not has_c_el else 0), "Election campaign event resolves cleanly")
		check(el_sim.election.get("momentum", {}) != mom_before or float(el_sim.legitimacy_boost) != 0.0, "Election event affects party momentum or legitimacy")


func _initialize() -> void:
	test_flavour_events_removed()
	test_common_event_option_a_effects()
	test_common_event_option_b_and_validation()
	test_common_event_conditions_and_partners()
	test_tanzimat_description_matches_four_reforms()
	test_recognition_description_matches_sixty_prestige()
	test_russian_american_company_accuracy()
	test_british_columbia_accuracy()
	test_vic3_events_system()
	test_static_country_id_references()
	print("CONTENT AUDIT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
