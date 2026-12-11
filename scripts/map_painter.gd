extends RefCounted
## Facade coordinating map camera, region layers, cartographic decorations, and the shader-driven atlas stage.

const MapCamera = preload("res://scripts/map/map_camera.gd")
const MapLayers = preload("res://scripts/map/map_layers.gd")
const MapDecorations = preload("res://scripts/map/map_decorations.gd")
const Map3DDiorama = preload("res://scripts/map/map_3d_diorama.gd")

# 2D 政治图交接到 3D 沙盘的倍率区间（中景洲际视角 3.20 起平滑淡入、5.60 完全呈现 3D 地形与山体立体质感）。
const DIORAMA_ZOOM_START := 3.20
const DIORAMA_ZOOM_FULL := 5.60

static func diorama_fade_for_zoom(z: float) -> float:
	return clampf((z - DIORAMA_ZOOM_START) / maxf(0.01, DIORAMA_ZOOM_FULL - DIORAMA_ZOOM_START), 0.0, 1.0)


# 州界细线已按要求移除（保留纯粹国界线与纯净地图视觉）。
static func state_border_alpha(_z: float, _layer_mode: String) -> float:
	return 0.0

var camera := MapCamera.new()
var layers := MapLayers.new()
var decorations := MapDecorations.new()
var diorama := Map3DDiorama.new()

var ui: Control
var theme
var regions: Array = []
var countries: Dictionary = {}
var cities: Array = []
var region_geo_bbox: Dictionary = {}
var country_geo_bbox: Dictionary = {}

var zoom: float = 1.0
var pan := Vector2.ZERO
var tilt_offset_deg: float = 0.0
var layer := "political"
var hover_id := ""
var selected_id := ""
var selected_country := ""
var hover_country := ""

class _BorderTile extends Node2D:
	var segments := PackedVector2Array()

	func _draw() -> void:
		if not segments.is_empty():
			draw_multiline(segments, Color.WHITE, -1.0)


class _VectorFillTile extends Node2D:
	var mesh: Dictionary = {}

	func _draw() -> void:
		if mesh.is_empty():
			return
		var pts: PackedVector2Array = mesh.pts
		if pts.size() >= 3:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), mesh.indices, pts, mesh.cols)


class _VectorTile extends Node2D:
	var mesh: Dictionary = {}
	var inv_zoom: float = 1.0
	var fill_tile: _VectorFillTile
	var fill_rev: int = -1

	func _init() -> void:
		fill_tile = _VectorFillTile.new()
		fill_tile.name = "Fill"
		add_child(fill_tile)

	func set_fill_mesh(m: Dictionary, rev: int) -> void:
		fill_tile.mesh = m
		fill_rev = rev
		fill_tile.queue_redraw()

	func _draw() -> void:
		if mesh.is_empty():
			return
		for b in mesh.batches:
			var w_val: float = float(b.w)
			var draw_w: float = maxf(w_val, float(b.get("min_px", 1.15)) * inv_zoom) if bool(b.get("world_w", false)) else (w_val * inv_zoom)
			if b.has("polylines"):
				for pl: PackedVector2Array in b.polylines:
					if pl.size() >= 2:
						draw_polyline(pl, b.col, draw_w, true)
			else:
				var lpts: PackedVector2Array = b.pts
				if lpts.size() >= 2:
					draw_multiline(lpts, b.col, draw_w)


class _PropTile extends Node2D:
	var mesh: Dictionary = {}

	func _draw() -> void:
		if mesh.is_empty():
			return
		var pts: PackedVector2Array = mesh.pts
		if pts.size() >= 3:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), mesh.indices, pts, mesh.cols)
		var lpts: PackedVector2Array = mesh.lpts
		if lpts.size() >= 2:
			draw_multiline_colors(lpts, mesh.lcols, -1.0)


class _LabelLodLayer extends Node2D:
	var decorations
	var font: Font
	var items: Array = []

	func _draw() -> void:
		if decorations != null and font != null and not items.is_empty():
			decorations.draw_lod_bucket(self, font, items)


class _LabelTile extends Node2D:
	var lod_nodes: Array[_LabelLodLayer] = []

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for i in range(MapDecorations.LABEL_LOD_COUNT):
			var layer_node := _LabelLodLayer.new()
			layer_node.name = "LOD_%d" % i
			layer_node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			add_child(layer_node)
			lod_nodes.append(layer_node)


var _atlas_tex: Texture2D
var _grain_tex: Texture2D
var _dem_tex: Texture2D
var _shader_mat: ShaderMaterial
var _dyn_fill_mat: ShaderMaterial
var _desk_canvas: Control
var _atlas_stage: Control
var _paper_layer: Control
var _border_layer: Control
var _overlay_canvas: Control
var _vector_stage: Control
var _prop_stage: Control
var _label_stage: Control
var _label_canvas: Control
var _label_draw: Control
var _badge_canvas: Control
var _anim_canvas: Control
var _tile_rects: Array[TextureRect] = []
var _border_tiles: Array[_BorderTile] = []
var _vector_tiles: Array[_VectorTile] = []
var _prop_tiles: Array[_PropTile] = []
var _label_tiles: Array[_LabelTile] = []
var _last_desk_size := Vector2(-1.0, -1.0)
var _cached_labels_sig := ""
var _cached_labels: Array = []
var _world_labels_sig := ""
var _colony_canvas: Control = null
var _ethno_canvas: Control = null
var _ethno_groups: Array = []
var _ethno_sig := ""
# 城市/国家徽章的屏幕占位（由 _on_draw_labels 每帧写入），供文化/宗教标签防互压。
var _shared_badges: Array = []
var _strait_hit_rects: Array = []
var hover_strait_id: String = ""
var _world_labels: Dictionary = {}
var _prop_sig := ""
var _prop_zoom: float = -1.0
var _prop_mesh: Dictionary = {}
var _vec_sig := ""
var _vec_inv_zoom: float = -1.0
var _vec_mesh: Dictionary = {}
var _vec_rev: int = 0
var _overlay_dirty := true
var _overlay_drawn_zoom: float = -1.0
var _overlay_drawn_pan := Vector2(9e9, 9e9)
var _labels_dirty := true
var _label_drawn_pan := Vector2(9e9, 9e9)
var _label_drawn_zoom: float = -1.0
var _label_drawn_offsets: int = -1
var _last_stage_zoom: float = -1.0
var _last_frame_sig := ""
var _last_badge_sig := ""
var _had_2d_anim := false
var pan_dragging: bool = false


# 宿主可能是测试用的裸 Control（没有 sim 属性），统一走安全读取避免运行时报错中断 sync_stage。
func _sim_ref():
	if ui == null or not is_instance_valid(ui):
		return null
	return ui.get("sim")


func _init(host: Control, ui_theme = null) -> void:
	ui = host
	theme = ui_theme
	layers.load_world_data()
	# 任务#14：加载几何时缓存各地区投影面积，供人口密度图层折算（只加字段不改几何）。
	layers.cache_region_areas()
	regions = layers.regions
	countries = layers.countries
	cities = layers.cities
	region_geo_bbox = layers.region_geo_bbox
	country_geo_bbox = layers.country_geo_bbox
	decorations.init_lookups(countries)

	if ResourceLoader.exists("res://assets/world_atlas.png"):
		_atlas_tex = load("res://assets/world_atlas.png")
	if ResourceLoader.exists("res://assets/map-grain.png"):
		_grain_tex = load("res://assets/map-grain.png")
	if ResourceLoader.exists("res://assets/world_dem.png"):
		_dem_tex = load("res://assets/world_dem.png")
	if ResourceLoader.exists("res://shaders/map_paper.gdshader"):
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = load("res://shaders/map_paper.gdshader")
		if _grain_tex != null:
			_shader_mat.set_shader_parameter("grain_tex", _grain_tex)
		if _dem_tex != null:
			_shader_mat.set_shader_parameter("dem_tex", _dem_tex)
			_shader_mat.set_shader_parameter("has_dem_tex", 1.0)
	if ResourceLoader.exists("res://shaders/map_dyn_fill.gdshader"):
		_dyn_fill_mat = ShaderMaterial.new()
		_dyn_fill_mat.shader = load("res://shaders/map_dyn_fill.gdshader")
		if _dem_tex != null:
			_dyn_fill_mat.set_shader_parameter("dem_tex", _dem_tex)
		if _grain_tex != null:
			_dyn_fill_mat.set_shader_parameter("grain_tex", _grain_tex)
		_dyn_fill_mat.set_shader_parameter("base_y", MapCamera.BASE_Y)
		_dyn_fill_mat.set_shader_parameter("base_w", MapCamera.BASE_W)
		_dyn_fill_mat.set_shader_parameter("base_h", MapCamera.BASE_H)
		_dyn_fill_mat.set_shader_parameter("relief_enable", 1.0)

	if ui != null and is_instance_valid(ui):
		attach_stage(ui)


func attach_stage(parent: Control) -> void:
	if _desk_canvas != null and is_instance_valid(_desk_canvas):
		return
	_desk_canvas = Control.new()
	_desk_canvas.name = "DeskBackdrop"
	_desk_canvas.z_index = -3
	_desk_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desk_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_desk_canvas.draw.connect(_on_draw_desk)
	parent.add_child(_desk_canvas)

	_atlas_stage = Control.new()
	_atlas_stage.name = "AtlasStage"
	_atlas_stage.z_index = -2
	_atlas_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_atlas_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_atlas_stage)

	_paper_layer = Control.new()
	_paper_layer.name = "PaperAtlasLayer"
	_paper_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_atlas_stage.add_child(_paper_layer)

	_border_layer = Control.new()
	_border_layer.name = "BorderAtlasLayer"
	_border_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_border_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_atlas_stage.add_child(_border_layer)

	# Dynamic 2D territory fills & borders sit directly over the 2D paper atlas and UNDERNEATH Diorama3D
	# so mid-zoom 2D->3D crossfade NEVER exposes stale 1836 baked countries or overlays flat 2D on top of 3D!
	_vector_stage = Control.new()
	_vector_stage.name = "VectorStage"
	_vector_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vector_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_atlas_stage.add_child(_vector_stage)

	diorama.attach(_atlas_stage, layers, _atlas_tex, _grain_tex)
	var pol_t: Texture2D = diorama.get_political_texture()
	if pol_t != null:
		if _shader_mat != null:
			_shader_mat.set_shader_parameter("pol_tex", pol_t)
			_shader_mat.set_shader_parameter("has_pol_tex", 1.0)
		if _dyn_fill_mat != null:
			_dyn_fill_mat.set_shader_parameter("pol_tex", pol_t)
			_dyn_fill_mat.set_shader_parameter("has_pol_tex", 1.0)

	_ensure_tile_pools(3)
	_ensure_vector_pool(_tile_rects.size())

	_ethno_canvas = Control.new()
	_ethno_canvas.name = "EthnoLabels"
	_ethno_canvas.z_index = 5
	_ethno_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ethno_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ethno_canvas.draw.connect(_on_draw_ethno)
	parent.add_child(_ethno_canvas)
	_ethno_canvas.visible = false

	_colony_canvas = Control.new()
	_colony_canvas.name = "ColonyTargets"
	_colony_canvas.z_index = 6
	_colony_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_colony_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_colony_canvas.draw.connect(_on_draw_colony)
	parent.add_child(_colony_canvas)
	_colony_canvas.visible = false

	_overlay_canvas = Control.new()
	_overlay_canvas.name = "MapOverlay"
	_overlay_canvas.z_index = -1
	_overlay_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_canvas.draw.connect(_on_draw_overlay)
	parent.add_child(_overlay_canvas)

	_prop_stage = Control.new()
	_prop_stage.name = "PropStage"
	_prop_stage.z_index = -1
	_prop_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prop_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_prop_stage)

	_ensure_prop_pool(_tile_rects.size())

	_label_stage = Control.new()
	_label_stage.name = "LabelStage"
	_label_stage.z_index = -1
	_label_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_label_stage)

	_ensure_label_pool(_tile_rects.size())

	_label_canvas = Control.new()
	_label_canvas.name = "MapLabels"
	_label_canvas.z_index = -1
	_label_canvas.clip_contents = true
	_label_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_label_canvas)

	_label_draw = Control.new()
	_label_draw.name = "LabelDraw"
	_label_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label_draw.draw.connect(_on_draw_labels)
	_label_canvas.add_child(_label_draw)

	_badge_canvas = Control.new()
	_badge_canvas.name = "MapBadges"
	_badge_canvas.z_index = -1
	_badge_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_badge_canvas.draw.connect(_on_draw_badges)
	parent.add_child(_badge_canvas)

	_anim_canvas = Control.new()
	_anim_canvas.name = "MapAnimations"
	_anim_canvas.z_index = -1
	_anim_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anim_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_anim_canvas.draw.connect(_on_draw_anim)
	parent.add_child(_anim_canvas)
	sync_stage()


func _ensure_tile_pools(need: int) -> void:
	if _atlas_stage == null or not is_instance_valid(_atlas_stage):
		return
	while _tile_rects.size() < need:
		var idx := _tile_rects.size()
		var tr := TextureRect.new()
		tr.name = "AtlasTile_%d" % idx
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.texture = _atlas_tex
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		if _shader_mat != null:
			tr.material = _shader_mat
		tr.visible = false
		_paper_layer.add_child(tr)
		_tile_rects.append(tr)
	while _border_tiles.size() < need:
		var bidx := _border_tiles.size()
		var bt := _BorderTile.new()
		bt.name = "BordersTile_%d" % bidx
		bt.segments = layers.border_segments
		bt.visible = false
		_border_layer.add_child(bt)
		_border_tiles.append(bt)


func _ensure_prop_pool(need: int) -> void:
	if _prop_stage == null or not is_instance_valid(_prop_stage):
		return
	while _prop_tiles.size() < need:
		var idx := _prop_tiles.size()
		var pt := _PropTile.new()
		pt.name = "PropTile_%d" % idx
		pt.mesh = _prop_mesh
		pt.visible = false
		_prop_stage.add_child(pt)
		_prop_tiles.append(pt)


func _ensure_vector_pool(need: int) -> void:
	if _vector_stage == null or not is_instance_valid(_vector_stage):
		return
	while _vector_tiles.size() < need:
		var idx := _vector_tiles.size()
		var vt := _VectorTile.new()
		vt.name = "VectorTile_%d" % idx
		vt.mesh = _vec_mesh
		vt.visible = false
		_vector_stage.add_child(vt)
		_vector_tiles.append(vt)


func _ensure_label_pool(need: int) -> void:
	if _label_stage == null or not is_instance_valid(_label_stage):
		return
	while _label_tiles.size() < need:
		var idx := _label_tiles.size()
		var lt := _LabelTile.new()
		lt.name = "LabelTile_%d" % idx
		lt.visible = false
		_bind_label_tile(lt)
		_label_stage.add_child(lt)
		_label_tiles.append(lt)


func _bind_label_tile(lt: _LabelTile) -> void:
	var font: Font = _world_labels.get("font", null)
	var buckets: Array = _world_labels.get("buckets", [])
	for li in range(lt.lod_nodes.size()):
		var ln := lt.lod_nodes[li]
		ln.decorations = decorations
		ln.font = font
		ln.items = buckets[li] if li < buckets.size() else []
		ln.queue_redraw()


func _on_draw_ethno() -> void:
	if _ethno_canvas == null or _ethno_groups.is_empty():
		return
	var font: Font = null
	if theme != null and theme.display != null:
		font = theme.display
	elif theme != null:
		font = theme.body
	if font == null:
		return
	var vw: float = ui.size.x if ui.size.x > 0.0 else 1600.0
	var vh: float = ui.size.y if ui.size.y > 0.0 else 1000.0
	var z: float = camera.zoom
	var panel_open: bool = bool(ui.right_panel_open)
	# 与国名/城市标签同一条嵌入管线：camera.project 是无平移投影，必须补偿
	# screen_pan（并按世界拷贝逐块绘制），且钳制进地图框（排除右侧面板与顶部
	# HUD 遮挡带），文化/宗教名才能像国名一样嵌在地图上而不是浮空出图。
	var offsets := camera.tile_offsets(vw)
	var max_x: float = (vw - 336.0) if panel_open else (vw - 20.0)
	var placed: Array = []
	# 城市徽章/国家牌匾的屏幕占位（真实屏幕坐标）同样占用，避免文化名压在徽章上。
	for sb_v in _shared_badges:
		if sb_v is Rect2:
			placed.append(sb_v)
	for g in _ethno_groups:
		var nm: String = str(g.name)
		if nm == "":
			continue
		var fsize: int = clampi(int(round((11.0 + log(float(g.pop) + 1.0) * 2.4) * clampf(0.85 + (z - 1.0) * 0.10, 0.85, 2.0))), 10, 30)
		var tw: float = font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var p0: Vector2 = camera.project(g.center)
		for ox in offsets:
			var p: Vector2 = p0 + camera.screen_pan(float(ox))
			if p.x < 68.0 or p.x > max_x or p.y < 86.0 or p.y > vh - 76.0:
				continue
			var pos := Vector2(p.x - tw * 0.5, p.y + fsize * 0.36)
			var box := Rect2(Vector2(pos.x - 9.0, pos.y - float(fsize) - 3.0), Vector2(tw + 18.0, float(fsize) + 10.0))
			var blocked := false
			for pb in placed:
				if (pb as Rect2).intersects(box):
					blocked = true
					break
			if blocked:
				continue
			placed.append(box)
			_ethno_canvas.draw_string_outline(font, pos, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 3, Color(0.99, 0.97, 0.90, 0.62))
			_ethno_canvas.draw_string(font, pos, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.15, 0.13, 0.11, 0.78))


func _on_draw_colony() -> void:
	if _colony_canvas == null or ui == null:
		return
	var vw: float = ui.size.x if ui.size.x > 0.0 else 1600.0
	var vh: float = ui.size.y if ui.size.y > 0.0 else 1000.0
	var tg: Dictionary = ui.get("colony_targets") if ui.get("colony_targets") is Dictionary else {}
	var proj_fn := Callable(diorama, "project_base_to_screen") if (diorama != null and diorama.is_perspective_active()) else Callable()
	if not tg.is_empty():
		decorations.draw_colony_targets(_colony_canvas, camera, layers, tg, 0.0, vw, vh, proj_fn)
	var lo: Dictionary = ui.get("lens_overlay") if ui.get("lens_overlay") is Dictionary else {}
	if not lo.is_empty():
		decorations.draw_lens_overlay(_colony_canvas, camera, layers, theme, lo, vw, vh, proj_fn)


func _sync_viewport() -> void:
	if ui != null and ui.size.x > 1.0 and ui.size.y > 1.0:
		camera.set_viewport_size(ui.size)


func set_viewport_size(view_size: Vector2) -> void:
	if view_size.x > 1.0 and view_size.y > 1.0:
		_sync_camera()
		camera.set_viewport_size(view_size)
		camera.clamp_pan()
		_pull_camera()
		sync_stage()


func _sync_camera() -> void:
	_sync_viewport()
	camera.zoom = zoom
	camera.pan = pan
	camera.tilt_offset_deg = tilt_offset_deg


func _pull_camera() -> void:
	zoom = camera.zoom
	pan = camera.pan
	tilt_offset_deg = camera.tilt_offset_deg


func is_diorama_active() -> bool:
	return diorama.is_active()


func smooth_tilt_by(delta_deg: float) -> void:
	if not camera._smoothing or absf(zoom - camera.zoom) > 1e-4 or pan.distance_to(camera.pan) > 0.05 or absf(tilt_offset_deg - camera.tilt_offset_deg) > 0.05:
		_sync_camera()
	else:
		_sync_viewport()
	camera.smooth_tilt_by(delta_deg)


func is_camera_smoothing() -> bool:
	return camera.has_active_motion()


func snap_camera() -> void:
	_sync_camera()
	camera.snap_smooth()


func smooth_glide(velocity: Vector2) -> void:
	if not camera._smoothing or absf(zoom - camera.zoom) > 1e-4 or pan.distance_to(camera.pan) > 0.05:
		_sync_camera()
	else:
		_sync_viewport()
	camera.smooth_glide(velocity)


func invalidate_labels() -> void:
	_world_labels_sig = ""
	_cached_labels_sig = ""
	queue_overlay_redraw(true)


# 割地 / 吞并 / 和约签订后调用：清掉所有按 owner 缓存的图层，
# 保证 2D 政治填充、动态国界、3D 国境线 mesh 与政治色贴图立刻按新归属重建。
func invalidate_territory() -> void:
	if layers != null:
		layers.invalidate_territory()
	if diorama != null:
		diorama.invalidate_territory()
	_vec_sig = ""
	_prop_sig = ""
	_world_labels_sig = ""
	_cached_labels_sig = ""
	_overlay_dirty = true
	_labels_dirty = true
	queue_overlay_redraw(true)


func find_region(id: String) -> Dictionary:
	return layers.region_index.get(id, {})


func world_width() -> float:
	_sync_camera()
	return camera.world_width()


func project(coordinate: Vector2) -> Vector2:
	_sync_camera()
	return camera.project(coordinate)


func world_to_screen(tile_point: Vector2) -> Vector2:
	_sync_camera()
	var w := maxf(camera.world_width(), 1.0)
	var vc := camera.view_center()
	var sp := camera.screen_pan(0.0)
	return Vector2(vc.x + wrapf(tile_point.x + sp.x - vc.x, -w * 0.5, w * 0.5), tile_point.y + sp.y)


func hit_strait(position: Vector2) -> String:
	for i in range(_strait_hit_rects.size() - 1, -1, -1):
		var item: Dictionary = _strait_hit_rects[i]
		var r: Rect2 = item.get("rect", Rect2())
		if r.has_point(position):
			return str(item.get("id", ""))
	return ""


func hit_region(position: Vector2) -> String:
	if ui != null and _sim_ref() != null:
		layers.sync_dynamic_world(_sim_ref())
	layers.ensure_native_hit_index()
	_sync_camera()
	# 拾取与视觉用同一阈值：3D 射线拾取只在透视画面真正接管（fade>=0.35）后启用，
	# 过渡带内屏幕显示的仍是 2D 平面图，用透视射线命中的会是错位区域。
	if diorama.is_perspective_active() and diorama.fade_amount() >= 0.35:
		var base_hit := diorama.screen_to_base(position)
		if not is_finite(base_hit.x):
			return ""
		return camera.hit_region_base(base_hit, layers.region_geo_poly, region_geo_bbox, layers.spatial_grid, layers.region_geo_holes, layers.native_hit_payload, layers.hit_rid_table)
	return camera.hit_region(position, layers.region_geo_poly, region_geo_bbox, layers.spatial_grid, layers.region_geo_holes, layers.native_hit_payload, layers.hit_rid_table)


func zoom_at(amount: float, position: Vector2) -> void:
	_sync_camera()
	camera.zoom_at(amount, position)
	camera.snap_smooth()
	_pull_camera()
	sync_stage()


func smooth_zoom_at(amount: float, position: Vector2) -> void:
	if not camera._smoothing or absf(zoom - camera.zoom) > 1e-4 or pan.distance_to(camera.pan) > 0.05:
		_sync_camera()
	else:
		_sync_viewport()
	var z_pos := position
	if diorama.is_perspective_active():
		var base_hit := diorama.screen_to_base(position)
		if is_finite(base_hit.x):
			var target_bx: float = MapCamera.CENTER.x - camera.pan.x / maxf(camera.zoom, 0.1)
			var target_by: float = MapCamera.CENTER.y - camera.pan.y / maxf(camera.zoom, 0.1)
			var dx_b := wrapf(base_hit.x - target_bx, -MapCamera.BASE_W * 0.5, MapCamera.BASE_W * 0.5)
			z_pos = camera.view_center() + Vector2(dx_b, base_hit.y - target_by) * camera.zoom
	camera.smooth_zoom_at(amount, z_pos)


func pan_by(delta: Vector2, defer_sync: bool = false) -> void:
	if delta.is_zero_approx():
		return
	if not camera._smoothing or absf(zoom - camera.zoom) > 1e-4 or pan.distance_to(camera.pan) > 0.05:
		_sync_camera()
	else:
		_sync_viewport()
	var adj := delta
	if diorama.is_perspective_active() and zoom >= 2.25:
		var pitch_rad := deg_to_rad(MapCamera.pitch_deg_for_zoom(zoom, tilt_offset_deg))
		adj.y /= maxf(sin(pitch_rad), 0.38)
	camera.pan_by(adj)
	_pull_camera()
	if not defer_sync:
		sync_stage()


func clamp_pan() -> void:
	_sync_camera()
	camera.clamp_pan()
	camera.snap_smooth()
	_pull_camera()
	sync_stage()


func reset_camera() -> void:
	_sync_viewport()
	camera.reset()
	camera.snap_smooth()
	_pull_camera()
	sync_stage()


func smooth_reset_camera() -> void:
	if not camera._smoothing or absf(zoom - camera.zoom) > 1e-4 or pan.distance_to(camera.pan) > 0.05:
		_sync_camera()
	else:
		_sync_viewport()
	camera.smooth_reset()


func focus_region(id: String) -> void:
	var region := find_region(id)
	if region.is_empty():
		return
	selected_id = id
	_sync_camera()
	camera.focus_point(Vector2(region.center[0], region.center[1]), 4.2)
	camera.snap_smooth()
	_pull_camera()
	sync_stage()


func smooth_focus_region(id: String) -> void:
	var region := find_region(id)
	if region.is_empty():
		return
	selected_id = id
	if not camera._smoothing or absf(zoom - camera.zoom) > 1e-4 or pan.distance_to(camera.pan) > 0.05:
		_sync_camera()
	camera.smooth_focus_point(Vector2(region.center[0], region.center[1]), 4.2)


func focus_country(id: String) -> void:
	var meta: Dictionary = countries.get(id, {})
	if meta.is_empty():
		return
	_sync_camera()
	camera.focus_point(Vector2(meta.center[0], meta.center[1]), 1.8)
	camera.snap_smooth()
	_pull_camera()
	sync_stage()


func smooth_focus_country(id: String) -> void:
	var meta: Dictionary = countries.get(id, {})
	if meta.is_empty():
		return
	if not camera._smoothing or absf(zoom - camera.zoom) > 1e-4 or pan.distance_to(camera.pan) > 0.05:
		_sync_camera()
	camera.smooth_focus_point(Vector2(meta.center[0], meta.center[1]), 1.8)


func step(delta: float, advance_map_anim: bool = true) -> void:
	var was_moving: bool = camera.has_active_motion()
	if was_moving:
		if absf(zoom - camera.zoom) > 1e-4 or pan.distance_to(camera.pan) > 0.05:
			_sync_camera()
			camera.snap_smooth()
		else:
			_sync_viewport()
			camera.step_smooth(delta)
			_pull_camera()
			sync_stage()
			if not camera.has_active_motion():
				finish_pan()
	if advance_map_anim:
		diorama.step(delta)
		var has_2d := _has_active_2d_anim()
		if has_2d:
			decorations.step_animation(delta)
			_had_2d_anim = true
			if _anim_canvas != null and is_instance_valid(_anim_canvas):
				_anim_canvas.queue_redraw()
		elif _had_2d_anim:
			_had_2d_anim = false
			if _anim_canvas != null and is_instance_valid(_anim_canvas):
				_anim_canvas.queue_redraw()


func _has_active_2d_anim() -> bool:
	if layer == "trade":
		return true
	if ui == null or _sim_ref() == null:
		return false
	var sim = _sim_ref()
	if not sim.conflict.state.is_empty() or not sim.mass_migrations.is_empty():
		return true
	for a in sim.armies:
		var apath: Array = a.get("path", [])
		if not apath.is_empty():
			return true
	return false


func finish_pan() -> void:
	pan_dragging = false
	_labels_dirty = true
	if _label_draw != null and is_instance_valid(_label_draw):
		_label_draw.position = Vector2.ZERO
		_label_draw.queue_redraw()
	elif _label_canvas != null and is_instance_valid(_label_canvas):
		_label_canvas.queue_redraw()


func queue_overlay_redraw(labels_dirty: bool = false) -> void:
	_overlay_dirty = true
	_vec_sig = ""
	_last_badge_sig = ""
	if _overlay_canvas != null and is_instance_valid(_overlay_canvas):
		_overlay_canvas.queue_redraw()
	if labels_dirty:
		_labels_dirty = true
		if _label_draw != null and is_instance_valid(_label_draw):
			_label_draw.position = Vector2.ZERO
			_label_draw.queue_redraw()
		elif _label_canvas != null and is_instance_valid(_label_canvas):
			_label_canvas.queue_redraw()
	else:
		_vec_sig = ""
	if _badge_canvas != null and is_instance_valid(_badge_canvas):
		_badge_canvas.queue_redraw()
	if _anim_canvas != null and is_instance_valid(_anim_canvas):
		_anim_canvas.queue_redraw()


func _prop_tier(z: float) -> int:
	if z < 1.15:
		return 0
	if z < 1.28:
		return 1
	if z <= 2.0:
		return 2
	return 3


func sync_stage() -> void:
	if ui != null and _sim_ref() != null:
		layers.sync_dynamic_world(_sim_ref())
	_sync_camera()
	var view_w := ui.size.x if ui != null and ui.size.x > 0.0 else 1600.0
	var view_h := ui.size.y if ui != null and ui.size.y > 0.0 else 1000.0
	var ar := camera.atlas_rect()
	var offsets := camera.tile_offsets(view_w)
	_ensure_tile_pools(maxi(3, offsets.size()))
	_ensure_vector_pool(maxi(3, offsets.size()))
	_ensure_prop_pool(maxi(3, offsets.size()))
	_ensure_label_pool(maxi(3, offsets.size()))
	var cold := 0.0
	if ui != null and _sim_ref() != null and _sim_ref().has_method("cold_level"):
		cold = float(_sim_ref().cold_level())
	# 整州联动悬停高亮：当处于殖民透镜或殖民瞄准时，悬停某州的任意部落地块会同步高亮该完整州的所有部落地块。
	var lhg_map: Dictionary = {}
	var lhg_sig := ""
	if hover_id != "" and ui != null:
		var lo_h: Dictionary = ui.get("lens_overlay") if ui.get("lens_overlay") is Dictionary else {}
		if lo_h.has(hover_id):
			var sg_h: String = str(lo_h[hover_id].get("state_group", ""))
			if sg_h != "":
				lhg_sig = "lens:" + sg_h
				for k_rid in lo_h.keys():
					if str(lo_h[k_rid].get("state_group", "")) == sg_h:
						lhg_map[str(k_rid)] = true
		elif bool(ui.get("_awaiting_colony_target")) and _sim_ref() != null:
			var sim_h = _sim_ref()
			var ps_h: String = str(sim_h.regions_meta.get(hover_id, {}).get("parent_state", ""))
			if ps_h != "":
				lhg_sig = "aim:" + ps_h
				for k_rid2 in sim_h.regions_meta.keys():
					if str(sim_h.regions_meta[k_rid2].get("parent_state", "")) == ps_h:
						var own_h: String = str(sim_h.owners.get(k_rid2, ""))
						if own_h == "" or sim_h.is_colonizable_owner(own_h):
							lhg_map[str(k_rid2)] = true
	layers.lens_hover_group = lhg_map
	layers.lens_hover_sig = lhg_sig
	# 统一注入延迟后的 3D 接管区间，保证 2D/3D 交叉淡入与所有 LOD 使用同一把尺子。
	diorama.set_zoom_schedule(DIORAMA_ZOOM_START, DIORAMA_ZOOM_FULL)
	diorama.is_panning = pan_dragging
	diorama.sync(camera, zoom, pan, view_w, view_h, _sim_ref() if ui != null else null, layers, layer, selected_id, hover_id, selected_country, hover_country)
	var dio_fade: float = diorama.fade_amount()
	# Fade 2D overlays cleanly to exact 0.0 so no orthographic ghost mask sits over the 3D scene
	var use_persp_lbl: bool = diorama.is_perspective_active() and dio_fade > 0.005
	var fade_2d: float = clampf(1.0 - smoothstep(0.0, 0.88, dio_fade), 0.0, 1.0)
	var label_2d_fade: float = 0.0 if use_persp_lbl else 1.0
	var paper_vis_a: float = clampf(1.0 - smoothstep(0.95, 1.0, dio_fade), 0.0, 1.0)

	if _paper_layer != null and is_instance_valid(_paper_layer):
		# Keep solid antique parchment paper map beneath Diorama3D until 3D takeover finishes (no desk bleed-through)
		_paper_layer.visible = paper_vis_a > 0.01
		if _paper_layer.visible:
			_paper_layer.modulate = Color(1.0, 1.0, 1.0, paper_vis_a)
	if paper_vis_a > 0.01:
		if _sim_ref() != null and (dio_fade > 0.005 or layer != "political" or not layers._dyn_owners_sig.is_empty()):
			diorama.ensure_political_texture(_sim_ref(), layers, layer)
		if _shader_mat != null:
			_shader_mat.set_shader_parameter("cold_level", cold)
			_shader_mat.set_shader_parameter("zoom_level", zoom)
			_shader_mat.set_shader_parameter("white_base", 1.0 if layer != "political" else 0.0)
		for i in range(_tile_rects.size()):
			var tr := _tile_rects[i]
			if i < offsets.size() and _atlas_tex != null:
				tr.visible = true
				var sp := camera.screen_pan(float(offsets[i]))
				tr.position = Vector2(ar.position.x + sp.x, ar.position.y + sp.y)
				tr.size = Vector2(maxf(1.0, ar.size.x), ar.size.y)
			else:
				tr.visible = false
	if paper_vis_a > 0.01 and _dyn_fill_mat != null:
		_dyn_fill_mat.set_shader_parameter("cold_level", cold)
		_dyn_fill_mat.set_shader_parameter("zoom_level", zoom)

	var border_alpha := state_border_alpha(zoom, layer) * fade_2d
	var show_borders := border_alpha > 0.01 and not layers.border_segments.is_empty()
	var border_col := Color(0.24, 0.20, 0.16, border_alpha)
	var bscale := Vector2(zoom, zoom)
	for i in range(_border_tiles.size()):
		var bt := _border_tiles[i]
		if show_borders and i < offsets.size():
			bt.visible = true
			bt.position = camera.base_origin(float(offsets[i]))
			bt.scale = bscale
			bt.modulate = border_col
		else:
			bt.visible = false

	if ui != null and _sim_ref() != null and not _vector_tiles.is_empty():
		if paper_vis_a <= 0.01:
			# Full 3D diorama mode (paper layer hidden): skip CPU 2D political vector/hatch rebuilds completely!
			for i in range(_vector_tiles.size()):
				_vector_tiles[i].visible = false
		else:
			var sim_v = _sim_ref()
			var col_sig: String = sim_v.colony_map_signature()
			var ai_col_cnt := 0
			for ai_v in sim_v.ai_ledgers:
				if str(ai_v) == str(sim_v.player):
					continue
				var acols: Dictionary = sim_v.ai_ledgers[ai_v].get("diplo", {}).get("colonies", {})
				ai_col_cnt += acols.size()
			var war_sig := "%s|%s|%.0f" % [str(sim_v.conflict.state.get("target", "")), str(sim_v.conflict.state.get("goal_region", "")), float(sim_v.conflict.state.get("occupation", 0.0))] if not sim_v.conflict.state.is_empty() else ""
			var has_hatch: bool = (not sim_v.colonies.is_empty()) or (ai_col_cnt > 0) or (war_sig != "")
			var hatch_zb: int = int(round(log(maxf(zoom, 0.25)) * 3.0)) if has_hatch else 0
			var wk_v: int = int(sim_v.week) if not (layer in ["political", "diplomacy", "culture", "religion"]) else 0
			var vsig := "%s|%d|%s|%s|%s|%s|%s|%s|%d|%d|%s|%s|%d|%d" % [layer, hatch_zb, selected_id, hover_id, layers.lens_hover_sig, selected_country, hover_country, str(sim_v.player), int(sim_v.world_state_rev), int(sim_v.topology_rev), col_sig, war_sig, wk_v, int(layers._last_owner_hash)]
			var vec_rebuilt := (not pan_dragging or _vec_sig == "") and (vsig != _vec_sig)
			if vec_rebuilt:
				_vec_sig = vsig
				_vec_mesh = layers.build_vector_overlay(zoom, sim_v, layer, hover_id, selected_id, selected_country, hover_country)
				_vec_rev += 1
			var has_vec: bool = not _vec_mesh.is_empty() and ((_vec_mesh.pts as PackedVector2Array).size() >= 3 or not (_vec_mesh.batches as Array).is_empty())
			var cur_inv_z: float = 1.0 / maxf(zoom, 0.01)
			var cam_busy_vec: bool = pan_dragging or camera.has_active_motion()
			var z_tol_vec: float = 0.16 if cam_busy_vec else 0.05
			var width_changed: bool = has_vec and dio_fade <= 0.05 and (_vec_inv_zoom <= 0.0 or absf(cur_inv_z - _vec_inv_zoom) / maxf(_vec_inv_zoom, 0.001) > z_tol_vec)
			if width_changed or vec_rebuilt:
				_vec_inv_zoom = cur_inv_z
			for i in range(_vector_tiles.size()):
				var vt := _vector_tiles[i]
				if has_vec and i < offsets.size():
					vt.visible = true
					vt.position = camera.base_origin(float(offsets[i]))
					vt.scale = bscale
					# Keep dynamic 2D political fill locked to paper_vis_a so baked 1836 atlas countries NEVER bleed through mid-zoom crossfade!
					vt.modulate = Color(1.0, 1.0, 1.0, paper_vis_a)
					vt.inv_zoom = cur_inv_z
					if vt.fill_tile != null:
						var want_mat: Material = _dyn_fill_mat if (layer == "political" and _dyn_fill_mat != null) else null
						if vt.fill_tile.material != want_mat:
							vt.fill_tile.material = want_mat
					if vt.fill_rev != _vec_rev:
						vt.set_fill_mesh(_vec_mesh, _vec_rev)
					if vec_rebuilt or width_changed or vt.mesh.is_empty():
						vt.mesh = _vec_mesh
						vt.queue_redraw()
				else:
					vt.visible = false

	if _colony_canvas != null:
		var aim_tg: Dictionary = ui.get("colony_targets") if (ui != null and ui.get("colony_targets") is Dictionary) else {}
		var lens_tg: Dictionary = ui.get("lens_overlay") if (ui != null and ui.get("lens_overlay") is Dictionary) else {}
		_colony_canvas.visible = (not aim_tg.is_empty()) or (not lens_tg.is_empty())
		if _colony_canvas.visible:
			_colony_canvas.queue_redraw()

	var ethno_mode: bool = layer == "culture" or layer == "religion"
	if _ethno_canvas != null:
		_ethno_canvas.visible = false
		_ethno_groups = []
		_ethno_sig = ""

	if theme != null and not _label_tiles.is_empty():
		var player_s := str(_sim_ref().player) if ui != null and _sim_ref() != null else ""
		var wrev_i: int = int(_sim_ref().world_state_rev) if ui != null and _sim_ref() != null else 0
		var wsig := "%s|%d|%d|%s" % [layer if ethno_mode else "world", layers.labels_revision, wrev_i if ethno_mode else 0, player_s]
		if wsig != _world_labels_sig:
			_world_labels_sig = wsig
			if ethno_mode and _sim_ref() != null:
				_world_labels = decorations.build_ethno_world_labels(layers, _sim_ref(), layer, theme)
			else:
				_world_labels = decorations.build_world_labels(layers, _sim_ref() if ui != null else null, theme)
			for lt in _label_tiles:
				_bind_label_tile(lt)
			_cached_labels_sig = ""
			_labels_dirty = true
		for i in range(_label_tiles.size()):
			var lt := _label_tiles[i]
			if label_2d_fade > 0.01 and i < offsets.size() and not _world_labels.is_empty():
				lt.visible = true
				lt.position = camera.base_origin(float(offsets[i]))
				lt.scale = bscale
				for li in range(lt.lod_nodes.size()):
					var a := MapDecorations.lod_alpha(li, MapDecorations.lod_zoom(zoom)) * label_2d_fade
					var ln := lt.lod_nodes[li]
					ln.visible = (a > 0.01)
					if ln.visible:
						ln.modulate = Color(1.0, 1.0, 1.0, a)
			else:
				lt.visible = false

	if _prop_stage != null and is_instance_valid(_prop_stage):
		_prop_stage.visible = fade_2d > 0.02
		_prop_stage.modulate = Color(1.0, 1.0, 1.0, fade_2d)
	if ui != null and _sim_ref() != null and not _prop_tiles.is_empty() and fade_2d > 0.02:
		var tier := _prop_tier(zoom)
		var topo_i: int = int(_sim_ref().topology_rev)
		var suez_i := 1 if ("build_suez" in _sim_ref().completed_decisions) else 0
		var panama_i := 1 if ("build_panama" in _sim_ref().completed_decisions) else 0
		var psig := "%s|%s|%d|%d|%d|%d|%d" % [layer, _sim_ref().player, tier, topo_i, suez_i, panama_i, int(layers._last_owner_hash)]
		if layer == "trade":
			psig += "|%s|%s|%s|%s" % [str(_sim_ref().trade_partners), str(_sim_ref().trade_pacts), str(_sim_ref().treaty_ports), str(_sim_ref().embargoes)]
		var z_tol := 0.15 if tier == 3 else 0.30
		var cam_busy := pan_dragging or camera.has_active_motion() or (_last_stage_zoom > 0.0 and absf(zoom - _last_stage_zoom) > 1e-4)
		if _prop_zoom <= 0.0 or (not cam_busy and (psig != _prop_sig or absf(zoom - _prop_zoom) / _prop_zoom > z_tol)):
			_prop_sig = psig
			_prop_zoom = zoom
			_prop_mesh = decorations.build_world_prop_mesh(zoom, layers, _sim_ref(), layer, countries, cities)
			for pt in _prop_tiles:
				pt.mesh = _prop_mesh
				pt.queue_redraw()
		var ps := zoom / maxf(_prop_zoom, 0.01)
		var pscale := Vector2(ps, ps)
		var poff := MapCamera.CENTER * (1.0 - ps)
		var has_mesh: bool = not _prop_mesh.is_empty() and ((_prop_mesh.pts as PackedVector2Array).size() >= 3 or (_prop_mesh.lpts as PackedVector2Array).size() >= 2)
		for i in range(_prop_tiles.size()):
			var pt := _prop_tiles[i]
			if has_mesh and i < offsets.size():
				pt.visible = true
				pt.position = poff + camera.screen_pan(float(offsets[i]))
				pt.scale = pscale
			else:
				pt.visible = false
	else:
		for pt in _prop_tiles:
			pt.visible = false

	if _desk_canvas != null and is_instance_valid(_desk_canvas) and _desk_canvas.size != _last_desk_size:
		_desk_canvas.queue_redraw()

	if _overlay_canvas != null and is_instance_valid(_overlay_canvas):
		_overlay_canvas.visible = fade_2d > 0.005
		if _overlay_canvas.visible:
			_overlay_canvas.modulate = Color(1.0, 1.0, 1.0, fade_2d)
			var z_ov_diff: bool = _overlay_drawn_zoom <= 0.0 or absf(zoom - _overlay_drawn_zoom) / maxf(_overlay_drawn_zoom, 0.01) > 0.025
			var ov_pan_thresh: float = 16.0 if pan_dragging else 0.25
			if _overlay_dirty or (pan - _overlay_drawn_pan).length_squared() > ov_pan_thresh or z_ov_diff:
				_overlay_dirty = false
				_overlay_drawn_pan = pan
				_overlay_drawn_zoom = zoom
				_overlay_canvas.queue_redraw()

	if _label_draw != null and is_instance_valid(_label_draw):
		var use_persp: bool = diorama.is_perspective_active() and diorama.fade_amount() > 0.005
		var cam_busy_lbl: bool = pan_dragging or camera.has_active_motion()
		var z_exact_same: bool = _label_drawn_zoom > 0.0 and absf(zoom - _label_drawn_zoom) <= 1e-4
		var z_lbl_diff: bool = _label_drawn_zoom <= 0.0 or (absf(zoom - _label_drawn_zoom) / maxf(_label_drawn_zoom, 0.01) > (0.025 if cam_busy_lbl else 1e-4))
		# 仅在纯平移（缩放倍率未变化）时复用像素偏移，缩放中绝不套用纯位移以避免文字/图标抖动闪烁。
		var can_shift := (not use_persp) and z_exact_same and (not _labels_dirty) and offsets.size() == _label_drawn_offsets and (pan - _label_drawn_pan).length_squared() < 6400.0
		if can_shift:
			_label_draw.position = pan - _label_drawn_pan
		elif (not z_lbl_diff) and (not _labels_dirty) and offsets.size() == _label_drawn_offsets and (pan - _label_drawn_pan).length_squared() < 1.0:
			pass
		else:
			_label_drawn_pan = pan
			_label_drawn_zoom = zoom
			_label_drawn_offsets = offsets.size()
			_labels_dirty = false
			_label_draw.position = Vector2.ZERO
			_label_draw.queue_redraw()
	# 军队/舰队/海峡/移民徽章独立于文字节流层，相机或战局变更时逐帧跟随无闪烁，静止帧跳过重绘。
	if _badge_canvas != null and is_instance_valid(_badge_canvas):
		var sim_b = _sim_ref()
		var has_war_b := 1 if (sim_b != null and not sim_b.conflict.state.is_empty()) else 0
		var bsig := "%.4f|%.2f|%.2f|%d|%d|%d|%.2f|%s" % [
			zoom, pan.x, pan.y, offsets.size(),
			int(sim_b.world_state_rev) if sim_b != null else -1,
			has_war_b,
			dio_fade,
			hover_strait_id
		]
		if bsig != _last_badge_sig:
			_last_badge_sig = bsig
			_badge_canvas.queue_redraw()
	if _anim_canvas != null and is_instance_valid(_anim_canvas) and _has_active_2d_anim():
		_anim_canvas.queue_redraw()
	_last_stage_zoom = zoom


func _on_draw_desk() -> void:
	_last_desk_size = _desk_canvas.size
	var vs := _desk_canvas.size if _desk_canvas.size.x > 0.0 else Vector2(1600.0, 1000.0)
	decorations.draw_desk_backdrop(_desk_canvas, vs)


func _on_draw_overlay() -> void:
	if ui == null or _sim_ref() == null or theme == null:
		return
	if diorama.fade_amount() >= 0.88:
		return
	_sync_camera()
	var vw := _overlay_canvas.size.x if _overlay_canvas.size.x > 0.0 else 1600.0
	var vh := _overlay_canvas.size.y if _overlay_canvas.size.y > 0.0 else 1000.0
	var panel_open: bool = bool(ui.right_panel_open)
	for ox in camera.tile_offsets(vw):
		_overlay_canvas.draw_set_transform(camera.screen_pan(float(ox)), 0.0, Vector2.ONE)
		decorations.draw_map_frame(_overlay_canvas, camera, theme, float(ox), vw, vh, panel_open)
		decorations.draw_graticule(_overlay_canvas, camera)
	_overlay_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _sync_projected_labels(offsets: Array, vw: float, vh: float) -> void:
	var player_s := str(_sim_ref().player) if ui != null and _sim_ref() != null else ""
	var lbl_sig := "%.4f|%.2f|%.2f|%.0f|%.0f|%d|%d|%s" % [zoom, pan.x, pan.y, vw, vh, offsets.size(), layers.labels_revision, player_s]
	if lbl_sig != _cached_labels_sig:
		_cached_labels_sig = lbl_sig
		_cached_labels = decorations.project_world_labels(camera, offsets, _world_labels, Vector2(vw, vh))


func _on_draw_labels() -> void:
	if ui == null or _sim_ref() == null or theme == null or _label_draw == null:
		return
	_sync_camera()
	var vw := _label_canvas.size.x if _label_canvas.size.x > 0.0 else 1600.0
	var vh := _label_canvas.size.y if _label_canvas.size.y > 0.0 else 1000.0
	var panel_open: bool = bool(ui.right_panel_open)
	var offsets := camera.tile_offsets(vw)
	_label_drawn_pan = pan
	_label_drawn_zoom = zoom
	_label_drawn_offsets = offsets.size()
	_labels_dirty = false
	var use_persp: bool = diorama.is_perspective_active() and diorama.fade_amount() > 0.005
	if use_persp:
		var proj_fn := Callable(self, "_project_blended_to_screen")
		var screen_badges: Array = []
		_label_draw.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		decorations.draw_cities(_label_draw, camera, theme, cities, [], 0.0, vw, true, vh, screen_badges, panel_open, proj_fn)
		decorations.draw_3d_labels(_label_draw, diorama, camera, layers, theme, _sim_ref(), vw, vh, panel_open, screen_badges, selected_id, hover_id, _world_labels, proj_fn)
		_shared_badges = screen_badges
		return
	_sync_projected_labels(offsets, vw, vh)
	var placed_labels := _cached_labels
	var screen_badges: Array = []
	for ox in offsets:
		_label_draw.draw_set_transform(camera.screen_pan(float(ox)), 0.0, Vector2.ONE)
		decorations.draw_cities(_label_draw, camera, theme, cities, placed_labels, float(ox), vw, true, vh, screen_badges, panel_open)
	_label_draw.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_shared_badges = screen_badges


func _project_blended_to_screen(bx: float, by: float, extra_h: float = 0.0) -> Vector2:
	# 2D↔3D 交叉淡入区间平滑插值屏幕坐标，消除军队/舰队与城市徽章跨阈值时的瞬移或闪烁。
	var fade: float = diorama.fade_amount() if diorama != null else 0.0
	if fade >= 0.99 or not diorama.is_perspective_active():
		return diorama.project_base_to_screen(bx, by, extra_h)
	var p3d: Vector2 = diorama.project_base_to_screen(bx, by, extra_h)
	if p3d.x < -9000.0:
		return p3d
	var w: float = maxf(camera.world_width(), 1.0)
	var raw_2d: Vector2 = (Vector2(bx, by) - MapCamera.CENTER) * zoom + MapCamera.CENTER + camera.screen_pan(0.0)
	var vc_x: float = camera.view_center().x
	var shift_k: float = roundf((vc_x - raw_2d.x) / w)
	var p2d := Vector2(raw_2d.x + shift_k * w, raw_2d.y)
	var blend_t: float = smoothstep(0.0, 1.0, fade)
	return p2d.lerp(p3d, blend_t)


func _on_draw_badges() -> void:
	if ui == null or _sim_ref() == null or theme == null or _badge_canvas == null:
		return
	_strait_hit_rects.clear()
	_sync_camera()
	var vw := _badge_canvas.size.x if _badge_canvas.size.x > 0.0 else 1600.0
	var vh := _badge_canvas.size.y if _badge_canvas.size.y > 0.0 else 1000.0
	if diorama.is_perspective_active() and diorama.fade_amount() > 0.01:
		var proj_fn := Callable(self, "_project_blended_to_screen")
		_badge_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		decorations.draw_treaty_port_badges(_badge_canvas, camera, layers, theme, _sim_ref(), 0.0, vw, vh, proj_fn)
		decorations.draw_strait_badges(_badge_canvas, camera, theme, _sim_ref(), 0.0, vw, vh, proj_fn, _strait_hit_rects, hover_strait_id)
		decorations.draw_conflict_badge(_badge_canvas, camera, layers, theme, _sim_ref(), 0.0, vw, vh, proj_fn)
		return
	for ox in camera.tile_offsets(vw):
		_badge_canvas.draw_set_transform(camera.screen_pan(float(ox)), 0.0, Vector2.ONE)
		decorations.draw_treaty_port_badges(_badge_canvas, camera, layers, theme, _sim_ref(), float(ox), vw, vh)
		decorations.draw_strait_badges(_badge_canvas, camera, theme, _sim_ref(), float(ox), vw, vh, Callable(), _strait_hit_rects, hover_strait_id)
		decorations.draw_conflict_badge(_badge_canvas, camera, layers, theme, _sim_ref(), float(ox), vw, vh)
	_badge_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _on_draw_anim() -> void:
	if ui == null or _sim_ref() == null:
		return
	_sync_camera()
	var vw := _anim_canvas.size.x if _anim_canvas.size.x > 0.0 else 1600.0
	var vh := _anim_canvas.size.y if _anim_canvas.size.y > 0.0 else 1000.0
	if diorama.is_perspective_active() and diorama.fade_amount() > 0.01:
		var proj_fn := Callable(self, "_project_blended_to_screen")
		_anim_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		decorations.draw_animations(_anim_canvas, camera, layers, _sim_ref(), layer, 0.0, vw, vh, proj_fn)
		return
	for ox in camera.tile_offsets(vw):
		_anim_canvas.draw_set_transform(camera.screen_pan(float(ox)), 0.0, Vector2.ONE)
		decorations.draw_animations(_anim_canvas, camera, layers, _sim_ref(), layer, float(ox), vw, vh)
	_anim_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
