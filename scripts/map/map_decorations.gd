extends RefCounted
## Cartographic tabletop frame, brass degree ruler, maritime sea lanes, serif map typography, cities, and 3D vignettes.

const Data = preload("res://scripts/game_data.gd")
const MapCamera = preload("res://scripts/map/map_camera.gd")
const MapLayers = preload("res://scripts/map/map_layers.gd")
const Flags = preload("res://scripts/ui/flags.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")

# 3D 接管阈值调整至中景洲际高度（3.20 / 5.60），标签 LOD 曲线同比例对齐，无缝衔接 2D 与 3D。
const LOD_ZOOM_SCALE := 2.2

static func lod_zoom(z: float) -> float:
	return z / LOD_ZOOM_SCALE

const SEA_NODES := {
	"nyc": Vector2(-72.50, 29.50),
	"carib": Vector2(-78.50, 4.50),
	"mid_atl": Vector2(-34.50, 24.50),
	"cape_verde": Vector2(-26.50, 4.50),
	"channel": Vector2(-4.50, 40.50),
	"north_sea": Vector2(2.50, 48.50),
	"baltic": Vector2(19.50, 51.50),
	"gibraltar": Vector2(-6.50, 23.50),
	"med_mid": Vector2(14.50, 23.50),
	"suez": Vector2(32.50, 19.50),
	"aden": Vector2(45.50, -1.50),
	"pernambuco": Vector2(-34.50, -23.50),
	"rio": Vector2(-39.50, -36.50),
	"cape_town": Vector2(18.50, -50.50),
	"horn": Vector2(-66.50, -73.50),
	"valparaiso": Vector2(-73.50, -40.50),
	"san_fran": Vector2(-125.50, 28.50),
	"hawaii": Vector2(-157.50, 5.50),
	"north_pac": Vector2(-175.50, 32.50),
	"west_pac": Vector2(158.50, 12.50),
	"s_pacific": Vector2(-137.50, -27.50),
	"tasman": Vector2(162.50, -43.50),
	"madagascar": Vector2(48.50, -37.50),
	"bombay": Vector2(71.50, 6.50),
	"malacca": Vector2(100.30, -9.60),
	"sunda_bypass": Vector2(104.20, -19.50),
	"canton": Vector2(114.50, 7.50),
	"yokohama": Vector2(141.50, 23.50),
	"panama": Vector2(-80.50, -3.50),
	"finisterre": Vector2(-12.50, 32.50),
	"ceylon": Vector2(79.50, -7.50),
	"singapore": Vector2(106.50, -13.50),
	"indochina_offshore": Vector2(112.50, -4.50),
}

const SEA_EDGES := [
	["nyc", "mid_atl"], ["mid_atl", "channel"], ["channel", "north_sea"], ["north_sea", "baltic"],
	["channel", "finisterre"], ["finisterre", "gibraltar"], ["gibraltar", "med_mid"],
	["nyc", "carib"], ["carib", "mid_atl"], ["carib", "pernambuco"], ["pernambuco", "rio"],
	["pernambuco", "cape_town"], ["mid_atl", "cape_verde"], ["cape_verde", "pernambuco"],
	["cape_verde", "cape_town"], ["rio", "horn"], ["horn", "valparaiso"],
	["valparaiso", "san_fran"], ["san_fran", "hawaii"], ["san_fran", "north_pac"],
	["north_pac", "yokohama"], ["north_pac", "hawaii"], ["hawaii", "west_pac"],
	["west_pac", "yokohama"], ["hawaii", "s_pacific"], ["s_pacific", "valparaiso"],
	["s_pacific", "tasman"], ["tasman", "singapore"], ["cape_town", "madagascar"],
	["madagascar", "aden"], ["madagascar", "bombay"], ["aden", "bombay"],
	["bombay", "ceylon"], ["ceylon", "malacca"], ["malacca", "singapore"],
	["ceylon", "sunda_bypass"], ["sunda_bypass", "singapore"],
	["singapore", "indochina_offshore"], ["indochina_offshore", "canton"],
	["canton", "yokohama"], ["canton", "west_pac"],
]
const BYPASS_EDGES := {
	"ceylon|sunda_bypass": true,
	"sunda_bypass|singapore": true,
}

const SUEZ_EDGES := [["med_mid", "suez"], ["suez", "aden"]]
const PANAMA_EDGES := [["carib", "panama"], ["panama", "valparaiso"]]
const SUEZ_CORRIDOR := [Vector2(32.3, 25.0), Vector2(32.39, 19.73), Vector2(34.0, 16.5), Vector2(38.5, 12.5), Vector2(41.5, 6.0), Vector2(45.0, 0.0)]
const PANAMA_CORRIDOR := [Vector2(-79.9, -0.5), Vector2(-80.36, -3.15), Vector2(-82.0, -7.5)]

# Pre-authored pure-water sea-lane waypoints (static ocean network; opening Suez/Panama ONLY adds canal connector edges!)
const SEA_EDGE_WAYPOINTS := {
	"mid_atl|channel": [Vector2(-19.50, 39.50)],
	"channel|north_sea": [Vector2(0.50, 42.50), Vector2(1.50, 42.50), Vector2(2.50, 45.50)],
	"north_sea|baltic": [Vector2(10.80, 48.00), Vector2(12.15, 47.50), Vector2(15.50, 49.50), Vector2(18.50, 50.50)],
	"finisterre|gibraltar": [Vector2(-9.50, 25.50)],
	"gibraltar|med_mid": [Vector2(-6.50, 24.50), Vector2(9.50, 26.50), Vector2(12.50, 25.50)],
	"nyc|carib": [Vector2(-73.50, 9.50), Vector2(-74.50, 6.50), Vector2(-76.50, 4.50)],
	"carib|mid_atl": [Vector2(-76.50, 4.50), Vector2(-68.50, 11.50)],
	"carib|pernambuco": [Vector2(-45.50, -7.50), Vector2(-34.50, -18.50)],
	"cape_verde|cape_town": [Vector2(8.50, -40.50)],
	"horn|valparaiso": [Vector2(-64.50, -73.80), Vector2(-65.50, -75.50), Vector2(-72.50, -75.50), Vector2(-76.50, -69.50), Vector2(-74.50, -42.50)],
	"san_fran|hawaii": [Vector2(-155.50, 5.50)],
	"tasman|singapore": [Vector2(142.50, -23.50), Vector2(129.50, -21.50), Vector2(126.50, -20.50), Vector2(111.50, -18.50)],
	"cape_town|madagascar": [Vector2(40.50, -45.50)],
	"madagascar|aden": [Vector2(52.50, -24.50), Vector2(51.50, -0.50)],
	"bombay|ceylon": [Vector2(76.50, -5.50)],
	# Primary Malacca Strait & Singapore Strait corridor (0 land hits, direct India <-> East Asia trunk!)
	"ceylon|malacca": [Vector2(94.50, -6.40), Vector2(97.50, -6.80), Vector2(99.40, -8.50)],
	"malacca|singapore": [Vector2(101.20, -10.50), Vector2(102.20, -11.00), Vector2(103.00, -11.55), Vector2(103.50, -11.82), Vector2(104.08, -11.84), Vector2(104.14, -11.80), Vector2(104.38, -11.76), Vector2(104.70, -11.80), Vector2(105.50, -12.00)],
	# Optional Sunda Strait / South-Sumatra bypass lane (used when Malacca levies heavy tolls or military closure!)
	"ceylon|sunda_bypass": [Vector2(92.50, -11.80), Vector2(99.00, -17.50)],
	"sunda_bypass|singapore": [Vector2(105.10, -19.12), Vector2(105.85, -19.05), Vector2(106.02, -18.88), Vector2(106.55, -18.82), Vector2(107.05, -18.00), Vector2(107.40, -16.20), Vector2(107.20, -14.80)],
	"canton|yokohama": [Vector2(127.50, 17.50)],
	"med_mid|suez": [Vector2(31.50, 20.50)],
	"suez|aden": [Vector2(34.50, 16.10), Vector2(36.50, 13.50), Vector2(38.50, 7.50), Vector2(41.50, 4.50), Vector2(45.50, -0.50)],
	"carib|panama": [Vector2(-78.50, -1.50)],
	"panama|valparaiso": [Vector2(-79.50, -6.50), Vector2(-82.50, -19.50)],
}

const PARTNER_PORTS := {
	"USA": "nyc", "ONT": "nyc", "QUE": "nyc", "NBS": "nyc", "NSC": "nyc", "NFL": "nyc", "HBC": "nyc",
	"GBR": "channel", "FRA": "channel", "BEL": "channel",
	"PRU": "baltic", "RUS": "baltic", "SWE": "baltic", "FIN": "baltic", "KRA": "baltic",
	"NET": "north_sea", "DEN": "north_sea", "NOR": "north_sea", "HAN": "north_sea", "HAM": "north_sea", "BRE": "north_sea", "LUB": "north_sea", "OLD": "north_sea", "MEC": "north_sea",
	"SPA": "gibraltar", "POR": "gibraltar", "MOR": "gibraltar",
	"AUS": "med_mid", "TUR": "med_mid", "SAR": "med_mid", "SIC": "med_mid", "PAP": "med_mid", "TUS": "med_mid", "MOD": "med_mid", "PRM": "med_mid", "LUC": "med_mid", "GRE": "med_mid", "ION": "med_mid", "SER": "med_mid", "WAL": "med_mid", "MOL": "med_mid", "EGY": "med_mid", "TUN": "med_mid", "ALD": "med_mid", "CON": "med_mid", "TRI": "med_mid",
	"BRZ": "rio", "ARG": "rio", "URU": "rio", "PAR": "rio",
	"MEX": "carib", "CLM": "carib", "TEX": "carib", "VNZ": "carib", "HAI": "carib", "UCA": "carib", "CUB": "carib",
	"CHL": "valparaiso", "NPU": "valparaiso", "SPU": "valparaiso", "BOL": "valparaiso", "ECU": "valparaiso",
	"SAF": "cape_town", "ZUL": "cape_town", "ASH": "cape_town", "BEN": "cape_town", "OYO": "cape_town", "TRN": "cape_town", "ORA": "cape_town",
	"OMA": "aden", "LAH": "aden", "ZAI": "aden", "KAT": "aden", "MAH": "aden", "SHW": "aden", "GJM": "aden", "BGM": "aden", "MAD": "madagascar",
	"BIC": "bombay", "PER": "bombay", "PAN": "bombay", "MYS": "bombay", "HYD": "bombay", "TRA": "bombay", "BAR": "bombay", "SIN": "bombay", "AWA": "bombay", "GWA": "bombay", "IND": "bombay", "NAG": "bombay", "KAB": "bombay", "HER": "bombay", "KND": "bombay",
	"SIA": "malacca", "DEI": "malacca", "BUR": "malacca", "JOH": "malacca", "CAM": "malacca", "BRU": "malacca", "ACE": "malacca",
	"CHI": "canton", "DAI": "canton", "PHI": "canton", "RYU": "canton",
	"JAP": "yokohama", "KOR": "yokohama",
	"ALK": "san_fran", "NSW": "hawaii", "TAS": "hawaii", "HAW": "hawaii",
}

const LABEL_LOD_COUNT := 8

var _sea_adj: Dictionary = {}
var _capital_names: Dictionary = {}
var _smoke_phase: float = 0.0
var _route_cache: Dictionary = {}
var _char_widths: Dictionary = {}
var _str_widths: Dictionary = {}
var _unit_char_w: Dictionary = {}
var _map_font: Font = null
var _country_glyph_cache: Dictionary = {}
var _region_cand_cache_font: int = 0
var _region_cand_cache: Dictionary = {}
var _badge_widths: Dictionary = {}
var _lbl3d_widths: Dictionary = {}
var _tri_pts := PackedVector2Array()
var _tri_cols := PackedColorArray()
var _line_pts := PackedVector2Array()
var _line_cols := PackedColorArray()
var _unit_10 := PackedVector2Array()
var _prop_cam := MapCamera.new()


func init_lookups(countries: Dictionary) -> void:
	_ensure_unit_10()
	_route_cache.clear()
	_capital_names.clear()
	for cid in countries:
		var cap: String = str(countries[cid].get("capital", ""))
		if cap != "":
			_capital_names[cap] = true

	_sea_adj.clear()
	for k in SEA_NODES:
		_sea_adj[k] = []
	for edge in SEA_EDGES:
		_sea_adj[edge[0]].append(edge[1])
		_sea_adj[edge[1]].append(edge[0])


func step_animation(delta: float) -> void:
	_smoke_phase = fmod(_smoke_phase + delta * 0.45, 100.0)


func draw_desk_backdrop(canvas: CanvasItem, view_size: Vector2) -> void:
	# Rich mahogany / dark walnut cartographer's desk behind world map sheet
	canvas.draw_rect(Rect2(Vector2.ZERO, view_size), Color("1a1410"))
	var plank_h := 56.0
	var y := 0.0
	var idx := 0
	while y < view_size.y:
		var shade := 0.015 if idx % 2 == 0 else -0.01
		var c := Color(0.11 + shade, 0.08 + shade * 0.7, 0.06 + shade * 0.5)
		canvas.draw_rect(Rect2(0.0, y, view_size.x, plank_h - 1.0), c)
		canvas.draw_line(Vector2(0.0, y + plank_h - 1.0), Vector2(view_size.x, y + plank_h - 1.0), Color(0.05, 0.03, 0.02, 0.8), 1.5)
		y += plank_h
		idx += 1
	# Warm overhead lamp vignette around center of map table
	var cx := view_size.x * 0.5
	var cy := view_size.y * 0.5
	canvas.draw_circle(Vector2(cx, cy), view_size.x * 0.46, Color(0.28, 0.21, 0.14, 0.14))


func draw_map_frame(canvas: CanvasItem, camera: MapCamera, theme, ox: float, vw: float = 1600.0, vh: float = 1000.0, right_panel_open: bool = true) -> void:
	var ar := camera.atlas_rect()
	var sp := camera.screen_pan(ox)
	var sx := sp.x
	var sy := sp.y
	var bar_h := 7.0
	var show_top := ar.position.y + sy >= -24.0 and ar.position.y - bar_h - 14.0 + sy <= vh + 24.0
	var show_bot := ar.position.y + ar.size.y + bar_h + 14.0 + sy >= -24.0 and ar.position.y + ar.size.y + sy <= vh + 24.0
	if not show_top and not show_bot:
		return

	# Drop shadow beneath parchment world sheet onto walnut desk
	if show_top:
		canvas.draw_rect(Rect2(ar.position.x, ar.position.y - 9.0, ar.size.x, 9.0), Color(0.03, 0.02, 0.01, 0.42))
	if show_bot:
		canvas.draw_rect(Rect2(ar.position.x, ar.position.y + ar.size.y, ar.size.x, 12.0), Color(0.03, 0.02, 0.01, 0.48))

	# Delicate engraved brass cartographic meridian border along top & bottom edges of map sheet
	var bars: Array[Rect2] = []
	var top_bar := Rect2(ar.position.x, ar.position.y - bar_h, ar.size.x, bar_h)
	var bot_bar := Rect2(ar.position.x, ar.position.y + ar.size.y, ar.size.x, bar_h)
	if show_top:
		bars.append(top_bar)
	if show_bot:
		bars.append(bot_bar)
	var min_lx := -sx - 40.0
	var max_lx := vw - sx + 40.0
	for bar in bars:
		canvas.draw_rect(bar, Color(0.11, 0.10, 0.09, 0.88))
		canvas.draw_line(bar.position, bar.position + Vector2(bar.size.x, 0.0), Color(0.68, 0.56, 0.34, 0.72), 1.0)
		canvas.draw_line(bar.position + Vector2(0.0, bar.size.y), bar.position + bar.size, Color(0.68, 0.56, 0.34, 0.72), 1.0)
		for lon in range(-180, 181, 15):
			var tx := camera.project(Vector2(lon, 0.0)).x
			if tx >= min_lx and tx <= max_lx:
				var major := (lon % 45 == 0)
				var tick_c := Color(0.84, 0.72, 0.48, 0.78 if major else 0.40)
				canvas.draw_line(Vector2(tx, bar.position.y + 1.0), Vector2(tx, bar.position.y + bar.size.y - 1.0), tick_c, 1.3 if major else 0.8)
		# Prime meridian & degree ticks drawn on wrapped tiles outside HUD zones
		var bar_sy := bar.position.y + sy
		var clear_top := bar == top_bar and bar_sy >= 94.0
		var clear_bot := bar == bot_bar and bar_sy + bar.size.y <= vh - 76.0
		if camera.zoom >= 0.85 and (clear_top or clear_bot):
			var deg_max_sx := (vw - 334.0) if right_panel_open else (vw - 14.0)
			for deg in range(-180, 180, 30):
				var tx := camera.project(Vector2(deg, 0.0)).x
				if tx < min_lx or tx > max_lx:
					continue
				var txt := "180°" if deg == -180 else ("0°" if deg == 0 else ("%d°%s" % [absi(deg), "W" if deg < 0 else "E"]))
				var tw: float = theme.measure(txt, 9, "numbers")
				var tsx := tx + sx
				if tsx - tw * 0.5 < 62.0 or tsx + tw * 0.5 > deg_max_sx:
					continue
				var ly := top_bar.position.y - 3.0 if bar == top_bar else bot_bar.position.y + bot_bar.size.y + 11.0
				theme.text(canvas, txt, Vector2(tx - tw * 0.5, ly), 9, Color(0.84, 0.76, 0.58, 0.62), "numbers")


func draw_graticule(canvas: CanvasItem, camera: MapCamera) -> void:
	var line_color := Color(0.24, 0.28, 0.25, 0.075)
	var major_color := Color(0.32, 0.28, 0.18, 0.13)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for lon in range(-180, 180, 30):
		var c := major_color if lon == 0 else line_color
		pts.append(camera.project(Vector2(lon, MapCamera.EXTENT[3])))
		pts.append(camera.project(Vector2(lon, MapCamera.EXTENT[1])))
		cols.append(c)
	for lat in [-60, -30, 0, 30, 60]:
		var c := major_color if lat == 0 else line_color
		pts.append(camera.project(Vector2(MapCamera.EXTENT[0], lat)))
		pts.append(camera.project(Vector2(MapCamera.EXTENT[2], lat)))
		cols.append(c)
	canvas.draw_multiline_colors(pts, cols, -1.0)


const TRADE_PARTNERS := ["GBR", "FRA", "CHI", "RUS", "MEX", "BRZ", "JAP", "AUS", "PRU", "TUR"]


func _active_trade_partners(sim, countries: Dictionary) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for tp in sim.trade_partners:
		var cid: String = str(tp.get("cid", ""))
		if cid != "" and cid != sim.player and countries.has(cid) and not (cid in sim.embargoes) and not seen.has(cid):
			seen[cid] = true
			out.append(cid)
	for extra_arr in [sim.trade_pacts, sim.treaty_ports, sim.power_bloc.get("members", []), TRADE_PARTNERS]:
		for cid in extra_arr:
			var s: String = str(cid)
			if s != "" and s != sim.player and countries.has(s) and not (s in sim.embargoes) and not seen.has(s):
				seen[s] = true
				out.append(s)
				if out.size() >= 10:
					return out
	return out


func draw_trade_routes(canvas: CanvasItem, camera: MapCamera, sim, countries: Dictionary, prominent: bool) -> void:
	_clear_mesh()
	_append_trade_routes_to_mesh(camera, sim, countries, prominent)
	_flush_mesh(canvas)


func _resolve_sea_port(cid: String, geo: Vector2, suez_open: bool, panama_open: bool) -> String:
	var mapped: String = str(PARTNER_PORTS.get(cid, ""))
	if mapped != "" and SEA_NODES.has(mapped):
		return mapped
	var best := ""
	var best_d := 1e12
	for k in SEA_NODES:
		if k == "suez" and not suez_open:
			continue
		if k == "panama" and not panama_open:
			continue
		var p: Vector2 = SEA_NODES[k]
		var dx := absf(p.x - geo.x)
		if dx > 180.0:
			dx = 360.0 - dx
		var dy := p.y - geo.y
		var d := dx * dx + dy * dy
		if d < best_d:
			best_d = d
			best = k
	return best


static func static_edge_points(from_id: String, to_id: String) -> Array:
	if not SEA_NODES.has(from_id) or not SEA_NODES.has(to_id):
		return []
	var out: Array = [SEA_NODES[from_id]]
	var fwd_key: String = from_id + "|" + to_id
	var rev_key: String = to_id + "|" + from_id
	if SEA_EDGE_WAYPOINTS.has(fwd_key):
		for wp in SEA_EDGE_WAYPOINTS[fwd_key]:
			out.append(wp)
	elif SEA_EDGE_WAYPOINTS.has(rev_key):
		var rev_arr: Array = SEA_EDGE_WAYPOINTS[rev_key]
		for ri in range(rev_arr.size() - 1, -1, -1):
			out.append(rev_arr[ri])
	out.append(SEA_NODES[to_id])
	return out


func _append_static_sea_lanes_to_mesh(camera: MapCamera, sim) -> void:
	var suez_open: bool = sim != null and ("build_suez" in sim.completed_decisions)
	var panama_open: bool = sim != null and ("build_panama" in sim.completed_decisions)
	# Authentic Victoria 3 parchment-ocean dashed sea lanes (pre-authored static network embedded directly in base map!)
	var lane_col := Color(0.28, 0.43, 0.59, 0.56)
	var bypass_col := Color(0.32, 0.45, 0.54, 0.36)
	var node_ring := Color(0.36, 0.45, 0.52, 0.72)
	var node_core := Color(0.76, 0.73, 0.66, 0.85)
	var canal_col := Color(0.84, 0.64, 0.24, 0.82)
	var dash_len: float = clampf(7.5 * sqrt(maxf(camera.zoom, 0.8)), 6.0, 14.0)
	var line_w: float = clampf(1.25 * sqrt(maxf(camera.zoom, 0.85)), 1.05, 2.2)

	for edge in SEA_EDGES:
		var ek: String = str(edge[0]) + "|" + str(edge[1])
		var is_bypass: bool = BYPASS_EDGES.has(ek) or BYPASS_EDGES.has(str(edge[1]) + "|" + str(edge[0]))
		var epts: Array = static_edge_points(str(edge[0]), str(edge[1]))
		for ei in range(epts.size() - 1):
			_append_wrapped_geo_dashed(camera, epts[ei], epts[ei + 1], bypass_col if is_bypass else lane_col, line_w * (0.82 if is_bypass else 1.0), dash_len * (1.15 if is_bypass else 1.0))

	if suez_open:
		for se in SUEZ_EDGES:
			var spts: Array = static_edge_points(str(se[0]), str(se[1]))
			for si in range(spts.size() - 1):
				_append_wrapped_geo_dashed(camera, spts[si], spts[si + 1], canal_col, line_w + 0.45, dash_len * 0.85)
	if panama_open:
		for pe in PANAMA_EDGES:
			var ppts: Array = static_edge_points(str(pe[0]), str(pe[1]))
			for pi in range(ppts.size() - 1):
				_append_wrapped_geo_dashed(camera, ppts[pi], ppts[pi + 1], canal_col, line_w + 0.45, dash_len * 0.85)

	var dot_r: float = clampf(2.4 * sqrt(maxf(camera.zoom, 0.85)), 2.0, 4.0)
	for k in SEA_NODES:
		if k == "suez" and not suez_open:
			continue
		if k == "panama" and not panama_open:
			continue
		var hp := camera.project(SEA_NODES[k])
		if k == "suez" or k == "panama":
			_push_circle(hp, dot_r * 1.45, Color("d8ab4c"))
			_push_circle(hp, dot_r * 0.72, Color("fff3cc"))
		else:
			_push_circle(hp, dot_r, node_ring)
			_push_circle(hp, dot_r * 0.48, node_core)


func _append_trade_routes_to_mesh(camera: MapCamera, sim, countries: Dictionary, prominent: bool, layers = null) -> void:
	_append_static_sea_lanes_to_mesh(camera, sim)
	if not prominent:
		return
	var from_meta: Dictionary = countries.get(sim.player, {})
	if from_meta.is_empty():
		return
	var suez_open: bool = "build_suez" in sim.completed_decisions
	var panama_open: bool = "build_panama" in sim.completed_decisions
	var base_col := Color(0.20, 0.50, 0.56, 0.62)
	var gold_col := Color(0.84, 0.64, 0.24, 0.82)
	var partners: Array = _active_trade_partners(sim, countries)
	var bloc_members: Array = sim.power_bloc.get("members", [])
	for pid in partners:
		var pts: Array = trade_route_geo(layers, sim, pid).slice(1)
		if pts.size() < 2:
			continue
		var is_special: bool = (pid in sim.trade_pacts) or (pid in sim.treaty_ports) or (pid in bloc_members)
		var r_col: Color = gold_col if is_special else base_col
		var r_w: float = 2.4 if is_special else 1.7
		for s_i in range(pts.size() - 1):
			_append_wrapped_geo_dashed(camera, pts[s_i], pts[s_i + 1], r_col, r_w, 9.0)


func _append_wrapped_geo_dashed(camera: MapCamera, ga: Vector2, gb: Vector2, color: Color, width: float, dash_len: float) -> void:
	var dx := gb.x - ga.x
	if absf(dx) <= 180.0:
		_append_dashed_segment(camera.project(ga), camera.project(gb), color, width, dash_len)
		return
	if dx > 180.0:
		var uw_bx := gb.x - 360.0
		var t_edge := (-180.0 - ga.x) / (uw_bx - ga.x)
		var edge_y := lerpf(ga.y, gb.y, clampf(t_edge, 0.0, 1.0))
		_append_dashed_segment(camera.project(ga), camera.project(Vector2(-180.0, edge_y)), color, width, dash_len)
		_append_dashed_segment(camera.project(Vector2(180.0, edge_y)), camera.project(gb), color, width, dash_len)
	else:
		var uw_bx := gb.x + 360.0
		var t_edge := (180.0 - ga.x) / (uw_bx - ga.x)
		var edge_y := lerpf(ga.y, gb.y, clampf(t_edge, 0.0, 1.0))
		_append_dashed_segment(camera.project(ga), camera.project(Vector2(180.0, edge_y)), color, width, dash_len)
		_append_dashed_segment(camera.project(Vector2(-180.0, edge_y)), camera.project(gb), color, width, dash_len)


func _sample_geo_polyline(pts: Array, t: float) -> Vector2:
	var segs: Array[float] = []
	var total := 0.0
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var dx := b.x - a.x
		if dx > 180.0:
			dx -= 360.0
		elif dx < -180.0:
			dx += 360.0
		var d := sqrt(dx * dx + (b.y - a.y) * (b.y - a.y))
		segs.append(d)
		total += d
	if total <= 0.01:
		return pts[0]
	var target := t * total
	var acc := 0.0
	for i in range(segs.size()):
		var seg := segs[i]
		if acc + seg >= target and seg > 0.001:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var dx := b.x - a.x
			if dx > 180.0:
				dx -= 360.0
			elif dx < -180.0:
				dx += 360.0
			var lt := (target - acc) / seg
			return Vector2(wrapf(a.x + dx * lt, -180.0, 180.0), lerpf(a.y, b.y, lt))
		acc += seg
	return pts[pts.size() - 1]


# ── 水域航线：粗网格陆地掩膜 + A* + 海岸接驳 + 运河走廊 ──────────
const WATER_STEP := 1.0
const WATER_GW := 360
const WATER_GH := 160
const FINE_STEP := 0.25
const FINE_GW := 1440
const FINE_GH := 640

var _water_grid: PackedByteArray = PackedByteArray()
var _safe_grid: PackedByteArray = PackedByteArray()
var _fine_land: PackedByteArray = PackedByteArray()
var _cell_safe_geo: Dictionary = {}
var _land_regions: Array = []
var _water_grid_ready := false
var _water_grid_rev := -1
var _water_layers = null
var _water_route_cache: Dictionary = {}


func _widx(gx: int, gy: int) -> int:
	return gy * WATER_GW + gx


func _fidx(fx: int, fy: int) -> int:
	return fy * FINE_GW + fx


func _geo_to_cell(g: Vector2) -> Vector2i:
	var lon: float = wrapf(g.x, -180.0, 180.0)
	var gx: int = clampi(int(floor((lon + 180.0) / WATER_STEP)), 0, WATER_GW - 1)
	var gy: int = clampi(int(floor((g.y + 80.0) / WATER_STEP)), 0, WATER_GH - 1)
	return Vector2i(gx, gy)


func _cell_geo(c: Vector2i) -> Vector2:
	return Vector2(-180.0 + (float(c.x) + 0.5) * WATER_STEP, -80.0 + (float(c.y) + 0.5) * WATER_STEP)


# 航线顶点：优先取格中心；若格中心压在真实陆地上，改用预存的不压陆偏移点。
func _route_vertex(c: Vector2i) -> Vector2:
	var idx: int = _widx(c.x, c.y)
	if _cell_safe_geo.has(idx):
		return _cell_safe_geo[idx]
	return _cell_geo(c)


func _geo_in_land(g: Vector2) -> bool:
	if _fine_land.size() == FINE_GW * FINE_GH:
		var lon: float = wrapf(g.x, -180.0, 180.0)
		var fx: int = clampi(int(floor((lon + 180.0) / FINE_STEP)), 0, FINE_GW - 1)
		var fy: int = clampi(int(floor((g.y + 80.0) / FINE_STEP)), 0, FINE_GH - 1)
		return _fine_land[_fidx(fx, fy)] != 0
	for e in _land_regions:
		if not (e.bb as Rect2).has_point(g):
			continue
		if _point_in_land_polys(e.polys, e.holes, g):
			return true
	return false


# 输出前逐点校验：任何压在真实陆地多边形上的顶点，换到同格内的水面点。
func _fix_route_vertices(pts: Array) -> void:
	for i in range(1, pts.size()):
		var g: Vector2 = pts[i]
		if not _geo_in_land(g):
			continue
		var c := _geo_to_cell(g)
		var base := _cell_geo(c)
		var replacement: Vector2 = _cell_safe_geo.get(_widx(c.x, c.y), base)
		for off in [Vector2(0.4, 0.0), Vector2(-0.4, 0.0), Vector2(0.0, 0.4), Vector2(0.0, -0.4), Vector2(0.4, 0.4), Vector2(-0.4, -0.4)]:
			if not _geo_in_land(base + off):
				replacement = base + off
				break
		pts[i] = replacement


# 运河开凿后放行的窄走廊（坐标已按游戏纬度偏移 lat = real_lat - 10）。
static func _point_in_land_polys(polys: Array, holes: Dictionary, g: Vector2) -> bool:
	for pi in range(polys.size()):
		if not Geometry2D.is_point_in_polygon(g, polys[pi]):
			continue
		var in_hole := false
		for hp in holes.get(pi, []):
			if Geometry2D.is_point_in_polygon(g, hp):
				in_hole = true
				break
		if not in_hole:
			return true
	return false


static func _distance_to_segment(point: Vector2, a: Vector2, b: Vector2) -> float:
	var segment := b - a
	var length_sq: float = segment.length_squared()
	if length_sq <= 0.000001:
		return point.distance_to(a)
	var t: float = clampf((point - a).dot(segment) / length_sq, 0.0, 1.0)
	return point.distance_to(a + segment * t)


static func _near_corridor(point: Vector2, corridor: Array, width: float) -> bool:
	for i in range(corridor.size() - 1):
		if _distance_to_segment(point, corridor[i], corridor[i + 1]) <= width:
			return true
	return false


static func _canal_open(g: Vector2, suez_open: bool, panama_open: bool) -> bool:
	if suez_open and _near_corridor(g, SUEZ_CORRIDOR, 1.0):
		return true
	if panama_open and _near_corridor(g, PANAMA_CORRIDOR, 0.75):
		return true
	return false


func _cell_water(c: Vector2i, suez: bool, panama: bool) -> bool:
	if not _water_grid_ready:
		return true
	var idx: int = _widx(c.x, c.y)
	if _water_grid[idx] == 1:
		return true
	return _canal_open(_cell_geo(c), suez, panama)


# A* 用「严格可航行格」：格中心不得落在真实陆地多边形内，避免航线顶点压陆。
func _cell_navigable(c: Vector2i, suez: bool, panama: bool) -> bool:
	if not _water_grid_ready:
		return true
	var idx: int = _widx(c.x, c.y)
	if _water_grid[idx] == 0 or _safe_grid[idx] == 0:
		return _canal_open(_cell_geo(c), suez, panama)
	return true


# 只在各陆地块 bbox 覆盖的格中心做精确多边形判定，避免全网格 × 全地区遍历。
func ensure_water_grid(layers) -> void:
	if layers == null:
		return
	# 水网格是纯几何缓存：只应随几何修订失效。原先挂在 labels_revision 上，
	# 而改国名/政体/割地都会 bump labels_revision → 每次外交小事都全网格重扫。
	var rev: int = int(layers.geometry_revision)
	if _water_grid_ready and _water_grid_rev == rev and _water_layers == layers:
		return
	_water_layers = layers
	_water_grid_rev = rev
	_water_grid_ready = true
	_water_route_cache.clear()
	_water_grid = PackedByteArray()
	_water_grid.resize(WATER_GW * WATER_GH)
	_water_grid.fill(1)
	_safe_grid = PackedByteArray()
	_safe_grid.resize(WATER_GW * WATER_GH)
	_safe_grid.fill(1)
	_fine_land = PackedByteArray()
	_fine_land.resize(FINE_GW * FINE_GH)
	_fine_land.fill(0)
	_cell_safe_geo = {}
	_land_regions = []
	for rid in layers.region_geo_poly:
		var polys: Array = layers.region_geo_poly[rid]
		var holes: Dictionary = layers.region_geo_holes.get(rid, {})
		var bb: Rect2 = layers.region_geo_bbox.get(rid, Rect2())
		if bb.size.x <= 0.0 or bb.size.y <= 0.0:
			continue
		_land_regions.append({"bb": bb, "polys": polys, "holes": holes})
		var fx0: int = clampi(int(floor((bb.position.x + 180.0) / FINE_STEP)), 0, FINE_GW - 1)
		var fx1: int = clampi(int(ceil((bb.position.x + bb.size.x + 180.0) / FINE_STEP)), 0, FINE_GW - 1)
		var fy0: int = clampi(int(floor((bb.position.y + 80.0) / FINE_STEP)), 0, FINE_GH - 1)
		var fy1: int = clampi(int(ceil((bb.position.y + bb.size.y + 80.0) / FINE_STEP)), 0, FINE_GH - 1)
		for fy in range(fy0, fy1 + 1):
			var flt_y: float = -80.0 + (float(fy) + 0.5) * FINE_STEP
			for fx in range(fx0, fx1 + 1):
				var fi: int = _fidx(fx, fy)
				if _fine_land[fi] != 0:
					continue
				var fg := Vector2(-180.0 + (float(fx) + 0.5) * FINE_STEP, flt_y)
				if bb.has_point(fg) and _point_in_land_polys(polys, holes, fg):
					_fine_land[fi] = 1
		var gx0: int = clampi(int(floor((bb.position.x + 180.0) / WATER_STEP)) - 1, 0, WATER_GW - 1)
		var gx1: int = clampi(int(ceil((bb.position.x + bb.size.x + 180.0) / WATER_STEP)) + 1, 0, WATER_GW - 1)
		var gy0: int = clampi(int(floor((bb.position.y + 80.0) / WATER_STEP)) - 1, 0, WATER_GH - 1)
		var gy1: int = clampi(int(ceil((bb.position.y + bb.size.y + 80.0) / WATER_STEP)) + 1, 0, WATER_GH - 1)
		for gy in range(gy0, gy1 + 1):
			for gx in range(gx0, gx1 + 1):
				var idx: int = _widx(gx, gy)
				if _water_grid[idx] == 0:
					continue
				var g := _cell_geo(Vector2i(gx, gy))
				if not bb.has_point(g):
					continue
				if _point_in_land_polys(polys, holes, g):
					_safe_grid[idx] = 0
					if not _cell_safe_geo.has(idx):
						for so in [Vector2(0.35, 0.0), Vector2(-0.35, 0.0), Vector2(0.0, 0.35), Vector2(0.0, -0.35)]:
							if not _point_in_land_polys(polys, holes, g + so):
								_cell_safe_geo[idx] = g + so
								break
				var land_hits: int = 0
				for off in [Vector2.ZERO, Vector2(0.3, 0.3), Vector2(-0.3, 0.3), Vector2(0.3, -0.3), Vector2(-0.3, -0.3)]:
					if _point_in_land_polys(polys, holes, g + off):
						land_hits += 1
				if land_hits >= 3:
					_water_grid[idx] = 0
	# 只封死运河本身的窄走廊，避免把运河东侧的地中海和红海一起误封为陆地。
	for corridor in [SUEZ_CORRIDOR, PANAMA_CORRIDOR]:
		var min_x: float = corridor[0].x
		var max_x: float = corridor[0].x
		var min_y: float = corridor[0].y
		var max_y: float = corridor[0].y
		for point in corridor:
			min_x = minf(min_x, point.x)
			max_x = maxf(max_x, point.x)
			min_y = minf(min_y, point.y)
			max_y = maxf(max_y, point.y)
		min_x -= 1.0
		max_x += 1.0
		min_y -= 1.0
		max_y += 1.0
		for cx in range(int(floor((min_x + 180.0) / WATER_STEP)), int(ceil((max_x + 180.0) / WATER_STEP)) + 1):
			for cy in range(int(floor((min_y + 80.0) / WATER_STEP)), int(ceil((max_y + 80.0) / WATER_STEP)) + 1):
				if cx < 0 or cx >= WATER_GW or cy < 0 or cy >= WATER_GH:
					continue
				var cell := Vector2i(cx, cy)
				var geo := _cell_geo(cell)
				if _near_corridor(geo, corridor, 1.25):
					var idx: int = _widx(cx, cy)
					_water_grid[idx] = 0
					_safe_grid[idx] = 0

	# 1° 网格会封死部分窄海峡：对已知海上通道开通真实水域单元（不强开压陆地芯格）。
	for strait in [
		[-7.0, -4.0, 22.0, 28.0],   # 直布罗陀
		[-3.0, 3.0, 37.0, 43.0],    # 英吉利 / 多佛
		[7.0, 14.0, 43.0, 50.0],    # 丹麦海峡 / 波罗的海口
		[-172.0, -165.0, 52.0, 60.0], # 白令
		[36.0, 48.0, -36.0, -24.0], # 莫桑比克
		[127.0, 135.0, 20.0, 30.0], # 对马 / 朝鲜海峡
		[118.0, 125.0, 8.0, 18.0],  # 巴士 / 台湾
		[98.0, 105.0, -12.0, -5.0], # 马六甲
		[42.0, 46.0, 0.0, 5.5],     # 曼德
		[54.5, 58.0, 13.5, 18.0],   # 霍尔木兹
		[-75.0, -63.0, -68.0, -61.0], # 麦哲伦 / 德雷克
	]:
		for sx2 in range(int(floor((float(strait[0]) + 180.0) / WATER_STEP)), int(ceil((float(strait[1]) + 180.0) / WATER_STEP)) + 1):
			for sy2 in range(int(floor((float(strait[2]) + 80.0) / WATER_STEP)), int(ceil((float(strait[3]) + 80.0) / WATER_STEP)) + 1):
				if sx2 < 0 or sx2 >= WATER_GW or sy2 < 0 or sy2 >= WATER_GH:
					continue
				var si: int = _widx(sx2, sy2)
				var sg := _cell_geo(Vector2i(sx2, sy2))
				if not _geo_in_land(sg):
					_water_grid[si] = 1
					_safe_grid[si] = 1
				elif _cell_safe_geo.has(si):
					_water_grid[si] = 1

	# 精细通道：斯卡格拉克—卡特加特—厄勒海峡、马六甲—新加坡海峡及巽他海峡打通真实水面通行廊道。
	var fine_channels := [
		[
			Vector2(8.5, 48.5), Vector2(9.5, 48.5), Vector2(10.8, 48.0), Vector2(11.3, 47.2),
			Vector2(11.3, 46.2), Vector2(12.2, 45.0), Vector2(13.8, 45.0), Vector2(15.5, 45.6),
			Vector2(16.8, 46.4), Vector2(17.6, 47.5), Vector2(18.5, 48.5),
		],
		[
			Vector2(99.40, -8.50), Vector2(100.30, -9.60), Vector2(101.20, -10.50), Vector2(102.20, -11.00),
			Vector2(103.00, -11.55), Vector2(103.50, -11.82), Vector2(104.08, -11.84), Vector2(104.38, -11.76),
			Vector2(104.70, -11.80), Vector2(105.50, -12.00), Vector2(106.50, -13.50),
		],
		[
			Vector2(104.20, -19.50), Vector2(105.10, -19.12), Vector2(105.85, -19.05),
			Vector2(106.02, -18.88), Vector2(106.55, -18.82), Vector2(107.05, -18.00),
		],
	]
	for ch_pts in fine_channels:
		for ki in range(ch_pts.size() - 1):
			var ka: Vector2 = ch_pts[ki]
			var kb: Vector2 = ch_pts[ki + 1]
			for ks in range(13):
				var kt: float = float(ks) / 12.0
				var kp: Vector2 = ka.lerp(kb, kt)
				var kfx: int = clampi(int(floor((wrapf(kp.x, -180.0, 180.0) + 180.0) / FINE_STEP)), 0, FINE_GW - 1)
				var kfy: int = clampi(int(floor((kp.y + 80.0) / FINE_STEP)), 0, FINE_GH - 1)
				for dy_k in range(-2, 3):
					for dx_k in range(-2, 3):
						var fxx: int = posmod(kfx + dx_k, FINE_GW)
						var fyy: int = clampi(kfy + dy_k, 0, FINE_GH - 1)
						var fg_k := Vector2(-180.0 + (float(fxx) + 0.5) * FINE_STEP, -80.0 + (float(fyy) + 0.5) * FINE_STEP)
						if fg_k.distance_to(kp) <= 0.42:
							_fine_land[_fidx(fxx, fyy)] = 0
				var kc := _geo_to_cell(kp)
				var kidx := _widx(kc.x, kc.y)
				_water_grid[kidx] = 1
				_safe_grid[kidx] = 1
				_cell_safe_geo[kidx] = kp


func is_water_geo(layers, g: Vector2, suez_open: bool = false, panama_open: bool = false) -> bool:
	ensure_water_grid(layers)
	return _cell_water(_geo_to_cell(g), suez_open, panama_open)


# 一段折线是否全程落在水格内（0.125° 采样，细于 0.25° 陆地网格，杜绝穿陆或擦岛角）。
func _geo_segment_water_ok(a: Vector2, b: Vector2, suez: bool, panama: bool, step: float = 0.125) -> bool:
	var dx: float = b.x - a.x
	if dx > 180.0:
		dx -= 360.0
	elif dx < -180.0:
		dx += 360.0
	var dist: float = sqrt(dx * dx + (b.y - a.y) * (b.y - a.y))
	var n: int = maxi(1, int(ceil(dist / step)))
	for k in range(n + 1):
		var t: float = float(k) / float(n)
		var g := Vector2(wrapf(a.x + dx * t, -180.0, 180.0), lerpf(a.y, b.y, t))
		if _canal_open(g, suez, panama):
			continue
		if not _cell_water(_geo_to_cell(g), suez, panama) or _geo_in_land(g):
			return false
	return true


func _nearest_water_cell(g: Vector2, suez: bool, panama: bool) -> Vector2i:
	var c := _geo_to_cell(g)
	if _cell_navigable(c, suez, panama):
		return c
	for r in range(1, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var nx: int = (c.x + dx + WATER_GW) % WATER_GW
				var ny: int = clampi(c.y + dy, 0, WATER_GH - 1)
				var cand := Vector2i(nx, ny)
				if _cell_navigable(cand, suez, panama):
					return cand
	return c


# 加权 A*（8 邻接最小堆）：严禁穿陆 + 高纬度浮冰海域施加高昂航行惩罚，
# 避免欧亚/跨洋航线取道北冰洋而非南美合恩角或好望角。
func _water_astar(start: Vector2i, goal: Vector2i, suez: bool, panama: bool) -> Array:
	var s_idx: int = _widx(start.x, start.y)
	var g_idx: int = _widx(goal.x, goal.y)
	if s_idx == g_idx:
		return [start]
	var came: Dictionary = {s_idx: -1}
	var g_cost: Dictionary = {s_idx: 0.0}
	var closed: Dictionary = {}
	var heap_f: Array[float] = [0.0]
	var heap_i: Array[int] = [s_idx]
	var found: bool = false
	while not heap_i.is_empty():
		var cur: int = heap_i[0]
		var last_pos: int = heap_i.size() - 1
		if last_pos > 0:
			heap_i[0] = heap_i[last_pos]
			heap_f[0] = heap_f[last_pos]
		heap_i.pop_back()
		heap_f.pop_back()
		var p_idx: int = 0
		var h_sz: int = heap_i.size()
		while true:
			var l_ch: int = p_idx * 2 + 1
			if l_ch >= h_sz:
				break
			var sm: int = l_ch
			var r_ch: int = l_ch + 1
			if r_ch < h_sz and heap_f[r_ch] < heap_f[l_ch]:
				sm = r_ch
			if heap_f[p_idx] <= heap_f[sm]:
				break
			var tf: float = heap_f[p_idx]; heap_f[p_idx] = heap_f[sm]; heap_f[sm] = tf
			var ti: int = heap_i[p_idx]; heap_i[p_idx] = heap_i[sm]; heap_i[sm] = ti
			p_idx = sm
		if closed.has(cur):
			continue
		closed[cur] = true
		if cur == g_idx:
			found = true
			break
		var cx: int = cur % WATER_GW
		var cy: int = cur / WATER_GW
		var ca: Vector2 = _route_vertex(Vector2i(cx, cy))
		var cur_g: float = float(g_cost.get(cur, 1e12))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var nx: int = (cx + dx + WATER_GW) % WATER_GW
				var ny: int = cy + dy
				if ny < 0 or ny >= WATER_GH:
					continue
				var nc := Vector2i(nx, ny)
				if not _cell_navigable(nc, suez, panama):
					continue
				var ni: int = _widx(nx, ny)
				if closed.has(ni):
					continue
				var cb: Vector2 = _route_vertex(nc)
				if not _geo_segment_water_ok(ca, cb, suez, panama):
					continue
				var mid_real_lat: float = clampf((ca.y + cb.y) * 0.5 + 10.0, -85.0, 85.0)
				var cos_lat: float = maxf(0.24, cos(deg_to_rad(mid_real_lat)))
				var ddx: float = float(dx) * cos_lat
				var ddy: float = float(dy)
				var step_cost: float = sqrt(ddx * ddx + ddy * ddy)
				if mid_real_lat >= 68.0:
					step_cost *= 55.0
				elif mid_real_lat >= 62.0:
					step_cost *= 16.0
				elif mid_real_lat >= 56.0:
					step_cost *= 2.4
				elif mid_real_lat <= -61.0:
					step_cost *= 36.0
				if _safe_grid[ni] == 0:
					step_cost += 0.45
				var tent_g: float = cur_g + step_cost
				if tent_g < float(g_cost.get(ni, 1e18)):
					g_cost[ni] = tent_g
					came[ni] = cur
					var h_dx: int = mini(absi(nx - goal.x), WATER_GW - absi(nx - goal.x))
					var h_dy: int = absi(ny - goal.y)
					var h_val: float = sqrt(pow(float(h_dx) * 0.24, 2.0) + float(h_dy * h_dy)) * 0.85
					var nf: float = tent_g + h_val
					heap_f.append(nf)
					heap_i.append(ni)
					var c_pos: int = heap_i.size() - 1
					while c_pos > 0:
						var par: int = (c_pos - 1) >> 1
						if heap_f[c_pos] >= heap_f[par]:
							break
						var tf2: float = heap_f[par]; heap_f[par] = heap_f[c_pos]; heap_f[c_pos] = tf2
						var ti2: int = heap_i[par]; heap_i[par] = heap_i[c_pos]; heap_i[c_pos] = ti2
						c_pos = par
	if not found and s_idx != g_idx:
		return [start, goal]
	var rev_path: Array = []
	var walk: int = g_idx
	while walk != -1:
		rev_path.append(Vector2i(walk % WATER_GW, walk / WATER_GW))
		walk = int(came.get(walk, -1))
	rev_path.reverse()
	return rev_path


# 合并共线水格点，减少绘制顶点；仅当合并后的长段仍全程在水格内才允许。
func _simplify_water_route(pts: Array, suez: bool, panama: bool) -> Array:
	if pts.size() <= 2:
		return pts
	var out: Array = [pts[0]]
	var anchor: int = 0
	while anchor < pts.size() - 1:
		var best: int = anchor + 1
		var probe: int = mini(pts.size() - 1, anchor + 3)
		while probe > best:
			if _geo_segment_water_ok(pts[anchor], pts[probe], suez, panama, 0.10):
				best = probe
				break
			probe -= 1
		out.append(pts[best])
		anchor = best
	return out


func _route_flags(sim) -> Array:
	return ["build_suez" in sim.completed_decisions, "build_panama" in sim.completed_decisions]


func _strait_edge_penalties(sim) -> Dictionary:
	var pen: Dictionary = {}
	if sim == null:
		return pen
	var mode: String = str(sim.strait_routing_mode) if sim.get("strait_routing_mode") != null else "auto"
	var pols: Dictionary = sim.strait_policies if sim.get("strait_policies") is Dictionary else {}
	var bd_by_id: Dictionary = {}
	if sim.get("strait_breakdown") is Array:
		for sb_v in sim.strait_breakdown:
			if sb_v is Dictionary:
				bd_by_id[str(sb_v.get("id", ""))] = sb_v
	for st in Data.STRAITS:
		var ea: String = str(st.get("edge_a", ""))
		var eb: String = str(st.get("edge_b", ""))
		if ea == "" or eb == "":
			continue
		var sid: String = str(st.get("id", ""))
		var pol_id: String = str(pols.get(sid, "standard_toll"))
		var bd: Dictionary = bd_by_id.get(sid, {})
		var is_ours: bool = bool(bd.get("controlled", false)) and float(bd.get("ctrl_frac", 0.0)) >= 0.99
		if is_ours:
			continue
		var mult := 1.0
		if pol_id == "military_closure":
			mult = 12.0
		elif pol_id == "heavy_toll":
			if mode == "avoid_heavy":
				mult = 4.2
			elif mode == "auto":
				mult = 2.6
			else:
				mult = 1.0
		if mult > 1.01:
			pen[ea + "|" + eb] = mult
			pen[eb + "|" + ea] = mult
	return pen


# 静态预设海运图最短节点链（O(V) 33节点极速查表，零 A* 网格重算；开通运河仅连通运河节点边，重税海峡可择优绕行替代航线！）
func _static_sea_path(from_port: String, to_port: String, suez_open: bool, panama_open: bool, edge_penalties: Dictionary = {}) -> Array:
	if not SEA_NODES.has(from_port) or not SEA_NODES.has(to_port):
		return []
	if from_port == to_port:
		return [SEA_NODES[from_port]]
	if _sea_adj.is_empty():
		for k in SEA_NODES:
			_sea_adj[k] = []
		for edge in SEA_EDGES:
			_sea_adj[edge[0]].append(edge[1])
			_sea_adj[edge[1]].append(edge[0])
	# Weighted Dijkstra on the static ocean graph: normal tolls favor Malacca/Suez direct lanes,
	# while punitive heavy_toll / military_closure can smoothly divert onto optional bypass lanes (Sunda / Cape)!
	var dist: Dictionary = {from_port: 0.0}
	var prev: Dictionary = {}
	var unvisited: Array[String] = [from_port]
	var visited: Dictionary = {}
	while not unvisited.is_empty():
		var best_idx: int = 0
		var best_d: float = float(dist.get(unvisited[0], 1e18))
		for ui in range(1, unvisited.size()):
			var cd: float = float(dist.get(unvisited[ui], 1e18))
			if cd < best_d:
				best_d = cd
				best_idx = ui
		var cur: String = unvisited[best_idx]
		unvisited.remove_at(best_idx)
		if visited.has(cur):
			continue
		visited[cur] = true
		if cur == to_port:
			break
		var nbrs: Array = _sea_adj.get(cur, []).duplicate()
		if suez_open:
			for se in SUEZ_EDGES:
				if se[0] == cur and not (se[1] in nbrs):
					nbrs.append(se[1])
				elif se[1] == cur and not (se[0] in nbrs):
					nbrs.append(se[0])
		if panama_open:
			for pe in PANAMA_EDGES:
				if pe[0] == cur and not (pe[1] in nbrs):
					nbrs.append(pe[1])
				elif pe[1] == cur and not (pe[0] in nbrs):
					nbrs.append(pe[0])
		for nxt_v in nbrs:
			var nxt: String = str(nxt_v)
			if visited.has(nxt):
				continue
			var seg_pts: Array = static_edge_points(cur, nxt)
			var w_len := 0.0
			for si in range(seg_pts.size() - 1):
				var pa: Vector2 = seg_pts[si]
				var pb: Vector2 = seg_pts[si + 1]
				var dx: float = wrapf(pb.x - pa.x, -180.0, 180.0)
				w_len += sqrt(dx * dx + (pb.y - pa.y) * (pb.y - pa.y))
			var ek_w: String = cur + "|" + nxt
			var pen_m: float = float(edge_penalties.get(ek_w, 1.0))
			# Slight preference penalty on optional bypass edges so ships ALWAYS prefer the strait under normal/low tolls
			if BYPASS_EDGES.has(ek_w) or BYPASS_EDGES.has(nxt + "|" + cur):
				pen_m *= 1.08
			var nd: float = best_d + maxf(w_len, 0.1) * pen_m
			if nd < float(dist.get(nxt, 1e18)):
				dist[nxt] = nd
				prev[nxt] = cur
				unvisited.append(nxt)
	if not prev.has(to_port):
		return [SEA_NODES[from_port], SEA_NODES[to_port]]
	var chain: Array[String] = []
	var walk: String = to_port
	while walk != "":
		chain.append(walk)
		if walk == from_port:
			break
		walk = str(prev.get(walk, ""))
	chain.reverse()
	var pts: Array = []
	for ci in range(chain.size() - 1):
		var ep: Array = static_edge_points(chain[ci], chain[ci + 1])
		for pi in range(ep.size()):
			if ci > 0 and pi == 0:
				continue
			pts.append(ep[pi])
	return pts


# 完整贸易航线：直接查表静态预设海运网络（零网格 A* 实时重算；运河仅额外连通运河节点边，海峡重税可切换绕行替代路线）。
func trade_route_geo(layers, sim, pid: String) -> Array:
	var fl: Array = _route_flags(sim)
	var suez: bool = bool(fl[0])
	var panama: bool = bool(fl[1])
	var rev_k: int = int(layers.geometry_revision) if layers != null else _water_grid_rev
	var pen: Dictionary = _strait_edge_penalties(sim)
	var pen_sig: String = ""
	if not pen.is_empty():
		var pkeys: Array = pen.keys()
		pkeys.sort()
		for pk in pkeys:
			pen_sig += "%s:%.1f;" % [str(pk), float(pen[pk])]
	var key: String = "trade|%s|%s|%d|%d|%d|%s" % [str(sim.player), pid, int(suez), int(panama), rev_k, pen_sig]
	if _water_route_cache.has(key):
		return (_water_route_cache[key] as Array).duplicate()
	var countries: Dictionary = layers.countries if layers != null else {}
	var fm: Dictionary = countries.get(sim.player, {})
	var tm: Dictionary = countries.get(pid, {})
	if fm.is_empty() or tm.is_empty():
		return []
	var f_geo := Vector2(float(fm.center[0]), float(fm.center[1]))
	var t_geo := Vector2(float(tm.center[0]), float(tm.center[1]))
	var s_port: String = _resolve_sea_port(str(sim.player), f_geo, suez, panama)
	var t_port: String = _resolve_sea_port(pid, t_geo, suez, panama)
	var sea_pts: Array = _static_sea_path(s_port, t_port, suez, panama, pen)
	if sea_pts.size() < 2:
		sea_pts = [SEA_NODES.get(s_port, f_geo), SEA_NODES.get(t_port, t_geo)]
	var out: Array = [f_geo]
	out.append_array(sea_pts)
	_water_route_cache[key] = out.duplicate()
	return out


# 海运干线直接查表静态预设纯水路节点链（开通运河只连通运河段，绝不改动既有航线几何）。
func sea_trunk_geo(layers, from_id: String, to_id: String, suez_open: bool, panama_open: bool) -> Array:
	var rev_k: int = int(layers.geometry_revision) if layers != null else _water_grid_rev
	var key: String = "trunk|%s|%s|%d|%d|%d" % [from_id, to_id, int(suez_open), int(panama_open), rev_k]
	if _water_route_cache.has(key):
		return (_water_route_cache[key] as Array).duplicate()
	if not SEA_NODES.has(from_id) or not SEA_NODES.has(to_id):
		return []
	var out: Array = _static_sea_path(from_id, to_id, suez_open, panama_open)
	if out.size() < 2:
		out = [SEA_NODES[from_id], SEA_NODES[to_id]]
	_water_route_cache[key] = out.duplicate()
	return out


func _route_waypoints(from_port: String, to_port: String, from_geo: Vector2, to_geo: Vector2, suez_open: bool = false, panama_open: bool = false) -> Array:
	if from_port == "" or to_port == "" or from_port == to_port:
		return [from_geo, to_geo]
	var key := "%s|%s|%d|%d" % [from_port, to_port, int(suez_open), int(panama_open)]
	var nodes: Array
	if _route_cache.has(key):
		nodes = _route_cache[key]
	else:
		nodes = []
		var queue: Array = [[from_port]]
		var visited := {from_port: true}
		while not queue.is_empty():
			var path: Array = queue.pop_front()
			var cur: String = path[path.size() - 1]
			if cur == to_port:
				for node in path:
					nodes.append(SEA_NODES[node])
				break
			var nbrs: Array = _sea_adj.get(cur, []).duplicate()
			if suez_open:
				for se in SUEZ_EDGES:
					if se[0] == cur and se[1] not in nbrs:
						nbrs.append(se[1])
					elif se[1] == cur and se[0] not in nbrs:
						nbrs.append(se[0])
			if panama_open:
				for pe in PANAMA_EDGES:
					if pe[0] == cur and pe[1] not in nbrs:
						nbrs.append(pe[1])
					elif pe[1] == cur and pe[0] not in nbrs:
						nbrs.append(pe[0])
			for nxt in nbrs:
				if not visited.has(nxt):
					visited[nxt] = true
					var next_path := path.duplicate()
					next_path.append(nxt)
					queue.append(next_path)
		_route_cache[key] = nodes
	if nodes.is_empty():
		return [from_geo, to_geo]
	var out: Array = [from_geo]
	out.append_array(nodes)
	out.append(to_geo)
	return out


func _append_dashed_segment(a: Vector2, b: Vector2, color: Color, width: float, dash_len: float) -> void:
	var dist := a.distance_to(b)
	if dist < 2.0:
		return
	var steps := maxi(1, int(dist / dash_len))
	for i in range(0, steps, 2):
		var t0 := float(i) / float(steps)
		var t1 := minf(1.0, float(i + 1) / float(steps))
		_push_line_w(a.lerp(b, t0), a.lerp(b, t1), color, width)


func _sample_polyline(pts: PackedVector2Array, t: float) -> Vector2:
	var total := 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	if total <= 0.01:
		return pts[0]
	var target := t * total
	var acc := 0.0
	for i in range(pts.size() - 1):
		var seg := pts[i].distance_to(pts[i + 1])
		if acc + seg >= target and seg > 0.001:
			return pts[i].lerp(pts[i + 1], (target - acc) / seg)
		acc += seg
	return pts[pts.size() - 1]


func ensure_map_font(theme) -> Font:
	if _map_font != null:
		return _map_font
	if theme == null or theme.display == null:
		return null
	if theme.display is FontFile:
		var dup: FontFile = theme.display.duplicate()
		dup.generate_mipmaps = true
		_map_font = dup
	else:
		_map_font = theme.display
	return _map_font


func _unit_char_width(font: Font, ch: String) -> float:
	if ch == " ":
		return 0.36
	var cached = _unit_char_w.get(ch, -1.0)
	if cached >= 0.0:
		return float(cached)
	var w := 0.85
	if font != null:
		w = maxf(font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0, 0.25)
	_unit_char_w[ch] = w
	return w


static func lod_alpha(lod: int, z: float) -> float:
	var closeup_fade: float = 1.0 - smoothstep(3.60, 5.60, z)
	match lod:
		0: # Macro empires (RUS, CHI, USA, BRA, TUR, etc.) — stay crisp from world view through mid-zoom 3D!
			return closeup_fade
		1: # Core overview multi-region sovereign nations
			return smoothstep(0.36, 0.50, z) * closeup_fade
		2: # Medium multi-region countries & major decentralized polities
			return smoothstep(0.45, 0.65, z) * closeup_fade
		3: # Compact multi-region nations revealed as you zoom in
			return smoothstep(1.10, 1.55, z) * closeup_fade
		4: # City-states & micro island tags
			return smoothstep(1.65, 2.35, z) * closeup_fade
		5, 6: # Province/state labels disabled per user request
			return 0.0
		_: # Single-region overview countries
			return smoothstep(0.78, 0.98, z) * closeup_fade


static func _lod_peak_zoom(lod: int) -> float:
	match lod:
		0:
			return 2.4
		1, 2:
			return 2.9
		3:
			return 3.4
		7:
			return 3.8
		_:
			return 5.4


static func _lod_window(lod: int) -> Vector2:
	match lod:
		0:
			return Vector2(0.85, 2.85)
		1:
			return Vector2(0.36, 3.30)
		2:
			return Vector2(0.45, 3.20)
		3:
			return Vector2(1.22, 3.85)
		4:
			return Vector2(1.95, 70.00)
		5:
			return Vector2(2.10, 70.00)
		6:
			return Vector2(2.65, 70.00)
		_:
			return Vector2(0.85, 70.00)


func _sample_curved_glyphs(font: Font, txt: String, sp: Dictionary, base_sz: float, is_region: bool, bake_px: int, layers: MapLayers = null, rids: Array = []) -> Array:
	var n := txt.length()
	if n <= 0:
		return []
	var p0: Vector2 = sp.get("p0", Vector2.ZERO)
	var p1: Vector2 = sp.get("p1", Vector2.ZERO)
	var p2: Vector2 = sp.get("p2", Vector2.ZERO)
	var elong: float = float(sp.get("elongation", 1.0))

	var unit_ws: Array[float] = []
	unit_ws.resize(n)
	var nat_norm := 0.0
	for i in range(n):
		var uw := _unit_char_width(font, txt[i])
		unit_ws[i] = uw
		nat_norm += uw

	var word_w := nat_norm * base_sz
	var usable_len := maxf(float(sp.get("spine_len", 10.0)) * 0.84, word_w)
	var spacing := 0.0
	if n >= 2:
		var elong_boost := clampf((elong - 1.45) * 0.20, 0.0, 0.25)
		var max_gap_mult := 0.50 if is_region else ((0.95 if n == 2 else (0.52 if n <= 4 else 0.40)) + elong_boost)
		var max_span := word_w + float(n - 1) * base_sz * max_gap_mult
		var desired_span := clampf(usable_len * 0.48, word_w, max_span)
		spacing = maxf(0.0, (desired_span - word_w) / float(n - 1))

	const ARC_STEPS := 24
	var ts := PackedFloat32Array()
	var arc := PackedFloat32Array()
	ts.resize(ARC_STEPS + 1)
	arc.resize(ARC_STEPS + 1)
	var prev := p0
	arc[0] = 0.0
	ts[0] = 0.0
	for k in range(1, ARC_STEPS + 1):
		var tk := float(k) / float(ARC_STEPS)
		ts[k] = tk
		var pk := MapLayers.eval_spine(p0, p1, p2, tk)
		arc[k] = arc[k - 1] + prev.distance_to(pk)
		prev = pk
	var total_arc := maxf(arc[ARC_STEPS], 1.0)

	# Keep country glyphs within interior polygon span by trimming outer tails inside bays/sea
	var win_lo := total_arc * 0.04
	var win_hi := total_arc * 0.96
	if not is_region and layers != null and not rids.is_empty():
		var lo_k := 0
		while lo_k < ARC_STEPS - 2 and not layers._point_in_any_region(MapLayers.eval_spine(p0, p1, p2, ts[lo_k]), rids):
			lo_k += 1
		var hi_k := ARC_STEPS
		while hi_k > lo_k + 2 and not layers._point_in_any_region(MapLayers.eval_spine(p0, p1, p2, ts[hi_k]), rids):
			hi_k -= 1
		if hi_k - lo_k >= ARC_STEPS / 3:
			win_lo = maxf(win_lo, arc[lo_k])
			win_hi = minf(win_hi, arc[hi_k])
		else:
			win_lo = total_arc * 0.06
			win_hi = total_arc * 0.94
	var avail_arc := maxf(win_hi - win_lo, 1.0)
	var total_span := word_w + spacing * float(maxi(n - 1, 0))
	if total_span > avail_arc * 0.92:
		var min_gap := base_sz * (0.04 if is_region else 0.06)
		spacing = maxf(min_gap, (avail_arc * 0.92 - word_w) / float(maxi(n - 1, 1)))
		total_span = word_w + spacing * float(maxi(n - 1, 0))
		if total_span > avail_arc * 0.92:
			var sc := clampf((avail_arc * 0.92) / maxf(total_span, 1e-4), 0.50, 1.0)
			base_sz *= sc
			spacing = maxf(spacing * sc, base_sz * 0.06)
			word_w = nat_norm * base_sz
			total_span = word_w + spacing * float(maxi(n - 1, 0))

	var s_cur := win_lo + maxf(0.0, (avail_arc - total_span) * 0.5)
	var glyphs: Array = []
	for i in range(n):
		var gw := unit_ws[i] * base_sz
		var s_mid := clampf(s_cur + gw * 0.5, total_arc * 0.02, total_arc * 0.98)
		s_cur += gw + spacing
		if txt[i] == " ":
			continue
		var lo := 0
		for k in range(1, ARC_STEPS + 1):
			if arc[k] >= s_mid or k == ARC_STEPS:
				lo = k - 1
				break
		var seg_d := maxf(arc[lo + 1] - arc[lo], 1e-5)
		var u_seg := clampf((s_mid - arc[lo]) / seg_d, 0.0, 1.0)
		var t_i := lerpf(ts[lo], ts[lo + 1], u_seg)
		var gpos := MapLayers.eval_spine(p0, p1, p2, t_i)
		var tang := MapLayers.eval_spine_tangent(p0, p1, p2, t_i)
		if tang.length_squared() < 1e-6:
			tang = p2 - p0
		tang = tang.normalized()
		if tang.x < 0.06 and absf(tang.x) < 0.10:
			if tang.y > 0.0:
				tang = -tang
			tang = Vector2(maxf(tang.x, 0.06), tang.y).normalized()
		elif tang.x < 0.0:
			tang = -tang
		glyphs.append({
			"ch": txt[i],
			"pos": gpos,
			"angle": atan2(tang.y, tang.x),
			"adv_base": gw,
			"rad": base_sz * 0.52 + 1.0,
		})
	return glyphs


func _glyph_chains_collide(ga: Array, gb: Array) -> bool:
	for a in ga:
		var pa: Vector2 = a.pos
		var ra: float = a.rad
		for b in gb:
			var pb: Vector2 = b.pos
			var dx := absf(wrapf(pa.x - pb.x, -MapCamera.BASE_W * 0.5, MapCamera.BASE_W * 0.5))
			var dy := absf(pa.y - pb.y)
			var r := ra + float(b.rad)
			if absf(dx) < r and dy < r and dx * dx + dy * dy < r * r:
				return true
	return false


static func _glyphs_bbox(glyphs: Array) -> Rect2:
	if glyphs.is_empty():
		return Rect2()
	var g0: Dictionary = glyphs[0]
	var p0: Vector2 = g0.pos
	var r0: float = float(g0.rad)
	var min_x: float = p0.x - r0
	var max_x: float = p0.x + r0
	var min_y: float = p0.y - r0
	var max_y: float = p0.y + r0
	for i in range(1, glyphs.size()):
		var g: Dictionary = glyphs[i]
		var p: Vector2 = g.pos
		var r: float = float(g.rad)
		min_x = minf(min_x, p.x - r)
		max_x = maxf(max_x, p.x + r)
		min_y = minf(min_y, p.y - r)
		max_y = maxf(max_y, p.y + r)
	return Rect2(min_x, min_y, max_x - min_x, max_y - min_y)


static func _bboxes_wrap_overlap(a: Rect2, b: Rect2) -> bool:
	if a.end.y <= b.position.y or b.end.y <= a.position.y:
		return false
	var ax := a.position.x + a.size.x * 0.5
	var bx := b.position.x + b.size.x * 0.5
	var dx := absf(wrapf(ax - bx, -MapCamera.BASE_W * 0.5, MapCamera.BASE_W * 0.5))
	return dx < (a.size.x + b.size.x) * 0.5


func _grid_insert_item(grid: Dictionary, item: Dictionary, cols: int, cell_w: float, cell_h: float) -> void:
	var bb: Rect2 = item.bbox
	var gx0 := int(floor(bb.position.x / cell_w))
	var gx1 := int(floor(bb.end.x / cell_w))
	var gy0 := int(floor(bb.position.y / cell_h))
	var gy1 := int(floor(bb.end.y / cell_h))
	for gx in range(gx0, gx1 + 1):
		var wx := posmod(gx, cols)
		for gy in range(gy0, gy1 + 1):
			var k: int = (wx << 16) ^ gy
			if not grid.has(k):
				grid[k] = [item]
			else:
				(grid[k] as Array).append(item)


func _grid_collides_item(grid: Dictionary, bb: Rect2, glyphs: Array, win_a: Vector2, check_win: bool, cols: int, cell_w: float, cell_h: float, stamp_map: Dictionary, stamp_id: int) -> bool:
	var gx0 := int(floor(bb.position.x / cell_w)) - 1
	var gx1 := int(floor(bb.end.x / cell_w)) + 1
	var gy0 := int(floor(bb.position.y / cell_h))
	var gy1 := int(floor(bb.end.y / cell_h))
	for gx in range(gx0, gx1 + 1):
		var wx := posmod(gx, cols)
		for gy in range(gy0, gy1 + 1):
			var k: int = (wx << 16) ^ gy
			var cell: Variant = grid.get(k, null)
			if cell == null:
				continue
			for prev in (cell as Array):
				var pid: int = int(prev["_gid"])
				if int(stamp_map.get(pid, 0)) == stamp_id:
					continue
				stamp_map[pid] = stamp_id
				if check_win:
					var win_b: Vector2 = prev.win
					if minf(win_a.y, win_b.y) - maxf(win_a.x, win_b.x) < 1.15:
						continue
				if not _bboxes_wrap_overlap(bb, prev.bbox):
					continue
				if _glyph_chains_collide(glyphs, prev.glyphs):
					return true
	return false


func build_world_labels(layers: MapLayers, sim, theme) -> Dictionary:
	var font := ensure_map_font(theme)
	var buckets: Array = []
	for _i in range(LABEL_LOD_COUNT):
		buckets.append([])
	var all_items: Array = []
	if layers == null or font == null:
		return {"font": font, "all": all_items, "buckets": buckets}

	const GRID_COLS := 48
	var cell_w := MapCamera.BASE_W / float(GRID_COLS)
	var cell_h := cell_w
	var geom_rev := int(layers.geometry_revision)
	var font_id := font.get_instance_id()

	var player_id := str(sim.player) if sim != null else ""
	var country_cands: Array = []
	for cid in layers.owner_regions:
		var rids: Array = layers.owner_regions[cid]
		if rids.is_empty():
			continue
		var meta: Dictionary = layers.countries.get(cid, {})
		if meta.is_empty():
			continue
		var sp: Dictionary = layers.country_home.get(cid, {})
		if not sp.has("p0"):
			continue
		var cname := str(meta.get("name", cid))
		var nat_norm := 0.0
		for i in range(cname.length()):
			nat_norm += _unit_char_width(font, cname[i])
		var base_area := float(sp.get("base_area", 4.0))
		var perp_thick := float(sp.get("perp_thick", 4.0))
		var spine_len := float(sp.get("spine_len", 8.0))
		var usable_len := spine_len * 0.84
		var is_dec := bool(meta.get("decentralized", false))
		var prestige := int(meta.get("prestige", 0))
		var playable := bool(meta.get("playable", false))
		var is_major := playable or prestige >= 60

		var area_sz := pow(maxf(base_area, 1.0), 0.44) * (0.22 if is_dec else 0.27)
		var thick_cap := perp_thick * 0.86
		var len_cap := usable_len / maxf(nat_norm * 1.05, 0.85)
		var capsule_cap := minf(thick_cap, len_cap)
		var fit_boost := capsule_cap * (0.76 if not is_dec else 0.62)
		area_sz = maxf(area_sz, minf(fit_boost, 11.5 if is_major else (9.6 if not is_dec else 7.8)))
		var base_sz := clampf(minf(area_sz, capsule_cap), 0.0, 34.0)
		if base_sz < 1.35:
			continue

		var is_single_state := (rids.size() == 1)
		var lod := 4
		if base_sz >= 13.0 and not is_dec and base_area >= 8500.0 and not is_single_state:
			lod = 0
		elif is_single_state and base_sz >= 4.5:
			lod = 7
		elif base_sz >= 6.8 and not is_dec:
			lod = 1
		elif base_sz >= 5.0 and (is_dec or is_major or base_area >= 1600.0):
			lod = 2
		elif base_sz >= 3.0 and not is_single_state:
			lod = 3

		var prio := (600.0 if cid == player_id else 0.0) + (240.0 if playable else 0.0) + (120.0 if not is_dec else 0.0) + float(prestige) * 2.2 + base_area * 0.04
		country_cands.append({
			"id": cid,
			"kind": "country",
			"text": cname,
			"sp": sp,
			"base_sz": base_sz,
			"lod": lod,
			"prio": prio,
			"decentralized": is_dec,
			"is_player": (cid == player_id),
		})

	country_cands.sort_custom(func(a, b): return a.prio > b.prio)

	var accepted_countries: Array = []
	var country_grid: Dictionary = {}
	var country_low_grid: Dictionary = {}
	var country_lod_by_id: Dictionary = {}
	var stamp_map: Dictionary = {}
	var stamp_id := 0
	var next_gid := 1
	for cand in country_cands:
		var bake_px := clampi(int(round(cand.base_sz * _lod_peak_zoom(cand.lod))), 30, 68)
		var c_rids: Array = layers.owner_regions.get(cand.id, [])
		var sp_c: Dictionary = cand.sp
		var p0_c: Vector2 = sp_c.get("p0", Vector2.ZERO)
		var p2_c: Vector2 = sp_c.get("p2", Vector2.ZERO)
		var c_sig := "%s|%.3f|%d|%d|%d|%d|%.2f,%.2f|%.2f,%.2f" % [
			cand.text, float(cand.base_sz), bake_px, c_rids.size(), geom_rev, font_id,
			p0_c.x, p0_c.y, p2_c.x, p2_c.y
		]
		var glyphs: Array
		var bb: Rect2
		var cached_c = _country_glyph_cache.get(cand.id, null)
		if cached_c is Dictionary and str(cached_c.get("sig", "")) == c_sig:
			glyphs = cached_c.glyphs
			bb = cached_c.bbox
		else:
			glyphs = _sample_curved_glyphs(font, cand.text, sp_c, cand.base_sz, false, bake_px, layers, c_rids)
			bb = _glyphs_bbox(glyphs)
			_country_glyph_cache[cand.id] = {"sig": c_sig, "glyphs": glyphs, "bbox": bb}
		if glyphs.is_empty():
			continue
		var win_a := _lod_window(cand.lod)
		stamp_id += 1
		if _grid_collides_item(country_grid, bb, glyphs, win_a, true, GRID_COLS, cell_w, cell_h, stamp_map, stamp_id):
			continue
		# Higher-transparency cartographic ink so terrain, relief & snow gently show through country letters (Victoria 3 style)
		var ink := Color(0.09, 0.08, 0.07, 0.54)
		if cand.is_player:
			ink = Color(0.14, 0.09, 0.04, 0.60)
		elif cand.decentralized:
			ink = Color(0.24, 0.18, 0.13, 0.46)
		var item := {
			"_gid": next_gid,
			"id": cand.id,
			"kind": "country",
			"text": cand.text,
			"lod": cand.lod,
			"base_sz": cand.base_sz,
			"bake_px": bake_px,
			"angle": float(sp_c.get("angle", 0.0)),
			"glyphs": glyphs,
			"bbox": bb,
			"win": win_a,
			"center_base": MapLayers.eval_spine(sp_c.p0, sp_c.p1, sp_c.p2, 0.5),
			"ink": ink,
			"halo": Color(0.97, 0.94, 0.84, 0.16 if not cand.decentralized else 0.11),
			"decentralized": cand.decentralized,
		}
		next_gid += 1
		accepted_countries.append(item)
		_grid_insert_item(country_grid, item, GRID_COLS, cell_w, cell_h)
		if int(cand.lod) in [4, 7]:
			_grid_insert_item(country_low_grid, item, GRID_COLS, cell_w, cell_h)
		country_lod_by_id[cand.id] = cand.lod
		buckets[cand.lod].append(item)
		all_items.append(item)

	# Province/state region names intentionally omitted so map stays clean and uncluttered.
	return {"font": font, "all": all_items, "buckets": buckets}


func draw_lod_bucket(canvas: CanvasItem, font: Font, items: Array) -> void:
	if canvas == null or font == null or items.is_empty():
		return
	var metric_cache: Dictionary = {}
	for item in items:
		var bake_px: int = int(item.bake_px)
		var base_sz: float = float(item.base_sz)
		var sc := base_sz / float(bake_px)
		var scale_v := Vector2(sc, sc)
		var metrics: Vector2
		if metric_cache.has(bake_px):
			metrics = metric_cache[bake_px]
		else:
			var asc := font.get_ascent(bake_px)
			var desc := font.get_descent(bake_px)
			var by := clampf((asc - desc) * 0.46, float(bake_px) * 0.28, float(bake_px) * 0.42)
			metrics = Vector2(by, float(bake_px))
			metric_cache[bake_px] = metrics
		var base_y: float = metrics.x
		var h_off := Vector2(float(bake_px) * 0.036, float(bake_px) * 0.044)
		var h_off2 := Vector2(-float(bake_px) * 0.022, -float(bake_px) * 0.022)
		var ink: Color = item.ink
		var halo: Color = item.halo
		var inv_sc := 1.0 / maxf(sc, 1e-5)
		for g in item.glyphs:
			var adv_bake: float = float(g.adv_base) * inv_sc
			var origin := Vector2(-adv_bake * 0.5, base_y)
			canvas.draw_set_transform(g.pos, float(g.angle), scale_v)
			canvas.draw_char(font, origin + h_off2, g.ch, bake_px, Color(halo.r, halo.g, halo.b, halo.a * 0.65))
			canvas.draw_char(font, origin + h_off, g.ch, bake_px, halo)
			canvas.draw_char(font, origin, g.ch, bake_px, ink)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func project_world_labels(camera: MapCamera, offsets: Array, world_labels: Dictionary, view_size: Vector2) -> Array:
	var out: Array = []
	var all_items: Array = world_labels.get("all", [])
	if all_items.is_empty():
		return out
	var z := camera.zoom
	var lod_alphas: Array[float] = []
	lod_alphas.resize(LABEL_LOD_COUNT)
	for l in range(LABEL_LOD_COUNT):
		lod_alphas[l] = lod_alpha(l, lod_zoom(z))
	var view_rect := Rect2(Vector2.ZERO, view_size).grow(80.0)
	var bscale := z
	for ox_v in offsets:
		var origin := camera.base_origin(float(ox_v))
		for item in all_items:
			var a: float = lod_alphas[int(item.lod)]
			if a < 0.08:
				continue
			var glyphs: Array = item.glyphs
			if glyphs.is_empty():
				continue
			var first_p := origin + (glyphs[0].pos as Vector2) * bscale
			var first_r := float(glyphs[0].rad) * bscale
			var bbox := Rect2(first_p - Vector2(first_r, first_r), Vector2(first_r * 2.0, first_r * 2.0))
			for gi in range(1, glyphs.size()):
				var gp := origin + (glyphs[gi].pos as Vector2) * bscale
				var gr := float(glyphs[gi].rad) * bscale
				bbox = bbox.merge(Rect2(gp - Vector2(gr, gr), Vector2(gr * 2.0, gr * 2.0)))
			if not bbox.intersects(view_rect):
				continue
			out.append({
				"id": item.id,
				"kind": item.kind,
				"text": item.text,
				"pos": origin + (item.center_base as Vector2) * bscale,
				"rect": bbox,
				"size": float(item.base_sz) * z,
				"angle": float(item.angle),
				"alpha": a,
				"lod": int(item.lod),
				"decentralized": item.decentralized,
			})
	return out


func _proj_geo(camera: MapCamera, geo: Vector2, proj_fn: Callable, h: float = 0.0) -> Vector2:
	if proj_fn.is_valid():
		var b := MapCamera.geo_to_base(geo)
		return proj_fn.call(b.x, b.y, h)
	return camera.project(geo)


func draw_3d_labels(canvas: CanvasItem, diorama, camera: MapCamera, layers: MapLayers, theme, sim, vw: float, vh: float, panel_open: bool, screen_badges: Array = [], selected_id: String = "", hover_id: String = "", world_labels: Dictionary = {}, proj_fn: Callable = Callable()) -> void:
	if diorama == null or layers == null or theme == null or sim == null:
		return
	var z := camera.zoom
	var lz := lod_zoom(z)
	var max_x := (vw - 336.0) if panel_open else (vw - 16.0)
	var occupied: Array = []
	for sb in screen_badges:
		if sb is Rect2:
			occupied.append((sb as Rect2).grow(4.0))

	var tx_mod := fposmod(float(diorama._last_target.x), MapCamera.BASE_W)
	var tz := float(diorama._last_target.z)
	var vis_h := vh / maxf(z, 0.1)
	var max_dx := maxf((vw / maxf(z, 0.1)) * 1.45, 220.0)
	var north_dy := maxf(vis_h * 2.40, 180.0)
	var south_dy := maxf(vis_h * 1.25, 110.0)

	# 1. Unified curved-spine Country Names: preserves EXACT same glyph position, curvature, thickness & transparency
	#    seamlessly from high 2D paper view into mid-zoom 3D terrain (zero jump or font-weight change!).
	var font: Font = world_labels.get("font", ensure_map_font(theme))
	var all_items: Array = world_labels.get("all", [])
	if font != null and not all_items.is_empty():
		var metric_cache: Dictionary = {}
		var use_fn := proj_fn.is_valid()
		var view_clip := Rect2(-180.0, -120.0, vw + 360.0, vh + 240.0)
		for item in all_items:
			if str(item.get("kind", "")) != "country":
				continue
			var a: float = lod_alpha(int(item.lod), lz)
			if a <= 0.02:
				continue
			var cb: Vector2 = item.center_base
			var dx := absf(fposmod(cb.x, MapCamera.BASE_W) - tx_mod)
			if minf(dx, MapCamera.BASE_W - dx) > max_dx or cb.y < tz - north_dy or cb.y > tz + south_dy:
				continue
			var bake_px: int = int(item.bake_px)
			var base_sz: float = float(item.base_sz)
			var metrics: Vector2
			if metric_cache.has(bake_px):
				metrics = metric_cache[bake_px]
			else:
				var asc := font.get_ascent(bake_px)
				var desc := font.get_descent(bake_px)
				var by := clampf((asc - desc) * 0.46, float(bake_px) * 0.28, float(bake_px) * 0.42)
				metrics = Vector2(by, float(bake_px))
				metric_cache[bake_px] = metrics
			var base_y: float = metrics.x
			var h_off := Vector2(float(bake_px) * 0.036, float(bake_px) * 0.044)
			var h_off2 := Vector2(-float(bake_px) * 0.022, -float(bake_px) * 0.022)
			var ink_base: Color = item.ink
			var halo_base: Color = item.halo
			var ink := Color(ink_base.r, ink_base.g, ink_base.b, ink_base.a * a)
			var halo := Color(halo_base.r, halo_base.g, halo_base.b, halo_base.a * a)
			var halo2 := Color(halo.r, halo.g, halo.b, halo.a * 0.65)
			var inv_sc_base := float(bake_px) / maxf(base_sz, 1e-5)
			for g in item.glyphs:
				var gpos: Vector2 = g.pos
				var gang: float = float(g.angle)
				var p0: Vector2 = proj_fn.call(gpos.x, gpos.y, 0.14) if use_fn else diorama.project_base_to_screen(gpos.x, gpos.y, 0.14)
				if p0.x < -9000.0 or not view_clip.has_point(p0):
					continue
				var dir_b := Vector2(cos(gang), sin(gang)) * 0.5
				var p1: Vector2 = proj_fn.call(gpos.x + dir_b.x, gpos.y + dir_b.y, 0.14) if use_fn else diorama.project_base_to_screen(gpos.x + dir_b.x, gpos.y + dir_b.y, 0.14)
				var scr_ang: float = gang
				var local_z: float = z
				if p1.x > -9000.0:
					var d_scr := p1 - p0
					var dlen := d_scr.length()
					if dlen > 0.05:
						scr_ang = d_scr.angle()
						local_z = clampf(dlen * 2.0, z * 0.45, z * 1.65)
				var sc: float = (base_sz / float(bake_px)) * local_z
				var adv_bake: float = float(g.adv_base) * inv_sc_base
				var origin := Vector2(-adv_bake * 0.5, base_y)
				canvas.draw_set_transform(p0, scr_ang, Vector2(sc, sc))
				if halo.a > 0.01:
					canvas.draw_char(font, origin + h_off2, g.ch, bake_px, halo2)
					canvas.draw_char(font, origin + h_off, g.ch, bake_px, halo)
				canvas.draw_char(font, origin, g.ch, bake_px, ink)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. Close-up 3D City Nameplates ONLY (>= 18x; province/state labels intentionally hidden!)
	var city_mode := z >= 18.0
	if city_mode:
		var state_a: float = smoothstep(2.15, 2.95, lz)
		var world_cities: Array = diorama.get_world_cities() if diorama.has_method("get_world_cities") else []
		var cap_regions: Dictionary = {}
		for cid_k in Data.CAPITAL_REGIONS:
			cap_regions[str(Data.CAPITAL_REGIONS[cid_k])] = str(cid_k)

		if not world_cities.is_empty():
			var plaque_a := state_a * smoothstep(16.0, 21.0, z)
			var fsz: int = clampi(int(round(10.5 + clampf((z - 14.0) * 0.06, 0.0, 2.5))), 10, 13)
			var drawn_names: Dictionary = {}
			for c_v in world_cities:
				var c: Dictionary = c_v
				var b: Vector2 = c.base
				var dx := absf(fposmod(b.x, MapCamera.BASE_W) - tx_mod)
				if minf(dx, MapCamera.BASE_W - dx) > max_dx or b.y < tz - north_dy or b.y > tz + south_dy:
					continue
				var rid: String = str(c.region_id)
				var is_focus_reg: bool = (rid == hover_id or rid == selected_id) and bool(c.primary)
				var own_cid: String = str(sim.owners.get(rid, layers.region_index.get(rid, {}).get("owner", "")))
				var own_cap_name: String = str(sim.countries.get(own_cid, {}).get("capital", ""))
				var cname: String = str(c.name)
				var is_cap: bool = (cap_regions.has(rid) and bool(c.primary)) or (own_cap_name != "" and own_cap_name == cname)
				var ctier: int = int(c.tier)
				var is_curated: bool = bool(c.curated)
				var pop_m: float = float(sim.region_pops.get(rid, {}).get("pop_m", layers.region_index.get(rid, {}).get("population", 0.1)))

				if not is_cap and not is_focus_reg:
					if is_curated:
						if ctier <= 1 and z < 44.0:
							continue
						elif ctier == 2 and z < 24.0:
							continue
					else:
						if z < 32.0 and pop_m < 2.2:
							continue
						elif z < 50.0 and pop_m < 0.8:
							continue

				var sp: Vector2 = diorama.project_base_to_screen(b.x, b.y, 0.68 if is_cap else 0.42)
				if sp.x < 68.0 or sp.x > max_x - 20.0 or sp.y < 86.0 or sp.y > vh - 76.0:
					continue
				if drawn_names.has(cname):
					var dup_near := false
					for prev_sp_v in drawn_names[cname]:
						if (prev_sp_v as Vector2).distance_to(sp) < 340.0:
							dup_near = true
							break
					if dup_near:
						continue
				var lbl_txt := ("★ " + cname) if is_cap else cname
				var c_fsz := fsz if (is_cap or ctier >= 3) else maxi(10, fsz - 1)
				var wkey := "c|%s|%d" % [lbl_txt, c_fsz]
				var tw: float = float(_lbl3d_widths.get(wkey, -1.0))
				if tw < 0.0:
					tw = theme.body.get_string_size(lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, c_fsz).x
					_lbl3d_widths[wkey] = tw
				var flag_w := 16.0 if (is_cap and own_cid != "") else 0.0
				var pad_x := 7.0 if (is_cap or ctier >= 3) else 5.5
				var pw := tw + pad_x * 2.0 + (flag_w + 5.0 if flag_w > 0.0 else 0.0)
				var ph := float(c_fsz) + (8.0 if is_cap else 6.0)
				var rect := Rect2(sp.x - pw * 0.5, sp.y - ph * 0.5 - 10.0, pw, ph)
				if rect.position.x < 60.0 or rect.end.x > max_x:
					continue
				var hits := false
				for occ in occupied:
					if rect.intersects(occ):
						hits = true
						break
				if hits:
					continue
				if not drawn_names.has(cname):
					drawn_names[cname] = []
				(drawn_names[cname] as Array).append(sp)
				occupied.append(rect.grow(5.0))
				screen_badges.append(rect)
				# Phase 2: secondary city plates fade at z>=64 (capitals/focus keep full).
				var city_a: float = plaque_a * (0.55 if (z >= 64.0 and not is_cap and not is_focus_reg) else 1.0)
				canvas.draw_rect(Rect2(rect.position + Vector2(2.0, 3.0), rect.size), Color(0.02, 0.03, 0.03, 0.28 * city_a), true)
				canvas.draw_rect(Rect2(rect.position + Vector2(1.0, 1.5), rect.size), Color(0.03, 0.04, 0.04, 0.44 * city_a), true)
				var bg_c := Color(0.11, 0.16, 0.15, 0.90 * city_a) if is_cap else (Color(0.11, 0.15, 0.14, 0.80 * city_a) if (ctier >= 3 or is_focus_reg) else Color(0.10, 0.13, 0.12, 0.68 * city_a))
				var rim_c := Color(0.86, 0.73, 0.44, 0.94 * city_a) if (is_cap or is_focus_reg) else Color(0.68, 0.59, 0.40, 0.68 * city_a)
				canvas.draw_rect(rect, bg_c, true)
				canvas.draw_rect(rect, rim_c, false, 1.2 if is_cap else 1.0)
				canvas.draw_line(rect.position + Vector2(2.0, 1.5), Vector2(rect.end.x - 2.0, rect.position.y + 1.5), Color(0.98, 0.92, 0.76, 0.30 * city_a), 1.0)
				if is_cap:
					var cap_c := Color(0.94, 0.82, 0.50, 0.92 * city_a)
					canvas.draw_rect(Rect2(rect.position.x, rect.position.y + 1.0, 2.0, rect.size.y - 2.0), cap_c, true)
					canvas.draw_rect(Rect2(rect.end.x - 2.0, rect.position.y + 1.0, 2.0, rect.size.y - 2.0), cap_c, true)
				var tx_p := Vector2(rect.position.x + pad_x, rect.position.y + ph * 0.5 + float(c_fsz) * 0.34)
				var txt_c := Color(0.98, 0.94, 0.82, 0.96 * city_a) if (is_cap or ctier >= 3) else Color(0.90, 0.88, 0.81, 0.90 * city_a)
				theme.text(canvas, lbl_txt, tx_p, c_fsz, txt_c, "body")
				if flag_w > 0.0:
					var fl_r := Rect2(rect.end.x - pad_x - flag_w, rect.position.y + (ph - 10.5) * 0.5, flag_w, 10.5)
					Flags.draw_flag(canvas, own_cid, fl_r, sim.countries.get(own_cid, {}))


func draw_cities(canvas: CanvasItem, camera: MapCamera, theme, cities: Array, placed_labels: Array = [], ox: float = 0.0, vw: float = 1600.0, badges_only: bool = false, vh: float = 1000.0, screen_badges: Array = [], right_panel_open: bool = true, proj_fn: Callable = Callable()) -> void:
	if camera.zoom < 1.28:
		return
	var show_badges_all := camera.zoom > 1.85
	var show_badges_cap := camera.zoom > 1.45
	if badges_only and not show_badges_cap:
		return

	var sp := Vector2.ZERO if proj_fn.is_valid() else camera.screen_pan(ox)
	var shift: float = sp.x
	var pan_y: float = sp.y
	var occupied: Array = []
	if show_badges_cap:
		for lbl in placed_labels:
			var r = lbl.get("rect", null)
			if r is Rect2:
				occupied.append(Rect2((r as Rect2).position - Vector2(shift, pan_y), (r as Rect2).size).grow(4.0))
		for sb in screen_badges:
			if sb is Rect2:
				occupied.append(Rect2((sb as Rect2).position - Vector2(shift, pan_y), (sb as Rect2).size).grow(4.0))

	var cap_items: Array = []
	var other_items: Array = []
	var max_city_x := (vw - 328.0) if right_panel_open else (vw - 12.0)
	for city in cities:
		var is_cap := _capital_names.has(city.name)
		if badges_only and not is_cap and not show_badges_all:
			continue
		var p := _proj_geo(camera, Vector2(city.position[0], city.position[1]), proj_fn, 0.55)
		if p.x + shift < 54.0 or p.x + shift > max_city_x or p.y + pan_y < 82.0 or p.y + pan_y > vh - 76.0:
			continue
		if is_cap:
			cap_items.append({"city": city, "p": p, "cap": true})
		else:
			other_items.append({"city": city, "p": p, "cap": false})

	var ordered: Array = cap_items
	ordered.append_array(other_items)

	if not badges_only:
		_clear_mesh()
		var use_3d := camera.zoom > 2.0
		for item in ordered:
			var p: Vector2 = item.p
			if use_3d:
				_batch_city_3d(p, camera.zoom)
			else:
				var is_cap: bool = item.cap
				_push_circle(p, 4.2 if is_cap else 3.2, Color(0.15, 0.14, 0.11, 0.6))
				_push_circle(p, 3.0 if is_cap else 2.2, Color("f2d78c") if is_cap else Color("e8dcb8"))
				_push_circle(p, 1.3, Color("433728"))
		_flush_mesh(canvas)

	if not show_badges_cap:
		return

	var max_badge_x := (vw - 334.0) if right_panel_open else (vw - 12.0)
	for item in ordered:
		var is_cap: bool = item.cap
		if not show_badges_all and not is_cap:
			continue
		var cname: String = item.city.name
		var p: Vector2 = item.p
		var tw: float = _badge_widths.get(cname, -1.0)
		if tw < 0.0:
			tw = theme.body.get_string_size(cname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			_badge_widths[cname] = tw
		var offsets := [Vector2(11.0, 4.0), Vector2(-tw * 0.5, 19.0), Vector2(-tw - 13.0, 4.0), Vector2(-tw * 0.5, -10.0)]
		for off in offsets:
			var label_p: Vector2 = p + off
			var badge := Rect2(label_p.x - 4.0, label_p.y - 11.0, tw + 8.0, 14.0)
			var sx0 := badge.position.x + shift
			var sy0 := badge.position.y + pan_y
			if sx0 < 62.0 or sx0 + badge.size.x > max_badge_x or sy0 < 80.0 or sy0 + badge.size.y > vh - 72.0:
				continue
			var hits := false
			for occ in occupied:
				if badge.intersects(occ):
					hits = true
					break
			if not hits:
				occupied.append(badge.grow(4.0))
				screen_badges.append(Rect2(sx0, sy0, badge.size.x, badge.size.y))
				canvas.draw_rect(Rect2(badge.position + Vector2(1.0, 1.5), badge.size), Color(0.05, 0.04, 0.02, 0.30))
				canvas.draw_rect(badge, Color(0.94, 0.89, 0.76, 0.90) if is_cap else Color(0.92, 0.87, 0.74, 0.84))
				canvas.draw_rect(badge, Color("9a773a") if is_cap else Color(0.45, 0.37, 0.24, 0.65), false, 1.1 if is_cap else 1.0)
				theme.text(canvas, cname, label_p, 11, Color("29231a"), "body")
				break


func _append_cities_icons_to_mesh(camera: MapCamera, cities: Array) -> void:
	if camera.zoom < 1.28:
		return
	var use_3d := camera.zoom > 2.0
	var cap_pts: Array[Vector2] = []
	var other_pts: Array[Vector2] = []
	for city in cities:
		var p := camera.project(Vector2(city.position[0], city.position[1]))
		if _capital_names.has(city.name):
			cap_pts.append(p)
		else:
			other_pts.append(p)
	for p in cap_pts:
		if use_3d:
			_batch_city_3d(p, camera.zoom)
		else:
			_push_circle(p, 4.2, Color(0.15, 0.14, 0.11, 0.6))
			_push_circle(p, 3.0, Color("f2d78c"))
			_push_circle(p, 1.3, Color("433728"))
	for p in other_pts:
		if use_3d:
			_batch_city_3d(p, camera.zoom)
		else:
			_push_circle(p, 3.2, Color(0.15, 0.14, 0.11, 0.6))
			_push_circle(p, 2.2, Color("e8dcb8"))
			_push_circle(p, 1.3, Color("433728"))


# 文化/宗教图层的地图标签：按主体族群/信仰聚合州域，取人口加权质心。
# 调用方用返回数组的签名判断是否需要重建——任何州的归属族群变化都会改变签名。
static func build_ethno_groups(sim, layer_mode: String) -> Array:
	if sim == null:
		return []
	var key: String = "cultures" if layer_mode == "culture" else "religions"
	# 收集每个文化/宗教的成员区域（人口+几何中心+邻接）；锚点取最高人口"连续簇"
	# 的质心——跨洲文化（英伦+加拿大+澳洲、西班牙+拉美等）的全域平均会落在海上。
	var acc: Dictionary = {}
	for rid in sim.regions_meta.keys():
		var rid_s: String = str(rid)
		var rp: Dictionary = sim.region_pops.get(rid_s, {})
		var arr = rp.get(key, null)
		if arr == null:
			arr = sim.regions_meta[rid_s].get(key, [])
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
		if tag == "":
			continue
		var pop: float = float(rp.get("pop_m", sim.regions_meta[rid_s].get("population", 0.05)))
		pop = maxf(0.01, pop)
		var c: Array = sim.regions_meta[rid_s].get("center", [0.0, 0.0])
		var lon: float = float(c[0]) if c.size() > 0 else 0.0
		var lat: float = float(c[1]) if c.size() > 1 else 0.0
		var nbrs: Array = []
		var nb_raw = sim.regions_meta[rid_s].get("neighbors", [])
		if nb_raw is Array:
			for nb_v in nb_raw:
				nbrs.append(str(nb_v))
		var g: Dictionary = acc.get(tag, {"members": []})
		g["members"].append({"rid": rid_s, "pop": pop, "lon": lon, "lat": lat, "nbrs": nbrs})
		acc[tag] = g
	var out: Array = []
	var salt: float = 0.0 if layer_mode == "culture" else 0.37
	for tag in acc.keys():
		var members: Array = acc[tag]["members"]
		var pop_total: float = 0.0
		for m_v in members:
			pop_total += float(m_v["pop"])
		pop_total = maxf(0.01, pop_total)
		if members.size() < 2 and pop_total < 1.2:
			continue
		var center := _ethno_anchor(members)
		out.append({
			"tag": str(tag),
			"name": Data.culture_name(str(tag)) if layer_mode == "culture" else Data.religion_name(str(tag)),
			"pop": pop_total,
			"center": center,
			"regions": members.size(),
			"color": Data.tag_color(str(tag), salt),
		})
	out.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
	if out.size() > 26:
		out = out.slice(0, 26)
	return out


func build_ethno_world_labels(layers: MapLayers, sim, layer_mode: String, theme) -> Dictionary:
	var font := ensure_map_font(theme)
	var buckets: Array = []
	for _i in range(LABEL_LOD_COUNT):
		buckets.append([])
	var all_items: Array = []
	if layers == null or sim == null or font == null:
		return {"font": font, "all": all_items, "buckets": buckets}

	var key: String = "cultures" if layer_mode == "culture" else "religions"
	var acc: Dictionary = {}
	for region in layers.regions:
		var rid_s: String = str(region.id)
		var rp: Dictionary = sim.region_pops.get(rid_s, {})
		var arr = rp.get(key, null)
		if arr == null or (arr is Array and (arr as Array).is_empty()) or (arr is Dictionary and (arr as Dictionary).is_empty()):
			arr = sim.regions_meta.get(rid_s, {}).get(key, [])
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
		if tag == "":
			continue
		var pop: float = maxf(0.01, float(rp.get("pop_m", sim.regions_meta.get(rid_s, {}).get("population", 0.05))))
		var nb_raw = sim.regions_meta.get(rid_s, {}).get("neighbors", [])
		var nbrs: Array[String] = []
		if nb_raw is Array:
			for nb_v in nb_raw:
				nbrs.append(str(nb_v))
		if not acc.has(tag):
			acc[tag] = {}
		acc[tag][rid_s] = {"rid": rid_s, "pop": pop, "nbrs": nbrs}

	var cands: Array = []
	for tag in acc.keys():
		var by_rid: Dictionary = acc[tag]
		var visited: Dictionary = {}
		var lbl_name: String = Data.culture_name(str(tag)) if layer_mode == "culture" else Data.religion_name(str(tag))
		if lbl_name == "":
			continue
		var nat_norm := 0.0
		for ci in range(lbl_name.length()):
			nat_norm += _unit_char_width(font, lbl_name[ci])
		for rid0_v in by_rid.keys():
			var rid0: String = str(rid0_v)
			if visited.has(rid0):
				continue
			var stack: Array = [rid0]
			visited[rid0] = true
			var cluster_rids: Array = []
			var cluster_pop := 0.0
			while not stack.is_empty():
				var crid: String = str(stack.pop_back())
				cluster_rids.append(crid)
				cluster_pop += float(by_rid[crid]["pop"])
				for nb_s in by_rid[crid]["nbrs"]:
					if by_rid.has(nb_s) and not visited.has(nb_s):
						visited[nb_s] = true
						stack.append(nb_s)
			var sp: Dictionary = layers.compute_group_spine(cluster_rids)
			var base_area: float = float(sp.get("base_area", 4.0))
			if cluster_rids.size() < 2 and base_area < 38.0 and cluster_pop < 1.2:
				continue
			var perp_thick: float = float(sp.get("perp_thick", 4.0))
			var spine_len: float = float(sp.get("spine_len", 8.0))
			var usable_len := spine_len * 0.84
			var area_sz := pow(maxf(base_area, 1.0), 0.43) * 0.24
			var thick_cap := perp_thick * 0.84
			var len_cap := usable_len / maxf(nat_norm * 1.05, 0.85)
			var capsule_cap := minf(thick_cap, len_cap)
			var fit_boost := capsule_cap * 0.72
			area_sz = maxf(area_sz, minf(fit_boost, 10.5))
			var base_sz := clampf(minf(area_sz, capsule_cap), 0.0, 28.0)
			if base_sz < 1.35:
				continue
			var lod := 3
			if base_sz >= 11.5 and base_area >= 6000.0:
				lod = 0
			elif base_sz >= 6.4:
				lod = 1
			elif base_sz >= 4.4:
				lod = 2
			cands.append({
				"id": "%s_%d" % [str(tag), cands.size()],
				"text": lbl_name,
				"sp": sp,
				"rids": cluster_rids,
				"base_sz": base_sz,
				"lod": lod,
				"prio": cluster_pop * 12.0 + base_area * 0.08,
			})

	cands.sort_custom(func(a, b): return float(a.prio) > float(b.prio))
	var accepted: Array = []
	for cand in cands:
		var bake_px := clampi(int(round(float(cand.base_sz) * _lod_peak_zoom(int(cand.lod)))), 28, 64)
		var glyphs := _sample_curved_glyphs(font, str(cand.text), cand.sp, float(cand.base_sz), false, bake_px, layers, cand.rids)
		if glyphs.is_empty():
			continue
		var win_a := _lod_window(int(cand.lod))
		var blocked := false
		for prev in accepted:
			var win_b := _lod_window(int(prev.lod))
			var overlap := minf(win_a.y, win_b.y) - maxf(win_a.x, win_b.x)
			if overlap < 1.15:
				continue
			if _glyph_chains_collide(glyphs, prev.glyphs):
				blocked = true
				break
		if blocked:
			continue
		var item := {
			"id": cand.id,
			"kind": "country",
			"text": cand.text,
			"lod": int(cand.lod),
			"base_sz": float(cand.base_sz),
			"bake_px": bake_px,
			"angle": float(cand.sp.get("angle", 0.0)),
			"glyphs": glyphs,
			"center_base": MapLayers.eval_spine(cand.sp.p0, cand.sp.p1, cand.sp.p2, 0.5),
			"ink": Color(0.11, 0.10, 0.08, 0.74),
			"halo": Color(0.98, 0.95, 0.87, 0.44),
			"decentralized": false,
		}
		accepted.append(item)
		buckets[int(cand.lod)].append(item)
		all_items.append(item)

	return {"font": font, "all": all_items, "buckets": buckets}


# 文化/宗教标签锚点：从同标签成员区域中取最高人口连通簇（BFS 邻接），返回簇内
# 人口加权质心（经度以簇内最高人口区域为参考环绕展开，避免跨 180 度线跳变）。
static func _ethno_anchor(members: Array) -> Vector2:
	if members.is_empty():
		return Vector2.ZERO
	var by_rid: Dictionary = {}
	for m_v in members:
		by_rid[str(m_v["rid"])] = m_v
	var visited: Dictionary = {}
	var best_cluster: Array = []
	var best_pop := -1.0
	for m_v in members:
		var rid0: String = str(m_v["rid"])
		if visited.has(rid0):
			continue
		var cluster: Array = []
		var cluster_pop := 0.0
		var stack: Array = [rid0]
		visited[rid0] = true
		while not stack.is_empty():
			var rid_s: String = str(stack.pop_back())
			var m: Dictionary = by_rid[rid_s]
			cluster.append(m)
			cluster_pop += float(m["pop"])
			for nb_v in m["nbrs"]:
				var nb_s: String = str(nb_v)
				if by_rid.has(nb_s) and not visited.has(nb_s):
					visited[nb_s] = true
					stack.append(nb_s)
		if cluster_pop > best_pop:
			best_pop = cluster_pop
			best_cluster = cluster
	var ref_lon := 0.0
	var ref_pop := -1.0
	for m_v in best_cluster:
		if float(m_v["pop"]) > ref_pop:
			ref_pop = float(m_v["pop"])
			ref_lon = float(m_v["lon"])
	var dx := 0.0
	var lat_sum := 0.0
	var w_sum := 0.0
	for m_v in best_cluster:
		var w: float = maxf(0.01, float(m_v["pop"]))
		dx += wrapf(float(m_v["lon"]) - ref_lon, -180.0, 180.0) * w
		lat_sum += float(m_v["lat"]) * w
		w_sum += w
	return Vector2(wrapf(ref_lon + dx / maxf(0.01, w_sum), -180.0, 180.0), lat_sum / maxf(0.01, w_sum))


# 跨经度 wrap 的地理虚线段：|dlon|>180 时在 ±180 分界断开成两段分别投影，
# 否则军队/舰队航线跨太平洋/白令海时会在地图上横贯整幅世界。
func _draw_wrapped_dashed_geo(canvas: CanvasItem, camera: MapCamera, proj_fn: Callable, ga: Vector2, gb: Vector2, color: Color, width: float, dash_len: float) -> void:
	var raw_dlon: float = gb.x - ga.x
	var dlon: float = wrapf(raw_dlon, -180.0, 180.0)
	var a_x := wrapf(ga.x, -180.0, 180.0)
	if absf(raw_dlon - dlon) < 0.001:
		# 未跨越 ±180 分界：普通一段虚线
		canvas.draw_dashed_line(_proj_geo(camera, ga, proj_fn, 0.0), _proj_geo(camera, gb, proj_fn, 0.0), color, width, dash_len, true, true)
		return
	var b_x := a_x + dlon
	var edge_x := 180.0 if dlon > 0.0 else -180.0
	var t_edge := clampf((edge_x - a_x) / (dlon), 0.0, 1.0)
	var edge_y := lerpf(ga.y, gb.y, t_edge)
	var b_norm := Vector2(wrapf(b_x, -180.0, 180.0), gb.y)
	# 第一段：起点 → 分界；第二段：对侧分界 → 终点
	canvas.draw_dashed_line(_proj_geo(camera, ga, proj_fn, 0.0), _proj_geo(camera, Vector2(edge_x, edge_y), proj_fn, 0.0), color, width, dash_len, true, true)
	canvas.draw_dashed_line(_proj_geo(camera, Vector2(-edge_x, edge_y), proj_fn, 0.0), _proj_geo(camera, b_norm, proj_fn, 0.0), color, width, dash_len, true, true)


# 殖民瞄准：可开拓边疆的金色脉冲标记。
func draw_colony_targets(canvas: CanvasItem, camera: MapCamera, layers: MapLayers, targets: Dictionary, ox: float = 0.0, vw: float = 1600.0, vh: float = 1000.0, proj_fn: Callable = Callable()) -> void:
	if targets.is_empty():
		return
	var pulse: float = fmod(float(Time.get_ticks_msec()) / 1400.0, 1.0)
	# 逐世界拷贝绘制（相机贴近经度 wrap 边缘时 0 号拷贝不可见，目标标记会凭空消失），
	# 并复用单次 camera.project 结果（原先同一坐标被投影两次）。
	var offsets: Array = [0.0] if proj_fn.is_valid() else camera.tile_offsets(vw)
	for t_ox in offsets:
		var sp := Vector2.ZERO if proj_fn.is_valid() else camera.screen_pan(float(t_ox))
		for rid in targets.keys():
			if not layers.region_index.has(str(rid)):
				continue
			var rm: Dictionary = layers.region_index[str(rid)]
			var c: Array = rm.center
			var p: Vector2
			if proj_fn.is_valid():
				var bp := MapCamera.geo_to_base(Vector2(float(c[0]), float(c[1])))
				p = proj_fn.call(bp.x, bp.y, 0.0)
				if p.x < -5000.0:
					continue
			else:
				p = camera.project(Vector2(float(c[0]), float(c[1]))) + sp
			if p.x < -40.0 or p.x > vw + 40.0 or p.y < -40.0 or p.y > vh + 40.0:
				continue
			canvas.draw_arc(p, 9.0 + pulse * 5.0, 0.0, TAU, 22, Color(0.97, 0.79, 0.32, 0.85 - pulse * 0.5), 1.8, true)
			canvas.draw_circle(p, 2.4, Color(0.99, 0.88, 0.50, 0.95))
			canvas.draw_arc(p, 3.6, 0.0, TAU, 14, Color(0.97, 0.79, 0.32, 0.9), 1.1, true)


# 通用地图动作镜头高亮与州域浮标（建造 / 政令 / 外交 / 殖民 / 军事 / 贸易）
func draw_lens_overlay(canvas: CanvasItem, camera: MapCamera, layers: MapLayers, theme, overlay: Dictionary, vw: float = 1600.0, vh: float = 1000.0, proj_fn: Callable = Callable()) -> void:
	if overlay.is_empty():
		return
	var pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) / 380.0)
	var font_n: Font = theme.font("numbers") if theme != null else ThemeDB.fallback_font
	var font_b: Font = theme.font("body") if theme != null else font_n
	var offsets: Array = [0.0] if proj_fn.is_valid() else camera.tile_offsets(vw)
	for t_ox in offsets:
		var sp := Vector2.ZERO if proj_fn.is_valid() else camera.screen_pan(float(t_ox))
		for rid_v in overlay.keys():
			var rid: String = str(rid_v)
			if not layers.region_index.has(rid):
				continue
			var entry: Dictionary = overlay[rid_v]
			var col: Color = entry.get("color", Color(0.32, 0.82, 0.54, 0.42))
			var alpha: float = float(entry.get("alpha", 0.36))
			var eligible: bool = bool(entry.get("eligible", true))
			# Fill pre-triangulated polygon softly in 2D map view via triangle array (zero re-triangulation error)
			if not proj_fn.is_valid() and layers.region_base_tris.has(rid):
				var btris: PackedVector2Array = layers.region_base_tris[rid]
				if btris.size() >= 3 and (btris.size() % 3 == 0):
					var z: float = camera.zoom
					var bo: Vector2 = camera.base_origin(float(t_ox))
					var spts := PackedVector2Array()
					var scols := PackedColorArray()
					spts.resize(btris.size())
					scols.resize(btris.size())
					var fill_c := Color(col.r, col.g, col.b, alpha * (0.88 + 0.16 * pulse if eligible else 0.45))
					for ti in range(btris.size()):
						spts[ti] = btris[ti] * z + bo
						scols[ti] = fill_c
					RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), PackedInt32Array(), spts, scols)
			# Floating action pill at region center
			var rm: Dictionary = layers.region_index[rid]
			var c: Array = rm.center
			var p: Vector2
			if proj_fn.is_valid():
				var bp := MapCamera.geo_to_base(Vector2(float(c[0]), float(c[1])))
				p = proj_fn.call(bp.x, bp.y, 0.0)
				if p.x < -5000.0:
					continue
			else:
				p = camera.project(Vector2(float(c[0]), float(c[1]))) + sp
			if p.x < -40.0 or p.x > vw + 40.0 or p.y < -40.0 or p.y > vh + 40.0:
				continue
			var lbl: String = str(entry.get("label", ""))
			if lbl != "":
				var tw: float = font_b.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
				var box := Rect2(p.x - tw * 0.5, p.y - 10.0, tw, 18.0)
				canvas.draw_rect(box, Color(0.08, 0.12, 0.13, 0.90))
				canvas.draw_rect(box, Color(col.r, col.g, col.b, 0.95), false, 1.3)
				canvas.draw_string(font_b, Vector2(box.position.x + 6.0, box.position.y + 13.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#f5edd8"))
			elif eligible and not bool(entry.get("suppress_dot", false)):
				canvas.draw_arc(p, 7.0 + pulse * 4.0, 0.0, TAU, 18, Color(col.r, col.g, col.b, 0.90), 1.6, true)
				canvas.draw_circle(p, 2.5, Color("#f5edd8"))


func draw_conflict_badge(canvas: CanvasItem, camera: MapCamera, layers: MapLayers, theme, sim, ox: float = 0.0, vw: float = 1600.0, vh: float = 1000.0, proj_fn: Callable = Callable()) -> void:
	var sp := Vector2.ZERO if proj_fn.is_valid() else camera.screen_pan(ox)

	# 1. A* Army marching routes + stationed military banner tokens
	for ai in range(sim.armies.size()):
		var army: Dictionary = sim.armies[ai]
		var cur_rid: String = str(army.get("state", ""))
		if not layers.region_index.has(cur_rid):
			continue
		var rm: Dictionary = layers.region_index[cur_rid]
		var cur_geo := Vector2(float(rm.center[0]), float(rm.center[1]))
		var apath: Array = army.get("path", [])
		var draw_geo := cur_geo
		if not apath.is_empty():
			var first_next := str(apath[0])
			if layers.region_index.has(first_next):
				var nrm: Dictionary = layers.region_index[first_next]
				var ngeo := Vector2(float(nrm.center[0]), float(nrm.center[1]))
				var prog_a: float = clampf(float(army.get("progress", 0.0)), 0.0, 1.0)
				if absf(ngeo.x - cur_geo.x) <= 180.0:
					draw_geo = cur_geo.lerp(ngeo, prog_a)
		var base_p := _proj_geo(camera, draw_geo, proj_fn, 1.15 if proj_fn.is_valid() else 0.5)
		var offset := Vector2(0.0, -24.0 - float(ai) * 14.0) if proj_fn.is_valid() else Vector2(float(ai % 2) * 24.0 - 12.0, -20.0 - float(int(ai / 2)) * 16.0)
		var p := base_p + offset
		if not apath.is_empty():
			var prev_p := _proj_geo(camera, draw_geo, proj_fn, 0.35)
			var prev_geo := draw_geo
			for step_rid in apath:
				var srid := str(step_rid)
				if not layers.region_index.has(srid):
					continue
				var srm: Dictionary = layers.region_index[srid]
				var next_p := _proj_geo(camera, Vector2(srm.center[0], srm.center[1]), proj_fn, 0.35)
				_draw_wrapped_dashed_geo(canvas, camera, proj_fn, Vector2(prev_geo.x, prev_geo.y), Vector2(srm.center[0], srm.center[1]), Color("f0c869"), 2.2, 6.0)
				prev_geo = Vector2(srm.center[0], srm.center[1])
				prev_p = next_p
			canvas.draw_circle(prev_p, 4.0, Color("f0c869"))
		if p.x + sp.x >= -60.0 and p.x + sp.x <= vw + 60.0 and p.y + sp.y >= -60.0 and p.y + sp.y <= vh + 60.0:
			var units: Dictionary = army.get("units", {})
			var batts: int = int(units.get("infantry", 0)) + int(units.get("artillery", 0)) + int(units.get("cavalry", 0))
			var shield := Rect2(p.x - 18.0, p.y - 9.0, 36.0, 17.0)
			canvas.draw_rect(Rect2(shield.position + Vector2(1.5, 2.0), shield.size), Color(0.05, 0.04, 0.04, 0.55))
			canvas.draw_rect(shield, Color("294769") if apath.is_empty() else Color("6e2b21"))
			canvas.draw_rect(shield, Color("e2be72"), false, 1.2)
			var albl := "⚔%d" % batts
			theme.text(canvas, albl, Vector2(shield.position.x + 5.0, shield.position.y + 12.0), 9, Color("f6ebd2"), "numbers")

	# 2. Ocean Fleets + Naval Missions & Paths
	var sea_nodes: Dictionary = MilitaryEngine.SEA_NODES
	for fi in range(sim.fleets.size()):
		var fl: Dictionary = sim.fleets[fi]
		var fnode: String = str(fl.get("node", ""))
		if not sea_nodes.has(fnode):
			continue
		var fpath: Array = fl.get("path", [])
		var fgeo: Vector2 = sea_nodes[fnode]
		if not fpath.is_empty() and sea_nodes.has(str(fpath[0])):
			var fngeo: Vector2 = sea_nodes[str(fpath[0])]
			if absf(fngeo.x - fgeo.x) <= 180.0:
				fgeo = fgeo.lerp(fngeo, clampf(float(fl.get("progress", 0.0)), 0.0, 1.0))
		var fp := _proj_geo(camera, fgeo, proj_fn, 0.95 if proj_fn.is_valid() else 0.25)
		if proj_fn.is_valid():
			fp += Vector2(0.0, -22.0)
		if not fpath.is_empty():
			var prev_fnode_geo: Vector2 = fgeo
			for fn_id in fpath:
				var fn_s := str(fn_id)
				if sea_nodes.has(fn_s):
					_draw_wrapped_dashed_geo(canvas, camera, proj_fn, prev_fnode_geo, sea_nodes[fn_s], Color("72bce8"), 1.8, 5.0)
					prev_fnode_geo = sea_nodes[fn_s]
		if fp.x + sp.x >= -60.0 and fp.x + sp.x <= vw + 60.0 and fp.y + sp.y >= -60.0 and fp.y + sp.y <= vh + 60.0:
			var funits: Dictionary = fl.get("units", {})
			var ships: int = int(funits.get("frigates", 0)) + int(funits.get("ironclads", 0))
			# 舰数位数增加时字号/圆标半径自适应，确保锚+数字始终完整落在圆形徽章内。
			var mlbl := "⚓%d" % ships
			var fsize := 9
			var lbl_w: float = theme.measure(mlbl, fsize, "numbers")
			if lbl_w > 40.0:
				fsize = 8
				lbl_w = theme.measure(mlbl, fsize, "numbers")
			var badge_r: float = clampf(sqrt(pow(lbl_w * 0.5, 2.0) + 9.0) + 2.5, 11.0, 34.0)
			canvas.draw_circle(fp + Vector2(1.0, 1.5), badge_r + 0.5, Color(0.04, 0.08, 0.14, 0.55))
			canvas.draw_circle(fp, badge_r, Color("1a3c61"))
			canvas.draw_arc(fp, badge_r, 0.0, TAU, 24, Color("8ac6eb"), 1.4, true)
			theme.text(canvas, mlbl, fp + Vector2(-lbl_w * 0.5, float(fsize) * 0.36), fsize, Color("e4f2fb"), "numbers")

	# 3. Mass Migration Target Indicators
	for w in sim.mass_migrations:
		var mrid := str(w.get("target_region", ""))
		if layers.region_index.has(mrid):
			var mrm: Dictionary = layers.region_index[mrid]
			var mp := _proj_geo(camera, Vector2(mrm.center[0], mrm.center[1]), proj_fn, 0.4) + Vector2(18.0, -18.0)
			if mp.x + sp.x >= -60.0 and mp.x + sp.x <= vw + 60.0 and mp.y + sp.y >= -60.0 and mp.y + sp.y <= vh + 60.0:
				canvas.draw_circle(mp, 9.5, Color("24633e"))
				canvas.draw_arc(mp, 9.5, 0.0, TAU, 18, Color("86e09f"), 1.4, true)
				theme.text(canvas, "迁", mp + Vector2(-5.0, 3.5), 9, Color("f0f9f2"), "body")
				if camera.zoom >= 0.85:
					var cz_lbl: String = str(w.get("culture_zh", "移民"))
					var rem_wk: int = int(w.get("remaining_weeks", w.get("weeks_left", 0)))
					var pill_s := "%s·余%d周" % [cz_lbl, rem_wk]
					var pw: float = theme.measure(pill_s, 8, "body") + 10.0
					var pr := Rect2(mp.x + 12.0, mp.y - 7.5, pw, 15.0)
					canvas.draw_rect(pr, Color(0.08, 0.22, 0.14, 0.88))
					canvas.draw_rect(pr, Color("7ee09b"), false, 1.0)
					theme.text(canvas, pill_s, Vector2(pr.position.x + 5.0, pr.position.y + 11.0), 8, Color("eaf8ee"), "body")

	# 4. Strait Toll Markers (owned straits or medium+ zoom)
	var strait_by_id: Dictionary = {}
	if sim.strait_breakdown is Array:
		for st_row in sim.strait_breakdown:
			if st_row is Dictionary:
				strait_by_id[str(st_row.get("id", ""))] = st_row
	elif sim.strait_breakdown is Dictionary:
		strait_by_id = sim.strait_breakdown
	for st_spec in Data.STRAITS:
		var sid := str(st_spec.id)
		var st_info: Dictionary = strait_by_id.get(sid, {})
		var st_owned := bool(st_info.get("controlled", st_info.get("owned", false)))
		if not st_owned and camera.zoom < 1.25:
			continue
		var snode := str(st_spec.get("node", ""))
		var regs: Array = st_spec.get("regions", [])
		var s_geo := Vector2.ZERO
		if not regs.is_empty() and layers.region_index.has(str(regs[0])):
			var r0: Dictionary = layers.region_index[str(regs[0])]
			s_geo = Vector2(r0.center[0], r0.center[1])
		elif sea_nodes.has(snode):
			s_geo = sea_nodes[snode]
		else:
			continue
		var st_p := _proj_geo(camera, s_geo, proj_fn, 0.2) + Vector2(-16.0, 14.0)
		if st_p.x + sp.x >= -60.0 and st_p.x + sp.x <= vw + 60.0 and st_p.y + sp.y >= -60.0 and st_p.y + sp.y <= vh + 60.0:
			var rev := float(st_info.get("income", st_info.get("revenue", 0.0)))
			if st_owned:
				canvas.draw_rect(Rect2(st_p.x - 16.0, st_p.y - 7.0, 34.0, 14.0), Color(0.14, 0.24, 0.16, 0.88))
				canvas.draw_rect(Rect2(st_p.x - 16.0, st_p.y - 7.0, 34.0, 14.0), Color("e5c15e"), false, 1.0)
				theme.text(canvas, "税£%d" % int(round(rev)), Vector2(st_p.x - 13.0, st_p.y + 3.5), 8, Color("f6e8ba"), "numbers")

	# 5. Active Frontline War Goal & Live Battles Medallion
	if not sim.conflict.state.is_empty():
		var goal_id: String = sim.conflict.state.get("goal_region", "")
		if layers.region_index.has(goal_id):
			var r: Dictionary = layers.region_index[goal_id]
			var p := _proj_geo(camera, Vector2(r.center[0], r.center[1]), proj_fn, 0.6)
			var sx: float = p.x + sp.x
			var sy: float = p.y + sp.y
			if sx >= -80.0 and sx <= vw + 80.0 and sy >= -80.0 and sy <= vh + 80.0:
				var occ := int(round(float(sim.conflict.state.get("occupation", 0.0))))
				canvas.draw_circle(p + Vector2(1.5, 2.5), 18.0, Color(0.08, 0.04, 0.04, 0.55))
				canvas.draw_circle(p, 17.5, Color("6e241f"))
				canvas.draw_arc(p, 17.5, 0.0, TAU, 28, Color("dcb871"), 2.0, true)
				canvas.draw_line(p + Vector2(-7, 7), p + Vector2(7, -7), Color("f1e3c4"), 2.0, true)
				canvas.draw_line(p + Vector2(7, 7), p + Vector2(-7, -7), Color("f1e3c4"), 2.0, true)
				canvas.draw_line(p + Vector2(-8, 3), p + Vector2(-3, 8), Color("dcb871"), 2.0, true)
				canvas.draw_line(p + Vector2(8, 3), p + Vector2(3, 8), Color("dcb871"), 2.0, true)
				var tag := "战线 %d%%" % occ
				if not sim.battles.is_empty():
					var bt0: Dictionary = sim.battles[0]
					tag = "会战 %d%% · %.0f:%.0f" % [occ, float(bt0.get("att_power", 0.0)), float(bt0.get("def_power", 0.0))]
				var tw: float = theme.body.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
				var tag_rect := Rect2(p.x - tw * 0.5 - 6.0, p.y + 19.0, tw + 12.0, 15.0)
				canvas.draw_rect(tag_rect, Color(0.18, 0.08, 0.07, 0.9))
				canvas.draw_rect(tag_rect, Color("c9a25e"), false, 1.0)
				theme.text(canvas, tag, Vector2(tag_rect.position.x + 6.0, tag_rect.position.y + 11.0), 10, Color("f3e5c7"), "body")


func build_world_prop_mesh(zoom: float, layers: MapLayers, sim, layer: String, countries: Dictionary, cities: Array) -> Dictionary:
	_prop_cam.zoom = zoom
	_prop_cam.pan = Vector2.ZERO
	_clear_mesh()
	if layer == "trade":
		_append_trade_routes_to_mesh(_prop_cam, sim, countries, true, layers)
	elif layer == "political":
		# Static pre-authored maritime sea-lane network embedded directly into base map layer!
		_append_static_sea_lanes_to_mesh(_prop_cam, sim)
	if zoom >= 1.28:
		_append_cities_icons_to_mesh(_prop_cam, cities)
	return _take_mesh()


func draw_3d(canvas: CanvasItem, camera: MapCamera, layers: MapLayers, sim, ox: float = 0.0, vw: float = 1600.0, vh: float = 1000.0) -> void:
	if camera.zoom <= 2.0:
		return
	_clear_mesh()
	_append_3d_to_mesh(camera, layers, sim, ox, vw, true, vh)
	_flush_mesh(canvas)


func _append_3d_to_mesh(camera: MapCamera, layers: MapLayers, sim, ox: float, vw: float, cull_screen: bool, vh: float = 1000.0) -> void:
	if camera.zoom <= 2.0:
		return
	var z: float = camera.zoom
	var bo: Vector2 = camera.base_origin(ox)
	var sp := camera.screen_pan(ox)
	var s := clampf((z - 2.0) * 5.2, 4.0, 12.5)
	var placed_cells: Dictionary = {}
	var cell_px: float = 58.0
	var off: Vector2 = MapCamera.CENTER * (1.0 - z)
	var rbboxes := layers.region_base_bbox
	var rcenters := layers.region_base_center
	var sim_bldgs: Dictionary = sim.buildings
	for region in layers.regions:
		var rid: String = region.id
		if cull_screen:
			if rbboxes.has(rid):
				var bb: Rect2 = rbboxes[rid]
				var sx0 := bb.position.x * z + bo.x
				var sy0 := bb.position.y * z + bo.y
				if sx0 > vw + 60.0 or sx0 + bb.size.x * z < -60.0 or sy0 > vh + 60.0 or sy0 + bb.size.y * z < -60.0:
					continue
			else:
				var sr := camera.screen_rect(layers.region_geo_bbox[rid])
				if sr.position.x + sp.x > vw + 60.0 or sr.position.x + sr.size.x + sp.x < -60.0 or sr.position.y + sp.y > vh + 60.0 or sr.position.y + sr.size.y + sp.y < -60.0:
					continue
		var p: Vector2 = (rcenters[rid] as Vector2) * z + off if rcenters.has(rid) else camera.project(Vector2(region.center[0], region.center[1]))
		var cell_key := ((int(floor(p.x / cell_px)) + 4096) << 16) | (int(floor(p.y / cell_px)) + 4096)
		if placed_cells.has(cell_key):
			continue
		placed_cells[cell_key] = true
		var bldgs: Dictionary = sim_bldgs.get(rid, {})
		if not bldgs.is_empty():
			var kind := _dominant_building(bldgs)
			if kind != "":
				_batch_building_3d(p, kind, s)
		elif str(region.terrain).find("林") >= 0:
			_batch_tree(p + Vector2(-s * 0.9, 0.0), s * 0.78)
			_batch_tree(p + Vector2(s * 0.5, s * 0.3), s * 0.68)


func draw_animations(canvas: CanvasItem, camera: MapCamera, layers: MapLayers, sim, layer: String, ox: float = 0.0, vw: float = 1600.0, vh: float = 1000.0, proj_fn: Callable = Callable()) -> void:
	var sp := Vector2.ZERO if proj_fn.is_valid() else camera.screen_pan(ox)
	var shift: float = sp.x
	var pan_y: float = sp.y
	var phase := fmod(_smoke_phase, 1.0)

	if layer == "trade":
		var countries := layers.countries
		var suez_open: bool = "build_suez" in sim.completed_decisions
		var panama_open: bool = "build_panama" in sim.completed_decisions
		var from_meta: Dictionary = countries.get(sim.player, {})
		if not from_meta.is_empty():
			var start_geo := Vector2(from_meta.center[0], from_meta.center[1])
			var start_port: String = _resolve_sea_port(sim.player, start_geo, suez_open, panama_open)
			var s_geo: Vector2 = SEA_NODES.get(start_port, start_geo)
			var partners: Array = _active_trade_partners(sim, countries)
			for idx in range(partners.size()):
				var pid: String = partners[idx]
				var pm: Dictionary = countries[pid]
				var end_geo := Vector2(pm.center[0], pm.center[1])
				var end_port: String = _resolve_sea_port(pid, end_geo, suez_open, panama_open)
				var e_geo: Vector2 = SEA_NODES.get(end_port, end_geo)
				var pts: Array = trade_route_geo(layers, sim, pid).slice(1)
				if pts.size() < 2:
					continue
				var mt := fmod(phase + float(idx) * 0.11, 1.0)
				var g_cur := _sample_geo_polyline(pts, mt)
				var g_next := _sample_geo_polyline(pts, fmod(mt + 0.015, 1.0))
				var pos := _proj_geo(camera, g_cur, proj_fn, 0.2)
				if pos.x + shift < -36.0 or pos.x + shift > vw + 36.0 or pos.y + pan_y < -36.0 or pos.y + pan_y > vh + 40.0:
					continue
				var nxt_g := g_next
				if nxt_g.x - g_cur.x > 180.0:
					nxt_g.x -= 360.0
				elif nxt_g.x - g_cur.x < -180.0:
					nxt_g.x += 360.0
				var fwd := (_proj_geo(camera, nxt_g, proj_fn, 0.2) - pos).normalized()
				if fwd.length_squared() < 0.01:
					fwd = Vector2.RIGHT
				var side := Vector2(-fwd.y, fwd.x)
				# Wake ripple behind steamer
				canvas.draw_line(pos - fwd * 4.0, pos - fwd * 10.0 + side * 3.0, Color(0.95, 0.92, 0.80, 0.42), 1.1, true)
				canvas.draw_line(pos - fwd * 4.0, pos - fwd * 10.0 - side * 3.0, Color(0.95, 0.92, 0.80, 0.42), 1.1, true)
				# Sleek brass-trimmed steamer silhouette
				var hull := PackedVector2Array([
					pos + fwd * 5.2,
					pos + side * 2.2 - fwd * 1.5,
					pos - fwd * 4.2,
					pos - side * 2.2 - fwd * 1.5,
				])
				canvas.draw_colored_polygon(hull, Color("2c4445"))
				canvas.draw_polyline(PackedVector2Array([hull[0], hull[1], hull[2], hull[3], hull[0]]), Color("efd696"), 1.0, true)
				canvas.draw_circle(pos + fwd * 0.6, 1.4, Color("f6d47d"))

	if not sim.conflict.state.is_empty():
		var goal_id: String = sim.conflict.state.get("goal_region", "")
		if layers.region_index.has(goal_id):
			var r: Dictionary = layers.region_index[goal_id]
			var p := _proj_geo(camera, Vector2(r.center[0], r.center[1]), proj_fn, 0.6)
			if p.x + shift >= -60.0 and p.x + shift <= vw + 60.0 and p.y + pan_y >= -60.0 and p.y + pan_y <= vh + 60.0:
				var pulse_r := 19.0 + sin(phase * TAU) * 3.2
				var pulse_a := 0.46 - 0.18 * sin(phase * TAU)
				canvas.draw_arc(p, pulse_r, 0.0, TAU, 28, Color(0.95, 0.72, 0.36, pulse_a), 1.7, true)
				var outer_t := fmod(phase * 1.4, 1.0)
				canvas.draw_arc(p, 18.0 + outer_t * 14.0, 0.0, TAU, 28, Color(0.86, 0.34, 0.24, (1.0 - outer_t) * 0.38), 1.3, true)

	# Animated marching pips for active A* army & fleet movements + migration rings
	for a in sim.armies:
		var apath: Array = a.get("path", [])
		var cur_rid := str(a.get("state", ""))
		if not apath.is_empty() and layers.region_index.has(cur_rid) and layers.region_index.has(str(apath[0])):
			var r_a: Dictionary = layers.region_index[cur_rid]
			var r_b: Dictionary = layers.region_index[str(apath[0])]
			var p_a := _proj_geo(camera, Vector2(r_a.center[0], r_a.center[1]), proj_fn, 0.5)
			var p_b := _proj_geo(camera, Vector2(r_b.center[0], r_b.center[1]), proj_fn, 0.5)
			var mp := p_a.lerp(p_b, clampf(float(a.get("progress", 0.0)), 0.0, 1.0))
			if mp.x + shift >= -40.0 and mp.x + shift <= vw + 40.0 and mp.y + pan_y >= -40.0 and mp.y + pan_y <= vh + 40.0:
				canvas.draw_circle(mp, 4.5, Color("f6d47d"))
				canvas.draw_arc(mp, 7.0 + sin(phase * TAU) * 1.5, 0.0, TAU, 16, Color(0.96, 0.80, 0.40, 0.65), 1.2, true)
	for w in sim.mass_migrations:
		var wrid := str(w.get("target_region", ""))
		if layers.region_index.has(wrid):
			var wr: Dictionary = layers.region_index[wrid]
			var wp := _proj_geo(camera, Vector2(wr.center[0], wr.center[1]), proj_fn, 0.4) + Vector2(18.0, -18.0)
			if wp.x + shift >= -40.0 and wp.x + shift <= vw + 40.0 and wp.y + pan_y >= -40.0 and wp.y + pan_y <= vh + 40.0:
				canvas.draw_arc(wp, 12.0 + sin(phase * TAU) * 2.5, 0.0, TAU, 20, Color(0.45, 0.88, 0.58, 0.58), 1.4, true)


func _dominant_building(buildings: Dictionary) -> String:
	var best := ""
	var best_level := 0
	for b in buildings:
		if int(buildings[b]) > best_level and Data.BUILDINGS.has(b):
			best_level = int(buildings[b])
			best = b
	return best


func _ensure_unit_10() -> void:
	if _unit_10.size() == 10:
		return
	_unit_10.resize(10)
	for i in range(10):
		var a := TAU * float(i) / 10.0
		_unit_10[i] = Vector2(cos(a), sin(a))


func _clear_mesh() -> void:
	_tri_pts.clear()
	_tri_cols.clear()
	_line_pts.clear()
	_line_cols.clear()


func _push_tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	_tri_pts.append(a)
	_tri_pts.append(b)
	_tri_pts.append(c)
	_tri_cols.append(col)
	_tri_cols.append(col)
	_tri_cols.append(col)


func _push_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	_push_tri(a, b, c, col)
	_push_tri(a, c, d, col)


func _push_rect(r: Rect2, col: Color) -> void:
	var p := r.position
	var s := r.size
	_push_quad(p, Vector2(p.x + s.x, p.y), p + s, Vector2(p.x, p.y + s.y), col)


func _push_line_w(a: Vector2, b: Vector2, col: Color, w: float = 1.0) -> void:
	var d := b - a
	var lsq := d.length_squared()
	if lsq < 0.0001:
		return
	var inv := 0.5 * w / sqrt(lsq)
	var n := Vector2(-d.y * inv, d.x * inv)
	_push_quad(a - n, b - n, b + n, a + n, col)


func _push_quad_outline(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color, w: float = 1.0) -> void:
	_push_line_w(a, b, col, w)
	_push_line_w(b, c, col, w)
	_push_line_w(c, d, col, w)
	_push_line_w(d, a, col, w)


func _push_circle(center: Vector2, r: float, col: Color) -> void:
	_ensure_unit_10()
	var p0 := center + _unit_10[0] * r
	for i in range(1, 9):
		_push_tri(p0, center + _unit_10[i] * r, center + _unit_10[i + 1] * r, col)


func _flush_mesh(canvas: CanvasItem) -> void:
	if _tri_pts.size() >= 3:
		# 空 indices = 顺序三角形，免去 O(n) 恒等填充。
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), PackedInt32Array(), _tri_pts, _tri_cols)
	if _line_pts.size() >= 2:
		canvas.draw_multiline_colors(_line_pts, _line_cols, -1.0)
	_clear_mesh()


func _take_mesh() -> Dictionary:
	var idx := PackedInt32Array()
	idx.resize(_tri_pts.size())
	for i in range(_tri_pts.size()):
		idx[i] = i
	var out := {
		"indices": idx,
		"pts": _tri_pts.duplicate(),
		"cols": _tri_cols.duplicate(),
		"lpts": _line_pts.duplicate(),
		"lcols": _line_cols.duplicate(),
	}
	_clear_mesh()
	return out


func _batch_iso_cube(p: Vector2, w: float, h: float, top: Color, left: Color, right: Color) -> void:
	var hw := w * 0.5
	_push_quad(
		p + Vector2(-hw, -h + hw * 0.5),
		p + Vector2(0.0, -h + w * 0.5),
		p + Vector2(0.0, w * 0.5),
		p + Vector2(-hw, hw * 0.5),
		left
	)
	_push_quad(
		p + Vector2(hw, -h + hw * 0.5),
		p + Vector2(0.0, -h + w * 0.5),
		p + Vector2(0.0, w * 0.5),
		p + Vector2(hw, hw * 0.5),
		right
	)
	var ta := p + Vector2(0.0, -h)
	var tb := p + Vector2(hw, -h + hw * 0.5)
	var tc := p + Vector2(0.0, -h + w * 0.5)
	var td := p + Vector2(-hw, -h + hw * 0.5)
	_push_quad(ta, tb, tc, td, top)
	_push_quad_outline(ta, tb, tc, td, Color(0.18, 0.14, 0.10, 0.35), 1.0)


func _batch_shadow(p: Vector2, rx: float, ry: float) -> void:
	_push_quad(
		p + Vector2(-rx, ry * 0.3),
		p + Vector2(rx * 0.2, -ry * 0.2),
		p + Vector2(rx * 1.35, ry * 0.45),
		p + Vector2(0.0, ry * 0.9),
		Color(0.14, 0.12, 0.08, 0.32)
	)


func _batch_building_3d(p: Vector2, kind: String, s: float) -> void:
	var spec: Dictionary = Data.BUILDINGS.get(kind, {})
	var group: String = spec.get("group", "")
	_batch_shadow(p + Vector2(s * 0.2, s * 0.35), s * 0.95, s * 0.65)
	if kind in ["farm", "logging", "plantation", "ranch", "tea", "cotton", "tobacco", "opium"] or group == "农业":
		_push_quad(
			p + Vector2(-s, 0.0),
			p + Vector2(0.0, -s * 0.48),
			p + Vector2(s, 0.0),
			p + Vector2(0.0, s * 0.48),
			Color(0.50, 0.56, 0.34, 0.78)
		)
		_push_line_w(p + Vector2(-s * 0.6, -s * 0.12), p + Vector2(s * 0.4, s * 0.36), Color(0.42, 0.48, 0.24, 0.7), 1.0)
		_batch_iso_cube(p + Vector2(s * 0.25, -s * 0.15), s * 0.68, s * 0.55, Color("8a4f38"), Color("6c3b28"), Color("7b4530"))
	elif kind in ["port", "shipyard", "naval_base"]:
		_push_quad(
			p + Vector2(-s * 1.25, s * 0.4),
			p + Vector2(s * 1.25, s * 0.4),
			p + Vector2(s * 0.85, s * 0.85),
			p + Vector2(-s * 0.85, s * 0.85),
			Color(0.24, 0.42, 0.52, 0.82)
		)
		_batch_iso_cube(p, s * 0.95, s * 0.65, Color("8d8372"), Color("645c4f"), Color("786f60"))
		_push_line_w(p + Vector2(-s * 0.5, s * 0.55), p + Vector2(-s * 0.5, -s * 0.2), Color("3c2f24"), 1.5)
		_push_tri(p + Vector2(-s * 0.5, -s * 0.15), p + Vector2(-s * 0.12, s * 0.12), p + Vector2(-s * 0.5, s * 0.28), Color("f0e6d2"))
	elif kind in ["coal", "iron", "copper", "gold", "sulfur", "lead"]:
		_batch_iso_cube(p, s * 0.95, s * 0.58, Color("666057"), Color("49443e"), Color("57514a"))
		_push_line_w(p + Vector2(-s * 0.3, -s * 0.55), p, Color("3c2b1f"), 1.6)
		_push_line_w(p + Vector2(s * 0.3, -s * 0.55), p, Color("3c2b1f"), 1.6)
		_push_line_w(p + Vector2(-s * 0.25, -s * 0.5), p + Vector2(s * 0.25, -s * 0.5), Color("3c2b1f"), 1.4)
		_push_circle(p + Vector2(0.0, s * 0.08), s * 0.16, Color("1d1915"))
	elif group == "工业":
		_batch_iso_cube(p, s * 1.22, s * 0.95, Color("886b58"), Color("624b3d"), Color("745a49"))
		_push_circle(p + Vector2(-s * 0.25, s * 0.05), s * 0.1, Color("e6a94f"))
		_batch_iso_cube(p + Vector2(s * 0.42, -s * 0.85), s * 0.28, s * 1.45, Color("735244"), Color("513930"), Color("614438"))
	else:
		_batch_iso_cube(p, s, s * 0.78, Color("9a8d77"), Color("6b6252"), Color("827765"))


func _batch_tree(p: Vector2, s: float) -> void:
	_push_rect(Rect2(p + Vector2(-s * 0.09, 0.0), Vector2(s * 0.18, s * 0.35)), Color(0.36, 0.26, 0.18))
	_push_tri(p + Vector2(0.0, -s), p + Vector2(s * 0.48, 0.0), p + Vector2(-s * 0.48, 0.0), Color(0.28, 0.42, 0.25, 0.9))


func _batch_city_3d(p: Vector2, zoom: float) -> void:
	var s := clampf((zoom - 2.0) * 5.8, 3.0, 13.5)
	_batch_shadow(p + Vector2(0.0, s * 0.2), s * 1.2, s * 0.75)
	_batch_iso_cube(p + Vector2(-s * 0.9, 0.0), s * 0.95, s * 1.15, Color("b4a790"), Color("786e5d"), Color("948874"))
	_batch_iso_cube(p + Vector2(s * 0.5, s * 0.25), s * 0.8, s * 0.9, Color("a99c85"), Color("6d6455"), Color("887d6b"))
	_batch_iso_cube(p + Vector2(0.0, -s * 0.4), s * 0.65, s * 1.5, Color("c4b79e"), Color("867b69"), Color("a49782"))


func draw_treaty_port_badges(canvas: CanvasItem, camera: MapCamera, layers: MapLayers, theme, sim, ox: float = 0.0, vw: float = 1600.0, vh: float = 1000.0, proj_fn: Callable = Callable()) -> void:
	if layers == null or sim == null or camera.zoom < 3.20:
		return
	var sp := Vector2.ZERO if proj_fn.is_valid() else camera.screen_pan(ox)
	var ink := Color(0.24, 0.20, 0.14, 0.72)
	var halo := Color(0.95, 0.91, 0.80, 0.55)
	for region in layers.regions:
		if not bool(region.get("is_treaty_port", false)):
			continue
		var ctr: Array = region.get("center", [])
		if ctr.size() < 2:
			continue
		var p := _proj_geo(camera, Vector2(float(ctr[0]), float(ctr[1])), proj_fn, 0.42)
		var sx: float = p.x + sp.x
		var sy: float = p.y + sp.y
		if sx < -32.0 or sx > vw + 32.0 or sy < -32.0 or sy > vh + 32.0:
			continue
		if theme != null:
			theme.text(canvas, "⚓", p + Vector2(-4.0, 5.0), 10, halo, "body")
			theme.text(canvas, "⚓", p + Vector2(-5.0, 4.0), 10, ink, "body")


func draw_strait_badges(canvas: CanvasItem, camera: MapCamera, theme, sim, ox: float = 0.0, vw: float = 1600.0, vh: float = 1000.0, proj_fn: Callable = Callable(), hit_rects: Array = [], hover_strait_id: String = "") -> void:
	if sim == null or camera.zoom < 1.15:
		return
	var sp := Vector2.ZERO if proj_fn.is_valid() else camera.screen_pan(ox)
	var show_label: bool = camera.zoom >= 1.90
	for st in Data.STRAITS:
		var geo: Array = st.get("geo", [])
		if geo.size() < 2:
			continue
		var st_id: String = str(st.get("id", ""))
		var p := _proj_geo(camera, Vector2(float(geo[0]), float(geo[1])), proj_fn, 0.35)
		var sx: float = p.x + sp.x
		var sy: float = p.y + sp.y
		if sx < -80.0 or sx > vw + 80.0 or sy < -40.0 or sy > vh + 40.0:
			continue
		var is_hov: bool = (hover_strait_id == st_id)
		var ours := false
		for srid in st.get("regions", []):
			var ow: String = str(sim.owners.get(str(srid), ""))
			if ow == sim.player or (ow != "" and str(sim.countries.get(ow, {}).get("subject_of", "")) == sim.player):
				ours = true
				break
		var pol_id: String = str(sim.strait_policies.get(st_id, "standard_toll")) if ("strait_policies" in sim) else "standard_toll"
		var rim_col: Color = Color("f6da80") if is_hov else (Color("d4ad4e") if ours else Color(0.56, 0.48, 0.36, 0.92))
		var bg_col: Color = Color(0.11, 0.16, 0.21, 0.92) if pol_id != "military_closure" else Color(0.28, 0.10, 0.09, 0.94)
		var st_label: String = str(st.get("short_name", st.get("name", st_id)))
		var r_badge: float = 8.5 if is_hov else 7.0
		var hit_box := Rect2(sx - 12.0, sy - 11.0, 24.0, 22.0)
		canvas.draw_circle(p + Vector2(0.0, 1.0), r_badge + 1.4, Color(0.03, 0.04, 0.06, 0.55))
		canvas.draw_circle(p, r_badge, bg_col)
		canvas.draw_arc(p, r_badge, 0.0, TAU, 18, rim_col, 1.4 if is_hov else 1.1, true)
		if theme != null:
			theme.text(canvas, "⛵", p + Vector2(-5.5, 4.0), 9, Color("f6e8be") if is_hov else Color("dfd2b2"), "body")
			if show_label or is_hov:
				var fsz := 9
				var tw: float = maxf(36.0, float(theme.measure(st_label, fsz, "body")) + 12.0)
				var pill := Rect2(p.x + r_badge + 3.0, p.y - 8.5, tw, 17.0)
				canvas.draw_rect(pill, bg_col, true)
				canvas.draw_rect(pill, rim_col, false, 1.0)
				theme.text(canvas, st_label, pill.position + Vector2(6.0, 12.0), fsz, Color("f6e8be") if is_hov else Color("dfd2b2"), "body")
				hit_box = hit_box.merge(Rect2(pill.position + sp, pill.size))
		hit_rects.append({"id": st_id, "rect": hit_box.grow(3.0)})
