extends RefCounted
## Victorian imperial custom cursor loader, DPI-aware scaler, and context-sensitive cursor state resolver.

const MASTER_SIZE := 128.0
const BASE_LOGICAL_SIZE := 42.0

const CURSOR_SPECS := {
	Input.CURSOR_ARROW: {
		"path": "res://assets/ui/cursors/cursor_arrow.png",
		"hotspot": Vector2(13.0, 9.0),
	},
	Input.CURSOR_POINTING_HAND: {
		"path": "res://assets/ui/cursors/cursor_hand.png",
		"hotspot": Vector2(23.0, 12.0),
	},
	Input.CURSOR_DRAG: {
		"path": "res://assets/ui/cursors/cursor_drag.png",
		"hotspot": Vector2(64.0, 64.0),
	},
	Input.CURSOR_CROSS: {
		"path": "res://assets/ui/cursors/cursor_cross.png",
		"hotspot": Vector2(64.0, 64.0),
	},
	Input.CURSOR_FORBIDDEN: {
		"path": "res://assets/ui/cursors/cursor_forbidden.png",
		"hotspot": Vector2(13.0, 9.0),
	},
}

var current_shape: Input.CursorShape = Input.CURSOR_ARROW
var target_px: int = 42
var registered_shapes: Dictionary = {}
var _installed := false


func install(owner_control: Control = null) -> void:
	"""Load, DPI-scale, and register all custom Victorian cursor textures once."""
	if _installed:
		return
	_installed = true
	var is_headless := DisplayServer.get_name() == "headless"
	var dpi := float(DisplayServer.screen_get_dpi(0)) if not is_headless else 96.0
	var dpi_scale := clampf(dpi / 96.0, 1.0, 2.5) if dpi > 0.0 else 1.0
	# Round to even integer pixel dimension for clean half-scale sampling at 144/192 DPI
	target_px = clampi((roundi(BASE_LOGICAL_SIZE * dpi_scale) + 1) & ~1, 36, 96)
	var ratio := float(target_px) / MASTER_SIZE

	for shape in CURSOR_SPECS:
		var spec: Dictionary = CURSOR_SPECS[shape]
		var tex := _load_scaled_texture(str(spec.path), target_px)
		if tex == null:
			continue
		var hs: Vector2 = spec.hotspot
		var scaled_hs := Vector2(roundf(hs.x * ratio), roundf(hs.y * ratio))
		registered_shapes[shape] = {"texture": tex, "hotspot": scaled_hs}
		if not is_headless:
			Input.set_custom_mouse_cursor(tex, shape, scaled_hs)

	apply_shape(owner_control, Input.CURSOR_ARROW, true)


func uninstall(owner_control: Control = null) -> void:
	"""Release custom cursor texture references cleanly prior to shutdown."""
	if not _installed:
		return
	apply_shape(owner_control, Input.CURSOR_ARROW, true)
	if DisplayServer.get_name() != "headless":
		for shape in CURSOR_SPECS:
			Input.set_custom_mouse_cursor(null, shape)
	registered_shapes.clear()
	_installed = false


func _load_scaled_texture(res_path: String, size_px: int) -> Texture2D:
	var img: Image = null
	if ResourceLoader.exists(res_path):
		var loaded = load(res_path)
		if loaded is Texture2D:
			var raw := (loaded as Texture2D).get_image()
			if raw != null and not raw.is_empty():
				img = raw.duplicate()
	if img == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			img = Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	if img.get_width() != size_px or img.get_height() != size_px:
		img.resize(size_px, size_px, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)


func resolve_shape(main, point: Vector2) -> Input.CursorShape:
	"""Determine the appropriate Victorian cursor shape from UI, map, and tool state."""
	if main == null:
		return Input.CURSOR_ARROW
	if bool(main.get("dragging")) or bool(main.get("_tech_dragging")):
		return Input.CURSOR_DRAG
	if bool(main.get("_box_selecting")) or bool(main.get("_awaiting_deploy_target")) or bool(main.get("_awaiting_colony_target")):
		return Input.CURSOR_CROSS

	# Locked nested tooltip stack sits visually atop all UI layers
	var tip_mgr = main.get("tooltips")
	if tip_mgr != null and "stack" in tip_mgr and not tip_mgr.stack.is_empty():
		for si in range(tip_mgr.stack.size() - 1, -1, -1):
			var card: Dictionary = tip_mgr.stack[si]
			if (card.get("close_rect", Rect2()) as Rect2).has_point(point):
				return Input.CURSOR_POINTING_HAND
			for lk in card.get("links", []):
				if (lk.get("rect", Rect2()) as Rect2).has_point(point):
					return Input.CURSOR_POINTING_HAND
			if (card.get("rect", Rect2()) as Rect2).grow(4.0).has_point(point):
				return Input.CURSOR_ARROW

	var dis_hit := _has_disabled_at(main.get("disabled_rects"), point)
	var btns = main.get("buttons")
	if btns is Array:
		for i in range(btns.size() - 1, -1, -1):
			var b: Dictionary = btns[i]
			if not (b.rect as Rect2).has_point(point):
				continue
			var act := str(b.get("action", ""))
			if act == "close_modal" and (b.rect as Rect2).size.x >= 900.0:
				# Fullscreen click-away modal backdrop keeps default pointer
				return Input.CURSOR_FORBIDDEN if dis_hit else Input.CURSOR_ARROW
			if act != "" and act != "noop":
				return Input.CURSOR_POINTING_HAND if bool(b.get("enabled", true)) else Input.CURSOR_FORBIDDEN
			if not b.has("action"):
				var cb = b.get("callback", Callable())
				if cb is Callable and cb.is_valid():
					return Input.CURSOR_POINTING_HAND if bool(b.get("enabled", true)) else Input.CURSOR_FORBIDDEN
			# Hit a backdrop click-blocker or info chip: disabled controls drawn on top still show forbidden
			return Input.CURSOR_FORBIDDEN if dis_hit else Input.CURSOR_ARROW

	if dis_hit:
		return Input.CURSOR_FORBIDDEN
	return Input.CURSOR_ARROW


func _has_disabled_at(rects, point: Vector2) -> bool:
	if not (rects is Array):
		return false
	for r in rects:
		if r is Rect2 and (r as Rect2).has_point(point):
			return true
	return false


func sync(main, point: Vector2) -> Input.CursorShape:
	"""Resolve and apply cursor shape for the given local pointer position."""
	var next_shape := resolve_shape(main, point)
	apply_shape(main, next_shape, false)
	return next_shape


func apply_shape(owner_control: Control, shape: Input.CursorShape, force: bool = false) -> void:
	if not force and shape == current_shape:
		return
	current_shape = shape
	if owner_control != null:
		owner_control.mouse_default_cursor_shape = int(shape) as Control.CursorShape
	if DisplayServer.get_name() != "headless":
		Input.set_default_cursor_shape(shape)
