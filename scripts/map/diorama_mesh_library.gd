extends RefCounted
## Procedural 3D architectural/biome/transport mesh library & GLB unit mesh loader for Map3DDiorama.


class _MeshBuilder extends RefCounted:
	var st := SurfaceTool.new()

	func begin() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func _ao_tint(col: Color, y: float) -> Color:
		var ao: float = clampf(y * 1.9, 0.0, 0.16)
		return col.darkened(0.16 - ao)

	func push_tri(a: Vector3, b: Vector3, c: Vector3, col: Color, ao: bool = true) -> void:
		var n := (c - a).cross(b - a)
		if n.length_squared() < 1e-10:
			return
		n = n.normalized()
		st.set_uv(Vector2.ZERO)
		st.set_normal(n)
		st.set_color(_ao_tint(col, a.y) if ao else col)
		st.add_vertex(a)
		st.set_uv(Vector2.ZERO)
		st.set_normal(n)
		st.set_color(_ao_tint(col, b.y) if ao else col)
		st.add_vertex(b)
		st.set_uv(Vector2.ZERO)
		st.set_normal(n)
		st.set_color(_ao_tint(col, c.y) if ao else col)
		st.add_vertex(c)

	func push_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, ao: bool = true) -> void:
		push_tri(a, b, c, col, ao)
		push_tri(a, c, d, col, ao)

	func add_box(center: Vector3, sz: Vector3, col_top: Color, col_wall: Color, ao: bool = true) -> void:
		var hx := sz.x * 0.5
		var hy := sz.y * 0.5
		var hz := sz.z * 0.5
		var x0 := center.x - hx
		var x1 := center.x + hx
		var y0 := center.y - hy
		var y1 := center.y + hy
		var z0 := center.z - hz
		var z1 := center.z + hz
		var side_dark := col_wall.darkened(0.18)
		var side_mid := col_wall
		push_quad(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), col_top, ao)
		push_quad(Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), side_mid, ao)
		push_quad(Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), side_dark, ao)
		push_quad(Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), side_dark, ao)
		push_quad(Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), side_mid, ao)

	func add_gable_roof(center: Vector3, w: float, h: float, d: float, col: Color, along_x: bool = true) -> void:
		var hx := w * 0.5
		var hz := d * 0.5
		var y0 := center.y
		var y1 := center.y + h
		var c1 := col.lightened(0.06)
		var c2 := col.darkened(0.16)
		if along_x:
			var r0 := Vector3(center.x - hx, y1, center.z)
			var r1 := Vector3(center.x + hx, y1, center.z)
			var fl := Vector3(center.x - hx, y0, center.z + hz)
			var fr := Vector3(center.x + hx, y0, center.z + hz)
			var bl := Vector3(center.x - hx, y0, center.z - hz)
			var br := Vector3(center.x + hx, y0, center.z - hz)
			push_quad(fl, r0, r1, fr, c1)
			push_quad(br, r1, r0, bl, c2)
			push_tri(bl, r0, fl, col.darkened(0.08))
			push_tri(fr, r1, br, col.darkened(0.08))
		else:
			var r0 := Vector3(center.x, y1, center.z - hz)
			var r1 := Vector3(center.x, y1, center.z + hz)
			var fl := Vector3(center.x - hx, y0, center.z + hz)
			var fr := Vector3(center.x + hx, y0, center.z + hz)
			var bl := Vector3(center.x - hx, y0, center.z - hz)
			var br := Vector3(center.x + hx, y0, center.z - hz)
			push_quad(bl, r0, r1, fl, c1)
			push_quad(fr, r1, r0, br, c2)
			push_tri(bl, br, r0, col.darkened(0.08))
			push_tri(fl, r1, fr, col.darkened(0.08))

	func add_pyramid(base_c: Vector3, w: float, h: float, d: float, col: Color) -> void:
		var hx := w * 0.5
		var hz := d * 0.5
		var y0 := base_c.y
		var apex := Vector3(base_c.x, y0 + h, base_c.z)
		var fl := Vector3(base_c.x - hx, y0, base_c.z + hz)
		var fr := Vector3(base_c.x + hx, y0, base_c.z + hz)
		var br := Vector3(base_c.x + hx, y0, base_c.z - hz)
		var bl := Vector3(base_c.x - hx, y0, base_c.z - hz)
		push_tri(fl, apex, fr, col.lightened(0.05))
		push_tri(fr, apex, br, col.darkened(0.14))
		push_tri(br, apex, bl, col.darkened(0.20))
		push_tri(bl, apex, fl, col)

	func add_octa_prism(base_c: Vector3, r_bot: float, r_top: float, h: float, col: Color, ao: bool = true) -> void:
		var n := 8
		var y0 := base_c.y
		var y1 := y0 + h
		var top_c := Vector3(base_c.x, y1, base_c.z)
		for i in range(n):
			var a0 := float(i) * TAU / float(n)
			var a1 := float(i + 1) * TAU / float(n)
			var p0b := Vector3(base_c.x + cos(a0) * r_bot, y0, base_c.z + sin(a0) * r_bot)
			var p1b := Vector3(base_c.x + cos(a1) * r_bot, y0, base_c.z + sin(a1) * r_bot)
			var p0t := Vector3(base_c.x + cos(a0) * r_top, y1, base_c.z + sin(a0) * r_top)
			var p1t := Vector3(base_c.x + cos(a1) * r_top, y1, base_c.z + sin(a1) * r_top)
			var shade := col.darkened(0.14 * (0.5 - 0.5 * cos(a0 + 0.6)))
			push_quad(p1b, p1t, p0t, p0b, shade, ao)
			if r_top > 0.005:
				push_tri(p0t, p1t, top_c, col.lightened(0.10), ao)

	func push_tri_n(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color, ao: bool = true) -> void:
		if (c - a).cross(b - a).length_squared() < 1e-10:
			return
		st.set_uv(Vector2.ZERO)
		st.set_normal(na.normalized())
		st.set_color(_ao_tint(col, a.y) if ao else col)
		st.add_vertex(a)
		st.set_uv(Vector2.ZERO)
		st.set_normal(nb.normalized())
		st.set_color(_ao_tint(col, b.y) if ao else col)
		st.add_vertex(b)
		st.set_uv(Vector2.ZERO)
		st.set_normal(nc.normalized())
		st.set_color(_ao_tint(col, c.y) if ao else col)
		st.add_vertex(c)

	func push_quad_n(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, col: Color, ao: bool = true) -> void:
		push_tri_n(a, b, c, na, nb, nc, col, ao)
		push_tri_n(a, c, d, na, nc, nd, col, ao)

	func push_tri_uv_n(a: Vector3, b: Vector3, c: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2, na: Vector3, nb: Vector3, nc: Vector3, col: Color) -> void:
		if (c - a).cross(b - a).length_squared() < 1e-10:
			return
		st.set_uv(uva)
		st.set_normal(na.normalized())
		st.set_color(col)
		st.add_vertex(a)
		st.set_uv(uvb)
		st.set_normal(nb.normalized())
		st.set_color(col)
		st.add_vertex(b)
		st.set_uv(uvc)
		st.set_normal(nc.normalized())
		st.set_color(col)
		st.add_vertex(c)

	func push_quad_uv_n(a: Vector3, b: Vector3, c: Vector3, d: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, col: Color) -> void:
		push_tri_uv_n(a, b, c, uva, uvb, uvc, na, nb, nc, col)
		push_tri_uv_n(a, c, d, uva, uvc, uvd, na, nc, nd, col)

	func add_tapered_limb(p0: Vector3, p1: Vector3, r0: float, r1: float, col: Color, segs: int = 4) -> void:
		# Solid 3D woody tree limb/branch (COLOR.a = 1.0 -> bark shader path!)
		var d := p1 - p0
		var l := d.length()
		if l < 1e-4:
			return
		var up := d / l
		var ref := Vector3.RIGHT if absf(up.y) > 0.92 else Vector3.UP
		var u := up.cross(ref).normalized()
		var v := up.cross(u).normalized()
		var c_solid := Color(col.r, col.g, col.b, 1.0)
		for i in range(segs):
			var a0 := float(i) * TAU / float(segs)
			var a1 := float(i + 1) * TAU / float(segs)
			var dir0 := u * cos(a0) + v * sin(a0)
			var dir1 := u * cos(a1) + v * sin(a1)
			var q0b := p0 + dir0 * r0
			var q1b := p0 + dir1 * r0
			var q0t := p1 + dir0 * r1
			var q1t := p1 + dir1 * r1
			push_quad_n(q1b, q1t, q0t, q0b, dir1, dir1, dir0, dir0, c_solid.darkened(0.10 * (0.5 - 0.5 * cos(a0))), false)

	func add_foliage_card(center: Vector3, right: Vector3, up_vec: Vector3, w: float, h: float, slot_col: int, slot_row: int, crown_origin: Vector3, tint: Color, bend: float = 0.025) -> void:
		# Folded 2-quad botanical alpha-cutout leaf card (COLOR.a = 0.0 -> alpha-scissor foliage atlas path!)
		# Gently V-folded along center spine so cards read as rich 3D volume from every camera pitch & azimuth!
		var u0 := float(slot_col) * 0.5 + 0.015
		var u1 := float(slot_col + 1) * 0.5 - 0.015
		var um := (u0 + u1) * 0.5
		var v0 := float(slot_row) * 0.5 + 0.015       # top of tile (leaf crown tip)
		var v1 := float(slot_row + 1) * 0.5 - 0.015   # bottom of tile (twig base)
		var fwd := right.cross(up_vec).normalized()
		var hw := w * 0.5
		var hh := h * 0.5
		var bl := center - right * hw - up_vec * hh + fwd * bend
		var bm := center - up_vec * hh - fwd * (bend * 0.4)
		var br := center + right * hw - up_vec * hh + fwd * bend
		var tl := center - right * hw + up_vec * hh + fwd * bend
		var tm := center + up_vec * hh - fwd * (bend * 0.4)
		var tr := center + right * hw + up_vec * hh + fwd * bend
		# Bent spherical outward canopy normals ensure unified 3D sun/shadow lighting across intersecting cards!
		var n_bl := (bl - crown_origin).normalized()
		var n_bm := (bm - crown_origin).normalized()
		var n_br := (br - crown_origin).normalized()
		var n_tl := (tl - crown_origin).normalized()
		var n_tm := (tm - crown_origin).normalized()
		var n_tr := (tr - crown_origin).normalized()
		var c_card := Color(tint.r, tint.g, tint.b, 0.0)
		push_quad_uv_n(bl, tl, tm, bm, Vector2(u0, v1), Vector2(u0, v0), Vector2(um, v0), Vector2(um, v1), n_bl, n_tl, n_tm, n_bm, c_card)
		push_quad_uv_n(bm, tm, tr, br, Vector2(um, v1), Vector2(um, v0), Vector2(u1, v0), Vector2(u1, v1), n_bm, n_tm, n_tr, n_br, c_card)

	func add_lod1_cone(base_c: Vector3, r_bot: float, h: float, col: Color, yaw: float = 0.0, segs: int = 4) -> void:
		# Ultra-lean opaque mid-ground conifer spire (4 tris) with smooth bent volumetric normals
		var apex := Vector3(base_c.x, base_c.y + h, base_c.z)
		var norm_c := Vector3(base_c.x, base_c.y - h * 0.22, base_c.z)
		var c_bot := Color(col.r * 0.84, col.g * 0.84, col.b * 0.84, col.a)
		var c_top := Color(minf(col.r * 1.12, 1.0), minf(col.g * 1.12, 1.0), minf(col.b * 1.12, 1.0), col.a)
		for i in range(segs):
			var a0 := yaw + float(i) * TAU / float(segs)
			var a1 := yaw + float(i + 1) * TAU / float(segs)
			var p0 := Vector3(base_c.x + cos(a0) * r_bot, base_c.y, base_c.z + sin(a0) * r_bot)
			var p1 := Vector3(base_c.x + cos(a1) * r_bot, base_c.y, base_c.z + sin(a1) * r_bot)
			var n0 := (p0 - norm_c).normalized()
			var n1 := (p1 - norm_c).normalized()
			push_tri_n(p1, apex, p0, n1, Vector3.UP, n0, c_bot.lerp(c_top, 0.55), false)

	func add_lod1_dome(base_c: Vector3, rx: float, ry: float, rz: float, col: Color, yaw: float = 0.0, segs: int = 4) -> void:
		# Ultra-lean opaque mid-ground broadleaf/palm crown puff (8 tris) with spherical outward bent normals
		var y_bot := base_c.y
		var y_mid := base_c.y + ry * 0.52
		var apex := Vector3(base_c.x, base_c.y + ry, base_c.z)
		var norm_c := Vector3(base_c.x, base_c.y + ry * 0.12, base_c.z)
		var c_bot := Color(col.r * 0.78, col.g * 0.78, col.b * 0.78, col.a)
		var c_top := Color(minf(col.r * 1.10, 1.0), minf(col.g * 1.10, 1.0), minf(col.b * 1.10, 1.0), col.a)
		for i in range(segs):
			var a0 := yaw + float(i) * TAU / float(segs)
			var a1 := yaw + float(i + 1) * TAU / float(segs)
			var ca0 := cos(a0); var sa0 := sin(a0)
			var ca1 := cos(a1); var sa1 := sin(a1)
			var p0b := Vector3(base_c.x + ca0 * rx * 0.68, y_bot, base_c.z + sa0 * rz * 0.68)
			var p1b := Vector3(base_c.x + ca1 * rx * 0.68, y_bot, base_c.z + sa1 * rz * 0.68)
			var p0m := Vector3(base_c.x + ca0 * rx, y_mid, base_c.z + sa0 * rz)
			var p1m := Vector3(base_c.x + ca1 * rx, y_mid, base_c.z + sa1 * rz)
			var n0b := (p0b - norm_c).normalized()
			var n1b := (p1b - norm_c).normalized()
			var n0m := (p0m - norm_c).normalized()
			var n1m := (p1m - norm_c).normalized()
			push_quad_n(p1b, p1m, p0m, p0b, n1b, n1m, n0m, n0b, c_bot, false)
			push_tri_n(p1m, apex, p0m, n1m, Vector3.UP, n0m, c_top, false)

	func add_ruffled_whorl(base_c: Vector3, r_bot: float, r_top: float, h: float, col: Color, segs: int = 6, droop: float = 0.018, cap_top: bool = false) -> void:
		# Bent volumetric canopy normals: blends radial outward dome normal with geometric facet normal
		# so conifer crowns shade as lush soft miniature spruce volumes at ~3.8x leaner polycount!
		var y0 := base_c.y
		var y1 := y0 + h
		var top_c := Vector3(base_c.x, y1, base_c.z)
		var norm_c := Vector3(base_c.x, y0 - h * 0.25, base_c.z)
		for i in range(segs):
			var a0 := float(i) * TAU / float(segs)
			var a1 := float(i + 1) * TAU / float(segs)
			var flare0 := 1.18 if (i % 2 == 0) else 0.82
			var flare1 := 1.18 if ((i + 1) % 2 == 0) else 0.82
			var dy0 := -droop if (i % 2 == 0) else 0.0
			var dy1 := -droop if ((i + 1) % 2 == 0) else 0.0
			var p0b := Vector3(base_c.x + cos(a0) * r_bot * flare0, y0 + dy0, base_c.z + sin(a0) * r_bot * flare0)
			var p1b := Vector3(base_c.x + cos(a1) * r_bot * flare1, y0 + dy1, base_c.z + sin(a1) * r_bot * flare1)
			var p0t := Vector3(base_c.x + cos(a0) * r_top, y1, base_c.z + sin(a0) * r_top)
			var p1t := Vector3(base_c.x + cos(a1) * r_top, y1, base_c.z + sin(a1) * r_top)
			var fn := (p0t - p1b).cross(p1t - p1b)
			fn = fn.normalized() if fn.length_squared() > 1e-10 else Vector3.UP
			var n0b := (p0b - norm_c).normalized().lerp(fn, 0.28)
			var n1b := (p1b - norm_c).normalized().lerp(fn, 0.28)
			var n0t := (p0t - norm_c).normalized().lerp(fn, 0.26)
			var n1t := (p1t - norm_c).normalized().lerp(fn, 0.26)
			var shade := col.darkened(0.14 * (0.5 - 0.5 * cos(a0 + 0.65)))
			if (i % 2) == 0:
				shade = shade.lightened(0.05)
			if r_top <= 0.005:
				push_tri_n(p1b, top_c, p0b, n1b, Vector3.UP, n0b, shade, false)
			else:
				push_quad_n(p1b, p1t, p0t, p0b, n1b, n1t, n0t, n0b, shade, false)
				if cap_top:
					push_tri_n(p0t, p1t, top_c, n0t, n1t, Vector3.UP, col.lightened(0.08), false)

	func add_canopy_puff(center: Vector3, rx: float, ry: float, rz: float, col: Color, segs: int = 5) -> void:
		# Spherical bent-normal foliage puff (lean 4-ring x 5-seg = 25 tris/puff with identical smooth volumetric shading!)
		var lat_rings := [
			[-0.72, 0.68, -0.16],
			[-0.06, 1.02, -0.02],
			[0.56, 0.78, 0.08],
		]
		var norm_origin := Vector3(center.x, center.y - ry * 0.28, center.z)
		var apex := Vector3(center.x, center.y + ry * 1.00, center.z)
		for ri in range(lat_rings.size() - 1):
			var yf0 := float(lat_rings[ri][0])
			var yf1 := float(lat_rings[ri + 1][0])
			var rf0 := float(lat_rings[ri][1])
			var rf1 := float(lat_rings[ri + 1][1])
			var y0 := center.y + ry * yf0
			var y1 := center.y + ry * yf1
			var c_ring := col.lightened(maxf(0.0, float(lat_rings[ri][2]))).darkened(maxf(0.0, -float(lat_rings[ri][2])))
			for i in range(segs):
				var a0 := float(i) * TAU / float(segs)
				var a1 := float(i + 1) * TAU / float(segs)
				var lum0 := 0.90 + 0.18 * sin(a0 * 3.0 + float(ri) * 1.3)
				var lum1 := 0.90 + 0.18 * sin(a1 * 3.0 + float(ri) * 1.3)
				var p0b := Vector3(center.x + cos(a0) * rx * rf0 * lum0, y0, center.z + sin(a0) * rz * rf0 * lum0)
				var p1b := Vector3(center.x + cos(a1) * rx * rf0 * lum1, y0, center.z + sin(a1) * rz * rf0 * lum1)
				var p0t := Vector3(center.x + cos(a0) * rx * rf1 * lum0, y1, center.z + sin(a0) * rz * rf1 * lum0)
				var p1t := Vector3(center.x + cos(a1) * rx * rf1 * lum1, y1, center.z + sin(a1) * rz * rf1 * lum1)
				var fn := (p0t - p1b).cross(p1t - p1b)
				fn = fn.normalized() if fn.length_squared() > 1e-10 else Vector3.UP
				var n0b := (p0b - norm_origin).normalized().lerp(fn, 0.20)
				var n1b := (p1b - norm_origin).normalized().lerp(fn, 0.20)
				var n0t := (p0t - norm_origin).normalized().lerp(fn, 0.20)
				var n1t := (p1t - norm_origin).normalized().lerp(fn, 0.20)
				var shade := c_ring.darkened(0.11 * (0.5 - 0.5 * cos(a0 + 0.6)))
				push_quad_n(p1b, p1t, p0t, p0b, n1b, n1t, n0t, n0b, shade, false)
		# Smooth dome cap closing top ring directly into sunlit apex
		var top_ri := lat_rings.size() - 1
		var top_y := center.y + ry * float(lat_rings[top_ri][0])
		var top_r := float(lat_rings[top_ri][1])
		var top_col := col.lightened(0.12)
		for i in range(segs):
			var a0 := float(i) * TAU / float(segs)
			var a1 := float(i + 1) * TAU / float(segs)
			var lum0 := 0.90 + 0.18 * sin(a0 * 3.0 + float(top_ri) * 1.3)
			var lum1 := 0.90 + 0.18 * sin(a1 * 3.0 + float(top_ri) * 1.3)
			var p0 := Vector3(center.x + cos(a0) * rx * top_r * lum0, top_y, center.z + sin(a0) * rz * top_r * lum0)
			var p1 := Vector3(center.x + cos(a1) * rx * top_r * lum1, top_y, center.z + sin(a1) * rz * top_r * lum1)
			var n0 := (p0 - norm_origin).normalized()
			var n1 := (p1 - norm_origin).normalized()
			push_tri_n(p1, apex, p0, n1, Vector3.UP, n0, top_col.darkened(0.08 * (0.5 - 0.5 * cos(a0 + 0.6))), false)

	func add_rock_crag_mass(center: Vector3, rx: float, ry: float, rz: float, col: Color, seed_v: float, segs: int = 8, strata_step: float = 0.08) -> void:
		# Low-profile stepped stratified bedrock ledge (8 segs x 5 rings):
		# Lean triangle count for 200+ FPS, broad geological strata terrace shoulders (NEVER protruding round potatoes!)
		var rings := [
			[-0.50, 1.42, 0.00],
			[-0.10, 1.18, 0.02],
			[0.32, 0.92, -0.02],
			[0.72, 0.56, 0.01],
			[1.00, 0.14, 0.00],
		]
		var nr := rings.size()
		var pts: Array = []
		var vnorms: Array = []
		var center_n := Vector3(center.x, center.y - ry * 0.20, center.z)
		for ri in range(nr):
			var yf: float = float(rings[ri][0])
			var rf: float = float(rings[ri][1])
			var drift: float = float(rings[ri][2])
			var row: Array[Vector3] = []
			var nrow: Array[Vector3] = []
			for i in range(segs):
				var a := float(i) * TAU / float(segs)
				var f1 := sin(a * 2.0 + seed_v * 3.1 + float(ri) * 0.45)
				var f2 := cos(a * 3.0 - seed_v * 5.7 + float(ri) * 0.65)
				var rad_j := 0.88 + 0.14 * f1 + 0.08 * f2
				var y_j := (f2 * 0.025 + strata_step * sin(float(ri) * 2.1 + f1)) * (0.0 if ri == 0 else 1.0)
				var px := center.x + (cos(a) * rx * rf * rad_j) + drift * rx
				var py := center.y + ry * (yf + y_j)
				var pz := center.z + (sin(a) * rz * rf * rad_j) + drift * rz
				row.append(Vector3(px, py, pz))
				nrow.append(Vector3.ZERO)
			pts.append(row)
			vnorms.append(nrow)
		for ri in range(nr - 1):
			var r0: Array[Vector3] = pts[ri]
			var r1: Array[Vector3] = pts[ri + 1]
			var n0: Array[Vector3] = vnorms[ri]
			var n1: Array[Vector3] = vnorms[ri + 1]
			for i in range(segs):
				var j := (i + 1) % segs
				var fn := (r1[i] - r0[j]).cross(r1[j] - r0[j])
				n0[j] += fn; n1[j] += fn; n1[i] += fn; n0[i] += fn
		var apex := Vector3(center.x, center.y + ry * 1.02, center.z)
		var top_r: Array[Vector3] = pts[nr - 1]
		var top_n: Array[Vector3] = vnorms[nr - 1]
		for i in range(segs):
			var j := (i + 1) % segs
			var fn := (apex - top_r[i]).cross(top_r[j] - top_r[i])
			top_n[i] += fn; top_n[j] += fn
		for ri in range(nr):
			var row: Array[Vector3] = pts[ri]
			var nrow: Array[Vector3] = vnorms[ri]
			for i in range(segs):
				nrow[i] = nrow[i].normalized() if nrow[i].length_squared() > 1e-10 else (row[i] - center_n).normalized()
		for ri in range(nr - 1):
			var r0: Array[Vector3] = pts[ri]
			var r1: Array[Vector3] = pts[ri + 1]
			var n0: Array[Vector3] = vnorms[ri]
			var n1: Array[Vector3] = vnorms[ri + 1]
			for i in range(segs):
				var j := (i + 1) % segs
				var fn := (r1[i] - r0[j]).cross(r1[j] - r0[j])
				fn = fn.normalized() if fn.length_squared() > 1e-10 else Vector3.UP
				push_quad_n(r0[j], r1[j], r1[i], r0[i], n0[j].lerp(fn, 0.36), n1[j].lerp(fn, 0.36), n1[i].lerp(fn, 0.36), n0[i].lerp(fn, 0.36), col, false)
		for i in range(segs):
			var j := (i + 1) % segs
			push_tri_n(top_r[i], top_r[j], apex, top_n[i], top_n[j], Vector3.UP, col, false)

	func add_palm_frond(origin: Vector3, yaw: float, length: float, width: float, arch: float, col: Color) -> void:
		var dir := Vector3(cos(yaw), 0.0, sin(yaw))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var p0 := origin
		var p1 := origin + dir * (length * 0.48) + Vector3(0.0, arch * 0.42, 0.0)
		var p2 := origin + dir * length + Vector3(0.0, -arch * 0.72, 0.0)
		var w0 := side * (width * 0.28)
		var w1 := side * (width * 0.55)
		push_quad(p0 - w0, p1 - w1, p1 + w1, p0 + w0, col.lightened(0.08), false)
		push_tri(p1 - w1, p2, p1 + w1, col.darkened(0.08), false)

	func add_dome(base_c: Vector3, rad: float, h: float, col: Color) -> void:
		add_dome_smooth(base_c, rad, h, col, 12)

	func add_cyl(base_c: Vector3, r_bot: float, r_top: float, h: float, col: Color, segs: int = 12, ao: bool = true) -> void:
		var y0 := base_c.y
		var y1 := y0 + h
		var top_c := Vector3(base_c.x, y1, base_c.z)
		for i in range(segs):
			var a0 := float(i) * TAU / float(segs)
			var a1 := float(i + 1) * TAU / float(segs)
			var p0b := Vector3(base_c.x + cos(a0) * r_bot, y0, base_c.z + sin(a0) * r_bot)
			var p1b := Vector3(base_c.x + cos(a1) * r_bot, y0, base_c.z + sin(a1) * r_bot)
			var p0t := Vector3(base_c.x + cos(a0) * r_top, y1, base_c.z + sin(a0) * r_top)
			var p1t := Vector3(base_c.x + cos(a1) * r_top, y1, base_c.z + sin(a1) * r_top)
			var shade := col.darkened(0.16 * (0.5 - 0.5 * cos(a0 + 0.65)))
			push_quad(p1b, p1t, p0t, p0b, shade, ao)
			if r_top > 0.004:
				push_tri(p0t, p1t, top_c, col.lightened(0.09), ao)

	func add_dome_smooth(base_c: Vector3, rad: float, h: float, col: Color, segs: int = 12) -> void:
		var rings := [
			[0.0, 1.00, 0.00],
			[0.34, 0.92, 0.03],
			[0.66, 0.72, 0.07],
			[0.88, 0.40, 0.11],
			[1.00, 0.06, 0.15],
		]
		for ri in range(rings.size() - 1):
			var y0 := base_c.y + h * float(rings[ri][0])
			var y1 := base_c.y + h * float(rings[ri + 1][0])
			var r0 := rad * float(rings[ri][1])
			var r1 := rad * float(rings[ri + 1][1])
			var c_ring := col.lightened(float(rings[ri][2]))
			add_cyl(Vector3(base_c.x, y0, base_c.z), r0, r1, y1 - y0, c_ring, segs, true)

	func add_onion_dome(base_c: Vector3, rad: float, h: float, col: Color, segs: int = 12) -> void:
		var rings := [
			[0.00, 0.82, -0.06],
			[0.24, 1.12, 0.02],
			[0.52, 0.96, 0.08],
			[0.74, 0.50, 0.12],
			[0.90, 0.16, 0.15],
			[1.00, 0.03, 0.18],
		]
		for ri in range(rings.size() - 1):
			var y0 := base_c.y + h * float(rings[ri][0])
			var y1 := base_c.y + h * float(rings[ri + 1][0])
			var r0 := rad * float(rings[ri][1])
			var r1 := rad * float(rings[ri + 1][1])
			var l_amt := float(rings[ri][2])
			var c_ring := col.lightened(l_amt) if l_amt >= 0.0 else col.darkened(-l_amt)
			add_cyl(Vector3(base_c.x, y0, base_c.z), r0, r1, y1 - y0, c_ring, segs, true)

	func add_mansard_roof(base_c: Vector3, w: float, h: float, d: float, col_slope: Color, col_top: Color) -> void:
		var hx0 := w * 0.5
		var hz0 := d * 0.5
		var hx1 := w * 0.36
		var hz1 := d * 0.36
		var y0 := base_c.y
		var y1 := y0 + h * 0.82
		var y2 := y0 + h
		var b_fl := Vector3(base_c.x - hx0, y0, base_c.z + hz0)
		var b_fr := Vector3(base_c.x + hx0, y0, base_c.z + hz0)
		var b_br := Vector3(base_c.x + hx0, y0, base_c.z - hz0)
		var b_bl := Vector3(base_c.x - hx0, y0, base_c.z - hz0)
		var t_fl := Vector3(base_c.x - hx1, y1, base_c.z + hz1)
		var t_fr := Vector3(base_c.x + hx1, y1, base_c.z + hz1)
		var t_br := Vector3(base_c.x + hx1, y1, base_c.z - hz1)
		var t_bl := Vector3(base_c.x - hx1, y1, base_c.z - hz1)
		push_quad(b_fl, t_fl, t_fr, b_fr, col_slope.lightened(0.04))
		push_quad(b_fr, t_fr, t_br, b_br, col_slope.darkened(0.14))
		push_quad(b_br, t_br, t_bl, b_bl, col_slope.darkened(0.18))
		push_quad(b_bl, t_bl, t_fl, b_fl, col_slope.darkened(0.05))
		push_quad(t_bl, t_br, t_fr, t_fl, col_top)
		add_box(Vector3(base_c.x, y1 + (y2 - y1) * 0.5, base_c.z), Vector3(hx1 * 1.9, y2 - y1, hz1 * 1.9), col_top.lightened(0.06), col_top.darkened(0.10))

	func add_pagoda_roof(base_c: Vector3, w: float, h: float, d: float, col: Color, ridge_col: Color) -> void:
		# Sweeping concave East Asian double-slope flying-eave roof (飞檐翘角)
		var y0 := base_c.y
		var ym := y0 + h * 0.36
		var y1 := y0 + h
		var hx0 := w * 0.54
		var hz0 := d * 0.54
		var hxm := w * 0.34
		var hzm := d * 0.34
		var hxr := maxf(w * 0.22, 0.01)
		# Lower flared flying eave skirt
		var e_fl := Vector3(base_c.x - hx0, y0 + h * 0.06, base_c.z + hz0)
		var e_fr := Vector3(base_c.x + hx0, y0 + h * 0.06, base_c.z + hz0)
		var e_br := Vector3(base_c.x + hx0, y0 + h * 0.06, base_c.z - hz0)
		var e_bl := Vector3(base_c.x - hx0, y0 + h * 0.06, base_c.z - hz0)
		var m_fl := Vector3(base_c.x - hxm, ym, base_c.z + hzm)
		var m_fr := Vector3(base_c.x + hxm, ym, base_c.z + hzm)
		var m_br := Vector3(base_c.x + hxm, ym, base_c.z - hzm)
		var m_bl := Vector3(base_c.x - hxm, ym, base_c.z - hzm)
		push_quad(e_fl, m_fl, m_fr, e_fr, col.lightened(0.08))
		push_quad(e_fr, m_fr, m_br, e_br, col.darkened(0.10))
		push_quad(e_br, m_br, m_bl, e_bl, col.darkened(0.16))
		push_quad(e_bl, m_bl, m_fl, e_fl, col)
		# Upper steeper curved roof rising to golden ridge
		var r0 := Vector3(base_c.x - hxr, y1, base_c.z)
		var r1 := Vector3(base_c.x + hxr, y1, base_c.z)
		push_quad(m_fl, r0, r1, m_fr, col.lightened(0.03))
		push_quad(m_br, r1, r0, m_bl, col.darkened(0.18))
		push_tri(m_bl, r0, m_fl, col.darkened(0.06))
		push_tri(m_fr, r1, m_br, col.darkened(0.14))
		# Prominent roof ridge (正脊) + upturned finials
		add_box(Vector3(base_c.x, y1 + 0.009, base_c.z), Vector3(hxr * 2.18, 0.018, 0.018), ridge_col, ridge_col.darkened(0.15), false)
		add_box(Vector3(base_c.x - hxr * 1.05, y1 + 0.022, base_c.z), Vector3(0.016, 0.024, 0.018), ridge_col.lightened(0.12), ridge_col, false)
		add_box(Vector3(base_c.x + hxr * 1.05, y1 + 0.022, base_c.z), Vector3(0.016, 0.024, 0.018), ridge_col.lightened(0.12), ridge_col, false)

	func add_strut(a: Vector3, b: Vector3, r: float, col: Color, ao: bool = true) -> void:
		var dir := b - a
		var length := dir.length()
		if length < 1e-4:
			return
		var fwd := dir / length
		var ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
		var side := fwd.cross(ref).normalized() * r
		var up := side.cross(fwd).normalized() * r
		var a0 := a - side - up
		var a1 := a + side - up
		var a2 := a + side + up
		var a3 := a - side + up
		var b0 := b - side - up
		var b1 := b + side - up
		var b2 := b + side + up
		var b3 := b - side + up
		push_quad(a0, a1, b1, b0, col.darkened(0.16), ao)
		push_quad(a1, a2, b2, b1, col.darkened(0.06), ao)
		push_quad(a2, a3, b3, b2, col.lightened(0.06), ao)
		push_quad(a3, a0, b0, b3, col, ao)

	func add_window_strip(center: Vector3, count: int, span: float, win_w: float, win_h: float, axis: String, col_frame: Color, col_glow: Color) -> void:
		if count <= 0:
			return
		for i in range(count):
			var t := 0.0 if count == 1 else (float(i) / float(count - 1) - 0.5)
			var off := t * span
			if axis == "+z" or axis == "-z":
				var p := center + Vector3(off, 0.0, 0.0)
				add_box(p, Vector3(win_w + 0.008, win_h + 0.008, 0.008), col_frame, col_frame, false)
				var dz := 0.0045 if axis == "+z" else -0.0045
				add_box(p + Vector3(0.0, 0.0, dz), Vector3(win_w, win_h, 0.004), col_glow, col_glow, false)
			else:
				var p := center + Vector3(0.0, 0.0, off)
				add_box(p, Vector3(0.008, win_h + 0.008, win_w + 0.008), col_frame, col_frame, false)
				var dx := 0.0045 if axis == "+x" else -0.0045
				add_box(p + Vector3(dx, 0.0, 0.0), Vector3(0.004, win_h, win_w), col_glow, col_glow, false)

	func add_colonnade(a: Vector3, b: Vector3, count: int, r: float, h: float, col: Color) -> void:
		for i in range(count):
			var t := 0.0 if count <= 1 else float(i) / float(count - 1)
			add_cyl(a.lerp(b, t), r, r * 0.86, h, col, 8, true)

	func add_foundation(center_xz: Vector3, w: float, d: float, depth: float = 0.26, col: Color = Color("6b6359")) -> void:
		# Tucked dark earthy retaining skirt extending strictly below y=0.002 so hillside buildings never float
		# while flat-ground cities show ZERO protruding grey stone slab border!
		var y0 := -depth
		var y1 := 0.002
		var hx0 := w * 0.46
		var hz0 := d * 0.46
		var hx1 := w * 0.43
		var hz1 := d * 0.43
		var fc := col.darkened(0.20)
		var b_fl := Vector3(center_xz.x - hx0, y0, center_xz.z + hz0)
		var b_fr := Vector3(center_xz.x + hx0, y0, center_xz.z + hz0)
		var b_br := Vector3(center_xz.x + hx0, y0, center_xz.z - hz0)
		var b_bl := Vector3(center_xz.x - hx0, y0, center_xz.z - hz0)
		var t_fl := Vector3(center_xz.x - hx1, y1, center_xz.z + hz1)
		var t_fr := Vector3(center_xz.x + hx1, y1, center_xz.z + hz1)
		var t_br := Vector3(center_xz.x + hx1, y1, center_xz.z - hz1)
		var t_bl := Vector3(center_xz.x - hx1, y1, center_xz.z - hz1)
		push_quad(b_fl, t_fl, t_fr, b_fr, fc, false)
		push_quad(b_fr, t_fr, t_br, b_br, fc.darkened(0.16), false)
		push_quad(b_br, t_br, t_bl, b_bl, fc.darkened(0.22), false)
		push_quad(b_bl, t_bl, t_fl, b_fl, fc.darkened(0.08), false)

	func add_hipped_roof(base_c: Vector3, w: float, h: float, d: float, col: Color, ridge_col: Color, along_x: bool = true) -> void:
		var hx := w * 0.5
		var hz := d * 0.5
		var y0 := base_c.y
		var y1 := y0 + h
		var fl := Vector3(base_c.x - hx, y0, base_c.z + hz)
		var fr := Vector3(base_c.x + hx, y0, base_c.z + hz)
		var br := Vector3(base_c.x + hx, y0, base_c.z - hz)
		var bl := Vector3(base_c.x - hx, y0, base_c.z - hz)
		if along_x:
			var rh := maxf(hx - hz * 0.62, 0.012)
			var r0 := Vector3(base_c.x - rh, y1, base_c.z)
			var r1 := Vector3(base_c.x + rh, y1, base_c.z)
			push_quad(fl, r0, r1, fr, col.lightened(0.05))
			push_quad(br, r1, r0, bl, col.darkened(0.16))
			push_tri(bl, r0, fl, col.darkened(0.05))
			push_tri(fr, r1, br, col.darkened(0.12))
			add_box(Vector3(base_c.x, y1 + 0.004, base_c.z), Vector3(rh * 2.08, 0.009, 0.011), ridge_col, ridge_col.darkened(0.14), false)
		else:
			var rh := maxf(hz - hx * 0.62, 0.012)
			var r0 := Vector3(base_c.x, y1, base_c.z - rh)
			var r1 := Vector3(base_c.x, y1, base_c.z + rh)
			push_quad(bl, r0, r1, fl, col.lightened(0.04))
			push_quad(fr, r1, r0, br, col.darkened(0.16))
			push_tri(bl, br, r0, col.darkened(0.10))
			push_tri(fl, r1, fr, col.lightened(0.06))
			add_box(Vector3(base_c.x, y1 + 0.004, base_c.z), Vector3(0.011, 0.009, rh * 2.08), ridge_col, ridge_col.darkened(0.14), false)

	func add_stepped_gable(base_c: Vector3, w: float, h: float, d: float, col_roof: Color, col_wall: Color, col_cap: Color, along_x: bool = true) -> void:
		# Lean 2-tier stepped masonry gables (Northern European / Jiangnan Matouqiang 马头墙 — 3x fewer tris, razor-crisp silhouette!)
		add_gable_roof(base_c, w * 0.96, h, d * 0.96, col_roof, along_x)
		var y0 := base_c.y
		var cap_h := 0.011
		if along_x:
			for sx_g in [-w * 0.49, w * 0.49]:
				add_box(Vector3(base_c.x + sx_g, y0 + h * 0.34, base_c.z), Vector3(0.016, h * 0.68, d * 1.02), col_cap, col_wall, false)
				add_box(Vector3(base_c.x + sx_g, y0 + h * 0.84, base_c.z), Vector3(0.016, h * 0.48 + cap_h, d * 0.50), col_cap, col_wall, false)
		else:
			for sz_g in [-d * 0.49, d * 0.49]:
				add_box(Vector3(base_c.x, y0 + h * 0.34, base_c.z + sz_g), Vector3(w * 1.02, h * 0.68, 0.016), col_cap, col_wall, false)
				add_box(Vector3(base_c.x, y0 + h * 0.84, base_c.z + sz_g), Vector3(w * 0.50, h * 0.48 + cap_h, 0.016), col_cap, col_wall, false)

	func add_chimney(base_c: Vector3, h: float, col_brick: Color, col_cap: Color = Color("524d47")) -> void:
		add_box(base_c + Vector3(0.0, h * 0.5, 0.0), Vector3(0.022, h, 0.022), col_cap, col_brick, false)

	func add_dormer(pos: Vector3, w: float, h: float, d: float, col_wall: Color, col_roof: Color, along_z: bool = true) -> void:
		add_box(pos, Vector3(w, h, d), col_roof, col_wall, false)

	func add_mini_tree(base_c: Vector3, rad: float, h: float, col_leaf: Color = Color("525f45"), col_trunk: Color = Color("5c4532")) -> void:
		# Ultra-lean stylized miniature courtyard/promenade tree in calm Vic3 sage-olive palette
		var muted_leaf := col_leaf.lerp(Color(0.32, 0.36, 0.27), 0.48)
		var t_h := h * 0.38
		add_box(base_c + Vector3(0.0, t_h * 0.5, 0.0), Vector3(rad * 0.34, t_h, rad * 0.34), col_trunk, col_trunk, false)
		add_lod1_dome(base_c + Vector3(0.0, h * 0.28, 0.0), rad, h * 0.74, rad, muted_leaf, 0.4, 4)

	func add_mini_cypress(base_c: Vector3, rad: float, h: float, col_leaf: Color = Color("424e38")) -> void:
		# Ultra-lean miniature Mediterranean/Asian/MENA cypress spire in muted Vic3 olive-spruce
		var muted_leaf := col_leaf.lerp(Color(0.25, 0.30, 0.22), 0.48)
		add_lod1_cone(base_c, rad * 0.92, h, muted_leaf, 0.3, 4)

	func commit() -> ArrayMesh:
		return st.commit()


static func build_procedural_meshes() -> Dictionary:
	var meshes: Dictionary = {}
	var mb := _MeshBuilder.new()
	var win_frame := Color("332e29")
	var win_glow := Color("f7cb6e")
	var win_warm := Color("e6a94e")
	var gold_trim := Color("ddb24c")
	var copper_patina := Color("58927e")
	var marble_top := Color("f2ead8")
	var marble_wall := Color("dcd2bc")

	# 1. Western Metropolis Beaux-Arts Cathedral & Grand Boulevard Palace (~0.72u wide, zero wide grey slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.66, 0.52, 0.28, Color("665d51"))
	# Tightly-fitted limestone nave plinth + entrance steps (no oversized pale grey base slab!)
	mb.add_box(Vector3(0.0, 0.04, -0.01), Vector3(0.66, 0.08, 0.48), Color("b8ae9a"), Color("948a78"))
	mb.add_box(Vector3(0.0, 0.035, 0.26), Vector3(0.28, 0.04, 0.07), Color("c4baa6"), Color("9e9482"))
	# Main limestone nave + flanking palace wings + horizontal stone cornice bands
	mb.add_box(Vector3(0.0, 0.21, -0.02), Vector3(0.62, 0.26, 0.44), marble_top, marble_wall)
	mb.add_box(Vector3(0.0, 0.345, -0.02), Vector3(0.66, 0.024, 0.48), Color("ebe2cf"), Color("c6baa0"))
	mb.add_mansard_roof(Vector3(0.0, 0.357, -0.02), 0.62, 0.12, 0.44, Color("3c4854"), Color("5a6670"))
	# 6-column Neo-Classical front portico + triangular pediment
	mb.add_colonnade(Vector3(-0.15, 0.08, 0.25), Vector3(0.15, 0.08, 0.25), 6, 0.015, 0.24, marble_top)
	mb.add_box(Vector3(0.0, 0.33, 0.23), Vector3(0.35, 0.026, 0.09), marble_top, marble_wall)
	mb.add_gable_roof(Vector3(0.0, 0.343, 0.23), 0.35, 0.08, 0.09, Color("d4c8ae"), false)
	# Glowing Victorian arched facade windows (2 tiers front & back)
	mb.add_window_strip(Vector3(0.0, 0.16, 0.205), 5, 0.46, 0.032, 0.055, "+z", win_frame, win_glow)
	mb.add_window_strip(Vector3(0.0, 0.27, 0.205), 5, 0.46, 0.032, 0.055, "+z", win_frame, win_warm)
	mb.add_window_strip(Vector3(0.0, 0.20, -0.245), 5, 0.46, 0.034, 0.065, "-z", win_frame, win_warm)
	# Central Rotunda Drum with miniature colonnade + Ribbed Patina Copper Dome + Gilded Lantern
	mb.add_cyl(Vector3(0.0, 0.42, -0.02), 0.175, 0.165, 0.14, Color("e5dcc8"), 12)
	mb.add_cyl(Vector3(0.0, 0.56, -0.02), 0.185, 0.175, 0.018, gold_trim, 12)
	mb.add_dome_smooth(Vector3(0.0, 0.575, -0.02), 0.168, 0.19, copper_patina, 12)
	mb.add_cyl(Vector3(0.0, 0.76, -0.02), 0.042, 0.036, 0.065, marble_top, 8)
	mb.add_dome_smooth(Vector3(0.0, 0.82, -0.02), 0.042, 0.045, gold_trim, 8)
	mb.add_cyl(Vector3(0.0, 0.86, -0.02), 0.008, 0.003, 0.075, gold_trim, 6, false)
	# Twin Neo-Gothic Bell Towers with Clock Faces & Slate Spires
	for sx in [-0.27, 0.27]:
		mb.add_box(Vector3(sx, 0.32, 0.16), Vector3(0.125, 0.48, 0.125), marble_top, Color("cfc4ab"))
		mb.add_box(Vector3(sx, 0.565, 0.16), Vector3(0.145, 0.02, 0.145), gold_trim, Color("a9873a"))
		mb.add_box(Vector3(sx, 0.48, 0.226), Vector3(0.052, 0.052, 0.008), Color("f9f2dc"), gold_trim, false)
		mb.add_pyramid(Vector3(sx, 0.575, 0.16), 0.135, 0.22, 0.135, Color("3c4752"))
		mb.add_cyl(Vector3(sx, 0.79, 0.16), 0.006, 0.002, 0.055, gold_trim, 6, false)
	meshes["city_west"] = mb.commit()

	# 2. East Asian Imperial Palace & 3-Story Flying-Eave Pagoda Keep (~0.72u wide, tightly-fitted stone plinth)
	mb.begin()
	# Deep buried stone foundation plinth prevents any slope floating without protruding grey slab!
	mb.add_foundation(Vector3.ZERO, 0.68, 0.54, 0.40, Color("5a554d"))
	mb.add_box(Vector3(0.0, 0.04, 0.0), Vector3(0.64, 0.08, 0.48), Color("9e978a"), Color("7c756b"))
	mb.add_box(Vector3(-0.08, 0.04, 0.26), Vector3(0.20, 0.05, 0.07), Color("a8a194"), Color("867f73"))
	# Deep crimson-pillared Main Palace Hall with DEEP INDIGO-SLATE GLAZED (深黛琉璃瓦) roof & burnished antique gold / oxblood trim!
	# (Values calibrated for Forward+ sRGB->linear conversion so dark indigo glaze catches crisp highlights without crushing to dead black!)
	mb.add_box(Vector3(-0.11, 0.175, 0.05), Vector3(0.38, 0.165, 0.28), Color("7a3228"), Color("5c251d"))
	mb.add_colonnade(Vector3(-0.27, 0.09, 0.20), Vector3(0.05, 0.09, 0.20), 6, 0.013, 0.165, Color("82362b"))
	mb.add_window_strip(Vector3(-0.11, 0.16, 0.195), 4, 0.24, 0.028, 0.042, "+z", Color("3d1d17"), win_glow)
	mb.add_pagoda_roof(Vector3(-0.11, 0.25, 0.05), 0.48, 0.11, 0.36, Color("3c4a58"), Color("b49254"))
	mb.add_box(Vector3(-0.11, 0.365, 0.05), Vector3(0.26, 0.065, 0.18), Color("742f26"), Color("56221b"))
	mb.add_pagoda_roof(Vector3(-0.11, 0.42, 0.05), 0.36, 0.12, 0.26, Color("384654"), Color("be9b5a"))
	# 3-Story Soaring East Asian Pagoda / Tenshukaku Keep with rich dark-indigo glazed tiles, antique gold ridges & weathered limestone walls
	var px := 0.22
	var pz := -0.07
	mb.add_box(Vector3(px, 0.18, pz), Vector3(0.22, 0.17, 0.22), Color("b8b0a1"), Color("78352b"))
	mb.add_pagoda_roof(Vector3(px, 0.26, pz), 0.31, 0.095, 0.31, Color("3d4b59"), Color("ae8c50"))
	mb.add_box(Vector3(px, 0.39, pz), Vector3(0.165, 0.13, 0.165), Color("b2aa9b"), Color("723128"))
	mb.add_pagoda_roof(Vector3(px, 0.45, pz), 0.25, 0.088, 0.25, Color("435260"), Color("b29052"))
	mb.add_box(Vector3(px, 0.565, pz), Vector3(0.115, 0.105, 0.115), Color("bab2a3"), Color("6c2e25"))
	mb.add_pagoda_roof(Vector3(px, 0.615, pz), 0.19, 0.10, 0.19, Color("3b4957"), Color("be9c5b"))
	mb.add_cyl(Vector3(px, 0.715, pz), 0.018, 0.004, 0.11, Color("b49256"), 8, false)
	# Weathered deep-crimson ceremonial Paifang gate
	mb.add_colonnade(Vector3(-0.16, 0.06, 0.29), Vector3(-0.02, 0.06, 0.29), 4, 0.01, 0.11, Color("783127"))
	mb.add_pagoda_roof(Vector3(-0.09, 0.16, 0.29), 0.18, 0.048, 0.07, Color("3b4855"), Color("aa894e"))
	meshes["city_asian"] = mb.commit()

	# 3. MENA / South Asian Grand Imperial Mosque & Minaret Citadel (~0.70u wide, warm sandstone & turquoise!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.66, 0.52, 0.30, Color("7d684a"))
	var sand_top := Color("d8be8e")
	var sand_wall := Color("bd9d6b")
	var turq := Color("348480")
	mb.add_box(Vector3(0.0, 0.03, 0.0), Vector3(0.62, 0.06, 0.50), Color("b4966a"), Color("94774e"))
	mb.add_box(Vector3(0.0, 0.18, -0.02), Vector3(0.50, 0.24, 0.44), sand_top, sand_wall)
	# Grand Pointed Iwan Portal on front facade + recessed mosaic arch
	mb.add_box(Vector3(0.0, 0.21, 0.21), Vector3(0.22, 0.30, 0.08), Color("e2c998"), Color("c4a572"))
	mb.add_box(Vector3(0.0, 0.18, 0.252), Vector3(0.12, 0.18, 0.012), Color("245d64"), Color("1b464c"), false)
	mb.add_window_strip(Vector3(0.0, 0.17, 0.205), 4, 0.42, 0.024, 0.045, "+z", Color("5e482c"), win_glow)
	# Turquoise tiled rotunda drum + Majestic Gilded Onion Dome + 4 flanking half-domes
	mb.add_cyl(Vector3(0.0, 0.30, -0.02), 0.19, 0.185, 0.09, turq, 12)
	mb.add_onion_dome(Vector3(0.0, 0.385, -0.02), 0.185, 0.28, Color("d49a30"), 12)
	mb.add_cyl(Vector3(0.0, 0.66, -0.02), 0.008, 0.003, 0.08, gold_trim, 6, false)
	for cx_d in [-0.19, 0.19]:
		for cz_d in [-0.16, 0.12]:
			mb.add_onion_dome(Vector3(cx_d, 0.30, cz_d), 0.065, 0.11, Color("3c8f8a"), 8)
	# 4 Slender Ringed Minarets with Galleries & Turquoise Spires + Courtyard Palms
	for mx_m in [-0.30, 0.30]:
		for mz_m in [-0.22, 0.22]:
			mb.add_cyl(Vector3(mx_m, 0.06, mz_m), 0.042, 0.032, 0.50, Color("dcc395"), 10)
			mb.add_cyl(Vector3(mx_m, 0.36, mz_m), 0.052, 0.052, 0.024, turq, 10)
			mb.add_cyl(Vector3(mx_m, 0.50, mz_m), 0.048, 0.048, 0.022, gold_trim, 10)
			mb.add_cyl(Vector3(mx_m, 0.56, mz_m), 0.034, 0.004, 0.14, turq, 10)
			mb.add_cyl(Vector3(mx_m, 0.70, mz_m), 0.005, 0.002, 0.04, gold_trim, 6, false)
	mb.add_mini_cypress(Vector3(-0.22, 0.06, 0.24), 0.024, 0.11, Color("375628"))
	mb.add_mini_cypress(Vector3(0.22, 0.06, 0.24), 0.024, 0.11, Color("3b5c2b"))
	meshes["city_mena"] = mb.commit()

	# 4. Colonial Frontier Timber Fort & Town Hall (~0.56u)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.48, 0.38, 0.24, Color("5a4b3c"))
	mb.add_box(Vector3(-0.04, 0.12, -0.02), Vector3(0.36, 0.18, 0.26), Color("9e744c"), Color("7a5736"))
	mb.add_gable_roof(Vector3(-0.04, 0.21, -0.02), 0.40, 0.13, 0.30, Color("56402d"), true)
	mb.add_colonnade(Vector3(-0.18, 0.04, 0.15), Vector3(0.10, 0.04, 0.15), 4, 0.011, 0.14, Color("c4a47b"))
	mb.add_window_strip(Vector3(-0.04, 0.12, 0.115), 3, 0.22, 0.032, 0.042, "+z", Color("3a2b1c"), win_glow)
	# Stone chimney + corner timber watch blockhouse
	mb.add_box(Vector3(-0.22, 0.20, -0.02), Vector3(0.06, 0.32, 0.07), Color("8b8378"), Color("6c655c"))
	mb.add_box(Vector3(0.20, 0.15, 0.10), Vector3(0.16, 0.24, 0.16), Color("855e3d"), Color("64452b"))
	mb.add_box(Vector3(0.20, 0.28, 0.10), Vector3(0.19, 0.08, 0.19), Color("916844"), Color("6f4d30"))
	mb.add_pyramid(Vector3(0.20, 0.32, 0.10), 0.22, 0.10, 0.22, Color("4b3827"))
	meshes["city_frontier"] = mb.commit()

	# 4b. High-Density Stylized-Realistic Regional Urban Blocks (Haussmannian / Victorian Terraced / Siheyuan Matouqiang / Asian Shophouse / Medina / Bazaar)
	# W1. Haussmannian Enclosed Boulevard Courtyard Block (houses sit directly on terrain — zero grey concrete slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.44, 0.40, 0.34, Color("504b44"))
	# Interior planted Parisian garden courtyard + miniature stone fountain & ornamental lime trees
	mb.add_cyl(Vector3(0.0, 0.018, 0.0), 0.030, 0.026, 0.022, Color("9a9386"), 6, false)
	mb.add_mini_tree(Vector3(-0.048, 0.018, 0.028), 0.028, 0.068, Color("48682e"))
	mb.add_mini_tree(Vector3(0.046, 0.018, -0.026), 0.025, 0.062, Color("3e5e29"))
	# North Haussmann wing (honey-limestone + slate mansard + dormers + chimneys)
	mb.add_box(Vector3(-0.04, 0.105, -0.145), Vector3(0.34, 0.19, 0.135), Color("cfc2a8"), Color("b2a389"))
	mb.add_box(Vector3(-0.04, 0.203, -0.145), Vector3(0.355, 0.014, 0.148), Color("dfd3ba"), Color("bdb097"), false)
	mb.add_mansard_roof(Vector3(-0.04, 0.210, -0.145), 0.345, 0.068, 0.140, Color("2e3c48"), Color("445562"))
	mb.add_dormer(Vector3(-0.13, 0.238, -0.082), 0.032, 0.034, 0.024, Color("dcd0b8"), Color("2a3742"), true)
	mb.add_dormer(Vector3(0.05, 0.238, -0.082), 0.032, 0.034, 0.024, Color("dcd0b8"), Color("2a3742"), true)
	mb.add_chimney(Vector3(-0.17, 0.268, -0.165), 0.036, Color("8a5748"))
	mb.add_chimney(Vector3(0.08, 0.268, -0.160), 0.032, Color("7f5042"))
	mb.add_window_strip(Vector3(-0.04, 0.125, -0.075), 4, 0.24, 0.020, 0.032, "+z", win_frame, win_glow)
	# Corner Beaux-Arts Rotunda Pavilion with oxidized verdigris copper dome!
	mb.add_box(Vector3(0.165, 0.115, -0.125), Vector3(0.135, 0.21, 0.155), Color("d6c9b0"), Color("b8aa90"))
	mb.add_lod1_dome(Vector3(0.165, 0.220, -0.125), 0.068, 0.082, 0.068, Color("487c6c"), 0.0, 6)
	mb.add_cyl(Vector3(0.165, 0.300, -0.125), 0.008, 0.003, 0.032, gold_trim, 4, false)
	# South Haussmann wing (warm ochre-cream + dark slate mansard & terracotta annex + dormers)
	mb.add_box(Vector3(-0.09, 0.095, 0.140), Vector3(0.28, 0.17, 0.135), Color("c8b99e"), Color("aa9b80"))
	mb.add_mansard_roof(Vector3(-0.09, 0.180, 0.140), 0.288, 0.064, 0.142, Color("33414d"), Color("4a5a66"))
	mb.add_dormer(Vector3(-0.15, 0.208, 0.204), 0.030, 0.032, 0.022, Color("d4c6ac"), Color("2c3944"), true)
	mb.add_dormer(Vector3(-0.02, 0.208, 0.204), 0.030, 0.032, 0.022, Color("d4c6ac"), Color("2c3944"), true)
	mb.add_chimney(Vector3(-0.05, 0.236, 0.132), 0.034, Color("845345"))
	mb.add_window_strip(Vector3(-0.09, 0.110, 0.210), 4, 0.20, 0.019, 0.030, "+z", win_frame, win_warm)
	# East & West connecting courtyard wings (creates authentic enclosed Parisian streetwall!)
	mb.add_box(Vector3(-0.175, 0.088, 0.0), Vector3(0.125, 0.156, 0.185), Color("bfa990"), Color("a08d76"))
	mb.add_hipped_roof(Vector3(-0.175, 0.166, 0.0), 0.134, 0.056, 0.194, Color("724133"), Color("583126"), false)
	mb.add_chimney(Vector3(-0.185, 0.212, 0.03), 0.030, Color("7b4d3f"))
	mb.add_box(Vector3(0.155, 0.092, 0.075), Vector3(0.145, 0.165, 0.21), Color("c6baa4"), Color("a89c86"))
	mb.add_gable_roof(Vector3(0.155, 0.175, 0.075), 0.155, 0.062, 0.218, Color("3c5650"), false)
	mb.add_chimney(Vector3(0.165, 0.228, 0.08), 0.032, Color("825244"))
	meshes["city_block_west"] = mb.commit()

	# W2. Victorian Red-Brick Terraced Rowhouses & Stepped-Gable Merchant Quarter (zero grey base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.44, 0.38, 0.34, Color("4d4843"))
	# Narrow inner cobblestone alley + walled garden trees
	mb.add_mini_tree(Vector3(-0.02, 0.018, 0.0), 0.026, 0.062, Color("44632c"))
	mb.add_mini_tree(Vector3(0.16, 0.018, 0.01), 0.024, 0.056, Color("4f6e33"))
	# North row: 3 stepped-gable brick/ochre merchant townhouses (London / Amsterdam / German town flavor!)
	mb.add_box(Vector3(-0.155, 0.092, -0.125), Vector3(0.145, 0.164, 0.145), Color("9a5d4a"), Color("804b3b"))
	mb.add_stepped_gable(Vector3(-0.155, 0.174, -0.125), 0.152, 0.072, 0.152, Color("353f48"), Color("985c49"), Color("cfc5b4"), false)
	mb.add_chimney(Vector3(-0.19, 0.236, -0.14), 0.036, Color("7c4a3c"))
	mb.add_box(Vector3(0.0, 0.086, -0.125), Vector3(0.145, 0.152, 0.140), Color("b89872"), Color("9b7e5c"))
	mb.add_gable_roof(Vector3(0.0, 0.162, -0.125), 0.152, 0.066, 0.148, Color("8a4a36"), true)
	mb.add_chimney(Vector3(0.03, 0.218, -0.13), 0.034, Color("7e4d3f"))
	mb.add_box(Vector3(0.155, 0.098, -0.120), Vector3(0.145, 0.176, 0.150), Color("8f5546"), Color("754437"))
	mb.add_stepped_gable(Vector3(0.155, 0.186, -0.120), 0.152, 0.074, 0.158, Color("2e3842"), Color("8e5445"), Color("cbc1b0"), false)
	mb.add_chimney(Vector3(0.18, 0.252, -0.13), 0.034, Color("754639"))
	# South row: long Victorian brick terrace with twin dormers + corner ochre tavern
	mb.add_box(Vector3(-0.08, 0.088, 0.125), Vector3(0.28, 0.156, 0.140), Color("945948"), Color("7a4739"))
	mb.add_gable_roof(Vector3(-0.08, 0.166, 0.125), 0.292, 0.066, 0.148, Color("37424c"), true)
	mb.add_dormer(Vector3(-0.15, 0.194, 0.186), 0.028, 0.030, 0.022, Color("c8bca8"), Color("2e3842"), true)
	mb.add_dormer(Vector3(-0.01, 0.194, 0.186), 0.028, 0.030, 0.022, Color("c8bca8"), Color("2e3842"), true)
	mb.add_chimney(Vector3(-0.16, 0.222, 0.120), 0.036, Color("7b493b"))
	mb.add_chimney(Vector3(0.00, 0.222, 0.120), 0.036, Color("7b493b"))
	mb.add_window_strip(Vector3(-0.08, 0.100, 0.198), 4, 0.21, 0.019, 0.028, "+z", win_frame, win_glow)
	mb.add_box(Vector3(0.155, 0.082, 0.120), Vector3(0.145, 0.144, 0.145), Color("c9b798"), Color("ab9a7d"))
	mb.add_hipped_roof(Vector3(0.155, 0.154, 0.120), 0.156, 0.062, 0.156, Color("7d4534"), Color("623628"), true)
	mb.add_chimney(Vector3(0.14, 0.208, 0.120), 0.032, Color("845041"))
	meshes["city_block_west_terraced"] = mb.commit()

	# W3. Neighborhood Gothic Parish Church Spire & Victorian Iron-Glass Market Hall (zero grey base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.46, 0.40, 0.34, Color("56514a"))
	# Cruciform Gothic limestone parish nave + buttressed bell tower + soaring slender slate spire!
	mb.add_box(Vector3(-0.09, 0.11, -0.05), Vector3(0.28, 0.18, 0.15), Color("cdc2ad"), Color("b0a48e"))
	mb.add_gable_roof(Vector3(-0.09, 0.20, -0.05), 0.295, 0.085, 0.165, Color("384550"), true)
	mb.add_box(Vector3(-0.07, 0.105, -0.05), Vector3(0.11, 0.17, 0.24), Color("c9beaa"), Color("aca08a"))
	mb.add_gable_roof(Vector3(-0.07, 0.19, -0.05), 0.12, 0.075, 0.252, Color("384550"), false)
	mb.add_box(Vector3(-0.20, 0.20, -0.05), Vector3(0.11, 0.36, 0.11), Color("d2c7b3"), Color("b4a892"))
	mb.add_box(Vector3(-0.20, 0.382, -0.05), Vector3(0.125, 0.018, 0.125), Color("ded3bf"), Color("beb39d"), false)
	mb.add_box(Vector3(-0.20, 0.32, 0.008), Vector3(0.044, 0.044, 0.006), Color("f8efda"), gold_trim, false)
	mb.add_pyramid(Vector3(-0.20, 0.39, -0.05), 0.105, 0.24, 0.105, Color("313d48"))
	mb.add_cyl(Vector3(-0.20, 0.625, -0.05), 0.005, 0.002, 0.055, gold_trim, 5, false)
	# Adjacent Victorian brick-and-glass market hall + tree-lined square
	mb.add_box(Vector3(0.14, 0.085, 0.09), Vector3(0.22, 0.13, 0.16), Color("965c4a"), Color("7c4a3b"))
	mb.add_gable_roof(Vector3(0.14, 0.15, 0.09), 0.232, 0.062, 0.172, Color("486369"), true)
	mb.add_box(Vector3(0.14, 0.206, 0.09), Vector3(0.15, 0.022, 0.042), Color("b8ccd4"), Color("7b939e"), false)
	mb.add_window_strip(Vector3(0.14, 0.095, 0.173), 3, 0.15, 0.026, 0.036, "+z", win_frame, win_glow)
	mb.add_mini_tree(Vector3(-0.18, 0.02, 0.15), 0.036, 0.085, Color("45652c"))
	mb.add_mini_tree(Vector3(-0.04, 0.02, 0.16), 0.032, 0.078, Color("4f7032"))
	mb.add_mini_tree(Vector3(0.18, 0.02, -0.14), 0.036, 0.084, Color("3d5d27"))
	meshes["city_civic_west"] = mb.commit()

	# W4. Countryside Western Stone Hamlet & Orchard Farmstead (zero grey base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.38, 0.32, 0.26, Color("62584c"))
	# Whitewashed stone farmhouse + terracotta gable + chimney + warm windows
	mb.add_box(Vector3(-0.10, 0.068, -0.07), Vector3(0.18, 0.12, 0.125), Color("d5cbb7"), Color("b7ad98"))
	mb.add_gable_roof(Vector3(-0.10, 0.128, -0.07), 0.195, 0.062, 0.138, Color("8a4935"), true)
	mb.add_chimney(Vector3(-0.04, 0.182, -0.08), 0.038, Color("845244"))
	mb.add_window_strip(Vector3(-0.10, 0.072, -0.004), 2, 0.085, 0.020, 0.028, "+z", Color("3e3024"), win_glow)
	# Timber-and-stone barn + dark slate roof + flanking cottage
	mb.add_box(Vector3(0.11, 0.075, 0.06), Vector3(0.18, 0.135, 0.135), Color("8c523e"), Color("724131"))
	mb.add_gable_roof(Vector3(0.11, 0.142, 0.06), 0.195, 0.068, 0.148, Color("4a3d34"), false)
	mb.add_box(Vector3(-0.12, 0.052, 0.10), Vector3(0.11, 0.088, 0.095), Color("c4b8a2"), Color("a69a86"))
	mb.add_hipped_roof(Vector3(-0.12, 0.096, 0.10), 0.122, 0.044, 0.106, Color("7e4736"), Color("643729"), true)
	# Low stone yard wall + twin golden haystacks + miniature orchard & cypress trees
	mb.add_box(Vector3(0.0, 0.024, 0.165), Vector3(0.28, 0.024, 0.016), Color("948b7c"), Color("787063"), false)
	mb.add_cyl(Vector3(0.12, 0.016, -0.11), 0.038, 0.028, 0.036, Color("c49f4e"), 6, false)
	mb.add_cyl(Vector3(0.18, 0.016, -0.08), 0.030, 0.022, 0.030, Color("b89446"), 6, false)
	mb.add_mini_tree(Vector3(-0.18, 0.016, 0.02), 0.034, 0.082, Color("4c6b2e"))
	mb.add_mini_tree(Vector3(0.04, 0.016, -0.13), 0.030, 0.074, Color("3f5f28"))
	mb.add_mini_cypress(Vector3(0.20, 0.016, 0.13), 0.020, 0.095, Color("335225"))
	meshes["city_estate_west"] = mb.commit()

	# A1. High-Density East Asian Siheyuan & Jiangnan Matouqiang Courtyard Block (zero grey base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.38, 0.34, 0.34, Color("524d46"))
	# Courtyard garden bamboo/pine + rockery pool
	mb.add_mini_tree(Vector3(0.0, 0.016, 0.0), 0.034, 0.075, Color("3f5e2c"))
	mb.add_mini_cypress(Vector3(-0.04, 0.016, 0.02), 0.018, 0.082, Color("325025"))
	# North Main Courtyard Hall with crisp whitewashed stepped Matouqiang horse-head gables & deep slate curved roof!
	mb.add_box(Vector3(-0.03, 0.095, -0.115), Vector3(0.28, 0.175, 0.135), Color("d8d1c2"), Color("b7b0a1"))
	mb.add_stepped_gable(Vector3(-0.03, 0.180, -0.115), 0.30, 0.078, 0.155, Color("36424e"), Color("ddd6c7"), Color("2f3a45"), true)
	mb.add_window_strip(Vector3(-0.03, 0.105, -0.044), 3, 0.16, 0.022, 0.030, "+z", Color("5c2a22"), win_glow)
	# East & West Flanking Courtyard Wings with sweeping flying-eave dark slate & burnt-umber roofs
	mb.add_box(Vector3(0.145, 0.078, 0.03), Vector3(0.135, 0.145, 0.21), Color("cfc8b8"), Color("aea798"))
	mb.add_pagoda_roof(Vector3(0.145, 0.148, 0.03), 0.175, 0.068, 0.245, Color("3c4753"), Color("c4bba9"))
	mb.add_box(Vector3(-0.145, 0.072, 0.045), Vector3(0.130, 0.132, 0.185), Color("d2cbb9"), Color("b0a999"))
	mb.add_stepped_gable(Vector3(-0.145, 0.136, 0.045), 0.142, 0.060, 0.20, Color("563b32"), Color("d8d1c1"), Color("323d47"), false)
	# South Vermilion Gatehouse & Courtyard Wall (垂花门 / 照壁)
	mb.add_box(Vector3(0.0, 0.062, 0.135), Vector3(0.18, 0.110, 0.095), Color("7d3428"), Color("60271e"))
	mb.add_pagoda_roof(Vector3(0.0, 0.115, 0.135), 0.22, 0.056, 0.125, Color("394552"), Color("9d8864"))
	meshes["city_block_asian"] = mb.commit()

	# A2. Bustling East Asian Shophouse & Lantern Street Block (zero grey base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.38, 0.34, 0.34, Color("504b44"))
	# Two facing 2-story dark-timber-and-plaster shophouses lining a central flagstone bazaar lane!
	mb.add_box(Vector3(-0.125, 0.095, -0.02), Vector3(0.155, 0.175, 0.30), Color("7d4834"), Color("623828"))
	mb.add_pagoda_roof(Vector3(-0.125, 0.180, -0.02), 0.195, 0.074, 0.335, Color("38434f"), Color("b2986b"))
	mb.add_window_strip(Vector3(-0.045, 0.120, -0.02), 4, 0.22, 0.022, 0.032, "+x", Color("45241a"), win_glow)
	# Warm glowing hanging bazaar lanterns along upper timber eaves!
	for lz_l in [-0.11, -0.02, 0.07]:
		mb.add_box(Vector3(-0.032, 0.155, lz_l), Vector3(0.014, 0.020, 0.014), Color("f5b952"), Color("e85c2a"), false)
		mb.add_box(Vector3(0.036, 0.140, lz_l + 0.02), Vector3(0.014, 0.020, 0.014), Color("f5b952"), Color("e85c2a"), false)
	mb.add_box(Vector3(0.125, 0.085, 0.02), Vector3(0.150, 0.155, 0.28), Color("cbc3b3"), Color("784836"))
	mb.add_pagoda_roof(Vector3(0.125, 0.160, 0.02), 0.188, 0.068, 0.315, Color("4c3a32"), Color("a48c64"))
	mb.add_window_strip(Vector3(0.047, 0.105, 0.02), 4, 0.20, 0.020, 0.030, "-x", Color("45281c"), win_warm)
	# Ceremonial crimson street archway (牌坊) spanning the market lane entrance
	mb.add_colonnade(Vector3(-0.055, 0.016, 0.165), Vector3(0.055, 0.016, 0.165), 2, 0.011, 0.135, Color("843226"))
	mb.add_pagoda_roof(Vector3(0.0, 0.145, 0.165), 0.16, 0.046, 0.058, Color("384654"), Color("be9c5b"))
	meshes["city_block_asian_market"] = mb.commit()

	# A3. East Asian City Drum Tower & Multi-Tiered Stone Pagoda Square (zero grey base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.44, 0.38, 0.34, Color("565149"))
	# Battered grey-brick Drum Tower city plinth with arched pass-through & double-eave crimson pavilion!
	mb.add_box(Vector3(-0.09, 0.095, 0.0), Vector3(0.28, 0.16, 0.24), Color("7a7670"), Color("605c56"))
	mb.add_box(Vector3(-0.09, 0.065, 0.122), Vector3(0.075, 0.085, 0.008), Color("282522"), Color("1e1c1a"), false)
	mb.add_box(Vector3(-0.09, 0.23, 0.0), Vector3(0.22, 0.115, 0.175), Color("863327"), Color("68261d"))
	mb.add_window_strip(Vector3(-0.09, 0.23, 0.091), 3, 0.13, 0.022, 0.036, "+z", Color("3f1b15"), win_glow)
	mb.add_pagoda_roof(Vector3(-0.09, 0.285, 0.0), 0.30, 0.088, 0.245, Color("384654"), Color("c29e58"))
	mb.add_box(Vector3(-0.09, 0.375, 0.0), Vector3(0.15, 0.055, 0.115), Color("803024"), Color("62241b"))
	mb.add_pagoda_roof(Vector3(-0.09, 0.415, 0.0), 0.22, 0.085, 0.175, Color("344250"), Color("cca65e"))
	# Slender 4-tier Stone & Glazed-Tile Neighborhood Pagoda (宝塔) + courtyard cypresses
	var tpx := 0.17
	var tpz := -0.04
	for tier_i in range(4):
		var tf := 1.0 - float(tier_i) * 0.19
		var ty := 0.02 + float(tier_i) * 0.125
		mb.add_box(Vector3(tpx, ty + 0.055, tpz), Vector3(0.125 * tf, 0.10, 0.125 * tf), Color("c4bcb0"), Color("8e4334"))
		mb.add_pagoda_roof(Vector3(tpx, ty + 0.095, tpz), 0.185 * tf, 0.055, 0.185 * tf, Color("3b4a58"), Color("b89656"))
	mb.add_cyl(Vector3(tpx, 0.54, tpz), 0.012, 0.003, 0.085, gold_trim, 6, false)
	mb.add_mini_cypress(Vector3(0.14, 0.02, 0.14), 0.024, 0.10, Color("355427"))
	mb.add_mini_tree(Vector3(0.21, 0.02, 0.12), 0.032, 0.075, Color("44652d"))
	meshes["city_civic_asian"] = mb.commit()

	# A4. Rural East Asian Paddy Village Hamlet (zero grey base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.36, 0.30, 0.26, Color("5f584d"))
	mb.add_box(Vector3(-0.09, 0.062, -0.07), Vector3(0.18, 0.11, 0.115), Color("d6cfc0"), Color("b5aea0"))
	mb.add_stepped_gable(Vector3(-0.09, 0.115, -0.07), 0.195, 0.058, 0.128, Color("38434e"), Color("dad3c4"), Color("2f3944"), true)
	mb.add_box(Vector3(0.10, 0.055, 0.07), Vector3(0.15, 0.095, 0.105), Color("ccc5b6"), Color("aca596"))
	mb.add_pagoda_roof(Vector3(0.10, 0.100, 0.07), 0.185, 0.052, 0.135, Color("464d55"), Color("aba495"))
	mb.add_box(Vector3(-0.11, 0.048, 0.09), Vector3(0.11, 0.080, 0.09), Color("86694d"), Color("6c533c"))
	mb.add_pagoda_roof(Vector3(-0.11, 0.086, 0.09), 0.138, 0.044, 0.115, Color("4d433b"), Color("8d7f6a"))
	mb.add_cyl(Vector3(0.12, 0.016, -0.09), 0.036, 0.022, 0.038, Color("c4a050"), 6, false)
	mb.add_mini_tree(Vector3(0.18, 0.016, -0.06), 0.032, 0.078, Color("46682e"))
	mb.add_mini_cypress(Vector3(-0.18, 0.016, 0.0), 0.020, 0.088, Color("355426"))
	meshes["city_estate_asian"] = mb.commit()

	# 4b-bis. Treaty-Port Weathered Brick Godown / Low Workshop Annex (zero grey base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.36, 0.30, 0.34, Color("4e4943"))
	# Main 2-story weathered red-brown brick godown hall + dark slate pitched roof + clerestory ridge vent
	mb.add_box(Vector3(-0.04, 0.095, -0.05), Vector3(0.28, 0.17, 0.16), Color("865242"), Color("6c4235"))
	mb.add_gable_roof(Vector3(-0.04, 0.18, -0.05), 0.30, 0.072, 0.18, Color("3b444d"), true)
	mb.add_box(Vector3(-0.04, 0.246, -0.05), Vector3(0.16, 0.022, 0.038), Color("535e68"), Color("3c444b"), false)
	mb.add_window_strip(Vector3(-0.04, 0.135, 0.034), 4, 0.21, 0.022, 0.028, "+z", Color("2e2521"), win_warm)
	mb.add_window_strip(Vector3(-0.04, 0.068, 0.034), 3, 0.18, 0.030, 0.034, "+z", Color("332924"), Color("4a3c32"))
	# Low-slung brick-and-timber annex shed + banded workshop flue + stacked wooden cargo crates & barrels in yard
	mb.add_box(Vector3(0.09, 0.062, 0.095), Vector3(0.17, 0.105, 0.12), Color("7b5848"), Color("62463a"))
	mb.add_gable_roof(Vector3(0.09, 0.115, 0.095), 0.185, 0.048, 0.135, Color("4f4239"), false)
	mb.add_cyl(Vector3(0.14, 0.02, -0.06), 0.026, 0.018, 0.25, Color("6c4a3e"), 8)
	mb.add_cyl(Vector3(0.14, 0.26, -0.06), 0.022, 0.022, 0.016, Color("3c3430"), 8)
	mb.add_box(Vector3(-0.12, 0.036, 0.10), Vector3(0.055, 0.036, 0.045), Color("94724d"), Color("74583b"))
	mb.add_box(Vector3(-0.05, 0.032, 0.11), Vector3(0.042, 0.028, 0.038), Color("866644"), Color("684f34"))
	meshes["city_warehouse"] = mb.commit()

	# M1. Warm Terracotta-Ochre Medina Courtyard & Windcatcher Cluster (zero base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.38, 0.34, 0.34, Color("6d5a40"))
	# Shaded inner oasis courtyard + date palm / cypress
	mb.add_mini_cypress(Vector3(0.0, 0.016, 0.0), 0.022, 0.092, Color("365528"))
	mb.add_mini_tree(Vector3(0.04, 0.016, -0.03), 0.026, 0.068, Color("48692e"))
	# Stepped warm sandstone & rose-terracotta courtyard houses with parapet rims & cedar mashrabiya balconies
	mb.add_box(Vector3(-0.11, 0.105, -0.095), Vector3(0.20, 0.195, 0.155), Color("d2b180"), Color("b49160"))
	mb.add_box(Vector3(-0.11, 0.206, -0.095), Vector3(0.21, 0.016, 0.165), Color("dec091"), Color("be9c6b"), false)
	mb.add_lod1_dome(Vector3(-0.11, 0.212, -0.095), 0.064, 0.088, 0.064, Color("c48f48"), 0.0, 6)
	mb.add_box(Vector3(-0.11, 0.135, -0.014), Vector3(0.095, 0.045, 0.022), Color("5e402b"), Color("483020"), false)
	mb.add_window_strip(Vector3(-0.11, 0.125, -0.001), 2, 0.055, 0.018, 0.028, "+z", Color("452f1e"), win_glow)
	# Tall Persian/Arabic Badgir windcatcher tower + ochre-terracotta east wing
	mb.add_box(Vector3(0.12, 0.092, 0.055), Vector3(0.18, 0.168, 0.175), Color("c49b6c"), Color("a47d52"))
	mb.add_box(Vector3(0.155, 0.205, 0.055), Vector3(0.062, 0.115, 0.062), Color("d6b482"), Color("b69362"))
	mb.add_box(Vector3(0.155, 0.245, 0.088), Vector3(0.044, 0.032, 0.006), Color("3c2d1f"), Color("2e2217"), false)
	# Rose-clay south house with turquoise glazed dome + wooden pergola shade
	mb.add_box(Vector3(-0.08, 0.074, 0.115), Vector3(0.165, 0.132, 0.125), Color("b88360"), Color("9a6a4b"))
	mb.add_lod1_dome(Vector3(-0.08, 0.140, 0.115), 0.052, 0.058, 0.052, Color("3c827e"), 0.0, 6)
	mb.add_box(Vector3(0.11, 0.068, -0.115), Vector3(0.14, 0.120, 0.115), Color("c9a476"), Color("ab875c"))
	meshes["city_block_mena"] = mb.commit()

	# M2. MENA Vaulted Caravanserai Bazaar & Colorful Woven Souk Awnings (zero base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.38, 0.34, 0.34, Color("6c583e"))
	# Twin rows of mudbrick vaulted bazaar halls topped with rhythmic miniature domes (lean 5-seg domes!)
	mb.add_box(Vector3(-0.125, 0.068, 0.0), Vector3(0.14, 0.12, 0.33), Color("c8a272"), Color("a88458"))
	mb.add_box(Vector3(0.125, 0.068, 0.0), Vector3(0.14, 0.12, 0.33), Color("c29a6a"), Color("a27e52"))
	for dz_b in [-0.11, 0.0, 0.11]:
		mb.add_lod1_dome(Vector3(-0.125, 0.128, dz_b), 0.048, 0.046, 0.048, Color("b88e5e"), 0.0, 5)
		mb.add_lod1_dome(Vector3(0.125, 0.128, dz_b), 0.048, 0.046, 0.048, Color("b48658"), 0.0, 5)
	# Vibrant weathered textile market awnings (saffron ochre, deep crimson, indigo-teal) shading the bazaar lane!
	mb.add_box(Vector3(0.0, 0.075, -0.10), Vector3(0.105, 0.010, 0.068), Color("c88d32"), Color("a47024"), false)
	mb.add_box(Vector3(0.0, 0.078, 0.00), Vector3(0.105, 0.010, 0.068), Color("983a2e"), Color("7a2c22"), false)
	mb.add_box(Vector3(0.0, 0.074, 0.10), Vector3(0.105, 0.010, 0.068), Color("366a70"), Color("285258"), false)
	mb.add_box(Vector3(0.0, 0.095, -0.165), Vector3(0.16, 0.165, 0.045), Color("d4b384"), Color("b49264"))
	mb.add_dome_smooth(Vector3(0.0, 0.178, -0.165), 0.055, 0.062, Color("38807c"), 8)
	meshes["city_block_mena_bazaar"] = mb.commit()

	# M3. Neighborhood Pencil-Minaret Mosque & Turquoise Madrasa Courtyard (zero base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.44, 0.38, 0.34, Color("725f44"))
	# Warm sandstone domed sanctuary + turquoise mosaic drum + twin pencil minarets + sahn courtyard fountain
	mb.add_box(Vector3(0.0, 0.10, -0.07), Vector3(0.28, 0.165, 0.22), Color("d5b686"), Color("b79667"))
	mb.add_cyl(Vector3(0.0, 0.182, -0.07), 0.102, 0.098, 0.052, Color("34827e"), 10)
	mb.add_onion_dome(Vector3(0.0, 0.232, -0.07), 0.102, 0.155, Color("c89336"), 10)
	mb.add_cyl(Vector3(0.0, 0.386, -0.07), 0.006, 0.002, 0.050, gold_trim, 5, false)
	for mx_n in [-0.185, 0.185]:
		mb.add_cyl(Vector3(mx_n, 0.02, -0.12), 0.032, 0.022, 0.36, Color("d8bb8c"), 8)
		mb.add_cyl(Vector3(mx_n, 0.26, -0.12), 0.040, 0.040, 0.018, Color("34827e"), 8)
		mb.add_cyl(Vector3(mx_n, 0.38, -0.12), 0.024, 0.003, 0.115, Color("34827e"), 8)
	# Enclosed sahn courtyard wings + central ablution cupola + palms
	mb.add_box(Vector3(-0.15, 0.062, 0.10), Vector3(0.065, 0.088, 0.18), Color("c8a677"), Color("aa895d"))
	mb.add_box(Vector3(0.15, 0.062, 0.10), Vector3(0.065, 0.088, 0.18), Color("c8a677"), Color("aa895d"))
	mb.add_dome_smooth(Vector3(0.0, 0.055, 0.10), 0.042, 0.046, Color("3b8480"), 8)
	mb.add_mini_cypress(Vector3(-0.08, 0.02, 0.14), 0.020, 0.088, Color("375628"))
	mb.add_mini_cypress(Vector3(0.08, 0.02, 0.14), 0.020, 0.088, Color("375628"))
	meshes["city_civic_mena"] = mb.commit()

	# M4. Nile / Oasis Mudbrick Hamlet, Dovecote Towers & Date-Palm Grove (zero base slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.36, 0.30, 0.26, Color("746146"))
	mb.add_box(Vector3(-0.10, 0.065, -0.06), Vector3(0.16, 0.115, 0.13), Color("c9a372"), Color("aa8558"))
	mb.add_dome_smooth(Vector3(-0.10, 0.122, -0.06), 0.046, 0.044, Color("bf9665"), 7)
	mb.add_box(Vector3(0.09, 0.055, 0.08), Vector3(0.145, 0.095, 0.115), Color("be9364"), Color("9f774d"))
	# Iconic tapered Nile mudbrick dovecote (pigeon) towers!
	mb.add_cyl(Vector3(0.12, 0.016, -0.08), 0.042, 0.024, 0.155, Color("c49a68"), 8)
	mb.add_cyl(Vector3(0.05, 0.016, -0.10), 0.036, 0.020, 0.135, Color("ba8e5d"), 8)
	mb.add_box(Vector3(-0.11, 0.052, 0.10), Vector3(0.095, 0.010, 0.075), Color("a24634"), Color("823526"), false)
	mb.add_mini_tree(Vector3(-0.17, 0.016, 0.02), 0.032, 0.084, Color("44662c"))
	mb.add_mini_cypress(Vector3(0.17, 0.016, 0.01), 0.022, 0.092, Color("375628"))
	meshes["city_estate_mena"] = mb.commit()

	# 4c. Detailed Cobblestone Urban Core Plaza with Radial Avenues, Central Monument & Promenade Trees
	mb.begin()
	mb.add_cyl(Vector3(0.0, 0.0, 0.0), 0.64, 0.60, 0.008, Color("3b3934"), 12, false)
	mb.add_cyl(Vector3(0.0, 0.008, 0.0), 0.44, 0.42, 0.008, Color("4b4740"), 12, false)
	mb.add_cyl(Vector3(0.0, 0.016, 0.0), 0.24, 0.22, 0.006, Color("5a554c"), 10, false)
	# Radiating arterial cobblestone avenues + 4 corner miniature promenade trees
	mb.add_box(Vector3(0.0, 0.007, 0.0), Vector3(1.28, 0.008, 0.082), Color("46433c"), Color("383630"), false)
	mb.add_box(Vector3(0.0, 0.007, 0.0), Vector3(0.082, 0.008, 1.28), Color("46433c"), Color("383630"), false)
	for tx_p in [-0.36, 0.36]:
		for tz_p in [-0.36, 0.36]:
			mb.add_mini_tree(Vector3(tx_p, 0.014, tz_p), 0.044, 0.095, Color("45642c"))
	meshes["prop_plaza"] = mb.commit()

	# 4d. Historic Fortified Capital City Wall & Gatehouse Segment (1.0u along +Z, for Beijing Inner City, Nanjing, Istanbul!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.22, 1.04, 0.32, Color("56524b"))
	# Battered grey-brick imperial rampart wall + crenelated battlements + corner/center gate watchtower
	mb.add_box(Vector3(0.0, 0.085, 0.0), Vector3(0.16, 0.17, 1.02), Color("7a756c"), Color("625d56"))
	mb.add_box(Vector3(0.0, 0.175, 0.0), Vector3(0.18, 0.018, 1.02), Color("8c867c"), Color("706b63"), false)
	for cw_i in range(5):
		var cz_w := -0.40 + float(cw_i) * 0.20
		mb.add_box(Vector3(-0.075, 0.198, cz_w), Vector3(0.028, 0.034, 0.09), Color("858076"), Color("6b665e"), false)
		mb.add_box(Vector3(0.075, 0.198, cz_w), Vector3(0.028, 0.034, 0.09), Color("858076"), Color("6b665e"), false)
	mb.add_box(Vector3(0.0, 0.16, 0.0), Vector3(0.24, 0.26, 0.24), Color("78736a"), Color("5e5a53"))
	mb.add_box(Vector3(0.0, 0.31, 0.0), Vector3(0.19, 0.085, 0.18), Color("823328"), Color("66261d"))
	mb.add_pagoda_roof(Vector3(0.0, 0.35, 0.0), 0.26, 0.085, 0.25, Color("384654"), Color("b89654"))
	meshes["prop_city_wall"] = mb.commit()

	# 5. Victorian Multi-Bay Weathered Brick-and-Slate Sawtooth Mill + Water Tower + Banded Chimneys (zero grey slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.54, 0.38, 0.26, Color("544e48"))
	var brick_top := Color("6e5248")
	var brick_wall := Color("7d594c")
	var slate_roof := Color("3b444d")
	# 3-Bay weathered brick-and-stone factory hall + charcoal slate sawtooth clerestory roofs
	mb.add_box(Vector3(-0.07, 0.135, 0.0), Vector3(0.46, 0.20, 0.34), brick_top, brick_wall)
	for bi in range(3):
		var bx := -0.22 + float(bi) * 0.15
		mb.add_gable_roof(Vector3(bx, 0.235, 0.0), 0.148, 0.080, 0.35, slate_roof, false)
		mb.add_box(Vector3(bx + 0.03, 0.270, 0.0), Vector3(0.018, 0.026, 0.31), Color("dce8ee"), Color("9ab4c2"), false)
	mb.add_window_strip(Vector3(-0.07, 0.105, 0.175), 5, 0.36, 0.036, 0.042, "+z", Color("2d2522"), win_glow)
	mb.add_window_strip(Vector3(-0.07, 0.185, 0.175), 5, 0.36, 0.036, 0.038, "+z", Color("2d2522"), win_warm)
	mb.add_window_strip(Vector3(-0.07, 0.145, -0.175), 4, 0.34, 0.040, 0.050, "-z", Color("2d2522"), win_warm)
	var wtx := -0.24
	var wtz := -0.15
	for lx in [-0.035, 0.035]:
		for lz in [-0.035, 0.035]:
			mb.add_strut(Vector3(wtx + lx, 0.04, wtz + lz), Vector3(wtx + lx * 0.7, 0.25, wtz + lz * 0.7), 0.009, Color("3c3f42"))
	mb.add_cyl(Vector3(wtx, 0.25, wtz), 0.056, 0.056, 0.105, Color("5a646b"), 10)
	mb.add_cyl(Vector3(wtx, 0.355, wtz), 0.062, 0.005, 0.042, Color("434b51"), 10)
	# Tapered weathered stone-brick chimneys (restrained Victorian industrial silhouette)
	mb.add_cyl(Vector3(0.24, 0.04, -0.09), 0.054, 0.030, 0.64, Color("6c4d43"), 10)
	mb.add_cyl(Vector3(0.24, 0.65, -0.09), 0.040, 0.040, 0.030, Color("423632"), 10)
	mb.add_cyl(Vector3(0.24, 0.44, -0.09), 0.042, 0.042, 0.022, Color("b9b09f"), 10)
	mb.add_cyl(Vector3(0.18, 0.04, 0.10), 0.045, 0.026, 0.52, Color("63483f"), 10)
	mb.add_cyl(Vector3(0.18, 0.53, 0.10), 0.034, 0.034, 0.024, Color("423632"), 10)
	mb.add_pyramid(Vector3(0.24, 0.04, 0.16), 0.14, 0.075, 0.12, Color("2e2d2c"))
	mb.add_strut(Vector3(0.14, 0.21, -0.04), Vector3(0.24, 0.21, -0.09), 0.015, Color("4a4e52"))
	meshes["bldg_factory"] = mb.commit()

	# 5b. Heavy Bessemer Steelworks & Blast Furnace Complex (zero grey slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.54, 0.40, 0.26, Color("44403d"))
	var steel_dark := Color("3b4046")
	var steel_mid := Color("586068")
	var rust_iron := Color("75483a")
	# Main Blast Furnace Stack + Molten Orange Glowing Hearth
	mb.add_cyl(Vector3(-0.08, 0.04, -0.04), 0.115, 0.088, 0.48, steel_dark, 12)
	mb.add_cyl(Vector3(-0.08, 0.52, -0.04), 0.098, 0.068, 0.14, rust_iron, 12)
	mb.add_cyl(Vector3(-0.08, 0.09, -0.04), 0.122, 0.122, 0.055, Color("ff7a29"), 12, false)
	# Twin Cowper Hot-Blast Cylindrical Stoves with Domed Tops
	for sx_c in [-0.24, 0.08]:
		mb.add_cyl(Vector3(sx_c, 0.04, -0.14), 0.062, 0.062, 0.36, steel_mid, 10)
		mb.add_dome_smooth(Vector3(sx_c, 0.40, -0.14), 0.062, 0.055, rust_iron, 10)
		mb.add_strut(Vector3(sx_c, 0.36, -0.14), Vector3(-0.08, 0.42, -0.04), 0.018, steel_mid)
	# Inclined Steel Truss Skip-Hoist Bridge + Corrugated Casting Shed + Heavy Chimney
	mb.add_strut(Vector3(0.24, 0.06, 0.14), Vector3(-0.06, 0.52, -0.02), 0.022, Color("6c747c"))
	mb.add_box(Vector3(0.04, 0.12, 0.14), Vector3(0.36, 0.16, 0.18), Color("534c48"), Color("6c493c"))
	mb.add_gable_roof(Vector3(0.04, 0.20, 0.14), 0.38, 0.075, 0.20, Color("383c40"), true)
	mb.add_window_strip(Vector3(0.04, 0.12, 0.235), 4, 0.26, 0.036, 0.042, "+z", Color("262220"), Color("ff9338"))
	mb.add_cyl(Vector3(0.25, 0.04, -0.10), 0.052, 0.030, 0.74, Color("44484d"), 10)
	meshes["bldg_steel"] = mb.commit()

	# 6. Detailed Mining Headframe, Winding Wheel (天轮), Engine House & Ore Spoil Heap (~0.56u)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.56, 0.40, 0.26, Color("4e4740"))
	var timber := Color("624630")
	var steel_beam := Color("3d4146")
	# Dark faceted coal/ore spoil mound
	mb.add_pyramid(Vector3(-0.17, 0.0, 0.09), 0.30, 0.19, 0.28, Color("353230"))
	mb.add_pyramid(Vector3(-0.24, 0.0, -0.03), 0.18, 0.12, 0.18, Color("433f3b"))
	# Brick Hoist Engine House with glowing window & mini stack
	mb.add_box(Vector3(0.16, 0.10, -0.06), Vector3(0.24, 0.18, 0.20), Color("8b4f3d"), Color("723f30"))
	mb.add_gable_roof(Vector3(0.16, 0.19, -0.06), 0.26, 0.08, 0.22, Color("3d4247"), true)
	mb.add_window_strip(Vector3(0.16, 0.10, 0.045), 2, 0.11, 0.034, 0.044, "+z", win_frame, win_glow)
	mb.add_cyl(Vector3(0.25, 0.02, -0.14), 0.028, 0.018, 0.36, Color("723c2f"), 8)
	# Open 4-Legged Steel/Timber Pithead Headframe with X-Bracing & Spoked Winding Wheel
	var h_base := [Vector3(-0.07, 0.0, -0.13), Vector3(0.05, 0.0, -0.13), Vector3(0.05, 0.0, -0.01), Vector3(-0.07, 0.0, -0.01)]
	var h_top := [Vector3(-0.04, 0.48, -0.10), Vector3(0.02, 0.48, -0.10), Vector3(0.02, 0.48, -0.04), Vector3(-0.04, 0.48, -0.04)]
	for hi in range(4):
		mb.add_strut(h_base[hi], h_top[hi], 0.014, timber)
		mb.add_strut(h_base[hi].lerp(h_top[hi], 0.5), h_base[(hi + 1) % 4].lerp(h_top[(hi + 1) % 4], 0.5), 0.009, timber)
		mb.add_strut(h_base[hi], h_base[(hi + 1) % 4].lerp(h_top[(hi + 1) % 4], 0.5), 0.007, timber)
	# Backstay diagonal brace down to hoist engine house + elevated spoked winding wheel
	mb.add_strut(Vector3(0.02, 0.46, -0.07), Vector3(0.14, 0.12, -0.07), 0.012, steel_beam)
	mb.add_box(Vector3(-0.01, 0.49, -0.07), Vector3(0.11, 0.035, 0.10), steel_beam, steel_beam)
	mb.add_box(Vector3(-0.01, 0.54, -0.07), Vector3(0.022, 0.12, 0.12), Color("c49642"), Color("8e6b2d"))
	# Ore sorting tipple chute
	mb.add_strut(Vector3(-0.02, 0.24, -0.02), Vector3(-0.12, 0.14, 0.08), 0.024, Color("5c4a38"))
	meshes["bldg_mine"] = mb.commit()

	# 6b. Open Steel Lattice Oil Derrick, Walking-Beam Pumpjack & Riveted Tanks (~0.52u)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.50, 0.40, 0.24, Color("4b4844"))
	var derrick_col := Color("3b3e42")
	var d_b := [Vector3(-0.18, 0.0, -0.09), Vector3(-0.02, 0.0, -0.09), Vector3(-0.02, 0.0, 0.07), Vector3(-0.18, 0.0, 0.07)]
	var d_t := [Vector3(-0.12, 0.66, -0.03), Vector3(-0.08, 0.66, -0.03), Vector3(-0.08, 0.66, 0.01), Vector3(-0.12, 0.66, 0.01)]
	for di in range(4):
		mb.add_strut(d_b[di], d_t[di], 0.011, derrick_col)
		for lvl_t in [0.28, 0.56, 0.82]:
			var p0: Vector3 = d_b[di].lerp(d_t[di], lvl_t)
			var p1: Vector3 = d_b[(di + 1) % 4].lerp(d_t[(di + 1) % 4], lvl_t)
			mb.add_strut(p0, p1, 0.007, derrick_col)
		# Diagonal X-brace on lower bay
		mb.add_strut(d_b[di], d_b[(di + 1) % 4].lerp(d_t[(di + 1) % 4], 0.28), 0.006, derrick_col)
		mb.add_strut(d_b[di].lerp(d_t[di], 0.28), d_b[(di + 1) % 4].lerp(d_t[(di + 1) % 4], 0.56), 0.006, derrick_col)
	mb.add_box(Vector3(-0.10, 0.68, -0.01), Vector3(0.07, 0.03, 0.07), Color("a84332"), Color("863426"))
	# Walking-beam pumpjack + twin riveted steel oil tanks with conical caps & overhead pipe
	mb.add_strut(Vector3(-0.02, 0.0, 0.14), Vector3(0.02, 0.16, 0.14), 0.012, Color("4e5256"))
	mb.add_strut(Vector3(-0.06, 0.19, 0.14), Vector3(0.09, 0.13, 0.14), 0.013, Color("a84332"))
	mb.add_cyl(Vector3(0.15, 0.0, 0.07), 0.105, 0.105, 0.18, Color("939691"), 12)
	mb.add_cyl(Vector3(0.15, 0.18, 0.07), 0.108, 0.006, 0.045, Color("727672"), 12)
	mb.add_cyl(Vector3(0.15, 0.0, -0.13), 0.088, 0.088, 0.155, Color("848782"), 12)
	mb.add_cyl(Vector3(0.15, 0.155, -0.13), 0.090, 0.005, 0.04, Color("666a66"), 12)
	mb.add_strut(Vector3(-0.06, 0.12, 0.04), Vector3(0.12, 0.12, 0.06), 0.011, Color("555a5e"))
	meshes["bldg_oil"] = mb.commit()

	# 7. Pastoral Manor Farmstead, Barn, Silo, Stone Yard, Haystacks, Orchard & Smock Windmill (zero grey slab!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.46, 0.36, 0.24, Color("665d50"))
	# Red timber barn + cross-braced white gable + cylindrical stone grain silo
	mb.add_box(Vector3(-0.16, 0.09, -0.05), Vector3(0.24, 0.18, 0.18), Color("9a4636"), Color("7e3729"))
	mb.add_gable_roof(Vector3(-0.16, 0.18, -0.05), 0.27, 0.10, 0.21, Color("563b2b"), true)
	mb.add_box(Vector3(-0.16, 0.07, 0.044), Vector3(0.07, 0.09, 0.01), Color("ebe1cb"), Color("d2c6ae"), false)
	mb.add_cyl(Vector3(-0.27, 0.0, 0.04), 0.055, 0.055, 0.24, Color("c4baa8"), 10)
	mb.add_dome_smooth(Vector3(-0.27, 0.24, 0.04), 0.058, 0.055, Color("665446"), 10)
	# Half-timbered farmhouse cottage with stone chimney & warm windows
	mb.add_box(Vector3(-0.04, 0.07, 0.14), Vector3(0.18, 0.13, 0.13), Color("e6ddc9"), Color("ccc1a8"))
	mb.add_gable_roof(Vector3(-0.04, 0.135, 0.14), 0.20, 0.07, 0.15, Color("944f38"), true)
	mb.add_window_strip(Vector3(-0.04, 0.075, 0.208), 2, 0.08, 0.025, 0.032, "+z", Color("453222"), win_glow)
	mb.add_chimney(Vector3(0.02, 0.18, 0.14), 0.055, Color("847a6e"))
	# Ornate Octagonal Smock Windmill with Gallery Balcony & Conical Cap
	mb.add_cyl(Vector3(0.16, 0.0, 0.0), 0.105, 0.095, 0.10, Color("948b7e"), 8)
	mb.add_cyl(Vector3(0.16, 0.10, 0.0), 0.092, 0.058, 0.29, Color("e4dcc9"), 8)
	mb.add_cyl(Vector3(0.16, 0.12, 0.0), 0.122, 0.122, 0.018, Color("6a4f38"), 8)
	mb.add_cyl(Vector3(0.16, 0.39, 0.0), 0.072, 0.008, 0.115, Color("4f3b2e"), 8)
	# Dry-stone fence, golden haystacks & miniature orchard trees!
	mb.add_box(Vector3(0.08, 0.024, 0.20), Vector3(0.32, 0.024, 0.018), Color("948c7e"), Color("766f63"), false)
	mb.add_cyl(Vector3(0.02, 0.016, -0.14), 0.042, 0.030, 0.042, Color("c49e4d"), 6, false)
	mb.add_mini_tree(Vector3(0.24, 0.016, 0.13), 0.038, 0.092, Color("4a6a2e"))
	mb.add_mini_tree(Vector3(-0.24, 0.016, -0.14), 0.036, 0.085, Color("3f5f28"))
	meshes["bldg_farm"] = mb.commit()

	# 7b. Quilted Crop Patch Decal (~0.88u) with hedgerow border
	mb.begin()
	mb.add_box(Vector3(0.0, 0.01, 0.0), Vector3(0.88, 0.02, 0.66), Color("7a8b42"), Color("606d33"), false)
	mb.add_box(Vector3(-0.20, 0.022, -0.08), Vector3(0.34, 0.01, 0.32), Color("b8a14c"), Color("9d883c"), false)
	mb.add_box(Vector3(0.20, 0.022, 0.06), Vector3(0.32, 0.01, 0.36), Color("678038"), Color("51672b"), false)
	mb.add_box(Vector3(-0.18, 0.022, 0.18), Vector3(0.34, 0.01, 0.16), Color("8b7644"), Color("715f35"), false)
	meshes["prop_field"] = mb.commit()

	# 8. Detailed Lattice Windmill Sail Rotor (centered at hub origin)
	mb.begin()
	mb.add_cyl(Vector3(0.0, 0.0, 0.0), 0.026, 0.022, 0.03, Color("5a412e"), 8, false)
	# 4 timber spars + asymmetric cream canvas lattice panels
	mb.add_box(Vector3(0.0, 0.0, 0.0), Vector3(0.46, 0.016, 0.016), Color("624631"), Color("4a3424"), false)
	mb.add_box(Vector3(0.0, 0.0, 0.0), Vector3(0.016, 0.46, 0.016), Color("624631"), Color("4a3424"), false)
	mb.add_box(Vector3(0.13, 0.028, 0.002), Vector3(0.18, 0.042, 0.008), Color("f4ecd8"), Color("dfd4bc"), false)
	mb.add_box(Vector3(-0.13, -0.028, 0.002), Vector3(0.18, 0.042, 0.008), Color("f4ecd8"), Color("dfd4bc"), false)
	mb.add_box(Vector3(-0.028, 0.13, 0.002), Vector3(0.042, 0.18, 0.008), Color("f4ecd8"), Color("dfd4bc"), false)
	mb.add_box(Vector3(0.028, -0.13, 0.002), Vector3(0.042, 0.18, 0.008), Color("f4ecd8"), Color("dfd4bc"), false)
	meshes["fx_windmill_sail"] = mb.commit()

	# 9. Sculpted 3-Tree Boreal Spruce/Pine Cluster with Woody Trunks & Feathered Alpha-Cutout Needle Boughs (~72 tris)
	mb.begin()
	var pine_offs := [
		[Vector3(0.0, 0.0, 0.0), 1.36, Color("5a6f54"), 0.2],
		[Vector3(-0.23, 0.0, 0.16), 1.08, Color("62785a"), 1.5],
		[Vector3(0.22, 0.0, -0.15), 0.92, Color("50644c"), 2.9],
	]
	for po in pine_offs:
		var p_o: Vector3 = po[0]
		var ps_v: float = float(po[1])
		var p_tint: Color = po[2]
		var yaw0: float = float(po[3])
		var trunk_top := p_o + Vector3(0.0, 0.34 * ps_v, 0.0)
		mb.add_tapered_limb(p_o + Vector3(0.0, -0.12, 0.0), trunk_top, 0.025 * ps_v, 0.008 * ps_v, Color("443324"), 3)
		var crown_o := p_o + Vector3(0.0, 0.12 * ps_v, 0.0)
		# 2 crossed radial full-height feathered spruce bough cards + 1 pitched mid-bough umbrella card (crisp tiered gaps!)
		for ci in range(2):
			var ya := yaw0 + float(ci) * (PI * 0.5)
			var r_v := Vector3(cos(ya), 0.0, sin(ya))
			var f_v := Vector3(-sin(ya), 0.0, cos(ya))
			var u_v := (Vector3.UP + f_v * 0.08).normalized()
			mb.add_foliage_card(p_o + Vector3(0.0, 0.23 * ps_v, 0.0), r_v, u_v, 0.33 * ps_v, 0.38 * ps_v, 0, 1, crown_o, p_tint, 0.020 * ps_v)
		var ya_t := yaw0 + 0.78
		var r_t := Vector3(cos(ya_t), 0.0, sin(ya_t))
		var u_t := Vector3(-sin(ya_t) * 0.62, 0.78, cos(ya_t) * 0.62).normalized()
		mb.add_foliage_card(p_o + Vector3(0.0, 0.19 * ps_v, 0.0), r_t, u_t, 0.29 * ps_v, 0.27 * ps_v, 0, 1, crown_o, p_tint.lightened(0.05), 0.022 * ps_v)
	# Low-hugging dark-olive undergrowth shrubs/bushes nesting at pine grove base (grounds conifer clusters into dark mossy floor!)
	for si_p in range(2):
		var sp_ang := 0.55 + float(si_p) * 2.85
		var sp_pos := Vector3(cos(sp_ang) * 0.16, 0.048, sin(sp_ang) * 0.16)
		var spr_v := Vector3(-sin(sp_ang), 0.0, cos(sp_ang))
		var spu_v := Vector3(cos(sp_ang) * 0.52, 0.85, sin(sp_ang) * 0.52).normalized()
		mb.add_foliage_card(sp_pos, spr_v, spu_v, 0.26, 0.15, 0, 0, Vector3(sp_pos.x, 0.01, sp_pos.z), Color("455838"), 0.022)
	meshes["prop_pine"] = mb.commit()

	# 9-LOD1. Ultra-Lean Opaque Mid-Ground Spruce/Pine Grove (12 tris — Victoria 3 mid-zoom miniature trees!)
	mb.begin()
	for po in pine_offs:
		var p_o: Vector3 = po[0]
		var ps_v: float = float(po[1])
		var p_tint: Color = po[2]
		var yaw0: float = float(po[3])
		var p_col := Color(p_tint.r, p_tint.g, p_tint.b, 0.2) # alpha < 0.35 -> pine atlas reflectance in LOD1 shader
		mb.add_lod1_cone(p_o + Vector3(0.0, 0.01, 0.0), 0.20 * ps_v, 0.44 * ps_v, p_col, yaw0, 4)
	meshes["prop_pine_lod1"] = mb.commit()

	# 10. Sculpted 3-Tree Lush Bushy Broadleaf Cluster with Shorter Trunks, Fluffy Canopies & Low Undergrowth Shrub!
	# (Lean ~84 tris vs 128 tris — identical plush Victoria 3 miniature woodland silhouette with 34% fewer triangles!)
	mb.begin()
	var oak_offs := [
		[Vector3(0.0, 0.0, 0.0), 1.24, Color("667a4c"), 0.4, false, 2],
		[Vector3(-0.24, 0.0, 0.16), 1.02, Color("5a6f43"), 2.1, false, 2],
		[Vector3(0.23, 0.0, -0.15), 0.88, Color("728653"), 4.2, true, 1],
	]
	for oo in oak_offs:
		var o_p: Vector3 = oo[0]
		var os_v: float = float(oo[1])
		var o_tint: Color = oo[2]
		var yaw0: float = float(oo[3])
		var use_airy: bool = bool(oo[4])
		var n_forks: int = int(oo[5])
		var bark_c := Color("4a3726")
		var lean := Vector3(cos(yaw0) * 0.022 * os_v, 0.0, sin(yaw0) * 0.022 * os_v)
		var fork_p := o_p + Vector3(lean.x * 0.65, 0.108 * os_v, lean.z * 0.65)
		mb.add_tapered_limb(o_p + Vector3(0.0, -0.10, 0.0), fork_p, 0.030 * os_v, 0.018 * os_v, bark_c, 3)
		var crown_o := o_p + Vector3(lean.x, 0.135 * os_v, lean.z)
		for bi in range(n_forks):
			var ba := yaw0 + float(bi) * (TAU / float(maxi(n_forks, 2))) + 0.30 * float(bi % 2)
			var b_dir := Vector3(cos(ba), 0.0, sin(ba))
			var b_tip := fork_p + b_dir * (0.118 * os_v) + Vector3(0.0, (0.078 + 0.022 * float(bi % 2)) * os_v, 0.0)
			mb.add_tapered_limb(fork_p, b_tip, 0.016 * os_v, 0.007 * os_v, bark_c.lightened(0.06), 3)
			var card_r := Vector3(-sin(ba), 0.0, cos(ba))
			var card_u := (Vector3.UP * 0.72 + b_dir * 0.56).normalized()
			var slot_c := 1 if (use_airy and bi == 0) else 0
			mb.add_foliage_card(b_tip + Vector3(0.0, 0.016 * os_v, 0.0), card_r, card_u, 0.385 * os_v, 0.320 * os_v, slot_c, 0, crown_o, o_tint, 0.030 * os_v)
		# Broad domed crown-top foliage spray completing plush miniature canopy silhouette
		var ta := yaw0 + 1.05
		var tr_v := Vector3(cos(ta), 0.0, sin(ta))
		var tu_v := Vector3(-sin(ta) * 0.62, 0.78, cos(ta) * 0.62).normalized()
		mb.add_foliage_card(crown_o + Vector3(0.0, 0.108 * os_v, 0.0), tr_v, tu_v, 0.375 * os_v, 0.310 * os_v, 0, 0, crown_o, o_tint.lightened(0.05), 0.030 * os_v)
	# Low-hugging dark-olive undergrowth bush grounding the cluster into mossy floor
	var s_pos := Vector3(cos(1.1) * 0.12, 0.055, sin(1.1) * 0.12)
	var sr_v := Vector3(-sin(1.1), 0.0, cos(1.1))
	var su_v := Vector3(cos(1.1) * 0.55, 0.83, sin(1.1) * 0.55).normalized()
	mb.add_foliage_card(s_pos, sr_v, su_v, 0.32, 0.18, 0, 0, Vector3(s_pos.x, 0.01, s_pos.z), Color("4f6239"), 0.024)
	meshes["prop_broadleaf"] = mb.commit()

	# 10-LOD1. Ultra-Lean Opaque Mid-Ground Broadleaf Grove (24 tris — Victoria 3 mid-zoom miniature trees!)
	mb.begin()
	for oo in oak_offs:
		var o_p: Vector3 = oo[0]
		var os_v: float = float(oo[1])
		var o_tint: Color = oo[2]
		var yaw0: float = float(oo[3])
		var b_col := Color(o_tint.r, o_tint.g, o_tint.b, 0.8) # alpha >= 0.35 -> broadleaf reflectance
		mb.add_lod1_dome(o_p + Vector3(0.0, 0.01, 0.0), 0.25 * os_v, 0.33 * os_v, 0.25 * os_v, b_col, yaw0, 4)
	meshes["prop_broadleaf_lod1"] = mb.commit()

	# 10b. Graceful Subtropical / Oasis Palm Grove with Slender Leaning Trunks & Refined Feathered Fronds (~66 tris)
	mb.begin()
	var palm_offs := [
		[Vector3(-0.04, 0.0, 0.04), 1.15, 0.35],
		[Vector3(0.20, 0.0, -0.13), 0.94, 2.35],
		[Vector3(-0.18, 0.0, -0.16), 0.82, 4.45],
	]
	for pm_o_row in palm_offs:
		var pm_o: Vector3 = pm_o_row[0]
		var pm_s: float = float(pm_o_row[1])
		var lean_a: float = float(pm_o_row[2])
		var lean_d := Vector3(cos(lean_a), 0.0, sin(lean_a)) * (0.052 * pm_s)
		var crown_c := pm_o + Vector3(lean_d.x, 0.24 * pm_s, lean_d.z)
		mb.add_tapered_limb(pm_o + Vector3(0.0, -0.12, 0.0), crown_c, 0.023 * pm_s, 0.010 * pm_s, Color("5f4934"), 3)
		var p_origin := crown_c - Vector3(0.0, 0.07 * pm_s, 0.0)
		for fi in range(4):
			var fyaw := lean_a + float(fi) * (TAU / 4.0)
			var fdir := Vector3(cos(fyaw), 0.0, sin(fyaw))
			var fr_v := Vector3(-sin(fyaw), 0.0, cos(fyaw))
			var fu_v := (fdir * 0.90 + Vector3.UP * (0.36 if fi % 2 == 0 else 0.16)).normalized()
			var f_center := crown_c + fdir * (0.095 * pm_s) + Vector3(0.0, (0.024 if fi % 2 == 0 else 0.006) * pm_s, 0.0)
			mb.add_foliage_card(f_center, fr_v, fu_v, 0.145 * pm_s, 0.215 * pm_s, 1, 1, p_origin, Color("5e7246") if fi % 2 == 0 else Color("6a7e4f"), 0.018 * pm_s)
	meshes["prop_palm"] = mb.commit()

	# 10b-LOD1. Ultra-Lean Opaque Mid-Ground Palm Grove (24 tris)
	mb.begin()
	for pm_o_row in palm_offs:
		var pm_o: Vector3 = pm_o_row[0]
		var pm_s: float = float(pm_o_row[1])
		var lean_a: float = float(pm_o_row[2])
		var p_col := Color("627649")
		p_col.a = 0.8
		mb.add_lod1_dome(pm_o + Vector3(0.0, 0.04 * pm_s, 0.0), 0.23 * pm_s, 0.29 * pm_s, 0.23 * pm_s, p_col, lean_a, 4)
	meshes["prop_palm_lod1"] = mb.commit()

	# 10c. 3D Low-Profile Stratified Alpine Bedrock Ledge (crisp angular facets — fast & sharp!)
	mb.begin()
	var rock_col := Color("88857d")
	mb.add_rock_crag_mass(Vector3(0.0, 0.0, 0.0), 0.62, 0.30, 0.48, rock_col, 1.37, 6, 0.07)
	mb.add_rock_crag_mass(Vector3(-0.36, -0.05, 0.14), 0.42, 0.22, 0.34, rock_col.darkened(0.06), 4.19, 6, 0.06)
	mb.add_rock_crag_mass(Vector3(0.34, -0.06, -0.14), 0.38, 0.20, 0.30, rock_col.lightened(0.03), 7.83, 5, 0.06)
	meshes["prop_alpine_crag"] = mb.commit()

	# 10d. 3D Wide Stratified Escarpment Shelf (low stepped cliff terrace for steep flanks & fjords!)
	mb.begin()
	mb.add_rock_crag_mass(Vector3(0.0, -0.02, -0.04), 0.72, 0.28, 0.38, rock_col, 2.71, 6, 0.10)
	mb.add_rock_crag_mass(Vector3(-0.42, -0.06, 0.06), 0.44, 0.22, 0.30, rock_col.darkened(0.05), 5.63, 6, 0.08)
	mb.add_rock_crag_mass(Vector3(0.40, -0.08, 0.06), 0.40, 0.20, 0.28, rock_col.darkened(0.03), 8.42, 5, 0.08)
	meshes["prop_cliff_slab"] = mb.commit()

	# 10e. 3D Fine Foothill Scree & Talus Boulder Cluster
	mb.begin()
	mb.add_rock_crag_mass(Vector3(0.0, -0.02, 0.0), 0.28, 0.16, 0.24, rock_col, 3.14, 5, 0.05)
	mb.add_rock_crag_mass(Vector3(0.24, -0.04, 0.14), 0.20, 0.12, 0.18, rock_col.darkened(0.06), 6.28, 5, 0.04)
	mb.add_rock_crag_mass(Vector3(-0.22, -0.05, -0.12), 0.18, 0.11, 0.16, rock_col.lightened(0.04), 9.11, 5, 0.04)
	meshes["prop_hill_boulder"] = mb.commit()

	# 11. Grand 19th-Century Sculpted Stone Harbor: Granite Quay, Breakwater Mole, Twin Timber Piers, Customs House, Lighthouse, Steam Crane & Twin-Mast Barque
	mb.begin()
	mb.add_foundation(Vector3(0.0, 0.0, -0.11), 0.62, 0.32, 0.34, Color("615b52"))
	# Cut-stone waterfront quay apron with pale granite coping curb + stepped granite breakwater mole with sea-beacon
	mb.add_box(Vector3(0.0, 0.042, -0.11), Vector3(0.62, 0.084, 0.30), Color("a79f90"), Color("787064"))
	mb.add_box(Vector3(-0.26, 0.038, 0.26), Vector3(0.10, 0.076, 0.56), Color("968e81"), Color("6c655a"))
	mb.add_foundation(Vector3(-0.26, 0.0, 0.26), 0.10, 0.56, 0.30, Color("58524a"))
	mb.add_cyl(Vector3(-0.26, 0.076, 0.52), 0.042, 0.034, 0.095, Color("9e9587"), 8)
	mb.add_cyl(Vector3(-0.26, 0.170, 0.52), 0.022, 0.022, 0.028, Color("f2d77e"), 6, false)
	# Twin slender timber finger piers supported on wooden pilings (replaces chunky brown block!)
	for px_j in [-0.04, 0.16]:
		mb.add_box(Vector3(px_j, 0.042, 0.26), Vector3(0.115, 0.032, 0.50), Color("8b7256"), Color("6c5740"))
		for pz_p in [0.06, 0.22, 0.38, 0.48]:
			mb.add_cyl(Vector3(px_j - 0.042, -0.32, pz_p), 0.014, 0.012, 0.36, Color("4c3c2d"), 5, false)
			mb.add_cyl(Vector3(px_j + 0.042, -0.32, pz_p), 0.014, 0.012, 0.36, Color("4c3c2d"), 5, false)
	# Sleek Twin-Masted Coastal Clipper / Barque docked in the open slip (+x side of main pier)
	mb.add_box(Vector3(0.30, 0.028, 0.30), Vector3(0.082, 0.046, 0.26), Color("4b3425"), Color("342319"))
	mb.add_pyramid(Vector3(0.30, 0.018, 0.46), 0.080, 0.052, 0.09, Color("422d20"))
	mb.add_cyl(Vector3(0.30, 0.050, 0.36), 0.006, 0.004, 0.20, Color("6e5036"), 5, false)
	mb.add_cyl(Vector3(0.30, 0.050, 0.24), 0.006, 0.004, 0.17, Color("6e5036"), 5, false)
	mb.add_box(Vector3(0.30, 0.155, 0.36), Vector3(0.095, 0.085, 0.012), Color("d4cbb8"), Color("b8ae9a"), false)
	mb.add_box(Vector3(0.30, 0.135, 0.24), Vector3(0.082, 0.072, 0.012), Color("cec4b0"), Color("b2a896"), false)
	# Brick Customs Warehouse with slate mansard roof, clock cupola & arched cargo doors
	mb.add_box(Vector3(-0.08, 0.155, -0.12), Vector3(0.32, 0.155, 0.22), Color("9c634f"), Color("804f3f"))
	mb.add_mansard_roof(Vector3(-0.08, 0.232, -0.12), 0.338, 0.074, 0.238, Color("37424c"), Color("4c5964"))
	mb.add_cyl(Vector3(-0.08, 0.306, -0.12), 0.032, 0.028, 0.042, Color("d4cab6"), 8)
	mb.add_dome_smooth(Vector3(-0.08, 0.348, -0.12), 0.034, 0.035, copper_patina, 8)
	mb.add_window_strip(Vector3(-0.08, 0.165, -0.006), 4, 0.22, 0.026, 0.042, "+z", win_frame, win_glow)
	# Weathered Red-and-Stone Striped Harbor Cape Lighthouse
	var lhx := 0.20
	var lhz := -0.08
	mb.add_cyl(Vector3(lhx, 0.084, lhz), 0.062, 0.052, 0.11, Color("b4ac9d"), 10)
	mb.add_cyl(Vector3(lhx, 0.194, lhz), 0.052, 0.044, 0.10, Color("7d2c23"), 10)
	mb.add_cyl(Vector3(lhx, 0.294, lhz), 0.044, 0.038, 0.09, Color("aea697"), 10)
	mb.add_cyl(Vector3(lhx, 0.384, lhz), 0.050, 0.050, 0.018, Color("31363c"), 10)
	mb.add_cyl(Vector3(lhx, 0.402, lhz), 0.032, 0.032, 0.050, Color("f0d780"), 8, false)
	mb.add_dome_smooth(Vector3(lhx, 0.452, lhz), 0.036, 0.040, Color("732921"), 8)
	# Iron Steam Gantry Crane on main finger pier + stacked cargo crates & cotton bales
	mb.add_strut(Vector3(0.13, 0.058, 0.24), Vector3(0.16, 0.30, 0.28), 0.011, Color("383634"))
	mb.add_strut(Vector3(0.19, 0.058, 0.24), Vector3(0.16, 0.30, 0.28), 0.011, Color("383634"))
	mb.add_strut(Vector3(0.16, 0.058, 0.32), Vector3(0.16, 0.30, 0.28), 0.011, Color("383634"))
	mb.add_strut(Vector3(0.16, 0.29, 0.28), Vector3(0.24, 0.38, 0.44), 0.011, Color("4c443c"))
	mb.add_strut(Vector3(0.24, 0.38, 0.44), Vector3(0.24, 0.20, 0.44), 0.005, Color("2d2926"))
	mb.add_box(Vector3(-0.04, 0.080, 0.20), Vector3(0.072, 0.048, 0.068), Color("b68a54"), Color("926d3f"))
	mb.add_box(Vector3(-0.04, 0.076, 0.31), Vector3(0.062, 0.040, 0.062), Color("c4ba9e"), Color("a49a7f"))
	mb.add_box(Vector3(-0.04, 0.074, 0.41), Vector3(0.058, 0.036, 0.058), Color("9d7446"), Color("7d5b35"))
	meshes["bldg_port"] = mb.commit()

	# 11b. Vauban Star-Bastion Fortress & Garrison Barracks (~0.62u)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.56, 0.56, 0.28, Color("6e675a"))
	var fort_stone := Color("b4aa97")
	var fort_wall := Color("928876")
	# Outer angled star-bastion masonry ramparts (2 rotated squares forming an 8-point Vauban star)
	mb.add_box(Vector3(0.0, 0.06, 0.0), Vector3(0.50, 0.12, 0.50), fort_stone, fort_wall)
	mb.add_cyl(Vector3(0.0, 0.0, 0.0), 0.36, 0.32, 0.12, fort_wall, 8)
	# 4 Corner Bastion Turrets
	for fx_b in [-0.23, 0.23]:
		for fz_b in [-0.23, 0.23]:
			mb.add_cyl(Vector3(fx_b, 0.0, fz_b), 0.068, 0.058, 0.18, fort_stone, 8)
			mb.add_cyl(Vector3(fx_b, 0.18, fz_b), 0.064, 0.006, 0.065, Color("48525c"), 8)
	# Central Stone Command Keep & Twin Red-Tiled Barracks Wings
	mb.add_box(Vector3(0.0, 0.17, -0.06), Vector3(0.22, 0.16, 0.18), Color("d4cab7"), Color("b2a692"))
	mb.add_gable_roof(Vector3(0.0, 0.25, -0.06), 0.24, 0.075, 0.20, Color("8e3b2e"), true)
	mb.add_box(Vector3(0.0, 0.145, 0.12), Vector3(0.28, 0.10, 0.10), Color("cec3af"), Color("aba08c"))
	mb.add_gable_roof(Vector3(0.0, 0.195, 0.12), 0.30, 0.055, 0.12, Color("8e3b2e"), true)
	# Flagstaff with Crimson Garrison Banner
	mb.add_cyl(Vector3(0.0, 0.32, -0.06), 0.007, 0.004, 0.18, Color("dcd2bc"), 6, false)
	mb.add_box(Vector3(0.045, 0.45, -0.06), Vector3(0.085, 0.05, 0.01), Color("b82c24"), Color("94201a"), false)
	meshes["bldg_fort"] = mb.commit()

	# 11c. Neoclassical Domed University & Parliament Academy (~0.68u)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.68, 0.46, 0.26, Color("726a5d"))
	mb.add_box(Vector3(0.0, 0.025, 0.0), Vector3(0.68, 0.05, 0.46), Color("c8bfae"), Color("a49b89"))
	# Central Rotunda Hall + Symmetrical Library Wings
	mb.add_box(Vector3(0.0, 0.16, 0.0), Vector3(0.60, 0.22, 0.26), marble_top, marble_wall)
	mb.add_mansard_roof(Vector3(-0.20, 0.27, 0.0), 0.21, 0.065, 0.27, Color("3c4956"), Color("556472"))
	mb.add_mansard_roof(Vector3(0.20, 0.27, 0.0), 0.21, 0.065, 0.27, Color("3c4956"), Color("556472"))
	# Grand 6-Column Classical Front Portico + Pediment
	mb.add_colonnade(Vector3(-0.11, 0.05, 0.18), Vector3(0.11, 0.05, 0.18), 6, 0.012, 0.20, marble_top)
	mb.add_box(Vector3(0.0, 0.26, 0.16), Vector3(0.26, 0.022, 0.08), marble_top, marble_wall)
	mb.add_gable_roof(Vector3(0.0, 0.27, 0.16), 0.26, 0.065, 0.08, Color("d9ceb8"), false)
	mb.add_window_strip(Vector3(-0.20, 0.16, 0.135), 3, 0.13, 0.026, 0.068, "+z", win_frame, win_glow)
	mb.add_window_strip(Vector3(0.20, 0.16, 0.135), 3, 0.13, 0.026, 0.068, "+z", win_frame, win_glow)
	# Ribbed Copper-Patina Rotunda Dome + Gilded Cupola
	mb.add_cyl(Vector3(0.0, 0.27, 0.0), 0.125, 0.118, 0.10, Color("e6decb"), 12)
	mb.add_dome_smooth(Vector3(0.0, 0.37, 0.0), 0.12, 0.13, copper_patina, 12)
	mb.add_cyl(Vector3(0.0, 0.50, 0.0), 0.026, 0.016, 0.055, gold_trim, 8)
	meshes["bldg_university"] = mb.commit()

	# 11d. Timber Sawmill & Stacked Log Yard (for logging camps, ~0.52u)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.50, 0.38, 0.22, Color("5a4d3f"))
	mb.add_box(Vector3(-0.08, 0.10, -0.04), Vector3(0.28, 0.17, 0.22), Color("9a6f46"), Color("785434"))
	mb.add_gable_roof(Vector3(-0.08, 0.185, -0.04), 0.32, 0.095, 0.26, Color("543d2b"), true)
	mb.add_window_strip(Vector3(-0.08, 0.10, 0.075), 3, 0.18, 0.028, 0.036, "+z", Color("342519"), win_glow)
	mb.add_cyl(Vector3(-0.20, 0.04, -0.14), 0.024, 0.016, 0.32, Color("484440"), 8)
	# Stacked freshly sawn pine logs & lumber yard planks
	for li in range(3):
		var lz := -0.04 + float(li) * 0.055
		mb.add_box(Vector3(0.14, 0.035, lz), Vector3(0.16, 0.042, 0.042), Color("7d5634"), Color("634227"))
	mb.add_box(Vector3(0.14, 0.078, 0.015), Vector3(0.16, 0.040, 0.095), Color("a87e4f"), Color("86613b"))
	mb.add_box(Vector3(-0.06, 0.035, 0.14), Vector3(0.20, 0.045, 0.08), Color("c49f6c"), Color("9e7d50"))
	meshes["bldg_sawmill"] = mb.commit()

	# 11e. Early 20th-Century Art Deco Stepped Skyscraper Tower (for skyscraper buildings, ~0.46u)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.44, 0.44, 0.28, Color("585550"))
	var sky_stone := Color("dfd8c9")
	var sky_wall := Color("beb6a6")
	mb.add_box(Vector3(0.0, 0.18, 0.0), Vector3(0.40, 0.36, 0.40), sky_stone, sky_wall)
	mb.add_box(Vector3(0.0, 0.50, 0.0), Vector3(0.30, 0.34, 0.30), Color("e8e2d4"), Color("c8c0b0"))
	mb.add_box(Vector3(0.0, 0.80, 0.0), Vector3(0.20, 0.30, 0.20), Color("f0eadc"), Color("d2cab9"))
	mb.add_pyramid(Vector3(0.0, 0.95, 0.0), 0.19, 0.14, 0.19, gold_trim)
	mb.add_cyl(Vector3(0.0, 1.08, 0.0), 0.014, 0.004, 0.16, gold_trim, 8, false)
	for wy_s in [0.14, 0.26, 0.44, 0.58, 0.76, 0.88]:
		var sp_w := 0.28 if wy_s < 0.35 else (0.20 if wy_s < 0.65 else 0.12)
		var off_z := 0.204 if wy_s < 0.35 else (0.154 if wy_s < 0.65 else 0.104)
		var cnt_w := 4 if wy_s < 0.35 else (3 if wy_s < 0.65 else 2)
		mb.add_window_strip(Vector3(0.0, wy_s, off_z), cnt_w, sp_w, 0.028, 0.048, "+z", win_frame, win_glow)
		mb.add_window_strip(Vector3(0.0, wy_s, -off_z), cnt_w, sp_w, 0.028, 0.048, "-z", win_frame, win_warm)
	meshes["bldg_skyscraper"] = mb.commit()

	# ── ICONIC HISTORIC WORLD LANDMARKS ──
	# L1. London: Palace of Westminster & Big Ben Clock Tower
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.82, 0.44, 0.28, Color("666057"))
	var goth_top := Color("e2d2b0")
	var goth_wall := Color("c6b189")
	mb.add_box(Vector3(0.0, 0.03, 0.0), Vector3(0.82, 0.06, 0.44), Color("888278"), Color("6c675e"))
	# Neo-Gothic Parliament Palace Wing
	mb.add_box(Vector3(-0.12, 0.18, 0.0), Vector3(0.54, 0.24, 0.28), goth_top, goth_wall)
	mb.add_gable_roof(Vector3(-0.12, 0.30, 0.0), 0.56, 0.09, 0.30, Color("44525a"), true)
	mb.add_window_strip(Vector3(-0.12, 0.18, 0.145), 6, 0.44, 0.032, 0.095, "+z", Color("3c3226"), win_glow)
	mb.add_window_strip(Vector3(-0.12, 0.18, -0.145), 6, 0.44, 0.032, 0.095, "-z", Color("3c3226"), win_warm)
	# Victoria Tower on Left
	mb.add_box(Vector3(-0.34, 0.32, 0.0), Vector3(0.16, 0.52, 0.16), goth_top, goth_wall)
	mb.add_pyramid(Vector3(-0.34, 0.58, 0.0), 0.15, 0.10, 0.15, Color("44525a"))
	# Iconic Big Ben (Elizabeth Tower) on Right with 4 Glowing Clock Faces & Steep Gothic Spire
	var bbx := 0.26
	mb.add_box(Vector3(bbx, 0.40, 0.0), Vector3(0.165, 0.74, 0.165), goth_top, goth_wall)
	mb.add_box(Vector3(bbx, 0.78, 0.0), Vector3(0.19, 0.14, 0.19), Color("ebdcb8"), Color("cfb98a"))
	# 4 Glowing Illuminated Clock Faces
	mb.add_box(Vector3(bbx, 0.78, 0.098), Vector3(0.11, 0.11, 0.008), Color("fff7dc"), gold_trim, false)
	mb.add_box(Vector3(bbx, 0.78, -0.098), Vector3(0.11, 0.11, 0.008), Color("fff7dc"), gold_trim, false)
	mb.add_box(Vector3(bbx + 0.098, 0.78, 0.0), Vector3(0.008, 0.11, 0.11), Color("fff7dc"), gold_trim, false)
	mb.add_box(Vector3(bbx - 0.098, 0.78, 0.0), Vector3(0.008, 0.11, 0.11), Color("fff7dc"), gold_trim, false)
	mb.add_pyramid(Vector3(bbx, 0.85, 0.0), 0.185, 0.28, 0.185, Color("37424a"))
	mb.add_cyl(Vector3(bbx, 1.12, 0.0), 0.008, 0.002, 0.08, gold_trim, 6, false)
	meshes["landmark_big_ben"] = mb.commit()

	# L2. Paris: Open-Truss Iron Eiffel Tower
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.62, 0.62, 0.26, Color("68635a"))
	var eif_iron := Color("6e5d52")
	var eif_dark := Color("4e423a")
	mb.add_box(Vector3(0.0, 0.02, 0.0), Vector3(0.62, 0.04, 0.62), Color("888276"), Color("6c665c"))
	var e0 := [Vector3(-0.24, 0.04, -0.24), Vector3(0.24, 0.04, -0.24), Vector3(0.24, 0.04, 0.24), Vector3(-0.24, 0.04, 0.24)]
	var e1 := [Vector3(-0.15, 0.32, -0.15), Vector3(0.15, 0.32, -0.15), Vector3(0.15, 0.32, 0.15), Vector3(-0.15, 0.32, 0.15)]
	var e2 := [Vector3(-0.085, 0.62, -0.085), Vector3(0.085, 0.62, -0.085), Vector3(0.085, 0.62, 0.085), Vector3(-0.085, 0.62, 0.085)]
	var e3 := [Vector3(-0.022, 1.24, -0.022), Vector3(0.022, 1.24, -0.022), Vector3(0.022, 1.24, 0.022), Vector3(-0.022, 1.24, 0.022)]
	for ei in range(4):
		var en := (ei + 1) % 4
		mb.add_strut(e0[ei], e1[ei], 0.028, eif_iron)
		mb.add_strut(e1[ei], e2[ei], 0.020, eif_iron)
		mb.add_strut(e2[ei], e3[ei], 0.013, eif_iron)
		mb.add_strut(e0[ei].lerp(e1[ei], 0.55), e0[en].lerp(e1[en], 0.55), 0.012, eif_dark)
		mb.add_strut(e1[ei], e2[en], 0.008, eif_dark)
		mb.add_strut(e2[ei], e2[en].lerp(e3[en], 0.5), 0.007, eif_dark)
	# 1st & 2nd Observation Decks + Lantern Pinnacle
	mb.add_box(Vector3(0.0, 0.33, 0.0), Vector3(0.35, 0.045, 0.35), Color("7d6b5e"), eif_dark)
	mb.add_box(Vector3(0.0, 0.63, 0.0), Vector3(0.21, 0.04, 0.21), Color("7d6b5e"), eif_dark)
	mb.add_box(Vector3(0.0, 1.24, 0.0), Vector3(0.08, 0.055, 0.08), gold_trim, eif_dark)
	mb.add_cyl(Vector3(0.0, 1.27, 0.0), 0.016, 0.003, 0.14, gold_trim, 8, false)
	meshes["landmark_eiffel"] = mb.commit()

	# L3. Beijing: Forbidden City Hall of Supreme Harmony (太和殿)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.96, 0.68, 0.28, Color("847e73"))
	# Grand 3-Tier White Marble Sumeru Terrace (三层汉白玉须弥座) + Imperial Ramp
	mb.add_box(Vector3(0.0, 0.03, 0.0), Vector3(0.96, 0.06, 0.68), Color("ece7dc"), Color("c8c1b4"))
	mb.add_box(Vector3(0.0, 0.085, 0.0), Vector3(0.84, 0.05, 0.56), Color("f2ede3"), Color("d2cbc0"))
	mb.add_box(Vector3(0.0, 0.135, 0.0), Vector3(0.72, 0.05, 0.44), Color("f7f3ea"), Color("dbd5c9"))
	mb.add_box(Vector3(0.0, 0.08, 0.32), Vector3(0.28, 0.14, 0.12), Color("efeae0"), Color("cbc4b8"))
	# Crimson Imperial Hall with 8 Vermilion Pillars
	mb.add_box(Vector3(0.0, 0.27, 0.0), Vector3(0.60, 0.22, 0.32), Color("b82c22"), Color("8e2018"))
	mb.add_colonnade(Vector3(-0.27, 0.16, 0.175), Vector3(0.27, 0.16, 0.175), 8, 0.013, 0.22, Color("cf3428"))
	mb.add_window_strip(Vector3(0.0, 0.25, 0.165), 6, 0.46, 0.032, 0.055, "+z", Color("5e1a14"), win_glow)
	# Majestic Double-Eave Imperial Golden Glazed Tile Roof (重檐庑殿顶琉璃瓦)
	mb.add_pagoda_roof(Vector3(0.0, 0.37, 0.0), 0.74, 0.13, 0.44, Color("dda62c"), Color("f6d463"))
	mb.add_box(Vector3(0.0, 0.505, 0.0), Vector3(0.42, 0.08, 0.22), Color("a8281e"), Color("801d15"))
	mb.add_pagoda_roof(Vector3(0.0, 0.57, 0.0), 0.58, 0.16, 0.34, Color("e8b535"), Color("ffe27a"))
	meshes["landmark_forbidden_city"] = mb.commit()

	# L4. New York: Statue of Liberty on Fort Wood Star Pedestal
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.56, 0.56, 0.26, Color("666058"))
	var verdigris := Color("5ba895")
	mb.add_cyl(Vector3(0.0, 0.0, 0.0), 0.32, 0.28, 0.10, Color("8b8378"), 10)
	mb.add_box(Vector3(0.0, 0.16, 0.0), Vector3(0.28, 0.18, 0.28), Color("d8ceba"), Color("b8ad98"))
	mb.add_box(Vector3(0.0, 0.36, 0.0), Vector3(0.20, 0.24, 0.20), Color("e4dac6"), Color("c4b9a3"))
	mb.add_box(Vector3(0.0, 0.49, 0.0), Vector3(0.23, 0.03, 0.23), Color("ebe2cf"), Color("c8bda7"))
	# Robed Copper Lady Liberty + Spiked Crown + Raised Golden Torch
	mb.add_cyl(Vector3(0.0, 0.50, 0.0), 0.088, 0.058, 0.36, verdigris, 10)
	mb.add_dome_smooth(Vector3(0.0, 0.86, 0.0), 0.048, 0.075, verdigris.lightened(0.08), 10)
	mb.add_strut(Vector3(0.04, 0.78, 0.0), Vector3(0.08, 1.04, 0.02), 0.016, verdigris)
	mb.add_cyl(Vector3(0.08, 1.04, 0.02), 0.024, 0.028, 0.035, gold_trim, 8, false)
	mb.add_dome_smooth(Vector3(0.08, 1.07, 0.02), 0.022, 0.055, Color("ffcf52"), 8)
	meshes["landmark_statue_liberty"] = mb.commit()

	# L5. Moscow: Kremlin Red Wall & St. Basil's Cathedral
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.76, 0.60, 0.28, Color("726b60"))
	mb.add_box(Vector3(0.0, 0.03, 0.0), Vector3(0.76, 0.06, 0.60), Color("9a9184"), Color("7a7165"))
	mb.add_box(Vector3(0.0, 0.14, -0.02), Vector3(0.46, 0.18, 0.38), Color("b84434"), Color("923326"))
	# Central Tent Spire + Gold Crown
	mb.add_cyl(Vector3(0.0, 0.23, -0.02), 0.11, 0.09, 0.22, Color("f0e8d8"), 8)
	mb.add_cyl(Vector3(0.0, 0.45, -0.02), 0.095, 0.015, 0.24, Color("3c7a52"), 8)
	mb.add_onion_dome(Vector3(0.0, 0.68, -0.02), 0.055, 0.11, gold_trim, 10)
	# 4 Colorful Ribbed Onion Domes of St. Basil's
	var basil_cols := [Color("c6382b"), Color("2e6f95"), Color("d8a436"), Color("38805a")]
	var basil_pos := [Vector3(-0.17, 0.23, 0.12), Vector3(0.17, 0.23, 0.12), Vector3(-0.17, 0.23, -0.16), Vector3(0.17, 0.23, -0.16)]
	for bi_k in range(4):
		var bp: Vector3 = basil_pos[bi_k]
		mb.add_cyl(bp, 0.068, 0.062, 0.16, Color("ede5d4"), 8)
		mb.add_onion_dome(bp + Vector3(0.0, 0.16, 0.0), 0.075, 0.16, basil_cols[bi_k], 10)
	meshes["landmark_kremlin"] = mb.commit()

	# L6. Giza Plateau: Great Pyramids of Khufu, Khafre, Menkaure & Sphinx Causeway (Cairo / Lower Egypt!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 1.05, 0.85, 0.24, Color("c4a876"))
	mb.add_box(Vector3(0.0, 0.015, 0.0), Vector3(1.06, 0.03, 0.86), Color("d6ba86"), Color("b99c6b"), false)
	# Great Pyramid of Khufu
	mb.add_pyramid(Vector3(-0.22, 0.025, -0.14), 0.44, 0.34, 0.44, Color("e4c995"))
	# Pyramid of Khafre with pale polished Tura limestone apex cap
	mb.add_pyramid(Vector3(0.18, 0.025, 0.08), 0.38, 0.31, 0.38, Color("dcc08b"))
	mb.add_pyramid(Vector3(0.18, 0.245, 0.08), 0.11, 0.092, 0.11, Color("f3e8cf"))
	# Pyramid of Menkaure + Sphinx monument along causeway
	mb.add_pyramid(Vector3(0.38, 0.025, 0.26), 0.22, 0.17, 0.22, Color("d4b681"))
	mb.add_box(Vector3(0.02, 0.05, 0.28), Vector3(0.20, 0.06, 0.065), Color("d9be8c"), Color("bda170"))
	mb.add_box(Vector3(-0.06, 0.095, 0.28), Vector3(0.075, 0.065, 0.065), Color("e2c896"), Color("c4a878"))
	meshes["landmark_pyramids"] = mb.commit()

	# L7. Great Wall of China Segment + Crenelated Stone Beacon Watchtower (1.0u along +Z, draped along Yanshan ridge!)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.24, 1.06, 0.34, Color("6c6860"))
	# Tapered grey-stone curtain wall rampart with crenelated battlements along both edges
	mb.add_box(Vector3(0.0, 0.10, 0.0), Vector3(0.18, 0.20, 1.04), Color("9d9688"), Color("827b6f"))
	for mr_i in range(4):
		var mz_w := -0.36 + float(mr_i) * 0.24
		mb.add_box(Vector3(-0.075, 0.22, mz_w), Vector3(0.035, 0.05, 0.11), Color("aba495"), Color("8b8478"))
		mb.add_box(Vector3(0.075, 0.22, mz_w), Vector3(0.035, 0.05, 0.11), Color("aba495"), Color("8b8478"))
	# Square fortified stone beacon watchtower (烽火台) centered on the rampart
	mb.add_box(Vector3(0.0, 0.18, 0.0), Vector3(0.30, 0.36, 0.30), Color("a69e8f"), Color("867f72"))
	mb.add_box(Vector3(0.0, 0.375, 0.0), Vector3(0.32, 0.04, 0.32), Color("b5ad9e"), Color("90887b"))
	mb.add_pagoda_roof(Vector3(0.0, 0.39, 0.0), 0.26, 0.075, 0.26, Color("48525a"), Color("b89852"))
	meshes["landmark_great_wall"] = mb.commit()

	# L8. Rome: Flavian Amphitheatre (Colosseum)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.78, 0.66, 0.26, Color("7c7364"))
	mb.add_cyl(Vector3(0.0, 0.0, 0.0), 0.38, 0.36, 0.05, Color("b4a894"), 16)
	mb.add_cyl(Vector3(0.0, 0.05, 0.0), 0.34, 0.33, 0.22, Color("dfd1b4"), 16)
	# Dark inner arena bowl + arched gallery shadow band + iconic higher stepped north outer wall
	mb.add_cyl(Vector3(0.0, 0.265, 0.0), 0.26, 0.26, 0.015, Color("8b7960"), 16, false)
	mb.add_cyl(Vector3(0.0, 0.15, 0.0), 0.346, 0.346, 0.025, Color("8d7f68"), 16, false)
	mb.add_box(Vector3(0.0, 0.29, -0.24), Vector3(0.42, 0.14, 0.12), Color("e6d8bc"), Color("cab999"))
	mb.add_box(Vector3(-0.22, 0.27, -0.14), Vector3(0.14, 0.10, 0.18), Color("dfd0b3"), Color("c4b393"))
	mb.add_box(Vector3(0.22, 0.27, -0.14), Vector3(0.14, 0.10, 0.18), Color("dfd0b3"), Color("c4b393"))
	meshes["landmark_colosseum"] = mb.commit()

	# L9. Athens: Acropolis & Marble Doric Parthenon Temple
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.78, 0.56, 0.28, Color("887f6e"))
	mb.add_cyl(Vector3(0.0, 0.0, 0.0), 0.42, 0.34, 0.14, Color("a59a86"), 10)
	mb.add_box(Vector3(0.0, 0.16, 0.0), Vector3(0.52, 0.045, 0.28), marble_top, marble_wall)
	mb.add_box(Vector3(0.0, 0.25, 0.0), Vector3(0.36, 0.14, 0.15), Color("e7deca"), Color("cec3aa"))
	mb.add_colonnade(Vector3(-0.22, 0.18, 0.115), Vector3(0.22, 0.18, 0.115), 7, 0.012, 0.16, marble_top)
	mb.add_colonnade(Vector3(-0.22, 0.18, -0.115), Vector3(0.22, 0.18, -0.115), 7, 0.012, 0.16, marble_top)
	mb.add_box(Vector3(0.0, 0.345, 0.0), Vector3(0.48, 0.025, 0.25), marble_top, marble_wall)
	mb.add_gable_roof(Vector3(0.0, 0.355, 0.0), 0.48, 0.075, 0.25, Color("dfd5be"), true)
	meshes["landmark_parthenon"] = mb.commit()

	# 11f. Lean UV-Mapped Terrain-Hugging Variable-Width Dirt & Wagon-Rut Road Decal (2x4 grid = 16 tris, 6x faster!)
	mb.begin()
	var rd_nx := 2
	var rd_nz := 4
	var rd_half_w := 0.34
	var rd_half_l := 0.58
	for zi in range(rd_nz):
		var tz0 := float(zi) / float(rd_nz)
		var tz1 := float(zi + 1) / float(rd_nz)
		var z0 := lerpf(-rd_half_l, rd_half_l, tz0)
		var z1 := lerpf(-rd_half_l, rd_half_l, tz1)
		var ef0 := clampf(minf(tz0, 1.0 - tz0) * 6.5, 0.0, 1.0)
		var ef1 := clampf(minf(tz1, 1.0 - tz1) * 6.5, 0.0, 1.0)
		var c0 := Color(ef0, 1.0, 1.0, 1.0)
		var c1 := Color(ef1, 1.0, 1.0, 1.0)
		for xi in range(rd_nx):
			var tx0 := float(xi) / float(rd_nx)
			var tx1 := float(xi + 1) / float(rd_nx)
			var x0 := lerpf(-rd_half_w, rd_half_w, tx0)
			var x1 := lerpf(-rd_half_w, rd_half_w, tx1)
			var p00 := Vector3(x0, 0.0, z0)
			var p10 := Vector3(x1, 0.0, z0)
			var p11 := Vector3(x1, 0.0, z1)
			var p01 := Vector3(x0, 0.0, z1)
			var uv00 := Vector2(tx0, tz0)
			var uv10 := Vector2(tx1, tz0)
			var uv11 := Vector2(tx1, tz1)
			var uv01 := Vector2(tx0, tz1)
			var cq := c0.lerp(c1, 0.5)
			mb.push_quad_uv_n(p00, p10, p11, p01, uv00, uv10, uv11, uv01, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, cq)
	meshes["infra_road"] = mb.commit()

	# 11f-2. Subdivided Terrain-Hugging Trampled-Earth Plaza Decal (town entrances, crossroads, bridgeheads & harbor yards!)
	mb.begin()
	var nd_n := 6
	for zi in range(nd_n):
		var tz0 := float(zi) / float(nd_n)
		var tz1 := float(zi + 1) / float(nd_n)
		var z0 := lerpf(-0.5, 0.5, tz0)
		var z1 := lerpf(-0.5, 0.5, tz1)
		for xi in range(nd_n):
			var tx0 := float(xi) / float(nd_n)
			var tx1 := float(xi + 1) / float(nd_n)
			var x0 := lerpf(-0.5, 0.5, tx0)
			var x1 := lerpf(-0.5, 0.5, tx1)
			mb.push_quad_uv_n(
				Vector3(x0, 0.0, z0), Vector3(x1, 0.0, z0), Vector3(x1, 0.0, z1), Vector3(x0, 0.0, z1),
				Vector2(tx0, tz0), Vector2(tx1, tz0), Vector2(tx1, tz1), Vector2(tx0, tz1),
				Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE
			)
	meshes["infra_road_node"] = mb.commit()

	# 11f-3. Subdivided Water-Hugging Bridge Pier Downstream Whitewater Wake Decal (z in [-0.14..+1.00] along flow!)
	mb.begin()
	var fw_nx := 4
	var fw_nz := 6
	for zi in range(fw_nz):
		var tz0 := float(zi) / float(fw_nz)
		var tz1 := float(zi + 1) / float(fw_nz)
		var z0 := lerpf(-0.14, 1.00, tz0)
		var z1 := lerpf(-0.14, 1.00, tz1)
		for xi in range(fw_nx):
			var tx0 := float(xi) / float(fw_nx)
			var tx1 := float(xi + 1) / float(fw_nx)
			var x0 := lerpf(-0.5, 0.5, tx0)
			var x1 := lerpf(-0.5, 0.5, tx1)
			mb.push_quad_uv_n(
				Vector3(x0, 0.0, z0), Vector3(x1, 0.0, z0), Vector3(x1, 0.0, z1), Vector3(x0, 0.0, z1),
				Vector2(tx0, tz0), Vector2(tx1, tz0), Vector2(tx1, tz1), Vector2(tx0, tz1),
				Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE
			)
	meshes["fx_river_foam"] = mb.commit()

	# 11g. Refined Proportioned Twin-Arch Victorian Stone Masonry Road Bridge (weathered stone, sleek deck matching dirt roads, compact z=[-0.52..+0.52]!)
	mb.begin()
	var br_stone_top := Color("7b7365")
	var br_stone_wall := Color("5e574c")
	var br_stone_dark := Color("443f37")
	var br_coping := Color("8f8676")
	var br_deck_c := Color("74644e")
	var br_rut_c := Color("554837")
	# Compact deeply-embedded stone bank abutments (z = +/-0.40, descending to y = -0.28 into riverbank earth!)
	for az_p in [-0.40, 0.40]:
		mb.add_box(Vector3(0.0, -0.09, az_p), Vector3(0.204, 0.36, 0.135), br_stone_top, br_stone_dark)
		# Subtle flared masonry retaining wing-walls locking bridgeheads cleanly into earthen riverbanks
		var sgn: float = signf(az_p)
		mb.add_box(Vector3(0.094, -0.10, az_p + sgn * 0.085), Vector3(0.036, 0.30, 0.12), br_stone_top, br_stone_wall)
		mb.add_box(Vector3(-0.094, -0.10, az_p + sgn * 0.085), Vector3(0.036, 0.30, 0.12), br_stone_top, br_stone_wall)
	# Trim central river pier with pointed upstream/downstream masonry cutwaters seated deep in riverbed
	mb.add_box(Vector3(0.0, -0.10, 0.0), Vector3(0.188, 0.38, 0.082), br_stone_top, br_stone_dark)
	mb.add_pyramid(Vector3(0.098, -0.29, 0.0), 0.048, 0.36, 0.056, br_stone_wall)
	mb.add_pyramid(Vector3(-0.098, -0.29, 0.0), 0.048, 0.36, 0.056, br_stone_wall)
	# 2 graceful vaulted stone masonry arches with projecting voussoir arch rings
	var arch_spans: Array = [[-0.34, -0.038, 0.088], [0.038, 0.34, 0.088]]
	for asp in arch_spans:
		var za: float = float(asp[0])
		var zb: float = float(asp[1])
		var crown_y: float = float(asp[2])
		var zc: float = (za + zb) * 0.5
		var rad_z: float = (zb - za) * 0.5
		var spring_y: float = crown_y - 0.046
		var arch_segs := 6
		for ai in range(arch_segs):
			var a0: float = PI * float(ai) / float(arch_segs)
			var a1: float = PI * float(ai + 1) / float(arch_segs)
			var z_p0: float = zc - cos(a0) * rad_z
			var z_p1: float = zc - cos(a1) * rad_z
			var y_in0: float = spring_y + sin(a0) * 0.043
			var y_in1: float = spring_y + sin(a1) * 0.043
			var y_top0: float = 0.090 + 0.016 * cos(clampf(z_p0 / 0.42, -1.0, 1.0) * PI * 0.5)
			var y_top1: float = 0.090 + 0.016 * cos(clampf(z_p1 / 0.42, -1.0, 1.0) * PI * 0.5)
			mb.push_quad(Vector3(0.084, y_in0, z_p0), Vector3(0.084, y_top0, z_p0), Vector3(0.084, y_top1, z_p1), Vector3(0.084, y_in1, z_p1), br_stone_wall)
			mb.push_quad(Vector3(-0.084, y_in1, z_p1), Vector3(-0.084, y_top1, z_p1), Vector3(-0.084, y_top0, z_p0), Vector3(-0.084, y_in0, z_p0), br_stone_wall.darkened(0.08))
			mb.push_quad(Vector3(-0.084, y_in0, z_p0), Vector3(0.084, y_in0, z_p0), Vector3(0.084, y_in1, z_p1), Vector3(-0.084, y_in1, z_p1), br_stone_dark)
			mb.add_strut(Vector3(0.087, y_in0 + 0.004, z_p0), Vector3(0.087, y_in1 + 0.004, z_p1), 0.008, br_coping)
			mb.add_strut(Vector3(-0.087, y_in0 + 0.004, z_p0), Vector3(-0.087, y_in1 + 0.004, z_p1), 0.008, br_coping)
	# Sleek humped cobbled road deck + twin wagon tracks + low parapets & bank-hugging approach ramps (z=[-0.52..+0.52])
	var deck_zs: Array[float] = [-0.52, -0.42, -0.32, -0.15, 0.0, 0.15, 0.32, 0.42, 0.52]
	var deck_ys: Array[float] = [-0.012, 0.068, 0.092, 0.102, 0.106, 0.102, 0.092, 0.068, -0.012]
	for di in range(deck_zs.size() - 1):
		var dz0: float = deck_zs[di]
		var dz1: float = deck_zs[di + 1]
		var dy0: float = deck_ys[di]
		var dy1: float = deck_ys[di + 1]
		var flare0: float = 1.12 if (di == 0) else (1.04 if (di == 1) else 1.0)
		var flare1: float = 1.12 if (di == deck_zs.size() - 2) else (1.04 if (di == deck_zs.size() - 3) else 1.0)
		var w_out0: float = 0.078 * flare0
		var w_out1: float = 0.078 * flare1
		var w_in0: float = 0.027 * flare0
		var w_in1: float = 0.027 * flare1
		mb.push_quad(Vector3(-w_out0, dy0, dz0), Vector3(-w_in0, dy0 + 0.004, dz0), Vector3(-w_in1, dy1 + 0.004, dz1), Vector3(-w_out1, dy1, dz1), br_rut_c, false)
		mb.push_quad(Vector3(-w_in0, dy0 + 0.004, dz0), Vector3(w_in0, dy0 + 0.004, dz0), Vector3(w_in1, dy1 + 0.004, dz1), Vector3(-w_in1, dy1 + 0.004, dz1), br_deck_c, false)
		mb.push_quad(Vector3(w_in0, dy0 + 0.004, dz0), Vector3(w_out0, dy0, dz0), Vector3(w_out1, dy1, dz1), Vector3(w_in1, dy1 + 0.004, dz1), br_rut_c, false)
		if di <= 1 or di >= deck_zs.size() - 3:
			mb.push_quad(Vector3(w_out0 + 0.010, -0.18, dz0), Vector3(w_out0 + 0.006, dy0, dz0), Vector3(w_out1 + 0.006, dy1, dz1), Vector3(w_out1 + 0.010, -0.18, dz1), br_stone_wall)
			mb.push_quad(Vector3(-w_out1 - 0.010, -0.18, dz1), Vector3(-w_out1 - 0.006, dy1, dz1), Vector3(-w_out0 - 0.006, dy0, dz0), Vector3(-w_out0 - 0.010, -0.18, dz0), br_stone_dark)
		var ph0: float = 0.011 if (di == 0) else (0.022 if (di == 1) else 0.027)
		var ph1: float = 0.011 if (di == deck_zs.size() - 2) else (0.022 if (di == deck_zs.size() - 3) else 0.027)
		for sx_s in [-1.0, 1.0]:
			var x_in0: float = sx_s * w_out0 * 0.92
			var x_in1: float = sx_s * w_out1 * 0.92
			var x_out0: float = sx_s * (w_out0 + 0.016)
			var x_out1: float = sx_s * (w_out1 + 0.016)
			if sx_s > 0.0:
				mb.push_quad(Vector3(x_in0, dy0 + ph0, dz0), Vector3(x_out0, dy0 + ph0, dz0), Vector3(x_out1, dy1 + ph1, dz1), Vector3(x_in1, dy1 + ph1, dz1), br_coping, false)
				mb.push_quad(Vector3(x_out0, dy0 - 0.010, dz0), Vector3(x_out0, dy0 + ph0, dz0), Vector3(x_out1, dy1 + ph1, dz1), Vector3(x_out1, dy1 - 0.010, dz1), br_stone_top)
				mb.push_quad(Vector3(x_in1, dy1 - 0.005, dz1), Vector3(x_in1, dy1 + ph1, dz1), Vector3(x_in0, dy0 + ph0, dz0), Vector3(x_in0, dy0 - 0.005, dz0), br_stone_wall)
			else:
				mb.push_quad(Vector3(x_out0, dy0 + ph0, dz0), Vector3(x_in0, dy0 + ph0, dz0), Vector3(x_in1, dy1 + ph1, dz1), Vector3(x_out1, dy1 + ph1, dz1), br_coping, false)
				mb.push_quad(Vector3(x_out1, dy1 - 0.010, dz1), Vector3(x_out1, dy1 + ph1, dz1), Vector3(x_out0, dy0 + ph0, dz0), Vector3(x_out0, dy0 - 0.010, dz0), br_stone_top)
				mb.push_quad(Vector3(x_in0, dy0 - 0.005, dz0), Vector3(x_in0, dy0 + ph0, dz0), Vector3(x_in1, dy1 + ph1, dz1), Vector3(x_in1, dy1 - 0.005, dz1), br_stone_wall)
	# Trim parapet masonry piers & bridgehead entrance bollards
	for pil_pair in [[-0.46, 0.042, 0.092], [-0.33, 0.092, 0.088], [0.0, 0.106, 0.088], [0.33, 0.092, 0.088], [0.46, 0.042, 0.092]]:
		var pil_z: float = float(pil_pair[0])
		var pil_y: float = float(pil_pair[1])
		var pil_x: float = float(pil_pair[2])
		for sx_pil in [-pil_x, pil_x]:
			mb.add_box(Vector3(sx_pil, pil_y + 0.017, pil_z), Vector3(0.025, 0.042, 0.032), br_coping, br_stone_top)
	meshes["infra_road_bridge"] = mb.commit()

	# 12. Slim Refined Victorian Railway Embankment, Cinder Ballast, Sleepers & Iron Rails (1.0u along +Z)
	mb.begin()
	mb.add_box(Vector3(0.0, 0.004, 0.0), Vector3(0.185, 0.009, 1.02), Color("443e33"), Color("363129"), false)
	mb.add_box(Vector3(0.0, 0.011, 0.0), Vector3(0.118, 0.009, 1.01), Color("524b42"), Color("403a33"), false)
	for t_i in range(6):
		var tz := -0.42 + float(t_i) * 0.168
		mb.add_box(Vector3(0.0, 0.017, tz), Vector3(0.098, 0.005, 0.028), Color("362c24"), Color("2b231d"), false)
	mb.add_box(Vector3(-0.030, 0.022, 0.0), Vector3(0.012, 0.009, 1.01), Color("888f96"), Color("5a6066"), false)
	mb.add_box(Vector3(0.030, 0.022, 0.0), Vector3(0.012, 0.009, 1.01), Color("888f96"), Color("5a6066"), false)
	meshes["infra_rail"] = mb.commit()

	# 12b. Refined Stone Abutment & Iron Truss Railway Bridge (sleek miniature proportions, z=[-0.52..+0.52]!)
	mb.begin()
	for bz_p in [-0.40, 0.40]:
		mb.add_box(Vector3(0.0, -0.09, bz_p), Vector3(0.172, 0.36, 0.122), Color("7e7669"), Color("585249"))
		var sgn_r: float = signf(bz_p)
		mb.add_box(Vector3(0.0, -0.06, bz_p + sgn_r * 0.095), Vector3(0.158, 0.26, 0.11), Color("6e675c"), Color("4f4941"))
	mb.add_box(Vector3(0.0, -0.10, 0.0), Vector3(0.162, 0.36, 0.082), Color("7e7669"), Color("5c564d"))
	mb.add_pyramid(Vector3(0.084, -0.28, 0.0), 0.042, 0.34, 0.050, Color("665f55"))
	mb.add_pyramid(Vector3(-0.084, -0.28, 0.0), 0.042, 0.34, 0.050, Color("665f55"))
	mb.add_box(Vector3(0.0, 0.096, 0.0), Vector3(0.150, 0.026, 1.04), Color("625c53"), Color("4a453e"))
	mb.add_box(Vector3(-0.025, 0.112, 0.0), Vector3(0.011, 0.008, 1.04), Color("888f96"), Color("5a6066"), false)
	mb.add_box(Vector3(0.025, 0.112, 0.0), Vector3(0.011, 0.008, 1.04), Color("888f96"), Color("5a6066"), false)
	for sx_b in [-0.068, 0.068]:
		mb.add_box(Vector3(sx_b, 0.108, 0.0), Vector3(0.012, 0.018, 0.88), Color("3c4248"), Color("2a2f33"))
		mb.add_box(Vector3(sx_b, 0.186, 0.0), Vector3(0.012, 0.015, 0.64), Color("444b52"), Color("2e3338"))
		mb.add_strut(Vector3(sx_b, 0.108, -0.42), Vector3(sx_b, 0.186, -0.30), 0.009, Color("383e44"))
		mb.add_strut(Vector3(sx_b, 0.186, -0.30), Vector3(sx_b, 0.108, -0.13), 0.008, Color("3c4248"))
		mb.add_strut(Vector3(sx_b, 0.108, -0.13), Vector3(sx_b, 0.186, 0.0), 0.008, Color("3c4248"))
		mb.add_strut(Vector3(sx_b, 0.186, 0.0), Vector3(sx_b, 0.108, 0.13), 0.008, Color("3c4248"))
		mb.add_strut(Vector3(sx_b, 0.108, 0.13), Vector3(sx_b, 0.186, 0.30), 0.008, Color("3c4248"))
		mb.add_strut(Vector3(sx_b, 0.186, 0.30), Vector3(sx_b, 0.108, 0.42), 0.009, Color("383e44"))
	for cz_b in [-0.26, 0.0, 0.26]:
		mb.add_strut(Vector3(-0.068, 0.186, cz_b), Vector3(0.068, 0.186, cz_b), 0.008, Color("383e44"))
	meshes["infra_bridge"] = mb.commit()

	# 13. Detailed Victorian Steam Locomotive (+Z forward, pulls 3 articulated trailing fx_train_car coaches!)
	mb.begin()
	mb.add_box(Vector3(0.0, 0.045, 0.04), Vector3(0.145, 0.05, 0.34), Color("242628"), Color("181a1c"))
	mb.add_box(Vector3(0.0, 0.092, 0.09), Vector3(0.11, 0.082, 0.22), Color("2b3035"), Color("1e2226"))
	mb.add_cyl(Vector3(0.0, 0.132, 0.06), 0.026, 0.024, 0.045, gold_trim, 8)
	mb.add_cyl(Vector3(0.0, 0.125, 0.16), 0.022, 0.038, 0.095, Color("202224"), 8)
	mb.add_pyramid(Vector3(0.0, 0.02, 0.24), 0.13, 0.06, 0.08, Color("8e3026"))
	mb.add_box(Vector3(0.0, 0.125, -0.065), Vector3(0.148, 0.105, 0.105), Color("3c2f29"), Color("2a211d"))
	mb.add_box(Vector3(0.0, 0.180, -0.065), Vector3(0.165, 0.016, 0.12), Color("242220"), Color("1a1816"))
	meshes["fx_train"] = mb.commit()

	# 13b. Articulated Victorian Pullman Passenger / Coal Freight Carriage (+Z forward)
	mb.begin()
	mb.add_box(Vector3(0.0, 0.04, 0.0), Vector3(0.132, 0.036, 0.30), Color("252729"), Color("191b1c"))
	mb.add_box(Vector3(0.0, 0.092, 0.0), Vector3(0.138, 0.098, 0.29), Color("7d342b"), Color("602620"))
	mb.add_box(Vector3(0.0, 0.150, 0.0), Vector3(0.148, 0.020, 0.30), Color("3e3a35"), Color("2e2a26"))
	mb.add_window_strip(Vector3(0.072, 0.098, 0.0), 4, 0.20, 0.030, 0.036, "+x", gold_trim, win_glow)
	mb.add_window_strip(Vector3(-0.072, 0.098, 0.0), 4, 0.20, 0.030, 0.036, "-x", gold_trim, win_glow)
	meshes["fx_train_car"] = mb.commit()

	# 13c. 19th-Century Military Field Camp Encampment (canvas HQ pavilion, soldier tents, earthwork trench & brass gun)
	mb.begin()
	mb.add_foundation(Vector3.ZERO, 0.68, 0.56, 0.22, Color("594e3f"))
	mb.add_box(Vector3(0.0, 0.012, 0.0), Vector3(0.70, 0.024, 0.58), Color("6c5f4c"), Color("54493a"), false)
	# Officer HQ canvas marquee tent with flagstaff
	mb.add_box(Vector3(-0.08, 0.075, -0.04), Vector3(0.24, 0.11, 0.18), Color("e6decb"), Color("cbc0a8"))
	mb.add_gable_roof(Vector3(-0.08, 0.13, -0.04), 0.26, 0.085, 0.20, Color("d8ceb8"), true)
	mb.add_cyl(Vector3(-0.08, 0.21, -0.04), 0.006, 0.004, 0.14, Color("5a4430"), 5, false)
	mb.add_box(Vector3(-0.03, 0.31, -0.04), Vector3(0.09, 0.048, 0.008), Color("b83226"), Color("94261c"), false)
	# 3 pitched soldier A-frame tents + front sandbag earthwork trench & brass field cannon
	for tp_c in [Vector3(0.16, 0.024, -0.10), Vector3(0.18, 0.024, 0.06), Vector3(-0.20, 0.024, 0.14)]:
		mb.add_gable_roof(tp_c, 0.12, 0.085, 0.13, Color("dfd6c1"), true)
	mb.add_box(Vector3(0.02, 0.048, 0.23), Vector3(0.52, 0.055, 0.075), Color("7d6e58"), Color("615442"))
	mb.add_cyl(Vector3(0.02, 0.075, 0.18), 0.016, 0.012, 0.12, Color("b89642"), 6)
	meshes["prop_war_camp"] = mb.commit()

	# 14. 19th-Century Steam-Sail Ocean Liner (+Z forward)
	mb.begin()
	# Dark iron hull with crimson waterline & tapered bow
	mb.add_box(Vector3(0.0, 0.03, 0.0), Vector3(0.155, 0.04, 0.44), Color("7d2b24"), Color("63211b"))
	mb.add_box(Vector3(0.0, 0.065, 0.0), Vector3(0.15, 0.055, 0.44), Color("2d383d"), Color("202a2e"))
	mb.add_pyramid(Vector3(0.0, 0.02, 0.28), 0.15, 0.09, 0.17, Color("273236"))
	# White sheer deckhouse, twin raked crimson-black funnels & twin masts with billowing sails
	mb.add_box(Vector3(0.0, 0.115, -0.02), Vector3(0.108, 0.055, 0.24), Color("f4ede0"), Color("d8d0be"))
	mb.add_cyl(Vector3(0.0, 0.14, 0.04), 0.026, 0.022, 0.115, Color("b83c2c"), 8)
	mb.add_cyl(Vector3(0.0, 0.23, 0.04), 0.023, 0.022, 0.028, Color("202224"), 8)
	mb.add_cyl(Vector3(0.0, 0.14, -0.07), 0.024, 0.020, 0.105, Color("b83c2c"), 8)
	mb.add_cyl(Vector3(0.0, 0.22, -0.07), 0.021, 0.020, 0.025, Color("202224"), 8)
	mb.add_cyl(Vector3(0.0, 0.09, 0.15), 0.008, 0.005, 0.24, Color("6c5036"), 6, false)
	mb.add_box(Vector3(0.0, 0.20, 0.15), Vector3(0.17, 0.13, 0.018), Color("f8f3e6"), Color("e2dac7"), false)
	meshes["fx_ship"] = mb.commit()

	# 15. Soft Camera-Facing Wispy Chimney & Steam Plume Billboard Quad (shaded by map_3d_smoke.gdshader!)
	var smq := PlaneMesh.new()
	smq.size = Vector2(0.30, 0.30)
	meshes["fx_smoke"] = smq

	# 16. Soft Organic Atmospheric Wisp Quad (feathered by map_3d_cloud.gdshader)
	var cq := PlaneMesh.new()
	cq.size = Vector2(18.0, 12.0)
	meshes["fx_cloud"] = cq

	# 17. Jagged Sculpted Coastal Cliff & Submerged Reef Rock Formation (sleek 2-crag triplanar Rock051 ledge)
	mb.begin()
	var cr_col := Color("625e57")
	mb.add_rock_crag_mass(Vector3(0.0, -0.05, 0.0), 0.32, 0.20, 0.25, cr_col, 2.13, 6, 0.08)
	mb.add_rock_crag_mass(Vector3(0.19, -0.08, 0.07), 0.20, 0.14, 0.16, cr_col.darkened(0.08), 5.47, 5, 0.06)
	meshes["prop_coastal_rock"] = mb.commit()

	# 17b. Sculpted 19th-Century Coastal Headland Lighthouse (weathered aged stone-white paint, muted rust stripe, copper cupola)
	mb.begin()
	mb.add_cyl(Vector3(0.0, -0.16, 0.0), 0.095, 0.078, 0.22, Color("666056"), 8)
	mb.add_cyl(Vector3(0.0, 0.06, 0.0), 0.064, 0.042, 0.36, Color("aea696"), 10)
	mb.add_cyl(Vector3(0.0, 0.24, 0.0), 0.058, 0.055, 0.024, Color("772e25"), 10)
	# Keeper's tiny side cottage nestled against base plinth
	mb.add_box(Vector3(0.088, 0.045, 0.0), Vector3(0.085, 0.075, 0.075), Color("b0a797"), Color("968e7f"))
	mb.add_gable_roof(Vector3(0.088, 0.082, 0.0), 0.092, 0.042, 0.082, Color("562d25"), true)
	# Cast-iron gallery balcony, glowing glass lantern chamber & oxidized copper cupola
	mb.add_cyl(Vector3(0.0, 0.415, 0.0), 0.058, 0.060, 0.022, Color("282d31"), 10)
	mb.add_cyl(Vector3(0.0, 0.437, 0.0), 0.038, 0.038, 0.072, Color("eed688"), 8, false)
	mb.add_dome_smooth(Vector3(0.0, 0.508, 0.0), 0.046, 0.048, Color("314f49"), 8)
	mb.add_cyl(Vector3(0.0, 0.552, 0.0), 0.006, 0.002, 0.052, gold_trim, 6, false)
	meshes["prop_lighthouse"] = mb.commit()

	# 17c. Sculpted 19th-Century Coastal Watchtower / Martello Shore Battery (battered granite drum + rooftop turret cannon)
	mb.begin()
	mb.add_cyl(Vector3(0.0, -0.12, 0.0), 0.135, 0.118, 0.16, Color("6c655a"), 10)
	mb.add_cyl(Vector3(0.0, 0.04, 0.0), 0.112, 0.094, 0.17, Color("aba08e"), 10)
	# Raised stone parapet ring & dark gun deck
	mb.add_cyl(Vector3(0.0, 0.205, 0.0), 0.102, 0.104, 0.032, Color("918676"), 10)
	mb.add_cyl(Vector3(0.0, 0.212, 0.0), 0.078, 0.078, 0.024, Color("4c4740"), 8)
	# Pivoting timber carriage & dark iron coastal battery gun barrel pointing seaward (+Z)
	mb.add_box(Vector3(0.0, 0.246, -0.01), Vector3(0.046, 0.028, 0.072), Color("5e432b"), Color("47321f"))
	mb.add_strut(Vector3(0.0, 0.264, -0.03), Vector3(0.0, 0.278, 0.115), 0.016, Color("262a2e"))
	meshes["prop_coastal_tower"] = mb.commit()

	# 18. Unit Particle Quad for Coastal Surf Wave Ribbons, Ship Wakes, Breaking Sea-Spray Mist & Water Sparkles
	var fxq := PlaneMesh.new()
	fxq.size = Vector2(1.0, 1.0)
	meshes["fx_surf_wave"] = fxq
	meshes["fx_sea_spray"] = fxq
	meshes["fx_water_sparkle"] = fxq
	meshes["fx_ship_wake"] = fxq

	# 19. Graceful Miniature Coastal Seagull (swept white-and-slate V-wings)
	mb.begin()
	mb.add_box(Vector3(0.0, 0.0, 0.0), Vector3(0.024, 0.018, 0.095), Color("f7f8fa"), Color("dce2e8"), false)
	mb.add_strut(Vector3(0.0, 0.004, 0.01), Vector3(-0.085, 0.028, -0.015), 0.010, Color("f5f7fa"), false)
	mb.add_strut(Vector3(-0.085, 0.028, -0.015), Vector3(-0.155, 0.010, -0.045), 0.007, Color("7c8690"), false)
	mb.add_strut(Vector3(0.0, 0.004, 0.01), Vector3(0.085, 0.028, -0.015), 0.010, Color("f5f7fa"), false)
	mb.add_strut(Vector3(0.085, 0.028, -0.015), Vector3(0.155, 0.010, -0.045), 0.007, Color("7c8690"), false)
	meshes["fx_seagull"] = mb.commit()

	# 20. Imported 19th-Century 3D Military Unit GLB Models (res://assets/models/units/*.glb)
	return meshes


static func extract_first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			return mi.mesh
	for ch in node.get_children():
		var found: Mesh = extract_first_mesh(ch)
		if found != null:
			return found
	return null


static func load_glb_mesh(res_path: String) -> Mesh:
	if ResourceLoader.exists(res_path):
		var res = ResourceLoader.load(res_path)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst != null:
				var m: Mesh = extract_first_mesh(inst)
				inst.free()
				if m != null:
					return m
		elif res is Mesh:
			return res as Mesh
	# Runtime fallback via GLTFDocument (works even before Godot editor import pass)
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_path, st) == OK:
			var gen: Node = doc.generate_scene(st)
			if gen != null:
				var m2: Mesh = extract_first_mesh(gen)
				gen.free()
				if m2 != null:
					return m2
	return null


