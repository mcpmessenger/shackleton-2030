# Diegetic interactive HLS crew display in the SpaceX UI anchor language:
# Near-black panels (#06090f), thin white/gray lines, ONE muted blue accent (#4e89c4),
# zero third-party logos or markings. Driven by a SubViewport (UPDATE_ONCE on refresh).
# Wave 1 Batch 2: touchscreen tabs/controls + tap-to-fullscreen (no ShipState mutation).
class_name CrewDisplay
extends Node3D

const VP_W := 960
const VP_H := 600
const INWORLD_VP_SCALE := 0.5
const INWORLD_REDRAW_MIN_MS := 200   # 5 Hz cap for in-world SubViewport updates; fullscreen is unthrottled

var display_id: String = "disp_0"
var role_title: String = "TELEMETRY"
var screen_size: Vector2 = Vector2(1.06, 0.66)

var _viewport: SubViewport
var _canvas: _CrewDisplayCanvas
var _screen_mesh: MeshInstance3D
var _dirty_frames := 1
var _last_inworld_redraw_ms: int = 0


class _CrewDisplayCanvas extends Control:
	const BG := Color(0.018, 0.032, 0.058, 0.78)
	const LINE_DIM := Color(0.22, 0.30, 0.40, 0.72)
	const LINE_EDGE := Color(0.62, 0.74, 0.88, 0.42)
	const LINE_BRIGHT := Color(0.88, 0.93, 0.98)
	const TEXT_DIM := Color(0.62, 0.70, 0.78)
	const TEXT_MAIN := Color(0.95, 0.97, 1.0)
	const ACCENT := Color(0.306, 0.537, 0.769)      # Single muted blue accent
	const ACCENT_BG := Color(0.06, 0.12, 0.20, 0.65)
	const ACCENT_FLASH := Color(0.18, 0.34, 0.52, 0.82)

	const RCS_MODES := ["FINE", "NOMINAL", "HOLD"]
	const LIGHT_MODES := ["NOMINAL", "LOW", "NIGHT"]
	const NAV_VECTORS := ["POLAR LLO", "DESCENT", "EARTH LINK"]
	const TAB_NAMES := ["OVERVIEW", "PROPULSION", "ECLSS / CABIN", "GUIDANCE"]

	var role_title := "TELEMETRY"
	var telemetry := {}
	var rig_status := {}
	var caption_text := ""
	var caption_active := false
	var caption_id := ""
	var controls_hint := ""
	var font: Font

	# Interactive touchscreen state (local to display; does not mutate ShipState)
	var is_fullscreen := false
	var active_tab: int = 0
	var hover_px := Vector2(-1.0, -1.0)
	var hovered_ctrl_id := ""
	var last_pressed_id := ""
	var last_press_ms: int = 0

	var prop_units_imperial := false
	var rcs_mode_idx: int = 0
	var cryo_vent_auto := true
	var cabin_lights_idx: int = 0
	var o2_scrubber_primary := true
	var hatch_check_note := "NOT RUN"
	var nav_vector_idx: int = 0
	var show_coords_overlay := false
	var diag_note := "STANDBY"

	func _init() -> void:
		font = ThemeDB.fallback_font
		size = Vector2(VP_W, VP_H)
		custom_minimum_size = size

	func _text(pos: Vector2, txt: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
		draw_string(font, pos, txt, align, width, px, col)

	func _get_hit_rects() -> Array[Dictionary]:
		var list: Array[Dictionary] = [
			{"id": "fullscreen_toggle", "rect": Rect2(VP_W - 134, 14, 114, 38)},
			{"id": "tab_0", "rect": Rect2(20, 66, 224, 32)},
			{"id": "tab_1", "rect": Rect2(252, 66, 224, 32)},
			{"id": "tab_2", "rect": Rect2(484, 66, 224, 32)},
			{"id": "tab_3", "rect": Rect2(716, 66, 224, 32)},
		]
		if active_tab == 0:
			list.append({"id": "btn_units", "rect": Rect2(322, 396, 152, 34)})
			list.append({"id": "btn_diag", "rect": Rect2(486, 396, 156, 34)})
		elif active_tab == 1:
			list.append({"id": "btn_rcs_mode", "rect": Rect2(510, 152, 416, 52)})
			list.append({"id": "btn_cryo_vent", "rect": Rect2(510, 224, 416, 52)})
			list.append({"id": "btn_units", "rect": Rect2(510, 296, 416, 52)})
		elif active_tab == 2:
			list.append({"id": "btn_lights", "rect": Rect2(510, 152, 416, 52)})
			list.append({"id": "btn_scrubber", "rect": Rect2(510, 224, 416, 52)})
			list.append({"id": "btn_hatch_check", "rect": Rect2(510, 296, 416, 52)})
		elif active_tab == 3:
			list.append({"id": "btn_nav_vec", "rect": Rect2(510, 152, 416, 52)})
			list.append({"id": "btn_coords", "rect": Rect2(510, 224, 416, 52)})
			list.append({"id": "btn_diag", "rect": Rect2(510, 296, 416, 52)})
		return list

	func find_control_at(px: Vector2) -> String:
		for item in _get_hit_rects():
			var r: Rect2 = item["rect"]
			if r.has_point(px):
				return str(item["id"])
		return ""

	func handle_tap(uv: Vector2, is_fs: bool) -> Dictionary:
		var px := Vector2(clampf(uv.x, 0.0, 1.0) * VP_W, clampf(uv.y, 0.0, 1.0) * VP_H)
		var ctrl := find_control_at(px)
		hover_px = px
		hovered_ctrl_id = ctrl
		if ctrl.is_empty():
			return {"action": "open" if not is_fs else "noop", "ctrl": "", "state": ""}

		last_pressed_id = ctrl
		last_press_ms = Time.get_ticks_msec()

		if ctrl == "fullscreen_toggle":
			return {"action": "close" if is_fs else "open", "ctrl": ctrl, "state": "CLOSE" if is_fs else "OPEN"}
		elif ctrl.begins_with("tab_"):
			var idx := int(ctrl.trim_prefix("tab_"))
			active_tab = clampi(idx, 0, TAB_NAMES.size() - 1)
			return {"action": "control", "ctrl": ctrl, "state": TAB_NAMES[active_tab]}
		elif ctrl == "btn_units":
			prop_units_imperial = not prop_units_imperial
			return {"action": "control", "ctrl": ctrl, "state": "PSI/K" if prop_units_imperial else "KPA/C"}
		elif ctrl == "btn_rcs_mode":
			rcs_mode_idx = (rcs_mode_idx + 1) % RCS_MODES.size()
			return {"action": "control", "ctrl": ctrl, "state": RCS_MODES[rcs_mode_idx]}
		elif ctrl == "btn_cryo_vent":
			cryo_vent_auto = not cryo_vent_auto
			return {"action": "control", "ctrl": ctrl, "state": "AUTO" if cryo_vent_auto else "STANDBY"}
		elif ctrl == "btn_lights":
			cabin_lights_idx = (cabin_lights_idx + 1) % LIGHT_MODES.size()
			return {"action": "control", "ctrl": ctrl, "state": LIGHT_MODES[cabin_lights_idx]}
		elif ctrl == "btn_scrubber":
			o2_scrubber_primary = not o2_scrubber_primary
			return {"action": "control", "ctrl": ctrl, "state": "PRIMARY" if o2_scrubber_primary else "BACKUP"}
		elif ctrl == "btn_hatch_check":
			var kp := str(telemetry.get("cabin_pressure_kpa", "101.2"))
			var met := str(telemetry.get("met", "T+02:14:38"))
			hatch_check_note = "VERIFIED · %s KPA @ %s" % [kp, met]
			return {"action": "control", "ctrl": ctrl, "state": hatch_check_note}
		elif ctrl == "btn_nav_vec":
			nav_vector_idx = (nav_vector_idx + 1) % NAV_VECTORS.size()
			return {"action": "control", "ctrl": ctrl, "state": NAV_VECTORS[nav_vector_idx]}
		elif ctrl == "btn_coords":
			show_coords_overlay = not show_coords_overlay
			return {"action": "control", "ctrl": ctrl, "state": "POLE COORDS" if show_coords_overlay else "TELEMETRY"}
		elif ctrl == "btn_diag":
			var met_d := str(telemetry.get("met", "T+02:14:38"))
			diag_note = "NOMINAL @ %s" % met_d
			return {"action": "control", "ctrl": ctrl, "state": diag_note}

		return {"action": "open" if not is_fs else "noop", "ctrl": ctrl, "state": ""}

	func _format_press_val() -> String:
		var kpa := float(telemetry.get("prop_press_kpa", 6120.0))
		if prop_units_imperial:
			return "%.0f PSI" % (kpa * 0.145038)
		return "%.0f KPA" % kpa

	func _format_temp_val() -> String:
		var tc := float(telemetry.get("prop_temp_c", -162.0))
		if prop_units_imperial:
			return "%.1f K" % (tc + 273.15)
		return "%.1f °C" % tc

	func _draw_button(rect: Rect2, label: String, value_txt: String, ctrl_id: String, active_tint: bool = false, compact: bool = false) -> void:
		var hovered := hovered_ctrl_id == ctrl_id
		var flashed := (last_pressed_id == ctrl_id) and (Time.get_ticks_msec() - last_press_ms < 260)
		var fill := ACCENT_FLASH if flashed else (ACCENT_BG if (active_tint or hovered) else Color(0.04, 0.065, 0.11, 0.52))
		var border := ACCENT if (hovered or active_tint or flashed) else LINE_EDGE
		var bw := 2.0 if (hovered or active_tint or flashed) else 1.2
		draw_rect(rect, fill, true)
		draw_rect(rect, border, false, bw)
		if compact:
			var disp_txt := label if value_txt.is_empty() else ("%s: %s" % [label, value_txt])
			_text(Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + 5.5), disp_txt, 15, TEXT_MAIN if (hovered or active_tint) else TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)
		else:
			if value_txt.is_empty():
				_text(Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + 6.5), label, 18, TEXT_MAIN if (hovered or active_tint) else LINE_BRIGHT, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)
			else:
				_text(Vector2(rect.position.x + 18, rect.position.y + rect.size.y * 0.5 + 6.5), label, 17, TEXT_DIM)
				_text(Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + 6.5), value_txt, 18, ACCENT if active_tint else TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 18)

	func _bar(rect: Rect2, pct: float, label: String, val_txt: String, label_px: int = 16) -> void:
		_text(Vector2(rect.position.x, rect.position.y - 6), label, label_px, TEXT_DIM)
		_text(Vector2(rect.position.x, rect.position.y - 6), val_txt, label_px, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x)
		draw_rect(rect, Color(0.08, 0.12, 0.18, 0.65), true)
		var fill_w := rect.size.x * clampf(pct / 100.0, 0.0, 1.0)
		draw_rect(Rect2(rect.position, Vector2(fill_w, rect.size.y)), ACCENT, true)
		draw_rect(rect, LINE_DIM, false, 1.0)

	func _att_dial(center: Vector2, radius: float, label: String, deg_str: String, deg_val: float) -> void:
		draw_arc(center, radius, -PI * 1.15, PI * 0.15, 32, LINE_DIM, 2.0, true)
		var frac := clampf((deg_val + 10.0) / 20.0, 0.0, 1.0)
		var end_ang := lerpf(-PI * 1.15, PI * 0.15, frac)
		draw_arc(center, radius, -PI * 0.5, end_ang, 20, ACCENT, 3.0, true)
		_text(Vector2(center.x - radius, center.y - radius - 9), label, 13, TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0)
		_text(Vector2(center.x - radius, center.y + 7), deg_str + "°", 18, TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0)

	func _draw_dome(cx: float, y_edge: float, y_apex: float, hw: float, col: Color, width: float = 1.2) -> void:
		var pts := PackedVector2Array()
		var segs := 14
		for i in range(segs + 1):
			var u := -1.0 + 2.0 * float(i) / float(segs)
			var y := lerpf(y_edge, y_apex, sqrt(maxf(0.0, 1.0 - u * u)))
			pts.append(Vector2(cx + u * hw, y))
		draw_polyline(pts, col, width, true)

	func _draw_hls_wireframe(cx: float, _cy: float) -> void:
		# True Starship HLS proportions (~52.1 m x 9.0 m, ~5.72:1 aspect):
		# Nosecone docking + header tank, crew cabin + window band, upper thruster ring,
		# CH4 main tank (upper), larger LOX main tank (lower, ~3.6:1 O/F mass), Raptor bay, legs.
		var top_y := 116.0
		var shoulder_y := 166.0
		var bot_y := 362.0
		var hw := 21.5
		var cabin_top := 166.0
		var cabin_bot := 204.0
		var ring_bot := 213.0
		var common_y := 267.0
		var aft_dome_y := 338.0

		var lox_pct := clampf(float(telemetry.get("lox_pct", 78.4)) / 100.0, 0.0, 1.0)
		var ch4_pct := clampf(float(telemetry.get("ch4_pct", 82.1)) / 100.0, 0.0, 1.0)

		# Live propellant fill tint behind internal tank structure
		var ch4_h := (common_y - ring_bot) * ch4_pct
		if ch4_h > 1.0:
			draw_rect(Rect2(cx - hw + 2.0, common_y - ch4_h, (hw - 2.0) * 2.0, ch4_h), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.14), true)
		var lox_h := (aft_dome_y - common_y) * lox_pct
		if lox_h > 1.0:
			draw_rect(Rect2(cx - hw + 2.0, aft_dome_y - lox_h, (hw - 2.0) * 2.0, lox_h), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.22), true)

		# Smooth tangent-ogive nosecone + cylindrical hull outline
		var hull_pts := PackedVector2Array()
		var n_segs := 8
		for i in range(n_segs, -1, -1):
			var frac := float(i) / float(n_segs)
			var rx := hw * pow(sin(frac * PI * 0.5), 0.85)
			hull_pts.append(Vector2(cx - rx, lerpf(top_y, shoulder_y, frac)))
		for i in range(1, n_segs + 1):
			var frac := float(i) / float(n_segs)
			var rx := hw * pow(sin(frac * PI * 0.5), 0.85)
			hull_pts.append(Vector2(cx + rx, lerpf(top_y, shoulder_y, frac)))
		hull_pts.append(Vector2(cx + hw, bot_y))
		hull_pts.append(Vector2(cx - hw, bot_y))
		hull_pts.append(Vector2(cx - hw, shoulder_y))
		draw_polyline(hull_pts, LINE_BRIGHT, 1.5, true)

		# Docking collar tick at nose apex
		draw_line(Vector2(cx - 4.0, top_y), Vector2(cx + 4.0, top_y), LINE_BRIGHT, 2.0)

		# Nosecone Header Tank (ovoid dome-capped tank near tip, ~18 m^3 baseline)
		var hdr_pts := PackedVector2Array()
		var hdr_cx := cx
		var hdr_cy := 138.0
		var hdr_rx := 8.5
		var hdr_ry := 10.0
		for i in range(20):
			var a := float(i) * TAU / 20.0
			hdr_pts.append(Vector2(hdr_cx + cos(a) * hdr_rx, hdr_cy + sin(a) * hdr_ry))
		draw_colored_polygon(hdr_pts, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.28))
		hdr_pts.append(hdr_pts[0])
		draw_polyline(hdr_pts, LINE_BRIGHT, 1.2, true)

		# Crew Cabin (multi-deck pressurized hab + panoramic window band ticks)
		draw_rect(Rect2(cx - hw + 2.0, cabin_top, (hw - 2.0) * 2.0, cabin_bot - cabin_top), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.22), true)
		draw_rect(Rect2(cx - hw + 2.0, cabin_top, (hw - 2.0) * 2.0, cabin_bot - cabin_top), ACCENT, false, 1.4)
		for wi in range(6):
			var wx := cx - 13.5 + float(wi) * 4.8
			draw_rect(Rect2(wx, cabin_top + 5.0, 3.0, 5.0), LINE_BRIGHT, true)

		# Mid-upper hot-gas landing thruster ring (dark contrast band + 3 thruster packs)
		draw_rect(Rect2(cx - hw + 0.5, cabin_bot, hw * 2.0 - 1.0, ring_bot - cabin_bot), Color(0.08, 0.11, 0.16), true)
		draw_line(Vector2(cx - hw, cabin_bot), Vector2(cx + hw, cabin_bot), LINE_BRIGHT, 1.2)
		draw_line(Vector2(cx - hw, ring_bot), Vector2(cx + hw, ring_bot), LINE_BRIGHT, 1.2)
		for tx in [-11.5, 0.0, 11.5]:
			draw_rect(Rect2(cx + tx - 2.5, cabin_bot + 2.5, 5.0, 4.0), LINE_DIM, true)

		# CH4 forward dome (top of upper main tank), common dome (curved up into CH4), LOX aft dome
		_draw_dome(cx, 221.0, 214.0, hw - 1.0, LINE_DIM, 1.2)
		_draw_dome(cx, 273.0, 265.0, hw - 1.0, LINE_BRIGHT, 1.3)
		_draw_dome(cx, 330.0, 339.0, hw - 1.0, LINE_DIM, 1.2)

		# Central CH4 downcomer running through the lower LOX tank to the Raptor bay
		draw_line(Vector2(cx, 265.0), Vector2(cx, 344.0), LINE_BRIGHT, 1.2)

		# Aft skirt & 3 Raptor engine bells inside bay
		for rx_off in [-9.0, 0.0, 9.0]:
			var bell := PackedVector2Array([
				Vector2(cx + rx_off - 2.0, 344.0),
				Vector2(cx + rx_off + 2.0, 344.0),
				Vector2(cx + rx_off + 4.0, 358.0),
				Vector2(cx + rx_off - 4.0, 358.0),
				Vector2(cx + rx_off - 2.0, 344.0),
			])
			draw_polyline(bell, LINE_DIM, 1.2, true)

		# Sleek HLS landing gear legs + inner struts + flat footpads
		for sgn in [-1.0, 1.0]:
			var hip := Vector2(cx + sgn * hw, 340.0)
			var foot := Vector2(cx + sgn * 35.0, 378.0)
			draw_line(hip, foot, LINE_BRIGHT, 1.6)
			draw_line(Vector2(cx + sgn * hw, 360.0), Vector2(cx + sgn * 31.0, 368.0), LINE_DIM, 1.2)
			draw_line(Vector2(cx + sgn * 31.0, 378.0), Vector2(cx + sgn * 39.0, 378.0), LINE_BRIGHT, 2.0)

		# Left callouts (x = 310..408, strictly inside column divider at 300)
		draw_line(Vector2(cx - 4.0, top_y), Vector2(414.0, 120.0), LINE_DIM, 1.0)
		_text(Vector2(310.0, 124.0), "DOCKING", 11, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 98.0)

		draw_line(Vector2(cx - hdr_rx, hdr_cy), Vector2(414.0, 141.0), LINE_DIM, 1.0)
		_text(Vector2(310.0, 145.0), "HEADER TANK", 11, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 98.0)

		draw_line(Vector2(cx - hw, cabin_bot + 4.5), Vector2(414.0, 208.5), LINE_DIM, 1.0)
		_text(Vector2(310.0, 212.5), "THRUSTER RING", 11, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 98.0)

		_text(Vector2(310.0, 282.0), "52 M × 9 M", 10, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 98.0)
		_text(Vector2(310.0, 296.0), "HLS · 3.6:1 O/F", 10, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 98.0)

		draw_line(Vector2(cx - hw, 351.0), Vector2(414.0, 350.0), LINE_DIM, 1.0)
		_text(Vector2(310.0, 354.0), "RAPTOR BAY", 11, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 98.0)

		# Right callouts (x = 548..652, strictly inside column divider at 660)
		draw_line(Vector2(cx + hw, 185.0), Vector2(542.0, 183.0), LINE_DIM, 1.0)
		_text(Vector2(548.0, 187.0), "UNIT BAY", 11, ACCENT)

		draw_line(Vector2(cx + hw, 241.0), Vector2(542.0, 242.0), LINE_DIM, 1.0)
		_text(Vector2(548.0, 246.0), "CH4 TANK", 11, TEXT_DIM)

		draw_line(Vector2(cx + hw, 304.0), Vector2(542.0, 304.0), LINE_DIM, 1.0)
		_text(Vector2(548.0, 308.0), "LOX TANK", 11, TEXT_DIM)

		draw_line(Vector2(cx + 39.0, 378.0), Vector2(542.0, 376.0), LINE_DIM, 1.0)
		_text(Vector2(548.0, 379.0), "LANDING GEAR", 11, TEXT_DIM)

	func _draw_overview_tab() -> void:
		draw_line(Vector2(300, 108), Vector2(300, 434), LINE_DIM, 1.0)
		_text(Vector2(26, 128), "PROPELLANT", 15, ACCENT)
		_text(Vector2(130, 128), "HDR 100%", 14, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 152.0)
		var lox_str := str(telemetry.get("lox_pct", "78.4"))
		var ch4_str := str(telemetry.get("ch4_pct", "82.1"))
		_bar(Rect2(26, 156, 256, 13), float(ch4_str), "CH4 (UPPER)", ch4_str + "%", 16)
		_bar(Rect2(26, 196, 256, 14), float(lox_str), "LOX (LOWER)", lox_str + "%", 16)
		_text(Vector2(26, 229), "PRESS", 15, TEXT_DIM)
		_text(Vector2(130, 229), _format_press_val(), 16, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 152.0)
		_text(Vector2(26, 250), "TEMP", 15, TEXT_DIM)
		_text(Vector2(130, 250), _format_temp_val(), 16, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 152.0)

		draw_line(Vector2(26, 265), Vector2(282, 265), LINE_DIM, 1.0)
		_text(Vector2(26, 285), "POWER", 15, ACCENT)
		var b1 := str(telemetry.get("batt1_pct", "98.2"))
		var b2 := str(telemetry.get("batt2_pct", "97.6"))
		_bar(Rect2(26, 312, 256, 11), float(b1), "BATT 1", b1 + "%", 16)
		_bar(Rect2(26, 348, 256, 11), float(b2), "BATT 2", b2 + "%", 16)

		draw_line(Vector2(26, 369), Vector2(282, 369), LINE_DIM, 1.0)
		_text(Vector2(26, 390), "BAY %s KPA · COOLANT %s%% · %s°C" % [
			str(telemetry.get("cabin_pressure_kpa", "101.2")),
			str(telemetry.get("cabin_o2_pct", "21.4")),
			str(telemetry.get("cabin_temp_c", "21.4")),
		], 14, TEXT_MAIN)
		_text(Vector2(26, 412), "HATCH %s · %s" % [
			str(telemetry.get("hatch_status", "SEALED")),
			str(telemetry.get("target_site", "SHACKLETON RIM")),
		], 13, TEXT_DIM)
		_text(Vector2(26, 432), "DIAG: %s" % diag_note, 13, ACCENT if diag_note != "STANDBY" else TEXT_DIM)

		_draw_hls_wireframe(478.0, 244.0)
		_draw_button(Rect2(322, 396, 152, 34), "UNITS", "PSI/K" if prop_units_imperial else "KPA/C", "btn_units", prop_units_imperial, true)
		_draw_button(Rect2(486, 396, 156, 34), "SYS CHECK", "", "btn_diag", diag_note != "STANDBY", true)

		draw_line(Vector2(660, 108), Vector2(660, 434), LINE_DIM, 1.0)
		_text(Vector2(680, 128), "ATTITUDE", 15, ACCENT)
		var p_str := str(telemetry.get("pitch_deg", "-2.4"))
		var r_str := str(telemetry.get("roll_deg", "+1.1"))
		var y_str := str(telemetry.get("yaw_deg", "-0.6"))
		_att_dial(Vector2(722, 180), 31.0, "PITCH", p_str, float(p_str))
		_att_dial(Vector2(812, 180), 31.0, "ROLL", r_str, float(r_str))
		_att_dial(Vector2(902, 180), 31.0, "YAW", y_str, float(y_str))

		draw_line(Vector2(680, 228), Vector2(936, 228), LINE_DIM, 1.0)
		_text(Vector2(680, 249), "ORBIT / NAVIGATION", 15, ACCENT)
		_text(Vector2(680, 272), "ALT", 15, TEXT_DIM)
		_text(Vector2(750, 272), "%s KM" % str(telemetry.get("altitude_km", "100.0")), 17, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 186.0)
		_text(Vector2(680, 294), "ORB VEL", 15, TEXT_DIM)
		_text(Vector2(750, 294), "%s M/S" % str(telemetry.get("orbital_vel_ms", "1633")), 17, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 186.0)
		_text(Vector2(680, 316), "INCL", 15, TEXT_DIM)
		_text(Vector2(750, 316), "%s°" % str(telemetry.get("inclination_deg", "89.9")), 17, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 186.0)

		draw_line(Vector2(680, 333), Vector2(936, 333), LINE_DIM, 1.0)
		_text(Vector2(680, 354), "UNIT MOBILITY", 15, ACCENT)
		_text(Vector2(680, 377), "STATE", 15, TEXT_DIM)
		_text(Vector2(750, 377), str(rig_status.get("mode", "STATIONARY")), 16, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 186.0)
		_text(Vector2(680, 399), "DRIFT", 15, TEXT_DIM)
		_text(Vector2(750, 399), "%.2f M/S" % float(rig_status.get("speed", 0.0)), 16, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 186.0)
		_text(Vector2(680, 421), "PERF", 15, TEXT_DIM)
		_text(Vector2(750, 421), "%d FPS · %s" % [
			int(rig_status.get("fps", 0)),
			str(rig_status.get("rail", "NO RAIL")),
		], 15, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 186.0)

	func _draw_propulsion_tab() -> void:
		draw_line(Vector2(482, 114), Vector2(482, 430), LINE_DIM, 1.0)
		_text(Vector2(30, 134), "STARSHIP TANK STACK (TOP → BOTTOM)", 14, ACCENT)
		var lox_str := str(telemetry.get("lox_pct", "78.4"))
		var ch4_str := str(telemetry.get("ch4_pct", "82.1"))
		_bar(Rect2(30, 166, 420, 12), 100.0, "HEADER TANK (NOSE · ~18 M³)", "100.0%", 14)
		_bar(Rect2(30, 208, 420, 18), float(ch4_str), "CH4 MAIN TANK (UPPER · ~260 T)", ch4_str + "%", 14)
		_bar(Rect2(30, 256, 420, 26), float(lox_str), "LOX MAIN TANK (LOWER · ~940 T · 3.6:1 O/F)", lox_str + "%", 14)

		draw_line(Vector2(30, 296), Vector2(450, 296), LINE_DIM, 1.0)
		_text(Vector2(30, 324), "MANIFOLD PRESSURE", 14, TEXT_DIM)
		_text(Vector2(240, 324), _format_press_val(), 20, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 210.0)
		_text(Vector2(30, 356), "BULK TANK TEMP", 14, TEXT_DIM)
		_text(Vector2(240, 356), _format_temp_val(), 20, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 210.0)
		_text(Vector2(30, 388), "BOIL-OFF RATE", 14, TEXT_DIM)
		_text(Vector2(240, 388), "0.00018 %/S (LOX)", 14, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 210.0)
		_text(Vector2(30, 418), "UNIT DISPLAY", 14, TEXT_DIM)
		_text(Vector2(240, 418), "IMPERIAL (PSI / K)" if prop_units_imperial else "METRIC (KPA / °C)", 14, ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, 210.0)

		_text(Vector2(510, 134), "TOUCH CONTROLS (LOCAL DISPLAY)", 14, ACCENT)
		_draw_button(Rect2(510, 152, 416, 52), "RCS MODE", RCS_MODES[rcs_mode_idx], "btn_rcs_mode", rcs_mode_idx != 0)
		_draw_button(Rect2(510, 224, 416, 52), "CRYO VENT", "AUTO" if cryo_vent_auto else "STANDBY", "btn_cryo_vent", not cryo_vent_auto)
		_draw_button(Rect2(510, 296, 416, 52), "UNITS", "ALT (PSI/K)" if prop_units_imperial else "METRIC (KPA/°C)", "btn_units", prop_units_imperial)

		draw_rect(Rect2(510, 368, 416, 58), Color(0.036, 0.05, 0.078), true)
		draw_rect(Rect2(510, 368, 416, 58), LINE_DIM, false, 1.0)
		_text(Vector2(526, 392), "ACTIVE PROFILE:  RCS %s  ·  VENT %s" % [RCS_MODES[rcs_mode_idx], "AUTO" if cryo_vent_auto else "STANDBY"], 13, TEXT_MAIN)
		_text(Vector2(526, 414), "SHIPSTATE READ-ONLY (LIVE TELEMETRY STREAM)", 11, TEXT_DIM)

	func _draw_eclss_tab() -> void:
		draw_line(Vector2(482, 114), Vector2(482, 430), LINE_DIM, 1.0)
		_text(Vector2(30, 134), "CABIN ECLSS & POWER", 15, ACCENT)
		_text(Vector2(30, 170), "CABIN PRESSURE", 14, TEXT_DIM)
		_text(Vector2(240, 170), "%s KPA" % str(telemetry.get("cabin_pressure_kpa", "101.2")), 18, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 210.0)
		_text(Vector2(30, 200), "BAY PRESS / COOLANT", 14, TEXT_DIM)
		_text(Vector2(240, 200), "%s KPA / %s%%" % [str(telemetry.get("cabin_pressure_kpa", "101.2")), str(telemetry.get("cabin_o2_pct", "21.4"))], 17, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 210.0)
		_text(Vector2(30, 230), "CABIN TEMP", 14, TEXT_DIM)
		_text(Vector2(240, 230), "%s °C" % str(telemetry.get("cabin_temp_c", "21.4")), 18, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 210.0)
		_text(Vector2(30, 260), "BUS VOLTAGE / LOAD", 14, TEXT_DIM)
		_text(Vector2(240, 260), "%s V  ·  %s KW" % [str(telemetry.get("bus_voltage_v", "28.4")), str(telemetry.get("bus_load_kw", "1.24"))], 16, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 210.0)

		var b1 := str(telemetry.get("batt1_pct", "98.2"))
		var b2 := str(telemetry.get("batt2_pct", "97.6"))
		_bar(Rect2(30, 298, 420, 16), float(b1), "BATTERY 1", b1 + "%", 14)
		_bar(Rect2(30, 344, 420, 16), float(b2), "BATTERY 2", b2 + "%", 14)

		_text(Vector2(30, 392), "HATCH STATUS:  %s" % str(telemetry.get("hatch_status", "SEALED")), 14, TEXT_MAIN)
		_text(Vector2(30, 418), "SEAL CHECK:  %s" % hatch_check_note, 13, ACCENT if hatch_check_note != "NOT RUN" else TEXT_DIM)

		_text(Vector2(510, 134), "CABIN CONTROLS (LOCAL DISPLAY)", 14, ACCENT)
		_draw_button(Rect2(510, 152, 416, 52), "CABIN LIGHTS", LIGHT_MODES[cabin_lights_idx], "btn_lights", cabin_lights_idx != 0)
		_draw_button(Rect2(510, 224, 416, 52), "THERMAL LOOP", "PRIMARY" if o2_scrubber_primary else "BACKUP", "btn_scrubber", not o2_scrubber_primary)
		_draw_button(Rect2(510, 296, 416, 52), "RUN HATCH SEAL CHECK", "", "btn_hatch_check", hatch_check_note != "NOT RUN")

		draw_rect(Rect2(510, 368, 416, 58), Color(0.036, 0.05, 0.078), true)
		draw_rect(Rect2(510, 368, 416, 58), LINE_DIM, false, 1.0)
		_text(Vector2(526, 392), "LIGHTS: %s  ·  SCRUBBER: %s" % [LIGHT_MODES[cabin_lights_idx], "PRIMARY" if o2_scrubber_primary else "BACKUP"], 13, TEXT_MAIN)
		_text(Vector2(526, 414), "DOCKING RING PRESSURE VERIFIED NOMINAL", 11, TEXT_DIM)

	func _draw_guidance_tab() -> void:
		draw_line(Vector2(482, 114), Vector2(482, 430), LINE_DIM, 1.0)
		_text(Vector2(30, 134), "ATTITUDE & POLAR ORBIT", 15, ACCENT)
		var p_str := str(telemetry.get("pitch_deg", "-2.4"))
		var r_str := str(telemetry.get("roll_deg", "+1.1"))
		var y_str := str(telemetry.get("yaw_deg", "-0.6"))
		_att_dial(Vector2(102, 200), 40.0, "PITCH", p_str, float(p_str))
		_att_dial(Vector2(240, 200), 40.0, "ROLL", r_str, float(r_str))
		_att_dial(Vector2(378, 200), 40.0, "YAW", y_str, float(y_str))

		draw_line(Vector2(30, 260), Vector2(450, 260), LINE_DIM, 1.0)
		_text(Vector2(30, 290), "ORBIT ALT / VEL", 14, TEXT_DIM)
		_text(Vector2(220, 290), "%s KM  ·  %s M/S" % [str(telemetry.get("altitude_km", "100.0")), str(telemetry.get("orbital_vel_ms", "1633"))], 16, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 230.0)
		_text(Vector2(30, 320), "INCLINATION", 14, TEXT_DIM)
		_text(Vector2(220, 320), "%s°" % str(telemetry.get("inclination_deg", "89.9")), 16, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 230.0)
		_text(Vector2(30, 350), "UNIT MOBILITY", 14, TEXT_DIM)
		_text(Vector2(220, 350), "%s · %.2f M/S" % [str(rig_status.get("mode", "STATIONARY")), float(rig_status.get("speed", 0.0))], 15, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 230.0)
		_text(Vector2(30, 380), "PERF / RAIL", 14, TEXT_DIM)
		_text(Vector2(200, 380), "%d FPS · %s" % [int(rig_status.get("fps", 0)), str(rig_status.get("rail", "NO RAIL"))], 13, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 250.0)
		if show_coords_overlay:
			_text(Vector2(30, 416), "SITE: 89.9°S 0.0°E · LOLA 5m DEM · MOON_ME", 13, ACCENT)
		else:
			_text(Vector2(30, 416), "TARGET: %s" % str(telemetry.get("target_site", "SHACKLETON RIM")), 13, TEXT_DIM)

		_text(Vector2(510, 134), "GUIDANCE CONTROLS (LOCAL DISPLAY)", 14, ACCENT)
		_draw_button(Rect2(510, 152, 416, 52), "NAV VECTOR", NAV_VECTORS[nav_vector_idx], "btn_nav_vec", nav_vector_idx != 0)
		_draw_button(Rect2(510, 224, 416, 52), "SITE DATA", "POLE COORDS" if show_coords_overlay else "TELEMETRY", "btn_coords", show_coords_overlay)
		_draw_button(Rect2(510, 296, 416, 52), "RUN GUIDANCE CHECK", "", "btn_diag", diag_note != "STANDBY")

		draw_rect(Rect2(510, 368, 416, 58), Color(0.036, 0.05, 0.078), true)
		draw_rect(Rect2(510, 368, 416, 58), LINE_DIM, false, 1.0)
		_text(Vector2(526, 392), "VECTOR: %s  ·  DIAG: %s" % [NAV_VECTORS[nav_vector_idx], diag_note], 13, TEXT_MAIN)
		_text(Vector2(526, 414), "SOUTH POLE TERMINATOR VIEW: NASA GIBS (RECENT)", 11, TEXT_DIM)

	func _draw() -> void:
		draw_rect(Rect2(0, 0, VP_W, VP_H), BG, true)
		if is_fullscreen:
			var sheen := PackedVector2Array([
				Vector2(0, 0), Vector2(VP_W * 0.50, 0),
				Vector2(VP_W * 0.20, VP_H), Vector2(0, VP_H)
			])
			draw_colored_polygon(sheen, Color(0.75, 0.86, 1.0, 0.05))
			draw_rect(Rect2(0, 0, VP_W, 28), Color(0.80, 0.90, 1.0, 0.045), true)
		draw_rect(Rect2(2, 2, VP_W - 4, VP_H - 4), ACCENT if is_fullscreen else LINE_EDGE, false, 2.5 if is_fullscreen else 1.5)

		# Header bar
		draw_line(Vector2(20, 60), Vector2(VP_W - 20, 60), LINE_DIM, 1.0)
		draw_rect(Rect2(20, 18, 4, 28), ACCENT, true)
		_text(Vector2(36, 38), "SHACKLETON 2030", 25, TEXT_MAIN)
		_text(Vector2(36, 55), "HLS UNIT DISPLAY  ·  %s" % role_title, 13, TEXT_DIM)

		var met := str(telemetry.get("met", "T+02:14:38"))
		_text(Vector2(350, 38), met, 23, TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER, 220.0)
		_text(Vector2(350, 55), "MISSION ELAPSED", 12, TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, 220.0)

		draw_circle(Vector2(VP_W - 294, 32), 4.5, ACCENT)
		_text(Vector2(VP_W - 282, 37), "%s MODE" % str(telemetry.get("computer_mode", "LOCAL")), 15, TEXT_MAIN)
		_text(Vector2(VP_W - 282, 54), "LLO %s KM" % str(telemetry.get("altitude_km", "100.0")), 12, TEXT_DIM)

		_draw_button(
			Rect2(VP_W - 134, 14, 114, 38),
			"[ X CLOSE ]" if is_fullscreen else "[ EXPAND ]",
			"",
			"fullscreen_toggle",
			is_fullscreen,
			true
		)

		# Interactive tab strip
		var tab_xs := [20.0, 252.0, 484.0, 716.0]
		for i in range(TAB_NAMES.size()):
			var tid := "tab_%d" % i
			_draw_button(Rect2(tab_xs[i], 66, 224, 32), TAB_NAMES[i], "", tid, active_tab == i, true)

		# Active page body (y = 106..436)
		if active_tab == 0:
			_draw_overview_tab()
		elif active_tab == 1:
			_draw_propulsion_tab()
		elif active_tab == 2:
			_draw_eclss_tab()
		else:
			_draw_guidance_tab()

		# Bottom full-width Ship's Computer caption band
		var cap_rect := Rect2(20, 446, VP_W - 40, 130)
		draw_rect(cap_rect, ACCENT_BG if caption_active else Color(0.036, 0.05, 0.078), true)
		draw_rect(cap_rect, ACCENT if caption_active else LINE_DIM, false, 2.0 if caption_active else 1.0)
		draw_rect(Rect2(20, 446, 6, 130), ACCENT if caption_active else LINE_DIM, true)

		var hdr_lbl := "SHIP COMPUTER  ·  ACTIVE" if caption_active else "SHIP COMPUTER  ·  STANDBY"
		_text(Vector2(42, 474), hdr_lbl, 15, ACCENT if caption_active else TEXT_DIM)
		if caption_active and not caption_id.is_empty():
			_text(Vector2(VP_W - 240, 474), caption_id.to_upper(), 13, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 200.0)

		var shown := caption_text if not caption_text.is_empty() else "LOCAL MODE · AWAITING CREW INPUT"
		var txt_col := TEXT_MAIN if caption_active else TEXT_DIM
		_draw_wrapped_caption(shown, Vector2(42, 504), VP_W - 86, 25 if controls_hint.is_empty() else 22, 30 if controls_hint.is_empty() else 27, txt_col)

		if not controls_hint.is_empty():
			draw_line(Vector2(42, 542), Vector2(VP_W - 42, 542), LINE_DIM, 1.0)
			_text(Vector2(42, 565), controls_hint, 16, ACCENT)

		# Subtle real-data credit line ("recent", never "today's" per PRD §A4)
		_text(Vector2(24, 593), "EARTH IMAGERY: NASA GIBS (RECENT)   ·   LUNAR TERRAIN: NASA GSFC PGDA / LRO LOLA", 10, TEXT_DIM)

		# Hover reticle ring + dot when aimed
		if hover_px.x >= 0.0 and hover_px.y >= 0.0:
			draw_arc(hover_px, 8.0, 0.0, TAU, 16, ACCENT, 1.8, true)
			draw_circle(hover_px, 2.2, TEXT_MAIN)

	func _draw_wrapped_caption(text: String, origin: Vector2, max_w: float, px: int, line_h: float, col: Color) -> void:
		var words := text.split(" ")
		var lines: Array[String] = []
		var cur := ""
		for w in words:
			var candidate := w if cur.is_empty() else (cur + " " + w)
			if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_w:
				cur = candidate
			else:
				if not cur.is_empty():
					lines.append(cur)
				cur = w
		if not cur.is_empty():
			lines.append(cur)
		var use_px := px if lines.size() <= 2 else 20
		var use_lh := line_h if lines.size() <= 2 else 26.0
		var y0 := origin.y if lines.size() <= 2 else origin.y - 6.0
		for i in range(mini(lines.size(), 3)):
			_text(Vector2(origin.x, y0 + float(i) * use_lh), lines[i], use_px, col)


func build(id: String, role: String, p_screen_size: Vector2 = Vector2(1.06, 0.66)) -> void:
	display_id = id
	role_title = role
	screen_size = p_screen_size
	name = id

	# Add SubViewport to tree BEFORE binding its texture so GLES3 allocates cleanly.
	# In-world displays render at INWORLD_VP_SCALE (0.5x) with 2D override so layout/fonts stay identical.
	_viewport = SubViewport.new()
	_viewport.name = "DisplayVP"
	_viewport.size = Vector2i(int(VP_W * INWORLD_VP_SCALE), int(VP_H * INWORLD_VP_SCALE))
	_viewport.size_2d_override = Vector2i(VP_W, VP_H)
	_viewport.size_2d_override_stretch = true
	_viewport.transparent_bg = false
	_viewport.disable_3d = true
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)

	_canvas = _CrewDisplayCanvas.new()
	_canvas.role_title = role_title
	_viewport.add_child(_canvas)

	# Thin metallic mounting post stub behind display
	var mount := MeshInstance3D.new()
	var mount_mesh := BoxMesh.new()
	mount_mesh.size = Vector3(0.14, 0.14, 0.18)
	var mount_mat := StandardMaterial3D.new()
	mount_mat.albedo_color = Color(0.28, 0.31, 0.36)
	mount_mat.roughness = 0.45
	mount_mat.metallic = 0.72
	mount.mesh = mount_mesh
	mount.material_override = mount_mat
	mount.position = Vector3(0.0, 0.0, -0.11)
	add_child(mount)

	# Unshaded glassmorphic screen quad facing +Z in local space (sheen & edge rendered in canvas)
	var quad := QuadMesh.new()
	quad.size = screen_size
	var scr_mat := StandardMaterial3D.new()
	scr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	scr_mat.albedo_texture = _viewport.get_texture()
	scr_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_screen_mesh = MeshInstance3D.new()
	_screen_mesh.name = "ScreenQuad"
	_screen_mesh.mesh = quad
	_screen_mesh.material_override = scr_mat
	_screen_mesh.position = Vector3(0.0, 0.0, 0.002)
	add_child(_screen_mesh)


# Visual Pass (0.2.1): display glass + proper bezel. Visual only — the screen texture,
# collider, hit-testing and content are untouched.
func _build_glass_and_lip() -> void:
	# Cover glass: near-transparent, very smooth, so the window sun leaves a faint sheen.
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.02, 0.03, 0.05, 0.06)
	glass_mat.roughness = 0.06
	glass_mat.metallic = 0.0
	glass_mat.metallic_specular = 1.0
	glass_mat.shadows_disabled = true
	var gq := QuadMesh.new()
	gq.size = screen_size
	var glass := MeshInstance3D.new()
	glass.name = "CoverGlass"
	glass.mesh = gq
	glass.material_override = glass_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = Vector3(0.0, 0.0, 0.006)
	add_child(glass)

	# Raised graphite lip framing the glass (sits just outside the active screen area).
	var lip_mat := StandardMaterial3D.new()
	lip_mat.albedo_color = Color(0.13, 0.145, 0.17)
	lip_mat.roughness = 0.34
	lip_mat.metallic = 0.62
	var lw := 0.022
	var hx := screen_size.x * 0.5
	var hy := screen_size.y * 0.5
	var strips := [
		[Vector3(screen_size.x + 2.0 * lw, lw, 0.014), Vector3(0.0, hy + lw * 0.5, 0.004)],
		[Vector3(screen_size.x + 2.0 * lw, lw, 0.014), Vector3(0.0, -hy - lw * 0.5, 0.004)],
		[Vector3(lw, screen_size.y, 0.014), Vector3(-hx - lw * 0.5, 0.0, 0.004)],
		[Vector3(lw, screen_size.y, 0.014), Vector3(hx + lw * 0.5, 0.0, 0.004)],
	]
	for st in strips:
		var bm := BoxMesh.new()
		bm.size = st[0]
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = lip_mat
		mi.position = st[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func get_screen_size() -> Vector2:
	return screen_size


func get_viewport_texture() -> ViewportTexture:
	return _viewport.get_texture()


func get_wall_collider_dict() -> Dictionary:
	var box_center := global_transform * Vector3(0.0, 0.0, -0.025)
	return {
		"id": display_id,
		"shape": "box",
		"transform": Transform3D(global_transform.basis.orthonormalized(), box_center),
		"half_extents": Vector3(screen_size.x * 0.5 + 0.03, screen_size.y * 0.5 + 0.03, 0.095),
	}


func _trigger_redraw(force: bool = false) -> void:
	if not _canvas or not _viewport:
		return
	if not force and not _canvas.is_fullscreen:
		var now_ms := Time.get_ticks_msec()
		if now_ms - _last_inworld_redraw_ms < INWORLD_REDRAW_MIN_MS:
			return
		_last_inworld_redraw_ms = now_ms
	_canvas.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_fullscreen(enabled: bool) -> void:
	if not _canvas or not _viewport:
		return
	if _canvas.is_fullscreen == enabled:
		return
	_canvas.is_fullscreen = enabled
	if enabled:
		_viewport.size = Vector2i(VP_W, VP_H)
		_viewport.size_2d_override = Vector2i.ZERO
		_viewport.size_2d_override_stretch = false
	else:
		_viewport.size = Vector2i(int(VP_W * INWORLD_VP_SCALE), int(VP_H * INWORLD_VP_SCALE))
		_viewport.size_2d_override = Vector2i(VP_W, VP_H)
		_viewport.size_2d_override_stretch = true
	_trigger_redraw(true)


func set_hover_uv(uv: Vector2) -> void:
	if not _canvas:
		return
	var next_px := Vector2(clampf(uv.x, 0.0, 1.0) * VP_W, clampf(uv.y, 0.0, 1.0) * VP_H)
	var next_id := _canvas.find_control_at(next_px)
	var moved := _canvas.hover_px.x < 0.0 or next_px.distance_to(_canvas.hover_px) >= 6.0
	if next_id != _canvas.hovered_ctrl_id or moved:
		_canvas.hover_px = next_px
		_canvas.hovered_ctrl_id = next_id
		_trigger_redraw(_canvas.is_fullscreen)


func clear_hover() -> void:
	if not _canvas:
		return
	if _canvas.hover_px.x >= 0.0 or not _canvas.hovered_ctrl_id.is_empty():
		_canvas.hover_px = Vector2(-1.0, -1.0)
		_canvas.hovered_ctrl_id = ""
		_trigger_redraw(_canvas.is_fullscreen)


func handle_tap(uv: Vector2, is_fs: bool) -> Dictionary:
	if not _canvas:
		return {"action": "noop", "ctrl": "", "state": ""}
	var res := _canvas.handle_tap(uv, is_fs)
	if str(res.get("action", "")) == "control":
		print("[DISPLAY] TAP id=%s ctrl=%s state=%s fs=%s" % [
			display_id, str(res.get("ctrl", "")), str(res.get("state", "")), str(is_fs)
		])
	_trigger_redraw(true)
	return res


func _process(_delta: float) -> void:
	if _dirty_frames > 0:
		_dirty_frames -= 1
		_trigger_redraw(true)


func update_state(telemetry: Dictionary, rig_status: Dictionary) -> void:
	if not _canvas:
		return
	_canvas.telemetry = telemetry
	_canvas.rig_status = rig_status
	_trigger_redraw(_canvas.is_fullscreen)


func set_caption(id: String, text: String, active: bool) -> void:
	if not _canvas:
		return
	_canvas.caption_id = id
	_canvas.caption_text = text
	_canvas.caption_active = active
	_trigger_redraw(true)


func set_controls_hint(hint: String) -> void:
	if not _canvas:
		return
	if _canvas.controls_hint == hint:
		return
	_canvas.controls_hint = hint
	_trigger_redraw(true)
