extends SceneTree

const Data = preload("res://scripts/game_data.gd")
const Simulation = preload("res://scripts/simulation.gd")
const MapPainter = preload("res://scripts/map_painter.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const UITheme = preload("res://scripts/ui/theme.gd")

class SimHost:
	extends Control
	var sim
	var right_panel_open: bool = true

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func _tri_area_sum(pts: PackedVector2Array) -> float:
	var tot := 0.0
	for i in range(0, pts.size() - 2, 3):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var c: Vector2 = pts[i + 2]
		tot += 0.5 * absf((b - a).cross(c - a))
	return tot


func touches_region(layers, rid: String, segments: PackedVector2Array) -> bool:
	var bb: Rect2 = layers.region_base_bbox.get(rid, Rect2())
	if bb == Rect2():
		return false
	var padded := bb.grow(0.05)
	for i in range(0, segments.size() - 1, 2):
		if padded.has_point(segments[i]) or padded.has_point(segments[i + 1]):
			return true
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# 宣称排他：松散部落地块带 claims 时，仅宣称国可殖民；其他国家不可。
	var claim_sim := Simulation.new()
	claim_sim.reset("USA")
	claim_sim.enact_law_immediate("colonization")
	var claimed_rid := "STATE_BRITISH_COLUMBIA__ATB"   # claims=[ORG]，松散部落 ATB 所有
	check(DiplomacyEngine.region_claim_allows(claim_sim, claimed_rid, "ORG"), "Claimant ORG may colonize claimed tribal land")
	check(not DiplomacyEngine.region_claim_allows(claim_sim, claimed_rid, "USA"), "Non-claimant USA may not colonize claimed tribal land")
	check(not DiplomacyEngine.region_claim_allows(claim_sim, claimed_rid, "GBR"), "Suzerain GBR may not colonize colonial claim without its own claim")
	claim_sim.influence = 100.0
	claim_sim.treasury = 200000.0
	check(not claim_sim.start_colonization(claimed_rid), "start_colonization rejects claimed region for non-claimant")
	check(DiplomacyEngine.region_claim_allows(claim_sim, claimed_rid, "ORG") == true, "Claim still resolves after rejected colonization")

	# 整州殖民：按完整州选取、单次点击发起全州拓殖、自动接力推进、一键全州撤回。
	var ws_sim := Simulation.new()
	ws_sim.reset("GBR")
	ws_sim.enact_law_immediate("colonization")
	ws_sim.completed_tech.append("quinine")
	ws_sim.completed_tech.append("malaria_prevention")
	ws_sim.influence = 200.0
	ws_sim.treasury = 500000.0
	var congo_sr: String = Data.strategic_region_for(ws_sim.regions_meta.get("STATE_CONGO__BOB", {}))
	ws_sim.declared_interests[congo_sr] = 0  # 立即激活刚果战略区利益
	var ws_list: Array = ws_sim.colonizable_regions()
	var seen_ps_ws: Dictionary = {}
	var dup_ps := false
	var congo_item: Dictionary = {}
	for it_v in ws_list:
		var it: Dictionary = it_v
		var ps_i: String = str(it.get("parent_state", ""))
		if seen_ps_ws.has(ps_i):
			dup_ps = true
		seen_ps_ws[ps_i] = true
		if ps_i == "STATE_CONGO":
			congo_item = it
	check(not dup_ps, "colonizable_regions deduplicates split tribal territories by parent_state")
	check(not congo_item.is_empty() and int(congo_item.get("parts_count", 0)) >= 2, "STATE_CONGO appears as one whole-state colonizable target with multiple parts")
	var inf_before: float = ws_sim.influence
	var trs_before: float = ws_sim.treasury
	var sibs_before: Array[String] = DiplomacyEngine.colonizable_state_siblings(ws_sim, "STATE_CONGO__BOB")
	check(sibs_before.size() >= 2, "STATE_CONGO has multiple colonizable tribal sub-regions")
	# 故意点击内陆子部落 STATE_CONGO__BOB，验证也能按整州通达并一次启动全州殖民
	check(ws_sim.start_colonization("STATE_CONGO__BOB"), "Clicking any sub-region of STATE_CONGO starts whole-state colonization")
	check(absf((inf_before - ws_sim.influence) - 15.0) < 0.01, "Whole-state colonization charges influence only once (15)")
	check(absf((trs_before - ws_sim.treasury) - 12000.0) < 0.01, "Whole-state colonization charges treasury only once (£12,000)")
	var active_parts := 0
	var entry_parts := 0
	var queued_parts := 0
	var entry_rid := ""
	var queued_rid := ""
	for sr_id in sibs_before:
		if ws_sim.colonies.has(sr_id):
			active_parts += 1
			var cp: int = int(ws_sim.colony_states.get(sr_id, {}).get("claimed_provinces", -1))
			if cp >= 1:
				entry_parts += 1
				entry_rid = sr_id
			else:
				queued_parts += 1
				queued_rid = sr_id
	check(active_parts == sibs_before.size(), "All colonizable siblings of STATE_CONGO are enrolled in one click")
	check(entry_parts == 1 and queued_parts == sibs_before.size() - 1, "Only the reachable entry sub-region claims tile 1 while deeper siblings queue at 0")
	var pool_ws: Dictionary = DiplomacyEngine.colonial_growth_pool(ws_sim)
	check(int(pool_ws.get("active", 0)) == 1, "Multi-part whole-state colony counts as 1 active colony in growth pool")
	var sum_any: Dictionary = DiplomacyEngine.state_colony_summary(ws_sim, "STATE_CONGO__BOB")
	check(int(sum_any.get("parts_count", 0)) == sibs_before.size() and int(sum_any.get("claimed_provinces", 0)) == 1, "state_colony_summary aggregates all parts of the state")
	# 完成入口子部落后，tick_colonies 自动唤醒并推进下一子部落，无需二次点击
	if entry_rid != "" and queued_rid != "":
		ws_sim.colonies[entry_rid] = 100.0
		DiplomacyEngine._finish_colony(ws_sim, entry_rid)
		for _t in range(4):
			DiplomacyEngine.tick_colonies(ws_sim, 1.0)
		var next_claimed := 0
		var next_prog := 0.0
		for sr_id2 in sibs_before:
			if ws_sim.colonies.has(sr_id2):
				next_claimed += int(ws_sim.colony_states.get(sr_id2, {}).get("claimed_provinces", 0))
				next_prog = maxf(next_prog, float(ws_sim.colonies.get(sr_id2, 0.0)))
		check(next_claimed >= 1 and next_prog > 0.5, "Whole-state colonization automatically advances into remaining tribal sub-regions after first part completes")
	# 一键撤回全州殖民
	var any_rem := ""
	for sr_id3 in sibs_before:
		if ws_sim.colonies.has(sr_id3):
			any_rem = sr_id3
			break
	if any_rem != "":
		check(ws_sim.abandon_colony(any_rem), "abandon_colony succeeds on remaining whole-state colony")
		var leftover := 0
		for sr_id4 in sibs_before:
			if ws_sim.colonies.has(sr_id4):
				leftover += 1
		check(leftover == 0, "abandon_colony clears all remaining sibling parts of the state in one call")

	var sim := Simulation.new()
	sim.reset("USA")
	var painter := MapPainter.new(null)
	var layers = painter.layers
	layers.sync_dynamic_world(sim)
	var frontier: Array = sim.colonizable_regions()
	check(not frontier.is_empty(), "Frontier region available for completed-colony test")
	if frontier.is_empty():
		quit(1)
		return
	var rid: String = str(frontier[0].id)
	for f_item_v in frontier:
		var f_item: Dictionary = f_item_v
		var f_ps: String = str(f_item.get("parent_state", ""))
		var usa_has_sib := false
		for rk_v in sim.owners:
			if str(sim.owners[rk_v]) == "USA" and str(sim.regions_meta.get(rk_v, {}).get("parent_state", "")) == f_ps:
				usa_has_sib = true
				break
		if not usa_has_sib:
			rid = str(f_item.id)
			break
	var previous_owner: String = str(sim.owners.get(rid, ""))
	sim.colonies[rid] = 100.0
	DiplomacyEngine._finish_colony(sim, rid)
	check(str(sim.owners.get(rid, "")) == "USA", "Completed colony transfers legal ownership to USA")
	check(not sim.colonies.has(rid) and not sim.colony_states.has(rid), "Completed colony leaves active colonization state")
	layers.sync_dynamic_world(sim)
	check((layers.owner_regions.get("USA", []) as Array).has(rid), "Completed colony joins USA owner_regions")
	check(str(layers.region_index.get(rid, {}).get("owner", "")) == "USA", "Completed colony map region owner is USA")
	check(layers._changed_owner_regions.has(rid), "Completed colony enters dynamic political recolor pass")
	check(touches_region(layers, rid, layers.get_country_outer_segments("USA")), "Completed colony joins USA national outline")
	check(not (layers.owner_regions.get(previous_owner, []) as Array).has(rid), "Completed colony leaves its former owner region list")

	var host := SimHost.new()
	host.sim = sim
	host.size = Vector2(1600, 1000)
	root.add_child(host)
	var view_painter := MapPainter.new(host, UITheme.new())
	view_painter.layer = "political"
	view_painter.zoom = 18.5
	view_painter.pan = Vector2.ZERO
	view_painter.selected_country = "USA"
	view_painter.sync_stage()
	await process_frame
	view_painter.sync_stage()
	await process_frame
	var dio = view_painter.diorama
	var highlight_sig: String = str(dio._hl_tex_sig)
	var border_highlight_sig: String = str(dio._border_hl_sig)
	var highlight_area: float = _tri_area_sum(dio._hl_canvas.tri_pts)
	var next_frontier: Array = sim.colonizable_regions()
	check(not next_frontier.is_empty(), "Second frontier region available for live highlight test")
	if not next_frontier.is_empty():
		var live_rid: String = str(next_frontier[0].id)
		sim.colonies[live_rid] = 100.0
		DiplomacyEngine._finish_colony(sim, live_rid)
		view_painter.sync_stage()
		check(str(dio._hl_tex_sig) != highlight_sig, "Completed colony invalidates the 3D country highlight mask")
		check(_tri_area_sum(dio._hl_canvas.tri_pts) > highlight_area, "Completed colony is added to the selected USA highlight mask")
		check(str(dio._border_hl_sig) != border_highlight_sig, "Completed colony invalidates the 3D country outline highlight")
	host.free()
	print("COLONY TERRITORY TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
