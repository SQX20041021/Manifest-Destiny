extends Control
## Global UI feedback hub: Victorian multi-toast stack, zero-asset procedural WAV SFX pool,
## and uniform-scale tactile hover/press micro-animations for medallions and buttons.

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")

const SAMPLE_RATE := 22050
const POOL_SIZE := 4
const MAX_TOASTS := 3

var vtheme: Vic3Theme
var muted: bool = false
var volume_db: float = -14.0

var toast_holder: VBoxContainer
var toast_vbox: VBoxContainer
var _streams: Dictionary = {} # kind -> AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0


func _init(p_theme: Vic3Theme = null) -> void:
	vtheme = p_theme
	name = "UIFeedback"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 80
	z_as_relative = false

	_build_toast_stack()
	_init_audio()


func _build_toast_stack() -> void:
	toast_holder = VBoxContainer.new()
	toast_holder.name = "ToastCenterHolder"
	toast_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_holder)

	toast_vbox = VBoxContainer.new()
	toast_vbox.name = "ToastStack"
	toast_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_vbox.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	toast_vbox.add_theme_constant_override("separation", 5)
	toast_vbox.custom_minimum_size = Vector2(320.0, 0.0)
	toast_holder.add_child(toast_vbox)
	set_drawer_anchor_mode(false)


func set_drawer_anchor_mode(drawer_wide_open: bool) -> void:
	if toast_holder == null:
		return
	if drawer_wide_open:
		toast_holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		toast_holder.offset_top = -230.0
		toast_holder.offset_bottom = -56.0
		toast_holder.alignment = BoxContainer.ALIGNMENT_END
	else:
		toast_holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		toast_holder.offset_top = 74.0
		toast_holder.offset_bottom = 270.0
		toast_holder.alignment = BoxContainer.ALIGNMENT_BEGIN


func _init_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "UISfxPlayer_%d" % i
		p.volume_db = volume_db
		add_child(p)
		_players.append(p)
	_streams["click"] = _synth_tone(0.042, 540.0, 310.0, 0.16, 0.12, 0.34, 0.28)
	_streams["tab"] = _synth_tone(0.062, 420.0, 300.0, 0.13, 0.32, 0.22, 0.20)
	_streams["open"] = _synth_chord(0.115, 293.66, 440.0, 0.17, 0.26)
	_streams["close"] = _synth_chord(0.095, 392.0, 293.66, 0.15, 0.24)
	_streams["confirm"] = _synth_chord(0.135, 523.25, 783.99, 0.19, 0.34)
	_streams["error"] = _synth_tone(0.125, 165.0, 108.0, 0.23, 0.08, 0.42, 0.18)


func _synth_tone(dur: float, f0: float, f1: float, amp: float, noise_mix: float, harm_mix: float = 0.25, lpf_alpha: float = 0.28) -> AudioStreamWAV:
	var n: int = maxi(64, int(round(dur * float(SAMPLE_RATE))))
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phase: float = 0.0
	var seed_val: int = 13579
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(n)
		var env: float = minf(1.0, t / 0.07) * pow(maxf(0.0, 1.0 - t), 2.3)
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		seed_val = int((seed_val * 1103515245 + 12345) & 0x7fffffff)
		var nz: float = (float(seed_val) / float(0x3fffffff) - 1.0)
		var tonal: float = sin(phase) + harm_mix * 0.5 * sin(phase * 2.0) + harm_mix * 0.22 * sin(phase * 3.0)
		var raw: float = (tonal * 0.78 * (1.0 - noise_mix) + nz * noise_mix) * env * amp
		lp += lpf_alpha * (raw - lp)
		var pcm: int = clampi(int(round(lp * 32767.0)), -32767, 32767)
		bytes[i * 2] = pcm & 0xff
		bytes[i * 2 + 1] = (pcm >> 8) & 0xff
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _synth_chord(dur: float, f_a: float, f_b: float, amp: float, harm_mix: float = 0.25) -> AudioStreamWAV:
	var n: int = maxi(64, int(round(dur * float(SAMPLE_RATE))))
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var pa: float = 0.0
	var pb: float = 0.0
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(n)
		var env: float = minf(1.0, t / 0.09) * pow(maxf(0.0, 1.0 - t), 1.9)
		pa += TAU * f_a / float(SAMPLE_RATE)
		pb += TAU * f_b / float(SAMPLE_RATE)
		var w_b: float = smoothstep(0.14, 0.55, t)
		var va: float = sin(pa) + harm_mix * 0.35 * sin(pa * 2.0)
		var vb: float = sin(pb) + harm_mix * 0.30 * sin(pb * 2.0) + harm_mix * 0.14 * sin(pb * 3.0)
		var raw: float = (va * (1.0 - 0.32 * w_b) + vb * (0.48 + 0.34 * w_b)) * 0.46 * env * amp
		lp += 0.34 * (raw - lp)
		var pcm: int = clampi(int(round(lp * 32767.0)), -32767, 32767)
		bytes[i * 2] = pcm & 0xff
		bytes[i * 2 + 1] = (pcm >> 8) & 0xff
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func set_muted(v: bool) -> void:
	muted = v


func is_muted() -> bool:
	return muted


func play(kind: String = "click") -> void:
	if muted or _players.is_empty() or _streams.is_empty():
		return
	var stream: AudioStreamWAV = _streams.get(kind, _streams.get("click", null))
	if stream == null:
		return
	var player: AudioStreamPlayer = _players[_next_player_idx % _players.size()]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.play()


static func classify_severity(message: String) -> String:
	for k in ["失败", "不足", "无法", "禁止", "尚未", "错误", "赤字", "已满", "不可", "无权", "冷却", "破产"]:
		if message.contains(k):
			return "error"
	for k in ["警报", "危机", "缺口", "暂停", "撤回", "退让", "警示"]:
		if message.contains(k):
			return "warning"
	for k in ["完成", "已保存", "建成", "成立", "排建", "通过", "上市", "签约", "已开启", "已关闭", "已更新", "已切换", "获胜", "勘探", "已派", "巩固", "聚焦"]:
		if message.contains(k):
			return "success"
	return "info"


func push_toast(message: String, severity: String = "auto", duration: float = 3.2) -> void:
	var msg: String = message.strip_edges()
	if msg == "" or toast_vbox == null:
		return
	var sev: String = classify_severity(msg) if severity == "auto" else severity
	var col: Color = Vic3Theme.BRASS_BRIGHT
	var ic_key: String = "scroll"
	var sfx_k: String = "click"
	match sev:
		"error":
			col = Vic3Theme.RED
			ic_key = "warning"
			sfx_k = "error"
		"warning":
			col = Vic3Theme.AMBER
			ic_key = "alert"
			sfx_k = "tab"
		"success":
			col = Vic3Theme.GREEN
			ic_key = "laurel"
			sfx_k = "confirm"
		_:
			col = Vic3Theme.BRASS_BRIGHT
			ic_key = "scroll"
			sfx_k = ""

	while toast_vbox.get_child_count() >= MAX_TOASTS:
		var oldest := toast_vbox.get_child(0)
		toast_vbox.remove_child(oldest)
		oldest.queue_free()

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(300.0, 0.0)
	if vtheme != null:
		card.add_theme_stylebox_override("panel", vtheme.tooltip_style(sev != "info"))
	else:
		card.add_theme_stylebox_override("panel", Vic3Theme.tooltip_card_style(sev != "info"))

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 8)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(hb)

	var bar := ColorRect.new()
	bar.color = col
	bar.custom_minimum_size = Vector2(3.0, 18.0)
	bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(bar)

	if vtheme != null and vtheme.icon_texture(ic_key) != null:
		var ic := Vic3Theme.make_tinted_icon(vtheme, ic_key, 15.0, col)
		hb.add_child(ic)

	var lbl := Label.new()
	lbl.text = msg
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size = Vector2(240.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.80))
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)

	toast_vbox.add_child(card)
	card.modulate.a = 0.80
	if sfx_k != "":
		play(sfx_k)

	var tw := card.create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(0.8, duration))
	tw.tween_property(card, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		if is_instance_valid(card):
			card.queue_free()
	)


## Smoothly brightens a row/panel on hover by tweening a pre-built hover StyleBox
## in over the normal one. Works on any Control that uses a "panel" stylebox
## (PanelContainer) or a "normal" stylebox (Button).
##
## `normal_sb` / `hover_sb` must share the same geometry so swapping them is seamless.
static func bind_hover_glow(
	ctl: Control,
	normal_sb: StyleBox,
	hover_sb: StyleBox,
	duration: float = 0.11,
	slot: String = "panel"
) -> void:
	if ctl == null or normal_sb == null or hover_sb == null:
		return
	if ctl.has_meta("_v3_hover_glow"):
		return
	ctl.set_meta("_v3_hover_glow", true)
	ctl.add_theme_stylebox_override(slot, normal_sb)

	# Cross-fade by stacking a fading overlay StyleBox on top via modulate is not
	# available for styleboxes, so we swap at the midpoint of a short tween on a
	# proxy value. This reads as a smooth brighten without per-frame stylebox churn.
	var tw: Tween = null
	ctl.mouse_entered.connect(func():
		if not is_instance_valid(ctl):
			return
		if tw != null and tw.is_running():
			tw.kill()
		tw = ctl.create_tween()
		tw.tween_method(func(t: float):
			if is_instance_valid(ctl):
				ctl.add_theme_stylebox_override(slot, hover_sb if t >= 0.5 else normal_sb)
		, 0.0, 1.0, duration)
	)
	ctl.mouse_exited.connect(func():
		if not is_instance_valid(ctl):
			return
		if tw != null and tw.is_running():
			tw.kill()
		tw = ctl.create_tween()
		tw.tween_method(func(t: float):
			if is_instance_valid(ctl):
				ctl.add_theme_stylebox_override(slot, normal_sb if t >= 0.5 else hover_sb)
		, 0.0, 1.0, duration)
	)


## Staggers a list of rows fading/rising into place. Call after adding children
## to a container. `rows` are Controls; each starts slightly low and transparent.
static func stagger_in(rows: Array, step: float = 0.028, rise: float = 8.0, fade: float = 0.16, max_delay: float = 0.34) -> void:
	var i: int = 0
	for r in rows:
		var c: Control = r as Control
		if c == null or not is_instance_valid(c):
			continue
		var delay: float = minf(float(i) * step, max_delay)
		i += 1
		var base_pos: Vector2 = c.position
		c.modulate.a = 0.0
		c.position = base_pos + Vector2(0.0, rise)
		var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "modulate:a", 1.0, fade).set_delay(delay)
		tw.tween_property(c, "position", base_pos, fade + 0.04).set_delay(delay)


static func bind_tactile(
	btn: BaseButton,
	feedback = null,
	sfx_kind: String = "click",
	hover_scale: float = 1.05,
	press_scale: float = 0.94
) -> void:
	if btn == null or btn.has_meta("_v3_tactile"):
		return
	btn.set_meta("_v3_tactile", true)
	btn.pivot_offset = btn.size * 0.5
	btn.resized.connect(func():
		if is_instance_valid(btn):
			btn.pivot_offset = btn.size * 0.5
	)
	btn.mouse_entered.connect(func():
		if not is_instance_valid(btn) or btn.disabled:
			return
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(hover_scale, hover_scale), 0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func():
		if not is_instance_valid(btn):
			return
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.09).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	)
	btn.button_down.connect(func():
		if not is_instance_valid(btn) or btn.disabled:
			return
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(press_scale, press_scale), 0.06).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	)
	btn.button_up.connect(func():
		if not is_instance_valid(btn):
			return
		var target: float = hover_scale if (btn.is_hovered() and not btn.disabled) else 1.0
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(target, target), 0.09).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	)
	if feedback != null and sfx_kind != "":
		btn.pressed.connect(func():
			if is_instance_valid(feedback):
				feedback.play(sfx_kind)
		)
