extends RefCounted
## 19th-century imperial ledger palette, typography, bitmap icon manifest loader, and number formatters.

const TechData = preload("res://scripts/data/tech_data.gd")

const BG := Color("181c1d")
const PANEL := Color("23292b")
const PANEL_GLASS := Color(0.145, 0.173, 0.180, 0.96)
const LEDGER_HEADER := Color(0.173, 0.208, 0.216, 0.98)
const LEDGER_CARD := Color(0.165, 0.196, 0.204, 0.95)
const VELLUM_SHEEN := Color(0.92, 0.85, 0.70, 0.14)
const WAX_CRIMSON := Color("8b2e26")
const CARD := Color("2a3234")
const CARD_ALT := Color("313a3c")
const INSET := Color("1a2022")
const LINE := Color("4b5455")
const BRASS := Color("c6a463")
const BRASS_BRIGHT := Color("e6cb8c")
const BRASS_DARK := Color("705934")
const GOLD := BRASS
const BRIGHT := Color("f4ecd8")
const TEXT := Color("dedbd0")
const MUTED := Color("aeb6af")
const INK := Color("261e14")
const INK_MUTED := Color("594a38")
const GREEN := Color("86c68a")
const RED := Color("e28273")
const BLUE := Color("87bcc9")
const AMBER := Color("e5b961")

const ICON_ALIAS := {
	"factory": "factory",
	"market": "bank",
	"politics": "scales",
	"population": "people",
	"book": "book",
	"technology": "book",
	"diplomacy": "globe",
	"map": "spyglass",
	"farm": "wheat",
	"tree": "tree",
	"mine": "mine",
	"rail": "rail",
	"military": "sword",
	"save": "scroll",
	"crown": "crown",
	"ship": "ship",
	"globe": "globe",
	"coin": "coin",
	"scroll": "scroll",
	"swords": "sword",
	"gear": "gear",
	"flag": "flag",
	"journal": "quill",
	"quill": "quill",
	"clockwork": "clockwork",
	"medal": "medal",
	"diploma": "diploma",
	"trophy": "trophy",
	"tech": "book",
	"company": "bank",
	"overview": "crown",
	"construction": "factory",
	"alert": "alert",
	"compass": "compass",
	"laurel": "laurel",
	"hammer": "hammer",
	"bank": "bank",
	"banknote": "banknote",
	"budget": "treasury",
	"cannon": "cannon",
	"congress": "congress",
	"decree": "wax_seal",
	"defense": "shield",
	"economy": "banknote",
	"gavel": "law",
	"law": "law",
	"liberty": "liberty",
	"navy": "anchor",
	"newspaper": "newspaper",
	"parliament": "congress",
	"people": "people",
	"sail_ship": "sail_ship",
	"scales": "scales",
	"seal": "wax_seal",
	"shield": "shield",
	"sword": "sword",
	"tax": "banknote",
	"trade": "sail_ship",
	"treasury": "treasury",
	"war": "cannon",
	"warning": "warning",
	"wax_seal": "wax_seal",
	"lock": "lock",
}

const UI_TEX_PATHS := {
	"panel_frame": "res://assets/ui/panel_frame.png",
	"panel_frame_dark": "res://assets/ui/panel_frame_dark.png",
	"card_frame": "res://assets/ui/card_frame.png",
	"chip_frame": "res://assets/ui/chip_frame.png",
	"entry_bg": "res://assets/ui/entry_bg.png",
	"entry_bg_dark": "res://assets/ui/entry_bg_dark.png",
	"header_frame": "res://assets/ui/header_frame.png",
	"header_pattern": "res://assets/ui/header_pattern.png",
	"button_normal": "res://assets/ui/button_normal.png",
	"button_hover": "res://assets/ui/button_hover.png",
	"button_pressed": "res://assets/ui/button_pressed.png",
	"button_active": "res://assets/ui/button_active.png",
	"button_secondary": "res://assets/ui/button_secondary.png",
	"button_secondary_hover": "res://assets/ui/button_secondary_hover.png",
	"button_disabled": "res://assets/ui/button_disabled.png",
	"button_primary": "res://assets/ui/button_primary.png",
	"button_primary_hover": "res://assets/ui/button_primary_hover.png",
	"round_button_wood": "res://assets/ui/round_button_wood.png",
	"round_button_wood_hover": "res://assets/ui/round_button_wood_hover.png",
	"close_button": "res://assets/ui/close_button.png",
	"paper_card": "res://assets/ui/paper_card.png",
	"divider": "res://assets/ui/divider.png",
	"divider_fade": "res://assets/ui/divider_fade.png",
	"divider_ornament": "res://assets/ui/divider_ornament.png",
	"corner": "res://assets/ui/corner.png",
	"outliner_frame": "res://assets/ui/outliner_frame.png",
	"top_bar_bg": "res://assets/ui/top_bar_bg.png",
	"tab_active": "res://assets/ui/tab_active.png",
	"tab_inactive": "res://assets/ui/tab_inactive.png",
	"gauge_frame": "res://assets/ui/gauge_frame.png",
	"gauge_fill": "res://assets/ui/gauge_fill.png",
}

var body: Font
var display: Font
var numbers: Font
var icon_textures: Dictionary = {}
var building_textures: Dictionary = {}
var good_textures: Dictionary = {}
var ui_textures: Dictionary = {}
var ui_margins: Dictionary = {}
var harbor_tex: Texture2D
var tech_atlas_tex: Texture2D
var tech_atlas_index: Dictionary = {}

const TECH_ATLAS_COLS := 14
const TECH_TILE_W := 96.0
const TECH_TILE_H := 72.0

const BUILDING_PLATE_PATHS := {
	"bld_grain": "res://assets/ui/buildings/bld_grain.png",
	"bld_plantation": "res://assets/ui/buildings/bld_plantation.png",
	"bld_logging": "res://assets/ui/buildings/bld_logging.png",
	"bld_pastoral": "res://assets/ui/buildings/bld_pastoral.png",
	"bld_maritime": "res://assets/ui/buildings/bld_maritime.png",
	"bld_mine": "res://assets/ui/buildings/bld_mine.png",
	"bld_precious": "res://assets/ui/buildings/bld_precious.png",
	"bld_oil": "res://assets/ui/buildings/bld_oil.png",
	"bld_textile": "res://assets/ui/buildings/bld_textile.png",
	"bld_steel": "res://assets/ui/buildings/bld_steel.png",
	"bld_machine": "res://assets/ui/buildings/bld_machine.png",
	"bld_shipyard": "res://assets/ui/buildings/bld_shipyard.png",
	"bld_port": "res://assets/ui/buildings/bld_port.png",
	"bld_rail": "res://assets/ui/buildings/bld_rail.png",
	"bld_commerce": "res://assets/ui/buildings/bld_commerce.png",
	"bld_civic": "res://assets/ui/buildings/bld_civic.png",
	"bld_power": "res://assets/ui/buildings/bld_power.png",
	"bld_monument": "res://assets/ui/buildings/bld_monument.png",
}

const BUILDING_PLATE_BY_ID := {
	"farm": "bld_grain",
	"rice_farm": "bld_grain",
	"maize_farm": "bld_grain",
	"millet_farm": "bld_grain",
	"rye_farm": "bld_grain",
	"cotton": "bld_plantation",
	"sugar_plantation": "bld_plantation",
	"coffee_plantation": "bld_plantation",
	"tea_plantation": "bld_plantation",
	"tobacco_plantation": "bld_plantation",
	"dye_plantation": "bld_plantation",
	"silk_plantation": "bld_plantation",
	"opium_plantation": "bld_plantation",
	"rubber_plantation": "bld_plantation",
	"logging": "bld_logging",
	"paper_mill": "bld_logging",
	"furniture_workshop": "bld_logging",
	"ranch": "bld_pastoral",
	"orchard": "bld_pastoral",
	"vineyard": "bld_pastoral",
	"banana_plantation": "bld_pastoral",
	"distillery": "bld_pastoral",
	"fishing": "bld_maritime",
	"whaling": "bld_maritime",
	"port": "bld_port",
	"steamer_shipyard": "bld_port",
	"monument_canal": "bld_port",
	"shipyard": "bld_shipyard",
	"coal": "bld_mine",
	"iron": "bld_mine",
	"copper": "bld_mine",
	"lead_mine": "bld_mine",
	"sulfur_mine": "bld_mine",
	"gold_fields": "bld_precious",
	"gold_mine": "bld_precious",
	"silver_mine": "bld_precious",
	"oil_well": "bld_oil",
	"textile": "bld_textile",
	"food_industries": "bld_textile",
	"porcelain_kiln": "bld_textile",
	"glassworks": "bld_textile",
	"steel": "bld_steel",
	"chemical_plant": "bld_steel",
	"explosives_factory": "bld_steel",
	"synthetics_plant": "bld_steel",
	"ammunition_factory": "bld_steel",
	"artillery_factory": "bld_steel",
	"arms": "bld_steel",
	"tools": "bld_machine",
	"engines": "bld_machine",
	"auto_factory": "bld_machine",
	"electrics_factory": "bld_machine",
	"construction": "bld_machine",
	"power_plant": "bld_power",
	"rail": "bld_rail",
	"trade_center": "bld_commerce",
	"urban_center": "bld_commerce",
	"financial_district": "bld_commerce",
	"government_admin": "bld_civic",
	"university": "bld_civic",
	"manor_house": "bld_civic",
	"arts_academy": "bld_civic",
	"barracks": "bld_civic",
	"conscription_center": "bld_civic",
	"skyscraper": "bld_monument",
	"monument_big_ben": "bld_monument",
	"monument_eiffel": "bld_monument",
	"monument_statue_of_liberty": "bld_monument",
	"monument_forbidden_city": "bld_monument",
	"monument_kremlin": "bld_monument",
}


func _load_ui_texture(rel: String) -> Texture2D:
	var res_path := rel if rel.begins_with("res://") else ("res://assets/ui/" + rel)
	if ResourceLoader.exists(res_path):
		var loaded = load(res_path)
		if loaded is Texture2D:
			return loaded
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func get_tex(key: String) -> Texture2D:
	if ui_textures.has(key):
		return ui_textures[key]
	if UI_TEX_PATHS.has(key):
		var t := _load_ui_texture(str(UI_TEX_PATHS[key]))
		if t != null:
			ui_textures[key] = t
			return t
	return null


func _init() -> void:
	body = load("res://assets/fonts/Body.ttf")
	display = load("res://assets/fonts/Display.ttf")
	numbers = load("res://assets/fonts/Numbers.ttf")

	if ResourceLoader.exists("res://assets/harbor.jpg"):
		harbor_tex = load("res://assets/harbor.jpg")
	elif ResourceLoader.exists("res://assets/ui/harbor.jpg"):
		harbor_tex = load("res://assets/ui/harbor.jpg")

	for ukey in UI_TEX_PATHS:
		var ut0 := _load_ui_texture(str(UI_TEX_PATHS[ukey]))
		if ut0 != null:
			ui_textures[ukey] = ut0

	for bkey in BUILDING_PLATE_PATHS:
		var bt := _load_ui_texture(str(BUILDING_PLATE_PATHS[bkey]))
		if bt != null:
			building_textures[bkey] = bt

	var goods_dir := DirAccess.open("res://assets/ui/goods")
	if goods_dir != null:
		goods_dir.list_dir_begin()
		var gf := goods_dir.get_next()
		while gf != "":
			if not goods_dir.current_is_dir() and gf.ends_with(".png"):
				var gid_k := gf.get_basename()
				var gt := _load_ui_texture("res://assets/ui/goods/" + gf)
				if gt != null:
					good_textures[gid_k] = gt
			gf = goods_dir.get_next()
		goods_dir.list_dir_end()

	if FileAccess.file_exists("res://assets/ui/manifest.json"):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/manifest.json"))
		if parsed is Dictionary:
			if parsed.has("icon_map"):
				for key in parsed.icon_map:
					var t := _load_ui_texture(str(parsed.icon_map[key]))
					if t != null:
						icon_textures[key] = t
			if parsed.has("files") and parsed.files is Dictionary:
				for rel in parsed.files:
					var srel := str(rel)
					if srel.begins_with("icons/"):
						continue
					var stem := srel.get_basename()
					var ut := _load_ui_texture(srel)
					if ut != null:
						ui_textures[stem] = ut
					var info: Dictionary = parsed.files[rel]
					if info.has("ninepatch_margin"):
						ui_margins[stem] = info.ninepatch_margin

	tech_atlas_tex = _load_ui_texture("res://assets/ui/tech_atlas.png")
	var sorted_tids: Array = TechData.TECHS.keys()
	sorted_tids.sort()
	for ti in range(sorted_tids.size()):
		tech_atlas_index[str(sorted_tids[ti])] = ti


func font(kind: String) -> Font:
	match kind:
		"display":
			return display
		"number", "numbers":
			return numbers
		_:
			return body


func measure(content: String, size: int, kind: String = "body") -> float:
	return font(kind).get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func ellipsis(content: String, max_w: float, size: int, kind: String = "body") -> String:
	if max_w <= 8.0:
		return "…"
	if measure(content, size, kind) <= max_w:
		return content
	var trimmed := content
	while trimmed.length() > 1 and measure(trimmed + "…", size, kind) > max_w:
		trimmed = trimmed.substr(0, trimmed.length() - 1)
	return trimmed + "…"


func text(canvas: CanvasItem, content: String, pos: Vector2, size: int, color: Color = TEXT, kind: String = "body", shadow: bool = false) -> void:
	if canvas == null:
		return
	var f := font(kind)
	if shadow:
		canvas.draw_string(f, pos + Vector2(0.0, 1.0), content, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.03, 0.05, 0.06, color.a * 0.65))
	canvas.draw_string(f, pos, content, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


const NO_LINE_START := ["。", "，", "、", "；", "：", "！", "？", "）", "》", "”", "」", "』", "·", ".", ",", ")", "%", "】", "]", "’", "!", "?", ";", ":"]
const NO_LINE_END := ["（", "《", "“", "「", "『", "【", "(", "[", "‘"]


func wrap(content: String, max_w: float, size: int, kind: String = "body") -> Array[String]:
	var lines: Array[String] = []
	var f := font(kind)
	var slack: float = float(size) * 0.85
	for para in content.split("\n"):
		if para == "":
			lines.append("")
			continue
		var para_start_idx: int = lines.size()
		var cur := ""
		for ch in para:
			if cur == "" and ch in NO_LINE_START and lines.size() > para_start_idx:
				var prev_line: String = lines[lines.size() - 1]
				if prev_line != "":
					var p_idx: int = prev_line.length() - 1
					while p_idx > 0 and (prev_line.substr(p_idx, 1) in NO_LINE_START or prev_line.substr(p_idx, 1) == " "):
						p_idx -= 1
					while p_idx > 0 and prev_line.substr(p_idx - 1, 1) in NO_LINE_END:
						p_idx -= 1
					if p_idx > 0:
						lines[lines.size() - 1] = prev_line.substr(0, p_idx)
						cur = prev_line.substr(p_idx) + ch
					else:
						lines[lines.size() - 1] = prev_line + ch
					continue
			var trial := cur + ch
			if f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w and cur != "":
				if ch in NO_LINE_START:
					if f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w + slack:
						cur = trial
						continue
					var split_at: int = cur.length() - 1
					while split_at > 0 and (cur.substr(split_at, 1) in NO_LINE_START or cur.substr(split_at, 1) == " "):
						split_at -= 1
					while split_at > 0 and cur.substr(split_at - 1, 1) in NO_LINE_END:
						split_at -= 1
					if split_at > 0:
						lines.append(cur.substr(0, split_at))
						cur = cur.substr(split_at) + ch
					else:
						cur = trial
				elif ch == " ":
					var break_at: int = cur.length()
					while break_at > 1 and cur.substr(break_at - 1, 1) in NO_LINE_END:
						break_at -= 1
					if break_at < cur.length():
						var line_end: int = break_at
						while line_end > 1 and cur.substr(line_end - 1, 1) == " ":
							line_end -= 1
						lines.append(cur.substr(0, line_end))
						cur = cur.substr(break_at)
					else:
						lines.append(cur)
						cur = ""
				else:
					var break_at: int = cur.length()
					while break_at > 1 and cur.substr(break_at - 1, 1) in NO_LINE_END:
						break_at -= 1
					if break_at < cur.length():
						lines.append(cur.substr(0, break_at))
						cur = cur.substr(break_at) + ch
					else:
						lines.append(cur)
						cur = ch
			else:
				cur = trial
		if cur != "":
			lines.append(cur)
	return lines


func icon_texture(kind: String) -> Texture2D:
	var mapped: String = ICON_ALIAS.get(kind, kind)
	return icon_textures.get(mapped, null)


func icon(canvas: CanvasItem, kind: String, center_pos: Vector2, scale_val: float = 0.55, color: Color = BRIGHT) -> void:
	if canvas == null:
		return
	var tex := icon_texture(kind)
	if tex != null:
		var side := clampf(26.0 * scale_val, 11.0, 34.0)
		var rect := Rect2(center_pos - Vector2(side, side) * 0.5, Vector2(side, side))
		canvas.draw_texture_rect(tex, rect, false, color)
		return
	_draw_fallback_icon(canvas, kind, center_pos, scale_val, color)


func building_texture(bid: String, group: String = "") -> Texture2D:
	var plate: String = str(BUILDING_PLATE_BY_ID.get(bid, ""))
	if plate == "":
		match group:
			"农业": plate = "bld_grain"
			"工业": plate = "bld_textile"
			"奇观": plate = "bld_monument"
			_: plate = "bld_civic"
	if building_textures.has(plate):
		return building_textures[plate]
	if BUILDING_PLATE_PATHS.has(plate):
		var bt := _load_ui_texture(str(BUILDING_PLATE_PATHS[plate]))
		if bt != null:
			building_textures[plate] = bt
			return bt
	return null


func good_texture(gid: String) -> Texture2D:
	if good_textures.has(gid):
		return good_textures[gid]
	var gt := _load_ui_texture("res://assets/ui/goods/%s.png" % gid)
	if gt != null:
		good_textures[gid] = gt
		return gt
	return null


func tech_atlas_rect(tid: String) -> Rect2:
	if not tech_atlas_index.has(tid):
		return Rect2()
	var idx: int = int(tech_atlas_index[tid])
	var col: int = idx % TECH_ATLAS_COLS
	var row: int = int(idx / TECH_ATLAS_COLS)
	return Rect2(float(col) * TECH_TILE_W, float(row) * TECH_TILE_H, TECH_TILE_W, TECH_TILE_H)


func draw_tech_illustration(canvas: CanvasItem, tid: String, dst_rect: Rect2, dimmed: bool = false, border_col: Color = BRASS, clip_rect: Rect2 = Rect2()) -> void:
	if canvas == null or dst_rect.size.x < 4.0 or dst_rect.size.y < 4.0:
		return
	var draw_dst := dst_rect
	var has_clip := clip_rect.size.x > 1.0 and clip_rect.size.y > 1.0
	if has_clip:
		if not dst_rect.intersects(clip_rect):
			return
		draw_dst = dst_rect.intersection(clip_rect)
		if draw_dst.size.x < 3.0 or draw_dst.size.y < 3.0:
			return
	var mod := Color(0.55, 0.56, 0.58, 0.92) if dimmed else Color(1.0, 0.99, 0.96, 1.0)
	if tech_atlas_tex != null and tech_atlas_index.has(tid):
		var src := tech_atlas_rect(tid)
		if has_clip and dst_rect.size.x > 0.1 and dst_rect.size.y > 0.1:
			var u0 := clampf((draw_dst.position.x - dst_rect.position.x) / dst_rect.size.x, 0.0, 1.0)
			var v0 := clampf((draw_dst.position.y - dst_rect.position.y) / dst_rect.size.y, 0.0, 1.0)
			var u1 := clampf((draw_dst.end.x - dst_rect.position.x) / dst_rect.size.x, 0.0, 1.0)
			var v1 := clampf((draw_dst.end.y - dst_rect.position.y) / dst_rect.size.y, 0.0, 1.0)
			src = Rect2(
				src.position.x + u0 * src.size.x,
				src.position.y + v0 * src.size.y,
				maxf(1.0, (u1 - u0) * src.size.x),
				maxf(1.0, (v1 - v0) * src.size.y)
			)
		canvas.draw_texture_rect_region(tech_atlas_tex, draw_dst, src, mod)
	else:
		canvas.draw_rect(draw_dst, Color(0.10, 0.13, 0.14, 0.95))
		var icon_k: String = str(TechData.TECHS.get(tid, {}).get("icon", "gear"))
		if draw_dst.size.x >= 16.0 and draw_dst.size.y >= 16.0:
			icon(canvas, icon_k, draw_dst.get_center(), 0.52, MUTED if dimmed else BRIGHT)
	canvas.draw_rect(draw_dst, Color(border_col.r, border_col.g, border_col.b, 0.78 if dimmed else 0.92), false, 1.1)


func draw_pm_symbol(canvas: CanvasItem, tier: String, c: Vector2, rad: float, color: Color) -> void:
	if canvas == null:
		return
	match tier:
		"basic":
			icon(canvas, "hammer", c, clampf(rad / 12.0, 0.42, 0.72), color)
		"steam":
			icon(canvas, "clockwork", c, clampf(rad / 12.0, 0.42, 0.72), color)
		"electric":
			# Crisp vector lightning bolt (font-independent, zero glyph fallback risk)
			var pts := PackedVector2Array([
				c + Vector2(rad * 0.16, -rad * 0.88),
				c + Vector2(-rad * 0.56, rad * 0.08),
				c + Vector2(rad * 0.02, rad * 0.08),
				c + Vector2(-rad * 0.22, rad * 0.88),
				c + Vector2(rad * 0.58, -rad * 0.10),
				c + Vector2(-rad * 0.02, -rad * 0.10),
			])
			canvas.draw_colored_polygon(pts, color)
		"assembly":
			# Dual interlocking chevron + gear ring symbol
			canvas.draw_arc(c + Vector2(-rad * 0.30, 0.0), rad * 0.36, 0.0, TAU, 12, color, 1.5, true)
			var ch := PackedVector2Array([
				c + Vector2(rad * 0.08, -rad * 0.44),
				c + Vector2(rad * 0.62, 0.0),
				c + Vector2(rad * 0.08, rad * 0.44),
			])
			canvas.draw_polyline(ch, color, 1.7, true)
		_:
			icon(canvas, "gear", c, clampf(rad / 12.0, 0.42, 0.72), color)


func _draw_fallback_icon(canvas: CanvasItem, kind: String, p: Vector2, s: float, color: Color) -> void:
	match kind:
		"gear":
			canvas.draw_arc(p, 8.0 * s, 0.0, TAU, 18, color, 1.6, true)
			canvas.draw_circle(p, 3.0 * s, color)
		"coin":
			canvas.draw_arc(p, 10.0 * s, 0.0, TAU, 18, color, 1.5, true)
			text(canvas, "£", p + Vector2(-4.0 * s, 4.0 * s), maxi(8, int(11 * s)), color, "numbers")
		_:
			canvas.draw_arc(p, 7.0 * s, 0.0, TAU, 16, color, 1.5, true)


static func money(value: float, signed: bool = false) -> String:
	var prefix := ""
	if signed:
		prefix = "+" if value >= 0.0 else "-"
	elif value < 0.0:
		prefix = "-"
	var abs_v := absf(value)
	if abs_v >= 1000000.0:
		return "%s£%.2fM" % [prefix, abs_v / 1000000.0]
	if abs_v >= 1000.0:
		return "%s£%.1fK" % [prefix, abs_v / 1000.0]
	return "%s£%d" % [prefix, int(round(abs_v))]
