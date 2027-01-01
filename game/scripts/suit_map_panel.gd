class_name VisorMapPanel
extends PanelContainer

## Fullscreen monochrome VisorKit Suit Map (North-up, live state, no amber/blue).

signal back_pressed

var _title: Label
var _coord_lbl: Label
var _canvas: _MapCanvas
var _back_btn: PanelContainer


class _MapCanvas extends Control:
	var map_data: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(880, 500)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = MOUSE_FILTER_IGNORE

	func _world_to_map(wx: float, wz: float, center_px: Vector2, px_per_m: float) -> Vector2:
		# North-up: +X = East (right), -Z = North (up -> -Y on screen)
		return Vector2(center_px.x + wx * px_per_m, center_px.y + wz * px_per_m)

	func _draw() -> void:
		var bg := Color(0.055, 0.059, 0.067, 1.0)
		var border := Color(0.32, 0.34, 0.38, 1.0)
		var ink := Color(0.94, 0.95, 0.97, 1.0)
		var muted := Color(0.60, 0.62, 0.66, 1.0)
		var dim := Color(0.28, 0.30, 0.34, 0.75)

		draw_rect(Rect2(Vector2.ZERO, size), bg, true)
		draw_rect(Rect2(Vector2.ZERO, size), border, false, 1.5)

		var font := ThemeDB.fallback_font
		var center_px := size * 0.5
		# Fit +/- 400 m around LZ (0,0) with room for 500 m ring
		var px_per_m := minf(size.x, size.y) / 840.0

		# Permanently shadowed crater floor (x >= shadow_x inside rim)
		var rim_r := float(map_data.get("rim_radius", 330.0))
		var shadow_x := float(map_data.get("shadow_x", 220.0))
		var sh_pts := PackedVector2Array()
		for i in range(25):
			var a := lerpf(-PI * 0.45, PI * 0.45, float(i) / 24.0)
			var rx := maxf(shadow_x, cos(a) * rim_r)
			var rz := sin(a) * rim_r
			sh_pts.append(_world_to_map(rx, rz, center_px, px_per_m))
		if sh_pts.size() >= 3:
			draw_colored_polygon(sh_pts, Color(0.03, 0.032, 0.036, 0.95))
			# Hatch lines across shadowed floor
			var x0 := shadow_x
			while x0 < rim_r:
				var p_top := _world_to_map(x0, -sqrt(maxf(0.0, rim_r * rim_r - x0 * x0)), center_px, px_per_m)
				var p_bot := _world_to_map(x0, sqrt(maxf(0.0, rim_r * rim_r - x0 * x0)), center_px, px_per_m)
				draw_line(p_top, p_bot, Color(0.18, 0.19, 0.22, 0.55), 1.0)
				x0 += 22.0

		# Crater rim ring
		var rim_pts: Array = map_data.get("rim_points", [])
		if rim_pts.size() >= 3:
			var poly := PackedVector2Array()
			for pt in rim_pts:
				var v := pt as Vector2
				poly.append(_world_to_map(v.x, v.y, center_px, px_per_m))
			poly.append(poly[0])
			draw_polyline(poly, Color(0.55, 0.57, 0.62, 0.85), 1.8, true)
		else:
			draw_arc(center_px, rim_r * px_per_m, 0.0, TAU, 64, Color(0.55, 0.57, 0.62, 0.85), 1.8, true)

		# Suspected-ice zones: hatched (unscanned), solid (confirmed), dimmed (empty)
		for z in map_data.get("zones", []):
			var zp: Vector2 = z.get("pos", Vector2.ZERO)
			var zr := float(z.get("radius", 24.0)) * px_per_m
			var zc := _world_to_map(zp.x, zp.y, center_px, px_per_m)
			var st := str(z.get("status", "unscanned"))
			if st == "confirmed":
				draw_circle(zc, maxf(5.0, zr * 0.55), ink)
				draw_arc(zc, maxf(8.0, zr), 0.0, TAU, 24, ink, 1.8, true)
			elif st == "empty":
				draw_arc(zc, maxf(6.0, zr), 0.0, TAU, 20, Color(0.28, 0.30, 0.34, 0.45), 1.0, true)
			else:
				draw_arc(zc, maxf(7.0, zr), 0.0, TAU, 24, Color(0.70, 0.72, 0.76, 0.75), 1.4, true)
				for hi in range(-2, 3):
					var off := float(hi) * zr * 0.35
					var h_span := sqrt(maxf(0.0, zr * zr - off * off))
					draw_line(zc + Vector2(-h_span, off), zc + Vector2(h_span, off), Color(0.65, 0.67, 0.72, 0.55), 1.0)

		# Range rings at 100 m and 500 m from player
		var p_pos: Vector3 = map_data.get("player_pos", Vector3.ZERO)
		var p_px := _world_to_map(p_pos.x, p_pos.z, center_px, px_per_m)
		for ring_m in [100.0, 500.0]:
			draw_arc(p_px, ring_m * px_per_m, 0.0, TAU, 64, dim, 1.1, true)
			draw_string(font, p_px + Vector2(4.0, -ring_m * px_per_m + 14.0), "%d M" % int(ring_m), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, muted)

		# Asset markers (SHIP, DEPOT, REACTOR, ROVER, HOPPER)
		for m_key in [
			{"k": "ship_pos", "lbl": "SHIP", "sz": 7.0},
			{"k": "depot_pos", "lbl": "DEPOT", "sz": 6.0},
			{"k": "reactor_pos", "lbl": "REACTOR", "sz": 6.0},
			{"k": "rover_pos", "lbl": "ROVER", "sz": 6.0},
			{"k": "hopper_pos", "lbl": "HOPPER", "sz": 5.5},
		]:
			if map_data.has(m_key["k"]):
				var wp: Vector3 = map_data[m_key["k"]]
				var mp := _world_to_map(wp.x, wp.z, center_px, px_per_m)
				var s := float(m_key["sz"])
				draw_rect(Rect2(mp.x - s * 0.5, mp.y - s * 0.5, s, s), ink, false, 1.8)
				draw_string(font, mp + Vector2(s + 3.0, 4.0), str(m_key["lbl"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)

		# Player arrow with heading (look_yaw = 0 -> -Z = North/Up)
		var yaw := float(map_data.get("player_yaw", 0.0))
		var fwd := Vector2(-sin(yaw), -cos(yaw)).normalized()
		var right := Vector2(-fwd.y, fwd.x)
		var arrow := PackedVector2Array([
			p_px + fwd * 11.0,
			p_px - fwd * 7.0 + right * 6.5,
			p_px - fwd * 4.0,
			p_px - fwd * 7.0 - right * 6.5,
		])
		draw_colored_polygon(arrow, ink)

		# North indicator
		draw_string(font, Vector2(size.x - 36, 24), "N ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)


func _init() -> void:
	add_theme_stylebox_override("panel", VisorTheme.panel_big())
	custom_minimum_size = Vector2(940, 690)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	add_child(vb)

	var header := HBoxContainer.new()
	_title = VisorTheme.label("SUIT TACTICAL MAP · NORTH UP", 32, VisorTheme.INK, true)
	header.add_child(_title)
	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)
	_coord_lbl = VisorTheme.label("LZ  X: +0.0 M   Z: +0.0 M", 22, VisorTheme.MUTED, true)
	_coord_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_coord_lbl)
	vb.add_child(header)

	_canvas = _MapCanvas.new()
	vb.add_child(_canvas)

	var footer := HBoxContainer.new()
	_back_btn = PanelContainer.new()
	_back_btn.add_theme_stylebox_override("panel", VisorTheme.back_chip())
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	brow.add_child(VisorIcon.new("back", VisorTheme.INK, 40))
	var blab := VisorTheme.label("BACK", 24, VisorTheme.INK, true)
	blab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brow.add_child(blab)
	_back_btn.add_child(brow)
	_back_btn.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			back_pressed.emit())
	footer.add_child(_back_btn)
	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(fsp)
	var legend := VisorTheme.label("RIM · SHADOW FLOOR · HATCHED ICE · 100M / 500M RINGS", 18, VisorTheme.FAINT, true)
	legend.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(legend)
	vb.add_child(footer)
	visible = false


func open_map(data: Dictionary) -> void:
	update_map(data)
	visible = true


func update_map(data: Dictionary) -> void:
	var p: Vector3 = data.get("player_pos", Vector3.ZERO)
	_coord_lbl.text = "LZ  X: %+.1f M   Z: %+.1f M" % [p.x, p.z]
	_canvas.map_data = data
	_canvas.queue_redraw()


func close_map() -> void:
	visible = false
