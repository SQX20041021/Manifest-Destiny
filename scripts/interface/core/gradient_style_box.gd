extends StyleBox
## Victoria 3 style gradient StyleBox: replaces flat single-color fills with a layered
## satin-dome gradient (top sheen → body → recessed base), optional inner bevel shadow,
## rounded corners, per-side brass border, soft outer drop shadow, a procedural material
## grain layer (cloth weave / brushed metal / stone speckle), and brass corner ornaments.
##
## Drop-in compatible with StyleBoxFlat: same property names, so any call site that
## previously did `StyleBoxFlat.new()` can switch to `GradientStyleBox.new()`.

# ── Material grain ──────────────────────────────────────────────────
enum Grain {
	NONE = 0,     ## pure gradient, no texture
	CLOTH = 1,    ## fine woven fabric (panels, headers)
	BRUSHED = 2,  ## horizontal brushed metal (buttons, medallions)
	STONE = 3,    ## speckled stone/slate (table rows)
	PAPER = 4,    ## fibrous paper (cards)
}

## Which procedural grain is layered over the gradient.
var grain: int = Grain.NONE:
	set(v):
		grain = v
		emit_changed()

## Opacity of the grain layer. 0.0-0.12 reads as subtle material, higher looks noisy.
var grain_strength: float = 0.0:
	set(v):
		grain_strength = v
		emit_changed()

## Pixel scale of the grain pattern. Larger = coarser weave.
var grain_scale: float = 1.0:
	set(v):
		grain_scale = maxf(0.25, v)
		emit_changed()

# ── Corner ornaments ────────────────────────────────────────────────
## Draws small brass corner brackets inside each rounded corner.
var corner_ornament: bool = false:
	set(v):
		corner_ornament = v
		emit_changed()

var ornament_color: Color = Color(0.62, 0.518, 0.325, 0.55):
	set(v):
		ornament_color = v
		emit_changed()

## Leg length of each corner bracket in pixels.
var ornament_size: float = 9.0:
	set(v):
		ornament_size = v
		emit_changed()

# ── Fill ────────────────────────────────────────────────────────────
var bg_color: Color = Color(0.1, 0.15, 0.16, 1.0):
	set(v):
		bg_color = v
		emit_changed()

## How far the top color lifts above bg_color (0 = flat, 0.18 = satin dome).
var sheen: float = 0.16:
	set(v):
		sheen = v
		emit_changed()

## How far the bottom color sinks below bg_color (0 = flat).
var deepen: float = 0.14:
	set(v):
		deepen = v
		emit_changed()

## Alpha of the 1px specular line just under the top border.
var top_gleam: float = 0.30:
	set(v):
		top_gleam = v
		emit_changed()

## Alpha of the recessed shadow band along the bottom edge.
var bottom_shade: float = 0.30:
	set(v):
		bottom_shade = v
		emit_changed()

# ── Border ──────────────────────────────────────────────────────────
var border_color: Color = Color(0, 0, 0, 0):
	set(v):
		border_color = v
		emit_changed()

var border_width_left: int = 0:
	set(v):
		border_width_left = v
		emit_changed()
var border_width_top: int = 0:
	set(v):
		border_width_top = v
		emit_changed()
var border_width_right: int = 0:
	set(v):
		border_width_right = v
		emit_changed()
var border_width_bottom: int = 0:
	set(v):
		border_width_bottom = v
		emit_changed()

## Draws a second, thinner inset hairline in `border_color` (double brass molding).
var double_border: bool = false:
	set(v):
		double_border = v
		emit_changed()

# ── Corners ─────────────────────────────────────────────────────────
var corner_radius_top_left: int = 0:
	set(v):
		corner_radius_top_left = v
		emit_changed()
var corner_radius_top_right: int = 0:
	set(v):
		corner_radius_top_right = v
		emit_changed()
var corner_radius_bottom_right: int = 0:
	set(v):
		corner_radius_bottom_right = v
		emit_changed()
var corner_radius_bottom_left: int = 0:
	set(v):
		corner_radius_bottom_left = v
		emit_changed()

# ── Shadow ──────────────────────────────────────────────────────────
var shadow_color: Color = Color(0, 0, 0, 0):
	set(v):
		shadow_color = v
		emit_changed()
var shadow_size: int = 0:
	set(v):
		shadow_size = v
		emit_changed()
var shadow_offset: Vector2 = Vector2.ZERO:
	set(v):
		shadow_offset = v
		emit_changed()

# ── Content margins ─────────────────────────────────────────────────
# NOTE: content_margin_left/right/top/bottom are native StyleBox properties — use them directly.

## Number of gradient bands. Higher = smoother, more draw calls. 8 is plenty for UI rows.
var bands: int = 8:
	set(v):
		bands = maxi(2, v)
		emit_changed()


func set_border_width_all(w: int) -> void:
	border_width_left = w
	border_width_top = w
	border_width_right = w
	border_width_bottom = w


func set_corner_radius_all(r: int) -> void:
	corner_radius_top_left = r
	corner_radius_top_right = r
	corner_radius_bottom_right = r
	corner_radius_bottom_left = r


func set_margins(h: float, v: float) -> void:
	content_margin_left = h
	content_margin_right = h
	content_margin_top = v
	content_margin_bottom = v


func _get_minimum_size() -> Vector2:
	return Vector2(
		float(border_width_left + border_width_right),
		float(border_width_top + border_width_bottom)
	)


func _get_center_size() -> Vector2:
	return Vector2.ZERO


## Builds the rounded-rect outline for a given rect and inset.
func _rounded_rect(r: Rect2, tl: float, tr: float, br: float, bl: float, segs: int = 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var lim: float = minf(r.size.x, r.size.y) * 0.5
	tl = minf(tl, lim)
	tr = minf(tr, lim)
	br = minf(br, lim)
	bl = minf(bl, lim)
	# Start at top edge, go clockwise.
	if tl > 0.5:
		for i in range(segs + 1):
			var a: float = PI + (PI * 0.5) * (float(i) / float(segs))
			pts.append(Vector2(r.position.x + tl + cos(a) * tl, r.position.y + tl + sin(a) * tl))
	else:
		pts.append(Vector2(r.position.x, r.position.y))
	if tr > 0.5:
		for i in range(segs + 1):
			var a2: float = -PI * 0.5 + (PI * 0.5) * (float(i) / float(segs))
			pts.append(Vector2(r.end.x - tr + cos(a2) * tr, r.position.y + tr + sin(a2) * tr))
	else:
		pts.append(Vector2(r.end.x, r.position.y))
	if br > 0.5:
		for i in range(segs + 1):
			var a3: float = (PI * 0.5) * (float(i) / float(segs))
			pts.append(Vector2(r.end.x - br + cos(a3) * br, r.end.y - br + sin(a3) * br))
	else:
		pts.append(Vector2(r.end.x, r.end.y))
	if bl > 0.5:
		for i in range(segs + 1):
			var a4: float = PI * 0.5 + (PI * 0.5) * (float(i) / float(segs))
			pts.append(Vector2(r.position.x + bl + cos(a4) * bl, r.end.y - bl + sin(a4) * bl))
	else:
		pts.append(Vector2(r.position.x, r.end.y))
	return pts


## Deterministic hash → 0..1, used for grain so the pattern is stable across redraws.
func _h(ix: int, iy: int, salt: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263 + salt * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


## Paints the procedural material grain over the body, clipped to the rounded outline
## by insetting a little so grain never bleeds past the border.
func _draw_grain(canvas_item: RID, rect: Rect2, tl: float, tr: float, br: float, bl: float) -> void:
	var inset: float = float(maxi(maxi(border_width_left, border_width_top), maxi(border_width_right, border_width_bottom))) + 1.0
	var r: Rect2 = rect.grow(-inset)
	if r.size.x < 6.0 or r.size.y < 6.0:
		return
	var s: float = grain_scale
	var light := Color(1.0, 0.97, 0.90, grain_strength)
	var dark := Color(0.0, 0.0, 0.0, grain_strength)

	match grain:
		Grain.CLOTH:
			# Woven fabric: alternating warp/weft threads at a 2px pitch.
			var pitch: float = 2.0 * s
			var y: float = r.position.y
			var row: int = 0
			while y < r.end.y:
				var x: float = r.position.x + (pitch * 0.5 if row % 2 == 1 else 0.0)
				while x < r.end.x:
					var jit: float = 0.55 + 0.45 * _h(int(x), row, 7)
					RenderingServer.canvas_item_add_rect(canvas_item, Rect2(x, y, pitch * 0.5, 1.0), Color(light.r, light.g, light.b, light.a * jit))
					x += pitch
				y += 1.0
				row += 1
		Grain.BRUSHED:
			# Brushed metal: long horizontal streaks of varying length and intensity.
			var y2: float = r.position.y
			var row2: int = 0
			while y2 < r.end.y:
				var x2: float = r.position.x
				var seg: int = 0
				while x2 < r.end.x:
					var h: float = _h(seg, row2, 3)
					var seg_len: float = (10.0 + 34.0 * h) * s
					var a: float = (0.30 + 0.70 * _h(seg, row2, 11))
					var col: Color = light if h > 0.5 else dark
					RenderingServer.canvas_item_add_rect(canvas_item, Rect2(x2, y2, minf(seg_len, r.end.x - x2), 1.0), Color(col.r, col.g, col.b, col.a * a))
					x2 += seg_len
					seg += 1
				y2 += 1.0
				row2 += 1
		Grain.STONE:
			# Speckled slate: sparse darker and lighter flecks.
			var step: float = 3.0 * s
			var yy: float = r.position.y
			var ri: int = 0
			while yy < r.end.y:
				var xx: float = r.position.x
				var ci: int = 0
				while xx < r.end.x:
					var hv: float = _h(ci, ri, 23)
					if hv > 0.80:
						var c: Color = light if hv > 0.93 else dark
						var sz: float = 1.0 if hv < 0.96 else 2.0
						RenderingServer.canvas_item_add_rect(canvas_item, Rect2(xx, yy, sz, sz), Color(c.r, c.g, c.b, c.a * (0.5 + 0.5 * _h(ci, ri, 31))))
					xx += step
					ci += 1
				yy += step
				ri += 1
		Grain.PAPER:
			# Fibrous paper: short strokes at a slight diagonal.
			var step2: float = 4.0 * s
			var y3: float = r.position.y
			var r3: int = 0
			while y3 < r.end.y:
				var x3: float = r.position.x
				var c3: int = 0
				while x3 < r.end.x:
					var hv3: float = _h(c3, r3, 41)
					if hv3 > 0.62:
						var len3: float = 3.0 + 5.0 * _h(c3, r3, 43)
						var col3: Color = light if hv3 > 0.82 else dark
						RenderingServer.canvas_item_add_line(canvas_item, Vector2(x3, y3), Vector2(x3 + len3, y3 + len3 * 0.35), Color(col3.r, col3.g, col3.b, col3.a * 0.8), 1.0)
					x3 += step2
					c3 += 1
				y3 += step2
				r3 += 1


## Draws four small brass L-brackets tucked inside the rounded corners.
func _draw_corner_ornaments(canvas_item: RID, rect: Rect2, tl: float, tr: float, br: float, bl: float) -> void:
	var inset: float = float(maxi(maxi(border_width_left, border_width_top), maxi(border_width_right, border_width_bottom))) + 2.5
	var r: Rect2 = rect.grow(-inset)
	var leg: float = ornament_size
	if r.size.x < leg * 2.5 or r.size.y < leg * 2.0:
		return
	var c: Color = ornament_color
	var cc := PackedColorArray([c])
	# Each corner: two short perpendicular strokes plus a tiny diagonal serif.
	var corners := [
		[Vector2(r.position.x, r.position.y + leg), Vector2(r.position.x, r.position.y), Vector2(r.position.x + leg, r.position.y)],
		[Vector2(r.end.x - leg, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + leg)],
		[Vector2(r.end.x, r.end.y - leg), Vector2(r.end.x, r.end.y), Vector2(r.end.x - leg, r.end.y)],
		[Vector2(r.position.x + leg, r.end.y), Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.end.y - leg)],
	]
	for cr in corners:
		var a: Vector2 = cr[0]
		var b: Vector2 = cr[1]
		var d: Vector2 = cr[2]
		RenderingServer.canvas_item_add_polyline(canvas_item, PackedVector2Array([a, b, d]), cc, 1.0, true)
		# Inner serif parallel line for a moulded look.
		var inner_off := Vector2(2.0 if b.x <= rect.get_center().x else -2.0, 2.0 if b.y <= rect.get_center().y else -2.0)
		var a2: Vector2 = a + inner_off
		var b2: Vector2 = b + inner_off
		var d2: Vector2 = d + inner_off
		RenderingServer.canvas_item_add_polyline(canvas_item, PackedVector2Array([a2.lerp(b2, 0.35), b2, d2.lerp(b2, 0.35)]), PackedColorArray([Color(c.r, c.g, c.b, c.a * 0.55)]), 1.0, true)


func _draw(canvas_item: RID, rect: Rect2) -> void:
	var w: float = rect.size.x
	var h: float = rect.size.y
	if w < 1.0 or h < 1.0:
		return

	var tl: float = float(corner_radius_top_left)
	var tr: float = float(corner_radius_top_right)
	var br: float = float(corner_radius_bottom_right)
	var bl: float = float(corner_radius_bottom_left)

	# Outer drop shadow (cheap: a few stacked translucent rounded rects).
	if shadow_size > 0 and shadow_color.a > 0.004:
		var steps: int = mini(6, shadow_size)
		for si in range(steps):
			var t: float = float(si + 1) / float(steps)
			var grow: float = shadow_size * t
			var sr := Rect2(
				rect.position + shadow_offset - Vector2(grow, grow),
				rect.size + Vector2(grow, grow) * 2.0
			)
			var a: float = shadow_color.a * (1.0 - t) * 0.34
			var sp := _rounded_rect(sr, tl + grow, tr + grow, br + grow, bl + grow, 4)
			RenderingServer.canvas_item_add_polygon(canvas_item, sp, PackedColorArray([Color(shadow_color.r, shadow_color.g, shadow_color.b, a)]))

	# Body fill: the base color is the vertical gradient's mid-point.
	var top_c: Color = bg_color.lightened(sheen) if sheen > 0.0 else bg_color
	top_c.a = bg_color.a
	var bot_c: Color = bg_color.darkened(deepen) if deepen > 0.0 else bg_color
	bot_c.a = bg_color.a

	var body := _rounded_rect(rect, tl, tr, br, bl, 5)
	var n: int = body.size()
	if n >= 3:
		var cols := PackedColorArray()
		for pt in body:
			# Map each vertex's y into 0..1 for a vertical gradient.
			var ty: float = clampf((pt.y - rect.position.y) / maxf(h, 1.0), 0.0, 1.0)
			cols.append(top_c.lerp(bot_c, ty))
		RenderingServer.canvas_item_add_polygon(canvas_item, body, cols)

	# Top specular gleam (1px) — the "satin dome" read.
	if top_gleam > 0.01 and h >= 8.0 and w >= 12.0:
		var gy: float = rect.position.y + 1.0
		var gx0: float = rect.position.x + maxf(tl, 2.0) + 1.0
		var gx1: float = rect.end.x - maxf(tr, 2.0) - 1.0
		if gx1 - gx0 > 4.0:
			var gleam := Color(1.0, 0.96, 0.86, top_gleam)
			RenderingServer.canvas_item_add_line(canvas_item, Vector2(gx0, gy), Vector2(gx1, gy), gleam, 1.0)

	# Material grain layer — the difference between "flat gradient" and "real material".
	if grain != Grain.NONE and grain_strength > 0.002:
		_draw_grain(canvas_item, rect, tl, tr, br, bl)

	# Bottom recessed shade band.
	if bottom_shade > 0.01 and h >= 10.0:
		var bh: float = minf(3.0, h * 0.18)
		var by: float = rect.end.y - bh
		var shade := Color(0.0, 0.0, 0.0, bottom_shade)
		RenderingServer.canvas_item_add_rect(canvas_item, Rect2(rect.position.x + 1.0, by, maxf(0.0, w - 2.0), bh), shade)

	# Brass corner brackets.
	if corner_ornament and ornament_color.a > 0.004 and w >= 28.0 and h >= 22.0:
		_draw_corner_ornaments(canvas_item, rect, tl, tr, br, bl)

	# Borders.
	var bw_l: int = border_width_left
	var bw_t: int = border_width_top
	var bw_r: int = border_width_right
	var bw_b: int = border_width_bottom
	if border_color.a > 0.001 and (bw_l + bw_t + bw_r + bw_b) > 0:
		if bw_l == bw_t and bw_t == bw_r and bw_r == bw_b and bw_l > 0:
			# Uniform border: stroke the outline once.
			var line := _rounded_rect(rect, tl, tr, br, bl, 5)
			line.append(line[0])
			RenderingServer.canvas_item_add_polyline(canvas_item, line, PackedColorArray([border_color]), float(bw_l), true)
		else:
			# Per-side borders: draw each edge as a rect strip.
			var bc := border_color
			if bw_t > 0:
				RenderingServer.canvas_item_add_rect(canvas_item, Rect2(rect.position.x, rect.position.y, w, float(bw_t)), bc)
			if bw_b > 0:
				RenderingServer.canvas_item_add_rect(canvas_item, Rect2(rect.position.x, rect.end.y - float(bw_b), w, float(bw_b)), bc)
			if bw_l > 0:
				RenderingServer.canvas_item_add_rect(canvas_item, Rect2(rect.position.x, rect.position.y, float(bw_l), h), bc)
			if bw_r > 0:
				RenderingServer.canvas_item_add_rect(canvas_item, Rect2(rect.end.x - float(bw_r), rect.position.y, float(bw_r), h), bc)

	# Double brass molding: a thinner inset hairline.
	if double_border and border_color.a > 0.001 and w >= 16.0 and h >= 12.0:
		var inset: float = maxf(float(maxi(maxi(bw_l, bw_t), maxi(bw_r, bw_b))) + 2.0, 3.0)
		var ir := rect.grow(-inset)
		if ir.size.x > 4.0 and ir.size.y > 4.0:
			var inner := _rounded_rect(
				ir,
				maxf(0.0, tl - inset), maxf(0.0, tr - inset),
				maxf(0.0, br - inset), maxf(0.0, bl - inset), 4
			)
			inner.append(inner[0])
			var ic := Color(border_color.r, border_color.g, border_color.b, border_color.a * 0.55)
			RenderingServer.canvas_item_add_polyline(canvas_item, inner, PackedColorArray([ic]), 1.0, true)
