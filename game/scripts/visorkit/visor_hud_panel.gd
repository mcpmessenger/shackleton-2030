class_name VisorHudPanel
extends Node3D

## 1600x900 VisorKit HUD + TilePanel mounted as a head-locked 3D SubViewport quad.
## Implements the monitor interface expected by main.gd (raycast_uv, handle_tap,
## get_button_at_uv, set_hover_uv, clear_hover) while routing all UI through VisorState.

const VP_W := 1600
const VP_H := 900

var display_id: String = "unit_hud_panel"
var panel_size: Vector2 = Vector2(1.48 * 1.35, 0.8325 * 1.35)

var state: VisorState
var card: VisorMissionCard
var strip: VisorStatusStrip
var pill: VisorPromptPill
var rail: VisorChipRail
var tile_panel: VisorTilePanel
var map_panel: VisorMapPanel
var radio_panel: VisorRadioPanel
var nav_lbl: Label
var _nav_text: String = ""
var _scan_layer: Control
var _scan_pool: Array[PanelContainer] = []

var _viewport: SubViewport
var _quad: MeshInstance3D
var _clock_dot: VisorTilePanel.Dot
var _clock_status_lbl: Label
var _clock_time_lbl: Label


func build() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "Viewport"
	_viewport.size = Vector2i(VP_W, VP_H)
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	var root := Control.new()
	root.name = "Root"
	root.size = Vector2(VP_W, VP_H)
	root.custom_minimum_size = Vector2(VP_W, VP_H)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport.add_child(root)

	card = VisorMissionCard.new()
	card.name = "MissionCard"
	card.position = Vector2(40, 36)
	root.add_child(card)

	var clock := _build_clock_chip()
	clock.name = "ClockChip"
	clock.position = Vector2(1252, 36)
	root.add_child(clock)

	strip = VisorStatusStrip.new()
	strip.name = "StatusStrip"
	strip.position = Vector2(40, 756)
	strip.register_stat("alt", "hop", "ALT", "info")
	strip.register_stat("power", "bolt", "POWER", "low_bad")
	strip.register_stat("dust", "dust", "DUST", "high_bad")
	strip.register_stat("ctx4", "drop", "COOLANT", "low_bad")
	root.add_child(strip)

	nav_lbl = VisorTheme.label("", 22, VisorTheme.INK, true)
	nav_lbl.name = "NavReadout"
	nav_lbl.position = Vector2(44, 862)
	nav_lbl.visible = false
	root.add_child(nav_lbl)

	pill = VisorPromptPill.new()
	pill.name = "PromptPill"
	pill.position = Vector2(585, 664)
	pill.clear_prompt()
	root.add_child(pill)

	rail = VisorChipRail.new()
	rail.name = "ChipRail"
	rail.position = Vector2(996, 756)
	root.add_child(rail)

	tile_panel = VisorTilePanel.new()
	tile_panel.name = "TilePanel"
	tile_panel.position = Vector2(330, 110)
	tile_panel.close_panel()
	root.add_child(tile_panel)

	map_panel = VisorMapPanel.new()
	map_panel.name = "SuitMapPanel"
	map_panel.position = Vector2(24, 184)
	map_panel.close_map()
	root.add_child(map_panel)

	radio_panel = VisorRadioPanel.new()
	radio_panel.name = "RadioPanel"
	radio_panel.position = Vector2(530, 170)
	radio_panel.visible = false
	root.add_child(radio_panel)

	_scan_layer = Control.new()
	_scan_layer.name = "ScanLabels"
	_scan_layer.size = Vector2(VP_W, VP_H)
	_scan_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scan_layer.visible = false
	root.add_child(_scan_layer)
	root.move_child(_scan_layer, 0)

	state = VisorState.new()
	state.bind(card, strip, pill, rail, tile_panel)
	map_panel.back_pressed.connect(func() -> void:
		if state != null:
			state.action_requested.emit("__back"))
	map_panel.visibility_changed.connect(func() -> void:
		if card != null:
			card.visible = not map_panel.visible
		if pill != null and map_panel.visible:
			pill.visible = false
		if nav_lbl != null:
			nav_lbl.visible = (not map_panel.visible) and (not _nav_text.is_empty()))

	var qm := QuadMesh.new()
	qm.size = panel_size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 12
	mat.albedo_texture = _viewport.get_texture()
	_quad = MeshInstance3D.new()
	_quad.mesh = qm
	_quad.material_override = mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)


func _build_clock_chip() -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", VisorTheme.panel())
	pc.custom_minimum_size = Vector2(308, 68)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(row)
	_clock_dot = VisorTilePanel.Dot.new(VisorTheme.GREEN)
	row.add_child(_clock_dot)
	_clock_status_lbl = VisorTheme.label("NOMINAL", 23, VisorTheme.INK, true)
	_clock_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_clock_status_lbl)
	_clock_time_lbl = VisorTheme.label("T+ 00:00", 23, VisorTheme.MUTED, true)
	_clock_time_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_clock_time_lbl)
	return pc


func set_terminal_open(is_open: bool) -> void:
	var show_hud := not is_open
	if card:
		card.visible = show_hud
	if strip:
		strip.visible = show_hud
	if pill and is_open:
		pill.visible = false
	if rail:
		rail.visible = show_hud


func set_clock(status_word: String, status_state: String, clock_text: String) -> void:
	if _clock_status_lbl:
		_clock_status_lbl.text = status_word
	if _clock_time_lbl:
		_clock_time_lbl.text = clock_text
	if _clock_dot:
		var col := VisorTheme.GREEN
		if status_state == "warning":
			col = VisorTheme.RED
		elif status_state == "caution":
			col = VisorTheme.AMBER
		_clock_dot.color = col
		_clock_dot.queue_redraw()


func set_stat_label(stat_id: String, stat_label: String) -> void:
	if strip == null or not strip._cells.has(stat_id):
		return
	var row_node := strip.get_child(0)
	if row_node == null:
		return
	var keys := strip._cells.keys()
	var idx := keys.find(stat_id)
	if idx >= 0 and idx < row_node.get_child_count():
		var cell := row_node.get_child(idx)
		if cell.get_child_count() > 0:
			var top := cell.get_child(0)
			if top.get_child_count() > 1 and top.get_child(1) is Label:
				(top.get_child(1) as Label).text = stat_label


func _process(delta: float) -> void:
	if map_panel != null and map_panel.visible:
		map_panel.tick_rotation(delta)
		if pill != null and pill.visible:
			pill.visible = false


func set_nav_readout(txt: String) -> void:
	_nav_text = txt
	if nav_lbl != null:
		nav_lbl.text = txt
		var map_vis := map_panel != null and map_panel.visible
		nav_lbl.visible = (not map_vis) and (not txt.is_empty())


func set_scan_labels(items: Array, alpha: float) -> void:
	if _scan_layer == null:
		return
	var map_vis := map_panel != null and map_panel.visible
	if alpha <= 0.01 or items.is_empty() or map_vis:
		_scan_layer.visible = false
		return
	_scan_layer.visible = true
	_scan_layer.modulate = Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0))
	while _scan_pool.size() < items.size():
		var pc := PanelContainer.new()
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.07, 0.08, 0.82)
		sb.border_color = Color(0.86, 0.88, 0.92, 0.75)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(5)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		pc.add_theme_stylebox_override("panel", sb)
		var lbl := VisorTheme.label("", 18, VisorTheme.INK, true)
		lbl.name = "Lbl"
		pc.add_child(lbl)
		_scan_layer.add_child(pc)
		_scan_pool.append(pc)
	for i in range(_scan_pool.size()):
		var pc := _scan_pool[i]
		if i < items.size():
			var it: Dictionary = items[i]
			var lbl := pc.get_node("Lbl") as Label
			lbl.text = str(it.get("text", ""))
			pc.set_meta("scan_nav_id", str(it.get("nav_id", "")))
			var pos: Vector2 = it.get("pos", Vector2.ZERO)
			pc.position = Vector2(clampf(pos.x - 90.0, 20.0, VP_W - 240.0), clampf(pos.y - 18.0, 20.0, VP_H - 60.0))
			pc.visible = true
		else:
			pc.visible = false


func raycast_map_uv(ray_orig: Vector3, ray_dir: Vector3, max_dist: float = 14.0) -> Dictionary:
	if not visible or map_panel == null or not map_panel.visible:
		return {"hit": false}
	var inv := global_transform.affine_inverse()
	var o := inv * ray_orig
	var d := (inv.basis * ray_dir).normalized()
	if absf(d.z) < 0.0001:
		return {"hit": false}
	var t := -o.z / d.z
	if t <= 0.01 or t > max_dist:
		return {"hit": false}
	var p := o + d * t
	var u := (p.x / panel_size.x) + 0.5
	var v := 0.5 - (p.y / panel_size.y)
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return {"hit": false}
	var uv := Vector2(u, v)
	var px := _px_from_uv(uv)
	var mk := map_panel.get_marker_at_px(px)
	var in_canvas := map_panel.get_canvas_global_rect().has_point(px)
	if mk.is_empty() and not in_canvas:
		return {"hit": false}
	return {"hit": true, "dist": t, "uv": uv, "px": px, "marker": mk, "in_canvas": in_canvas}


func raycast_uv(ray_orig: Vector3, ray_dir: Vector3, max_dist: float = 4.0) -> Dictionary:
	if not visible:
		return {"hit": false}
	var inv := global_transform.affine_inverse()
	var o := inv * ray_orig
	var d := (inv.basis * ray_dir).normalized()
	if absf(d.z) < 0.0001:
		return {"hit": false}
	var t := -o.z / d.z
	if t <= 0.01 or t > max_dist:
		return {"hit": false}
	var p := o + d * t
	var u := (p.x / panel_size.x) + 0.5
	var v := 0.5 - (p.y / panel_size.y)
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return {"hit": false}
	var uv := Vector2(u, v)
	var px := _px_from_uv(uv)
	if map_panel != null and map_panel.visible:
		if _hit_control_id(px).is_empty():
			return {"hit": false}
	elif tile_panel != null and tile_panel.visible:
		if not tile_panel.get_global_rect().has_point(px) and _hit_control_id(px).is_empty():
			return {"hit": false}
	else:
		if _hit_control_id(px).is_empty():
			return {"hit": false}
	return {"hit": true, "dist": t, "uv": uv}


func _px_from_uv(uv: Vector2) -> Vector2:
	return Vector2(uv.x * float(VP_W), uv.y * float(VP_H))


func _hit_control_id(px: Vector2) -> String:
	if radio_panel != null and radio_panel.visible:
		var r_hit := radio_panel.get_hit_control(px)
		if not r_hit.is_empty():
			return r_hit
	if map_panel != null and map_panel.visible:
		if map_panel._back_btn != null and map_panel._back_btn.visible:
			if map_panel._back_btn.get_global_rect().has_point(px):
				return "__back"
		if map_panel._range_btn != null and map_panel._range_btn.visible:
			if map_panel._range_btn.get_global_rect().has_point(px):
				return "__map_range"
		if map_panel._coord_lbl != null and map_panel._coord_lbl.get_global_rect().has_point(px):
			return "__map_clear_sel"
		if rail != null:
			for i in range(rail.get_child_count()):
				var ch := rail.get_child(i) as Control
				if ch != null and ch.get_global_rect().has_point(px):
					if i < rail._chips.size():
						var c_def: Dictionary = rail._chips[i]
						if str(c_def.get("state", "idle")) != "disabled":
							return str(c_def.get("id", ""))
		var mk := map_panel.get_marker_at_px(px)
		if not mk.is_empty():
			return "__map_sel:" + mk
		return ""
	if tile_panel != null and tile_panel.visible:
		if tile_panel._back_btn != null and tile_panel._back_btn.visible:
			if tile_panel._back_btn.get_global_rect().has_point(px):
				return "__back"
		if tile_panel._grid != null:
			for i in range(tile_panel._grid.get_child_count()):
				var ch := tile_panel._grid.get_child(i) as Control
				if ch != null and ch.get_global_rect().has_point(px):
					if i < tile_panel._tiles.size():
						var t_def: Dictionary = tile_panel._tiles[i]
						if str(t_def.get("state", "idle")) != "disabled":
							return str(t_def.get("id", ""))
		return ""
	if rail != null:
		for i in range(rail.get_child_count()):
			var ch := rail.get_child(i) as Control
			if ch != null and ch.get_global_rect().has_point(px):
				if i < rail._chips.size():
					var c_def: Dictionary = rail._chips[i]
					if str(c_def.get("state", "idle")) != "disabled":
						return str(c_def.get("id", ""))
	if pill != null and pill.visible and pill.get_global_rect().has_point(px):
		return "ctx_interact"
	if _scan_layer != null and _scan_layer.visible:
		for pc in _scan_pool:
			if pc != null and pc.visible:
				var nid := str(pc.get_meta("scan_nav_id", ""))
				if not nid.is_empty() and pc.get_global_rect().has_point(px):
					return "__scan_nav:" + nid
	return ""


func get_button_at_uv(uv: Vector2) -> String:
	return _hit_control_id(_px_from_uv(uv))


func get_chip_uv(ctrl_id: String) -> Vector2:
	if radio_panel != null and radio_panel.visible:
		var ruv := radio_panel.get_control_uv(ctrl_id, VP_W, VP_H)
		if ruv.x >= 0.0:
			return ruv
	if map_panel != null and map_panel.visible:
		if ctrl_id == "__back" and map_panel._back_btn != null:
			var mr := map_panel._back_btn.get_global_rect()
			return Vector2((mr.position.x + mr.size.x * 0.5) / float(VP_W), (mr.position.y + mr.size.y * 0.5) / float(VP_H))
		if ctrl_id == "__map_range" and map_panel._range_btn != null:
			var rr := map_panel._range_btn.get_global_rect()
			return Vector2((rr.position.x + rr.size.x * 0.5) / float(VP_W), (rr.position.y + rr.size.y * 0.5) / float(VP_H))
		if ctrl_id == "__map_clear_sel" and map_panel._coord_lbl != null:
			var cr := map_panel._coord_lbl.get_global_rect()
			return Vector2((cr.position.x + cr.size.x * 0.5) / float(VP_W), (cr.position.y + cr.size.y * 0.5) / float(VP_H))
		if ctrl_id.begins_with("__map_sel:"):
			var mk := ctrl_id.substr(10)
			var mpx := map_panel.get_marker_viewport_px(mk)
			if mpx.x >= 0.0:
				return Vector2(mpx.x / float(VP_W), mpx.y / float(VP_H))
			return Vector2(-1.0, -1.0)
	if tile_panel != null and tile_panel.visible:
		if ctrl_id == "__back" and tile_panel._back_btn != null:
			var r := tile_panel._back_btn.get_global_rect()
			return Vector2((r.position.x + r.size.x * 0.5) / float(VP_W), (r.position.y + r.size.y * 0.5) / float(VP_H))
		if tile_panel._grid != null:
			for i in range(mini(tile_panel._grid.get_child_count(), tile_panel._tiles.size())):
				if str(tile_panel._tiles[i].get("id", "")) == ctrl_id:
					var r := (tile_panel._grid.get_child(i) as Control).get_global_rect()
					return Vector2((r.position.x + r.size.x * 0.5) / float(VP_W), (r.position.y + r.size.y * 0.5) / float(VP_H))
	if rail != null:
		for i in range(mini(rail.get_child_count(), rail._chips.size())):
			if str(rail._chips[i].get("id", "")) == ctrl_id:
				var r := (rail.get_child(i) as Control).get_global_rect()
				return Vector2((r.position.x + r.size.x * 0.5) / float(VP_W), (r.position.y + r.size.y * 0.5) / float(VP_H))
	if ctrl_id == "ctx_interact" and pill != null and pill.visible:
		var r := pill.get_global_rect()
		return Vector2((r.position.x + r.size.x * 0.5) / float(VP_W), (r.position.y + r.size.y * 0.5) / float(VP_H))
	return Vector2(-1.0, -1.0)


func set_hover_uv(uv: Vector2) -> void:
	if _viewport == null:
		return
	var ev := InputEventMouseMotion.new()
	ev.position = _px_from_uv(uv)
	_viewport.push_input(ev)


func clear_hover() -> void:
	if _viewport == null:
		return
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(-10.0, -10.0)
	_viewport.push_input(ev)


func handle_tap(uv: Vector2, _is_button_only: bool = false) -> Dictionary:
	var px := _px_from_uv(uv)
	var cid := _hit_control_id(px)
	if not cid.is_empty():
		print("[DISPLAY] TAP id=%s ctrl=%s state=PRESSED" % [display_id, cid])
		if cid == "__map_range" and map_panel != null:
			map_panel.toggle_range()
			return {"ctrl": cid}
		if cid == "__map_clear_sel" and map_panel != null:
			map_panel.clear_selection()
			return {"ctrl": cid}
		if cid.begins_with("__map_sel:") and map_panel != null:
			map_panel.select_marker(cid.substr(10))
			return {"ctrl": cid}
		if state != null:
			state.action_requested.emit(cid)
		return {"ctrl": cid}
	return {}
