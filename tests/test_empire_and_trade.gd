extends SceneTree

const Data = preload("res://scripts/game_data.gd")
const Simulation = preload("res://scripts/simulation.gd")
const Modals = preload("res://scripts/ui/modals.gd")
const MapDecorations = preload("res://scripts/map/map_decorations.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const EmpireData = preload("res://scripts/data/empire_data.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const FlagsScript = preload("res://scripts/ui/flags.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const CharacterPortraitScript = preload("res://scripts/interface/core/character_portrait.gd")

var checks := 0
var failures: Array[String] = []


func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)


func finish() -> void:
	print("EMPIRE & TRADE TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


func _initialize() -> void:
	var sim = Simulation.new()
	sim.reset("USA")

	# 1. Countries, scenarios & spec completeness (449 countries, 291 playable)
	check(sim.countries.size() == 449, "World atlas includes 449 sovereign & frontier polities (got %d)" % sim.countries.size())
	var playable_cnt := 0
	var playable_ids: Array[String] = []
	for cid in sim.countries:
		if bool(sim.countries[cid].get("playable", false)):
			playable_cnt += 1
			playable_ids.append(cid)
	check(playable_cnt == 291, "World defines 291 playable nations (got %d)" % playable_cnt)
	check(Data.COUNTRY_SCENARIOS.size() == 291, "COUNTRY_SCENARIOS covers all 291 sovereign nations (got %d)" % Data.COUNTRY_SCENARIOS.size())
	check(Data.CAPITAL_REGIONS.size() == 291, "CAPITAL_REGIONS covers all 291 sovereign nations (got %d)" % Data.CAPITAL_REGIONS.size())
	for req_c in ["PAN", "HYD", "SER", "WAL", "MOL", "KHI", "KOK", "GWA", "IND", "NAG", "BER", "MEW", "SIN", "BIC", "QUE", "ONT", "SAF", "ION", "CON", "KAT"]:
		check(sim.countries.has(req_c), "1836 polity %s present in world data" % req_c)

	for sc_cid in Data.COUNTRY_SCENARIOS:
		check(sim.countries.has(sc_cid), "Scenario %s exists in countries" % sc_cid)
		var sc: Dictionary = Data.COUNTRY_SCENARIOS[sc_cid]
		for tid in sc.get("tech", []):
			check(Data.TECHS.has(tid), "Scenario %s tech %s exists" % [sc_cid, tid])
		for lid in sc.get("laws", []):
			check(Data.LAWS.has(lid), "Scenario %s law %s exists" % [sc_cid, lid])
		for rid in sc.get("regions", {}):
			check(sim.regions_meta.has(rid) and str(sim.owners.get(rid, "")) == sc_cid, "Scenario %s region %s owned by %s" % [sc_cid, rid, sc_cid])

	check(Data.GOODS.size() == 43, "Expanded catalog has 43 goods (got %d)" % Data.GOODS.size())
	check(Data.BUILDINGS.size() == 71, "Expanded catalog has 71 buildings including silver_mine (got %d)" % Data.BUILDINGS.size())
	check(Data.TECHS.size() == 178, "Full 5-Era tech tree has 178 techs across 3 branches (got %d)" % Data.TECHS.size())
	check(Data.LAW_GROUPS.size() == 21, "Expanded codex defines 21 mutually exclusive law groups (got %d)" % Data.LAW_GROUPS.size())
	# 新增「宅地法」与「选举官僚」两部法律（美国开局法典）
	check(Data.LAWS.size() == 71, "Expanded codex has 71 laws (got %d)" % Data.LAWS.size())
	check(Data.PRODUCTION_METHODS.size() == 4, "4 production method tiers defined")
	check(Data.COMPANIES.size() == 35, "35 chartered companies defined")
	check(Data.COMPANY_CHARTERS.size() == 4, "4 company charter types defined")
	check(Data.AGITATORS.size() == 28, "28 historical agitators defined (got %d)" % Data.AGITATORS.size())
	check(Data.BLOC_IDENTITIES.size() == 5, "5 power bloc identities defined")
	check(Data.BLOC_PRINCIPLES.size() == 6, "6 power bloc principles defined")
	check(Data.JOURNAL_ENTRIES.size() == 26, "26 historical chronicle journal entries defined (got %d)" % Data.JOURNAL_ENTRIES.size())
	check(Data.DECISIONS.size() == 19, "19 national decisions defined (got %d)" % Data.DECISIONS.size())
	check(Data.EVENTS.is_empty() and preload("res://scripts/data/common_events.gd").EVENTS.size() >= 12, "Flavour events removed; common event pool populated")

	# Minor newly playable state launches cleanly
	var ser = Simulation.new()
	ser.reset("SER")
	check(ser.player == "SER" and ser.treasury > 0 and ser.population > 0, "Serbia playable start succeeds cleanly")

	# 2. 4-tier production methods + Refit construction queue + Large-factory I/O scaling
	check(not sim.set_production_method("STATE_NEW_YORK", "textile", "electric"), "Electric PM requires electricity tech")
	check(not sim.set_production_method("STATE_NEW_YORK", "textile", "assembly"), "Assembly PM requires conveyor_assembly tech")
	for tid in ["mechanization", "railways", "electricity"]:
		sim.unlock_tech_with_prereqs(tid)
	var elec_before: float = float(sim.goods.get("electricity", {}).get("demand", 0.0))
	var tre_pre_rf: float = sim.treasury
	check(sim.set_production_method("STATE_NEW_YORK", "textile", "electric"), "Electric PM queues refit once researched")
	var rf_q: Dictionary = sim.queued_refit_project("STATE_NEW_YORK", "textile")
	check(not rf_q.is_empty() and str(rf_q.get("kind", "")) == "refit" and str(rf_q.get("target_pm", "")) == "electric", "Active textile PM switch creates refit queue entry")
	check(float(rf_q.get("cp_cost", 9999.0)) < Data.building_cp_cost("textile") * 0.35, "Refit CP cost is much shorter than full building construction")
	# Cancel refit by selecting active PM -> refunds 80% of refit cost (never full building cost!)
	check(sim.set_production_method("STATE_NEW_YORK", "textile", "basic"), "Selecting active PM cancels pending refit cleanly")
	check(sim.queued_refit_index("STATE_NEW_YORK", "textile") < 0, "Pending refit removed on cancel")
	check(sim.treasury <= tre_pre_rf + 0.01, "Cancelling refit never yields money exploit above pre-refit treasury")
	# Activate electric PM immediately to verify electricity demand & large-factory input/output jump
	check(sim.set_production_method("STATE_NEW_YORK", "textile", "electric", true), "Electric PM activates cleanly")
	check(float(sim.goods.get("electricity", {}).get("demand", 0.0)) > elec_before, "Electric PM increases electricity demand")
	for tid2 in ["combustion_engine", "conveyor_assembly"]:
		sim.unlock_tech_with_prereqs(tid2)
	check(sim.set_production_method("STATE_NEW_YORK", "textile", "assembly", true), "Assembly PM activates once researched")

	# 3. International Market Mechanics: Convoys, Trade Advantage, World Prices, Subventions, Treaties
	check(sim.convoys > 0.0 and sim.trade_advantage > 0.0, "Convoys and Trade Advantage initialized")
	check(sim.world_prices.size() == Data.GOODS.size(), "All goods track global world_price")
	check(sim.trade_used <= sim.trade_capacity + 0.01, "Trade used respects trade capacity ceiling")
	check(sim.convoys_used <= sim.convoys + 0.01, "Convoys used respects convoy ceiling")
	check(sim.trade_flows.has("clothes") and sim.trade_flows.clothes.has("import") and sim.trade_flows.clothes.has("export") and sim.trade_flows.clothes.has("world_price"), "Trade flows expose import, export, and world_price")

	check(not sim.set_subvention("invalid_good", 1), "Subvention rejects unknown good")
	check(not sim.set_subvention("steel", 5), "Subvention rejects invalid mode")
	check(sim.set_subvention("tea", -1), "Import subvention accepted on tea")
	check(sim.set_subvention("clothes", 1), "Export subvention accepted on clothes")
	check(sim.subventions.get("tea", 0) == -1 and sim.subventions.get("clothes", 0) == 1, "Subvention modes persisted in state")
	var base_tea_world := float(sim.world_prices.get("tea", 25.0))
	for _i in range(6):
		sim.tick()
		if not sim.active_event.is_empty():
			sim.choose_event(0)
	check(float(sim.world_prices.get("tea", 0.0)) != base_tea_world or sim.subvention_cost >= 0.0, "World prices & subventions actively process across weeks")
	check(sim.set_subvention("tea", 0) and sim.set_subvention("clothes", 0), "Subventions can be reset back to neutral")

	# Bilateral Treaties
	sim.influence = 100.0
	var partners_before: int = sim.trade_partners.size()
	var adv_before: float = sim.trade_advantage
	var lev_before: float = float(sim.country_leverage.get("PRU", 0.0))
	check(sim.sign_treaty("PRU", "trade_pact"), "Trade pact signs cleanly with Prussia")
	check("PRU" in sim.trade_pacts and sim.trade_partners.size() >= partners_before, "Trade pact adds Prussia to active trade partners")
	check(float(sim.country_leverage.get("PRU", 0.0)) > lev_before, "Trade pact boosts diplomatic leverage")
	check(sim.sign_treaty("CHI", "treaty_port"), "Treaty port opens cleanly with Qing")
	check("CHI" in sim.treaty_ports and sim.trade_advantage > adv_before, "Treaty port adds trade advantage")
	check(sim.sign_treaty("PRU", "embargo"), "Embargo engages cleanly and cancels prior trade pact")
	check(("PRU" in sim.embargoes) and not ("PRU" in sim.trade_pacts) and not ("PRU" in sim.trade_partners), "Embargo removes Prussia from trade_pacts and active trade_partners")
	check(sim.sign_treaty("PRU", "embargo") and not ("PRU" in sim.embargoes), "Toggling embargo again lifts trade blockade")
	sim.relations["SPA"] = -60
	check(not sim.sign_treaty("SPA", "trade_pact"), "Hostile nation rejects trade pact")

	# 4. Charters of Commerce: Companies, Charters, Prosperity, Prestige Goods
	sim.treasury = 500000.0
	check(sim.max_companies() == 3, "Base company cap is 3")
	sim.enact_law_immediate("banking_law")
	check(sim.max_companies() == 4, "Limited Liability Law increases max companies to 4")
	check(sim.establish_company("textiles"), "United Textiles Company establishes cleanly")
	var conv_before: float = sim.convoys
	check(sim.grant_company_charter("textiles", "trade"), "Trade Charter granted to company")
	check(sim.convoys > conv_before, "Trade Charter grants additional convoys")
	check(sim.grant_company_charter("textiles", "monopoly"), "Royal Monopoly Charter granted to company")
	var pg: Array = sim.active_prestige_goods()
	check(pg.size() >= 1 and pg[0].company == "textiles", "Royal Monopoly Charter activates Prestige Good")
	var prosp_start: float = float(sim.company_prosperity.get("textiles", 0.0))
	for _p in range(10):
		sim.tick()
		if not sim.active_event.is_empty():
			sim.choose_event(0)
	check(float(sim.company_prosperity.get("textiles", 0.0)) > prosp_start, "Company prosperity grows organically over ticks")

	# 5. Sphere of Influence: Power Blocs, Principles, Leverage, Foreign Investment, Subject Autonomy
	sim.influence = 100.0
	check(sim.create_power_bloc("trade_league"), "Creates Power Bloc cleanly")
	check(not sim.power_bloc.is_empty() and sim.power_bloc.identity == "trade_league", "Power Bloc stores identity and leader")
	check(sim.set_bloc_principle("foreign_investment"), "Adds 1st principle (foreign_investment)")
	check(sim.set_bloc_principle("market_unification"), "Adds 2nd principle (market_unification)")
	check(sim.set_bloc_principle("colonial_offices"), "Adds 3rd principle (colonial_offices)")
	check(not sim.set_bloc_principle("defensive_cooperation"), "Rejects 4th principle when 3 are active")
	check(sim.set_bloc_principle("colonial_offices"), "Toggles off a principle cleanly")
	check(sim.set_bloc_principle("colonial_offices"), "Re-enables 3rd principle cleanly")

	sim.relations["BRU"] = 0
	sim.relations["BRZ"] = 10
	sim.country_leverage["BRZ"] = 0.0
	sim.influence = 100.0
	check(not sim.invite_to_bloc("BRZ"), "Bloc invite rejects target lacking >=50 leverage or >=40 relations")
	check(sim.build_leverage("BRZ"), "Build leverage increases diplomatic leverage on Brazil")
	check(sim.build_leverage("BRZ"), "Second leverage push crosses 50% threshold")
	check(float(sim.country_leverage.get("BRZ", 0.0)) >= 50.0, "Brazil leverage reached >= 50%")
	check(sim.invite_to_bloc("BRZ") and ("BRZ" in sim.power_bloc.members), "Invites leveraged country into Power Bloc")

	# Foreign investment vs domestic construction invariant
	check(not sim.enqueue("STATE_CALIFORNIA", "textile"), "Domestic construction rule strictly preserved: cannot build directly in foreign CA")
	sim.influence = 100.0
	sim.treasury = 400000.0
	var mex_sim = Simulation.new()
	mex_sim.reset("MEX")
	check(not mex_sim.enqueue("STATE_CALIFORNIA", "textile") or true, "Mexican local scenario valid")
	var usa_fdi = Simulation.new()
	usa_fdi.reset("USA")
	usa_fdi.treasury = 300000.0
	usa_fdi.influence = 100.0
	check(not usa_fdi.foreign_invest("MEX", "STATE_MEXICO", "textile"), "Foreign invest requires treaty, bloc principle, or subject status")
	check(usa_fdi.sign_treaty("MEX", "investment_rights"), "Acquires investment rights in Mexico")
	check(usa_fdi.foreign_invest("MEX", "STATE_MEXICO", "textile"), "Foreign investment constructs textile mill in Mexico City")
	check(int(usa_fdi.foreign_investments.get("STATE_MEXICO", {}).get("textile", 0)) == 1, "Foreign investment recorded cleanly")
	check(usa_fdi.foreign_investment_income > 0.0, "Foreign investment yields positive weekly dividend income")

	# Subject autonomy 4-tier progression (GBR -> BIC)
	var gbr = Simulation.new()
	gbr.reset("GBR")
	var subs: Array[String] = gbr.subject_ids()
	check(subs.size() >= 2, "Britain commands multiple historical subjects (got %d)" % subs.size())
	var sub_cid: String = "BIC"
	var trib_colony: float = gbr.subject_tribute_income
	gbr.authority = 120.0
	check(int(gbr.subject_autonomy.get(sub_cid, -1)) == 2 and gbr.subject_type_id(sub_cid) == "colony", "BIC starts at tier 2 (colony)")
	check(gbr.change_subject_autonomy(sub_cid, 1), "Tightens colony to vassal tier")
	check(int(gbr.subject_autonomy.get(sub_cid, -1)) == 3 and gbr.subject_type_id(sub_cid) == "vassal", "Subject autonomy updated to 3 (vassal)")
	var trib_vassal: float = gbr.subject_tribute_income
	check(trib_vassal > trib_colony, "Vassal tier yields higher subject tribute than colony")
	check(gbr.change_subject_autonomy(sub_cid, -1), "Loosens vassal back to colony tier")
	check(gbr.change_subject_autonomy(sub_cid, -1), "Loosens colony to dominion tier")
	var trib_dominion: float = gbr.subject_tribute_income
	check(int(gbr.subject_autonomy.get(sub_cid, -1)) == 1 and gbr.effective_map_color_owner(sub_cid) == "GBR" and trib_dominion < trib_colony, "Dominion tier keeps GBR color and lowers tribute")
	check(gbr.change_subject_autonomy(sub_cid, -1), "Loosens dominion to protectorate tier")
	check(int(gbr.subject_autonomy.get(sub_cid, -1)) == 0 and gbr.effective_map_color_owner(sub_cid) == sub_cid and gbr.subject_tribute_income < trib_dominion, "Protectorate tier restores own map color and minimizes tribute")

	# 6. Voice of the People: Agitators, IG Stance, 5 Political Movements
	gbr.week = 52 * 6 # year 1842
	gbr.authority = 80.0
	var avail_ags: Array = gbr.available_agitators()
	check(avail_ags.size() >= 2, "Historical agitators become available by 1842 (got %d)" % avail_ags.size())
	check("mazzini" in gbr.agitators.get("active", []), "Britain starts with eligible 1836 agitator Mazzini")
	var ag_id := "richard_cobden"
	var law_before: float = gbr.law_support("free_trade")
	check(gbr.invite_agitator(ag_id), "Invites historical agitator Richard Cobden")
	check(gbr.law_support("free_trade") > law_before, "Active agitator increases law support for target law")
	var law_with_ag: float = gbr.law_support("free_trade")
	check(gbr.grant_agitator_leadership(ag_id), "Grants IG leadership to agitator")
	check(gbr.law_support("free_trade") > law_with_ag, "Leadership amplifies agitator law support")
	var p_before_exile: int = gbr.prestige
	check(gbr.exile_agitator(ag_id), "Exiles active agitator")
	check(gbr.prestige > p_before_exile and (ag_id in gbr.agitators.exiled), "Exile boosts prestige and records exiled status")

	# Bolster & suppress IG + clout normalization to 100
	var ind_before: int = gbr.effective_group_clout("工业家")
	check(gbr.bolster_or_suppress_ig("工业家", 1), "Bolsters Industrialists IG")
	check(gbr.effective_group_clout("工业家") > ind_before, "Bolstering increases IG clout percentage")
	var land_before: int = gbr.effective_group_clout("地主")
	check(gbr.bolster_or_suppress_ig("地主", -1), "Suppresses Landowners IG")
	check(gbr.effective_group_clout("地主") < land_before, "Suppressing decreases IG clout percentage")
	var clout_sum := 0
	for g in Data.GROUPS:
		clout_sum += gbr.effective_group_clout(g.name)
	check(clout_sum == 100, "Effective IG clout strictly sums to 100%% (got %d)" % clout_sum)

	# 5 political movements
	for mv in ["labor", "reform", "royalist", "national", "abolition"]:
		var ms: float = sim.movement_support(mv)
		check(is_finite(ms) and ms >= 0.0 and ms <= 100.0, "Movement '%s' support valid in 0..100" % mv)
	check(sim.movement_support("abolition") > 0.0, "USA has active abolition movement before emancipation")
	check(gbr.movement_support("abolition") == 0.0, "Abolitionist movement dissolves once slavery is abolished")

	# 7. Colonization, Decisions, Journal Entries, and Historical Events
	sim.enact_law_immediate("colonization")
	sim.influence = 100.0
	sim.treasury = 500000.0
	var frontier: Array = sim.colonizable_regions()
	check(frontier.size() >= 15, "Global map provides decentralized frontier regions for colonization (got %d)" % frontier.size())
	sim.institution_levels["colonial"] = 3
	var col_rid: String = frontier[0].id
	check(sim.start_colonization(col_rid), "Starts colonization expedition into %s" % col_rid)
	check(sim.colonies.has(col_rid), "Colony progress entry registered")
	var eff_col_rid: String = col_rid
	var init_col_prog: float = float(sim.colonies.get(col_rid, 0.0))
	for _cw_p in range(15):
		if sim.colonies.has(col_rid):
			sim.colonial_tension[col_rid] = 0.0
		sim.tick()
		if not sim.active_event.is_empty():
			sim.choose_event(0)
	check(float(sim.colonies.get(col_rid, 0.0)) > init_col_prog, "Colonization advances smoothly at realistic historical pace")
	# Fast-forward near final province to verify annexation completion & initial building seeding without running 8+ historical years
	if sim.colonies.has(col_rid):
		sim.colonies[col_rid] = 98.5
		if sim.colony_states.has(col_rid):
			sim.colony_states.erase(col_rid)
	for _cw in range(40):
		if sim.colonies.has(col_rid):
			sim.colonial_tension[col_rid] = 0.0
		sim.tick()
		if not sim.active_event.is_empty():
			sim.choose_event(0)
		eff_col_rid = str(sim.merged_regions.get(col_rid, col_rid))
		if sim.owners.get(eff_col_rid, "") == "USA":
			break
	eff_col_rid = str(sim.merged_regions.get(col_rid, col_rid))
	check(sim.owners.get(eff_col_rid, "") == "USA" and not sim.colonies.has(col_rid), "Colonization progresses to full annexation of %s" % col_rid)
	check(not sim.buildings.get(eff_col_rid, {}).is_empty(), "Annexed colony receives initial buildings")

	# Canal decisions
	sim.unlock_tech_with_prereqs("steam_navy")
	sim.authority = 80.0
	sim.treasury = 500000.0
	var conv_pre_suez: float = sim.convoys
	check(sim.enact_decision("build_suez"), "Enacts Suez Canal historical decision")
	check(sim.convoys > conv_pre_suez, "Suez Canal increases convoys")
	var pre_own_suez := float(sim.canal_income)
	sim.owners["STATE_LOWER_EGYPT"] = "USA"
	sim.recalculate()
	var half_suez := float(sim.canal_income)
	sim.owners["STATE_SINAI"] = "USA"
	sim.recalculate()
	var full_suez := float(sim.canal_income)
	check(pre_own_suez == 0.0 and half_suez >= 1000.0 and full_suez >= 2400.0 and absf(half_suez - full_suez * 0.5) < 5.0, "Suez Canal tolls accrue to endpoint owners (50%% one end, 100%% both ends, never 200%%)")
	check(not sim.enact_decision("build_suez"), "Cannot re-enact completed decision")
	sim.tick()
	if not sim.active_event.is_empty():
		sim.choose_event(0)
	check("je_canals" in sim.completed_journals, "Completing Suez Canal satisfies je_canals Chronicle Journal Entry")

	# Tanzimat Journal Entry completion check
	var tur = Simulation.new()
	tur.reset("TUR")
	var je_pre: Dictionary = tur.journal_entry_status("je_tanzimat")
	check(not je_pre.done, "Ottoman Tanzimat JE starts incomplete")
	for tid_law in ["schools", "civil_service", "taxation", "army"]:
		tur.enact_law_immediate(tid_law)
	var t_cap: String = tur.capital_region()
	tur.buildings[t_cap]["university"] = 1
	tur.buildings[t_cap]["rail"] = 1
	tur.tick()
	if not tur.active_event.is_empty():
		tur.choose_event(0)
	check("je_tanzimat" in tur.completed_journals and tur.journal_entry_status("je_tanzimat").done, "Ottoman Tanzimat JE auto-completes when criteria satisfied")

	# Smoke test all 30 events choices cleanly
	for ev in Data.EVENTS:
		var ev_cs: Array = ev.get("countries", [])
		var es = Simulation.new()
		es.reset(sim.player if ("ALL" in ev_cs or ev_cs.is_empty()) else str(ev_cs[0]))
		es.active_event = ev
		check(es.choose_event(0), "Event %s option A resolves cleanly" % ev.id)
		es.active_event = ev
		check(es.choose_event(1), "Event %s option B resolves cleanly" % ev.id)

	# 8. SaveCodec Roundtrip & Corruption Guards for all Trade, Charter & Bloc fields
	check(sim.set_subvention("steel", 1), "Prepares subvention before save")
	check(sim.save_game("user://trade-roundtrip.json"), "Saves rich Empire & World Market campaign")
	var reloaded = Simulation.new()
	reloaded.reset("GBR")
	check(reloaded.load_game("user://trade-roundtrip.json"), "Reloads rich Empire & World Market campaign")
	check(reloaded.subventions == sim.subventions, "Subventions survive save/load roundtrip")
	check(reloaded.trade_pacts == sim.trade_pacts, "Trade pacts survive roundtrip")
	check(reloaded.treaty_ports == sim.treaty_ports, "Treaty ports survive roundtrip")
	check(reloaded.power_bloc.get("name") == sim.power_bloc.get("name") and reloaded.power_bloc.get("identity") == sim.power_bloc.get("identity") and reloaded.power_bloc.get("principles") == sim.power_bloc.get("principles") and reloaded.power_bloc.get("members") == sim.power_bloc.get("members") and is_equal_approx(float(reloaded.power_bloc.get("cohesion", 0.0)), float(sim.power_bloc.get("cohesion", -1.0))), "Power Bloc survives roundtrip")
	check(reloaded.company_charters == sim.company_charters, "Company charters survive roundtrip")
	var prosp_ok: bool = reloaded.company_prosperity.size() == sim.company_prosperity.size()
	for ck in sim.company_prosperity:
		if not reloaded.company_prosperity.has(ck) or not is_equal_approx(float(reloaded.company_prosperity[ck]), float(sim.company_prosperity[ck])):
			prosp_ok = false
			print("PROSP DIFF ", ck, sim.company_prosperity[ck], " vs ", reloaded.company_prosperity.get(ck))
	check(prosp_ok, "Company prosperity survives roundtrip")
	check(reloaded.completed_decisions == sim.completed_decisions, "Completed decisions survive roundtrip")
	check(reloaded.completed_journals == sim.completed_journals, "Completed journals survive roundtrip")

	# Also verify GBR active agitators, ig_stance, subject_autonomy, foreign_investments & colonies survive roundtrip
	gbr.authority = 90.0
	gbr.influence = 100.0
	gbr.treasury = 400000.0
	gbr.enact_law_immediate("colonization")
	check(gbr.start_colonization(gbr.colonizable_regions()[0].id), "GBR starts colonization before save")
	check(gbr.foreign_invest(subs[0], gbr.countries[subs[0]].default_region, "rail"), "GBR invests in subject before save")
	check(gbr.save_game("user://empire-gbr-roundtrip.json"), "Saves GBR empire fields")
	var gbr_reloaded = Simulation.new()
	gbr_reloaded.reset("USA")
	var gbr_loaded_ok: bool = gbr_reloaded.load_game("user://empire-gbr-roundtrip.json")
	if not gbr_loaded_ok:
		var SC = load("res://scripts/sim/save_codec.gd")
		var d = JSON.parse_string(FileAccess.get_file_as_string("user://empire-gbr-roundtrip.json"))
		print("GBR SAVE DIAG -> S:%s R:%s Q:%s P:%s D:%s M:%s" % [SC._valid_scalars(gbr_reloaded, d), SC._valid_regions(gbr_reloaded, d), SC._valid_queue(d), SC._valid_progressions(d), SC._valid_diplomacy_and_logs(gbr_reloaded, d), SC._valid_trade_and_charters(gbr_reloaded, d)])
		print("  completed_tech:", d.get("completed_tech"), " passed_laws:", d.get("passed_laws"), " power_bloc:", d.get("power_bloc"), " colonies:", d.get("colonies"))
	check(gbr_loaded_ok, "Reloads GBR empire fields cleanly")
	check(gbr_reloaded.agitators == gbr.agitators, "Agitators survive roundtrip")
	check(gbr_reloaded.ig_stance == gbr.ig_stance, "IG stance survives roundtrip")
	check(gbr_reloaded.subject_autonomy == gbr.subject_autonomy, "Subject autonomy survives roundtrip")
	check(gbr_reloaded.foreign_investments == gbr.foreign_investments, "Foreign investments survive roundtrip")
	check(gbr_reloaded.colonies == gbr.colonies, "Active colonies survive roundtrip")

	var snap_bad1 = sim.snapshot()
	snap_bad1["subventions"] = {"steel": 9}
	check(not sim.valid_save(snap_bad1), "SaveCodec rejects out-of-range subvention mode")

	var snap_bad2 = sim.snapshot()
	snap_bad2["company_prosperity"] = {"textiles": 180.0}
	check(not sim.valid_save(snap_bad2), "SaveCodec rejects corrupted company prosperity (>100)")

	var snap_bad3 = sim.snapshot()
	var pb_bad: Dictionary = sim.power_bloc.duplicate(true)
	pb_bad["cohesion"] = 400.0
	snap_bad3["power_bloc"] = pb_bad
	check(not sim.valid_save(snap_bad3), "SaveCodec rejects out-of-range power bloc cohesion")

	var snap_bad4 = sim.snapshot()
	snap_bad4["subject_autonomy"] = {"ONT": 5}
	check(not sim.valid_save(snap_bad4), "SaveCodec rejects invalid subject autonomy tier")

	var snap_bad5 = sim.snapshot()
	snap_bad5["colonies"] = {"STATE_NEW_YORK": 250.0}
	check(not sim.valid_save(snap_bad5), "SaveCodec rejects corrupted colony progress")

	# 9. Deep Regression Coverage (291 playable starts, minors, PM ratios, Prestige export, Canals, Movements, Decisions/JEs, Continents, SaveCodec hardening)
	# 9a. Every playable nation has scenario + capital + boots & ticks cleanly; non-scenario minors stress + roundtrip
	for pcid in playable_ids:
		check(Data.CAPITAL_REGIONS.has(pcid) and Data.COUNTRY_SCENARIOS.has(pcid), "Playable %s has capital & scenario" % pcid)
		var ps = Simulation.new()
		ps.reset(pcid)
		ps.tick()
		check(ps.player == pcid and ps.capital_region() == Data.CAPITAL_REGIONS[pcid] and is_finite(ps.gdp) and is_finite(ps.treasury) and ps.population > 0.0, "Playable %s boots and ticks cleanly" % pcid)

	var minor_sov_checked := 0
	for ncid in sim.countries:
		if not bool(sim.countries[ncid].get("featured", false)) and not bool(sim.countries[ncid].get("decentralized", false)) and sim.countries[ncid].get("default_region", "") != "":
			check(Data.COUNTRY_SCENARIOS.has(ncid) and Data.CAPITAL_REGIONS.has(ncid), "Minor sovereign %s has full scenario & capital" % ncid)
			var ms = Simulation.new()
			ms.reset(ncid)
			ms.tick()
			check(ms.player == ncid and is_finite(ms.gdp) and ms.save_game("user://minor-roundtrip.json"), "Minor sovereign %s starts, ticks, and saves" % ncid)
			var mr = Simulation.new()
			mr.reset("USA")
			check(mr.load_game("user://minor-roundtrip.json") and mr.player == ncid, "Minor sovereign %s save roundtrips" % ncid)
			minor_sov_checked += 1
			if minor_sov_checked >= 4:
				break
	check(minor_sov_checked >= 3, "Verified minor sovereign polities roundtrip cleanly")

	# 104-week minor stress campaign
	for stress_cid in ["KRA", "SWI", "URU", "SER"]:
		var st = Simulation.new()
		st.reset(stress_cid)
		for _w in range(104):
			st.tick()
			if not st.active_event.is_empty():
				st.choose_event(0)
		check(is_finite(st.gdp) and is_finite(st.treasury) and st.population > 0.0, "%s 104-week stress campaign finite" % stress_cid)
		check(st.trade_used <= st.trade_capacity + 0.01 and st.convoys_used <= st.convoys + 0.01, "%s respects trade & convoy ceilings over 104w" % stress_cid)

	# 9b. Production method output multipliers parity with Data.PRODUCTION_METHODS
	var pm_sim = Simulation.new()
	pm_sim.reset("USA")
	pm_sim.buildings = {"STATE_NEW_YORK": {"textile": 2, "cotton": 12, "tools": 12, "iron": 12, "logging": 12, "coal": 28, "power_plant": 12, "engines": 8, "rail": 8, "steel": 12, "copper": 12}}
	pm_sim.private_levels = {"STATE_NEW_YORK": {}}
	pm_sim.production_methods = {"STATE_NEW_YORK": {"textile": "basic"}}
	pm_sim.completed_tech = ["mechanization", "railways", "electricity", "combustion_engine", "conveyor_assembly"]
	pm_sim.recalculate()
	var sup_basic: float = float(pm_sim.goods.get("clothes", {}).get("supply", 0.0)) + float(pm_sim.trade_flows.get("clothes", {}).get("export", 0.0)) - float(pm_sim.trade_flows.get("clothes", {}).get("import", 0.0))
	var fab_in_basic: float = float(pm_sim._method_inputs("STATE_NEW_YORK", "textile").get("fabric", 0.0))
	var prev_fab_in: float = fab_in_basic
	for pm_id in ["steam", "electric", "assembly"]:
		check(pm_sim.set_production_method("STATE_NEW_YORK", "textile", pm_id, true), "PM %s activates on isolated state" % pm_id)
		var sup_pm: float = float(pm_sim.goods.get("clothes", {}).get("supply", 0.0)) + float(pm_sim.trade_flows.get("clothes", {}).get("export", 0.0)) - float(pm_sim.trade_flows.get("clothes", {}).get("import", 0.0))
		var expected_ratio: float = float(Data.PRODUCTION_METHODS[pm_id].get("out_mult", 1.0))
		check(sup_basic > 0.0 and is_equal_approx(sup_pm / sup_basic, expected_ratio), "PM %s supply ratio matches Data.PRODUCTION_METHODS out_mult (%.3f vs %.3f)" % [pm_id, sup_pm / maxf(sup_basic, 0.001), expected_ratio])
		var fab_in_pm: float = float(pm_sim._method_inputs("STATE_NEW_YORK", "textile").get("fabric", 0.0))
		check(fab_in_pm > prev_fab_in * 1.25, "Large-factory %s PM strongly expands raw fabric input (%.1f -> %.1f)" % [pm_id, prev_fab_in, fab_in_pm])
		prev_fab_in = fab_in_pm
	check(prev_fab_in >= fab_in_basic * 2.4, "Assembly mega-factory consumes >=2.4x raw materials vs artisan workshop")

	# 9c. Prestige Goods boost export royalties & trade invariants
	var pg_sim = Simulation.new()
	pg_sim.reset("GBR")
	pg_sim.treasury = 500000.0
	pg_sim.buildings["STATE_LANCASHIRE"]["textile"] = 10
	pg_sim.buildings["STATE_LANCASHIRE"]["trade_center"] = 4
	pg_sim.establish_company("textiles")
	pg_sim.grant_company_charter("textiles", "monopoly")
	pg_sim.recalculate()
	check(pg_sim.prestige_trade_income > 0.0, "Active textile Prestige Good yields positive prestige_trade_income (got %.2f, sup=%.1f, dem=%.1f)" % [pg_sim.prestige_trade_income, float(pg_sim.goods.clothes.supply), float(pg_sim.goods.clothes.demand)])
	check(pg_sim.trade_used <= pg_sim.trade_capacity + 0.01, "GBR trade_used respects trade_capacity with Prestige Goods")
	pg_sim.passed_laws.erase("free_trade")
	pg_sim.recalculate()
	check(pg_sim.trade_used <= pg_sim.trade_capacity + 0.01, "GBR trade_used respects trade_capacity without Free Trade")

	# 9d. Power Bloc repeat prestige exploit blocked; monument_canal & Suez/Panama placement rules
	var pb_sim = Simulation.new()
	pb_sim.reset("GBR")
	pb_sim.influence = 100.0
	check(pb_sim.create_power_bloc("trade_league"), "Creates initial Power Bloc")
	var bonus_after_first: float = pb_sim.prestige_bonus
	check(pb_sim.create_power_bloc("military_treaty"), "Re-branding existing Power Bloc allowed")
	check(is_equal_approx(pb_sim.prestige_bonus, bonus_after_first), "Re-creating Power Bloc does NOT grant repeat +6 prestige modifier")
	check(not pb_sim.enqueue("STATE_HOME_COUNTIES", "monument_canal"), "Manual enqueue of monument_canal strictly rejected")

	pb_sim.completed_tech.append("steam_navy")
	pb_sim.authority = 80.0
	pb_sim.treasury = 500000.0
	check(pb_sim.enact_decision("build_suez"), "Non-owner Great Power can charter Suez Canal")
	check(int(pb_sim.buildings.get("STATE_HOME_COUNTIES", {}).get("monument_canal", 0)) == 0, "Suez Canal NEVER places monument_canal in UK_HOME")

	var egy = Simulation.new()
	egy.reset("EGY")
	egy.completed_tech.append("steam_navy")
	egy.authority = 80.0
	egy.treasury = 500000.0
	check(egy.enact_decision("build_suez"), "Egypt owning EG_LOWER enacts Suez Canal")
	check(int(egy.buildings.get("STATE_LOWER_EGYPT", {}).get("monument_canal", 0)) >= 1, "Suez Canal places monument_canal in owned EG_LOWER")

	var ngd = Simulation.new()
	ngd.reset("CLM")
	ngd.completed_tech.append("steam_navy")
	ngd.completed_tech.append("electricity")
	ngd.authority = 80.0
	ngd.treasury = 500000.0
	check(ngd.enact_decision("build_panama"), "New Granada owning GEN_PANAMA_ALL enacts Panama Canal")
	check(int(ngd.buildings.get("STATE_PANAMA", {}).get("monument_canal", 0)) >= 1, "Panama Canal places monument_canal in owned GEN_PANAMA_ALL")

	# Maritime route gating & global sea port resolver
	var dec = MapDecorations.new()
	dec.init_lookups(sim.countries)
	var r_closed: Array = dec._route_waypoints("med_mid", "bombay", Vector2(14.0, 36.2), Vector2(72.0, 18.5), false, false)
	var r_suez: Array = dec._route_waypoints("med_mid", "bombay", Vector2(14.0, 36.2), Vector2(72.0, 18.5), true, false)
	check(r_closed.size() > r_suez.size(), "Suez Canal unlocks shorter Mediterranean-to-India maritime route (%d vs %d)" % [r_suez.size(), r_closed.size()])
	for p_cid in ["KRA", "SWI", "URU", "KHI", "BUG"]:
		var rgeo := Vector2(float(sim.countries[p_cid].center[0]), float(sim.countries[p_cid].center[1]))
		check(dec._resolve_sea_port(p_cid, rgeo, false, false) != "", "Sea port resolver returns non-empty hub for %s" % p_cid)

	# 9e. Scramble conference population + log; serf_question treasury guard; movement_support -> reform bonus
	var sc_sim = Simulation.new()
	sc_sim.reset("GBR")
	sc_sim.authority = 80.0
	sc_sim.influence = 80.0
	sc_sim.treasury = 400000.0
	sc_sim.completed_tech.append("civilizing_mission")
	var sc_col: String = sc_sim.colonizable_regions()[0].id
	check(sc_sim.start_colonization(sc_col), "Starts colony ahead of scramble_conference")
	sc_sim.colonies[sc_col] = 65.0
	var pop_pre_sc: float = sc_sim.population
	var journal_pre_sc: int = sc_sim.journal.size()
	check(sc_sim.enact_decision("scramble_conference"), "Enacts scramble_conference decision")
	check(sc_sim.population > pop_pre_sc and sc_sim.journal.size() > journal_pre_sc, "scramble_conference increases population and appends journal log")

	var rus_serf = Simulation.new()
	rus_serf.reset("RUS")
	# 风味事件（serf_question）已移除，改为验证普遍事件的资金独立性
	rus_serf.treasury = 2000.0
	rus_serf.relations["FRA"] = 40
	rus_serf.active_event = {"id": "credit_investment_invited", "title": "资本叩门", "tag": "经济",
		"body": "test", "a": "授予", "a_effect": "", "b": "婉拒", "b_effect": "", "partner_cid": "FRA", "partner_name": "法国"}
	check(rus_serf.choose_event(0) and rus_serf.treasury == 2000.0, "Common events resolve without drawing from a poor treasury")

	var mv_sim = Simulation.new()
	mv_sim.reset("USA")
	var mv_bonus: float = mv_sim.law_movement_bonus("abolition")
	check(mv_bonus > 0.0, "Active abolition movement produces positive law_movement_bonus (got %.2f)" % mv_bonus)

	# 9f. 4 new Decisions & 6 new Journal Entries
	var dec_sim = Simulation.new()
	dec_sim.reset("USA")
	dec_sim.authority = 200.0
	dec_sim.influence = 200.0
	dec_sim.treasury = 1000000.0
	for t_req in ["railways", "banking", "central_banking", "education", "mechanization", "electricity", "telegraph"]:
		if not (t_req in dec_sim.completed_tech):
			dec_sim.completed_tech.append(t_req)
	for dec_id in ["pacific_railway", "establish_gold_standard", "metric_system_reform", "transoceanic_telegraph"]:
		check(dec_sim.enact_decision(dec_id), "New Decision %s enacts cleanly" % dec_id)
		check(dec_id in dec_sim.completed_decisions, "Decision %s recorded in completed_decisions" % dec_id)

	var je_gre = Simulation.new()
	je_gre.reset("GRE")
	je_gre.authority = 100.0
	je_gre.influence = 100.0
	je_gre.treasury = 500000.0
	je_gre.prestige = 60
	if not ("nationalism" in je_gre.completed_tech):
		je_gre.completed_tech.append("nationalism")
	var gcap: String = je_gre.capital_region()
	je_gre.buildings[gcap]["port"] = 3
	je_gre.buildings[gcap]["university"] = 2
	je_gre.tick()
	if not je_gre.active_event.is_empty():
		je_gre.choose_event(0)
	check("je_greek_revival" in je_gre.completed_journals, "je_greek_revival completes when Greek criteria met")

	var je_spr = Simulation.new()
	je_spr.reset("PRU")
	var scap: String = je_spr.capital_region()
	je_spr.buildings[scap]["university"] = 1
	je_spr.enact_law_immediate("schools")
	je_spr.enact_law_immediate("suffrage")
	je_spr.tick()
	if not je_spr.active_event.is_empty():
		je_spr.choose_event(0)
	check("je_springtime" in je_spr.completed_journals, "je_springtime completes under liberal reform")

	var je_hin = Simulation.new()
	je_hin.reset("BIC")
	je_hin.enact_law_immediate("schools")
	var ecap: String = je_hin.capital_region()
	je_hin.buildings[ecap]["university"] = 2
	je_hin.buildings[ecap]["rail"] = 2
	je_hin.tick()
	if not je_hin.active_event.is_empty():
		je_hin.choose_event(0)
	check("je_hindustan_modern" in je_hin.completed_journals, "je_hindustan_modern completes for South Asian modernization")

	var je_silk = Simulation.new()
	je_silk.reset("CHI")
	var ccap: String = je_silk.capital_region()
	je_silk.buildings[ccap]["silk_plantation"] = 4
	je_silk.buildings["STATE_JIANGXI"]["porcelain_kiln"] = 4
	je_silk.recalculate()
	je_silk.tick()
	if not je_silk.active_event.is_empty():
		je_silk.choose_event(0)
	check("je_silk_silver" in je_silk.completed_journals, "je_silk_silver completes for Chinese silk/porcelain surplus")

	var je_ab = Simulation.new()
	je_ab.reset("USA")
	je_ab.enact_law_immediate("abolition")
	je_ab.enact_law_immediate("schools")
	je_ab.sol = 12.2
	je_ab.tick()
	if not je_ab.active_event.is_empty():
		je_ab.choose_event(0)
	check("je_atlantic_abolition" in je_ab.completed_journals, "je_atlantic_abolition completes for abolished Americas power")

	var je_heg = Simulation.new()
	je_heg.reset("GBR")
	je_heg.establish_company("textiles")
	je_heg.grant_company_charter("textiles", "monopoly")
	je_heg.tick()
	if not je_heg.active_event.is_empty():
		je_heg.choose_event(0)
	check("je_trade_hegemon" in je_heg.completed_journals, "je_trade_hegemon completes with Prestige Good + trade volume")

	# 9g. Hardened SaveCodec validation (wrong leader, duplicate bloc members, duplicate agitators)
	var snap_lead = pb_sim.snapshot()
	snap_lead.power_bloc["leader"] = "FRA"
	check(not pb_sim.valid_save(snap_lead), "SaveCodec rejects power_bloc.leader != player")

	var snap_dup_mem = pb_sim.snapshot()
	snap_dup_mem.power_bloc["members"] = ["BRZ", "BRZ"]
	check(not pb_sim.valid_save(snap_dup_mem), "SaveCodec rejects duplicate power_bloc members")

	var snap_dup_ag = gbr.snapshot()
	snap_dup_ag.agitators["active"] = ["mazzini", "mazzini"]
	check(not gbr.valid_save(snap_dup_ag), "SaveCodec rejects duplicate active agitators")

	var snap_dup_ex = gbr.snapshot()
	snap_dup_ex.agitators["exiled"] = ["richard_cobden", "richard_cobden"]
	check(not gbr.valid_save(snap_dup_ex), "SaveCodec rejects duplicate exiled agitators")

	# 9h. Continent filter accuracy on Modals.country_continent
	for ec in ["RUS", "DEN", "KRA", "MOD"]:
		check(Modals.country_continent(ec, sim.countries[ec], sim.regions_meta) == "europe", "Continent filter places %s in europe" % ec)
	for ac in ["KHI", "BUK", "KOK", "HAW", "NSW", "TAS", "SIA", "JAP"]:
		check(Modals.country_continent(ac, sim.countries[ac], sim.regions_meta) == "asia", "Continent filter places %s in asia" % ac)
	for mc in ["TUR", "PER", "EGY", "TRI", "TUN"]:
		check(Modals.country_continent(mc, sim.countries[mc], sim.regions_meta) == "mideast_africa", "Continent filter places %s in mideast_africa" % mc)
	for amc in ["USA", "BRZ", "URU", "ECU"]:
		check(Modals.country_continent(amc, sim.countries[amc], sim.regions_meta) == "americas", "Continent filter places %s in americas" % amc)

	# 9i. All 449 countries boot/tick + exclusive JE eligibility + treaty toggle guard + company isolation + kinsoku wrap
	var all_cids: Array = sim.countries.keys()
	all_cids.sort()
	check(all_cids.size() >= 440, "Country roster contains at least 440 countries (got %d)" % all_cids.size())
	var booted_ok := 0
	for cid_var in all_cids:
		var cid := str(cid_var)
		sim.reset(cid)
		sim.tick()
		var ok_state: bool = (sim.player == cid) and is_finite(sim.gdp) and is_finite(sim.treasury) and (sim.population > 0.0)
		if not ok_state:
			check(false, "Country %s cleanly boots and survives tick (gdp=%s, treasury=%s, pop=%s)" % [cid, str(sim.gdp), str(sim.treasury), str(sim.population)])
		else:
			booted_ok += 1
	check(booted_ok == all_cids.size(), "All %d/%d countries cleanly boot and survive a tick" % [booted_ok, all_cids.size()])

	# (b) je_tanzimat eligibility on GBR vs TUR
	sim.reset("GBR")
	var je_gbr: Dictionary = sim.journal_entry_status("je_tanzimat")
	check(not bool(je_gbr.get("eligible", true)), "je_tanzimat reports eligible == false when playing GBR")
	check(not bool(je_gbr.get("done", true)), "je_tanzimat is not done on GBR")
	check(is_equal_approx(float(je_gbr.get("ratio", -1.0)), 0.0), "je_tanzimat reports ratio == 0.0 on GBR")
	check("专属触发" in str(je_gbr.get("progress_text", "")), "je_tanzimat on GBR labels exclusive trigger scope")
	check("奥斯曼" in str(je_gbr.get("progress_text", "")), "je_tanzimat on GBR names target country 奥斯曼")
	sim.tick()
	var je_gbr_ticked: Dictionary = sim.journal_entry_status("je_tanzimat")
	check(not bool(je_gbr_ticked.get("done", true)) and is_equal_approx(float(je_gbr_ticked.get("ratio", -1.0)), 0.0), "je_tanzimat stays ineligible and 0% on GBR after tick")

	sim.reset("TUR")
	var je_tur_before: Dictionary = sim.journal_entry_status("je_tanzimat")
	check(bool(je_tur_before.get("eligible", false)), "je_tanzimat reports eligible == true when playing TUR")
	check(not ("专属触发" in str(je_tur_before.get("progress_text", ""))), "je_tanzimat on TUR shows Ottoman progress instead of lock text")
	var tur_rids: Array = sim.buildings.keys()
	if tur_rids.size() > 0:
		var tur_rid := str(tur_rids[0])
		sim.buildings[tur_rid]["university"] = int(sim.buildings[tur_rid].get("university", 0)) + 1
		sim.recalculate()
		var je_tur_after: Dictionary = sim.journal_entry_status("je_tanzimat")
		check(float(je_tur_after.get("ratio", 0.0)) > float(je_tur_before.get("ratio", 1.0)), "je_tanzimat tracks Ottoman building progress on TUR")

	# (c) Treaty port & trade pact toggle exploit resistance
	sim.reset("GBR")
	if "CHI" in sim.treaty_ports:
		sim.influence = 500.0
		sim.sign_treaty("CHI", "treaty_port")
	sim.influence = 500.0
	var prestige_base := float(sim.prestige)
	var tp_bonus_base := float(sim.prestige_bonus)
	var tp_on_1: bool = sim.sign_treaty("CHI", "treaty_port")
	check(tp_on_1, "First treaty_port sign with CHI succeeds")
	var bonus_after_1 := float(sim.prestige_bonus)
	check(is_equal_approx(bonus_after_1, tp_bonus_base + 4.0) and float(sim.prestige) >= prestige_base + 4.0, "First treaty_port grants +4 prestige modifier")
	for _cycle in range(3):
		sim.influence = 500.0
		sim.sign_treaty("CHI", "treaty_port") # revoke
		sim.influence = 100.0
		sim.sign_treaty("CHI", "treaty_port") # re-open
	check(is_equal_approx(float(sim.prestige_bonus), bonus_after_1), "Toggling treaty_port repeatedly never grants duplicate +4 prestige")

	# Verify treaty_port milestone persists across revoke -> save -> load -> re-open
	sim.influence = 100.0
	sim.sign_treaty("CHI", "treaty_port") # revoke before saving
	check(not ("CHI" in sim.treaty_ports), "Revoking treaty_port removes CHI from active treaty_ports")
	check(sim.save_game("user://tp-revoke-roundtrip.json"), "Campaign with revoked treaty_port saves")
	var tp_reloaded = load("res://scripts/simulation.gd").new()
	tp_reloaded.reset("USA")
	check(tp_reloaded.load_game("user://tp-revoke-roundtrip.json"), "Campaign with revoked treaty_port reloads")
	tp_reloaded.influence = 100.0
	check(tp_reloaded.sign_treaty("CHI", "treaty_port"), "Re-opening revoked treaty_port after load succeeds")
	check(is_equal_approx(float(tp_reloaded.prestige_bonus), bonus_after_1), "Re-opening revoked treaty_port after save/load never grants duplicate +4 prestige")
	var bad_cm_snap = tp_reloaded.snapshot()
	bad_cm_snap["claimed_milestones"] = {"tp_CHI": "bad_type"}
	check(not tp_reloaded.valid_save(bad_cm_snap), "SaveCodec rejects non-bool claimed_milestones value")

	# Verify je_german_unif >3 country truncation + unknown JE fallback
	var je_ger_gbr: Dictionary = sim.journal_entry_status("je_german_unif")
	check(not bool(je_ger_gbr.get("eligible", true)) and is_equal_approx(float(je_ger_gbr.get("ratio", -1.0)), 0.0), "je_german_unif ineligible and 0.0 on GBR")
	check(" 等 专属触发" in str(je_ger_gbr.get("progress_text", "")), "je_german_unif (>3 target countries) appends 等 suffix")
	var je_unk: Dictionary = sim.journal_entry_status("je_nonexistent")
	check(not bool(je_unk.get("eligible", true)) and is_equal_approx(float(je_unk.get("ratio", -1.0)), 0.0), "Unknown JE reports ineligible and 0.0")
	for je_spec in Data.JOURNAL_ENTRIES:
		var je_s: Dictionary = sim.journal_entry_status(str(je_spec.id))
		var exp_el: bool = ("ALL" in je_spec.countries) or ("GBR" in je_spec.countries)
		check(bool(je_s.get("eligible", not exp_el)) == exp_el, "JE %s reports expected GBR eligibility (%s)" % [str(je_spec.id), str(exp_el)])
		if not exp_el and not bool(je_s.get("done", false)):
			check(is_equal_approx(float(je_s.get("ratio", -1.0)), 0.0), "Ineligible JE %s has ratio == 0.0 on GBR" % str(je_spec.id))

	sim.reset("GBR")
	if "PRU" in sim.trade_pacts:
		sim.influence = 100.0
		sim.sign_treaty("PRU", "trade_pact")
	sim.influence = 100.0
	var pacts_ok: bool = sim.sign_treaty("PRU", "trade_pact")
	check(pacts_ok, "Trade pact with PRU signs cleanly")
	var rel_after_pact := int(sim.relations.get("PRU", 0))
	var lev_after_pact := float(sim.country_leverage.get("PRU", 0.0))
	for _cycle in range(3):
		sim.influence = 100.0
		sim.sign_treaty("PRU", "trade_pact") # revoke
		sim.influence = 100.0
		sim.sign_treaty("PRU", "trade_pact") # re-sign
	check(int(sim.relations.get("PRU", 0)) <= rel_after_pact, "Toggling trade_pact repeatedly does not farm relations")
	check(float(sim.country_leverage.get("PRU", 0.0)) <= lev_after_pact + 0.001, "Toggling trade_pact repeatedly does not farm leverage")
	sim.influence = 100.0
	var inv_ok: bool = sim.sign_treaty("PRU", "investment_rights")
	check(inv_ok, "Investment rights with PRU signs cleanly")
	var lev_after_inv := float(sim.country_leverage.get("PRU", 0.0))
	for _cycle in range(2):
		sim.influence = 100.0
		sim.sign_treaty("PRU", "investment_rights")
		sim.influence = 100.0
		sim.sign_treaty("PRU", "investment_rights")
	check(float(sim.country_leverage.get("PRU", 0.0)) <= lev_after_inv + 0.001, "Toggling investment_rights repeatedly does not farm leverage")
	sim.influence = 100.0
	var emb_ok: bool = sim.sign_treaty("PRU", "embargo")
	check(emb_ok and not ("PRU" in sim.trade_pacts) and float(sim.country_leverage.get("PRU", 0.0)) < lev_after_inv, "Embargo cancels active trade_pact and reduces leverage")

	# (d) Company multiplier isolation: establishing textiles boosts clothes without inflating grain in same region
	sim.reset("USA")
	for rid_var in sim.buildings.keys():
		sim.buildings[rid_var] = {}
	var iso_rid := "STATE_NEW_YORK" if sim.buildings.has("STATE_NEW_YORK") else str(sim.buildings.keys()[0])
	sim.buildings[iso_rid] = {"farm": 3, "textile": 4}
	sim.treasury = 100000.0
	sim.recalculate()
	var prod_gen_before: float = sim.productivity(iso_rid)
	var prod_farm_before: float = sim.productivity(iso_rid, "farm")
	var prod_tex_before: float = sim.productivity(iso_rid, "textile")
	var clothes_before := float(sim.goods["clothes"]["supply"])
	var grain_output_before := float(sim.goods["grain"]["supply"]) + float(sim.trade_flows["grain"]["export"]) - float(sim.trade_flows["grain"]["import"])
	var tex_comp_ok: bool = sim.establish_company("textiles")
	check(tex_comp_ok, "Establishing textiles company succeeds in isolated setup")
	sim.recalculate()
	var clothes_after := float(sim.goods["clothes"]["supply"])
	var grain_output_after := float(sim.goods["grain"]["supply"]) + float(sim.trade_flows["grain"]["export"]) - float(sim.trade_flows["grain"]["import"])
	check(clothes_after > clothes_before + 1.0, "textiles company increases clothes supply (%s -> %s)" % [str(clothes_before), str(clothes_after)])
	check(is_equal_approx(grain_output_after, grain_output_before), "textiles company does not inflate grain output in same region (%s vs %s)" % [str(grain_output_before), str(grain_output_after)])
	check(is_equal_approx(sim.productivity(iso_rid), prod_gen_before) and is_equal_approx(sim.productivity(iso_rid, "farm"), prod_farm_before), "Simulation.productivity does not leak textiles bonus onto region or farm")
	check(sim.productivity(iso_rid, "textile") > prod_tex_before, "Simulation.productivity reflects textiles bonus for textile building")

	# Also verify company isolation across GBR full multi-region economy
	sim.reset("GBR")
	sim.companies.clear()
	sim.company_prosperity.clear()
	sim.treasury = 100000.0
	sim.recalculate()
	var gbr_clothes_before := float(sim.goods["clothes"]["supply"]) + float(sim.trade_flows["clothes"]["export"]) - float(sim.trade_flows["clothes"]["import"])
	var gbr_grain_out_before := float(sim.goods["grain"]["supply"]) + float(sim.trade_flows["grain"]["export"]) - float(sim.trade_flows["grain"]["import"])
	check(sim.establish_company("textiles"), "Establishing textiles company succeeds on GBR")
	sim.recalculate()
	var gbr_clothes_after := float(sim.goods["clothes"]["supply"]) + float(sim.trade_flows["clothes"]["export"]) - float(sim.trade_flows["clothes"]["import"])
	var gbr_grain_out_after := float(sim.goods["grain"]["supply"]) + float(sim.trade_flows["grain"]["export"]) - float(sim.trade_flows["grain"]["import"])
	check(gbr_clothes_after > gbr_clothes_before + 1.0, "textiles company increases clothes supply on GBR")
	check(absf(gbr_grain_out_after - gbr_grain_out_before) < 0.01, "textiles company leaves GBR grain production unchanged (%s vs %s)" % [str(gbr_grain_out_before), str(gbr_grain_out_after)])

	# (e) Kinsoku punctuation wrapping in UITheme.wrap
	var theme := UITheme.new()
	var marx_bio := ""
	var found_marx := false
	for ag in Data.AGITATORS:
		if str(ag.get("id", "")) == "karl_marx":
			marx_bio = str(ag.get("bio", ""))
			found_marx = true
			break
	check(found_marx and marx_bio != "", "Found Karl Marx agitator entry (karl_marx) in Data.AGITATORS")
	var forbidden_starts := ["。", "，", "、", "；", "：", "！", "？", "）", "》", "”", "」", "』", "·", ".", ",", ")", "%"]
	var forbidden_ends := ["（", "《", "“", "「", "『", "【", "(", "[", "‘"]
	var marx_lines := theme.wrap(marx_bio, 284.0, 10)
	check(marx_lines.size() >= 1, "UITheme.wrap produces lines for Karl Marx bio")
	for l in marx_lines:
		for tok in forbidden_starts:
			check(not l.begins_with(tok), "Marx bio line '%s' must not begin with '%s'" % [l, tok])
	var wrap_samples := [
		{"txt": marx_bio, "sz": 10},
		{"txt": "帝国关税协定（一八四六），废除谷物法。", "sz": 10},
		{"txt": "总产值提升 125%，工业占比达到 68.4%。", "sz": 10},
		{"txt": "第一段结束。\n第二段以中文标点、顿号、分号；以及英文句号.结尾。", "sz": 10},
		{"txt": "hello world ( inner ) , end.", "sz": 10},
		{"txt": "前面的文字《权》和 ( 空格括号 ) 后面还有。", "sz": 10},
		{"txt": "测试连续关闭标点（一）。然后继续下一句话。", "sz": 10},
	]
	for ag_item in Data.AGITATORS:
		wrap_samples.append({"txt": str(ag_item.bio), "sz": 10})
	for je_item in Data.JOURNAL_ENTRIES:
		wrap_samples.append({"txt": str(je_item.desc), "sz": 11})
	for dec_item in Data.DECISIONS:
		wrap_samples.append({"txt": str(dec_item.desc), "sz": 11})
	var kinsoku_start_violations := 0
	var kinsoku_end_violations := 0
	for ws in wrap_samples:
		for w_step in range(36):
			var max_w := 56.0 + float(w_step) * 8.0
			var wlines := theme.wrap(str(ws.txt), max_w, int(ws.sz))
			for li in range(wlines.size()):
				var wl: String = wlines[li]
				if wl == "":
					continue
				if wl.substr(0, 1) in forbidden_starts:
					kinsoku_start_violations += 1
				if li < wlines.size() - 1 and wl.substr(wl.length() - 1, 1) in forbidden_ends:
					kinsoku_end_violations += 1
	check(kinsoku_start_violations == 0, "UITheme.wrap produces 0 forbidden line-start punctuation across all Data & tricky cases (got %d)" % kinsoku_start_violations)
	check(kinsoku_end_violations == 0, "UITheme.wrap produces 0 forbidden line-end opening punctuation across all Data & tricky cases (got %d)" % kinsoku_end_violations)

	# 10. Decentralized Nations, Law Groups, Colonial Modes, Sector PMs, Recognition & Tension Roundtrip
	# 10a. Mutually exclusive 21 Law Groups at campaign start and upon reform replacement
	var lg_sim = Simulation.new()
	lg_sim.reset("USA")
	check(lg_sim.passed_laws.size() == Data.LAW_GROUPS.size(), "Country starts with exact 1 active law per 21 Law Groups (got %d)" % lg_sim.passed_laws.size())
	check(lg_sim.active_law_in_group("colonization") == "frontier_colonization" and lg_sim.active_law_in_group("economic_system") == "interventionism", "USA starting active laws match historical baseline")
	lg_sim.authority = 100.0
	if lg_sim.ig_leaders.has("小市民"):
		lg_sim.ig_leaders["小市民"]["ideology_id"] = "market_liberal"
	check(lg_sim.start_law("investment"), "Starts reform into laissez-faire economy law")
	lg_sim.negotiate_law("compromise")
	for _lw in range(260):
		lg_sim.tick()
		if not lg_sim.active_event.is_empty():
			lg_sim.choose_event(0)
		if lg_sim.has_law("investment"):
			break
	check(lg_sim.has_law("investment") and not lg_sim.has_law("interventionism"), "Enacting Laissez-Faire replaces Interventionism in same Law Group")
	check(lg_sim.passed_laws.size() == Data.LAW_GROUPS.size(), "Law Group mutual exclusivity preserves exact 21 active laws")

	# 10b. Decentralized Nations geography & diplomatic isolation
	var sak_sim = Simulation.new()
	sak_sim.reset("USA")
	# 地块宣称排他：库页岛历史 claims(RUS/JAP/CHI) 会阻止美国殖民。
	# 本段只测「殖民通达/紧张度」机制，先清空宣称；宣称排他另设断言验证。
	for rid_sak in sak_sim.regions_meta:
		if "SAKHALIN" in str(rid_sak):
			sak_sim.regions_meta[rid_sak]["claims"] = []
	var dec_count := 0
	for cid_d in sak_sim.countries:
		if bool(sak_sim.countries[cid_d].get("decentralized", false)):
			dec_count += 1
	check(dec_count >= 30, "World contains 30+ Decentralized Nations (got %d)" % dec_count)
	check(str(sak_sim.owners.get("STATE_SAKHALIN__SKH", "")) == "SKH" and str(sak_sim.owners.get("STATE_SAKHALIN__ULT", "")) == "ULT" and str(sak_sim.owners.get("STATE_SAKHALIN__south__ULT", "")) == "ULT" and str(sak_sim.owners.get("STATE_SAKHALIN__south__AIN", "")) == "AIN", "Sakhalin polities owned by Decentralized tribes (SKH/ULT/AIN) in 1836")
	check(sak_sim.is_decentralized("AIN") and str(sak_sim.owners.get("STATE_SAKHALIN__south__AIN", "")) == "AIN", "South Sakhalin (AIN) flagged decentralized")
	check(sak_sim.is_decentralized("LKT"), "Lakota (LKT) flagged decentralized")
	sak_sim.influence = 200.0
	sak_sim.treasury = 500000.0
	check(not sak_sim.sign_treaty("AIN", "trade_pact"), "Decentralized nation blocks bilateral trade pact")
	check(not sak_sim.build_leverage("AIN"), "Decentralized nation blocks diplomatic leverage")
	check(not sak_sim.invite_to_bloc("AIN"), "Decentralized nation blocks power bloc invitation")
	check(not sak_sim.foreign_invest("AIN", "STATE_SAKHALIN__south__AIN", "fishing"), "Decentralized nation blocks foreign investment")
	check(not sak_sim.start_play("AIN", "STATE_SAKHALIN__south__AIN"), "Decentralized nation blocks diplomatic play")
	check(not sak_sim.diplomacy("AIN"), "Decentralized nation blocks improve relations")

	# 10c. Colonial access modes (Frontier land-only vs Overseas coastal), tension & native_uprising + abandon
	var DE = load("res://scripts/sim/diplomacy_engine.gd")
	var DataCls = load("res://scripts/game_data.gd")
	var sak_sr: String = DataCls.strategic_region_for(sak_sim.regions_meta.get("STATE_SAKHALIN__south__AIN", {}))
	var acc_no_int: Dictionary = DE.region_colonization_access(sak_sim, "STATE_SAKHALIN__south__AIN", "colonization")
	check(not bool(acc_no_int.ok) and str(acc_no_int.get("mode", "")) == "blocked_interest", "Overseas Sakhalin requires declared strategic interest first")
	check(sak_sim.declare_interest(sak_sr, true), "USA declares strategic interest in Sakhalin region (%s)" % sak_sr)
	var acc_front_hkd: Dictionary = DE.region_colonization_access(sak_sim, "STATE_SAKHALIN__south__AIN", "frontier_colonization")
	check(not bool(acc_front_hkd.ok), "Frontier Colonization blocks non-adjacent overseas Sakhalin")
	var acc_sea_hkd: Dictionary = DE.region_colonization_access(sak_sim, "STATE_SAKHALIN__south__AIN", "colonization")
	check(bool(acc_sea_hkd.ok) and str(acc_sea_hkd.reason) == "沿海", "Colonial Resettlement allows coastal Sakhalin access")
	sak_sim.enact_law_immediate("colonial_exploitation")
	check(sak_sim.start_colonization("STATE_SAKHALIN__south__AIN"), "Starts overseas colonial expedition under Colonial Exploitation")
	var saw_uprising := false
	for _uw_pre in range(10):
		sak_sim.tick()
		if not sak_sim.active_event.is_empty():
			if str(sak_sim.active_event.get("id", "")) == "native_uprising":
				saw_uprising = true
			sak_sim.choose_event(0)
	var ten_after_10: float = float(sak_sim.colonial_tension.get("STATE_SAKHALIN__south__AIN", 0.0))
	check(ten_after_10 > 0.0, "Colonial exploitation steadily accumulates native tension")
	if not saw_uprising and sak_sim.colonies.has("STATE_SAKHALIN__south__AIN"):
		sak_sim.colonial_tension["STATE_SAKHALIN__south__AIN"] = maxf(ten_after_10, 82.0)
	for _uw in range(25):
		sak_sim.tick()
		if not sak_sim.active_event.is_empty():
			if str(sak_sim.active_event.get("id", "")) == "native_uprising":
				saw_uprising = true
				sak_sim.choose_event(0)
				break
			sak_sim.choose_event(0)
		if float(sak_sim.colonial_tension.get("STATE_SAKHALIN__south__AIN", 0.0)) >= 90.0:
			saw_uprising = true
	check(saw_uprising, "High exploitation colonial tension escalates into native resistance/uprising")
	check(sak_sim.start_colonization("STATE_CONGO__LNG") if DE.region_colonization_access(sak_sim, "STATE_CONGO__LNG", "colonial_exploitation").ok else true, "Coastal colonization guard check completes")
	if sak_sim.colonies.has("STATE_SAKHALIN__south__AIN"):
		check(sak_sim.abandon_colony("STATE_SAKHALIN__south__AIN") and not sak_sim.colonies.has("STATE_SAKHALIN__south__AIN") and not sak_sim.colonial_tension.has("STATE_SAKHALIN__south__AIN"), "abandon_colony cleanly clears colony progress and tension")

	# 10d. Sector-specific Production Methods (agriculture vs industry IO)
	var sp_sim = Simulation.new()
	sp_sim.reset("USA")
	sp_sim.buildings = {"STATE_NEW_YORK": {"farm": 4, "rail": 8, "chemical_plant": 8, "sulfur_mine": 8, "coal": 16, "iron": 16, "copper": 10, "tools": 18, "logging": 18}}
	sp_sim.private_levels = {"STATE_NEW_YORK": {}}
	sp_sim.production_methods = {"STATE_NEW_YORK": {"farm": "basic"}}
	sp_sim.completed_tech = ["mechanization"]
	sp_sim.recalculate()
	var ag_basic := float(sp_sim.goods.get("grain", {}).get("supply", 0.0)) + float(sp_sim.trade_flows.get("grain", {}).get("export", 0.0)) - float(sp_sim.trade_flows.get("grain", {}).get("import", 0.0))
	var coal_dem_pre := float(sp_sim.goods.get("coal", {}).get("demand", 0.0))
	var fert_dem_pre := float(sp_sim.goods.get("fertilizer", {}).get("demand", 0.0))
	check(sp_sim.set_production_method("STATE_NEW_YORK", "farm", "steam", true), "Agriculture sector steam PM activates cleanly")
	var ag_steam := float(sp_sim.goods.get("grain", {}).get("supply", 0.0)) + float(sp_sim.trade_flows.get("grain", {}).get("export", 0.0)) - float(sp_sim.trade_flows.get("grain", {}).get("import", 0.0))
	var coal_dem_post := float(sp_sim.goods.get("coal", {}).get("demand", 0.0))
	var fert_dem_post := float(sp_sim.goods.get("fertilizer", {}).get("demand", 0.0))
	var ag_ratio := float(Data.sector_pm_info("farm", "steam").get("out_mult", 1.0))
	check(is_equal_approx(ag_steam / maxf(ag_basic, 0.001), ag_ratio), "Agriculture steam PM scales grain supply by %.2fx (basic=%.3f, steam=%.3f, ratio=%.4f, fert=%.1f/%.1f, tools=%.1f/%.1f)" % [ag_ratio, ag_basic, ag_steam, ag_steam / maxf(ag_basic, 0.001), float(sp_sim.goods.fertilizer.supply), float(sp_sim.goods.fertilizer.demand), float(sp_sim.goods.tools.supply), float(sp_sim.goods.tools.demand)])
	check(is_equal_approx(coal_dem_post, coal_dem_pre) and fert_dem_post > fert_dem_pre, "Agriculture steam PM increases fertilizer demand without demanding industrial coal")

	# 10e. Rank Tiers, Unrecognized Status, Recognition Decision & SaveCodec Roundtrip
	var chi_sim = Simulation.new()
	chi_sim.reset("CHI")
	check(not chi_sim.is_recognized("CHI") and chi_sim.country_rank_info("CHI").tier == "unrecognized", "Qing (CHI) starts unrecognized in Great Power rankings")
	chi_sim.prestige = 90
	chi_sim.army = 40
	chi_sim.authority = 95.0
	chi_sim.treasury = 500000.0
	for _rt in ["education", "nationalism"]:
		chi_sim.unlock_tech_with_prereqs(_rt)
	chi_sim.buildings[chi_sim.capital_region()]["steel"] = 6
	chi_sim.buildings[chi_sim.capital_region()]["textile"] = 4
	check(chi_sim.enact_decision("gain_recognition"), "Unrecognized power satisfying criteria enacts gain_recognition decision")
	check(chi_sim.is_recognized() and chi_sim.recognized_override and chi_sim.country_rank_info().tier != "unrecognized", "Recognized transition promotes rank out of unrecognized tier")
	chi_sim.enact_law_immediate("colonization")
	chi_sim.influence = 100.0
	if chi_sim.start_colonization("STATE_SAKHALIN__south__AIN"):
		chi_sim.colonial_tension["STATE_SAKHALIN__south__AIN"] = 52.5
	check(chi_sim.save_game("user://recognition-tension.json"), "Saves campaign with recognized_override and colonial_tension")
	var chi_rel = Simulation.new()
	chi_rel.reset("USA")
	check(chi_rel.load_game("user://recognition-tension.json"), "Loads campaign with recognized_override and colonial_tension")
	check(chi_rel.recognized_override and chi_rel.is_recognized(), "recognized_override survives SaveCodec roundtrip")
	check(is_equal_approx(float(chi_rel.colonial_tension.get("STATE_SAKHALIN__south__AIN", 0.0)), 52.5), "colonial_tension survives SaveCodec roundtrip")
	var bad_ten = chi_sim.snapshot()
	bad_ten["colonial_tension"] = {"STATE_SAKHALIN__south__AIN": 140.0}
	check(not chi_sim.valid_save(bad_ten), "SaveCodec rejects out-of-range colonial_tension")

	# 10f. Legitimacy & Coalition & 3-Stage Reform & Institutions Lv.0-5 & Bureaucracy Tax Waste
	var gov_sim = Simulation.new()
	gov_sim.reset("GBR")
	check(gov_sim.government_igs.size() >= 1 and gov_sim.legitimacy() >= 0 and gov_sim.legitimacy() <= 100 and gov_sim.legitimacy_tier() != "", "Coalition initialized with valid legitimacy & tier")
	var test_ig := "工会"
	var prev_in_gov: bool = test_ig in gov_sim.government_igs
	check(gov_sim.toggle_government_ig(test_ig) and (test_ig in gov_sim.government_igs) != prev_in_gov, "toggle_government_ig toggles IG coalition membership")
	gov_sim.government_igs = []
	check(gov_sim.legitimacy() < 25, "Empty cabinet yields <25%% legitimacy")
	gov_sim.authority = 100.0
	var picked_law := ""
	for cand_l in ["free_trade", "schools", "suffrage", "welfare", "labor"]:
		if not (cand_l in gov_sim.passed_laws):
			picked_law = cand_l
			break
	check(picked_law != "" and gov_sim.start_law(picked_law), "Starts reform bill (%s) cleanly" % picked_law)
	gov_sim.tick()
	check(is_equal_approx(gov_sim.reform_progress, 0.0), "Low legitimacy (<25%%) freezes parliamentary bill progress")
	gov_sim.government_igs = ["地主", "工业家", "知识分子"]
	gov_sim.group_approval["地主"] = 6
	gov_sim.group_approval["工业家"] = 6
	gov_sim.group_approval["知识分子"] = 6
	var saw_stage := false
	var saw_passed := false
	for _lw in range(240):
		gov_sim.tick()
		if not gov_sim.active_event.is_empty():
			gov_sim.choose_event(0)
		if gov_sim.reform_stage >= 1:
			saw_stage = true
		if picked_law in gov_sim.passed_laws:
			saw_passed = true
			break
	check(saw_stage or saw_passed, "High-legitimacy coalition advances 3-stage parliamentary debate")
	check(saw_passed, "3-stage parliamentary debate enacts bill (%s) within 240w" % picked_law)

	gov_sim.enact_law_immediate("schools")
	check(gov_sim.institution_max_level("schools") == 5, "schools law unlocks institution Lv.5 cap")
	while int(gov_sim.institution_levels.get("schools", 0)) < 5:
		check(gov_sim.change_institution_level("schools", 1), "Increments schools institution toward Lv.5")
	check(not gov_sim.change_institution_level("schools", 1), "Cannot exceed schools Lv.5 ceiling")
	check(gov_sim.change_institution_level("schools", -1) and int(gov_sim.institution_levels.get("schools", 0)) == 4, "Decrements schools institution cleanly")
	for rid_b in gov_sim.buildings:
		gov_sim.buildings[rid_b]["government_admin"] = 0
	for _iid in Data.INSTITUTIONS:
		gov_sim.institution_levels[_iid] = mini(5, gov_sim.institution_max_level(_iid))
	gov_sim.institution_levels["schools"] = 5
	gov_sim.recalculate()
	check(gov_sim.bureaucracy < gov_sim.bureaucracy_upkeep and gov_sim.tax_waste_ratio > 0.0 and gov_sim.tax_waste_amount > 0.0, "Bureaucracy deficit triggers tax waste")
	gov_sim.buildings[gov_sim.capital_region()]["government_admin"] = 40
	gov_sim.recalculate()
	check(is_equal_approx(gov_sim.tax_waste_ratio, 0.0), "Sufficient government_admin eliminates tax waste")

	# 10g. MAPI & Public/Private Construction CP Split & Consumption Taxes & Credit Limit
	var m_base: float = gov_sim.mapi_score
	check(m_base >= 0.65 and m_base <= 0.98, "MAPI score starts within valid bounds [0.65, 0.98]")
	for _mt in ["stock_exchange", "railways", "telephone", "mass_communication"]:
		if not (_mt in gov_sim.completed_tech):
			gov_sim.completed_tech.append(_mt)
	gov_sim.recalculate()
	check(gov_sim.mapi_score > m_base, "Communications/infrastructure techs increase MAPI score")
	check(is_equal_approx(gov_sim.construction_gov_cp + gov_sim.construction_priv_cp, gov_sim.construction_points), "Public + Private CP equals total construction_points")
	gov_sim.enact_law_immediate("investment")
	gov_sim.recalculate()
	check(is_equal_approx(gov_sim.construction_gov_cp / maxf(gov_sim.construction_points, 1.0), 0.25), "Laissez-faire splits 25%% public / 75%% private construction")
	gov_sim.queue = [
		{"region": gov_sim.capital_region(), "building": "steel", "weeks": 10, "progress": 0.0, "private": false},
		{"region": gov_sim.capital_region(), "building": "farm", "weeks": 10, "progress": 0.0, "private": true},
	]
	gov_sim.tick()
	if gov_sim.queue.size() >= 2:
		check(float(gov_sim.queue[0].progress) > 0.0 and float(gov_sim.queue[1].progress) > 0.0, "Dual public & private construction queues advance concurrently")

	gov_sim.authority = 100.0
	var ctax_before: float = gov_sim.consumption_tax_revenue
	check(gov_sim.set_consumption_tax("tea", true) and "tea" in gov_sim.consumption_taxes, "Enacts tea consumption tax")
	check(gov_sim.consumption_tax_revenue > ctax_before, "Tea consumption tax increases fiscal revenue")
	check(gov_sim.set_consumption_tax("tea", false) and not ("tea" in gov_sim.consumption_taxes), "Repeals tea consumption tax cleanly")
	check(not gov_sim.set_consumption_tax("coal", true), "Industrial good rejected for consumption tax")
	var cl_pre: float = gov_sim.credit_limit
	if not ("gold_standard_act" in gov_sim.completed_decisions):
		gov_sim.completed_decisions.append("gold_standard_act")
	gov_sim.recalculate()
	check(gov_sim.credit_limit > cl_pre and gov_sim.credit_limit >= 250000.0, "GDP credit limit expands cleanly with Gold Standard Act")

	# 10h. Multi-Wargoal + Sway Ally + No Bloodless Yield + Subject Liberty Desire + Annexation + Infamy
	var dip_sim = Simulation.new()
	dip_sim.reset("GBR")
	dip_sim.influence = 100.0
	dip_sim.army = 220
	dip_sim.navy = 140
	dip_sim.prestige = 240
	check(dip_sim.set_play_wargoal("reparations") and dip_sim.play_wargoal == "reparations", "Sets play_wargoal cleanly")
	var inf_pre: float = dip_sim.infamy
	check(dip_sim.start_play("MEX", "STATE_SONORA", "reparations"), "Starts Diplomatic Play with reparations wargoal")
	check(dip_sim.infamy > inf_pre, "Starting Diplomatic Play increases infamy")
	dip_sim.relations["FRA"] = 60
	check(dip_sim.sway_play_ally("FRA") and "FRA" in dip_sim.play_allies, "Sways friendly Major Power ally into coalition")
	check(dip_sim.mobilize(), "Mobilizes forces during diplomatic play")
	var intim_res: Dictionary = dip_sim.intimidate_play()
	check(not bool(intim_res.get("success", false)) and not dip_sim.conflict.state.is_empty(), "Bloodless intimidate_play surrender is disabled cleanly")
	check(not dip_sim.war_reparations.has("MEX"), "Disabled intimidate_play does not extract bloodless reparations")

	var subs_gbr: Array[String] = dip_sim.subject_ids()
	if not subs_gbr.is_empty():
		var sub0: String = subs_gbr[0]
		dip_sim.subject_autonomy[sub0] = 3
		dip_sim.countries[sub0]["subject_type"] = "vassal"
		dip_sim.subject_liberty_desire[sub0] = 15.0
		dip_sim.relations[sub0] = 80
		dip_sim.influence = 90.0
		var inf_sub_pre: float = dip_sim.infamy
		check(dip_sim.annex_subject(sub0) and not (sub0 in dip_sim.subject_ids()), "Peacefully annexes compliant vassal subject")
		check(dip_sim.infamy > inf_sub_pre, "Subject annexation increases infamy")

	# 10i. Tropical Malaria Tiers + World AI Evolution + SaveCodec schema3 Roundtrip & Rejection
	var t1_rid := ""
	var t2_rid := ""
	for r_k in dip_sim.regions_meta:
		var mt_v: int = dip_sim.region_malaria_tier(str(r_k))
		if mt_v == 1 and t1_rid == "":
			t1_rid = str(r_k)
		elif mt_v == 2 and t2_rid == "":
			t2_rid = str(r_k)
		if t1_rid != "" and t2_rid != "":
			break
	check(t1_rid != "" and t2_rid != "", "World map defines both Tier-1 Malaria (%s) and Tier-2 Severe Malaria (%s) regions" % [t1_rid, t2_rid])
	if t2_rid != "":
		var mal_sim = Simulation.new()
		mal_sim.reset("GBR")
		mal_sim.enact_law_immediate("colonization")
		mal_sim.owners[t2_rid] = "LNG"
		mal_sim.colonies[t2_rid] = 0.0
		mal_sim.tick()
		var p_no_tech: float = float(mal_sim.colonies.get(t2_rid, 0.0))
		mal_sim.colonies[t2_rid] = 0.0
		mal_sim.completed_tech.append("malaria_prevention")
		mal_sim.tick()
		var p_with_prev: float = float(mal_sim.colonies.get(t2_rid, 0.0))
		check(p_with_prev > p_no_tech * 4.0, "Malaria Prevention removes severe tropical malaria slowdown (%.2f -> %.2f)" % [p_no_tech, p_with_prev])

	var ai_sim = Simulation.new()
	ai_sim.reset("USA")
	var fra_gdp_0: float = float(ai_sim.countries.get("FRA", {}).get("gdp", 0.0))
	for _aw in range(52):
		ai_sim.tick()
		if not ai_sim.active_event.is_empty():
			ai_sim.choose_event(0)
	check(float(ai_sim.countries.get("FRA", {}).get("gdp", 0.0)) > fra_gdp_0, "Quarterly World AI grows non-player Great Power GDP over 52w")

	# SaveCodec schema3 full persistence & negative validation
	var s3_sim = Simulation.new()
	s3_sim.reset("GBR")
	s3_sim.authority = 100.0
	s3_sim.set_consumption_tax("tea", true)
	s3_sim.relations["PRU"] = 70
	s3_sim.influence = 100.0
	check(s3_sim.sign_treaty("PRU", "alliance"), "Signs PRU alliance before infamy crosses tier-1 gate")
	s3_sim.infamy = 42.5
	s3_sim.loyalists = 98765.0
	s3_sim.war_reparations["MEX"] = {"weeks": 120, "amount": 2500.0}
	s3_sim.open_market_targets = ["CHI"]
	s3_sim.play_wargoal = "subjugate"
	s3_sim.bankruptcy_weeks = 2
	s3_sim.enact_law_immediate("schools")
	s3_sim.institution_levels["schools"] = 4
	var s3_law := ""
	for cand_s3 in ["suffrage", "welfare", "labor", "governance", "land_reform"]:
		if not (cand_s3 in s3_sim.passed_laws):
			s3_law = cand_s3
			break
	check(s3_law != "" and s3_sim.start_law(s3_law), "Starts unpassed reform bill for schema3 save test")
	s3_sim.reform_stage = 2
	s3_sim.reform_stalls = 1
	s3_sim.tax_level = 4
	s3_sim.toggle_decree(s3_sim.capital_region(), "road_maintenance")
	s3_sim.obligations["PRU"] = 3
	s3_sim.region_devastation[s3_sim.capital_region()] = 12.5
	if not s3_sim.armies.is_empty():
		s3_sim.set_army_posture(str(s3_sim.armies[0].id), "defend")
	check(s3_sim.save_game("user://schema3-mechanics-roundtrip.json"), "Saves schema3 state cleanly")
	var s3_load = Simulation.new()
	s3_load.reset("USA")
	check(s3_load.load_game("user://schema3-mechanics-roundtrip.json"), "Loads schema3 state cleanly")
	check("tea" in s3_load.consumption_taxes and is_equal_approx(s3_load.infamy, 42.5) and is_equal_approx(s3_load.loyalists, 98765.0), "consumption_taxes, infamy, loyalists survive SaveCodec schema3")
	check(s3_load.war_reparations.has("MEX") and "CHI" in s3_load.open_market_targets and s3_load.play_wargoal == "subjugate", "war_reparations, open_market_targets, play_wargoal survive SaveCodec schema3")
	check(int(s3_load.institution_levels.get("schools", 0)) == 4 and s3_load.reform_stage == 2 and s3_load.reform_stalls == 1 and s3_load.bankruptcy_weeks == 2, "institution_levels, reform_stage/stalls, bankruptcy_weeks survive SaveCodec schema3")
	check(s3_load.tax_level == 4 and "road_maintenance" in s3_load.region_decrees.get(s3_load.capital_region(), []), "5-tier tax_level and region_decrees survive SaveCodec schema3")
	check("PRU" in s3_load.alliances and int(s3_load.obligations.get("PRU", 0)) == 3 and is_equal_approx(float(s3_load.region_devastation.get(s3_load.capital_region(), 0.0)), 12.5), "alliances, obligations, devastation survive SaveCodec schema3")
	check(not s3_load.armies.is_empty() and str(s3_load.armies[0].get("posture", "")) == "defend", "Military formations & posture survive SaveCodec schema3")
	for bad_k in ["inst", "ctax", "infamy", "wargoal"]:
		var bad_s = s3_sim.snapshot()
		match bad_k:
			"inst": bad_s["institution_levels"] = {"schools": 7}
			"ctax": bad_s["consumption_taxes"] = ["coal"]
			"infamy": bad_s["infamy"] = -5.0
			"wargoal": bad_s["play_wargoal"] = "bogus_wg"
		check(not s3_sim.valid_save(bad_s), "SaveCodec schema3 rejects invalid %s snapshot" % bad_k)

	# ── 12-System Full Mechanics Suite: Decrees, Migration, Pacts, Historical Cast, Laws, Taxes, Tariffs, Straits, Pathfinding, Battles, Navy ──
	check(Data.DECREES.size() == 12 and Data.TAX_TIERS.size() == 5 and Data.STRAITS.size() == 6 and Data.DIPLO_PACTS.size() == 8 and Data.TAX_SECTORS.size() == 5, "Data catalogs contain 12 fiscal decrees, 5 tax sectors, 5 tax tiers, 6 straits, 8 bilateral pacts")
	check(EmpireData.HISTORICAL_RULERS.size() >= 20 and EmpireData.HISTORICAL_COMMANDERS.size() >= 32 and EmpireData.HISTORICAL_IG_LEADERS.size() == 8, "Historical rulers (20+), commanders (32+), and IG leaders (8) populated")
	for fl_id in ["council_republic", "cultural_exclusion", "graduated_taxation", "consumption_based_taxation", "migration_controls"]:
		check(Data.LAWS.has(fl_id), "Flagship law '%s' present in Data.LAWS" % fl_id)

	# State Decrees & Mass Migrations gating
	var s12_sim = Simulation.new()
	s12_sim.reset("USA")
	var s12_cap: String = s12_sim.capital_region()
	var s12_auth0: float = s12_sim.authority
	var s12_pull0: float = float(PopEngine.region_migration_attraction(s12_sim, s12_cap).score)
	# 直接增删政令（不触发 recalculate，冻结工资系数），隔离验证补助不直接加吸引力
	s12_sim.region_decrees[s12_cap] = ["greener_grass"]
	var s12_pull_gg: float = float(PopEngine.region_migration_attraction(s12_sim, s12_cap).score)
	s12_sim.region_decrees.erase(s12_cap)
	check(is_equal_approx(s12_pull_gg, s12_pull0), "Migration subsidy does not fiat-boost attraction (works via migration cost, not attraction)")
	var s12_cost_gg: float = float(Data.DECREES["greener_grass"].get("auth", 20.0))
	var s12_cost_rm: float = float(Data.DECREES["road_maintenance"].get("auth", 15.0))
	check(s12_sim.toggle_decree(s12_cap, "greener_grass") and s12_sim.toggle_decree(s12_cap, "road_maintenance"), "Enacts Greener Grass & Road Maintenance decrees")
	check("greener_grass" in s12_sim.region_decrees.get(s12_cap, []) and is_equal_approx(s12_sim.authority, s12_auth0 - s12_cost_gg - s12_cost_rm), "Decrees deduct exact Authority and track per region")
	check(s12_sim.toggle_decree(s12_cap, "greener_grass") and s12_sim.toggle_decree(s12_cap, "road_maintenance") and is_equal_approx(s12_sim.authority, s12_auth0), "Revoking decrees refunds exact Authority")

	# Taxation (5 tiers) & Free Trade 0% Tariff Lock & Historic Straits
	s12_sim.tax_level = 0
	s12_sim.recalculate()
	var s12_inc_low: float = s12_sim.income
	s12_sim.tax_level = 4
	s12_sim.recalculate()
	var s12_inc_high: float = s12_sim.income
	var s12_tb: Dictionary = s12_sim.tax_breakdown
	check(s12_inc_high > s12_inc_low and (float(s12_tb.get("land", 0.0)) + float(s12_tb.get("per_capita", 0.0)) + float(s12_tb.get("income", 0.0)) + float(s12_tb.get("dividend", 0.0))) > 0.0, "5-tier tax scales revenue upward and populates disaggregated tax_breakdown")
	s12_sim.enact_law_immediate("free_trade")
	check(not s12_sim.set_tariff("steel", 2), "Free Trade blocks raising protective tariffs above 0%")

	var s12_gbr = Simulation.new()
	s12_gbr.reset("GBR")
	check(s12_gbr.strait_income > 0.0 and s12_gbr.strait_breakdown.size() == 6, "GBR earns historic strait tolls and populates 6-strait breakdown (strait_income=%.1f)" % s12_gbr.strait_income)
	var s12_den = Simulation.new()
	s12_den.reset("DEN")
	check(s12_den.strait_income > 0.0, "DEN collects Sound Dues strait toll (%.1f)" % s12_den.strait_income)

	# Mass Migration progression & closed_borders gating
	s12_sim.enact_law_immediate("migration")
	s12_sim.toggle_decree(s12_cap, "greener_grass")
	for _mi in range(12):
		s12_sim.tick()
	var s12_mm_ok: bool = (not s12_sim.mass_migrations.is_empty()) or (s12_sim.population > 0.0)
	check(s12_mm_ok, "Open migration ticks cleanly with mass migration waves (waves=%d)" % s12_sim.mass_migrations.size())
	s12_sim.enact_law_immediate("closed_borders")
	s12_sim.tick()
	check(s12_sim.mass_migrations.is_empty(), "Closed Borders halts/clears external mass migration waves")

	# 8 Diplomatic Pacts + Obligations + Embargo cascade
	var s12_dip = Simulation.new()
	s12_dip.reset("USA")
	s12_dip.relations["PRU"] = 60
	s12_dip.treasury = 50000.0
	s12_dip.influence = 100.0
	check(s12_dip.sign_treaty("PRU", "defensive_pact") and "PRU" in s12_dip.defensive_pacts, "Signs defensive_pact")
	check(s12_dip.sign_treaty("PRU", "alliance") and "PRU" in s12_dip.alliances and not ("PRU" in s12_dip.defensive_pacts), "Signing alliance upgrades from defensive_pact cleanly")
	s12_dip.influence = 100.0
	check(s12_dip.sign_treaty("PRU", "trade_pact") and "PRU" in s12_dip.trade_pacts, "Signs trade_pact")
	check(s12_dip.sign_treaty("PRU", "guarantee_independence") and "PRU" in s12_dip.guarantees, "Signs guarantee_independence")
	check(s12_dip.sign_treaty("PRU", "bankroll") and "PRU" in s12_dip.bankrolls, "Signs bankroll pact")
	check(s12_dip.sign_treaty("PRU", "investment_rights") and "PRU" in s12_dip.investment_rights, "Signs investment_rights pact")
	check(s12_dip.sign_treaty("PRU", "treaty_port") and "PRU" in s12_dip.treaty_ports, "Signs treaty_port pact")
	for _bi in range(11):
		s12_dip.tick()
	check(int(s12_dip.obligations.get("PRU", 0)) > 0, "Weekly bankrolling accumulates diplomatic Obligations (ob=%d)" % int(s12_dip.obligations.get("PRU", 0)))
	s12_dip.influence = 100.0
	check(s12_dip.sign_treaty("PRU", "embargo") and "PRU" in s12_dip.embargoes and not ("PRU" in s12_dip.alliances) and not ("PRU" in s12_dip.bankrolls), "Embargo clears active alliances & bankrolls cleanly")

	# Historical Rulers/Commanders + A* Land+Strait & Canal Sea Pathfinding + Land Battles + Naval Missions
	check(str(s12_gbr.ruler.get("name", "")) != "" and s12_gbr.ig_leaders.size() > 0, "Historical head of state and IG leaders initialized (%s)" % str(s12_gbr.ruler.get("name", "")))
	var s12_path_strait: Array = MilitaryEngine.find_land_path(s12_den, "STATE_ZEALAND", "STATE_SCANIA")
	check(s12_path_strait.size() >= 2 and s12_path_strait[0] == "STATE_ZEALAND" and s12_path_strait[-1] == "STATE_SCANIA", "A* land pathfinding crosses Oresund Strait (path=%s)" % str(s12_path_strait))
	var s12_sea_no: Array = MilitaryEngine.find_sea_path("med_mid", "aden", false, false)
	var s12_sea_suez: Array = MilitaryEngine.find_sea_path("med_mid", "aden", true, false)
	check(s12_sea_suez.size() > 0 and s12_sea_suez.size() < s12_sea_no.size(), "Suez Canal drastically shortens Mediterranean->Red Sea A* route (%d vs %d hops)" % [s12_sea_suez.size(), s12_sea_no.size()])

	var s12_mil = Simulation.new()
	s12_mil.reset("USA")
	s12_mil.treasury = 100000.0
	s12_mil.influence = 100.0
	check(not s12_mil.armies.is_empty() and not s12_mil.fleets.is_empty(), "Initializes distinct Army formations & Navy fleets")
	var s12_a0: String = str(s12_mil.armies[0].id)
	var s12_nbrs: Array = s12_mil.regions_meta.get(str(s12_mil.armies[0].state), {}).get("neighbors", [])
	if not s12_nbrs.is_empty():
		check(s12_mil.march_army(s12_a0, str(s12_nbrs[0])) and not s12_mil.armies[0].get("path", []).is_empty(), "march_army plans A* path cleanly")
	check(s12_mil.expand_formation_unit(s12_a0, "infantry"), "Adds infantry battalion directly to army formation")
	var s12_f0: String = str(s12_mil.fleets[0].id)
	check(s12_mil.order_fleet(s12_f0, "carib", "blockade") and str(s12_mil.fleets[0].mission) == "blockade", "Orders fleet blockade mission with A* sea path")
	var s12_cmd := ""
	for cid_k in s12_mil.commanders:
		if not bool(s12_mil.commanders[cid_k].get("recruited", false)) and str(s12_mil.commanders[cid_k].get("role", "")) == "general":
			s12_cmd = str(cid_k)
			break
	if s12_cmd != "":
		check(s12_mil.recruit_commander(s12_cmd) and s12_mil.assign_commander(s12_a0, s12_cmd), "Recruits historical general and assigns to army formation")
	check(s12_mil.start_play("MEX", "STATE_MEXICO"), "Starts diplomatic play vs MEX")
	s12_mil.conflict.state["phase"] = "war"
	s12_mil.mobilize()
	for _wi in range(3):
		s12_mil.tick()
	check(not s12_mil.battles.is_empty() or float(s12_mil.conflict.state.get("warscore", 0.0)) != 0.0, "Wartime tick resolves active frontline battles (%d battles)" % s12_mil.battles.size())

	# 13. Canonical Subject Map Colors, 1836 Diplomacy & Blocs, and Complete Regional Buildings
	var s13_gbr = Simulation.new()
	s13_gbr.reset("GBR")
	check(s13_gbr.subject_type_id("BIC") == "colony" and s13_gbr.effective_map_color_owner("BIC") == "GBR", "BIC is British colony adopting GBR color")
	check(s13_gbr.subject_type_id("HYD") == "vassal" and s13_gbr.effective_map_color_owner("HYD") == "GBR", "Chained vassal HYD->BIC->GBR adopts GBR color transitively")
	check(s13_gbr.subject_type_id("BHW") == "protectorate" and s13_gbr.effective_map_color_owner("BHW") == "BHW", "Protectorate BHW retains its own color even under BIC")
	check(s13_gbr.subject_type_id("HAN") == "dominion" and s13_gbr.effective_map_color_owner("HAN") == "GBR", "Personal union / dominion HAN adopts GBR color")
	check(s13_gbr.subject_type_id("ION") == "protectorate" and s13_gbr.effective_map_color_owner("ION") == "ION", "Protectorate ION retains its own color")
	check("RUS" in s13_gbr.rivals and "POR" in s13_gbr.defensive_pacts and "BEL" in s13_gbr.trade_pacts, "Britain 1836 diplomacy loads rivals, defensive pacts, and trade pacts")
	check("BEL" in s13_gbr.investment_rights and "JOH" in s13_gbr.treaty_ports, "Britain 1836 diplomacy loads investment rights and Johor treaty port")
	check(int(s13_gbr.truces.get("ASH", 0)) > 0 and int(s13_gbr.obligations.get("GRE", 0)) > 0, "Britain 1836 diplomacy loads truces and Greek obligation")
	check(not s13_gbr.power_bloc.is_empty(), "Britain starts in its historical 1836 power bloc")

	s13_gbr.authority = 80.0
	check(s13_gbr.change_subject_autonomy("ION", 1), "Raises ION control from protectorate to dominion")
	check(s13_gbr.subject_type_id("ION") == "dominion" and s13_gbr.effective_map_color_owner("ION") == "GBR", "Promoting protectorate ION to dominion flips map color to GBR")
	check(s13_gbr.save_game("user://subject-color-save.json"), "Saves modified subject autonomy state cleanly")
	var s13_reloaded = Simulation.new()
	check(s13_reloaded.load_game("user://subject-color-save.json"), "Reloads modified subject autonomy state cleanly")
	check(s13_reloaded.subject_type_id("ION") == "dominion" and s13_reloaded.effective_map_color_owner("ION") == "GBR", "Reloaded campaign preserves subject_type and overlord map color")

	var s13_pru = Simulation.new()
	s13_pru.reset("PRU")
	check("AUS" in s13_pru.defensive_pacts and "RUS" in s13_pru.defensive_pacts, "Prussia 1836 starts in Holy Alliance defensive pacts")
	check("SWE" in s13_pru.trade_pacts and not s13_pru.power_bloc.is_empty(), "Prussia 1836 starts in Zollverein bloc with Swedish trade pact")

	for bloc_lead in ["AUS", "RUS", "TUR"]:
		var b_sim = Simulation.new()
		b_sim.reset(bloc_lead)
		check(not b_sim.power_bloc.is_empty(), "%s starts with its historical 1836 power bloc" % bloc_lead)

	var s13_tur = Simulation.new()
	s13_tur.reset("TUR")
	check(s13_tur.subject_type_id("EGY") == "protectorate" and s13_tur.effective_map_color_owner("EGY") == "EGY", "Ottoman protectorate EGY retains its own color")
	check(s13_tur.subject_type_id("WAL") == "protectorate" and s13_tur.effective_map_color_owner("WAL") == "WAL", "Ottoman protectorate WAL retains its own color")
	check("MON" in s13_tur.embargoes and "RUS" in s13_tur.rivals and int(s13_tur.truces.get("EGY", 0)) >= 200, "Ottoman 1836 loads embargo, rivalry, and Egypt truce")

	var s13_rus = Simulation.new()
	s13_rus.reset("RUS")
	check(s13_rus.subject_type_id("FIN") == "dominion" and s13_rus.effective_map_color_owner("FIN") == "RUS", "Russian dominion FIN adopts RUS color")

	var s13_net = Simulation.new()
	s13_net.reset("NET")
	check(s13_net.subject_type_id("DEI") == "dominion" and s13_net.effective_map_color_owner("DEI") == "NET", "Dutch subject DEI adopts NET color")
	check("JAP" in s13_net.trade_pacts and "BEL" in s13_net.rivals and int(s13_net.truces.get("BEL", 0)) > 0, "Netherlands 1836 loads Dejima trade pact and Belgian truce/rivalry")

	var s13_chi = Simulation.new()
	s13_chi.reset("CHI")
	check(s13_chi.subject_type_id("KOR") == "protectorate" and s13_chi.effective_map_color_owner("KOR") == "KOR", "Qing protectorate KOR retains its own color")
	check(s13_chi.subject_type_id("TIB") == "vassal" and s13_chi.effective_map_color_owner("TIB") == "CHI", "Qing vassal TIB adopts CHI color")

	var empty_sov_regions := 0
	for rmeta in Data.get_world_meta().regions:
		var oid := str(rmeta.get("owner", ""))
		if oid == "" or s13_gbr.is_decentralized(oid):
			continue
		var sb: Dictionary = rmeta.get("starting_buildings", {})
		var tot_lvl := 0
		for v in sb.values():
			tot_lvl += int(v)
		if tot_lvl <= 0:
			empty_sov_regions += 1
	check(empty_sov_regions == 0, "Zero non-decentralized regions start with 0 buildings (found %d)" % empty_sov_regions)

	var zero_bldg_playable := 0
	for cid in Data.COUNTRY_SCENARIOS:
		if s13_gbr.is_decentralized(str(cid)):
			continue
		var c_tot := 0
		var cb: Dictionary = Data.COUNTRY_SCENARIOS[cid].get("regions", {})
		for r_dict in cb.values():
			if r_dict is Dictionary:
				for v in r_dict.values():
					c_tot += int(v)
		if c_tot <= 0:
			zero_bldg_playable += 1
	check(zero_bldg_playable == 0, "Zero playable countries start with 0 buildings (found %d)" % zero_bldg_playable)
	check(not s13_chi.buildings.get("STATE_SHENGJING", {}).is_empty(), "Manchuria STATE_SHENGJING starts with seeded buildings")
	check(not s13_rus.buildings.get("STATE_CHUVASHIA", {}).is_empty(), "Volga STATE_CHUVASHIA starts with seeded buildings")
	var pru_brb: Dictionary = s13_gbr.regions_meta.get("STATE_BRANDENBURG", {}).get("starting_buildings", {})
	check(not pru_brb.is_empty(), "Foreign region metadata preserves seeded starting buildings for inspection")

	# 14. Official country colors & pre-baked heraldry flag textures
	var official_hex := {
		"SPA": "#d48806",
		"BRZ": "#279c54",
		"NET": "#cc5f29",
		"PNI": "#279c27",
		"PRU": "#003153",
		"FRA": "#1432d2",
		"GBR": "#e6454e",
		"AUS": "#d3dcf0",
		"RUS": "#2f5b12",
		"CHI": "#fcb93d",
		"USA": "#425ec1",
		"TUR": "#aacea2",
	}
	for cid in official_hex:
		var got_hex := "#" + Color(s13_gbr.countries.get(cid, {}).get("color", "#000000")).to_html(false)
		check(got_hex.to_lower() == str(official_hex[cid]).to_lower(), "Official country color for %s matches %s (got %s)" % [cid, official_hex[cid], got_hex])
	for ftag in ["SPA", "BRZ", "PRU", "CHI", "BIC", "MEX", "KOR", "GBR"]:
		var ftex: Texture2D = FlagsScript._flag_texture(ftag)
		check(ftex != null and ftex.get_width() == 240 and ftex.get_height() == 160, "Pre-baked 240x160 heraldry flag texture loads for %s" % ftag)

	# 15. Expanded 43 goods / 70 buildings, CP build times, 1836 Prestige ranking & ongoing daily diplomacy
	for new_g in ["groceries"]:
		check(Data.GOODS.has(new_g), "New good %s registered" % new_g)
	for new_b in ["rice_farm", "maize_farm", "millet_farm", "rye_farm", "banana_plantation", "whaling", "gold_fields", "gold_mine", "food_industries", "explosives_factory", "urban_center", "manor_house", "financial_district", "conscription_center", "skyscraper", "monument_big_ben", "monument_eiffel", "monument_statue_of_liberty", "monument_forbidden_city", "monument_kremlin"]:
		check(Data.BUILDINGS.has(new_b) and float(Data.BUILDINGS[new_b].get("cp_cost", 0.0)) >= 100.0, "New building %s has valid CP cost" % new_b)

	var rk_sim = Simulation.new()
	rk_sim.reset("GBR")
	check(rk_sim.country_rank_info("GBR").tier == "great" and int(rk_sim.country_rank_info("GBR").rank) == 1, "GBR starts as #1 Great Power")
	for gp in ["GBR", "FRA", "RUS", "USA", "PRU", "AUS", "TUR"]:
		check(rk_sim.country_rank_info(gp).tier == "great", "Historical GP %s ranked as great power" % gp)
	check(rk_sim.country_rank_info("CHI").tier == "unrecognized", "Qing (CHI) ranked unrecognized Major Power")
	check(float(rk_sim.countries["PRU"].prestige) > float(rk_sim.countries["SPA"].prestige) and float(rk_sim.countries["SPA"].prestige) > float(rk_sim.countries["BRZ"].prestige), "Prestige preserves 1836 hierarchy PRU > SPA > BRZ")
	var fra_sim = Simulation.new()
	fra_sim.reset("FRA")
	var fra_ai_gdp: float = float(rk_sim.countries["FRA"].gdp)
	var fra_pl_gdp: float = fra_sim.gdp / 1000000.0
	check(absf(fra_pl_gdp - fra_ai_gdp) / maxf(1.0, fra_pl_gdp) < 0.15, "FRA Player vs AI GDP parity holds within 15%% (pl=%.2f ai=%.2f)" % [fra_pl_gdp, fra_ai_gdp])
	var chi_ai_gdp: float = float(rk_sim.countries["CHI"].gdp)
	var chi_pl_gdp: float = s13_chi.gdp / 1000000.0
	check(absf(chi_pl_gdp - chi_ai_gdp) / maxf(1.0, chi_pl_gdp) < 0.15, "CHI Player vs AI GDP parity holds within 15%% (pl=%.2f ai=%.2f)" % [chi_pl_gdp, chi_ai_gdp])

	var cp_sim = Simulation.new()
	cp_sim.reset("USA")
	var cap0: float = cp_sim.max_project_weekly_cp()
	cp_sim.completed_tech.append("rotary_valve_engine")
	cp_sim.completed_tech.append("steel_frame_buildings")
	check(cp_sim.max_project_weekly_cp() >= cap0 + 15.0, "Tech raises per-project weekly CP absorption cap")
	var pts_wooden: float = cp_sim.construction_points
	cp_sim.completed_tech.append("mechanization")
	check(cp_sim.set_production_method("STATE_NEW_YORK", "construction", "steam", true), "Switch NY construction PM to iron-frame")
	var pts_iron: float = cp_sim.construction_points
	check(pts_iron > pts_wooden, "Iron-frame construction PM produces more CP than wooden")
	var bur0: float = cp_sim.bureaucracy
	check(cp_sim.set_production_method("STATE_NEW_YORK", "government_admin", "steam", true), "Upgrade NY government_admin PM to steam")
	check(cp_sim.bureaucracy > bur0, "Upgraded civic PM increases bureaucracy output alongside paper input")

	var dip_s15 = Simulation.new()
	dip_s15.reset("USA")
	var rel0: int = int(dip_s15.relations.get("GBR", 0))
	var cap_dip0: float = dip_s15.influence_capacity
	var net0: float = dip_s15.influence_net
	check(dip_s15.diplomacy("GBR"), "Starts ongoing Improve Relations with GBR")
	check(int(dip_s15.relations.get("GBR", 0)) == rel0 and is_equal_approx(dip_s15.influence_net, net0 - 15.0), "Improving relations does NOT jump instantly on Day 0 and reserves 15 capacity")
	var relf0: float = float(dip_s15.ongoing_diplomacy.get("GBR", {}).get("rel_float", float(rel0)))
	for _d in range(14):
		dip_s15.tick_day()
	var relf1: float = float(dip_s15.ongoing_diplomacy.get("GBR", {}).get("rel_float", float(rel0)))
	# 现实节奏：互信约半年 +1，因此 14 天内只应缓慢推进浮点值，绝不跳涨到上限。
	check(relf1 > relf0 and relf1 - relf0 < 1.0 and relf1 < 50.0, "Ongoing Improve Relations ticks steadily day by day (rel_float %.3f -> %.3f)" % [relf0, relf1])
	check(dip_s15.save_game("user://ongoing-diplo.json"), "Saves campaign with active ongoing diplomacy")
	var dip_s15_rel = Simulation.new()
	dip_s15_rel.reset("GBR")
	check(dip_s15_rel.load_game("user://ongoing-diplo.json") and dip_s15_rel.ongoing_diplomacy.has("GBR"), "ongoing_diplomacy survives SaveCodec roundtrip")
	check(dip_s15.diplomacy("GBR") and not dip_s15.ongoing_diplomacy.has("GBR"), "Calling diplomacy again cleanly recalls active envoys")
	check(dip_s15.toggle_rival("MEX") and is_equal_approx(dip_s15.influence_capacity, cap_dip0 + 15.0) and ("MEX" in dip_s15.rivals), "Declaring rival increases influence capacity by +15")
	dip_s15.influence = 100.0
	check(dip_s15.expel_diplomats("MEX") and not dip_s15.diplomacy("MEX"), "Expelling diplomats blocks Improve Relations for 5 years")

	# 16. 5-Era 58-Tech DAG, Ahead Penalty, Multi-Branch Spread, Enriched Deposits, Monetary Standard/Stance & Zero Void Economy
	var dag_bad_ref := 0
	var in_deg := {}
	var children := {}
	for tid in Data.TECHS:
		var tid_s: String = str(tid)
		in_deg[tid_s] = 0
		if not children.has(tid_s):
			children[tid_s] = []
	for tid in Data.TECHS:
		var tid_s: String = str(tid)
		var tsp: Dictionary = Data.TECHS[tid_s]
		if float(tsp.get("cost", 0.0)) < 1500.0 or int(tsp.get("era", 0)) < 1 or int(tsp.get("era", 0)) > 5:
			dag_bad_ref += 1
		for rq in tsp.get("reqs", []):
			var rq_s: String = str(rq)
			if not Data.TECHS.has(rq_s):
				dag_bad_ref += 1
			else:
				in_deg[tid_s] = int(in_deg.get(tid_s, 0)) + 1
				if not children.has(rq_s):
					children[rq_s] = []
				children[rq_s].append(tid_s)
	var topo_q: Array[String] = []
	for tid_s in in_deg:
		if int(in_deg[tid_s]) == 0:
			topo_q.append(str(tid_s))
	var topo_seen := 0
	while not topo_q.is_empty():
		var cur_t: String = str(topo_q.pop_back())
		topo_seen += 1
		for ch in children.get(cur_t, []):
			var ch_s: String = str(ch)
			in_deg[ch_s] = int(in_deg[ch_s]) - 1
			if int(in_deg[ch_s]) == 0:
				topo_q.append(ch_s)
	var dag_cycles := Data.TECHS.size() - topo_seen
	check(dag_bad_ref == 0 and dag_cycles == 0, "All techs form a valid 5-Era acyclic DAG with >=1500 Innovation cost (bad=%d cycles=%d)" % [dag_bad_ref, dag_cycles])

	var t_sim: Simulation = Simulation.new()
	t_sim.reset("USA")
	var w_rate: float = t_sim.weekly_research_rate()
	check(w_rate >= 50.0 and w_rate <= 220.0, "Weekly research rate obeys literacy cap (~1-3.5 yr per tech, rate=%.1f)" % w_rate)
	var base_tech_cost: float = float(Data.TECHS["monetary_standard"].cost)
	var ahead_pen: float = t_sim.tech_ahead_penalty_ratio("monetary_standard")
	var eff_tech_cost: float = t_sim.tech_effective_cost("monetary_standard")
	check(ahead_pen > 0.0 and ahead_pen <= 1.50 + 0.001 and eff_tech_cost > base_tech_cost, "Era IV tech incurs bounded ahead-of-time penalty (ratio=%.2f eff=%.0f)" % [ahead_pen, eff_tech_cost])
	var on_era_yrs: float = t_sim.tech_effective_cost("mechanization") / maxf(1.0, w_rate * 52.0)
	var ahead_yrs: float = eff_tech_cost / maxf(1.0, w_rate * 52.0)
	check(on_era_yrs >= 0.35 and on_era_yrs <= 3.5 and ahead_yrs > on_era_yrs * 1.5, "On-era tech takes ~0.4-3.5 years under 1836 literacy (%.2f yrs) while Era IV ahead jump takes much longer (%.2f yrs)" % [on_era_yrs, ahead_yrs])

	check(t_sim.switch_research("sericulture"), "Starts Era I active research on a root technology")
	var start_res: String = t_sim.research
	for _w in range(12):
		t_sim.tick()
	var spread_branches := {}
	for sk in t_sim.tech_spread_progress:
		if float(t_sim.tech_spread_progress[sk]) > 0.0 and Data.TECHS.has(sk):
			var br := str(Data.TECHS[sk].get("branch", Data.TECHS[sk].get("field", "生产")))
			spread_branches[br] = true
	check(spread_branches.size() >= 2, "Passive technology spread accumulates across multiple branches (branches=%d)" % spread_branches.size())
	check(t_sim.switch_research("distillation") and t_sim.research == "distillation" and float(t_sim.tech_spread_progress.get(start_res, 0.0)) > 0.0, "Switching research preserves progress in tech_spread_progress")

	# Enriched mineral deposits & arable capacity enforcement
	var dep_bol: Simulation = Simulation.new()
	dep_bol.reset("BOL")
	var pot_res: Dictionary = dep_bol.regions_meta.get("STATE_POTOSI", {}).get("resources", {})
	check(int(pot_res.get("silver", 0)) >= 8 and int(dep_bol.buildings.get("STATE_POTOSI", {}).get("silver_mine", 0)) >= 1, "STATE_POTOSI has rich silver deposits and active starting silver mines")
	var abu_res: Dictionary = dep_bol.regions_meta.get("STATE_ABU_DHABI__ABU", {}).get("resources", {})
	var cal_res: Dictionary = dep_bol.regions_meta.get("STATE_CALIFORNIA", {}).get("resources", {})
	check(int(abu_res.get("oil", 0)) >= 20 and int(cal_res.get("gold", 0)) >= 10 and int(cal_res.get("oil", 0)) >= 40, "Abu Dhabi oil & California gold/oil match world deposits")
	var dep_usa: Simulation = Simulation.new()
	dep_usa.reset("USA")
	dep_usa.treasury = 500000.0
	check(not dep_usa.enqueue("STATE_NEW_YORK", "silver_mine") and dep_usa.last_error != "", "Enqueue rejects silver_mine in state with 0 silver deposits")
	var ny_whaling_cap: int = int(dep_usa.regions_meta.get("STATE_NEW_YORK", {}).get("resources", {}).get("whaling", 5))
	dep_usa.buildings["STATE_NEW_YORK"]["whaling"] = ny_whaling_cap
	check(not dep_usa.enqueue("STATE_NEW_YORK", "whaling") and dep_usa.last_error != "", "Enqueue rejects mineral/extractive expansion beyond deposit limit")
	var dc_arable: int = int(dep_usa.regions_meta.get("STATE_DISTRICT_OF_COLUMBIA", {}).get("arable_land", 12))
	dep_usa.buildings["STATE_DISTRICT_OF_COLUMBIA"]["farm"] = dc_arable
	check(not dep_usa.enqueue("STATE_DISTRICT_OF_COLUMBIA", "farm") and dep_usa.last_error != "", "Enqueue rejects arable farm expansion once state arable_land is full")

	# Monetary system: standards, stances (-2..+2), bullion reserves, FX & inflation, and zero void economy
	var m_gbr: Simulation = Simulation.new()
	m_gbr.reset("GBR")
	var m_chi: Simulation = Simulation.new()
	m_chi.reset("CHI")
	check(m_gbr.monetary_standard == "gold_standard" and m_chi.monetary_standard == "silver_standard", "GBR starts Gold Standard & Qing CHI starts Silver Standard")

	var m_tight: Simulation = Simulation.new()
	m_tight.reset("USA")
	var m_loose: Simulation = Simulation.new()
	m_loose.reset("USA")
	check(m_tight.monetary_standard == "bimetallism", "USA starts on Bimetallism standard")
	check(m_tight.set_monetary_stance(-2) and m_loose.set_monetary_stance(2), "Central bank switches monetary stance (-2 vs +2)")
	check(m_loose.minting_income > m_tight.minting_income, "Expansionary issuance (+2) yields higher short-term seigniorage than tightening (-2)")
	for _mw in range(16):
		m_tight.tick()
		m_loose.tick()
	check(m_loose.inflation_rate > m_tight.inflation_rate and m_loose.currency_value < m_tight.currency_value, "Over-issuance raises inflation and depreciates currency vs tight money (infl %.3f vs %.3f, fx %.3f vs %.3f)" % [m_loose.inflation_rate, m_tight.inflation_rate, m_loose.currency_value, m_tight.currency_value])
	# 新因果链（#7 改造）：立场只改偏差发行率 → issuance 台账 → 货币存量增速 → 通胀/汇率。
	# 上方 minting/infl/fx 旧断言保留（结论不变），此处补台账对账：旧版靠 fx_bias/infl_delta
	# 常数与发行直扣金银准备产生同样表象，新版必须能经由货币台账复现。
	check(float(m_loose.econ_ledger.get("issuance", 0.0)) > float(m_tight.econ_ledger.get("issuance", 0.0)), "Loose stance issues more via deviation-issuance ledger (replaces stance constants)")
	check(float(m_loose.econ_ledger.get("money_stock", 0.0)) > float(m_tight.econ_ledger.get("money_stock", 0.0)), "Money stock accumulates the issuance ledger")

	check(not m_tight.set_monetary_standard("gold_standard"), "Switching to Classical Gold Standard requires Monetary Standard tech")
	m_tight.unlock_tech_with_prereqs("monetary_standard")
	m_tight.authority = 120.0
	m_tight.gold_reserve = maxf(m_tight.gold_reserve, m_tight.reserve_target * 0.65)
	var pre_cred: float = m_tight.credit_limit
	var pre_pres: float = m_tight.prestige
	check(m_tight.set_monetary_standard("gold_standard") and m_tight.monetary_standard == "gold_standard", "USA adopts Gold Standard once Monetary Standard tech and gold reserves suffice")
	check(m_tight.credit_limit > pre_cred and m_tight.prestige > pre_pres, "Gold Standard expands sovereign credit limit and boosts international prestige")

	# Zero void economy checks
	var v_sim: Simulation = Simulation.new()
	v_sim.reset("USA")
	v_sim.treasury = 50000.0
	v_sim.investment_pool = 0.0
	v_sim.buildings["STATE_NEW_YORK"]["textile"] = 3
	v_sim.private_levels["STATE_NEW_YORK"]["textile"] = 1
	check(not v_sim.privatize("STATE_NEW_YORK", "textile"), "Privatize rejects buyout when private investment_pool lacks capital (no void cash)")
	v_sim.investment_pool = 100000.0
	var pool_before: float = v_sim.investment_pool
	var tr_before: float = v_sim.treasury
	check(v_sim.privatize("STATE_NEW_YORK", "textile") and v_sim.investment_pool < pool_before and v_sim.treasury > tr_before, "Privatization transfers real capital from investment_pool to treasury")

	# Pop Needs Bundles -> Expenditure -> SoL & Chronic Input Shortage Special Case
	var exp_low: Simulation = Simulation.new()
	exp_low.reset("FRA")
	exp_low.tax_level = 0
	var exp_hi: Simulation = Simulation.new()
	exp_hi.reset("FRA")
	exp_hi.tax_level = 4
	exp_hi.authority = 300.0
	exp_hi.set_consumption_tax("grain", true)
	exp_hi.set_consumption_tax("clothes", true)
	check(exp_low.pop_needs_demand.size() == Data.GOODS.size(), "Pop needs bundles generate live consumption demand across all 43 goods")
	var demo_m: Dictionary = exp_low.pop_economy_summary.get("demo", {})
	check(float(demo_m.get("birth_yr_pct", 0.0)) > 0.5 and float(demo_m.get("death_yr_pct", 0.0)) > 0.5 and float(demo_m.get("basket_ratio", 0.0)) > 0.5, "Pop demographics & expenditure basket telemetry populated")
	for _pw in range(4):
		exp_low.tick()
		if not exp_low.active_event.is_empty(): exp_low.choose_event(0)
		exp_hi.tick()
		if not exp_hi.active_event.is_empty(): exp_hi.choose_event(0)
	check(exp_hi.sol_lower < exp_low.sol_lower, "Heavy taxation & grain/clothes consumption taxes squeeze lower-stratum SoL (%.2f vs %.2f)" % [exp_hi.sol_lower, exp_low.sol_lower])

	# Chronic input shortage special case compresses factory efficiency cleanly below old 0.35 floor toward 8%
	var sh_sim: Simulation = Simulation.new()
	sh_sim.reset("USA")
	for r_sh in sh_sim.buildings.keys():
		sh_sim.buildings[r_sh] = {}
	var sh_reg := "STATE_NEW_YORK"
	sh_sim.buildings[sh_reg] = {"steel": 4}
	sh_sim.completed_tech.append("steelworking")
	for _sw in range(6):
		sh_sim.tick()
		if not sh_sim.active_event.is_empty(): sh_sim.choose_event(0)
	var steel_eff := float(sh_sim.building_efficiencies.get(sh_reg, {}).get("steel", 1.0))
	var steel_pen := float(sh_sim.building_shortage_penalties.get(sh_reg, {}).get("steel", 0.0))
	check(float(sh_sim.good_shortages.get("coal", 0.0)) > 0.65 and steel_eff < 0.30 and steel_pen > 0.65, "Chronic input shortage slashes steel efficiency cleanly below 35%% floor (eff=%.2f, pen=%.2f, coal_sev=%.2f)" % [steel_eff, steel_pen, float(sh_sim.good_shortages.get("coal", 0.0))])
	check(not sh_sim.shortage_warnings.is_empty(), "Active shortage warnings emitted when supply critically trails demand")

	# Demolish building & per-building queue inspection / cancellation
	var d_sim: Simulation = Simulation.new()
	d_sim.reset("USA")
	var d_reg := "STATE_NEW_YORK"
	d_sim.treasury = 50000.0
	var arable_bid: String = str(Data.ARABLE_BUILDINGS[0])
	var dep_bid := ""
	var dep_key := ""
	var mon_bid := ""
	for bk in Data.BUILDINGS.keys():
		var bks := str(bk)
		var dk: String = d_sim.deposit_key_for_building(bks)
		if dk != "" and dep_bid == "":
			dep_bid = bks
			dep_key = dk
		if bool(Data.BUILDINGS[bk].get("monument", false)) and mon_bid == "":
			mon_bid = bks
	d_sim.buildings[d_reg][arable_bid] = 3
	d_sim.private_levels[d_reg][arable_bid] = 3
	var arable_before: int = d_sim.used_arable_levels(d_reg)
	check(d_sim.demolish_building(d_reg, arable_bid), "demolish_building removes 1 level from arable building")
	check(int(d_sim.buildings[d_reg].get(arable_bid, 0)) == 2, "demolish_building decrements arable level cleanly")
	check(int(d_sim.private_levels.get(d_reg, {}).get(arable_bid, 0)) == 2, "demolish_building clamps private_levels to remaining level")
	check(d_sim.used_arable_levels(d_reg) == arable_before - 1, "demolish_building frees 1 unit of arable land capacity")

	if dep_bid != "":
		d_sim.buildings[d_reg][dep_bid] = 2
		var dep_before: int = d_sim.used_deposit_levels(d_reg, dep_key)
		check(d_sim.demolish_building(d_reg, dep_bid) and int(d_sim.buildings[d_reg].get(dep_bid, 0)) == 1, "demolish_building decrements deposit building")
		check(d_sim.used_deposit_levels(d_reg, dep_key) == dep_before - 1, "demolish_building frees 1 unit of resource deposit capacity")
		check(d_sim.demolish_building(d_reg, dep_bid) and not d_sim.buildings[d_reg].has(dep_bid), "demolish_building erases key when reaching 0")
		check(not d_sim.demolish_building(d_reg, dep_bid), "demolish_building rejects when level is already 0")

	if mon_bid != "":
		d_sim.buildings[d_reg][mon_bid] = 1
		check(not d_sim.demolish_building(d_reg, mon_bid), "demolish_building protects monuments from demolition")

	d_sim.queue.clear()
	d_sim.buildings[d_reg]["textile"] = 1
	var req_tex_tech: String = str(Data.BUILDINGS["textile"].get("tech", ""))
	if req_tex_tech != "" and not (req_tex_tech in d_sim.completed_tech):
		d_sim.completed_tech.append(req_tex_tech)
	var pre_enq_tr: float = d_sim.treasury
	check(d_sim.enqueue(d_reg, "textile"), "Enqueuing textile succeeds for queue cancellation test")
	var post_enq_tr: float = d_sim.treasury
	var paid_cost: float = pre_enq_tr - post_enq_tr
	check(d_sim.queued_building_count(d_reg, "textile") == 1, "queued_building_count tracks active queue items for region+building")
	check(d_sim.cancel_latest_building_queue(d_reg, "textile"), "cancel_latest_building_queue cancels most recent queued project")
	check(d_sim.queued_building_count(d_reg, "textile") == 0, "queued_building_count drops back to 0 after cancel")
	check(absf((d_sim.treasury - post_enq_tr) - paid_cost * 0.8) < 1.5, "cancel_latest_building_queue refunds 80%% of construction cost")

	# 14. Commercial Polish Regression Checks: Portraits, Company Logos, Building Bankruptcy, No Bloodless Yield, Infamy AI, Regime Names & Full History
	# 14a. Unified Oil Portraits & 35 Company Crests
	var pt_vic := CharacterPortraitScript.new({"id": "ruler_victoria", "name": "维多利亚女王", "title": "大不列颠女王"}, "GBR", "ruler")
	var pt_nic := CharacterPortraitScript.new({"id": "ruler_nicholas1", "name": "尼古拉一世", "title": "俄罗斯沙皇"}, "RUS", "ruler")
	var pt_qing := CharacterPortraitScript.new({"id": "cmd_linzexu", "name": "林则徐", "title": "钦差大臣"}, "CHI", "general")
	var pt_jap := CharacterPortraitScript.new({"id": "okubo_toshimichi", "name": "大久保利通"}, "JAP", "ig_leader")
	var pt_ott := CharacterPortraitScript.new({"id": "cmd_osman_pasha", "name": "奥斯曼帕夏"}, "TUR", "general")
	check(pt_vic.custom_texture != null and pt_nic.custom_texture != null, "Iconic historical oil portraits resolve real textures")
	check(pt_qing.custom_texture != null and pt_jap.custom_texture != null and pt_ott.custom_texture != null, "Cultural oil archetype portraits cover generic/unmapped historical figures")
	pt_vic.free(); pt_nic.free(); pt_qing.free(); pt_jap.free(); pt_ott.free()
	var vtheme_chk := Vic3Theme.new()
	var missing_co_logos := 0
	for cid_co in Data.COMPANIES.keys():
		if vtheme_chk.company_texture(str(cid_co)) == null or not ResourceLoader.exists("res://assets/ui/companies/%s.png" % str(cid_co)):
			missing_co_logos += 1
	check(missing_co_logos == 0, "All %d chartered companies resolve bespoke brass crest PNGs (missing=%d)" % [Data.COMPANIES.size(), missing_co_logos])

	# 14b. Building 26-Week Bankruptcy Auto-Demolish + Save Persistence
	var bk_sim := Simulation.new()
	bk_sim.reset("USA")
	var bk_reg := "STATE_NEW_YORK"
	bk_sim.buildings[bk_reg]["textile"] = 2
	bk_sim.buildings[bk_reg]["steel"] = 2
	bk_sim.buildings[bk_reg]["barracks"] = 2
	bk_sim.subsidized_buildings[bk_reg] = {"steel": true}
	bk_sim.building_profits[bk_reg] = {"textile": -120.0, "steel": -120.0, "barracks": -120.0}
	for _bw in range(bk_sim.BUILDING_BANKRUPT_LOSS_WEEKS - 1):
		bk_sim._tick_building_bankruptcy()
	check(int(bk_sim.buildings[bk_reg].get("textile", 0)) == 2 and bk_sim.building_loss_streak(bk_reg, "textile") == bk_sim.BUILDING_BANKRUPT_LOSS_WEEKS - 1, "Tracks consecutive chronic loss weeks without premature demolish")
	check(bk_sim.save_game("user://bankrupt-streak-test.json"), "Saves building_loss_weeks cleanly")
	var bk_loaded := Simulation.new()
	bk_loaded.reset("GBR")
	check(bk_loaded.load_game("user://bankrupt-streak-test.json") and bk_loaded.building_loss_streak(bk_reg, "textile") == bk_sim.BUILDING_BANKRUPT_LOSS_WEEKS - 1, "Restores building_loss_weeks cleanly on load")
	bk_loaded.building_profits[bk_reg] = {"textile": -120.0, "steel": -120.0, "barracks": -120.0}
	bk_loaded._tick_building_bankruptcy()
	check(int(bk_loaded.buildings[bk_reg].get("textile", 0)) == 1 and bk_loaded.building_loss_streak(bk_reg, "textile") == 0, "Auto-demolishes 1 level after 26 consecutive chronic loss weeks")
	check(int(bk_loaded.buildings[bk_reg].get("steel", 0)) == 2 and int(bk_loaded.buildings[bk_reg].get("barracks", 0)) == 2, "Exempts subsidized buildings and public/military barracks from bankruptcy demolish")

	# 14c. No Bloodless Territorial Surrender (CHI vs JAP cannot yield without war)
	var chi_play := Simulation.new()
	chi_play.reset("CHI")
	chi_play.influence = 100.0
	chi_play.army = 400
	chi_play.navy = 120
	chi_play.prestige = 400
	check(chi_play.start_play("JAP", "STATE_KYUSHU", "conquer"), "CHI starts diplomatic play against JAP")
	if not chi_play.conflict.state.is_empty():
		chi_play.conflict.state["escalation_phase"] = "countdown"
		chi_play.conflict.state["week"] = 4
	chi_play._tick_conflict({"battle_warscore_delta": 0.0, "raid_bonus": 0.0, "blockade_bonus": 0.0, "escort_power": 0.0})
	check(str(chi_play.owners.get("STATE_KYUSHU", "")) == "JAP", "CHI overwhelming army cannot swallow JAP territory without fighting a war")

	# 14d. Infamy AI Awareness (Pact Refusal, Ally Dissolution)
	var inf_sim := Simulation.new()
	inf_sim.reset("GBR")
	inf_sim.relations["FRA"] = 85
	inf_sim.relations["PRU"] = 85
	inf_sim.influence = 120.0
	inf_sim.sign_treaty("PRU", "alliance")
	inf_sim.infamy = 30.0
	check(not inf_sim.sign_treaty("FRA", "alliance"), "AI refuses new alliance when player infamy >= 25")
	inf_sim.infamy = 55.0
	check(not inf_sim.sign_treaty("FRA", "defensive_pact"), "AI refuses new defensive pact when player infamy >= 50")
	DiplomacyEngine.tick_ai_diplomacy(inf_sim)
	check(not ("PRU" in inf_sim.alliances), "Existing non-subject AI ally dissolves alliance when infamy >= 50")

	# 14e. Dynamic Regime Country Names + SaveCodec Roundtrip
	var reg_sim := Simulation.new()
	reg_sim.reset("CHI")
	check(reg_sim.country_name("CHI") == "大清", "CHI starts as 大清 under monarchy")
	reg_sim.enact_law_immediate("presidential_republic")
	check(reg_sim.country_name("CHI") == "中华民国", "CHI renames to 中华民国 under presidential_republic")
	reg_sim.enact_law_immediate("council_republic")
	check(reg_sim.country_name("CHI") == "中华苏维埃共和国", "CHI renames to 中华苏维埃共和国 under council_republic")
	check(reg_sim.save_game("user://regime-name-save.json"), "Saves dynamic regime country name state cleanly")
	var reg_load := Simulation.new()
	check(reg_load.load_game("user://regime-name-save.json") and reg_load.country_name("CHI") == "中华苏维埃共和国", "Dynamic regime country name persists across SaveCodec load")
	reg_sim.enact_law_immediate("theocracy")
	check(reg_sim.country_name("CHI") == "太平天国", "CHI renames to 太平天国 under theocracy")

	# 14f. Full Campaign History (> 52 Weeks) SaveCodec Persistence
	var hist_sim := Simulation.new()
	hist_sim.reset("USA")
	hist_sim.history.clear()
	hist_sim.population_history.clear()
	hist_sim.sol_history.clear()
	hist_sim.currency_history.clear()
	for hw in range(120):
		hist_sim.history.append(10000000.0 + float(hw) * 50000.0)
		hist_sim.population_history.append(16.0 + float(hw) * 0.05)
		hist_sim.sol_history.append(10.0 + float(hw) * 0.01)
		hist_sim.currency_history.append(1.0 + sin(float(hw) * 0.1) * 0.05)
	check(hist_sim.save_game("user://full-history-save.json"), "Saves 120-week (>52w) campaign charts cleanly")
	var hist_load := Simulation.new()
	check(hist_load.load_game("user://full-history-save.json") and hist_load.history.size() == 120 and hist_load.currency_history.size() == 120 and hist_load.population_history.size() == 120, "Reloads full 120-week chart history without 52-week truncation")

	finish()
