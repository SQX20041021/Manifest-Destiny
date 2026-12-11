extends Control
## Lightweight native Control wrapper rendering historical 19th-century flags via Flags.draw_flag.

const Flags = preload("res://scripts/ui/flags.gd")

var country_id: String = "USA"
var country_meta: Dictionary = {}
var framed: bool = true


func _init(p_cid: String = "USA", p_size: Vector2 = Vector2(45.0, 30.0), p_framed: bool = true) -> void:
	country_id = p_cid
	custom_minimum_size = p_size
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	framed = p_framed
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func set_country(cid: String, meta: Dictionary = {}) -> void:
	if cid == country_id and meta == country_meta:
		return
	country_id = cid
	country_meta = meta
	queue_redraw()


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	# 旗帜必须正好铺满旗框：不再按 3:2 做 letterbox 居中留白，
	# 由 Flags.draw_flag 按目标框比例做等比覆盖裁剪，避免美国旗等出现上下/左右空边。
	var r := Rect2(Vector2.ZERO, size)
	var draw_meta := country_meta.duplicate()
	draw_meta["_no_rim"] = true
	Flags.draw_flag(self, country_id, r, draw_meta)
	if framed and r.size.x >= 20.0 and r.size.y >= 14.0:
		# Subtle silk banner sheen + antique brass double molding
		draw_rect(Rect2(r.position.x + 1.0, r.position.y + 1.0, r.size.x - 2.0, r.size.y * 0.28), Color(1.0, 0.98, 0.92, 0.08))
		draw_rect(Rect2(r.position.x + 1.0, r.position.y + r.size.y * 0.70, r.size.x - 2.0, r.size.y * 0.28), Color(0.0, 0.0, 0.0, 0.16))
		draw_rect(Rect2(r.position.x + 1.5, r.position.y + 1.5, r.size.x - 3.0, r.size.y - 3.0), Color(0.05, 0.04, 0.02, 0.72), false, 1.0)
		draw_rect(Rect2(r.position.x + 0.5, r.position.y + 0.5, r.size.x - 1.0, r.size.y - 1.0), Color("#c6a463"), false, 1.6)
		draw_line(r.position + Vector2(1.0, 1.0), r.position + Vector2(minf(12.0, r.size.x * 0.28), 1.0), Color("#fff0b8"), 1.2)
		draw_line(r.position + Vector2(1.0, 1.0), r.position + Vector2(1.0, minf(10.0, r.size.y * 0.32)), Color("#fff0b8"), 1.2)
