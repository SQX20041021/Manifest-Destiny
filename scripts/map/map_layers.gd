extends RefCounted
## World geometry indexing, polygon caches, thematic map-mode lenses, and war/selection outlines.

const Data = preload("res://scripts/game_data.gd")
const MapCamera = preload("res://scripts/map/map_camera.gd")
const PolygonTriangulation = preload("res://scripts/map/polygon_triangulation.gd")
const ProvinceAtlas = preload("res://scripts/data/province_atlas.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const MarketEngine = preload("res://scripts/sim/market_engine.gd")

var regions: Array = []
var countries: Dictionary = {}
var cities: Array = []

var region_index: Dictionary = {}
var region_geo_poly: Dictionary = {}
var region_geo_holes: Dictionary = {}
var region_geo_bbox: Dictionary = {}
var region_poly_bboxes: Dictionary = {}
var region_fill_geo: Dictionary = {}
var region_base_poly: Dictionary = {}
var region_base_holes: Dictionary = {}
var region_base_tris: Dictionary = {}
var region_base_bbox: Dictionary = {}
var region_label_bbox: Dictionary = {}
var region_base_center: Dictionary = {}
var border_segments := PackedVector2Array()
var spatial_grid: Dictionary = {}
var country_geo_bbox: Dictionary = {}
var country_home: Dictionary = {}
var region_spines: Dictionary = {}
var owner_regions: Dictionary = {}
var labels_revision: int = 0
# 纯几何修订号：只在初次加载与区域分割时 bump。水网格/航线缓存等几何类缓存
# 以此为 key，避免国名/政体/归属变化触发全几何重扫。
var geometry_revision: int = 0
var _native_hit_dirty: bool = false
var native_hit_payload: Dictionary = {}
var hit_rid_table: Array[String] = []

var _outline_zoom: float = -1.0
var _outline_cache: Dictionary = {}
var _fill_zoom: float = -1.0
var _fill_cache: Dictionary = {}
var _baked_owners: Dictionary = {}
var _baked_color_owners: Dictionary = {}
var _baked_subject_cids: Dictionary = {}
var _unsplit_cache: Dictionary = {}
var _applied_splits_sig: String = ""
var _merged_cache: Dictionary = {}
var _applied_merged_sig: String = ""
var _dyn_owners_sig: String = ""
var _last_owner_rids: Dictionary = {}
var _changed_owner_regions: Array[String] = []
var _dyn_border_segments := PackedVector2Array()
var _dyn_border_polylines: Array = []
var _dyn_internal_seam_segments := PackedVector2Array()
var _dyn_erase_border_batches: Array = []
var _shared_edge_records: Array = []
var _region_shared_edges: Dictionary = {}
var _colony_border_sig: String = ""
var _colony_border_cache: Dictionary = {}
var _country_outer_colony_sig: String = ""
var _last_sim_ref: WeakRef = null
var _hatch_cache_sig: String = ""
var _hatch_cache_batches: Array = []
var lens_hover_group: Dictionary = {}
var lens_hover_sig: String = ""
var _last_world_rev: int = -1
var _last_topo_rev: int = -1
var _last_world_sim_id: int = 0
var _last_world_player: String = ""
var _last_owner_hash: int = 0
var _next_owner_check_ms: int = 0
var _ring_seg_cache: Dictionary = {}
var _country_outer_seg_cache: Dictionary = {}
var _subprovince_cache: Dictionary = {}
var _ordered_subprovince_cache: Dictionary = {}
var _impassable_base_tris := PackedVector2Array()
var _impassable_hatch_segs := PackedVector2Array()
var _impassable_outline_segs := PackedVector2Array()


func load_world_data() -> void:
	var data := Data.get_world_full()
	countries = data.get("countries", {})
	cities = data.get("cities", [])
	regions = []

	region_index.clear()
	region_geo_poly.clear()
	region_geo_holes.clear()
	region_geo_bbox.clear()
	region_poly_bboxes.clear()
	region_fill_geo.clear()
	region_base_poly.clear()
	region_base_holes.clear()
	region_base_tris.clear()
	region_base_bbox.clear()
	region_label_bbox.clear()
	region_base_center.clear()
	region_spines.clear()
	border_segments = PackedVector2Array()
	spatial_grid.clear()
	country_geo_bbox.clear()
	country_home.clear()
	owner_regions.clear()
	_outline_cache.clear()
	_fill_cache.clear()
	_baked_owners.clear()
	_baked_color_owners.clear()
	_baked_subject_cids.clear()
	_unsplit_cache.clear()
	_applied_splits_sig = ""
	_merged_cache.clear()
	_applied_merged_sig = ""
	_dyn_owners_sig = ""
	_last_owner_rids.clear()
	_changed_owner_regions.clear()
	_dyn_border_segments = PackedVector2Array()
	_dyn_internal_seam_segments = PackedVector2Array()
	_dyn_erase_border_batches.clear()
	_shared_edge_records.clear()
	_region_shared_edges.clear()
	_colony_border_sig = ""
	_colony_border_cache.clear()
	_country_outer_colony_sig = ""
	_ring_seg_cache.clear()
	_country_outer_seg_cache.clear()
	_subprovince_cache.clear()
	_ordered_subprovince_cache.clear()
	_impassable_base_tris = PackedVector2Array()
	_impassable_hatch_segs = PackedVector2Array()
	_impassable_outline_segs = PackedVector2Array()
	_last_world_rev = -1
	_last_topo_rev = -1
	_next_owner_check_ms = 0
	_outline_zoom = -1.0
	_fill_zoom = -1.0
	labels_revision += 1
	geometry_revision += 1

	var largest: Dictionary = {}
	var border_seen: Dictionary = {}
	var border_list: Array[Vector2] = []
	for region in data.get("regions", []):
		var rid: String = region.id
		var owner: String = region.owner
		_baked_owners[rid] = owner
		_baked_color_owners[rid] = DiplomacyEngine.effective_map_color_owner_from_countries(countries, owner)
		if str(countries.get(owner, {}).get("subject_of", "")) != "":
			_baked_subject_cids[owner] = true
		var lite := {
			"id": rid,
			"owner": owner,
			"name": region.name,
			"population": region.population,
			"resource": region.get("resource", ""),
			"terrain": region.get("terrain", ""),
			"center": region.center,
		}
		regions.append(lite)
		region_index[rid] = lite

		var polys: Array = []
		var base_polys: Array = []
		var base_tris := PackedVector2Array()
		var fills: Array = []
		var bbox = null
		var base_bbox = null
		var biggest_poly = null
		var biggest_area := 0.0

		var raw_holes: Array = region.get("holes", [])
		var geo_holes_by_ring: Dictionary = {}
		var base_holes_by_ring: Dictionary = {}
		var base_holes_all: Array = []
		var poly_bboxes: Array[Rect2] = []
		var poly_areas: Array[float] = []

		for pi in range(region.polygons.size()):
			var polygon: Array = region.polygons[pi]
			var n: int = polygon.size()
			var geo := PackedVector2Array()
			var bpoly := PackedVector2Array()
			var pb: Rect2
			geo.resize(n)
			bpoly.resize(n)
			for i in range(n):
				var p: Array = polygon[i]
				var g := Vector2(float(p[0]), float(p[1]))
				var bp := MapCamera.geo_to_base(g)
				geo[i] = g
				bpoly[i] = bp
				pb = Rect2(g, Vector2.ZERO) if i == 0 else pb.expand(g)
				bbox = Rect2(g, Vector2.ZERO) if bbox == null else bbox.expand(g)
				base_bbox = Rect2(bp, Vector2.ZERO) if base_bbox == null else base_bbox.expand(bp)
			polys.append(geo)
			base_polys.append(bpoly)
			poly_bboxes.append(pb)
			var a := absf(_poly_area(geo))
			poly_areas.append(a)
			if a > biggest_area:
				biggest_area = a
				biggest_poly = geo
			fills.append({"geo": geo, "tris": PackedInt32Array()})
			_append_ring_borders(bpoly, border_seen, border_list)

		for hring: Array in raw_holes:
			var hn: int = hring.size()
			if hn < 3:
				continue
			var hgeo := PackedVector2Array()
			var hbpoly := PackedVector2Array()
			var hb: Rect2
			hgeo.resize(hn)
			hbpoly.resize(hn)
			for hi in range(hn):
				var hp: Array = hring[hi]
				var hg := Vector2(float(hp[0]), float(hp[1]))
				hgeo[hi] = hg
				hbpoly[hi] = MapCamera.geo_to_base(hg)
				hb = Rect2(hg, Vector2.ZERO) if hi == 0 else hb.expand(hg)
			base_holes_all.append(hbpoly)
			_append_ring_borders(hbpoly, border_seen, border_list)
			var owner_pi := -1
			var best_area := 1e18
			var probes := [hgeo[0], hgeo[hn / 2], hb.get_center()]
			for pi in range(polys.size()):
				if poly_areas[pi] >= best_area or not poly_bboxes[pi].intersects(hb):
					continue
				for pr: Vector2 in probes:
					if Geometry2D.is_point_in_polygon(pr, polys[pi]):
						owner_pi = pi
						best_area = poly_areas[pi]
						break
			if owner_pi >= 0:
				if not geo_holes_by_ring.has(owner_pi):
					geo_holes_by_ring[owner_pi] = []
					base_holes_by_ring[owner_pi] = []
				geo_holes_by_ring[owner_pi].append(hgeo)
				base_holes_by_ring[owner_pi].append(hbpoly)

		for pi in range(base_polys.size()):
			PolygonTriangulation.append_triangulated(base_polys[pi], base_holes_by_ring.get(pi, []), base_tris)

		var gb: Rect2 = bbox if bbox != null else Rect2()
		region_geo_poly[rid] = polys
		if not geo_holes_by_ring.is_empty():
			region_geo_holes[rid] = geo_holes_by_ring
		region_fill_geo[rid] = fills
		region_geo_bbox[rid] = gb
		region_poly_bboxes[rid] = poly_bboxes
		region_base_poly[rid] = base_polys
		if not base_holes_all.is_empty():
			region_base_holes[rid] = base_holes_all
		region_base_tris[rid] = base_tris
		region_base_bbox[rid] = base_bbox if base_bbox != null else Rect2()
		if biggest_poly != null and biggest_poly.size() >= 3:
			var lbb := Rect2(MapCamera.geo_to_base(biggest_poly[0]), Vector2.ZERO)
			for pt in biggest_poly:
				lbb = lbb.expand(MapCamera.geo_to_base(pt))
			region_label_bbox[rid] = lbb
		else:
			region_label_bbox[rid] = region_base_bbox[rid]

		_register_grid_cells(rid, poly_bboxes)

		country_geo_bbox[owner] = gb if not country_geo_bbox.has(owner) else country_geo_bbox[owner].merge(gb)
		if not owner_regions.has(owner):
			owner_regions[owner] = []
		owner_regions[owner].append(rid)
		var total_poly_area := 0.0
		for a_ring in poly_areas:
			total_poly_area += a_ring
		for pi in geo_holes_by_ring:
			for hring: PackedVector2Array in geo_holes_by_ring[pi]:
				total_poly_area -= absf(_poly_area(hring))
		# 任务#14：加载几何时缓存投影面积（shoelace，只加字段不改几何），供人口密度图层使用。
		lite["area"] = maxf(total_poly_area, 0.001)
		var rc := Vector2(region.center[0], region.center[1])
		region_base_center[rid] = MapCamera.geo_to_base(rc)
		region_spines[rid] = _fit_base_spine([rid], region_base_center[rid])
		largest[rid] = {
			"center": rc,
			"area": maxf(total_poly_area, 0.001),
			"pop": float(region.get("population", 0.0)),
			"poly": biggest_poly,
			"bbox": gb,
			"bboxes": poly_bboxes,
		}

	border_segments = PackedVector2Array(border_list)
	for owner in owner_regions:
		var def_rid: String = str(countries.get(owner, {}).get("default_region", ""))
		country_home[owner] = _compute_country_home(owner_regions[owner], largest, def_rid)
		var sorted_rids: Array = owner_regions[owner].duplicate()
		sorted_rids.sort()
		_last_owner_rids[owner] = "|".join(sorted_rids)
	Data.release_full_world_polygons()
	_build_2d_shared_edges()
	rebuild_native_hit_index()


func _build_impassable_overlay_geometry() -> void:
	# Impassable regions are handled silently by simulation/pathfinding without map coloring or hatching.
	_impassable_base_tris = PackedVector2Array()
	_impassable_hatch_segs = PackedVector2Array()
	_impassable_outline_segs = PackedVector2Array()


func ensure_native_hit_index() -> void:
	if _native_hit_dirty:
		rebuild_native_hit_index()


func rebuild_native_hit_index() -> void:
	_native_hit_dirty = false
	var entries: Array = []
	hit_rid_table.clear()
	var rid_map: Dictionary = {}
	for rid_v in region_geo_poly:
		var rid: String = str(rid_v)
		var polys: Array = region_geo_poly[rid]
		var holes_by_ring: Dictionary = region_geo_holes.get(rid, {})
		var bboxes: Array = region_poly_bboxes.get(rid, [])
		var ridx := hit_rid_table.size()
		hit_rid_table.append(rid)
		rid_map[rid] = ridx
		for pi in range(polys.size()):
			var poly: PackedVector2Array = polys[pi]
			if poly.size() < 3:
				continue
			var bb: Rect2
			if pi < bboxes.size():
				bb = bboxes[pi]
			else:
				bb = Rect2(poly[0], Vector2.ZERO)
				for pt in poly:
					bb = bb.expand(pt)
			var area := maxf(0.0001, bb.size.x * bb.size.y)
			entries.append({"a": area, "ridx": ridx, "poly": poly, "bb": bb, "holes": holes_by_ring.get(pi, [])})
	entries.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.a) < float(y.a))

	var pts := PackedVector2Array()
	var ring_off := PackedInt32Array([0])
	var poly_reg := PackedInt32Array()
	var bbox := PackedFloat64Array()
	var hpts := PackedVector2Array()
	var hroff := PackedInt32Array([0])
	var hpoff := PackedInt32Array([0])
	var total_pts := 0
	var total_hpts := 0
	var total_hr := 0
	for e in entries:
		var poly: PackedVector2Array = e.poly
		pts.append_array(poly)
		total_pts += poly.size()
		ring_off.append(total_pts)
		poly_reg.append(int(e.ridx))
		var bb: Rect2 = e.bb
		bbox.append(bb.position.x)
		bbox.append(bb.position.y)
		bbox.append(bb.end.x)
		bbox.append(bb.end.y)
		var hlist: Array = e.holes
		for hp: PackedVector2Array in hlist:
			if hp.size() >= 3:
				hpts.append_array(hp)
				total_hpts += hp.size()
				hroff.append(total_hpts)
				total_hr += 1
		hpoff.append(total_hr)
	native_hit_payload = {
		"n_polys": entries.size(),
		"pts": pts,
		"ring_off": ring_off,
		"poly_reg": poly_reg,
		"bbox": bbox,
		"hole_pts": hpts,
		"hole_ring_off": hroff,
		"hole_poly_off": hpoff,
		"px": 0.0,
		"py": 0.0,
	}


func _register_grid_cells(rid: String, poly_bboxes: Array) -> void:
	var cells_seen: Dictionary = {}
	for pb: Rect2 in poly_bboxes:
		var gx0 := clampi(int(floor((pb.position.x + 180.0) / 10.0)), 0, 35)
		var gx1 := clampi(int(floor((pb.position.x + pb.size.x + 180.0) / 10.0)), 0, 35)
		var gy0 := clampi(int(floor((pb.position.y + 80.0) / 10.0)), 0, 15)
		var gy1 := clampi(int(floor((pb.position.y + pb.size.y + 80.0) / 10.0)), 0, 15)
		for cy in range(gy0, gy1 + 1):
			var row_off := cy * 36
			for cx in range(gx0, gx1 + 1):
				var cell := cx + row_off
				if cells_seen.has(cell):
					continue
				cells_seen[cell] = true
				if not spatial_grid.has(cell):
					spatial_grid[cell] = []
				if not (rid in spatial_grid[cell]):
					spatial_grid[cell].append(rid)


func _unregister_grid_cells(rid: String) -> void:
	for cell in spatial_grid:
		var arr: Array = spatial_grid[cell]
		if rid in arr:
			arr.erase(rid)


func _install_region_polys(rid: String, polys: Array, holes_by_ring: Dictionary) -> void:
	var base_polys: Array = []
	var base_tris := PackedVector2Array()
	var base_holes_all: Array = []
	var poly_bboxes: Array[Rect2] = []
	var gb: Rect2
	var bbb: Rect2
	var biggest_poly = null
	var biggest_area := -1.0
	for pi in range(polys.size()):
		var geo: PackedVector2Array = polys[pi]
		var n: int = geo.size()
		if n < 3:
			continue
		var bpoly := PackedVector2Array()
		bpoly.resize(n)
		var pb: Rect2
		for i in range(n):
			var g := geo[i]
			var bp := MapCamera.geo_to_base(g)
			bpoly[i] = bp
			pb = Rect2(g, Vector2.ZERO) if i == 0 else pb.expand(g)
			gb = Rect2(g, Vector2.ZERO) if (pi == 0 and i == 0) else gb.expand(g)
			bbb = Rect2(bp, Vector2.ZERO) if (pi == 0 and i == 0) else bbb.expand(bp)
		base_polys.append(bpoly)
		poly_bboxes.append(pb)
		var a := absf(_poly_area(geo))
		if a > biggest_area:
			biggest_area = a
			biggest_poly = geo
		var bh: Array = []
		for hg: PackedVector2Array in holes_by_ring.get(pi, []):
			var hbp := PackedVector2Array()
			hbp.resize(hg.size())
			for hi in range(hg.size()):
				hbp[hi] = MapCamera.geo_to_base(hg[hi])
			bh.append(hbp)
			base_holes_all.append(hbp)
		PolygonTriangulation.append_triangulated(bpoly, bh, base_tris)

	region_geo_poly[rid] = polys
	if holes_by_ring.is_empty():
		region_geo_holes.erase(rid)
	else:
		region_geo_holes[rid] = holes_by_ring
	region_geo_bbox[rid] = gb
	region_poly_bboxes[rid] = poly_bboxes
	region_base_poly[rid] = base_polys
	if base_holes_all.is_empty():
		region_base_holes.erase(rid)
	else:
		region_base_holes[rid] = base_holes_all
	region_base_tris[rid] = base_tris
	region_base_bbox[rid] = bbb
	if biggest_poly != null and biggest_poly.size() >= 3:
		var lbb := Rect2(MapCamera.geo_to_base(biggest_poly[0]), Vector2.ZERO)
		for pt in biggest_poly:
			lbb = lbb.expand(MapCamera.geo_to_base(pt))
		region_label_bbox[rid] = lbb
	else:
		region_label_bbox[rid] = bbb
	_register_grid_cells(rid, poly_bboxes)


# 领土归属变化后强制重算动态政治填充、国界线段与国家标签。
func invalidate_territory() -> void:
	_dyn_owners_sig = ""
	_last_world_rev = -1
	_last_topo_rev = -1
	_last_owner_hash = 0
	_next_owner_check_ms = 0
	labels_revision += 1


func sync_dynamic_world(sim) -> void:
	if sim == null:
		return
	_last_sim_ref = weakref(sim)
	var sid: int = sim.get_instance_id()
	var wrev: int = int(sim.world_state_rev)
	var trev: int = int(sim.topology_rev)
	var pl: String = str(sim.player)
	var now_ms: int = Time.get_ticks_msec()
	if _last_world_rev != -1 and wrev == _last_world_rev and trev == _last_topo_rev and sid == _last_world_sim_id and pl == _last_world_player and now_ms < _next_owner_check_ms:
		return
	var ohash: int = int(sim.owners.hash())
	_next_owner_check_ms = now_ms + 300
	if wrev == _last_world_rev and trev == _last_topo_rev and sid == _last_world_sim_id and pl == _last_world_player and ohash == _last_owner_hash:
		return
	_last_world_rev = wrev
	_last_topo_rev = trev
	_last_world_sim_id = sid
	_last_world_player = pl
	_last_owner_hash = ohash
	var split_keys: Array = sim.region_splits.keys()
	split_keys.sort_custom(func(a, b) -> bool:
		var oa: int = int(sim.region_splits[a].get("order", 0))
		var ob: int = int(sim.region_splits[b].get("order", 0))
		return oa < ob if oa != ob else str(a) < str(b)
	)
	var sp_sig := ""
	for sk in split_keys:
		var sp: Dictionary = sim.region_splits[sk]
		sp_sig += "%s:%s:%s:%s:%d:%.3f|" % [str(sk), str(sp.get("parent", "")), str(sp.get("mode", "")), str(sp.get("axis", "ns")), int(sp.get("prov_idx", -1)), float(sp.get("ratio", 0.5))]
	var merge_keys: Array = sim.merged_regions.keys() if sim.merged_regions is Dictionary else []
	merge_keys.sort()
	var merge_sig := ""
	for mk in merge_keys:
		merge_sig += "%s>%s|" % [str(mk), str(sim.merged_regions[mk])]

	var sp_changed := (sp_sig != _applied_splits_sig)
	var merge_changed := (merge_sig != _applied_merged_sig)
	if sp_changed or merge_changed:
		if not _merged_cache.is_empty():
			var par_map: Dictionary = _merged_cache.get("parents", {})
			for kp_id_v in par_map:
				var kp_id := str(kp_id_v)
				var kb: Dictionary = par_map[kp_id_v]
				_unregister_grid_cells(kp_id)
				region_geo_poly[kp_id] = kb.geo_poly
				if kb.geo_holes.is_empty():
					region_geo_holes.erase(kp_id)
				else:
					region_geo_holes[kp_id] = kb.geo_holes
				region_geo_bbox[kp_id] = kb.geo_bbox
				region_poly_bboxes[kp_id] = kb.poly_bboxes
				region_base_poly[kp_id] = kb.base_poly
				if kb.base_holes.is_empty():
					region_base_holes.erase(kp_id)
				else:
					region_base_holes[kp_id] = kb.base_holes
				region_base_tris[kp_id] = kb.base_tris
				region_base_bbox[kp_id] = kb.base_bbox
				region_label_bbox[kp_id] = kb.label_bbox
				region_base_center[kp_id] = kb.base_center
				if kb.has("spine"):
					region_spines[kp_id] = kb.spine
				if region_index.has(kp_id):
					region_index[kp_id]["name"] = kb.name
					region_index[kp_id]["population"] = kb.population
					region_index[kp_id]["center"] = kb.center
					region_index[kp_id]["area"] = kb.get("area", 0.0)
				_register_grid_cells(kp_id, kb.poly_bboxes)
			var abs_map: Dictionary = _merged_cache.get("absorbed", {})
			for abs_id_v in abs_map:
				var abs_id := str(abs_id_v)
				var ab: Dictionary = abs_map[abs_id_v]
				if not region_index.has(abs_id):
					var lite_r: Dictionary = ab.lite.duplicate()
					regions.append(lite_r)
					region_index[abs_id] = lite_r
				region_geo_poly[abs_id] = ab.geo_poly
				if not ab.geo_holes.is_empty():
					region_geo_holes[abs_id] = ab.geo_holes
				region_geo_bbox[abs_id] = ab.geo_bbox
				region_poly_bboxes[abs_id] = ab.poly_bboxes
				region_base_poly[abs_id] = ab.base_poly
				if not ab.base_holes.is_empty():
					region_base_holes[abs_id] = ab.base_holes
				region_base_tris[abs_id] = ab.base_tris
				region_base_bbox[abs_id] = ab.base_bbox
				region_label_bbox[abs_id] = ab.label_bbox
				region_base_center[abs_id] = ab.base_center
				if ab.has("spine"):
					region_spines[abs_id] = ab.spine
				_register_grid_cells(abs_id, ab.poly_bboxes)
			_merged_cache.clear()
		# Restore any previously split parent regions before re-applying splits
		for pr_id in _unsplit_cache:
			var bk: Dictionary = _unsplit_cache[pr_id]
			_unregister_grid_cells(pr_id)
			region_geo_poly[pr_id] = bk.geo_poly
			if bk.geo_holes.is_empty():
				region_geo_holes.erase(pr_id)
			else:
				region_geo_holes[pr_id] = bk.geo_holes
			region_geo_bbox[pr_id] = bk.geo_bbox
			region_poly_bboxes[pr_id] = bk.poly_bboxes
			region_base_poly[pr_id] = bk.base_poly
			if bk.base_holes.is_empty():
				region_base_holes.erase(pr_id)
			else:
				region_base_holes[pr_id] = bk.base_holes
			region_base_tris[pr_id] = bk.base_tris
			region_base_bbox[pr_id] = bk.base_bbox
			region_label_bbox[pr_id] = bk.label_bbox
			region_base_center[pr_id] = bk.base_center
			if bk.has("spine"):
				region_spines[pr_id] = bk.spine
			if region_index.has(pr_id):
				region_index[pr_id]["name"] = bk.name
				region_index[pr_id]["population"] = bk.population
				region_index[pr_id]["center"] = bk.center
				region_index[pr_id]["area"] = bk.get("area", 0.0)
			_register_grid_cells(pr_id, bk.poly_bboxes)
		_unsplit_cache.clear()
		for i in range(regions.size() - 1, -1, -1):
			var rid_chk: String = str(regions[i].id)
			if not _baked_owners.has(rid_chk):
				_unregister_grid_cells(rid_chk)
				region_index.erase(rid_chk)
				region_geo_poly.erase(rid_chk)
				region_geo_holes.erase(rid_chk)
				region_geo_bbox.erase(rid_chk)
				region_poly_bboxes.erase(rid_chk)
				region_base_poly.erase(rid_chk)
				region_base_holes.erase(rid_chk)
				region_base_tris.erase(rid_chk)
				region_base_bbox.erase(rid_chk)
				region_label_bbox.erase(rid_chk)
				region_base_center.erase(rid_chk)
				region_spines.erase(rid_chk)
				regions.remove_at(i)

		for sk in split_keys:
			var sp: Dictionary = sim.region_splits[sk]
			var pid: String = str(sp.get("parent", ""))
			var cid_reg: String = str(sk)
			if not region_geo_poly.has(pid) or not sim.regions_meta.has(cid_reg):
				continue
			if not _unsplit_cache.has(pid):
				var p_lite: Dictionary = region_index[pid]
				_unsplit_cache[pid] = {
					"geo_poly": region_geo_poly[pid],
					"geo_holes": region_geo_holes.get(pid, {}),
					"geo_bbox": region_geo_bbox[pid],
					"poly_bboxes": region_poly_bboxes[pid],
					"base_poly": region_base_poly[pid],
					"base_holes": region_base_holes.get(pid, []),
					"base_tris": region_base_tris[pid],
					"base_bbox": region_base_bbox[pid],
					"label_bbox": region_label_bbox[pid],
					"base_center": region_base_center[pid],
					"spine": region_spines.get(pid, {}),
					"name": p_lite.name,
					"population": p_lite.population,
					"center": p_lite.center,
					"area": float(p_lite.get("area", 0.0)),
				}
			var pb: Rect2 = region_geo_bbox[pid]
			var axis: String = str(sp.get("axis", "ns"))
			var ratio: float = clampf(float(sp.get("ratio", 0.5)), 0.2, 0.8)
			var par_box: PackedVector2Array
			var chd_box: PackedVector2Array
			if axis == "ew":
				var cut_x: float = lerpf(pb.position.x, pb.end.x, 1.0 - ratio)
				par_box = PackedVector2Array([Vector2(pb.position.x - 1.0, pb.position.y - 1.0), Vector2(cut_x, pb.position.y - 1.0), Vector2(cut_x, pb.end.y + 1.0), Vector2(pb.position.x - 1.0, pb.end.y + 1.0)])
				chd_box = PackedVector2Array([Vector2(cut_x, pb.position.y - 1.0), Vector2(pb.end.x + 1.0, pb.position.y - 1.0), Vector2(pb.end.x + 1.0, pb.end.y + 1.0), Vector2(cut_x, pb.end.y + 1.0)])
			else:
				var cut_y: float = lerpf(pb.position.y, pb.end.y, ratio)
				chd_box = PackedVector2Array([Vector2(pb.position.x - 1.0, pb.position.y - 1.0), Vector2(pb.end.x + 1.0, pb.position.y - 1.0), Vector2(pb.end.x + 1.0, cut_y), Vector2(pb.position.x - 1.0, cut_y)])
				par_box = PackedVector2Array([Vector2(pb.position.x - 1.0, cut_y), Vector2(pb.end.x + 1.0, cut_y), Vector2(pb.end.x + 1.0, pb.end.y + 1.0), Vector2(pb.position.x - 1.0, pb.end.y + 1.0)])

			var p_polys: Array = []
			var c_polys: Array = []
			var p_holes: Dictionary = {}
			var c_holes: Dictionary = {}
			var src_holes: Dictionary = region_geo_holes.get(pid, {})
			var src_polys: Array = region_geo_poly[pid]
			var is_tp_mode: bool = (str(sp.get("mode", "")) == "treaty_port" or axis == "tp")
			var tp_clipped := false
			if is_tp_mode:
				var atlas_pid_s: String = str(sp.get("atlas_pid", pid))
				var pidx_tp: int = int(sp.get("prov_idx", -1))
				if pidx_tp >= 0 and ProvinceAtlas.has_region(atlas_pid_s):
					var rprovs: Array = ProvinceAtlas.get_region_passable_provinces(atlas_pid_s)
					if pidx_tp < rprovs.size():
						for bp_tp: PackedVector2Array in (rprovs[pidx_tp] as Dictionary).get("polys", []):
							if bp_tp.size() < 3:
								continue
							var gp_tp := PackedVector2Array()
							gp_tp.resize(bp_tp.size())
							for bti in range(bp_tp.size()):
								gp_tp[bti] = _base_to_geo(bp_tp[bti])
							c_polys.append(gp_tp)
						if not c_polys.is_empty():
							var cur_p_polys: Array = src_polys.duplicate()
							var raw_p_holes: Array = []
							for cp_cut: PackedVector2Array in c_polys:
								var next_cur: Array = []
								for gp_cur: PackedVector2Array in cur_p_polys:
									var diff_res: Array = Geometry2D.clip_polygons(gp_cur, cp_cut)
									for piece: PackedVector2Array in diff_res:
										if piece.size() < 3 or absf(_poly_area(piece)) < 1e-6:
											continue
										if Geometry2D.is_polygon_clockwise(piece):
											raw_p_holes.append(piece)
										else:
											next_cur.append(piece)
								cur_p_polys = next_cur
							p_polys = cur_p_polys
							for pi_h in range(src_polys.size()):
								for hg_orig: PackedVector2Array in src_holes.get(pi_h, []):
									raw_p_holes.append(hg_orig)
							for rph: PackedVector2Array in raw_p_holes:
								if rph.is_empty():
									continue
								var hprobe := rph[0]
								for ppi in range(p_polys.size()):
									if Geometry2D.is_point_in_polygon(hprobe, p_polys[ppi]):
										if not p_holes.has(ppi):
											p_holes[ppi] = []
										p_holes[ppi].append(rph)
										break
							tp_clipped = not p_polys.is_empty()
			if not tp_clipped:
				for pi in range(src_polys.size()):
					var gp: PackedVector2Array = src_polys[pi]
					for cp_p in Geometry2D.intersect_polygons(gp, par_box):
						if cp_p.size() >= 3:
							p_polys.append(cp_p)
					for cp_c in Geometry2D.intersect_polygons(gp, chd_box):
						if cp_c.size() >= 3:
							c_polys.append(cp_c)
					for hg: PackedVector2Array in src_holes.get(pi, []):
						for hp_p in Geometry2D.intersect_polygons(hg, par_box):
							if hp_p.size() >= 3 and not p_polys.is_empty():
								var tidx: int = p_polys.size() - 1
								if not p_holes.has(tidx): p_holes[tidx] = []
								p_holes[tidx].append(hp_p)
						for hp_c in Geometry2D.intersect_polygons(hg, chd_box):
							if hp_c.size() >= 3 and not c_polys.is_empty():
								var cidx: int = c_polys.size() - 1
								if not c_holes.has(cidx): c_holes[cidx] = []
								c_holes[cidx].append(hp_c)
			if p_polys.is_empty():
				p_polys = src_polys.duplicate()
			if c_polys.is_empty():
				c_polys = src_polys.duplicate()

			_unregister_grid_cells(pid)
			_install_region_polys(pid, p_polys, p_holes)
			_install_region_polys(cid_reg, c_polys, c_holes)
			# 割地后几何改变，父/子地区面积缓存必须随新几何重算。
			region_index[pid]["area"] = maxf(_geo_area_of(pid), 0.001)
			var pmeta_s: Dictionary = sim.regions_meta[pid]
			var cmeta_s: Dictionary = sim.regions_meta[cid_reg]
			region_index[pid]["population"] = float(pmeta_s.get("population", 0.1))
			region_index[pid]["center"] = pmeta_s.get("center", [0.0, 0.0])
			region_base_center[pid] = MapCamera.geo_to_base(Vector2(float(region_index[pid]["center"][0]), float(region_index[pid]["center"][1])))
			region_spines[pid] = _fit_base_spine([pid], region_base_center[pid])
			var chd_ctr: Array = cmeta_s.get("center", [0.0, 0.0])
			region_base_center[cid_reg] = MapCamera.geo_to_base(Vector2(float(chd_ctr[0]), float(chd_ctr[1])))
			region_spines[cid_reg] = _fit_base_spine([cid_reg], region_base_center[cid_reg])
			var child_lite := {
				"id": cid_reg,
				"owner": str(sim.owners.get(cid_reg, sp.get("owner", ""))),
				"name": str(cmeta_s.get("name", cid_reg)),
				"population": float(cmeta_s.get("population", 0.1)),
				"resource": str(cmeta_s.get("resource", "")),
				"terrain": str(cmeta_s.get("terrain", "")),
				"center": chd_ctr,
				"is_treaty_port": bool(cmeta_s.get("is_treaty_port", false)),
				"area": maxf(_geo_area_of(cid_reg), 0.001),
			}
			regions.append(child_lite)
			region_index[cid_reg] = child_lite
		var merge_by_keep: Dictionary = {}
		if sim.merged_regions is Dictionary:
			for abs_v in sim.merged_regions:
				var abs_id: String = str(abs_v)
				var keep_id: String = str(sim.merged_regions[abs_v])
				if abs_id == "" or keep_id == "" or abs_id == keep_id:
					continue
				if not region_index.has(keep_id) or not region_index.has(abs_id):
					continue
				if not region_geo_poly.has(keep_id) or not region_geo_poly.has(abs_id):
					continue
				if not merge_by_keep.has(keep_id):
					merge_by_keep[keep_id] = []
				(merge_by_keep[keep_id] as Array).append(abs_id)
		if not merge_by_keep.is_empty():
			var m_par: Dictionary = {}
			var m_abs: Dictionary = {}
			var absorbed_set: Dictionary = {}
			for keep_id_v in merge_by_keep:
				var keep_id: String = str(keep_id_v)
				var abs_list: Array = merge_by_keep[keep_id_v]
				abs_list.sort()
				var k_lite: Dictionary = region_index[keep_id]
				m_par[keep_id] = {
					"geo_poly": region_geo_poly[keep_id],
					"geo_holes": region_geo_holes.get(keep_id, {}),
					"geo_bbox": region_geo_bbox[keep_id],
					"poly_bboxes": region_poly_bboxes[keep_id],
					"base_poly": region_base_poly[keep_id],
					"base_holes": region_base_holes.get(keep_id, []),
					"base_tris": region_base_tris[keep_id],
					"base_bbox": region_base_bbox[keep_id],
					"label_bbox": region_label_bbox[keep_id],
					"base_center": region_base_center[keep_id],
					"spine": region_spines.get(keep_id, {}),
					"name": k_lite.name,
					"population": k_lite.population,
					"center": k_lite.center,
					"area": float(k_lite.get("area", 0.0)),
				}
				var merged_polys: Array = (region_geo_poly[keep_id] as Array).duplicate()
				var raw_holes_pool: Array = []
				for kh_arr in region_geo_holes.get(keep_id, {}).values():
					for kh in kh_arr:
						raw_holes_pool.append(kh)
				for abs_id in abs_list:
					var a_lite: Dictionary = region_index[abs_id]
					m_abs[abs_id] = {
						"lite": a_lite.duplicate(),
						"geo_poly": region_geo_poly[abs_id],
						"geo_holes": region_geo_holes.get(abs_id, {}),
						"geo_bbox": region_geo_bbox[abs_id],
						"poly_bboxes": region_poly_bboxes[abs_id],
						"base_poly": region_base_poly[abs_id],
						"base_holes": region_base_holes.get(abs_id, []),
						"base_tris": region_base_tris[abs_id],
						"base_bbox": region_base_bbox[abs_id],
						"label_bbox": region_label_bbox[abs_id],
						"base_center": region_base_center[abs_id],
						"spine": region_spines.get(abs_id, {}),
					}
					for ah_arr in region_geo_holes.get(abs_id, {}).values():
						for ah in ah_arr:
							raw_holes_pool.append(ah)
					for ap: PackedVector2Array in region_geo_poly[abs_id]:
						if ap.size() < 3:
							continue
						var cur_p: PackedVector2Array = ap
						var guard_m := 0
						while guard_m < merged_polys.size():
							var mp_res: Array[PackedVector2Array] = Geometry2D.merge_polygons(merged_polys[guard_m], cur_p)
							if mp_res.size() == 1 and mp_res[0].size() >= 3:
								cur_p = mp_res[0]
								merged_polys.remove_at(guard_m)
							else:
								guard_m += 1
						merged_polys.append(cur_p)
					absorbed_set[abs_id] = true
					_unregister_grid_cells(abs_id)
					region_index.erase(abs_id)
					region_geo_poly.erase(abs_id)
					region_geo_holes.erase(abs_id)
					region_geo_bbox.erase(abs_id)
					region_poly_bboxes.erase(abs_id)
					region_base_poly.erase(abs_id)
					region_base_holes.erase(abs_id)
					region_base_tris.erase(abs_id)
					region_base_bbox.erase(abs_id)
					region_label_bbox.erase(abs_id)
					region_base_center.erase(abs_id)
					region_spines.erase(abs_id)
				var merged_holes: Dictionary = {}
				if not raw_holes_pool.is_empty() and not merged_polys.is_empty():
					for hr: PackedVector2Array in raw_holes_pool:
						if hr.size() < 3:
							continue
						var hprobe: Vector2 = hr[0]
						for mpi in range(merged_polys.size()):
							if Geometry2D.is_point_in_polygon(hprobe, merged_polys[mpi]):
								if not merged_holes.has(mpi):
									merged_holes[mpi] = []
								(merged_holes[mpi] as Array).append(hr)
								break
				_unregister_grid_cells(keep_id)
				_install_region_polys(keep_id, merged_polys, merged_holes)
				region_index[keep_id]["area"] = maxf(_geo_area_of(keep_id), 0.001)
				if sim.regions_meta.has(keep_id):
					var kmeta_m: Dictionary = sim.regions_meta[keep_id]
					region_index[keep_id]["name"] = str(kmeta_m.get("name", region_index[keep_id]["name"]))
					region_index[keep_id]["population"] = float(kmeta_m.get("population", region_index[keep_id]["population"]))
					region_index[keep_id]["center"] = kmeta_m.get("center", region_index[keep_id]["center"])
				var k_ctr: Array = region_index[keep_id]["center"]
				region_base_center[keep_id] = MapCamera.geo_to_base(Vector2(float(k_ctr[0]), float(k_ctr[1])))
				region_spines[keep_id] = _fit_base_spine([keep_id], region_base_center[keep_id])
			for ri in range(regions.size() - 1, -1, -1):
				if absorbed_set.has(str(regions[ri].id)):
					regions.remove_at(ri)
			_merged_cache = {"parents": m_par, "absorbed": m_abs}
		_applied_splits_sig = sp_sig
		_applied_merged_sig = merge_sig
		_dyn_owners_sig = ""
		_ring_seg_cache.clear()
		_country_outer_seg_cache.clear()
		_subprovince_cache.clear()
		_ordered_subprovince_cache.clear()
		_build_2d_shared_edges()
		labels_revision += 1
		geometry_revision += 1
		_native_hit_dirty = true

	var sub_keys := {}
	for k in _baked_subject_cids:
		sub_keys[k] = true
	for k in sim.subject_autonomy:
		sub_keys[k] = true
	for k in sim.countries:
		if str(sim.countries[k].get("subject_of", "")) != "":
			sub_keys[k] = true
	var sk_list := sub_keys.keys()
	sk_list.sort()
	var sub_parts := PackedStringArray()
	for sk in sk_list:
		var cid := str(sk)
		sub_parts.append("%s:%s:%s" % [cid, str(sim.countries.get(cid, {}).get("subject_of", "")), DiplomacyEngine.effective_map_color_owner(sim, cid)])
	var dyn_names_changed := false
	for cid_n in sim.countries:
		var live_c: Dictionary = sim.countries[cid_n]
		var live_name: String = str(live_c.get("name", cid_n))
		var live_gov: String = str(live_c.get("government", ""))
		var cached_c: Dictionary = countries.get(cid_n, {})
		if cached_c.is_empty():
			countries[cid_n] = live_c.duplicate(true)
			dyn_names_changed = true
		elif str(cached_c.get("name", "")) != live_name or str(cached_c.get("government", "")) != live_gov:
			var upd_c: Dictionary = cached_c.duplicate()
			upd_c["name"] = live_name
			upd_c["government"] = live_gov
			upd_c["subject_of"] = str(live_c.get("subject_of", ""))
			upd_c["subject_type"] = str(live_c.get("subject_type", ""))
			countries[cid_n] = upd_c
			dyn_names_changed = true
	var own_hash: String = "%d|%s|%s|%s" % [sim.owners.hash(), sp_sig, merge_sig, "|".join(sub_parts)]
	if own_hash != _dyn_owners_sig:
		_dyn_owners_sig = own_hash
		_country_outer_seg_cache.clear()
		_ordered_subprovince_cache.clear()
		owner_regions.clear()
		_changed_owner_regions.clear()
		_dyn_erase_border_batches.clear()
		var changed_set: Dictionary = {}
		var live_color_map: Dictionary = {}
		var merged_pars: Dictionary = _merged_cache.get("parents", {})
		for region in regions:
			var rid: String = region.id
			var live_owner: String = str(sim.owners.get(rid, region.owner))
			region.owner = live_owner
			if sim.regions_meta.has(rid):
				var live_rname: String = str(sim.regions_meta[rid].get("name", region.name))
				if str(region.name) != live_rname:
					region.name = live_rname
					dyn_names_changed = true
			if not owner_regions.has(live_owner):
				owner_regions[live_owner] = []
			owner_regions[live_owner].append(rid)
			var live_color_own := DiplomacyEngine.effective_map_color_owner(sim, live_owner)
			live_color_map[rid] = live_color_own
			var changed: bool = (live_owner != str(_baked_owners.get(rid, ""))) or (live_color_own != str(_baked_color_owners.get(rid, ""))) or bool(sim.region_splits.has(rid)) or _unsplit_cache.has(rid) or merged_pars.has(rid)
			if changed:
				_changed_owner_regions.append(rid)
				changed_set[rid] = true

		if _shared_edge_records.is_empty() and not regions.is_empty():
			_build_2d_shared_edges()

		var erase_by_owner: Dictionary = {}
		var intl_list: Array[Vector2] = []
		var seam_list: Array[Vector2] = []
		var seen_dyn: Dictionary = {}
		var pass1_eidx: Dictionary = {}
		for crid in _changed_owner_regions:
			for ei_v in _region_shared_edges.get(crid, []):
				pass1_eidx[int(ei_v)] = true
		var extra_repaint: Array[String] = []
		for ei_v in pass1_eidx:
			var rec: Dictionary = _shared_edge_records[int(ei_v)]
			var ra: String = str(rec.ra)
			var rb: String = str(rec.rb)
			var la: String = str(live_color_map.get(ra, ""))
			var lb: String = str(live_color_map.get(rb, ""))
			var ba: String = str(_baked_color_owners.get(ra, ""))
			var bb: String = str(_baked_color_owners.get(rb, ""))
			# 若任一侧是合并后的原分属地区或条约港拆分州，底图烘焙边界里可能仍残留被吸收子州与同国邻州之间的旧国界线！
			var had_baked_diff: bool = (ba != bb) or merged_pars.has(ra) or merged_pars.has(rb) or sim.region_splits.has(ra) or sim.region_splits.has(rb) or _unsplit_cache.has(ra) or _unsplit_cache.has(rb)
			if la != "" and la == lb and had_baked_diff:
				if not changed_set.has(ra):
					changed_set[ra] = true
					extra_repaint.append(ra)
				if not changed_set.has(rb):
					changed_set[rb] = true
					extra_repaint.append(rb)
		for erid in extra_repaint:
			_changed_owner_regions.append(erid)
		var pass2_eidx: Dictionary = pass1_eidx.duplicate()
		for erid in extra_repaint:
			for ei_v2 in _region_shared_edges.get(erid, []):
				pass2_eidx[int(ei_v2)] = true
		var seen_seam_ek: Dictionary = {}
		for ei_v3 in pass2_eidx:
			var rec2: Dictionary = _shared_edge_records[int(ei_v3)]
			var ra: String = str(rec2.ra)
			var rb: String = str(rec2.rb)
			var la: String = str(live_color_map.get(ra, ""))
			var lb: String = str(live_color_map.get(rb, ""))
			var ba: String = str(_baked_color_owners.get(ra, ""))
			var bb: String = str(_baked_color_owners.get(rb, ""))
			var seg_a: Vector2 = rec2.a
			var seg_b: Vector2 = rec2.b
			var ekey: int = int(rec2.ek)
			var had_baked_diff2: bool = (ba != bb) or merged_pars.has(ra) or merged_pars.has(rb) or sim.region_splits.has(ra) or sim.region_splits.has(rb) or _unsplit_cache.has(ra) or _unsplit_cache.has(rb)
			if la != "" and la == lb:
				if had_baked_diff2 and not seen_seam_ek.has(ekey):
					seen_seam_ek[ekey] = true
					if not erase_by_owner.has(la):
						erase_by_owner[la] = []
					(erase_by_owner[la] as Array).append(seg_a)
					(erase_by_owner[la] as Array).append(seg_b)
					seam_list.append(seg_a)
					seam_list.append(seg_b)
			elif la != lb:
				if changed_set.has(ra) or changed_set.has(rb) or (ba == bb):
					var oa_raw: String = str(sim.owners.get(ra, ""))
					var ob_raw: String = str(sim.owners.get(rb, ""))
					var da: bool = bool(sim.countries.get(oa_raw, {}).get("decentralized", false))
					var db: bool = bool(sim.countries.get(ob_raw, {}).get("decentralized", false))
					if not (da and db):
						if not seen_dyn.has(ekey):
							seen_dyn[ekey] = true
							intl_list.append(seg_a)
							intl_list.append(seg_b)
		for e_own in erase_by_owner.keys():
			var e_pts: Array = erase_by_owner[e_own]
			if not e_pts.is_empty():
				var raw_hex_e := str(sim.countries.get(str(e_own), {}).get("color", "7d8c78"))
				var e_col := _atlas_fill_color(raw_hex_e)
				e_col.a = 1.0
				var e_packed := PackedVector2Array(e_pts)
				_dyn_erase_border_batches.append({"col": e_col, "pts": e_packed, "polylines": _chain_segments_to_polylines(e_packed)})
		_dyn_internal_seam_segments = PackedVector2Array(seam_list)
		_dyn_border_segments = PackedVector2Array(intl_list)
		_dyn_border_polylines = _chain_segments_to_polylines(_dyn_border_segments)

		var home_changed := sp_changed or merge_changed
		var dead_owners: Array[String] = []
		for prev_own in country_home:
			if not owner_regions.has(prev_own):
				dead_owners.append(str(prev_own))
		for dead_own in dead_owners:
			country_home.erase(dead_own)
			_last_owner_rids.erase(dead_own)
			home_changed = true

		var dyn_meta_cache: Dictionary = {}
		for live_own in owner_regions:
			var rlist: Array = owner_regions[live_own]
			var parts: Array[String] = []
			for r_id in rlist:
				var s_r := str(r_id)
				if sim.region_splits.has(s_r) or _unsplit_cache.has(s_r):
					parts.append(s_r + "@" + sp_sig)
				else:
					parts.append(s_r)
			parts.sort()
			var rsig := "|".join(parts)
			if rsig != str(_last_owner_rids.get(live_own, "")):
				_last_owner_rids[live_own] = rsig
				for r_id in rlist:
					var s_r := str(r_id)
					if not dyn_meta_cache.has(s_r):
						dyn_meta_cache[s_r] = _region_meta_for(s_r)
				var def_rid: String = str(countries.get(live_own, {}).get("default_region", ""))
				country_home[live_own] = _compute_country_home(rlist, dyn_meta_cache, def_rid)
				home_changed = true
		if home_changed:
			labels_revision += 1
	elif dyn_names_changed:
		for region in regions:
			var rid_n: String = region.id
			if sim.regions_meta.has(rid_n):
				var live_rn: String = str(sim.regions_meta[rid_n].get("name", region.name))
				if str(region.name) != live_rn:
					region.name = live_rn
		labels_revision += 1
	var cur_csig: String = sim.colony_texture_signature()
	if cur_csig != _country_outer_colony_sig:
		_country_outer_colony_sig = cur_csig
		_country_outer_seg_cache.clear()


func _polys_close(pa: PackedVector2Array, pb: PackedVector2Array, max_dist: float) -> bool:
	var na := pa.size()
	var nb := pb.size()
	if na < 2 or nb < 2:
		return false
	var step_a := maxi(1, na / 32)
	var step_b := maxi(1, nb / 48)
	var md2 := max_dist * max_dist
	for i in range(0, na, step_a):
		var p := pa[i]
		for j in range(0, nb, step_b):
			var b0 := pb[j]
			var b1 := pb[(j + step_b) % nb]
			if Geometry2D.get_closest_point_to_segment(p, b0, b1).distance_squared_to(p) <= md2:
				return true
	return false


func _regions_near(ra: Dictionary, rb: Dictionary, margin: float = 2.6) -> bool:
	var ba: Rect2 = ra.bbox
	var bb: Rect2 = rb.bbox
	var hit := false
	if ba.size.x < 180.0 and bb.size.x < 180.0:
		hit = ba.grow(margin).intersects(bb)
	else:
		for pa: Rect2 in ra.bboxes:
			var ga := pa.grow(margin)
			for pb: Rect2 in rb.bboxes:
				if ga.intersects(pb):
					hit = true
					break
			if hit:
				break
	if not hit:
		return false
	if margin < 0.8 and ra.poly != null and rb.poly != null:
		return _polys_close(ra.poly, rb.poly, margin) or _polys_close(rb.poly, ra.poly, margin)
	return true


func _core_bbox_around(rids: Array, anchor: Vector2) -> Rect2:
	var core_bbox: Variant = null
	for crid in rids:
		for cpb: Rect2 in region_poly_bboxes.get(crid, []):
			if cpb.size.x >= 180.0:
				continue
			var mid_x := cpb.position.x + cpb.size.x * 0.5
			var sx := 0.0
			if mid_x - anchor.x > 180.0:
				sx = -360.0
			elif anchor.x - mid_x > 180.0:
				sx = 360.0
			var shifted := Rect2(Vector2(cpb.position.x + sx, cpb.position.y), cpb.size)
			core_bbox = shifted if core_bbox == null else core_bbox.merge(shifted)
	return core_bbox if core_bbox != null else Rect2(anchor - Vector2(6.0, 4.0), Vector2(12.0, 8.0))


func _geo_center_vec(c) -> Vector2:
	if c is Vector2:
		return c
	if c is Array and c.size() >= 2:
		return Vector2(float(c[0]), float(c[1]))
	return Vector2.ZERO


func _base_to_geo(p: Vector2) -> Vector2:
	var nx := wrapf(p.x / MapCamera.BASE_W, 0.0, 1.0)
	var ny := (p.y - MapCamera.BASE_Y) / MapCamera.BASE_H
	return Vector2(
		MapCamera.EXTENT[0] + nx * (MapCamera.EXTENT[2] - MapCamera.EXTENT[0]),
		MapCamera.EXTENT[3] - ny * (MapCamera.EXTENT[3] - MapCamera.EXTENT[1])
	)


func _point_in_any_region(base_pt: Vector2, rids: Array) -> bool:
	var gpt := _base_to_geo(base_pt)
	for rid in rids:
		var rpolys: Array = region_geo_poly.get(rid, [])
		var rholes: Dictionary = region_geo_holes.get(rid, {})
		for pi in range(rpolys.size()):
			if not Geometry2D.is_point_in_polygon(gpt, rpolys[pi]):
				continue
			var in_hole := false
			for hp: PackedVector2Array in rholes.get(pi, []):
				if Geometry2D.is_point_in_polygon(gpt, hp):
					in_hole = true
					break
			if not in_hole:
				return true
	return false


func _region_meta_for(rid: String) -> Dictionary:
	var lite: Dictionary = region_index.get(rid, {})
	var rc := _geo_center_vec(lite.get("center", Vector2.ZERO))
	var rpolys: Array = region_geo_poly.get(rid, [])
	var rholes: Dictionary = region_geo_holes.get(rid, {})
	var total_area := 0.0
	var big_poly = null
	var max_a := -1.0
	for pi in range(rpolys.size()):
		var p: PackedVector2Array = rpolys[pi]
		var pa := absf(_poly_area(p))
		total_area += pa
		if pa > max_a:
			max_a = pa
			big_poly = p
		for hp: PackedVector2Array in rholes.get(pi, []):
			total_area -= absf(_poly_area(hp))
	return {
		"center": rc,
		"area": maxf(total_area, 0.001),
		"pop": float(lite.get("population", 0.0)),
		"poly": big_poly,
		"bbox": region_geo_bbox.get(rid, Rect2()),
		"bboxes": region_poly_bboxes.get(rid, []),
	}


static func eval_spine(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return u * u * p0 + 2.0 * u * t * p1 + t * t * p2


static func eval_spine_tangent(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	return 2.0 * ((1.0 - t) * (p1 - p0) + t * (p2 - p1))


func _fit_base_spine(rids: Array, base_anchor: Vector2) -> Dictionary:
	var pts := PackedVector2Array()
	var wts := PackedFloat32Array()
	var total_area := 0.0

	for rid in rids:
		var tris: PackedVector2Array = region_base_tris.get(rid, PackedVector2Array())
		var n := tris.size()
		var i := 0
		while i + 2 < n:
			var a := tris[i]
			var b := tris[i + 1]
			var c := tris[i + 2]
			i += 3
			if absf(a.x - b.x) > 420.0 or absf(b.x - c.x) > 420.0 or absf(c.x - a.x) > 420.0:
				continue
			var tri_c := (a + b + c) / 3.0
			var sx := roundf((base_anchor.x - tri_c.x) / MapCamera.BASE_W) * MapCamera.BASE_W
			a.x += sx
			b.x += sx
			c.x += sx
			tri_c.x += sx
			var area := absf((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)) * 0.5
			if area < 0.04:
				continue
			total_area += area
			if area >= 1.2:
				var qw := area * 0.25
				pts.append(tri_c)
				pts.append((tri_c + a) * 0.5)
				pts.append((tri_c + b) * 0.5)
				pts.append((tri_c + c) * 0.5)
				wts.append(qw)
				wts.append(qw)
				wts.append(qw)
				wts.append(qw)
			else:
				pts.append(tri_c)
				wts.append(area)

	if pts.is_empty() or total_area < 0.1:
		var cwrap := Vector2(wrapf(base_anchor.x, 0.0, MapCamera.BASE_W), base_anchor.y)
		return {
			"p0": cwrap - Vector2(4.0, 0.0),
			"p1": cwrap,
			"p2": cwrap + Vector2(4.0, 0.0),
			"spine_len": 8.0,
			"perp_thick": 4.0,
			"base_area": maxf(total_area, 4.0),
			"angle": 0.0,
			"elongation": 1.0,
		}

	var w_tot := 0.0
	var mu := Vector2.ZERO
	for k in range(pts.size()):
		var w: float = wts[k]
		mu += pts[k] * w
		w_tot += w
	mu /= maxf(w_tot, 1e-6)

	var cxx := 0.0
	var cyy := 0.0
	var cxy := 0.0
	for k in range(pts.size()):
		var d := pts[k] - mu
		var w: float = wts[k]
		cxx += w * d.x * d.x
		cyy += w * d.y * d.y
		cxy += w * d.x * d.y
	cxx /= maxf(w_tot, 1e-6)
	cyy /= maxf(w_tot, 1e-6)
	cxy /= maxf(w_tot, 1e-6)

	var tr := cxx + cyy
	var diff := cxx - cyy
	var rad := sqrt(maxf(0.0, diff * diff + 4.0 * cxy * cxy))
	var lam1 := maxf(0.5 * (tr + rad), 1e-4)
	var lam2 := maxf(0.5 * (tr - rad), 1e-4)
	var elongation := sqrt(lam1 / lam2)

	var u_pca := Vector2.RIGHT
	if rad > 1e-5:
		u_pca = (Vector2(diff + rad, 2.0 * cxy) if diff >= 0.0 else Vector2(2.0 * cxy, -diff + rad)).normalized()
	if absf(u_pca.x) < 0.09:
		if u_pca.y > 0.0:
			u_pca = -u_pca
	elif u_pca.x < 0.0:
		u_pca = -u_pca

	var align_blend := smoothstep(1.22, 1.58, elongation)
	var u := Vector2.RIGHT.lerp(u_pca, align_blend).normalized()
	if u.x < 0.06:
		u = Vector2(maxf(u.x, 0.06), u.y).normalized()
	var v_axis := Vector2(-u.y, u.x)

	var s_vals := PackedFloat32Array()
	var t_vals := PackedFloat32Array()
	s_vals.resize(pts.size())
	t_vals.resize(pts.size())
	var s_min := 1e9
	var s_max := -1e9
	for k in range(pts.size()):
		var d := pts[k] - mu
		var sv := d.dot(u)
		var tv := d.dot(v_axis)
		s_vals[k] = sv
		t_vals[k] = tv
		s_min = minf(s_min, sv)
		s_max = maxf(s_max, sv)

	if s_max - s_min < 3.0:
		var cwrap := Vector2(wrapf(mu.x, 0.0, MapCamera.BASE_W), mu.y)
		return {
			"p0": cwrap - u * 3.0,
			"p1": cwrap,
			"p2": cwrap + u * 3.0,
			"spine_len": 6.0,
			"perp_thick": maxf(s_max - s_min, 3.0),
			"base_area": total_area,
			"angle": atan2(u.y, u.x),
			"elongation": elongation,
		}

	const NSLICES := 15
	var bin_w := PackedFloat32Array()
	var bin_tw := PackedFloat32Array()
	var bin_t2w := PackedFloat32Array()
	var bin_tmin := PackedFloat32Array()
	var bin_tmax := PackedFloat32Array()
	bin_w.resize(NSLICES)
	bin_tw.resize(NSLICES)
	bin_t2w.resize(NSLICES)
	bin_tmin.resize(NSLICES)
	bin_tmax.resize(NSLICES)
	for b in range(NSLICES):
		bin_tmin[b] = 1e9
		bin_tmax[b] = -1e9

	var s_span := maxf(s_max - s_min, 1e-4)
	for k in range(pts.size()):
		var b := clampi(int(((s_vals[k] - s_min) / s_span) * float(NSLICES)), 0, NSLICES - 1)
		var w: float = wts[k]
		var tv := t_vals[k]
		bin_w[b] += w
		bin_tw[b] += w * tv
		bin_t2w[b] += w * tv * tv
		bin_tmin[b] = minf(bin_tmin[b], tv)
		bin_tmax[b] = maxf(bin_tmax[b], tv)

	var max_bw := 1e-6
	var best_score := -1.0
	var peak_b := 0
	var anch_s := (base_anchor - mu).dot(u)
	for b in range(NSLICES):
		var sb := s_min + (float(b) + 0.5) / float(NSLICES) * s_span
		var score := bin_w[b] * (1.0 + 0.08 * exp(-pow((sb - anch_s) / maxf(s_span * 0.35, 1.0), 2.0)))
		max_bw = maxf(max_bw, bin_w[b])
		if score > best_score:
			best_score = score
			peak_b = b

	var b_lo := peak_b
	while b_lo > 0:
		if bin_w[b_lo - 1] >= max_bw * 0.06:
			b_lo -= 1
		elif b_lo >= 2 and bin_w[b_lo - 1] >= max_bw * 0.02 and bin_w[b_lo - 2] >= max_bw * 0.09:
			b_lo -= 2
		else:
			break
	var b_hi := peak_b
	while b_hi < NSLICES - 1:
		if bin_w[b_hi + 1] >= max_bw * 0.06:
			b_hi += 1
		elif b_hi <= NSLICES - 3 and bin_w[b_hi + 1] >= max_bw * 0.02 and bin_w[b_hi + 2] >= max_bw * 0.09:
			b_hi += 2
		else:
			break

	var s_step := s_span / float(NSLICES)
	var core_s0 := s_min + float(b_lo) * s_step
	var core_s1 := s_min + float(b_hi + 1) * s_step
	var core_span := maxf(core_s1 - core_s0, 2.0)

	var thick_samples: Array[float] = []
	var b_pad_lo := b_lo + maxi(0, (b_hi - b_lo) / 5)
	var b_pad_hi := b_hi - maxi(0, (b_hi - b_lo) / 5)
	for b in range(b_lo, b_hi + 1):
		if bin_w[b] <= 1e-5:
			continue
		var t_mean := bin_tw[b] / bin_w[b]
		var var_t := maxf(0.0, bin_t2w[b] / bin_w[b] - t_mean * t_mean)
		var est_t := minf(bin_tmax[b] - bin_tmin[b], maxf(sqrt(var_t) * 3.3, 1.8))
		if b >= b_pad_lo and b <= b_pad_hi:
			thick_samples.append(maxf(est_t, 2.2))
	if thick_samples.is_empty():
		thick_samples.append(4.0)
	thick_samples.sort()
	var perp_thick := clampf(thick_samples[thick_samples.size() / 2], 2.2, maxf(s_span * 1.2, 60.0))

	var s_targets := [lerpf(core_s0, core_s1, 0.12), lerpf(core_s0, core_s1, 0.50), lerpf(core_s0, core_s1, 0.88)]
	var sig_s := maxf(core_span * 0.22, 2.5)
	var q_pts: Array[Vector2] = []
	for st_v in s_targets:
		var st := float(st_v)
		var kw_sum := 0.0
		var kt_sum := 0.0
		for b in range(b_lo, b_hi + 1):
			if bin_w[b] <= 1e-5:
				continue
			var sb := s_min + (float(b) + 0.5) * s_step
			var kw := bin_w[b] * exp(-0.5 * pow((sb - st) / sig_s, 2.0))
			kw_sum += kw
			kt_sum += kw * (bin_tw[b] / bin_w[b])
		var tk := (kt_sum / kw_sum) if kw_sum > 1e-6 else 0.0
		q_pts.append(mu + u * st + v_axis * tk)

	var p0: Vector2 = q_pts[0]
	var qm: Vector2 = q_pts[1]
	var p2: Vector2 = q_pts[2]
	var chord_mid := (p0 + p2) * 0.5
	var chord_len := maxf(p0.distance_to(p2), 2.0)
	var sag := qm - chord_mid
	if sag.length() > chord_len * 0.24:
		sag = sag.normalized() * (chord_len * 0.24)
	if sag.length() < chord_len * 0.025 and chord_len >= 40.0 and absf(u.y) < 0.28:
		sag += Vector2(0.0, -chord_len * 0.042)
	var p1 := chord_mid + sag * 2.0

	var b_mid := eval_spine(p0, p1, p2, 0.5)
	if not _point_in_any_region(b_mid, rids):
		var best_p := b_mid
		var best_d2 := 1e18
		for k in range(pts.size()):
			var d2 := pts[k].distance_squared_to(b_mid)
			if d2 < best_d2:
				best_d2 = d2
				best_p = pts[k]
		var pull := best_p - b_mid
		p0 += pull * 0.25
		p2 += pull * 0.25
		p1 += pull * 1.65
		b_mid = eval_spine(p0, p1, p2, 0.5)

	var wrap_dx := wrapf(b_mid.x, 0.0, MapCamera.BASE_W) - b_mid.x
	p0.x += wrap_dx
	p1.x += wrap_dx
	p2.x += wrap_dx

	var spine_len := 0.0
	var prev_b := p0
	for step_i in range(1, 9):
		var cur_b := eval_spine(p0, p1, p2, float(step_i) / 8.0)
		spine_len += prev_b.distance_to(cur_b)
		prev_b = cur_b
	var end_vec := p2 - p0
	var angle := atan2(end_vec.y, end_vec.x)
	return {
		"p0": p0,
		"p1": p1,
		"p2": p2,
		"spine_len": maxf(spine_len, 2.0),
		"perp_thick": perp_thick,
		"base_area": total_area,
		"angle": angle,
		"elongation": elongation,
	}


func compute_group_spine(rids: Array) -> Dictionary:
	if rids.is_empty():
		return _compute_country_home([], {}, "")
	var meta_map: Dictionary = {}
	for r_id in rids:
		var sr := str(r_id)
		meta_map[sr] = _region_meta_for(sr)
	return _compute_country_home(rids, meta_map, "")


func _compute_country_home(rids: Array, reg_meta: Dictionary, def_rid: String = "") -> Dictionary:
	if rids.is_empty():
		return {"anchor": Vector2.ZERO, "chord": 10.0, "bbox": Rect2(), "p0": Vector2.ZERO, "p1": Vector2.ZERO, "p2": Vector2.ZERO, "spine_len": 10.0, "perp_thick": 4.0, "base_area": 4.0, "angle": 0.0, "elongation": 1.0}
	if rids.size() == 1:
		var info: Dictionary = reg_meta[rids[0]]
		var rc := _geo_center_vec(info.center)
		var single_chord: float = _chord_at(info.poly, rc.y) if info.poly != null else 10.0
		var sp: Dictionary = region_spines.get(rids[0], {})
		if sp.is_empty():
			sp = _fit_base_spine(rids, MapCamera.geo_to_base(rc))
		var out := {"anchor": rc, "chord": clampf(single_chord, 1.0, 105.0), "bbox": _core_bbox_around(rids, rc)}
		out.merge(sp)
		return out

	# Split owned regions into connected landmass clusters (bridging narrow straits <= 2.6 deg)
	var visited: Dictionary = {}
	var clusters: Array = []
	var max_c_area := 1e-6
	var max_c_pop := 1e-6
	for start_id in rids:
		if visited.has(start_id):
			continue
		var queue := [start_id]
		visited[start_id] = true
		var comp: Array = []
		var comp_area := 0.0
		var comp_pop := 0.0
		var comp_has_def := false
		while not queue.is_empty():
			var cur: String = queue.pop_back()
			comp.append(cur)
			var cur_meta: Dictionary = reg_meta[cur]
			comp_area += cur_meta.area
			comp_pop += cur_meta.pop
			if def_rid != "" and cur == def_rid:
				comp_has_def = true
			for other in rids:
				if visited.has(other):
					continue
				if _regions_near(cur_meta, reg_meta[other], 0.28):
					visited[other] = true
					queue.append(other)
		max_c_area = maxf(max_c_area, comp_area)
		max_c_pop = maxf(max_c_pop, comp_pop)
		clusters.append({"rids": comp, "area": comp_area, "pop": comp_pop, "has_def": comp_has_def})

	clusters.sort_custom(func(a, b):
		var sa: float = (10.0 if a.has_def else 0.0) + 0.65 * (a.pop / max_c_pop) + 0.35 * (a.area / max_c_area)
		var sb: float = (10.0 if b.has_def else 0.0) + 0.65 * (b.pop / max_c_pop) + 0.35 * (b.area / max_c_area)
		return sa > sb
	)
	var core: Array = clusters[0].rids
	var total_area := maxf(clusters[0].area, 1e-6)
	var total_pop := 0.0
	for rid in core:
		total_pop += reg_meta[rid].pop
	total_pop = maxf(total_pop, 1e-6)

	var anchor := Vector2.ZERO
	var w_sum := 0.0
	var ref_x: float = _geo_center_vec(reg_meta[core[0]].center).x
	for rid in core:
		var info: Dictionary = reg_meta[rid]
		var rc := _geo_center_vec(info.center)
		rc.x = wrapf(rc.x - ref_x, -180.0, 180.0) + ref_x
		var w: float = 0.50 * (float(info.area) / total_area) + 0.50 * (float(info.pop) / total_pop)
		anchor += rc * w
		w_sum += w
	if w_sum > 0.0:
		anchor /= w_sum
	anchor.x = wrapf(anchor.x, -180.0, 180.0)

	# Ensure anchor lies inside an owned polygon (excluding interior holes) of the core cluster
	var inside := false
	for rid in core:
		var rpolys: Array = region_geo_poly.get(rid, [])
		var rholes: Dictionary = region_geo_holes.get(rid, {})
		for pi in range(rpolys.size()):
			if not Geometry2D.is_point_in_polygon(anchor, rpolys[pi]):
				continue
			var in_hole := false
			for hp: PackedVector2Array in rholes.get(pi, []):
				if Geometry2D.is_point_in_polygon(anchor, hp):
					in_hole = true
					break
			if not in_hole:
				inside = true
				break
		if inside:
			break
	if not inside:
		var best_d := 1e12
		var best_c: Vector2 = _geo_center_vec(reg_meta[core[0]].center)
		for rid in core:
			var c: Vector2 = _geo_center_vec(reg_meta[rid].center)
			var d := c.distance_squared_to(anchor)
			if d < best_d:
				best_d = d
				best_c = c
		anchor = best_c

	# Compute merged horizontal chord near anchor.y (ignoring antimeridian wraps > 180 deg)
	var spans: Array = []
	for rid in core:
		for poly in region_geo_poly.get(rid, []):
			var min_x := 1e9
			var max_x := -1e9
			var min_y := 1e9
			var max_y := -1e9
			for pt in poly:
				min_x = minf(min_x, pt.x)
				max_x = maxf(max_x, pt.x)
				min_y = minf(min_y, pt.y)
				max_y = maxf(max_y, pt.y)
			if max_x - min_x < 180.0 and min_y <= anchor.y + 5.0 and max_y >= anchor.y - 5.0:
				spans.append(Vector2(min_x, max_x))
	var chord := 0.0
	if not spans.is_empty():
		spans.sort_custom(func(a, b): return a.x < b.x)
		var merged: Array = [spans[0]]
		for i in range(1, spans.size()):
			var s: Vector2 = spans[i]
			var last: Vector2 = merged[merged.size() - 1]
			if s.x <= last.y + 4.0:
				merged[merged.size() - 1] = Vector2(last.x, maxf(last.y, s.y))
			else:
				merged.append(s)
		for iv in merged:
			if anchor.x >= iv.x - 2.0 and anchor.x <= iv.y + 2.0:
				chord = maxf(chord, iv.y - iv.x)
		if chord <= 0.0:
			for iv in merged:
				chord = maxf(chord, iv.y - iv.x)
	if chord <= 0.0:
		var fallback_info: Dictionary = reg_meta[core[0]]
		chord = _chord_at(fallback_info.poly, anchor.y) if fallback_info.poly != null else 10.0

	var spine := _fit_base_spine(core, MapCamera.geo_to_base(anchor))
	var b_center := eval_spine(spine.p0, spine.p1, spine.p2, 0.5)
	if _point_in_any_region(b_center, core):
		anchor = _base_to_geo(b_center)
	var res := {"anchor": anchor, "chord": clampf(chord, 1.0, 105.0), "bbox": _core_bbox_around(core, anchor)}
	res.merge(spine)
	return res


func _build_2d_shared_edges() -> void:
	_shared_edge_records.clear()
	_region_shared_edges.clear()
	var edge_map: Dictionary = {}
	for region in regions:
		var rid: String = str(region.id)
		var polys: Array = region_base_poly.get(rid, [])
		for poly: PackedVector2Array in polys:
			var n := poly.size()
			if n < 2:
				continue
			for i in range(n):
				var a := poly[i]
				var b := poly[(i + 1) % n]
				if absf(a.x - b.x) > 300.0 or a.distance_squared_to(b) < 0.0004:
					continue
				var ax_i: int = clampi(int(round(a.x * 16.0)) + 1024, 0, 32767)
				var ay_i: int = clampi(int(round(a.y * 16.0)) + 1024, 0, 32767)
				var bx_i: int = clampi(int(round(b.x * 16.0)) + 1024, 0, 32767)
				var by_i: int = clampi(int(round(b.y * 16.0)) + 1024, 0, 32767)
				var k0: int = (ax_i << 15) | ay_i
				var k1: int = (bx_i << 15) | by_i
				if k0 == k1:
					continue
				var ek: int = (mini(k0, k1) << 30) | maxi(k0, k1)
				if not edge_map.has(ek):
					edge_map[ek] = [a, b, rid, "", ek]
				else:
					var rec: Array = edge_map[ek]
					if str(rec[3]) == "" and str(rec[2]) != rid:
						rec[3] = rid
	for rec_v in edge_map.values():
		var rec: Array = rec_v
		if str(rec[3]) != "":
			var ra_s: String = str(rec[2])
			var rb_s: String = str(rec[3])
			var seg_a: Vector2 = rec[0]
			var seg_b: Vector2 = rec[1]
			var rec_d := {
				"ra": ra_s,
				"rb": rb_s,
				"a": seg_a,
				"b": seg_b,
				"ek": int(rec[4]),
			}
			var ridx: int = _shared_edge_records.size()
			_shared_edge_records.append(rec_d)
			if not _region_shared_edges.has(ra_s):
				_region_shared_edges[ra_s] = []
			(_region_shared_edges[ra_s] as Array).append(ridx)
			if not _region_shared_edges.has(rb_s):
				_region_shared_edges[rb_s] = []
			(_region_shared_edges[rb_s] as Array).append(ridx)


static func _quant_edge_key_base(a: Vector2, b: Vector2) -> int:
	var ka: int = (clampi(int(round(a.x * 16.0)) + 1024, 0, 32767) << 15) | clampi(int(round(a.y * 16.0)) + 1024, 0, 32767)
	var kb: int = (clampi(int(round(b.x * 16.0)) + 1024, 0, 32767) << 15) | clampi(int(round(b.y * 16.0)) + 1024, 0, 32767)
	if ka == kb:
		return -1
	return (mini(ka, kb) << 30) | maxi(ka, kb)


static func _chain_segments_to_polylines(segs: PackedVector2Array, snap_scale: float = 64.0) -> Array:
	var n_pts: int = segs.size()
	if n_pts < 2:
		return []
	var adj: Dictionary = {}
	var edges: Array = []
	var e_idx := 0
	var i := 0
	while i + 1 < n_pts:
		var a: Vector2 = segs[i]
		var b: Vector2 = segs[i + 1]
		i += 2
		if absf(a.x - b.x) > 300.0 or a.distance_squared_to(b) < 0.0004:
			continue
		var ka := Vector2i(int(round(a.x * snap_scale)), int(round(a.y * snap_scale)))
		var kb := Vector2i(int(round(b.x * snap_scale)), int(round(b.y * snap_scale)))
		if ka == kb:
			continue
		edges.append([a, b, ka, kb])
		if not adj.has(ka):
			adj[ka] = []
		(adj[ka] as Array).append(e_idx)
		if not adj.has(kb):
			adj[kb] = []
		(adj[kb] as Array).append(e_idx)
		e_idx += 1
	if edges.is_empty():
		return []
	var used := PackedByteArray()
	used.resize(edges.size())
	var out: Array = []
	# Pass 1: start from degree-1 / odd-degree endpoints so open frontier curves trace end-to-end without splitting.
	for pass_idx in range(2):
		for start_ei in range(edges.size()):
			if used[start_ei] != 0:
				continue
			var e0: Array = edges[start_ei]
			var k_a: Vector2i = e0[2]
			var k_b: Vector2i = e0[3]
			var deg_a: int = (adj[k_a] as Array).size()
			var deg_b: int = (adj[k_b] as Array).size()
			if pass_idx == 0 and (deg_a % 2 == 0) and (deg_b % 2 == 0):
				continue
			var chain := PackedVector2Array()
			var start_k: Vector2i
			var cur_k: Vector2i
			if pass_idx == 0 and (deg_b % 2 == 1) and (deg_a % 2 == 0):
				start_k = k_b
				cur_k = k_a
				chain.append(e0[1])
				chain.append(e0[0])
			else:
				start_k = k_a
				cur_k = k_b
				chain.append(e0[0])
				chain.append(e0[1])
			used[start_ei] = 1
			var guard := 0
			while cur_k != start_k and guard < edges.size() + 4:
				guard += 1
				var nxt_ei := -1
				for cand_v in adj.get(cur_k, []):
					var cand: int = int(cand_v)
					if used[cand] == 0:
						nxt_ei = cand
						break
				if nxt_ei < 0:
					break
				used[nxt_ei] = 1
				var en: Array = edges[nxt_ei]
				if en[2] == cur_k:
					if chain[chain.size() - 1].distance_squared_to(en[1]) > 0.0002:
						chain.append(en[1])
					cur_k = en[3]
				else:
					if chain[chain.size() - 1].distance_squared_to(en[0]) > 0.0002:
						chain.append(en[0])
					cur_k = en[2]
			if cur_k == start_k and chain.size() >= 3 and chain[0].distance_squared_to(chain[chain.size() - 1]) > 0.0002:
				chain.append(chain[0])
			if chain.size() >= 2:
				out.append(chain)
	return out


func get_colony_border_data(sim) -> Dictionary:
	if sim == null:
		return {"erase_batches": [], "intl_segs": PackedVector2Array(), "by_owner": {}, "dissolved_edges": {}, "touched_homeland": {}, "clipped_homeland_all": PackedVector2Array(), "frontier_polylines": [], "clipped_homeland_polylines": [], "rim_batches": []}
	var csig: String = "%s|%s" % [sim.colony_texture_signature(), _dyn_owners_sig]
	if csig == _colony_border_sig and not _colony_border_cache.is_empty():
		return _colony_border_cache
	var active_cols: Array = _active_colony_entries(sim)
	if active_cols.is_empty():
		var empty_res := {"erase_batches": [], "intl_segs": PackedVector2Array(), "by_owner": {}, "dissolved_edges": {}, "touched_homeland": {}, "clipped_homeland_all": PackedVector2Array(), "frontier_polylines": [], "clipped_homeland_polylines": [], "rim_batches": []}
		_colony_border_sig = csig
		_colony_border_cache = empty_res
		return empty_res
	var edge_groups: Dictionary = {}
	var col_rids_by_cid: Dictionary = {}
	var claimed_by_cid: Dictionary = {}
	for ce_v in active_cols:
		var ce: Dictionary = ce_v
		var cid: String = str(ce.cid)
		if (ce.claimed_cells as Array).is_empty():
			continue
		if not edge_groups.has(cid):
			edge_groups[cid] = {}
			col_rids_by_cid[cid] = {}
			claimed_by_cid[cid] = []
		(col_rids_by_cid[cid] as Dictionary)[str(ce.rid)] = true
		var emap: Dictionary = edge_groups[cid]
		var c_polys: Array = claimed_by_cid[cid]
		for cc_v in ce.claimed_cells:
			for bp: PackedVector2Array in cc_v.get("polys", []):
				var bn := bp.size()
				if bn < 3:
					continue
				c_polys.append(bp)
				for bi in range(bn):
					var a := bp[bi]
					var b := bp[(bi + 1) % bn]
					if absf(a.x - b.x) > 300.0 or a.distance_squared_to(b) < 0.0004:
						continue
					var ek := _quant_edge_key_base(a, b)
					if ek < 0:
						continue
					if not emap.has(ek):
						emap[ek] = {"a": a, "b": b, "col_cnt": 1, "hom_cnt": 0}
					else:
						var er: Dictionary = emap[ek]
						er["col_cnt"] = int(er["col_cnt"]) + 1

	var erase_batches: Array = []
	var intl_segs := PackedVector2Array()
	var by_owner: Dictionary = {}
	var dissolved_edges: Dictionary = {}
	var touched_homeland: Dictionary = {}
	var clipped_homeland_all := PackedVector2Array()
	var frontier_polylines_all: Array = []
	var clipped_homeland_polylines_all: Array = []
	var rim_batches: Array = []

	for cid_v in edge_groups:
		var cid: String = str(cid_v)
		var emap: Dictionary = edge_groups[cid]
		var target_rids: Dictionary = col_rids_by_cid[cid]
		var cid_color_own := DiplomacyEngine.effective_map_color_owner(sim, cid)
		var adj_homeland: Dictionary = {}
		for rid_t in target_rids:
			var rts := str(rid_t)
			var rm_t: Dictionary = sim.regions_meta.get(rts, {})
			for nb_v in rm_t.get("neighbors", []):
				var nb_s := str(nb_v)
				if str(sim.owners.get(nb_s, "")) == cid and not adj_homeland.has(nb_s):
					adj_homeland[nb_s] = true

		# 1. Fuse claimed sub-province polygons into watertight outer union rings (zero cracks between claimed provinces)
		var raw_claimed_rings: Array = claimed_by_cid.get(cid, [])
		var merged_outers: Array[PackedVector2Array] = []
		if raw_claimed_rings.size() == 1:
			var single_r: PackedVector2Array = raw_claimed_rings[0]
			if single_r.size() >= 3:
				if Geometry2D.is_polygon_clockwise(single_r):
					single_r = single_r.duplicate()
					single_r.reverse()
				merged_outers.append(single_r)
		else:
			var infl_pool: Array[PackedVector2Array] = []
			for bp_v in raw_claimed_rings:
				var bp_ring: PackedVector2Array = bp_v
				if bp_ring.size() < 3:
					continue
				if Geometry2D.is_polygon_clockwise(bp_ring):
					bp_ring = bp_ring.duplicate()
					bp_ring.reverse()
				var off_res := Geometry2D.offset_polygon(bp_ring, 0.025)
				if off_res.is_empty():
					infl_pool.append(bp_ring)
				else:
					for op in off_res:
						if op.size() >= 3:
							var op_ccw := op
							if Geometry2D.is_polygon_clockwise(op_ccw):
								op_ccw = op_ccw.duplicate()
								op_ccw.reverse()
							infl_pool.append(op_ccw)
			var did_merge := true
			while did_merge and infl_pool.size() > 1:
				did_merge = false
				var next_pool: Array[PackedVector2Array] = []
				while not infl_pool.is_empty():
					var cur_p: PackedVector2Array = infl_pool.pop_back()
					var keep_rest: Array[PackedVector2Array] = []
					for other_p in infl_pool:
						var mres := Geometry2D.merge_polygons(cur_p, other_p)
						var outer_cnt := 0
						var outer_one := PackedVector2Array()
						for mr in mres:
							if mr.size() >= 3 and not Geometry2D.is_polygon_clockwise(mr):
								outer_cnt += 1
								outer_one = mr
						if outer_cnt == 1:
							cur_p = outer_one
							did_merge = true
						else:
							keep_rest.append(other_p)
					infl_pool = keep_rest
					next_pool.append(cur_p)
				infl_pool = next_pool
			for mp in infl_pool:
				var deflated := Geometry2D.offset_polygon(mp, -0.025)
				if not deflated.is_empty():
					for df in deflated:
						if df.size() >= 3:
							var df_ccw := df
							if Geometry2D.is_polygon_clockwise(df_ccw):
								df_ccw = df_ccw.duplicate()
								df_ccw.reverse()
							merged_outers.append(df_ccw)
				elif mp.size() >= 3:
					merged_outers.append(mp)

		var claimed_inflated: Array = []
		var claimed_bboxes: Array[Rect2] = []
		var union_claimed_bb := Rect2()
		var has_union_bb := false
		var offset_src: Array = merged_outers if not merged_outers.is_empty() else raw_claimed_rings
		for bp_v in offset_src:
			var bp_ring: PackedVector2Array = bp_v
			if bp_ring.size() < 3:
				continue
			if Geometry2D.is_polygon_clockwise(bp_ring):
				bp_ring = bp_ring.duplicate()
				bp_ring.reverse()
			for icp in Geometry2D.offset_polygon(bp_ring, 0.50):
				if icp.size() < 3:
					continue
				var ib := Rect2(icp[0], Vector2.ZERO)
				for pt_i in icp:
					ib = ib.expand(pt_i)
				claimed_inflated.append(icp)
				claimed_bboxes.append(ib)
				union_claimed_bb = ib if not has_union_bb else union_claimed_bb.merge(ib)
				has_union_bb = true
		var union_check_bb := union_claimed_bb.grow(1.2) if has_union_bb else Rect2()

		var homeland_polys: Array = []
		var homeland_bboxes: Array[Rect2] = []
		var homeland_inflated: Array = []
		var homeland_infl_bboxes: Array[Rect2] = []
		for h_rid in adj_homeland:
			var h_rbb: Rect2 = region_base_bbox.get(str(h_rid), Rect2())
			if has_union_bb and h_rbb != Rect2() and not union_check_bb.intersects(h_rbb):
				continue
			for hp: PackedVector2Array in region_base_poly.get(str(h_rid), []):
				if hp.size() < 3:
					continue
				var hp_ccw := hp
				if Geometry2D.is_polygon_clockwise(hp_ccw):
					hp_ccw = hp_ccw.duplicate()
					hp_ccw.reverse()
				var hb := Rect2(hp_ccw[0], Vector2.ZERO)
				for hpt in hp_ccw:
					hb = hb.expand(hpt)
				if has_union_bb and not union_check_bb.intersects(hb):
					continue
				homeland_polys.append(hp_ccw)
				homeland_bboxes.append(hb)
				for hip in Geometry2D.offset_polygon(hp_ccw, 0.36):
					if hip.size() >= 3:
						var hib := Rect2(hip[0], Vector2.ZERO)
						for hipt in hip:
							hib = hib.expand(hipt)
						homeland_inflated.append(hip)
						homeland_infl_bboxes.append(hib)

		var erase_pts := PackedVector2Array()
		var erase_polylines: Array = []
		var owner_frontier := PackedVector2Array()
		var cid_frontier_polylines: Array = []
		var owner_dissolved: Dictionary = {}
		var clipped_homeland := PackedVector2Array()
		var cid_touched_homeland: Dictionary = {}

		if not adj_homeland.is_empty() and not claimed_inflated.is_empty():
			var h_touch_eidx: Dictionary = {}
			for h_rid in adj_homeland:
				var hr_s := str(h_rid)
				var hr_bb: Rect2 = region_base_bbox.get(hr_s, Rect2())
				if has_union_bb and hr_bb != Rect2() and not union_check_bb.intersects(hr_bb):
					continue
				for ei_v in _region_shared_edges.get(hr_s, []):
					var ei: int = int(ei_v)
					if h_touch_eidx.has(ei):
						continue
					var rec: Dictionary = _shared_edge_records[ei]
					var ra := str(rec.ra)
					var rb := str(rec.rb)
					var other := rb if ra == hr_s else ra
					var oth_col := DiplomacyEngine.effective_map_color_owner(sim, str(sim.owners.get(other, "")))
					if oth_col == cid_color_own:
						continue
					var seg_a: Vector2 = rec.a
					var seg_b: Vector2 = rec.b
					var sb := Rect2(seg_a, Vector2.ZERO).expand(seg_b)
					if has_union_bb and not union_check_bb.intersects(sb):
						continue
					var hit_indices: Array[int] = []
					for ci_b in range(claimed_bboxes.size()):
						if claimed_bboxes[ci_b].grow(0.6).intersects(sb):
							hit_indices.append(ci_b)
					if hit_indices.is_empty():
						continue
					var rem_pieces: Array[PackedVector2Array] = [PackedVector2Array([seg_a, seg_b])]
					var any_cut := false
					for ci_b in hit_indices:
						var icp: PackedVector2Array = claimed_inflated[ci_b]
						var next_rem: Array[PackedVector2Array] = []
						for piece in rem_pieces:
							var cut_in: Array[PackedVector2Array] = Geometry2D.intersect_polyline_with_polygon(piece, icp)
							if not cut_in.is_empty():
								any_cut = true
								for cs_p in cut_in:
									if cs_p.size() >= 2:
										erase_polylines.append(cs_p)
									for vi in range(cs_p.size() - 1):
										erase_pts.append(cs_p[vi])
										erase_pts.append(cs_p[vi + 1])
							var clipped: Array[PackedVector2Array] = Geometry2D.clip_polyline_with_polygon(piece, icp)
							for cp_rem in clipped:
								if cp_rem.size() >= 2:
									next_rem.append(cp_rem)
						rem_pieces = next_rem
					if any_cut:
						h_touch_eidx[ei] = true
						var hek := _quant_edge_key_base(seg_a, seg_b)
						if hek >= 0:
							owner_dissolved[hek] = true
							dissolved_edges[hek] = true
						touched_homeland[hr_s] = true
						cid_touched_homeland[hr_s] = true
						for rp in rem_pieces:
							if rp.size() >= 2:
								clipped_homeland_polylines_all.append(rp)
							for vi2 in range(rp.size() - 1):
								clipped_homeland.append(rp[vi2])
								clipped_homeland.append(rp[vi2 + 1])
								clipped_homeland_all.append(rp[vi2])
								clipped_homeland_all.append(rp[vi2 + 1])

		# 2. Extract continuous outer frontier polylines from watertight union rings (clipped against adjacent homeland)
		if not merged_outers.is_empty():
			for ur in merged_outers:
				if ur.size() < 3:
					continue
				var closed_pl := PackedVector2Array()
				closed_pl.append_array(ur)
				closed_pl.append(ur[0])
				var surv_pieces: Array[PackedVector2Array] = [closed_pl]
				if not homeland_inflated.is_empty():
					var ur_bb := Rect2(ur[0], Vector2.ZERO)
					for upt in ur:
						ur_bb = ur_bb.expand(upt)
					for hii in range(homeland_inflated.size()):
						if not homeland_infl_bboxes[hii].grow(0.4).intersects(ur_bb):
							continue
						var hip: PackedVector2Array = homeland_inflated[hii]
						var next_surv: Array[PackedVector2Array] = []
						for sp in surv_pieces:
							for seam_p in Geometry2D.intersect_polyline_with_polygon(sp, hip):
								if seam_p.size() >= 2:
									erase_polylines.append(seam_p)
									for svi in range(seam_p.size() - 1):
										erase_pts.append(seam_p[svi])
										erase_pts.append(seam_p[svi + 1])
							for clip_p in Geometry2D.clip_polyline_with_polygon(sp, hip):
								if clip_p.size() >= 2:
									next_surv.append(clip_p)
						surv_pieces = next_surv
				for sp_final in surv_pieces:
					# Split only at antimeridian jumps or degenerate segments, keep contiguous chains unbroken
					var sub := PackedVector2Array()
					for pi in range(sp_final.size()):
						var pt_f := sp_final[pi]
						if not sub.is_empty():
							var prev_f := sub[sub.size() - 1]
							if absf(pt_f.x - prev_f.x) > 300.0:
								if sub.size() >= 2:
									cid_frontier_polylines.append(sub)
									frontier_polylines_all.append(sub)
									for sfi in range(sub.size() - 1):
										intl_segs.append(sub[sfi])
										intl_segs.append(sub[sfi + 1])
										owner_frontier.append(sub[sfi])
										owner_frontier.append(sub[sfi + 1])
								sub = PackedVector2Array()
							elif pt_f.distance_squared_to(prev_f) < 0.0002:
								continue
						sub.append(pt_f)
					if sub.size() >= 2:
						cid_frontier_polylines.append(sub)
						frontier_polylines_all.append(sub)
						for sfi in range(sub.size() - 1):
							intl_segs.append(sub[sfi])
							intl_segs.append(sub[sfi + 1])
							owner_frontier.append(sub[sfi])
							owner_frontier.append(sub[sfi + 1])

		var raw_hex_c := str(sim.countries.get(cid, {}).get("color", "4c89b8"))
		if not erase_pts.is_empty() or not erase_polylines.is_empty():
			var e_col := _atlas_fill_color(raw_hex_c)
			e_col.a = 1.0
			var merged_e_pls: Array = _chain_segments_to_polylines(erase_pts) if not erase_pts.is_empty() else erase_polylines
			erase_batches.append({"col": e_col, "pts": erase_pts, "polylines": merged_e_pls})
		if not cid_frontier_polylines.is_empty():
			var r_col := _atlas_rim_color(raw_hex_c)
			rim_batches.append({"col": Color(r_col.r, r_col.g, r_col.b, 0.34), "polylines": cid_frontier_polylines})
		by_owner[cid] = {
			"dissolved": owner_dissolved,
			"clipped_homeland": clipped_homeland,
			"frontier": owner_frontier,
			"touched_homeland": cid_touched_homeland,
		}

	var out := {
		"erase_batches": erase_batches,
		"intl_segs": intl_segs,
		"by_owner": by_owner,
		"dissolved_edges": dissolved_edges,
		"touched_homeland": touched_homeland,
		"clipped_homeland_all": clipped_homeland_all,
		"frontier_polylines": frontier_polylines_all,
		"clipped_homeland_polylines": _chain_segments_to_polylines(clipped_homeland_all) if not clipped_homeland_all.is_empty() else clipped_homeland_polylines_all,
		"rim_batches": rim_batches,
	}
	_colony_border_sig = csig
	_colony_border_cache = out
	return out


func _append_ring_borders(ring: PackedVector2Array, border_seen: Dictionary, border_list: Array[Vector2]) -> void:
	var n := ring.size()
	if n < 2:
		return
	for i in range(n):
		var a := ring[i]
		var b := ring[(i + 1) % n]
		if absf(a.x - b.x) > 800.0 or a.is_equal_approx(b):
			continue
		if (a.x <= 1.0 and b.x <= 1.0) or (a.x >= 1599.0 and b.x >= 1599.0):
			continue
		var ka: int = (clampi(int(round(a.x * 16.0)) + 1024, 0, 32767) << 15) | clampi(int(round(a.y * 16.0)) + 1024, 0, 32767)
		var kb: int = (clampi(int(round(b.x * 16.0)) + 1024, 0, 32767) << 15) | clampi(int(round(b.y * 16.0)) + 1024, 0, 32767)
		if ka == kb:
			continue
		var ekey: int = (mini(ka, kb) << 30) | maxi(ka, kb)
		if not border_seen.has(ekey):
			border_seen[ekey] = true
			border_list.append(a)
			border_list.append(b)


func _append_triangulated(bpoly: PackedVector2Array, bholes: Array, base_tris: PackedVector2Array) -> void:
	# Kept as the single-ring integration seam; production caches call the
	# standalone triangulator directly at load/split time.
	PolygonTriangulation.append_triangulated(bpoly, bholes, base_tris)


func _poly_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(poly.size()):
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


# 投影几何面积（shoelace，多边形减洞），单位与 geo 坐标一致（度²）。
func _geo_area_of(rid: String) -> float:
	var total := 0.0
	var rpolys: Array = region_geo_poly.get(rid, [])
	var rholes: Dictionary = region_geo_holes.get(rid, {})
	for pi in range(rpolys.size()):
		var p: PackedVector2Array = rpolys[pi]
		total += absf(_poly_area(p))
		for hp: PackedVector2Array in rholes.get(pi, []):
			total -= absf(_poly_area(hp))
	return total


func _ensure_region_area(region: Dictionary) -> float:
	var a := float(region.get("area", 0.0))
	if a <= 0.0:
		a = float(region.get("area_km2", 0.0))
	if a <= 0.0:
		a = maxf(_geo_area_of(str(region.id)), 0.001)
		region["area"] = a
	return a


# 为所有地区补齐面积缓存（MapPainter 加载几何后调用；只加字段不改几何）。
func cache_region_areas() -> void:
	for region in regions:
		_ensure_region_area(region)


func _chord_at(poly: PackedVector2Array, y: float) -> float:
	var min_x := 1e9
	var max_x := -1e9
	for i in range(poly.size()):
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if (a.y <= y and b.y > y) or (b.y <= y and a.y > y):
			var t := (y - a.y) / (b.y - a.y)
			var x := a.x + t * (b.x - a.x)
			min_x = minf(min_x, x)
			max_x = maxf(max_x, x)
	if max_x < min_x:
		return 0.0
	return max_x - min_x


func ensure_zoom_caches(zoom: float) -> void:
	if not is_equal_approx(_outline_zoom, zoom):
		_outline_cache.clear()
		_outline_zoom = zoom
	if not is_equal_approx(_fill_zoom, zoom):
		_fill_cache.clear()
		_fill_zoom = zoom


func screen_polys(id: String, camera: MapCamera) -> Array:
	if not is_equal_approx(_outline_zoom, camera.zoom):
		_outline_cache.clear()
		_outline_zoom = camera.zoom
	if _outline_cache.has(id):
		return _outline_cache[id]
	var z: float = camera.zoom
	var off: Vector2 = MapCamera.CENTER * (1.0 - z)
	var result: Array = []
	for bpoly: PackedVector2Array in region_base_poly.get(id, []):
		var n := bpoly.size()
		if n < 3:
			continue
		var pts := PackedVector2Array()
		pts.resize(n)
		for i in range(n):
			pts[i] = bpoly[i] * z + off
		result.append(pts)
	_outline_cache[id] = result
	return result


func _region_fill_tris(id: String, camera: MapCamera) -> PackedVector2Array:
	if not is_equal_approx(_fill_zoom, camera.zoom):
		_fill_cache.clear()
		_fill_zoom = camera.zoom
	if _fill_cache.has(id):
		return _fill_cache[id]
	var btris: PackedVector2Array = region_base_tris.get(id, PackedVector2Array())
	var z: float = camera.zoom
	var off: Vector2 = MapCamera.CENTER * (1.0 - z)
	var fill := PackedVector2Array()
	fill.resize(btris.size())
	for i in range(btris.size()):
		fill[i] = btris[i] * z + off
	_fill_cache[id] = fill
	return fill


static func _atlas_rim_color(raw_hex: String) -> Color:
	var c := Color(raw_hex)
	var s := clampf(c.s * 1.15 + 0.08, 0.28, 0.76)
	var v := clampf(c.v * 0.72, 0.32, 0.66)
	return Color.from_hsv(c.h, s, v)


static func _atlas_fill_color(raw_hex: String) -> Color:
	var c := Color(raw_hex)
	var s := clampf(c.s * 0.54, 0.14, 0.48) if c.s > 0.05 else c.s
	var v := clampf(0.56 + c.v * 0.28, 0.60, 0.86)
	return Color.from_hsv(c.h, s, v).lerp(Color(0.878, 0.839, 0.757), 0.18)


func _apply_region_highlight_fill(base_col: Color, rid: String, selected_id: String, hover_id: String, region_owner: String = "", selected_country: String = "", hover_country: String = "") -> Color:
	var is_sel: bool = (rid == selected_id)
	var is_hov: bool = (rid == hover_id) or lens_hover_group.has(rid)
	var is_sc: bool = (selected_country != "" and region_owner == selected_country)
	var is_hc: bool = (hover_country != "" and region_owner == hover_country and not is_sc)
	if not is_sel and not is_hov and not is_sc and not is_hc:
		return base_col
	if base_col.a <= 0.01:
		if is_sel and is_hov:
			return Color(1.0, 0.92, 0.56, 0.30)
		if is_hov:
			return Color(1.0, 0.95, 0.72, 0.25)
		if is_sel:
			return Color(0.95, 0.82, 0.38, 0.22)
		if is_sc:
			return Color(0.98, 0.86, 0.44, 0.22)
		return Color(1.0, 0.95, 0.74, 0.16)
	var spot := Color(1.0, 0.96, 0.72, 1.0) if (is_hov or is_hc) else Color(0.96, 0.82, 0.36, 1.0)
	var mix_w := 0.34 if is_hov else (0.28 if is_sel else (0.22 if is_sc else 0.16))
	return Color(lerpf(base_col.r, spot.r, mix_w), lerpf(base_col.g, spot.g, mix_w), lerpf(base_col.b, spot.b, mix_w), base_col.a)


func _region_layer_color(region: Dictionary, sim, layer: String, selected_id: String, hover_id: String, selected_country: String = "", hover_country: String = "") -> Color:
	var rid: String = region.id
	var base := Color(0, 0, 0, 0)
	if layer == "population":
		# 实时人口密度（百万/平方度）；对 <0.38 deg² 微型飞地/小公国做最小参考面积平滑，
		# 避免卢森堡等微型地块因面积分母极小而在视觉上比比利时主体人口区更深。
		var pop := float(region.get("population", 0.0))
		if sim != null:
			var rp: Dictionary = sim.region_pops.get(rid, {})
			if rp.has("pop_m"):
				pop = float(rp.pop_m)
			else:
				pop = float(sim.regions_meta.get(rid, {}).get("population", pop))
		var area := _ensure_region_area(region)
		var eff_area := maxf(area, 0.38)
		var dens := pop / eff_area
		# 暖羊皮纸单色墨：不透明填充，密度越高越深；完全遮盖下层政治国旗色。
		var lg := log(maxf(dens, 1e-6)) / log(10.0)
		var t := clampf((lg + 3.0) / 3.15, 0.0, 1.0)
		var ink := 1.0 - 0.62 * pow(t, 5.0)
		base = Color(ink * 0.97, ink * 0.94, ink * 0.89, 1.0)
	elif layer == "culture" or layer == "religion":
		var key: String = "cultures" if layer == "culture" else "religions"
		var arr = sim.region_pops.get(rid, {}).get(key, [])
		if arr == null or (arr is Array and (arr as Array).is_empty()) or (arr is Dictionary and (arr as Dictionary).is_empty()):
			arr = sim.regions_meta.get(rid, {}).get(key, [])
		var tag := ""
		var best := -1.0
		if arr is Dictionary:
			for k in arr.keys():
				if float(arr[k]) > best:
					best = float(arr[k])
					tag = str(k)
		elif arr is Array:
			for e in arr:
				if e is Array and e.size() >= 2 and float(e[1]) > best:
					best = float(e[1])
					tag = str(e[0])
		if tag != "":
			base = Data.culture_color(tag) if layer == "culture" else Data.religion_color(tag)
			base.a = 0.94
		else:
			base = Color(0.76, 0.72, 0.65, 0.92)
	elif layer == "industry":
		var pillar: Dictionary = MarketEngine.region_pillar_industry(sim, rid)
		var p_col: Color = pillar.get("color", Color(0.76, 0.72, 0.64, 1.0))
		var intens: float = float(pillar.get("intensity", 0.45))
		var shade: float = clampf(0.84 + intens * 0.22, 0.82, 1.06)
		base = Color(clampf(p_col.r * shade, 0.0, 1.0), clampf(p_col.g * shade, 0.0, 1.0), clampf(p_col.b * shade, 0.0, 1.0), 1.0)
	elif layer == "trade":
		if sim != null and sim.has_method("is_region_isolated") and sim.is_region_isolated(rid):
			base = Color(0.76, 0.24, 0.20, 0.94)
		else:
			var rb: Dictionary = sim.buildings.get(rid, {})
			if rb.get("port", 0) > 0 or rb.get("trade_center", 0) > 0:
				base = Color(0.16, 0.56, 0.62, 0.94)
			else:
				base = Color(0.82, 0.79, 0.73, 0.92)
	elif layer == "state_value":
		var rmeta_v: Dictionary = sim.regions_meta.get(rid, {})
		var pop_v: float = float(sim.region_pops.get(rid, {}).get("pop_m", rmeta_v.get("population", 0.1)))
		var b_levels: int = 0
		for n in sim.buildings.get(rid, {}).values():
			b_levels += int(n)
		var arable_v: float = float(rmeta_v.get("arable_land", 20))
		var sv: float = pop_v * 10.0 + float(b_levels) * 2.2 + arable_v * 0.25
		var t_sv := clampf(sqrt(sv / 85.0), 0.08, 1.0)
		base = Color(0.24, 0.36, 0.44, 0.94).lerp(Color(0.22, 0.76, 0.44, 0.95), t_sv)
	elif layer == "state_infamy":
		var own_inf: String = str(sim.owners.get(rid, region.get("owner", "")))
		if own_inf == sim.player:
			base = Color(0.22, 0.40, 0.62, 0.94)
		else:
			var inf_cost: float = sim._wargoal_infamy("conquer", rid) * 0.45
			var t_ic := clampf(inf_cost / 16.0, 0.0, 1.0)
			base = Color(0.24, 0.66, 0.36, 0.94).lerp(Color(0.86, 0.22, 0.18, 0.95), t_ic)
	elif layer == "gdp":
		var rgdp: float = sim.region_gdp_value(rid) if sim != null else 0.0
		var lg_g: float = log(maxf(rgdp, 20000.0)) / log(10.0)
		var t_g: float = clampf((lg_g - 5.2) / 3.1, 0.0, 1.0)
		if t_g <= 0.5:
			base = Color(0.95, 0.96, 0.90, 1.0).lerp(Color(0.40, 0.68, 0.48, 1.0), t_g * 2.0)
		else:
			base = Color(0.40, 0.68, 0.48, 1.0).lerp(Color(0.05, 0.24, 0.15, 1.0), (t_g - 0.5) * 2.0)
	elif layer == "sol":
		var r_sol: float = sim.region_sol_value(rid) if (sim != null and sim.has_method("region_sol_value")) else float(sim.region_pops.get(rid, {}).get("sol", sim.sol))
		var t_s: float = clampf((r_sol - 4.0) / 14.0, 0.0, 1.0)
		if t_s < 0.5:
			base = Color(0.76, 0.24, 0.20, 0.94).lerp(Color(0.84, 0.72, 0.32, 0.94), t_s * 2.0)
		else:
			base = Color(0.84, 0.72, 0.32, 0.94).lerp(Color(0.24, 0.74, 0.48, 0.95), (t_s - 0.5) * 2.0)
	elif layer == "diplomacy":
		var own_d: String = str(sim.owners.get(rid, region.get("owner", "")))
		var war_target: String = str(sim.conflict.state.get("target", "")) if (not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war") else ""
		if own_d == sim.player:
			base = Color(0.20, 0.66, 0.40, 0.94)
		elif own_d != "" and sim.countries.has(own_d):
			var c_sub: String = str(sim.countries[own_d].get("subject_of", ""))
			if own_d == war_target:
				base = Color(0.86, 0.18, 0.16, 0.95)
			elif own_d in sim.rivals:
				base = Color(0.80, 0.28, 0.22, 0.94)
			elif c_sub == sim.player:
				base = Color(0.28, 0.72, 0.78, 0.94)
			elif (own_d in sim.alliances) or (own_d in sim.defensive_pacts):
				base = Color(0.26, 0.56, 0.82, 0.94)
			else:
				var rel_v: int = int(sim.relations.get(own_d, 0))
				if rel_v >= 25:
					base = Color(0.32, 0.66, 0.52, 0.93)
				elif rel_v <= -25:
					base = Color(0.78, 0.42, 0.30, 0.93)
				else:
					base = Color(0.72, 0.69, 0.63, 0.92)
		else:
			base = Color(0.78, 0.75, 0.69, 0.92)
	elif layer == "migration":
		var mig_d: Dictionary = sim.region_migration_info(rid) if sim != null else {}
		var m_sc: float = float(mig_d.get("score", 12.0))
		var t_m: float = clampf((m_sc - 5.0) / 35.0, 0.0, 1.0)
		if t_m < 0.45:
			base = Color(0.68, 0.26, 0.22, 1.0).lerp(Color(0.86, 0.79, 0.58, 1.0), t_m / 0.45)
		else:
			base = Color(0.86, 0.79, 0.58, 1.0).lerp(Color(0.12, 0.62, 0.44, 1.0), (t_m - 0.45) / 0.55)
	var reg_own: String = str(sim.owners.get(rid, region.get("owner", ""))) if sim != null else str(region.get("owner", ""))
	return _apply_region_highlight_fill(base, rid, selected_id, hover_id, reg_own, selected_country, hover_country)


func _geo_to_base(lon: float, lat: float) -> Vector2:
	var nx := (lon - MapCamera.EXTENT[0]) / (MapCamera.EXTENT[2] - MapCamera.EXTENT[0])
	var ny := (MapCamera.EXTENT[3] - lat) / (MapCamera.EXTENT[3] - MapCamera.EXTENT[1])
	return Vector2(nx * MapCamera.BASE_W, MapCamera.BASE_Y + ny * MapCamera.BASE_H)


func _poly_area_and_centroid(poly: PackedVector2Array) -> Array:
	var n := poly.size()
	if n < 3:
		return [0.0, Vector2.ZERO]
	var a2 := 0.0
	var cx := 0.0
	var cy := 0.0
	for i in range(n):
		var p0 := poly[i]
		var p1 := poly[(i + 1) % n]
		var cr := p0.x * p1.y - p1.x * p0.y
		a2 += cr
		cx += (p0.x + p1.x) * cr
		cy += (p0.y + p1.y) * cr
	var area := absf(a2) * 0.5
	if absf(a2) > 1e-5:
		return [area, Vector2(cx / (3.0 * a2), cy / (3.0 * a2))]
	var s := Vector2.ZERO
	for p in poly:
		s += p
	return [area, s / float(n)]


func _point_in_poly_list(pt: Vector2, polys: Array) -> bool:
	for p in polys:
		if p is PackedVector2Array and p.size() >= 3 and Geometry2D.is_point_in_polygon(pt, p):
			return true
	return false


func get_region_subprovinces(rid: String, count: int) -> Array:
	if ProvinceAtlas.has_region(rid) and not _unsplit_cache.has(rid):
		return ProvinceAtlas.get_region_passable_provinces(rid)
	var target_n := clampi(count, 4, 36)
	var key := "%s|%d" % [rid, target_n]
	if _subprovince_cache.has(key):
		return _subprovince_cache[key]

	var bpolys: Array = region_base_poly.get(rid, [])
	var valid_polys: Array[PackedVector2Array] = []
	var merged_bb := Rect2()
	var has_bb := false
	for bp_v in bpolys:
		if not (bp_v is PackedVector2Array) or bp_v.size() < 3:
			continue
		var bp: PackedVector2Array = bp_v
		var min_x := bp[0].x
		var max_x := bp[0].x
		var min_y := bp[0].y
		var max_y := bp[0].y
		for v in bp:
			min_x = minf(min_x, v.x)
			max_x = maxf(max_x, v.x)
			min_y = minf(min_y, v.y)
			max_y = maxf(max_y, v.y)
		if max_x - min_x > 600.0:
			continue
		valid_polys.append(bp)
		var r := Rect2(min_x, min_y, max_x - min_x, max_y - min_y)
		merged_bb = r if not has_bb else merged_bb.merge(r)
		has_bb = true

	var cells: Array = []
	if not valid_polys.is_empty() and has_bb and merged_bb.size.x > 0.2 and merged_bb.size.y > 0.2:
		# Sample deterministic interior candidates, then pick maximally spaced Voronoi seeds
		var h: int = int(abs(rid.hash())) ^ 0x9e3779b9
		var candidates: Array[Vector2] = []
		var largest_area := -1.0
		var largest_cen := merged_bb.get_center()
		for vp in valid_polys:
			var ac := _poly_area_and_centroid(vp)
			if float(ac[0]) > largest_area:
				largest_area = float(ac[0])
				largest_cen = ac[1]
		if _point_in_poly_list(largest_cen, valid_polys):
			candidates.append(largest_cen)

		var grid_dim: int = clampi(int(ceil(sqrt(float(target_n) * 3.5))), 6, 14)
		var cols_s := grid_dim
		var rows_s := grid_dim
		for ry in range(rows_s):
			for rx in range(cols_s):
				h = int((h * 1103515245 + 12345) & 0x7fffffff)
				var jx := 0.18 + 0.64 * (float(h % 1000) / 1000.0)
				h = int((h * 1103515245 + 12345) & 0x7fffffff)
				var jy := 0.18 + 0.64 * (float(h % 1000) / 1000.0)
				var pt := Vector2(
					merged_bb.position.x + (float(rx) + jx) / float(cols_s) * merged_bb.size.x,
					merged_bb.position.y + (float(ry) + jy) / float(rows_s) * merged_bb.size.y
				)
				if _point_in_poly_list(pt, valid_polys):
					candidates.append(pt)
		if candidates.size() < target_n * 2:
			var extra_tries: int = maxi(48, target_n * 8)
			for attempt in range(extra_tries):
				h = int((h * 1103515245 + 12345) & 0x7fffffff)
				var u := float(h % 10000) / 10000.0
				h = int((h * 1103515245 + 12345) & 0x7fffffff)
				var v := float(h % 10000) / 10000.0
				var pt2 := Vector2(merged_bb.position.x + u * merged_bb.size.x, merged_bb.position.y + v * merged_bb.size.y)
				if _point_in_poly_list(pt2, valid_polys):
					candidates.append(pt2)
					if candidates.size() >= target_n * 4:
						break
		if candidates.size() < target_n:
			# Fallback for tiny/sliver states: circle inside bbox
			var bc := merged_bb.get_center()
			for k in range(target_n):
				var ang := float(k) * TAU / float(target_n)
				candidates.append(bc + Vector2(cos(ang) * merged_bb.size.x * 0.28, sin(ang) * merged_bb.size.y * 0.28))

		var seeds: Array[Vector2] = [candidates[0]]
		while seeds.size() < target_n and seeds.size() < candidates.size():
			var best_pt := candidates[0]
			var best_d2 := -1.0
			for cand in candidates:
				var min_d2 := 1e18
				for sd in seeds:
					var d2 := cand.distance_squared_to(sd)
					if d2 < min_d2:
						min_d2 = d2
				if min_d2 > best_d2:
					best_d2 = min_d2
					best_pt = cand
			if best_d2 <= 1e-5:
				break
			seeds.append(best_pt)

		var diag := merged_bb.size.length() + 40.0
		for i in range(seeds.size()):
			var si := seeds[i]
			var cell_polys: Array[PackedVector2Array] = []
			for vp in valid_polys:
				cell_polys.append(vp)
			for j in range(seeds.size()):
				if i == j:
					continue
				var sj := seeds[j]
				var diff := sj - si
				var dlen := diff.length()
				if dlen < 0.001:
					continue
				var dir_n := diff / dlen
				var mid := (si + sj) * 0.5
				# Fast bbox cull: if every polygon's bbox corners are already strictly on the si side, skip clipping
				var needs_clip := false
				for cp_chk in cell_polys:
					var has_other_side := false
					for v_chk in cp_chk:
						if (v_chk - mid).dot(dir_n) > -1e-4:
							has_other_side = true
							break
					if has_other_side:
						needs_clip = true
						break
				if not needs_clip:
					continue
				var perp := Vector2(-dir_n.y, dir_n.x)
				var half_quad := PackedVector2Array([
					mid + perp * diag,
					mid - perp * diag,
					mid - perp * diag - dir_n * (diag * 2.5),
					mid + perp * diag - dir_n * (diag * 2.5),
				])
				var next_polys: Array[PackedVector2Array] = []
				for cp in cell_polys:
					var clipped: Array = Geometry2D.intersect_polygons(cp, half_quad)
					for res_v in clipped:
						if res_v is PackedVector2Array and res_v.size() >= 3:
							var ac_r := _poly_area_and_centroid(res_v)
							if float(ac_r[0]) > 1e-4:
								next_polys.append(res_v)
				cell_polys = next_polys
				if cell_polys.is_empty():
					break
			if cell_polys.is_empty():
				continue
			var cell_tris := PackedVector2Array()
			var cell_segs := PackedVector2Array()
			var cell_verts := PackedVector2Array()
			var cell_bb := Rect2(cell_polys[0][0], Vector2.ZERO)
			var weighted_c := Vector2.ZERO
			var total_a := 0.0
			for cp2 in cell_polys:
				var ac2 := _poly_area_and_centroid(cp2)
				var a2 := float(ac2[0])
				weighted_c += (ac2[1] as Vector2) * a2
				total_a += a2
				var tri_idx: PackedInt32Array = Geometry2D.triangulate_polygon(cp2)
				if tri_idx.size() >= 3:
					var base_tn := cell_tris.size()
					cell_tris.resize(base_tn + tri_idx.size())
					for ti in range(tri_idx.size()):
						cell_tris[base_tn + ti] = cp2[tri_idx[ti]]
				var pn := cp2.size()
				for pi in range(pn):
					var va := cp2[pi]
					var vb := cp2[(pi + 1) % pn]
					cell_segs.append(va)
					cell_segs.append(vb)
					cell_verts.append(va)
					cell_verts.append((va + vb) * 0.5)
					cell_bb = cell_bb.expand(va)
			if not cell_tris.is_empty():
				cells.append({
					"center": (weighted_c / total_a) if total_a > 1e-5 else si,
					"polys": cell_polys,
					"tris": cell_tris,
					"segs": cell_segs,
					"verts": cell_verts,
					"bbox": cell_bb,
					"neighbors": [],
				})

	if cells.is_empty():
		var fallback_tris: PackedVector2Array = region_base_tris.get(rid, PackedVector2Array())
		if not fallback_tris.is_empty():
			var f_segs := PackedVector2Array()
			var f_verts := PackedVector2Array()
			for bp_f_v in bpolys:
				if bp_f_v is PackedVector2Array and (bp_f_v as PackedVector2Array).size() >= 3:
					var bp_f: PackedVector2Array = bp_f_v
					var fn: int = bp_f.size()
					for fi in range(fn):
						f_segs.append(bp_f[fi])
						f_segs.append(bp_f[(fi + 1) % fn])
						f_verts.append(bp_f[fi])
			cells.append({
				"center": region_base_bbox.get(rid, Rect2()).get_center(),
				"polys": bpolys,
				"tris": fallback_tris,
				"segs": f_segs,
				"verts": f_verts,
				"bbox": region_base_bbox.get(rid, Rect2()),
				"neighbors": [],
			})

	# Precompute Voronoi cell-to-cell adjacency graph for contiguous expansion
	var cn: int = cells.size()
	for ci in range(cn):
		var c_i: Dictionary = cells[ci]
		var bbi: Rect2 = (c_i.get("bbox", Rect2()) as Rect2).grow(1.4)
		var vi: PackedVector2Array = c_i.get("verts", PackedVector2Array())
		for cj in range(ci + 1, cn):
			var c_j: Dictionary = cells[cj]
			var bbj: Rect2 = c_j.get("bbox", Rect2())
			if not bbi.intersects(bbj):
				continue
			var vj: PackedVector2Array = c_j.get("verts", PackedVector2Array())
			var touching := false
			for pa in vi:
				if not bbj.grow(1.4).has_point(pa):
					continue
				for pb in vj:
					if pa.distance_squared_to(pb) <= 2.25:
						touching = true
						break
				if touching:
					break
			if touching:
				(c_i["neighbors"] as Array).append(cj)
				(c_j["neighbors"] as Array).append(ci)

	_subprovince_cache[key] = cells
	return cells


static func _wrapped_dist2(a: Vector2, b: Vector2) -> float:
	var dx: float = minf(absf(a.x - b.x), MapCamera.BASE_W - absf(a.x - b.x))
	var dy: float = a.y - b.y
	return dx * dx + dy * dy


func _bucket_poly_points(polys: Array, grid_step: float = 3.0) -> Dictionary:
	var grid: Dictionary = {}
	for bp_v in polys:
		if not (bp_v is PackedVector2Array):
			continue
		var bp: PackedVector2Array = bp_v
		var n := bp.size()
		for i in range(n):
			var va := bp[i]
			var vb := bp[(i + 1) % n]
			for pt in [va, (va + vb) * 0.5]:
				var gx: int = int(floor(pt.x / grid_step))
				var gy: int = int(floor(pt.y / grid_step))
				var gk: int = ((gx + 2048) << 16) | (gy + 2048)
				if not grid.has(gk):
					grid[gk] = []
				(grid[gk] as Array).append(pt)
	return grid


func _point_near_grid(pt: Vector2, grid: Dictionary, max_d2: float, grid_step: float = 3.0) -> bool:
	var gx: int = int(floor(pt.x / grid_step))
	var gy: int = int(floor(pt.y / grid_step))
	for oy in [-1, 0, 1]:
		for ox in [-1, 0, 1]:
			var gk: int = ((gx + ox + 2048) << 16) | (gy + oy + 2048)
			if not grid.has(gk):
				continue
			for q in grid[gk]:
				if pt.distance_squared_to(q) <= max_d2:
					return true
	return false


func _colony_border_anchor_points(rid: String, owner_cid: String, origin_geo: Array, sim) -> Dictionary:
	var ob: Vector2 = region_base_bbox.get(rid, Rect2()).get_center()
	if origin_geo.size() >= 2:
		ob = _geo_to_base(float(origin_geo[0]), float(origin_geo[1]))
	if sim == null or not region_base_poly.has(rid):
		return {"pts": [ob], "is_land": false}

	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var nbs: Array = rmeta.get("neighbors", [])
	var owned_polys: Array = []
	var all_nb_polys: Array = []
	for nb_v in nbs:
		var nb: String = str(nb_v)
		var nb_polys: Array = region_base_poly.get(nb, [])
		if nb_polys.is_empty():
			continue
		all_nb_polys.append_array(nb_polys)
		if owner_cid != "":
			var nb_own: String = str(sim.owners.get(nb, ""))
			var nb_suz: String = str(sim.countries.get(nb_own, {}).get("subject_of", ""))
			if nb_own == owner_cid or nb_suz == owner_cid:
				owned_polys.append_array(nb_polys)

	var self_polys: Array = region_base_poly.get(rid, [])
	if not owned_polys.is_empty():
		var owned_grid: Dictionary = _bucket_poly_points(owned_polys, 3.0)
		var border_pts: Array[Vector2] = []
		for bp_v in self_polys:
			if not (bp_v is PackedVector2Array):
				continue
			var bp: PackedVector2Array = bp_v
			var n := bp.size()
			for i in range(n):
				var va := bp[i]
				var vb := bp[(i + 1) % n]
				for pt in [va, (va + vb) * 0.5]:
					if _point_near_grid(pt, owned_grid, 6.25, 3.0):
						border_pts.append(pt)
		if not border_pts.is_empty():
			if border_pts.size() > 48:
				var slim: Array[Vector2] = []
				var step: int = maxi(1, border_pts.size() / 48)
				for idx in range(0, border_pts.size(), step):
					slim.append(border_pts[idx])
				return {"pts": slim, "is_land": true}
			return {"pts": border_pts, "is_land": true}

	# Coastal fallback: find exterior coastline points closest to colonizer origin
	if not all_nb_polys.is_empty():
		var nb_grid: Dictionary = _bucket_poly_points(all_nb_polys, 3.0)
		var coast_scored: Array = []
		for bp_v2 in self_polys:
			if not (bp_v2 is PackedVector2Array):
				continue
			var bp2: PackedVector2Array = bp_v2
			var n2 := bp2.size()
			for i2 in range(n2):
				var pt2 := bp2[i2]
				if not _point_near_grid(pt2, nb_grid, 4.0, 3.0):
					coast_scored.append({"pt": pt2, "d2": _wrapped_dist2(pt2, ob)})
		if not coast_scored.is_empty():
			coast_scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.d2) < float(b.d2))
			var coast_pts: Array[Vector2] = []
			for cs_i in range(mini(12, coast_scored.size())):
				coast_pts.append(coast_scored[cs_i].pt)
			return {"pts": coast_pts, "is_land": false}

	return {"pts": [ob], "is_land": false}


func ordered_colony_subprovinces(rid: String, count: int, origin_geo: Array, owner_cid: String = "", sim = null) -> Array:
	var cells: Array = get_region_subprovinces(rid, count)
	if cells.size() <= 1:
		return cells
	var ox_s: String = "%.2f,%.2f" % [float(origin_geo[0]), float(origin_geo[1])] if origin_geo.size() >= 2 else ""
	var ckey := "%s|%d|%s|%s" % [rid, cells.size(), owner_cid, ox_s]
	if _ordered_subprovince_cache.has(ckey):
		return _ordered_subprovince_cache[ckey]

	var n: int = cells.size()
	var cell_anchor_d2: Array[float] = []
	cell_anchor_d2.resize(n)
	var start_idx := 0

	if bool(cells[0].get("real_province", false)):
		var origin_b: Vector2 = region_base_bbox.get(rid, Rect2()).get_center()
		if origin_geo.size() >= 2:
			origin_b = _geo_to_base(float(origin_geo[0]), float(origin_geo[1]))
		var owned_nb_set: Dictionary = {}
		if sim != null and owner_cid != "":
			var rmeta_o: Dictionary = sim.regions_meta.get(rid, {})
			for nb_ov in rmeta_o.get("neighbors", []):
				var nb_o := str(nb_ov)
				var ow_o := str(sim.owners.get(nb_o, ""))
				var suz_o := str(sim.countries.get(ow_o, {}).get("subject_of", ""))
				if ow_o == owner_cid or suz_o == owner_cid:
					owned_nb_set[nb_o] = true
		var border_indices: Array[int] = []
		var coastal_indices: Array[int] = []
		for ci in range(n):
			var c_r: Dictionary = cells[ci]
			if not owned_nb_set.is_empty():
				var ext_set: Dictionary = c_r.get("ext_nb_set", {})
				for ow_nb in owned_nb_set.keys():
					if ext_set.has(ow_nb):
						border_indices.append(ci)
						break
			if bool(c_r.get("coastal", false)):
				coastal_indices.append(ci)
		var best_start_score := 1e18
		if not border_indices.is_empty():
			var border_centers: Array[Vector2] = []
			for bi in border_indices:
				var bc: Vector2 = cells[bi].center
				border_centers.append(bc)
				var sc_b := _wrapped_dist2(bc, origin_b)
				if sc_b < best_start_score:
					best_start_score = sc_b
					start_idx = bi
			for ci2 in range(n):
				var ext_s2: Dictionary = cells[ci2].get("ext_nb_set", {})
				var is_b := false
				for ow_nb2 in owned_nb_set.keys():
					if ext_s2.has(ow_nb2):
						is_b = true
						break
				if is_b:
					cell_anchor_d2[ci2] = _wrapped_dist2(cells[ci2].center, origin_b) * 0.05
				else:
					var md2 := 1e18
					var cc2: Vector2 = cells[ci2].center
					for bc2 in border_centers:
						md2 = minf(md2, _wrapped_dist2(cc2, bc2))
					cell_anchor_d2[ci2] = md2 + 1.0
		elif not coastal_indices.is_empty():
			for coi in coastal_indices:
				var d2_c := _wrapped_dist2(cells[coi].center, origin_b)
				if d2_c < best_start_score:
					best_start_score = d2_c
					start_idx = coi
			var beach: Vector2 = cells[start_idx].center
			for ci3 in range(n):
				var d2_b := _wrapped_dist2(cells[ci3].center, beach)
				cell_anchor_d2[ci3] = d2_b * (0.65 if bool(cells[ci3].get("coastal", false)) else 1.0)
		else:
			for ci4 in range(n):
				var d2_o := _wrapped_dist2(cells[ci4].center, origin_b)
				cell_anchor_d2[ci4] = d2_o
				if d2_o < best_start_score:
					best_start_score = d2_o
					start_idx = ci4
	else:
		var anchor_info: Dictionary = _colony_border_anchor_points(rid, owner_cid, origin_geo, sim)
		var anchor_pts: Array = anchor_info.get("pts", [])
		if anchor_pts.is_empty():
			var ob_fb: Vector2 = region_base_bbox.get(rid, Rect2()).get_center()
			if origin_geo.size() >= 2:
				ob_fb = _geo_to_base(float(origin_geo[0]), float(origin_geo[1]))
			anchor_pts = [ob_fb]

		var best_start_d2 := 1e18
		for i in range(n):
			var c: Dictionary = cells[i]
			var verts: PackedVector2Array = c.get("verts", PackedVector2Array())
			var min_d2 := _wrapped_dist2(c.center, anchor_pts[0])
			for ap in anchor_pts:
				min_d2 = minf(min_d2, _wrapped_dist2(c.center, ap))
				for v_i in range(0, verts.size(), maxi(1, verts.size() / 24)):
					min_d2 = minf(min_d2, _wrapped_dist2(verts[v_i], ap))
			cell_anchor_d2[i] = min_d2
			if min_d2 < best_start_d2:
				best_start_d2 = min_d2
				start_idx = i

	var visited: Array[bool] = []
	visited.resize(n)
	visited.fill(false)
	var ordered: Array = []
	var frontier: Dictionary = {}
	var min_to_claimed_d2: Array[float] = []
	min_to_claimed_d2.resize(n)
	min_to_claimed_d2.fill(1e18)

	var add_cell := func(idx: int):
		visited[idx] = true
		ordered.append(cells[idx])
		frontier.erase(idx)
		var cen_i: Vector2 = cells[idx].center
		for k in range(n):
			if not visited[k]:
				min_to_claimed_d2[k] = minf(min_to_claimed_d2[k], _wrapped_dist2(cells[k].center, cen_i))
		for nb_i in cells[idx].get("neighbors", []):
			var ni: int = int(nb_i)
			if not visited[ni]:
				frontier[ni] = true

	add_cell.call(start_idx)
	while ordered.size() < n:
		var next_idx := -1
		var best_score := 1e18
		if not frontier.is_empty():
			for f_v in frontier.keys():
				var fi: int = int(f_v)
				var sc: float = cell_anchor_d2[fi] * 0.72 + min_to_claimed_d2[fi] * 0.28
				if sc < best_score:
					best_score = sc
					next_idx = fi
		else:
			for ui in range(n):
				if visited[ui]:
					continue
				var sc_u: float = min_to_claimed_d2[ui] + cell_anchor_d2[ui] * 0.15
				if sc_u < best_score:
					best_score = sc_u
					next_idx = ui
		if next_idx < 0:
			break
		add_cell.call(next_idx)

	_ordered_subprovince_cache[ckey] = ordered
	return ordered


func _active_colony_entries(sim) -> Array:
	var out: Array = []
	var used_centers: Dictionary = {}
	for col_rid_v in sim.colonies:
		var rid := str(col_rid_v)
		if not region_base_bbox.has(rid):
			continue
		var pct := float(sim.colonies.get(rid, 0.0))
		var cs: Dictionary = sim.colony_states.get(rid, {})
		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		var total_p := int(cs.get("total_provinces", DiplomacyEngine.colony_province_count(rmeta, rid)))
		if total_p <= 0:
			continue
		var claimed_p := int(cs.get("claimed_provinces", -1))
		if claimed_p < 0:
			var raw_p := clampf(pct / 100.0, 0.0, 0.999) * float(total_p)
			claimed_p = clampi(int(floor(raw_p)), 1 if pct >= 0.5 else 0, maxi(1, total_p - 1))
		var tile_prog := float(cs.get("tile_progress", clampf((pct / 100.0 * float(total_p) - float(claimed_p)) * 100.0, 0.0, 99.9)))
		# Queued inland sibling parts of a whole-state colony wait until frontier advances into them.
		if claimed_p <= 0 and tile_prog <= 0.01:
			continue
		var origin: Array = cs.get("origin", [])
		if origin.size() < 2:
			origin = DiplomacyEngine._colony_origin_geo(sim, rid, str(sim.player))
		var all_cells_p := get_region_subprovinces(rid, total_p)
		var cells := ordered_colony_subprovinces(rid, total_p, origin, str(sim.player), sim)
		if cells.is_empty():
			continue
		var is_real_p := bool(cells[0].get("real_province", false))
		var limit_n := mini(claimed_p, cells.size())
		var claimed_cells: Array = []
		var seen: Dictionary = {}
		for ci in range(limit_n):
			claimed_cells.append(cells[ci])
			var pidx_c := int(cells[ci].get("prov_idx", -1)) if is_real_p else all_cells_p.find(cells[ci])
			seen[pidx_c] = true
		used_centers[rid] = seen
		var next_cell: Dictionary = cells[limit_n] if limit_n < cells.size() else {}
		out.append({
			"rid": rid,
			"cid": str(sim.player),
			"pct": pct,
			"tile_prog": tile_prog,
			"paused": bool(cs.get("paused_interest", false)),
			"cells": cells,
			"claimed_cells": claimed_cells,
			"next_cell": next_cell,
		})

	var ai_col_tasks: Array = []
	for ai_cid_v in sim.ai_ledgers:
		var ai_cid := str(ai_cid_v)
		if ai_cid == str(sim.player):
			continue
		var d: Dictionary = sim.ai_ledgers[ai_cid_v].get("diplo", {})
		var cols: Dictionary = d.get("colonies", {})
		if cols.is_empty():
			continue
		var orig_map: Dictionary = d.get("colony_origins", {})
		for crid_v in cols:
			ai_col_tasks.append({"cid": ai_cid, "rid": str(crid_v), "pct": float(cols[crid_v]), "d": d, "origins": orig_map})
	# 按进度降序+国号升序确定性排序，防止多列强竞争同一边疆州时帧间抢占闪烁
	ai_col_tasks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a.pct) - float(b.pct)) > 0.001:
			return float(a.pct) > float(b.pct)
		return str(a.cid) < str(b.cid)
	)
	for t_v in ai_col_tasks:
		var t: Dictionary = t_v
		var ai_cid := str(t.cid)
		var crid := str(t.rid)
		if not region_base_bbox.has(crid):
			continue
		if DiplomacyEngine.is_region_colonized(sim, crid) or not DiplomacyEngine.is_colonizable_owner(sim, str(sim.owners.get(crid, ""))):
			continue
		var apct := float(t.pct)
		var rmeta_a: Dictionary = sim.regions_meta.get(crid, {})
		var total_pa := DiplomacyEngine.colony_province_count(rmeta_a, crid)
		if total_pa <= 0:
			continue
		var raw_pa := clampf(apct / 100.0, 0.0, 0.999) * float(total_pa)
		var claimed_pa := clampi(int(floor(raw_pa)), 1 if apct >= 1.0 else 0, maxi(1, total_pa - 1))
		var tile_proga := clampf((raw_pa - float(claimed_pa)) * 100.0, 0.0, 99.9)
		var origins_m: Dictionary = t.origins
		var origina: Array = origins_m.get(crid, [])
		if origina.size() < 2:
			origina = DiplomacyEngine._colony_origin_geo(sim, crid, ai_cid)
			origins_m[crid] = origina
			(t.d as Dictionary)["colony_origins"] = origins_m
		var cells_a := ordered_colony_subprovinces(crid, total_pa, origina, ai_cid, sim)
		if cells_a.is_empty():
			continue
		var all_cells := get_region_subprovinces(crid, total_pa)
		var is_real_a := bool(cells_a[0].get("real_province", false))
		var taken_by_other: Dictionary = used_centers.get(crid, {})
		var claimed_cells_a: Array = []
		var next_a: Dictionary = {}
		for ca in cells_a:
			var idx_a := int(ca.get("prov_idx", -1)) if is_real_a else all_cells.find(ca)
			if taken_by_other.has(idx_a):
				continue
			if claimed_cells_a.size() < claimed_pa:
				claimed_cells_a.append(ca)
				taken_by_other[idx_a] = true
			elif next_a.is_empty():
				next_a = ca
		used_centers[crid] = taken_by_other
		if claimed_cells_a.is_empty() and next_a.is_empty():
			continue
		out.append({
			"rid": crid,
			"cid": ai_cid,
			"pct": apct,
			"tile_prog": tile_proga,
			"paused": false,
			"cells": cells_a,
			"claimed_cells": claimed_cells_a,
			"next_cell": next_a,
		})
	return out


func draw_fills(canvas: CanvasItem, camera: MapCamera, sim, layer: String, ox: float, selected_id: String, hover_id: String, vw: float = 1600.0, selected_country: String = "", hover_country: String = "") -> void:
	sync_dynamic_world(sim)
	var pts := PackedVector2Array()
	var colors := PackedColorArray()
	var z: float = camera.zoom
	var bo: Vector2 = camera.base_origin(ox)
	var min_x: float = -40.0 - bo.x
	var max_x: float = vw + 40.0 - bo.x

	# Pass 1: Dynamic sovereign recoloring for conquered/annexed/split provinces and touched colony-homeland border states
	if layer == "political":
		var dyn_alpha := 1.0
		var repainted_set: Dictionary = {}
		for drid in _changed_owner_regions:
			repainted_set[drid] = true
			if not region_base_bbox.has(drid):
				continue
			var dbb: Rect2 = region_base_bbox[drid]
			if dbb.position.x * z > max_x or (dbb.position.x + dbb.size.x) * z < min_x:
				continue
			var dtris: PackedVector2Array = region_base_tris.get(drid, PackedVector2Array())
			if dtris.is_empty():
				continue
			var d_own: String = str(sim.owners.get(drid, region_index.get(drid, {}).get("owner", "")))
			var d_color_own: String = DiplomacyEngine.effective_map_color_owner(sim, d_own)
			var raw_hex := str(sim.countries.get(d_color_own, {}).get("color", "7d8c78"))
			var d_col: Color = _atlas_fill_color(raw_hex)
			d_col.a = dyn_alpha
			var old_dn := pts.size()
			pts.append_array(dtris)
			colors.resize(old_dn + dtris.size())
			for di in range(old_dn, old_dn + dtris.size()):
				colors[di] = d_col
		var cb_df: Dictionary = get_colony_border_data(sim)
		for th_rid_v in cb_df.get("touched_homeland", {}):
			var th_rid: String = str(th_rid_v)
			if repainted_set.has(th_rid) or not region_base_bbox.has(th_rid):
				continue
			var th_bb: Rect2 = region_base_bbox[th_rid]
			if th_bb.position.x * z > max_x or (th_bb.position.x + th_bb.size.x) * z < min_x:
				continue
			var th_tris: PackedVector2Array = region_base_tris.get(th_rid, PackedVector2Array())
			if th_tris.is_empty():
				continue
			var th_own: String = str(sim.owners.get(th_rid, region_index.get(th_rid, {}).get("owner", "")))
			var th_col_own: String = DiplomacyEngine.effective_map_color_owner(sim, th_own)
			var th_col: Color = _atlas_fill_color(str(sim.countries.get(th_col_own, {}).get("color", "7d8c78")))
			th_col.a = dyn_alpha
			var old_thn := pts.size()
			pts.append_array(th_tris)
			colors.resize(old_thn + th_tris.size())
			for thi in range(old_thn, old_thn + th_tris.size()):
				colors[thi] = th_col

	var candidates: Array = _highlight_candidates(layer, selected_id, hover_id, selected_country, hover_country)

	for region in candidates:
		var color := _region_layer_color(region, sim, layer, selected_id, hover_id, selected_country, hover_country)
		if color.a <= 0.01:
			continue
		var rid: String = region.id
		var bb: Rect2 = region_base_bbox[rid]
		if bb.position.x * z > max_x or (bb.position.x + bb.size.x) * z < min_x:
			continue
		var tris: PackedVector2Array = region_base_tris.get(rid, PackedVector2Array())
		if tris.is_empty():
			continue
		var old_n := pts.size()
		pts.append_array(tris)
		colors.resize(old_n + tris.size())
		for i in range(old_n, old_n + tris.size()):
			colors[i] = color

	# Paint claimed sub-province colonial foothills solidly in colonizer nation's color
	var active_cols: Array = _active_colony_entries(sim)
	var col_fill_a := 1.0 if layer == "political" else 0.56
	for ce_v in active_cols:
		var ce: Dictionary = ce_v
		var crid := str(ce.rid)
		var cbb_p: Rect2 = region_base_bbox[crid]
		if cbb_p.position.x * z > max_x or (cbb_p.position.x + cbb_p.size.x) * z < min_x:
			continue
		var c_color_cid := DiplomacyEngine.effective_map_color_owner(sim, str(ce.cid))
		var c_hex := str(sim.countries.get(c_color_cid, {}).get("color", "4c89b8"))
		var c_col: Color = _atlas_fill_color(c_hex) if layer == "political" else Color(c_hex)
		c_col.a = col_fill_a
		for cell_v in ce.claimed_cells:
			var ctris: PackedVector2Array = cell_v.tris
			if ctris.is_empty():
				continue
			var old_cn := pts.size()
			pts.append_array(ctris)
			colors.resize(old_cn + ctris.size())
			for ci in range(old_cn, old_cn + ctris.size()):
				colors[ci] = c_col

	if pts.size() >= 3:
		var indices := PackedInt32Array()
		indices.resize(pts.size())
		for i in range(pts.size()):
			indices[i] = i
		canvas.draw_set_transform(bo, 0.0, Vector2(z, z))
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, pts, colors)
		canvas.draw_set_transform(camera.screen_pan(ox), 0.0, Vector2.ONE)

	# Next expanding frontier cell hatch inside active colonial states (no per-cell sub-province grid lines)
	if not active_cols.is_empty():
		var off_sc: Vector2 = MapCamera.CENTER * (1.0 - z)
		for ce_v2 in active_cols:
			var ce2: Dictionary = ce_v2
			var col_rid := str(ce2.rid)
			var cbb: Rect2 = region_base_bbox[col_rid]
			if cbb.position.x * z <= vw + 50.0 - bo.x and (cbb.position.x + cbb.size.x) * z >= -50.0 - bo.x:
				var c_col_b := Color(str(sim.countries.get(str(ce2.cid), {}).get("color", "4c89b8"))).lightened(0.15)
				if bool(ce2.paused):
					c_col_b = Color(0.76, 0.60, 0.28, 0.65)
				var nc: Dictionary = ce2.next_cell
				var hatch_polys_sc: Array = []
				if not nc.is_empty():
					for bp_n: PackedVector2Array in nc.polys:
						var sp_n := PackedVector2Array()
						sp_n.resize(bp_n.size())
						for vi in range(bp_n.size()):
							sp_n[vi] = bp_n[vi] * z + off_sc
						hatch_polys_sc.append(sp_n)
				else:
					hatch_polys_sc = screen_polys(col_rid, camera)
				_draw_polygon_hatch(canvas, hatch_polys_sc, float(ce2.tile_prog), camera.zoom, c_col_b)

	# Diagonal war-front hatch overlay inside contested war goal region
	if not sim.conflict.state.is_empty():
		var goal_id: String = sim.conflict.state.get("goal_region", "")
		if goal_id != "" and region_base_bbox.has(goal_id):
			var gbb: Rect2 = region_base_bbox[goal_id]
			if gbb.position.x * z <= vw + 50.0 - bo.x and (gbb.position.x + gbb.size.x) * z >= -50.0 - bo.x:
				var occupation := float(sim.conflict.state.get("occupation", 0.0))
				_draw_polygon_hatch(canvas, screen_polys(goal_id, camera), occupation, camera.zoom)


func _draw_polygon_hatch(canvas: CanvasItem, polys: Array, occupation: float, zoom: float, base_color: Color = Color(0.76, 0.24, 0.20)) -> void:
	var step := clampf(10.0 / sqrt(maxf(zoom, 1.0)) + 4.0, 6.0, 12.0)
	var stripe_col := Color(base_color.r, base_color.g, base_color.b, 0.34 + 0.22 * clampf(occupation / 100.0, 0.0, 1.0))
	for poly: PackedVector2Array in polys:
		if poly.size() < 3:
			continue
		var min_v: Vector2 = poly[0]
		var max_v: Vector2 = poly[0]
		for pt in poly:
			min_v.x = minf(min_v.x, pt.x)
			min_v.y = minf(min_v.y, pt.y)
			max_v.x = maxf(max_v.x, pt.x)
			max_v.y = maxf(max_v.y, pt.y)
		var c_min: float = min_v.x + min_v.y
		var c_max: float = max_v.x + max_v.y
		var c: float = c_min
		while c <= c_max:
			var xs: Array[float] = []
			for i in range(poly.size()):
				var a: Vector2 = poly[i]
				var b: Vector2 = poly[(i + 1) % poly.size()]
				var fa: float = a.x + a.y - c
				var fb: float = b.x + b.y - c
				if (fa <= 0.0 and fb > 0.0) or (fb <= 0.0 and fa > 0.0):
					var t: float = -fa / (fb - fa)
					xs.append(lerpf(a.x, b.x, t))
			xs.sort()
			for j in range(0, xs.size() - 1, 2):
				var x0 := xs[j]
				var x1 := xs[j + 1]
				canvas.draw_line(Vector2(x0, c - x0), Vector2(x1, c - x1), stripe_col, 2.0, true)
			c += step


func draw_state_borders(_canvas: CanvasItem, _camera: MapCamera, _ox: float) -> void:
	# State borders (州线) intentionally disabled per design polish
	return


func _highlight_candidates(layer: String, selected_id: String, hover_id: String, selected_country: String, hover_country: String) -> Array:
	if layer != "political":
		return regions
	var candidates: Array = []
	var seen: Dictionary = {}
	for rid_v in [selected_id, hover_id]:
		var rid_s: String = str(rid_v)
		if rid_s != "" and not seen.has(rid_s) and region_index.has(rid_s):
			seen[rid_s] = true
			candidates.append(region_index[rid_s])
	for g_rid_v in lens_hover_group.keys():
		var g_rid: String = str(g_rid_v)
		if g_rid != "" and not seen.has(g_rid) and region_index.has(g_rid):
			seen[g_rid] = true
			candidates.append(region_index[g_rid])
	for cid_v in [selected_country, hover_country]:
		var cid_s: String = str(cid_v)
		if cid_s == "":
			continue
		for rid_v2 in owner_regions.get(cid_s, []):
			var rid_s2: String = str(rid_v2)
			if not seen.has(rid_s2) and region_index.has(rid_s2):
				seen[rid_s2] = true
				candidates.append(region_index[rid_s2])
	return candidates


func get_country_outer_segments(cid: String) -> PackedVector2Array:
	if cid == "":
		return PackedVector2Array()
	if _country_outer_seg_cache.has(cid):
		return _country_outer_seg_cache[cid]
	var rids: Array = owner_regions.get(cid, [])
	if rids.is_empty():
		var empty_arr := PackedVector2Array()
		_country_outer_seg_cache[cid] = empty_arr
		return empty_arr
	var counts: Dictionary = {}
	var edges: Dictionary = {}
	var order: Array[int] = []
	for rid_v in rids:
		var rid: String = str(rid_v)
		for segs: PackedVector2Array in _get_ring_segs(rid):
			var n: int = segs.size()
			var i := 0
			while i + 1 < n:
				var a: Vector2 = segs[i]
				var b: Vector2 = segs[i + 1]
				i += 2
				var ka: int = (clampi(int(round(a.x * 16.0)) + 1024, 0, 32767) << 15) | clampi(int(round(a.y * 16.0)) + 1024, 0, 32767)
				var kb: int = (clampi(int(round(b.x * 16.0)) + 1024, 0, 32767) << 15) | clampi(int(round(b.y * 16.0)) + 1024, 0, 32767)
				if ka == kb:
					continue
				var ekey: int = (mini(ka, kb) << 30) | maxi(ka, kb)
				if counts.has(ekey):
					counts[ekey] = int(counts[ekey]) + 1
				else:
					counts[ekey] = 1
					edges[ekey] = [a, b]
					order.append(ekey)
	if _last_sim_ref != null:
		var sim_ref = _last_sim_ref.get_ref()
		if sim_ref != null and _colony_border_sig != "%s|%s" % [str(sim_ref.colony_texture_signature()), _dyn_owners_sig]:
			get_colony_border_data(sim_ref)
	var cinfo: Dictionary = _colony_border_cache.get("by_owner", {}).get(cid, {})
	var c_dissolved: Dictionary = cinfo.get("dissolved", {})
	var out := PackedVector2Array()
	for ekey in order:
		if int(counts[ekey]) == 1 and not c_dissolved.has(ekey):
			var pair: Array = edges[ekey]
			out.append(pair[0])
			out.append(pair[1])
	var c_clipped_h: PackedVector2Array = cinfo.get("clipped_homeland", PackedVector2Array())
	if not c_clipped_h.is_empty():
		out.append_array(c_clipped_h)
	var c_frontier: PackedVector2Array = cinfo.get("frontier", PackedVector2Array())
	if not c_frontier.is_empty():
		out.append_array(c_frontier)
	_country_outer_seg_cache[cid] = out
	return out


func draw_outlines(canvas: CanvasItem, camera: MapCamera, sim, layer: String, ox: float, hover_id: String, selected_id: String, vw: float = 1600.0, selected_country: String = "", hover_country: String = "") -> void:
	var z: float = camera.zoom
	var inv_z: float = 1.0 / maxf(z, 0.01)
	var bo: Vector2 = camera.base_origin(ox)
	var min_x: float = -100.0 - bo.x
	var max_x: float = vw + 100.0 - bo.x
	var war_target := ""
	var war_goal := ""
	if not sim.conflict.state.is_empty():
		war_target = sim.conflict.state.get("target", "")
		war_goal = sim.conflict.state.get("goal_region", "")

	var ids: Array = []
	if war_target != "":
		ids.append_array(owner_regions.get(war_target, []))
	for extra in [war_goal, hover_id, selected_id]:
		if extra != "" and not ids.has(extra):
			ids.append(extra)
	for g_rid_v in lens_hover_group.keys():
		var g_rid: String = str(g_rid_v)
		if g_rid != "" and not ids.has(g_rid):
			ids.append(g_rid)
	var colony_bdata: Dictionary = get_colony_border_data(sim) if layer == "political" else {}
	var cb_erases: Array = colony_bdata.get("erase_batches", [])
	var cb_rims: Array = colony_bdata.get("rim_batches", [])
	var cb_front_pls: Array = colony_bdata.get("frontier_polylines", [])
	var cb_clip_pls: Array = colony_bdata.get("clipped_homeland_polylines", [])
	var player_outer_segs: PackedVector2Array = get_country_outer_segments(sim.player) if (layer == "political" and selected_country == "") else PackedVector2Array()
	var hc_segs: PackedVector2Array = get_country_outer_segments(hover_country) if (hover_country != "" and hover_country != selected_country) else PackedVector2Array()
	var sc_segs: PackedVector2Array = get_country_outer_segments(selected_country) if selected_country != "" else PackedVector2Array()
	if ids.is_empty() and player_outer_segs.is_empty() and _dyn_border_segments.is_empty() and _dyn_erase_border_batches.is_empty() and cb_front_pls.is_empty() and cb_clip_pls.is_empty() and cb_erases.is_empty() and hc_segs.is_empty() and sc_segs.is_empty():
		return

	canvas.draw_set_transform(bo, 0.0, Vector2(z, z))
	if layer == "political":
		for eb_v in _dyn_erase_border_batches:
			var eb: Dictionary = eb_v
			var ew := maxf(1.42, 1.45 * inv_z)
			for epl: PackedVector2Array in eb.get("polylines", []):
				if epl.size() >= 2:
					canvas.draw_polyline(epl, eb.col, ew, true)
		for ceb_v in cb_erases:
			var ceb: Dictionary = ceb_v
			var cw := maxf(1.42, 1.45 * inv_z)
			for cpl: PackedVector2Array in ceb.get("polylines", []):
				if cpl.size() >= 2:
					canvas.draw_polyline(cpl, ceb.col, cw, true)
		# Internal state seam lines intentionally omitted (delete 州线)
	# Crisp screen-space thin hairline for dynamic & colonial borders (matching international fine borders!)
	var dyn_ink_col := Color(0.21, 0.175, 0.14, 0.92)
	var dyn_ink_w := 1.05 * inv_z
	for dpl: PackedVector2Array in _dyn_border_polylines:
		if dpl.size() >= 2:
			canvas.draw_polyline(dpl, dyn_ink_col, dyn_ink_w, true)
	for fpl: PackedVector2Array in cb_clip_pls + cb_front_pls:
		if fpl.size() >= 2:
			canvas.draw_polyline(fpl, dyn_ink_col, dyn_ink_w, true)
	if not player_outer_segs.is_empty():
		_draw_ring_wrapped(canvas, player_outer_segs, Color(0.88, 0.76, 0.44, 0.24), 0.70 * inv_z)
	for region_id in ids:
		if not region_base_bbox.has(region_id):
			continue
		var bb: Rect2 = region_base_bbox[region_id]
		if bb.position.x * z > max_x or (bb.position.x + bb.size.x) * z < min_x:
			continue
		var is_selected: bool = region_id == selected_id
		var is_hover: bool = (region_id == hover_id) or lens_hover_group.has(region_id)
		var is_goal: bool = region_id == war_goal
		var is_enemy: bool = war_target != "" and region_index[region_id].owner == war_target
		for segs: PackedVector2Array in _get_ring_segs(region_id):
			if is_selected:
				_draw_ring_wrapped(canvas, segs, Color(0.95, 0.76, 0.28, 0.22), 2.1 * inv_z)
				_draw_ring_wrapped(canvas, segs, Color(0.11, 0.08, 0.04, 0.56), 1.4 * inv_z)
				_draw_ring_wrapped(canvas, segs, Color("f6da80"), 0.90 * inv_z)
			elif is_goal:
				_draw_ring_wrapped(canvas, segs, Color(0.20, 0.06, 0.05, 0.55), 2.2 * inv_z)
				_draw_ring_wrapped(canvas, segs, Color("d96858"), 1.2 * inv_z)
			elif is_enemy:
				_draw_ring_wrapped(canvas, segs, Color(0.78, 0.28, 0.24, 0.62), 1.1 * inv_z)
			if is_hover:
				_draw_ring_wrapped(canvas, segs, Color(1.0, 0.90, 0.48, 0.22), 1.9 * inv_z)
				_draw_ring_wrapped(canvas, segs, Color(0.10, 0.08, 0.05, 0.50), 1.25 * inv_z)
				_draw_ring_wrapped(canvas, segs, Color(1.0, 0.97, 0.80, 0.96), 0.85 * inv_z)
	if not sc_segs.is_empty():
		_draw_ring_wrapped(canvas, sc_segs, Color(0.96, 0.80, 0.34, 0.24), 2.30 * inv_z)
		_draw_ring_wrapped(canvas, sc_segs, Color(0.11, 0.08, 0.04, 0.60), 1.55 * inv_z)
		_draw_ring_wrapped(canvas, sc_segs, Color("f6da80"), 1.05 * inv_z)
	if not hc_segs.is_empty():
		_draw_ring_wrapped(canvas, hc_segs, Color(1.0, 0.92, 0.56, 0.20), 1.85 * inv_z)
		_draw_ring_wrapped(canvas, hc_segs, Color(0.10, 0.08, 0.05, 0.52), 1.25 * inv_z)
		_draw_ring_wrapped(canvas, hc_segs, Color(1.0, 0.97, 0.80, 0.95), 0.85 * inv_z)
	canvas.draw_set_transform(camera.screen_pan(ox), 0.0, Vector2.ONE)


func _get_ring_segs(region_id: String) -> Array:
	if _ring_seg_cache.has(region_id):
		return _ring_seg_cache[region_id]
	var out: Array = []
	for points: PackedVector2Array in region_base_poly.get(region_id, []) + region_base_holes.get(region_id, []):
		var n := points.size()
		if n < 3:
			continue
		var segs := PackedVector2Array()
		for i in range(n):
			var a := points[i]
			var b := points[(i + 1) % n]
			if absf(a.x - b.x) > 800.0 or a.is_equal_approx(b):
				continue
			if (a.x <= 1.0 and b.x <= 1.0) or (a.x >= 1599.0 and b.x >= 1599.0):
				continue
			segs.append(a)
			segs.append(b)
		if not segs.is_empty():
			out.append(segs)
	_ring_seg_cache[region_id] = out
	return out


func _draw_ring_wrapped(canvas: CanvasItem, segs: PackedVector2Array, col: Color, width: float) -> void:
	if not segs.is_empty():
		canvas.draw_multiline(segs, col, width)


func _hatch_segments_base(polys: Array, zoom: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var step := clampf((10.0 / sqrt(maxf(zoom, 1.0)) + 4.0) / maxf(zoom, 0.01), 2.5, 14.0)
	for poly: PackedVector2Array in polys:
		if poly.size() < 3:
			continue
		var min_v: Vector2 = poly[0]
		var max_v: Vector2 = poly[0]
		for pt in poly:
			min_v.x = minf(min_v.x, pt.x)
			min_v.y = minf(min_v.y, pt.y)
			max_v.x = maxf(max_v.x, pt.x)
			max_v.y = maxf(max_v.y, pt.y)
		if max_v.x - min_v.x > 800.0:
			continue
		var c_min: float = min_v.x + min_v.y
		var c_max: float = max_v.x + max_v.y
		var c: float = c_min
		while c <= c_max:
			var xs: Array[float] = []
			for i in range(poly.size()):
				var a: Vector2 = poly[i]
				var b: Vector2 = poly[(i + 1) % poly.size()]
				var fa: float = a.x + a.y - c
				var fb: float = b.x + b.y - c
				if (fa <= 0.0 and fb > 0.0) or (fb <= 0.0 and fa > 0.0):
					var t: float = -fa / (fb - fa)
					xs.append(lerpf(a.x, b.x, t))
			xs.sort()
			for j in range(0, xs.size() - 1, 2):
				var x0 := xs[j]
				var x1 := xs[j + 1]
				out.append(Vector2(x0, c - x0))
				out.append(Vector2(x1, c - x1))
			c += step
	return out


func build_vector_overlay(zoom: float, sim, layer: String, hover_id: String, selected_id: String, selected_country: String = "", hover_country: String = "") -> Dictionary:
	sync_dynamic_world(sim)
	var pts := PackedVector2Array()
	var colors := PackedColorArray()

	var active_cols: Array = _active_colony_entries(sim)
	var colony_bdata: Dictionary = get_colony_border_data(sim) if (layer == "political" and not active_cols.is_empty()) else {}

	if layer == "political":
		var dyn_alpha := 1.0
		var repainted_vo: Dictionary = {}
		for drid in _changed_owner_regions:
			repainted_vo[drid] = true
			var dtris: PackedVector2Array = region_base_tris.get(drid, PackedVector2Array())
			if dtris.is_empty():
				continue
			var d_own: String = str(sim.owners.get(drid, region_index.get(drid, {}).get("owner", "")))
			var d_color_own: String = DiplomacyEngine.effective_map_color_owner(sim, d_own)
			var raw_hex := str(sim.countries.get(d_color_own, {}).get("color", "7d8c78"))
			var d_col: Color = _atlas_fill_color(raw_hex)
			d_col.a = dyn_alpha
			var old_dn := pts.size()
			pts.append_array(dtris)
			colors.resize(old_dn + dtris.size())
			for di in range(old_dn, old_dn + dtris.size()):
				colors[di] = d_col
		for th_rid_v in colony_bdata.get("touched_homeland", {}):
			var th_rid: String = str(th_rid_v)
			if repainted_vo.has(th_rid):
				continue
			var th_tris: PackedVector2Array = region_base_tris.get(th_rid, PackedVector2Array())
			if th_tris.is_empty():
				continue
			var th_own: String = str(sim.owners.get(th_rid, region_index.get(th_rid, {}).get("owner", "")))
			var th_col_own: String = DiplomacyEngine.effective_map_color_owner(sim, th_own)
			var th_col: Color = _atlas_fill_color(str(sim.countries.get(th_col_own, {}).get("color", "7d8c78")))
			th_col.a = dyn_alpha
			var old_thn := pts.size()
			pts.append_array(th_tris)
			colors.resize(old_thn + th_tris.size())
			for thi in range(old_thn, old_thn + th_tris.size()):
				colors[thi] = th_col

	var candidates: Array = _highlight_candidates(layer, selected_id, hover_id, selected_country, hover_country)

	for region in candidates:
		var color := _region_layer_color(region, sim, layer, selected_id, hover_id, selected_country, hover_country)
		if color.a <= 0.01:
			continue
		var rid: String = region.id
		var tris: PackedVector2Array = region_base_tris.get(rid, PackedVector2Array())
		if tris.is_empty():
			continue
		var old_n := pts.size()
		pts.append_array(tris)
		colors.resize(old_n + tris.size())
		for i in range(old_n, old_n + tris.size()):
			colors[i] = color

	# Sub-province colonial foothold solid fills (claimed cells painted cleanly in colonizer nation's color)
	var col_fill_a := 1.0 if layer == "political" else 0.56
	for ce_v in active_cols:
		var ce: Dictionary = ce_v
		var c_color_cid := DiplomacyEngine.effective_map_color_owner(sim, str(ce.cid))
		var c_hex := str(sim.countries.get(c_color_cid, {}).get("color", "4c89b8"))
		var c_col: Color = _atlas_fill_color(c_hex) if layer == "political" else Color(c_hex)
		c_col.a = col_fill_a
		for cell_v in ce.claimed_cells:
			var ctris: PackedVector2Array = cell_v.tris
			if ctris.is_empty():
				continue
			var old_cn := pts.size()
			pts.append_array(ctris)
			colors.resize(old_cn + ctris.size())
			for ci in range(old_cn, old_cn + ctris.size()):
				colors[ci] = c_col

	# 顺序三角形无需索引数组：canvas_item_add_triangle_array 接受空 indices，
	# 省掉每次重建的 O(n) 恒等填充。
	var indices := PackedInt32Array()

	var batches: Array = []
	var war_target := ""
	var war_goal := ""
	if not sim.conflict.state.is_empty():
		war_target = str(sim.conflict.state.get("target", ""))
		war_goal = str(sim.conflict.state.get("goal_region", ""))
	var hatch_zb_k := int(round(log(maxf(zoom, 0.25)) * 3.0))
	var cur_hatch_sig := "%s|%d|%s|%s|%.0f" % [sim.colony_map_signature(), hatch_zb_k, war_target, war_goal, float(sim.conflict.state.get("occupation", 0.0)) if not sim.conflict.state.is_empty() else 0.0]
	if cur_hatch_sig != _hatch_cache_sig:
		_hatch_cache_sig = cur_hatch_sig
		_hatch_cache_batches = []
		if not active_cols.is_empty():
			for ce_v2 in active_cols:
				var ce2: Dictionary = ce_v2
				var col_rid := str(ce2.rid)
				var col_base := Color(str(sim.countries.get(str(ce2.cid), {}).get("color", "4c89b8"))).lightened(0.15)
				if bool(ce2.paused):
					col_base = Color(0.76, 0.60, 0.28)
				var nc: Dictionary = ce2.next_cell
				var h_polys: Array = nc.polys if (not nc.is_empty()) else region_base_poly.get(col_rid, [])
				var c_segs := _hatch_segments_base(h_polys, zoom)
				if not c_segs.is_empty():
					var tpct := float(ce2.tile_prog)
					var alpha := (0.22 + 0.16 * clampf(tpct / 100.0, 0.0, 1.0)) if bool(ce2.paused) else (0.36 + 0.24 * clampf(tpct / 100.0, 0.0, 1.0))
					_hatch_cache_batches.append({"pts": c_segs, "col": Color(col_base.r, col_base.g, col_base.b, alpha), "w": 2.0})
		if war_goal != "" and region_base_poly.has(war_goal):
			var w_segs := _hatch_segments_base(region_base_poly.get(war_goal, []), zoom)
			if not w_segs.is_empty():
				var occ := float(sim.conflict.state.get("occupation", 0.0))
				_hatch_cache_batches.append({"pts": w_segs, "col": Color(0.76, 0.24, 0.20, 0.34 + 0.22 * clampf(occ / 100.0, 0.0, 1.0)), "w": 2.0})
	if not _hatch_cache_batches.is_empty():
		batches.append_array(_hatch_cache_batches)

	if layer == "political":
		for eb_v in _dyn_erase_border_batches:
			var eb: Dictionary = eb_v
			var epls: Array = eb.get("polylines", [])
			if not epls.is_empty():
				batches.append({"polylines": epls, "pts": eb.pts, "col": eb.col, "w": 1.42, "world_w": true, "min_px": 1.45})
		for ceb_v in colony_bdata.get("erase_batches", []):
			var ceb: Dictionary = ceb_v
			var cpls: Array = ceb.get("polylines", [])
			if not cpls.is_empty():
				batches.append({"polylines": cpls, "pts": ceb.pts, "col": ceb.col, "w": 1.42, "world_w": true, "min_px": 1.45})

	var all_dyn_pls: Array = []
	if not _dyn_border_polylines.is_empty():
		all_dyn_pls.append_array(_dyn_border_polylines)
	var cb_clip_pls: Array = colony_bdata.get("clipped_homeland_polylines", [])
	if not cb_clip_pls.is_empty():
		all_dyn_pls.append_array(cb_clip_pls)
	var cb_front_pls: Array = colony_bdata.get("frontier_polylines", [])
	if not cb_front_pls.is_empty():
		all_dyn_pls.append_array(cb_front_pls)
	if not all_dyn_pls.is_empty():
		# Crisp screen-space fine international hairline for both annexed & colonized frontiers (zero thick fuzzy halo!)
		batches.append({"polylines": all_dyn_pls, "col": Color(0.212, 0.173, 0.137, 0.92), "w": 1.05, "world_w": false})

	var player_pts: PackedVector2Array = get_country_outer_segments(sim.player) if (layer == "political" and selected_country == "") else PackedVector2Array()
	var enemy_pts := PackedVector2Array()
	var hover_bg := PackedVector2Array()
	var hover_fg := PackedVector2Array()
	var goal_bg := PackedVector2Array()
	var goal_fg := PackedVector2Array()
	var sel_bg := PackedVector2Array()
	var sel_fg := PackedVector2Array()

	var ids: Array = []
	if war_target != "":
		ids.append_array(owner_regions.get(war_target, []))
	for extra in [war_goal, hover_id, selected_id]:
		if extra != "" and not ids.has(extra):
			ids.append(extra)
	for g_rid_v in lens_hover_group.keys():
		var g_rid: String = str(g_rid_v)
		if g_rid != "" and not ids.has(g_rid):
			ids.append(g_rid)

	for region_id in ids:
		if not region_base_poly.has(region_id):
			continue
		var is_selected: bool = region_id == selected_id
		var is_hover: bool = (region_id == hover_id) or lens_hover_group.has(region_id)
		var is_goal: bool = region_id == war_goal
		var is_enemy: bool = war_target != "" and region_index.get(region_id, {}).get("owner", "") == war_target
		for segs: PackedVector2Array in _get_ring_segs(region_id):
			if is_selected:
				sel_bg.append_array(segs)
				sel_fg.append_array(segs)
			elif is_goal:
				goal_bg.append_array(segs)
				goal_fg.append_array(segs)
			elif is_enemy:
				enemy_pts.append_array(segs)
			if is_hover:
				hover_bg.append_array(segs)
				hover_fg.append_array(segs)

	if not player_pts.is_empty():
		batches.append({"pts": player_pts, "col": Color(0.88, 0.76, 0.44, 0.24), "w": 0.70})
	if not enemy_pts.is_empty():
		batches.append({"pts": enemy_pts, "col": Color(0.78, 0.28, 0.24, 0.62), "w": 1.1})
	if not goal_bg.is_empty():
		batches.append({"pts": goal_bg, "col": Color(0.20, 0.06, 0.05, 0.55), "w": 2.2})
		batches.append({"pts": goal_fg, "col": Color("d96858"), "w": 1.2})
	if not sel_bg.is_empty():
		batches.append({"pts": sel_bg, "col": Color(0.96, 0.78, 0.30, 0.30), "w": 2.6})
		batches.append({"pts": sel_bg, "col": Color(0.09, 0.06, 0.03, 0.68), "w": 1.55})
		batches.append({"pts": sel_fg, "col": Color("fae290"), "w": 1.0})
	if not hover_bg.is_empty():
		batches.append({"pts": hover_bg, "col": Color(1.0, 0.96, 0.80, 0.24), "w": 2.1})
		batches.append({"pts": hover_bg, "col": Color(0.10, 0.08, 0.05, 0.50), "w": 1.30})
		batches.append({"pts": hover_fg, "col": Color(1.0, 0.99, 0.90, 0.95), "w": 0.85})
	if selected_country != "":
		var sc_segs: PackedVector2Array = get_country_outer_segments(selected_country)
		if not sc_segs.is_empty():
			batches.append({"pts": sc_segs, "col": Color(0.96, 0.80, 0.34, 0.24), "w": 2.30})
			batches.append({"pts": sc_segs, "col": Color(0.09, 0.06, 0.03, 0.60), "w": 1.55})
			batches.append({"pts": sc_segs, "col": Color("fae290"), "w": 1.05})
	if hover_country != "" and hover_country != selected_country:
		var hc_segs: PackedVector2Array = get_country_outer_segments(hover_country)
		if not hc_segs.is_empty():
			batches.append({"pts": hc_segs, "col": Color(1.0, 0.95, 0.76, 0.20), "w": 1.85})
			batches.append({"pts": hc_segs, "col": Color(0.10, 0.08, 0.05, 0.52), "w": 1.25})
			batches.append({"pts": hc_segs, "col": Color(1.0, 0.98, 0.88, 0.94), "w": 0.85})

	return {"pts": pts, "cols": colors, "indices": indices, "batches": batches}
