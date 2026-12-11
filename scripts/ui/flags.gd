extends RefCounted
## Historical 19th-century vexillology renderer: pre-baked SVG heraldry plaques with rich procedural fallbacks.

const FLAG_DIR := "res://assets/flags/"
const FLAG_ALIASES := {
	"ENG": "GBR",
	"UK": "GBR",
	"QNG": "CHI",
	"NFD": "GBR",
	"NBS": "ONT",
	"NSC": "ONT",
	"COL": "ONT",
	"WAS": "BIC",
	"TAS": "NSW",
	"WAK": "NSW",
	"MYS": "BIC",
	"TRV": "BIC",
	"NAG": "BIC",
	"BER": "BIC",
	"AWA": "BIC",
	"IND": "BIC",
}

static var _tex_cache: Dictionary = {}


static func _flag_texture(cid: String) -> Texture2D:
	var key := str(FLAG_ALIASES.get(cid, cid)).to_upper()
	if _tex_cache.has(key):
		return _tex_cache[key] as Texture2D
	var path := FLAG_DIR + key + ".png"
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_tex_cache[key] = tex
	return tex


static func draw_flag(canvas: CanvasItem, cid: String, rect: Rect2, meta: Dictionary = {}) -> void:
	if canvas == null or rect.size.x <= 2.0 or rect.size.y <= 2.0:
		return
	# Subtle drop shadow behind brass flag plaque
	canvas.draw_rect(Rect2(rect.position + Vector2(1.0, 2.0), rect.size), Color(0.02, 0.04, 0.04, 0.55))

	var tex := _flag_texture(cid)
	if tex != null:
		var tw: float = maxf(1.0, float(tex.get_width()))
		var th: float = maxf(1.0, float(tex.get_height()))
		var dst_a: float = rect.size.x / maxf(1.0, rect.size.y)
		var src_a: float = tw / th
		# 只要比例有差异就用「等比覆盖 + 中心裁剪」铺满旗框，
		# 不留下任何 letterbox 空边（此前 0.12 的阈值会让 1.5 旗在 1.56 旗框里被拉伸）。
		if absf(src_a - dst_a) > 0.02:
			var src_rect := Rect2(0.0, 0.0, tw, th)
			if src_a > dst_a:
				var cw: float = th * dst_a
				src_rect = Rect2((tw - cw) * 0.5, 0.0, cw, th)
			else:
				var ch: float = tw / dst_a
				src_rect = Rect2(0.0, (th - ch) * 0.5, tw, ch)
			canvas.draw_texture_rect_region(tex, rect, src_rect)
		else:
			canvas.draw_texture_rect(tex, rect, false)
		_finish_flag(canvas, rect, meta)
		return

	match cid:
		"USA":
			_draw_usa(canvas, rect)
		"GBR", "ENG", "UK":
			_draw_gbr(canvas, rect)
		"FRA":
			_tricolor_v(canvas, rect, Color("1d3c74"), Color("f2ebd8"), Color("b83129"))
		"PRU":
			_draw_prussia(canvas, rect)
		"AUS":
			_bicolor_h(canvas, rect, Color("1c1a17"), Color("dfa82f"))
		"RUS":
			_tricolor_h(canvas, rect, Color("f2ebd8"), Color("234585"), Color("ba3229"))
		"ALK":
			canvas.draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, rect.size.y * 0.50 + 0.5), Color("f4eee0"))
			canvas.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * 0.50, rect.size.x, rect.size.y * 0.25 + 0.5), Color("1c4287"))
			canvas.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * 0.75, rect.size.x, rect.size.y * 0.25), Color("b82724"))
			var ac := rect.position + rect.size * Vector2(0.31, 0.27)
			canvas.draw_circle(ac, rect.size.y * 0.11, Color("171513"))
			canvas.draw_circle(ac + Vector2(-rect.size.y * 0.08, -rect.size.y * 0.07), rect.size.y * 0.04, Color("171513"))
			canvas.draw_circle(ac + Vector2(rect.size.y * 0.08, -rect.size.y * 0.07), rect.size.y * 0.04, Color("171513"))
			canvas.draw_rect(Rect2(ac - Vector2(rect.size.x * 0.12, -rect.size.y * 0.12), Vector2(rect.size.x * 0.24, rect.size.y * 0.05)), Color("2b589c"))
		"CHI":
			_draw_qing(canvas, rect)
		"JAP":
			_draw_japan(canvas, rect)
		"MEX":
			_tricolor_v(canvas, rect, Color("24663c"), Color("f2ebd8"), Color("b53028"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.14, Color("7e5a2c"))
		"BRZ":
			_draw_brazil(canvas, rect)
		"BRA":
			_bicolor_h(canvas, rect, Color("24549a"), Color("e2c044"))
		"TUR":
			_draw_ottoman(canvas, rect)
		"SPA", "SPC":
			_draw_spain(canvas, rect)
		"POR":
			_bicolor_v(canvas, rect, Color("204782"), Color("f2ebd8"))
			canvas.draw_circle(rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.5), rect.size.y * 0.18, Color("c99f3a"))
		"SWE":
			_nordic_cross(canvas, rect, Color("24538c"), Color("e3b437"), Color("e3b437"))
		"DEN":
			_nordic_cross(canvas, rect, Color("b82c2a"), Color("f2ebd8"), Color("f2ebd8"))
		"NET":
			_tricolor_h(canvas, rect, Color("ad2d2a"), Color("f2ebd8"), Color("244a82"))
		"BEL":
			_tricolor_v(canvas, rect, Color("1b1918"), Color("e2b338"), Color("b52e29"))
		"SAR", "ITA", "PAP", "SIC":
			_tricolor_v(canvas, rect, Color("2a6c3e"), Color("f2ebd8"), Color("ba322b"))
			canvas.draw_rect(Rect2(rect.get_center() - Vector2(rect.size.x * 0.08, rect.size.y * 0.14), Vector2(rect.size.x * 0.16, rect.size.y * 0.28)), Color("234c88"))
		"BAV":
			_bicolor_h(canvas, rect, Color("f2ebd8"), Color("3f82ba"))
		"BIC":
			_draw_eic(canvas, rect)
		"NOR":
			_nordic_cross(canvas, rect, Color("ba2530"), Color("f2ebd8"), Color("183c78"))
		"FIN":
			_nordic_cross(canvas, rect, Color("f2ebd8"), Color("1d4f91"), Color("f2ebd8"))
		"SWI":
			canvas.draw_rect(rect, Color("c42828"))
			var sc := rect.get_center()
			var arm := rect.size.y * 0.54
			canvas.draw_rect(Rect2(sc.x - arm * 0.17, sc.y - arm * 0.5, arm * 0.34, arm), Color("f5efe0"))
			canvas.draw_rect(Rect2(sc.x - arm * 0.5, sc.y - arm * 0.17, arm, arm * 0.34), Color("f5efe0"))
		"GRE":
			for i in range(9):
				canvas.draw_rect(Rect2(rect.position.x, rect.position.y + float(i) * (rect.size.y / 9.0), rect.size.x, rect.size.y / 9.0 + 0.5), Color("285ea8") if i % 2 == 0 else Color("f2ebd8"))
			var gcan := Rect2(rect.position.x, rect.position.y, rect.size.x * 0.42, rect.size.y * (5.0 / 9.0))
			canvas.draw_rect(gcan, Color("285ea8"))
			canvas.draw_rect(Rect2(gcan.position.x + gcan.size.x * 0.42, gcan.position.y, gcan.size.x * 0.16, gcan.size.y), Color("f2ebd8"))
			canvas.draw_rect(Rect2(gcan.position.x, gcan.position.y + gcan.size.y * 0.40, gcan.size.x, gcan.size.y * 0.20), Color("f2ebd8"))
		"HAN", "POL":
			_bicolor_h(canvas, rect, Color("f2ebd8"), Color("c42c2c"))
		"SAX":
			_bicolor_h(canvas, rect, Color("f2ebd8"), Color("2e7d47"))
		"WUR":
			_bicolor_h(canvas, rect, Color("1c2026"), Color("be2b2b"))
		"BAD":
			_tricolor_h(canvas, rect, Color("e5c34a"), Color("b82d2d"), Color("e5c34a"))
		"ONT", "QUE", "HBC", "NBS", "NVS", "NSW", "SAF", "TAS", "BCE":
			var is_ca: bool = cid in ["ONT", "QUE", "HBC", "NBS", "NVS"]
			canvas.draw_rect(rect, Color("a92428") if is_ca else Color("17325e"))
			_draw_gbr(canvas, Rect2(rect.position, rect.size * Vector2(0.50, 0.52)))
			var badge_c := rect.position + Vector2(rect.size.x * 0.74, rect.size.y * 0.56)
			canvas.draw_circle(badge_c, rect.size.y * 0.17, Color("f2ebd8"))
			canvas.draw_circle(badge_c, rect.size.y * 0.10, Color("3c6ca8") if not is_ca else Color("b02c2c"))
		"TRN":
			_tricolor_h(canvas, rect, Color("be2c2c"), Color("f4f1ea"), Color("1e468a"))
			canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * 0.26, rect.size.y)), Color("286b3c"))
		"ORA":
			for oi in range(7):
				canvas.draw_rect(Rect2(rect.position.x, rect.position.y + float(oi) * (rect.size.y / 7.0), rect.size.x, rect.size.y / 7.0 + 0.5), Color("e27a24") if oi % 2 == 1 else Color("f4f1ea"))
			_tricolor_h(canvas, Rect2(rect.position, rect.size * Vector2(0.42, 0.48)), Color("ad2d2a"), Color("f2ebd8"), Color("244a82"))
		"DEI":
			_tricolor_h(canvas, rect, Color("b8282b"), Color("f2ebd8"), Color("214c8c"))
		"ARG":
			_tricolor_h(canvas, rect, Color("6ca8d9"), Color("f4f1ea"), Color("6ca8d9"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.13, Color("dcae3e"))
		"URU":
			for i in range(9):
				canvas.draw_rect(Rect2(rect.position.x, rect.position.y + float(i) * (rect.size.y / 9.0), rect.size.x, rect.size.y / 9.0 + 0.5), Color("f4f1ea") if i % 2 == 0 else Color("2a5ca8"))
			canvas.draw_rect(Rect2(rect.position, rect.size * Vector2(0.42, 0.55)), Color("f4f1ea"))
			canvas.draw_circle(rect.position + rect.size * Vector2(0.21, 0.275), rect.size.y * 0.14, Color("e0b23c"))
		"CHL", "TEX":
			_bicolor_h(canvas, rect, Color("f2ebd8"), Color("b52b2b"))
			var lcan := Rect2(rect.position.x, rect.position.y, rect.size.x * 0.34, rect.size.y if cid == "TEX" else rect.size.y * 0.5)
			canvas.draw_rect(lcan, Color("1d427d"))
			canvas.draw_circle(lcan.get_center(), rect.size.y * 0.12, Color("f6f2e8"))
		"NPU", "SPU":
			_tricolor_v(canvas, rect, Color("c42828"), Color("f4efe0"), Color("c42828"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.14, Color("367346") if cid == "NPU" else Color("ddb739"))
		"BOL":
			_tricolor_h(canvas, rect, Color("c42828"), Color("e2c042"), Color("2e7540"))
		"CLM", "VNZ", "ECU":
			_tricolor_h(canvas, rect, Color("e5be3a"), Color("234d92"), Color("be2b2b"))
		"UCA":
			_tricolor_h(canvas, rect, Color("2e6ab5"), Color("f4f1ea"), Color("2e6ab5"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.12, Color("3b7a48"))
		"HAW":
			for i in range(8):
				var hcols := [Color("f2ebd8"), Color("b82a2a"), Color("224b8a")]
				canvas.draw_rect(Rect2(rect.position.x, rect.position.y + float(i) * (rect.size.y / 8.0), rect.size.x, rect.size.y / 8.0 + 0.5), hcols[i % 3])
			_draw_gbr(canvas, Rect2(rect.position, rect.size * Vector2(0.46, 0.50)))
		"PER":
			_tricolor_h(canvas, rect, Color("3c8b4e"), Color("f4f0e4"), Color("c94848"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.14, Color("d8ac38"))
		"KAB", "HER", "KND":
			_tricolor_v(canvas, rect, Color("1b1f22"), Color("9e2929"), Color("286b42"))
		"EGY":
			_draw_ottoman(canvas, rect)
			canvas.draw_circle(rect.position + Vector2(rect.size.x * 0.64, rect.size.y * 0.5), rect.size.y * 0.06, Color("f4ebd8"))
		"OMA", "MOR", "TUN":
			canvas.draw_rect(rect, Color("a92323"))
			if cid == "TUN":
				canvas.draw_circle(rect.get_center(), rect.size.y * 0.22, Color("f5efe0"))
				canvas.draw_circle(rect.get_center(), rect.size.y * 0.13, Color("a92323"))
		"SIA":
			canvas.draw_rect(rect, Color("aa262a"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.22, Color("efe9d8"))
		"KOR":
			canvas.draw_rect(rect, Color("f2ebd8"))
			var kc := rect.get_center()
			canvas.draw_circle(kc, rect.size.y * 0.22, Color("c4322e"))
			canvas.draw_arc(kc, rect.size.y * 0.22, 0.0, PI, 16, Color("204b8c"), rect.size.y * 0.11, true)
		"DAI":
			canvas.draw_rect(rect, Color("ddb739"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.21, Color("b82a2a"))
		"TIB":
			_bicolor_h(canvas, rect, Color("244a85"), Color("ba2c28"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.20, Color("e6c24a"))
		"NEP":
			canvas.draw_rect(rect, Color("18386e"))
			canvas.draw_colored_polygon(PackedVector2Array([rect.position, Vector2(rect.position.x + rect.size.x * 0.85, rect.position.y + rect.size.y * 0.45), Vector2(rect.position.x, rect.position.y + rect.size.y * 0.55)]), Color("a8242e"))
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(rect.position.x, rect.position.y + rect.size.y * 0.42), Vector2(rect.position.x + rect.size.x * 0.85, rect.position.y + rect.size.y), Vector2(rect.position.x, rect.position.y + rect.size.y)]), Color("a8242e"))
		"BUR", "PAN":
			canvas.draw_rect(rect, Color("ddb036") if cid == "PAN" else Color("f2ebd8"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.24, Color("2b4d82") if cid == "PAN" else Color("a82828"))
		"SER":
			_tricolor_h(canvas, rect, Color("b82a2a"), Color("1e468a"), Color("f2ebd8"))
		"WAL":
			_bicolor_h(canvas, rect, Color("244a8e"), Color("e2b93c"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.16, Color("182832"))
		"MOL":
			_bicolor_h(canvas, rect, Color("244a8e"), Color("b82a2a"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.16, Color("e2b93c"))
		"LUX":
			_tricolor_h(canvas, rect, Color("c4342e"), Color("f2ebd8"), Color("58a4d2"))
		"HAI":
			_bicolor_h(canvas, rect, Color("1d3a78"), Color("b4252d"))
			canvas.draw_rect(Rect2(rect.get_center() - Vector2(rect.size.x * 0.14, rect.size.y * 0.14), Vector2(rect.size.x * 0.28, rect.size.y * 0.28)), Color("f2ebd8"))
		"PRG":
			_tricolor_h(canvas, rect, Color("be2c2c"), Color("f2ebd8"), Color("1d3f7c"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.12, Color("ddb739"))
		"PHI", "CUB":
			canvas.draw_rect(rect, Color("f2ebd8"))
			var pr := rect.get_center()
			canvas.draw_line(rect.position, rect.position + rect.size, Color("b8282a"), maxf(1.5, rect.size.y * 0.16))
			canvas.draw_line(Vector2(rect.position.x, rect.position.y + rect.size.y), Vector2(rect.position.x + rect.size.x, rect.position.y), Color("b8282a"), maxf(1.5, rect.size.y * 0.16))
			canvas.draw_circle(pr, rect.size.y * 0.14, Color("1c3a78"))
		"ION", "SAS", "WAS":
			canvas.draw_rect(rect, Color("183878"))
			_draw_gbr(canvas, Rect2(rect.position.x, rect.position.y, rect.size.x * 0.48, rect.size.y * 0.54))
			canvas.draw_circle(rect.position + Vector2(rect.size.x * 0.74, rect.size.y * 0.56), rect.size.y * 0.18, Color("e0ba58"))
		"HYD":
			canvas.draw_rect(rect, Color("e3b942"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.24, Color("264b34"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.14, Color("f2ebd8"))
		"MYS", "TRA", "AWA", "MEW", "JOD", "JAI", "GWA", "IND", "NAG", "BER", "BIK", "BUN":
			var pcol := Color("d68834") if cid in ["MEW", "JOD", "JAI", "GWA", "IND", "NAG", "BER", "BIK"] else Color("b42828")
			_bicolor_h(canvas, rect, pcol, Color("e6c04c"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.16, Color("f2ebd8"))
		"SIN", "KHI", "KOK", "BUK":
			var scol := Color("2b6e42") if cid in ["SIN", "BUK"] else Color("1f4678")
			canvas.draw_rect(rect, scol)
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.22, Color("e2b94c"))
			if cid == "KHI":
				canvas.draw_circle(rect.get_center() + Vector2(rect.size.x * 0.06, 0.0), rect.size.y * 0.18, scol)
		"SHW", "GJM", "BGM", "HAR", "TGR":
			_tricolor_h(canvas, rect, Color("2f7a3e"), Color("e2b93c"), Color("b82a2a"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.14, Color("8a6a24"))
		"MAS":
			_bicolor_v(canvas, rect, Color("286c3c"), Color("f2ebd8"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.19, Color("b82828"))
			canvas.draw_circle(rect.get_center() + Vector2(rect.size.x * 0.05, 0.0), rect.size.y * 0.15, Color("f2ebd8"))
		"CON", "KAT":
			canvas.draw_rect(rect, Color("9a2424"))
			_bicolor_h(canvas, Rect2(rect.position.x + rect.size.x * 0.25, rect.position.y + rect.size.y * 0.25, rect.size.x * 0.5, rect.size.y * 0.5), Color("f2ebd8"), Color("225a34"))
		"SOK", "BOR":
			canvas.draw_rect(rect, Color("1f5d32") if cid == "SOK" else Color("6e2b2b"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.20, Color("e5c154"))
		"ZUL", "XHO", "GZA", "BST", "SWZ":
			_bicolor_h(canvas, rect, Color("8a3b2b"), Color("d4a448"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.18, Color("28221c"))
		"MAD":
			_bicolor_h(canvas, rect, Color("f2ebd8"), Color("b83028"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.18, Color("c8a040"))
		"BRU":
			_tricolor_h(canvas, rect, Color("ddb739"), Color("f2ebd8"), Color("1c1b18"))
		"HES", "HEK":
			_bicolor_h(canvas, rect, Color("f0ead8"), Color("b82a2a"))
			if cid == "HEK":
				canvas.draw_circle(rect.get_center(), rect.size.y * 0.16, Color("3b6c9c"))
		"OLD":
			canvas.draw_rect(rect, Color("1f3f72"))
			var ocr_x := rect.position.x + rect.size.x * 0.42
			var ocr_y := rect.position.y + rect.size.y * 0.5
			canvas.draw_rect(Rect2(rect.position.x, ocr_y - rect.size.y * 0.12, rect.size.x, rect.size.y * 0.24), Color("b82a2a"))
			canvas.draw_rect(Rect2(ocr_x - rect.size.y * 0.12, rect.position.y, rect.size.y * 0.24, rect.size.y), Color("b82a2a"))
		"HAM", "BRE", "LUB", "FRM":
			if cid == "LUB":
				_bicolor_h(canvas, rect, Color("f2ebd8"), Color("b82626"))
			elif cid == "BRE":
				_bicolor_h(canvas, rect, Color("b82626"), Color("f2ebd8"))
				canvas.draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x * 0.18, rect.size.y), Color("f2ebd8"))
			else:
				canvas.draw_rect(rect, Color("b82626"))
				canvas.draw_rect(Rect2(rect.position.x + rect.size.x * 0.34, rect.position.y + rect.size.y * 0.22, rect.size.x * 0.32, rect.size.y * 0.56), Color("f2ebd8"))
		"TUS", "MOD", "PAR", "LUC":
			if cid == "LUC":
				_bicolor_h(canvas, rect, Color("f2ebd8"), Color("b82828"))
			elif cid == "TUS":
				_tricolor_h(canvas, rect, Color("b82828"), Color("f2ebd8"), Color("b82828"))
				canvas.draw_circle(rect.get_center(), rect.size.y * 0.14, Color("c8a040"))
			elif cid == "MOD":
				_tricolor_h(canvas, rect, Color("203c72"), Color("f2ebd8"), Color("203c72"))
				canvas.draw_circle(rect.get_center(), rect.size.y * 0.14, Color("c8a040"))
			else:
				_bicolor_h(canvas, rect, Color("e2b93c"), Color("244a88"))
		"KRA":
			_bicolor_h(canvas, rect, Color("f2ebd8"), Color("2a68a4"))
		"RYU":
			canvas.draw_rect(rect, Color("f2ebd8"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.24, Color("203a68"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.12, Color("c83428"))
		"BHU":
			_bicolor_h(canvas, rect, Color("d89a2c"), Color("c24c24"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.18, Color("f2ebd8"))
		"CAM":
			_tricolor_h(canvas, rect, Color("203c78"), Color("b82828"), Color("203c78"))
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.17, Color("f2ebd8"))
		"ASH":
			_tricolor_h(canvas, rect, Color("c89c28"), Color("1c1c1a"), Color("266e36"))
		"BUG", "BEN", "OYO":
			var scol_a := Color("205088") if cid == "BUG" else (Color("9c2824") if cid == "BEN" else Color("6c4428"))
			canvas.draw_rect(rect, scol_a)
			canvas.draw_circle(rect.get_center(), rect.size.y * 0.22, Color("d8b048"))
		"ZAI", "LAH", "NEJ":
			canvas.draw_rect(rect, Color("9a2424") if cid != "NEJ" else Color("1f6030"))
			canvas.draw_rect(Rect2(rect.position.x + rect.size.x * 0.28, rect.position.y + rect.size.y * 0.44, rect.size.x * 0.44, rect.size.y * 0.12), Color("f2ebd8"))
		"TRI":
			canvas.draw_rect(rect, Color("246434"))
			for ci in range(3):
				canvas.draw_circle(Vector2(rect.position.x + rect.size.x * (0.3 + float(ci) * 0.2), rect.get_center().y), rect.size.y * 0.12, Color("f2ebd8"))
		"TAS":
			canvas.draw_rect(rect, Color("1f3b6e"))
			canvas.draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x * 0.46, rect.size.y * 0.5), Color("b82a2a"))
			canvas.draw_circle(Vector2(rect.position.x + rect.size.x * 0.72, rect.get_center().y), rect.size.y * 0.18, Color("f2ebd8"))
		_:
			_draw_fallback(canvas, cid, rect, meta)

	_finish_flag(canvas, rect, meta)


static func _finish_flag(canvas: CanvasItem, rect: Rect2, meta: Dictionary) -> void:
	_draw_regime_overlay(canvas, rect, meta)
	# Subtle silk fabric sheen + bevelled brass rim
	canvas.draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, rect.size.y * 0.35), Color(1.0, 0.98, 0.90, 0.08))
	canvas.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * 0.68, rect.size.x, rect.size.y * 0.32), Color(0.0, 0.0, 0.0, 0.14))
	if not bool(meta.get("_no_rim", false)):
		canvas.draw_rect(rect, Color("b89656"), false, 1.4)
		canvas.draw_rect(rect.grow(-1.0), Color(0.10, 0.08, 0.05, 0.55), false, 0.8)


static func _tricolor_v(c: CanvasItem, r: Rect2, a: Color, b: Color, d: Color) -> void:
	var w3 := r.size.x / 3.0
	c.draw_rect(Rect2(r.position.x, r.position.y, w3, r.size.y), a)
	c.draw_rect(Rect2(r.position.x + w3, r.position.y, w3, r.size.y), b)
	c.draw_rect(Rect2(r.position.x + w3 * 2.0, r.position.y, r.size.x - w3 * 2.0, r.size.y), d)


static func _tricolor_h(c: CanvasItem, r: Rect2, a: Color, b: Color, d: Color) -> void:
	var h3 := r.size.y / 3.0
	c.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, h3), a)
	c.draw_rect(Rect2(r.position.x, r.position.y + h3, r.size.x, h3), b)
	c.draw_rect(Rect2(r.position.x, r.position.y + h3 * 2.0, r.size.x, r.size.y - h3 * 2.0), d)


static func _bicolor_h(c: CanvasItem, r: Rect2, a: Color, b: Color) -> void:
	var h2 := r.size.y * 0.5
	c.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, h2), a)
	c.draw_rect(Rect2(r.position.x, r.position.y + h2, r.size.x, r.size.y - h2), b)


static func _bicolor_v(c: CanvasItem, r: Rect2, a: Color, b: Color) -> void:
	var w2 := r.size.x * 0.5
	c.draw_rect(Rect2(r.position.x, r.position.y, w2, r.size.y), a)
	c.draw_rect(Rect2(r.position.x + w2, r.position.y, r.size.x - w2, r.size.y), b)


static func _nordic_cross(c: CanvasItem, r: Rect2, bg: Color, cross: Color, inner: Color) -> void:
	c.draw_rect(r, bg)
	var cx := r.position.x + r.size.x * 0.34
	var cy := r.position.y + r.size.y * 0.5
	var t := maxf(3.0, r.size.y * 0.22)
	c.draw_rect(Rect2(r.position.x, cy - t * 0.5, r.size.x, t), cross)
	c.draw_rect(Rect2(cx - t * 0.5, r.position.y, t, r.size.y), cross)
	if inner != cross:
		var it := maxf(1.5, t * 0.48)
		c.draw_rect(Rect2(r.position.x, cy - it * 0.5, r.size.x, it), inner)
		c.draw_rect(Rect2(cx - it * 0.5, r.position.y, it, r.size.y), inner)


static func _draw_usa(c: CanvasItem, r: Rect2) -> void:
	var stripes := 13
	var sh := r.size.y / float(stripes)
	for i in range(stripes):
		var col := Color("ad2d2a") if i % 2 == 0 else Color("efe7d2")
		c.draw_rect(Rect2(r.position.x, r.position.y + sh * i, r.size.x, sh + 0.5), col)
	var cw := r.size.x * 0.42
	var ch := sh * 7.0
	c.draw_rect(Rect2(r.position.x, r.position.y, cw, ch), Color("1e3561"))
	var star_col := Color("f5eedc")
	for row in range(3):
		for col_i in range(4):
			var sx := r.position.x + (float(col_i) + 0.65) * (cw / 4.3)
			var sy := r.position.y + (float(row) + 0.65) * (ch / 3.3)
			c.draw_circle(Vector2(sx, sy), maxf(1.0, r.size.y * 0.032), star_col)


static func _draw_gbr(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, Color("1d3567"))
	var tl := r.position
	var br := r.position + r.size
	var tr := Vector2(br.x, tl.y)
	var bl := Vector2(tl.x, br.y)
	var w_diag := maxf(3.0, r.size.y * 0.16)
	c.draw_line(tl, br, Color("f2ebd8"), w_diag)
	c.draw_line(bl, tr, Color("f2ebd8"), w_diag)
	c.draw_line(tl, br, Color("b52b28"), w_diag * 0.48)
	c.draw_line(bl, tr, Color("b52b28"), w_diag * 0.48)
	var cw := maxf(4.0, r.size.y * 0.26)
	var cx := r.position.x + r.size.x * 0.5
	var cy := r.position.y + r.size.y * 0.5
	c.draw_rect(Rect2(r.position.x, cy - cw * 0.5, r.size.x, cw), Color("f2ebd8"))
	c.draw_rect(Rect2(cx - cw * 0.5, r.position.y, cw, r.size.y), Color("f2ebd8"))
	c.draw_rect(Rect2(r.position.x, cy - cw * 0.3, r.size.x, cw * 0.6), Color("b52b28"))
	c.draw_rect(Rect2(cx - cw * 0.3, r.position.y, cw * 0.6, r.size.y), Color("b52b28"))


static func _draw_eic(c: CanvasItem, r: Rect2) -> void:
	_draw_usa(c, r)
	_draw_gbr(c, Rect2(r.position, Vector2(r.size.x * 0.44, r.size.y * 0.54)))


static func _draw_prussia(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, Color("efe8d6"))
	var band := maxf(2.0, r.size.y * 0.16)
	c.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, band), Color("181715"))
	c.draw_rect(Rect2(r.position.x, r.position.y + r.size.y - band, r.size.x, band), Color("181715"))
	var ctr := r.get_center()
	var s := r.size.y * 0.24
	c.draw_colored_polygon(PackedVector2Array([
		ctr + Vector2(0, -s * 0.8), ctr + Vector2(s * 0.9, -s * 0.2), ctr + Vector2(s * 0.35, s * 0.85),
		ctr + Vector2(-s * 0.35, s * 0.85), ctr + Vector2(-s * 0.9, -s * 0.2)
	]), Color("181715"))


static func _draw_qing(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, Color("e0ab2b"))
	# Stylized blue dragon arc + flaming red sun pearl
	var ctr := r.get_center()
	c.draw_arc(ctr + Vector2(r.size.x * 0.06, 0.0), r.size.y * 0.26, 0.4, 4.9, 14, Color("204775"), maxf(2.2, r.size.y * 0.11), true)
	c.draw_circle(ctr + Vector2(-r.size.x * 0.18, -r.size.y * 0.14), maxf(1.8, r.size.y * 0.09), Color("b82c26"))


static func _draw_japan(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, Color("f3ecda"))
	c.draw_circle(r.get_center(), r.size.y * 0.28, Color("b42828"))


static func _draw_brazil(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, Color("2a6938"))
	var ctr := r.get_center()
	var loz := PackedVector2Array([
		ctr + Vector2(0.0, -r.size.y * 0.36),
		ctr + Vector2(r.size.x * 0.36, 0.0),
		ctr + Vector2(0.0, r.size.y * 0.36),
		ctr + Vector2(-r.size.x * 0.36, 0.0),
	])
	c.draw_colored_polygon(loz, Color("e2b338"))
	c.draw_circle(ctr, r.size.y * 0.19, Color("1f3f7a"))


static func _draw_ottoman(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, Color("b22826"))
	var ctr := r.get_center() - Vector2(r.size.x * 0.05, 0.0)
	var rad := r.size.y * 0.25
	c.draw_circle(ctr, rad, Color("f2ebd8"))
	c.draw_circle(ctr + Vector2(rad * 0.28, 0.0), rad * 0.8, Color("b22826"))
	c.draw_circle(ctr + Vector2(rad * 0.95, 0.0), rad * 0.22, Color("f2ebd8"))


static func _draw_spain(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, Color("e0ad34"))
	var h4 := r.size.y * 0.25
	c.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, h4), Color("b22a26"))
	c.draw_rect(Rect2(r.position.x, r.position.y + r.size.y - h4, r.size.x, h4), Color("b22a26"))
	c.draw_circle(r.position + Vector2(r.size.x * 0.32, r.size.y * 0.5), r.size.y * 0.14, Color("992925"))


static func _draw_fallback(c: CanvasItem, cid: String, r: Rect2, meta: Dictionary) -> void:
	var h := hash(cid)
	var base := Color.from_hsv(fmod(float(h % 360) / 360.0, 1.0), 0.55, 0.62)
	var col_val = meta.get("color", null)
	if col_val is String and not String(col_val).is_empty():
		base = Color.from_string(String(col_val), base)
	elif col_val is Array and col_val.size() >= 3:
		base = Color(float(col_val[0]), float(col_val[1]), float(col_val[2]))
	var alt := Color("efe7d2") if (h % 3) != 2 else Color("e6b832")
	var dark := base.darkened(0.32)
	var accent := Color("d9aa38") if (h % 5) != 0 else Color("b42a26")
	match abs(h) % 6:
		0:
			_tricolor_h(c, r, base, alt, dark)
			c.draw_circle(r.get_center(), r.size.y * 0.15, accent)
			c.draw_arc(r.get_center(), r.size.y * 0.15, 0.0, TAU, 16, Color("1f1810"), 1.0, true)
		1:
			_bicolor_v(c, r, base, dark)
			var ctr := r.get_center()
			var rr := r.size.y * 0.22
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -rr), ctr + Vector2(rr, 0), ctr + Vector2(0, rr), ctr + Vector2(-rr, 0)]), alt)
			c.draw_circle(ctr, rr * 0.45, accent)
		2:
			_nordic_cross(c, r, base, alt, accent)
		3:
			c.draw_rect(r, base)
			var pts := PackedVector2Array([
				r.position + Vector2(0.0, r.size.y * 0.85),
				r.position + Vector2(r.size.x * 0.85, 0.0),
				r.position + Vector2(r.size.x, 0.0),
				r.position + Vector2(r.size.x, r.size.y * 0.15),
				r.position + Vector2(r.size.x * 0.15, r.size.y),
				r.position + Vector2(0.0, r.size.y),
			])
			c.draw_colored_polygon(pts, alt)
			c.draw_circle(r.position + Vector2(r.size.x * 0.22, r.size.y * 0.25), r.size.y * 0.12, accent)
		4:
			c.draw_rect(r, dark)
			var bw := minf(r.size.x, r.size.y) * 0.12
			c.draw_rect(r.grow(-bw), base)
			c.draw_circle(r.get_center(), r.size.y * 0.19, alt)
			c.draw_circle(r.get_center(), r.size.y * 0.11, accent)
		_:
			_bicolor_h(c, r, dark, base)
			var cw := r.size.x * 0.42
			var ch := r.size.y * 0.50
			c.draw_rect(Rect2(r.position, Vector2(cw, ch)), alt)
			_draw_star(c, r.position + Vector2(cw * 0.5, ch * 0.5), r.size.y * 0.16, dark, 5)


static func _draw_star(canvas: CanvasItem, center: Vector2, outer_r: float, col: Color, tips: int = 5, inner_ratio: float = 0.42) -> void:
	var pts := PackedVector2Array()
	var total := tips * 2
	for k in range(total):
		var ang := -PI * 0.5 + float(k) * (TAU / float(total))
		var rr := outer_r if k % 2 == 0 else outer_r * inner_ratio
		pts.append(center + Vector2(cos(ang), sin(ang)) * rr)
	canvas.draw_colored_polygon(pts, col)


static func _draw_regime_overlay(canvas: CanvasItem, rect: Rect2, meta: Dictionary) -> void:
	var laws = meta.get("laws", [])
	if not (laws is Array) or laws.is_empty():
		return
	if "council_republic" in laws:
		# Revolutionary crimson/gold star & cog crest in upper hoist
		var c := rect.position + Vector2(rect.size.x * 0.17, rect.size.y * 0.25)
		var r := clampf(rect.size.y * 0.16, 4.0, 12.0)
		canvas.draw_circle(c, r, Color("b42222"))
		canvas.draw_arc(c, r, 0.0, TAU, 18, Color("f0cb5a"), maxf(1.0, r * 0.22), true)
		_draw_star(canvas, c, r * 0.72, Color("f6d56b"), 5, 0.42)
	elif "theocracy" in laws:
		var c := rect.position + Vector2(rect.size.x * 0.16, rect.size.y * 0.25)
		var r := clampf(rect.size.y * 0.15, 3.5, 11.0)
		canvas.draw_circle(c, r, Color(0.14, 0.12, 0.16, 0.78))
		canvas.draw_line(c - Vector2(r * 0.55, 0.0), c + Vector2(r * 0.55, 0.0), Color("efd27b"), maxf(1.4, r * 0.24), true)
		canvas.draw_line(c - Vector2(0.0, r * 0.60), c + Vector2(0.0, r * 0.60), Color("efd27b"), maxf(1.4, r * 0.24), true)


class _FlagBakeCanvas extends Control:
	var flag_cid: String = ""
	var flag_meta: Dictionary = {}

	func _draw() -> void:
		if flag_cid == "":
			return
		var fscript = ResourceLoader.load("res://scripts/ui/flags.gd")
		if fscript != null:
			# 烘焙区域严格保持旗帜原生 3:2（156×104），四周只留波纹余量，
			# 不再把 1.5 的旗裁到 156×80(1.95) 而切掉美国旗上下条纹。
			fscript.draw_flag(self, flag_cid, Rect2(2.0, 10.0, 156.0, 104.0), flag_meta)


static func is_waving_supported() -> bool:
	return DisplayServer.get_name() != "headless"


static func _regime_sig(meta: Dictionary) -> String:
	var laws = meta.get("laws", [])
	if laws is Array:
		if "council_republic" in laws:
			return "cr"
		if "theocracy" in laws:
			return "th"
	return "std"


static func _wave_shader() -> Shader:
	return load("res://shaders/flag_wave.gdshader") as Shader


static func sync_waving_slot(host_root: Node, layer_ctrl: Control, slot_name: String, visible_now: bool, cid: String, rect: Rect2, meta: Dictionary, time_sec: float) -> void:
	if host_root == null or layer_ctrl == null:
		return
	var node_name := "_WavingFlag_" + slot_name
	var tr: TextureRect = layer_ctrl.get_node_or_null(node_name) as TextureRect
	if not visible_now or cid == "" or not is_waving_supported():
		if tr != null:
			tr.visible = false
		return
	if tr == null:
		tr = TextureRect.new()
		tr.name = node_name
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.z_index = 2
		var mat := ShaderMaterial.new()
		mat.shader = _wave_shader()
		mat.set_shader_parameter("wave_amp", 0.040)
		mat.set_shader_parameter("wave_freq", 6.4)
		mat.set_shader_parameter("wind_speed", 2.7)
		mat.set_shader_parameter("hoist_anchor", 0.05)
		tr.material = mat
		layer_ctrl.add_child(tr)
	# 把烘焙视口里 (2,10,156,104) 的旗面精确映射到目标旗框，旗面正好填满框架。
	var pad_y := rect.size.y * (10.0 / 104.0)
	var pad_x := rect.size.x * (2.0 / 156.0)
	tr.position = Vector2(rect.position.x - pad_x, rect.position.y - pad_y)
	tr.size = Vector2(rect.size.x + pad_x * 2.0, rect.size.y + pad_y * 2.0)
	tr.visible = true
	if tr.material is ShaderMaterial:
		(tr.material as ShaderMaterial).set_shader_parameter("time_sec", time_sec + float(slot_name.length()) * 0.7)

	var bake_key := "%s|%s" % [cid, _regime_sig(meta)]
	if str(tr.get_meta("bake_key", "")) == bake_key and tr.texture != null:
		return
	var pool_root := host_root.get_node_or_null("_FlagViewportPool")
	if pool_root == null:
		pool_root = Node.new()
		pool_root.name = "_FlagViewportPool"
		host_root.add_child(pool_root)
	var safe_key := "VP_" + bake_key.replace("|", "_")
	var vp: SubViewport = pool_root.get_node_or_null(safe_key) as SubViewport
	if vp == null:
		# Cap cached SubViewports cleanly to avoid unbounded growth across countries.
		# 驱逐时跳过仍被活槽（_WavingFlag_hud/dossier/drawer）引用的视口，
		# 否则屏幕上的旗帜会瞬间失效且 bake_key 元数据阻止重烘。
		while pool_root.get_child_count() >= 10:
			var victim: Node = null
			for c_v in pool_root.get_children():
				var vp_c := c_v as SubViewport
				if vp_c == null or not _texture_referenced(host_root, vp_c.get_texture()):
					victim = c_v
					break
			if victim == null:
				# 极端情况（全部缓存被引用，正常最多3个活槽）：退回最旧，并解除槽引用以便重烘。
				victim = pool_root.get_child(0)
				if victim is SubViewport:
					_release_slot_references(host_root, (victim as SubViewport).get_texture())
			pool_root.remove_child(victim)
			victim.queue_free()
		vp = SubViewport.new()
		vp.name = safe_key
		vp.size = Vector2i(160, 124)
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var canvas := _FlagBakeCanvas.new()
		canvas.custom_minimum_size = Vector2(160.0, 124.0)
		canvas.size = Vector2(160.0, 124.0)
		canvas.flag_cid = cid
		canvas.flag_meta = meta.duplicate(true)
		vp.add_child(canvas)
		pool_root.add_child(vp)
	tr.texture = vp.get_texture()
	tr.set_meta("bake_key", bake_key)


# 在节点树下查找是否仍有 TextureRect 直接持有该视口纹理（活槽引用检测）。
static func _texture_referenced(node: Node, tex: Texture2D) -> bool:
	if node == null or tex == null:
		return false
	if node is TextureRect and (node as TextureRect).texture == tex:
		return true
	for c in node.get_children():
		if _texture_referenced(c, tex):
			return true
	return false


# 解除节点树下所有持有该视口纹理的槽位引用（清空纹理与 bake_key，允许下次重烘）。
static func _release_slot_references(node: Node, tex: Texture2D) -> void:
	if node == null or tex == null:
		return
	if node is TextureRect:
		var tr := node as TextureRect
		if tr.texture == tex:
			tr.texture = null
			tr.set_meta("bake_key", "")
	for c in node.get_children():
		_release_slot_references(c, tex)


static func draw_waving_socket(canvas: CanvasItem, rect: Rect2) -> void:
	# Dark recessed velvet socket + gilded brass hoist pole behind live GPU waving flag
	canvas.draw_rect(rect.grow(1.5), Color(0.05, 0.07, 0.08, 0.90))
	canvas.draw_rect(rect.grow(1.5), Color(0.72, 0.58, 0.34, 0.55), false, 1.0)
	canvas.draw_line(Vector2(rect.position.x - 1.5, rect.position.y - 3.0), Vector2(rect.position.x - 1.5, rect.end.y + 3.0), Color("d4b26a"), 2.0, true)
	canvas.draw_circle(Vector2(rect.position.x - 1.5, rect.position.y - 3.5), 2.3, Color("f0d48a"))
