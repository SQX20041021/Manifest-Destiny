extends Control
class_name CharacterPortrait
## Victorian oil-cameo / engraved character bust portrait renderer.
## Supports custom file override (`res://assets/portraits/<id>.png`) and rich deterministic
## procedural oil-portrait painting with historical attire, headgear, beards, spectacles, and aging.

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")

static var _tex_cache: Dictionary = {}

var profile: Dictionary = {}
var custom_texture: Texture2D = null


static func _load_portrait_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_tex_cache[path] = tex
	return tex


static func _archetype_key(p: Dictionary) -> String:
	var arch: String = str(p.get("arch", "western"))
	var attire: String = str(p.get("attire", "statesman"))
	var is_fem: bool = bool(p.get("is_female", false))
	if arch == "qing":
		return "arch_qing_general" if attire in ["general", "admiral"] else "arch_qing_official"
	if arch == "japan" or arch == "modern_east":
		return "arch_japan_noble"
	if arch == "ottoman" or arch == "south_asian":
		return "arch_ottoman_pasha"
	if is_fem:
		return "arch_western_female"
	match attire:
		"monarch":
			return "arch_western_monarch"
		"admiral":
			return "arch_western_admiral"
		"general":
			return "arch_western_general"
		"scholar", "clergy":
			return "arch_western_scholar"
		_:
			return "arch_western_statesman"


func _init(p_data: Dictionary = {}, p_country_id: String = "", p_role_hint: String = "") -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_character(p_data, p_country_id, p_role_hint)


func set_character(p_data: Dictionary, p_country_id: String = "", p_role_hint: String = "") -> void:
	profile = _resolve_profile(p_data, p_country_id, p_role_hint)
	custom_texture = null
	var cid: String = str(p_data.get("id", ""))
	if cid != "":
		var alias_id: String = "garibaldi" if cid == "cmd_garibaldi" else cid
		custom_texture = _load_portrait_tex("res://assets/portraits/%s.png" % alias_id)
	if custom_texture == null:
		var arch_id: String = _archetype_key(profile)
		custom_texture = _load_portrait_tex("res://assets/portraits/%s.png" % arch_id)
	queue_redraw()


static func make_framed(
	_vtheme: Vic3Theme,
	char_data: Dictionary,
	sz: Vector2 = Vector2(52.0, 60.0),
	country_id: String = "",
	role_hint: String = "",
	overlay = null
) -> PanelContainer:
	var frame := PanelContainer.new()
	var safe_id: String = str(char_data.get("id", char_data.get("name", "anon"))).replace(" ", "_")
	frame.name = "CharPortrait_" + safe_id.left(24)
	frame.custom_minimum_size = sz
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.clip_contents = true
	frame.add_theme_stylebox_override("panel", Vic3Theme.flat_box(
		Color(0.07, 0.08, 0.09, 0.96),
		Vic3Theme.BRASS_FRAME,
		1, 4, 2, 2
	))

	var portrait := new(char_data, country_id, role_hint)
	frame.add_child(portrait)

	if overlay != null:
		var cname: String = str(char_data.get("name", "历史人物"))
		var ctitle: String = str(char_data.get("title", ""))
		if ctitle == "":
			match role_hint:
				"general": ctitle = "陆军将领"
				"admiral": ctitle = "海军将领"
				"agitator": ctitle = "政治煽动者"
				"ig_leader": ctitle = "利益集团领袖"
				"heir": ctitle = "顺位继承人"
				_: ctitle = "历史人物"
		var parts: Array[String] = []
		var ig_s: String = str(char_data.get("ig", ""))
		var ideo_s: String = str(char_data.get("ideology", ""))
		var trt_s: String = str(char_data.get("trait", ""))
		var bio_s: String = str(char_data.get("bio", ""))
		if ig_s != "":
			parts.append("利益集团：%s" % ig_s)
		if ideo_s != "":
			parts.append("意识形态：%s" % ideo_s)
		if trt_s != "":
			parts.append("特质：%s" % trt_s)
		if bio_s != "":
			parts.append(bio_s)
		var body_str: String = "\n".join(parts) if not parts.is_empty() else ctitle
		TooltipBinder.bind_custom(frame, overlay, cname, body_str, ctitle)

	return frame


static func _hash_str(s: String) -> int:
	var h: int = 2166136261
	for i in range(s.length()):
		h = int((h ^ s.unicode_at(i)) * 16777619) & 0x7fffffff
	return h


static func _pick(seed_v: int, salt: int, arr: Array) -> Variant:
	var idx: int = absi(seed_v + salt * 7919) % arr.size()
	return arr[idx]


static func _resolve_profile(data: Dictionary, country_id: String, role_hint: String) -> Dictionary:
	var cid: String = str(data.get("id", ""))
	var cname: String = str(data.get("name", ""))
	var title: String = str(data.get("title", ""))
	var ig: String = str(data.get("ig", ""))
	var age: int = int(data.get("age", 44))
	var seed_v: int = _hash_str(cid + "|" + cname + "|" + country_id + "|" + role_hint)

	var is_female: bool = false
	for fk in ["victoria", "isabella", "maria", "pankhurst", "anthony", "女王", "维多利亚", "伊莎贝拉", "玛丽亚", "潘克赫斯特", "安东尼", "慈禧"]:
		if cid.contains(fk) or cname.contains(fk) or title.contains(fk):
			is_female = true
			break

	# Cultural / regional archetype
	var arch: String = "western"
	if cid == "sun_yat_sen" or cname.contains("孙中山"):
		arch = "modern_east"
	elif country_id == "CHI" or cid in ["ruler_daoguang", "cmd_linzexu", "cmd_zengguofan", "cmd_dingrichang", "kang_youwei"]:
		arch = "qing"
	elif country_id == "JAP" or cid in ["ruler_ienari", "okubo_toshimichi", "saigo_takamori", "cmd_saigo", "cmd_togo"]:
		arch = "japan"
	elif country_id in ["TUR", "EGY", "TUN", "PER", "KAB", "MOR"] or cid in ["ruler_mahmud2", "ruler_mehmet_ali", "cmd_osman_pasha", "cmd_ibrahim", "resit_pasha", "namik_kemal", "jamal_afghani"]:
		arch = "ottoman"
	elif (country_id in ["BIC", "HYD", "MYS", "PAN", "AWA", "SIN", "TRA"] and not (cid in ["ruler_auckland", "cmd_gough"])) or cid in ["naoroji", "ram_mohan_roy"]:
		arch = "south_asian"
	elif country_id in ["FRA", "SPA", "POR", "SAR", "SIC", "PAP", "MEX", "BRZ", "ARG", "CHL", "CLM", "VNZ", "URU"] or cid in ["garibaldi", "cmd_garibaldi", "mazzini", "benito_juarez", "camillo_cavour", "louis_napoleon", "domingo_sarmiento", "bento_goncalves"]:
		arch = "latin"

	# Attire category
	var attire: String = "statesman"
	if title.contains("君主") or title.contains("皇帝") or title.contains("国王") or title.contains("女王") or title.contains("沙皇") or title.contains("苏丹") or title.contains("大将军"):
		attire = "monarch"
	elif role_hint == "admiral" or str(data.get("role", "")) == "admiral":
		attire = "admiral"
	elif role_hint == "general" or str(data.get("role", "")) == "general" or ig == "武装力量":
		attire = "general"
	elif ig == "虔信者":
		attire = "clergy"
	elif role_hint == "agitator" or ig in ["知识分子", "工会"]:
		attire = "scholar"

	# Skin & hair palettes
	var skin := Color(0.89, 0.75, 0.65)
	if arch == "qing" or arch == "japan" or arch == "modern_east":
		skin = Color(0.87, 0.74, 0.59)
	elif arch == "ottoman":
		skin = Color(0.81, 0.65, 0.52)
	elif arch == "south_asian":
		skin = Color(0.67, 0.49, 0.36)
	elif arch == "latin":
		skin = _pick(seed_v, 3, [Color(0.86, 0.71, 0.60), Color(0.82, 0.67, 0.55), Color(0.88, 0.74, 0.64)])
	else:
		skin = _pick(seed_v, 3, [Color(0.91, 0.77, 0.68), Color(0.88, 0.73, 0.63), Color(0.85, 0.70, 0.60)])

	if cid == "frederick_douglass" or cname.contains("道格拉斯"):
		skin = Color(0.55, 0.38, 0.28)
	elif cid == "benito_juarez" or cname.contains("华雷斯"):
		skin = Color(0.71, 0.54, 0.41)

	var hair_col: Color
	if arch in ["qing", "japan", "modern_east", "south_asian", "ottoman"]:
		hair_col = Color(0.12, 0.11, 0.10)
	elif arch == "latin":
		hair_col = _pick(seed_v, 5, [Color(0.15, 0.11, 0.09), Color(0.24, 0.16, 0.11), Color(0.18, 0.13, 0.10)])
	else:
		hair_col = _pick(seed_v, 5, [Color(0.19, 0.13, 0.09), Color(0.32, 0.21, 0.12), Color(0.47, 0.34, 0.18), Color(0.14, 0.11, 0.09), Color(0.40, 0.22, 0.13)])

	if age >= 58 or cid in ["karl_marx", "frederick_douglass", "cmd_radetzky", "cmd_wellington", "cmd_moltke"]:
		hair_col = hair_col.lerp(Color(0.76, 0.76, 0.75), 0.72)
	elif age >= 46:
		hair_col = hair_col.lerp(Color(0.62, 0.62, 0.60), 0.32)

	# Coat & backdrop colors
	var bg_top := Color(0.11, 0.13, 0.16)
	var bg_bot := Color(0.06, 0.07, 0.09)
	var coat_col := Color(0.16, 0.17, 0.20)
	var accent_col := Vic3Theme.BRASS_BRIGHT
	var sash_col := Color(0.0, 0.0, 0.0, 0.0)
	var shirt_col := Color(0.90, 0.88, 0.82)

	match attire:
		"monarch":
			bg_top = Color(0.22, 0.09, 0.12)
			bg_bot = Color(0.10, 0.04, 0.06)
			coat_col = Color(0.15, 0.16, 0.24)
			sash_col = Color(0.68, 0.16, 0.18) if country_id != "PRU" else Color(0.78, 0.56, 0.22)
		"general":
			bg_top = Color(0.16, 0.13, 0.11)
			bg_bot = Color(0.08, 0.07, 0.06)
			if country_id in ["GBR", "BIC", "CAN", "ONT", "QUE"]:
				coat_col = Color(0.56, 0.13, 0.13)
			elif country_id in ["PRU", "FRA", "USA", "SAR"]:
				coat_col = Color(0.13, 0.18, 0.29)
			elif country_id == "AUS":
				coat_col = Color(0.76, 0.76, 0.73)
			elif country_id == "RUS":
				coat_col = Color(0.14, 0.22, 0.15)
			else:
				coat_col = Color(0.18, 0.19, 0.23)
		"admiral":
			bg_top = Color(0.09, 0.15, 0.21)
			bg_bot = Color(0.05, 0.08, 0.12)
			coat_col = Color(0.10, 0.15, 0.25)
		"clergy":
			bg_top = Color(0.14, 0.11, 0.17)
			bg_bot = Color(0.07, 0.05, 0.09)
			coat_col = Color(0.13, 0.11, 0.15)
		"scholar":
			bg_top = Color(0.11, 0.15, 0.15)
			bg_bot = Color(0.06, 0.08, 0.08)
			coat_col = Color(0.19, 0.18, 0.17)
		_:
			bg_top = Color(0.12, 0.14, 0.16)
			bg_bot = Color(0.07, 0.08, 0.09)
			coat_col = _pick(seed_v, 7, [Color(0.16, 0.17, 0.21), Color(0.19, 0.16, 0.14), Color(0.14, 0.18, 0.18)])

	if arch == "qing":
		if attire == "monarch":
			coat_col = Color(0.72, 0.56, 0.16)
			bg_top = Color(0.24, 0.12, 0.09)
		else:
			coat_col = Color(0.11, 0.14, 0.24)
	elif cid in ["garibaldi", "cmd_garibaldi"] or cname.contains("加里波第"):
		coat_col = Color(0.66, 0.16, 0.14)
	elif cid == "sun_yat_sen" or cname.contains("孙中山"):
		coat_col = Color(0.18, 0.20, 0.23)

	var facial_hair: int = 0 # 0=clean, 1=mustache, 2=sideburns, 3=goatee, 4=full_beard
	if not is_female:
		if cid in ["karl_marx", "garibaldi", "cmd_garibaldi", "frederick_douglass", "cmd_grant", "cmd_lee", "cmd_gough", "cmd_saigo", "saigo_takamori", "cmd_osman_pasha", "herzen", "ram_mohan_roy"]:
			facial_hair = 4
		elif cid in ["cmd_moltke", "cmd_wellington", "ruler_jackson", "benito_juarez", "cmd_linzexu"]:
			facial_hair = 0 if cid in ["cmd_moltke", "cmd_wellington", "benito_juarez"] else 2
		elif arch == "qing":
			facial_hair = 1 if age < 48 else 3
		elif cid in ["sun_yat_sen", "camillo_cavour", "louis_napoleon", "ruler_nicholas1"]:
			facial_hair = 1 if cid == "sun_yat_sen" or cid == "ruler_nicholas1" else 3
		else:
			facial_hair = _pick(seed_v, 11, [0, 1, 2, 3, 4])

	var glasses: bool = false
	if cid in ["pankhurst", "susan_anthony", "john_stuart_mill", "camillo_cavour", "kang_youwei", "naoroji"]:
		glasses = true
	elif attire == "scholar" and (absi(seed_v) % 5 == 0):
		glasses = true

	var headgear: String = "none"
	if attire == "monarch" and not (arch in ["qing", "ottoman"]):
		headgear = "diadem" if is_female else "crown"
	elif arch == "qing":
		headgear = "qing_hat"
	elif arch == "ottoman":
		headgear = "fez"
	elif arch == "south_asian":
		headgear = "turban"
	elif attire == "general" and country_id == "PRU":
		headgear = "pickelhaube"

	var hair_style: int = absi(seed_v >> 3) % 4
	if cid == "karl_marx" or cid == "frederick_douglass":
		hair_style = 2 # Full mane

	return {
		"is_female": is_female,
		"arch": arch,
		"attire": attire,
		"skin": skin,
		"hair": hair_col,
		"hair_style": hair_style,
		"facial_hair": facial_hair,
		"glasses": glasses,
		"headgear": headgear,
		"bg_top": bg_top,
		"bg_bot": bg_bot,
		"coat": coat_col,
		"accent": accent_col,
		"sash": sash_col,
		"shirt": shirt_col,
		"is_emp_qing": (arch == "qing" and attire == "monarch"),
	}


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 12.0 or h < 12.0:
		return

	if custom_texture != null:
		var tw: float = maxf(1.0, float(custom_texture.get_width()))
		var th: float = maxf(1.0, float(custom_texture.get_height()))
		var dst_aspect: float = w / h
		var src_aspect: float = tw / th
		var src_rect := Rect2(0.0, 0.0, tw, th)
		if src_aspect > dst_aspect:
			var crop_w: float = th * dst_aspect
			src_rect = Rect2((tw - crop_w) * 0.5, 0.0, crop_w, th)
		elif src_aspect < dst_aspect:
			var crop_h: float = tw / dst_aspect
			src_rect = Rect2(0.0, (th - crop_h) * 0.14, tw, crop_h)
		draw_texture_rect_region(custom_texture, Rect2(Vector2.ZERO, size), src_rect)
		# Subtle dark museum cameo vignette + antique brass inner rim
		draw_rect(Rect2(0.0, h * 0.72, w, h * 0.28), Color(0.03, 0.03, 0.04, 0.26))
		draw_rect(Rect2(0.5, 0.5, w - 1.0, h - 1.0), Color(Vic3Theme.BRASS_FRAME.r, Vic3Theme.BRASS_FRAME.g, Vic3Theme.BRASS_FRAME.b, 0.42), false, 1.0)
		return

	var p: Dictionary = profile
	if p.is_empty():
		return

	var cx: float = w * 0.5
	var head_y: float = h * 0.42
	var hr_x: float = w * 0.215
	var hr_y: float = h * 0.235
	var skin: Color = p.get("skin", Color(0.88, 0.74, 0.64))
	var skin_sh: Color = skin.darkened(0.20)
	var hair: Color = p.get("hair", Color(0.2, 0.15, 0.1))
	var coat: Color = p.get("coat", Color(0.16, 0.17, 0.20))
	var coat_hi: Color = coat.lightened(0.16)
	var coat_sh: Color = coat.darkened(0.28)
	var bg_top: Color = p.get("bg_top", Color(0.12, 0.14, 0.16))
	var bg_bot: Color = p.get("bg_bot", Color(0.06, 0.07, 0.09))
	var accent: Color = p.get("accent", Vic3Theme.BRASS_BRIGHT)
	var shirt: Color = p.get("shirt", Color(0.90, 0.88, 0.82))
	var sash: Color = p.get("sash", Color(0, 0, 0, 0))
	var arch: String = str(p.get("arch", "western"))
	var attire: String = str(p.get("attire", "statesman"))
	var is_female: bool = bool(p.get("is_female", false))
	var headgear: String = str(p.get("headgear", "none"))

	# 1. Oil portrait backdrop & radial warmth behind head
	draw_rect(Rect2(0.0, 0.0, w, h * 0.55), bg_top)
	draw_rect(Rect2(0.0, h * 0.52, w, h * 0.48), bg_bot)
	draw_circle(Vector2(cx, head_y), hr_x * 1.95, Color(bg_top.r + 0.10, bg_top.g + 0.09, bg_top.b + 0.07, 0.35))

	# Back hair for female coiffure / long scholar mane
	if is_female:
		_draw_ellipse(Vector2(cx, head_y + hr_y * 0.15), hr_x * 1.28, hr_y * 1.25, hair.darkened(0.18))
	elif int(p.get("hair_style", 0)) == 2 and headgear == "none":
		_draw_ellipse(Vector2(cx, head_y - hr_y * 0.05), hr_x * 1.28, hr_y * 1.18, hair.darkened(0.12))

	# 2. Shoulders & bust torso silhouette
	var sh_y: float = head_y + hr_y * 1.35
	var torso := PackedVector2Array([
		Vector2(cx - w * 0.48, h + 1.0),
		Vector2(cx - w * 0.42, sh_y + h * 0.05),
		Vector2(cx - hr_x * 0.92, sh_y - h * 0.02),
		Vector2(cx + hr_x * 0.92, sh_y - h * 0.02),
		Vector2(cx + w * 0.42, sh_y + h * 0.05),
		Vector2(cx + w * 0.48, h + 1.0),
	])
	draw_colored_polygon(torso, coat)

	# Lapels / shirt V / mandarin square / sash details
	if arch == "qing":
		# Qing court robe collar & gold mandarin breast badge
		draw_rect(Rect2(cx - hr_x * 0.45, sh_y - 2.0, hr_x * 0.90, h - sh_y + 2.0), coat_sh)
		var badge_w: float = hr_x * 0.85
		var badge_h: float = h * 0.14
		var b_rect := Rect2(cx - badge_w * 0.5, sh_y + h * 0.12, badge_w, badge_h)
		draw_rect(b_rect, Color(0.68, 0.54, 0.22) if bool(p.get("is_emp_qing", false)) else Color(0.20, 0.26, 0.42))
		draw_rect(b_rect, accent, false, 1.0)
	else:
		# Shirt & tie / cravat V
		if not is_female:
			var v_pts := PackedVector2Array([
				Vector2(cx - hr_x * 0.52, sh_y - 2.0),
				Vector2(cx + hr_x * 0.52, sh_y - 2.0),
				Vector2(cx, sh_y + h * 0.23),
			])
			draw_colored_polygon(v_pts, shirt)
			if attire == "clergy":
				draw_rect(Rect2(cx - hr_x * 0.30, sh_y - 2.0, hr_x * 0.60, h * 0.07), Color.WHITE)
			else:
				var cravat_col: Color = Color(0.55, 0.14, 0.14) if attire == "scholar" else Color(0.10, 0.10, 0.13)
				draw_line(Vector2(cx, sh_y + 1.0), Vector2(cx, sh_y + h * 0.20), cravat_col, maxf(2.0, w * 0.06))
		else:
			# Pearl necklace / Victorian lace collar for women
			_draw_ellipse(Vector2(cx, sh_y + 2.0), hr_x * 0.65, h * 0.07, shirt.darkened(0.06))

		# Lapel shadows
		draw_line(Vector2(cx - hr_x * 0.56, sh_y), Vector2(cx - hr_x * 0.08, sh_y + h * 0.24), coat_hi, maxf(1.5, w * 0.04))
		draw_line(Vector2(cx + hr_x * 0.56, sh_y), Vector2(cx + hr_x * 0.08, sh_y + h * 0.24), coat_hi, maxf(1.5, w * 0.04))

	# Epaulettes for generals, admirals & monarchs
	if attire in ["general", "admiral", "monarch"] and arch != "qing":
		var ep_y: float = sh_y + 1.0
		draw_rect(Rect2(cx - w * 0.37, ep_y, w * 0.15, maxf(3.0, h * 0.065)), accent)
		draw_rect(Rect2(cx + w * 0.22, ep_y, w * 0.15, maxf(3.0, h * 0.065)), accent)
	if sash.a > 0.1:
		var sash_pts := PackedVector2Array([
			Vector2(cx + hr_x * 0.50, sh_y),
			Vector2(cx + hr_x * 0.96, sh_y + h * 0.03),
			Vector2(cx - hr_x * 0.25, h + 1.0),
			Vector2(cx - hr_x * 0.72, h + 1.0),
		])
		draw_colored_polygon(sash_pts, sash)

	# 3. Neck & Head
	draw_rect(Rect2(cx - hr_x * 0.40, head_y + hr_y * 0.55, hr_x * 0.80, hr_y * 0.90), skin_sh)
	# Ears
	draw_circle(Vector2(cx - hr_x * 0.96, head_y + hr_y * 0.08), maxf(2.0, hr_x * 0.20), skin_sh)
	draw_circle(Vector2(cx + hr_x * 0.96, head_y + hr_y * 0.08), maxf(2.0, hr_x * 0.20), skin_sh)
	# Head oval + subtle lower jaw shade
	_draw_ellipse(Vector2(cx, head_y), hr_x, hr_y, skin)
	_draw_ellipse(Vector2(cx, head_y - hr_y * 0.10), hr_x * 0.86, hr_y * 0.76, skin.lightened(0.05))

	# 4. Facial hair (under mouth & chin)
	var fh: int = int(p.get("facial_hair", 0))
	if not is_female:
		if fh == 2:
			_draw_ellipse(Vector2(cx - hr_x * 0.78, head_y + hr_y * 0.30), hr_x * 0.26, hr_y * 0.42, hair)
			_draw_ellipse(Vector2(cx + hr_x * 0.78, head_y + hr_y * 0.30), hr_x * 0.26, hr_y * 0.42, hair)
		elif fh == 3:
			_draw_ellipse(Vector2(cx, head_y + hr_y * 0.76), hr_x * 0.32, hr_y * 0.34, hair)
		elif fh == 4:
			var beard_pts := PackedVector2Array([
				Vector2(cx - hr_x * 0.90, head_y + hr_y * 0.18),
				Vector2(cx - hr_x * 0.78, head_y + hr_y * 0.82),
				Vector2(cx, head_y + hr_y * 1.18),
				Vector2(cx + hr_x * 0.78, head_y + hr_y * 0.82),
				Vector2(cx + hr_x * 0.90, head_y + hr_y * 0.18),
				Vector2(cx + hr_x * 0.48, head_y + hr_y * 0.44),
				Vector2(cx - hr_x * 0.48, head_y + hr_y * 0.44),
			])
			draw_colored_polygon(beard_pts, hair)

	# 5. Eyes, Brows, Nose & Mouth
	var eye_y: float = head_y - hr_y * 0.04
	var eye_dx: float = hr_x * 0.40
	var brow_col: Color = hair.darkened(0.15)
	draw_line(Vector2(cx - eye_dx - hr_x * 0.18, eye_y - hr_y * 0.18), Vector2(cx - eye_dx + hr_x * 0.16, eye_y - hr_y * 0.21), brow_col, maxf(1.2, hr_x * 0.11))
	draw_line(Vector2(cx + eye_dx - hr_x * 0.16, eye_y - hr_y * 0.21), Vector2(cx + eye_dx + hr_x * 0.18, eye_y - hr_y * 0.18), brow_col, maxf(1.2, hr_x * 0.11))

	var eye_r: float = maxf(1.3, hr_x * 0.13)
	draw_circle(Vector2(cx - eye_dx, eye_y), eye_r, Color(0.12, 0.10, 0.10))
	draw_circle(Vector2(cx + eye_dx, eye_y), eye_r, Color(0.12, 0.10, 0.10))
	if hr_x >= 8.0:
		draw_circle(Vector2(cx - eye_dx - 0.5, eye_y - 0.5), maxf(0.6, eye_r * 0.35), Color(0.95, 0.95, 0.95, 0.8))
		draw_circle(Vector2(cx + eye_dx - 0.5, eye_y - 0.5), maxf(0.6, eye_r * 0.35), Color(0.95, 0.95, 0.95, 0.8))

	# Nose & mouth
	draw_line(Vector2(cx, eye_y + hr_y * 0.04), Vector2(cx - hr_x * 0.07, head_y + hr_y * 0.30), skin_sh, maxf(1.0, hr_x * 0.09))
	var mouth_col: Color = Color(0.62, 0.36, 0.33) if is_female else skin_sh.darkened(0.24)
	draw_line(Vector2(cx - hr_x * 0.22, head_y + hr_y * 0.54), Vector2(cx + hr_x * 0.22, head_y + hr_y * 0.54), mouth_col, maxf(1.2, hr_x * 0.11))

	# Mustache over upper lip
	if not is_female and (fh == 1 or fh == 3 or fh == 4):
		var my: float = head_y + hr_y * 0.42
		draw_line(Vector2(cx - hr_x * 0.36, my + 1.0), Vector2(cx, my - 0.6), hair, maxf(1.8, hr_x * 0.17))
		draw_line(Vector2(cx, my - 0.6), Vector2(cx + hr_x * 0.36, my + 1.0), hair, maxf(1.8, hr_x * 0.17))

	# 6. Round Victorian spectacles
	if bool(p.get("glasses", false)):
		var gl_r: float = maxf(2.4, hr_x * 0.26)
		draw_arc(Vector2(cx - eye_dx, eye_y), gl_r, 0.0, TAU, 16, accent, 1.0)
		draw_arc(Vector2(cx + eye_dx, eye_y), gl_r, 0.0, TAU, 16, accent, 1.0)
		draw_line(Vector2(cx - eye_dx + gl_r, eye_y), Vector2(cx + eye_dx - gl_r, eye_y), accent, 1.0)

	# 7. Hair crown / Female Victorian coiffure
	if is_female:
		_draw_ellipse(Vector2(cx, head_y - hr_y * 0.72), hr_x * 1.05, hr_y * 0.45, hair)
		_draw_ellipse(Vector2(cx - hr_x * 0.85, head_y - hr_y * 0.25), hr_x * 0.28, hr_y * 0.52, hair)
		_draw_ellipse(Vector2(cx + hr_x * 0.85, head_y - hr_y * 0.25), hr_x * 0.28, hr_y * 0.52, hair)
	else:
		var hs: int = int(p.get("hair_style", 0))
		if hs == 3 and headgear == "none":
			# High forehead / distinguished statesman side hair
			_draw_ellipse(Vector2(cx - hr_x * 0.88, head_y - hr_y * 0.20), hr_x * 0.22, hr_y * 0.46, hair)
			_draw_ellipse(Vector2(cx + hr_x * 0.88, head_y - hr_y * 0.20), hr_x * 0.22, hr_y * 0.46, hair)
		else:
			_draw_ellipse(Vector2(cx, head_y - hr_y * 0.76), hr_x * 1.06, hr_y * 0.42, hair)
			_draw_ellipse(Vector2(cx - hr_x * 0.86, head_y - hr_y * 0.24), hr_x * 0.22, hr_y * 0.46, hair)
			_draw_ellipse(Vector2(cx + hr_x * 0.86, head_y - hr_y * 0.24), hr_x * 0.22, hr_y * 0.46, hair)

	# 8. Headgear (Royal Crown/Diadem, Qing Court Hat, Ottoman Fez, Indian Turban, Prussian Pickelhaube)
	match headgear:
		"crown":
			var cy_top: float = head_y - hr_y * 0.95
			var cr_pts := PackedVector2Array([
				Vector2(cx - hr_x * 0.84, cy_top + hr_y * 0.16),
				Vector2(cx - hr_x * 0.74, cy_top - hr_y * 0.34),
				Vector2(cx - hr_x * 0.34, cy_top - hr_y * 0.04),
				Vector2(cx, cy_top - hr_y * 0.46),
				Vector2(cx + hr_x * 0.34, cy_top - hr_y * 0.04),
				Vector2(cx + hr_x * 0.74, cy_top - hr_y * 0.34),
				Vector2(cx + hr_x * 0.84, cy_top + hr_y * 0.16),
			])
			draw_colored_polygon(cr_pts, accent)
		"diadem":
			var dy: float = head_y - hr_y * 0.94
			draw_arc(Vector2(cx, dy + hr_y * 0.35), hr_x * 0.75, PI * 1.15, PI * 1.85, 14, accent, maxf(2.0, hr_x * 0.16))
			draw_circle(Vector2(cx, dy - hr_y * 0.38), maxf(1.6, hr_x * 0.12), Color(0.90, 0.22, 0.25))
		"qing_hat":
			var qy: float = head_y - hr_y * 0.72
			var cone := PackedVector2Array([
				Vector2(cx - hr_x * 1.24, qy + hr_y * 0.12),
				Vector2(cx, qy - hr_y * 0.70),
				Vector2(cx + hr_x * 1.24, qy + hr_y * 0.12),
			])
			draw_colored_polygon(cone, Color(0.11, 0.12, 0.15))
			draw_line(Vector2(cx - hr_x * 0.72, qy - hr_y * 0.16), Vector2(cx, qy - hr_y * 0.66), Color(0.68, 0.14, 0.14), maxf(1.4, hr_x * 0.12))
			draw_line(Vector2(cx + hr_x * 0.72, qy - hr_y * 0.16), Vector2(cx, qy - hr_y * 0.66), Color(0.68, 0.14, 0.14), maxf(1.4, hr_x * 0.12))
			draw_circle(Vector2(cx, qy - hr_y * 0.72), maxf(1.8, hr_x * 0.15), accent)
		"fez":
			var fy: float = head_y - hr_y * 0.78
			var fez := PackedVector2Array([
				Vector2(cx - hr_x * 0.85, fy + hr_y * 0.12),
				Vector2(cx - hr_x * 0.66, fy - hr_y * 0.56),
				Vector2(cx + hr_x * 0.66, fy - hr_y * 0.56),
				Vector2(cx + hr_x * 0.85, fy + hr_y * 0.12),
			])
			draw_colored_polygon(fez, Color(0.64, 0.13, 0.15))
			draw_line(Vector2(cx, fy - hr_y * 0.56), Vector2(cx + hr_x * 0.70, fy - hr_y * 0.12), Color(0.12, 0.12, 0.16), maxf(1.2, hr_x * 0.10))
		"turban":
			_draw_ellipse(Vector2(cx, head_y - hr_y * 0.76), hr_x * 1.22, hr_y * 0.56, Color(0.76, 0.66, 0.44))
			draw_circle(Vector2(cx, head_y - hr_y * 0.90), maxf(1.6, hr_x * 0.14), Color(0.68, 0.16, 0.18))
		"pickelhaube":
			var py_b: float = head_y - hr_y * 0.76
			_draw_ellipse(Vector2(cx, py_b), hr_x * 1.06, hr_y * 0.48, Color(0.11, 0.12, 0.14))
			var spk := PackedVector2Array([
				Vector2(cx - hr_x * 0.14, py_b - hr_y * 0.36),
				Vector2(cx, py_b - hr_y * 0.92),
				Vector2(cx + hr_x * 0.14, py_b - hr_y * 0.36),
			])
			draw_colored_polygon(spk, accent)

	# 9. Inner cameo vignette border
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.03, 0.03, 0.04, 0.45), false, 2.0)
	draw_rect(Rect2(1.0, 1.0, w - 2.0, h - 2.0), Color(accent.r, accent.g, accent.b, 0.25), false, 1.0)


func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var steps := 18
	for i in range(steps):
		var a: float = float(i) / float(steps) * TAU
		pts.append(Vector2(center.x + cos(a) * rx, center.y + sin(a) * ry))
	draw_colored_polygon(pts, col)
