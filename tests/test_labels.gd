extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const MapPainter = preload("res://scripts/map_painter.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func country(id: String, cname: String, center: Vector2, area: float, width: float, prestige: int, playable: bool = false) -> Dictionary:
	return {"id": id, "name": cname, "center": center, "area": area, "width": width, "prestige": prestige, "playable": playable}

func _initialize() -> void:
	var planner = load("res://scripts/label_planner.gd").new()
	var viewport = Rect2(0, 0, 1600, 1000)
	var big = country("RUS", "俄罗斯帝国", Vector2(900, 300), 240000, 800, 80, true)
	var small = country("BEL", "比利时", Vector2(600, 300), 400, 20, 10)
	var world = planner.plan([big, small], 1.0, viewport)
	var big_label = find_label(world, "RUS")
	var small_label = find_label(world, "BEL")
	check(not big_label.is_empty(), "Large country labeled at world zoom")
	check(big_label["size"] >= 18, "Large country gets a large label")
	check(small_label.is_empty(), "Tiny country hidden at world zoom")
	var small_zoomed = country("BEL", "比利时", Vector2(600, 300), 400 * 25, 20 * 5, 10)
	var zoomed = planner.plan([small_zoomed], 5.0, viewport)
	var small_zoom = find_label(zoomed, "BEL")
	check(not small_zoom.is_empty(), "Small country appears when zoomed in")
	check(small_zoom["size"] < big_label["size"], "Small country label smaller than large country")
	var med = country("FRA", "法兰西", Vector2(600, 350), 60000, 300, 85, true)
	var sizes = planner.plan([big, med], 1.0, viewport)
	check(find_label(sizes, "RUS")["size"] >= find_label(sizes, "FRA")["size"], "Bigger area yields bigger label")
	var overlap = planner.plan([country("A", "甲国", Vector2(600, 300), 90000, 300, 90, true), country("B", "乙国", Vector2(610, 305), 90000, 300, 80, true)], 1.0, viewport)
	check(overlap.size() == 1, "Overlapping labels collide and only one is placed")
	var spaced = planner.plan([country("W", "广土", Vector2(800, 400), 200000, 900, 50)], 1.0, viewport)
	check(find_label(spaced, "W")["spacing"] > 0, "Wide country gets letter spacing")
	var many: Array = []
	for i in range(80):
		many.append(country("C%d" % i, "国%d" % i, Vector2(100 + i * 18, 200 + (i % 5) * 60), 90000, 200, 40 + i))
	var capped = planner.plan(many, 1.0, viewport, 20)
	check(capped.size() <= 20, "Label count is capped")
	var offscreen = planner.plan([country("OFF", "远国", Vector2(5000, 5000), 240000, 800, 90, true)], 1.0, viewport)
	check(offscreen.is_empty(), "Offscreen labels are skipped")
	production_checks()
	print("LABEL TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func find_label(labels: Array, id: String) -> Dictionary:
	for label in labels:
		if label.id == id:
			return label
	return {}

func has_kind(labels: Array, kind: String) -> bool:
	for l in labels:
		if str(l.kind) == kind:
			return true
	return false

func has_country_lod(labels: Array, lod: int) -> bool:
	for l in labels:
		if str(l.kind) == "country" and int(l.lod) == lod:
			return true
	return false

func has_lod(labels: Array, lod: int) -> bool:
	for l in labels:
		if int(l.lod) == lod:
			return true
	return false

# 任务#14：覆盖 map_painter 生产标签管线（sync_stage 所调用的
# decorations.build_world_labels / project_world_labels），含割地与附属变化。
func production_checks() -> void:
	var sim = Simulation.new()
	sim.reset("USA")
	var painter = MapPainter.new(null)
	painter.theme = UITheme.new()
	var layers = painter.layers
	var dec = painter.decorations
	layers.sync_dynamic_world(sim)
	var wl: Dictionary = dec.build_world_labels(layers, sim, painter.theme)
	check(wl.font != null, "Production label font resolves headless")
	check(not (wl.all as Array).is_empty(), "Production build_world_labels emits labels")

	# 远缩放：宏观帝国 (LOD0) 可见，省区标签隐藏
	var view := Vector2(1600.0, 1000.0)
	painter.camera.set_viewport_size(view)
	painter.camera.reset()
	var far: Array = dec.project_world_labels(painter.camera, painter.camera.tile_offsets(view.x), wl, view)
	check(has_country_lod(far, 0), "Far zoom shows macro empire (LOD0) country labels")
	check(not has_kind(far, "region"), "Far zoom hides province labels")

	# 近缩放：LOD0 淡出，省区标签出现（生产算法按 LOD 分叉）
	painter.camera.focus_point(Vector2(10.0, 50.0), 16.0)
	var near: Array = dec.project_world_labels(painter.camera, painter.camera.tile_offsets(view.x), wl, view)
	check(has_kind(near, "region"), "Near zoom reveals province labels")
	check(not has_lod(near, 0), "Near zoom fades out macro empire labels")

	# 割地：单地区国家整块割让后，其国家标签必须消失，归属并入新宗主
	var cid := ""
	for item in wl.all:
		if str(item.kind) == "country" and str(item.id) != "USA" and (layers.owner_regions.get(item.id, []) as Array).size() == 1:
			cid = str(item.id)
			break
	check(cid != "", "Found a labeled single-region country for cession test")
	if cid != "":
		var rid: String = str(layers.owner_regions[cid][0])
		var rev_before: int = layers.labels_revision
		check(sim.transfer_region(rid, "USA"), "transfer_region cedes %s to USA" % rid)
		layers.sync_dynamic_world(sim)
		check(str(layers.region_index[rid].owner) == "USA", "Ceded region owner updated in map layers")
		check((layers.owner_regions.get("USA", []) as Array).has(rid), "Ceded region listed under new owner")
		check(not layers.owner_regions.has(cid), "Former owner removed from owner_regions")
		check(layers.labels_revision > rev_before, "Cession bumps labels_revision so painter rebuilds labels")
		var wl2: Dictionary = dec.build_world_labels(layers, sim, painter.theme)
		check(find_label(wl2.all, cid).is_empty(), "Ceded single-region country loses its country label")
		check(not find_label(wl2.all, "USA").is_empty(), "New owner keeps its country label after cession")

	# 附属（vassal，overlord_color=true）：涂色随宗主，标签归属不变
	check(sim.countries.has("MEX"), "MEX present for subject test")
	sim.countries["MEX"]["subject_of"] = "USA"
	sim.countries["MEX"]["subject_type"] = "vassal"
	sim.subject_autonomy["MEX"] = 3
	sim.world_state_rev += 1
	layers.sync_dynamic_world(sim)
	check(DiplomacyEngine.effective_map_color_owner(sim, "MEX") == "USA", "Vassal effective map color owner is overlord")
	check(not (layers.owner_regions.get("MEX", []) as Array).is_empty(), "Vassal keeps its regions in owner_regions")
	var ov: Dictionary = layers.build_vector_overlay(1.0, sim, "political", "", "")
	var usa_col: Color = layers._atlas_fill_color(str(sim.countries["USA"].color))
	usa_col.a = 0.90
	var painted := 0
	var off := 0
	for drid in layers._changed_owner_regions:
		var tris: PackedVector2Array = layers.region_base_tris.get(drid, PackedVector2Array())
		if tris.is_empty():
			continue
		if str(sim.owners.get(drid, "")) == "MEX":
			painted += 1
			check((ov.cols[off] as Color).is_equal_approx(usa_col), "Vassal region painted with overlord color in political overlay")
		off += tris.size()
	check(painted > 0, "Vassal regions enter the dynamic recolor pass")
	var wl3: Dictionary = dec.build_world_labels(layers, sim, painter.theme)
	check(not find_label(wl3.all, "MEX").is_empty(), "Vassal keeps its own country label")

	# 保护国（overlord_color=false）：保留自身涂色，不再进入动态重染
	sim.countries["MEX"]["subject_type"] = "protectorate"
	sim.subject_autonomy["MEX"] = 0
	sim.world_state_rev += 1
	layers.sync_dynamic_world(sim)
	check(DiplomacyEngine.effective_map_color_owner(sim, "MEX") == "MEX", "Protectorate keeps its own map color owner")
	var still_changed := false
	for drid in layers._changed_owner_regions:
		if str(sim.owners.get(drid, "")) == "MEX":
			still_changed = true
	check(not still_changed, "Protectorate regions fall back to baked own-color atlas")

	var alk_lbl := find_label(wl.all, "ALK")
	check(not alk_lbl.is_empty() and str(alk_lbl.get("text", "")) == "俄美公司", "Map labels emit 俄美公司 for ALK")
	check(dec.lod_alpha(int(alk_lbl.get("lod", 1)), dec.lod_zoom(9.0)) > 0.8, "俄美公司 label meets LOD visibility at 180%% regional zoom (lod=%d)" % int(alk_lbl.get("lod", 1)))
	var alk_home: Dictionary = layers.country_home.get("ALK", {})
	var alk_anchor: Vector2 = Vector2(alk_home.get("anchor", Vector2.ZERO))
	check(alk_home.has("anchor") and alk_home.has("base_area") and alk_anchor.x < -120.0 and alk_anchor.y > 45.0, "country_home anchors ALK cleanly on Alaska rather than (0,0) or mid-Pacific")

	# Dynamic territory & name updates on annexation/loss/independence
	var alk_area0 := float(alk_home.get("base_area", 0.0))
	var rev_ak0: int = layers.labels_revision
	check(sim.transfer_region("STATE_ALASKA__ATB", "ALK"), "ALK expands into Interior Alaska")
	layers.sync_dynamic_world(sim)
	var alk_home_exp: Dictionary = layers.country_home.get("ALK", {})
	check(layers.labels_revision > rev_ak0 and float(alk_home_exp.get("base_area", 0.0)) > alk_area0 * 2.0, "Expanding territory recomputes country_home area and label revision")
	check(sim.transfer_region("STATE_ALASKA__ALK", "USA") and sim.transfer_region("STATE_ALASKA__ATB", "USA"), "Cede Alaska provinces away from ALK")
	layers.sync_dynamic_world(sim)
	var alk_kuril_anchor: Vector2 = Vector2(layers.country_home.get("ALK", {}).get("anchor", Vector2.ZERO))
	check(alk_kuril_anchor.x > 140.0, "Losing Alaska relocates country_home anchor across Pacific to Kurils (lon=%.1f)" % alk_kuril_anchor.x)
	sim.countries["ALK"]["subject_of"] = ""
	sim.recalculate()
	layers.sync_dynamic_world(sim)
	var wl_indep: Dictionary = dec.build_world_labels(layers, sim, painter.theme)
	var alk_indep := find_label(wl_indep.all, "ALK")
	check(not alk_indep.is_empty() and str(alk_indep.get("text", "")) == "阿拉斯加", "Map label switches dynamically from 俄美公司 to 阿拉斯加 upon independence")
	check(sim.transfer_region("STATE_SAKHALIN__kurils__ALK", "RUS"), "Annex last ALK region")
	layers.sync_dynamic_world(sim)
	var wl_gone: Dictionary = dec.build_world_labels(layers, sim, painter.theme)
	check(not layers.country_home.has("ALK") and find_label(wl_gone.all, "ALK").is_empty(), "Fully annexed ALK removes its map label")