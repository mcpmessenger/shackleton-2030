# Shackleton 2030 — One Console Kit (0.11.0).
# Single intelligent spacecraft console instantiated across all 6 placements:
# Float Cabin, Deck 1, Deck 2 Bay, Airlock Chamber, Elevator Platform, and LTV Rover.
class_name ConsoleKit
extends Node3D

signal button_pressed(btn_id: String)
signal action_requested(action_id: String)
signal page_changed(page_id: String)

const REFRESH_INTERVAL_SEC := 0.25  # ~4 Hz max refresh
const STATUS_NOMINAL := Color(0.18, 0.88, 0.45)
const STATUS_CAUTION := Color(0.98, 0.68, 0.14)
const STATUS_WARNING := Color(0.96, 0.26, 0.24)
const ACCENT := Color(0.24, 0.78, 0.98)

class ConsoleCanvas extends Control:
	var kit: ConsoleKit = null
	var page := "SYS"
	var pages: Array[String] = ["SYS", "AIRLOCK", "ELEVATOR", "MAP", "OPS", "COMMS"]
	var location_name := "CONSOLE"
	var state: Dictionary = {}
	var registry: ActionRegistry = null
	var hover_id := ""
	var hover_px := Vector2(-1.0, -1.0)
	var is_fullscreen := false
	var _btns: Array[Dictionary] = []

	func _init(w: int, h: int, owner_kit: ConsoleKit) -> void:
		kit = owner_kit
		custom_minimum_size = Vector2(w, h)
		size = Vector2(w, h)

	func _t(pos: Vector2, txt: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
		var f := ThemeDB.fallback_font
		draw_string(f, pos + Vector2(0, px), txt, align, width, px, col)

	func _add_btn(id: String, label: String, rect: Rect2, accent: bool = false, enabled: bool = true) -> void:
		_btns.append({"id": id, "label": label, "rect": rect, "accent": accent, "enabled": enabled})

	func find_button(uv: Vector2) -> String:
		var p := Vector2(uv.x * size.x, uv.y * size.y)
		for b in _btns:
			if (b["rect"] as Rect2).has_point(p):
				return str(b["id"])
		return ""

	func _draw() -> void:
		_btns.clear()
		var W := size.x
		var H := size.y
		var font := ThemeDB.fallback_font

		# Outer dark hull frame & subtle grid
		draw_rect(Rect2(0, 0, W, H), Color(0.032, 0.048, 0.072, 0.96))
		draw_rect(Rect2(2, 2, W - 4, H - 4), Color(0.16, 0.44, 0.66, 0.85), false, 2.0)

		# Shared Header: Location name, Mission Clock, Status Lamp, Fullscreen toggle
		var hdr_h := 40.0
		draw_rect(Rect2(4, 4, W - 8, hdr_h), Color(0.055, 0.088, 0.135, 1.0))
		draw_line(Vector2(4, hdr_h + 4), Vector2(W - 4, hdr_h + 4), Color(0.20, 0.56, 0.80, 0.7), 1.5)

		var status_lvl := str(state.get("status_level", "nominal"))
		var lamp_col := STATUS_NOMINAL
		if status_lvl == "warning":
			lamp_col = STATUS_WARNING
		elif status_lvl == "caution":
			lamp_col = STATUS_CAUTION
		draw_circle(Vector2(18, 24), 6.5, lamp_col)
		_t(Vector2(32, 12), location_name, 16, Color(0.92, 0.96, 1.0))
		var clk := str(state.get("clock", "T+00:00:00"))
		_t(Vector2(W - 220, 14), clk, 14, Color(0.68, 0.84, 0.96), HORIZONTAL_ALIGNMENT_RIGHT, 115.0)
		if not kit.texture_only:
			var fs_r := Rect2(W - 96, 8, 86, 30)
			_add_btn("fullscreen_toggle", "[ X ]" if is_fullscreen else "[ + ]", fs_r, false, true)

		# Shared Page Tabs
		var tab_y := hdr_h + 8.0
		var tab_h := 28.0
		var n_tabs := pages.size()
		var tab_w := (W - 16.0 - float(n_tabs - 1) * 4.0) / float(maxi(1, n_tabs))
		for i in range(n_tabs):
			var pg := pages[i]
			var tr := Rect2(8.0 + float(i) * (tab_w + 4.0), tab_y, tab_w, tab_h)
			_add_btn("tab:" + pg, pg, tr, pg == page, true)

		# Body Area
		var body_y := tab_y + tab_h + 8.0
		var body_h := H - body_y - 34.0
		draw_rect(Rect2(8, body_y, W - 16, body_h), Color(0.045, 0.068, 0.102, 0.92))
		_draw_page(Rect2(12, body_y + 4, W - 24, body_h - 8))

		# Footer: Status/Refusal feedback + Objective summary
		var foot_y := H - 28.0
		draw_line(Vector2(8, foot_y - 2), Vector2(W - 8, foot_y - 2), Color(0.16, 0.42, 0.62, 0.55), 1.0)
		var foot_txt := str(state.get("footer_note", ""))
		if foot_txt.is_empty():
			foot_txt = str(state.get("objective", "SHACKLETON 2030"))
		var foot_col := STATUS_CAUTION if not str(state.get("refusal", "")).is_empty() else Color(0.68, 0.88, 1.0)
		_t(Vector2(12, foot_y + 4), foot_txt, 12, foot_col, HORIZONTAL_ALIGNMENT_LEFT, W - 24.0)

		# Draw all buttons uniformly
		for b in _btns:
			var r: Rect2 = b["rect"]
			var bid := str(b["id"])
			var is_hov := (bid == hover_id)
			var is_acc := bool(b["accent"])
			var en := bool(b["enabled"])
			var fill := Color(0.10, 0.24, 0.38, 0.95) if is_acc else Color(0.065, 0.105, 0.16, 0.95)
			if not en:
				fill = Color(0.05, 0.06, 0.08, 0.7)
			if is_hov:
				fill = fill.lightened(0.18)
			var border := ACCENT if is_acc else Color(0.24, 0.52, 0.74, 0.85)
			if not en:
				border = Color(0.22, 0.28, 0.34, 0.55)
			if is_hov:
				border = Color(0.85, 0.96, 1.0)
			draw_rect(r, fill)
			draw_rect(r, border, false, 1.8 if (is_acc or is_hov) else 1.2)
			var tc := Color(0.95, 0.98, 1.0) if en else Color(0.45, 0.52, 0.60)
			var fs := 13 if r.size.y >= 32.0 else 12
			draw_string(font, Vector2(r.position.x + 4, r.position.y + r.size.y * 0.5 + fs * 0.35), str(b["label"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 8, fs, tc)

		if hover_px.x >= 0.0:
			draw_circle(hover_px, 5.0, Color(0.55, 0.92, 1.0, 0.45))
			draw_arc(hover_px, 5.0, 0.0, TAU, 16, Color(0.92, 0.98, 1.0, 0.95), 1.5)

	func _reg_btn(action_id: String, label_override: String, rect: Rect2, accent: bool = false) -> void:
		var en := registry != null and registry.is_available(action_id)
		var lbl := label_override if not label_override.is_empty() else (registry.get_label(action_id) if registry else action_id.to_upper())
		_add_btn("act:" + action_id, lbl, rect, accent, en)

	func _draw_page(area: Rect2) -> void:
		var x := area.position.x
		var y := area.position.y
		var w := area.size.x
		var h := area.size.y
		match page:
			"SYS":
				var o2 := float(state.get("o2_pct", 100.0))
				var pwr := float(state.get("power_pct", 100.0))
				var dust := float(state.get("dust_pct", 0.0))
				var mode_s := str(state.get("mode_label", "CABIN"))
				_t(Vector2(x, y + 2), "UNIT MODE: %s" % mode_s, 15, Color(0.86, 0.94, 1.0))
				_draw_bar(Rect2(x, y + 28, w * 0.48, 28), "O2 / COOLANT", o2, o2 < 40.0, o2 < 25.0)
				_draw_bar(Rect2(x + w * 0.52, y + 28, w * 0.48, 28), "POWER CELL", pwr, pwr < 40.0, pwr < 25.0)
				_draw_bar(Rect2(x, y + 68, w * 0.48, 28), "REGOLITH DUST", dust, dust > 60.0, dust > 85.0)
				_t(Vector2(x + w * 0.52, y + 66), "HEADLAMP: %s" % ("ON" if bool(state.get("headlights", false)) else "OFF"), 13, Color(0.75, 0.90, 1.0))
				_t(Vector2(x, y + 98), "TANKS — WATER %.1f L · O2 %.1f KG · H2 %.1f KG" % [float(state.get("tank_water_L", 0.0)), float(state.get("tank_o2_kg", 0.0)), float(state.get("tank_h2_kg", 0.0))], 12, Color(0.45, 0.92, 1.0))
				_t(Vector2(x, y + 116), "DEPOT — SHIPMENT %d · WATER %.1f L · PROPELLANT %.1f KG" % [int(state.get("depot_shipments", 0)), float(state.get("depot_water_L", 0.0)), float(state.get("depot_h2_kg", 0.0))], 12, Color(0.95, 0.78, 0.30))
				var rx_on := bool(state.get("reactor_online", false))
				_t(Vector2(x, y + 134), "REACTOR 20.0 KW — ONLINE" if rx_on else "REACTOR — OFFLINE", 12, STATUS_NOMINAL if rx_on else STATUS_CAUTION)
				var by := y + h - 40.0
				var bw := (w - 18.0) / 4.0
				_reg_btn("headlights", "LIGHTS", Rect2(x, by, bw, 36), bool(state.get("headlights", false)))
				_reg_btn("status_callout", "STATUS", Rect2(x + bw + 6, by, bw, 36))
				_reg_btn("respawn_airlock", "RESPAWN", Rect2(x + (bw + 6) * 2, by, bw, 36))
				_reg_btn("menu", "MENU", Rect2(x + (bw + 6) * 3, by, bw, 36), true)
			"AIRLOCK":
				var in_open := bool(state.get("inner_door_open", false))
				var out_open := bool(state.get("outer_door_open", false))
				var p_txt := str(state.get("airlock_pressure", "CABIN 101.3 KPA"))
				_t(Vector2(x, y + 4), "CHAMBER: %s" % p_txt, 15, STATUS_CAUTION if p_txt.find("CYCL") != -1 else Color(0.84, 0.94, 1.0))
				_t(Vector2(x, y + 32), "INNER HATCH: %s" % ("OPEN" if in_open else "SEALED"), 15, STATUS_NOMINAL if in_open else ACCENT)
				_t(Vector2(x + w * 0.52, y + 32), "OUTER HATCH: %s" % ("OPEN" if out_open else "SEALED"), 15, STATUS_NOMINAL if out_open else ACCENT)
				var by := y + h - 40.0
				var bw := (w - 12.0) / 3.0
				_reg_btn("airlock_cycle", "CYCLE AIRLOCK", Rect2(x, by, bw, 36), true)
				_reg_btn("open_inner_door", "INNER HATCH", Rect2(x + bw + 6, by, bw, 36))
				_reg_btn("open_outer_door", "OUTER HATCH", Rect2(x + (bw + 6) * 2, by, bw, 36))
			"ELEVATOR":
				var ey := float(state.get("elev_y", 35.0))
				var edir := int(state.get("elev_dir", 0))
				var dir_s := "DESCENDING" if edir < 0 else ("ASCENDING" if edir > 0 else "DOCKED")
				_t(Vector2(x, y + 4), "PLATFORM ALT: %.1f M (%s)" % [ey, dir_s], 16, Color(0.88, 0.96, 1.0))
				_draw_bar(Rect2(x, y + 36, w, 24), "SHAFT HEIGHT (0.4 - 35.0 M)", clampf(ey / 35.0 * 100.0, 0.0, 100.0), false, false)
				var by := y + h - 40.0
				var at_end := bool(state.get("at_elev_bottom", false)) or bool(state.get("at_elev_top", false))
				if at_end:
					var bw := (w - 30.0) / 6.0
					_reg_btn("step_off_elevator", "STEP OFF", Rect2(x, by, bw, 36), true)
					_reg_btn("freight_up", "FREIGHT UP", Rect2(x + bw + 6, by, bw, 36))
					_reg_btn("call_top", "CALL TOP", Rect2(x + (bw + 6) * 2, by, bw, 36))
					_reg_btn("call_bottom", "CALL SURF", Rect2(x + (bw + 6) * 3, by, bw, 36))
					_reg_btn("elev_down", "RIDE DOWN", Rect2(x + (bw + 6) * 4, by, bw, 36), false)
					_reg_btn("elev_up", "RIDE UP", Rect2(x + (bw + 6) * 5, by, bw, 36), false)
				else:
					var bw := (w - 24.0) / 5.0
					_reg_btn("freight_up", "FREIGHT UP", Rect2(x, by, bw, 36))
					_reg_btn("call_top", "CALL TOP", Rect2(x + bw + 6, by, bw, 36))
					_reg_btn("call_bottom", "CALL SURF", Rect2(x + (bw + 6) * 2, by, bw, 36))
					_reg_btn("elev_down", "RIDE DOWN", Rect2(x + (bw + 6) * 3, by, bw, 36), true)
					_reg_btn("elev_up", "RIDE UP", Rect2(x + (bw + 6) * 4, by, bw, 36), true)
			"MAP":
				var left_w := w * 0.54
				var mr := Rect2(x, y, left_w, h - 4.0)
				draw_rect(mr, Color(0.02, 0.035, 0.055, 1.0))
				draw_rect(mr, Color(0.18, 0.48, 0.68, 0.7), false, 1.2)
				if bool(state.get("in_cabin", false)):
					_t(Vector2(mr.position.x + 10, mr.position.y + 18), "HLS VERTICAL STACK", 13, Color(0.45, 0.85, 1.0))
					var stack_rows := [
						"1. Float cabin  [YOU ARE HERE]",
						"2. Deck 1 berths",
						"3. Deck 2 airlock  (blister +0.39 m)",
						"4. Elevator shaft  (35 m)",
						"5. Lunar surface  (Shackleton rim)",
					]
					for si in range(stack_rows.size()):
						_t(Vector2(mr.position.x + 10, mr.position.y + 42 + float(si) * 20.0), stack_rows[si], 12, STATUS_NOMINAL if si == 0 else Color(0.82, 0.90, 0.98))
					_reg_btn("elev_down", "DESCEND TO SURFACE", Rect2(mr.position.x + 10, mr.end.y - 44, mr.size.x - 20, 34), true)
				else:
					# Map coords: x [-100..340] -> mr.x..mr.x+w, z [-120..120] -> mr.y..mr.y+h
					var map_fn := func(wp: Vector3) -> Vector2:
						var ux := clampf((wp.x + 80.0) / 420.0, 0.03, 0.97)
						var vz := clampf((wp.z + 100.0) / 200.0, 0.05, 0.95)
						return Vector2(mr.position.x + ux * mr.size.x, mr.position.y + vz * mr.size.y)
					# Shadow line at x=220
					var sx := mr.position.x + ((220.0 + 80.0) / 420.0) * mr.size.x
					draw_line(Vector2(sx, mr.position.y), Vector2(sx, mr.position.y + mr.size.y), Color(0.35, 0.45, 0.75, 0.6), 1.5)
					# Ship & Elevator
					var sp: Vector2 = map_fn.call(Vector3.ZERO)
					draw_circle(sp, 5.0, Color(0.92, 0.96, 1.0))
					_t(sp + Vector2(6, -8), "HLS", 11, Color(0.82, 0.90, 1.0))
					# Hotspots
					for hp in state.get("hotspots", []):
						var hp2: Vector2 = map_fn.call(Vector3(float(hp.x), 0.0, float(hp.y)))
						draw_arc(hp2, 6.0, 0.0, TAU, 12, Color(0.20, 0.85, 1.0, 0.8), 1.5)
					# Survey markers
					for mp in state.get("markers", []):
						var mp2: Vector2 = map_fn.call(mp as Vector3)
						draw_circle(mp2, 4.0, STATUS_CAUTION)
					# Rover live position
					var rp: Vector2 = map_fn.call(state.get("rover_pos", Vector3(-22, 0, -28)) as Vector3)
					draw_rect(Rect2(rp - Vector2(5, 5), Vector2(10, 10)), Color(0.95, 0.72, 0.18))
					_t(rp + Vector2(7, -6), "ROVER", 11, Color(0.95, 0.82, 0.35))
					# Player live position
					var pp: Vector2 = map_fn.call(state.get("player_pos", Vector3.ZERO) as Vector3)
					draw_circle(pp, 4.5, STATUS_NOMINAL)
					_t(pp + Vector2(6, -6), "YOU", 11, STATUS_NOMINAL)

				# Scaled HLS Side-Section Diagram (r=4.5 m hull, Float cabin, Deck 1 berths, Deck 2 airlock + blister, elevator -> surface)
				var sr := Rect2(x + left_w + 8.0, y, w - left_w - 8.0, h - 4.0)
				draw_rect(sr, Color(0.02, 0.035, 0.06, 1.0))
				draw_rect(sr, Color(0.18, 0.48, 0.68, 0.7), false, 1.2)
				_t(Vector2(sr.position.x + 8, sr.position.y + 15), "SIDE SECTION · R=4.5M", 11, Color(0.45, 0.85, 1.0))
				var sy_bot := sr.end.y - 16.0
				var sy_top := sr.position.y + 24.0
				var sy_fn := func(hm: float) -> float:
					return lerpf(sy_bot, sy_top, clampf(hm / 52.1, 0.0, 1.0))
				var cx_s := sr.position.x + 56.0
				var sx_fn := func(zm: float) -> float:
					return cx_s + zm * 5.2
				var surf_y: float = sy_fn.call(0.0)
				draw_line(Vector2(sr.position.x + 8, surf_y), Vector2(sr.end.x - 8, surf_y), Color(0.55, 0.62, 0.70, 0.85), 1.6)
				_t(Vector2(sr.end.x - 54, surf_y - 3), "SURFACE", 10, Color(0.65, 0.75, 0.85))
				var hull_pts := PackedVector2Array([
					Vector2(sx_fn.call(-4.5), sy_fn.call(0.0)),
					Vector2(sx_fn.call(-4.5), sy_fn.call(40.5)),
					Vector2(sx_fn.call(-3.2), sy_fn.call(46.5)),
					Vector2(sx_fn.call(0.0), sy_fn.call(52.1)),
					Vector2(sx_fn.call(3.2), sy_fn.call(46.5)),
					Vector2(sx_fn.call(4.5), sy_fn.call(40.5)),
					Vector2(sx_fn.call(4.5), sy_fn.call(0.0)),
				])
				draw_polyline(hull_pts, Color(0.84, 0.89, 0.96, 0.92), 1.5, true)
				draw_rect(Rect2(sx_fn.call(-3.8), sy_fn.call(44.5), sx_fn.call(3.8) - sx_fn.call(-3.8), sy_fn.call(40.5) - sy_fn.call(44.5)), Color(0.24, 0.72, 0.96, 0.25), true)
				draw_rect(Rect2(sx_fn.call(-4.2), sy_fn.call(38.6), sx_fn.call(4.2) - sx_fn.call(-4.2), sy_fn.call(36.2) - sy_fn.call(38.6)), Color(0.24, 0.72, 0.96, 0.18), true)
				draw_rect(Rect2(sx_fn.call(-4.2), sy_fn.call(35.65), sx_fn.call(2.4) - sx_fn.call(-4.2), sy_fn.call(33.2) - sy_fn.call(35.65)), Color(0.24, 0.72, 0.96, 0.18), true)
				# Deck shaft + airlock cylinder + blister crossing r=4.5 m hull line
				draw_rect(Rect2(sx_fn.call(0.95), sy_fn.call(38.6), sx_fn.call(2.05) - sx_fn.call(0.95), sy_fn.call(33.2) - sy_fn.call(38.6)), Color(0.28, 0.78, 0.96, 0.35), true)
				draw_rect(Rect2(sx_fn.call(2.285), sy_fn.call(35.65), sx_fn.call(4.885) - sx_fn.call(2.285), sy_fn.call(33.2) - sy_fn.call(35.65)), Color(0.25, 0.75, 1.0, 0.35), true)
				draw_polyline(PackedVector2Array([
					Vector2(sx_fn.call(4.50), sy_fn.call(36.75)),
					Vector2(sx_fn.call(5.04), sy_fn.call(35.70)),
					Vector2(sx_fn.call(5.04), sy_fn.call(33.15)),
					Vector2(sx_fn.call(4.50), sy_fn.call(32.05)),
				]), Color(0.98, 0.82, 0.36, 0.95), 1.8, false)
				var el_x: float = sx_fn.call(5.45)
				draw_line(Vector2(el_x, sy_fn.call(33.2)), Vector2(el_x, surf_y), Color(0.55, 0.74, 0.90, 0.75), 1.4)
				var lbl_x := sr.position.x + 114.0
				_t(Vector2(lbl_x, sy_fn.call(43.5)), "Float cabin", 11, Color(0.92, 0.96, 1.0))
				_t(Vector2(lbl_x, sy_fn.call(37.4)), "Deck 1 berths", 11, Color(0.92, 0.96, 1.0))
				_t(Vector2(lbl_x, sy_fn.call(31.2)), "Deck 2 airlock", 11, Color(0.92, 0.96, 1.0))
				var z_pts := {
					"float_cabin": Vector2(sx_fn.call(0.0), sy_fn.call(42.5)),
					"deck1_berths": Vector2(sx_fn.call(0.0), sy_fn.call(37.4)),
					"deck2_airlock": Vector2(sx_fn.call(3.6), sy_fn.call(34.4)),
					"elevator": Vector2(el_x, sy_fn.call(17.0)),
					"surface": Vector2(sx_fn.call(6.2), surf_y - 3.0),
				}
				var p_pt: Vector2 = z_pts.get(str(state.get("player_zone", "float_cabin")), z_pts["float_cabin"])
				var o_pt: Vector2 = z_pts.get(str(state.get("objective_zone", "float_cabin")), z_pts["float_cabin"])
				draw_circle(p_pt, 4.5, STATUS_NOMINAL)
				draw_arc(p_pt, 7.0, 0.0, TAU, 14, STATUS_NOMINAL, 1.5, true)
				_t(Vector2(lbl_x, sr.end.y - 30), "● YOU ARE HERE", 10, STATUS_NOMINAL)
				var d_off := Vector2(6.0, 0.0) if p_pt.distance_to(o_pt) < 7.0 else Vector2.ZERO
				draw_colored_polygon(PackedVector2Array([
					o_pt + d_off + Vector2(0, -5), o_pt + d_off + Vector2(4, 0),
					o_pt + d_off + Vector2(0, 5), o_pt + d_off + Vector2(-4, 0),
				]), Color(1.0, 0.80, 0.24))
				_t(Vector2(lbl_x, sr.end.y - 16), "◆ OBJECTIVE", 10, Color(1.0, 0.80, 0.24))
			"OPS":
				var scan_on := bool(state.get("scanner_active", false))
				var conc := float(state.get("scan_conc", 0.0))
				var trend := str(state.get("scan_trend", "STEADY"))
				var m_cnt := int(state.get("marker_count", 0))
				var load_kg := float(state.get("load_kg", 0.0))
				var site_rem := float(state.get("site_remaining_kg", -1.0))
				var site_str := ("DEPLETED" if site_rem <= 0.001 else "REMAINING %.1f KG" % site_rem) if site_rem >= 0.0 else ""
				var r_kg := float(state.get("rover_cargo_kg", 0.0))
				var r_ice := float(state.get("rover_ice_kg", 0.0))
				var r_reg := int(state.get("rover_reg_cnt", 0))
				var r_prod := int(state.get("rover_prod_cnt", 0))
				var sp_kg := float(state.get("stockpile_kg", 0.0))
				var sp_ice := float(state.get("stockpile_ice_kg", 0.0))
				_t(Vector2(x, y + 2), "SCANNER: %s · ICE: %.1f%% (%s) %s" % ["ACTIVE" if scan_on else "STANDBY", conc, trend, site_str], 13, STATUS_NOMINAL if scan_on else Color(0.75, 0.85, 0.95))
				_t(Vector2(x, y + 20), "CARGO %.1f / 200 KG · %d CANISTERS (REG %d / PROD %d) · ICE %.1f KG" % [r_kg, r_reg + r_prod, r_reg, r_prod, r_ice], 12, Color(0.95, 0.82, 0.35))
				_t(Vector2(x, y + 38), "STOCKPILE %.1f KG · ICE %.1f KG   (O2 RESERVED FOR HLS)" % [sp_kg, sp_ice], 12, Color(0.55, 0.90, 1.0))
				_t(Vector2(x, y + 56), "CARRY: %s   PROC: %s" % [("LOADED %.1f KG" % load_kg if bool(state.get("carrying", false)) else "EMPTY"), ("RUNNING %.0fs" % float(state.get("proc_elapsed", 0.0)) if bool(state.get("processing", false)) else "IDLE")], 12, Color(0.84, 0.94, 1.0))
				var by1 := y + h - 76.0
				var by2 := y + h - 38.0
				var bw := (w - 24.0) / 5.0
				_reg_btn("toggle_scanner", "SCAN (%s)" % ("ON" if scan_on else "OFF"), Rect2(x, by1, bw, 32), scan_on)
				_reg_btn("drop_marker", "MARKER", Rect2(x + bw + 6, by1, bw, 32))
				_reg_btn("extract_regolith", "EXTRACT", Rect2(x + (bw + 6) * 2, by1, bw, 32), true)
				_reg_btn("load_rover", "LOAD ROVER", Rect2(x + (bw + 6) * 3, by1, bw, 32))
				_reg_btn("unload_rover", "UNLOAD", Rect2(x + (bw + 6) * 4, by1, bw, 32))
				_reg_btn("deposit_hopper", "DEP HOPPER", Rect2(x, by2, bw, 32))
				_reg_btn("process_batch", "PROCESS", Rect2(x + bw + 6, by2, bw, 32), true)
				_reg_btn("fill_water", "FILL H2O", Rect2(x + (bw + 6) * 2, by2, bw, 32))
				_reg_btn("fill_propellant", "FILL H2", Rect2(x + (bw + 6) * 3, by2, bw, 32))
				if str(state.get("mode_label", "")).find("DRIVE") != -1:
					_reg_btn("exit_rover", "STEP DOWN", Rect2(x + (bw + 6) * 4, by2, bw, 32))
				else:
					_reg_btn("deposit_depot", "DEP DEPOT", Rect2(x + (bw + 6) * 4, by2, bw, 32))
			"COMMS":
				_t(Vector2(x, y + 2), str(state.get("objective", "OBJECTIVE — Nominal")), 13, ACCENT, HORIZONTAL_ALIGNMENT_LEFT, w)
				var v_msg := str(state.get("voice_status", "VOICE PALETTE READY"))
				_t(Vector2(x, y + 24), v_msg, 12, Color(0.74, 0.88, 0.98), HORIZONTAL_ALIGNMENT_LEFT, w)
				# Voice Grammar Command Palette (every voice command tappable)
				var cmds := [
					["airlock_cycle", "CYCLE AIRLOCK"],
					["open_inner_door", "INNER DOOR"],
					["open_outer_door", "OUTER DOOR"],
					["call_elevator", "CALL ELEV"],
					["step_off_elevator", "STEP OFF"],
					["elev_down", ""],
					["elev_up", "RIDE UP"],
					["board_rover", "BOARD ROVER"],
					["toggle_scanner", "SCAN"],
					["drop_marker", "MARKER"],
					["extract_regolith", "EXTRACT"],
					["load_rover", "LOAD ROVER"],
					["freight_up", "FREIGHT UP"],
					["deposit_hopper", "DEP HOPPER"],
					["process_batch", "PROCESS"],
					["fill_water", "FILL H2O"],
					["fill_propellant", "FILL H2"],
					["deposit_depot", "DEP DEPOT"],
					["stop_move", "STOP"],
					["status_callout", "STATUS"],
				]
				if registry != null and registry.is_available("unbuckle_seatbelt"):
					cmds[18] = ["unbuckle_seatbelt", "UNBUCKLE"]
				var cols := 5
				var cw := (w - float(cols - 1) * 4.0) / float(cols)
				var ch := 23.0
				var sy := y + 46.0
				for i in range(cmds.size()):
					var r := i / cols
					var c := i % cols
					var rect := Rect2(x + float(c) * (cw + 4.0), sy + float(r) * (ch + 4.0), cw, ch)
					_reg_btn(cmds[i][0], cmds[i][1], rect)
			"DEV":
				_t(Vector2(x, y + 4), "DEV PHASE CONTROLS (DEBUG BUILD ONLY)", 14, STATUS_CAUTION)
				_t(Vector2(x, y + 28), str(state.get("objective", "")), 13, Color(0.84, 0.92, 1.0), HORIZONTAL_ALIGNMENT_LEFT, w)
				var by := y + h - 44.0
				var bw := (w - 8.0) * 0.5
				_reg_btn("test_complete_phase", "TEST: COMPLETE PHASE", Rect2(x, by, bw, 38), true)
				_reg_btn("test_advance_phase", "TEST: ADVANCE PHASE", Rect2(x + bw + 8, by, bw, 38))

	func _draw_bar(r: Rect2, label: String, pct: float, caution: bool, warn: bool) -> void:
		_t(Vector2(r.position.x, r.position.y), "%s: %.0f%%" % [label, pct], 12, Color(0.76, 0.88, 0.98))
		var br := Rect2(r.position.x, r.position.y + 16.0, r.size.x, 12.0)
		draw_rect(br, Color(0.08, 0.12, 0.18))
		var fc := STATUS_WARNING if warn else (STATUS_CAUTION if caution else STATUS_NOMINAL)
		draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(pct / 100.0, 0.0, 1.0), br.size.y)), fc)
		draw_rect(br, Color(0.25, 0.52, 0.72), false, 1.0)


var display_id := ""
var panel_size := Vector2(0.74, 0.34)
var texture_only := false

var _viewport: SubViewport
var _canvas: ConsoleCanvas
var _quad_mesh: MeshInstance3D
var _material: StandardMaterial3D
var _refresh_accum := 0.0


func build(
	p_w: int,
	p_h: int,
	p_size: Vector2,
	p_id: String,
	p_location: String,
	default_page: String = "SYS",
	p_registry: ActionRegistry = null,
	p_texture_only: bool = false
) -> void:
	display_id = p_id
	panel_size = p_size
	texture_only = p_texture_only

	_viewport = SubViewport.new()
	_viewport.size = Vector2i(p_w, p_h)
	_viewport.transparent_bg = not p_texture_only
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)

	_canvas = ConsoleCanvas.new(p_w, p_h, self)
	_canvas.location_name = p_location
	_canvas.page = default_page
	_canvas.registry = p_registry
	if OS.is_debug_build():
		_canvas.pages = ["SYS", "AIRLOCK", "ELEVATOR", "MAP", "OPS", "COMMS", "DEV"]
	else:
		_canvas.pages = ["SYS", "AIRLOCK", "ELEVATOR", "MAP", "OPS", "COMMS"]
	_viewport.add_child(_canvas)

	if not p_texture_only:
		_material = StandardMaterial3D.new()
		_material.albedo_texture = _viewport.get_texture()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED

		var qm := QuadMesh.new()
		qm.size = p_size
		_quad_mesh = MeshInstance3D.new()
		_quad_mesh.mesh = qm
		_quad_mesh.material_override = _material
		_quad_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_quad_mesh)
	redraw(true)


func set_registry(p_registry: ActionRegistry) -> void:
	if _canvas:
		_canvas.registry = p_registry


func get_page() -> String:
	return _canvas.page if _canvas else "SYS"


func set_page(p_page: String) -> void:
	if _canvas and _canvas.pages.has(p_page):
		if _canvas.page != p_page:
			_canvas.page = p_page
			redraw(true)
			page_changed.emit(p_page)
		else:
			redraw(true)


func tick_refresh(dt: float, p_state: Dictionary) -> void:
	if not _canvas:
		return
	_canvas.state = p_state
	_refresh_accum += dt
	if _refresh_accum >= REFRESH_INTERVAL_SEC:
		_refresh_accum = 0.0
		redraw(true)


func update_state_now(p_state: Dictionary) -> void:
	if not _canvas:
		return
	_canvas.state = p_state
	_refresh_accum = 0.0
	redraw(true)


func redraw(force: bool = true) -> void:
	if _canvas and _viewport and force:
		_canvas.queue_redraw()
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func get_screen_size() -> Vector2:
	return _canvas.size if _canvas else Vector2(640, 320)


func get_viewport_texture() -> ViewportTexture:
	return _viewport.get_texture() if _viewport else null


func set_fullscreen(enabled: bool) -> void:
	if _canvas:
		_canvas.is_fullscreen = enabled
		if not enabled:
			_canvas.hover_id = ""
			_canvas.hover_px = Vector2(-1.0, -1.0)
	if _quad_mesh:
		_quad_mesh.visible = not enabled
	redraw(true)


func raycast_uv(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 12.0) -> Dictionary:
	if texture_only or not visible:
		return {"hit": false}
	var d_len := ray_dir.length()
	if d_len < 0.0001:
		return {"hit": false}
	var dir := ray_dir / d_len
	var inv := global_transform.affine_inverse()
	var lo := inv * ray_origin
	var ld := inv.basis * dir
	if ld.z >= -0.0001:
		return {"hit": false}
	var t := -lo.z / ld.z
	if t > 0.05 and t <= max_dist:
		var p := lo + ld * t
		if absf(p.x) <= panel_size.x * 0.5 and absf(p.y) <= panel_size.y * 0.5:
			var u := clampf((p.x / panel_size.x) + 0.5, 0.0, 1.0)
			var v := clampf(0.5 - (p.y / panel_size.y), 0.0, 1.0)
			return {"hit": true, "uv": Vector2(u, v), "dist": t}
	return {"hit": false}


func set_hover_uv(uv: Vector2) -> void:
	if not _canvas:
		return
	var nh := _canvas.find_button(uv)
	var npx := Vector2(uv.x * _canvas.size.x, uv.y * _canvas.size.y)
	if nh != _canvas.hover_id or npx.distance_to(_canvas.hover_px) > 1.5:
		_canvas.hover_id = nh
		_canvas.hover_px = npx
		redraw(true)


func clear_hover() -> void:
	if _canvas and (_canvas.hover_id != "" or _canvas.hover_px.x >= 0.0):
		_canvas.hover_id = ""
		_canvas.hover_px = Vector2(-1.0, -1.0)
		redraw(true)


func has_button_at_uv(uv: Vector2) -> bool:
	return _canvas != null and not _canvas.find_button(uv).is_empty()


func handle_tap(uv: Vector2, is_fs: bool = true) -> Dictionary:
	if not _canvas:
		return {"action": "noop", "ctrl": "", "state": ""}
	var bid := _canvas.find_button(uv)
	if bid == "fullscreen_toggle":
		return {"action": "close" if is_fs else "open", "ctrl": bid, "state": "CLOSE" if is_fs else "OPEN"}
	if not is_fs and bid == "":
		return {"action": "open", "ctrl": "", "state": "OPEN"}
	if bid.begins_with("tab:"):
		var pg := bid.trim_prefix("tab:")
		set_page(pg)
		print("[CONSOLE] TAB id=%s page=%s" % [display_id, pg])
		return {"action": "control", "ctrl": bid, "state": pg}
	if bid.begins_with("act:"):
		var aid := bid.trim_prefix("act:")
		print("[CONSOLE] ACTION id=%s action=%s" % [display_id, aid])
		action_requested.emit(aid)
		button_pressed.emit(aid)
		redraw(true)
		return {"action": "control", "ctrl": bid, "state": "PRESSED"}
	if not bid.is_empty():
		button_pressed.emit(bid)
		return {"action": "control", "ctrl": bid, "state": "PRESSED"}
	return {"action": "noop", "ctrl": "", "state": ""}
