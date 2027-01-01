class_name VisorMapPanel
extends PanelContainer

## Fullscreen monochrome VisorKit Suit Map (North-up, live state, no amber/blue).

signal back_pressed

const RANGE_LOCAL := "local"
const RANGE_CRATER := "crater"
const LOCAL_RADIUS_M := 250.0
const CRATER_FIT_M := 840.0

var _title: Label
var _coord_lbl: Label
var _canvas: _MapCanvas
var _back_btn: PanelContainer
var _range_btn: PanelContainer
var _range_lbl: Label
var _legend_lbl: Label


class _MapCanvas extends Control:
	var map_data: Dictionary = {}
	var range_mode: String = "local"
	var last_label_rects: Dictionary = {}
	var last_zone_draws: Array = []
	var last_px_per_m: float = 1.0

	func _init() -> void:
		custom_minimum_size = Vector2(880, 500)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = MOUSE_FILTER_IGNORE
		clip_contents = true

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
		var is_local := (range_mode == "local")
		var px_per_m := (minf(size.x, size.y) / (LOCAL_RADIUS_M * 2.12)) if is_local else (minf(size.x, size.y) / CRATER_FIT_M)
		last_px_per_m = px_per_m
		last_label_rects.clear()
		last_zone_draws.clear()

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

		# Ice zones: true radius at BOTH ranges — hatched (suspect), solid fill (confirmed), dim outline (empty)
		for z in map_data.get("zones", []):
			var zp: Vector2 = z.get("pos", Vector2.ZERO)
			var data_r := float(z.get("radius", 24.0))
			var zr := data_r * px_per_m
			var zc := _world_to_map(zp.x, zp.y, center_px, px_per_m)
			var st := str(z.get("status", "unscanned"))
			last_zone_draws.append({
				"pos": zc,
				"radius_px": zr,
				"data_radius_m": data_r,
				"px_per_m": px_per_m,
				"status": st,
			})
			if st == "confirmed":
				draw_circle(zc, zr, Color(ink.r, ink.g, ink.b, 0.38))
				draw_arc(zc, zr, 0.0, TAU, 32, ink, 2.0, true)
			elif st == "empty":
				draw_arc(zc, zr, 0.0, TAU, 28, Color(0.32, 0.34, 0.38, 0.55), 1.2, true)
			else:
				# Hatched area at true radius zr (diagonal 45-deg hatch lines inside circle)
				draw_circle(zc, zr, Color(0.70, 0.72, 0.76, 0.08))
				draw_arc(zc, zr, 0.0, TAU, 32, Color(0.75, 0.77, 0.82, 0.80), 1.5, true)
				var step_px := maxf(5.5, zr * 0.28)
				var d := -zr + step_px * 0.5
				var diag := Vector2(0.70710678, -0.70710678)
				var perp := Vector2(0.70710678, 0.70710678)
				while d < zr:
					var half_len := sqrt(maxf(0.0, zr * zr - d * d))
					if half_len > 1.0:
						var mid := zc + perp * d
						draw_line(mid - diag * half_len, mid + diag * half_len, Color(0.72, 0.74, 0.78, 0.65), 1.1, true)
					d += step_px

		# Range rings: LOCAL = 50 / 100 / 250 M centred on LZ; CRATER = 100 / 500 M
		var p_pos: Vector3 = map_data.get("player_pos", Vector3.ZERO)
		var p_px := _world_to_map(p_pos.x, p_pos.z, center_px, px_per_m)
		var rings: Array = [50.0, 100.0, 250.0] if is_local else [100.0, 500.0]
		var ring_origin := center_px if is_local else p_px
		for ring_m in rings:
			var r_px := float(ring_m) * px_per_m
			draw_arc(ring_origin, r_px, 0.0, TAU, 64, dim, 1.1, true)
			draw_string(font, ring_origin + Vector2(4.0, -r_px + 14.0), "%d M" % int(ring_m), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, muted)

		# Asset markers (SHIP, DEPOT, REACTOR, ROVER, HOPPER) with radial label de-collision
		var placed_rects: Array[Rect2] = []
		placed_rects.append(Rect2(p_px.x - 13.0, p_px.y - 13.0, 26.0, 26.0))
		var markers: Array = []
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
				placed_rects.append(Rect2(mp.x - s * 0.5 - 2.0, mp.y - s * 0.5 - 2.0, s + 4.0, s + 4.0))
				markers.append({"mp": mp, "lbl": str(m_key["lbl"]), "sz": s})

		var bounds := Rect2(4.0, 18.0, maxf(40.0, size.x - 8.0), maxf(40.0, size.y - 24.0))
		for mk in markers:
			var mp: Vector2 = mk["mp"]
			var lbl: String = mk["lbl"]
			var s: float = mk["sz"]
			var tsz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
			var lw := maxf(tsz.x, float(lbl.length()) * 7.5)
			var lh := 15.0
			var chosen_rect := _place_label_rect(mp, s, lw, lh, placed_rects, bounds)
			placed_rects.append(chosen_rect)
			last_label_rects[lbl] = chosen_rect
			var baseline := Vector2(chosen_rect.position.x, chosen_rect.position.y + 12.0)
			if mp.distance_to(chosen_rect.get_center()) > s + 18.0:
				var anchor := Vector2(
					clampf(mp.x, chosen_rect.position.x, chosen_rect.end.x),
					clampf(mp.y, chosen_rect.position.y, chosen_rect.end.y)
				)
				draw_line(mp, anchor, muted, 1.0, true)
			draw_string(font, baseline, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)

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

	func _place_label_rect(mp: Vector2, sz: float, lw: float, lh: float, occupied: Array[Rect2], bounds: Rect2) -> Rect2:
		var def_rect := Rect2(mp.x + sz + 5.0, mp.y - 8.0, lw, lh)
		if bounds.encloses(def_rect) and not _overlaps_any(def_rect, occupied, 3.0):
			return def_rect
		var radii: Array[float] = [24.0, 40.0, 58.0, 78.0, 98.0, 120.0]
		for r: float in radii:
			for step_i in range(16):
				var ang: float = float(step_i) * (TAU / 16.0)
				var cx: float = mp.x + cos(ang) * r
				var cy: float = mp.y + sin(ang) * r
				var cand := Rect2(cx - lw * 0.5, cy - lh * 0.5, lw, lh)
				cand.position.x = clampf(cand.position.x, bounds.position.x, bounds.end.x - lw)
				cand.position.y = clampf(cand.position.y, bounds.position.y, bounds.end.y - lh)
				if not _overlaps_any(cand, occupied, 3.0):
					return cand
		return def_rect

	func _overlaps_any(r: Rect2, occupied: Array[Rect2], pad: float) -> bool:
		var padded := r.grow(pad)
		for o in occupied:
			if padded.intersects(o):
				return true
		return false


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
	footer.add_theme_constant_override("separation", 10)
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

	_range_btn = PanelContainer.new()
	_range_btn.add_theme_stylebox_override("panel", VisorTheme.back_chip())
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 8)
	rrow.add_child(VisorIcon.new("radar", VisorTheme.INK, 34))
	_range_lbl = VisorTheme.label("RANGE: LOCAL", 22, VisorTheme.INK, true)
	_range_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rrow.add_child(_range_lbl)
	_range_btn.add_child(rrow)
	_range_btn.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			toggle_range())
	footer.add_child(_range_btn)

	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(fsp)
	_legend_lbl = VisorTheme.label("LOCAL 250M · 50/100/250M RINGS · HATCHED ICE", 17, VisorTheme.FAINT, true)
	_legend_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_legend_lbl)
	vb.add_child(footer)
	visible = false


func open_map(data: Dictionary) -> void:
	set_range_mode(RANGE_LOCAL)
	update_map(data)
	visible = true


func set_range_mode(mode_name: String) -> void:
	var m := RANGE_CRATER if mode_name == RANGE_CRATER else RANGE_LOCAL
	_canvas.range_mode = m
	if _range_lbl != null:
		_range_lbl.text = "RANGE: LOCAL" if m == RANGE_LOCAL else "RANGE: CRATER"
	if _legend_lbl != null:
		_legend_lbl.text = (
			"LOCAL 250M · 50/100/250M RINGS · HATCHED ICE"
			if m == RANGE_LOCAL
			else "CRATER 500M · RIM · SHADOW FLOOR · HATCHED ICE"
		)
	_canvas.queue_redraw()


func toggle_range() -> void:
	set_range_mode(RANGE_CRATER if _canvas.range_mode == RANGE_LOCAL else RANGE_LOCAL)


func get_range_mode() -> String:
	return _canvas.range_mode


func get_label_rects() -> Dictionary:
	return _canvas.last_label_rects.duplicate()


func get_zone_draw_info() -> Array:
	return _canvas.last_zone_draws.duplicate()


func update_map(data: Dictionary) -> void:
	var p: Vector3 = data.get("player_pos", Vector3.ZERO)
	_coord_lbl.text = "LZ  X: %+.1f M   Z: %+.1f M" % [p.x, p.z]
	_canvas.map_data = data
	_canvas.queue_redraw()


func close_map() -> void:
	visible = false
