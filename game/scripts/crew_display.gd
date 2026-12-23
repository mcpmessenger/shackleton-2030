# Diegetic HLS crew display in the SpaceX UI anchor language:
# Near-black panels (#06090f), thin white/gray lines, ONE muted blue accent (#4e89c4),
# zero third-party logos or markings. Driven by a SubViewport (UPDATE_ONCE on refresh).
class_name CrewDisplay
extends Node3D

const VP_W := 960
const VP_H := 600

var display_id: String = "disp_0"
var role_title: String = "TELEMETRY"

var _viewport: SubViewport
var _canvas: _CrewDisplayCanvas
var _screen_mesh: MeshInstance3D
var _dirty_frames := 3   # Ensure GLES3 renders initial frames reliably


class _CrewDisplayCanvas extends Control:
	const BG := Color(0.024, 0.035, 0.058)
	const LINE_DIM := Color(0.16, 0.22, 0.29)
	const LINE_BRIGHT := Color(0.84, 0.89, 0.94)
	const TEXT_DIM := Color(0.52, 0.59, 0.67)
	const TEXT_MAIN := Color(0.90, 0.94, 0.98)
	const ACCENT := Color(0.306, 0.537, 0.769)      # Single muted blue accent
	const ACCENT_BG := Color(0.06, 0.11, 0.17)

	var role_title := "TELEMETRY"
	var telemetry := {}
	var rig_status := {}
	var caption_text := ""
	var caption_active := false
	var caption_id := ""
	var controls_hint := ""
	var font: Font

	func _init() -> void:
		font = ThemeDB.fallback_font
		size = Vector2(VP_W, VP_H)
		custom_minimum_size = size

	func _text(pos: Vector2, txt: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
		draw_string(font, pos, txt, align, width, px, col)

	# Subtle text contrast boost: slightly larger telemetry labels
	func _bar(rect: Rect2, pct: float, label: String, val_txt: String) -> void:
		_text(Vector2(rect.position.x, rect.position.y - 6), label, 15, TEXT_DIM)
		_text(Vector2(rect.position.x, rect.position.y - 6), val_txt, 15, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x)
		draw_rect(rect, Color(0.09, 0.12, 0.16), true)
		var fill_w := rect.size.x * clampf(pct / 100.0, 0.0, 1.0)
		draw_rect(Rect2(rect.position, Vector2(fill_w, rect.size.y)), ACCENT, true)
		draw_rect(rect, LINE_DIM, false, 1.0)

	func _att_dial(center: Vector2, radius: float, label: String, deg_str: String, deg_val: float) -> void:
		draw_arc(center, radius, -PI * 1.15, PI * 0.15, 32, LINE_DIM, 2.0, true)
		var frac := clampf((deg_val + 10.0) / 20.0, 0.0, 1.0)
		var end_ang := lerpf(-PI * 1.15, PI * 0.15, frac)
		draw_arc(center, radius, -PI * 0.5, end_ang, 20, ACCENT, 3.0, true)
		_text(Vector2(center.x - radius, center.y - radius - 10), label, 12, TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0)
		_text(Vector2(center.x - radius, center.y + 8), deg_str + "°", 18, TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0)

	func _draw_hls_wireframe(cx: float, cy: float) -> void:
		# Clean minimalist thin-line HLS cabin/lander cross-section (unmarked)
		var top_y := cy - 118.0
		var bot_y := cy + 106.0
		var hw := 42.0
		# Nose ogive outline
		var pts_l := PackedVector2Array([
			Vector2(cx, top_y),
			Vector2(cx - 18, top_y + 18),
			Vector2(cx - 32, top_y + 44),
			Vector2(cx - hw, top_y + 78),
			Vector2(cx - hw, bot_y - 20),
			Vector2(cx - 34, bot_y),
			Vector2(cx + 34, bot_y),
			Vector2(cx + hw, bot_y - 20),
			Vector2(cx + hw, top_y + 78),
			Vector2(cx + 32, top_y + 44),
			Vector2(cx + 18, top_y + 18),
			Vector2(cx, top_y),
		])
		draw_polyline(pts_l, LINE_BRIGHT, 1.5, true)
		# Cabin deck horizontal highlight (active blue cue)
		draw_rect(Rect2(cx - 38, top_y + 56, 76, 30), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.22), true)
		draw_rect(Rect2(cx - 38, top_y + 56, 76, 30), ACCENT, false, 1.5)
		# Internal bulkheads + tank dividers
		draw_line(Vector2(cx - hw, top_y + 114), Vector2(cx + hw, top_y + 114), LINE_DIM, 1.0)
		draw_line(Vector2(cx - hw, top_y + 158), Vector2(cx + hw, top_y + 158), LINE_DIM, 1.0)
		draw_line(Vector2(cx - hw, top_y + 188), Vector2(cx + hw, top_y + 188), LINE_DIM, 1.0)
		# Landing legs silhouette (thin lines)
		draw_line(Vector2(cx - hw, bot_y - 16), Vector2(cx - 64, bot_y + 18), LINE_DIM, 1.5)
		draw_line(Vector2(cx + hw, bot_y - 16), Vector2(cx + 64, bot_y + 18), LINE_DIM, 1.5)
		draw_line(Vector2(cx - 70, bot_y + 18), Vector2(cx - 56, bot_y + 18), LINE_BRIGHT, 2.0)
		draw_line(Vector2(cx + 56, bot_y + 18), Vector2(cx + 70, bot_y + 18), LINE_BRIGHT, 2.0)
		# Callout ticks (clean technical style)
		draw_line(Vector2(cx + 38, top_y + 71), Vector2(cx + 88, top_y + 58), LINE_DIM, 1.0)
		_text(Vector2(cx + 94, top_y + 62), "CREW CABIN", 12, ACCENT)
		draw_line(Vector2(cx + hw, top_y + 136), Vector2(cx + 88, top_y + 136), LINE_DIM, 1.0)
		_text(Vector2(cx + 94, top_y + 140), "LOX TANK", 12, TEXT_DIM)
		draw_line(Vector2(cx + hw, top_y + 172), Vector2(cx + 88, top_y + 172), LINE_DIM, 1.0)
		_text(Vector2(cx + 94, top_y + 176), "CH4 TANK", 12, TEXT_DIM)
		draw_line(Vector2(cx - hw, top_y + 114), Vector2(cx - 88, top_y + 104), LINE_DIM, 1.0)
		_text(Vector2(cx - 196, top_y + 108), "THRUSTER RING", 12, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 102.0)
		draw_line(Vector2(cx, top_y), Vector2(cx - 54, top_y - 16), LINE_DIM, 1.0)
		_text(Vector2(cx - 154, top_y - 12), "DOCKING", 12, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 94.0)

	func _draw() -> void:
		draw_rect(Rect2(0, 0, VP_W, VP_H), BG, true)
		draw_rect(Rect2(2, 2, VP_W - 4, VP_H - 4), LINE_DIM, false, 1.5)

		# Header bar
		draw_line(Vector2(20, 62), Vector2(VP_W - 20, 62), LINE_DIM, 1.0)
		draw_rect(Rect2(20, 22, 4, 28), ACCENT, true)
		_text(Vector2(36, 41), "SHACKLETON 2030", 24, TEXT_MAIN)
		_text(Vector2(36, 56), "HLS CREW DISPLAY  ·  %s" % role_title, 11, TEXT_DIM)

		var met := str(telemetry.get("met", "T+02:14:38"))
		_text(Vector2(360, 41), met, 22, TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER, 240.0)
		_text(Vector2(360, 56), "MISSION ELAPSED", 11, TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, 240.0)

		draw_circle(Vector2(VP_W - 148, 36), 5.0, ACCENT)
		_text(Vector2(VP_W - 134, 41), "%s MODE" % str(telemetry.get("computer_mode", "LOCAL")), 15, TEXT_MAIN)
		_text(Vector2(VP_W - 134, 56), "LLO %s KM" % str(telemetry.get("altitude_km", "100.0")), 11, TEXT_DIM)

		# Left column: Propellant, Power, Cabin ECLSS
		draw_line(Vector2(300, 82), Vector2(300, 422), LINE_DIM, 1.0)
		_text(Vector2(28, 96), "PROPELLANT", 13, ACCENT)
		var lox_str := str(telemetry.get("lox_pct", "78.4"))
		var ch4_str := str(telemetry.get("ch4_pct", "82.1"))
		_bar(Rect2(28, 128, 246, 12), float(lox_str), "LOX", lox_str + "%")
		_bar(Rect2(28, 170, 246, 12), float(ch4_str), "CH4", ch4_str + "%")
		_text(Vector2(28, 206), "PRESS", 13, TEXT_DIM)
		_text(Vector2(140, 206), "%s KPA" % str(telemetry.get("prop_press_kpa", "6120")), 14, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 134.0)
		_text(Vector2(28, 228), "TEMP", 13, TEXT_DIM)
		_text(Vector2(140, 228), "%s °C" % str(telemetry.get("prop_temp_c", "-162.0")), 14, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 134.0)

		draw_line(Vector2(28, 246), Vector2(274, 246), LINE_DIM, 1.0)
		_text(Vector2(28, 270), "POWER", 13, ACCENT)
		var b1 := str(telemetry.get("batt1_pct", "98.2"))
		var b2 := str(telemetry.get("batt2_pct", "97.6"))
		_bar(Rect2(28, 300, 246, 10), float(b1), "BATT 1", b1 + "%")
		_bar(Rect2(28, 338, 246, 10), float(b2), "BATT 2", b2 + "%")

		draw_line(Vector2(28, 362), Vector2(274, 362), LINE_DIM, 1.0)
		_text(Vector2(28, 386), "CABIN  %s KPA  ·  O2 %s%%  ·  %s °C" % [
			str(telemetry.get("cabin_pressure_kpa", "101.2")),
			str(telemetry.get("cabin_o2_pct", "21.4")),
			str(telemetry.get("cabin_temp_c", "21.4")),
		], 13, TEXT_MAIN)
		_text(Vector2(28, 410), "HATCH  %s   ·   SITE  %s" % [
			str(telemetry.get("hatch_status", "SEALED")),
			str(telemetry.get("target_site", "SHACKLETON RIM")),
		], 12, TEXT_DIM)

		# Center column: Wireframe vehicle schematic
		_draw_hls_wireframe(476.0, 250.0)
		draw_line(Vector2(660, 82), Vector2(660, 422), LINE_DIM, 1.0)

		# Right column: Attitude dials + Float / Performance readout
		_text(Vector2(684, 96), "ATTITUDE", 13, ACCENT)
		var p_str := str(telemetry.get("pitch_deg", "-2.4"))
		var r_str := str(telemetry.get("roll_deg", "+1.1"))
		var y_str := str(telemetry.get("yaw_deg", "-0.6"))
		_att_dial(Vector2(724, 158), 34.0, "PITCH", p_str, float(p_str))
		_att_dial(Vector2(812, 158), 34.0, "ROLL", r_str, float(r_str))
		_att_dial(Vector2(900, 158), 34.0, "YAW", y_str, float(y_str))

		draw_line(Vector2(684, 212), Vector2(932, 212), LINE_DIM, 1.0)
		_text(Vector2(684, 236), "ORBIT / NAVIGATION", 13, ACCENT)
		_text(Vector2(684, 260), "ALT", 13, TEXT_DIM)
		_text(Vector2(760, 260), "%s KM" % str(telemetry.get("altitude_km", "100.0")), 15, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 172.0)
		_text(Vector2(684, 282), "ORB VEL", 13, TEXT_DIM)
		_text(Vector2(760, 282), "%s M/S" % str(telemetry.get("orbital_vel_ms", "1633")), 15, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 172.0)
		_text(Vector2(684, 304), "INCL", 13, TEXT_DIM)
		_text(Vector2(760, 304), "%s°" % str(telemetry.get("inclination_deg", "89.9")), 15, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 172.0)

		draw_line(Vector2(684, 324), Vector2(932, 324), LINE_DIM, 1.0)
		_text(Vector2(684, 348), "CREW MOBILITY", 13, ACCENT)
		_text(Vector2(684, 372), "STATE", 13, TEXT_DIM)
		_text(Vector2(760, 372), str(rig_status.get("mode", "STATIONARY")), 15, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 172.0)
		_text(Vector2(684, 394), "DRIFT", 13, TEXT_DIM)
		_text(Vector2(760, 394), "%.2f M/S" % float(rig_status.get("speed", 0.0)), 15, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 172.0)
		_text(Vector2(684, 416), "PERF", 13, TEXT_DIM)
		_text(Vector2(760, 416), "%d FPS  ·  %s" % [
			int(rig_status.get("fps", 0)),
			str(rig_status.get("rail", "NO RAIL")),
		], 13, TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT, 172.0)

		# Bottom full-width Ship's Computer caption band
		var cap_rect := Rect2(20, 444, VP_W - 40, 134)
		draw_rect(cap_rect, ACCENT_BG if caption_active else Color(0.036, 0.05, 0.078), true)
		draw_rect(cap_rect, ACCENT if caption_active else LINE_DIM, false, 2.0 if caption_active else 1.0)
		draw_rect(Rect2(20, 444, 6, 134), ACCENT if caption_active else LINE_DIM, true)

		var hdr_lbl := "SHIP COMPUTER  ·  ACTIVE" if caption_active else "SHIP COMPUTER  ·  STANDBY"
		_text(Vector2(42, 474), hdr_lbl, 15, ACCENT if caption_active else TEXT_DIM)
		if caption_active and not caption_id.is_empty():
			_text(Vector2(VP_W - 240, 474), caption_id.to_upper(), 13, TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 200.0)

		var shown := caption_text if not caption_text.is_empty() else "LOCAL MODE · AWAITING CREW INPUT"
		var txt_col := TEXT_MAIN if caption_active else TEXT_DIM
		_draw_wrapped_caption(shown, Vector2(42, 506), VP_W - 86, 26 if controls_hint.is_empty() else 23, 31 if controls_hint.is_empty() else 28, txt_col)

		if not controls_hint.is_empty():
			draw_line(Vector2(42, 544), Vector2(VP_W - 42, 544), LINE_DIM, 1.0)
			_text(Vector2(42, 567), controls_hint, 16, ACCENT)

		# Subtle real-data credit line ("recent", never "today's" per PRD §A4)
		_text(Vector2(24, 593), "EARTH IMAGERY: NASA GIBS (RECENT)   ·   LUNAR TERRAIN: NASA GSFC PGDA / LRO LOLA", 10, TEXT_DIM)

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
		# Fit up to 3 lines cleanly inside the 134 px caption band.
		var use_px := px if lines.size() <= 2 else 21
		var use_lh := line_h if lines.size() <= 2 else 27.0
		var y0 := origin.y if lines.size() <= 2 else origin.y - 6.0
		for i in range(mini(lines.size(), 3)):
			_text(Vector2(origin.x, y0 + float(i) * use_lh), lines[i], use_px, col)


func build(id: String, role: String, screen_size: Vector2 = Vector2(1.06, 0.66)) -> void:
	display_id = id
	role_title = role
	name = id

	# Add SubViewport to tree BEFORE binding its texture so GLES3 allocates cleanly.
	_viewport = SubViewport.new()
	_viewport.name = "DisplayVP"
	_viewport.size = Vector2i(VP_W, VP_H)
	_viewport.transparent_bg = false
	_viewport.disable_3d = true
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_canvas = _CrewDisplayCanvas.new()
	_canvas.role_title = role_title
	_viewport.add_child(_canvas)

	# Anodized dark bezel frame
	var bezel := MeshInstance3D.new()
	var bezel_mesh := BoxMesh.new()
	bezel_mesh.size = Vector3(screen_size.x + 0.06, screen_size.y + 0.06, 0.042)
	var bezel_mat := StandardMaterial3D.new()
	bezel_mat.albedo_color = Color(0.10, 0.12, 0.15)
	bezel_mat.roughness = 0.48
	bezel_mat.metallic = 0.55
	bezel.mesh = bezel_mesh
	bezel.material_override = bezel_mat
	bezel.position = Vector3(0.0, 0.0, -0.022)
	add_child(bezel)

	# Thin metallic mounting post stub behind display
	var mount := MeshInstance3D.new()
	var mount_mesh := BoxMesh.new()
	mount_mesh.size = Vector3(0.14, 0.14, 0.22)
	var mount_mat := StandardMaterial3D.new()
	mount_mat.albedo_color = Color(0.28, 0.31, 0.36)
	mount_mat.roughness = 0.45
	mount_mat.metallic = 0.72
	mount.mesh = mount_mesh
	mount.material_override = mount_mat
	mount.position = Vector3(0.0, 0.0, -0.14)
	add_child(mount)

	# Unshaded screen quad facing +Z in local space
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


func _process(_delta: float) -> void:
	if _dirty_frames > 0:
		_dirty_frames -= 1
		if _canvas:
			_canvas.queue_redraw()
		if _viewport:
			_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func update_state(telemetry: Dictionary, rig_status: Dictionary) -> void:
	if not _canvas:
		return
	_canvas.telemetry = telemetry
	_canvas.rig_status = rig_status
	_canvas.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_caption(id: String, text: String, active: bool) -> void:
	if not _canvas:
		return
	_canvas.caption_id = id
	_canvas.caption_text = text
	_canvas.caption_active = active
	_canvas.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_controls_hint(hint: String) -> void:
	if not _canvas:
		return
	if _canvas.controls_hint == hint:
		return
	_canvas.controls_hint = hint
	_canvas.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
