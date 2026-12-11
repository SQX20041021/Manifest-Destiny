extends RefCounted
## Authentic Victoria 3 visual tokens, typography, StyleBox factories, and native Godot Theme builder.
## Directly calibrated against official Victoria 3 (1.7-1.9) UI architecture:
## burgundy arched headers, deep emerald-slate panels, borderless flat table rows with subtle hairlines,
## restrained antique brass filigree, amber-gold concept links, and cyan entity jump links.

const UITheme = preload("res://scripts/ui/theme.gd")
const GradientStyleBox = preload("res://scripts/interface/core/gradient_style_box.gd")

# ── Core Victoria 3 Palette ──────────────────────────────────────────
const BURGUNDY_HEADER := Color("#3d1822")
const BURGUNDY_HEADER_DARK := Color("#2a1017")
const BURGUNDY_ACCENT := Color("#5a2433")

const SLATE_CANVAS := Color("#121c1f")
const SLATE_BODY := Color(0.086, 0.133, 0.145, 0.96)       # #162225 @ 96%
const SLATE_SURFACE := Color(0.110, 0.169, 0.180, 0.95)    # #1c2b2e @ 95%
const SLATE_ELEVATED := Color(0.137, 0.208, 0.220, 0.96)   # #233538 @ 96%
const ROW_EVEN := Color(0.102, 0.157, 0.169, 0.72)
const ROW_ODD := Color(0.122, 0.184, 0.196, 0.78)
const ROW_HOVER := Color(0.185, 0.272, 0.285, 0.94)
const ROW_SELECTED := Color(0.212, 0.278, 0.267, 0.95)

const HAIRLINE := Color(0.220, 0.310, 0.325, 0.55)         # subtle teal divider (NOT bright gold!)
const HAIRLINE_SOFT := Color(0.85, 0.92, 0.90, 0.08)

const BRASS_FRAME := Color("#9e8453")                      # outer window trim & active tab accent
const BRASS_BRIGHT := Color("#e6cb8c")                     # active highlight & active medallion
const BRASS_DIM := Color(0.62, 0.518, 0.325, 0.45)

const TOOLTIP_BG := Color(0.078, 0.098, 0.106, 0.97)       # #14191b @ 97% (exact V3 tooltip surface)
const TOOLTIP_HEADER_BG := Color(0.118, 0.067, 0.082, 0.98)
const TOOLTIP_BORDER := Color("#9e8453")

const TEXT_TITLE := Color("#f5edd8")
const TEXT_BODY := Color("#dfd9ca")
const TEXT_MUTED := Color("#9aa7a2")
const TEXT_DIM := Color("#6e7c78")

const CONCEPT_GOLD := Color("#e8c474")                     # clickable/hoverable game concept
const ENTITY_CYAN := Color("#7ec6e0")                      # clickable entity navigation jump
const GREEN := Color("#7bc883")
const RED := Color("#e07868")
const AMBER := Color("#e5b961")
const BLUE := Color("#7ec0d2")

const PRIMARY_BTN_BG := Color("#27564d")
const PRIMARY_BTN_HOVER := Color("#316c60")
const PRIMARY_BTN_PRESS := Color("#1e443d")
const SECONDARY_BTN_BG := Color("#1e2d31")
const SECONDARY_BTN_HOVER := Color("#293d42")
const SECONDARY_BTN_PRESS := Color("#172326")
const DANGER_BTN_BG := Color("#5d2424")
const DANGER_BTN_HOVER := Color("#752e2e")
const PARCHMENT_BG := Color("#ebe1cb")
const PARCHMENT_INK := Color("#292017")

const CHIP_BG := Color(0.068, 0.106, 0.118, 0.88)
const CHIP_HOVER := Color(0.115, 0.175, 0.192, 0.96)
const CHIP_BORDER := Color(0.32, 0.42, 0.42, 0.45)
const DIVIDER_BRASS := Color(0.62, 0.518, 0.325, 0.42)

const ICON_GOLD := Color("#e8ca86")
const ICON_IVORY := Color("#efe3c4")
const ICON_COPPER := Color("#e0ad66")
const ICON_MARITIME := Color("#8ec8dc")
const ICON_CRIMSON := Color("#e48c78")
const ICON_EMERALD := Color("#88d098")

const ICON_TINTS := {
	"crown": ICON_GOLD, "coin": ICON_GOLD, "treasury": ICON_GOLD, "bank": ICON_GOLD,
	"scales": ICON_GOLD, "law": ICON_GOLD, "laurel": ICON_GOLD, "trophy": ICON_GOLD,
	"medal": ICON_GOLD, "diploma": ICON_GOLD, "compass": ICON_GOLD, "congress": ICON_GOLD,
	"liberty": ICON_GOLD, "clockwork": ICON_GOLD, "gear": ICON_GOLD, "quill": ICON_GOLD,
	"politics": ICON_GOLD, "budget": ICON_GOLD, "market": ICON_GOLD, "overview": ICON_GOLD,
	"economy": ICON_GOLD, "tax": ICON_GOLD, "gavel": ICON_GOLD, "parliament": ICON_GOLD,
	"scroll": ICON_IVORY, "book": ICON_IVORY, "newspaper": ICON_IVORY, "people": ICON_IVORY,
	"flag": ICON_IVORY, "farm": ICON_IVORY, "wheat": ICON_IVORY, "population": ICON_IVORY,
	"technology": ICON_IVORY, "tech": ICON_IVORY, "journal": ICON_IVORY,
	"factory": ICON_COPPER, "hammer": ICON_COPPER, "anvil": ICON_COPPER, "mine": ICON_COPPER,
	"rail": ICON_COPPER, "banknote": ICON_EMERALD, "tree": ICON_EMERALD, "construction": ICON_COPPER,
	"ship": ICON_MARITIME, "sail_ship": ICON_MARITIME, "anchor": ICON_MARITIME,
	"globe": ICON_MARITIME, "spyglass": ICON_GOLD, "diplomacy": ICON_MARITIME,
	"navy": ICON_MARITIME, "trade": ICON_GOLD, "map": ICON_GOLD,
	"sword": ICON_CRIMSON, "swords": ICON_CRIMSON, "cannon": ICON_CRIMSON,
	"shield": ICON_CRIMSON, "wax_seal": ICON_CRIMSON, "decree": ICON_EMERALD,
	"seal": ICON_CRIMSON, "alert": ICON_GOLD, "warning": ICON_CRIMSON,
	"lock": ICON_GOLD, "military": ICON_CRIMSON, "war": ICON_CRIMSON, "defense": ICON_MARITIME,
}

# ── Typography Scale ─────────────────────────────────────────────────
const FONT_TITLE := 19
const FONT_SUBTITLE := 12
const FONT_SECTION := 14
const FONT_BODY := 13
const FONT_SMALL := 11
const FONT_MICRO := 10

# ── Gradient Depth (global satin-dome strength for GradientStyleBox) ──
## Lift of the top edge above the base color. 0 = flat fill.
const GRAD_SHEEN := 0.15
## Sink of the bottom edge below the base color. 0 = flat fill.
const GRAD_DEEPEN := 0.16
## Alpha of the 1px specular line under the top border.
const GRAD_GLEAM := 0.26
## Alpha of the recessed shadow band along the bottom edge.
const GRAD_SHADE := 0.26

# ── Material grain strengths (procedural texture layered over the gradient) ──
## Victoria 3's surface quality comes from real materials (lacquered wood, cloth, stone)
## rather than flat colour. These control how strongly each grain reads.
const GRAIN_PANEL := 0.050      # cloth weave on large panels
const GRAIN_HEADER := 0.045     # cloth weave on burgundy headers
const GRAIN_BUTTON := 0.046     # brushed metal on buttons
const GRAIN_ROW := 0.052        # stone speckle on table rows
const GRAIN_CARD := 0.044       # paper fibre on cards

var legacy_theme: UITheme
var godot_theme: Theme


func _init(p_legacy_theme: UITheme = null) -> void:
	legacy_theme = p_legacy_theme if p_legacy_theme != null else UITheme.new()
	godot_theme = _build_theme()


func font(kind: String = "body") -> Font:
	return legacy_theme.font(kind)


func icon_texture(kind: String) -> Texture2D:
	return legacy_theme.icon_texture(kind)


func good_texture(gid: String) -> Texture2D:
	return legacy_theme.good_texture(gid)


static var _company_tex_cache: Dictionary = {}


func company_texture(company_id: String) -> Texture2D:
	if company_id == "":
		return icon_texture("company")
	if _company_tex_cache.has(company_id):
		var cached: Variant = _company_tex_cache[company_id]
		return cached as Texture2D if cached != null else icon_texture("company")
	var path := "res://assets/ui/companies/%s.png" % company_id
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_company_tex_cache[company_id] = tex
	return tex if tex != null else icon_texture("company")


func building_texture(bid: String, group: String = "") -> Texture2D:
	return legacy_theme.building_texture(bid, group)


func ui_texture(key: String) -> Texture2D:
	return legacy_theme.get_tex(key)


static func tint_for_icon(kind: String) -> Color:
	var raw: Variant = ICON_TINTS.get(kind, ICON_GOLD)
	return raw if raw is Color else ICON_GOLD


static func make_tinted_icon(
	vtheme,
	icon_key: String,
	sz: float = 16.0,
	override_tint: Color = Color(-1.0, 0.0, 0.0, 0.0)
) -> TextureRect:
	var tr := TextureRect.new()
	if vtheme != null and icon_key != "":
		tr.texture = vtheme.icon_texture(icon_key)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.modulate = override_tint if override_tint.r >= 0.0 else tint_for_icon(icon_key)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func money(value: float, signed: bool = false) -> String:
	return UITheme.money(value, signed)


static func pop_str(pop_m: float) -> String:
	if pop_m >= 1.0:
		return "%.2fM" % pop_m
	return "%.0fK" % (pop_m * 1000.0)


static func country_gdp_pounds(sim, cid: String) -> float:
	if sim == null:
		return 0.0
	if cid == str(sim.player):
		return float(sim.gdp)
	var raw: float = float(sim.country_gdp(cid)) if sim.has_method("country_gdp") else float(sim.countries.get(cid, {}).get("gdp", 0.0))
	return raw * 1000000.0 if (raw > 0.0 and raw < 50000.0) else raw


static func country_lit_pct(sim, cid: String) -> float:
	if sim == null:
		return 0.0
	if cid == str(sim.player):
		return float(sim.literacy)
	var raw: float = float(sim.countries.get(cid, {}).get("literacy", 0.25))
	return raw * 100.0 if raw <= 1.01 else raw


static func signed_num(value: float, decimals: int = 0) -> String:
	if decimals <= 0:
		return "%+d" % int(round(value))
	return ("%+." + str(decimals) + "f") % value


static func make_vsep(h: float = 18.0, col: Color = DIVIDER_BRASS) -> ColorRect:
	var sep := ColorRect.new()
	sep.color = col
	sep.custom_minimum_size = Vector2(1.0, h)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sep


static func flat_box(
	bg: Color,
	border_col: Color = Color(0, 0, 0, 0),
	border_w: int = 0,
	radius: int = 4,
	pad_h: int = 8,
	pad_v: int = 6
) -> StyleBox:
	var sb := GradientStyleBox.new()
	sb.bg_color = bg
	if border_w > 0 and border_col.a > 0.001:
		sb.border_color = border_col
		sb.set_border_width_all(border_w)
	if radius > 0:
		sb.set_corner_radius_all(radius)
	sb.set_margins(float(pad_h), float(pad_v))
	# Fully transparent boxes (ghost buttons) stay truly flat — nothing to shade.
	if bg.a > 0.01:
		sb.sheen = GRAD_SHEEN
		sb.deepen = GRAD_DEEPEN
		sb.top_gleam = GRAD_GLEAM * minf(1.0, bg.a * 1.4)
		sb.bottom_shade = GRAD_SHADE * minf(1.0, bg.a * 1.4)
		# Buttons and medallions read as brushed metal; everything else as cloth.
		if radius >= 20:
			sb.grain = GradientStyleBox.Grain.BRUSHED
			sb.grain_strength = GRAIN_BUTTON
		else:
			sb.grain = GradientStyleBox.Grain.CLOTH
			sb.grain_strength = GRAIN_PANEL
	else:
		sb.sheen = 0.0
		sb.deepen = 0.0
		sb.top_gleam = 0.0
		sb.bottom_shade = 0.0
	return sb


static func drawer_panel_style() -> StyleBox:
	var sb := GradientStyleBox.new()
	sb.bg_color = SLATE_BODY
	sb.border_color = BRASS_FRAME
	sb.border_width_left = 1
	sb.border_width_right = 2
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_right = 6
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(3.0, 2.0)
	sb.set_margins(0.0, 0.0)
	# Large surfaces: gentle dome so text areas stay evenly readable.
	sb.sheen = 0.09
	sb.deepen = 0.10
	sb.top_gleam = GRAD_GLEAM * 0.7
	sb.bottom_shade = GRAD_SHADE * 0.6
	sb.grain = GradientStyleBox.Grain.CLOTH
	sb.grain_strength = GRAIN_PANEL * 0.8
	sb.double_border = true
	return sb


static func burgundy_header_style() -> StyleBox:
	var sb := GradientStyleBox.new()
	sb.bg_color = BURGUNDY_HEADER
	sb.border_color = BRASS_FRAME
	sb.border_width_bottom = 2
	sb.border_width_top = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.set_margins(12.0, 8.0)
	# Velvet claret dome: stronger lift, deeper base.
	sb.sheen = 0.20
	sb.deepen = 0.26
	sb.top_gleam = GRAD_GLEAM * 1.4
	sb.bottom_shade = GRAD_SHADE * 1.3
	sb.double_border = true
	# Velvet weave + brass corner brackets, the signature Victoria 3 header treatment.
	sb.grain = GradientStyleBox.Grain.CLOTH
	sb.grain_strength = GRAIN_HEADER
	sb.corner_ornament = true
	sb.ornament_color = Color(BRASS_BRIGHT.r, BRASS_BRIGHT.g, BRASS_BRIGHT.b, 0.62)
	sb.ornament_size = 10.0
	return sb


static func tooltip_card_style(locked: bool = false) -> StyleBox:
	var sb := GradientStyleBox.new()
	sb.bg_color = TOOLTIP_BG
	sb.border_color = BRASS_BRIGHT if locked else TOOLTIP_BORDER
	sb.set_border_width_all(2 if locked else 1)
	sb.set_corner_radius_all(5)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.70)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(2.0, 4.0)
	sb.set_margins(11.0, 9.0)
	sb.sheen = 0.12
	sb.deepen = 0.12
	sb.top_gleam = GRAD_GLEAM
	sb.bottom_shade = GRAD_SHADE
	sb.double_border = locked
	sb.grain = GradientStyleBox.Grain.PAPER
	sb.grain_strength = GRAIN_CARD
	return sb


func tex_box(
	key: String,
	m_l: float,
	m_t: float,
	m_r: float,
	m_b: float,
	pad_h: float,
	pad_v: float,
	modulate: Color = Color.WHITE,
	draw_center: bool = true,
	fallback_bg: Color = SLATE_SURFACE
) -> StyleBox:
	var tex: Texture2D = ui_texture(key)
	if tex == null:
		return flat_box(fallback_bg, HAIRLINE, 1, 4, int(pad_h), int(pad_v))
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = m_l
	sb.texture_margin_top = m_t
	sb.texture_margin_right = m_r
	sb.texture_margin_bottom = m_b
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.modulate_color = modulate
	sb.draw_center = draw_center
	return sb


func drawer_shell_style() -> StyleBox:
	return tex_box("panel_frame_dark", 24.0, 24.0, 24.0, 24.0, 5.0, 5.0, Color(0.78, 0.90, 0.92, 0.985), true, SLATE_BODY)


func card_style(elevated: bool = false, selected: bool = false) -> StyleBox:
	var key: String = "entry_bg" if (elevated or selected) else "entry_bg_dark"
	var mod := Color(1.10, 1.01, 0.82, 1.0) if selected else (Color(0.86, 0.95, 0.96, 0.96) if elevated else Color(0.80, 0.90, 0.92, 0.95))
	return tex_box(key, 9.0, 9.0, 9.0, 9.0, 10.0, 7.0, mod, true, SLATE_ELEVATED if elevated else SLATE_SURFACE)


func parchment_style(pad_h: float = 22.0, pad_v: float = 14.0) -> StyleBox:
	return tex_box("paper_card", 20.0, 20.0, 20.0, 20.0, pad_h, pad_v, Color(1.0, 0.99, 0.96, 0.99), true, PARCHMENT_BG)


func tooltip_style(locked: bool = false) -> StyleBox:
	var mod := Color(1.02, 0.98, 0.88, 0.99) if locked else Color(0.76, 0.86, 0.88, 0.98)
	var sb: StyleBox = tex_box("panel_frame_dark", 18.0, 18.0, 18.0, 18.0, 14.0, 12.0, mod, true, TOOLTIP_BG)
	if sb is StyleBoxTexture:
		(sb as StyleBoxTexture).content_margin_bottom = 14.0
	return sb


func medallion_style(hovered: bool = false, active: bool = false) -> StyleBox:
	var key: String = "round_button_wood_hover" if (hovered or active) else "round_button_wood"
	var mod := Color(1.14, 1.04, 0.86, 1.0) if active else (Color(1.08, 1.06, 0.98, 1.0) if hovered else Color.WHITE)
	return tex_box(key, 0.0, 0.0, 0.0, 0.0, 4.0, 4.0, mod, true, Color(0.11, 0.17, 0.18, 0.95))


func close_medallion_style(hovered: bool = false) -> StyleBox:
	var mod := Color(1.16, 1.10, 1.02, 1.0) if hovered else Color.WHITE
	return tex_box("close_button", 0.0, 0.0, 0.0, 0.0, 2.0, 2.0, mod, true, BURGUNDY_HEADER)


func tab_textured_style(active: bool) -> StyleBox:
	if active:
		return tex_box("button_active", 13.0, 12.0, 13.0, 12.0, 12.0, 5.0, Color(1.08, 1.04, 0.94, 1.0), true, SLATE_ELEVATED)
	return tex_box("entry_bg_dark", 10.0, 10.0, 10.0, 10.0, 12.0, 5.0, Color(0.74, 0.84, 0.86, 0.90), true, Color(0.095, 0.145, 0.157, 0.88))


static func flat_row_style(odd: bool = false, selected: bool = false) -> StyleBox:
	var sb := GradientStyleBox.new()
	sb.bg_color = ROW_SELECTED if selected else (ROW_ODD if odd else ROW_EVEN)
	sb.border_color = BRASS_BRIGHT if selected else Color(0.42, 0.48, 0.44, 0.24)
	sb.border_width_bottom = 1
	sb.border_width_top = 1 if selected else 0
	sb.border_width_left = 3 if selected else 0
	sb.set_margins(10.0, 5.0)
	sb.sheen = GRAD_SHEEN + (0.06 if selected else 0.0)
	sb.deepen = GRAD_DEEPEN
	sb.top_gleam = GRAD_GLEAM * (1.5 if selected else 1.0)
	sb.bottom_shade = GRAD_SHADE
	sb.grain = GradientStyleBox.Grain.STONE
	sb.grain_strength = GRAIN_ROW
	return sb


static func tab_pill_style(active: bool) -> StyleBox:
	var sb := GradientStyleBox.new()
	if active:
		sb.bg_color = Color(0.20, 0.17, 0.11, 0.96)
		sb.border_color = BRASS_BRIGHT
		sb.border_width_top = 2
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.sheen = GRAD_SHEEN + 0.08
	else:
		sb.bg_color = Color(0.095, 0.145, 0.157, 0.85)
		sb.border_color = HAIRLINE
		sb.border_width_bottom = 1
		sb.sheen = GRAD_SHEEN
	sb.deepen = GRAD_DEEPEN
	sb.top_gleam = GRAD_GLEAM
	sb.bottom_shade = GRAD_SHADE
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.set_margins(12.0, 6.0)
	return sb


static func round_button_style(bg: Color, border_col: Color, border_w: int = 1) -> StyleBox:
	var sb := GradientStyleBox.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(24)
	sb.set_margins(4.0, 4.0)
	# Circular medallions read as domed metal: stronger dome, softer shade.
	sb.sheen = GRAD_SHEEN + 0.06
	sb.deepen = GRAD_DEEPEN + 0.04
	sb.top_gleam = GRAD_GLEAM * 1.2
	sb.bottom_shade = GRAD_SHADE * 0.8
	sb.grain = GradientStyleBox.Grain.BRUSHED
	sb.grain_strength = GRAIN_BUTTON
	return sb


func _build_theme() -> Theme:
	var th := Theme.new()
	var body_f: Font = font("body")
	var disp_f: Font = font("display")
	th.default_font = body_f
	th.default_font_size = FONT_BODY

	# Label defaults
	th.set_color("font_color", "Label", TEXT_BODY)
	th.set_font("font", "Label", body_f)
	th.set_font_size("font_size", "Label", FONT_BODY)

	# RichTextLabel defaults
	th.set_color("default_color", "RichTextLabel", TEXT_BODY)
	th.set_font("normal_font", "RichTextLabel", body_f)
	th.set_font("bold_font", "RichTextLabel", disp_f)
	th.set_font_size("normal_font_size", "RichTextLabel", FONT_BODY)
	th.set_font_size("bold_font_size", "RichTextLabel", FONT_BODY)

	# Textured PanelContainer default
	th.set_stylebox("panel", "PanelContainer", tex_box("entry_bg_dark", 9.0, 9.0, 9.0, 9.0, 8.0, 8.0, Color(0.80, 0.90, 0.92, 0.96), true, SLATE_SURFACE))

	# Secondary Button (beveled slate-teal plate with brass trim)
	th.set_font("font", "Button", body_f)
	th.set_font_size("font_size", "Button", FONT_BODY)
	th.set_color("font_color", "Button", TEXT_BODY)
	th.set_color("font_hover_color", "Button", TEXT_TITLE)
	th.set_color("font_pressed_color", "Button", BRASS_BRIGHT)
	th.set_color("font_disabled_color", "Button", TEXT_DIM)
	th.set_stylebox("normal", "Button", tex_box("button_secondary", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(0.94, 0.98, 0.98, 0.98), true, SECONDARY_BTN_BG))
	th.set_stylebox("hover", "Button", tex_box("button_secondary_hover", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.06, 1.04, 0.98, 1.0), true, SECONDARY_BTN_HOVER))
	th.set_stylebox("pressed", "Button", tex_box("button_pressed", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color.WHITE, true, SECONDARY_BTN_PRESS))
	th.set_stylebox("focus", "Button", tex_box("button_secondary_hover", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.08, 1.06, 0.98, 1.0), true, SECONDARY_BTN_HOVER))
	th.set_stylebox("disabled", "Button", tex_box("button_disabled", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(0.80, 0.84, 0.85, 0.65), true, Color(0.11, 0.15, 0.16, 0.55)))

	# CompactPillButton / CompactPillActive (crisp beveled flat pills for micro <26px tabs & narrow tool chips)
	th.set_type_variation("CompactPillButton", "Button")
	th.set_color("font_color", "CompactPillButton", TEXT_MUTED)
	th.set_color("font_hover_color", "CompactPillButton", TEXT_TITLE)
	th.set_stylebox("normal", "CompactPillButton", flat_box(Color(0.105, 0.165, 0.175, 0.94), BRASS_DIM, 1, 3, 6, 2))
	th.set_stylebox("hover", "CompactPillButton", flat_box(Color(0.16, 0.25, 0.27, 0.98), BRASS_FRAME, 1, 3, 6, 2))
	th.set_stylebox("pressed", "CompactPillButton", flat_box(Color(0.085, 0.135, 0.145, 0.98), BRASS_BRIGHT, 1, 3, 6, 2))
	th.set_stylebox("focus", "CompactPillButton", flat_box(Color(0.14, 0.22, 0.24, 0.96), BRASS_FRAME, 1, 3, 6, 2))
	th.set_stylebox("disabled", "CompactPillButton", flat_box(Color(0.09, 0.12, 0.13, 0.55), HAIRLINE_SOFT, 1, 3, 6, 2))

	th.set_type_variation("CompactPillActive", "Button")
	th.set_color("font_color", "CompactPillActive", Color("#fff4d4"))
	th.set_color("font_hover_color", "CompactPillActive", Color.WHITE)
	th.set_color("font_outline_color", "CompactPillActive", Color(0.02, 0.03, 0.04, 0.58))
	th.set_constant("outline_size", "CompactPillActive", 1)
	th.set_stylebox("normal", "CompactPillActive", flat_box(Color(0.24, 0.20, 0.12, 0.98), BRASS_BRIGHT, 1, 3, 6, 2))
	th.set_stylebox("hover", "CompactPillActive", flat_box(Color(0.29, 0.24, 0.14, 1.0), Color("#fff0b8"), 1, 3, 6, 2))
	th.set_stylebox("pressed", "CompactPillActive", flat_box(Color(0.19, 0.16, 0.10, 0.98), BRASS_BRIGHT, 1, 3, 6, 2))
	th.set_stylebox("focus", "CompactPillActive", flat_box(Color(0.27, 0.22, 0.13, 0.98), BRASS_BRIGHT, 1, 3, 6, 2))

	# PrimaryButton variant (sculpted gold-scroll hero CTA; keep height >= 34px via min_size)
	th.set_type_variation("PrimaryButton", "Button")
	th.set_color("font_color", "PrimaryButton", TEXT_TITLE)
	th.set_color("font_hover_color", "PrimaryButton", Color.WHITE)
	th.set_color("font_outline_color", "PrimaryButton", Color(0.02, 0.03, 0.04, 0.58))
	th.set_constant("outline_size", "PrimaryButton", 1)
	th.set_stylebox("normal", "PrimaryButton", tex_box("button_primary", 24.0, 16.0, 24.0, 16.0, 18.0, 7.0, Color.WHITE, true, PRIMARY_BTN_BG))
	th.set_stylebox("hover", "PrimaryButton", tex_box("button_primary_hover", 24.0, 16.0, 24.0, 16.0, 18.0, 7.0, Color(1.06, 1.04, 0.98, 1.0), true, PRIMARY_BTN_HOVER))
	th.set_stylebox("pressed", "PrimaryButton", tex_box("button_pressed", 13.0, 12.0, 13.0, 12.0, 16.0, 6.0, Color.WHITE, true, PRIMARY_BTN_PRESS))
	th.set_stylebox("focus", "PrimaryButton", tex_box("button_primary_hover", 24.0, 16.0, 24.0, 16.0, 18.0, 7.0, Color(1.06, 1.04, 0.98, 1.0), true, PRIMARY_BTN_HOVER))
	th.set_stylebox("disabled", "PrimaryButton", tex_box("button_disabled", 13.0, 12.0, 13.0, 12.0, 16.0, 6.0, Color(0.80, 0.84, 0.85, 0.65), true, Color(0.14, 0.21, 0.20, 0.55)))

	# TimberButton variant (green timber-plate button with warm brass molding)
	th.set_type_variation("TimberButton", "Button")
	th.set_color("font_color", "TimberButton", TEXT_TITLE)
	th.set_color("font_hover_color", "TimberButton", Color.WHITE)
	th.set_color("font_outline_color", "TimberButton", Color(0.02, 0.03, 0.04, 0.58))
	th.set_constant("outline_size", "TimberButton", 1)
	th.set_stylebox("normal", "TimberButton", tex_box("button_normal", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color.WHITE, true, PRIMARY_BTN_BG))
	th.set_stylebox("hover", "TimberButton", tex_box("button_hover", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.06, 1.04, 0.98, 1.0), true, PRIMARY_BTN_HOVER))
	th.set_stylebox("pressed", "TimberButton", tex_box("button_pressed", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color.WHITE, true, PRIMARY_BTN_PRESS))
	th.set_stylebox("focus", "TimberButton", tex_box("button_hover", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.06, 1.04, 0.98, 1.0), true, PRIMARY_BTN_HOVER))

	# ActiveButton variant (lit amber-brass plate for selected tabs / active toggles)
	th.set_type_variation("ActiveButton", "Button")
	th.set_color("font_color", "ActiveButton", Color("#fff4d4"))
	th.set_color("font_hover_color", "ActiveButton", Color.WHITE)
	th.set_color("font_outline_color", "ActiveButton", Color(0.02, 0.03, 0.04, 0.58))
	th.set_constant("outline_size", "ActiveButton", 1)
	th.set_stylebox("normal", "ActiveButton", tex_box("button_active", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.08, 1.04, 0.94, 1.0), true, SLATE_ELEVATED))
	th.set_stylebox("hover", "ActiveButton", tex_box("button_active", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.16, 1.12, 1.02, 1.0), true, SLATE_ELEVATED))
	th.set_stylebox("pressed", "ActiveButton", tex_box("button_pressed", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color.WHITE, true, PRIMARY_BTN_PRESS))
	th.set_stylebox("focus", "ActiveButton", tex_box("button_active", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.14, 1.10, 0.98, 1.0), true, SLATE_ELEVATED))

	# DangerButton variant (deep crimson timber plate)
	th.set_type_variation("DangerButton", "Button")
	th.set_color("font_color", "DangerButton", TEXT_TITLE)
	th.set_color("font_outline_color", "DangerButton", Color(0.02, 0.03, 0.04, 0.58))
	th.set_constant("outline_size", "DangerButton", 1)
	th.set_stylebox("normal", "DangerButton", tex_box("button_normal", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.24, 0.48, 0.44, 1.0), true, DANGER_BTN_BG))
	th.set_stylebox("hover", "DangerButton", tex_box("button_hover", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.38, 0.56, 0.50, 1.0), true, DANGER_BTN_HOVER))
	th.set_stylebox("pressed", "DangerButton", tex_box("button_pressed", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.10, 0.40, 0.36, 1.0), true, Color("#471b1b")))
	th.set_stylebox("focus", "DangerButton", tex_box("button_hover", 13.0, 12.0, 13.0, 12.0, 10.0, 4.0, Color(1.32, 0.52, 0.48, 1.0), true, DANGER_BTN_HOVER))

	# GhostButton variant (borderless flat row / link button)
	th.set_type_variation("GhostButton", "Button")
	th.set_stylebox("normal", "GhostButton", flat_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 6, 4))
	th.set_stylebox("hover", "GhostButton", flat_box(ROW_HOVER, BRASS_DIM, 1, 3, 6, 4))
	th.set_stylebox("pressed", "GhostButton", flat_box(ROW_SELECTED, BRASS_FRAME, 1, 3, 6, 4))
	th.set_stylebox("focus", "GhostButton", flat_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 6, 4))

	# RoundNavButton variant (circular wood & brass medallion)
	th.set_type_variation("RoundNavButton", "Button")
	th.set_color("font_color", "RoundNavButton", TEXT_TITLE)
	th.set_color("font_hover_color", "RoundNavButton", Color("#fff6d4"))
	th.set_color("font_outline_color", "RoundNavButton", Color(0.02, 0.03, 0.04, 0.58))
	th.set_constant("outline_size", "RoundNavButton", 1)
	th.set_stylebox("normal", "RoundNavButton", medallion_style(false, false))
	th.set_stylebox("hover", "RoundNavButton", medallion_style(true, false))
	th.set_stylebox("pressed", "RoundNavButton", medallion_style(true, true))
	th.set_stylebox("focus", "RoundNavButton", medallion_style(true, false))
	th.set_stylebox("disabled", "RoundNavButton", tex_box("round_button_wood", 0.0, 0.0, 0.0, 0.0, 4.0, 4.0, Color(0.55, 0.58, 0.58, 0.45), true, Color(0.10, 0.13, 0.14, 0.50)))

	# CloseMedallionButton variant (sculpted crimson-wax & gold circular close button)
	th.set_type_variation("CloseMedallionButton", "Button")
	th.set_color("font_color", "CloseMedallionButton", TEXT_TITLE)
	th.set_stylebox("normal", "CloseMedallionButton", close_medallion_style(false))
	th.set_stylebox("hover", "CloseMedallionButton", close_medallion_style(true))
	th.set_stylebox("pressed", "CloseMedallionButton", tex_box("close_button", 0.0, 0.0, 0.0, 0.0, 2.0, 2.0, Color(0.86, 0.80, 0.74, 1.0), true, BURGUNDY_HEADER))
	th.set_stylebox("focus", "CloseMedallionButton", close_medallion_style(true))

	# LineEdit (recessed dark inset box)
	th.set_font("font", "LineEdit", body_f)
	th.set_font_size("font_size", "LineEdit", FONT_BODY)
	th.set_color("font_color", "LineEdit", TEXT_TITLE)
	th.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	th.set_color("caret_color", "LineEdit", BRASS_BRIGHT)
	th.set_color("selection_color", "LineEdit", Color(0.62, 0.52, 0.33, 0.40))
	th.set_stylebox("normal", "LineEdit", tex_box("entry_bg_dark", 8.0, 6.0, 8.0, 6.0, 8.0, 4.0, Color(0.62, 0.70, 0.72, 0.98), true, Color("#0f1719")))
	th.set_stylebox("focus", "LineEdit", tex_box("entry_bg", 8.0, 6.0, 8.0, 6.0, 8.0, 4.0, Color(0.95, 0.90, 0.75, 1.0), true, Color("#121c1f")))

	# ProgressBar — recessed track + satin emerald fill
	var pb_bg := GradientStyleBox.new()
	pb_bg.bg_color = Color("#0c1315")
	pb_bg.border_color = BRASS_DIM
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(3)
	pb_bg.set_margins(0.0, 0.0)
	pb_bg.sheen = 0.0
	pb_bg.deepen = 0.22
	pb_bg.top_gleam = 0.0
	pb_bg.bottom_shade = 0.0
	th.set_stylebox("background", "ProgressBar", pb_bg)

	var pb_fill := GradientStyleBox.new()
	pb_fill.bg_color = Color("#4c987e")
	pb_fill.set_corner_radius_all(2)
	pb_fill.set_margins(0.0, 0.0)
	pb_fill.sheen = 0.30
	pb_fill.deepen = 0.24
	pb_fill.top_gleam = 0.42
	pb_fill.bottom_shade = 0.28
	th.set_stylebox("fill", "ProgressBar", pb_fill)

	# Sleek brass VScrollBar & HScrollBar
	var scroll_track := flat_box(Color(0.05, 0.08, 0.09, 0.72), HAIRLINE_SOFT, 1, 3, 2, 2)
	var scroll_grab := flat_box(Color(0.62, 0.518, 0.325, 0.72), BRASS_FRAME, 1, 3, 3, 3)
	var scroll_grab_h := flat_box(Color(0.88, 0.75, 0.46, 0.94), BRASS_BRIGHT, 1, 3, 3, 3)
	for sb_type in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", sb_type, scroll_track)
		th.set_stylebox("grabber", sb_type, scroll_grab)
		th.set_stylebox("grabber_highlight", sb_type, scroll_grab_h)
		th.set_stylebox("grabber_pressed", sb_type, flat_box(BRASS_BRIGHT, Color.WHITE, 1, 3, 3, 3))

	# Compact Scrollbar thickness via Panel / Label polish
	th.set_stylebox("panel_inset", "PanelContainer", flat_box(Color(0.055, 0.088, 0.098, 0.92), BRASS_DIM, 1, 4, 8, 6))

	# HSeparator (warm brass hairline)
	var sep := StyleBoxLine.new()
	sep.color = Color(0.62, 0.518, 0.325, 0.48)
	sep.thickness = 1
	th.set_stylebox("separator", "HSeparator", sep)

	return th
