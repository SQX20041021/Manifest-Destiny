extends RefCounted
## Companion loader for real Victoria 3 land provinces and impassable terrain (assets/data/provinces.bin).

const MapCamera = preload("res://scripts/map/map_camera.gd")
const PolygonTriangulation = preload("res://scripts/map/polygon_triangulation.gd")

const BIN_PATH := "res://assets/data/provinces.bin"
const MAGIC := "MDPV"
const VERSION := 2

static var _loaded: bool = false
static var _available: bool = false
static var _file_len: int = 0
static var _total_provinces: int = 0
static var _total_passable: int = 0
static var _total_impassable: int = 0
static var _ridx_to_rid: PackedStringArray = PackedStringArray()
static var _rid_to_ridx: Dictionary = {}
static var _dir: Dictionary = {}
static var _impassable_rids: PackedStringArray = PackedStringArray()
static var _passable_prov_cache: Dictionary = {}


static func _base_to_geo(p: Vector2) -> Vector2:
	var nx := wrapf(p.x / MapCamera.BASE_W, 0.0, 1.0)
	var ny := (p.y - MapCamera.BASE_Y) / MapCamera.BASE_H
	return Vector2(
		MapCamera.EXTENT[0] + nx * (MapCamera.EXTENT[2] - MapCamera.EXTENT[0]),
		MapCamera.EXTENT[3] - ny * (MapCamera.EXTENT[3] - MapCamera.EXTENT[1])
	)


static func _dequantize(qx: int, qy: int) -> Vector2:
	return Vector2(
		(float(qx) / 65535.0) * MapCamera.BASE_W,
		(float(qy) / 65535.0) * MapCamera.BASE_H + MapCamera.BASE_Y
	)


static func _decode_ring(buf: PackedByteArray, off: int, n_verts: int) -> Array:
	var ring := PackedVector2Array()
	ring.resize(n_verts)
	var pos := off
	for i in range(n_verts):
		var qx: int = buf.decode_u16(pos)
		var qy: int = buf.decode_u16(pos + 2)
		ring[i] = _dequantize(qx, qy)
		pos += 4
	return [ring, pos]


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_available = false
	_ridx_to_rid = PackedStringArray()
	_rid_to_ridx.clear()
	_dir.clear()
	_impassable_rids = PackedStringArray()
	_passable_prov_cache.clear()

	if not FileAccess.file_exists(BIN_PATH):
		return
	var f := FileAccess.open(BIN_PATH, FileAccess.READ)
	if f == null:
		return
	_file_len = int(f.get_length())
	if _file_len < 24:
		f.close()
		return
	var hdr: PackedByteArray = f.get_buffer(24)
	if hdr.size() < 24:
		f.close()
		return
	var magic_s := hdr.slice(0, 4).get_string_from_ascii()
	if magic_s != MAGIC:
		f.close()
		return
	var ver: int = int(hdr.decode_u32(4))
	if ver != VERSION:
		f.close()
		return
	var n_regions: int = int(hdr.decode_u32(8))
	_total_provinces = int(hdr.decode_u32(12))
	var imp_blob_offset: int = int(hdr.decode_u32(16))
	var prov_blob_offset: int = int(hdr.decode_u32(20))
	if n_regions <= 0 or prov_blob_offset > _file_len or imp_blob_offset > prov_blob_offset:
		f.close()
		return

	var meta_len: int = prov_blob_offset - 24
	var meta_buf: PackedByteArray = f.get_buffer(meta_len)
	f.close()
	if meta_buf.size() < meta_len:
		return

	var dir_end: int = imp_blob_offset - 24
	var pos := 0
	var raw_entries: Array = []
	raw_entries.resize(n_regions)
	_ridx_to_rid.resize(n_regions)
	_total_passable = 0
	_total_impassable = 0

	for ridx in range(n_regions):
		if pos + 18 > dir_end:
			return
		var rid_len: int = int(meta_buf.decode_u16(pos))
		pos += 2
		if pos + rid_len + 14 > dir_end:
			return
		var rid: String = meta_buf.slice(pos, pos + rid_len).get_string_from_utf8()
		pos += rid_len
		var prov_offset: int = int(meta_buf.decode_u32(pos))
		var prov_count: int = int(meta_buf.decode_u16(pos + 4))
		var pass_count: int = int(meta_buf.decode_u16(pos + 6))
		var imp_count: int = int(meta_buf.decode_u16(pos + 8))
		var raw_port_idx: int = int(meta_buf.decode_u16(pos + 10))
		var pass_nb_count: int = int(meta_buf.decode_u16(pos + 12))
		pos += 14
		var nb_indices: PackedInt32Array = PackedInt32Array()
		nb_indices.resize(pass_nb_count)
		for ni in range(pass_nb_count):
			nb_indices[ni] = int(meta_buf.decode_u16(pos))
			pos += 2
		var imp_poly_offset: int = int(meta_buf.decode_u32(pos))
		var imp_poly_count: int = int(meta_buf.decode_u16(pos + 4))
		pos += 6

		_ridx_to_rid[ridx] = rid
		_rid_to_ridx[rid] = ridx
		_total_passable += pass_count
		_total_impassable += imp_count
		raw_entries[ridx] = {
			"rid": rid,
			"ridx": ridx,
			"prov_offset": prov_offset,
			"prov_byte_len": 0,
			"prov_count": prov_count,
			"passable_count": pass_count,
			"impassable_count": imp_count,
			"port_prov_idx": raw_port_idx if (raw_port_idx < pass_count) else -1,
			"nb_indices": nb_indices,
			"imp_poly_offset": imp_poly_offset,
			"imp_poly_count": imp_poly_count,
		}

	var imp_rids: Array[String] = []
	for ridx in range(n_regions):
		var e: Dictionary = raw_entries[ridx]
		var next_off: int = int(raw_entries[ridx + 1].prov_offset) if (ridx + 1 < n_regions) else _file_len
		e["prov_byte_len"] = maxi(0, next_off - int(e.prov_offset))

		var nb_idx_arr: PackedInt32Array = e.nb_indices
		var pass_nbs := PackedStringArray()
		var pass_nb_set: Dictionary = {}
		pass_nbs.resize(nb_idx_arr.size())
		for ni in range(nb_idx_arr.size()):
			var nbr := str(_ridx_to_rid[nb_idx_arr[ni]])
			pass_nbs[ni] = nbr
			pass_nb_set[nbr] = true

		var imp_polys: Array = []
		var imp_cnt: int = int(e.imp_poly_count)
		var imp_off: int = int(e.imp_poly_offset)
		if imp_cnt > 0 and imp_off >= imp_blob_offset:
			var ipos: int = imp_off - 24
			for _pi in range(imp_cnt):
				var n_outer: int = int(meta_buf.decode_u16(ipos))
				ipos += 2
				var dec_o: Array = _decode_ring(meta_buf, ipos, n_outer)
				var outer_ring: PackedVector2Array = dec_o[0]
				ipos = int(dec_o[1])
				var n_holes: int = int(meta_buf.decode_u16(ipos))
				ipos += 2
				var hole_rings: Array = []
				for _hi in range(n_holes):
					var nhv: int = int(meta_buf.decode_u16(ipos))
					ipos += 2
					var dec_h: Array = _decode_ring(meta_buf, ipos, nhv)
					hole_rings.append(dec_h[0])
					ipos = int(dec_h[1])
				imp_polys.append({"outer": outer_ring, "holes": hole_rings})
			if int(e.impassable_count) > 0:
				imp_rids.append(str(e.rid))

		_dir[str(e.rid)] = {
			"ridx": ridx,
			"prov_offset": int(e.prov_offset),
			"prov_byte_len": int(e.prov_byte_len),
			"prov_count": int(e.prov_count),
			"passable_count": int(e.passable_count),
			"impassable_count": int(e.impassable_count),
			"port_prov_idx": int(e.port_prov_idx),
			"pass_nbs": pass_nbs,
			"pass_nb_set": pass_nb_set,
			"imp_polys": imp_polys,
		}

	_impassable_rids = PackedStringArray(imp_rids)
	_available = true


static func has_data() -> bool:
	_ensure_loaded()
	return _available


static func stats() -> Dictionary:
	_ensure_loaded()
	return {
		"available": _available,
		"regions": _dir.size(),
		"provinces": _total_provinces,
		"passable": _total_passable,
		"impassable": _total_impassable,
		"impassable_states": _impassable_rids.size(),
	}


static func has_region(rid: String) -> bool:
	_ensure_loaded()
	return _available and _dir.has(rid)


static func get_passable_count(rid: String) -> int:
	_ensure_loaded()
	return int(_dir.get(rid, {}).get("passable_count", 0))


static func get_impassable_count(rid: String) -> int:
	_ensure_loaded()
	return int(_dir.get(rid, {}).get("impassable_count", 0))


static func get_total_count(rid: String) -> int:
	_ensure_loaded()
	return int(_dir.get(rid, {}).get("prov_count", 0))


static func is_fully_impassable(rid: String) -> bool:
	_ensure_loaded()
	if not _dir.has(rid):
		return false
	var e: Dictionary = _dir[rid]
	return int(e.get("passable_count", 0)) == 0 and int(e.get("impassable_count", 0)) > 0


static func get_passable_neighbors(rid: String) -> PackedStringArray:
	_ensure_loaded()
	return _dir.get(rid, {}).get("pass_nbs", PackedStringArray())


static func get_impassable_region_ids() -> PackedStringArray:
	_ensure_loaded()
	return _impassable_rids


static func get_impassable_polys(rid: String) -> Array:
	_ensure_loaded()
	return _dir.get(rid, {}).get("imp_polys", [])


static func get_port_prov_idx(rid: String) -> int:
	_ensure_loaded()
	return int(_dir.get(rid, {}).get("port_prov_idx", -1))


static func pick_treaty_port_province(rid: String, excluded_indices: Array = [], preferred_idx: int = -1) -> Dictionary:
	var provs: Array = get_region_passable_provinces(rid)
	if provs.is_empty():
		return {}
	var excl_set: Dictionary = {}
	for ex_v in excluded_indices:
		excl_set[int(ex_v)] = true
	var tot_px: float = 0.0
	for p_v in provs:
		tot_px += maxf(1.0, float((p_v as Dictionary).get("area_px", 1)))

	var chosen_idx: int = -1
	if preferred_idx >= 0 and preferred_idx < provs.size() and not excl_set.has(preferred_idx):
		if bool((provs[preferred_idx] as Dictionary).get("coastal", false)):
			chosen_idx = preferred_idx
	if chosen_idx < 0:
		var def_port: int = get_port_prov_idx(rid)
		if def_port >= 0 and def_port < provs.size() and not excl_set.has(def_port):
			chosen_idx = def_port
	if chosen_idx < 0:
		var anchor_idx: int = get_port_prov_idx(rid)
		var anchor_pos: Vector2 = (provs[anchor_idx] as Dictionary).center if (anchor_idx >= 0 and anchor_idx < provs.size()) else Vector2.ZERO
		var best_score: float = 1e18
		for ci in range(provs.size()):
			if excl_set.has(ci):
				continue
			var cp: Dictionary = provs[ci]
			if not bool(cp.get("coastal", false)):
				continue
			var d2: float = (cp.center as Vector2).distance_squared_to(anchor_pos) if anchor_idx >= 0 else -float(cp.get("area_px", 1))
			if d2 < best_score:
				best_score = d2
				chosen_idx = ci
	if chosen_idx < 0:
		for fi in range(provs.size()):
			if not excl_set.has(fi):
				chosen_idx = fi
				break
	if chosen_idx < 0:
		return {}
	var cell: Dictionary = provs[chosen_idx]
	var remaining: int = maxi(0, provs.size() - excl_set.size() - 1)
	var share: float = clampf(float(cell.get("area_px", 1)) / maxf(1.0, tot_px), 0.015, 0.25)
	return {
		"prov_idx": chosen_idx,
		"cell": cell,
		"center_geo": _base_to_geo(cell.center),
		"area_share": share,
		"remaining_passable": remaining,
	}


static func passable_neighbors_for_sim(sim, rid: String) -> Array:
	_ensure_loaded()
	var rmeta: Dictionary = sim.regions_meta.get(rid, {}) if (sim != null and sim.regions_meta is Dictionary) else {}
	var raw_nbs: Array = rmeta.get("neighbors", [])
	if not _available:
		return raw_nbs

	var is_split_parent: bool = (sim != null and sim.region_splits is Dictionary and sim.region_splits.has(rid))
	var parent_id: String = str(rmeta.get("parent_state", ""))

	if _dir.has(rid) and not is_split_parent:
		var pass_set: Dictionary = _dir[rid].get("pass_nb_set", {})
		var has_active_splits: bool = (sim != null and sim.region_splits is Dictionary and not sim.region_splits.is_empty())
		if not has_active_splits:
			var direct_nbs: Array = []
			for pnb in (_dir[rid].get("pass_nbs", PackedStringArray()) as PackedStringArray):
				if sim == null or sim.regions_meta.has(pnb):
					direct_nbs.append(pnb)
			return direct_nbs
		var out: Array = []
		var seen: Dictionary = {}
		for pnb2 in (_dir[rid].get("pass_nbs", PackedStringArray()) as PackedStringArray):
			if sim.regions_meta.has(pnb2) and not seen.has(pnb2):
				seen[pnb2] = true
				out.append(pnb2)
		for nb_v in raw_nbs:
			var nb: String = str(nb_v)
			if nb == rid or seen.has(nb) or is_fully_impassable(nb):
				continue
			var nb_parent: String = str(sim.regions_meta.get(nb, {}).get("parent_state", ""))
			if nb_parent != "" and pass_set.has(nb_parent):
				seen[nb] = true
				out.append(nb)
		return out

	# Fallback for split states or synthetic regions: filter out any neighbor known to be purely impassable
	# or touching this region's parent state exclusively across an impassable border.
	var parent_pass_set: Dictionary = _dir.get(parent_id, {}).get("pass_nb_set", {}) if (parent_id != "" and _dir.has(parent_id)) else {}
	var out_fb: Array = []
	for nb_v2 in raw_nbs:
		var nb2: String = str(nb_v2)
		if is_fully_impassable(nb2):
			continue
		if not parent_pass_set.is_empty():
			var nb2_parent: String = str(sim.regions_meta.get(nb2, {}).get("parent_state", nb2))
			if nb2_parent != parent_id and _dir.has(nb2_parent) and not parent_pass_set.has(nb2_parent):
				continue
		out_fb.append(nb2)
	return out_fb


static func get_region_passable_provinces(rid: String) -> Array:
	_ensure_loaded()
	if _passable_prov_cache.has(rid):
		return _passable_prov_cache[rid]
	if not _available or not _dir.has(rid):
		return []
	var entry: Dictionary = _dir[rid]
	var pass_count: int = int(entry.passable_count)
	if pass_count <= 0:
		_passable_prov_cache[rid] = []
		return []
	var byte_len: int = int(entry.prov_byte_len)
	if byte_len <= 0:
		return []

	var f := FileAccess.open(BIN_PATH, FileAccess.READ)
	if f == null:
		return []
	f.seek(int(entry.prov_offset))
	var buf: PackedByteArray = f.get_buffer(byte_len)
	f.close()
	if buf.size() < 14:
		return []

	var cells: Array = []
	cells.resize(pass_count)
	var pos := 0
	for pi in range(pass_count):
		var flags: int = int(buf.decode_u8(pos))
		var qx_c: int = int(buf.decode_u16(pos + 1))
		var qy_c: int = int(buf.decode_u16(pos + 3))
		var area_px: int = int(buf.decode_u32(pos + 5))
		var n_local: int = int(buf.decode_u16(pos + 9))
		pos += 11

		var local_nbs: Array = []
		for _li in range(n_local):
			var lnb: int = int(buf.decode_u16(pos))
			pos += 2
			if lnb < pass_count and lnb != pi:
				local_nbs.append(lnb)

		var n_ext: int = int(buf.decode_u16(pos))
		pos += 2
		var ext_rids: Array = []
		var ext_rid_set: Dictionary = {}
		for _ei in range(n_ext):
			var eridx: int = int(buf.decode_u16(pos))
			pos += 2
			if eridx >= 0 and eridx < _ridx_to_rid.size():
				var erid := str(_ridx_to_rid[eridx])
				ext_rids.append(erid)
				ext_rid_set[erid] = true

		var n_polys: int = int(buf.decode_u8(pos))
		pos += 1
		var polys: Array[PackedVector2Array] = []
		var tris := PackedVector2Array()
		var segs := PackedVector2Array()
		var verts := PackedVector2Array()
		var bb := Rect2()
		var has_bb := false

		for _poly_i in range(n_polys):
			var n_outer: int = int(buf.decode_u16(pos))
			pos += 2
			var dec_o: Array = _decode_ring(buf, pos, n_outer)
			var outer_ring: PackedVector2Array = dec_o[0]
			pos = int(dec_o[1])
			var n_holes: int = int(buf.decode_u8(pos))
			pos += 1
			var hole_rings: Array = []
			for _hi in range(n_holes):
				var nhv: int = int(buf.decode_u16(pos))
				pos += 2
				var dec_h: Array = _decode_ring(buf, pos, nhv)
				hole_rings.append(dec_h[0])
				pos = int(dec_h[1])

			if outer_ring.size() < 3:
				continue
			polys.append(outer_ring)
			PolygonTriangulation.append_triangulated(outer_ring, hole_rings, tris)

			var rn: int = outer_ring.size()
			for vi in range(rn):
				var va := outer_ring[vi]
				var vb := outer_ring[(vi + 1) % rn]
				if absf(va.x - vb.x) <= 800.0 and not va.is_equal_approx(vb):
					segs.append(va)
					segs.append(vb)
				verts.append(va)
				bb = Rect2(va, Vector2.ZERO) if not has_bb else bb.expand(va)
				has_bb = true
			for hring: PackedVector2Array in hole_rings:
				var hn: int = hring.size()
				for hvi in range(hn):
					var ha := hring[hvi]
					var hb := hring[(hvi + 1) % hn]
					if absf(ha.x - hb.x) <= 800.0 and not ha.is_equal_approx(hb):
						segs.append(ha)
						segs.append(hb)

		var cen := _dequantize(qx_c, qy_c)
		if not has_bb:
			bb = Rect2(cen - Vector2(0.05, 0.05), Vector2(0.1, 0.1))

		cells[pi] = {
			"prov_idx": pi,
			"center": cen,
			"polys": polys,
			"tris": tris,
			"segs": segs,
			"verts": verts,
			"bbox": bb,
			"neighbors": local_nbs,
			"ext_nb_rids": ext_rids,
			"ext_nb_set": ext_rid_set,
			"coastal": (flags & 2) != 0,
			"prime_land": (flags & 4) != 0,
			"area_px": area_px,
			"real_province": true,
		}

	_passable_prov_cache[rid] = cells
	return cells
