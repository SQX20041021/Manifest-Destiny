extends SceneTree
## 任务#14：人口图层必须读取实时人口并按面积折算密度；面积在加载几何时缓存。
## 地图修正①：人口图层改为纯白底 + 单色密度加深（不透明填充，密度越高越深）。

const Simulation = preload("res://scripts/simulation.gd")
const MapPainter = preload("res://scripts/map_painter.gd")

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func luma(c: Color) -> float:
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b

func shoelace(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in range(poly.size()):
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5

func geo_area(layers, rid: String) -> float:
	var total := 0.0
	var polys: Array = layers.region_geo_poly.get(rid, [])
	var holes: Dictionary = layers.region_geo_holes.get(rid, {})
	for pi in range(polys.size()):
		total += absf(shoelace(polys[pi]))
		for hp: PackedVector2Array in holes.get(pi, []):
			total -= absf(shoelace(hp))
	return total

func area_of(layers, region: Dictionary) -> float:
	var a := float(region.get("area", 0.0))
	if a <= 0.0:
		a = geo_area(layers, str(region.id))
	return a

func _initialize() -> void:
	var sim = Simulation.new()
	sim.reset("USA")
	var painter = MapPainter.new(null)
	var layers = painter.layers
	layers.sync_dynamic_world(sim)

	# 1) 面积应在 MapPainter 加载几何时缓存到 region（只加字段不改几何）
	var cached := 0
	for region in layers.regions:
		if float(region.get("area", 0.0)) > 0.0:
			cached += 1
	check(cached == layers.regions.size(), "All regions carry a cached area field after geometry load (%d/%d)" % [cached, layers.regions.size()])

	# 缓存面积必须等于独立 shoelace（多边形减洞）
	var rid0: String = str(layers.regions[0].id)
	var expect0 := maxf(geo_area(layers, rid0), 0.001)
	check(absf(float(layers.region_index[rid0].get("area", 0.0)) - expect0) < 0.001, "Cached area equals shoelace of geometry minus holes")

	# 选面积悬殊的两个地区
	var small_rid := ""
	var big_rid := ""
	var small_a := 1e18
	var big_a := -1.0
	for region in layers.regions:
		var a := area_of(layers, region)
		if a <= 0.0:
			continue
		if a >= 0.3 and a < small_a:
			small_a = a
			small_rid = str(region.id)
		if a > big_a:
			big_a = a
			big_rid = str(region.id)
	check(small_rid != "" and big_rid != "" and big_a > small_a * 50.0, "Found regions with strongly contrasting areas")
	if small_rid == "" or big_rid == "":
		print("MAP LAYER TESTS: %d checks, %d failures" % [checks, failures.size()])
		quit(1)
		return

	# 2) 实时人口：sim.region_pops[rid].pop_m 优先。
	# 地图修正①（新行为断言，替代旧 alpha 渐变断言）：白底单色加深，
	# 填充不透明，密度越高颜色越深（亮度单调下降），低密度接近纯白。
	var r_small: Dictionary = layers.region_index[small_rid]
	sim.region_pops[small_rid] = {"pop_m": 0.05}
	var c_low: Color = layers._region_layer_color(r_small, sim, "population", "", "")
	sim.region_pops[small_rid] = {"pop_m": 6.0}
	var c_high: Color = layers._region_layer_color(r_small, sim, "population", "", "")
	check(c_low.a > 0.99 and c_high.a > 0.99, "Population fills are opaque over the white base (a=%.3f/%.3f)" % [c_low.a, c_high.a])
	check(luma(c_high) < luma(c_low) - 0.05, "Population layer reacts to live sim.region_pops.pop_m by darkening (luma %.3f -> %.3f)" % [luma(c_low), luma(c_high)])
	check(luma(c_low) > 0.85, "Low density stays near white (luma=%.3f)" % luma(c_low))
	check(c_high.r < c_low.r and c_high.g < c_low.g and c_high.b < c_low.b, "Monochrome deepening: every channel darkens with density")
	var prev_l := 2.0
	var mono_ok := true
	var small_area := maxf(area_of(layers, r_small), 0.001)
	for dens in [0.002, 0.02, 0.2, 1.5]:
		sim.region_pops[small_rid] = {"pop_m": small_area * dens}
		var cc: Color = layers._region_layer_color(r_small, sim, "population", "", "")
		if luma(cc) >= prev_l:
			mono_ok = false
		prev_l = luma(cc)
	check(mono_ok, "Density darkening is strictly monotonic across 0.002..1.5 pop/deg²")
	sim.region_pops[small_rid] = {"pop_m": small_area * 2.0}
	check(luma(layers._region_layer_color(r_small, sim, "population", "", "")) < 0.45, "Very high density reaches deep ink (luma=%.3f)" % luma(layers._region_layer_color(r_small, sim, "population", "", "")))

	# 3) 回退 sim.regions_meta[rid].population
	sim.region_pops.erase(small_rid)
	sim.regions_meta[small_rid]["population"] = 6.0
	var c_meta: Color = layers._region_layer_color(r_small, sim, "population", "", "")
	check(c_meta.is_equal_approx(c_high), "Falls back to regions_meta.population when pop_m record absent")

	# 4) 密度而非总量：同等实时人口下，面积越小着色越深（新行为：单色加深替代 alpha）
	layers.region_index[small_rid]["population"] = 2.0
	layers.region_index[big_rid]["population"] = 2.0
	sim.region_pops[small_rid] = {"pop_m": 2.0}
	sim.region_pops[big_rid] = {"pop_m": 2.0}
	var c_small: Color = layers._region_layer_color(layers.region_index[small_rid], sim, "population", "", "")
	var c_big: Color = layers._region_layer_color(layers.region_index[big_rid], sim, "population", "", "")
	check(luma(c_small) < luma(c_big) - 0.02, "Equal live population: denser (smaller) region gets darker ink (luma %.3f vs %.3f)" % [luma(c_small), luma(c_big)])

	# 5) 割地分裂后父/子地区面积缓存随之更新且守恒
	var parent_rid := ""
	for region in layers.regions:
		if str(sim.owners.get(region.id, "")) == "USA" and area_of(layers, region) > 20.0:
			parent_rid = str(region.id)
			break
	if parent_rid == "":
		parent_rid = big_rid
	var a_before := area_of(layers, layers.region_index[parent_rid])
	var child: String = sim.split_region(parent_rid, str(sim.owners.get(parent_rid, "USA")), "测试割让")
	check(child != "", "split_region succeeds for density test")
	if child != "":
		layers.sync_dynamic_world(sim)
		check(layers.region_index.has(child), "Split child installed in map layers")
		var a_parent := float(layers.region_index[parent_rid].get("area", 0.0))
		var a_child := float(layers.region_index.get(child, {}).get("area", 0.0))
		check(a_parent > 0.0 and a_child > 0.0, "Split parent and child carry updated cached areas")
		check(absf(a_parent + a_child - a_before) < a_before * 0.05 + 0.01, "Parent+child area conserved after split (%.3f + %.3f vs %.3f)" % [a_parent, a_child, a_before])

	# 6) 地图修正①：白底开关 + 州界细线 + 人口图层不再混入国家政治色
	painter.layer = "population"
	painter.sync_stage()
	check(painter._shader_mat != null and is_equal_approx(float(painter._shader_mat.get_shader_parameter("white_base")), 1.0), "Population lens switches atlas shader to pure white base")
	painter.layer = "political"
	painter.sync_stage()
	check(painter._shader_mat != null and is_equal_approx(float(painter._shader_mat.get_shader_parameter("white_base")), 0.0), "Political lens restores the baked atlas (white_base off)")
	check(MapPainter.state_border_alpha(1.0, "population") > 0.05, "Population lens keeps thin state borders even at world zoom")
	check(MapPainter.state_border_alpha(1.0, "political") <= 0.0, "Political lens keeps legacy zoom-gated state borders")

	var ov_pop: Dictionary = layers.build_vector_overlay(1.0, sim, "population", "", "")
	var country_cols: Array = []
	for cid in sim.countries:
		country_cols.append(layers._atlas_fill_color(str(sim.countries[cid].get("color", "7d8c78"))))
	var pop_political_leak := 0
	var pop_translucent := 0
	for col in ov_pop.cols:
		var c: Color = col
		if c.a < 0.99:
			pop_translucent += 1
		for pc in country_cols:
			if Color(c.r, c.g, c.b).is_equal_approx(Color(pc.r, pc.g, pc.b)):
				pop_political_leak += 1
				break
	check(pop_political_leak == 0, "Population overlay contains no country political colors (%d leaks)" % pop_political_leak)
	check(pop_translucent == 0, "Population overlay fills are fully opaque (%d translucent)" % pop_translucent)
	var ov_pol: Dictionary = layers.build_vector_overlay(1.0, sim, "political", "", "")
	var pol_painted := 0
	for col in ov_pol.cols:
		var c2: Color = col
		for pc in country_cols:
			if Color(c2.r, c2.g, c2.b).is_equal_approx(Color(pc.r, pc.g, pc.b)):
				pol_painted += 1
				break
	check(pol_painted > 0, "Political overlay still paints country colors (no regression)")

	# 7) Hover & Selection highlight optimization: lens coverage + 3-tier border over selected/hovered state
	var hov_rid := big_rid
	var pol_hov_col: Color = layers._region_layer_color(layers.region_index[hov_rid], sim, "political", "", hov_rid)
	var pop_base_col: Color = layers._region_layer_color(layers.region_index[hov_rid], sim, "population", "", "")
	var pop_hov_col: Color = layers._region_layer_color(layers.region_index[hov_rid], sim, "population", "", hov_rid)
	check(pol_hov_col.a >= 0.24, "Political hover fill luminance clearly visible (a=%.2f)" % pol_hov_col.a)
	check(pop_hov_col.a > 0.99 and not pop_hov_col.is_equal_approx(pop_base_col), "Population lens also highlights hovered region while staying opaque")
	var ov_both: Dictionary = layers.build_vector_overlay(1.0, sim, "political", hov_rid, hov_rid)
	var has_champagne := false
	var max_outline_w := 0.0
	for b_item in ov_both.batches:
		var bc: Color = b_item.col
		var bw: float = float(b_item.get("w", 0.0))
		max_outline_w = maxf(max_outline_w, bw)
		if bc.r > 0.98 and bc.g > 0.93 and bc.a > 0.90:
			has_champagne = true
	check(has_champagne, "3-tier champagne hover border emits even when hovering already-selected region")
	check(max_outline_w <= 2.6, "State highlight outlines refined and thin (max_w=%.2f <= 2.6)" % max_outline_w)

	# 8) Whole-nation country selection outer perimeter (no internal state borders!)
	var usa_outer: PackedVector2Array = layers.get_country_outer_segments("USA")
	var usa_raw_pts := 0
	for r_id_v in layers.owner_regions.get("USA", []):
		for segs: PackedVector2Array in layers._get_ring_segs(str(r_id_v)):
			usa_raw_pts += segs.size()
	check(not usa_outer.is_empty() and usa_outer.size() < usa_raw_pts, "USA country outer perimeter strips internal state borders (%d < %d)" % [usa_outer.size(), usa_raw_pts])
	var ov_country: Dictionary = layers.build_vector_overlay(1.0, sim, "political", "", "", "USA", "")
	var country_max_w := 0.0
	var has_country_border := false
	for bc_item in ov_country.batches:
		var bw_c: float = float(bc_item.get("w", 0.0))
		country_max_w = maxf(country_max_w, bw_c)
		if is_equal_approx(bw_c, 1.55):
			has_country_border = true
	check(has_country_border and country_max_w <= 3.3 and (ov_country.pts as PackedVector2Array).size() > 0, "Country select highlights full nation cleanly with thin outer outline (expected_w=1.55, max_w=%.2f <= 3.3)" % country_max_w)

	print("MAP LAYER TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)