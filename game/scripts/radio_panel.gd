class_name VisorRadioPanel
extends PanelContainer

## Compact monochrome VisorKit Earth Radio overlay (non-blocking pass-through outside buttons).

signal close_requested
signal radio_action(action_id: String)

var _back_btn: PanelContainer
var _toggle_btn: PanelContainer
var _toggle_lbl: Label
var _vol_down_btn: PanelContainer
var _vol_up_btn: PanelContainer
var _vol_lbl: Label
var _status_lbl: Label
var _chan_btns: Dictionary = {}
var _chan_lbls: Dictionary = {}


func _init() -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.04, 0.045, 0.055, 0.84)
	st.border_color = Color(0.75, 0.78, 0.84, 0.75)
	st.set_border_width_all(2)
	st.set_corner_radius_all(12)
	st.content_margin_left = 20
	st.content_margin_right = 20
	st.content_margin_top = 16
	st.content_margin_bottom = 16
	add_theme_stylebox_override("panel", st)
	custom_minimum_size = Vector2(540, 440)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	add_child(vb)

	var hdr := HBoxContainer.new()
	var title := VisorTheme.label("EARTH RADIO", 30, VisorTheme.INK, true)
	hdr.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)
	_back_btn = _make_btn("BACK", 24, 110, 48)
	hdr.add_child(_back_btn)
	vb.add_child(hdr)

	var sub := VisorTheme.label("VIA LUNARLINK · EARTH DELAY 1.3 S", 20, VisorTheme.MUTED, true)
	vb.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for ch_id in ["COUNTRY", "REGGAE", "RAP", "SYNTH"]:
		var btn := _make_btn(ch_id, 24, 240, 62)
		_chan_btns[ch_id] = btn
		_chan_lbls[ch_id] = btn.get_meta("lbl")
		grid.add_child(btn)
	vb.add_child(grid)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 10)
	_toggle_btn = _make_btn("PLAY / STOP", 22, 190, 56)
	_toggle_lbl = _toggle_btn.get_meta("lbl")
	ctrl_row.add_child(_toggle_btn)

	_vol_down_btn = _make_btn("VOL -", 22, 92, 56)
	ctrl_row.add_child(_vol_down_btn)
	_vol_lbl = VisorTheme.label("75%", 24, VisorTheme.INK, true)
	_vol_lbl.custom_minimum_size = Vector2(72, 56)
	_vol_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vol_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ctrl_row.add_child(_vol_lbl)
	_vol_up_btn = _make_btn("VOL +", 22, 92, 56)
	ctrl_row.add_child(_vol_up_btn)
	vb.add_child(ctrl_row)

	_status_lbl = VisorTheme.label("STOPPED", 22, VisorTheme.MUTED, true)
	vb.add_child(_status_lbl)

	visible = false


func _make_btn(txt: String, fsize: int, w: int, h: int) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", VisorTheme.chip_idle())
	pc.custom_minimum_size = Vector2(w, h)
	var lbl := VisorTheme.label(txt, fsize, VisorTheme.INK, true)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pc.add_child(lbl)
	pc.set_meta("lbl", lbl)
	return pc


func sync_state(rstate: Dictionary) -> void:
	var cur_ch := str(rstate.get("channel", "COUNTRY"))
	var playing := bool(rstate.get("is_playing", false))
	var connecting := bool(rstate.get("is_connecting", false))
	var st_txt := str(rstate.get("status_text", "STOPPED"))
	var vol_pct := roundi(float(rstate.get("volume", 0.75)) * 100.0)

	for ch_id: String in _chan_btns.keys():
		var pc: PanelContainer = _chan_btns[ch_id]
		var lbl: Label = _chan_lbls[ch_id]
		if ch_id == cur_ch:
			pc.add_theme_stylebox_override("panel", VisorTheme.chip_primary() if (playing or connecting) else VisorTheme.chip_active())
			lbl.add_theme_color_override("font_color", VisorTheme.ON_PRIMARY if (playing or connecting) else VisorTheme.INK)
		else:
			pc.add_theme_stylebox_override("panel", VisorTheme.chip_idle())
			lbl.add_theme_color_override("font_color", VisorTheme.INK)

	_toggle_lbl.text = "STOP" if (playing or connecting) else "PLAY"
	_vol_lbl.text = "%d%%" % vol_pct
	_status_lbl.text = st_txt


func get_hit_control(px: Vector2) -> String:
	if not visible:
		return ""
	if _back_btn and _back_btn.get_global_rect().has_point(px):
		return "__radio_close"
	if _toggle_btn and _toggle_btn.get_global_rect().has_point(px):
		return "__radio_toggle"
	if _vol_down_btn and _vol_down_btn.get_global_rect().has_point(px):
		return "__radio_vol_down"
	if _vol_up_btn and _vol_up_btn.get_global_rect().has_point(px):
		return "__radio_vol_up"
	for ch_id: String in _chan_btns.keys():
		var pc: PanelContainer = _chan_btns[ch_id]
		if pc.get_global_rect().has_point(px):
			return "__radio_ch:" + ch_id
	return ""


func get_control_uv(ctrl_id: String, vp_w: int, vp_h: int) -> Vector2:
	if not visible:
		return Vector2(-1.0, -1.0)
	var target: Control = null
	if ctrl_id == "__radio_close":
		target = _back_btn
	elif ctrl_id == "__radio_toggle":
		target = _toggle_btn
	elif ctrl_id == "__radio_vol_down":
		target = _vol_down_btn
	elif ctrl_id == "__radio_vol_up":
		target = _vol_up_btn
	elif ctrl_id.begins_with("__radio_ch:"):
		var ch_id := ctrl_id.substr(11)
		target = _chan_btns.get(ch_id, null)
	if target != null:
		var r := target.get_global_rect()
		return Vector2((r.position.x + r.size.x * 0.5) / float(vp_w), (r.position.y + r.size.y * 0.5) / float(vp_h))
	return Vector2(-1.0, -1.0)
