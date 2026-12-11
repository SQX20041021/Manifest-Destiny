extends RefCounted
## 3D diorama international, state, war-front, and selection/hover highlight border ribbon builder.

const MapCamera = preload("res://scripts/map/map_camera.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")

const WRAP_EDGE_LO := 260.0
const WRAP_EDGE_HI := MapCamera.BASE_W - 260.0


static func _build_border_topology(dio, layers) -> void:
	var tsig := "%d|%d" % [layers.get_instance_id(), int(layers.geometry_revision)]
	if tsig == dio._border_topo_sig and not dio._border_chain_records.is_empty():
		return
	dio._border_topo_sig = tsig
	dio._border_chain_records.clear()

	var edge_map: Dictionary = {}
	for region in layers.regions:
		var rid: String = str(region.id)
		var polys: Array = layers.region_base_poly.get(rid, [])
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
					edge_map[ek] = [k0, k1, a, b, rid, ""]
				else:
					var rec: Array = edge_map[ek]
					if rec[5] == "" and str(rec[4]) != rid:
						rec[5] = rid

	var global_deg: Dictionary = {}
	var pair_edges: Dictionary = {}
	for ek in edge_map:
		var rec: Array = edge_map[ek]
		if str(rec[5]) == "":
			continue
		var k0: int = int(rec[0])
		var k1: int = int(rec[1])
		global_deg[k0] = int(global_deg.get(k0, 0)) + 1
		global_deg[k1] = int(global_deg.get(k1, 0)) + 1
		var ra: String = str(rec[4])
		var rb: String = str(rec[5])
		var pk: String = (ra + "|" + rb) if ra < rb else (rb + "|" + ra)
		if not pair_edges.has(pk):
			pair_edges[pk] = {"ra": ra, "rb": rb, "edges": []}
		(pair_edges[pk]["edges"] as Array).append([k0, k1, rec[2], rec[3]])

	for pk in pair_edges:
		var pack: Dictionary = pair_edges[pk]
		var ra: String = str(pack.ra)
		var rb: String = str(pack.rb)
		var plist: Array = pack.edges
		var ecnt := plist.size()
		var adj: Dictionary = {}
		var vpos: Dictionary = {}
		for ei in range(ecnt):
			var ed: Array = plist[ei]
			var ka: int = int(ed[0])
			var kb: int = int(ed[1])
			vpos[ka] = ed[2]
			vpos[kb] = ed[3]
			if not adj.has(ka):
				adj[ka] = []
			if not adj.has(kb):
				adj[kb] = []
			(adj[ka] as Array).append(ei)
			(adj[kb] as Array).append(ei)

		var used := PackedByteArray()
		used.resize(ecnt)
		used.fill(0)

		# 1. Open chains anchored at triple junctions or coast endpoints
		for vk_v in adj.keys():
			var vk: int = int(vk_v)
			var inc: Array = adj[vk]
			if int(global_deg.get(vk, 0)) == 2 and inc.size() == 2:
				continue
			for start_ei_v in inc:
				var start_ei: int = int(start_ei_v)
				if used[start_ei] != 0:
					continue
				var chain := PackedVector2Array()
				chain.append(vpos[vk])
				var cur_v: int = vk
				var cur_ei: int = start_ei
				while cur_ei >= 0:
					used[cur_ei] = 1
					var ed: Array = plist[cur_ei]
					var nxt_v: int = int(ed[1]) if int(ed[0]) == cur_v else int(ed[0])
					chain.append(vpos[nxt_v])
					cur_v = nxt_v
					if int(global_deg.get(cur_v, 0)) != 2:
						break
					var n_inc: Array = adj.get(cur_v, [])
					if n_inc.size() != 2:
						break
					var nxt_ei := -1
					for cand_v in n_inc:
						var cand: int = int(cand_v)
						if used[cand] == 0:
							nxt_ei = cand
							break
					cur_ei = nxt_ei
				_push_smoothed_chain(dio, ra, rb, chain, false)

		# 2. Pure closed enclave loops
		for ei in range(ecnt):
			if used[ei] != 0:
				continue
			var ed0: Array = plist[ei]
			var start_v: int = int(ed0[0])
			var chain := PackedVector2Array()
			var cur_v: int = start_v
			var cur_ei: int = ei
			while cur_ei >= 0:
				used[cur_ei] = 1
				var ed: Array = plist[cur_ei]
				var nxt_v: int = int(ed[1]) if int(ed[0]) == cur_v else int(ed[0])
				chain.append(vpos[cur_v])
				cur_v = nxt_v
				if cur_v == start_v:
					break
				var n_inc: Array = adj.get(cur_v, [])
				var nxt_ei := -1
				for cand_v in n_inc:
					var cand: int = int(cand_v)
					if used[cand] == 0:
						nxt_ei = cand
						break
				cur_ei = nxt_ei
			_push_smoothed_chain(dio, ra, rb, chain, cur_v == start_v)


static func _push_smoothed_chain(dio, ra: String, rb: String, pts: PackedVector2Array, closed: bool) -> void:
	if pts.size() < 2:
		return
	var sm := _smooth_chain(pts, closed)
	var mn_x := INF
	var mx_x := -INF
	for p in sm:
		if p.x < mn_x:
			mn_x = p.x
		if p.x > mx_x:
			mx_x = p.x
	dio._border_chain_records.append({
		"ra": ra, "rb": rb, "pts": sm, "closed": closed, "min_x": mn_x, "max_x": mx_x
	})


static func _smooth_chain(pts: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var n := pts.size()
	if n < 3:
		return pts
	var cur := pts.duplicate()
	var nxt := PackedVector2Array()
	nxt.resize(n)
	for _pass in range(2):
		if closed:
			for i in range(n):
				var p0 := cur[(i - 1 + n) % n]
				var p1 := cur[i]
				var p2 := cur[(i + 1) % n]
				if p0.distance_squared_to(p2) < 1296.0:
					nxt[i] = p0 * 0.22 + p1 * 0.56 + p2 * 0.22
				else:
					nxt[i] = p1
		else:
			nxt[0] = cur[0]
			nxt[n - 1] = cur[n - 1]
			for i in range(1, n - 1):
				var p0 := cur[i - 1]
				var p1 := cur[i]
				var p2 := cur[i + 1]
				if p0.distance_squared_to(p2) < 1296.0:
					nxt[i] = p0 * 0.22 + p1 * 0.56 + p2 * 0.22
				else:
					nxt[i] = p1
		var tmp := cur
		cur = nxt
		nxt = tmp
	return cur


static func _append_ribbon_chain(dio, st: SurfaceTool, pts: PackedVector2Array, col: Color, d_start: float, closed: bool, offset_v: Vector2 = Vector2.ZERO) -> float:
	var n := pts.size()
	if n < 2:
		return d_start
	var sub := PackedVector2Array()
	var seg_total := n if closed else (n - 1)
	for i in range(seg_total):
		var a := pts[i] + offset_v
		var b := pts[(i + 1) % n] + offset_v
		var seg_len := a.distance_to(b)
		if seg_len < 0.02 or absf(a.x - b.x) > 300.0:
			continue
		if sub.is_empty():
			sub.append(a)
		var steps: int = maxi(1, int(ceil(seg_len / 0.88)))
		for s in range(1, steps + 1):
			sub.append(a.lerp(b, float(s) / float(steps)))

	var m := sub.size()
	if closed and m > 2 and sub[0].distance_squared_to(sub[m - 1]) < 0.0025:
		sub.resize(m - 1)
		m -= 1
	if m < 2:
		return d_start

	var norms := PackedVector3Array()
	var ys := PackedFloat32Array()
	norms.resize(m)
	ys.resize(m)
	for i in range(m):
		var p := sub[i]
		ys[i] = dio._ground_y(p.x, p.y)
		var t_in: Vector2
		var t_out: Vector2
		if closed:
			var prev_p := sub[(i - 1 + m) % m]
			var next_p := sub[(i + 1) % m]
			t_in = (p - prev_p).normalized()
			t_out = (next_p - p).normalized()
		else:
			if i == 0:
				t_in = (sub[1] - p).normalized()
				t_out = t_in
			elif i == m - 1:
				t_in = (p - sub[m - 2]).normalized()
				t_out = t_in
			else:
				t_in = (p - sub[i - 1]).normalized()
				t_out = (sub[i + 1] - p).normalized()
		var tang := t_in + t_out
		if tang.length_squared() < 0.001:
			tang = t_out if t_out.length_squared() > 0.001 else Vector2.RIGHT
		else:
			tang = tang.normalized()
		var cos_half := clampf(tang.dot(t_out), 0.65, 1.0)
		var miter := minf(1.0 / cos_half, 1.45)
		var perp := Vector2(-tang.y, tang.x) * miter
		norms[i] = Vector3(perp.x, 0.0, perp.y)

	var cur_d := d_start
	var emit_segs := m if closed else (m - 1)
	for i in range(emit_segs):
		var j := (i + 1) % m
		var p0 := sub[i]
		var p1 := sub[j]
		var seg_d := p0.distance_to(p1)
		if seg_d < 0.005:
			continue
		var d0 := cur_d
		var d1 := cur_d + seg_d
		cur_d = d1
		var v0 := Vector3(p0.x, ys[i], p0.y)
		var v1 := Vector3(p1.x, ys[j], p1.y)
		var n0 := norms[i]
		var n1 := norms[j]
		# Tri 1
		st.set_normal(n0)
		st.set_color(col)
		st.set_uv(Vector2(d0, 0.0))
		st.add_vertex(v0)
		st.set_normal(n1)
		st.set_color(col)
		st.set_uv(Vector2(d1, 0.0))
		st.add_vertex(v1)
		st.set_normal(n1)
		st.set_color(col)
		st.set_uv(Vector2(d1, 1.0))
		st.add_vertex(v1)
		# Tri 2
		st.set_normal(n0)
		st.set_color(col)
		st.set_uv(Vector2(d0, 0.0))
		st.add_vertex(v0)
		st.set_normal(n1)
		st.set_color(col)
		st.set_uv(Vector2(d1, 1.0))
		st.add_vertex(v1)
		st.set_normal(n0)
		st.set_color(col)
		st.set_uv(Vector2(d0, 1.0))
		st.add_vertex(v0)
	return cur_d


static func _rebuild_ownership_borders(dio, sim, layers) -> void:
	if dio._border_intl == null or sim == null or layers == null:
		return
	var active_war_target := str(sim.conflict.state.get("target", "")) if (not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war") else ""
	var ai_war_pairs: Dictionary = {}
	if sim.ai_ledgers is Dictionary:
		for l_cid_w in sim.ai_ledgers:
			var lw = sim.ai_ledgers[l_cid_w]
			if lw is Dictionary:
				var pw: Dictionary = (lw as Dictionary).get("diplo", {}).get("play", {})
				if not pw.is_empty() and str(pw.get("phase", "")) == "war":
					var wa_c: String = str(l_cid_w)
					var wb_c: String = str(pw.get("target", ""))
					if wa_c != "" and wb_c != "":
						ai_war_pairs[wa_c + "|" + wb_c] = true
						ai_war_pairs[wb_c + "|" + wa_c] = true
						for aa_v in Array(pw.get("att_allies", [])):
							ai_war_pairs[str(aa_v) + "|" + wb_c] = true
							ai_war_pairs[wb_c + "|" + str(aa_v)] = true
						for da_v in Array(pw.get("def_allies", [])):
							ai_war_pairs[wa_c + "|" + str(da_v)] = true
							ai_war_pairs[str(da_v) + "|" + wa_c] = true
	var col_tex_sig := str(sim.colony_texture_signature())
	var b_fast := "%d|%s|%s|%d|%s|%s" % [int(layers.geometry_revision), str(dio._relief_ready), active_war_target, ai_war_pairs.size(), str(layers._dyn_owners_sig), col_tex_sig]
	if dio._border_own_sig != "" and b_fast == dio._border_own_sig:
		dio._border_own_fast_key = b_fast
		return
	dio._border_own_fast_key = b_fast
	dio._border_own_sig = b_fast
	_build_border_topology(dio, layers)

	var st_intl := SurfaceTool.new()
	st_intl.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_front := SurfaceTool.new()
	st_front.begin(Mesh.PRIMITIVE_TRIANGLES)

	var intl_col := Color(0.14, 0.12, 0.10, 0.52)
	var frontier_col := Color(0.26, 0.21, 0.16, 0.30)
	var front_col := Color(1.0, 0.56, 0.14, 0.96)
	var owners: Dictionary = sim.owners
	var countries: Dictionary = sim.countries
	var player_tag: String = str(sim.player)
	var intl_n := 0
	var front_n := 0
	var war_camps: Array[Transform3D] = []
	dio._war_front_anchors.clear()
	var colony_bdata: Dictionary = layers.get_colony_border_data(sim)
	var dissolved_col_edges: Dictionary = colony_bdata.get("dissolved_edges", {})

	for rec_v in dio._border_chain_records:
		var rec: Dictionary = rec_v
		var ra: String = rec.ra
		var rb: String = rec.rb
		var oa: String = str(owners.get(ra, ""))
		var ob: String = str(owners.get(rb, ""))
		var ca: String = DiplomacyEngine.effective_map_color_owner(sim, oa)
		var cb: String = DiplomacyEngine.effective_map_color_owner(sim, ob)
		if ca == cb:
			continue
		var da: bool = bool(countries.get(oa, {}).get("decentralized", false))
		var db: bool = bool(countries.get(ob, {}).get("decentralized", false))
		if da and db:
			continue
		var pts: PackedVector2Array = rec.pts
		var closed: bool = bool(rec.closed)
		var min_x: float = float(rec.min_x)
		var max_x: float = float(rec.max_x)
		var is_war_front := false
		if active_war_target != "" and ((oa == player_tag and ob == active_war_target) or (ob == player_tag and oa == active_war_target)):
			is_war_front = true
		elif ai_war_pairs.has(oa + "|" + ob):
			is_war_front = true
		else:
			var wars_a: Array = countries.get(oa, {}).get("wars", [])
			if ob in wars_a:
				is_war_front = true

		if is_war_front:
			_append_ribbon_chain(dio, st_front, pts, front_col, 0.0, closed)
			if min_x < WRAP_EDGE_LO:
				_append_ribbon_chain(dio, st_front, pts, front_col, 0.0, closed, Vector2(MapCamera.BASE_W, 0.0))
			if max_x > WRAP_EDGE_HI:
				_append_ribbon_chain(dio, st_front, pts, front_col, 0.0, closed, Vector2(-MapCamera.BASE_W, 0.0))
			front_n += 1
			# Spawn opposing 19th-century military tent encampments & battle formations flanking the burning frontline!
			if pts.size() >= 3 and war_camps.size() < 48:
				var mi := pts.size() / 2
				var p_mid := pts[mi]
				var tang := (pts[mini(mi + 1, pts.size() - 1)] - pts[maxi(mi - 1, 0)]).normalized()
				if tang.length_squared() > 0.01:
					var nrm := Vector2(-tang.y, tang.x)
					var az_a := atan2(nrm.x, nrm.y)
					for side_s: float in [-1.0, 1.0]:
						var cp := p_mid + nrm * (side_s * 0.72)
						if dio._is_land(cp.x, cp.y):
							dio._push_wrapped_xform(war_camps, cp.x, dio._ground_y(cp.x, cp.y), cp.y, az_a + (0.0 if side_s > 0.0 else PI), Vector3(0.88, 0.88, 0.88))
					if dio._war_front_anchors.size() < 28:
						dio._war_front_anchors.append({
							"mid": p_mid,
							"nrm": nrm,
							"tang": tang,
							"oa": oa,
							"ob": ob,
							"ra": ra,
							"rb": rb,
						})
		else:
			var bcol := frontier_col if (da or db) else intl_col
			if not dissolved_col_edges.is_empty() and (da != db) and pts.size() >= 2:
				var cur_sub := PackedVector2Array()
				var step_lim: int = pts.size() if closed else (pts.size() - 1)
				var had_cut := false
				for si in range(step_lim):
					var p0 := pts[si]
					var p1 := pts[(si + 1) % pts.size()]
					var ek_c: int = layers._quant_edge_key_base(p0, p1)
					if ek_c >= 0 and dissolved_col_edges.has(ek_c):
						had_cut = true
						if cur_sub.size() >= 2:
							_append_ribbon_chain(dio, st_intl, cur_sub, bcol, 0.0, false)
							intl_n += 1
						cur_sub = PackedVector2Array()
					else:
						if cur_sub.is_empty():
							cur_sub.append(p0)
						cur_sub.append(p1)
				if not had_cut:
					_append_ribbon_chain(dio, st_intl, pts, bcol, 0.0, closed)
					if min_x < WRAP_EDGE_LO:
						_append_ribbon_chain(dio, st_intl, pts, bcol, 0.0, closed, Vector2(MapCamera.BASE_W, 0.0))
					if max_x > WRAP_EDGE_HI:
						_append_ribbon_chain(dio, st_intl, pts, bcol, 0.0, closed, Vector2(-MapCamera.BASE_W, 0.0))
					intl_n += 1
				elif cur_sub.size() >= 2:
					_append_ribbon_chain(dio, st_intl, cur_sub, bcol, 0.0, false)
					intl_n += 1
			else:
				_append_ribbon_chain(dio, st_intl, pts, bcol, 0.0, closed)
				if min_x < WRAP_EDGE_LO:
					_append_ribbon_chain(dio, st_intl, pts, bcol, 0.0, closed, Vector2(MapCamera.BASE_W, 0.0))
				if max_x > WRAP_EDGE_HI:
					_append_ribbon_chain(dio, st_intl, pts, bcol, 0.0, closed, Vector2(-MapCamera.BASE_W, 0.0))
				intl_n += 1

	var cb_extra_3d := PackedVector2Array()
	cb_extra_3d.append_array(colony_bdata.get("clipped_homeland_all", PackedVector2Array()))
	cb_extra_3d.append_array(colony_bdata.get("intl_segs", PackedVector2Array()))
	if not cb_extra_3d.is_empty():
		var cb_chains: Array = _chain_segs_to_polylines(cb_extra_3d)
		for ch_v in cb_chains:
			var ch: Array = ch_v
			var ch_pts: PackedVector2Array = ch[0]
			var ch_closed: bool = bool(ch[1])
			if ch_pts.size() >= 2:
				_append_ribbon_chain(dio, st_intl, ch_pts, intl_col, 0.0, ch_closed)
				intl_n += 1

	dio._border_intl.mesh = st_intl.commit() if intl_n > 0 else null
	if dio._border_front != null:
		dio._border_front.mesh = st_front.commit() if front_n > 0 else null
		dio._border_front.visible = front_n > 0
	dio._upload_static_mm("prop_war_camp", war_camps)
	if dio._border_state != null:
		dio._border_state.mesh = null
		dio._border_state.visible = false
	dio._cam_active_frames = maxi(dio._cam_active_frames, 3)
	if dio._active and dio._vp != null:
		dio._vp.render_target_update_mode = SubViewport.UPDATE_ONCE


static func _chain_segs_to_polylines(segs: PackedVector2Array) -> Array:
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
		var ka: int = (clampi(int(round(a.x * 16.0)) + 1024, 0, 32767) << 15) | clampi(int(round(a.y * 16.0)) + 1024, 0, 32767)
		var kb: int = (clampi(int(round(b.x * 16.0)) + 1024, 0, 32767) << 15) | clampi(int(round(b.y * 16.0)) + 1024, 0, 32767)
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
	var used := PackedByteArray()
	used.resize(edges.size())
	var loops: Array = []
	for start_ei in range(edges.size()):
		if used[start_ei] != 0:
			continue
		var chain := PackedVector2Array()
		var e0: Array = edges[start_ei]
		var start_k: int = int(e0[2])
		var cur_k: int = int(e0[3])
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
			if int(en[2]) == cur_k:
				chain.append(en[1])
				cur_k = int(en[3])
			else:
				chain.append(en[0])
				cur_k = int(en[2])
		var is_closed: bool = (cur_k == start_k and chain.size() >= 3)
		loops.append([chain, is_closed])
	return loops


static func _append_hl_polyline(dio, st: SurfaceTool, pts: PackedVector2Array, closed: bool, col: Color) -> void:
	var n: int = pts.size()
	if n < 2:
		return
	var has_wrap := false
	var step_lim: int = n if closed else (n - 1)
	for i in range(step_lim):
		if absf(pts[i].x - pts[(i + 1) % n].x) > 300.0:
			has_wrap = true
			break
	var sm := _smooth_chain(pts, closed and not has_wrap)
	var mn_x := INF
	var mx_x := -INF
	for p in sm:
		if p.x < mn_x:
			mn_x = p.x
		if p.x > mx_x:
			mx_x = p.x
	var use_closed: bool = closed and not has_wrap
	_append_ribbon_chain(dio, st, sm, col, 0.0, use_closed)
	if mn_x < WRAP_EDGE_LO:
		_append_ribbon_chain(dio, st, sm, col, 0.0, use_closed, Vector2(MapCamera.BASE_W, 0.0))
	if mx_x > WRAP_EDGE_HI:
		_append_ribbon_chain(dio, st, sm, col, 0.0, use_closed, Vector2(-MapCamera.BASE_W, 0.0))


static func _rebuild_highlight_border(dio, layers, selected_id: String, hover_id: String, topo_rev: int = 0, selected_country: String = "", hover_country: String = "", col_sig: String = "") -> void:
	if dio._border_hl == null or layers == null:
		return
	var lhg_sig: String = str(layers.lens_hover_sig) if layers.get("lens_hover_sig") != null else ""
	var hsig := "%s|%s|%s|%s|%s|%d|%d|%s|%s" % [selected_id, hover_id, selected_country, hover_country, str(dio._relief_ready), topo_rev, int(layers._last_owner_hash), col_sig, lhg_sig]
	if hsig == dio._border_hl_sig:
		return
	dio._border_hl_sig = hsig

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var added := false
	var items := []
	var lhg: Dictionary = layers.lens_hover_group if layers.get("lens_hover_group") is Dictionary else {}
	var seen_b: Dictionary = {}
	if selected_id != "":
		var sel_hov: bool = (hover_id == selected_id) or lhg.has(selected_id)
		var sel_border := Color(1.0, 0.94, 0.68, 0.98) if sel_hov else Color(0.96, 0.78, 0.28, 0.95)
		items.append([selected_id, sel_border])
		seen_b[selected_id] = true
	if hover_id != "" and hover_id != selected_id:
		items.append([hover_id, Color(1.0, 0.95, 0.74, 0.98)])
		seen_b[hover_id] = true
	for g_rid_v in lhg.keys():
		var g_rid: String = str(g_rid_v)
		if g_rid != "" and not seen_b.has(g_rid):
			items.append([g_rid, Color(1.0, 0.95, 0.74, 0.98)])
			seen_b[g_rid] = true
	for ii in range(items.size()):
		var rid: String = str(items[ii][0])
		if rid == "":
			continue
		var col: Color = items[ii][1]
		for poly: PackedVector2Array in layers.region_base_poly.get(rid, []):
			if poly.size() < 2:
				continue
			_append_hl_polyline(dio, st, poly, true, col)
			added = true
	if selected_country != "":
		var sc_col := Color(1.0, 0.94, 0.68, 0.98) if hover_country == selected_country else Color(0.96, 0.78, 0.28, 0.95)
		for entry in _chain_segs_to_polylines(layers.get_country_outer_segments(selected_country)):
			var cpts: PackedVector2Array = entry[0]
			var c_closed: bool = bool(entry[1])
			_append_hl_polyline(dio, st, cpts, c_closed, sc_col)
			added = true
	if hover_country != "" and hover_country != selected_country:
		for entry2 in _chain_segs_to_polylines(layers.get_country_outer_segments(hover_country)):
			var hpts: PackedVector2Array = entry2[0]
			var h_closed: bool = bool(entry2[1])
			_append_hl_polyline(dio, st, hpts, h_closed, Color(1.0, 0.95, 0.74, 0.98))
			added = true
	dio._border_hl.mesh = st.commit() if added else null


