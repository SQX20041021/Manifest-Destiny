extends RefCounted
## Isotropic planar cartographic projection, viewport pan/zoom, and hole-aware polygon hit-testing.

const EXTENT := [-180.0, -79.453125, 180.0, 79.453125]
const BASE_W := 1600.0
const BASE_H := 706.25
const BASE_Y := 147.0
const CENTER := Vector2(800.0, 500.0)
const LON_SCALE := BASE_W / 360.0
const VIEW_TOP := 76.0
const VIEW_BOT := 934.0
const MIN_ZOOM := 0.85
# Hard cap (Stage-0 evidence gate, 2026-12-09): captures at z135/z300 showed unit/road
# tokens and sparse city pads do not hold up as a street-level tier, so the supported
# close-up range ends at 96 (pitch ~40.6deg / FOV 47deg there). Revisit only with a
# dedicated hero-detail tier; see tests/capture_3d_stage0.gd.
const MAX_ZOOM := 96.0
const MIN_TILT_OFFSET := -12.0
const MAX_TILT_OFFSET := 24.0

var zoom: float = 1.0
var pan := Vector2.ZERO
var tilt_offset_deg: float = 0.0
var viewport_size := Vector2(1600.0, 1000.0)
var target_zoom: float = 1.0
var target_pan := Vector2.ZERO
var target_tilt_deg: float = 0.0
var _smoothing := false
var _glide_vel := Vector2.ZERO
var _zoom_anchor_active := false
var _zoom_anchor_offset := Vector2.ZERO
var _zoom_anchor_world := Vector2.ZERO


static func pitch_deg_for_zoom(z: float, offset_deg: float = 0.0) -> float:
	if z <= 3.20:
		return clampf(87.5 + offset_deg, 28.0, 88.5)
	if z <= 5.60:
		var t_entry := clampf((z - 3.20) / (5.60 - 3.20), 0.0, 1.0)
		var s_entry := t_entry * t_entry * (3.0 - 2.0 * t_entry)
		return clampf(lerpf(87.5, 76.5, s_entry) + offset_deg, 28.0, 88.5)
	var span := log(135.0) - log(5.60)
	var t := clampf((log(z) - log(5.60)) / span, 0.0, 1.0)
	var s := t * t * (3.0 - 2.0 * t)
	# Steeper mid→close pitch ramp (3D质感): the previous curve was still ~69° at
	# zoom 12 and ~62° at zoom 20, so "closeup" shots read as flat top-down maps.
	# pow(t, 0.72) leads the smoothstep so the vista tilts down earlier, while the
	# 25% smoothstep blend keeps the entry at 5.6x gentle. Anchors: z12≈65°, z20≈58°,
	# z48≈48°, z135≈38°. MapPainter's raycast uses this same function, so hit-testing
	# stays in sync automatically.
	var curve := lerpf(pow(t, 0.72), s, 0.25)
	var base_pitch := lerpf(76.5, 38.0, curve)
	if z > 135.0:
		var ultra_t := clampf((log(z) - log(135.0)) / (log(300.0) - log(135.0)), 0.0, 1.0)
		base_pitch = lerpf(38.0, 33.0, ultra_t * ultra_t * (3.0 - 2.0 * ultra_t))
	return clampf(base_pitch + offset_deg, 28.0, 88.0)


## Perspective FOV for the 3D diorama camera: telephoto 35° at strategic zooms (keeps the
## flat cartographic footprint/hit-testing stable), widening to 47° at street-level zooms
## so foreground terrain/buildings gain real parallax and miniature-model depth. The
## diorama derives cam_dist from this same value, so ground coverage at the focus point
## is unchanged — only the perspective convergence changes.
static func fov_deg_for_zoom(z: float) -> float:
	if z <= 12.0:
		return 35.0
	var t := clampf((log(z) - log(12.0)) / (log(90.0) - log(12.0)), 0.0, 1.0)
	var s := t * t * (3.0 - 2.0 * t)
	return lerpf(35.0, 47.0, s)


func set_viewport_size(sz: Vector2) -> void:
	if sz.x > 1.0 and sz.y > 1.0:
		viewport_size = sz


func view_center() -> Vector2:
	return viewport_size * 0.5


func view_delta() -> Vector2:
	return view_center() - CENTER


func view_top() -> float:
	return minf(VIEW_TOP, viewport_size.y * 0.12)


func view_bot() -> float:
	return maxf(view_top() + 120.0, viewport_size.y - 66.0)


func screen_pan(ox: float = 0.0) -> Vector2:
	return Vector2(pan.x + ox, pan.y) + view_delta()


func has_active_motion() -> bool:
	return _smoothing or _glide_vel.length_squared() > 9.0 or absf(target_tilt_deg - tilt_offset_deg) > 0.05


static func geo_to_base(coordinate: Vector2) -> Vector2:
	var nx := (coordinate.x - EXTENT[0]) / (EXTENT[2] - EXTENT[0])
	var ny := (EXTENT[3] - coordinate.y) / (EXTENT[3] - EXTENT[1])
	return Vector2(nx * BASE_W, ny * BASE_H + BASE_Y)


func project(coordinate: Vector2) -> Vector2:
	var base := geo_to_base(coordinate)
	return (base - CENTER) * zoom + CENTER


func base_origin(ox: float = 0.0) -> Vector2:
	return Vector2(pan.x + ox, pan.y) + view_delta() + CENTER * (1.0 - zoom)


func unproject(screen: Vector2) -> Vector2:
	var base := (screen - CENTER) / zoom + CENTER
	var nx := base.x / BASE_W
	var ny := (base.y - BASE_Y) / BASE_H
	return Vector2(
		EXTENT[0] + nx * (EXTENT[2] - EXTENT[0]),
		EXTENT[3] - ny * (EXTENT[3] - EXTENT[1])
	)


func screen_rect(geo_rect: Rect2) -> Rect2:
	var tl := project(Vector2(geo_rect.position.x, geo_rect.position.y + geo_rect.size.y))
	var br := project(Vector2(geo_rect.position.x + geo_rect.size.x, geo_rect.position.y))
	return Rect2(tl, br - tl)


func atlas_rect() -> Rect2:
	var tl := project(Vector2(EXTENT[0], EXTENT[3]))
	var br := project(Vector2(EXTENT[2], EXTENT[1]))
	return Rect2(tl, br - tl)


func world_width() -> float:
	return BASE_W * zoom


func tile_offsets(viewport_w: float = -1.0) -> Array:
	var vw: float = viewport_size.x if viewport_w <= 0.0 else viewport_w
	var w := maxf(world_width(), 1.0)
	var base_left: float = view_center().x - w * 0.5 + pan.x
	var k_min := int(floor((-4.0 - (base_left + w)) / w))
	var k_max := int(ceil((vw + 4.0 - base_left) / w))
	var offsets: Array = []
	for k in range(k_min, k_max + 1):
		var ox := float(k) * w
		var left := base_left + ox
		var right := left + w
		if right > -4.0 and left < vw + 4.0:
			offsets.append(ox)
	return offsets


func zoom_at(amount: float, position: Vector2) -> void:
	var next_zoom := clampf(zoom * amount, MIN_ZOOM, MAX_ZOOM)
	var vc := view_center()
	pan = position - vc - (position - vc - pan) * next_zoom / zoom
	zoom = next_zoom
	clamp_pan()
	snap_smooth()


func smooth_zoom_at(amount: float, position: Vector2) -> void:
	var base_z := target_zoom if _smoothing else zoom
	var base_p := target_pan if _smoothing else pan
	var next_zoom := clampf(base_z * amount, MIN_ZOOM, MAX_ZOOM)
	var vc := view_center()
	var offset := position - vc
	_zoom_anchor_offset = offset
	_zoom_anchor_world = (offset - base_p) / maxf(base_z, 0.01)
	_zoom_anchor_active = true
	target_pan = _clamp_pair(next_zoom, offset - _zoom_anchor_world * next_zoom)
	target_zoom = next_zoom
	_glide_vel = Vector2.ZERO
	_smoothing = true


func smooth_tilt_by(delta_deg: float) -> void:
	if not _smoothing:
		target_zoom = zoom
		target_pan = pan
	var base_tilt := target_tilt_deg if _smoothing else tilt_offset_deg
	target_tilt_deg = clampf(base_tilt + delta_deg, MIN_TILT_OFFSET, MAX_TILT_OFFSET)
	_smoothing = true


func _clamp_y_for_zoom(z: float, py: float) -> float:
	var prev_z := zoom
	zoom = z
	var rect := atlas_rect()
	zoom = prev_z
	var vt: float = view_top()
	var vb: float = view_bot()
	var view_h := vb - vt
	var sy0: float = rect.position.y + view_delta().y
	var sy1: float = sy0 + rect.size.y
	if rect.size.y >= view_h:
		var max_pan_y := vt - sy0
		var min_pan_y := vb - sy1
		return clampf(py, min_pan_y, max_pan_y)
	var margin := clampf(16.0, 0.0, maxf(0.0, (view_h - rect.size.y) * 0.45))
	var min_pan_y := vt - sy0 + margin
	var max_pan_y := vb - sy1 - margin
	var lo := minf(min_pan_y, max_pan_y)
	var hi := maxf(min_pan_y, max_pan_y)
	return clampf(py, lo, hi)


func _clamp_pair(z: float, p: Vector2) -> Vector2:
	var w := BASE_W * z
	return Vector2(wrapf(p.x, -w * 0.5, w * 0.5), _clamp_y_for_zoom(z, p.y))


func clamp_pan() -> void:
	var w := world_width()
	pan.x = wrapf(pan.x, -w * 0.5, w * 0.5)
	pan.y = _clamp_y_for_zoom(zoom, pan.y)


func pan_by(delta: Vector2) -> void:
	_glide_vel = Vector2.ZERO
	pan += delta
	if _smoothing:
		var scale_ratio := target_zoom / maxf(zoom, 0.01)
		target_pan = _clamp_pair(target_zoom, target_pan + delta * scale_ratio)
	clamp_pan()


func snap_smooth() -> void:
	target_zoom = zoom
	target_pan = pan
	target_tilt_deg = tilt_offset_deg
	_smoothing = false
	_glide_vel = Vector2.ZERO


func smooth_glide(velocity: Vector2) -> void:
	var speed := velocity.length()
	if speed < 36.0:
		_glide_vel = Vector2.ZERO
		return
	var max_speed := 2400.0
	_glide_vel = velocity * (max_speed / speed) if speed > max_speed else velocity


func reset() -> void:
	zoom = 1.0
	pan = Vector2.ZERO
	tilt_offset_deg = 0.0
	clamp_pan()
	snap_smooth()


func smooth_reset() -> void:
	_zoom_anchor_active = false
	target_zoom = 1.0
	target_pan = _clamp_pair(1.0, Vector2.ZERO)
	target_tilt_deg = 0.0
	_glide_vel = Vector2.ZERO
	_smoothing = true


func focus_point(coord: Vector2, target_zoom_val: float) -> void:
	zoom = clampf(target_zoom_val, MIN_ZOOM, MAX_ZOOM)
	var target := project(coord)
	pan = CENTER - target
	clamp_pan()
	snap_smooth()


func smooth_focus_point(coord: Vector2, target_zoom_val: float) -> void:
	_zoom_anchor_active = false
	var prev_z := zoom
	target_zoom = clampf(target_zoom_val, MIN_ZOOM, MAX_ZOOM)
	zoom = target_zoom
	var target := project(coord)
	zoom = prev_z
	target_pan = _clamp_pair(target_zoom, CENTER - target)
	_glide_vel = Vector2.ZERO
	_smoothing = true


func step_smooth(delta: float) -> bool:
	var dt := clampf(delta, 0.0, 0.08)
	var moved := false
	if _glide_vel.length_squared() > 9.0:
		var step_delta := _glide_vel * dt
		var raw_y := pan.y + step_delta.y
		pan += step_delta
		if _smoothing:
			target_pan = _clamp_pair(target_zoom, target_pan + step_delta * (target_zoom / maxf(zoom, 0.01)))
		clamp_pan()
		if absf(pan.y - raw_y) > 0.25:
			_glide_vel.y = 0.0
		_glide_vel *= exp(-8.2 * dt)
		if _glide_vel.length() < 14.0:
			_glide_vel = Vector2.ZERO
		if not _smoothing:
			target_zoom = zoom
			target_pan = pan
		moved = true
	if _smoothing:
		var t := 1.0 - exp(-18.0 * dt)
		var old_z := maxf(zoom, 0.01)
		var old_w := maxf(world_width(), 1.0)
		var next_z := exp(lerpf(log(old_z), log(maxf(target_zoom, 0.01)), t))
		var next_w := maxf(BASE_W * next_z, 1.0)
		var target_z := maxf(target_zoom, 0.01)
		var target_w := maxf(BASE_W * target_z, 1.0)
		zoom = next_z
		if _zoom_anchor_active:
			# Analytical cursor-locked interpolation: keeps the world point under the mouse 100% stationary across exponential zoom
			pan = _zoom_anchor_offset - _zoom_anchor_world * next_z
		else:
			# Interpolate in world-normalized coordinates so simultaneous zoom + focus never bows/wobbles vertically
			var u_cur := wrapf(pan.x / old_w, -0.5, 0.5)
			var u_tgt := wrapf(target_pan.x / target_w, -0.5, 0.5)
			var du := wrapf(u_tgt - u_cur, -0.5, 0.5)
			var next_x := wrapf((u_cur + du * t) * next_w, -next_w * 0.5, next_w * 0.5)
			var wy_cur := pan.y / old_z
			var wy_tgt := target_pan.y / target_z
			var next_y := lerpf(wy_cur, wy_tgt, t) * next_z
			pan = Vector2(next_x, next_y)
		tilt_offset_deg = lerpf(tilt_offset_deg, target_tilt_deg, t)
		clamp_pan()
		var u_tgt_end := wrapf(target_pan.x / target_w, -0.5, 0.5)
		var u_after := wrapf(pan.x / maxf(world_width(), 1.0), -0.5, 0.5)
		var rem_px := absf(wrapf(u_tgt_end - u_after, -0.5, 0.5)) * next_w
		if absf(target_zoom - zoom) < maxf(0.002, target_zoom * 0.0008) and rem_px < 0.35 and absf(target_pan.y - pan.y) < 0.35 and absf(target_tilt_deg - tilt_offset_deg) < 0.04:
			zoom = target_zoom
			pan = target_pan
			tilt_offset_deg = target_tilt_deg
			clamp_pan()
			_smoothing = false
			_zoom_anchor_active = false
		moved = true
	return moved


static var _hit_kernel_checked := false
static var _hit_kernel: RefCounted = null


static func _get_hit_kernel() -> RefCounted:
	if not _hit_kernel_checked:
		_hit_kernel_checked = true
		if ClassDB.class_exists(&"NativeSimKernel"):
			_hit_kernel = ClassDB.instantiate(&"NativeSimKernel")
	return _hit_kernel


func hit_region(position: Vector2, region_geo_poly: Dictionary, region_geo_bbox: Dictionary, spatial_grid: Dictionary = {}, region_geo_holes: Dictionary = {}, native_hit_payload: Dictionary = {}, hit_rid_table: Array = []) -> String:
	var w := world_width()
	var rel := position - screen_pan(0.0)
	var bx := wrapf(rel.x, CENTER.x - w * 0.5, CENTER.x + w * 0.5)
	var geo := unproject(Vector2(bx, rel.y))
	return hit_region_geo(geo, region_geo_poly, region_geo_bbox, spatial_grid, region_geo_holes, native_hit_payload, hit_rid_table)


func hit_region_base(base_pos: Vector2, region_geo_poly: Dictionary, region_geo_bbox: Dictionary, spatial_grid: Dictionary = {}, region_geo_holes: Dictionary = {}, native_hit_payload: Dictionary = {}, hit_rid_table: Array = []) -> String:
	var nx := fposmod(base_pos.x, BASE_W) / BASE_W
	var ny := (base_pos.y - BASE_Y) / BASE_H
	if ny < 0.0 or ny > 1.0:
		return ""
	var lon: float = lerpf(EXTENT[0], EXTENT[2], nx)
	var lat: float = lerpf(EXTENT[3], EXTENT[1], ny)
	return hit_region_geo(Vector2(lon, lat), region_geo_poly, region_geo_bbox, spatial_grid, region_geo_holes, native_hit_payload, hit_rid_table)


func hit_region_geo(geo: Vector2, region_geo_poly: Dictionary, region_geo_bbox: Dictionary, spatial_grid: Dictionary = {}, region_geo_holes: Dictionary = {}, native_hit_payload: Dictionary = {}, hit_rid_table: Array = []) -> String:
	if not native_hit_payload.is_empty():
		var kernel := _get_hit_kernel()
		if kernel != null:
			native_hit_payload["px"] = geo.x
			native_hit_payload["py"] = geo.y
			var r_idx: int = int(kernel.call(&"hit_test_region_batch", native_hit_payload))
			return str(hit_rid_table[r_idx]) if (r_idx >= 0 and r_idx < hit_rid_table.size()) else ""
	var candidates = null
	if not spatial_grid.is_empty():
		var cx := clampi(int(floor((geo.x + 180.0) / 10.0)), 0, 35)
		var cy := clampi(int(floor((geo.y + 80.0) / 10.0)), 0, 15)
		candidates = spatial_grid.get(cx + cy * 36, [])
	var pool: Array = candidates if candidates != null else region_geo_poly.keys()
	for region_id in pool:
		var bbox: Rect2 = region_geo_bbox[region_id]
		if not bbox.has_point(geo):
			continue
		var ring_holes: Dictionary = region_geo_holes.get(region_id, {})
		var polys: Array = region_geo_poly[region_id]
		for pi in range(polys.size()):
			if not Geometry2D.is_point_in_polygon(geo, polys[pi]):
				continue
			var inside_hole := false
			for hpoly: PackedVector2Array in ring_holes.get(pi, []):
				if Geometry2D.is_point_in_polygon(geo, hpoly):
					inside_hole = true
					break
			if not inside_hole:
				return region_id
	return ""
