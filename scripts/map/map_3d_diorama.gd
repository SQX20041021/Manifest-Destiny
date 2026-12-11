extends RefCounted
## Hardware-instanced 3D living-world diorama with true perspective camera,
## zoom-driven oblique vista pitch, world-snapped high-detail terrain, draped 3D vector
## borders, coastal-aligned ports, clustered miniature architecture, trains, ships & clouds.

const Data = preload("res://scripts/game_data.gd")
const MapCamera = preload("res://scripts/map/map_camera.gd")
const MapDecorations = preload("res://scripts/map/map_decorations.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const DioramaMeshLibrary = preload("res://scripts/map/diorama_mesh_library.gd")
const DioramaBorders = preload("res://scripts/map/diorama_borders.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")

const WRAP_EDGE_LO := 520.0
const WRAP_EDGE_HI := 1080.0
const ZOOM_START := 1.55
# 2D 彩色政治图淡出 / 3D 沙盘完全接管的倍率：从 2.25 延后到 3.30，
# 使国家政治颜色在放大时保留更久（原设置在 zoom≈2.1 就已完全消失）。
const ZOOM_FULL := 3.30
const CAM_FOV_DEG := 35.0

const MASK_W := 2048
const MASK_H := 904
const FB_MASK_W := 1024
const FB_MASK_H := 452
const POL_W := 4096
const POL_H := 1808
const HL_W := 4096
const HL_H := 1808
const LOCAL_MASK_W := 1536

# ── Riverbank shoulder geometry ──────────────────────────────────────
## Bank width as a multiple of the channel half-width. Was 0.56 (max 0.145u), which left
## the close-up riverbank only a few texels wide — water appeared to hard-cut into land.
## 1.6x gives a readable wet-mud / damp-sand / vegetation transition at close zoom.
const RIVER_BANK_RATIO := 1.6
const RIVER_BANK_MIN := 0.060
const RIVER_BANK_MAX := 0.420
## Minimum rendered channel half-width. Rivers are authored as thin as 0.0055u, which at
## close zoom collapses to a couple of screen pixels and reads as a drawn line. The rendered
## silhouette is floored here; flow/depth logic still uses the authored width via UV2.
const RIVER_MIN_DISPLAY_HW := 0.034
const LOCAL_MASK_H := 1024
const LOCAL_MASK_MIN_ZOOM := 5.0
const INNER_SUB_W := 255
const INNER_SUB_D := 207
const CORE_SUB_W := 175
const CORE_SUB_D := 131
const SKIRT_SUB_W := 127
const SKIRT_SUB_D := 47
const MAX_RELIEF_H := 4.4
const WATER_Y := -0.22

static func _shape_relief_h(elev_n: float) -> float:
	var e := clampf(elev_n, 0.0, 1.0)
	return (e * 0.30 + pow(e, 1.32) * 0.70) * MAX_RELIEF_H
const PROP_SCALE := 0.42
const PROP_CHUNK_SIZE := 64.0

# --- P0 Tunable Visual Parameters (mirrored to ShaderMaterial uniforms for live Inspector tuning) ---
@export_group("P0 River, Lakes & Alluvial Banks")
@export_range(0.02, 0.30, 0.005) var river_trough_depth: float = 0.120
@export_range(0.05, 0.50, 0.01) var river_trough_slope_softness: float = 0.30
@export_range(0.25, 2.0, 0.05) var river_bank_width: float = 0.70
@export_range(0.0, 1.0, 0.02) var river_bank_strength: float = 0.92
@export_range(0.0, 1.0, 0.02) var river_wet_mud_darkness: float = 0.55
@export_range(0.08, 0.45, 0.01) var river_wet_mud_roughness: float = 0.18
@export_range(0.55, 1.45, 0.02) var river_sandbar_brightness: float = 0.96
@export_range(0.0, 0.65, 0.01) var river_edge_noise_strength: float = 0.36
@export_range(0.005, 0.12, 0.002) var river_depth_fade: float = 0.042
@export_range(0.1, 2.0, 0.05) var river_flow_speed: float = 0.72
@export_range(0.2, 2.0, 0.05) var river_normal_strength: float = 1.08
@export_range(0.0, 2.0, 0.05) var river_foam_intensity: float = 0.42
@export_range(0.0, 1.5, 0.05) var river_sandbar_strength: float = 0.58
@export_range(0.0, 1.5, 0.05) var creek_bank_width: float = 0.14
@export_range(0.25, 1.30, 0.02) var lake_shallow_bed_brightness: float = 0.58
@export_range(0.20, 1.20, 0.02) var lake_shallow_clarity: float = 0.46
@export_range(0.0, 1.0, 0.02) var lake_shore_foam: float = 0.16

@export_group("P0 Bridges & Roads")
@export_range(0.4, 2.2, 0.05) var bridge_width_scale: float = 0.64
@export_range(0.4, 2.0, 0.05) var bridge_height_scale: float = 0.72
@export_range(0.7, 2.0, 0.05) var bridge_span_scale: float = 1.00
@export_range(0.6, 2.5, 0.04) var road_width_multiplier: float = 1.12
@export_range(0.45, 1.45, 0.02) var road_albedo_brightness: float = 0.88
@export_range(0.0, 2.5, 0.05) var road_rut_depth: float = 0.78
@export_range(0.0, 1.0, 0.02) var road_rut_darkness: float = 0.62
@export_range(0.0, 1.8, 0.05) var road_edge_noise_strength: float = 1.56
@export_range(0.4, 1.6, 0.04) var road_node_pad_scale: float = 0.56
@export_range(0.5, 1.6, 0.02) var road_node_dirt_brightness: float = 0.86
@export_range(0.4, 2.2, 0.05) var road_node_grit_sharpness: float = 1.40

@export_group("P1 Lighting, Shadows & Architecture")
@export_range(0.30, 1.30, 0.02) var ambient_light_energy: float = 0.72
@export_range(1.40, 3.80, 0.05) var sun_light_energy: float = 2.82
@export_range(0.65, 1.60, 0.05) var shadow_max_distance_scale: float = 1.05
@export_range(0.40, 2.00, 0.05) var shadow_blur: float = 0.78
@export_range(10.0, 50.0, 1.0) var detail_shadow_zoom_threshold: float = 15.0
@export_range(0.45, 1.20, 0.02) var roof_albedo_darken: float = 0.84
@export_range(0.30, 1.20, 0.02) var roof_saturation: float = 0.82
@export_range(0.40, 2.00, 0.05) var eave_ao_strength: float = 1.28
@export_range(0.55, 1.15, 0.02) var wall_weathered_darken: float = 0.94
@export_range(0.18, 0.75, 0.02) var roof_glaze_roughness: float = 0.36
@export_range(0.0, 1.50, 0.04) var roof_ridge_highlight: float = 0.76
@export_range(0.0, 0.14, 0.004) var roof_min_albedo: float = 0.042

@export_group("P1 Ground Crispness, Water & Wet Rocks")
@export_range(0.4, 2.5, 0.05) var plains_detail_albedo_strength: float = 1.44
@export_range(0.4, 2.5, 0.05) var plains_detail_normal_strength: float = 1.54
@export_range(0.0, 1.8, 0.05) var plains_bare_earth_strength: float = 0.44
@export_range(0.2, 1.5, 0.05) var cliff_height_blend_sharpness: float = 0.84
@export_range(0.0, 1.5, 0.05) var port_cove_flatten: float = 1.00
@export_range(0.5, 2.2, 0.05) var bay_ripple_strength: float = 1.45
@export_range(0.5, 2.2, 0.05) var water_specular_glint: float = 1.52
@export_range(0.01, 0.12, 0.005) var water_roughness_base: float = 0.020
@export_range(0.5, 1.8, 0.04) var ocean_shoal_brightness: float = 0.92
@export_range(0.0, 2.0, 0.05) var coast_surf_strength: float = 1.15
@export_range(0.05, 0.45, 0.01) var wet_rock_height: float = 0.20
@export_range(0.15, 0.90, 0.02) var wet_rock_darkness: float = 0.54
@export_range(0.14, 0.42, 0.01) var wet_rock_roughness: float = 0.23
@export_range(0.0, 0.16, 0.005) var wet_rock_noise: float = 0.065

@export_group("P2 Urban Core, Farmland, Forests, Clouds & Fog")
@export_range(0.30, 1.50, 0.04) var urban_core_darkness: float = 0.94
# Phase 4: raised from 0.42 so town-core ground reads as packed urban earth tying the
# miniature blocks together at close zoom (shader-side mix caps at 0.36 effectiveness).
@export_range(0.0, 1.60, 0.04) var urban_cobble_strength: float = 0.85
@export_range(0.0, 2.00, 0.05) var farm_furrow_strength: float = 0.86
@export_range(16.0, 64.0, 1.0) var farm_furrow_scale: float = 40.0
@export_range(0.0, 2.00, 0.05) var farm_hedgerow_strength: float = 0.62
@export_range(0.45, 1.25, 0.02) var foliage_albedo_darken: float = 0.74
@export_range(0.0, 1.00, 0.02) var foliage_olive_shift: float = 0.38
@export_range(0.0, 1.00, 0.02) var foliage_autumn_russet: float = 0.54
@export_range(0.0, 1.50, 0.04) var forest_floor_darkness: float = 0.86
@export_range(0.0, 1.50, 0.04) var vic3_ochre_warmth: float = 1.05
@export_range(0.50, 2.00, 0.04) var terrain_relief_contrast: float = 1.14
@export_range(0.20, 2.00, 0.04) var coast_beach_width: float = 1.62
@export_range(0.40, 2.00, 0.04) var wetland_water_coverage: float = 1.24
@export_range(0.40, 2.00, 0.04) var wetland_mirror_reflectivity: float = 1.18
@export_range(0.0, 0.15, 0.002) var cloud_shadow_speed: float = 0.016
@export_range(0.005, 0.15, 0.002) var cloud_shadow_scale: float = 0.042
@export_range(0.0, 0.35, 0.01) var cloud_shadow_strength: float = 0.13
@export var aerial_fog_enabled: bool = true
@export_range(0.0, 0.60, 0.01) var aerial_fog_density: float = 0.20
@export var aerial_fog_color: Color = Color(0.62, 0.70, 0.78, 1.0)
@export_range(0.60, 3.00, 0.05) var aerial_fog_begin_scale: float = 1.50
@export_range(2.20, 8.00, 0.10) var aerial_fog_end_scale: float = 4.80
@export_range(0.0, 0.35, 0.01) var shader_fog_strength: float = 0.07

@export_group("P3 Quality Tier")
## 0=Low (0.70 render scale, no SSAO/shadows, late LOD0 forests), 1=Medium (0.85 scale,
## SSAO+shadows on), 2=High (native scale, everything on). Default preserves prior art.
@export_range(0, 2, 1) var quality_tier: int = 2


func set_quality_tier(t: int, persist: bool = false) -> void:
	quality_tier = clampi(t, 0, 2)
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		RenderingServer.directional_shadow_atlas_set_size(1024 if quality_tier == 0 else 2048, true)
	if persist:
		var cfg := ConfigFile.new()
		cfg.set_value("graphics", "quality_tier", quality_tier)
		cfg.save("user://settings.cfg")


class _MaskCanvas extends Node2D:
	var tri_pts := PackedVector2Array()
	var tri_cols := PackedColorArray()

	func _draw() -> void:
		draw_rect(Rect2(0.0, 0.0, float(FB_MASK_W), float(FB_MASK_H)), Color(0.0, 0.0, 0.0, 1.0), true)
		if tri_pts.size() >= 3:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array(), tri_pts, tri_cols)


class _PoliticalCanvas extends Node2D:
	var tri_pts := PackedVector2Array()
	var tri_cols := PackedColorArray()

	func _draw() -> void:
		if tri_pts.size() >= 3:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array(), tri_pts, tri_cols)


class _LocalRiverCanvas extends Node2D:
	var tri_pts := PackedVector2Array()
	var tri_cols := PackedColorArray()

	func _draw() -> void:
		draw_rect(Rect2(0.0, 0.0, float(LOCAL_MASK_W), float(LOCAL_MASK_H)), Color(0.0, 0.0, 0.0, 1.0), true)
		if tri_pts.size() >= 3:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array(), tri_pts, tri_cols)


var _vp: SubViewport = null
var _cam: Camera3D = null
var _cam_attr: CameraAttributesPractical = null
var _env: Environment = null
var _light: DirectionalLight3D = null
var _diorama_rect: TextureRect = null
var _is_forward_plus := false
var is_panning := false

var _terrain_inner: MeshInstance3D = null
var _terrain_core: MeshInstance3D = null
var _terrain_skirt: MeshInstance3D = null
var _ocean_water: MeshInstance3D = null
var _lake_water: MeshInstance3D = null
var _terrain_inner_mat: ShaderMaterial = null
var _terrain_core_mat: ShaderMaterial = null
var _terrain_skirt_mat: ShaderMaterial = null
var _water_mat: ShaderMaterial = null
var _lake_mat: ShaderMaterial = null
var _inner_plane: PlaneMesh = null
var _core_plane: PlaneMesh = null

var _mask_vp: SubViewport = null
var _mask_canvas: _MaskCanvas = null
var _mask_pending := false
var _relief_tex: Texture2D = null
var _water_tex: Texture2D = null
var _biomes_a_tex: Texture2D = null
var _biomes_b_tex: Texture2D = null
var _terrain_alb_tex: Texture2D = null
var _terrain_nrm_tex: Texture2D = null
var _terrain_ormh_tex: Texture2D = null
var _terrain_detail_nrm_tex: Texture2D = null
var _forest_mask_tex: Texture2D = null
var _farmland_mask_tex: Texture2D = null
var _bathymetry_tex: Texture2D = null
var _color_lut_tex: Texture2D = null
var _parchment_tex: Texture2D = null
var _bldg_pbr_alb_tex: Texture2D = null
var _bldg_pbr_nrm_tex: Texture2D = null
var _plains_det_alb_tex: Texture2D = null
var _plains_det_nrm_tex: Texture2D = null
var _foliage_alb_tex: Texture2D = null
var _foliage_nrm_tex: Texture2D = null
var _noise_lut_tex: ImageTexture = null
var _forests_bin_loaded := false
var _forests_lod1_loaded := false
var _rocks_bin_loaded := false
var _detail_shadows_on := true
var _forests_3d_vis := true
var _forests_lod1_vis := true
var _biomes_a_img: Image = null
var _biomes_b_img: Image = null
var _water_img: Image = null
var _has_dem_tex := false
var _grid_w := MASK_W
var _grid_h := MASK_H
var _relief_ready := false
var _elev_grid := PackedFloat32Array()
var _land_grid := PackedByteArray()

var _river_mat: ShaderMaterial = null
var _river_chunks: Array[MeshInstance3D] = []
const RIVER_GRID_CELL := 4.0
var _river_seg_grid: Dictionary = {}

var _political_vp: SubViewport = null
var _political_canvas: _PoliticalCanvas = null
var _pol_sig := ""
var _pol_region_colors: Dictionary = {}
var _hl_vp: SubViewport = null
var _hl_canvas: _PoliticalCanvas = null
var _hl_tex_sig := ""
var _hl_region_entries: Array = []
var _hl_colony_entries: Array = []

var _local_pol_vp: SubViewport = null
var _local_pol_canvas: _PoliticalCanvas = null
var _local_hl_vp: SubViewport = null
var _local_hl_canvas: _PoliticalCanvas = null
var _local_riv_vp: SubViewport = null
var _local_riv_canvas: _LocalRiverCanvas = null
var _local_mask_bounds := Vector4(99999.0, 99999.0, -99999.0, -99999.0)
var _local_mask_active := false
var _local_pol_sig := ""
var _local_hl_sig := ""
var _local_riv_sig := ""
var _river_draw_polys: Array[Dictionary] = []

var _border_intl: MeshInstance3D = null
var _border_state: MeshInstance3D = null
var _border_hl: MeshInstance3D = null
var _border_front: MeshInstance3D = null
var _border_intl_mat: ShaderMaterial = null
var _border_state_mat: ShaderMaterial = null
var _border_hl_mat: ShaderMaterial = null
var _border_front_mat: ShaderMaterial = null
var _sea_lanes_base_mi: MeshInstance3D = null
var _sea_lanes_suez_mi: MeshInstance3D = null
var _sea_lanes_panama_mi: MeshInstance3D = null
var _sea_lanes_mat: StandardMaterial3D = null
var _sea_lanes_canal_mat: StandardMaterial3D = null
var _border_chain_records: Array = []
var _border_topo_sig := ""
var _border_own_sig := ""
var _border_hl_sig := ""

var _meshes: Dictionary = {}
var _mm_nodes: Dictionary = {}
var _mm_chunks: Dictionary = {}
var _mat_prop: Material = null
var _mat_unit: Material = null
var _mat_foliage: ShaderMaterial = null
var _mat_foliage_lod1: ShaderMaterial = null
var _mat_rock: ShaderMaterial = null
var _mat_road: ShaderMaterial = null
var _mat_road_node: ShaderMaterial = null
var _mat_river_foam: ShaderMaterial = null
var _mat_smoke: Material = null
var _mat_cloud: ShaderMaterial = null
var _mat_coastal_fx: ShaderMaterial = null
var _mat_post: ShaderMaterial = null
var _road_seg_grid: Dictionary = {}
var _road_node_grid: Dictionary = {}
var _placed_bridge_grid: Dictionary = {}
var _last_port_cove_target := Vector2(-99999.0, -99999.0)
var _last_town_core_target := Vector2(-99999.0, -99999.0)

var _windmill_hubs: Array[Dictionary] = []
var _train_routes: Array[Dictionary] = []
var _ship_routes: Array[Dictionary] = []
var _smoke_emitters: Array[Vector3] = []
var _train_smoke_pts: Array[Vector3] = []
var _ship_smoke_pts: Array[Vector3] = []
var _unit_smoke_pts: Array[Vector3] = []
var _ship_steamer_ratio: float = 0.22
var _unit_entries: Array[Dictionary] = []
var _war_front_anchors: Array[Dictionary] = []
var _units_sig := ""
var _unit_glb_loaded: Dictionary = {}
var _coastal_waves: Array[Dictionary] = []
var _coastal_sprays: Array[Dictionary] = []
var _coastal_gulls: Array[Dictionary] = []
var _coastal_sparkles: Array[Dictionary] = []
var _clouds: Array[Dictionary] = []
var _state_3d_buildings: Dictionary = {}
var _state_3d_total_meshes: Dictionary = {}
var _placed_port_anchors: Array[Dictionary] = []
var _placed_town_cores: Array[Dictionary] = []
var _moored_harbor_ships: Array[Dictionary] = []
var _port_anchor_cache: Dictionary = {}
var _port_cache_geo_rev: int = -1
var _did_3d_prewarm := false
var _prewarm_frame: int = -1
var _prewarm_end_frame: int = -1
var _last_warm_target := Vector2(-9999.0, -9999.0)
var _last_warm_pan := Vector2(-99999.0, -99999.0)
var _last_prewarm_layer_mode := ""
var _baked_forests_checked := false
var _baked_forests_available := false
var _baked_rocks_checked := false
var _baked_rocks_available := false
var _environment_cache_sig := ""
var _environment_cache: Dictionary = {}
var _coastal_static_cache: Dictionary = {}
var _city_road_cache_sig := ""
var _city_road_cache: Dictionary = {}
var _transport_cache_sig := ""
var _transport_cache: Dictionary = {}
var _ship_routes_ready := false
var _mm_list_sigs: Dictionary = {}
var _region_cache_world_sig := ""
var _region_static_cache: Dictionary = {}
var _cities_by_region: Dictionary = {}
var _all_cities: Array = []
var _cities_loaded := false
var _last_zoom: float = 2.5

var _active := false
var _fade := 0.0
# 3D 沙盘淡入区间；由 MapPainter.set_zoom_schedule 按统一阈值注入，默认沿用旧常量以兼容独立使用。
var zoom_start: float = ZOOM_START
var zoom_full: float = ZOOM_FULL
var _time_sec := 0.0
var _render_accum := 0.0
var _fx_accum := 0.0
var _dyn_accum := 0.0
var _coastal_fx_cleared := false
var _last_sync_sig := ""
var _last_uniform_sig := ""
var _cam_active_frames: int = 0
var _props_sig := ""
var _props_fast_key := ""
var _border_own_fast_key := ""
var _next_border_hash_ms: int = 0
var _next_props_check_ms: int = 0
var _last_live_3d_layer_mode := ""
var _last_layers = null
var _last_sim_id: int = 0
var _last_target := Vector3(800.0, 0.0, 500.0)
var _last_vis_h := 220.0


func is_active() -> bool:
	return _active


func is_perspective_active() -> bool:
	return _active and _cam != null and _vp != null


func fade_amount() -> float:
	return _fade


func set_zoom_schedule(start_zoom: float, full_zoom: float) -> void:
	zoom_start = start_zoom
	zoom_full = full_zoom


func _ensure_world_cities_loaded() -> void:
	if _cities_loaded:
		return
	_cities_loaded = true
	_cities_by_region.clear()
	_all_cities.clear()
	var path := "res://assets/data/world_cities.json"
	if not FileAccess.file_exists(path):
		return
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return
	var parsed = JSON.parse_string(fa.get_as_text())
	if not (parsed is Dictionary):
		return
	var by_reg: Dictionary = parsed.get("by_region", {})
	for rid_v in by_reg:
		var rid := str(rid_v)
		var arr: Array = by_reg[rid_v]
		var out_arr: Array = []
		for item_v in arr:
			if not (item_v is Dictionary):
				continue
			var item: Dictionary = item_v
			var pos: Array = item.get("pos", [])
			if pos.size() < 2:
				continue
			var geo := Vector2(float(pos[0]), float(pos[1]))
			var rec := {
				"name": str(item.get("name", "")),
				"region_id": rid,
				"geo": geo,
				"base": MapCamera.geo_to_base(geo),
				"tier": int(item.get("tier", 1)),
				"capital": bool(item.get("capital", false)),
				"coastal": bool(item.get("coastal", false)),
				"river": bool(item.get("river", false)),
				"curated": bool(item.get("curated", false)),
				"primary": bool(item.get("primary", false)),
			}
			out_arr.append(rec)
			_all_cities.append(rec)
		if not out_arr.is_empty():
			_cities_by_region[rid] = out_arr
	_all_cities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := (100 if bool(a.capital) else 0) + (20 if bool(a.curated) else 0) + int(a.tier) * 4 + (2 if bool(a.primary) else 0)
		var sb := (100 if bool(b.capital) else 0) + (20 if bool(b.curated) else 0) + int(b.tier) * 4 + (2 if bool(b.primary) else 0)
		return sa > sb
	)


func get_world_cities() -> Array:
	_ensure_world_cities_loaded()
	return _all_cities


func get_region_cities(rid: String) -> Array:
	_ensure_world_cities_loaded()
	return _cities_by_region.get(rid, [])


func attach(stage_parent: Control, layers, atlas_tex: Texture2D, grain_tex: Texture2D) -> TextureRect:
	if _vp != null:
		return _diorama_rect

	_last_layers = layers
	_init_shared_materials()
	_build_mesh_library()
	_init_mask_baker(layers, stage_parent)
	_init_political_painter(stage_parent)

	_is_forward_plus = RenderingServer.get_current_rendering_method() == "forward_plus"
	# Phase-5 preference: restore the menu-persisted quality tier (default High).
	var pref_cfg := ConfigFile.new()
	if pref_cfg.load("user://settings.cfg") == OK:
		quality_tier = clampi(int(pref_cfg.get_value("graphics", "quality_tier", quality_tier)), 0, 2)
	set_quality_tier(quality_tier)
	_vp = SubViewport.new()
	_vp.name = "Diorama3DViewport"
	_vp.own_world_3d = true
	_vp.transparent_bg = false
	# Use crisp FXAA + CAS post-sharpen instead of redundant MSAA_2X + FXAA (saves 3-7ms GPU & cuts VRAM!)
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_vp.scaling_3d_scale = 1.0
	_vp.use_debanding = _is_forward_plus
	# NOTE: use_hdr_2d=true was A/B-tested (Stage-0, ~0ms cost) but REJECTED on visual
	# inspection in Phase-1 verification: the canvas post pass then samples linear HDR
	# (pre-tonemap) values and the whole diorama renders ~2 stops dark. Fixing that means
	# reworking the post tonemap/LUT chain — not worth it while the LDR path is tuned.
	_vp.use_hdr_2d = false
	_vp.size = Vector2i(1600, 1000)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	stage_parent.add_child(_vp)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.26, 0.50, 0.80, 1.0)
	sky_mat.sky_horizon_color = Color(0.82, 0.87, 0.93, 1.0)
	sky_mat.ground_bottom_color = Color(0.14, 0.20, 0.27, 1.0)
	sky_mat.ground_horizon_color = Color(0.56, 0.68, 0.78, 1.0)
	sky_mat.sky_curve = 0.24
	var sky := Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# Luminous cool sky-blue ambient fill keeps mountain lee slopes detailed and atmospheric while warm sun carves form!
	_env.ambient_light_color = Color(0.54, 0.66, 0.82, 1.0)
	_env.ambient_light_energy = ambient_light_energy if _is_forward_plus else (ambient_light_energy * 0.92)
	_env.ambient_light_sky_contribution = 0.48
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX if _is_forward_plus else Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.15 if _is_forward_plus else 1.13
	_env.tonemap_white = 4.10
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.06
	_env.adjustment_saturation = 0.96
	_env.glow_enabled = true
	_env.glow_normalized = true
	_env.glow_intensity = 0.18
	_env.glow_bloom = 0.032
	_env.glow_hdr_threshold = 1.16
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	if _is_forward_plus:
		# Balanced contact SSAO (grounds buildings & trees cleanly without crushing mountain crevices or eaves to black!)
		# Aerial depth perspective fog is handled uniformly in all 3D shaders with exact cap (prevents double-fogging seabed & white-out horizons!)
		_env.ssao_enabled = true
		_env.ssao_radius = 0.36
		_env.ssao_intensity = 1.26
		_env.ssao_power = 1.34
		_env.ssao_detail = 0.88
		_env.ssao_horizon = 0.06
		_env.ssao_sharpness = 0.96
		_env.ssao_light_affect = 0.16
	# Subtle cool grey-blue aerial depth perspective fog (keeps foreground/midground crisp while separating distant ridges!)
	_env.fog_enabled = aerial_fog_enabled
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_light_color = aerial_fog_color
	_env.fog_light_energy = 1.0
	_env.fog_sun_scatter = 0.18
	_env.fog_density = aerial_fog_density
	_env.fog_depth_curve = 1.45
	_env.fog_depth_begin = 28.0
	_env.fog_depth_end = 115.0

	var we := WorldEnvironment.new()
	we.name = "DioramaEnv"
	we.environment = _env
	_vp.add_child(we)

	_light = DirectionalLight3D.new()
	_light.name = "SunLight"
	# Victoria 3-aligned crisp warm golden-ivory afternoon sun (-28.5 deg pitch, -45 deg azimuth) sculpts mountain & town chiaroscuro with luminous sky-blue shadows!
	_light.rotation_degrees = Vector3(-28.5, -45.0, 0.0)
	_light.light_color = Color(1.0, 0.935, 0.815, 1.0)
	_light.light_energy = sun_light_energy if _is_forward_plus else (sun_light_energy * 0.84)
	_light.shadow_enabled = true
	if _is_forward_plus:
		# 2-split PSSM fits oblique grand-strategy camera frustum tightly with crisp shadows at half the shadow-pass triangles!
		_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_light.directional_shadow_split_1 = 0.34
		_light.directional_shadow_blend_splits = false
		_light.directional_shadow_max_distance = 64.0
	else:
		_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_light.directional_shadow_max_distance = 420.0
	_light.directional_shadow_fade_start = 0.78
	_light.shadow_blur = shadow_blur
	_light.shadow_bias = 0.045
	_light.shadow_normal_bias = 1.20
	_vp.add_child(_light)

	_cam = Camera3D.new()
	_cam.name = "DioramaCamera3D"
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = CAM_FOV_DEG
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.near = 0.4
	_cam.far = 2600.0
	_cam.current = true
	if _is_forward_plus:
		_cam_attr = CameraAttributesPractical.new()
		_cam_attr.dof_blur_far_enabled = false
		_cam_attr.dof_blur_near_enabled = false
		_cam_attr.dof_blur_amount = 0.0
		_cam.attributes = _cam_attr
	_vp.add_child(_cam)

	_build_terrain_meshes(atlas_tex, grain_tex)
	_build_river_meshes()
	_build_border_meshes()
	_build_sea_lanes_3d()
	_init_multimesh_nodes()
	_init_clouds()

	_diorama_rect = TextureRect.new()
	_diorama_rect.name = "Diorama3DOverlay"
	_diorama_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_diorama_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_diorama_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_diorama_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_diorama_rect.texture = _vp.get_texture()
	if ResourceLoader.exists("res://shaders/map_3d_post.gdshader"):
		_mat_post = ShaderMaterial.new()
		_mat_post.shader = load("res://shaders/map_3d_post.gdshader")
		_mat_post.set_shader_parameter("tilt_shift", 0.0)
		_mat_post.set_shader_parameter("fade_alpha", 1.0)
		if _color_lut_tex != null:
			_mat_post.set_shader_parameter("color_lut_tex", _color_lut_tex)
			_mat_post.set_shader_parameter("has_color_lut", 1.0)
			_mat_post.set_shader_parameter("lut_strength", 0.88)
		if _parchment_tex != null:
			_mat_post.set_shader_parameter("parchment_tex", _parchment_tex)
			_mat_post.set_shader_parameter("has_parchment_tex", 1.0)
		_diorama_rect.material = _mat_post
	_diorama_rect.visible = false
	stage_parent.add_child(_diorama_rect)
	return _diorama_rect


func _init_shared_materials() -> void:
	if ResourceLoader.exists("res://shaders/map_3d_building.gdshader"):
		var bmat := ShaderMaterial.new()
		bmat.shader = load("res://shaders/map_3d_building.gdshader")
		bmat.set_shader_parameter("linearize_vertex_color", 1.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 0.0)
		_mat_prop = bmat
	else:
		var smat := StandardMaterial3D.new()
		smat.vertex_color_use_as_albedo = true
		smat.roughness = 0.72
		smat.metallic = 0.08
		_mat_prop = smat

	if ResourceLoader.exists("res://shaders/map_3d_foliage.gdshader"):
		_mat_foliage = ShaderMaterial.new()
		_mat_foliage.shader = load("res://shaders/map_3d_foliage.gdshader")
		_mat_foliage.set_shader_parameter("linearize_vertex_color", 1.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 0.0)

	if ResourceLoader.exists("res://shaders/map_3d_foliage_lod1.gdshader"):
		_mat_foliage_lod1 = ShaderMaterial.new()
		_mat_foliage_lod1.shader = load("res://shaders/map_3d_foliage_lod1.gdshader")
		_mat_foliage_lod1.set_shader_parameter("linearize_vertex_color", 1.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 0.0)

	if ResourceLoader.exists("res://shaders/map_3d_rock.gdshader"):
		_mat_rock = ShaderMaterial.new()
		_mat_rock.shader = load("res://shaders/map_3d_rock.gdshader")
		_mat_rock.set_shader_parameter("has_pbr_atlas", 0.0)
		_mat_rock.set_shader_parameter("water_level", WATER_Y)

	if ResourceLoader.exists("res://shaders/map_3d_road.gdshader"):
		_mat_road = ShaderMaterial.new()
		_mat_road.shader = load("res://shaders/map_3d_road.gdshader")
		_mat_road.render_priority = 1
		_mat_road.set_shader_parameter("water_level", WATER_Y)

	if ResourceLoader.exists("res://shaders/map_3d_road_node.gdshader"):
		_mat_road_node = ShaderMaterial.new()
		_mat_road_node.shader = load("res://shaders/map_3d_road_node.gdshader")
		# Render ABOVE directional road strips (priority=1) so junction/town-gate plazas smoothly cover '#'/'X' rut crossings!
		_mat_road_node.render_priority = 2
		_mat_road_node.set_shader_parameter("water_level", WATER_Y)

	if ResourceLoader.exists("res://shaders/map_3d_river_foam.gdshader"):
		_mat_river_foam = ShaderMaterial.new()
		_mat_river_foam.shader = load("res://shaders/map_3d_river_foam.gdshader")
		_mat_river_foam.render_priority = 0
		_mat_river_foam.set_shader_parameter("water_level", WATER_Y)

	if ResourceLoader.exists("res://shaders/map_3d_unit.gdshader"):
		var umat := ShaderMaterial.new()
		umat.shader = load("res://shaders/map_3d_unit.gdshader")
		umat.set_shader_parameter("linearize_instance_color", 1.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 0.0)
		_mat_unit = umat
	else:
		var usmat := StandardMaterial3D.new()
		usmat.vertex_color_use_as_albedo = true
		usmat.roughness = 0.65
		usmat.metallic = 0.15
		_mat_unit = usmat

	if ResourceLoader.exists("res://shaders/map_3d_smoke.gdshader"):
		var smat_sh := ShaderMaterial.new()
		smat_sh.shader = load("res://shaders/map_3d_smoke.gdshader")
		smat_sh.render_priority = 3
		_mat_smoke = smat_sh
	else:
		var smat_fb := StandardMaterial3D.new()
		smat_fb.vertex_color_use_as_albedo = true
		smat_fb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat_fb.albedo_color = Color(0.92, 0.91, 0.88, 0.38)
		smat_fb.roughness = 1.0
		smat_fb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_smoke = smat_fb

	_mat_cloud = ShaderMaterial.new()
	if ResourceLoader.exists("res://shaders/map_3d_cloud.gdshader"):
		_mat_cloud.shader = load("res://shaders/map_3d_cloud.gdshader")
	_mat_cloud.set_shader_parameter("cloud_alpha", 0.36)

	_mat_coastal_fx = ShaderMaterial.new()
	if ResourceLoader.exists("res://shaders/map_3d_coastal_fx.gdshader"):
		_mat_coastal_fx.shader = load("res://shaders/map_3d_coastal_fx.gdshader")
	_mat_coastal_fx.render_priority = 2
	_mat_coastal_fx.set_shader_parameter("fx_opacity", 0.44)


func apply_visual_tuning() -> void:
	if _env != null:
		_env.ambient_light_energy = ambient_light_energy if _is_forward_plus else (ambient_light_energy * 0.92)
		_env.fog_enabled = aerial_fog_enabled
		_env.fog_mode = Environment.FOG_MODE_DEPTH
		_env.fog_light_color = aerial_fog_color
		_env.fog_density = aerial_fog_density
	if _light != null:
		_light.light_energy = sun_light_energy if _is_forward_plus else (sun_light_energy * 0.84)
		_light.shadow_blur = shadow_blur
	for tmat: ShaderMaterial in [_terrain_inner_mat, _terrain_core_mat, _terrain_skirt_mat]:
		if tmat == null:
			continue
		tmat.set_shader_parameter("river_trough_depth", river_trough_depth)
		tmat.set_shader_parameter("river_trough_slope_softness", river_trough_slope_softness)
		tmat.set_shader_parameter("river_bank_width", river_bank_width)
		tmat.set_shader_parameter("river_wet_mud_darkness", river_wet_mud_darkness)
		tmat.set_shader_parameter("river_wet_mud_roughness", river_wet_mud_roughness)
		tmat.set_shader_parameter("river_sandbar_brightness", river_sandbar_brightness)
		tmat.set_shader_parameter("river_edge_noise_strength", river_edge_noise_strength)
		tmat.set_shader_parameter("lake_shallow_bed_brightness", lake_shallow_bed_brightness)
		tmat.set_shader_parameter("plains_detail_albedo_strength", plains_detail_albedo_strength)
		tmat.set_shader_parameter("plains_detail_normal_strength", plains_detail_normal_strength)
		tmat.set_shader_parameter("plains_bare_earth_strength", plains_bare_earth_strength)
		tmat.set_shader_parameter("cliff_height_blend_sharpness", cliff_height_blend_sharpness)
		tmat.set_shader_parameter("port_cove_flatten", port_cove_flatten)
		tmat.set_shader_parameter("wet_rock_height", wet_rock_height)
		tmat.set_shader_parameter("wet_rock_darkness", wet_rock_darkness)
		tmat.set_shader_parameter("wet_rock_roughness", wet_rock_roughness)
		tmat.set_shader_parameter("wet_rock_noise", wet_rock_noise)
		tmat.set_shader_parameter("urban_core_darkness", urban_core_darkness)
		tmat.set_shader_parameter("urban_cobble_strength", urban_cobble_strength)
		tmat.set_shader_parameter("farm_furrow_strength", farm_furrow_strength)
		tmat.set_shader_parameter("farm_furrow_scale", farm_furrow_scale)
		tmat.set_shader_parameter("farm_hedgerow_strength", farm_hedgerow_strength)
		tmat.set_shader_parameter("forest_floor_darkness", forest_floor_darkness)
		tmat.set_shader_parameter("vic3_ochre_warmth", vic3_ochre_warmth)
		tmat.set_shader_parameter("terrain_relief_contrast", terrain_relief_contrast)
		tmat.set_shader_parameter("coast_beach_width", coast_beach_width)
		tmat.set_shader_parameter("wetland_water_coverage", wetland_water_coverage)
		tmat.set_shader_parameter("wetland_mirror_reflectivity", wetland_mirror_reflectivity)
		tmat.set_shader_parameter("cloud_shadow_speed", cloud_shadow_speed)
		tmat.set_shader_parameter("cloud_shadow_scale", cloud_shadow_scale)
		tmat.set_shader_parameter("cloud_shadow_strength", cloud_shadow_strength)
		tmat.set_shader_parameter("shader_fog_strength", shader_fog_strength)
	if _mat_prop is ShaderMaterial:
		var bmat := _mat_prop as ShaderMaterial
		bmat.set_shader_parameter("roof_albedo_darken", roof_albedo_darken)
		bmat.set_shader_parameter("roof_saturation", roof_saturation)
		bmat.set_shader_parameter("eave_ao_strength", eave_ao_strength)
		bmat.set_shader_parameter("wall_weathered_darken", wall_weathered_darken)
		bmat.set_shader_parameter("roof_glaze_roughness", roof_glaze_roughness)
		bmat.set_shader_parameter("roof_ridge_highlight", roof_ridge_highlight)
		bmat.set_shader_parameter("roof_min_albedo", roof_min_albedo)
		bmat.set_shader_parameter("cloud_shadow_speed", cloud_shadow_speed)
		bmat.set_shader_parameter("cloud_shadow_scale", cloud_shadow_scale)
		bmat.set_shader_parameter("cloud_shadow_strength", cloud_shadow_strength)
		bmat.set_shader_parameter("shader_fog_strength", shader_fog_strength)
	for fmat_u: ShaderMaterial in [_mat_foliage, _mat_foliage_lod1]:
		if fmat_u != null:
			fmat_u.set_shader_parameter("foliage_albedo_darken", foliage_albedo_darken)
			fmat_u.set_shader_parameter("foliage_olive_shift", foliage_olive_shift)
			fmat_u.set_shader_parameter("foliage_autumn_russet", foliage_autumn_russet)
			fmat_u.set_shader_parameter("cloud_shadow_speed", cloud_shadow_speed)
			fmat_u.set_shader_parameter("cloud_shadow_scale", cloud_shadow_scale)
			fmat_u.set_shader_parameter("cloud_shadow_strength", cloud_shadow_strength)
			fmat_u.set_shader_parameter("shader_fog_strength", shader_fog_strength)
	if _mat_rock != null:
		_mat_rock.set_shader_parameter("wet_rock_height", wet_rock_height)
		_mat_rock.set_shader_parameter("wet_rock_darkness", wet_rock_darkness)
		_mat_rock.set_shader_parameter("wet_rock_roughness", wet_rock_roughness)
		_mat_rock.set_shader_parameter("wet_rock_noise", wet_rock_noise)
		_mat_rock.set_shader_parameter("cloud_shadow_speed", cloud_shadow_speed)
		_mat_rock.set_shader_parameter("cloud_shadow_scale", cloud_shadow_scale)
		_mat_rock.set_shader_parameter("cloud_shadow_strength", cloud_shadow_strength)
		_mat_rock.set_shader_parameter("shader_fog_strength", shader_fog_strength)
	if _water_mat != null:
		_water_mat.set_shader_parameter("bay_ripple_strength", bay_ripple_strength)
		_water_mat.set_shader_parameter("water_specular_glint", water_specular_glint)
		_water_mat.set_shader_parameter("water_roughness_base", water_roughness_base)
		_water_mat.set_shader_parameter("ocean_shoal_brightness", ocean_shoal_brightness)
		_water_mat.set_shader_parameter("coast_surf_strength", coast_surf_strength)
		_water_mat.set_shader_parameter("cloud_shadow_speed", cloud_shadow_speed)
		_water_mat.set_shader_parameter("cloud_shadow_scale", cloud_shadow_scale)
		_water_mat.set_shader_parameter("cloud_shadow_strength", cloud_shadow_strength)
		_water_mat.set_shader_parameter("shader_fog_strength", shader_fog_strength)
	if _lake_mat != null:
		_lake_mat.set_shader_parameter("lake_shallow_clarity", lake_shallow_clarity)
		_lake_mat.set_shader_parameter("lake_shore_foam", lake_shore_foam)
		_lake_mat.set_shader_parameter("cloud_shadow_speed", cloud_shadow_speed)
		_lake_mat.set_shader_parameter("cloud_shadow_scale", cloud_shadow_scale)
		_lake_mat.set_shader_parameter("cloud_shadow_strength", cloud_shadow_strength)
		_lake_mat.set_shader_parameter("shader_fog_strength", shader_fog_strength)
	if _river_mat != null:
		_river_mat.set_shader_parameter("river_trough_depth", river_trough_depth)
		_river_mat.set_shader_parameter("river_trough_slope_softness", river_trough_slope_softness)
		_river_mat.set_shader_parameter("river_depth_fade", river_depth_fade)
		_river_mat.set_shader_parameter("river_edge_noise", clampf(river_edge_noise_strength * 0.72, 0.0, 0.50))
		_river_mat.set_shader_parameter("river_flow_speed", river_flow_speed)
		_river_mat.set_shader_parameter("river_normal_strength", river_normal_strength)
		_river_mat.set_shader_parameter("river_foam_intensity", river_foam_intensity)
		_river_mat.set_shader_parameter("river_sandbar_strength", river_sandbar_strength)
		_river_mat.set_shader_parameter("creek_bank_width", creek_bank_width)
		_river_mat.set_shader_parameter("river_bank_strength", river_bank_strength)
		_river_mat.set_shader_parameter("cloud_shadow_speed", cloud_shadow_speed)
		_river_mat.set_shader_parameter("cloud_shadow_scale", cloud_shadow_scale)
		_river_mat.set_shader_parameter("cloud_shadow_strength", cloud_shadow_strength)
		_river_mat.set_shader_parameter("shader_fog_strength", shader_fog_strength)
	if _mat_river_foam != null:
		_mat_river_foam.set_shader_parameter("river_trough_depth", river_trough_depth)
		_mat_river_foam.set_shader_parameter("river_trough_slope_softness", river_trough_slope_softness)
		_mat_river_foam.set_shader_parameter("foam_intensity", river_foam_intensity)
		_mat_river_foam.set_shader_parameter("foam_flow_speed", river_flow_speed * 1.45)
	if _mat_road != null:
		_mat_road.set_shader_parameter("river_trough_depth", river_trough_depth)
		_mat_road.set_shader_parameter("river_trough_slope_softness", river_trough_slope_softness)
		_mat_road.set_shader_parameter("road_albedo_brightness", road_albedo_brightness)
		_mat_road.set_shader_parameter("road_rut_depth", road_rut_depth)
		_mat_road.set_shader_parameter("road_rut_darkness", road_rut_darkness)
		_mat_road.set_shader_parameter("road_edge_noise_strength", road_edge_noise_strength)
		_mat_road.set_shader_parameter("cloud_shadow_speed", cloud_shadow_speed)
		_mat_road.set_shader_parameter("cloud_shadow_scale", cloud_shadow_scale)
		_mat_road.set_shader_parameter("cloud_shadow_strength", cloud_shadow_strength)
		_mat_road.set_shader_parameter("shader_fog_strength", shader_fog_strength)
	if _mat_road_node != null:
		_mat_road_node.set_shader_parameter("river_trough_depth", river_trough_depth)
		_mat_road_node.set_shader_parameter("river_trough_slope_softness", river_trough_slope_softness)
		_mat_road_node.set_shader_parameter("node_dirt_brightness", road_node_dirt_brightness)
		_mat_road_node.set_shader_parameter("node_edge_noise_strength", road_edge_noise_strength)
		_mat_road_node.set_shader_parameter("node_grit_sharpness", road_node_grit_sharpness)
		_mat_road_node.set_shader_parameter("cloud_shadow_speed", cloud_shadow_speed)
		_mat_road_node.set_shader_parameter("cloud_shadow_scale", cloud_shadow_scale)
		_mat_road_node.set_shader_parameter("cloud_shadow_strength", cloud_shadow_strength)
		_mat_road_node.set_shader_parameter("shader_fog_strength", shader_fog_strength)


func _get_or_build_noise_lut_tex() -> ImageTexture:
	if _noise_lut_tex != null:
		return _noise_lut_tex
	# 256x256 seamless RGBA8 noise LUT: R=h(x,y), G=h(x+1,y), B=h(x,y+1), A=h(x+1,y+1)
	# Enables 1-tap hardware bilinear cubic noise2d() & 1-tap analytic texelFetch noise2d_grad() in shaders!
	const N := 256
	var h := PackedByteArray()
	h.resize(N * N)
	for y in range(N):
		var row := y * N
		for x in range(N):
			var v: int = ((x * 374761393 + y * 668265263) & 0xFFFFFFFF)
			v = (((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF)
			h[row + x] = ((v ^ (v >> 16)) & 0xFF)
	var rgba := PackedByteArray()
	rgba.resize(N * N * 4)
	for y in range(N):
		var row0 := y * N
		var row1 := ((y + 1) & 255) * N
		for x in range(N):
			var x1 := (x + 1) & 255
			var idx := (row0 + x) * 4
			rgba[idx] = h[row0 + x]
			rgba[idx + 1] = h[row0 + x1]
			rgba[idx + 2] = h[row1 + x]
			rgba[idx + 3] = h[row1 + x1]
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, rgba)
	_noise_lut_tex = ImageTexture.create_from_image(img)
	return _noise_lut_tex


func _make_terrain_mat(grain_tex: Texture2D, skirt: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	if ResourceLoader.exists("res://shaders/map_3d_terrain.gdshader"):
		mat.shader = load("res://shaders/map_3d_terrain.gdshader")
	if grain_tex != null:
		mat.set_shader_parameter("grain_tex", grain_tex)
	mat.set_shader_parameter("noise_lut_tex", _get_or_build_noise_lut_tex())
	if _relief_tex != null:
		mat.set_shader_parameter("relief_tex", _relief_tex)
	if _water_tex != null:
		mat.set_shader_parameter("water_tex", _water_tex)
	if _biomes_a_tex != null:
		mat.set_shader_parameter("biomes_a_tex", _biomes_a_tex)
	if _biomes_b_tex != null:
		mat.set_shader_parameter("biomes_b_tex", _biomes_b_tex)
	if _terrain_alb_tex != null:
		mat.set_shader_parameter("terrain_albedo_tex", _terrain_alb_tex)
	if _terrain_nrm_tex != null:
		mat.set_shader_parameter("terrain_normal_tex", _terrain_nrm_tex)
	if _terrain_ormh_tex != null:
		mat.set_shader_parameter("terrain_ormh_tex", _terrain_ormh_tex)
		mat.set_shader_parameter("has_ormh_tex", 1.0)
	if _terrain_detail_nrm_tex != null:
		mat.set_shader_parameter("terrain_detail_normal_tex", _terrain_detail_nrm_tex)
		mat.set_shader_parameter("has_detail_nrm_tex", 1.0)
	if _forest_mask_tex != null:
		mat.set_shader_parameter("forest_mask_tex", _forest_mask_tex)
		mat.set_shader_parameter("has_forest_mask_tex", 1.0)
	if _farmland_mask_tex != null:
		mat.set_shader_parameter("farmland_mask_tex", _farmland_mask_tex)
		mat.set_shader_parameter("has_farmland_mask_tex", 1.0)
	if _bathymetry_tex != null:
		mat.set_shader_parameter("bathymetry_tex", _bathymetry_tex)
		mat.set_shader_parameter("has_bathy_tex", 1.0)
	if _bldg_pbr_alb_tex != null and _bldg_pbr_nrm_tex != null:
		mat.set_shader_parameter("bldg_pbr_albedo_tex", _bldg_pbr_alb_tex)
		mat.set_shader_parameter("bldg_pbr_normal_tex", _bldg_pbr_nrm_tex)
		mat.set_shader_parameter("has_bldg_pbr_tex", 1.0)
	if _plains_det_alb_tex != null and _plains_det_nrm_tex != null:
		mat.set_shader_parameter("plains_detail_albedo_tex", _plains_det_alb_tex)
		mat.set_shader_parameter("plains_detail_normal_tex", _plains_det_nrm_tex)
		mat.set_shader_parameter("has_plains_detail_tex", 1.0)
	mat.set_shader_parameter("has_dem_tex", 1.0 if _has_dem_tex else 0.0)
	mat.set_shader_parameter("max_relief_h", MAX_RELIEF_H)
	mat.set_shader_parameter("use_depth_water", 1.0)
	mat.set_shader_parameter("use_depth_lake", 0.0 if skirt else 1.0)
	mat.set_shader_parameter("water_level", WATER_Y)
	if _political_vp != null:
		mat.set_shader_parameter("political_tex", _political_vp.get_texture())
	if _hl_vp != null:
		mat.set_shader_parameter("hl_tex", _hl_vp.get_texture())
	if _local_pol_vp != null:
		mat.set_shader_parameter("local_pol_tex", _local_pol_vp.get_texture())
	if _local_hl_vp != null:
		mat.set_shader_parameter("local_hl_tex", _local_hl_vp.get_texture())
	if _local_riv_vp != null:
		mat.set_shader_parameter("local_riv_tex", _local_riv_vp.get_texture())
	mat.set_shader_parameter("local_mask_bounds", _local_mask_bounds)
	mat.set_shader_parameter("has_local_mask", 1.0 if _local_mask_active else 0.0)
	mat.set_shader_parameter("is_skirt", 1.0 if skirt else 0.0)
	mat.set_shader_parameter("world_base_w", MapCamera.BASE_W)
	mat.set_shader_parameter("world_base_h", MapCamera.BASE_H)
	mat.set_shader_parameter("world_base_y", MapCamera.BASE_Y)
	if _light != null:
		var sun_basis := _light.global_transform.basis if _light.is_inside_tree() else _light.transform.basis
		mat.set_shader_parameter("sun_dir", sun_basis.z.normalized())
	return mat


func _build_terrain_meshes(_atlas_tex: Texture2D, grain_tex: Texture2D) -> void:
	# 2-Tier Nested High-Density GPU Clipmap:
	# 1) TerrainInner (255x207): ultra-dense near-mid focus mesh matching/exceeding 8K DEM resolution + real CSM shadows
	# 2) TerrainCore  (215x163): mid-to-horizon surround ring (cleanly discards inside inner_bounds with zero seams)
	# 3) TerrainSkirt (127x47):  global far-horizon fallback at mid-zoom (< 14x)
	var displaced_aabb := AABB(Vector3(-0.55, -2.0, -0.55), Vector3(1.10, MAX_RELIEF_H + 8.0, 1.10))

	_inner_plane = PlaneMesh.new()
	_inner_plane.size = Vector2(1.0, 1.0)
	_inner_plane.subdivide_width = INNER_SUB_W
	_inner_plane.subdivide_depth = INNER_SUB_D

	_terrain_inner = MeshInstance3D.new()
	_terrain_inner.name = "TerrainInner"
	_terrain_inner.mesh = _inner_plane
	_terrain_inner.custom_aabb = displaced_aabb
	_terrain_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_terrain_inner.position = Vector3(800.0, 0.0, MapCamera.BASE_Y + MapCamera.BASE_H * 0.5)
	_terrain_inner.scale = Vector3(120.0, 1.0, 90.0)
	_terrain_inner_mat = _make_terrain_mat(grain_tex, false)
	_terrain_inner_mat.set_shader_parameter("is_outer_ring", 0.0)
	_terrain_inner.material_override = _terrain_inner_mat
	_terrain_inner.visible = false
	_vp.add_child(_terrain_inner)

	_core_plane = PlaneMesh.new()
	_core_plane.size = Vector2(1.0, 1.0)
	_core_plane.subdivide_width = CORE_SUB_W
	_core_plane.subdivide_depth = CORE_SUB_D

	_terrain_core = MeshInstance3D.new()
	_terrain_core.name = "TerrainCore"
	_terrain_core.mesh = _core_plane
	_terrain_core.custom_aabb = displaced_aabb
	_terrain_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_terrain_core.position = Vector3(800.0, 0.0, MapCamera.BASE_Y + MapCamera.BASE_H * 0.5)
	_terrain_core.scale = Vector3(360.0, 1.0, 260.0)
	_terrain_core_mat = _make_terrain_mat(grain_tex, false)
	_terrain_core_mat.set_shader_parameter("is_outer_ring", 1.0)
	_terrain_core.material_override = _terrain_core_mat
	_vp.add_child(_terrain_core)

	var skirt_plane := PlaneMesh.new()
	skirt_plane.size = Vector2(MapCamera.BASE_W * 2.4, MapCamera.BASE_H * 1.15)
	skirt_plane.subdivide_width = SKIRT_SUB_W
	skirt_plane.subdivide_depth = SKIRT_SUB_D

	_terrain_skirt = MeshInstance3D.new()
	_terrain_skirt.name = "TerrainSkirt"
	_terrain_skirt.mesh = skirt_plane
	_terrain_skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_terrain_skirt.position = Vector3(800.0, 0.0, MapCamera.BASE_Y + MapCamera.BASE_H * 0.5)
	_terrain_skirt_mat = _make_terrain_mat(grain_tex, true)
	_terrain_skirt_mat.set_shader_parameter("is_outer_ring", 0.0)
	_terrain_skirt_mat.set_shader_parameter("grid_step_world", (MapCamera.BASE_W * 2.4) / float(SKIRT_SUB_W + 1))
	_terrain_skirt.material_override = _terrain_skirt_mat
	_vp.add_child(_terrain_skirt)

	# True Depth-Refractive Transparent Ocean Plane (reveals submerged coastal reefs, shoals & 3D seabed boulders!)
	var water_plane := PlaneMesh.new()
	water_plane.size = Vector2(1.0, 1.0)
	water_plane.subdivide_width = 16
	water_plane.subdivide_depth = 12
	_water_mat = ShaderMaterial.new()
	if ResourceLoader.exists("res://shaders/map_3d_water.gdshader"):
		_water_mat.shader = load("res://shaders/map_3d_water.gdshader")
	_water_mat.render_priority = -2
	_water_mat.set_shader_parameter("water_level", WATER_Y)
	_water_mat.set_shader_parameter("world_base_w", MapCamera.BASE_W)
	_water_mat.set_shader_parameter("world_base_h", MapCamera.BASE_H)
	_water_mat.set_shader_parameter("world_base_y", MapCamera.BASE_Y)
	if _bathymetry_tex != null:
		_water_mat.set_shader_parameter("bathymetry_tex", _bathymetry_tex)
		_water_mat.set_shader_parameter("has_bathy_tex", 1.0)
	if _water_tex != null:
		_water_mat.set_shader_parameter("water_tex", _water_tex)
	_water_mat.set_shader_parameter("noise_lut_tex", _get_or_build_noise_lut_tex())
	if _light != null:
		var sun_basis_w := _light.global_transform.basis if _light.is_inside_tree() else _light.transform.basis
		_water_mat.set_shader_parameter("sun_dir", sun_basis_w.z.normalized())

	_ocean_water = MeshInstance3D.new()
	_ocean_water.name = "OceanWater3D"
	_ocean_water.mesh = water_plane
	_ocean_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ocean_water.position = Vector3(800.0, WATER_Y, MapCamera.BASE_Y + MapCamera.BASE_H * 0.5)
	_ocean_water.scale = Vector3(MapCamera.BASE_W * 2.4, 1.0, MapCamera.BASE_H * 1.15)
	_ocean_water.material_override = _water_mat
	_vp.add_child(_ocean_water)

	# True DEPTH_TEXTURE + SCREEN_TEXTURE Optical Inland Lake Clipmap (Taihu, Geneva, Great Lakes!)
	var lake_plane := PlaneMesh.new()
	lake_plane.size = Vector2(1.0, 1.0)
	lake_plane.subdivide_width = 127
	lake_plane.subdivide_depth = 95
	_lake_mat = ShaderMaterial.new()
	if ResourceLoader.exists("res://shaders/map_3d_lake.gdshader"):
		_lake_mat.shader = load("res://shaders/map_3d_lake.gdshader")
	_lake_mat.render_priority = -2
	_lake_mat.set_shader_parameter("has_dem_tex", 1.0 if _has_dem_tex else 0.0)
	_lake_mat.set_shader_parameter("max_relief_h", MAX_RELIEF_H)
	_lake_mat.set_shader_parameter("water_level", WATER_Y)
	_lake_mat.set_shader_parameter("world_base_w", MapCamera.BASE_W)
	_lake_mat.set_shader_parameter("world_base_h", MapCamera.BASE_H)
	_lake_mat.set_shader_parameter("world_base_y", MapCamera.BASE_Y)
	if _relief_tex != null:
		_lake_mat.set_shader_parameter("relief_tex", _relief_tex)
	if _water_tex != null:
		_lake_mat.set_shader_parameter("water_tex", _water_tex)
	_lake_mat.set_shader_parameter("noise_lut_tex", _get_or_build_noise_lut_tex())
	if _light != null:
		var sun_basis_l := _light.global_transform.basis if _light.is_inside_tree() else _light.transform.basis
		_lake_mat.set_shader_parameter("sun_dir", sun_basis_l.z.normalized())
	_lake_water = MeshInstance3D.new()
	_lake_water.name = "LakeWater3D"
	_lake_water.mesh = lake_plane
	_lake_water.custom_aabb = displaced_aabb
	_lake_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lake_water.position = Vector3(800.0, 0.0, MapCamera.BASE_Y + MapCamera.BASE_H * 0.5)
	_lake_water.scale = Vector3(120.0, 1.0, 90.0)
	_lake_water.material_override = _lake_mat
	_lake_water.visible = false
	_vp.add_child(_lake_water)

	# Bind world terrain & PBR soil atlases onto terrain-hugging dirt road & trampled-earth node plaza shaders
	for rmat: ShaderMaterial in [_mat_road, _mat_road_node]:
		if rmat == null:
			continue
		if _relief_tex != null:
			rmat.set_shader_parameter("relief_tex", _relief_tex)
		if _water_tex != null:
			rmat.set_shader_parameter("water_tex", _water_tex)
		if _biomes_a_tex != null:
			rmat.set_shader_parameter("biomes_a_tex", _biomes_a_tex)
		if _biomes_b_tex != null:
			rmat.set_shader_parameter("biomes_b_tex", _biomes_b_tex)
		if _political_vp != null:
			rmat.set_shader_parameter("political_tex", _political_vp.get_texture())
		if _bathymetry_tex != null:
			rmat.set_shader_parameter("bathymetry_tex", _bathymetry_tex)
			rmat.set_shader_parameter("has_bathy_tex", 1.0)
		if _forest_mask_tex != null:
			rmat.set_shader_parameter("forest_mask_tex", _forest_mask_tex)
			rmat.set_shader_parameter("has_forest_mask_tex", 1.0)
		if _bldg_pbr_alb_tex != null and _bldg_pbr_nrm_tex != null:
			rmat.set_shader_parameter("bldg_pbr_albedo_tex", _bldg_pbr_alb_tex)
			rmat.set_shader_parameter("bldg_pbr_normal_tex", _bldg_pbr_nrm_tex)
			rmat.set_shader_parameter("has_bldg_pbr_tex", 1.0)
		if _local_riv_vp != null:
			rmat.set_shader_parameter("local_riv_tex", _local_riv_vp.get_texture())
		rmat.set_shader_parameter("local_mask_bounds", _local_mask_bounds)
		rmat.set_shader_parameter("has_local_mask", 1.0 if _local_mask_active else 0.0)
		rmat.set_shader_parameter("has_dem_tex", 1.0 if _has_dem_tex else 0.0)
		rmat.set_shader_parameter("max_relief_h", MAX_RELIEF_H)
		rmat.set_shader_parameter("water_level", WATER_Y)
		rmat.set_shader_parameter("world_base_w", MapCamera.BASE_W)
		rmat.set_shader_parameter("world_base_h", MapCamera.BASE_H)
		rmat.set_shader_parameter("world_base_y", MapCamera.BASE_Y)
		if _light != null:
			var sun_basis_r := _light.global_transform.basis if _light.is_inside_tree() else _light.transform.basis
			rmat.set_shader_parameter("sun_dir", sun_basis_r.z.normalized())

	if _mat_river_foam != null:
		if _relief_tex != null:
			_mat_river_foam.set_shader_parameter("relief_tex", _relief_tex)
		if _water_tex != null:
			_mat_river_foam.set_shader_parameter("water_tex", _water_tex)
		_mat_river_foam.set_shader_parameter("has_dem_tex", 1.0 if _has_dem_tex else 0.0)
		_mat_river_foam.set_shader_parameter("max_relief_h", MAX_RELIEF_H)
		_mat_river_foam.set_shader_parameter("water_level", WATER_Y)
		_mat_river_foam.set_shader_parameter("world_base_w", MapCamera.BASE_W)
		_mat_river_foam.set_shader_parameter("world_base_h", MapCamera.BASE_H)
		_mat_river_foam.set_shader_parameter("world_base_y", MapCamera.BASE_Y)
		if _light != null:
			var sun_basis_rf := _light.global_transform.basis if _light.is_inside_tree() else _light.transform.basis
			_mat_river_foam.set_shader_parameter("sun_dir", sun_basis_rf.z.normalized())


func _build_border_meshes() -> void:
	var shader: Shader = load("res://shaders/map_3d_border.gdshader") if ResourceLoader.exists("res://shaders/map_3d_border.gdshader") else null
	_border_intl_mat = ShaderMaterial.new()
	_border_state_mat = ShaderMaterial.new()
	_border_hl_mat = ShaderMaterial.new()
	_border_front_mat = ShaderMaterial.new()
	if shader != null:
		_border_intl_mat.shader = shader
		_border_state_mat.shader = shader
		_border_hl_mat.shader = shader
		_border_front_mat.shader = shader
	_border_intl_mat.set_shader_parameter("border_width", 0.24)
	_border_intl_mat.set_shader_parameter("height_lift", 0.05)
	_border_intl_mat.set_shader_parameter("is_dashed", 0.0)

	_border_state_mat.set_shader_parameter("border_width", 0.12)
	_border_state_mat.set_shader_parameter("height_lift", 0.04)
	_border_state_mat.set_shader_parameter("is_dashed", 1.0)
	_border_state_mat.set_shader_parameter("dash_freq", 1.4)

	_border_hl_mat.set_shader_parameter("border_width", 0.16)
	_border_hl_mat.set_shader_parameter("height_lift", 0.10)
	_border_hl_mat.set_shader_parameter("is_dashed", 0.0)
	_border_hl_mat.set_shader_parameter("has_contrast_rim", 1.0)

	_border_front_mat.set_shader_parameter("border_width", 0.42)
	_border_front_mat.set_shader_parameter("height_lift", 0.12)
	_border_front_mat.set_shader_parameter("is_frontline", 1.0)

	for bmat: ShaderMaterial in [_border_intl_mat, _border_state_mat, _border_hl_mat, _border_front_mat]:
		if _relief_tex != null:
			bmat.set_shader_parameter("relief_tex", _relief_tex)
		if _water_tex != null:
			bmat.set_shader_parameter("water_tex", _water_tex)
		bmat.set_shader_parameter("has_dem_tex", 1.0 if _has_dem_tex else 0.0)
		bmat.set_shader_parameter("max_relief_h", MAX_RELIEF_H)

	_border_intl = MeshInstance3D.new()
	_border_intl.name = "BordersInternational3D"
	_border_intl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_border_intl.material_override = _border_intl_mat
	_vp.add_child(_border_intl)

	_border_state = MeshInstance3D.new()
	_border_state.name = "BordersState3D"
	_border_state.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_border_state.material_override = _border_state_mat
	_border_state.visible = false
	_vp.add_child(_border_state)

	_border_hl = MeshInstance3D.new()
	_border_hl.name = "BorderHighlight3D"
	_border_hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_border_hl.material_override = _border_hl_mat
	_vp.add_child(_border_hl)

	_border_front = MeshInstance3D.new()
	_border_front.name = "BorderWarFront3D"
	_border_front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_border_front.material_override = _border_front_mat
	_vp.add_child(_border_front)


func _build_sea_lane_mesh_for_edges(edges: Array, include_nodes: bool, exclude_canals: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y_h := WATER_Y + 0.055
	var dash_w := 0.24
	var dash_len := 1.45
	var gap_len := 1.55
	var step_len := dash_len + gap_len
	for edge_v in edges:
		var edge: Array = edge_v
		var pts: Array = MapDecorations.static_edge_points(str(edge[0]), str(edge[1]))
		for pi in range(pts.size() - 1):
			var ga: Vector2 = pts[pi]
			var gb: Vector2 = pts[pi + 1]
			var dx_g: float = gb.x - ga.x
			var seg_pairs: Array = []
			if absf(dx_g) <= 180.0:
				seg_pairs.append([MapCamera.geo_to_base(ga), MapCamera.geo_to_base(gb)])
			else:
				var sign_w: float = -1.0 if dx_g > 180.0 else 1.0
				var edge_x: float = -180.0 if dx_g > 180.0 else 180.0
				var uw_bx: float = gb.x + sign_w * 360.0
				var t_e: float = clampf((edge_x - ga.x) / maxf(absf(uw_bx - ga.x), 0.001) * (-1.0 if (uw_bx - ga.x) < 0.0 else 1.0), 0.0, 1.0)
				var ey: float = lerpf(ga.y, gb.y, t_e)
				seg_pairs.append([MapCamera.geo_to_base(ga), MapCamera.geo_to_base(Vector2(edge_x, ey))])
				seg_pairs.append([MapCamera.geo_to_base(Vector2(-edge_x, ey)), MapCamera.geo_to_base(gb)])
			for pair in seg_pairs:
				var pa: Vector2 = pair[0]
				var pb: Vector2 = pair[1]
				var d := pb - pa
				var dlen := d.length()
				if dlen < 0.4:
					continue
				var dir := d / dlen
				var perp := Vector2(-dir.y, dir.x) * (dash_w * 0.5)
				var dist_cur := 0.0
				while dist_cur < dlen:
					var t0 := dist_cur / dlen
					var t1 := minf(1.0, (dist_cur + dash_len) / dlen)
					var q0 := pa.lerp(pb, t0)
					var q1 := pa.lerp(pb, t1)
					for shift_x in [-MapCamera.BASE_W, 0.0, MapCamera.BASE_W]:
						if shift_x < 0.0 and q0.x < WRAP_EDGE_HI and q1.x < WRAP_EDGE_HI:
							continue
						if shift_x > 0.0 and q0.x > WRAP_EDGE_LO and q1.x > WRAP_EDGE_LO:
							continue
						var v0 := Vector3(q0.x - perp.x + shift_x, y_h, q0.y - perp.y)
						var v1 := Vector3(q0.x + perp.x + shift_x, y_h, q0.y + perp.y)
						var v2 := Vector3(q1.x + perp.x + shift_x, y_h, q1.y + perp.y)
						var v3 := Vector3(q1.x - perp.x + shift_x, y_h, q1.y - perp.y)
						st.set_normal(Vector3.UP); st.add_vertex(v0)
						st.set_normal(Vector3.UP); st.add_vertex(v2)
						st.set_normal(Vector3.UP); st.add_vertex(v1)
						st.set_normal(Vector3.UP); st.add_vertex(v0)
						st.set_normal(Vector3.UP); st.add_vertex(v3)
						st.set_normal(Vector3.UP); st.add_vertex(v2)
					dist_cur += step_len
	if include_nodes:
		var rad := 0.58
		for k in MapDecorations.SEA_NODES:
			if exclude_canals and (k == "suez" or k == "panama"):
				continue
			var np := MapCamera.geo_to_base(MapDecorations.SEA_NODES[k])
			for shift_x in [-MapCamera.BASE_W, 0.0, MapCamera.BASE_W]:
				if shift_x < 0.0 and np.x < WRAP_EDGE_HI:
					continue
				if shift_x > 0.0 and np.x > WRAP_EDGE_LO:
					continue
				var c3 := Vector3(np.x + shift_x, y_h + 0.008, np.y)
				for si in range(8):
					var a0 := float(si) * TAU / 8.0
					var a1 := float(si + 1) * TAU / 8.0
					var p0 := c3 + Vector3(cos(a0) * rad, 0.0, sin(a0) * rad)
					var p1 := c3 + Vector3(cos(a1) * rad, 0.0, sin(a1) * rad)
					st.set_normal(Vector3.UP); st.add_vertex(c3)
					st.set_normal(Vector3.UP); st.add_vertex(p1)
					st.set_normal(Vector3.UP); st.add_vertex(p0)
	return st.commit()


func _build_sea_lanes_3d() -> void:
	if _vp == null:
		return
	_sea_lanes_mat = StandardMaterial3D.new()
	_sea_lanes_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sea_lanes_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sea_lanes_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sea_lanes_mat.albedo_color = Color(0.56, 0.72, 0.86, 0.42)
	_sea_lanes_mat.no_depth_test = false
	_sea_lanes_mat.render_priority = 1

	_sea_lanes_canal_mat = StandardMaterial3D.new()
	_sea_lanes_canal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sea_lanes_canal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sea_lanes_canal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sea_lanes_canal_mat.albedo_color = Color(0.92, 0.76, 0.36, 0.62)
	_sea_lanes_canal_mat.render_priority = 1

	_sea_lanes_base_mi = MeshInstance3D.new()
	_sea_lanes_base_mi.name = "SeaLanesStatic3D"
	_sea_lanes_base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea_lanes_base_mi.mesh = _build_sea_lane_mesh_for_edges(MapDecorations.SEA_EDGES, true, true)
	_sea_lanes_base_mi.material_override = _sea_lanes_mat
	_vp.add_child(_sea_lanes_base_mi)

	_sea_lanes_suez_mi = MeshInstance3D.new()
	_sea_lanes_suez_mi.name = "SeaLanesSuez3D"
	_sea_lanes_suez_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea_lanes_suez_mi.mesh = _build_sea_lane_mesh_for_edges(MapDecorations.SUEZ_EDGES, false, false)
	_sea_lanes_suez_mi.material_override = _sea_lanes_canal_mat
	_sea_lanes_suez_mi.visible = false
	_vp.add_child(_sea_lanes_suez_mi)

	_sea_lanes_panama_mi = MeshInstance3D.new()
	_sea_lanes_panama_mi.name = "SeaLanesPanama3D"
	_sea_lanes_panama_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea_lanes_panama_mi.mesh = _build_sea_lane_mesh_for_edges(MapDecorations.PANAMA_EDGES, false, false)
	_sea_lanes_panama_mi.material_override = _sea_lanes_canal_mat
	_sea_lanes_panama_mi.visible = false
	_vp.add_child(_sea_lanes_panama_mi)


func _build_river_meshes() -> void:
	if _vp == null or not FileAccess.file_exists("res://assets/world_rivers.bin"):
		return
	var fa := FileAccess.open("res://assets/world_rivers.bin", FileAccess.READ)
	if fa == null:
		return
	var hdr := fa.get_buffer(4)
	if hdr.get_string_from_ascii() != "MDR1":
		return
	var poly_count := fa.get_32()
	if poly_count <= 0:
		return

	_river_mat = ShaderMaterial.new()
	if ResourceLoader.exists("res://shaders/map_3d_river.gdshader"):
		_river_mat.shader = load("res://shaders/map_3d_river.gdshader")
	_river_mat.render_priority = -1
	if _relief_tex != null:
		_river_mat.set_shader_parameter("relief_tex", _relief_tex)
	if _water_tex != null:
		_river_mat.set_shader_parameter("water_tex", _water_tex)
	if _biomes_a_tex != null:
		_river_mat.set_shader_parameter("biomes_a_tex", _biomes_a_tex)
	if _biomes_b_tex != null:
		_river_mat.set_shader_parameter("biomes_b_tex", _biomes_b_tex)
	_river_mat.set_shader_parameter("has_dem_tex", 1.0 if _has_dem_tex else 0.0)
	_river_mat.set_shader_parameter("max_relief_h", MAX_RELIEF_H)
	_river_mat.set_shader_parameter("water_level", WATER_Y)

	_river_seg_grid.clear()
	_river_draw_polys.clear()
	const CHUNK_X := 16
	const CHUNK_Z := 8
	const CHUNK_N := CHUNK_X * CHUNK_Z
	var chunk_w := MapCamera.BASE_W / float(CHUNK_X)
	var chunk_h := MapCamera.BASE_H / float(CHUNK_Z)
	var builders: Array[SurfaceTool] = []
	var counts: Array[int] = []
	for _c in range(CHUNK_N):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		builders.append(st)
		counts.append(0)

	for _pi in range(poly_count):
		var n_v := fa.get_16()
		if n_v < 2:
			if n_v > 0:
				fa.get_buffer(n_v * 24)
			continue
		var raw := fa.get_buffer(n_v * 24)
		var xs := PackedFloat32Array()
		var zs := PackedFloat32Array()
		var hws := PackedFloat32Array()
		var fds := PackedFloat32Array()
		var sts := PackedFloat32Array()
		var mts := PackedFloat32Array()
		xs.resize(n_v)
		zs.resize(n_v)
		hws.resize(n_v)
		fds.resize(n_v)
		sts.resize(n_v)
		mts.resize(n_v)
		for i in range(n_v):
			var off := i * 24
			xs[i] = raw.decode_float(off)
			zs[i] = raw.decode_float(off + 4)
			hws[i] = raw.decode_float(off + 8)
			fds[i] = raw.decode_float(off + 12)
			sts[i] = raw.decode_float(off + 16)
			mts[i] = raw.decode_float(off + 20)

		var c_pts := PackedVector3Array()
		var l_pts := PackedVector3Array()
		var r_pts := PackedVector3Array()
		var n_xzs := PackedVector3Array()
		var nxs := PackedFloat32Array()
		var nzs := PackedFloat32Array()
		var wfracs := PackedFloat32Array()
		var curvs := PackedFloat32Array()
		c_pts.resize(n_v)
		l_pts.resize(n_v)
		r_pts.resize(n_v)
		n_xzs.resize(n_v)
		nxs.resize(n_v)
		nzs.resize(n_v)
		wfracs.resize(n_v)
		curvs.resize(n_v)
		var bb_min_x := 1e9
		var bb_max_x := -1e9
		var bb_min_z := 1e9
		var bb_max_z := -1e9
		var poly_max_hw := 0.0
		for i in range(n_v):
			var tx := 0.0
			var tz := 0.0
			var bend_val := 0.0
			if i == 0:
				tx = xs[1] - xs[0]
				tz = zs[1] - zs[0]
			elif i == n_v - 1:
				tx = xs[i] - xs[i - 1]
				tz = zs[i] - zs[i - 1]
			else:
				var d1 := Vector2(xs[i] - xs[i - 1], zs[i] - zs[i - 1])
				var d2 := Vector2(xs[i + 1] - xs[i], zs[i + 1] - zs[i])
				var l1 := d1.length()
				var l2 := d2.length()
				if l1 > 1e-4:
					d1 /= l1
				if l2 > 1e-4:
					d2 /= l2
				# Sharp river bend curvature drives animated whitewater rapids in map_3d_river.gdshader (COLOR.b)!
				var turn_sin: float = absf(d1.cross(d2))
				var turn_cos: float = clampf(1.0 - d1.dot(d2), 0.0, 2.0)
				bend_val = clampf((turn_sin * 1.65 + turn_cos * 1.15) / maxf((l1 + l2) * 1.4, 0.28), 0.0, 1.0)
				var avg := d1 + d2
				if avg.length() < 0.08:
					avg = d1
				tx = avg.x
				tz = avg.y
			curvs[i] = bend_val
			var tlen := sqrt(tx * tx + tz * tz)
			if tlen < 1e-5:
				tx = 1.0
				tz = 0.0
			else:
				tx /= tlen
				tz /= tlen
			var nx := -tz
			var nz := tx
			var miter_scale := 1.0
			if i > 0 and i < n_v - 1:
				var d1n := Vector2(xs[i] - xs[i - 1], zs[i] - zs[i - 1]).normalized()
				var n1 := Vector2(-d1n.y, d1n.x)
				var dp := clampf(n1.x * nx + n1.y * nz, 0.72, 1.0)
				miter_scale = minf(1.22, 1.0 / dp)
			var hw := hws[i]
			# Riverbank shoulder width: wide enough that the close-up view shows a real
			# wet-mud → damp-sand → vegetation transition instead of water hard-cutting into land.
			# Scales with channel width so big rivers get broad floodplain shoulders and
			# thin creeks get a modest but still visible damp margin.
			var creek_t := clampf(1.0 - (hw - 0.014) / 0.044, 0.0, 1.0)
			var bank_w := lerpf(clampf(hw * RIVER_BANK_RATIO, RIVER_BANK_MIN, RIVER_BANK_MAX), clampf(hw * 0.95 + 0.030, 0.034, 0.085), creek_t)
			var outer_w := (hw + bank_w) * miter_scale
			# Keep the water surface occupying a believable share of the ribbon so widening
			# the shoulder never turns the river itself into a thin thread.
			wfracs[i] = clampf(hw / maxf(hw + bank_w, 0.001), 0.16, 0.74)
			# Close-up legibility: the ribbon is also widened so the water surface keeps a minimum
			# on-screen footprint at high zoom. A 0.02u channel is only a couple of pixels wide
			# at zoom 14, which reads as a drawn line rather than a river. The shader still uses
			# the true `hw` (passed through UV2) for flow/depth logic, so this only affects the
			# rendered silhouette.
			var display_hw := maxf(hw, RIVER_MIN_DISPLAY_HW)
			var display_outer := (display_hw + bank_w) * miter_scale
			wfracs[i] = clampf(display_hw / maxf(display_hw + bank_w, 0.001), 0.16, 0.74)
			n_xzs[i] = Vector3(nx * miter_scale, 0.0, nz * miter_scale)
			nxs[i] = nx * miter_scale
			nzs[i] = nz * miter_scale
			if xs[i] < bb_min_x:
				bb_min_x = xs[i]
			if xs[i] > bb_max_x:
				bb_max_x = xs[i]
			if zs[i] < bb_min_z:
				bb_min_z = zs[i]
			if zs[i] > bb_max_z:
				bb_max_z = zs[i]
			if hw > poly_max_hw:
				poly_max_hw = hw
			c_pts[i] = Vector3(xs[i], 0.0, zs[i])
			l_pts[i] = Vector3(xs[i] - nx * display_outer, 0.0, zs[i] - nz * display_outer)
			r_pts[i] = Vector3(xs[i] + nx * display_outer, 0.0, zs[i] + nz * display_outer)
		_river_draw_polys.append({
			"xs": xs,
			"zs": zs,
			"hws": hws,
			"sts": sts,
			"mts": mts,
			"nxs": nxs,
			"nzs": nzs,
			"min_x": bb_min_x,
			"max_x": bb_max_x,
			"min_z": bb_min_z,
			"max_z": bb_max_z,
			"max_hw": poly_max_hw,
			"n_v": n_v,
		})
		# Smooth curvature gently over 2 passes so sharp-bend whitewater plumes flow naturally downstream!
		if n_v >= 3:
			for _cp in range(2):
				var nxt_c := curvs.duplicate()
				for i in range(1, n_v - 1):
					nxt_c[i] = clampf(curvs[i - 1] * 0.22 + curvs[i] * 0.48 + curvs[i + 1] * 0.30, 0.0, 1.0)
				curvs = nxt_c

		# Subdivide river spans to <= 0.14u & emit 3-vertex cross-sections (left, center spine, right)
		# so rivers hug 8K DEM valleys cleanly with ZERO close-up terrain poke-through or truncation!
		for i in range(n_v - 1):
			# Index visible, non-faded 3D river centerline segments into fast spatial hash for accurate perpendicular bridge placement
			var rx0: float = xs[i]
			var rz0: float = zs[i]
			var rx1: float = xs[i + 1]
			var rz1: float = zs[i + 1]
			var rhw: float = maxf(hws[i], hws[i + 1])
			var r_st: float = (sts[i] + sts[i + 1]) * 0.5
			var r_mt: float = (mts[i] + mts[i + 1]) * 0.5
			var is_visible_riv_seg: bool = (rhw >= 0.064) and (r_mt >= 0.16) and not (r_st < 0.24 and r_mt > 0.32)
			if is_visible_riv_seg:
				var rseg := [rx0, rz0, rx1, rz1, rhw]
				var gx0: int = int(floorf((minf(rx0, rx1) - rhw - 0.15) / RIVER_GRID_CELL))
				var gx1: int = int(floorf((maxf(rx0, rx1) + rhw + 0.15) / RIVER_GRID_CELL))
				var gz0: int = int(floorf((minf(rz0, rz1) - rhw - 0.15) / RIVER_GRID_CELL))
				var gz1: int = int(floorf((maxf(rz0, rz1) + rhw + 0.15) / RIVER_GRID_CELL))
				for gzi in range(gz0, gz1 + 1):
					for gxi in range(gx0, gx1 + 1):
						var rk := Vector2i(gxi, gzi)
						if not _river_seg_grid.has(rk):
							_river_seg_grid[rk] = []
						(_river_seg_grid[rk] as Array).append(rseg)
			var mid_x := (rx0 + rx1) * 0.5
			var mid_z := (rz0 + rz1) * 0.5
			var cxi := clampi(int(mid_x / chunk_w), 0, CHUNK_X - 1)
			var czi := clampi(int((mid_z - MapCamera.BASE_Y) / chunk_h), 0, CHUNK_Z - 1)
			var ci := czi * CHUNK_X + cxi
			var st: SurfaceTool = builders[ci]
			counts[ci] += 1
			var seg_d := sqrt((xs[i + 1] - xs[i]) * (xs[i + 1] - xs[i]) + (zs[i + 1] - zs[i]) * (zs[i + 1] - zs[i]))
			var sub_n: int = maxi(1, int(ceil(seg_d / 0.14)))
			var col_a := Color(sts[i], mts[i], curvs[i], 1.0)
			var col_b := Color(sts[i + 1], mts[i + 1], curvs[i + 1], 1.0)
			var u2_a := Vector2(wfracs[i], maxf(hws[i], RIVER_MIN_DISPLAY_HW))
			var u2_b := Vector2(wfracs[i + 1], maxf(hws[i + 1], RIVER_MIN_DISPLAY_HW))
			for si in range(sub_n):
				var t0 := float(si) / float(sub_n)
				var t1 := float(si + 1) / float(sub_n)
				var p0l := l_pts[i].lerp(l_pts[i + 1], t0)
				var p0c := c_pts[i].lerp(c_pts[i + 1], t0)
				var p0r := r_pts[i].lerp(r_pts[i + 1], t0)
				var p1l := l_pts[i].lerp(l_pts[i + 1], t1)
				var p1c := c_pts[i].lerp(c_pts[i + 1], t1)
				var p1r := r_pts[i].lerp(r_pts[i + 1], t1)
				var n0 := n_xzs[i].lerp(n_xzs[i + 1], t0)
				var n1 := n_xzs[i].lerp(n_xzs[i + 1], t1)
				var fd0 := lerpf(fds[i], fds[i + 1], t0)
				var fd1 := lerpf(fds[i], fds[i + 1], t1)
				var c0 := col_a.lerp(col_b, t0)
				var c1 := col_a.lerp(col_b, t1)
				var u20 := u2_a.lerp(u2_b, t0)
				var u21 := u2_a.lerp(u2_b, t1)

				# Left half-channel quad (left_bank -> center_spine)
				st.set_normal(n0); st.set_color(c0); st.set_uv(Vector2(-1.0, fd0)); st.set_uv2(u20); st.add_vertex(p0l)
				st.set_normal(n0); st.set_color(c0); st.set_uv(Vector2(0.0, fd0)); st.set_uv2(u20); st.add_vertex(p0c)
				st.set_normal(n1); st.set_color(c1); st.set_uv(Vector2(0.0, fd1)); st.set_uv2(u21); st.add_vertex(p1c)

				st.set_normal(n0); st.set_color(c0); st.set_uv(Vector2(-1.0, fd0)); st.set_uv2(u20); st.add_vertex(p0l)
				st.set_normal(n1); st.set_color(c1); st.set_uv(Vector2(0.0, fd1)); st.set_uv2(u21); st.add_vertex(p1c)
				st.set_normal(n1); st.set_color(c1); st.set_uv(Vector2(-1.0, fd1)); st.set_uv2(u21); st.add_vertex(p1l)

				# Right half-channel quad (center_spine -> right_bank)
				st.set_normal(n0); st.set_color(c0); st.set_uv(Vector2(0.0, fd0)); st.set_uv2(u20); st.add_vertex(p0c)
				st.set_normal(n0); st.set_color(c0); st.set_uv(Vector2(1.0, fd0)); st.set_uv2(u20); st.add_vertex(p0r)
				st.set_normal(n1); st.set_color(c1); st.set_uv(Vector2(1.0, fd1)); st.set_uv2(u21); st.add_vertex(p1r)

				st.set_normal(n0); st.set_color(c0); st.set_uv(Vector2(0.0, fd0)); st.set_uv2(u20); st.add_vertex(p0c)
				st.set_normal(n1); st.set_color(c1); st.set_uv(Vector2(1.0, fd1)); st.set_uv2(u21); st.add_vertex(p1r)
				st.set_normal(n1); st.set_color(c1); st.set_uv(Vector2(0.0, fd1)); st.set_uv2(u21); st.add_vertex(p1c)

	# Sort small creeks first, major navigable rivers last so confluences always preserve major river tier & trough depth!
	_river_draw_polys.sort_custom(func(a_r: Dictionary, b_r: Dictionary) -> bool:
		return float(a_r.max_hw) < float(b_r.max_hw)
	)
	_local_riv_sig = ""

	for ci in range(CHUNK_N):
		if counts[ci] <= 0:
			continue
		var cxi := ci % CHUNK_X
		var czi := int(ci / CHUNK_X)
		var mesh: ArrayMesh = builders[ci].commit()
		mesh.custom_aabb = AABB(
			Vector3(float(cxi) * chunk_w - 6.0, -2.0, MapCamera.BASE_Y + float(czi) * chunk_h - 6.0),
			Vector3(chunk_w + 12.0, MAX_RELIEF_H + 10.0, chunk_h + 12.0)
		)
		var mmi := MeshInstance3D.new()
		mmi.name = "Rivers3D_C%d_%d" % [cxi, czi]
		mmi.mesh = mesh
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.material_override = _river_mat
		# Rivers are now physically carved into terrain depressions and rendered natively inside map_3d_terrain.gdshader
		# (hide floating ribbon meshes while retaining _river_chunks & _river_mat for API/test compatibility!)
		mmi.visible = false
		_vp.add_child(mmi)
		_river_chunks.append(mmi)

		# Reuse exact same mesh with horizontal wrap shifts so Pacific crossing renders seamlessly
		if float(cxi + 1) * chunk_w > 0.0 and float(cxi) * chunk_w < WRAP_EDGE_LO:
			var mmi_w := MeshInstance3D.new()
			mmi_w.name = "Rivers3D_C%d_%d_WrapR" % [cxi, czi]
			mmi_w.mesh = mesh
			mmi_w.position = Vector3(MapCamera.BASE_W, 0.0, 0.0)
			mmi_w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi_w.material_override = _river_mat
			mmi_w.visible = false
			_vp.add_child(mmi_w)
			_river_chunks.append(mmi_w)
		if float(cxi + 1) * chunk_w > WRAP_EDGE_HI:
			var mmi_l := MeshInstance3D.new()
			mmi_l.name = "Rivers3D_C%d_%d_WrapL" % [cxi, czi]
			mmi_l.mesh = mesh
			mmi_l.position = Vector3(-MapCamera.BASE_W, 0.0, 0.0)
			mmi_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi_l.material_override = _river_mat
			mmi_l.visible = false
			_vp.add_child(mmi_l)
			_river_chunks.append(mmi_l)

	apply_visual_tuning()


func _init_political_painter(stage_parent: Control) -> void:
	_political_vp = SubViewport.new()
	_political_vp.name = "PoliticalMask3DVP"
	_political_vp.size = Vector2i(POL_W, POL_H)
	_political_vp.msaa_2d = Viewport.MSAA_4X
	_political_vp.transparent_bg = true
	_political_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_political_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_political_canvas = _PoliticalCanvas.new()
	_political_vp.add_child(_political_canvas)
	stage_parent.add_child(_political_vp)

	_hl_vp = SubViewport.new()
	_hl_vp.name = "HighlightMask3DVP"
	_hl_vp.size = Vector2i(HL_W, HL_H)
	_hl_vp.msaa_2d = Viewport.MSAA_4X
	_hl_vp.transparent_bg = true
	_hl_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_hl_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_hl_canvas = _PoliticalCanvas.new()
	_hl_vp.add_child(_hl_canvas)
	stage_parent.add_child(_hl_vp)

	# Camera-local high-res MSAA 4x clipmap masks: vector-sharp borders & highlights at any close zoom!
	_local_pol_vp = SubViewport.new()
	_local_pol_vp.name = "LocalPoliticalMask3DVP"
	_local_pol_vp.size = Vector2i(LOCAL_MASK_W, LOCAL_MASK_H)
	_local_pol_vp.msaa_2d = Viewport.MSAA_4X
	_local_pol_vp.transparent_bg = true
	_local_pol_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_local_pol_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_local_pol_canvas = _PoliticalCanvas.new()
	_local_pol_vp.add_child(_local_pol_canvas)
	stage_parent.add_child(_local_pol_vp)

	_local_hl_vp = SubViewport.new()
	_local_hl_vp.name = "LocalHighlightMask3DVP"
	_local_hl_vp.size = Vector2i(LOCAL_MASK_W, LOCAL_MASK_H)
	_local_hl_vp.msaa_2d = Viewport.MSAA_4X
	_local_hl_vp.transparent_bg = true
	_local_hl_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_local_hl_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_local_hl_canvas = _PoliticalCanvas.new()
	_local_hl_vp.add_child(_local_hl_canvas)
	stage_parent.add_child(_local_hl_vp)

	# Camera-local MSAA 4x carved river trough (R=concave valley bank, G=recessed water channel, B=river tier)
	_local_riv_vp = SubViewport.new()
	_local_riv_vp.name = "LocalRiverMask3DVP"
	_local_riv_vp.size = Vector2i(LOCAL_MASK_W, LOCAL_MASK_H)
	_local_riv_vp.msaa_2d = Viewport.MSAA_4X
	_local_riv_vp.transparent_bg = false
	_local_riv_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_local_riv_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_local_riv_canvas = _LocalRiverCanvas.new()
	_local_riv_vp.add_child(_local_riv_canvas)
	stage_parent.add_child(_local_riv_vp)


func get_political_texture() -> Texture2D:
	return _political_vp.get_texture() if _political_vp != null else null


func ensure_political_texture(sim, layers, layer_mode: String) -> void:
	_update_political_tex(sim, layers, layer_mode)


func _update_political_tex(sim, layers, layer_mode: String) -> void:
	if _political_vp == null or _political_canvas == null or sim == null or layers == null:
		return
	# 政治色贴图必须直接感知 owners 内容：只依赖 rev 计数器会在割地 / 读档后保留旧国旗色。
	var colony_sig: String = sim.colony_texture_signature()
	var state_sig: String = "%d|%s" % [int(layers.geometry_revision), str(layers._dyn_owners_sig)] if layer_mode in ["political", "terrain"] else "%d|%d" % [int(sim.world_state_rev), int(sim.topology_rev)]
	var psig := "%s|%s|%s|%s|%d" % [
		state_sig, layer_mode, str(sim.player), colony_sig,
		int(sim.alliances.size() + sim.rivals.size() * 17 + (1 if not sim.conflict.state.is_empty() else 0))
	]
	if psig == _pol_sig:
		return
	_pol_sig = psig

	var sx: float = float(POL_W) / MapCamera.BASE_W
	var sy: float = float(POL_H) / MapCamera.BASE_H
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var col_cache: Dictionary = {}
	_pol_region_colors.clear()

	for region in layers.regions:
		var rid: String = str(region.id)
		var tris: PackedVector2Array = layers.region_base_tris.get(rid, PackedVector2Array())
		if tris.is_empty():
			continue
		var own: String = str(sim.owners.get(rid, region.get("owner", "")))
		var col: Color = Color(0.55, 0.58, 0.52, 1.0)

		if layer_mode == "political":
			var eff_own: String = DiplomacyEngine.effective_map_color_owner(sim, own)
			if not col_cache.has(eff_own):
				var cmeta: Dictionary = sim.countries.get(eff_own, {})
				var raw_hex := str(cmeta.get("color", "7d8c78"))
				var ccol := Color(raw_hex)
				if bool(cmeta.get("decentralized", false)):
					# Match 2D parchment atlas: decentralized tribes appear as warm neutral buff with subtle tribal hue tint
					ccol = Color(0.84, 0.79, 0.68, 1.0).lerp(ccol, 0.16)
				col_cache[eff_own] = ccol
			col = col_cache[eff_own]
		elif layer_mode != "terrain":
			# 数据/文化/外交等非政治图层统一走 2D 同源分层着色，杜绝 3D 沙盘出现政治色或口径不一致。
			var lc: Color = layers._region_layer_color(region, sim, layer_mode, "", "")
			if lc.a > 0.02:
				col = Color(lc.r, lc.g, lc.b, 1.0)
			else:
				col = Color(0.72, 0.69, 0.63, 1.0)
		else:
			var eff_own2: String = DiplomacyEngine.effective_map_color_owner(sim, own)
			if not col_cache.has(eff_own2):
				var raw_hex2 := str(sim.countries.get(eff_own2, {}).get("color", "7d8c78"))
				col_cache[eff_own2] = Color(raw_hex2)
			col = col_cache[eff_own2]

		col.a = 1.0
		_pol_region_colors[rid] = col

		var base_n := pts.size()
		pts.resize(base_n + tris.size())
		cols.resize(base_n + tris.size())
		for i in range(tris.size()):
			var v := tris[i]
			pts[base_n + i] = Vector2(v.x * sx, (v.y - MapCamera.BASE_Y) * sy)
			cols[base_n + i] = col

	if layer_mode == "political" or layer_mode == "terrain":
		for ce_v in layers._active_colony_entries(sim):
			var ce: Dictionary = ce_v
			var c_hex := str(sim.countries.get(str(ce.cid), {}).get("color", "4c89b8"))
			var c_col: Color = Color(c_hex)
			c_col.a = 1.0
			for cc_v in ce.claimed_cells:
				var ctris: PackedVector2Array = cc_v.tris
				if ctris.is_empty():
					continue
				var cb_n := pts.size()
				pts.resize(cb_n + ctris.size())
				cols.resize(cb_n + ctris.size())
				for ci in range(ctris.size()):
					var cv := ctris[ci]
					pts[cb_n + ci] = Vector2(cv.x * sx, (cv.y - MapCamera.BASE_Y) * sy)
					cols[cb_n + ci] = c_col
			var nc: Dictionary = ce.next_cell
			if not nc.is_empty() and not bool(ce.paused):
				var ntris: PackedVector2Array = nc.tris
				if not ntris.is_empty():
					var f_col := Color(0.84, 0.79, 0.68, 1.0).lerp(c_col, 0.34)
					f_col.a = 1.0
					var nb_n := pts.size()
					pts.resize(nb_n + ntris.size())
					cols.resize(nb_n + ntris.size())
					for ni in range(ntris.size()):
						var nv := ntris[ni]
						pts[nb_n + ni] = Vector2(nv.x * sx, (nv.y - MapCamera.BASE_Y) * sy)
						cols[nb_n + ni] = f_col

	_political_canvas.tri_pts = pts
	_political_canvas.tri_cols = cols
	_political_canvas.queue_redraw()
	_political_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Ensure the 3D SubViewport re-renders for 3 frames after political texture changes (even if camera is stationary!)
	_cam_active_frames = maxi(_cam_active_frames, 3)
	if _active and _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _update_hl_tex(layers, selected_id: String, hover_id: String, topo_rev: int = 0, selected_country: String = "", hover_country: String = "", sim = null) -> void:
	if _hl_vp == null or _hl_canvas == null or layers == null:
		return
	var col_sig: String = str(sim.colony_texture_signature()) if sim != null else ""
	var lhg_sig: String = str(layers.lens_hover_sig) if layers.get("lens_hover_sig") != null else ""
	# 签名纳入拓扑修订号、殖民微地块签名、国家高亮与整州透镜联动高亮：任何分割/合并/殖民或选国/整州悬停变更都会同步更新高亮遮罩。
	var hsig := "%s|%s|%s|%s|%d|%d|%s|%s" % [selected_id, hover_id, selected_country, hover_country, topo_rev, int(layers._last_owner_hash), col_sig, lhg_sig]
	if hsig == _hl_tex_sig:
		return
	_hl_tex_sig = hsig
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var sx: float = float(HL_W) / MapCamera.BASE_W
	var sy: float = float(HL_H) / MapCamera.BASE_H
	# Linear mask channels: R = hover_mask, G = selected_mask (100% alpha avoids black premul fringe)
	var entries := []
	var seen_hl: Dictionary = {}
	var lhg: Dictionary = layers.lens_hover_group if layers.get("lens_hover_group") is Dictionary else {}
	if selected_id != "":
		var sel_hov: bool = (hover_id == selected_id) or lhg.has(selected_id)
		var sel_col := Color(1.0 if sel_hov else 0.0, 1.0, 0.0, 1.0)
		entries.append([selected_id, sel_col])
		seen_hl[selected_id] = true
	if hover_id != "" and hover_id != selected_id:
		entries.append([hover_id, Color(1.0, 0.0, 0.0, 1.0)])
		seen_hl[hover_id] = true
	for g_rid_v in lhg.keys():
		var g_rid: String = str(g_rid_v)
		if g_rid != "" and not seen_hl.has(g_rid):
			entries.append([g_rid, Color(1.0, 0.0, 0.0, 1.0)])
			seen_hl[g_rid] = true
	if selected_country != "":
		var sc_col := Color(1.0 if hover_country == selected_country else 0.0, 1.0, 0.0, 1.0)
		for crid_v in layers.owner_regions.get(selected_country, []):
			var crid: String = str(crid_v)
			if crid != "" and not seen_hl.has(crid):
				entries.append([crid, sc_col])
				seen_hl[crid] = true
	if hover_country != "" and hover_country != selected_country:
		for hrid_v in layers.owner_regions.get(hover_country, []):
			var hrid: String = str(hrid_v)
			if hrid != "" and not seen_hl.has(hrid):
				entries.append([hrid, Color(1.0, 0.0, 0.0, 1.0)])
				seen_hl[hrid] = true
	for ii in range(entries.size()):
		var rid: String = str(entries[ii][0])
		if rid == "":
			continue
		var tris: PackedVector2Array = layers.region_base_tris.get(rid, PackedVector2Array())
		if tris.is_empty():
			continue
		var col: Color = entries[ii][1]
		var base_n := pts.size()
		pts.resize(base_n + tris.size())
		cols.resize(base_n + tris.size())
		for i in range(tris.size()):
			var v := tris[i]
			pts[base_n + i] = Vector2(v.x * sx, (v.y - MapCamera.BASE_Y) * sy)
			cols[base_n + i] = col
	_hl_region_entries = entries
	_hl_colony_entries.clear()
	if sim != null and (selected_country != "" or hover_country != ""):
		for ce_v in layers._active_colony_entries(sim):
			var ce: Dictionary = ce_v
			var col_cid := str(ce.cid)
			var hl_c := Color(0.0, 0.0, 0.0, 0.0)
			if col_cid == selected_country:
				hl_c = Color(1.0 if hover_country == selected_country else 0.0, 1.0, 0.0, 1.0)
			elif col_cid == hover_country:
				hl_c = Color(1.0, 0.0, 0.0, 1.0)
			else:
				continue
			for cc_v in ce.claimed_cells:
				var ctris: PackedVector2Array = cc_v.tris
				if ctris.is_empty():
					continue
				_hl_colony_entries.append([ctris, hl_c])
				var cb_n := pts.size()
				pts.resize(cb_n + ctris.size())
				cols.resize(cb_n + ctris.size())
				for ci in range(ctris.size()):
					var cv := ctris[ci]
					pts[cb_n + ci] = Vector2(cv.x * sx, (cv.y - MapCamera.BASE_Y) * sy)
					cols[cb_n + ci] = hl_c
	_hl_canvas.tri_pts = pts
	_hl_canvas.tri_cols = cols
	_hl_canvas.queue_redraw()
	_hl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _update_local_masks(sim, layers, layer_mode: String, zoom: float, target: Vector3, need_x0: float, need_z0: float, need_x1: float, need_z1: float) -> void:
	if _local_pol_vp == null or _local_hl_vp == null or layers == null:
		_local_mask_active = false
		return
	if zoom < LOCAL_MASK_MIN_ZOOM:
		_local_mask_active = false
		return

	var need_w := maxf(need_x1 - need_x0, 2.0)
	var need_h := maxf(need_z1 - need_z0, 2.0)
	var cur_w := _local_mask_bounds.z - _local_mask_bounds.x
	var cur_h := _local_mask_bounds.w - _local_mask_bounds.y
	var bounds_valid := (
		_local_mask_active
		and cur_w > 1.0 and cur_h > 1.0
		and need_x0 >= _local_mask_bounds.x and need_x1 <= _local_mask_bounds.z
		and need_z0 >= _local_mask_bounds.y and need_z1 <= _local_mask_bounds.w
		and cur_w <= need_w * 2.55 and cur_w >= need_w * 1.08
		and cur_h <= need_h * 2.55 and cur_h >= need_h * 1.08
	)

	var bounds_changed := false
	if not bounds_valid:
		var alloc_w := clampf(need_w * 1.62, 4.0, 380.0)
		var alloc_h := clampf(need_h * 1.52, 4.0, 300.0)
		var cx := target.x
		var cz := (need_z0 + need_z1) * 0.5
		_local_mask_bounds = Vector4(cx - alloc_w * 0.5, cz - alloc_h * 0.5, cx + alloc_w * 0.5, cz + alloc_h * 0.5)
		bounds_changed = true
	_local_mask_active = true

	var lx0 := _local_mask_bounds.x
	var lz0 := _local_mask_bounds.y
	var lx1 := _local_mask_bounds.z
	var lz1 := _local_mask_bounds.w
	var sx := float(LOCAL_MASK_W) / maxf(lx1 - lx0, 0.001)
	var sy := float(LOCAL_MASK_H) / maxf(lz1 - lz0, 0.001)
	var k_min := int(floor(lx0 / MapCamera.BASE_W))
	var k_max := int(floor(lx1 / MapCamera.BASE_W))
	var bsig := "%.2f,%.2f,%.2f,%.2f" % [lx0, lz0, lx1, lz1]

	var want_pol_sig := bsig + "|" + _pol_sig
	if bounds_changed or want_pol_sig != _local_pol_sig:
		_local_pol_sig = want_pol_sig
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for region in layers.regions:
			var rid: String = str(region.id)
			var bb: Rect2 = layers.region_base_bbox.get(rid, Rect2())
			if bb == Rect2():
				continue
			if bb.position.y + bb.size.y < lz0 or bb.position.y > lz1:
				continue
			var tris: PackedVector2Array = layers.region_base_tris.get(rid, PackedVector2Array())
			if tris.is_empty():
				continue
			var col: Color = _pol_region_colors.get(rid, Color(0.55, 0.58, 0.52, 1.0))
			for k in range(k_min, k_max + 1):
				var x_shift := float(k) * MapCamera.BASE_W
				if bb.position.x + x_shift + bb.size.x < lx0 or bb.position.x + x_shift > lx1:
					continue
				var base_n := pts.size()
				var tlen := tris.size()
				pts.resize(base_n + tlen)
				cols.resize(base_n + tlen)
				for i in range(tlen):
					var v := tris[i]
					pts[base_n + i] = Vector2((v.x + x_shift - lx0) * sx, (v.y - lz0) * sy)
					cols[base_n + i] = col
		if sim != null and (layer_mode == "political" or layer_mode == "terrain"):
			for ce_v in layers._active_colony_entries(sim):
				var ce: Dictionary = ce_v
				var c_hex := str(sim.countries.get(str(ce.cid), {}).get("color", "4c89b8"))
				var c_col := Color(c_hex)
				c_col.a = 1.0
				for cc_v in ce.claimed_cells:
					var ctris: PackedVector2Array = cc_v.tris
					if ctris.is_empty():
						continue
					for k in range(k_min, k_max + 1):
						var x_shift := float(k) * MapCamera.BASE_W
						var cb_n := pts.size()
						pts.resize(cb_n + ctris.size())
						cols.resize(cb_n + ctris.size())
						for ci in range(ctris.size()):
							var cv := ctris[ci]
							pts[cb_n + ci] = Vector2((cv.x + x_shift - lx0) * sx, (cv.y - lz0) * sy)
							cols[cb_n + ci] = c_col
				var nc: Dictionary = ce.next_cell
				if not nc.is_empty() and not bool(ce.paused):
					var ntris: PackedVector2Array = nc.tris
					if not ntris.is_empty():
						var f_col := Color(0.84, 0.79, 0.68, 1.0).lerp(c_col, 0.34)
						f_col.a = 1.0
						for k in range(k_min, k_max + 1):
							var x_shift := float(k) * MapCamera.BASE_W
							var nb_n := pts.size()
							pts.resize(nb_n + ntris.size())
							cols.resize(nb_n + ntris.size())
							for ni in range(ntris.size()):
								var nv := ntris[ni]
								pts[nb_n + ni] = Vector2((nv.x + x_shift - lx0) * sx, (nv.y - lz0) * sy)
								cols[nb_n + ni] = f_col
		_local_pol_canvas.tri_pts = pts
		_local_pol_canvas.tri_cols = cols
		_local_pol_canvas.queue_redraw()
		_local_pol_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_cam_active_frames = maxi(_cam_active_frames, 3)

	var want_hl_sig := bsig + "|" + _hl_tex_sig
	if bounds_changed or want_hl_sig != _local_hl_sig:
		_local_hl_sig = want_hl_sig
		var hpts := PackedVector2Array()
		var hcols := PackedColorArray()
		for entry in _hl_region_entries:
			var rid: String = str(entry[0])
			if rid == "":
				continue
			var bb: Rect2 = layers.region_base_bbox.get(rid, Rect2())
			if bb != Rect2() and (bb.position.y + bb.size.y < lz0 or bb.position.y > lz1):
				continue
			var tris: PackedVector2Array = layers.region_base_tris.get(rid, PackedVector2Array())
			if tris.is_empty():
				continue
			var hcol: Color = entry[1]
			for k in range(k_min, k_max + 1):
				var x_shift := float(k) * MapCamera.BASE_W
				if bb != Rect2() and (bb.position.x + x_shift + bb.size.x < lx0 or bb.position.x + x_shift > lx1):
					continue
				var base_n := hpts.size()
				var tlen := tris.size()
				hpts.resize(base_n + tlen)
				hcols.resize(base_n + tlen)
				for i in range(tlen):
					var v := tris[i]
					hpts[base_n + i] = Vector2((v.x + x_shift - lx0) * sx, (v.y - lz0) * sy)
					hcols[base_n + i] = hcol
		for centry in _hl_colony_entries:
			var ctris: PackedVector2Array = centry[0]
			var ccol: Color = centry[1]
			for k in range(k_min, k_max + 1):
				var x_shift := float(k) * MapCamera.BASE_W
				var cb_n := hpts.size()
				hpts.resize(cb_n + ctris.size())
				hcols.resize(cb_n + ctris.size())
				for ci in range(ctris.size()):
					var cv := ctris[ci]
					hpts[cb_n + ci] = Vector2((cv.x + x_shift - lx0) * sx, (cv.y - lz0) * sy)
					hcols[cb_n + ci] = ccol
		_local_hl_canvas.tri_pts = hpts
		_local_hl_canvas.tri_cols = hcols
		_local_hl_canvas.queue_redraw()
		_local_hl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_cam_active_frames = maxi(_cam_active_frames, 3)

	var want_riv_sig := "%s|%d" % [bsig, _river_draw_polys.size()]
	if _local_riv_vp != null and _local_riv_canvas != null and (bounds_changed or want_riv_sig != _local_riv_sig):
		_local_riv_sig = want_riv_sig
		var rpts := PackedVector2Array()
		var rcols := PackedColorArray()
		const RIV_PAD := 0.85
		var vis_rivers: Array = []
		for rp_d in _river_draw_polys:
			if float(rp_d.max_z) < lz0 - RIV_PAD or float(rp_d.min_z) > lz1 + RIV_PAD:
				continue
			var rmin_x: float = float(rp_d.min_x)
			var rmax_x: float = float(rp_d.max_x)
			for k in range(k_min, k_max + 1):
				var x_shift := float(k) * MapCamera.BASE_W
				if rmax_x + x_shift < lx0 - RIV_PAD or rmin_x + x_shift > lx1 + RIV_PAD:
					continue
				vis_rivers.append([rp_d, x_shift])
		# 2-pass monotonic rasterization:
		# Pass 0: carved concave valley trough (R=1, G=0, B=tier, alpha=0->0.48->0.96->0.96->0.48->0)
		# Pass 1: recessed liquid water inside trough (R=1, G=1, B=tier, alpha=0->0.80->1.0->0.80->0)
		for pass_i in range(2):
			for vr_pair in vis_rivers:
				var rp_d: Dictionary = vr_pair[0]
				var x_shift: float = float(vr_pair[1])
				var rxs: PackedFloat32Array = rp_d.xs
				var rzs: PackedFloat32Array = rp_d.zs
				var rhws: PackedFloat32Array = rp_d.hws
				var rsts: PackedFloat32Array = rp_d.sts
				var rmts: PackedFloat32Array = rp_d.mts
				var rnxs: PackedFloat32Array = rp_d.nxs
				var rnzs: PackedFloat32Array = rp_d.nzs
				var nv: int = int(rp_d.n_v)
				for i in range(nv - 1):
					var ax := rxs[i] + x_shift
					var az := rzs[i]
					var bx := rxs[i + 1] + x_shift
					var bz := rzs[i + 1]
					if maxf(ax, bx) < lx0 - RIV_PAD or minf(ax, bx) > lx1 + RIV_PAD:
						continue
					if maxf(az, bz) < lz0 - RIV_PAD or minf(az, bz) > lz1 + RIV_PAD:
						continue
					var hw0 := rhws[i]
					var hw1 := rhws[i + 1]
					var st0 := rsts[i]
					var st1 := rsts[i + 1]
					var mt0 := rmts[i]
					var mt1 := rmts[i + 1]
					var ef0 := lerpf(1.0, smoothstep(0.0, 0.36, st0), smoothstep(0.18, 0.48, mt0)) * smoothstep(0.0, 0.06, mt0)
					var ef1 := lerpf(1.0, smoothstep(0.0, 0.36, st1), smoothstep(0.18, 0.48, mt1)) * smoothstep(0.0, 0.06, mt1)
					if ef0 <= 0.004 and ef1 <= 0.004:
						continue
					var wat0 := clampf(hw0 * 0.56, 0.015, 0.095)
					var wat1 := clampf(hw1 * 0.56, 0.015, 0.095)
					var tier0 := 0.16 + 0.84 * clampf((hw0 - 0.014) / 0.135, 0.0, 1.0)
					var tier1 := 0.16 + 0.84 * clampf((hw1 - 0.014) / 0.135, 0.0, 1.0)
					var nx0 := rnxs[i]
					var nz0 := rnzs[i]
					var nx1 := rnxs[i + 1]
					var nz1 := rnzs[i + 1]
					if pass_i == 0:
						var bs0 := clampf(wat0 * 1.35 + 0.038, 0.048, 0.185)
						var bs1 := clampf(wat1 * 1.35 + 0.038, 0.048, 0.185)
						var o0_arr := [-(wat0 + bs0), -(wat0 + bs0 * 0.44), -wat0, wat0, wat0 + bs0 * 0.44, wat0 + bs0]
						var o1_arr := [-(wat1 + bs1), -(wat1 + bs1 * 0.44), -wat1, wat1, wat1 + bs1 * 0.44, wat1 + bs1]
						var a0_arr := [0.0, 0.48 * ef0, 0.96 * ef0, 0.96 * ef0, 0.48 * ef0, 0.0]
						var a1_arr := [0.0, 0.48 * ef1, 0.96 * ef1, 0.96 * ef1, 0.48 * ef1, 0.0]
						var base_n := rpts.size()
						rpts.resize(base_n + 30)
						rcols.resize(base_n + 30)
						var wi_p := base_n
						for si in range(5):
							var d0a: float = o0_arr[si]
							var d0b: float = o0_arr[si + 1]
							var d1a: float = o1_arr[si]
							var d1b: float = o1_arr[si + 1]
							var p0a := Vector2((ax + nx0 * d0a - lx0) * sx, (az + nz0 * d0a - lz0) * sy)
							var p0b := Vector2((ax + nx0 * d0b - lx0) * sx, (az + nz0 * d0b - lz0) * sy)
							var p1a := Vector2((bx + nx1 * d1a - lx0) * sx, (bz + nz1 * d1a - lz0) * sy)
							var p1b := Vector2((bx + nx1 * d1b - lx0) * sx, (bz + nz1 * d1b - lz0) * sy)
							var c0a := Color(1.0, 0.0, tier0, a0_arr[si])
							var c0b := Color(1.0, 0.0, tier0, a0_arr[si + 1])
							var c1a := Color(1.0, 0.0, tier1, a1_arr[si])
							var c1b := Color(1.0, 0.0, tier1, a1_arr[si + 1])
							rpts[wi_p] = p0a; rcols[wi_p] = c0a
							rpts[wi_p + 1] = p0b; rcols[wi_p + 1] = c0b
							rpts[wi_p + 2] = p1b; rcols[wi_p + 2] = c1b
							rpts[wi_p + 3] = p0a; rcols[wi_p + 3] = c0a
							rpts[wi_p + 4] = p1b; rcols[wi_p + 4] = c1b
							rpts[wi_p + 5] = p1a; rcols[wi_p + 5] = c1a
							wi_p += 6
					else:
						var o0_w := [-wat0, -wat0 * 0.56, 0.0, wat0 * 0.56, wat0]
						var o1_w := [-wat1, -wat1 * 0.56, 0.0, wat1 * 0.56, wat1]
						var a0_w := [0.0, 0.80 * ef0, 1.0 * ef0, 0.80 * ef0, 0.0]
						var a1_w := [0.0, 0.80 * ef1, 1.0 * ef1, 0.80 * ef1, 0.0]
						var base_n := rpts.size()
						rpts.resize(base_n + 24)
						rcols.resize(base_n + 24)
						var wi_p := base_n
						for si in range(4):
							var d0a: float = o0_w[si]
							var d0b: float = o0_w[si + 1]
							var d1a: float = o1_w[si]
							var d1b: float = o1_w[si + 1]
							var p0a := Vector2((ax + nx0 * d0a - lx0) * sx, (az + nz0 * d0a - lz0) * sy)
							var p0b := Vector2((ax + nx0 * d0b - lx0) * sx, (az + nz0 * d0b - lz0) * sy)
							var p1a := Vector2((bx + nx1 * d1a - lx0) * sx, (bz + nz1 * d1a - lz0) * sy)
							var p1b := Vector2((bx + nx1 * d1b - lx0) * sx, (bz + nz1 * d1b - lz0) * sy)
							var c0a := Color(1.0, 1.0, tier0, a0_w[si])
							var c0b := Color(1.0, 1.0, tier0, a0_w[si + 1])
							var c1a := Color(1.0, 1.0, tier1, a1_w[si])
							var c1b := Color(1.0, 1.0, tier1, a1_w[si + 1])
							rpts[wi_p] = p0a; rcols[wi_p] = c0a
							rpts[wi_p + 1] = p0b; rcols[wi_p + 1] = c0b
							rpts[wi_p + 2] = p1b; rcols[wi_p + 2] = c1b
							rpts[wi_p + 3] = p0a; rcols[wi_p + 3] = c0a
							rpts[wi_p + 4] = p1b; rcols[wi_p + 4] = c1b
							rpts[wi_p + 5] = p1a; rcols[wi_p + 5] = c1a
							wi_p += 6
		_local_riv_canvas.tri_pts = rpts
		_local_riv_canvas.tri_cols = rcols
		_local_riv_canvas.queue_redraw()
		_local_riv_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_cam_active_frames = maxi(_cam_active_frames, 3)


func _load_baked_dem_immediate() -> bool:
	if not ResourceLoader.exists("res://assets/world_dem.png"):
		return false
	var dem_tex := ResourceLoader.load("res://assets/world_dem.png") as Texture2D
	if dem_tex == null:
		return false
	var dem_img: Image = dem_tex.get_image()
	if dem_img == null or dem_img.is_empty():
		return false
	if dem_img.is_compressed():
		dem_img.decompress()
	if dem_img.get_format() != Image.FORMAT_RGBA8:
		dem_img.convert(Image.FORMAT_RGBA8)
	# GPU relief_tex keeps the full 4K baked DEM directly; CPU height/land cache downsamples in native C++ to MASK_W x MASK_H for instant startup.
	if dem_img.get_width() > MASK_W or dem_img.get_height() > MASK_H:
		dem_img = dem_img.duplicate()
		dem_img.resize(MASK_W, MASK_H, Image.INTERPOLATE_BILINEAR)

	var dw: int = dem_img.get_width()
	var dh: int = dem_img.get_height()
	if dw <= 0 or dh <= 0:
		return false
	_grid_w = dw
	_grid_h = dh
	var total: int = dw * dh
	_elev_grid.resize(total)
	_land_grid.resize(total)

	_water_tex = ResourceLoader.load("res://assets/world_water.png") as Texture2D if ResourceLoader.exists("res://assets/world_water.png") else null
	if _water_tex != null:
		_water_img = _water_tex.get_image()
		if _water_img != null and _water_img.is_compressed():
			_water_img.decompress()

	var bytes: PackedByteArray = dem_img.get_data()
	# Pre-resize water mask once in C++ & read raw bytes + 4096-entry relief LUT (eliminates 1.85M slow get_pixel/pow calls at boot!)
	var w_bytes := PackedByteArray()
	if _water_img != null and not _water_img.is_empty():
		var w_small: Image = _water_img.duplicate()
		if w_small.get_format() != Image.FORMAT_RGBA8:
			w_small.convert(Image.FORMAT_RGBA8)
		if w_small.get_width() != dw or w_small.get_height() != dh:
			w_small.resize(dw, dh, Image.INTERPOLATE_NEAREST)
		w_bytes = w_small.get_data()
	var has_wb: bool = w_bytes.size() >= total * 4
	var relief_lut := PackedFloat32Array()
	relief_lut.resize(4096)
	for li in range(4096):
		relief_lut[li] = _shape_relief_h(float(li) / 4095.0)
	for i in range(total):
		var bi: int = i * 4
		var h16: int = (int(bytes[bi]) << 8) | int(bytes[bi + 1])
		_elev_grid[i] = relief_lut[h16 >> 4]
		var is_l: int = 1 if (h16 > 0 or int(bytes[bi + 2]) >= 124) else 0
		if is_l == 1 and has_wb:
			if w_bytes[bi + 1] > 61 or w_bytes[bi] > 115:
				is_l = 0
		_land_grid[i] = is_l

	_relief_tex = dem_tex
	_biomes_a_tex = ResourceLoader.load("res://assets/world_biomes_a.png") as Texture2D if ResourceLoader.exists("res://assets/world_biomes_a.png") else null
	_biomes_b_tex = ResourceLoader.load("res://assets/world_biomes_b.png") as Texture2D if ResourceLoader.exists("res://assets/world_biomes_b.png") else null
	_terrain_alb_tex = ResourceLoader.load("res://assets/terrain/terrain_albedo.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/terrain_albedo.png") else null
	_terrain_nrm_tex = ResourceLoader.load("res://assets/terrain/terrain_normal.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/terrain_normal.png") else null
	_terrain_ormh_tex = ResourceLoader.load("res://assets/terrain/terrain_ormh.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/terrain_ormh.png") else null
	_terrain_detail_nrm_tex = ResourceLoader.load("res://assets/terrain/terrain_detail_normal.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/terrain_detail_normal.png") else null
	_forest_mask_tex = ResourceLoader.load("res://assets/world_forest_mask.png") as Texture2D if ResourceLoader.exists("res://assets/world_forest_mask.png") else null
	_farmland_mask_tex = ResourceLoader.load("res://assets/world_farmland_mask.png") as Texture2D if ResourceLoader.exists("res://assets/world_farmland_mask.png") else null
	_bathymetry_tex = ResourceLoader.load("res://assets/world_bathymetry.png") as Texture2D if ResourceLoader.exists("res://assets/world_bathymetry.png") else null
	_color_lut_tex = ResourceLoader.load("res://assets/terrain/terrain_color_lut.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/terrain_color_lut.png") else null
	_parchment_tex = ResourceLoader.load("res://assets/terrain/paper_map_parchment.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/paper_map_parchment.png") else null
	_bldg_pbr_alb_tex = ResourceLoader.load("res://assets/terrain/bldg_pbr_albedo.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/bldg_pbr_albedo.png") else null
	_bldg_pbr_nrm_tex = ResourceLoader.load("res://assets/terrain/bldg_pbr_normal.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/bldg_pbr_normal.png") else null
	_plains_det_alb_tex = ResourceLoader.load("res://assets/terrain/plains_detail_albedo.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/plains_detail_albedo.png") else null
	_plains_det_nrm_tex = ResourceLoader.load("res://assets/terrain/plains_detail_normal.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/plains_detail_normal.png") else null
	_foliage_alb_tex = ResourceLoader.load("res://assets/terrain/foliage_cards_albedo.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/foliage_cards_albedo.png") else null
	_foliage_nrm_tex = ResourceLoader.load("res://assets/terrain/foliage_cards_normal.png") as Texture2D if ResourceLoader.exists("res://assets/terrain/foliage_cards_normal.png") else null
	if _mat_foliage != null and _foliage_alb_tex != null:
		_mat_foliage.set_shader_parameter("foliage_albedo_tex", _foliage_alb_tex)
		if _foliage_nrm_tex != null:
			_mat_foliage.set_shader_parameter("foliage_normal_tex", _foliage_nrm_tex)
		_mat_foliage.set_shader_parameter("has_foliage_atlas", 1.0)
	if _mat_prop is ShaderMaterial and _bldg_pbr_alb_tex != null and _bldg_pbr_nrm_tex != null:
		var pmat := _mat_prop as ShaderMaterial
		pmat.set_shader_parameter("bldg_pbr_albedo_tex", _bldg_pbr_alb_tex)
		pmat.set_shader_parameter("bldg_pbr_normal_tex", _bldg_pbr_nrm_tex)
		pmat.set_shader_parameter("has_bldg_pbr_tex", 1.0)
	if _mat_rock != null and _terrain_alb_tex != null and _terrain_nrm_tex != null:
		_mat_rock.set_shader_parameter("terrain_albedo_tex", _terrain_alb_tex)
		_mat_rock.set_shader_parameter("terrain_normal_tex", _terrain_nrm_tex)
		if _terrain_ormh_tex != null:
			_mat_rock.set_shader_parameter("terrain_ormh_tex", _terrain_ormh_tex)
		if _terrain_detail_nrm_tex != null:
			_mat_rock.set_shader_parameter("terrain_detail_normal_tex", _terrain_detail_nrm_tex)
		if _biomes_b_tex != null:
			_mat_rock.set_shader_parameter("biomes_b_tex", _biomes_b_tex)
		_mat_rock.set_shader_parameter("has_pbr_atlas", 1.0)
	if _biomes_a_tex != null:
		_biomes_a_img = _biomes_a_tex.get_image()
		if _biomes_a_img != null and _biomes_a_img.is_compressed():
			_biomes_a_img.decompress()
	if _biomes_b_tex != null:
		_biomes_b_img = _biomes_b_tex.get_image()
		if _biomes_b_img != null and _biomes_b_img.is_compressed():
			_biomes_b_img.decompress()
	if _water_tex != null:
		_water_img = _water_tex.get_image()
		if _water_img != null and _water_img.is_compressed():
			_water_img.decompress()
	_has_dem_tex = true
	_relief_ready = true
	_mask_pending = false
	return true


func _init_mask_baker(layers, stage_parent: Control) -> void:
	if _load_baked_dem_immediate():
		return
	_grid_w = FB_MASK_W
	_grid_h = FB_MASK_H
	if _elev_grid.size() == _grid_w * _grid_h:
		return
	_elev_grid.resize(_grid_w * _grid_h)
	_elev_grid.fill(0.0)
	_land_grid.resize(_grid_w * _grid_h)
	_land_grid.fill(0)
	if layers == null or layers.region_base_tris.is_empty():
		return
	_mask_vp = SubViewport.new()
	_mask_vp.name = "LandMaskBaker"
	_mask_vp.size = Vector2i(_grid_w, _grid_h)
	_mask_vp.transparent_bg = false
	_mask_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_mask_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

	_mask_canvas = _MaskCanvas.new()
	var sx: float = float(_grid_w) / MapCamera.BASE_W
	var sy: float = float(_grid_h) / MapCamera.BASE_H
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var white := Color(1.0, 1.0, 1.0, 1.0)
	for rid in layers.region_base_tris:
		var tris: PackedVector2Array = layers.region_base_tris[rid]
		var base_n := pts.size()
		pts.resize(base_n + tris.size())
		cols.resize(base_n + tris.size())
		for i in range(tris.size()):
			var v := tris[i]
			pts[base_n + i] = Vector2(v.x * sx, (v.y - MapCamera.BASE_Y) * sy)
			cols[base_n + i] = white
	_mask_canvas.tri_pts = pts
	_mask_canvas.tri_cols = cols
	_mask_vp.add_child(_mask_canvas)
	stage_parent.add_child(_mask_vp)
	_mask_pending = true


func _try_bake_relief_from_vp() -> void:
	if not _mask_pending or _mask_vp == null:
		return
	if DisplayServer.get_name() == "headless":
		_mask_pending = false
		return
	if Engine.get_frames_drawn() < 1:
		return
	var tex := _mask_vp.get_texture()
	if tex == null:
		return
	var src_img := tex.get_image()
	if src_img == null or src_img.is_empty():
		return
	var probe_sum := 0.0
	for py in [_grid_h / 3, _grid_h / 2]:
		for px in range(0, _grid_w, 20):
			probe_sum += src_img.get_pixel(px, py).r
	if probe_sum < 1.0:
		_mask_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		return

	_mask_pending = false
	_mask_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_bake_relief_texture(src_img)
	_mask_vp.queue_free()
	_mask_vp = null
	_mask_canvas = null


func _bake_relief_texture(src_img: Image) -> void:
	var n := _grid_w * _grid_h
	var land := PackedFloat32Array()
	var buf_a := PackedFloat32Array()
	var buf_b := PackedFloat32Array()
	land.resize(n)
	buf_a.resize(n)
	buf_b.resize(n)

	for y in range(_grid_h):
		var row := y * _grid_w
		for x in range(_grid_w):
			var v := 1.0 if src_img.get_pixel(x, y).r > 0.5 else 0.0
			land[row + x] = v
			buf_a[row + x] = v
			_land_grid[row + x] = 1 if v > 0.5 else 0

	# 5-pass separable blur producing wide smooth coastal bathymetry & inland ramp
	for _p in range(5):
		for y in range(_grid_h):
			var row := y * _grid_w
			for x in range(_grid_w):
				var acc := 0.0
				for dx in range(-2, 3):
					var wx := (x + dx + _grid_w) % _grid_w
					acc += buf_a[row + wx]
				buf_b[row + x] = acc * 0.2
		for y in range(_grid_h):
			var row := y * _grid_w
			for x in range(_grid_w):
				var acc := 0.0
				for dy in range(-2, 3):
					var wy := clampi(y + dy, 0, _grid_h - 1)
					acc += buf_b[wy * _grid_w + x]
				buf_a[row + x] = acc * 0.2

	var out_img := Image.create(_grid_w, _grid_h, false, Image.FORMAT_RGBAH)
	for y in range(_grid_h):
		var v_norm := (float(y) + 0.5) / float(_grid_h)
		var lat := 79.453125 * (1.0 - 2.0 * v_norm)
		var row := y * _grid_w
		for x in range(_grid_w):
			var idx := row + x
			var lv := land[idx]
			var sh := buf_a[idx]
			var lon := -180.0 + 360.0 * ((float(x) + 0.5) / float(_grid_w))
			var inland_ramp := clampf((sh - 0.44) / 0.42, 0.0, 1.0)
			var elev := 0.0
			if lv > 0.5:
				elev = clampf(_eval_continent_elev(lon, lat) * inland_ramp, 0.0, 1.0)
			_elev_grid[idx] = _shape_relief_h(elev) * clampf((lv - 0.28) / 0.44, 0.0, 1.0)
			out_img.set_pixel(x, y, Color(lv, sh, elev, 1.0))

	_relief_tex = ImageTexture.create_from_image(out_img)
	for mat: ShaderMaterial in [_terrain_inner_mat, _terrain_core_mat, _terrain_skirt_mat]:
		if mat != null:
			mat.set_shader_parameter("relief_tex", _relief_tex)
	_relief_ready = true
	_props_sig = ""
	_pol_sig = ""
	_border_own_sig = ""
	_border_hl_sig = ""
	_did_3d_prewarm = false
	_last_prewarm_layer_mode = ""
	_last_live_3d_layer_mode = ""
	_last_warm_pan = Vector2(-99999.0, -99999.0)


# 领土归属发生变化时由 MapPainter 调用，强制所有依赖 owner 的缓存立即失效。
func invalidate_territory() -> void:
	_pol_sig = ""
	_border_own_sig = ""
	_border_hl_sig = ""
	_props_sig = ""
	_did_3d_prewarm = false
	_last_prewarm_layer_mode = ""
	_last_live_3d_layer_mode = ""
	_last_warm_pan = Vector2(-99999.0, -99999.0)


static func _smooth_abs(x: float) -> float:
	return sqrt(x * x + 0.032)


static func _eval_continent_elev(lon: float, lat: float) -> float:
	var p := Vector2(lon * 0.095, lat * 0.145)
	var ridge1 := 1.0 - _smooth_abs(sin(p.x * 1.7 + cos(p.y * 2.1)))
	var ridge2 := 1.0 - _smooth_abs(cos(p.x * 3.2 - sin(p.y * 2.7)))
	var ridge3 := 1.0 - _smooth_abs(sin(p.x * 6.6 - cos(p.y * 5.9)))
	var rolling := sin(lon * 0.19 + cos(lat * 0.24)) * 0.5 + 0.5
	var fbm := 0.075 * ridge1 + 0.055 * ridge2 + 0.035 * ridge3 + 0.035 * rolling

	# Global ranges anchored to empirical world map coordinates (lat = real_lat - 10)
	var belt := 0.0
	# Eurasia: Himalayas, Tibet, Kunlun, Tienshan, Altai, Hengduan/China, Korea/Japan/Sakhalin
	belt = maxf(belt, 0.96 * exp(-pow((lon - 88.0) / 16.0, 2.0) - pow((lat - 18.5) / 5.5, 2.0)))
	belt = maxf(belt, 0.86 * exp(-pow((lon - 75.0) / 11.0, 2.0) - pow((lat - 27.5) / 4.5, 2.0)))
	belt = maxf(belt, 0.76 * exp(-pow((lon - 82.0) / 13.0, 2.0) - pow((lat - 34.5) / 3.2, 2.0)))
	belt = maxf(belt, 0.64 * exp(-pow((lon - 90.0) / 11.0, 2.0) - pow((lat - 42.5) / 3.5, 2.0)))
	belt = maxf(belt, 0.74 * exp(-pow((lon - 100.5) / 6.2, 2.0) - pow((lat - 16.5) / 6.0, 2.0)))
	belt = maxf(belt, 0.42 * exp(-pow((lon - 111.0) / 6.5, 2.0) - pow((lat - 26.5) / 4.2, 2.0)))
	belt = maxf(belt, 0.32 * exp(-pow((lon - 116.5) / 5.5, 2.0) - pow((lat - 16.5) / 3.5, 2.0)))
	belt = maxf(belt, 0.42 * exp(-pow((lon - 128.5) / 4.5, 2.0) - pow((lat - 33.5) / 4.0, 2.0)))
	belt = maxf(belt, 0.38 * exp(-pow((lon - 128.2) / 2.0, 2.0) - pow((lat - 28.5) / 3.6, 2.0)))
	belt = maxf(belt, 0.56 * exp(-pow((lon - 138.0) / 2.2, 2.0) - pow((lat - 25.5) / 3.8, 2.0)))
	belt = maxf(belt, 0.44 * exp(-pow((lon - 141.5) / 2.2, 2.0) - pow((lat - 31.5) / 5.0, 2.0)))
	belt = maxf(belt, 0.34 * exp(-pow((lon - 142.8) / 1.1, 2.0) - pow((lat - 39.5) / 3.5, 2.0)))
	# Europe: Alps, Pyrenees, Massif Central, Apennines, Carpathians, Balkans, Iberia, Britain, Scand, Urals
	belt = maxf(belt, 0.84 * exp(-pow((lon - 9.2) / 5.2, 2.0) - pow((lat - 37.2) / 2.1, 2.0)))
	belt = maxf(belt, 0.62 * exp(-pow((lon + 0.2) / 3.2, 2.0) - pow((lat - 33.2) / 1.2, 2.0)))
	belt = maxf(belt, 0.36 * exp(-pow((lon - 2.8) / 2.5, 2.0) - pow((lat - 36.0) / 1.8, 2.0)))
	belt = maxf(belt, 0.48 * exp(-pow((lon - 13.2) / 2.2, 2.0) - pow((lat - 32.5) / 4.0, 2.0)))
	belt = maxf(belt, 0.56 * exp(-pow((lon - 21.5) / 4.8, 2.0) - pow((lat - 38.8) / 2.6, 2.0)))
	belt = maxf(belt, 0.52 * exp(-pow((lon - 20.8) / 4.0, 2.0) - pow((lat - 32.2) / 3.2, 2.0)))
	belt = maxf(belt, 0.46 * exp(-pow((lon - 21.8) / 2.2, 2.0) - pow((lat - 28.2) / 2.6, 2.0)))
	belt = maxf(belt, 0.38 * exp(-pow((lon + 4.5) / 4.0, 2.0) - pow((lat - 29.2) / 2.5, 2.0)))
	belt = maxf(belt, 0.32 * exp(-pow((lon + 4.5) / 2.5, 2.0) - pow((lat - 52.0) / 3.0, 2.0)))
	belt = maxf(belt, 0.18 * exp(-pow((lon + 3.0) / 1.8, 2.0) - pow((lat - 44.5) / 2.8, 2.0)))
	belt = maxf(belt, 0.54 * exp(-pow((lon - 14.5) / 4.8, 2.0) - pow((lat - 58.0) / 8.2, 2.0)))
	belt = maxf(belt, 0.38 * exp(-pow((lon - 59.5) / 2.6, 2.0) - pow((lat - 49.0) / 9.5, 2.0)))
	# Near East & Africa: Caucasus, Anatolia, Zagros/Iran, Atlas, Ethiopia, East African Highlands, Drakensberg
	belt = maxf(belt, 0.78 * exp(-pow((lon - 44.0) / 4.5, 2.0) - pow((lat - 30.8) / 2.2, 2.0)))
	belt = maxf(belt, 0.52 * exp(-pow((lon - 34.5) / 6.8, 2.0) - pow((lat - 29.0) / 2.4, 2.0)))
	belt = maxf(belt, 0.62 * exp(-pow((lon - 51.5) / 6.5, 2.0) - pow((lat - 20.5) / 4.5, 2.0)))
	belt = maxf(belt, 0.56 * exp(-pow((lon + 4.0) / 6.2, 2.0) - pow((lat - 22.8) / 2.0, 2.0)))
	belt = maxf(belt, 0.66 * exp(-pow((lon - 38.5) / 4.8, 2.0) - pow((lat + 1.5) / 4.5, 2.0)))
	belt = maxf(belt, 0.48 * exp(-pow((lon - 35.5) / 3.8, 2.0) - pow((lat + 13.0) / 6.0, 2.0)))
	belt = maxf(belt, 0.52 * exp(-pow((lon - 28.5) / 4.2, 2.0) - pow((lat + 39.5) / 3.5, 2.0)))
	# Americas & Oceania: Rockies, Coast Range, Sierra Madre, Appalachians, Andes, Brazilian Highlands, NZ Alps
	belt = maxf(belt, 0.82 * exp(-pow((lon + 112.0) / 7.5, 2.0) - pow((lat - 32.5) / 14.5, 2.0)))
	belt = maxf(belt, 0.72 * exp(-pow((lon + 134.0) / 9.0, 2.0) - pow((lat - 47.0) / 6.0, 2.0)))
	belt = maxf(belt, 0.62 * exp(-pow((lon + 103.0) / 4.2, 2.0) - pow((lat - 12.5) / 7.0, 2.0)))
	belt = maxf(belt, 0.38 * exp(-pow((lon + 79.5) / 4.2, 2.0) - pow((lat - 26.5) / 7.5, 2.0)))
	belt = maxf(belt, 0.88 * exp(-pow((lon + 75.0) / 3.0, 2.0) - pow((lat + 9.5) / 8.0, 2.0)))
	belt = maxf(belt, 0.92 * exp(-pow((lon + 68.5) / 2.8, 2.0) - pow((lat + 31.0) / 17.0, 2.0)))
	belt = maxf(belt, 0.40 * exp(-pow((lon + 44.0) / 6.5, 2.0) - pow((lat + 29.0) / 5.5, 2.0)))
	belt = maxf(belt, 0.64 * exp(-pow((lon - 170.0) / 2.2, 2.0) - pow((lat + 56.5) / 3.2, 2.0)))

	var crag_blend := ridge1 * 0.52 + ridge2 * 0.31 + ridge3 * 0.17
	return clampf(0.032 + fbm * 0.52 + belt * (0.58 + 0.42 * crag_blend), 0.0, 1.0)


func _ground_y(bx: float, by: float) -> float:
	if _elev_grid.is_empty():
		return 0.12
	var u: float = fposmod(bx / MapCamera.BASE_W, 1.0) * float(_grid_w) - 0.5
	var v: float = clampf((by - MapCamera.BASE_Y) / MapCamera.BASE_H, 0.0, 0.999) * float(_grid_h) - 0.5
	var x0 := posmod(int(floorf(u)), _grid_w)
	var y0 := clampi(int(floorf(v)), 0, _grid_h - 1)
	var x1 := (x0 + 1) % _grid_w
	var y1 := mini(y0 + 1, _grid_h - 1)
	var fx := u - floorf(u)
	var fy := v - floorf(v)
	var h00: float = _elev_grid[y0 * _grid_w + x0]
	var h10: float = _elev_grid[y0 * _grid_w + x1]
	var h01: float = _elev_grid[y1 * _grid_w + x0]
	var h11: float = _elev_grid[y1 * _grid_w + x1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fy)


func _terrain_slope(bx: float, bz: float) -> float:
	var e := 0.55
	var gx := (_ground_y(bx + e, bz) - _ground_y(bx - e, bz)) / (2.0 * e)
	var gz := (_ground_y(bx, bz + e) - _ground_y(bx, bz - e)) / (2.0 * e)
	return sqrt(gx * gx + gz * gz)


func _is_dry_buildable(bx: float, bz: float, margin: float = 0.28) -> bool:
	if bz < MapCamera.BASE_Y + 0.5 or bz > MapCamera.BASE_Y + MapCamera.BASE_H - 0.5:
		return false
	if not _is_land(bx, bz):
		return false
	if _water_img != null:
		var wc := _sample_img_px(_water_img, bx, bz)
		if wc.g > 0.08 or wc.r > 0.16:
			return false
		if margin > 0.01:
			const DIRS_8 := [
				Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0),
				Vector2(0.707, 0.707), Vector2(-0.707, 0.707), Vector2(0.707, -0.707), Vector2(-0.707, -0.707)
			]
			for d in DIRS_8:
				var px: float = bx + d.x * margin
				var pz: float = bz + d.y * margin
				if not _is_land(px, pz):
					return false
				var wd := _sample_img_px(_water_img, px, pz)
				if wd.g > 0.08 or wd.r > 0.16:
					return false
	elif _is_lake(bx, bz):
		return false
	return true


func _snap_dry_inland(pt: Vector2, margin: float = 0.26) -> Vector2:
	if _is_dry_buildable(pt.x, pt.y, margin):
		return pt
	for rad in [0.24, 0.48, 0.80, 1.20]:
		for k in range(12):
			var a := float(k) * (TAU / 12.0)
			var cand := Vector2(pt.x + cos(a) * rad, pt.y + sin(a) * rad)
			if _is_dry_buildable(cand.x, cand.y, margin):
				return cand
	return pt


func _find_gentle_spot(cx: float, cz: float, base_ang: float, rad: float, seed_v: float, salt: int, margin: float = 0.26) -> Vector2:
	# Try primary position and 4 nearby angular offsets strictly on dry land (NEVER returns an ocean/lake spot!)
	var best_p := Vector2(-9999.0, -9999.0)
	var best_score := 999.0
	const OFFSETS := [0.0, 0.38, -0.38, 0.85, -0.85]
	for k in range(OFFSETS.size()):
		var a := base_ang + float(OFFSETS[k])
		var r_try := rad * (1.0 if k == 0 else (0.78 + 0.24 * _hash_r(seed_v, salt + k)))
		var px := cx + cos(a) * r_try
		var pz := cz + sin(a) * r_try * 0.84
		if not _is_dry_buildable(px, pz, margin):
			continue
		var sl := _terrain_slope(px, pz)
		var sc := sl + (0.04 * float(k))
		if sc < best_score:
			best_score = sc
			best_p = Vector2(px, pz)
	return best_p


func _macro_ground_y(bx: float, by: float, radius: float = 28.0) -> float:
	if _elev_grid.is_empty():
		return 0.12
	var acc: float = _ground_y(bx, by) * 2.0
	var wsum: float = 2.0
	for ox in [-radius, 0.0, radius]:
		for oz in [-radius, 0.0, radius]:
			if is_zero_approx(ox) and is_zero_approx(oz):
				continue
			var w: float = 1.0 if (is_zero_approx(ox) or is_zero_approx(oz)) else 0.7
			acc += _ground_y(bx + ox, by + oz) * w
			wsum += w
	return acc / wsum


func _is_land(bx: float, by: float) -> bool:
	if _land_grid.is_empty():
		return true
	if by < MapCamera.BASE_Y or by > MapCamera.BASE_Y + MapCamera.BASE_H:
		return false
	var u: int = posmod(int(floorf(fposmod(bx / MapCamera.BASE_W, 1.0) * float(_grid_w))), _grid_w)
	var v: int = clampi(int(floorf(((by - MapCamera.BASE_Y) / MapCamera.BASE_H) * float(_grid_h))), 0, _grid_h - 1)
	return _land_grid[v * _grid_w + u] == 1


func _sample_img_px(img: Image, bx: float, by: float) -> Color:
	if img == null or by < MapCamera.BASE_Y or by > MapCamera.BASE_Y + MapCamera.BASE_H:
		return Color(0.0, 0.0, 0.0, 0.0)
	var u: int = posmod(int(floorf(fposmod(bx / MapCamera.BASE_W, 1.0) * float(img.get_width()))), img.get_width())
	var v: int = clampi(int(floorf(((by - MapCamera.BASE_Y) / MapCamera.BASE_H) * float(img.get_height()))), 0, img.get_height() - 1)
	return img.get_pixel(u, v)


func _is_lake(bx: float, by: float) -> bool:
	if _water_img == null:
		return false
	if _sample_img_px(_water_img, bx, by).r > 0.16:
		return true
	for off in [Vector2(0.42, 0.0), Vector2(-0.42, 0.0), Vector2(0.0, 0.42), Vector2(0.0, -0.42)]:
		if _sample_img_px(_water_img, bx + off.x, by + off.y).r > 0.22:
			return true
	return false


func _is_arid_or_glacial(bx: float, by: float) -> bool:
	if _biomes_b_img == null:
		return false
	var c := _sample_img_px(_biomes_b_img, bx, by)
	return (c.b > 0.45 or c.g > 0.42 or c.a > 0.55)


func _seaward_azimuth(bx: float, by: float, fallback_ang: float) -> float:
	if _land_grid.is_empty():
		return fallback_ang
	var sx := 0.0
	var sy := 0.0
	var found := false
	for r_step_v in [1.8, 3.6, 5.5]:
		var r_step: float = float(r_step_v)
		for k in range(8):
			var a := float(k) * TAU / 8.0
			var tx: float = bx + cos(a) * r_step
			var ty: float = by + sin(a) * r_step
			if not _is_land(tx, ty):
				sx += cos(a)
				sy += sin(a)
				found = true
		if found:
			break
	if not found:
		return fallback_ang
	return atan2(sx, sy)


func _nearest_shore_pt(bx: float, by: float, fallback_x: float, fallback_y: float) -> Vector3:
	# Find a confirmed dry-land anchor flush against the first land/water transition near (bx, by) for docks
	var sx := bx
	var sy := by
	if not _is_land(sx, sy):
		var rescued := false
		for r_i in range(1, 9):
			var rr := float(r_i) * 0.24
			for a_i in range(12):
				var ang := float(a_i) * (TAU / 12.0)
				var cx := bx + cos(ang) * rr
				var cy := by + sin(ang) * rr
				if _is_land(cx, cy):
					sx = cx
					sy = cy
					rescued = true
					break
			if rescued:
				break
		if not rescued:
			return Vector3(fallback_x, minf(_ground_y(fallback_x, fallback_y), 0.25), fallback_y)
	var az := _seaward_azimuth(sx, sy, 0.0)
	var dx := sin(az)
	var dz := cos(az)
	for step_i in range(1, 46):
		var d := float(step_i) * 0.18
		var tx := sx + dx * d
		var ty := sy + dz * d
		if not _is_land(tx, ty):
			# Back up gently onto confirmed dry shore so port foundation rests on land while piers extend into water
			var back_d := maxf(0.0, d - 0.28)
			var dock_x := sx + dx * back_d
			var dock_y := sy + dz * back_d
			while back_d > 0.0 and not _is_land(dock_x, dock_y):
				back_d = maxf(0.0, back_d - 0.14)
				dock_x = sx + dx * back_d
				dock_y = sy + dz * back_d
			return Vector3(dock_x, minf(_ground_y(dock_x, dock_y), 0.22), dock_y)
	return Vector3(fallback_x, minf(_ground_y(fallback_x, fallback_y), 0.25), fallback_y)


func _has_adjacent_water(bx: float, by: float, az: float) -> bool:
	if not _is_land(bx, by):
		return false
	var dx := sin(az)
	var dz := cos(az)
	for d in [0.32, 0.58, 0.85]:
		if not _is_land(bx + dx * d, by + dz * d):
			return true
	return false


func _hit_land_poly(layers, bx: float, by: float) -> String:
	if layers == null:
		return ""
	if by < MapCamera.BASE_Y or by > MapCamera.BASE_Y + MapCamera.BASE_H:
		return ""
	var gpt: Vector2 = layers._base_to_geo(Vector2(bx, by))
	var gx := clampi(int(floor((gpt.x + 180.0) / 10.0)), 0, 35)
	var gy := clampi(int(floor((gpt.y + 80.0) / 10.0)), 0, 15)
	var rids: Array = layers.spatial_grid.get(gx + gy * 36, [])
	for rid_v in rids:
		var crid: String = str(rid_v)
		var gb: Rect2 = layers.region_geo_bbox.get(crid, Rect2())
		if not gb.has_point(gpt):
			continue
		var rpolys: Array = layers.region_geo_poly.get(crid, [])
		var rholes: Dictionary = layers.region_geo_holes.get(crid, {})
		for pi in range(rpolys.size()):
			if Geometry2D.is_point_in_polygon(gpt, rpolys[pi]):
				var in_hole := false
				for hp: PackedVector2Array in rholes.get(pi, []):
					if Geometry2D.is_point_in_polygon(gpt, hp):
						in_hole = true
						break
				if not in_hole:
					return crid
	return ""


func _find_polygon_coast_anchor(layers, rid: String, target_pt: Vector2, used_ports: Array[Vector2], max_dist: float = 999.0) -> Dictionary:
	if layers == null:
		return {"ok": false}
	if int(layers.geometry_revision) != _port_cache_geo_rev:
		_port_cache_geo_rev = int(layers.geometry_revision)
		_port_anchor_cache.clear()
	var cache_key := "%s|%.2f|%.2f|%.1f|%d" % [rid, target_pt.x, target_pt.y, max_dist, used_ports.size()]
	if _port_anchor_cache.has(cache_key):
		return _port_anchor_cache[cache_key]
	var rings: Array = layers.region_base_poly.get(rid, [])
	if rings.is_empty():
		return {"ok": false}
	var max_d2: float = max_dist * max_dist
	# Pre-collect and distance-sort candidate shoreline segments so nearest coastal edges hit in O(1) polygon checks!
	var cands: Array = []
	for ring_v in rings:
		var ring: PackedVector2Array = ring_v
		var n_pts := ring.size()
		if n_pts < 3:
			continue
		for ei in range(n_pts):
			var p0 := ring[ei]
			var p1 := ring[(ei + 1) % n_pts]
			var seg := p1 - p0
			var elen2 := seg.length_squared()
			if elen2 < 0.0004 or absf(seg.x) > MapCamera.BASE_W * 0.4:
				continue
			var mid := (p0 + p1) * 0.5
			var shift_x := roundf((target_pt.x - mid.x) / MapCamera.BASE_W) * MapCamera.BASE_W
			mid.x += shift_x
			var d2 := mid.distance_squared_to(target_pt)
			if d2 <= max_d2 + 0.5:
				cands.append([d2, mid, seg, sqrt(elen2)])
	if cands.is_empty():
		return {"ok": false}
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for pass_idx in range(2):
		var inset: float = 0.08 if pass_idx == 0 else 0.04
		var land_probe_b: float = 0.18 if pass_idx == 0 else 0.08
		var sea_probe_far: float = 0.90 if pass_idx == 0 else 0.55
		var checked_poly_n := 0
		for item in cands:
			if checked_poly_n >= 48:
				break
			var mid: Vector2 = item[1]
			var seg: Vector2 = item[2]
			var elen: float = float(item[3])
			var n0 := Vector2(-seg.y, seg.x) / elen
			var out_n := Vector2.ZERO
			for cand_n in [n0, -n0]:
				# Ultra-fast O(1) land-grid rejection before running polygon point-in-ring math
				if _is_land(mid.x + cand_n.x * sea_probe_far, mid.y + cand_n.y * sea_probe_far):
					continue
				checked_poly_n += 1
				var l1 := _hit_land_poly(layers, mid.x - cand_n.x * 0.08, mid.y - cand_n.y * 0.08)
				var l2 := _hit_land_poly(layers, mid.x - cand_n.x * land_probe_b, mid.y - cand_n.y * land_probe_b)
				if l1 != rid or (pass_idx == 0 and l2 != rid):
					continue
				var s1 := _hit_land_poly(layers, mid.x + cand_n.x * 0.24, mid.y + cand_n.y * 0.24)
				var s2 := _hit_land_poly(layers, mid.x + cand_n.x * 0.55, mid.y + cand_n.y * 0.55)
				var s3 := _hit_land_poly(layers, mid.x + cand_n.x * sea_probe_far, mid.y + cand_n.y * sea_probe_far)
				if s1 == "" and s2 == "" and s3 == "" and not _is_lake(mid.x + cand_n.x * 0.35, mid.y + cand_n.y * 0.35):
					out_n = cand_n
					break
			if out_n == Vector2.ZERO:
				continue
			var anchor_2d := mid - out_n * inset
			if anchor_2d.distance_squared_to(target_pt) > max_d2:
				continue
			var canon_2d := Vector2(fposmod(anchor_2d.x, MapCamera.BASE_W), anchor_2d.y)
			var clash := false
			for up: Vector2 in used_ports:
				if canon_2d.distance_squared_to(up) < 0.42 * 0.42:
					clash = true
					break
			if clash:
				continue
			var y_p := clampf(_ground_y(canon_2d.x, canon_2d.y), 0.01, 0.22)
			var res_ok := {"ok": true, "pos": Vector3(canon_2d.x, y_p, canon_2d.y), "az": atan2(out_n.x, out_n.y), "rid": rid}
			_port_anchor_cache[cache_key] = res_ok
			return res_ok
	var res_fail := {"ok": false}
	_port_anchor_cache[cache_key] = res_fail
	return res_fail


func _build_mesh_library() -> void:
	_meshes = DioramaMeshLibrary.build_procedural_meshes()
	_load_military_unit_glbs()


const UNIT_GLB_PATHS := {
	"unit_infantry_line": "res://assets/models/units/infantry_line.glb",
	"unit_infantry_trench": "res://assets/models/units/infantry_trench.glb",
	"unit_cavalry": "res://assets/models/units/cavalry_hussar.glb",
	"unit_artillery": "res://assets/models/units/artillery_battery.glb",
	"unit_warship_frigate": "res://assets/models/units/warship_frigate.glb",
	"unit_warship_ironclad": "res://assets/models/units/warship_ironclad.glb",
	"unit_warship_dreadnought": "res://assets/models/units/warship_dreadnought.glb",
	"unit_ship_transport": "res://assets/models/units/ship_transport.glb",
}

const TRADE_SHIP_GLB_PATHS := {
	"fx_ship": "res://assets/models/units/ship_clipper.glb",
	"fx_ship_steamer": "res://assets/models/units/ship_steamer.glb",
}

const UNIT_MESH_KEYS := [
	"unit_infantry_line",
	"unit_infantry_trench",
	"unit_cavalry",
	"unit_artillery",
	"unit_warship_frigate",
	"unit_warship_ironclad",
	"unit_warship_dreadnought",
	"unit_ship_transport",
]

const TRADE_SHIP_COLORS := [
	Color("b83228"), Color("2a569e"), Color("2f6a46"), Color("c8962e"),
	Color("7a2e4a"), Color("2c6e78"), Color("b86228"), Color("3c4868"),
]

const UNIT_UNIFORM_COLORS := {
	"GBR": Color("c82c26"), "ONT": Color("c82c26"), "QUE": Color("c82c26"),
	"NSW": Color("c82c26"), "SAF": Color("c82c26"), "BIC": Color("b83a2c"),
	"FRA": Color("2a569e"), "PRU": Color("203862"), "AUS": Color("eae4d2"),
	"RUS": Color("28603a"), "USA": Color("2c5492"), "TUR": Color("a8282b"),
	"SPA": Color("c9922c"), "POR": Color("2e6c88"), "CHI": Color("deb02c"),
	"JAP": Color("323d68"), "SAR": Color("3d80b8"), "SIC": Color("3a6e98"),
	"PAP": Color("d8c46a"), "MEX": Color("2a7648"), "BRZ": Color("2d8242"),
	"NET": Color("cf6c22"), "DEI": Color("cf6c22"), "SWE": Color("2f68a6"),
	"DEN": Color("b83434"), "BEL": Color("3c485e"), "EGY": Color("b85a2c"),
	"PER": Color("548652"), "GRE": Color("3b82c4"), "ARG": Color("5da4d8"),
	"CHL": Color("b83636"), "BOL": Color("8c6a32"), "CLM": Color("c6a22e"),
}


func _load_glb_mesh(res_path: String) -> Mesh:
	return DioramaMeshLibrary.load_glb_mesh(res_path)


func _load_military_unit_glbs() -> void:
	_unit_glb_loaded.clear()
	for k in UNIT_MESH_KEYS:
		var path: String = str(UNIT_GLB_PATHS[k])
		var m: Mesh = _load_glb_mesh(path)
		if m != null:
			_meshes[k] = m
			_unit_glb_loaded[k] = true
		else:
			var fb := BoxMesh.new()
			fb.size = Vector3(0.45, 0.55, 0.45)
			_meshes[k] = fb
			_unit_glb_loaded[k] = false
	for sk in TRADE_SHIP_GLB_PATHS.keys():
		var spath: String = str(TRADE_SHIP_GLB_PATHS[sk])
		var sm: Mesh = _load_glb_mesh(spath)
		if sm != null:
			_meshes[sk] = sm
			_unit_glb_loaded[sk] = true
		else:
			if not _meshes.has(sk):
				_meshes[sk] = _meshes.get("fx_ship")
			_unit_glb_loaded[sk] = false


func loaded_unit_model_keys() -> Array:
	var out: Array = []
	for k in UNIT_MESH_KEYS:
		if bool(_unit_glb_loaded.get(k, false)):
			out.append(k)
	return out


func loaded_trade_ship_model_keys() -> Array:
	var out: Array = []
	for sk in TRADE_SHIP_GLB_PATHS.keys():
		if bool(_unit_glb_loaded.get(sk, false)):
			out.append(sk)
	return out


func unit_instance_counts() -> Dictionary:
	var out: Dictionary = {}
	for k in UNIT_MESH_KEYS:
		var mmi: MultiMeshInstance3D = _mm_nodes.get(k)
		if mmi != null and mmi.multimesh != null:
			out[k] = mmi.multimesh.visible_instance_count
		else:
			out[k] = 0
	return out


func _init_multimesh_nodes() -> void:
	var keys := [
		"city_west", "city_asian", "city_mena", "city_frontier",
		"city_block_west", "city_block_west_terraced", "city_civic_west", "city_estate_west",
		"city_block_asian", "city_block_asian_market", "city_civic_asian", "city_estate_asian",
		"city_block_mena", "city_block_mena_bazaar", "city_civic_mena", "city_estate_mena",
		"city_warehouse", "prop_plaza", "prop_city_wall",
		"bldg_factory", "bldg_steel", "bldg_mine", "bldg_oil", "bldg_sawmill", "bldg_farm", "prop_field",
		"bldg_port", "bldg_fort", "bldg_university", "bldg_skyscraper",
		"landmark_big_ben", "landmark_eiffel", "landmark_forbidden_city", "landmark_statue_liberty", "landmark_kremlin",
		"landmark_pyramids", "landmark_great_wall", "landmark_colosseum", "landmark_parthenon",
		"prop_pine", "prop_broadleaf", "prop_palm", "prop_pine_lod1", "prop_broadleaf_lod1", "prop_palm_lod1", "prop_alpine_crag", "prop_cliff_slab", "prop_hill_boulder", "prop_coastal_rock", "prop_lighthouse", "prop_coastal_tower", "prop_war_camp", "infra_rail", "infra_road", "infra_road_node", "infra_road_bridge", "infra_bridge", "fx_river_foam",
		"fx_windmill_sail", "fx_train", "fx_train_car", "fx_ship", "fx_ship_steamer", "fx_smoke", "fx_cloud",
		"fx_surf_wave", "fx_sea_spray", "fx_water_sparkle", "fx_ship_wake", "fx_seagull",
		"unit_infantry_line", "unit_infantry_trench", "unit_cavalry", "unit_artillery",
		"unit_warship_frigate", "unit_warship_ironclad", "unit_warship_dreadnought", "unit_ship_transport",
	]
	var dyn_fx_keys := [
		"fx_windmill_sail", "fx_train", "fx_train_car", "fx_ship", "fx_ship_steamer", "fx_smoke", "fx_cloud",
		"fx_surf_wave", "fx_sea_spray", "fx_water_sparkle", "fx_ship_wake", "fx_seagull",
		"unit_infantry_line", "unit_infantry_trench", "unit_cavalry", "unit_artillery",
		"unit_warship_frigate", "unit_warship_ironclad", "unit_warship_dreadnought", "unit_ship_transport",
	]
	for k: String in keys:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_" + k
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var is_glb_ship: bool = (k == "fx_ship" or k == "fx_ship_steamer")
		if k in UNIT_MESH_KEYS or is_glb_ship or k in ["fx_smoke", "fx_surf_wave", "fx_sea_spray", "fx_water_sparkle", "fx_ship_wake"]:
			mm.use_custom_data = true
		mm.mesh = _meshes[k]
		mm.instance_count = 0
		mmi.multimesh = mm
		if k in dyn_fx_keys:
			mmi.custom_aabb = AABB(Vector3(-1600.0, -20.0, -800.0), Vector3(4800.0, 120.0, 2400.0))
		if k in UNIT_MESH_KEYS or is_glb_ship:
			mmi.material_override = _mat_unit
		elif k == "fx_smoke":
			mmi.material_override = _mat_smoke
		elif k == "fx_cloud":
			mmi.material_override = _mat_cloud
		elif k in ["fx_surf_wave", "fx_sea_spray", "fx_water_sparkle", "fx_ship_wake"]:
			mmi.material_override = _mat_coastal_fx
		elif k in ["prop_pine", "prop_broadleaf", "prop_palm"] and _mat_foliage != null:
			mmi.material_override = _mat_foliage
		elif k in ["prop_pine_lod1", "prop_broadleaf_lod1", "prop_palm_lod1"] and _mat_foliage_lod1 != null:
			mmi.material_override = _mat_foliage_lod1
		elif k in ["prop_alpine_crag", "prop_cliff_slab", "prop_hill_boulder", "prop_coastal_rock"] and _mat_rock != null:
			mmi.material_override = _mat_rock
		elif k == "infra_road" and _mat_road != null:
			mmi.material_override = _mat_road
		elif k == "infra_road_node" and _mat_road_node != null:
			mmi.material_override = _mat_road_node
		elif k == "fx_river_foam" and _mat_river_foam != null:
			mmi.material_override = _mat_river_foam
		else:
			mmi.material_override = _mat_prop
		# Real CSM shadow casting enabled on close-up forests, emergent coastal rocks & 3D rock outcrops (LOD1 mid-ground groves stay shadowless for <0.4ms mid-zoom!)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if (k in ["prop_pine_lod1", "prop_broadleaf_lod1", "prop_palm_lod1", "fx_smoke", "fx_cloud", "infra_rail", "infra_road", "infra_road_node", "fx_river_foam", "prop_plaza", "prop_field", "fx_surf_wave", "fx_sea_spray", "fx_water_sparkle", "fx_ship_wake", "fx_seagull"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if k == "prop_coastal_rock":
			mmi.visibility_range_end = 78.0
			mmi.visibility_range_end_margin = 8.0
		elif k == "infra_road" or k == "infra_road_node":
			mmi.visibility_range_end = 96.0
			mmi.visibility_range_end_margin = 12.0
		elif k == "infra_road_bridge":
			mmi.visibility_range_end = 76.0
			mmi.visibility_range_end_margin = 12.0
		elif k == "fx_river_foam":
			mmi.visibility_range_end = 94.0
			mmi.visibility_range_end_margin = 10.0
			mmi.visible = false
		elif k in [
			"prop_field", "prop_plaza",
			"city_block_west", "city_block_west_terraced", "city_estate_west",
			"city_block_asian", "city_block_asian_market", "city_estate_asian",
			"city_block_mena", "city_block_mena_bazaar", "city_estate_mena",
			"city_warehouse", "bldg_farm", "bldg_sawmill", "bldg_mine", "bldg_oil", "infra_rail"
		]:
			mmi.visibility_range_end = 96.0 if (k.begins_with("city_block_") or k.begins_with("city_estate_") or k == "city_warehouse") else 134.0
			mmi.visibility_range_end_margin = 10.0
		elif k in ["city_civic_west", "city_civic_asian", "city_civic_mena", "prop_city_wall"]:
			mmi.visibility_range_end = 152.0
			mmi.visibility_range_end_margin = 14.0
		elif k in ["city_west", "city_asian", "city_mena", "city_frontier", "bldg_factory", "bldg_steel", "bldg_port", "bldg_fort", "bldg_university", "bldg_skyscraper", "prop_lighthouse", "prop_coastal_tower", "infra_bridge"]:
			mmi.visibility_range_end = 256.0
			mmi.visibility_range_end_margin = 16.0
		_vp.add_child(mmi)
		_mm_nodes[k] = mmi


func _init_clouds() -> void:
	_clouds.clear()
	for i in range(42):
		var bx: float = fmod(float(i) * 197.3 + 42.0, MapCamera.BASE_W)
		var bz: float = MapCamera.BASE_Y + 35.0 + fmod(float(i) * 149.7, MapCamera.BASE_H - 70.0)
		var sc: float = 0.85 + fmod(float(i) * 0.37, 0.95)
		var spd: float = 1.4 + fmod(float(i) * 0.61, 1.3)
		_clouds.append({"x": bx, "y": 21.0 + float(i % 5) * 1.4, "z": bz, "sc": sc, "spd": spd, "rot": float(i) * 0.43})


func _culture_family(reg: Dictionary) -> String:
	var cult_arr: Array = reg.get("cultures", [])
	var primary := ""
	if not cult_arr.is_empty():
		var item = cult_arr[0]
		primary = str(item[0]) if (item is Array and not item.is_empty()) else str(item)
	if primary in ["han", "manchu", "japanese", "korean", "vietnamese", "yue", "min", "hakka", "khmer", "thai", "lao", "burmese", "tibetan", "mongol", "ainu", "yamato", "ryukyuan", "shan", "mon", "karen", "nepali", "buryat", "tuvan", "kalmyk", "tagalog", "visayan", "champa", "lumad", "moro", "yao", "naga", "manipuri", "lushai"]:
		return "asian"
	if primary in ["turkish", "arabic", "egyptian", "misri", "sudanese", "yemenite", "maghrebi", "mashriqi", "bedouin", "persian", "mazanderani", "luri", "hazara", "kurdish", "pashtun", "baluchi", "kashmiri", "tajik", "uzbek", "kazak", "kirgiz", "turkmen", "uighur", "tatar", "crimean_tatar", "caucasian_turk", "azerbaijani", "berber", "tuareg", "bidan", "haratin", "bengali", "marathi", "tamil", "telugu", "telegu", "kannada", "malayalam", "punjabi", "panjabi", "hindustani", "rajput", "gujarati", "bihari", "avadhi", "oriya", "assamese", "sinhala", "sindhi", "sindi", "bundeli", "bageli", "chhattisgarhi", "gondi", "pahari", "javanese", "javan", "sumatran", "balinese", "batak", "malay", "bornean", "dayak", "moluccan", "amhara", "tigray", "oromo", "afar", "sidama", "somali", "swahili", "hausa", "fulbe", "kanuri", "songhai", "mande", "bambara", "wolof", "mossi", "yoruba", "ibo", "akan", "ewe", "fon", "edo", "malagasy"]:
		return "mena"
	var pop := float(reg.get("population", 0.0))
	if pop < 0.08 or primary in ["dakota", "apache", "algonquian", "athabaskan", "sioux", "siouan", "navajo", "iroquois", "aborigine", "amazonian", "amazonic", "caddoan", "cherokee", "comanche", "cree", "hokan", "inuit", "muskogean", "nez_perce", "oodham", "paiute", "salish", "chukchi", "evenki", "yakut", "patagonian", "khoisan", "maori", "polynesian", "hawaiian", "melanesian", "micronesian"]:
		return "frontier"
	return "west"


func _push_wrapped_xform(list: Array[Transform3D], bx: float, y: float, bz: float, rot_y: float, sc: Vector3) -> void:
	var b := Basis(Vector3.UP, rot_y).scaled_local(sc)
	list.append(Transform3D(b, Vector3(bx, y, bz)))
	if bx < WRAP_EDGE_LO:
		list.append(Transform3D(b, Vector3(bx + MapCamera.BASE_W, y, bz)))
	if bx > WRAP_EDGE_HI:
		list.append(Transform3D(b, Vector3(bx - MapCamera.BASE_W, y, bz)))


func _reg_seed(rid: String) -> float:
	return float(absi(rid.hash()) % 10000) / 10000.0


func _hash_r(s: float, idx: int) -> float:
	return fposmod(sin((s * 91.7 + float(idx) * 37.3)) * 43758.5453, 1.0)


func _try_push_tree(
	buckets: Dictionary,
	tx: float,
	tz: float,
	real_lat: float,
	tropical: bool,
	yaw: float,
	scale_rand: float,
	require_forest_biome: bool,
	allow_plains: bool = false,
) -> void:
	if not _is_land(tx, tz) or _is_lake(tx, tz):
		return
	var t_elev := _ground_y(tx, tz)
	if t_elev < 0.004 or t_elev > 2.65:
		return
	var t_ba := _sample_img_px(_biomes_a_img, tx, tz)
	var t_bb := _sample_img_px(_biomes_b_img, tx, tz)
	var t_wd := _sample_img_px(_water_img, tx, tz)
	var has_forest_cover := (t_ba.g + t_ba.b) > 0.32 or t_wd.b > 0.24
	if t_bb.r > 0.52 and not has_forest_cover:
		return
	var desert_oasis := t_bb.b > 0.42 and t_wd.a > 0.24
	var fertile_plains := allow_plains and t_ba.r > 0.30 and t_elev < 1.15 and t_bb.b < 0.30 and t_bb.g < 0.32 and t_bb.a < 0.45
	if require_forest_biome and not has_forest_cover and not desert_oasis and not fertile_plains:
		return
	if not desert_oasis and not fertile_plains and (t_bb.b > 0.48 or t_bb.g > 0.44 or (t_bb.a > 0.54 and not has_forest_cover)):
		return
	var tk := "prop_palm" if (desert_oasis or ((tropical or t_ba.b > 0.38) and t_elev < 1.35)) else ("prop_pine" if (absf(real_lat) > 45.0 or t_elev > 0.72) else "prop_broadleaf")
	# Proportional Victoria 3 miniature trees (~1/3 previous giant cone size — carpets hillsides realistically!)
	var base_s := 0.28 if fertile_plains and not has_forest_cover else (0.44 if (t_ba.g > 0.44 or t_ba.b > 0.38) else 0.36)
	var ts := base_s + (0.14 if fertile_plains and not has_forest_cover else 0.22) * scale_rand
	_push_wrapped_xform(buckets[tk], tx, t_elev, tz, yaw, Vector3(ts, ts * (0.90 + 0.24 * scale_rand), ts))


static func _building_visual_count(lv: int, _max_n: int = 0) -> int:
	# Strictly 1:1 with the state's actual building level count (no arbitrary compression or cap!)
	return maxi(0, lv)


func state_3d_building_count(rid: String) -> int:
	return int(_state_3d_buildings.get(rid, 0))


func state_3d_total_building_count(rid: String) -> int:
	return int(_state_3d_total_meshes.get(rid, 0))


func _region_effective_buildings(sim, rid: String, meta: Dictionary) -> Dictionary:
	# Player-managed (or explicitly populated) states use live sim.buildings[rid] authoritatively;
	# foreign states read their seeded starting_buildings plus any player foreign_investments.
	if sim.buildings.has(rid):
		return sim.buildings[rid]
	var out: Dictionary = {}
	var sb = meta.get("starting_buildings", {})
	if sb is Dictionary:
		for bk in sb:
			var lv := int(sb[bk])
			if lv > 0:
				out[str(bk)] = lv
	var fdi = sim.foreign_investments.get(rid, {})
	if fdi is Dictionary:
		for fk in fdi:
			var flv := int(fdi[fk])
			if flv > 0:
				out[str(fk)] = int(out.get(str(fk), 0)) + flv
	return out


func _place_region_building_spot(
	layers,
	rid: String,
	anchor: Vector2,
	dry_center: Vector2,
	base_ang: float,
	pref_r: float,
	max_r: float,
	seed_v: float,
	salt: int,
	my_rad: float,
	occupied: Array[Vector3],
	max_slope: float = 0.42,
	prefer_inside_poly: bool = true,
) -> Vector2:
	# Guaranteed non-overlapping dry-land placement for strict 1:1 state building counts:
	# Pass 1: preferred ring around anchor, inside state polygon, clear of rivers/lakes/slopes.
	const GOLDEN := 2.39996323
	var best_p := Vector2(-9999.0, -9999.0)
	var best_sc := 9999.0
	var r0 := maxf(pref_r, 0.14)
	for k in range(18):
		var ang := base_ang + float(k) * GOLDEN
		var rk := r0 * (1.0 if k == 0 else (0.76 + 0.52 * _hash_r(seed_v, salt + k * 7)))
		var px := anchor.x + cos(ang) * rk
		var pz := anchor.y + sin(ang) * rk * 0.86
		if not _is_dry_buildable(px, pz, 0.12):
			continue
		if _sample_img_px(_water_img, px, pz).a > 0.42 or _is_in_river_trough(px, pz, 0.08):
			continue
		var sl := _terrain_slope(px, pz)
		if sl > max_slope:
			continue
		if prefer_inside_poly and layers != null and _hit_land_poly(layers, px, pz) != rid:
			continue
		var cand := Vector2(px, pz)
		var blocked := false
		for oc: Vector3 in occupied:
			var dm := my_rad + oc.z
			if cand.distance_squared_to(Vector2(oc.x, oc.y)) < dm * dm:
				blocked = true
				break
		if blocked:
			continue
		var sc := sl + 0.025 * float(k)
		if sc < best_sc:
			best_sc = sc
			best_p = cand
			if sl < 0.20 and k < 4:
				break
	if best_p.x > -5000.0:
		occupied.append(Vector3(best_p.x, best_p.y, my_rad))
		return best_p

	# Pass 2: expanded golden spiral around anchor then dry_center (relaxed slope, keeps inside state first)
	var r_hi := maxf(max_r, r0 * 1.65)
	for pass_idx in range(2):
		var origin := anchor if pass_idx == 0 else dry_center
		var check_poly := prefer_inside_poly and pass_idx == 0 and layers != null
		for k in range(36):
			var frac := float(k + 1) / 36.0
			var ang := base_ang + float(k + 1) * GOLDEN + float(pass_idx) * 1.1
			var rk := lerpf(maxf(0.16, my_rad * 1.6), r_hi, sqrt(frac))
			var px := origin.x + cos(ang) * rk
			var pz := origin.y + sin(ang) * rk * 0.88
			if not _is_dry_buildable(px, pz, 0.07):
				continue
			if _is_in_river_trough(px, pz, 0.06):
				continue
			if _terrain_slope(px, pz) > 0.66:
				continue
			if check_poly and _hit_land_poly(layers, px, pz) != rid:
				continue
			var cand := Vector2(px, pz)
			var blocked := false
			for oc: Vector3 in occupied:
				var dm := (my_rad + oc.z) * (0.95 if pass_idx == 0 else 0.82)
				if cand.distance_squared_to(Vector2(oc.x, oc.y)) < dm * dm:
					blocked = true
					break
			if not blocked:
				occupied.append(Vector3(cand.x, cand.y, my_rad * (0.95 if pass_idx == 0 else 0.82)))
				return cand

	# Pass 3: guaranteed fallback tight spiral near dry_center (tiny islands/enclaves never drop a building!)
	var tight_r := maxf(my_rad * 0.60, 0.07)
	for k in range(48):
		var ang := base_ang + float(k) * GOLDEN
		var rk := tight_r * (0.9 + 0.42 * sqrt(float(k + 1)))
		var px := dry_center.x + cos(ang) * rk
		var pz := dry_center.y + sin(ang) * rk
		if not _is_land(px, pz) or _is_lake(px, pz):
			continue
		var cand := Vector2(px, pz)
		var blocked := false
		for oc: Vector3 in occupied:
			var dm := tight_r + oc.z * 0.55
			if cand.distance_squared_to(Vector2(oc.x, oc.y)) < dm * dm:
				blocked = true
				break
		if not blocked:
			occupied.append(Vector3(cand.x, cand.y, tight_r))
			return cand

	# Final deterministic offset around dry_center so count is strictly preserved even on 1-px islands
	var fall_ang := base_ang + float(occupied.size()) * GOLDEN
	var fall_r := 0.08 + 0.04 * sqrt(float(occupied.size() + 1))
	var fp := dry_center + Vector2(cos(fall_ang) * fall_r, sin(fall_ang) * fall_r)
	if not _is_land(fp.x, fp.y):
		fp = dry_center
	occupied.append(Vector3(fp.x, fp.y, tight_r))
	return fp


func _building_map_hash(rid: String, bmap: Dictionary) -> int:
	var building_hash: int = bmap.size()
	var bids: Array = bmap.keys()
	bids.sort()
	for bid_v in bids:
		var lv := int(bmap[bid_v])
		if lv > 0:
			building_hash = hash("%s|%s|%d|%d" % [rid, str(bid_v), lv, building_hash])
	return building_hash


func _population_visual_hash(sim) -> int:
	var population_hash: int = sim.region_pops.size()
	var rids: Array = sim.region_pops.keys()
	rids.sort()
	for rid_v in rids:
		var pop_m: float = float(sim.region_pops[rid_v].get("pop_m", 0.0))
		population_hash = hash("%s|%d|%d" % [str(rid_v), int(round(pop_m * 10.0)), population_hash])
	return population_hash


func _static_world_signature(layers, sim) -> String:
	var building_hash: int = sim.buildings.size()
	var rids: Array = sim.buildings.keys()
	rids.sort()
	for rid_v in rids:
		building_hash = hash("%s|%d|%d" % [str(rid_v), _building_map_hash(str(rid_v), sim.buildings[rid_v]), building_hash])
	var fdi_hash: int = sim.foreign_investments.size()
	var frids: Array = sim.foreign_investments.keys()
	frids.sort()
	for frid_v in frids:
		fdi_hash = hash("%s|%d|%d" % [str(frid_v), _building_map_hash(str(frid_v), sim.foreign_investments[frid_v]), fdi_hash])
	return "%d|%d|%d|%d|%d|%d" % [
		sim.get_instance_id(), layers.get_instance_id(), int(layers.geometry_revision),
		building_hash, fdi_hash, int(_relief_ready)
	]


func _append_city_road_web(buckets: Dictionary, linked_edges: Dictionary, rail_regions: Dictionary, out_train_routes: Array) -> void:
	if _all_cities.is_empty():
		return
	var city_nodes: Array[Dictionary] = []
	for c_v in _all_cities:
		var c_rec: Dictionary = c_v
		var cb: Vector2 = c_rec.base
		if _is_land(cb.x, cb.y):
			city_nodes.append(c_rec)
	var pair_seen: Dictionary = {}
	var city_dirs: Dictionary = {}
	const CITY_ROAD_CELL := 13.5
	var city_grid: Dictionary = {}
	for city_idx in range(city_nodes.size()):
		var city_pos: Vector2 = city_nodes[city_idx].base
		var cell := Vector2i(int(floor(city_pos.x / CITY_ROAD_CELL)), int(floor(city_pos.y / CITY_ROAD_CELL)))
		if not city_grid.has(cell):
			city_grid[cell] = []
		(city_grid[cell] as Array).append(city_idx)
	for ci in range(city_nodes.size()):
		var ca: Dictionary = city_nodes[ci]
		var pa: Vector2 = ca.base
		var rid_a: String = str(ca.region_id)
		var cands: Array[Dictionary] = []
		var home_cell := Vector2i(int(floor(pa.x / CITY_ROAD_CELL)), int(floor(pa.y / CITY_ROAD_CELL)))
		var candidate_indices: Array[int] = []
		for oy in [-1, 0, 1]:
			for ox in [-1, 0, 1]:
				for cj_v in city_grid.get(home_cell + Vector2i(ox, oy), []):
					var cj: int = int(cj_v)
					if ci != cj:
						candidate_indices.append(cj)
		candidate_indices.sort()
		for cj in candidate_indices:
			var cb_rec: Dictionary = city_nodes[cj]
			var pb: Vector2 = cb_rec.base
			if absf(pb.x - pa.x) > 13.5 or absf(pb.y - pa.y) > 13.5:
				continue
			var d_c := pa.distance_to(pb)
			if d_c < 1.25 or d_c > 13.5:
				continue
			cands.append({"idx": cj, "dist": d_c, "pos": pb, "rid": str(cb_rec.region_id)})
		cands.sort_custom(func(a, b): return a.dist < b.dist)
		var linked := 0
		var max_city_links := 2 if ca.primary else 1
		for cand in cands:
			if linked >= max_city_links or (city_dirs.get(ci, []) as Array).size() >= 3:
				break
			var cj: int = int(cand.idx)
			var pb: Vector2 = cand.pos
			var dir_ab: Vector2 = (pb - pa).normalized()
			var pkey := ("%d|%d" % [ci, cj]) if ci < cj else ("%d|%d" % [cj, ci])
			if pair_seen.has(pkey):
				linked += 1
				continue
			var rid_b: String = str(cand.rid)
			var ekey := (rid_a + "|" + rid_b) if rid_a < rid_b else (rid_b + "|" + rid_a)
			if ca.primary and city_nodes[cj].primary and linked_edges.has(ekey):
				pair_seen[pkey] = true
				var da_e: Array = city_dirs.get(ci, [])
				da_e.append(dir_ab)
				city_dirs[ci] = da_e
				var db_e: Array = city_dirs.get(cj, [])
				db_e.append(-dir_ab)
				city_dirs[cj] = db_e
				linked += 1
				continue
			var angle_conflict := false
			for d_ex in city_dirs.get(ci, []):
				if (d_ex as Vector2).dot(dir_ab) > 0.68:
					angle_conflict = true
					break
			if not angle_conflict:
				for d_ex in city_dirs.get(cj, []):
					if (d_ex as Vector2).dot(-dir_ab) > 0.68:
						angle_conflict = true
						break
			if angle_conflict:
				continue
			pair_seen[pkey] = true
			var is_rail_link: bool = rail_regions.has(rid_a) or rail_regions.has(rid_b)
			var pair_seed: float = _reg_seed(pkey)
			if _emit_transport_link(buckets, pa, pb, pair_seed, is_rail_link, 0.44 if is_rail_link else 0.40, 0.58 if is_rail_link else 0.64, 0.46 if is_rail_link else 0.34, out_train_routes):
				var da: Array = city_dirs.get(ci, [])
				da.append(dir_ab)
				city_dirs[ci] = da
				var db: Array = city_dirs.get(cj, [])
				db.append(-dir_ab)
				city_dirs[cj] = db
				linked += 1


func _rebuild_static_world(layers, sim) -> void:
	if layers == null or sim == null:
		return
	_placed_port_anchors.clear()
	_placed_town_cores.clear()
	_last_port_cove_target = Vector2(-99999.0, -99999.0)
	_last_town_core_target = Vector2(-99999.0, -99999.0)
	var buckets: Dictionary = {
		"city_west": [] as Array[Transform3D],
		"city_asian": [] as Array[Transform3D],
		"city_mena": [] as Array[Transform3D],
		"city_frontier": [] as Array[Transform3D],
		"city_block_west": [] as Array[Transform3D],
		"city_block_west_terraced": [] as Array[Transform3D],
		"city_civic_west": [] as Array[Transform3D],
		"city_estate_west": [] as Array[Transform3D],
		"city_block_asian": [] as Array[Transform3D],
		"city_block_asian_market": [] as Array[Transform3D],
		"city_civic_asian": [] as Array[Transform3D],
		"city_estate_asian": [] as Array[Transform3D],
		"city_block_mena": [] as Array[Transform3D],
		"city_block_mena_bazaar": [] as Array[Transform3D],
		"city_civic_mena": [] as Array[Transform3D],
		"city_estate_mena": [] as Array[Transform3D],
		"city_warehouse": [] as Array[Transform3D],
		"prop_plaza": [] as Array[Transform3D],
		"prop_city_wall": [] as Array[Transform3D],
		"bldg_factory": [] as Array[Transform3D],
		"bldg_steel": [] as Array[Transform3D],
		"bldg_mine": [] as Array[Transform3D],
		"bldg_oil": [] as Array[Transform3D],
		"bldg_sawmill": [] as Array[Transform3D],
		"bldg_farm": [] as Array[Transform3D],
		"prop_field": [] as Array[Transform3D],
		"bldg_port": [] as Array[Transform3D],
		"bldg_fort": [] as Array[Transform3D],
		"bldg_university": [] as Array[Transform3D],
		"bldg_skyscraper": [] as Array[Transform3D],
		"landmark_big_ben": [] as Array[Transform3D],
		"landmark_eiffel": [] as Array[Transform3D],
		"landmark_forbidden_city": [] as Array[Transform3D],
		"landmark_statue_liberty": [] as Array[Transform3D],
		"landmark_kremlin": [] as Array[Transform3D],
		"landmark_pyramids": [] as Array[Transform3D],
		"landmark_great_wall": [] as Array[Transform3D],
		"landmark_colosseum": [] as Array[Transform3D],
		"landmark_parthenon": [] as Array[Transform3D],
		"prop_pine": [] as Array[Transform3D],
		"prop_broadleaf": [] as Array[Transform3D],
		"prop_palm": [] as Array[Transform3D],
		"prop_coastal_rock": [] as Array[Transform3D],
		"prop_lighthouse": [] as Array[Transform3D],
		"prop_coastal_tower": [] as Array[Transform3D],
		"infra_rail": [] as Array[Transform3D],
		"infra_road": [] as Array[Transform3D],
		"infra_road_node": [] as Array[Transform3D],
		"infra_road_bridge": [] as Array[Transform3D],
		"infra_bridge": [] as Array[Transform3D],
		"fx_river_foam": [] as Array[Transform3D],
	}
	_road_seg_grid.clear()
	_road_node_grid.clear()
	_placed_bridge_grid.clear()
	_windmill_hubs.clear()
	_smoke_emitters.clear()
	_train_routes.clear()
	_state_3d_buildings.clear()
	_state_3d_total_meshes.clear()
	_coastal_waves.clear()
	_coastal_sprays.clear()
	_coastal_gulls.clear()
	_coastal_sparkles.clear()
	var environment_sig := "%d|%d|%d" % [layers.get_instance_id(), int(layers.geometry_revision), int(_relief_ready)]
	var region_world_sig := environment_sig
	if region_world_sig != _region_cache_world_sig:
		_region_cache_world_sig = region_world_sig
		_region_static_cache.clear()
	var reuse_environment: bool = environment_sig == _environment_cache_sig and not _environment_cache.is_empty()
	if reuse_environment:
		for static_key in ["prop_pine", "prop_broadleaf", "prop_palm", "prop_coastal_rock", "prop_lighthouse", "prop_coastal_tower"]:
			buckets[static_key].append_array(_environment_cache.get(static_key, []))
		_coastal_waves.append_array(_coastal_static_cache.get("coastal_waves", []))
		_coastal_sprays.append_array(_coastal_static_cache.get("coastal_sprays", []))
		_coastal_gulls.append_array(_coastal_static_cache.get("coastal_gulls", []))
		_coastal_sparkles.append_array(_coastal_static_cache.get("coastal_sparkles", []))
	else:
		_populate_coastal_fx(buckets)
		_coastal_static_cache = {
			"coastal_waves": _coastal_waves.duplicate(),
			"coastal_sprays": _coastal_sprays.duplicate(),
			"coastal_gulls": _coastal_gulls.duplicate(),
			"coastal_sparkles": _coastal_sparkles.duplicate(),
		}

	_ensure_world_cities_loaded()
	var sim_bldgs: Dictionary = sim.buildings
	var rmeta_map: Dictionary = sim.regions_meta
	var rcenters: Dictionary = layers.region_base_center
	var rbboxes: Dictionary = layers.region_base_bbox

	# Build real-world primary city coordinate lookup so hubs, railways & roads connect REAL cities (never mountain centroids!)
	var real_city_centers: Dictionary = {}
	for region_c in layers.regions:
		var crid: String = str(region_c.id)
		var clist_c: Array = _cities_by_region.get(crid, [])
		if not clist_c.is_empty():
			real_city_centers[crid] = clist_c[0].base
		else:
			real_city_centers[crid] = rcenters.get(crid, MapCamera.geo_to_base(Vector2(float(region_c.center[0]), float(region_c.center[1]))))

	var cap_set: Dictionary = {}
	for cap_cid in Data.CAPITAL_REGIONS:
		cap_set[Data.CAPITAL_REGIONS[cap_cid]] = true

	for region in layers.regions:
		var rid: String = str(region.id)
		var reg_used_ports: Array[Vector2] = []
		var b_center: Vector2 = real_city_centers.get(rid, rcenters.get(rid, MapCamera.geo_to_base(Vector2(float(region.center[0]), float(region.center[1])))))
		var reg_cities: Array = _cities_by_region.get(rid, [])
		var meta: Dictionary = rmeta_map.get(rid, region)
		var bldgs: Dictionary = _region_effective_buildings(sim, rid, meta)
		var region_sig := "%s|%d|%d" % [rid, int(sim_bldgs.has(rid)), _building_map_hash(rid, bldgs)]
		var cached_region: Dictionary = _region_static_cache.get(rid, {})
		if str(cached_region.get("sig", "")) == region_sig:
			for cache_key in cached_region.get("buckets", {}):
				buckets[cache_key].append_array(cached_region.buckets[cache_key])
			_windmill_hubs.append_array(cached_region.get("windmills", []))
			_smoke_emitters.append_array(cached_region.get("smoke", []))
			_placed_port_anchors.append_array(cached_region.get("ports", []))
			_placed_town_cores.append_array(cached_region.get("town_cores", []))
			_coastal_waves.append_array(cached_region.get("waves", []))
			_coastal_sprays.append_array(cached_region.get("sprays", []))
			_coastal_gulls.append_array(cached_region.get("gulls", []))
			_coastal_sparkles.append_array(cached_region.get("sparkles", []))
			_state_3d_buildings[rid] = int(cached_region.get("state_count", 0))
			_state_3d_total_meshes[rid] = int(cached_region.get("state_total_count", 0))
			continue
		var region_buckets: Dictionary = {}
		for bucket_key in buckets:
			region_buckets[bucket_key] = [] as Array[Transform3D]
		var aggregate_buckets: Dictionary = buckets
		buckets = region_buckets
		var windmill_start: int = _windmill_hubs.size()
		var smoke_start: int = _smoke_emitters.size()
		var port_start: int = _placed_port_anchors.size()
		var town_core_start: int = _placed_town_cores.size()
		var waves_start: int = _coastal_waves.size()
		var sprays_start: int = _coastal_sprays.size()
		var gulls_start: int = _coastal_gulls.size()
		var sparkles_start: int = _coastal_sparkles.size()
		var bb: Rect2 = rbboxes.get(rid, Rect2(b_center - Vector2(5.0, 5.0), Vector2(10.0, 10.0)))
		var spread: float = clampf(minf(bb.size.x, bb.size.y) * 0.24, 1.35, 7.2)
		var seed_v := _reg_seed(rid)

		# Strictly tally EVERY building level in this region (1:1 mapping across all Data.BUILDINGS keys!)
		var monument_keys: Array[String] = []
		var admin_lv := 0
		var trade_lv := 0
		var urban_core_lv := 0
		var light_ind_lv := 0
		var steel_lv := 0
		var mine_lv := 0
		var oil_lv := 0
		var log_lv := 0
		var farm_lv := 0
		var estate_lv := 0
		var port_lv := 0
		var fort_lv := 0
		var naval_lv := 0
		var uni_lv := 0
		var sky_lv := 0
		var rail_lv := 0
		for bk_v in bldgs:
			var bk := str(bk_v)
			var lv := int(bldgs[bk_v])
			if lv <= 0:
				continue
			if bk == "rail":
				rail_lv += lv
			elif bk == "monument_canal":
				pass
			elif bk == "monument_big_ben":
				for _mi in range(lv):
					monument_keys.append("landmark_big_ben")
			elif bk == "monument_eiffel":
				for _mi in range(lv):
					monument_keys.append("landmark_eiffel")
			elif bk == "monument_statue_of_liberty":
				for _mi in range(lv):
					monument_keys.append("landmark_statue_liberty")
			elif bk == "monument_forbidden_city":
				for _mi in range(lv):
					monument_keys.append("landmark_forbidden_city")
			elif bk == "monument_kremlin":
				for _mi in range(lv):
					monument_keys.append("landmark_kremlin")
			elif bk == "government_admin":
				admin_lv += lv
			elif bk == "trade_center":
				trade_lv += lv
			elif bk in ["urban_center", "financial_district"]:
				urban_core_lv += lv
			elif bk == "skyscraper":
				sky_lv += lv
			elif bk in ["university", "arts_academy"]:
				uni_lv += lv
			elif bk in ["steel", "arms", "artillery_factory", "engines", "auto_factory", "motor_industry"]:
				steel_lv += lv
			elif bk in ["barracks", "conscription_center"]:
				fort_lv += lv
			elif bk == "naval_base":
				naval_lv += lv
			elif bk in ["coal", "iron", "copper", "lead_mine", "sulfur_mine", "silver_mine", "gold_fields", "gold_mine"]:
				mine_lv += lv
			elif bk == "oil_well":
				oil_lv += lv
			elif bk in ["logging", "rubber_plantation"]:
				log_lv += lv
			elif bk in ["port", "shipyard", "steamer_shipyard", "fishing", "whaling"]:
				port_lv += lv
			elif bk in ["farm", "rice_farm", "maize_farm", "millet_farm", "rye_farm"]:
				farm_lv += lv
			elif bk in ["manor_house", "ranch", "vineyard", "orchard", "cotton", "sugar_plantation", "coffee_plantation", "tea_plantation", "tobacco_plantation", "dye_plantation", "silk_plantation", "opium_plantation", "banana_plantation"]:
				estate_lv += lv
			elif not bool(Data.BUILDINGS.get(bk, {}).get("monument", false)):
				# All light/manufacturing factories, construction sectors, power plants, chemical/electrics plants
				light_ind_lv += lv

		var urban_total := admin_lv + trade_lv + urban_core_lv
		var total_bld_lv := (
			monument_keys.size() + urban_total + sky_lv + uni_lv
			+ light_ind_lv + steel_lv + fort_lv + naval_lv
			+ mine_lv + oil_lv + log_lv + port_lv + farm_lv + estate_lv
		)
		var state_3d_n := 0
		var state_total_n := 0

		var fam := _culture_family(meta)
		var arch := "city_" + fam
		var block_key := "city_block_mena" if fam == "mena" else ("city_block_asian" if fam == "asian" else "city_block_west")
		var block_alt_key := "city_block_mena_bazaar" if fam == "mena" else ("city_block_asian_market" if fam == "asian" else "city_block_west_terraced")
		var civic_key := "city_civic_mena" if fam == "mena" else ("city_civic_asian" if fam == "asian" else "city_civic_west")
		var estate_key := "city_estate_mena" if fam == "mena" else ("city_estate_asian" if fam == "asian" else "city_estate_west")

		# Resolve dry center (with polygon-vertex & tiny-island fallback so lake-centroid states & atolls NEVER drop buildings!)
		var dry_center: Vector2 = _snap_dry_inland(b_center, 0.24)
		if not _is_dry_buildable(dry_center.x, dry_center.y, 0.14):
			var tight_c: Vector2 = _snap_dry_inland(b_center, 0.08)
			if _is_land(tight_c.x, tight_c.y) and not _is_lake(tight_c.x, tight_c.y):
				dry_center = tight_c
			else:
				var reg_c: Vector2 = rcenters.get(rid, b_center)
				var reg_snap: Vector2 = _snap_dry_inland(reg_c, 0.08)
				if _is_land(reg_snap.x, reg_snap.y) and not _is_lake(reg_snap.x, reg_snap.y):
					dry_center = reg_snap
				else:
					var found_poly_dry := false
					var best_pd2 := 1e18
					for ring_v in layers.region_base_poly.get(rid, []):
						var ring: PackedVector2Array = ring_v
						var step_v := maxi(1, int(ring.size() / 24))
						for vi in range(0, ring.size(), step_v):
							var vp := ring[vi]
							for cand_v in [vp.lerp(reg_c, 0.22), vp]:
								var cand_p: Vector2 = cand_v
								if _is_land(cand_p.x, cand_p.y) and not _is_lake(cand_p.x, cand_p.y):
									var pd2: float = cand_p.distance_squared_to(b_center)
									if pd2 < best_pd2:
										best_pd2 = pd2
										dry_center = cand_p
										found_poly_dry = true
					if not found_poly_dry:
						# Sub-pixel ocean atoll (e.g. Nauru, Maldives): anchor directly on its real geographic center
						dry_center = b_center
		var center_is_dry: bool = true
		var rot0 := seed_v * TAU
		var grid_u := Vector2(cos(rot0), sin(rot0))
		var grid_v := Vector2(-sin(rot0), cos(rot0))
		var is_compact_fam: bool = (fam != "west")

		if total_bld_lv == 0:
			# Zero-building state: retain strictly ONE central building (no arbitrary blocks, hamlets or ports!)
			if center_is_dry:
				var cy0 := _ground_y(dry_center.x, dry_center.y)
				var hub_s0 := 0.36
				_push_wrapped_xform(buckets[arch], dry_center.x, cy0 - 0.018, dry_center.y, rot0, Vector3(hub_s0, hub_s0, hub_s0))
				_placed_town_cores.append({"x": dry_center.x, "z": dry_center.y, "r": 0.22, "w": 0.42})
				state_total_n = 1
		elif center_is_dry:
			# Strictly data-driven 1:1 3D building generation (total placed 3D buildings == total_bld_lv!)
			var occupied: Array[Vector3] = []
			var center_used := false
			var smoke_budget := 10
			var core_n := monument_keys.size() + urban_total + sky_lv + uni_lv + mini(light_ind_lv + steel_lv, 10)
			var lm_scale := clampf((0.76 + minf(float(total_bld_lv) * 0.009, 0.26)) * 0.42, 0.35, 0.48)
			var town_core_r := clampf(0.24 + sqrt(float(maxi(core_n, 1))) * 0.16, 0.24, 1.30)
			var town_core_w := clampf(0.46 + float(core_n) * 0.025, 0.46, 0.88)
			_placed_town_cores.append({"x": dry_center.x, "z": dry_center.y, "r": town_core_r, "w": town_core_w})
			_push_road_node_pad(buckets, dry_center.x, dry_center.y, clampf(0.14 + sqrt(float(maxi(core_n, 1))) * 0.022, 0.14, 0.24), rot0)

			# Collect valid secondary city anchors (ONLY receive buildings allocated from this state's real budget!)
			var sec_cities: Array[Dictionary] = []
			var sec_has_bldg: Array[bool] = []
			for sci in range(1, reg_cities.size()):
				var sc_rec: Dictionary = reg_cities[sci]
				var sc_b: Vector2 = _snap_dry_inland(sc_rec.base, 0.20)
				if _is_dry_buildable(sc_b.x, sc_b.y, 0.14) and sc_b.distance_to(dry_center) > 0.72:
					sec_cities.append({"pos": sc_b, "tier": int(sc_rec.get("tier", 1)), "coastal": bool(sc_rec.get("coastal", false)), "rot": _hash_r(seed_v, 950 + sci) * TAU})
					sec_has_bldg.append(false)

			# 1. Built Monuments (strict 1:1)
			var placed_historic_lm := false
			for m_idx in range(monument_keys.size()):
				var m_key: String = monument_keys[m_idx]
				var mp: Vector2
				if not center_used:
					mp = dry_center
					center_used = true
					occupied.append(Vector3(mp.x, mp.y, 0.19))
				else:
					mp = _place_region_building_spot(layers, rid, dry_center, dry_center, rot0 + float(m_idx) * 1.4, 0.34, clampf(spread * 0.5, 0.9, 2.2), seed_v, 500 + m_idx, 0.17, occupied, 0.38, true)
				var lm_s := lm_scale * 1.15
				_push_wrapped_xform(buckets[m_key], mp.x, _ground_y(mp.x, mp.y) - 0.018, mp.y, rot0 + float(m_idx) * 0.4, Vector3(lm_s, lm_s, lm_s))
				state_3d_n += 1
				if m_key in ["landmark_big_ben", "landmark_forbidden_city", "landmark_kremlin"]:
					placed_historic_lm = true

			# 2. Urban / Civic / Commercial Buildings (government_admin, urban_center, financial_district, trade_center — strict 1:1!)
			var urban_roles: Array[String] = []
			for _ai in range(admin_lv):
				urban_roles.append("admin")
			for _ui in range(urban_core_lv):
				urban_roles.append("urban")
			for _ti in range(trade_lv):
				urban_roles.append("trade")

			if not urban_roles.is_empty():
				if not center_used:
					urban_roles.remove_at(0)
					center_used = true
					occupied.append(Vector3(dry_center.x, dry_center.y, 0.17))
					var cy_u := _ground_y(dry_center.x, dry_center.y)
					var skin_lm := ""
					if not placed_historic_lm:
						if rid == "STATE_HOME_COUNTIES" and not sim_bldgs.has(rid):
							skin_lm = "landmark_big_ben"
						elif rid == "STATE_BEIJING" and not sim_bldgs.has(rid):
							skin_lm = "landmark_forbidden_city"
						elif rid == "STATE_MOSCOW" and not sim_bldgs.has(rid):
							skin_lm = "landmark_kremlin"
						elif rid == "STATE_LAZIO":
							skin_lm = "landmark_colosseum"
						elif rid == "STATE_ATTICA":
							skin_lm = "landmark_parthenon"
					if skin_lm != "":
						var lm_sk := lm_scale * 1.15
						_push_wrapped_xform(buckets[skin_lm], dry_center.x, cy_u - 0.018, dry_center.y, rot0, Vector3(lm_sk, lm_sk, lm_sk))
					else:
						_push_wrapped_xform(buckets[arch], dry_center.x, cy_u - 0.018, dry_center.y, rot0, Vector3(lm_scale, lm_scale, lm_scale))
					state_3d_n += 1
					if urban_total >= 4 and smoke_budget >= 2:
						_append_wrapped_pt(_smoke_emitters, dry_center.x + cos(rot0 + 0.6) * 0.14, cy_u + 0.24 * lm_scale, dry_center.y + sin(rot0 + 0.6) * 0.14)
						_append_wrapped_pt(_smoke_emitters, dry_center.x - cos(rot0 + 1.9) * 0.20, cy_u + 0.19 * lm_scale, dry_center.y - sin(rot0 + 1.9) * 0.20)
						smoke_budget -= 2

				# Allocate a small share of remaining urban buildings to secondary cities when the state has >= 3 remaining
				var sec_urban_queues: Array = []
				for _sq in range(sec_cities.size()):
					sec_urban_queues.append([] as Array[String])
				if not sec_cities.is_empty() and urban_roles.size() >= 3:
					var share_u := mini(int(urban_roles.size() / 3), sec_cities.size() * 2)
					for su_i in range(share_u):
						var s_idx := su_i % sec_cities.size()
						(sec_urban_queues[s_idx] as Array[String]).append(urban_roles.pop_back())

				# Place primary urban blocks in a crisp, proportional street grid tightly hugging dry_center
				var n_pri_u := urban_roles.size()
				if n_pri_u > 0:
					var cell_step := 0.168 if is_compact_fam else 0.194
					var grid_r := clampf(0.28 + sqrt(float(n_pri_u)) * cell_step * 0.92, 0.34, 2.20)
					var half_g := clampi(int(ceilf((grid_r * 1.30) / cell_step)) + 1, 2, 13)
					var grid_slots: Array[Dictionary] = []
					for gz_i in range(-half_g, half_g + 1):
						for gx_i in range(-half_g, half_g + 1):
							if gx_i == 0 and gz_i == 0:
								continue
							var d_local := sqrt(float(gx_i * gx_i + gz_i * gz_i)) * cell_step
							if d_local < 0.150 or d_local > grid_r * 1.38:
								continue
							var r_norm := clampf(d_local / maxf(grid_r, 0.32), 0.0, 1.40)
							var slot_h := _hash_r(seed_v, (gx_i + 24) * 41 + (gz_i + 24) * 19)
							var on_ave: bool = (absi(gx_i) <= 1 or absi(gz_i) <= 1)
							var ave_pull: float = -cell_step * 0.35 if (on_ave and r_norm > 0.50) else 0.0
							grid_slots.append({"gx": gx_i, "gz": gz_i, "rn": r_norm, "k": d_local + ave_pull + (slot_h - 0.5) * cell_step * 0.45})
					grid_slots.sort_custom(func(a_s: Dictionary, b_s: Dictionary) -> bool: return float(a_s.k) < float(b_s.k))

					var slot_cursor := 0
					var admin_placed := 0
					var trade_placed := 0
					for ui_b in range(n_pri_u):
						var urole: String = urban_roles[ui_b]
						var cand_p := Vector2(-9999.0, -9999.0)
						var rn_f := clampf(float(ui_b) / float(maxi(n_pri_u, 1)), 0.0, 1.0)
						var b_sc := clampf(lerpf(0.415, 0.345, rn_f) + 0.055 * (_hash_r(seed_v, ui_b + 40) - 0.5), 0.330, 0.445)
						var my_rad := b_sc * (0.195 if is_compact_fam else 0.222)
						while slot_cursor < grid_slots.size():
							var sl_d: Dictionary = grid_slots[slot_cursor]
							slot_cursor += 1
							var jit_x := (_hash_r(seed_v, slot_cursor * 13 + 301) - 0.5) * 0.014
							var jit_z := (_hash_r(seed_v, slot_cursor * 13 + 307) - 0.5) * 0.014
							var tp := dry_center + grid_u * (float(sl_d.gx) * cell_step + jit_x) + grid_v * (float(sl_d.gz) * cell_step + jit_z)
							if not _is_dry_buildable(tp.x, tp.y, 0.09) or _terrain_slope(tp.x, tp.y) > 0.54 or _sample_img_px(_water_img, tp.x, tp.y).a > 0.42 or _is_in_river_trough(tp.x, tp.y, 0.08):
								continue
							var col_u := false
							for oc: Vector3 in occupied:
								var d_m := my_rad + oc.z
								if tp.distance_squared_to(Vector2(oc.x, oc.y)) < d_m * d_m:
									col_u = true
									break
							if col_u:
								continue
							cand_p = tp
							rn_f = float(sl_d.rn)
							occupied.append(Vector3(cand_p.x, cand_p.y, my_rad))
							break
						if cand_p.x < -5000.0:
							cand_p = _place_region_building_spot(layers, rid, dry_center, dry_center, rot0 + float(ui_b) * 0.9, clampf(grid_r * 0.72, 0.24, 1.8), clampf(spread * 0.65, 1.2, 3.2), seed_v, 520 + ui_b, my_rad, occupied, 0.52, true)
						var by_h := _ground_y(cand_p.x, cand_p.y) - 0.020
						var blk_rot := rot0 + floorf(_hash_r(seed_v, ui_b + 90) * 4.0) * (PI * 0.5) + (_hash_r(seed_v, ui_b + 140) - 0.5) * 0.12
						var core_h := lerpf(1.18, 0.88, clampf(rn_f, 0.0, 1.0))
						var mesh_pick := block_key
						var scale_v := Vector3(b_sc, b_sc * core_h, b_sc)
						if urole == "admin":
							admin_placed += 1
							var amod := admin_placed % 4
							if amod == 2:
								mesh_pick = civic_key
								scale_v = Vector3(b_sc * 0.96, b_sc * 1.04, b_sc * 0.96)
							elif amod == 0:
								mesh_pick = block_alt_key
						elif urole == "trade":
							trade_placed += 1
							var tmod := trade_placed % 3
							if tmod == 1:
								mesh_pick = "city_warehouse"
								scale_v = Vector3(b_sc * 0.94, b_sc * 0.90, b_sc * 0.94)
							elif tmod == 0:
								mesh_pick = block_alt_key
						else:
							if ui_b % 3 == 2:
								mesh_pick = block_alt_key
						_push_wrapped_xform(buckets[mesh_pick], cand_p.x, by_h, cand_p.y, blk_rot, scale_v)
						state_3d_n += 1

				# Place secondary-city allocated urban blocks (strictly from the state's own urban count!)
				for sci in range(sec_cities.size()):
					var q_sc: Array[String] = sec_urban_queues[sci]
					if q_sc.is_empty():
						continue
					var sc_d: Dictionary = sec_cities[sci]
					var sc_b: Vector2 = sc_d.pos
					var sc_rot: float = float(sc_d.rot)
					sec_has_bldg[sci] = true
					_placed_town_cores.append({"x": sc_b.x, "z": sc_b.y, "r": clampf(0.24 + float(q_sc.size()) * 0.09, 0.24, 0.65), "w": 0.62})
					_push_road_node_pad(buckets, sc_b.x, sc_b.y, 0.15, sc_rot)
					for q_i in range(q_sc.size()):
						var qrole: String = q_sc[q_i]
						var sbp: Vector2
						var sb_sc := 0.365 if q_i == 0 else 0.340
						var s_rad := sb_sc * 0.20
						if q_i == 0:
							sbp = sc_b
							occupied.append(Vector3(sbp.x, sbp.y, s_rad))
						else:
							sbp = _place_region_building_spot(layers, rid, sc_b, dry_center, sc_rot + float(q_i) * 1.5, 0.22, 0.90, seed_v, 1100 + sci * 29 + q_i, s_rad, occupied, 0.48, true)
						var sc_mesh := civic_key if (q_i == 0 and qrole == "admin") else ("city_warehouse" if qrole == "trade" else (block_key if q_i % 2 == 0 else block_alt_key))
						_push_wrapped_xform(buckets[sc_mesh], sbp.x, _ground_y(sbp.x, sbp.y) - 0.018, sbp.y, sc_rot + float(q_i) * (PI * 0.5), Vector3(sb_sc, sb_sc, sb_sc))
						state_3d_n += 1

			# Ancient geographic terrain wonders (non-building landscape heritage, NOT counted in state_3d_n)
			if rid == "STATE_LOWER_EGYPT":
				var gp := _find_gentle_spot(dry_center.x, dry_center.y, PI * 0.90, clampf(spread * 0.42, 1.35, 2.05), seed_v, 911, 0.36)
				if gp.x > -5000.0 and _is_dry_buildable(gp.x, gp.y, 0.36):
					var py_s := 0.92
					_push_wrapped_xform(buckets["landmark_pyramids"], gp.x, _ground_y(gp.x, gp.y), gp.y, 0.24, Vector3(py_s, py_s, py_s))
			elif rid == "STATE_BEIJING":
				var gw_pts: Array[Vector3] = []
				var gw_segs := 14
				for gi_w in range(gw_segs + 1):
					var t_w := float(gi_w) / float(gw_segs)
					var gx_w := dry_center.x - 4.2 + t_w * 8.4
					var gz_w := dry_center.y - 2.35 - sin(t_w * PI) * 1.05 + sin(t_w * PI * 3.0) * 0.32
					if _is_dry_buildable(gx_w, gz_w, 0.20):
						gw_pts.append(Vector3(gx_w, _ground_y(gx_w, gz_w), gz_w))
				for gi_s in range(gw_pts.size() - 1):
					var wa_g: Vector3 = gw_pts[gi_s]
					var wb_g: Vector3 = gw_pts[gi_s + 1]
					var dg := wb_g - wa_g
					var lg := dg.length()
					if lg < 0.15:
						continue
					var rot_g := atan2(dg.x, dg.z)
					var pitch_g := -asin(clampf(dg.y / lg, -0.55, 0.55))
					var mid_g := (wa_g + wb_g) * 0.5
					var b_gw := Basis(Vector3.UP, rot_g) * Basis(Vector3.RIGHT, pitch_g)
					b_gw = b_gw.scaled_local(Vector3(0.46, 0.52, lg * 1.04))
					buckets["landmark_great_wall"].append(Transform3D(b_gw, mid_g))
					if mid_g.x < WRAP_EDGE_LO:
						buckets["landmark_great_wall"].append(Transform3D(b_gw, mid_g + Vector3(MapCamera.BASE_W, 0.0, 0.0)))
					elif mid_g.x > WRAP_EDGE_HI:
						buckets["landmark_great_wall"].append(Transform3D(b_gw, mid_g - Vector3(MapCamera.BASE_W, 0.0, 0.0)))
				if urban_total >= 4:
					var wall_half: float = clampf(0.30 + sqrt(float(urban_total)) * 0.15, 0.36, 0.78)
					var wall_sides := [
						[Vector2(-wall_half, -wall_half), Vector2(wall_half, -wall_half)],
						[Vector2(wall_half, -wall_half), Vector2(wall_half, wall_half)],
						[Vector2(wall_half, wall_half), Vector2(-wall_half, wall_half)],
						[Vector2(-wall_half, wall_half), Vector2(-wall_half, -wall_half)],
					]
					for ws_pair in wall_sides:
						var pa_w: Vector2 = dry_center + grid_u * float((ws_pair[0] as Vector2).x) + grid_v * float((ws_pair[0] as Vector2).y)
						var pb_w: Vector2 = dry_center + grid_u * float((ws_pair[1] as Vector2).x) + grid_v * float((ws_pair[1] as Vector2).y)
						for wi_s in range(2):
							var wa_2 := pa_w.lerp(pb_w, float(wi_s) * 0.5)
							var wb_2 := pa_w.lerp(pb_w, float(wi_s + 1) * 0.5)
							var wm_2 := (wa_2 + wb_2) * 0.5
							if not _is_dry_buildable(wm_2.x, wm_2.y, 0.12):
								continue
							var d2w := wb_2 - wa_2
							var l2w := d2w.length()
							_push_wrapped_xform(buckets["prop_city_wall"], wm_2.x, _ground_y(wm_2.x, wm_2.y) - 0.012, wm_2.y, atan2(d2w.x, d2w.y), Vector3(0.48, 0.56, l2w * 1.04))

			# 3. Art Deco Stepped Skyscrapers (strict 1:1!)
			for ski in range(sky_lv):
				var sk_ang := rot0 + 0.85 + float(ski) * 1.35
				var skp: Vector2
				if not center_used:
					skp = dry_center
					center_used = true
					occupied.append(Vector3(skp.x, skp.y, 0.16))
				else:
					skp = _place_region_building_spot(layers, rid, dry_center, dry_center, sk_ang, clampf(0.24 + float(ski) * 0.09, 0.22, 0.85), clampf(spread * 0.55, 1.0, 2.5), seed_v, 670 + ski, 0.14, occupied, 0.44, true)
				var sks := clampf((0.84 + float(ski % 3) * 0.05) * PROP_SCALE * 1.08, 0.38, 0.52)
				_push_wrapped_xform(buckets["bldg_skyscraper"], skp.x, _ground_y(skp.x, skp.y), skp.y, sk_ang * 0.25, Vector3(sks, sks, sks))
				state_3d_n += 1

			# 4. Universities & Arts Academies (strict 1:1!)
			for ui in range(uni_lv):
				var u_ang := rot0 + 1.05 + float(ui) * 0.85
				var up: Vector2
				if not center_used:
					up = dry_center
					center_used = true
					occupied.append(Vector3(up.x, up.y, 0.16))
				else:
					up = _place_region_building_spot(layers, rid, dry_center, dry_center, u_ang, clampf(0.32 + float(ui) * 0.12, 0.28, spread * 0.42), clampf(spread * 0.85, 1.2, 3.6), seed_v, 640 + ui, 0.14, occupied, 0.42, true)
				var us := clampf((0.78 + minf(float(uni_lv) * 0.015, 0.12)) * PROP_SCALE, 0.34, 0.46)
				_push_wrapped_xform(buckets["bldg_university"], up.x, _ground_y(up.x, up.y), up.y, u_ang * 0.3, Vector3(us, us, us))
				state_3d_n += 1

			# 5. Industrial District: Light Manufacturing Factories & Heavy Steel Mills (strict 1:1!)
			# Phase-6 district tightening: hub pulled from 0.36*spread to 0.27*spread and factory
			# rings compressed below so industry reads as one district against the urban core
			# instead of scattered satellite models. Rural categories (mines/oil/farms/forts) unchanged.
			var ind_hub_ang := rot0 + 0.55
			var ind_hub_pt := _find_gentle_spot(dry_center.x, dry_center.y, ind_hub_ang, clampf(spread * 0.27, 0.40, 1.25), seed_v, 605, 0.24)
			if ind_hub_pt.x < -5000.0 or (layers != null and _hit_land_poly(layers, ind_hub_pt.x, ind_hub_pt.y) != rid):
				ind_hub_pt = dry_center
			if light_ind_lv + steel_lv >= 3 and ind_hub_pt.distance_to(dry_center) > 0.42 and _is_dry_buildable(ind_hub_pt.x, ind_hub_pt.y, 0.22):
				_push_road_node_pad(buckets, ind_hub_pt.x, ind_hub_pt.y, 0.16, ind_hub_ang)

			for fi in range(light_ind_lv):
				var ang := ind_hub_ang + float(fi) * 1.18 + 0.25
				var anchor_f := ind_hub_pt
				if not sec_cities.is_empty() and light_ind_lv >= 4 and (fi % 4 == 3):
					var sf_idx := int(fi / 4) % sec_cities.size()
					anchor_f = (sec_cities[sf_idx] as Dictionary).pos
					sec_has_bldg[sf_idx] = true
				var fp: Vector2
				if not center_used:
					fp = dry_center
					center_used = true
					occupied.append(Vector3(fp.x, fp.y, 0.15))
				else:
					var r_fac := clampf(0.16 + sqrt(float(fi + 1)) * 0.105, 0.16, clampf(spread * 0.50, 0.75, 1.9))
					fp = _place_region_building_spot(layers, rid, anchor_f, dry_center, ang, r_fac, clampf(spread * 0.75, 1.2, 3.2), seed_v, 610 + fi, 0.135, occupied, 0.44, true)
				var f_elev := _ground_y(fp.x, fp.y)
				var fs := clampf((0.76 + minf(float(light_ind_lv) * 0.012, 0.14)) * PROP_SCALE, 0.34, 0.46)
				var f_rot := ang * 0.5 + float(fi) * 0.7
				_push_wrapped_xform(buckets["bldg_factory"], fp.x, f_elev, fp.y, f_rot, Vector3(fs, fs, fs))
				state_3d_n += 1
				if smoke_budget > 0:
					var ca := cos(f_rot)
					var sa := sin(f_rot)
					_append_wrapped_pt(_smoke_emitters, fp.x + (0.24 * ca + (-0.09) * sa) * fs, f_elev + 0.66 * fs, fp.y + (-0.24 * sa + (-0.09) * ca) * fs)
					smoke_budget -= 1

			for si in range(steel_lv):
				var ang := ind_hub_ang + 2.35 + float(si) * 0.92
				var anchor_s := ind_hub_pt
				if not sec_cities.is_empty() and steel_lv >= 3 and (si % 3 == 2):
					var ss_idx := int(si / 3) % sec_cities.size()
					anchor_s = (sec_cities[ss_idx] as Dictionary).pos
					sec_has_bldg[ss_idx] = true
				var sp: Vector2
				if not center_used:
					sp = dry_center
					center_used = true
					occupied.append(Vector3(sp.x, sp.y, 0.16))
				else:
					var r_st := clampf(0.19 + sqrt(float(si + 1)) * 0.115, 0.19, clampf(spread * 0.50, 0.75, 1.9))
					sp = _place_region_building_spot(layers, rid, anchor_s, dry_center, ang, r_st, clampf(spread * 0.75, 1.2, 3.2), seed_v, 630 + si, 0.145, occupied, 0.44, true)
				var s_elev := _ground_y(sp.x, sp.y)
				var ss := clampf((0.78 + minf(float(steel_lv) * 0.014, 0.14)) * PROP_SCALE, 0.35, 0.48)
				var s_rot := ang * 0.45 + float(si) * 0.8
				_push_wrapped_xform(buckets["bldg_steel"], sp.x, s_elev, sp.y, s_rot, Vector3(ss, ss, ss))
				state_3d_n += 1
				if smoke_budget > 0:
					var ca := cos(s_rot)
					var sa := sin(s_rot)
					_append_wrapped_pt(_smoke_emitters, sp.x + (0.25 * ca + (-0.10) * sa) * ss, s_elev + 0.74 * ss, sp.y + (-0.25 * sa + (-0.10) * ca) * ss)
					smoke_budget -= 1

			# 6. Coastal Ports, Shipyards & Fisheries (strict 1:1 — ZERO free ports when port_lv == 0!)
			if port_lv > 0:
				var probe_targets: Array[Vector2] = [b_center]
				for sci in range(sec_cities.size()):
					if bool((sec_cities[sci] as Dictionary).coastal):
						probe_targets.append((sec_cities[sci] as Dictionary).pos)
				var base_shore := Vector3.ZERO
				var has_base_shore := false
				var tang_x := 1.0
				var tang_z := 0.0
				for pi_p in range(port_lv):
					var p_anc := {"ok": false}
					if pi_p < probe_targets.size():
						p_anc = _find_polygon_coast_anchor(layers, rid, probe_targets[pi_p], reg_used_ports, 18.0)
					if not bool(p_anc.get("ok", false)) and has_base_shore:
						var step_k := int((pi_p + 1) / 2)
						var sign_t := 1.0 if (pi_p % 2 == 1) else -1.0
						var off_t := sign_t * float(step_k) * 0.62
						var probe_pt := Vector2(base_shore.x + tang_x * off_t, base_shore.z + tang_z * off_t)
						p_anc = _find_polygon_coast_anchor(layers, rid, probe_pt, reg_used_ports, 18.0)
					if not bool(p_anc.get("ok", false)):
						# Try general shoreline scan from dry_center if offsets missed a curved bay
						p_anc = _find_polygon_coast_anchor(layers, rid, dry_center, reg_used_ports, 24.0)
					if bool(p_anc.get("ok", false)):
						var shore: Vector3 = p_anc.pos
						var az: float = float(p_anc.az)
						if not has_base_shore:
							base_shore = shore
							has_base_shore = true
							tang_x = cos(az)
							tang_z = -sin(az)
						_push_wrapped_xform(buckets["bldg_port"], shore.x, shore.y, shore.z, az, Vector3(0.48, 0.48, 0.48))
						reg_used_ports.append(Vector2(shore.x, shore.z))
						occupied.append(Vector3(shore.x, shore.z, 0.16))
						_placed_port_anchors.append({"rid": rid, "x": shore.x, "z": shore.z, "az": az, "city_x": dry_center.x, "city_z": dry_center.y, "is_rail": rail_lv > 0})
						state_3d_n += 1
						if pi_p < 3:
							var sdx := sin(az)
							var sdz := cos(az)
							_coastal_waves.append({"x": shore.x + sdx * 0.22, "z": shore.z + sdz * 0.22, "dx": sdx, "dz": sdz, "az": az, "phase": seed_v + float(pi_p) * 0.29, "w": 0.95})
							_coastal_sprays.append({"x": shore.x + sdx * 0.26, "y": WATER_Y + 0.03, "z": shore.z + sdz * 0.26, "dx": sdx, "dz": sdz, "phase": seed_v + float(pi_p) * 0.37, "sc": 0.65})
							if pi_p == 0:
								_coastal_gulls.append({"cx": shore.x + sdx * 0.35, "cz": shore.z + sdz * 0.35, "y": shore.y + 0.48, "rad": 0.55 + seed_v * 0.45, "phase": seed_v * TAU, "spd": 0.55 + seed_v * 0.28})
						# Mark matching coastal secondary city if port anchored nearby
						for sci in range(sec_cities.size()):
							if Vector2(shore.x, shore.z).distance_to((sec_cities[sci] as Dictionary).pos) < 1.8:
								sec_has_bldg[sci] = true
					else:
						# Saturated shoreline or inland fishery: place dockside warehouse/wharf cleanly on dry land so 1:1 count is preserved!
						var wf_anchor := Vector2(base_shore.x - sin(atan2(-tang_z, tang_x)) * 0.24, base_shore.z - cos(atan2(-tang_z, tang_x)) * 0.24) if has_base_shore else dry_center
						var wp := _place_region_building_spot(layers, rid, wf_anchor, dry_center, rot0 + float(pi_p) * 0.85, 0.26 + float(pi_p) * 0.08, clampf(spread * 0.85, 1.2, 3.6), seed_v, 760 + pi_p, 0.13, occupied, 0.46, true)
						_push_wrapped_xform(buckets["city_warehouse"], wp.x, _ground_y(wp.x, wp.y) - 0.016, wp.y, rot0 + float(pi_p) * 0.5, Vector3(0.36, 0.35, 0.36))
						state_3d_n += 1

			# 7. Barracks / Conscription Centers & Naval Bases (strict 1:1!)
			for fti in range(fort_lv):
				var ft_ang := rot0 + 5.10 + float(fti) * 0.72
				var ftp: Vector2
				if not center_used:
					ftp = dry_center
					center_used = true
					occupied.append(Vector3(ftp.x, ftp.y, 0.16))
				else:
					ftp = _place_region_building_spot(layers, rid, dry_center, dry_center, ft_ang, clampf(spread * 0.40 + float(fti) * 0.11, 0.34, spread * 0.85), clampf(spread * 1.10, 1.5, 4.8), seed_v, 660 + fti, 0.145, occupied, 0.46, true)
				var fts := clampf((0.76 + minf(float(fort_lv) * 0.012, 0.12)) * PROP_SCALE, 0.34, 0.46)
				_push_wrapped_xform(buckets["bldg_fort"], ftp.x, _ground_y(ftp.x, ftp.y), ftp.y, ft_ang, Vector3(fts, fts, fts))
				state_3d_n += 1

			for nbi in range(naval_lv):
				var nb_anchor := dry_center
				if not reg_used_ports.is_empty():
					nb_anchor = reg_used_ports[nbi % reg_used_ports.size()]
				elif not sec_cities.is_empty():
					for sc_nav in sec_cities:
						if bool((sc_nav as Dictionary).coastal):
							nb_anchor = (sc_nav as Dictionary).pos
							break
				var nb_ang := rot0 + 4.45 + float(nbi) * 0.68
				var nbp: Vector2
				if not center_used:
					nbp = dry_center
					center_used = true
					occupied.append(Vector3(nbp.x, nbp.y, 0.15))
				else:
					var nb_r := clampf(0.24 + sqrt(float(nbi + 1)) * 0.14, 0.22, clampf(spread * 0.78, 1.1, 3.2))
					nbp = _place_region_building_spot(layers, rid, nb_anchor, dry_center, nb_ang, nb_r, clampf(spread * 1.15, 1.6, 5.0), seed_v, 810 + nbi, 0.135, occupied, 0.48, true)
				if nbi < 2:
					var nbs := clampf(0.76 * PROP_SCALE, 0.33, 0.42)
					_push_wrapped_xform(buckets["bldg_fort"], nbp.x, _ground_y(nbp.x, nbp.y), nbp.y, nb_ang, Vector3(nbs, nbs, nbs))
				else:
					var dks := clampf(0.35 + _hash_r(seed_v, 830 + nbi) * 0.05, 0.34, 0.40)
					_push_wrapped_xform(buckets["city_warehouse"], nbp.x, _ground_y(nbp.x, nbp.y) - 0.016, nbp.y, nb_ang, Vector3(dks, dks * 0.94, dks))
				state_3d_n += 1

			# 8. Mining Pitheads, Oil Derricks & Timber/Rubber Sawmills (strict 1:1!)
			for mi in range(mine_lv):
				var ang := rot0 + 2.15 + float(mi) * 0.56
				var mp_pt: Vector2
				if not center_used:
					mp_pt = dry_center
					center_used = true
					occupied.append(Vector3(mp_pt.x, mp_pt.y, 0.15))
				else:
					mp_pt = _place_region_building_spot(layers, rid, dry_center, dry_center, ang, clampf(spread * 0.54 + float(mi) * 0.11, 0.38, spread * 0.95), clampf(spread * 1.25, 1.6, 5.4), seed_v, 675 + mi, 0.14, occupied, 0.52, true)
				var ms := clampf((0.78 + minf(float(mine_lv) * 0.012, 0.12)) * PROP_SCALE, 0.34, 0.46)
				_push_wrapped_xform(buckets["bldg_mine"], mp_pt.x, _ground_y(mp_pt.x, mp_pt.y), mp_pt.y, ang, Vector3(ms, ms, ms))
				state_3d_n += 1

			for oi in range(oil_lv):
				var ang_o := rot0 + 2.95 + float(oi) * 0.58
				var op: Vector2
				if not center_used:
					op = dry_center
					center_used = true
					occupied.append(Vector3(op.x, op.y, 0.15))
				else:
					op = _place_region_building_spot(layers, rid, dry_center, dry_center, ang_o, clampf(spread * 0.54 + float(oi) * 0.11, 0.38, spread * 0.95), clampf(spread * 1.25, 1.6, 5.4), seed_v, 680 + oi, 0.14, occupied, 0.48, true)
				var os := clampf((0.80 + minf(float(oil_lv) * 0.015, 0.12)) * PROP_SCALE, 0.35, 0.48)
				_push_wrapped_xform(buckets["bldg_oil"], op.x, _ground_y(op.x, op.y), op.y, ang_o, Vector3(os, os, os))
				state_3d_n += 1

			for swi in range(log_lv):
				var ang_s := rot0 + 3.55 + float(swi) * 0.62
				var swp: Vector2
				if not center_used:
					swp = dry_center
					center_used = true
					occupied.append(Vector3(swp.x, swp.y, 0.15))
				else:
					swp = _place_region_building_spot(layers, rid, dry_center, dry_center, ang_s, clampf(spread * 0.58 + float(swi) * 0.12, 0.40, spread * 1.0), clampf(spread * 1.28, 1.6, 5.6), seed_v, 690 + swi, 0.14, occupied, 0.48, true)
				var sws := clampf((0.78 + minf(float(log_lv) * 0.012, 0.12)) * PROP_SCALE, 0.34, 0.46)
				_push_wrapped_xform(buckets["bldg_sawmill"], swp.x, _ground_y(swp.x, swp.y), swp.y, ang_s, Vector3(sws, sws, sws))
				state_3d_n += 1

			# 9. Grain Farms (bldg_farm + crop field + windmill) & Estates / Plantations / Ranches / Vineyards (city_estate_* — strict 1:1, ZERO arbitrary hamlets!)
			for ai in range(farm_lv):
				var ang := rot0 + 4.15 + float(ai) * 0.68
				var ap: Vector2
				if not center_used:
					ap = dry_center
					center_used = true
					occupied.append(Vector3(ap.x, ap.y, 0.16))
				else:
					ap = _place_region_building_spot(layers, rid, dry_center, dry_center, ang, clampf(spread * 0.58 + float(ai) * 0.13, 0.42, spread * 1.05), clampf(spread * 1.35, 1.8, 5.8), seed_v, 700 + ai, 0.155, occupied, 0.38, true)
				var a_elev := _ground_y(ap.x, ap.y)
				var as_v := clampf((0.78 + minf(float(farm_lv) * 0.010, 0.10)) * PROP_SCALE, 0.34, 0.45)
				var frot := (seed_v - 0.5) * 1.1 + float(ai) * 0.6
				_push_wrapped_xform(buckets["bldg_farm"], ap.x, a_elev, ap.y, frot, Vector3(as_v, as_v, as_v))
				_push_wrapped_xform(buckets["prop_field"], ap.x, a_elev + 0.005, ap.y, frot, Vector3(as_v, 1.0, as_v))
				state_3d_n += 1
				var ca := cos(frot)
				var sa := sin(frot)
				_append_wrapped_windmill(_windmill_hubs, ap.x + (0.16 * ca + 0.075 * sa) * as_v, a_elev + 0.35 * as_v, ap.y + (-0.16 * sa + 0.075 * ca) * as_v, as_v, frot, seed_v * TAU + float(ai))

			for ei in range(estate_lv):
				var e_ang := rot0 + 1.75 + float(ei) * 0.74
				var e_anchor := dry_center
				if not sec_cities.is_empty() and estate_lv >= 4 and (ei % 4 == 3):
					var se_idx := int(ei / 4) % sec_cities.size()
					e_anchor = (sec_cities[se_idx] as Dictionary).pos
					sec_has_bldg[se_idx] = true
				var ep: Vector2
				if not center_used:
					ep = dry_center
					center_used = true
					occupied.append(Vector3(ep.x, ep.y, 0.15))
				else:
					ep = _place_region_building_spot(layers, rid, e_anchor, dry_center, e_ang, clampf(spread * 0.52 + float(ei) * 0.12, 0.38, spread * 1.05), clampf(spread * 1.35, 1.8, 5.8), seed_v, 1700 + ei, 0.145, occupied, 0.38, true)
				var h_rot := _hash_r(seed_v, 1702 + ei * 11) * TAU
				var h_sc := clampf(0.35 + _hash_r(seed_v, 1703 + ei * 11) * 0.08, 0.34, 0.43)
				_push_wrapped_xform(buckets[estate_key], ep.x, _ground_y(ep.x, ep.y) - 0.014, ep.y, h_rot, Vector3(h_sc, h_sc * 0.96, h_sc))
				state_3d_n += 1

			# 10. Link secondary cities that actually received real buildings back to the primary hub
			for sci in range(sec_cities.size()):
				if not sec_has_bldg[sci]:
					continue
				var sc_b: Vector2 = (sec_cities[sci] as Dictionary).pos
				var d_sc := dry_center.distance_to(sc_b)
				if d_sc > 0.85 and d_sc < 18.0:
					_emit_transport_link(buckets, dry_center, sc_b, seed_v + float(sci) * 0.23, rail_lv > 0, 0.36 if rail_lv > 0 else 0.34, 0.56 if rail_lv > 0 else 0.62)

			state_total_n = state_3d_n

		_state_3d_buildings[rid] = state_3d_n
		_state_3d_total_meshes[rid] = state_total_n

		# 6. Dense Contiguous Proportional Forest Blankets (Stage 3: prefer pre-chunked GPU world_forests.bin!)
		if not reuse_environment:
			var world_lat: float = float(region.center[1])
			var real_lat: float = world_lat + 10.0
			if not _has_baked_forests_file() and absf(real_lat) < 73.0:
				var center_ba := _sample_img_px(_biomes_a_img, b_center.x, b_center.y)
				var center_bb := _sample_img_px(_biomes_b_img, b_center.x, b_center.y)
				var center_wd := _sample_img_px(_water_img, b_center.x, b_center.y)
				var tropical := absf(real_lat) < 22.0
				var is_woodland := (center_ba.g > 0.22 or center_ba.b > 0.20 or str(meta.get("resource", "")) == "木材" or log_lv > 0)
				var is_wetland := center_wd.b > 0.20
				var base_trees := 32 if is_woodland else (20 if is_wetland else (4 if center_bb.b > 0.48 else 18))
				for ti in range(base_trees):
					var t_ang := seed_v * TAU + float(ti) * 1.618 * PI + 0.7
					var dist := spread * (0.48 + _hash_r(seed_v, ti + 120) * 1.35)
					var tx := b_center.x + cos(t_ang) * dist
					var tz := b_center.y + sin(t_ang) * dist * 0.82
					_try_push_tree(buckets, tx, tz, real_lat, tropical, t_ang, _hash_r(seed_v, ti + 240), false)

				var is_plains_scatter := (not is_woodland and not is_wetland and center_ba.r > 0.24 and center_bb.r < 0.30 and center_bb.b < 0.36 and absf(real_lat) < 64.0)
				if is_woodland or is_wetland or center_bb.b > 0.35 or is_plains_scatter:
					var area_fac := clampf(sqrt(maxf(bb.size.x * bb.size.y, 8.0)) / 7.5, 1.0, 2.8)
					var n_groves := clampi(int(round((12.0 if is_plains_scatter else 18.0) * area_fac)), 7 if is_plains_scatter else 10, 22 if is_plains_scatter else 34)
					var plaza_clear := maxf(0.65, spread * 0.22)
					for gi in range(n_groves):
						var gx := bb.position.x + _hash_r(seed_v, gi * 7 + 400) * bb.size.x
						var gz := bb.position.y + _hash_r(seed_v, gi * 7 + 401) * bb.size.y
						if Vector2(gx, gz).distance_to(b_center) < plaza_clear:
							continue
						var n_sub := 3 if is_plains_scatter else (6 if (is_woodland or center_ba.b > 0.24) else 4)
						for si in range(n_sub):
							var s_ang := _hash_r(seed_v, gi * 13 + si * 3 + 500) * TAU
							var s_rad := 0.10 + _hash_r(seed_v, gi * 13 + si * 3 + 501) * 0.36
							_try_push_tree(
								buckets,
								gx + cos(s_ang) * s_rad,
								gz + sin(s_ang) * s_rad,
								real_lat,
								tropical,
								s_ang + float(si),
								_hash_r(seed_v, gi * 13 + si * 3 + 502),
								true,
								is_plains_scatter,
							)

		var cached_buckets: Dictionary = {}
		for bucket_key in region_buckets:
			var values: Array = region_buckets[bucket_key]
			if values.is_empty():
				continue
			aggregate_buckets[bucket_key].append_array(values)
			if reuse_environment or bucket_key not in ["prop_pine", "prop_broadleaf", "prop_palm"]:
				cached_buckets[bucket_key] = values
		_region_static_cache[rid] = {
			"sig": region_sig,
			"buckets": cached_buckets,
			"windmills": _windmill_hubs.slice(windmill_start),
			"smoke": _smoke_emitters.slice(smoke_start),
			"ports": _placed_port_anchors.slice(port_start),
			"town_cores": _placed_town_cores.slice(town_core_start),
			"waves": _coastal_waves.slice(waves_start),
			"sprays": _coastal_sprays.slice(sprays_start),
			"gulls": _coastal_gulls.slice(gulls_start),
			"sparkles": _coastal_sparkles.slice(sparkles_start),
			"state_count": int(_state_3d_buildings.get(rid, 0)),
			"state_total_count": int(_state_3d_total_meshes.get(rid, 0)),
		}
		buckets = aggregate_buckets

	# 7. Unified Global Transport Network (Roads upgrade seamlessly in-place into 3D Railways & Trains ride strictly ON tracks!)
	var rail_regions: Dictionary = {}
	var rail_keys: Array[String] = []
	for region_r in layers.regions:
		var rrid: String = str(region_r.id)
		var rbld: Dictionary = _region_effective_buildings(sim, rrid, rmeta_map.get(rrid, region_r))
		if int(rbld.get("rail", 0)) > 0:
			rail_regions[rrid] = true
			rail_keys.append(rrid)
	rail_keys.sort()
	var transport_sig := "%d|%d|%d|%s|%s|%d" % [
		layers.get_instance_id(), int(layers.geometry_revision), int(_relief_ready),
		str(sim.player), ",".join(rail_keys), _placed_port_anchors.size()
	]
	if transport_sig == _transport_cache_sig and not _transport_cache.is_empty():
		buckets["infra_road"].append_array(_transport_cache.get("road", []))
		buckets["infra_road_node"].append_array(_transport_cache.get("road_node", []))
		buckets["infra_road_bridge"].append_array(_transport_cache.get("road_bridge", []))
		buckets["infra_rail"].append_array(_transport_cache.get("rail", []))
		buckets["infra_bridge"].append_array(_transport_cache.get("bridge", []))
		buckets["fx_river_foam"].append_array(_transport_cache.get("river_foam", []))
		_train_routes.append_array(_transport_cache.get("trains", []))
	else:
		var t_buckets: Dictionary = {
			"infra_road": [] as Array[Transform3D],
			"infra_road_node": [] as Array[Transform3D],
			"infra_road_bridge": [] as Array[Transform3D],
			"infra_rail": [] as Array[Transform3D],
			"infra_bridge": [] as Array[Transform3D],
			"fx_river_foam": [] as Array[Transform3D],
		}
		var t_trains_player: Array[Dictionary] = []
		var t_trains_other: Array[Dictionary] = []
		var linked_edges: Dictionary = {}
		var player_tag: String = str(sim.player)
		for region_t in layers.regions:
			var rid_t: String = str(region_t.id)
			var meta_t: Dictionary = rmeta_map.get(rid_t, region_t)
			var pop_t: float = float(sim.region_pops.get(rid_t, {}).get("pop_m", meta_t.get("population", 0.1)))
			var is_r_a: bool = rail_regions.has(rid_t)
			var p_a: Vector2 = real_city_centers.get(rid_t, rcenters.get(rid_t, MapCamera.geo_to_base(Vector2(float(region_t.center[0]), float(region_t.center[1])))))
			var links_added := 0
			for nb_v in meta_t.get("neighbors", []):
				var nb: String = str(nb_v)
				if not rcenters.has(nb):
					continue
				var is_r_b: bool = rail_regions.has(nb)
				var is_rail_edge: bool = is_r_a or is_r_b
				if not is_rail_edge:
					if links_added >= 2 and not cap_set.has(rid_t):
						continue
					if links_added >= 3:
						continue
					if pop_t < 0.08 and not cap_set.has(rid_t):
						continue
				var ekey := (rid_t + "|" + nb) if rid_t < nb else (nb + "|" + rid_t)
				if linked_edges.has(ekey):
					continue
				var p_b: Vector2 = real_city_centers.get(nb, rcenters[nb])
				var d_nb := p_a.distance_to(p_b)
				var max_d := 48.0 if is_rail_edge else 20.0
				if d_nb < 1.1 or d_nb > max_d or absf(p_b.x - p_a.x) > max_d:
					continue
				linked_edges[ekey] = true
				var edge_seed := _reg_seed(ekey)
				var target_tr: Array = t_trains_player if (str(sim.owners.get(rid_t, "")) == player_tag or str(sim.owners.get(nb, "")) == player_tag) else t_trains_other
				if _emit_transport_link(
					t_buckets, p_a, p_b, edge_seed, is_rail_edge,
					0.46 if is_rail_edge else 0.44,
					0.58 if is_rail_edge else 0.68,
					0.72 if is_rail_edge else 0.56,
					target_tr
				):
					links_added += 1
		# Inter-city nearest-neighbor road/railway web (also upgrades in-place to 3D railways in any state with rail!)
		_append_city_road_web(t_buckets, linked_edges, rail_regions, t_trains_other)
		# Guarantee EVERY coastal harbor port (primary, secondary estuary & bay docks) connects cleanly into the inland road network!
		_connect_all_ports_to_roads(t_buckets, buckets["infra_road"], real_city_centers)
		var final_trains: Array[Dictionary] = []
		for tr_p in t_trains_player:
			if final_trains.size() >= 96:
				break
			final_trains.append(tr_p)
		for tr_o in t_trains_other:
			if final_trains.size() >= 96:
				break
			final_trains.append(tr_o)
		_transport_cache = {
			"road": t_buckets["infra_road"],
			"road_node": t_buckets["infra_road_node"],
			"road_bridge": t_buckets["infra_road_bridge"],
			"rail": t_buckets["infra_rail"],
			"bridge": t_buckets["infra_bridge"],
			"river_foam": t_buckets["fx_river_foam"],
			"trains": final_trains,
		}
		_transport_cache_sig = transport_sig
		buckets["infra_road"].append_array(t_buckets["infra_road"])
		buckets["infra_road_node"].append_array(t_buckets["infra_road_node"])
		buckets["infra_road_bridge"].append_array(t_buckets["infra_road_bridge"])
		buckets["infra_rail"].append_array(t_buckets["infra_rail"])
		buckets["infra_bridge"].append_array(t_buckets["infra_bridge"])
		buckets["fx_river_foam"].append_array(t_buckets["fx_river_foam"])
		_train_routes.append_array(final_trains)

	if not reuse_environment:
		# Clean up coastal lighthouses & boulders against placed ports and cities so NO duplicate inland lighthouses or pier-clipping rocks exist!
		if not _placed_port_anchors.is_empty():
			var clean_lh: Array[Transform3D] = []
			for lh_xf_v in buckets["prop_lighthouse"]:
				var lh_o: Vector3 = (lh_xf_v as Transform3D).origin
				var lh2 := Vector2(lh_o.x, lh_o.z)
				var blocked := false
				for pa_f in _placed_port_anchors:
					if lh2.distance_squared_to(Vector2(float(pa_f.x), float(pa_f.z))) < 2.6 * 2.6:
						blocked = true
						break
				if not blocked:
					for cc_v in real_city_centers.values():
						if lh2.distance_squared_to(cc_v as Vector2) < 1.65 * 1.65:
							blocked = true
							break
				if not blocked:
					clean_lh.append(lh_xf_v)
			buckets["prop_lighthouse"] = clean_lh

			var clean_rk: Array[Transform3D] = []
			for rk_xf_v in buckets["prop_coastal_rock"]:
				var rk_o: Vector3 = (rk_xf_v as Transform3D).origin
				var rk2 := Vector2(rk_o.x, rk_o.z)
				var near_port := false
				for pa_f in _placed_port_anchors:
					if rk2.distance_squared_to(Vector2(float(pa_f.x), float(pa_f.z))) < 0.78 * 0.78:
						near_port = true
						break
				if not near_port:
					clean_rk.append(rk_xf_v)
			buckets["prop_coastal_rock"] = clean_rk

		_environment_cache = {
			"prop_pine": (buckets["prop_pine"] as Array).duplicate(),
			"prop_broadleaf": (buckets["prop_broadleaf"] as Array).duplicate(),
			"prop_palm": (buckets["prop_palm"] as Array).duplicate(),
			"prop_coastal_rock": (buckets["prop_coastal_rock"] as Array).duplicate(),
			"prop_lighthouse": (buckets["prop_lighthouse"] as Array).duplicate(),
			"prop_coastal_tower": (buckets["prop_coastal_tower"] as Array).duplicate(),
		}
		_environment_cache_sig = environment_sig
	var use_baked_forests := _has_baked_forests_file()
	if use_baked_forests and not _forests_bin_loaded:
		_load_baked_forests_bin()
	var use_baked_rocks := _has_baked_rocks_file()
	if use_baked_rocks and not _rocks_bin_loaded:
		_load_baked_rocks_bin()
	for k in buckets:
		if use_baked_forests and k in ["prop_pine", "prop_broadleaf", "prop_palm"]:
			continue
		if use_baked_rocks and k in ["prop_alpine_crag", "prop_cliff_slab", "prop_hill_boulder"]:
			continue
		_upload_static_mm(k, buckets[k])
	if not _ship_routes_ready:
		_rebuild_ship_routes()
		_ship_routes_ready = true


func _has_baked_forests_file() -> bool:
	if not _baked_forests_checked:
		_baked_forests_available = FileAccess.file_exists("res://assets/world_forests.bin")
		_baked_forests_checked = true
	return _baked_forests_available


func _load_baked_forests_bin() -> void:
	if _vp == null or not _has_baked_forests_file():
		return
	var fa := FileAccess.open("res://assets/world_forests.bin", FileAccess.READ)
	if fa == null:
		return
	var hdr := fa.get_buffer(4)
	if hdr.get_string_from_ascii() != "MDF1":
		return
	var totals := [fa.get_32(), fa.get_32(), fa.get_32()]
	var chunk_count := fa.get_32()
	var keys := ["prop_pine", "prop_broadleaf", "prop_palm"]

	for ki in range(3):
		var key: String = keys[ki]
		var old_chunks: Array = _mm_chunks.get(key, [])
		for cmmi in old_chunks:
			if is_instance_valid(cmmi):
				cmmi.queue_free()
		_mm_chunks[key] = []
		var root_mmi: MultiMeshInstance3D = _mm_nodes.get(key)
		if root_mmi != null:
			root_mmi.visible = false
			# 数据已全部下放到分块 MultiMesh：root 实例缓冲清零，
			# 否则按 instance_count 预留的整份显存（可达数十万实例）始终占用。
			root_mmi.multimesh.instance_count = 0
			root_mmi.multimesh.visible_instance_count = 0

	for _ci in range(chunk_count):
		var k_i := fa.get_8()
		var cx := fa.get_16()
		var cz := fa.get_16()
		var cnt := fa.get_32()
		var min_x := fa.get_float()
		var min_y := fa.get_float()
		var min_z := fa.get_float()
		var max_x := fa.get_float()
		var max_y := fa.get_float()
		var max_z := fa.get_float()
		var raw := fa.get_buffer(cnt * 48)
		if k_i < 0 or k_i > 2 or cnt <= 0:
			continue
		var key: String = keys[k_i]
		var root_mmi: MultiMeshInstance3D = _mm_nodes.get(key)
		if root_mmi == null:
			continue
		var cmmi := MultiMeshInstance3D.new()
		cmmi.name = "MMF_%s_%d_%d" % [key, cx, cz]
		var cmm := MultiMesh.new()
		cmm.transform_format = MultiMesh.TRANSFORM_3D
		cmm.mesh = root_mmi.multimesh.mesh
		cmm.instance_count = cnt
		cmm.buffer = raw.to_float32_array()
		cmmi.multimesh = cmm
		cmmi.material_override = root_mmi.material_override
		cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _detail_shadows_on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cmmi.custom_aabb = AABB(Vector3(min_x, min_y, min_z), Vector3(max_x - min_x, max_y - min_y, max_z - min_z))
		# Chunk cull radius (104u) strictly exceeds shader fade-out (74u + 7u jitter) + 32u chunk half-diagonal (22.6u) -> ZERO chunk popping!
		cmmi.visibility_range_end = 104.0
		cmmi.visibility_range_end_margin = 6.0
		cmmi.visible = _forests_3d_vis
		_vp.add_child(cmmi)
		(_mm_chunks[key] as Array).append(cmmi)

	_forests_bin_loaded = true
	_load_baked_forests_lod1_bin()


func _load_baked_forests_lod1_bin() -> void:
	if _vp == null or _forests_lod1_loaded:
		return
	var keys := ["prop_pine_lod1", "prop_broadleaf_lod1", "prop_palm_lod1"]
	for ki in range(3):
		var key: String = keys[ki]
		var old_chunks: Array = _mm_chunks.get(key, [])
		for cmmi in old_chunks:
			if is_instance_valid(cmmi):
				cmmi.queue_free()
		_mm_chunks[key] = []
		var root_mmi: MultiMeshInstance3D = _mm_nodes.get(key)
		if root_mmi != null:
			root_mmi.visible = false
			root_mmi.multimesh.instance_count = 0
			root_mmi.multimesh.visible_instance_count = 0

	if FileAccess.file_exists("res://assets/world_forests_lod1.bin"):
		var fa := FileAccess.open("res://assets/world_forests_lod1.bin", FileAccess.READ)
		if fa != null:
			var hdr := fa.get_buffer(4)
			if hdr.get_string_from_ascii() == "MDF1":
				var _totals := [fa.get_32(), fa.get_32(), fa.get_32()]
				var chunk_count := fa.get_32()
				for _ci in range(chunk_count):
					var k_i := fa.get_8()
					var cx := fa.get_16()
					var cz := fa.get_16()
					var cnt := fa.get_32()
					var min_x := fa.get_float()
					var min_y := fa.get_float()
					var min_z := fa.get_float()
					var max_x := fa.get_float()
					var max_y := fa.get_float()
					var max_z := fa.get_float()
					var raw := fa.get_buffer(cnt * 48)
					if k_i < 0 or k_i > 2 or cnt <= 0:
						continue
					var key: String = keys[k_i]
					var root_mmi: MultiMeshInstance3D = _mm_nodes.get(key)
					if root_mmi == null:
						continue
					var cmmi := MultiMeshInstance3D.new()
					cmmi.name = "MMF1_%s_%d_%d" % [key, cx, cz]
					var cmm := MultiMesh.new()
					cmm.transform_format = MultiMesh.TRANSFORM_3D
					cmm.mesh = root_mmi.multimesh.mesh
					cmm.instance_count = cnt
					cmm.buffer = raw.to_float32_array()
					cmmi.multimesh = cmm
					cmmi.material_override = root_mmi.material_override
					cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					cmmi.custom_aabb = AABB(Vector3(min_x, min_y, min_z), Vector3(max_x - min_x, max_y - min_y, max_z - min_z))
					# 64u super-chunk half-diag (45.3u) + far fade end (295u + 16u jitter) = 356u < 365u -> ZERO mid-ground chunk popping!
					cmmi.visibility_range_begin = 0.0
					cmmi.visibility_range_end = 365.0
					cmmi.visibility_range_end_margin = 12.0
					cmmi.visible = _forests_lod1_vis
					_vp.add_child(cmmi)
					(_mm_chunks[key] as Array).append(cmmi)
				_forests_lod1_loaded = true
				return

	# Runtime fallback if world_forests_lod1.bin is absent: subsample 1:6 directly from loaded LOD0 chunks
	var src_keys := ["prop_pine", "prop_broadleaf", "prop_palm"]
	for ki in range(3):
		var src_chunks: Array = _mm_chunks.get(src_keys[ki], [])
		var dst_key: String = keys[ki]
		var root_mmi: MultiMeshInstance3D = _mm_nodes.get(dst_key)
		if root_mmi == null:
			continue
		for ci in range(src_chunks.size()):
			var src_mmi: MultiMeshInstance3D = src_chunks[ci]
			if not is_instance_valid(src_mmi) or src_mmi.multimesh == null:
				continue
			var src_buf: PackedFloat32Array = src_mmi.multimesh.buffer
			var n_src := src_mmi.multimesh.instance_count
			var n_sub := (n_src + 5) / 6
			if n_sub <= 0:
				continue
			var dst_buf := PackedFloat32Array()
			dst_buf.resize(n_sub * 12)
			var wi := 0
			var si := 0
			while si < n_src and wi < n_sub:
				var sb := si * 12
				var db := wi * 12
				for j in range(12):
					dst_buf[db + j] = src_buf[sb + j]
				si += 6
				wi += 1
			var cmmi := MultiMeshInstance3D.new()
			cmmi.name = "MMF1_%s_%d" % [dst_key, ci]
			var cmm := MultiMesh.new()
			cmm.transform_format = MultiMesh.TRANSFORM_3D
			cmm.mesh = root_mmi.multimesh.mesh
			cmm.instance_count = wi
			cmm.buffer = dst_buf
			cmmi.multimesh = cmm
			cmmi.material_override = root_mmi.material_override
			cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cmmi.custom_aabb = src_mmi.custom_aabb
			cmmi.visibility_range_begin = 0.0
			cmmi.visibility_range_end = 340.0
			cmmi.visibility_range_end_margin = 12.0
			cmmi.visible = _forests_lod1_vis
			_vp.add_child(cmmi)
			(_mm_chunks[dst_key] as Array).append(cmmi)
	_forests_lod1_loaded = true


func _has_baked_rocks_file() -> bool:
	if not _baked_rocks_checked:
		_baked_rocks_available = FileAccess.file_exists("res://assets/world_rocks.bin")
		_baked_rocks_checked = true
	return _baked_rocks_available


func _load_baked_rocks_bin() -> void:
	if _vp == null or not _has_baked_rocks_file():
		return
	var fa := FileAccess.open("res://assets/world_rocks.bin", FileAccess.READ)
	if fa == null:
		return
	var hdr := fa.get_buffer(4)
	if hdr.get_string_from_ascii() != "MDRK":
		return
	var _totals := [fa.get_32(), fa.get_32(), fa.get_32()]
	var chunk_count := fa.get_32()
	var keys := ["prop_alpine_crag", "prop_cliff_slab", "prop_hill_boulder"]

	for ki in range(3):
		var key: String = keys[ki]
		var old_chunks: Array = _mm_chunks.get(key, [])
		for cmmi in old_chunks:
			if is_instance_valid(cmmi):
				cmmi.queue_free()
		_mm_chunks[key] = []
		var root_mmi: MultiMeshInstance3D = _mm_nodes.get(key)
		if root_mmi != null:
			root_mmi.visible = false
			root_mmi.multimesh.instance_count = 0
			root_mmi.multimesh.visible_instance_count = 0

	for _ci in range(chunk_count):
		var k_i := fa.get_8()
		var cx := fa.get_16()
		var cz := fa.get_16()
		var cnt := fa.get_32()
		var min_x := fa.get_float()
		var min_y := fa.get_float()
		var min_z := fa.get_float()
		var max_x := fa.get_float()
		var max_y := fa.get_float()
		var max_z := fa.get_float()
		var raw := fa.get_buffer(cnt * 48)
		if k_i < 0 or k_i > 2 or cnt <= 0:
			continue
		var key: String = keys[k_i]
		var root_mmi: MultiMeshInstance3D = _mm_nodes.get(key)
		if root_mmi == null:
			continue
		var cmmi := MultiMeshInstance3D.new()
		cmmi.name = "MMRK_%s_%d_%d" % [key, cx, cz]
		var cmm := MultiMesh.new()
		cmm.transform_format = MultiMesh.TRANSFORM_3D
		cmm.mesh = root_mmi.multimesh.mesh
		cmm.instance_count = cnt
		cmm.buffer = raw.to_float32_array()
		cmmi.multimesh = cmm
		cmmi.material_override = root_mmi.material_override
		cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		cmmi.custom_aabb = AABB(Vector3(min_x, min_y, min_z), Vector3(max_x - min_x, max_y - min_y, max_z - min_z))
		cmmi.visibility_range_end = 76.0
		cmmi.visibility_range_end_margin = 8.0
		_vp.add_child(cmmi)
		(_mm_chunks[key] as Array).append(cmmi)

	_rocks_bin_loaded = true


func _populate_coastal_fx(buckets: Dictionary) -> void:
	if _land_grid.is_empty() or _grid_w < 32 or _grid_h < 32:
		return
	var step_g := 3
	var cell_w := MapCamera.BASE_W / float(_grid_w)
	var cell_h := MapCamera.BASE_H / float(_grid_h)
	var idx_c := 0
	var landmark_cells: Dictionary = {}
	const COAST_LM_CELL := 11.5
	for gy in range(4, _grid_h - 4, step_g):
		var row := gy * _grid_w
		var bz := MapCamera.BASE_Y + (float(gy) + 0.5) * cell_h
		for gx in range(2, _grid_w - 2, step_g):
			if _land_grid[row + gx] != 1:
				continue
			# Quick 4-neighbor ocean boundary detection
			var w_l := _land_grid[row + gx - 2] == 0
			var w_r := _land_grid[row + gx + 2] == 0
			var w_u := _land_grid[(gy - 2) * _grid_w + gx] == 0
			var w_d := _land_grid[(gy + 2) * _grid_w + gx] == 0
			if not (w_l or w_r or w_u or w_d):
				continue
			var bx := (float(gx) + 0.5) * cell_w
			if _is_lake(bx, bz):
				continue
			# Compute smooth outward seaward normal over 3x3 ring + cape exposure count
			var nx := 0.0
			var nz := 0.0
			var water_nbrs := 0
			for oy: int in [-2, 0, 2]:
				var r_n: int = (gy + oy) * _grid_w
				for ox: int in [-2, 0, 2]:
					if ox == 0 and oy == 0:
						continue
					if _land_grid[r_n + gx + ox] == 0:
						nx += float(ox)
						nz += float(oy)
						water_nbrs += 1
			var nlen := sqrt(nx * nx + nz * nz)
			if nlen < 0.01:
				continue
			nx /= nlen
			nz /= nlen
			var az := atan2(nx, nz)
			var ph := _hash_r(float(gx) * 0.013 + float(gy) * 0.029, idx_c)
			var shore_x := bx + nx * 0.20
			var shore_z := bz + nz * 0.20
			var found_ocean := false
			for step_d: float in [0.22, 0.52, 0.90, 1.35]:
				var tx := bx + nx * step_d
				var tz := bz + nz * step_d
				if not _is_land(tx, tz) and (_water_img == null or _sample_img_px(_water_img, tx, tz).g > 0.35):
					shore_x = tx
					shore_z = tz
					found_ocean = true
					break
			# 1. Delicate shoreline-hugging surf shimmer strictly on real ocean water (never floating on dry land!)
			if found_ocean:
				var wave_rec := {
					"x": shore_x, "z": shore_z, "dx": nx, "dz": nz,
					"az": az, "phase": ph, "w": 0.56 + ph * 0.28,
				}
				_coastal_waves.append(wave_rec)
				if shore_x < WRAP_EDGE_LO:
					var w2 := wave_rec.duplicate(); w2["x"] = shore_x + MapCamera.BASE_W; _coastal_waves.append(w2)
				elif shore_x > WRAP_EDGE_HI:
					var w3 := wave_rec.duplicate(); w3["x"] = shore_x - MapCamera.BASE_W; _coastal_waves.append(w3)
			# 2. Rugged coastal cliff-base rocks (strictly on rocky headlands/exposed banks) + strictly SUBMERGED seabed reef boulders!
			var sl := _terrain_slope(bx, bz)
			var ph2 := _hash_r(float(gx) * 0.037 + float(gy) * 0.019, idx_c + 71)
			if found_ocean and (sl > 0.028 or (water_nbrs >= 3 and ph > 0.22) or (idx_c % 3 == 0 and ph > 0.36)):
				# 2a) Emergent jagged shoreline cliff-base crags tucked right against rocky coast toe (leaves sheltered bays smooth & sandy!)
				var rk_s := (0.64 + ph * 0.56) * 0.42
				var rk_x := shore_x - nx * (0.10 + ph2 * 0.10)
				var rk_z := shore_z - nz * (0.10 + ph2 * 0.10)
				var rk_y := clampf(_ground_y(rk_x, rk_z) - 0.19, WATER_Y - 0.03, 0.00)
				_push_wrapped_xform(buckets["prop_coastal_rock"], rk_x, rk_y, rk_z, az + ph * TAU, Vector3(rk_s * 1.12, rk_s * (0.86 + ph * 0.42), rk_s * 1.05))
			if found_ocean and (idx_c % 2 == 0):
				# 2b) Strictly SUBMERGED shallow seabed reef boulders visibly refracted under transparent coastal ocean water!
				var reef_d := 0.22 + ph2 * 0.72
				var rf_x := shore_x + nx * reef_d
				var rf_z := shore_z + nz * reef_d
				if not _is_land(rf_x, rf_z) and (_water_img == null or _sample_img_px(_water_img, rf_x, rf_z).g > 0.24):
					var rf_s := (0.64 + ph2 * 0.62) * 0.48
					var rf_y := WATER_Y - (0.115 + ph * 0.075)
					_push_wrapped_xform(buckets["prop_coastal_rock"], rf_x, rf_y, rf_z, az + ph2 * TAU, Vector3(rf_s * 1.32, rf_s * 0.36, rf_s * 1.18))
			if found_ocean and (sl > 0.045 or (idx_c % 4 == 0)):
				var sp_x := shore_x + nx * 0.14
				var sp_z := shore_z + nz * 0.14
				if not _is_land(sp_x, sp_z) and (_water_img == null or _sample_img_px(_water_img, sp_x, sp_z).g > 0.42):
					var spray_rec := {
						"x": sp_x, "y": WATER_Y + 0.03, "z": sp_z,
						"dx": nx, "dz": nz, "phase": ph, "sc": (0.72 + ph * 0.45) * 0.44,
					}
					_coastal_sprays.append(spray_rec)
					if sp_x < WRAP_EDGE_LO:
						var s2 := spray_rec.duplicate(); s2["x"] = sp_x + MapCamera.BASE_W; _coastal_sprays.append(s2)
					elif sp_x > WRAP_EDGE_HI:
						var s3 := spray_rec.duplicate(); s3["x"] = sp_x - MapCamera.BASE_W; _coastal_sprays.append(s3)
			# 2b. Iconic Victoria 3 Coastal Headland Lighthouses & Martello Watchtowers (STRICTLY on real ocean capes — NEVER inland grassy slopes!)
			var real_lat_c := 79.453125 * (1.0 - 2.0 * clampf((bz - MapCamera.BASE_Y) / MapCamera.BASE_H, 0.0, 1.0)) + 10.0
			if found_ocean and absf(real_lat_c) < 67.0 and (water_nbrs >= 4 or (water_nbrs >= 3 and sl > 0.032)):
				var lm_cell := Vector2i(int(floor(bx / COAST_LM_CELL)), int(floor(bz / COAST_LM_CELL)))
				if not landmark_cells.has(lm_cell):
					# Ensure crisp coastal spacing across adjacent cells so headlands never crowd
					var near_lm := false
					for dcz in [-1, 0, 1]:
						for dcx in [-1, 0, 1]:
							if landmark_cells.has(lm_cell + Vector2i(dcx, dcz)):
								near_lm = true
								break
						if near_lm:
							break
					if not near_lm:
						var lx := bx - nx * 0.20
						var lz := bz - nz * 0.20
						var dist_to_sea := Vector2(lx, lz).distance_to(Vector2(shore_x, shore_z))
						if dist_to_sea <= 0.72 and _is_dry_buildable(lx, lz, 0.14):
							var ly := _ground_y(lx, lz)
							if ly >= 0.012 and ly <= 1.25:
								landmark_cells[lm_cell] = true
								var is_cape_lh: bool = (water_nbrs >= 5) or (ph < 0.62)
								if is_cape_lh:
									var ls := 0.44 + _hash_r(ph, 29) * 0.12
									_push_wrapped_xform(buckets["prop_lighthouse"], lx, ly - 0.016, lz, az, Vector3(ls, ls, ls))
								else:
									var ts_c := 0.48 + _hash_r(ph, 41) * 0.12
									_push_wrapped_xform(buckets["prop_coastal_tower"], lx, ly - 0.016, lz, az, Vector3(ts_c, ts_c, ts_c))
			# 3. Sunlit ocean diamond sparkles strictly offshore in open ocean water (never on islands or land!)
			if found_ocean and idx_c % 2 == 0:
				var off_d := 0.34 + ph * 0.90
				var sk_x := shore_x + nx * off_d
				var sk_z := shore_z + nz * off_d
				if not _is_land(sk_x, sk_z) and (_water_img == null or _sample_img_px(_water_img, sk_x, sk_z).g > 0.55):
					var sk_rec := {
						"x": sk_x, "z": sk_z,
						"phase": ph, "sc": 0.16 + _hash_r(ph, 17) * 0.14,
					}
					_coastal_sparkles.append(sk_rec)
					if sk_x < WRAP_EDGE_LO:
						var k2 := sk_rec.duplicate(); k2["x"] = sk_x + MapCamera.BASE_W; _coastal_sparkles.append(k2)
					elif sk_x > WRAP_EDGE_HI:
						var k3 := sk_rec.duplicate(); k3["x"] = sk_x - MapCamera.BASE_W; _coastal_sparkles.append(k3)
			# 4. Soaring coastal seabirds / gulls above scenic bays & capes
			if found_ocean and idx_c % 11 == 0:
				_coastal_gulls.append({
					"cx": shore_x + nx * 0.48, "cz": shore_z + nz * 0.48,
					"y": 0.72 + ph * 0.55, "rad": 0.85 + ph * 0.95,
					"phase": ph * TAU, "spd": 0.48 + ph * 0.32,
				})
			idx_c += 1


func _is_in_river_trough(x: float, z: float, margin: float = 0.09) -> bool:
	if _river_seg_grid.is_empty():
		return false
	var gx := int(floorf(x / RIVER_GRID_CELL))
	var gz := int(floorf(z / RIVER_GRID_CELL))
	for oz in [-1, 0, 1]:
		for ox in [-1, 0, 1]:
			var segs: Array = _river_seg_grid.get(Vector2i(gx + ox, gz + oz), [])
			for sv in segs:
				var s: Array = sv
				var ax: float = float(s[0])
				var az: float = float(s[1])
				var bx: float = float(s[2])
				var bz: float = float(s[3])
				var rhw: float = clampf(float(s[4]) * 0.56, 0.015, 0.095)
				var thr := rhw + margin
				if x < minf(ax, bx) - thr or x > maxf(ax, bx) + thr or z < minf(az, bz) - thr or z > maxf(az, bz) + thr:
					continue
				var dx := bx - ax
				var dz := bz - az
				var l2 := dx * dx + dz * dz
				var t := 0.0 if l2 < 1e-6 else clampf(((x - ax) * dx + (z - az) * dz) / l2, 0.0, 1.0)
				var px := ax + dx * t
				var pz := az + dz * t
				if (x - px) * (x - px) + (z - pz) * (z - pz) < thr * thr:
					return true
	return false


func _curved_rail_pts(a: Vector2, b: Vector2, seed_v: float) -> Array[Vector3]:
	var ab := b - a
	var perp := Vector2(-ab.y, ab.x)
	var plen := perp.length()
	var bend := Vector2.ZERO
	if plen > 0.5:
		bend = (perp / plen) * clampf(plen * 0.14, 0.2, 2.2) * (1.0 if seed_v > 0.5 else -1.0)
	var ctrl := (a + b) * 0.5 + bend
	var segs := clampi(int(ceilf(plen / 0.70)), 10, 32)
	var res: Array[Vector3] = []
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var omt := 1.0 - t
		var p := a * (omt * omt) + ctrl * (2.0 * omt * t) + b * (t * t)
		res.append(Vector3(p.x, _ground_y(p.x, p.y) + 0.016, p.y))
	return res


func _winding_road_pts(a: Vector2, b: Vector2, seed_v: float) -> Array[Vector3]:
	var ab := b - a
	var plen := ab.length()
	var perp := Vector2(-ab.y, ab.x) / maxf(plen, 0.01)
	var amp_probe := clampf(plen * 0.13, 0.18, 1.50)
	var score_pos := 0.0
	var score_neg := 0.0
	for tp in [0.35, 0.50, 0.65]:
		var base_p := a.lerp(b, tp)
		var pp: Vector2 = base_p + perp * amp_probe
		var pn: Vector2 = base_p - perp * amp_probe
		score_pos += (_ground_y(pp.x, pp.y) if _is_land(pp.x, pp.y) else 4.0)
		score_neg += (_ground_y(pn.x, pn.y) if _is_land(pn.x, pn.y) else 4.0)
	var sign_s := 1.0
	if absf(score_pos - score_neg) > 0.03:
		sign_s = 1.0 if score_pos <= score_neg else -1.0
	else:
		sign_s = 1.0 if fposmod(seed_v * 17.3, 1.0) > 0.5 else -1.0
	var short_f := clampf((plen - 0.35) / 1.25, 0.20, 1.0)
	var amp1 := clampf(plen * 0.12, 0.05, 1.50) * short_f * sign_s
	var amp2 := clampf(plen * 0.06, 0.025, 0.75) * short_f * (-sign_s)
	var segs := clampi(int(ceilf(plen / 0.34)), 3, 46)
	var nudge_step := clampf(plen * 0.06, 0.08, 0.45)
	var pts_2d: Array[Vector2] = []
	pts_2d.resize(segs + 1)
	pts_2d[0] = a
	pts_2d[segs] = b
	for i in range(1, segs):
		var t := float(i) / float(segs)
		var env := sin(t * PI)
		var lat := env * (amp1 * sin(t * PI * 1.0) + amp2 * sin(t * PI * 2.4 + seed_v * TAU))
		var p := a.lerp(b, t) + perp * lat
		if _is_land(p.x, p.y):
			var yc := _ground_y(p.x, p.y)
			var p_p := p + perp * nudge_step
			var p_m := p - perp * nudge_step
			var yp := _ground_y(p_p.x, p_p.y) if _is_land(p_p.x, p_p.y) else (yc + 2.0)
			var ym := _ground_y(p_m.x, p_m.y) if _is_land(p_m.x, p_m.y) else (yc + 2.0)
			var best_shift := 0.0
			if yp < yc and yp <= ym:
				best_shift = nudge_step * clampf((yc - yp) * 3.5, 0.15, 0.75)
			elif ym < yc and ym < yp:
				best_shift = -nudge_step * clampf((yc - ym) * 3.5, 0.15, 0.75)
			p += perp * (best_shift * env)
		pts_2d[i] = p
	for _sp in range(3):
		var nxt := pts_2d.duplicate()
		for i in range(1, segs):
			nxt[i] = pts_2d[i - 1] * 0.25 + pts_2d[i] * 0.50 + pts_2d[i + 1] * 0.25
		pts_2d = nxt
	var res: Array[Vector3] = []
	for i in range(segs + 1):
		var p2 := pts_2d[i]
		res.append(Vector3(p2.x, _ground_y(p2.x, p2.y) + 0.005, p2.y))
	return res


func _find_river_crossing(ax: float, az: float, bx: float, bz: float, min_cross_sin: float = 0.38) -> Dictionary:
	if _river_seg_grid.is_empty():
		return {"hit": false}
	var gx0: int = int(floorf((minf(ax, bx) - 0.16) / RIVER_GRID_CELL))
	var gx1: int = int(floorf((maxf(ax, bx) + 0.16) / RIVER_GRID_CELL))
	var gz0: int = int(floorf((minf(az, bz) - 0.16) / RIVER_GRID_CELL))
	var gz1: int = int(floorf((maxf(az, bz) + 0.16) / RIVER_GRID_CELL))
	var rdx: float = bx - ax
	var rdz: float = bz - az
	var rlen2: float = rdx * rdx + rdz * rdz
	if rlen2 < 1e-6:
		return {"hit": false}
	var best_hit := false
	var best_hw := 0.0
	var best_pt := Vector2.ZERO
	var best_rdir := Vector2(1.0, 0.0)
	var best_t := 0.5
	for gzi in range(gz0, gz1 + 1):
		for gxi in range(gx0, gx1 + 1):
			var segs: Array = _river_seg_grid.get(Vector2i(gxi, gzi), [])
			for seg_v in segs:
				var seg: Array = seg_v
				var x0: float = float(seg[0])
				var z0: float = float(seg[1])
				var x1: float = float(seg[2])
				var z1: float = float(seg[3])
				var hw: float = float(seg[4])
				# Quick bbox reject
				if maxf(x0, x1) + hw + 0.06 < minf(ax, bx) or minf(x0, x1) - hw - 0.06 > maxf(ax, bx):
					continue
				if maxf(z0, z1) + hw + 0.06 < minf(az, bz) or minf(z0, z1) - hw - 0.06 > maxf(az, bz):
					continue
				var sdx: float = x1 - x0
				var sdz: float = z1 - z0
				var slen := sqrt(sdx * sdx + sdz * sdz)
				if slen < 1e-5:
					continue
				var rlen := sqrt(rlen2)
				# Skip nearly parallel roads hugging a riverbank; only bridge true river crossings!
				var cross_sin: float = absf((rdx * sdz - rdz * sdx) / (rlen * slen))
				if cross_sin < min_cross_sin:
					continue
				var denom: float = rdx * sdz - rdz * sdx
				var hit_here := false
				var ix := 0.0
				var iz := 0.0
				var t_hit := 0.5
				if absf(denom) > 1e-6:
					var qpx: float = x0 - ax
					var qpz: float = z0 - az
					var t: float = (qpx * sdz - qpz * sdx) / denom
					var u: float = (qpx * rdz - qpz * rdx) / denom
					if t >= -0.02 and t <= 1.02 and u >= -0.04 and u <= 1.04:
						hit_here = true
						t_hit = clampf(t, 0.0, 1.0)
						ix = ax + rdx * t_hit
						iz = az + rdz * t_hit
				if hit_here and (not best_hit or hw > best_hw):
					best_hit = true
					best_hw = hw
					best_pt = Vector2(ix, iz)
					best_rdir = Vector2(sdx / slen, sdz / slen)
					best_t = t_hit
	if not best_hit:
		return {"hit": false}
	return {"hit": true, "pt": best_pt, "half_w": best_hw, "river_dir": best_rdir, "t": best_t}


func _emit_transport_strip(buckets: Dictionary, bucket_key: String, p0: Vector3, p1: Vector3, w_seg: float, height_sc: float) -> void:
	var rd := p1 - p0
	var rl := rd.length()
	if rl < 0.04:
		return
	var rm := (p0 + p1) * 0.5
	var r_rot := atan2(rd.x, rd.z)
	var r_pit := -asin(clampf(rd.y / rl, -0.5, 0.5))
	var len_ov: float = 1.14 if bucket_key == "infra_road" else 1.07
	var b_rd := (Basis(Vector3.UP, r_rot) * Basis(Vector3.RIGHT, r_pit)).scaled_local(Vector3(w_seg, height_sc, rl * len_ov))
	# Gently hug above 8K GPU micro-crags on hillside saddles so tracks & roads stay unbroken over crests
	var crest_lift := clampf(_terrain_slope(rm.x, rm.z) * 0.14, 0.002, 0.042)
	var pos := Vector3(rm.x, rm.y + crest_lift, rm.z)
	buckets[bucket_key].append(Transform3D(b_rd, pos))
	if pos.x < WRAP_EDGE_LO:
		buckets[bucket_key].append(Transform3D(b_rd, pos + Vector3(MapCamera.BASE_W, 0.0, 0.0)))
	elif pos.x > WRAP_EDGE_HI:
		buckets[bucket_key].append(Transform3D(b_rd, pos - Vector3(MapCamera.BASE_W, 0.0, 0.0)))


func _push_road_node_pad(buckets: Dictionary, bx: float, bz: float, radius: float, rot_y: float = 0.0) -> void:
	if not buckets.has("infra_road_node"):
		return
	if not _is_land(bx, bz):
		return
	if _water_img != null:
		var wd_p := _sample_img_px(_water_img, bx, bz)
		if wd_p.g > 0.46 or wd_p.r > 0.48 or wd_p.a > 0.85:
			return
	var r_eff := clampf(radius * road_node_pad_scale, 0.20, 0.88)
	const PAD_CELL := 0.60
	var gx := int(floorf(bx / PAD_CELL))
	var gz := int(floorf(bz / PAD_CELL))
	var min_sep2 := (r_eff * 0.48) * (r_eff * 0.48)
	for oz in [-1, 0, 1]:
		for ox in [-1, 0, 1]:
			for prev_v in _road_node_grid.get(Vector2i(gx + ox, gz + oz), []):
				var pv: Vector2 = prev_v
				if pv.distance_squared_to(Vector2(bx, bz)) < min_sep2:
					return
	var ck := Vector2i(gx, gz)
	if not _road_node_grid.has(ck):
		_road_node_grid[ck] = []
	(_road_node_grid[ck] as Array).append(Vector2(bx, bz))
	var diam := r_eff * 2.0
	var y_g := _ground_y(bx, bz)
	_push_wrapped_xform(buckets["infra_road_node"], bx, y_g, bz, rot_y, Vector3(diam, 1.0, diam))


func _register_road_segment_and_crossroads(buckets: Dictionary, p0: Vector3, p1: Vector3) -> void:
	const ROAD_CELL := 1.6
	var ax: float = p0.x
	var az: float = p0.z
	var bx: float = p1.x
	var bz: float = p1.z
	var rdx: float = bx - ax
	var rdz: float = bz - az
	var rlen := sqrt(rdx * rdx + rdz * rdz)
	if rlen < 0.08:
		return
	var gx0 := int(floorf(minf(ax, bx) / ROAD_CELL))
	var gx1 := int(floorf(maxf(ax, bx) / ROAD_CELL))
	var gz0 := int(floorf(minf(az, bz) / ROAD_CELL))
	var gz1 := int(floorf(maxf(az, bz) / ROAD_CELL))
	for gzi in range(gz0, gz1 + 1):
		for gxi in range(gx0, gx1 + 1):
			var segs: Array = _road_seg_grid.get(Vector2i(gxi, gzi), [])
			for s_v in segs:
				var s: Array = s_v
				var sx0: float = float(s[0])
				var sz0: float = float(s[1])
				var sx1: float = float(s[2])
				var sz1: float = float(s[3])
				if maxf(sx0, sx1) < minf(ax, bx) - 0.10 or minf(sx0, sx1) > maxf(ax, bx) + 0.10:
					continue
				if maxf(sz0, sz1) < minf(az, bz) - 0.10 or minf(sz0, sz1) > maxf(az, bz) + 0.10:
					continue
				var sdx: float = sx1 - sx0
				var sdz: float = sz1 - sz0
				var slen := sqrt(sdx * sdx + sdz * sdz)
				if slen < 0.05:
					continue
				var denom: float = rdx * sdz - rdz * sdx
				if absf(denom) / (rlen * slen) < 0.22:
					continue
				var qpx: float = sx0 - ax
				var qpz: float = sz0 - az
				var t: float = (qpx * sdz - qpz * sdx) / denom
				var u: float = (qpx * rdz - qpz * rdx) / denom
				if t >= -0.08 and t <= 1.08 and u >= -0.08 and u <= 1.08:
					var ix: float = ax + rdx * clampf(t, 0.0, 1.0)
					var iz: float = az + rdz * clampf(t, 0.0, 1.0)
					_push_road_node_pad(buckets, ix, iz, 0.44, atan2(rdx, rdz) * 0.5)
	var seg_rec := [ax, az, bx, bz]
	for gzi in range(gz0, gz1 + 1):
		for gxi in range(gx0, gx1 + 1):
			var k := Vector2i(gxi, gzi)
			if not _road_seg_grid.has(k):
				_road_seg_grid[k] = []
			(_road_seg_grid[k] as Array).append(seg_rec)


func _connect_all_ports_to_roads(t_buckets: Dictionary, region_roads: Array, real_city_centers: Dictionary) -> void:
	if _placed_port_anchors.is_empty():
		return
	# Index all emitted road segment midpoints (both per-region & arterial) into a fast lookup grid
	const WAYPT_CELL := 3.0
	var road_pts_grid: Dictionary = {}
	for src_list in [region_roads, t_buckets.get("infra_road", [])]:
		for xf_v in src_list:
			var org: Vector3 = (xf_v as Transform3D).origin
			if org.x < 0.0 or org.x > MapCamera.BASE_W:
				continue
			var ck := Vector2i(int(floorf(org.x / WAYPT_CELL)), int(floorf(org.z / WAYPT_CELL)))
			if not road_pts_grid.has(ck):
				road_pts_grid[ck] = []
			var cell_arr: Array = road_pts_grid[ck]
			if cell_arr.size() < 24:
				cell_arr.append(Vector2(org.x, org.z))

	for pi_idx in range(_placed_port_anchors.size()):
		var pa: Dictionary = _placed_port_anchors[pi_idx]
		var shore_2d := Vector2(float(pa.x), float(pa.z))
		var az: float = float(pa.az)
		var seaward := Vector2(sin(az), cos(az))
		# Exact rear apron right behind the stone quay customs warehouse (ZERO gap between dock & road!)
		var dock_back := shore_2d - seaward * 0.14
		var port_entry := _snap_dry_inland(dock_back, 0.08)
		# Emit compact trampled-earth harbor yard pad at dock rear (tight radius avoids blurry mud smears!)
		_push_road_node_pad(t_buckets, dock_back.x, dock_back.y, 0.24, az)
		if dock_back.distance_to(port_entry) > 0.10:
			var n_apron := clampi(int(ceilf(dock_back.distance_to(port_entry) / 0.36)), 1, 6)
			var ap_prev := dock_back
			for ai_p in range(1, n_apron + 1):
				var ap_cur := dock_back.lerp(port_entry, float(ai_p) / float(n_apron))
				var v0_a := Vector3(ap_prev.x, _ground_y(ap_prev.x, ap_prev.y) + 0.006, ap_prev.y)
				var v1_a := Vector3(ap_cur.x, _ground_y(ap_cur.x, ap_cur.y) + 0.006, ap_cur.y)
				_emit_transport_strip(t_buckets, "infra_road", v0_a, v1_a, 0.36 * road_width_multiplier, 0.64)
				ap_prev = ap_cur
			_push_road_node_pad(t_buckets, port_entry.x, port_entry.y, 0.24, az)

		var rid: String = str(pa.get("rid", ""))
		var city_pt := Vector2(float(pa.get("city_x", -9999.0)), float(pa.get("city_z", -9999.0)))
		if city_pt.x < -5000.0 and real_city_centers.has(rid):
			city_pt = real_city_centers[rid]
		if city_pt.x > -5000.0:
			city_pt = _snap_dry_inland(city_pt, 0.16)

		# Find nearest emitted inland road waypoint within 12.0u so distant estuary / bay docks tie straight into the nearest highway!
		var best_road_pt := Vector2(-9999.0, -9999.0)
		var best_road_d := 12.0
		var p_cell := Vector2i(int(floorf(port_entry.x / WAYPT_CELL)), int(floorf(port_entry.y / WAYPT_CELL)))
		for oz in range(-4, 5):
			for ox in range(-4, 5):
				for rp_v in road_pts_grid.get(p_cell + Vector2i(ox, oz), []):
					var rp: Vector2 = rp_v
					var d_rp := port_entry.distance_to(rp)
					if d_rp > 0.18 and d_rp < best_road_d:
						best_road_d = d_rp
						best_road_pt = rp

		var d_city := port_entry.distance_to(city_pt) if city_pt.x > -5000.0 else 999.0
		var targets: Array[Vector2] = []
		if d_city <= 3.0 and city_pt.x > -5000.0:
			targets.append(city_pt)
			if best_road_pt.x > -5000.0 and best_road_pt.distance_to(city_pt) > 0.65:
				targets.append(best_road_pt)
		else:
			if best_road_pt.x > -5000.0:
				targets.append(best_road_pt)
			if city_pt.x > -5000.0 and d_city < 18.0:
				targets.append(city_pt)

		var is_rail_p: bool = bool(pa.get("is_rail", false))
		var port_seed := _reg_seed("%s|port|%d" % [rid, pi_idx])
		var connected := false
		for tgt in targets:
			var dist_t := port_entry.distance_to(tgt)
			if dist_t < 0.14:
				connected = true
				break
			if dist_t <= 0.72:
				# Short direct spur right into coastal city edge or coastal highway (ZERO grass gap!)
				var p0_3 := Vector3(port_entry.x, _ground_y(port_entry.x, port_entry.y) + 0.005, port_entry.y)
				var p1_3 := Vector3(tgt.x, _ground_y(tgt.x, tgt.y) + 0.005, tgt.y)
				_emit_transport_strip(t_buckets, "infra_road", p0_3, p1_3, 0.36 * road_width_multiplier, 0.62)
				_push_road_node_pad(t_buckets, tgt.x, tgt.y, 0.36, az)
				connected = true
				break
			var use_rail := is_rail_p and dist_t > 1.4
			var w_sc := 0.36 if use_rail else 0.36
			var h_sc := 0.56 if use_rail else 0.64
			if _emit_transport_link(t_buckets, port_entry, tgt, port_seed, use_rail, w_sc, h_sc, 0.95, [], true):
				_push_road_node_pad(t_buckets, tgt.x, tgt.y, 0.42, az)
				connected = true
				break
			# Retry with opposite curve sign if first winding arc clipped an inlet/cliff
			if _emit_transport_link(t_buckets, port_entry, tgt, port_seed + 0.50, false, 0.35, 0.64, 1.15, [], true):
				_push_road_node_pad(t_buckets, tgt.x, tgt.y, 0.42, az)
				connected = true
				break
		# Final rock-solid fallback: 2-hop landward spur -> nearest target so NO dock is ever left stranded!
		if not connected and not targets.is_empty():
			var tgt_fb: Vector2 = targets[0]
			var inland_mid := _snap_dry_inland(port_entry - seaward * clampf(port_entry.distance_to(tgt_fb) * 0.35, 0.35, 1.2), 0.10)
			if inland_mid.distance_to(port_entry) > 0.14:
				var m0 := Vector3(port_entry.x, _ground_y(port_entry.x, port_entry.y) + 0.005, port_entry.y)
				var m1 := Vector3(inland_mid.x, _ground_y(inland_mid.x, inland_mid.y) + 0.005, inland_mid.y)
				_emit_transport_strip(t_buckets, "infra_road", m0, m1, 0.35 * road_width_multiplier, 0.64)
				_push_road_node_pad(t_buckets, inland_mid.x, inland_mid.y, 0.34, az)
			if not _emit_transport_link(t_buckets, inland_mid, tgt_fb, port_seed + 0.25, false, 0.35, 0.64, 1.35, [], true):
				# Guaranteed piecewise land-hugging dirt path
				var segs_fb := clampi(int(ceilf(inland_mid.distance_to(tgt_fb) / 0.42)), 2, 24)
				var prev_p := inland_mid
				for si_fb in range(1, segs_fb + 1):
					var tf := float(si_fb) / float(segs_fb)
					var cur_p := _snap_dry_inland(inland_mid.lerp(tgt_fb, tf), 0.08)
					var v0 := Vector3(prev_p.x, _ground_y(prev_p.x, prev_p.y) + 0.005, prev_p.y)
					var v1 := Vector3(cur_p.x, _ground_y(cur_p.x, cur_p.y) + 0.005, cur_p.y)
					_emit_transport_strip(t_buckets, "infra_road", v0, v1, 0.34 * road_width_multiplier, 0.64)
					prev_p = cur_p
			_push_road_node_pad(t_buckets, tgt_fb.x, tgt_fb.y, 0.40, az)


func _emit_transport_link(
	buckets: Dictionary,
	a_in: Vector2,
	b_in: Vector2,
	seed_v: float,
	is_rail: bool,
	width_sc: float,
	height_sc: float,
	max_climb: float = 0.65,
	out_train_routes: Array = [],
	allow_port_shore: bool = false
) -> bool:
	# Canonicalize endpoint order so upgrading an existing road to a railway follows the EXACT same winding 3D spline!
	var a := a_in
	var b := b_in
	if a.x > b.x or (absf(a.x - b.x) < 0.001 and a.y > b.y):
		a = b_in
		b = a_in
	var rpts := _winding_road_pts(a, b, seed_v)
	if rpts.size() < 2:
		return false
	var end_max_y := maxf(_ground_y(a.x, a.y), _ground_y(b.x, b.y))
	var ocean_run := 0
	var max_ocean_run := 0
	var ocean_pts := 0
	var start_chk := 2 if (allow_port_shore and rpts.size() > 4) else 1
	var end_chk := (rpts.size() - 2) if (allow_port_shore and rpts.size() > 4) else (rpts.size() - 1)
	for i in range(start_chk, end_chk):
		if rpts[i].y > end_max_y + max_climb:
			return false
		var wd_i := _sample_img_px(_water_img, rpts[i].x, rpts[i].z)
		var is_open_sea := (wd_i.g > 0.45) or (wd_i.r > 0.55)
		if is_open_sea or (not _is_land(rpts[i].x, rpts[i].z) and wd_i.a < 0.15):
			ocean_run += 1
			ocean_pts += 1
			max_ocean_run = maxi(max_ocean_run, ocean_run)
		else:
			ocean_run = 0
	# Reject open-ocean/wide-lake crossings; ALWAYS allow rivers & estuaries and span them cleanly with proportional bridges!
	var max_allowed_ocean := 3 if allow_port_shore else 2
	if max_ocean_run > max_allowed_ocean or float(ocean_pts) > float(rpts.size()) * (0.24 if allow_port_shore else 0.18):
		return false
	var slope_lim := (0.46 if allow_port_shore else 0.34) if is_rail else (0.44 if allow_port_shore else 0.30)
	for rsi in range(rpts.size() - 1):
		var ra_s: Vector3 = rpts[rsi]
		var rb_s: Vector3 = rpts[rsi + 1]
		var rl_s := ra_s.distance_to(rb_s)
		if rl_s > 0.14 and absf(rb_s.y - ra_s.y) / rl_s > slope_lim:
			return false

	var strip_bucket := "infra_rail" if is_rail else "infra_road"
	var bridge_bucket := "infra_bridge" if is_rail else "infra_road_bridge"
	var bridges_placed: Array[Dictionary] = []
	var bridge_cool := 0
	var emitted_segs := 0
	var train_pts: Array[Vector3] = []
	if is_rail:
		train_pts.append(rpts[0])
	else:
		# Place compact trampled-earth arrival pads at both road endpoints so roads never stab sharply into towns!
		_push_road_node_pad(buckets, a.x, a.y, 0.36 if width_sc >= 0.39 else 0.28, seed_v * TAU)
		_push_road_node_pad(buckets, b.x, b.y, 0.36 if width_sc >= 0.39 else 0.28, seed_v * TAU + 1.2)

	# Pass 1: Detect genuine visible carved river crossings along the polyline and place strictly across-river bridges
	# (or converge onto an adjacent existing bridge so roads NEVER cut through river water beside a bridge!).
	var crossing_by_seg: Dictionary = {}
	for rsi in range(rpts.size() - 1):
		if bridge_cool > 0:
			bridge_cool -= 1
			continue
		var ra: Vector3 = rpts[rsi]
		var rb: Vector3 = rpts[rsi + 1]
		var rd := rb - ra
		var rl := rd.length()
		if rl < 0.04:
			continue
		var rc := _find_river_crossing(ra.x, ra.z, rb.x, rb.z, 0.24 if is_rail else 0.38)
		if not bool(rc.get("hit", false)):
			continue
		var rhw: float = float(rc.get("half_w", 0.0))
		if rhw < 0.068 or rhw > 0.36:
			continue
		var cx: float = float(rc.pt.x)
		var cz: float = float(rc.pt.y)
		var wd_c := _sample_img_px(_water_img, cx, cz)
		# Strictly require a real carved visible navigable river channel (wd_c.a >= 0.50) — ZERO phantom bridges on dry grass, thin creeks, lakes, or open bays!
		if wd_c.a < 0.50 or wd_c.r > 0.28 or wd_c.g > 0.44:
			continue
		var road_dir := Vector2(rd.x, rd.z).normalized()
		var rdir_v := (rc.river_dir as Vector2).normalized()
		# Across-river bridge axis aligned cleanly perpendicular to river flow (gentle 0.22 blend avoids sharp road Z-kinks!)
		var riv_perp := Vector2(-rdir_v.y, rdir_v.x)
		if riv_perp.dot(road_dir) < 0.0:
			riv_perp = -riv_perp
		var br_dir := riv_perp.lerp(road_dir, 0.22).normalized()
		var eff_rhw := clampf(rhw * 0.56, 0.036, 0.095)
		var br_span: float = clampf((eff_rhw * 2.0 * 1.58 + 0.056) * bridge_span_scale, 0.18, 0.42)
		var half_deck: float = br_span * 0.45
		var bank_in := Vector2(cx - br_dir.x * (br_span * 0.48), cz - br_dir.y * (br_span * 0.48))
		var bank_out := Vector2(cx + br_dir.x * (br_span * 0.48), cz + br_dir.y * (br_span * 0.48))
		var too_close_same := false
		for prev_br in bridges_placed:
			if (prev_br.pt as Vector2).distance_to(Vector2(cx, cz)) < 0.58:
				too_close_same = true
				break
		if too_close_same:
			continue
		# Global cross-link bridge sharing: if an adjacent road/rail bridge already spans this crossing (< 1.15u),
		# converge smoothly onto that existing bridge instead of stacking duplicate bridges OR walking through open water!
		var shared_br: Dictionary = {}
		var blocked_other_type := false
		const BR_CELL := 1.2
		var bgx := int(floorf(cx / BR_CELL))
		var bgz := int(floorf(cz / BR_CELL))
		var best_sh_d2 := 1.15 * 1.15
		for boz in [-1, 0, 1]:
			for box in [-1, 0, 1]:
				for gbr_v in _placed_bridge_grid.get(Vector2i(bgx + box, bgz + boz), []):
					var gbr: Dictionary = gbr_v
					var d2_sh: float = (gbr.pt as Vector2).distance_squared_to(Vector2(cx, cz))
					if d2_sh < best_sh_d2:
						if bool(gbr.get("is_rail", false)) == is_rail:
							best_sh_d2 = d2_sh
							shared_br = gbr
						elif d2_sh < 0.52 * 0.52:
							blocked_other_type = true
		if not shared_br.is_empty():
			var sh_dir: Vector2 = shared_br.dir
			var forward_sh: bool = sh_dir.dot(road_dir) >= 0.0
			var use_rec := {
				"pt": shared_br.pt,
				"dir": sh_dir if forward_sh else -sh_dir,
				"span": shared_br.span,
				"half_clear": shared_br.half_clear,
				"entry": shared_br.entry if forward_sh else shared_br.exit,
				"exit": shared_br.exit if forward_sh else shared_br.entry,
				"deck_y": shared_br.deck_y,
			}
			bridges_placed.append(use_rec)
			crossing_by_seg[rsi] = use_rec
			bridge_cool = 1
			continue
		if blocked_other_type:
			continue
		# Verify BOTH bridgehead abutments sit firmly on dry riverbanks (never jutting into open bay or lake water!)
		var wd_in := _sample_img_px(_water_img, bank_in.x, bank_in.y)
		var wd_out := _sample_img_px(_water_img, bank_out.x, bank_out.y)
		if wd_in.g > 0.44 or wd_out.g > 0.44 or wd_in.r > 0.35 or wd_out.r > 0.35:
			continue
		if not _is_land(bank_in.x, bank_in.y) or not _is_land(bank_out.x, bank_out.y):
			continue

		var bank_a := _ground_y(bank_in.x, bank_in.y)
		var bank_b := _ground_y(bank_out.x, bank_out.y)
		var bank_y := lerpf(minf(bank_a, bank_b), maxf(bank_a, bank_b), 0.42)
		var br_w_sc := (0.95 if is_rail else clampf(width_sc * 2.30, 0.92, 1.08)) * bridge_width_scale
		var br_y_sc := clampf((0.46 if is_rail else 0.44) + rhw * 0.95, 0.44, 0.66) * bridge_height_scale
		var br_y := maxf(WATER_Y - 0.010, bank_y - 0.026)
		var br_deck_y := br_y + (0.112 if is_rail else 0.106) * br_y_sc
		var br_rot := atan2(br_dir.x, br_dir.y)
		var b_br := Basis(Vector3.UP, br_rot).scaled_local(Vector3(br_w_sc, br_y_sc, br_span))
		var br_pos := Vector3(cx, br_y, cz)
		buckets[bridge_bucket].append(Transform3D(b_br, br_pos))
		if br_pos.x < WRAP_EDGE_LO:
			buckets[bridge_bucket].append(Transform3D(b_br, br_pos + Vector3(MapCamera.BASE_W, 0.0, 0.0)))
		elif br_pos.x > WRAP_EDGE_HI:
			buckets[bridge_bucket].append(Transform3D(b_br, br_pos - Vector3(MapCamera.BASE_W, 0.0, 0.0)))
		var entry_2d := Vector2(cx, cz) - br_dir * half_deck
		var exit_2d := Vector2(cx, cz) + br_dir * half_deck
		var entry_3d := Vector3(entry_2d.x, _ground_y(entry_2d.x, entry_2d.y) + 0.005, entry_2d.y)
		var exit_3d := Vector3(exit_2d.x, _ground_y(exit_2d.x, exit_2d.y) + 0.005, exit_2d.y)
		var br_rec := {
			"pt": Vector2(cx, cz),
			"dir": br_dir,
			"span": br_span,
			"half_clear": half_deck * 1.04,
			"entry": entry_3d,
			"exit": exit_3d,
			"deck_y": br_deck_y,
			"is_rail": is_rail,
		}
		bridges_placed.append(br_rec)
		crossing_by_seg[rsi] = br_rec
		var br_ck := Vector2i(int(floorf(cx / 1.2)), int(floorf(cz / 1.2)))
		if not _placed_bridge_grid.has(br_ck):
			_placed_bridge_grid[br_ck] = []
		(_placed_bridge_grid[br_ck] as Array).append(br_rec)
		bridge_cool = 1
		emitted_segs += 1
		# Compact subtle trampled-earth apron right where dirt road meets both bridge ramps
		if not is_rail:
			var bh_rad := clampf(br_w_sc * 0.22, 0.13, 0.18)
			_push_road_node_pad(buckets, entry_2d.x, entry_2d.y, bh_rad, br_rot)
			_push_road_node_pad(buckets, exit_2d.x, exit_2d.y, bh_rad, br_rot)
		# Proportional downstream whitewater wake behind central river pier
		if buckets.has("fx_river_foam"):
			var foam_rot := atan2(rdir_v.x, rdir_v.y)
			var foam_w := clampf(rhw * 1.55, 0.10, 0.38)
			var foam_len := clampf(rhw * 2.6 + 0.14, 0.20, 0.58)
			var b_fm := Basis(Vector3.UP, foam_rot).scaled_local(Vector3(foam_w, 1.0, foam_len))
			var fm_pos := Vector3(cx, WATER_Y, cz)
			buckets["fx_river_foam"].append(Transform3D(b_fm, fm_pos))
			if fm_pos.x < WRAP_EDGE_LO:
				buckets["fx_river_foam"].append(Transform3D(b_fm, fm_pos + Vector3(MapCamera.BASE_W, 0.0, 0.0)))
			elif fm_pos.x > WRAP_EDGE_HI:
				buckets["fx_river_foam"].append(Transform3D(b_fm, fm_pos - Vector3(MapCamera.BASE_W, 0.0, 0.0)))

	# Pass 2: Emit continuous road/rail approach strips snapped cleanly head-on into each perpendicular bridge's entry & exit ramps!
	var cur_chain_start: Vector3 = rpts[0]
	var skip_next_anchor := false
	for rsi in range(rpts.size() - 1):
		var ra: Vector3 = cur_chain_start if skip_next_anchor else rpts[rsi]
		skip_next_anchor = false
		var rb: Vector3 = rpts[rsi + 1]
		# Phase 1 (Stage-0 evidence): rail embankments read as highways at close zoom;
		# narrow the placed rail strip globally (dirt roads narrow in-shader instead).
		var w_seg := width_sc * (0.72 if is_rail else 1.0)
		if not is_rail:
			var seg_last: int = rpts.size() - 2
			var end_flare := 1.18 if (rsi == 0 or rsi == seg_last) else (1.08 if (rsi == 1 or rsi == seg_last - 1) else 1.0)
			var organic_w := 0.88 + 0.24 * _hash_r(seed_v, rsi * 5 + 11)
			w_seg = width_sc * road_width_multiplier * end_flare * organic_w

		if crossing_by_seg.has(rsi):
			var br_r: Dictionary = crossing_by_seg[rsi]
			var br_c: Vector2 = br_r.pt
			var br_d: Vector2 = br_r.dir
			var entry_3d: Vector3 = br_r.entry
			var exit_3d: Vector3 = br_r.exit
			var deck_y_r: float = float(br_r.deck_y)
			# Approach curve into perpendicular bridge entrance (avoids sideways kinks!)
			if Vector2(ra.x, ra.z).distance_to(Vector2(entry_3d.x, entry_3d.z)) > 0.06:
				var lead_in_2d := Vector2(entry_3d.x, entry_3d.z) - br_d * minf(0.14, Vector2(ra.x, ra.z).distance_to(Vector2(entry_3d.x, entry_3d.z)) * 0.42)
				if Vector2(ra.x, ra.z).distance_to(lead_in_2d) > 0.10 and Vector2(ra.x, ra.z).distance_to(br_c) > float(br_r.half_clear) + 0.14:
					var lead_in_3d := Vector3(lead_in_2d.x, _ground_y(lead_in_2d.x, lead_in_2d.y) + 0.005, lead_in_2d.y)
					_emit_transport_strip(buckets, strip_bucket, ra, lead_in_3d, w_seg, height_sc)
					_emit_transport_strip(buckets, strip_bucket, lead_in_3d, entry_3d, w_seg, height_sc)
					if is_rail:
						train_pts.append(lead_in_3d)
					emitted_segs += 2
				else:
					_emit_transport_strip(buckets, strip_bucket, ra, entry_3d, w_seg, height_sc)
					emitted_segs += 1
			if is_rail:
				train_pts.append(Vector3(entry_3d.x, deck_y_r, entry_3d.z))
				train_pts.append(Vector3(br_c.x, deck_y_r, br_c.y))
				train_pts.append(Vector3(exit_3d.x, deck_y_r, exit_3d.z))
			# Exit cleanly from the far bridgehead onto rb (or carry exit_3d forward if rb is too close to the bridge!)
			if Vector2(rb.x, rb.z).distance_to(br_c) < float(br_r.half_clear) + 0.08 and rsi + 1 < rpts.size() - 1:
				cur_chain_start = exit_3d
				skip_next_anchor = true
			else:
				if Vector2(exit_3d.x, exit_3d.z).distance_to(Vector2(rb.x, rb.z)) > 0.06:
					var lead_out_2d := Vector2(exit_3d.x, exit_3d.z) + br_d * minf(0.14, Vector2(exit_3d.x, exit_3d.z).distance_to(Vector2(rb.x, rb.z)) * 0.42)
					if Vector2(rb.x, rb.z).distance_to(lead_out_2d) > 0.10 and Vector2(rb.x, rb.z).distance_to(br_c) > float(br_r.half_clear) + 0.14:
						var lead_out_3d := Vector3(lead_out_2d.x, _ground_y(lead_out_2d.x, lead_out_2d.y) + 0.005, lead_out_2d.y)
						_emit_transport_strip(buckets, strip_bucket, exit_3d, lead_out_3d, w_seg, height_sc)
						_emit_transport_strip(buckets, strip_bucket, lead_out_3d, rb, w_seg, height_sc)
						if is_rail:
							train_pts.append(lead_out_3d)
						emitted_segs += 2
					else:
						_emit_transport_strip(buckets, strip_bucket, exit_3d, rb, w_seg, height_sc)
						emitted_segs += 1
				if is_rail:
					train_pts.append(rb)
		else:
			# If the NEXT segment crosses a bridge and rb falls inside that bridge's clearance, snap rb straight to its bridgehead!
			if crossing_by_seg.has(rsi + 1):
				var nxt_br: Dictionary = crossing_by_seg[rsi + 1]
				if Vector2(rb.x, rb.z).distance_to(nxt_br.pt as Vector2) < float(nxt_br.half_clear) + 0.08:
					rb = nxt_br.entry
			var rm := (ra + rb) * 0.5
			var inside_br := false
			for prev_br in bridges_placed:
				if (prev_br.pt as Vector2).distance_to(Vector2(rm.x, rm.z)) < float(prev_br.half_clear) * 0.88:
					inside_br = true
					break
			if not inside_br and ra.distance_to(rb) >= 0.04:
				_emit_transport_strip(buckets, strip_bucket, ra, rb, w_seg, height_sc)
				emitted_segs += 1
				if not is_rail:
					_register_road_segment_and_crossroads(buckets, ra, rb)
			if is_rail:
				train_pts.append(rb)
	if is_rail and train_pts.size() >= 2:
		out_train_routes.append({"pts": train_pts, "phase": seed_v})
	return emitted_segs > 0


func _append_wrapped_pt(arr: Array[Vector3], x: float, y: float, z: float) -> void:
	arr.append(Vector3(x, y, z))
	if x < WRAP_EDGE_LO:
		arr.append(Vector3(x + MapCamera.BASE_W, y, z))
	if x > WRAP_EDGE_HI:
		arr.append(Vector3(x - MapCamera.BASE_W, y, z))


func _append_wrapped_windmill(arr: Array[Dictionary], x: float, y: float, z: float, sc: float, rot: float, phase: float) -> void:
	arr.append({"pos": Vector3(x, y, z), "sc": sc, "rot": rot, "phase": phase})
	if x < WRAP_EDGE_LO:
		arr.append({"pos": Vector3(x + MapCamera.BASE_W, y, z), "sc": sc, "rot": rot, "phase": phase})
	if x > WRAP_EDGE_HI:
		arr.append({"pos": Vector3(x - MapCamera.BASE_W, y, z), "sc": sc, "rot": rot, "phase": phase})


func mm_total_count(key: String) -> int:
	# 总实例数 = 根 MultiMesh + 所有空间分块代理（大型静态 MM 的数据在分块里，根缓冲已清零）
	var n := 0
	var root: MultiMeshInstance3D = _mm_nodes.get(key)
	if root != null and root.multimesh != null:
		n += root.multimesh.instance_count
	for cmmi in _mm_chunks.get(key, []):
		if is_instance_valid(cmmi) and cmmi.multimesh != null:
			n += cmmi.multimesh.instance_count
	return n


func _upload_static_mm(key: String, list: Array[Transform3D]) -> void:
	var mmi: MultiMeshInstance3D = _mm_nodes.get(key)
	if mmi == null:
		return
	var list_sig := str(list.hash())
	if str(_mm_list_sigs.get(key, "")) == list_sig:
		return
	# Clear any existing spatial chunks for this key
	var old_chunks: Array = _mm_chunks.get(key, [])
	for cmmi in old_chunks:
		if is_instance_valid(cmmi):
			cmmi.queue_free()
	_mm_chunks.erase(key)

	var mm := mmi.multimesh
	# Spatially chunk heavy static MultiMeshes into 64u x 64u world tiles so Godot's BVH frustum & shadow cullers
	# drop ~97% of off-screen planet triangles at closeup (cuts 25M -> ~0.4M active tris for >90 FPS Forward+!)
	if list.size() > 160 and _vp != null:
		mmi.visible = false
		# 分块代理持有全部实例：root 缓冲清零以释放重复预留的显存。
		mm.instance_count = 0
		mm.visible_instance_count = 0
		var buckets: Dictionary = {}
		for t: Transform3D in list:
			var cx: int = int(floorf(t.origin.x / PROP_CHUNK_SIZE))
			var cz: int = int(floorf(t.origin.z / PROP_CHUNK_SIZE))
			var bk := Vector2i(cx, cz)
			if not buckets.has(bk):
				buckets[bk] = []
			(buckets[bk] as Array).append(t)
		var is_foliage := key in ["prop_pine", "prop_broadleaf", "prop_palm"]
		var new_chunks: Array = []
		for bk in buckets:
			var arr: Array = buckets[bk]
			var cmmi := MultiMeshInstance3D.new()
			cmmi.name = "MM_%s_%d_%d" % [key, bk.x, bk.y]
			var cmm := MultiMesh.new()
			cmm.transform_format = MultiMesh.TRANSFORM_3D
			cmm.mesh = mm.mesh
			cmm.instance_count = arr.size()
			var mn := Vector3(INF, INF, INF)
			var mx := Vector3(-INF, -INF, -INF)
			for i in range(arr.size()):
				var tf: Transform3D = arr[i]
				cmm.set_instance_transform(i, tf)
				var p := tf.origin
				mn = Vector3(minf(mn.x, p.x), minf(mn.y, p.y), minf(mn.z, p.z))
				mx = Vector3(maxf(mx.x, p.x), maxf(mx.y, p.y), maxf(mx.z, p.z))
			cmmi.multimesh = cmm
			cmmi.material_override = mmi.material_override
			cmmi.cast_shadow = mmi.cast_shadow
			cmmi.custom_aabb = AABB(mn - Vector3(2.5, 1.5, 2.5), (mx - mn) + Vector3(5.0, 5.0, 5.0))
			if is_foliage:
				cmmi.visibility_range_end = 104.0
				cmmi.visibility_range_end_margin = 6.0
				cmmi.visible = _forests_3d_vis
			elif mmi.visibility_range_end > 0.0:
				cmmi.visibility_range_end = mmi.visibility_range_end
				cmmi.visibility_range_end_margin = mmi.visibility_range_end_margin
			_vp.add_child(cmmi)
			new_chunks.append(cmmi)
		_mm_chunks[key] = new_chunks
		_mm_list_sigs[key] = list_sig
		return

	mmi.visible = true
	mm.visible_instance_count = -1
	mm.instance_count = list.size()
	for i in range(list.size()):
		mm.set_instance_transform(i, list[i])
	_mm_list_sigs[key] = list_sig


func _rebuild_ship_routes() -> void:
	_ship_routes.clear()
	for idx in range(MapDecorations.SEA_EDGES.size()):
		var edge: Array = MapDecorations.SEA_EDGES[idx]
		var ga: Vector2 = MapDecorations.SEA_NODES.get(edge[0], Vector2.ZERO)
		var gb: Vector2 = MapDecorations.SEA_NODES.get(edge[1], Vector2.ZERO)
		if absf(ga.x - gb.x) > 160.0:
			continue
		var pa := MapCamera.geo_to_base(ga)
		var pb := MapCamera.geo_to_base(gb)
		var wa := Vector3(pa.x, WATER_Y + 0.035, pa.y)
		var wb := Vector3(pb.x, WATER_Y + 0.035, pb.y)
		_ship_routes.append({"a": wa, "b": wb, "phase": float(idx) * 0.13})


# --- Draped 3D Vector Borders ---
func _build_border_topology(layers) -> void:
	DioramaBorders._build_border_topology(self, layers)


static func _smooth_chain(pts: PackedVector2Array, closed: bool) -> PackedVector2Array:
	return DioramaBorders._smooth_chain(pts, closed)


func _rebuild_ownership_borders(sim, layers) -> void:
	DioramaBorders._rebuild_ownership_borders(self, sim, layers)


static func _chain_segs_to_polylines(segs: PackedVector2Array) -> Array:
	return DioramaBorders._chain_segs_to_polylines(segs)


func _rebuild_highlight_border(layers, selected_id: String, hover_id: String, topo_rev: int = 0, selected_country: String = "", hover_country: String = "", col_sig: String = "") -> void:
	DioramaBorders._rebuild_highlight_border(self, layers, selected_id, hover_id, topo_rev, selected_country, hover_country, col_sig)


func sync(camera: MapCamera, zoom: float, pan: Vector2, vw: float, vh: float, sim, layers, layer_mode: String = "political", selected_id: String = "", hover_id: String = "", selected_country: String = "", hover_country: String = "") -> void:
	if _vp == null or _diorama_rect == null:
		return
	var layers_changed: bool = layers != _last_layers
	_last_layers = layers
	# sim/layers 实例更换（开新游戏/读档）时清空几何缓存签名：仅按区域数做 key 的
	# 缓存会把上一局的分割期边界链带到新一局。sim 可能为 null（测试/地图查看态）。
	var cur_sim_id: int = sim.get_instance_id() if sim != null else 0
	if layers_changed or _last_sim_id != cur_sim_id:
		_last_sim_id = cur_sim_id
		_border_topo_sig = ""
		_border_own_sig = ""
		_props_sig = ""
		_pol_sig = ""
		_hl_tex_sig = ""
		_border_hl_sig = ""
		_units_sig = ""
		_did_3d_prewarm = false
		_last_prewarm_layer_mode = ""
		_last_live_3d_layer_mode = ""
		_last_warm_pan = Vector2(-99999.0, -99999.0)
	_fade = clampf((zoom - zoom_start) / maxf(0.01, zoom_full - zoom_start), 0.0, 1.0)
	_active = _fade > 0.01

	if _mask_pending:
		_try_bake_relief_from_vp()

	if not _active:
		_cam_active_frames = 0
		var cur_frame: int = Engine.get_process_frames()
		var warming_now: bool = (_prewarm_end_frame >= 0 and cur_frame <= _prewarm_end_frame)
		if not warming_now:
			_diorama_rect.visible = false
		if _relief_ready and sim != null and layers != null:
			var cur_bx: float = MapCamera.CENTER.x - pan.x / maxf(zoom, 0.1)
			var cur_bz: float = MapCamera.CENTER.y - pan.y / maxf(zoom, 0.1)
			var cur_target_v2 := Vector2(cur_bx, cur_bz) if (is_finite(cur_bx) and is_finite(cur_bz)) else Vector2(462.0, 326.0)
			var layer_switched: bool = _did_3d_prewarm and (layer_mode != _last_prewarm_layer_mode)
			if _did_3d_prewarm and not layer_switched:
				if not warming_now:
					var target_sz_idle := Vector2i(maxi(64, int(round(vw))), maxi(64, int(round(vh))))
					if _vp.size != target_sz_idle:
						_vp.size = target_sz_idle
					_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
				return
			var fast_p2d := "%d|%d|%s|%d" % [int(sim.world_state_rev), int(sim.topology_rev), str(_relief_ready), sim.get_instance_id()]
			var was_prewarmed := _did_3d_prewarm
			_did_3d_prewarm = true
			_last_prewarm_layer_mode = layer_mode
			if not was_prewarmed:
				_props_fast_key = fast_p2d
				var psig_pw := _static_world_signature(layers, sim)
				if psig_pw != _props_sig:
					_props_sig = psig_pw
					_rebuild_static_world(layers, sim)
				_rebuild_ownership_borders(sim, layers)
				_update_political_tex(sim, layers, layer_mode)
				_last_live_3d_layer_mode = layer_mode
				_prewarm_end_frame = cur_frame + 2
			else:
				if layer_switched:
					_update_political_tex(sim, layers, layer_mode)
					_last_live_3d_layer_mode = layer_mode
				_prewarm_end_frame = cur_frame
			_prewarm_frame = cur_frame
			_last_warm_target = cur_target_v2
			_last_warm_pan = pan
			_vp.size = Vector2i(maxi(64, int(round(vw))), maxi(64, int(round(vh))))
			# Point prewarm camera at active region with FX/clouds/shadows active so Forward+ compiles & uploads all 3D pipelines before zoom-in!
			var pw_target := Vector3(cur_target_v2.x, 0.0, cur_target_v2.y)
			var pw_cam := pw_target + Vector3(0.0, 48.0, 36.0)
			_last_target = pw_target
			_last_vis_h = 56.0
			_last_zoom = 12.0
			_cam.near = 0.5
			_cam.far = 2200.0
			if _cam.is_inside_tree():
				_cam.position = pw_cam
				_cam.look_at(pw_target, Vector3.UP)
			else:
				_cam.look_at_from_position(pw_cam, pw_target, Vector3.UP)
			if _terrain_inner != null:
				_terrain_inner.visible = true
				_terrain_inner.scale = Vector3(96.0, 1.0, 72.0)
				_terrain_inner.position = pw_target
			if _terrain_core != null:
				_terrain_core.scale = Vector3(220.0, 1.0, 150.0)
				_terrain_core.position = pw_target
			if _ocean_water != null:
				_ocean_water.scale = Vector3(260.0, 1.0, 190.0)
				_ocean_water.position = Vector3(pw_target.x, WATER_Y, pw_target.z)
			for m_pw in [_terrain_inner_mat, _terrain_core_mat, _terrain_skirt_mat]:
				if m_pw != null:
					m_pw.set_shader_parameter("core_bounds", Vector4(pw_target.x - 110.0, pw_target.z - 75.0, pw_target.x + 110.0, pw_target.z + 75.0))
					m_pw.set_shader_parameter("inner_bounds", Vector4(pw_target.x - 48.0, pw_target.z - 36.0, pw_target.x + 48.0, pw_target.z + 36.0))
					m_pw.set_shader_parameter("cam_world_pos", pw_cam)
					m_pw.set_shader_parameter("zoom_level", 12.0)
					m_pw.set_shader_parameter("grid_step_world", 0.35)
			if _water_mat != null:
				_water_mat.set_shader_parameter("cam_world_pos", pw_cam)
				_water_mat.set_shader_parameter("zoom_level", 12.0)
				_water_mat.set_shader_parameter("water_level", WATER_Y)
			for rmat_pw: ShaderMaterial in [_mat_road, _mat_road_node]:
				if rmat_pw != null:
					rmat_pw.set_shader_parameter("cam_world_pos", pw_cam)
					rmat_pw.set_shader_parameter("grid_step_world", 0.35)
					rmat_pw.set_shader_parameter("water_level", WATER_Y)
			if _mat_river_foam != null:
				_mat_river_foam.set_shader_parameter("cam_world_pos", pw_cam)
				_mat_river_foam.set_shader_parameter("grid_step_world", 0.5)
				_mat_river_foam.set_shader_parameter("water_level", WATER_Y)
			if _river_mat != null:
				_river_mat.set_shader_parameter("max_relief_h", MAX_RELIEF_H)
				_river_mat.set_shader_parameter("zoom_level", 12.0)
				_river_mat.set_shader_parameter("grid_step_world", 0.5)
				_river_mat.set_shader_parameter("cam_world_pos", pw_cam)
			if _mat_prop is ShaderMaterial:
				(_mat_prop as ShaderMaterial).set_shader_parameter("cam_world_pos", pw_cam)
			if _mat_foliage != null:
				_mat_foliage.set_shader_parameter("cam_world_pos", pw_cam)
			if _mat_foliage_lod1 != null:
				_mat_foliage_lod1.set_shader_parameter("cam_world_pos", pw_cam)
			for bmat_pw in [_border_intl_mat, _border_hl_mat, _border_front_mat]:
				if bmat_pw != null:
					bmat_pw.set_shader_parameter("zoom_level", 12.0)
					bmat_pw.set_shader_parameter("grid_step_world", 0.5)
			if _is_forward_plus and _env != null:
				_env.ssao_intensity = 1.2
			_update_hl_tex(layers, "", "", int(sim.topology_rev), "", "")
			_rebuild_highlight_border(layers, "", "", int(sim.topology_rev), "", "")
			if _mat_cloud != null:
				_mat_cloud.set_shader_parameter("cloud_alpha", 0.25)
			if _mat_coastal_fx != null:
				_mat_coastal_fx.set_shader_parameter("fx_opacity", 0.85)
			for cfk_pw in ["fx_cloud", "fx_surf_wave", "fx_sea_spray", "fx_water_sparkle", "fx_ship_wake", "fx_seagull"]:
				var cmmi_pw: MultiMeshInstance3D = _mm_nodes.get(cfk_pw)
				if cmmi_pw != null:
					cmmi_pw.visible = true
			_step_windmills()
			_step_ships()
			_step_trains()
			_step_smoke()
			_step_coastal_fx()
			_step_clouds()
			_diorama_rect.visible = true
			if _mat_post != null:
				_diorama_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
				_mat_post.set_shader_parameter("fade_alpha", 0.0001)
			else:
				_diorama_rect.modulate = Color(1.0, 1.0, 1.0, 0.0001)
			_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if not was_prewarmed else SubViewport.UPDATE_ONCE
			return
		if warming_now:
			return
		var target_sz_idle := Vector2i(maxi(64, int(round(vw))), maxi(64, int(round(vh))))
		if _vp.size != target_sz_idle:
			_vp.size = target_sz_idle
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return

	_diorama_rect.visible = true
	if _mat_post != null:
		_diorama_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_mat_post.set_shader_parameter("fade_alpha", _fade)
		# On Forward+ use real depth-aware hardware optical DOF (CameraAttributesPractical); fallback to software tilt-shift on GL Compatibility
		_mat_post.set_shader_parameter("tilt_shift", 0.0 if _is_forward_plus else clampf((zoom - 16.0) / 30.0, 0.0, 1.0))
	else:
		_diorama_rect.modulate = Color(1.0, 1.0, 1.0, _fade)
	var lhg_sync_sig: String = str(layers.lens_hover_sig) if (layers != null and layers.get("lens_hover_sig") != null) else ""
	var cur_sync_sig := "%.5f|%.3f|%.3f|%.1f|%.1f|%s|%s|%s|%s|%s|%s" % [zoom, pan.x, pan.y, vw, vh, layer_mode, selected_id, hover_id, selected_country, hover_country, lhg_sync_sig]
	if cur_sync_sig != _last_sync_sig or _mask_pending:
		_last_sync_sig = cur_sync_sig
		_cam_active_frames = 2
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif _vp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

	var target_sz := Vector2i(maxi(64, int(round(vw))), maxi(64, int(round(vh))))
	if _vp.size != target_sz:
		_vp.size = target_sz
	# Phase-3 quality tiers: render scale applied every frame (previously only on resize,
	# so it never engaged at <=1650000px). High tier keeps native res; large displays get
	# a gentler fill-rate cap (floor 0.60 instead of 0.76) so 4K stays fluid.
	var tier_scale: float = [0.70, 0.85, 1.0][clampi(quality_tier, 0, 2)]
	var px_cnt := float(target_sz.x * target_sz.y)
	var disp_cap: float = clampf(sqrt(1900000.0 / maxf(px_cnt, 1.0)), 0.60, 1.0) if px_cnt > 1900000.0 else 1.0
	var want_scale: float = tier_scale * disp_cap
	if not is_equal_approx(_vp.scaling_3d_scale, want_scale):
		_vp.scaling_3d_scale = want_scale
	var target_rect_sz := Vector2(maxf(64.0, vw), maxf(64.0, vh))
	if _diorama_rect.position != Vector2.ZERO:
		_diorama_rect.position = Vector2.ZERO
	if _diorama_rect.size.distance_squared_to(target_rect_sz) > 0.25:
		_diorama_rect.size = target_rect_sz

	# Compute true isotropic perspective camera with progressive zoom-driven pitch
	var target_bx: float = MapCamera.CENTER.x - pan.x / zoom
	var target_bz: float = MapCamera.CENTER.y - pan.y / zoom
	var tilt_off: float = camera.tilt_offset_deg if camera != null else 0.0
	var pitch_deg := MapCamera.pitch_deg_for_zoom(zoom, tilt_off)
	var pitch_rad := deg_to_rad(pitch_deg)
	# Zoom-widened perspective FOV (35° strategic -> 47° street-level): fov_deg_for_zoom is
	# fed into cam_dist below as well as _cam.fov, so focus-point coverage/hit-testing maths
	# in screen_to_base (project_ray_*) stay consistent while closeups gain parallax.
	var cam_fov_deg := MapCamera.fov_deg_for_zoom(zoom)
	_cam.fov = cam_fov_deg
	var half_fov := deg_to_rad(cam_fov_deg * 0.5)
	var vis_h := vh / maxf(zoom, 0.1)
	_last_vis_h = vis_h
	var cam_dist := (vis_h * 0.5) / tan(half_fov)

	# Anchor target on sea-level datum cleanly (no rollercoaster terrain bounce during drag),
	# rising gently over wide plateau averages only at ultra-close street zoom.
	var plateau_blend: float = clampf((70.0 - cam_dist) / 42.0, 0.0, 1.0)
	plateau_blend = plateau_blend * plateau_blend * (3.0 - 2.0 * plateau_blend)
	var datum_y: float = _macro_ground_y(target_bx, target_bz) * plateau_blend if plateau_blend > 0.001 else 0.0
	var target := Vector3(target_bx, datum_y, target_bz)

	var cam_offset := Vector3(0.0, sin(pitch_rad) * cam_dist, cos(pitch_rad) * cam_dist)
	var cam_pos := target + cam_offset
	var cam_ground: float = _ground_y(cam_pos.x, cam_pos.z)
	var min_cam_y: float = cam_ground + maxf(0.48, cam_dist * 0.14)
	if cam_pos.y < min_cam_y:
		var safety_lift := min_cam_y - cam_pos.y
		cam_pos.y += safety_lift
		target.y += safety_lift
	_last_target = target

	_cam.near = clampf(cam_dist * 0.022, 0.04, 25.0)
	_cam.far = maxf(cam_dist * 9.0, 2200.0)
	if _cam.is_inside_tree():
		_cam.position = cam_pos
		_cam.look_at(target, Vector3.UP)
	else:
		_cam.look_at_from_position(cam_pos, target, Vector3.UP)

	# Forward+ hardware depth-aware optical DOF & dynamic depth aerial fog
	if _is_forward_plus:
		if _cam_attr != null:
			# Miniature/diorama cue: far-edge DOF now starts at deep-closeup zooms instead of
			# only past 52x, so oblique vistas get a soft horizon while the focus ground stays sharp.
			var dof_t := clampf((zoom - 20.0) / 55.0, 0.0, 1.0)
			var use_dof := dof_t > 0.005
			_cam_attr.dof_blur_far_enabled = use_dof
			_cam_attr.dof_blur_near_enabled = false
			if use_dof:
				_cam_attr.dof_blur_far_distance = cam_dist * 1.85
				_cam_attr.dof_blur_far_transition = maxf(cam_dist * 1.05, 16.0)
				_cam_attr.dof_blur_amount = dof_t * 0.011
			else:
				_cam_attr.dof_blur_amount = 0.0
		if _env != null:
			_env.ssao_radius = clampf(cam_dist * 0.012, 0.20, 0.95)
			var ssao_on: bool = zoom >= 12.0 and quality_tier >= 1
			_env.ssao_enabled = ssao_on
			_env.ssao_intensity = lerpf(0.0, 1.24, smoothstep(12.0, 22.0, zoom)) if ssao_on else 0.0
	if _env != null:
		# Close zooms need deeper shadow sides for form: bleed ambient fill down ~26% once
		# the 3D props/relief dominate, instead of the flat 0.72 fill washing out snow & slopes.
		var amb_base: float = ambient_light_energy if _is_forward_plus else (ambient_light_energy * 0.92)
		_env.ambient_light_energy = amb_base * lerpf(1.0, 0.74, smoothstep(10.0, 30.0, zoom))
		_env.fog_enabled = aerial_fog_enabled
		if aerial_fog_enabled:
			_env.fog_mode = Environment.FOG_MODE_DEPTH
			_env.fog_light_color = aerial_fog_color
			_env.fog_density = aerial_fog_density
			_env.fog_depth_begin = clampf(cam_dist * aerial_fog_begin_scale, 14.0, 420.0)
			_env.fog_depth_end = clampf(cam_dist * aerial_fog_end_scale, 56.0, 1650.0)

	# Zoom-dynamic 2-split Cascaded Shadow Maps: crisp oblique shadows on houses, landmarks & close-up trees at ~2x shadow throughput!
	if _light != null:
		var use_csm: bool = zoom >= 9.0 and quality_tier >= 1
		_light.shadow_enabled = use_csm
		if use_csm:
			_light.directional_shadow_max_distance = clampf(cam_dist * shadow_max_distance_scale * (0.72 if _is_forward_plus else 1.15), 11.0, 64.0)
			# Godot 4 PSSM shadow_bias / shadow_normal_bias are in shadow-map texel units (eliminates flat-delta cascade-0 moire stripes while keeping solid grounded shadows!)
			_light.shadow_bias = clampf(0.036 + cam_dist * 0.00042, 0.038, 0.085)
			# Lower floor than before (1.10): at close range the shadow texels are tiny, so a
			# smaller normal bias keeps small trees/buildings grounded instead of floating.
			_light.shadow_normal_bias = clampf(0.55 + cam_dist * 0.012, 0.65, 1.85)
		# Enable crisp solid shadows on houses, trees, rocks & bridges at ALL close/medium town zooms (zoom >= detail_shadow_zoom_threshold)!
		var want_detail_sh: bool = zoom >= detail_shadow_zoom_threshold and quality_tier >= 1
		if want_detail_sh != _detail_shadows_on:
			_detail_shadows_on = want_detail_sh
			var sh_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if want_detail_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for dk in [
				"prop_pine", "prop_broadleaf", "prop_palm", "prop_alpine_crag", "prop_cliff_slab", "prop_hill_boulder", "prop_coastal_rock",
				"city_block_west", "city_block_west_terraced", "city_civic_west", "city_estate_west",
				"city_block_asian", "city_block_asian_market", "city_civic_asian", "city_estate_asian",
				"city_block_mena", "city_block_mena_bazaar", "city_civic_mena", "city_estate_mena",
				"city_warehouse", "prop_city_wall", "infra_road_bridge"
			]:
				var dchunks: Array = _mm_chunks.get(dk, [])
				for cmmi in dchunks:
					if is_instance_valid(cmmi):
						(cmmi as GeometryInstance3D).cast_shadow = sh_mode
		# Two-tier Victoria 3 forest visibility:
		# - LOD1 opaque mid-ground miniature groves activate smoothly right at 3D takeover (zoom >= 4.2, shader fades in 295..185u) -> ZERO bald mid-ground!
		# - LOD0 detailed alpha-cutout botanical trees activate silently at zoom >= 12.5 (cam_d > 105u > 89u fade end) and seamlessly overlap LOD1 across 44..82u!
		var want_forests_lod1: bool = zoom >= 4.2
		if want_forests_lod1 != _forests_lod1_vis:
			_forests_lod1_vis = want_forests_lod1
			for fk1 in ["prop_pine_lod1", "prop_broadleaf_lod1", "prop_palm_lod1"]:
				var f1chunks: Array = _mm_chunks.get(fk1, [])
				for cmmi in f1chunks:
					if is_instance_valid(cmmi):
						(cmmi as Node3D).visible = want_forests_lod1
		# Low tier delays LOD0 alpha-cutout forests to 24x (LOD1 groves still cover from 4.2x).
		var want_forests_3d: bool = zoom >= (24.0 if quality_tier == 0 else 12.5)
		if want_forests_3d != _forests_3d_vis:
			_forests_3d_vis = want_forests_3d
			for fk in ["prop_pine", "prop_broadleaf", "prop_palm"]:
				var fchunks: Array = _mm_chunks.get(fk, [])
				for cmmi in fchunks:
					if is_instance_valid(cmmi):
						(cmmi as Node3D).visible = want_forests_3d

	# Move & snap 2-Tier Nested High-Density Terrain Clipmap (TerrainInner + TerrainCore + TerrainSkirt)
	# 网格尺寸所用 zoom 量化到倍频带：带内顶点网格世界锁定，避免放大时 relief 游动/波动；
	# 相机与着色器渐变仍用真实 zoom，仅网格重缩放在带边界发生。
	var aspect := vw / maxf(vh, 1.0)
	var mesh_zoom: float = maxf(1.0, pow(2.0, floor(log(maxf(zoom, 1.0)) / log(2.0) * 2.0) / 2.0))
	var mesh_vis_h: float = vh / mesh_zoom
	var mesh_pitch_rad := deg_to_rad(MapCamera.pitch_deg_for_zoom(mesh_zoom, 0.0))
	var mesh_cam_dist := (mesh_vis_h * 0.5) / tan(half_fov)
	var mesh_cam_y := sin(mesh_pitch_rad) * mesh_cam_dist
	var mesh_cam_dz := cos(mesh_pitch_rad) * mesh_cam_dist
	var far_z_reach := clampf(mesh_cam_y / tan(maxf(mesh_pitch_rad - half_fov, deg_to_rad(8.5))) - mesh_cam_dz, mesh_vis_h * 1.4, 460.0)
	var near_z_reach := clampf(mesh_cam_dz - mesh_cam_y / tan(minf(mesh_pitch_rad + half_fov, deg_to_rad(84.0))), mesh_vis_h * 0.8, 220.0)
	var core_w: float = clampf(mesh_vis_h * aspect * 3.10, 24.0, 1580.0)
	var core_d: float = clampf((far_z_reach + near_z_reach) * 1.32, 36.0, 820.0)
	var step_x := core_w / float(CORE_SUB_W + 1)
	var step_z := core_d / float(CORE_SUB_D + 1)
	var skirt_step_x := (MapCamera.BASE_W * 2.4) / float(SKIRT_SUB_W + 1)
	var smooth_pitch_rad := deg_to_rad(MapCamera.pitch_deg_for_zoom(zoom, 0.0))
	var smooth_cam_y := sin(smooth_pitch_rad) * cam_dist
	var smooth_cam_dz := cos(smooth_pitch_rad) * cam_dist
	var smooth_far_z := clampf(smooth_cam_y / tan(maxf(smooth_pitch_rad - half_fov, deg_to_rad(8.5))) - smooth_cam_dz, vis_h * 1.4, 460.0)
	var smooth_near_z := clampf(smooth_cam_dz - smooth_cam_y / tan(minf(smooth_pitch_rad + half_fov, deg_to_rad(84.0))), vis_h * 0.8, 220.0)
	var smooth_core_w := clampf(vis_h * aspect * 3.10, 24.0, 1580.0)
	var smooth_core_d := clampf((smooth_far_z + smooth_near_z) * 1.32, 36.0, 820.0)
	var smooth_grid_step := maxf(smooth_core_w / float(CORE_SUB_W + 1), smooth_core_d / float(CORE_SUB_D + 1))
	var north_bias := clampf((far_z_reach - near_z_reach) * 0.52, 0.0, core_d * 0.36)
	var raw_cx := target.x
	var raw_cz := clampf(target.z - north_bias, MapCamera.BASE_Y - 120.0, MapCamera.BASE_Y + MapCamera.BASE_H + 120.0)
	var snap_cx := roundf(raw_cx / step_x) * step_x
	var snap_cz := roundf(raw_cz / step_z) * step_z
	var skirt_snap_x := roundf(raw_cx / skirt_step_x) * skirt_step_x

	# Ultra-dense Inner Clipmap Ring tightly covering near-to-mid focus area at zoom >= 8.0
	var use_inner := zoom >= 8.0
	var inner_far_z := clampf(far_z_reach * 0.58, mesh_vis_h * 0.95, 195.0)
	var inner_near_z := clampf(near_z_reach * 1.05, mesh_vis_h * 0.72, 130.0)
	var inner_w: float = clampf(mesh_vis_h * aspect * 1.48, 12.0, 360.0)
	var inner_d: float = clampf((inner_far_z + inner_near_z) * 1.18, 16.0, 240.0)
	var inner_step_x := inner_w / float(INNER_SUB_W + 1)
	var inner_step_z := inner_d / float(INNER_SUB_D + 1)
	var inner_grid_step := maxf(inner_step_x, inner_step_z)
	var inner_north_bias := clampf((inner_far_z - inner_near_z) * 0.44, 0.0, inner_d * 0.30)
	var inner_raw_cz := clampf(target.z - inner_north_bias, MapCamera.BASE_Y - 80.0, MapCamera.BASE_Y + MapCamera.BASE_H + 80.0)
	var inner_snap_cx := roundf(raw_cx / inner_step_x) * inner_step_x
	var inner_snap_cz := roundf(inner_raw_cz / inner_step_z) * inner_step_z
	var ibounds := Vector4(inner_snap_cx - inner_w * 0.5, inner_snap_cz - inner_d * 0.5, inner_snap_cx + inner_w * 0.5, inner_snap_cz + inner_d * 0.5) if use_inner else Vector4(99999.0, 99999.0, -99999.0, -99999.0)
	var effective_grid_step := minf(smooth_grid_step, inner_grid_step) if use_inner else smooth_grid_step

	if _inner_plane != null and _terrain_inner != null:
		_terrain_inner.visible = use_inner
		if use_inner:
			_terrain_inner.scale = Vector3(inner_w, 1.0, inner_d)
			_terrain_inner.position = Vector3(inner_snap_cx, 0.0, inner_snap_cz)
	if _core_plane != null and _terrain_core != null:
		_terrain_core.scale = Vector3(core_w, 1.0, core_d)
		_terrain_core.position = Vector3(snap_cx, 0.0, snap_cz)
		_terrain_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if use_inner else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _terrain_skirt != null:
		_terrain_skirt.visible = zoom < 14.0
		_terrain_skirt.position = Vector3(skirt_snap_x, 0.0, MapCamera.BASE_Y + MapCamera.BASE_H * 0.5)
	if _ocean_water != null:
		if zoom < 14.0:
			_ocean_water.scale = Vector3(MapCamera.BASE_W * 2.4, 1.0, MapCamera.BASE_H * 1.15)
			_ocean_water.position = Vector3(skirt_snap_x, WATER_Y, MapCamera.BASE_Y + MapCamera.BASE_H * 0.5)
		else:
			_ocean_water.scale = Vector3(core_w * 1.04, 1.0, core_d * 1.04)
			_ocean_water.position = Vector3(snap_cx, WATER_Y, snap_cz)
	if _lake_water != null:
		_lake_water.visible = use_inner
		if use_inner:
			_lake_water.scale = Vector3(inner_w, 1.0, inner_d)
			_lake_water.position = Vector3(inner_snap_cx, 0.0, inner_snap_cz)

	var cold := float(sim.cold_level()) if (sim != null and sim.has_method("cold_level")) else 0.0
	var season_winter: float = cos((fmod(float(sim.week), 52.0) / 52.0) * TAU) if sim != null else 0.0
	var cbounds := Vector4(snap_cx - core_w * 0.5, snap_cz - core_d * 0.5, snap_cx + core_w * 0.5, snap_cz + core_d * 0.5)
	if not is_panning or _pol_sig == "":
		_update_political_tex(sim, layers, layer_mode)
		_update_hl_tex(layers, selected_id, hover_id, int(sim.topology_rev) if sim != null else 0, selected_country, hover_country, sim)
	var lm_need_w := clampf(vis_h * aspect * 1.38, 4.0, 260.0)
	var lm_need_near := clampf(smooth_near_z * 1.12, vis_h * 0.72, 160.0)
	var lm_need_far := clampf(smooth_far_z * 0.85, vis_h * 1.10, 240.0)
	_update_local_masks(sim, layers, layer_mode, zoom, target, target.x - lm_need_w * 0.5, target.z - lm_need_far, target.x + lm_need_w * 0.5, target.z + lm_need_near)

	var has_lhg: bool = layers != null and (layers.get("lens_hover_group") is Dictionary) and not (layers.lens_hover_group as Dictionary).is_empty()
	var has_hl_f := 1.0 if (not selected_id.is_empty() or not hover_id.is_empty() or not selected_country.is_empty() or not hover_country.is_empty() or has_lhg) else 0.0
	var local_m_f := 1.0 if _local_mask_active else 0.0
	var uniform_sig := "%.3f|%.3f|%.4f|%.2f,%.2f,%.2f|%.1f,%.1f,%.1f,%.1f|%.1f,%.1f,%.1f,%.1f|%.2f,%.2f,%.2f,%.2f,%.0f|%.3f|%s|%.0f|%.2f" % [
		cold, season_winter, zoom, cam_pos.x, cam_pos.y, cam_pos.z, cbounds.x, cbounds.y, cbounds.z, cbounds.w, ibounds.x, ibounds.y, ibounds.z, ibounds.w, _local_mask_bounds.x, _local_mask_bounds.y, _local_mask_bounds.z, _local_mask_bounds.w, local_m_f, effective_grid_step, layer_mode, has_hl_f, cam_dist
	]
	if uniform_sig != _last_uniform_sig:
		_last_uniform_sig = uniform_sig
		var sun_v := Vector3(0.621, 0.477, 0.621)
		if _light != null:
			var sun_basis := _light.global_transform.basis if _light.is_inside_tree() else _light.transform.basis
			sun_v = sun_basis.z.normalized()
		for pair in [[_terrain_inner_mat, inner_grid_step], [_terrain_core_mat, smooth_grid_step], [_terrain_skirt_mat, skirt_step_x]]:
			var mat: ShaderMaterial = pair[0]
			if mat == null:
				continue
			mat.set_shader_parameter("cold_level", cold)
			mat.set_shader_parameter("season_winter", season_winter)
			mat.set_shader_parameter("zoom_level", zoom)
			# Shading-only relief exaggeration at close zoom (+~28% DEM-normal contrast):
			# steepens mountain/coast form without moving any vertices, so CPU prop
			# placement and screen_to_base raycasts (which use the unscaled height) stay exact.
			mat.set_shader_parameter("terrain_relief_contrast", terrain_relief_contrast * lerpf(1.0, 1.28, smoothstep(10.0, 45.0, zoom)))
			mat.set_shader_parameter("cam_world_pos", cam_pos)
			mat.set_shader_parameter("sun_dir", sun_v)
			mat.set_shader_parameter("core_bounds", cbounds)
			mat.set_shader_parameter("inner_bounds", ibounds)
			mat.set_shader_parameter("local_mask_bounds", _local_mask_bounds)
			mat.set_shader_parameter("has_local_mask", local_m_f)
			mat.set_shader_parameter("grid_step_world", float(pair[1]))
			mat.set_shader_parameter("lens_is_political", 1.0 if layer_mode == "political" else 0.0)
			mat.set_shader_parameter("lens_is_terrain", 1.0 if layer_mode == "terrain" else 0.0)
			mat.set_shader_parameter("has_hl", has_hl_f)

		_sync_spatial_terrain_arrays(target_bx, target_bz)

		if _mat_prop is ShaderMaterial:
			var pmat := _mat_prop as ShaderMaterial
			pmat.set_shader_parameter("cam_world_pos", cam_pos)
			pmat.set_shader_parameter("sun_dir", sun_v)
			pmat.set_shader_parameter("season_winter", season_winter)
		if _mat_unit is ShaderMaterial:
			var umat_s := _mat_unit as ShaderMaterial
			umat_s.set_shader_parameter("cam_world_pos", cam_pos)
			umat_s.set_shader_parameter("sun_dir", sun_v)
		for fmat_s: ShaderMaterial in [_mat_foliage, _mat_foliage_lod1]:
			if fmat_s != null:
				fmat_s.set_shader_parameter("cam_world_pos", cam_pos)
				fmat_s.set_shader_parameter("sun_dir", sun_v)
				fmat_s.set_shader_parameter("season_winter", season_winter)
		if _mat_rock != null:
			_mat_rock.set_shader_parameter("cam_world_pos", cam_pos)
			_mat_rock.set_shader_parameter("sun_dir", sun_v)
			_mat_rock.set_shader_parameter("season_winter", season_winter)
		if _water_mat != null:
			_water_mat.set_shader_parameter("cam_world_pos", cam_pos)
			_water_mat.set_shader_parameter("sun_dir", sun_v)
			_water_mat.set_shader_parameter("season_winter", season_winter)
			_water_mat.set_shader_parameter("zoom_level", zoom)
			_water_mat.set_shader_parameter("water_level", WATER_Y)
		if _lake_mat != null:
			_lake_mat.set_shader_parameter("cam_world_pos", cam_pos)
			_lake_mat.set_shader_parameter("sun_dir", sun_v)
			_lake_mat.set_shader_parameter("season_winter", season_winter)
			_lake_mat.set_shader_parameter("zoom_level", zoom)
			_lake_mat.set_shader_parameter("water_level", WATER_Y)
			_lake_mat.set_shader_parameter("has_dem_tex", 1.0 if _has_dem_tex else 0.0)
			_lake_mat.set_shader_parameter("max_relief_h", MAX_RELIEF_H)
		for rmat_u: ShaderMaterial in [_mat_road, _mat_road_node]:
			if rmat_u != null:
				rmat_u.set_shader_parameter("cam_world_pos", cam_pos)
				rmat_u.set_shader_parameter("sun_dir", sun_v)
				rmat_u.set_shader_parameter("season_winter", season_winter)
				rmat_u.set_shader_parameter("cold_level", cold)
				rmat_u.set_shader_parameter("zoom_level", zoom)
				rmat_u.set_shader_parameter("lens_is_political", 1.0 if layer_mode == "political" else 0.0)
				rmat_u.set_shader_parameter("terrain_relief_contrast", terrain_relief_contrast)
				rmat_u.set_shader_parameter("grid_step_world", effective_grid_step)
				rmat_u.set_shader_parameter("water_level", WATER_Y)
				rmat_u.set_shader_parameter("local_mask_bounds", _local_mask_bounds)
				rmat_u.set_shader_parameter("has_local_mask", local_m_f)
		if _mat_river_foam != null:
			_mat_river_foam.set_shader_parameter("cam_world_pos", cam_pos)
			_mat_river_foam.set_shader_parameter("sun_dir", sun_v)
			_mat_river_foam.set_shader_parameter("season_winter", season_winter)
			_mat_river_foam.set_shader_parameter("grid_step_world", effective_grid_step)
			_mat_river_foam.set_shader_parameter("water_level", WATER_Y)
			_mat_river_foam.set_shader_parameter("has_dem_tex", 1.0 if _has_dem_tex else 0.0)
			_mat_river_foam.set_shader_parameter("max_relief_h", MAX_RELIEF_H)

		if _river_mat != null:
			_river_mat.set_shader_parameter("max_relief_h", MAX_RELIEF_H)
			_river_mat.set_shader_parameter("zoom_level", zoom)
			_river_mat.set_shader_parameter("grid_step_world", smooth_grid_step)
			_river_mat.set_shader_parameter("cam_world_pos", cam_pos)
			_river_mat.set_shader_parameter("sun_dir", sun_v)
			_river_mat.set_shader_parameter("season_winter", season_winter)
			_river_mat.set_shader_parameter("has_dem_tex", 1.0 if _has_dem_tex else 0.0)

		# Screen-consistent fine cartographic vector border widths (crisp thin hairline international borders!)
		if _border_intl_mat != null:
			_border_intl_mat.set_shader_parameter("zoom_level", zoom)
			_border_intl_mat.set_shader_parameter("grid_step_world", smooth_grid_step)
			_border_intl_mat.set_shader_parameter("border_width", clampf(cam_dist * 0.00027, 0.016, 0.11))
			_border_intl_mat.set_shader_parameter("height_lift", clampf(cam_dist * 0.00055, 0.042, 0.22))
		if _border_hl_mat != null:
			_border_hl_mat.set_shader_parameter("zoom_level", zoom)
			_border_hl_mat.set_shader_parameter("grid_step_world", smooth_grid_step)
			_border_hl_mat.set_shader_parameter("border_width", clampf(cam_dist * 0.00024, 0.011, 0.088))
			_border_hl_mat.set_shader_parameter("height_lift", clampf(cam_dist * 0.00120, 0.110, 0.40))
		if _border_front_mat != null:
			_border_front_mat.set_shader_parameter("zoom_level", zoom)
			_border_front_mat.set_shader_parameter("grid_step_world", smooth_grid_step)
			_border_front_mat.set_shader_parameter("border_width", clampf(cam_dist * 0.00155, 0.075, 0.56))
			_border_front_mat.set_shader_parameter("height_lift", clampf(cam_dist * 0.00135, 0.125, 0.44))

	# Fade clouds down smoothly when zoomed into ultra-closeup street view
	_last_zoom = zoom
	var cloud_a: float = clampf(1.0 - (zoom - 8.0) / 10.0, 0.0, 1.0) * 0.38
	if _mat_cloud != null:
		_mat_cloud.set_shader_parameter("cloud_alpha", cloud_a)
	var cloud_mmi: MultiMeshInstance3D = _mm_nodes.get("fx_cloud")
	if cloud_mmi != null:
		cloud_mmi.visible = cloud_a > 0.01
	var cfx_a: float = clampf((zoom - 6.0) / 5.5, 0.0, 1.0)
	if _mat_coastal_fx != null:
		_mat_coastal_fx.set_shader_parameter("fx_opacity", cfx_a)
	for cfk in ["fx_surf_wave", "fx_sea_spray", "fx_water_sparkle", "fx_ship_wake", "fx_seagull"]:
		var cmmi: MultiMeshInstance3D = _mm_nodes.get(cfk)
		if cmmi != null:
			cmmi.visible = cfx_a > 0.02

	# Pre-authored 3D ocean sea-lane dashes: crisp at strategic/continental zoom, fading smoothly out in closeups!
	var lane_a: float = clampf(1.0 - (zoom - 9.5) / 10.5, 0.0, 1.0) * (1.0 if layer_mode == "political" else 0.35)
	var show_lanes_3d: bool = lane_a > 0.02
	if _sea_lanes_mat != null:
		_sea_lanes_mat.albedo_color.a = lane_a * 0.44
	if _sea_lanes_canal_mat != null:
		_sea_lanes_canal_mat.albedo_color.a = lane_a * 0.68
	if _sea_lanes_base_mi != null:
		_sea_lanes_base_mi.visible = show_lanes_3d
	if _sea_lanes_suez_mi != null:
		_sea_lanes_suez_mi.visible = show_lanes_3d and sim != null and ("build_suez" in sim.completed_decisions)
	if _sea_lanes_panama_mi != null:
		_sea_lanes_panama_mi.visible = show_lanes_3d and sim != null and ("build_panama" in sim.completed_decisions)

	if sim != null:
		var era_t: float = clampf(float(sim.week) / 2600.0, 0.0, 1.0)
		var tech_b: float = (0.18 if ("steam_navy" in sim.completed_tech) else 0.0) + (0.18 if ("ironclad" in sim.completed_tech) else 0.0) + (0.12 if ("dreadnoughts" in sim.completed_tech) else 0.0)
		_ship_steamer_ratio = clampf(0.18 + era_t * 0.56 + tech_b, 0.18, 0.86)
		var fast_p := "%d|%d|%s|%d" % [int(sim.world_state_rev), int(sim.topology_rev), str(_relief_ready), sim.get_instance_id()]
		if _props_sig == "" or fast_p != _props_fast_key:
			var psig := _static_world_signature(layers, sim)
			_props_fast_key = fast_p
			if psig != _props_sig:
				_props_sig = psig
				_rebuild_static_world(layers, sim)
				_sync_spatial_terrain_arrays(target_bx, target_bz)
		if not is_panning or _border_own_sig == "":
			_rebuild_ownership_borders(sim, layers)
			_rebuild_military_units(sim, layers)
			_last_live_3d_layer_mode = layer_mode
			_rebuild_highlight_border(layers, selected_id, hover_id, int(sim.topology_rev), selected_country, hover_country, str(sim.colony_texture_signature()))


func _sync_spatial_terrain_arrays(target_bx: float, target_bz: float) -> void:
	# Keep up to 16 nearest coastal ports synced to terrain shaders for smooth local harbor cove flattening!
	if not _placed_port_anchors.is_empty() and _last_port_cove_target.distance_squared_to(Vector2(target_bx, target_bz)) > 1.5 * 1.5:
		_last_port_cove_target = Vector2(target_bx, target_bz)
		var near_p: Array[Dictionary] = []
		for pa_c in _placed_port_anchors:
			var dx_p := float(pa_c.x) - target_bx
			var dz_p := float(pa_c.z) - target_bz
			var d2_p := dx_p * dx_p + dz_p * dz_p
			if d2_p < 48.0 * 48.0:
				near_p.append({"d2": d2_p, "v": Vector4(float(pa_c.x), float(pa_c.z), sin(float(pa_c.az)), cos(float(pa_c.az)))})
		near_p.sort_custom(func(a_p: Dictionary, b_p: Dictionary) -> bool: return float(a_p.d2) < float(b_p.d2))
		var cove_arr: Array[Vector4] = []
		var n_cov := mini(16, near_p.size())
		for ci_p in range(16):
			cove_arr.append(near_p[ci_p].v if ci_p < n_cov else Vector4(-99999.0, -99999.0, 1.0, 0.0))
		for tmat_c: ShaderMaterial in [_terrain_inner_mat, _terrain_core_mat, _terrain_skirt_mat]:
			if tmat_c != null:
				tmat_c.set_shader_parameter("port_coves", cove_arr)
				tmat_c.set_shader_parameter("port_cove_count", n_cov)

	# Keep up to 24 nearest primary & secondary town cores synced for dark weathered flagstone / packed-earth urban bases!
	if not _placed_town_cores.is_empty() and _last_town_core_target.distance_squared_to(Vector2(target_bx, target_bz)) > 1.5 * 1.5:
		_last_town_core_target = Vector2(target_bx, target_bz)
		var near_tc: Array[Dictionary] = []
		for tc_i in _placed_town_cores:
			var dx_t := float(tc_i.x) - target_bx
			var dz_t := float(tc_i.z) - target_bz
			var d2_t := dx_t * dx_t + dz_t * dz_t
			if d2_t < 52.0 * 52.0:
				near_tc.append({"d2": d2_t, "v": Vector4(float(tc_i.x), float(tc_i.z), float(tc_i.r), float(tc_i.w))})
		near_tc.sort_custom(func(a_t: Dictionary, b_t: Dictionary) -> bool: return float(a_t.d2) < float(b_t.d2))
		var tc_arr: Array[Vector4] = []
		var n_tc := mini(24, near_tc.size())
		for ci_t in range(24):
			tc_arr.append(near_tc[ci_t].v if ci_t < n_tc else Vector4(-99999.0, -99999.0, 0.1, 0.0))
		for tmat_t: ShaderMaterial in [_terrain_inner_mat, _terrain_core_mat, _terrain_skirt_mat]:
			if tmat_t != null:
				tmat_t.set_shader_parameter("town_cores", tc_arr)
				tmat_t.set_shader_parameter("town_core_count", n_tc)


func screen_to_base(screen_pos: Vector2) -> Vector2:
	if _cam == null or _vp == null:
		return Vector2(INF, INF)
	var orig := _cam.project_ray_origin(screen_pos)
	var dir := _cam.project_ray_normal(screen_pos)
	if dir.y >= -0.008:
		return Vector2(INF, INF)
	var t_sea := (WATER_Y - orig.y) / dir.y
	if t_sea <= 0.05:
		return Vector2(INF, INF)
	var t_lo := maxf(0.05, (MAX_RELIEF_H + 4.0 - orig.y) / dir.y)
	if t_lo > t_sea:
		t_lo = 0.05
	var steps := 22
	var dt := (t_sea - t_lo) / float(steps)
	var hit_t := t_sea
	var prev_t := t_lo
	for i in range(1, steps + 1):
		var t := t_lo + dt * float(i)
		var p := orig + dir * t
		var gy := _ground_y(p.x, p.z)
		if p.y <= gy:
			hit_t = t
			prev_t = t - dt
			break
	# 4 binary refinement steps for sub-pixel cliff precision
	var a := prev_t
	var b := hit_t
	for _k in range(4):
		var m := (a + b) * 0.5
		var p := orig + dir * m
		if p.y <= _ground_y(p.x, p.z):
			b = m
		else:
			a = m
	var final_p := orig + dir * b
	return Vector2(fposmod(final_p.x, MapCamera.BASE_W), final_p.z)


func project_base_to_screen(bx: float, by: float, extra_h: float = 0.0) -> Vector2:
	if _cam == null or _vp == null:
		return Vector2(-9999.0, -9999.0)
	var best_x := bx
	var best_d := absf(bx - _last_target.x)
	for shift_v in [-MapCamera.BASE_W, MapCamera.BASE_W]:
		var cand: float = bx + float(shift_v)
		var d := absf(cand - _last_target.x)
		if d < best_d:
			best_d = d
			best_x = cand
	var wp := Vector3(best_x, _ground_y(bx, by) + extra_h, by)
	if _cam.is_position_behind(wp):
		return Vector2(-9999.0, -9999.0)
	return _cam.unproject_position(wp)


func step(delta: float) -> void:
	if not _active or _vp == null:
		return
	_time_sec += delta
	if _mask_pending:
		_try_bake_relief_from_vp()
	if _cam_active_frames > 0:
		_cam_active_frames -= 1
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_render_accum = 0.0
	else:
		_render_accum += delta
		# Phase 1: at close zoom the animated water/ships/units sit centre-frame, so idle
		# refresh stays at 60Hz there; strategic zooms keep the cheaper 30Hz throttle.
		var idle_interval: float = 0.016 if _last_zoom >= 20.0 else 0.033
		if _render_accum < idle_interval:
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			return
		_render_accum = 0.0
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	for mat: ShaderMaterial in [_terrain_inner_mat, _terrain_core_mat, _terrain_skirt_mat, _water_mat, _lake_mat, _river_mat, _mat_river_foam, _mat_road, _mat_road_node, _mat_coastal_fx, _border_hl_mat, _border_front_mat, _mat_foliage, _mat_foliage_lod1, _mat_rock]:
		if mat != null:
			mat.set_shader_parameter("time_sec", _time_sec)
	if _mat_prop is ShaderMaterial:
		(_mat_prop as ShaderMaterial).set_shader_parameter("time_sec", _time_sec)
	if _mat_smoke is ShaderMaterial:
		(_mat_smoke as ShaderMaterial).set_shader_parameter("time_sec", _time_sec)
	if _mat_unit is ShaderMaterial:
		(_mat_unit as ShaderMaterial).set_shader_parameter("time_sec", _time_sec)

	# Pace dynamic MultiMesh updates cleanly (throttled further during active pan drag) so dragging stays 60+ FPS
	# NOTE: a previous `or (not is_panning and _cam_active_frames == 0)` bypass made these
	# run EVERY frame while static (measured ~16ms/frame in step()); the accumulators
	# below are now the only gate, as originally designed.
	_dyn_accum += delta
	var dyn_step_lim: float = 0.068 if is_panning else 0.030
	if _dyn_accum >= dyn_step_lim:
		_dyn_accum = 0.0
		_step_ships()
		_step_trains()
		_step_units()
	# Keep ambient particle/windmill/coastal FX throttled cleanly during active pan drags
	_fx_accum += delta
	var fx_step_lim: float = 0.110 if is_panning else 0.042
	if _fx_accum >= fx_step_lim:
		_fx_accum = 0.0
		_step_windmills()
		_step_smoke()
		_step_coastal_fx()
		_step_clouds()


func _step_windmills() -> void:
	var mmi: MultiMeshInstance3D = _mm_nodes.get("fx_windmill_sail")
	if mmi == null:
		return
	var mm := mmi.multimesh
	if _last_zoom < 14.0:
		if mm.visible_instance_count != 0:
			mm.visible_instance_count = 0
		return
	var cnt := _windmill_hubs.size()
	if mm.instance_count != cnt:
		mm.instance_count = cnt
	var hx := maxf(_last_vis_h * 1.45, 95.0)
	var hz := maxf(_last_vis_h * 1.35, 85.0)
	var vis_n := 0
	for i in range(cnt):
		var w: Dictionary = _windmill_hubs[i]
		var pos: Vector3 = w.pos
		if absf(pos.x - _last_target.x) > hx or absf(pos.z - _last_target.z) > hz:
			continue
		var sc := float(w.sc)
		var b := Basis(Vector3.UP, float(w.rot)) * Basis(Vector3.FORWARD, _time_sec * 1.45 + float(w.phase))
		mm.set_instance_transform(vis_n, Transform3D(b.scaled(Vector3(sc, sc, sc)), pos))
		vis_n += 1
	mm.visible_instance_count = vis_n


func _step_ships() -> void:
	_ship_smoke_pts.clear()
	var clip_mmi: MultiMeshInstance3D = _mm_nodes.get("fx_ship")
	var stm_mmi: MultiMeshInstance3D = _mm_nodes.get("fx_ship_steamer")
	if clip_mmi == null:
		return
	var clip_mm := clip_mmi.multimesh
	var cap := maxi(1, _ship_routes.size() * 2 + _placed_port_anchors.size() * 4)
	if clip_mm.instance_count != cap:
		clip_mm.instance_count = cap
	var stm_mm: MultiMesh = stm_mmi.multimesh if stm_mmi != null else null
	if stm_mm != null and stm_mm.instance_count != cap:
		stm_mm.instance_count = cap
	var w_mmi: MultiMeshInstance3D = _mm_nodes.get("fx_ship_wake")
	var w_mm: MultiMesh = w_mmi.multimesh if (w_mmi != null and w_mmi.visible) else null
	if w_mm != null:
		var w_cap := cap * 3
		if w_mm.instance_count != w_cap:
			w_mm.instance_count = w_cap
	var hx := maxf(_last_vis_h * 1.45, 95.0)
	var hz := maxf(_last_vis_h * 1.35, 85.0)
	var ship_zoom_sc: float = 0.68 * clampf(pow(24.0 / maxf(_last_zoom, 8.0), 0.28), 0.85, 1.35)
	var clip_n := 0
	var stm_n := 0
	var wake_n := 0
	var n_cols: int = TRADE_SHIP_COLORS.size()
	for i in range(_ship_routes.size()):
		var sr: Dictionary = _ship_routes[i]
		var wa: Vector3 = sr.a
		var wb: Vector3 = sr.b
		if minf(wa.z, wb.z) > _last_target.z + hz or maxf(wa.z, wb.z) < _last_target.z - hz:
			continue
		var r_hash: float = fmod(float(i) * 0.61803398875, 1.0)
		var is_steamer: bool = (stm_mm != null) and (r_hash < _ship_steamer_ratio)
		var spd: float = 0.036 if is_steamer else 0.028
		var t := fmod(_time_sec * spd + float(sr.phase), 1.0)
		var pos := wa.lerp(wb, t)
		if absf(pos.z - _last_target.z) > hz:
			continue
		var in_main := absf(pos.x - _last_target.x) <= hx
		var wx := pos.x + MapCamera.BASE_W if pos.x < WRAP_EDGE_LO else (pos.x - MapCamera.BASE_W if pos.x > WRAP_EDGE_HI else -99999.0)
		var in_wrap := wx > -50000.0 and absf(wx - _last_target.x) <= hx
		if not in_main and not in_wrap:
			continue
		var dir := (wb - wa).normalized()
		var rot := atan2(dir.x, dir.z)
		var sc: float = ship_zoom_sc * (1.06 if is_steamer else 1.0)
		var b := Basis(Vector3.UP, rot).scaled(Vector3(sc, sc, sc))
		var hcol: Color = TRADE_SHIP_COLORS[i % n_cols]
		# Bit 4 (is_naval) + phase enables realistic ocean swell bobbing, rolling & billowing sails in map_3d_unit.gdshader
		var packed_a: float = 4.0 + clampf(fposmod(float(sr.phase), 1.0), 0.0, 0.98)
		var custom_c := Color(hcol.r, hcol.g, hcol.b, packed_a)
		if in_main:
			if is_steamer:
				stm_mm.set_instance_transform(stm_n, Transform3D(b, pos))
				stm_mm.set_instance_custom_data(stm_n, custom_c)
				stm_n += 1
				_ship_smoke_pts.append(pos + Vector3(0.0, 0.50 * sc, 0.0))
			else:
				clip_mm.set_instance_transform(clip_n, Transform3D(b, pos))
				clip_mm.set_instance_custom_data(clip_n, custom_c)
				clip_n += 1
			if w_mm != null:
				for k in range(3):
					var ph := fmod(_time_sec * 0.72 + float(sr.phase) * 3.1 + float(k) * 0.33, 1.0)
					var wp := pos - dir * (0.24 + ph * 0.78)
					var wb_b := Basis(Vector3.UP, rot + PI).scaled_local(Vector3(0.24 + ph * 0.34, 1.0, 0.48 + ph * 0.40))
					w_mm.set_instance_transform(wake_n, Transform3D(wb_b, Vector3(wp.x, WATER_Y + 0.025, wp.z)))
					w_mm.set_instance_custom_data(wake_n, Color(ph, 0.25, float(sr.phase) + float(k) * 0.29, 0.82))
					wake_n += 1
		if in_wrap:
			var wpos := Vector3(wx, pos.y, pos.z)
			if is_steamer:
				stm_mm.set_instance_transform(stm_n, Transform3D(b, wpos))
				stm_mm.set_instance_custom_data(stm_n, custom_c)
				stm_n += 1
				_ship_smoke_pts.append(wpos + Vector3(0.0, 0.50 * sc, 0.0))
			else:
				clip_mm.set_instance_transform(clip_n, Transform3D(b, wpos))
				clip_mm.set_instance_custom_data(clip_n, custom_c)
				clip_n += 1
			if w_mm != null:
				for k in range(3):
					var ph := fmod(_time_sec * 0.72 + float(sr.phase) * 3.1 + float(k) * 0.33, 1.0)
					var wp := wpos - dir * (0.24 + ph * 0.78)
					var wb_b := Basis(Vector3.UP, rot + PI).scaled_local(Vector3(0.24 + ph * 0.34, 1.0, 0.48 + ph * 0.40))
					w_mm.set_instance_transform(wake_n, Transform3D(wb_b, Vector3(wp.x, WATER_Y + 0.025, wp.z)))
					w_mm.set_instance_custom_data(wake_n, Color(ph, 0.25, float(sr.phase) + float(k) * 0.29, 0.82))
					wake_n += 1
	# Moored coastal sailboats & junks gently bobbing in VERIFIED open bay water (ZERO cliff, boulder, or pier clipping!)
	if _last_zoom >= 24.0:
		for pi_m in range(_placed_port_anchors.size()):
			var pa: Dictionary = _placed_port_anchors[pi_m]
			var px_m: float = float(pa.x)
			var pz_m: float = float(pa.z)
			if absf(px_m - _last_target.x) > hx or absf(pz_m - _last_target.z) > hz:
				continue
			var az_m: float = float(pa.az)
			var fwd_x: float = sin(az_m)
			var fwd_z: float = cos(az_m)
			var side_x: float = cos(az_m)
			var side_z: float = -sin(az_m)
			for si_m in range(2):
				if clip_n >= cap:
					break
				var base_out: float = 0.66 + float(si_m) * 0.38
				var base_lat: float = (0.34 if si_m == 0 else -0.40)
				var sx_m := 0.0
				var sz_m := 0.0
				var clear_ok := false
				# Probe progressively further into open bay until BOTH ship center AND 0.26u hull safety ring sit cleanly over deep ocean water!
				for probe_step in range(4):
					var d_out := base_out + float(probe_step) * 0.24
					var lat_try := base_lat * (1.0 - float(probe_step) * 0.12)
					var cx_t := px_m + fwd_x * d_out + side_x * lat_try
					var cz_t := pz_m + fwd_z * d_out + side_z * lat_try
					if _is_land(cx_t, cz_t):
						continue
					var all_open := true
					if _water_img != null:
						if _sample_img_px(_water_img, cx_t, cz_t).g < 0.85:
							all_open = false
						else:
							for roff: Vector2 in [Vector2(0.26, 0.0), Vector2(-0.26, 0.0), Vector2(0.0, 0.26), Vector2(0.0, -0.26)]:
								var rx_t := cx_t + roff.x
								var rz_t := cz_t + roff.y
								if _is_land(rx_t, rz_t) or _sample_img_px(_water_img, rx_t, rz_t).g < 0.72:
									all_open = false
									break
					if all_open:
						sx_m = cx_t
						sz_m = cz_t
						clear_ok = true
						break
				if not clear_ok:
					continue
				var yaw_m: float = az_m + (0.55 if si_m == 0 else -0.82) + sin(_time_sec * 0.4 + float(pi_m + si_m)) * 0.07
				var sc_m: float = ship_zoom_sc * (0.46 if si_m == 0 else 0.40)
				var b_m := Basis(Vector3.UP, yaw_m).scaled(Vector3(sc_m, sc_m, sc_m))
				var hcol_m: Color = TRADE_SHIP_COLORS[(pi_m + si_m) % n_cols]
				var custom_m := Color(hcol_m.r, hcol_m.g, hcol_m.b, 4.0 + fmod(float(pi_m) * 0.37 + float(si_m) * 0.51, 0.96))
				clip_mm.set_instance_transform(clip_n, Transform3D(b_m, Vector3(sx_m, WATER_Y + 0.015, sz_m)))
				clip_mm.set_instance_custom_data(clip_n, custom_m)
				clip_n += 1
	clip_mm.visible_instance_count = clip_n
	if stm_mm != null:
		stm_mm.visible_instance_count = stm_n
	if w_mm != null:
		w_mm.visible_instance_count = wake_n


func _sample_spline_pos_rot(pts: Array, u: float, fwd: bool) -> Array:
	var n_pts := pts.size()
	var cu := clampf(u, 0.0, 1.0)
	var scaled_u := cu * float(n_pts - 1)
	var si := mini(int(floorf(scaled_u)), n_pts - 2)
	var local_t := scaled_u - float(si)
	var pa: Vector3 = pts[si]
	var pb: Vector3 = pts[si + 1]
	# Ride directly on top of the 3D iron rails (rail top is ~0.015 above spline ground Y!)
	var pos := pa.lerp(pb, local_t) + Vector3(0.0, 0.015, 0.0)
	var d := (pb - pa) if fwd else (pa - pb)
	var dl := maxf(d.length(), 0.001)
	var rot := atan2(d.x, d.z)
	var pit := -asin(clampf(d.y / dl, -0.45, 0.45))
	return [pos, rot, d / dl, pit]


func _step_trains() -> void:
	var mmi: MultiMeshInstance3D = _mm_nodes.get("fx_train")
	if mmi == null:
		return
	var mm := mmi.multimesh
	var cap := _train_routes.size() * 2
	if mm.instance_count != cap:
		mm.instance_count = cap
	var c_mmi: MultiMeshInstance3D = _mm_nodes.get("fx_train_car")
	var c_mm: MultiMesh = c_mmi.multimesh if c_mmi != null else null
	if c_mm != null:
		var c_cap := cap * 3
		if c_mm.instance_count != c_cap:
			c_mm.instance_count = c_cap
	_train_smoke_pts.clear()
	var hx := maxf(_last_vis_h * 1.45, 95.0)
	var hz := maxf(_last_vis_h * 1.35, 85.0)
	var vis_n := 0
	var car_n := 0
	const TRAIN_SC := 0.38
	for i in range(_train_routes.size()):
		var tr: Dictionary = _train_routes[i]
		var pts: Array = tr.pts
		var n_pts := pts.size()
		if n_pts < 2:
			continue
		var p_first: Vector3 = pts[0]
		if absf(p_first.z - _last_target.z) > hz + 70.0:
			continue
		var ping := fmod(_time_sec * 0.14 + float(tr.phase), 2.0)
		var fwd := ping < 1.0
		var u := ping if fwd else (2.0 - ping)
		var head := _sample_spline_pos_rot(pts, u, fwd)
		var pos: Vector3 = head[0]
		var rot: float = float(head[1])
		var fwd_dir: Vector3 = head[2]
		var pit: float = float(head[3])
		if absf(pos.z - _last_target.z) > hz:
			continue
		var in_main := absf(pos.x - _last_target.x) <= hx
		var wx := pos.x + MapCamera.BASE_W if pos.x < WRAP_EDGE_LO else (pos.x - MapCamera.BASE_W if pos.x > WRAP_EDGE_HI else -99999.0)
		var in_wrap := wx > -50000.0 and absf(wx - _last_target.x) <= hx
		if not in_main and not in_wrap:
			continue
		var b := (Basis(Vector3.UP, rot) * Basis(Vector3.RIGHT, pit)).scaled_local(Vector3(TRAIN_SC, TRAIN_SC, TRAIN_SC))
		var route_len := maxf((pts[0] as Vector3).distance_to(pts[n_pts - 1] as Vector3), 2.5)
		var du_car := clampf(0.132 / route_len, 0.006, 0.048)
		if in_main:
			mm.set_instance_transform(vis_n, Transform3D(b, pos))
			vis_n += 1
			_train_smoke_pts.append(pos + fwd_dir * 0.055 + Vector3(0.0, 0.092, 0.0))
			if c_mm != null:
				for ci in range(1, 4):
					var cu := (u - du_car * float(ci)) if fwd else (u + du_car * float(ci))
					var car_st := _sample_spline_pos_rot(pts, cu, fwd)
					var cb := (Basis(Vector3.UP, float(car_st[1])) * Basis(Vector3.RIGHT, float(car_st[3]))).scaled_local(Vector3(TRAIN_SC, TRAIN_SC, TRAIN_SC))
					c_mm.set_instance_transform(car_n, Transform3D(cb, car_st[0]))
					car_n += 1
		if in_wrap:
			var w_off := wx - pos.x
			mm.set_instance_transform(vis_n, Transform3D(b, Vector3(wx, pos.y, pos.z)))
			vis_n += 1
			_train_smoke_pts.append(Vector3(wx, pos.y, pos.z) + fwd_dir * 0.055 + Vector3(0.0, 0.092, 0.0))
			if c_mm != null:
				for ci in range(1, 4):
					var cu := (u - du_car * float(ci)) if fwd else (u + du_car * float(ci))
					var car_st := _sample_spline_pos_rot(pts, cu, fwd)
					var cp: Vector3 = car_st[0]
					var cb_w := (Basis(Vector3.UP, float(car_st[1])) * Basis(Vector3.RIGHT, float(car_st[3]))).scaled_local(Vector3(TRAIN_SC, TRAIN_SC, TRAIN_SC))
					c_mm.set_instance_transform(car_n, Transform3D(cb_w, Vector3(cp.x + w_off, cp.y, cp.z)))
					car_n += 1
	mm.visible_instance_count = vis_n
	if c_mm != null:
		c_mm.visible_instance_count = car_n


func _step_smoke() -> void:
	var mmi: MultiMeshInstance3D = _mm_nodes.get("fx_smoke")
	if mmi == null:
		return
	var mm := mmi.multimesh
	var total := _smoke_emitters.size() * 3 + _train_smoke_pts.size() * 4 + _ship_smoke_pts.size() * 3 + _unit_smoke_pts.size() * 3
	if mm.instance_count < total:
		mm.instance_count = maxi(total, 64)
	var hx := maxf(_last_vis_h * 1.45, 95.0)
	var hz := maxf(_last_vis_h * 1.35, 85.0)
	var vis_n := 0
	for ei in range(_smoke_emitters.size()):
		var base_p: Vector3 = _smoke_emitters[ei]
		if absf(base_p.x - _last_target.x) > hx or absf(base_p.z - _last_target.z) > hz:
			continue
		for k in range(3):
			var ph := fmod(_time_sec * 0.38 + float(ei) * 0.17 + float(k) * 0.33, 1.0)
			var p := base_p + Vector3(ph * 0.22, ph * 0.36, -ph * 0.09)
			var sc := (0.28 + ph * 0.58) * sin(ph * PI)
			mm.set_instance_transform(vis_n, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), p))
			mm.set_instance_custom_data(vis_n, Color(ph, 0.0, 0.0, 1.0))
			vis_n += 1
	# Billowing fluffy white locomotive steam puffs trailing above every moving Victorian steam train!
	for ti in range(_train_smoke_pts.size()):
		var tp: Vector3 = _train_smoke_pts[ti]
		for k in range(4):
			var ph := fmod(_time_sec * 1.15 + float(ti) * 0.23 + float(k) * 0.25, 1.0)
			var p := tp + Vector3(ph * 0.13, ph * 0.24, -ph * 0.08)
			var sc := (0.22 + ph * 0.48) * sin(ph * PI)
			mm.set_instance_transform(vis_n, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), p))
			mm.set_instance_custom_data(vis_n, Color(ph, 0.0, 0.0, 1.0))
			vis_n += 1
	# Ocean liner / steam freighter funnel smoke trailing across sea lanes
	for si in range(_ship_smoke_pts.size()):
		var sp_s: Vector3 = _ship_smoke_pts[si]
		for k in range(3):
			var ph := fmod(_time_sec * 0.72 + float(si) * 0.29 + float(k) * 0.33, 1.0)
			var p := sp_s + Vector3(ph * 0.14, ph * 0.22, -ph * 0.06)
			var sc := (0.20 + ph * 0.42) * sin(ph * PI)
			mm.set_instance_transform(vis_n, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), p))
			mm.set_instance_custom_data(vis_n, Color(ph, 0.0, 0.0, 1.0))
			vis_n += 1
	# Active battlefield gunsmoke plumes & ironclad/dreadnought/transport funnel smoke
	for ui in range(_unit_smoke_pts.size()):
		var up: Vector3 = _unit_smoke_pts[ui]
		for k in range(3):
			var ph := fmod(_time_sec * 0.85 + float(ui) * 0.31 + float(k) * 0.33, 1.0)
			var p := up + Vector3(ph * 0.16, ph * 0.28, ph * 0.06)
			var sc := (0.24 + ph * 0.52) * sin(ph * PI)
			mm.set_instance_transform(vis_n, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), p))
			mm.set_instance_custom_data(vis_n, Color(ph, 0.0, 0.0, 1.0))
			vis_n += 1
	mm.visible_instance_count = vis_n


func _step_coastal_fx() -> void:
	if _last_zoom < 7.0:
		if not _coastal_fx_cleared:
			_coastal_fx_cleared = true
			for k_cfx in ["fx_surf_wave", "fx_sea_spray", "fx_water_sparkle", "fx_seagull"]:
				var mmi_c: MultiMeshInstance3D = _mm_nodes.get(k_cfx)
				if mmi_c != null and mmi_c.multimesh != null:
					mmi_c.multimesh.visible_instance_count = 0
		return
	_coastal_fx_cleared = false
	var hx := maxf(_last_vis_h * 1.45, 75.0)
	var hz := maxf(_last_vis_h * 1.35, 68.0)

	# 1. Animated Rolling 3D Coastal Wave-Break Ribbons (tightly hugging the real surf zone, blooming smoothly at closeup!)
	var close_wave_a := clampf((_last_zoom - 13.0) / 15.0, 0.0, 1.0)
	var close_spray_a := clampf((_last_zoom - 9.0) / 14.0, 0.0, 1.0)
	var close_spark_a := clampf((_last_zoom - 7.5) / 12.0, 0.0, 1.0)
	var w_mmi: MultiMeshInstance3D = _mm_nodes.get("fx_surf_wave")
	if w_mmi != null and w_mmi.visible:
		var mm := w_mmi.multimesh
		var cap := _coastal_waves.size() * 2
		if mm.instance_count != cap:
			mm.instance_count = cap
		var vis_n := 0
		if close_wave_a > 0.01:
			for i in range(_coastal_waves.size()):
				var cw: Dictionary = _coastal_waves[i]
				var cx: float = float(cw.x)
				var cz: float = float(cw.z)
				if absf(cx - _last_target.x) > hx or absf(cz - _last_target.z) > hz:
					continue
				var dx: float = float(cw.dx)
				var dz: float = float(cw.dz)
				var az: float = float(cw.az)
				var base_ph: float = float(cw.phase)
				var ww: float = float(cw.w)
				for k in range(2):
					var ph := fmod(_time_sec * 0.36 + base_ph + float(k) * 0.50, 1.0)
					# Hugs strictly inside the proportional turquoise surf band (0.18u -> -0.02u) even around tiny Aegean islands!
					var dist_off := lerpf(0.18, -0.02, ph)
					var px := cx + dx * dist_off
					var pz := cz + dz * dist_off
					var width_s := ww * (0.28 + 0.09 * ph)
					var depth_s := 0.13 + 0.05 * sin(ph * PI)
					var b := Basis(Vector3.UP, az).scaled_local(Vector3(width_s, 1.0, depth_s))
					mm.set_instance_transform(vis_n, Transform3D(b, Vector3(px, WATER_Y + 0.024 + float(k) * 0.003, pz)))
					mm.set_instance_custom_data(vis_n, Color(ph, 0.0, base_ph + float(k) * 0.31, 0.12 * close_wave_a))
					vis_n += 1
		mm.visible_instance_count = vis_n

	# 2. Breaking Headland & Harbor Sea-Spray Mist Particles (3 staggered rising mist puffs per rock/breakwater!)
	var s_mmi: MultiMeshInstance3D = _mm_nodes.get("fx_sea_spray")
	if s_mmi != null and s_mmi.visible:
		var mm := s_mmi.multimesh
		var cap := _coastal_sprays.size() * 3
		if mm.instance_count != cap:
			mm.instance_count = cap
		var vis_n := 0
		if close_spray_a > 0.01:
			for i in range(_coastal_sprays.size()):
				var sp: Dictionary = _coastal_sprays[i]
				var sx: float = float(sp.x)
				var sz: float = float(sp.z)
				if absf(sx - _last_target.x) > hx or absf(sz - _last_target.z) > hz:
					continue
				var sy: float = float(sp.y)
				var dx: float = float(sp.dx)
				var dz: float = float(sp.dz)
				var base_ph: float = float(sp.phase)
				var bsc: float = float(sp.sc)
				for k in range(3):
					var ph := fmod(_time_sec * 0.58 + base_ph + float(k) * 0.33, 1.0)
					var jitter := (float(k) - 1.0) * 0.14
					var px := sx - dx * ph * 0.16 + (-dz) * jitter
					var pz := sz - dz * ph * 0.16 + dx * jitter
					var py := sy + 0.04 + sin(ph * PI) * 0.24 * bsc + ph * 0.06
					var psc := (0.20 + ph * 0.32) * bsc
					mm.set_instance_transform(vis_n, Transform3D(Basis.IDENTITY.scaled(Vector3(psc, psc, psc)), Vector3(px, py, pz)))
					mm.set_instance_custom_data(vis_n, Color(ph, 1.0, base_ph + float(k) * 0.23, 0.56 * close_spray_a))
					vis_n += 1
		mm.visible_instance_count = vis_n

	# 3. Sunlit Ocean & Bay Diamond Water Sparkles
	var g_mmi: MultiMeshInstance3D = _mm_nodes.get("fx_water_sparkle")
	if g_mmi != null and g_mmi.visible:
		var mm := g_mmi.multimesh
		var cap := _coastal_sparkles.size()
		if mm.instance_count != cap:
			mm.instance_count = cap
		var vis_n := 0
		if close_spark_a > 0.01:
			for i in range(_coastal_sparkles.size()):
				var sk: Dictionary = _coastal_sparkles[i]
				var kx: float = float(sk.x)
				var kz: float = float(sk.z)
				if absf(kx - _last_target.x) > hx or absf(kz - _last_target.z) > hz:
					continue
				var base_ph: float = float(sk.phase)
				var ph := fmod(_time_sec * 0.92 + base_ph * 3.7, 1.0)
				var sc: float = float(sk.sc) * (0.36 + 0.32 * sin(ph * PI))
				mm.set_instance_transform(vis_n, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), Vector3(kx, WATER_Y + 0.045, kz)))
				mm.set_instance_custom_data(vis_n, Color(ph, 2.0, base_ph, 0.48 * close_spark_a))
				vis_n += 1
		mm.visible_instance_count = vis_n

	# 4. Graceful Circling Coastal Seagulls (2 birds per bay/port thermal!)
	var b_mmi: MultiMeshInstance3D = _mm_nodes.get("fx_seagull")
	if b_mmi != null and b_mmi.visible:
		var mm := b_mmi.multimesh
		if _last_zoom < 12.0:
			if mm.visible_instance_count != 0:
				mm.visible_instance_count = 0
			return
		var cap := _coastal_gulls.size() * 2
		if mm.instance_count != cap:
			mm.instance_count = cap
		var vis_n := 0
		for i in range(_coastal_gulls.size()):
			var gl: Dictionary = _coastal_gulls[i]
			var cx: float = float(gl.cx)
			var cz: float = float(gl.cz)
			if absf(cx - _last_target.x) > hx or absf(cz - _last_target.z) > hz:
				continue
			var base_y: float = float(gl.y)
			var rad: float = float(gl.rad)
			var base_ph: float = float(gl.phase)
			var spd: float = float(gl.spd)
			for k in range(2):
				var ang := _time_sec * spd + base_ph + float(k) * 2.4
				var r_k := rad * (1.0 if k == 0 else 0.72)
				var px := cx + cos(ang) * r_k
				var pz := cz + sin(ang) * r_k
				var py := base_y + float(k) * 0.16 + sin(_time_sec * 2.1 + base_ph + float(k)) * 0.06
				var yaw := atan2(-sin(ang), cos(ang))
				var flap := 0.75 + 0.45 * sin(_time_sec * 8.5 + base_ph * 5.0 + float(k) * 1.9)
				var b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, 0.22)
				b = b.scaled_local(Vector3(0.56, flap * 0.56, 0.56))
				mm.set_instance_transform(vis_n, Transform3D(b, Vector3(px, py * 0.62, pz)))
				vis_n += 1
		mm.visible_instance_count = vis_n


func _step_clouds() -> void:
	var mmi: MultiMeshInstance3D = _mm_nodes.get("fx_cloud")
	if mmi == null or not mmi.visible:
		return
	var mm := mmi.multimesh
	var cap := _clouds.size() * 2
	if mm.instance_count != cap:
		mm.instance_count = cap
	var hx := maxf(_last_vis_h * 1.65, 140.0)
	var hz := maxf(_last_vis_h * 1.45, 120.0)
	var vis_n := 0
	for i in range(_clouds.size()):
		var c: Dictionary = _clouds[i]
		var cz := float(c.z)
		if absf(cz - _last_target.z) > hz:
			continue
		var cx := fposmod(float(c.x) + _time_sec * float(c.spd), MapCamera.BASE_W)
		var in_main := absf(cx - _last_target.x) <= hx
		var wx := cx + MapCamera.BASE_W if cx < WRAP_EDGE_LO else (cx - MapCamera.BASE_W if cx > WRAP_EDGE_HI else -99999.0)
		var in_wrap := wx > -50000.0 and absf(wx - _last_target.x) <= hx
		if not in_main and not in_wrap:
			continue
		var sc := float(c.sc)
		var b := Basis(Vector3.UP, float(c.rot)).scaled(Vector3(sc, sc, sc))
		if in_main:
			mm.set_instance_transform(vis_n, Transform3D(b, Vector3(cx, float(c.y), cz)))
			vis_n += 1
		if in_wrap:
			mm.set_instance_transform(vis_n, Transform3D(b, Vector3(wx, float(c.y), cz)))
			vis_n += 1
	mm.visible_instance_count = vis_n


# ── Imported 3D Military Units (Armies, Cavalry, Artillery & Naval Warships) ──
func _unit_faction_color(sim, cid: String) -> Color:
	if UNIT_UNIFORM_COLORS.has(cid):
		return UNIT_UNIFORM_COLORS[cid]
	if sim != null and sim.countries.has(cid):
		var cval = sim.countries[cid].get("color", null)
		var col: Color = cval if cval is Color else (Color(str(cval)) if cval != null and str(cval) != "" else Color("3a5e8c"))
		# Boost readability on 3D sunlit terrain without turning neon
		return Color.from_hsv(col.h, clampf(col.s * 1.12, 0.32, 0.82), clampf(col.v * 1.05, 0.36, 0.86), 1.0)
	return Color("3a5e8c")


func _region_anchor_base(layers, rid: String) -> Vector2:
	if layers != null and layers.region_index.has(rid):
		var rm: Dictionary = layers.region_index[rid]
		var c: Array = rm.get("center", [])
		if c.size() >= 2:
			return MapCamera.geo_to_base(Vector2(float(c[0]), float(c[1])))
	return Vector2(-9999.0, -9999.0)


func _compute_units_signature(sim) -> String:
	if sim == null:
		return ""
	var parts := PackedStringArray()
	parts.append(str(sim.player))
	parts.append(str(int(sim.world_state_rev)))
	parts.append(str(int(sim.topology_rev)))
	parts.append(str(_relief_ready))
	parts.append(str(_war_front_anchors.size()))
	if sim.conflict != null and not sim.conflict.state.is_empty():
		parts.append("C:%s:%s:%s" % [
			str(sim.conflict.state.get("phase", "")),
			str(sim.conflict.state.get("target", "")),
			str(sim.conflict.state.get("goal_region", "")),
		])
	for a in sim.armies:
		var u: Dictionary = a.get("units", {})
		var ap: Array = a.get("path", [])
		parts.append("A:%s:%s:%s:%d:%d:%d:%d:%d" % [
			str(a.get("id", "")),
			str(a.get("state", "")),
			str(ap[0]) if not ap.is_empty() else "",
			int(roundf(float(a.get("progress", 0.0)) * 20.0)),
			int(u.get("infantry", 0)),
			int(u.get("artillery", 0)),
			int(u.get("cavalry", 0)),
			int(a.get("unit_tiers", {}).get("infantry", 0)),
		])
	var has_dread_p: bool = "dreadnoughts" in sim.completed_tech
	for f in sim.fleets:
		var fu: Dictionary = f.get("units", {})
		var fp: Array = f.get("path", [])
		parts.append("F:%s:%s:%s:%d:%d:%d:%d:%s" % [
			str(f.get("id", "")),
			str(f.get("node", "")),
			str(fp[0]) if not fp.is_empty() else "",
			int(roundf(float(f.get("progress", 0.0)) * 20.0)),
			int(fu.get("frigates", 0)),
			int(fu.get("ironclads", 0)),
			1 if has_dread_p else 0,
			str(f.get("mission", "")),
		])
	return "|".join(parts)


func _push_unit_entry(mesh_key: String, bx: float, by_z: float, yaw: float, sc: float, col: Color,
		phase: float, is_march: bool, is_fight: bool, is_naval: bool, emits_smoke: bool = false) -> void:
	var wx: float = fposmod(bx, MapCamera.BASE_W)
	var wz: float = clampf(by_z, MapCamera.BASE_Y + 2.0, MapCamera.BASE_Y + MapCamera.BASE_H - 2.0)
	var wy: float = WATER_Y + 0.030 if is_naval else _ground_y(wx, wz)
	var flags: int = (1 if is_march else 0) | (2 if is_fight else 0) | (4 if is_naval else 0)
	var packed_a: float = float(flags) + clampf(fposmod(phase, 1.0), 0.0, 0.98)
	_unit_entries.append({
		"key": mesh_key,
		"pos": Vector3(wx, wy, wz),
		"yaw": yaw,
		"sc": sc,
		"custom": Color(col.r, col.g, col.b, packed_a),
		"naval": is_naval,
		"smoke": emits_smoke,
	})


func _rebuild_military_units(sim, layers) -> void:
	if sim == null or layers == null:
		return
	var sig := _compute_units_signature(sim)
	if sig == _units_sig and not _unit_entries.is_empty():
		_step_units()
		return
	_units_sig = sig
	_unit_entries.clear()

	var p_cid: String = str(sim.player)
	var p_col: Color = _unit_faction_color(sim, p_cid)
	var in_war: bool = (sim.conflict != null and not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "war")
	var war_target: String = str(sim.conflict.state.get("target", "")) if in_war else ""
	var war_goal: String = str(sim.conflict.state.get("goal_region", "")) if in_war else ""
	var goal_base: Vector2 = _region_anchor_base(layers, war_goal) if war_goal != "" else Vector2(-9999.0, -9999.0)

	var enemy_regions: Dictionary = {}
	if in_war and war_target != "":
		for rid_e in sim.owners:
			if str(sim.owners[rid_e]) == war_target:
				enemy_regions[str(rid_e)] = true
	var friendlies: Array = MilitaryEngine._supply_friendlies(sim) if in_war else []

	# 1. Player / Observer Combined-Arms Field Armies (Infantry + Artillery + Cavalry corps)
	var occupied_rids: Dictionary = {}
	for ai in range(sim.armies.size()):
		var army: Dictionary = sim.armies[ai]
		var cur_rid: String = str(army.get("state", ""))
		var p0 := _region_anchor_base(layers, cur_rid)
		if p0.x < -9000.0:
			continue
		occupied_rids[cur_rid] = int(occupied_rids.get(cur_rid, 0)) + 1
		var slot_idx: int = int(occupied_rids[cur_rid]) - 1
		var apath: Array = army.get("path", [])
		var is_march: bool = not apath.is_empty()
		var by_sea: bool = bool(army.get("by_sea", false)) and is_march and apath.size() <= maxi(1, int(army.get("sea_hops", 1)))
		var anchor := p0
		var yaw: float = 0.35
		if is_march:
			var p1 := _region_anchor_base(layers, str(apath[0]))
			if p1.x > -9000.0:
				var dx: float = fposmod((p1.x - p0.x) + MapCamera.BASE_W * 0.5, MapCamera.BASE_W) - MapCamera.BASE_W * 0.5
				var dz: float = p1.y - p0.y
				var prog: float = clampf(float(army.get("progress", 0.0)), 0.0, 1.0)
				anchor = Vector2(fposmod(p0.x + dx * prog, MapCamera.BASE_W), p0.y + dz * prog)
				if dx * dx + dz * dz > 1e-4:
					yaw = atan2(dx, dz)
		else:
			# Offset slightly from city center & separate multiple armies stationed in the same state
			var ang_off: float = 0.72 + float(slot_idx) * 2.15
			var cand_pos := p0 + Vector2(cos(ang_off) * 0.62, sin(ang_off) * 0.52)
			if _is_land(cand_pos.x, cand_pos.y):
				anchor = cand_pos
			if in_war and goal_base.x > -9000.0:
				var dx_g: float = fposmod((goal_base.x - anchor.x) + MapCamera.BASE_W * 0.5, MapCamera.BASE_W) - MapCamera.BASE_W * 0.5
				var dz_g: float = goal_base.y - anchor.y
				if dx_g * dx_g + dz_g * dz_g > 0.01:
					yaw = atan2(dx_g, dz_g)

		var is_fight: bool = in_war and (not is_march) and MilitaryEngine._army_at_front(sim, cur_rid, enemy_regions, friendlies)
		var units: Dictionary = army.get("units", {})
		var n_inf: int = int(units.get("infantry", 0))
		var n_art: int = int(units.get("artillery", 0))
		var n_cav: int = int(units.get("cavalry", 0))
		var tot_b: int = maxi(1, n_inf + n_art + n_cav)
		var base_sc: float = 1.02 + clampf(sqrt(float(tot_b)) * 0.048, 0.0, 0.34)
		var phase: float = fmod(float(ai) * 0.37 + float(absi(str(army.get("id", "")).hash()) % 100) * 0.01, 1.0)

		if by_sea and not _is_land(anchor.x, anchor.y):
			# Dedicated 3D Amphibious Troop Transport Steamer convoy crossing the ocean
			_push_unit_entry("unit_ship_transport", anchor.x, anchor.y, yaw, base_sc * 0.96, p_col, phase, true, false, true, true)
			continue

		var fwd := Vector2(sin(yaw), cos(yaw))
		var right := Vector2(cos(yaw), -sin(yaw))
		var inf_tier: int = int(army.get("unit_tiers", {}).get("infantry", 0))
		var inf_mesh: String = "unit_infantry_trench" if inf_tier >= 2 else "unit_infantry_line"
		_push_unit_entry(inf_mesh, anchor.x, anchor.y, yaw, base_sc, p_col, phase, is_march, is_fight, false, is_fight)
		if n_art > 0:
			var ap := anchor + right * (0.48 * base_sc) - fwd * (0.20 * base_sc)
			if _is_land(ap.x, ap.y):
				_push_unit_entry("unit_artillery", ap.x, ap.y, yaw, base_sc * 0.92, p_col, fmod(phase + 0.27, 1.0), is_march, is_fight, false, is_fight)
		if n_cav > 0:
			var cp := anchor - right * (0.48 * base_sc) + fwd * (0.14 * base_sc)
			if _is_land(cp.x, cp.y):
				_push_unit_entry("unit_cavalry", cp.x, cp.y, yaw, base_sc * 0.94, p_col, fmod(phase + 0.53, 1.0), is_march, is_fight, false, false)

	# 2. Player / Observer Naval Squadrons (Frigates & Ironclad/Dreadnought Battleships)
	var sea_nodes: Dictionary = MilitaryEngine.SEA_NODES
	for fi in range(sim.fleets.size()):
		var fl: Dictionary = sim.fleets[fi]
		var fnode: String = str(fl.get("node", ""))
		if not sea_nodes.has(fnode):
			continue
		var fp0: Vector2 = MapCamera.geo_to_base(sea_nodes[fnode])
		var fpath: Array = fl.get("path", [])
		var is_sailing: bool = not fpath.is_empty()
		var fpos := fp0
		var fyaw: float = 0.45
		if is_sailing and sea_nodes.has(str(fpath[0])):
			var fp1: Vector2 = MapCamera.geo_to_base(sea_nodes[str(fpath[0])])
			var dx_f: float = fposmod((fp1.x - fp0.x) + MapCamera.BASE_W * 0.5, MapCamera.BASE_W) - MapCamera.BASE_W * 0.5
			var dz_f: float = fp1.y - fp0.y
			var fprog: float = clampf(float(fl.get("progress", 0.0)), 0.0, 1.0)
			fpos = Vector2(fposmod(fp0.x + dx_f * fprog, MapCamera.BASE_W), fp0.y + dz_f * fprog)
			if dx_f * dx_f + dz_f * dz_f > 1e-4:
				fyaw = atan2(dx_f, dz_f)
		var funits: Dictionary = fl.get("units", {})
		var n_frig: int = int(funits.get("frigates", 0))
		var n_iron: int = int(funits.get("ironclads", 0))
		var tot_s: int = maxi(1, n_frig + n_iron)
		var fsc: float = 0.84 + clampf(sqrt(float(tot_s)) * 0.04, 0.0, 0.28)
		var fph: float = fmod(float(fi) * 0.41 + 0.19, 1.0)
		var ffwd := Vector2(sin(fyaw), cos(fyaw))
		var fright := Vector2(cos(fyaw), -sin(fyaw))
		var has_dread: bool = ("dreadnoughts" in sim.completed_tech) or (int(fl.get("unit_tiers", {}).get("ironclads", 0)) >= 2)
		if n_iron > 0:
			var cap_ship_key: String = "unit_warship_dreadnought" if has_dread else "unit_warship_ironclad"
			_push_unit_entry(cap_ship_key, fpos.x, fpos.y, fyaw, fsc * (1.10 if has_dread else 1.04), p_col, fph, is_sailing, in_war, true, true)
			if has_dread and n_iron >= 4:
				var wing_ic := fpos - fright * (0.56 * fsc) - ffwd * (0.36 * fsc)
				_push_unit_entry("unit_warship_ironclad", wing_ic.x, wing_ic.y, fyaw, fsc * 0.94, p_col, fmod(fph + 0.58, 1.0), is_sailing, in_war, true, true)
			if n_frig > 0:
				var esc := fpos + fright * (0.52 * fsc) - ffwd * (0.34 * fsc)
				_push_unit_entry("unit_warship_frigate", esc.x, esc.y, fyaw, fsc * 0.88, p_col, fmod(fph + 0.35, 1.0), is_sailing, in_war, true, false)
		else:
			_push_unit_entry("unit_warship_frigate", fpos.x, fpos.y, fyaw, fsc, p_col, fph, is_sailing, in_war, true, false)
			if n_frig >= 8:
				var wing := fpos - fright * (0.50 * fsc) - ffwd * (0.32 * fsc)
				_push_unit_entry("unit_warship_frigate", wing.x, wing.y, fyaw, fsc * 0.86, p_col, fmod(fph + 0.48, 1.0), is_sailing, in_war, true, false)

	# 3. Opposing Active War Frontline Armies (Player War + All Active AI-vs-AI Wars!)
	for wi in range(_war_front_anchors.size()):
		var wf: Dictionary = _war_front_anchors[wi]
		var p_mid: Vector2 = wf.mid
		var nrm: Vector2 = wf.nrm
		var tang: Vector2 = wf.tang
		var oa: String = str(wf.oa)
		var ob: String = str(wf.ob)
		var ra: String = str(wf.ra)
		var rb: String = str(wf.rb)
		# Match which side of the normal corresponds to oa vs ob using region anchors
		var ca_pos := _region_anchor_base(layers, ra)
		var side_a := 1.0
		if ca_pos.x > -9000.0:
			var to_a := ca_pos - p_mid
			side_a = 1.0 if to_a.dot(nrm) >= 0.0 else -1.0
		var pairs := [[oa, side_a], [ob, -side_a]]
		for s_idx in range(2):
			var cid_w: String = str(pairs[s_idx][0])
			var s_sign: float = float(pairs[s_idx][1])
			var pos_inf := p_mid + nrm * (s_sign * 0.42) + tang * (0.18 if s_idx == 0 else -0.18)
			if not _is_land(pos_inf.x, pos_inf.y):
				continue
			# Face directly across the frontline toward the opposing army!
			var face_dir := -nrm * s_sign
			var wyaw := atan2(face_dir.x, face_dir.y)
			var wcol := _unit_faction_color(sim, cid_w)
			var wph := fmod(float(wi) * 0.29 + float(s_idx) * 0.51, 1.0)
			var cm_w: Dictionary = sim.countries.get(cid_w, {})
			var w_trench: bool = (int(cm_w.get("tech_tier", 2)) <= 1 and int(sim.week) >= 1560)
			_push_unit_entry("unit_infantry_trench" if w_trench else "unit_infantry_line", pos_inf.x, pos_inf.y, wyaw, 0.80, wcol, wph, false, true, false, true)
			var pos_art := p_mid + nrm * (s_sign * 0.86) - tang * (0.28 if s_idx == 0 else -0.28)
			if _is_land(pos_art.x, pos_art.y):
				_push_unit_entry("unit_artillery", pos_art.x, pos_art.y, wyaw, 0.76, wcol, fmod(wph + 0.33, 1.0), false, true, false, true)

	# 3b. Overseas War Target Defender Garrison (e.g., Qing defending Canton in Opium War when no land frontline exists)
	if in_war and war_target != "" and goal_base.x > -9000.0:
		var ec_col := _unit_faction_color(sim, war_target)
		var dp := goal_base + Vector2(-0.55, 0.38)
		if not _is_land(dp.x, dp.y):
			dp = goal_base
		_push_unit_entry("unit_infantry_line", dp.x, dp.y, -0.45, 0.84, ec_col, 0.22, false, true, false, true)
		var da_p := dp + Vector2(0.42, -0.18)
		if _is_land(da_p.x, da_p.y):
			_push_unit_entry("unit_artillery", da_p.x, da_p.y, -0.45, 0.78, ec_col, 0.61, false, true, false, true)

	# 4. World AI Capital Garrisons & Major AI Naval Squadrons (makes the living 3D world feel militarized globally!)
	var ai_garrisons := 0
	var used_ports: Dictionary = {}
	for f_pl in sim.fleets:
		used_ports[str(f_pl.get("node", ""))] = true
	for cid_ai in sim.countries:
		var c_s: String = str(cid_ai)
		if c_s == p_cid or sim.is_country_extinct(c_s):
			continue
		var cm: Dictionary = sim.countries[c_s]
		if bool(cm.get("decentralized", false)):
			continue
		var arm_n: int = int(cm.get("army", 0))
		var nav_n: int = int(cm.get("navy", 0))
		if arm_n < 10 and nav_n < 20:
			continue
		var acol := _unit_faction_color(sim, c_s)
		var h_seed: float = float(absi(c_s.hash()) % 1000) * 0.001
		if arm_n >= 10 and ai_garrisons < 72:
			var cap_rid: String = str(cm.get("default_region", ""))
			if cap_rid == "" or str(sim.owners.get(cap_rid, "")) != c_s:
				for rk in sim.owners:
					if str(sim.owners[rk]) == c_s:
						cap_rid = str(rk)
						break
			var cap_b := _region_anchor_base(layers, cap_rid)
			if cap_b.x > -9000.0:
				var g_ang: float = h_seed * TAU
				var gp := cap_b + Vector2(cos(g_ang) * 0.78, sin(g_ang) * 0.62)
				if not _is_land(gp.x, gp.y):
					gp = cap_b
				var g_sc: float = 0.72 + clampf(sqrt(float(arm_n)) * 0.025, 0.0, 0.22)
				var g_yaw: float = -0.3 + h_seed * 0.8
				var ai_trench: bool = (int(cm.get("tech_tier", 3)) <= 1 and int(sim.week) >= 1560)
				_push_unit_entry("unit_infantry_trench" if ai_trench else "unit_infantry_line", gp.x, gp.y, g_yaw, g_sc, acol, h_seed, false, false, false, false)
				if arm_n >= 35:
					var cp_ai := gp + Vector2(-0.44, 0.20)
					if _is_land(cp_ai.x, cp_ai.y):
						_push_unit_entry("unit_cavalry", cp_ai.x, cp_ai.y, g_yaw, g_sc * 0.88, acol, fmod(h_seed + 0.4, 1.0), false, false, false, false)
				if arm_n >= 55:
					var ap_ai := gp + Vector2(0.44, -0.22)
					if _is_land(ap_ai.x, ap_ai.y):
						_push_unit_entry("unit_artillery", ap_ai.x, ap_ai.y, g_yaw, g_sc * 0.86, acol, fmod(h_seed + 0.7, 1.0), false, false, false, false)
				ai_garrisons += 1
		if nav_n >= 20:
			var pnode: String = str(MilitaryEngine.COUNTRY_SEA_PORTS.get(c_s, ""))
			if pnode != "" and sea_nodes.has(pnode):
				var sn_cnt: int = int(used_ports.get(pnode, 0))
				if sn_cnt < 3:
					used_ports[pnode] = sn_cnt + 1
					var sp_base: Vector2 = MapCamera.geo_to_base(sea_nodes[pnode])
					var off_a: float = float(sn_cnt) * 2.1 + h_seed * 1.2
					var ship_p := sp_base + Vector2(cos(off_a) * (0.75 + float(sn_cnt) * 0.45), sin(off_a) * 0.55)
					var ai_techs: Array = cm.get("tech", [])
					var has_dread_ai: bool = ("dreadnoughts" in ai_techs) or (int(sim.week) >= 2800 and int(cm.get("tech_tier", 3)) <= 1)
					var has_iron: bool = has_dread_ai or ("ironclad" in ai_techs) or (int(sim.week) >= 1560 and int(cm.get("tech_tier", 3)) <= 2)
					var w_mesh: String = "unit_warship_dreadnought" if has_dread_ai else ("unit_warship_ironclad" if has_iron else "unit_warship_frigate")
					_push_unit_entry(w_mesh, ship_p.x, ship_p.y, h_seed * TAU, 0.86 if has_dread_ai else 0.82, acol, h_seed, false, false, true, has_iron)

	_step_units()


func _step_units() -> void:
	_unit_smoke_pts.clear()
	var buckets: Dictionary = {}
	for k in UNIT_MESH_KEYS:
		buckets[k] = []

	var hx := maxf(_last_vis_h * 1.55, 110.0)
	var hz := maxf(_last_vis_h * 1.45, 95.0)
	# Gentle camera-adaptive tabletop scale so soldiers stay heroic & clear at 12x..24x and finely scaled at 40x+
	# Phase 1 (Stage-0 evidence): above 48x apply an extra shrink so tokens stay near-constant
	# on screen instead of growing into building-sized toys (old 0.82 floor locked from ~45x up).
	var zoom_scale_mod: float = clampf(pow(28.0 / maxf(_last_zoom, 9.0), 0.38), 0.82, 1.62)
	if _last_zoom > 48.0:
		zoom_scale_mod *= clampf(pow(48.0 / _last_zoom, 0.65), 0.38, 1.0)

	for u in _unit_entries:
		var pos: Vector3 = u.pos
		if absf(pos.z - _last_target.z) > hz:
			continue
		var in_main := absf(pos.x - _last_target.x) <= hx
		var wx := pos.x + MapCamera.BASE_W if pos.x < WRAP_EDGE_LO else (pos.x - MapCamera.BASE_W if pos.x > WRAP_EDGE_HI else -99999.0)
		var in_wrap := wx > -50000.0 and absf(wx - _last_target.x) <= hx
		if not in_main and not in_wrap:
			continue
		var sc: float = float(u.sc) * zoom_scale_mod
		var yaw: float = float(u.yaw)
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
		var arr: Array = buckets[str(u.key)]
		var emits: bool = bool(u.smoke)
		var is_naval: bool = bool(u.naval)
		if in_main:
			arr.append([Transform3D(b, pos), u.custom])
			if emits:
				_unit_smoke_pts.append(pos + Vector3(sin(yaw) * 0.25 * sc, (0.48 if is_naval else 0.32) * sc, cos(yaw) * 0.25 * sc))
		if in_wrap:
			var wpos := Vector3(wx, pos.y, pos.z)
			arr.append([Transform3D(b, wpos), u.custom])
			if emits:
				_unit_smoke_pts.append(wpos + Vector3(sin(yaw) * 0.25 * sc, (0.48 if is_naval else 0.32) * sc, cos(yaw) * 0.25 * sc))

	for k in UNIT_MESH_KEYS:
		var mmi: MultiMeshInstance3D = _mm_nodes.get(k)
		if mmi == null:
			continue
		var mm := mmi.multimesh
		var list: Array = buckets[k]
		var n := list.size()
		if mm.instance_count < n:
			mm.instance_count = maxi(n, 8)
		for i in range(n):
			var item: Array = list[i]
			mm.set_instance_transform(i, item[0])
			mm.set_instance_custom_data(i, item[1])
		mm.visible_instance_count = n
