extends RefCounted
## Phase 1 Priority: Declarative One-Line Tooltip & Concept/Entity Link Binder.
## Every Phase 2–5 native Control uses TooltipBinder so causal breakdowns, concept encyclopedias,
## and clickable entity jump links are wired systematically from day one.

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")

const META_TIP_KEY := "_v3_tip_key"
const META_TIP_ENTITY := "_v3_tip_entity"


static func bind(ctrl: Control, overlay: TooltipOverlay, tip_key: String, click_entity: Dictionary = {}) -> void:
	if ctrl == null or overlay == null or tip_key == "":
		return
	ctrl.set_meta(META_TIP_KEY, tip_key)
	if not click_entity.is_empty():
		ctrl.set_meta(META_TIP_ENTITY, click_entity)
	if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		ctrl.mouse_filter = Control.MOUSE_FILTER_PASS
	if not ctrl.has_meta("_v3_tip_connected"):
		ctrl.set_meta("_v3_tip_connected", true)
		ctrl.mouse_entered.connect(func():
			if is_instance_valid(ctrl) and is_instance_valid(overlay):
				var k: String = str(ctrl.get_meta(META_TIP_KEY, ""))
				if k != "":
					overlay.begin_hover(k, ctrl.get_global_rect(), ctrl)
		)
		ctrl.mouse_exited.connect(func():
			if is_instance_valid(ctrl) and is_instance_valid(overlay):
				overlay.end_hover(ctrl)
		)
		ctrl.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_MIDDLE:
					if is_instance_valid(ctrl) and is_instance_valid(overlay):
						var k: String = str(ctrl.get_meta(META_TIP_KEY, ""))
						if k != "":
							overlay.begin_hover(k, ctrl.get_global_rect(), ctrl, {}, true)
							overlay.lock_current()
							ctrl.accept_event()
		)


static func bind_concept(ctrl: Control, overlay: TooltipOverlay, concept_id: String) -> void:
	var full_key: String = concept_id if concept_id.begins_with("concept:") else ("concept:" + concept_id)
	bind(ctrl, overlay, full_key)


static func bind_metric(ctrl: Control, overlay: TooltipOverlay, metric_key: String) -> void:
	var full_key: String = metric_key if metric_key.begins_with("tip:") else ("tip:" + metric_key)
	bind(ctrl, overlay, full_key)


static func bind_entity(ctrl: Control, overlay: TooltipOverlay, entity_type: String, entity_id: String) -> void:
	var tip_key := ""
	match entity_type:
		"state":
			tip_key = "tip:region:" + entity_id
		"country":
			tip_key = "tip:country:" + entity_id
		"good":
			tip_key = "tip:good:" + entity_id
		"law_group":
			tip_key = "tip:law_group:" + entity_id
		"law":
			tip_key = "tip:law:" + entity_id
		"ig":
			tip_key = "tip:ig:" + entity_id
		"tech":
			tip_key = "tip:tech:" + entity_id
		"decree":
			tip_key = "tip:decree:" + entity_id
		"colony":
			tip_key = "tip:colony:" + entity_id
		_:
			tip_key = "tip:" + entity_type + ":" + entity_id
	bind(ctrl, overlay, tip_key, {"type": entity_type, "id": entity_id})


static func bind_custom(ctrl: Control, overlay: TooltipOverlay, title: String, body: String, subtitle: String = "", rows: Array = [], links: Array = []) -> void:
	if ctrl == null or overlay == null:
		return
	var custom_dict := {
		"title": title,
		"subtitle": subtitle,
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": body,
		"rows": rows,
		"links": links,
	}
	ctrl.set_meta("_v3_tip_custom", custom_dict)
	if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		ctrl.mouse_filter = Control.MOUSE_FILTER_PASS
	if not ctrl.has_meta("_v3_tip_custom_connected"):
		ctrl.set_meta("_v3_tip_custom_connected", true)
		ctrl.mouse_entered.connect(func():
			if is_instance_valid(ctrl) and is_instance_valid(overlay):
				var cd: Dictionary = ctrl.get_meta("_v3_tip_custom", {})
				if not cd.is_empty():
					overlay.begin_hover("", ctrl.get_global_rect(), ctrl, cd)
		)
		ctrl.mouse_exited.connect(func():
			if is_instance_valid(ctrl) and is_instance_valid(overlay):
				overlay.end_hover(ctrl)
		)


static func make_linked_text(text_with_markup: String, overlay: TooltipOverlay, font_size: int = 12, default_color: Color = Vic3Theme.TEXT_BODY) -> RichTextLabel:
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.mouse_filter = Control.MOUSE_FILTER_PASS
	rtl.add_theme_font_size_override("normal_font_size", font_size)
	rtl.add_theme_color_override("default_color", default_color)
	rtl.text = TooltipOverlay._format_bbcode_links(text_with_markup)
	if overlay != null:
		rtl.meta_hover_started.connect(func(meta):
			var ms: String = str(meta)
			if ms.begins_with("entity:"):
				var parts: PackedStringArray = ms.split(":")
				if parts.size() >= 3:
					var ek: String = _entity_to_tip_key(parts[1], parts[2])
					overlay.begin_hover(ek, rtl.get_global_rect(), rtl)
			else:
				overlay.begin_hover(ms, rtl.get_global_rect(), rtl)
		)
		rtl.meta_hover_ended.connect(func(_meta):
			overlay.end_hover(rtl)
		)
		rtl.meta_clicked.connect(func(meta):
			var ms: String = str(meta)
			if ms.begins_with("entity:"):
				var parts: PackedStringArray = ms.split(":")
				if parts.size() >= 3:
					overlay.clear_all()
					overlay.entity_activated.emit(parts[1], parts[2])
			else:
				overlay.begin_hover(ms, rtl.get_global_rect(), rtl, {}, true)
				overlay.lock_current()
		)
	return rtl


static func _entity_to_tip_key(etype: String, eid: String) -> String:
	match etype:
		"state":
			return "tip:region:" + eid
		"country":
			return "tip:country:" + eid
		"good":
			return "tip:good:" + eid
		"law_group":
			return "tip:law_group:" + eid
		"law":
			return "tip:law:" + eid
		"ig":
			return "tip:ig:" + eid
		"tech":
			return "tip:tech:" + eid
		_:
			return "tip:" + etype + ":" + eid
