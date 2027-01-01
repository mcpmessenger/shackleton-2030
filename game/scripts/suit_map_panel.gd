class_name VisorMapPanel
extends PanelContainer

## Fullscreen monochrome VisorKit Suit Map (Heading-Up, Player-Centred, Topo + Scan-Fed).

signal back_pressed

const RANGE_LOCAL := "local"
const RANGE_CRATER := "crater"
const LOCAL_RADIUS_M := 250.0
const CRATER_RADIUS_M := 500.0
const LOCAL_FIT_M := 530.0
const CRATER_FIT_M := 1060.0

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
	var display_yaw: float = 0.0
	var target_yaw: float = 0.0
	var last_label_rects: Dictionary = {}
	var last_zone_draws: Array = []
	var last_marker_screen_pos: Dictionary = {}
	var last_north_tick_pos: Vector2 = Vector2.ZERO
	var last_px_per_m: float = 1.0

	func _init() -> void:
		custom_minimum_size = Vector2(1460, 650)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = MOUSE_FILTER_IGNORE
		clip_contents = true

	func _world_to_map(wx: float, wz: float, p_pos: Vector3, yaw: float, center_px: Vector2, px_per_m: float) -> Vector2:
		# Heading-up, player-centred:
		# North = -Z, East = +X. Look yaw = 0 faces -Z; +yaw turns left (CCW).
		var fwd_xz := Vector2(-sin(yaw), -cos(yaw))
		var right_xz := Vector2(cos(yaw), -sin(yaw))
		var delta := Vector2(wx - p_pos.x, wz - p_pos.z)
		return Vector2(
			center_px.x + delta.dot(right_xz) * px_per_m,
			center_px.y - delta.dot(fwd_xz) * px_per_m
		)

	func _draw() -> void:
		var bg := Color(0.055, 0.059, 0.067, 1.0)
		var border := Color(0.32, 0.34, 0.38, 1.0)
		var ink := Color(0.94, 0.95, 0.97, 1.0)
		var muted := Color(0.64, 0.66, 0.70, 1.0)
		var dim := Color(0.32, 0.34, 0.38, 0.80)

		draw_rect(Rect2(Vector2.ZERO, size), bg, true)
		draw_rect(Rect2(Vector2.ZERO, size), border, false, 1.5)

		var font := ThemeDB.fallback_font
		var center_px := size * 0.5
		var is_local := (range_mode == "local")
		var px_per_m := (minf(size.x, size.y) / LOCAL_FIT_M) if is_local else (minf(size.x, size.y) / CRATER_FIT_M)
		last_px_per_m = px_per_m
		last_label_rects.clear()
		last_zone_draws.clear()
		last_marker_screen_pos.clear()

		var p_pos: Vector3 = map_data.get("player_pos", Vector3.ZERO)
		var yaw := display_yaw

		# 1. Hypsometric monochrome bands (higher = lighter), world-rotated around player
		var topo_all: Dictionary = map_data.get("topo", {})
		var topo: Dictionary = topo_all.get("local" if is_local else "crater", {})
		if topo.has("hypso_tex") and topo["hypso_tex"] is Texture2D:
			var tex: Texture2D = topo["hypso_tex"]
			var half_ext := float(topo.get("half_extent", 420.0))
			var fwd_xz := Vector2(-sin(yaw), -cos(yaw))
			var right_xz := Vector2(cos(yaw), -sin(yaw))
			var rot_ang := atan2(right_xz.y, right_xz.x)
			var origin_off := _world_to_map(-half_ext, -half_ext, p_pos, yaw, center_px, px_per_m)
			draw_set_transform(origin_off, rot_ang, Vector2(px_per_m, px_per_m))
			draw_texture_rect(tex, Rect2(0.0, 0.0, half_ext * 2.0, half_ext * 2.0), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# 2. Shadowed crater floor (x >= shadow_x inside rim), under contours
		var rim_r := float(map_data.get("rim_radius", 330.0))
		var shadow_x := float(map_data.get("shadow_x", 220.0))
		var sh_pts := PackedVector2Array()
		for i in range(25):
			var a := lerpf(-PI * 0.45, PI * 0.45, float(i) / 24.0)
			var rx := maxf(shadow_x, cos(a) * rim_r)
			var rz := sin(a) * rim_r
			sh_pts.append(_world_to_map(rx, rz, p_pos, yaw, center_px, px_per_m))
		if sh_pts.size() >= 3:
			draw_colored_polygon(sh_pts, Color(0.02, 0.022, 0.026, 0.62))

		# 3. Topographic contours (world-rotated)
		if topo.has("minor_segs"):
			var minor_world: PackedVector2Array = topo["minor_segs"]
			if minor_world.size() >= 2:
				var minor_scr := PackedVector2Array()
				minor_scr.resize(minor_world.size())
				for i in range(minor_world.size()):
					var wpt := minor_world[i]
					minor_scr[i] = _world_to_map(wpt.x, wpt.y, p_pos, yaw, center_px, px_per_m)
				draw_multiline(minor_scr, Color(0.36, 0.38, 0.42, 0.45), 1.0, false)
		if topo.has("major_segs"):
			var major_world: PackedVector2Array = topo["major_segs"]
			if major_world.size() >= 2:
				var major_scr := PackedVector2Array()
				major_scr.resize(major_world.size())
				for i in range(major_world.size()):
					var wpt := major_world[i]
					major_scr[i] = _world_to_map(wpt.x, wpt.y, p_pos, yaw, center_px, px_per_m)
				draw_multiline(major_scr, Color(0.62, 0.64, 0.68, 0.72), 1.6, false)

		# Major contour elevation labels (>= 26 px)
		var c_bounds := Rect2(8.0, 28.0, maxf(40.0, size.x - 16.0), maxf(40.0, size.y - 36.0))
		for lbl_item in topo.get("major_labels", []):
			var wp: Vector2 = lbl_item["pos"]
			var sp := _world_to_map(wp.x, wp.y, p_pos, yaw, center_px, px_per_m)
			if c_bounds.has_point(sp):
				var el_txt := "%dM" % roundi(float(lbl_item["elev"]))
				draw_string(font, sp + Vector2(3.0, -3.0), el_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.70, 0.72, 0.76, 0.78))

		# 4. Crater rim ring (world-rotated polygon)
		var rim_pts: Array = map_data.get("rim_points", [])
		if rim_pts.size() >= 3:
			var poly := PackedVector2Array()
			for pt in rim_pts:
				var v := pt as Vector2
				poly.append(_world_to_map(v.x, v.y, p_pos, yaw, center_px, px_per_m))
			poly.append(poly[0])
			draw_polyline(poly, Color(0.58, 0.60, 0.65, 0.85), 2.0, true)
		else:
			var rim_c := _world_to_map(0.0, 0.0, p_pos, yaw, center_px, px_per_m)
			draw_arc(rim_c, rim_r * px_per_m, 0.0, TAU, 64, Color(0.58, 0.60, 0.65, 0.85), 2.0, true)

		# 5. Latest scan sweep ring (120 M)
		var sweep: Dictionary = map_data.get("sweep", {})
		if bool(sweep.get("fresh", false)):
			var swp_pos: Vector3 = sweep.get("pos", Vector3.ZERO)
			var swp_r := float(sweep.get("radius", 120.0)) * px_per_m
			var swp_c := _world_to_map(swp_pos.x, swp_pos.z, p_pos, yaw, center_px, px_per_m)
			draw_arc(swp_c, swp_r, 0.0, TAU, 64, Color(0.85, 0.87, 0.90, 0.32), 1.4, true)

		# 6. Ice zones: true radius at BOTH ranges (hatched unknown/suspect, solid confirmed, dim empty)
		for z in map_data.get("zones", []):
			var zp: Vector2 = z.get("pos", Vector2.ZERO)
			var data_r := float(z.get("radius", 24.0))
			var zr := data_r * px_per_m
			var zc := _world_to_map(zp.x, zp.y, p_pos, yaw, center_px, px_per_m)
			var st := str(z.get("status", "unscanned"))
			var is_known := bool(z.get("known", false))
			last_zone_draws.append({
				"pos": zc,
				"radius_px": zr,
				"data_radius_m": data_r,
				"px_per_m": px_per_m,
				"status": st,
				"known": is_known,
			})
			if is_known and st == "confirmed":
				draw_circle(zc, zr, Color(ink.r, ink.g, ink.b, 0.38))
				draw_arc(zc, zr, 0.0, TAU, 32, ink, 2.2, true)
			elif is_known and st == "empty":
				draw_arc(zc, zr, 0.0, TAU, 28, Color(0.32, 0.34, 0.38, 0.55), 1.4, true)
			else:
				draw_circle(zc, zr, Color(0.70, 0.72, 0.76, 0.08))
				draw_arc(zc, zr, 0.0, TAU, 32, Color(0.75, 0.77, 0.82, 0.80), 1.6, true)
				var step_px := maxf(5.5, zr * 0.25)
				var d := -zr + step_px * 0.5
				var diag := Vector2(0.70710678, -0.70710678)
				var perp := Vector2(0.70710678, 0.70710678)
				while d < zr:
					var half_len := sqrt(maxf(0.0, zr * zr - d * d))
					if half_len > 1.0:
						var mid := zc + perp * d
						draw_line(mid - diag * half_len, mid + diag * half_len, Color(0.72, 0.74, 0.78, 0.65), 1.2, true)
					d += step_px

		# 7. Range rings centred on PLAYER (LOCAL: 50 / 100 / 250 M; CRATER: 100 / 250 / 500 M)
		var rings: Array = [50.0, 100.0, 250.0] if is_local else [100.0, 250.0, 500.0]
		for ring_m in rings:
			var r_px := float(ring_m) * px_per_m
			draw_arc(center_px, r_px, 0.0, TAU, 64, dim, 1.2, true)
			draw_string(font, center_px + Vector2(6.0, -r_px + 26.0), "%dM" % int(ring_m), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, muted)

		# 8. Asset markers (+50% glyphs, live vs hollow last-known with age, >= 26 px labels + radial de-collision)
		var placed_rects: Array[Rect2] = []
		placed_rects.append(Rect2(center_px.x - 18.0, center_px.y - 18.0, 36.0, 36.0))
		var assets: Dictionary = map_data.get("assets", {})
		var markers: Array = []
		for m_key in [
			{"k": "ship_pos", "lbl": "SHIP", "sz": 10.5},
			{"k": "depot_pos", "lbl": "DEPOT", "sz": 9.0},
			{"k": "reactor_pos", "lbl": "REACTOR", "sz": 9.0},
			{"k": "rover_pos", "lbl": "ROVER", "sz": 9.0},
			{"k": "hopper_pos", "lbl": "HOPPER", "sz": 8.25},
		]:
			var k: String = m_key["k"]
			var wp := Vector3.ZERO
			var is_live := true
			var age_s := 0.0
			if assets.has(k):
				var ad: Dictionary = assets[k]
				wp = ad.get("pos", Vector3.ZERO)
				is_live = bool(ad.get("live", true))
				age_s = float(ad.get("age_s", 0.0))
			elif map_data.has(k):
				wp = map_data[k]
			else:
				continue

			var mp := _world_to_map(wp.x, wp.z, p_pos, yaw, center_px, px_per_m)
			last_marker_screen_pos[k] = mp
			var s := float(m_key["sz"])
			var lbl_txt := str(m_key["lbl"])
			if is_live:
				draw_rect(Rect2(mp.x - s * 0.5, mp.y - s * 0.5, s, s), ink, true)
			else:
				# Hollow last-known diamond + age label
				var hs := s * 0.72
				var diam := PackedVector2Array([
					mp + Vector2(0.0, -hs),
					mp + Vector2(hs, 0.0),
					mp + Vector2(0.0, hs),
					mp + Vector2(-hs, 0.0),
					mp + Vector2(0.0, -hs),
				])
				draw_polyline(diam, muted, 1.8, true)
				var age_m := maxi(0, int(age_s / 60.0))
				lbl_txt = "%s · %dM" % [lbl_txt, age_m]
			placed_rects.append(Rect2(mp.x - s * 0.5 - 3.0, mp.y - s * 0.5 - 3.0, s + 6.0, s + 6.0))
			markers.append({"mp": mp, "lbl": lbl_txt, "base_lbl": str(m_key["lbl"]), "sz": s, "live": is_live})

		var bounds := Rect2(8.0, 28.0, maxf(80.0, size.x - 16.0), maxf(80.0, size.y - 36.0))
		for mk in markers:
			var mp: Vector2 = mk["mp"]
			var lbl: String = mk["lbl"]
			var base_lbl: String = mk["base_lbl"]
			var s: float = mk["sz"]
			var is_live: bool = mk["live"]
			var tsz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
			var lw := maxf(tsz.x, float(lbl.length()) * 14.5)
			var lh := 28.0
			var chosen_rect := _place_label_rect(mp, s, lw, lh, placed_rects, bounds)
			placed_rects.append(chosen_rect)
			last_label_rects[base_lbl] = chosen_rect
			var baseline := Vector2(chosen_rect.position.x, chosen_rect.position.y + 22.0)
			if mp.distance_to(chosen_rect.get_center()) > s + 24.0:
				var anchor := Vector2(
					clampf(mp.x, chosen_rect.position.x, chosen_rect.end.x),
					clampf(mp.y, chosen_rect.position.y, chosen_rect.end.y)
				)
				draw_line(mp, anchor, muted, 1.2, true)
			draw_string(font, baseline, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink if is_live else muted)

		# 9. Player arrow fixed at centre, pointing UP (+50% size)
		var arrow := PackedVector2Array([
			center_px + Vector2(0.0, -16.5),
			center_px + Vector2(9.75, 10.5),
			center_px + Vector2(0.0, 6.0),
			center_px + Vector2(-9.75, 10.5),
		])
		draw_colored_polygon(arrow, ink)

		# 10. Rim North tick + "N" travelling around panel edge
		# World north = (0, -1); in heading-up screen space: nx = sin(yaw), ny = -cos(yaw)
		var ndir := Vector2(sin(yaw), -cos(yaw)).normalized()
		var hw := maxf(20.0, size.x * 0.5 - 6.0)
		var hh := maxf(20.0, size.y * 0.5 - 6.0)
		var t_edge := minf(hw / maxf(absf(ndir.x), 0.0001), hh / maxf(absf(ndir.y), 0.0001))
		var rim_pt := center_px + ndir * t_edge
		last_north_tick_pos = rim_pt
		draw_line(rim_pt, rim_pt - ndir * 16.0, ink, 3.0, true)
		var n_pos := rim_pt - ndir * 30.0 + Vector2(-9.0, 9.0)
		n_pos.x = clampf(n_pos.x, 8.0, size.x - 28.0)
		n_pos.y = clampf(n_pos.y, 28.0, size.y - 8.0)
		draw_string(font, n_pos, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)

	func _place_label_rect(mp: Vector2, sz: float, lw: float, lh: float, occupied: Array[Rect2], bounds: Rect2) -> Rect2:
		var def_rect := Rect2(mp.x + sz + 8.0, mp.y - lh * 0.5, lw, lh)
		if bounds.encloses(def_rect) and not _overlaps_any(def_rect, occupied, 4.0):
			return def_rect
		var radii: Array[float] = [34.0, 58.0, 84.0, 112.0, 144.0, 180.0]
		for r: float in radii:
			for step_i in range(16):
				var ang: float = float(step_i) * (TAU / 16.0)
				var cx: float = mp.x + cos(ang) * r
				var cy: float = mp.y + sin(ang) * r
				var cand := Rect2(cx - lw * 0.5, cy - lh * 0.5, lw, lh)
				cand.position.x = clampf(cand.position.x, bounds.position.x, bounds.end.x - lw)
				cand.position.y = clampf(cand.position.y, bounds.position.y, bounds.end.y - lh)
				if not _overlaps_any(cand, occupied, 4.0):
					return cand
		def_rect.position.x = clampf(def_rect.position.x, bounds.position.x, bounds.end.x - lw)
		def_rect.position.y = clampf(def_rect.position.y, bounds.position.y, bounds.end.y - lh)
		return def_rect

	func _overlaps_any(r: Rect2, occupied: Array[Rect2], pad: float) -> bool:
		var padded := r.grow(pad)
		for o in occupied:
			if padded.intersects(o):
				return true
		return false


func _init() -> void:
	add_theme_stylebox_override("panel", VisorTheme.panel_big())
	custom_minimum_size = Vector2(1520, 828)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	var header := HBoxContainer.new()
	_title = VisorTheme.label("SUIT TACTICAL MAP · HEADING UP", 32, VisorTheme.INK, true)
	header.add_child(_title)
	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)
	_coord_lbl = VisorTheme.label("X: +0.0 M  Z: +0.0 M  HDG 000°", 26, VisorTheme.MUTED, true)
	_coord_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_coord_lbl)
	vb.add_child(header)

	_canvas = _MapCanvas.new()
	vb.add_child(_canvas)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	_back_btn = PanelContainer.new()
	_back_btn.add_theme_stylebox_override("panel", VisorTheme.back_chip())
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	brow.add_child(VisorIcon.new("back", VisorTheme.INK, 40))
	var blab := VisorTheme.label("BACK", 26, VisorTheme.INK, true)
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
	_range_lbl = VisorTheme.label("RANGE: LOCAL", 26, VisorTheme.INK, true)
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
	_legend_lbl = VisorTheme.label("LOCAL 250M · 2/10M TOPO · SWEEP 120M", 26, VisorTheme.FAINT, true)
	_legend_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_legend_lbl)
	vb.add_child(footer)
	visible = false


func open_map(data: Dictionary) -> void:
	_canvas.display_yaw = float(data.get("player_yaw", 0.0))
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
			"LOCAL 250M · 2/10M TOPO · SWEEP 120M"
			if m == RANGE_LOCAL
			else "CRATER 500M · 10/50M TOPO · SWEEP 120M"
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


func get_marker_screen_pos(key: String) -> Vector2:
	return _canvas.last_marker_screen_pos.get(key, Vector2(-1.0, -1.0))


func get_north_tick_pos() -> Vector2:
	return _canvas.last_north_tick_pos


func get_canvas_center() -> Vector2:
	return _canvas.size * 0.5


func get_contour_samples() -> Array:
	var topo_all: Dictionary = _canvas.map_data.get("topo", {})
	var topo: Dictionary = topo_all.get("local" if _canvas.range_mode == RANGE_LOCAL else "crater", {})
	return topo.get("major_labels", [])


func tick_rotation(dt: float) -> void:
	if not visible:
		return
	var diff := absf(angle_difference(_canvas.display_yaw, _canvas.target_yaw))
	if diff > 0.0005:
		_canvas.display_yaw = lerp_angle(_canvas.display_yaw, _canvas.target_yaw, minf(1.0, dt * 10.0))
		_canvas.queue_redraw()


func update_map(data: Dictionary) -> void:
	var p: Vector3 = data.get("player_pos", Vector3.ZERO)
	var yaw := float(data.get("player_yaw", 0.0))
	_canvas.target_yaw = yaw
	var hdg := int(roundi(fposmod(-rad_to_deg(yaw), 360.0))) % 360
	_coord_lbl.text = "X: %+.1f M  Z: %+.1f M  HDG %03d°" % [p.x, p.z, hdg]
	_canvas.map_data = data
	_canvas.queue_redraw()


func close_map() -> void:
	visible = false


static func precompute_topo(terrain_sampler: Callable) -> Dictionary:
	return {
		"local": _build_topo_range(terrain_sampler, 420.0, 12.0, 2.0, 10.0),
		"crater": _build_topo_range(terrain_sampler, 600.0, 20.0, 10.0, 50.0),
	}


static func _build_topo_range(terrain_sampler: Callable, half_extent: float, step_m: float, minor_iv: float, major_iv: float) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var n := int(roundi((half_extent * 2.0) / step_m)) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var min_h := INF
	var max_h := -INF
	for iz in range(n):
		var wz := -half_extent + float(iz) * step_m
		for ix in range(n):
			var wx := -half_extent + float(ix) * step_m
			var h := float(terrain_sampler.call(wx, wz))
			heights[iz * n + ix] = h
			if h < min_h:
				min_h = h
			if h > max_h:
				max_h = h

	var span := maxf(1.0, max_h - min_h)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for iz in range(n):
		for ix in range(n):
			var norm := clampf((heights[iz * n + ix] - min_h) / span, 0.0, 1.0)
			# Subtle monochrome hypsometric bands (higher = lighter)
			var banded := floorf(norm * 10.0) / 10.0
			var lum := lerpf(0.04, 0.17, banded * 0.7 + norm * 0.3)
			img.set_pixel(ix, iz, Color(lum, lum * 1.02, lum * 1.06, 1.0))
	var hypso_tex := ImageTexture.create_from_image(img)

	var minor_segs := PackedVector2Array()
	var major_segs := PackedVector2Array()
	var major_labels: Array = []

	var start_lvl := floorf(min_h / minor_iv) * minor_iv
	var lvl := start_lvl
	while lvl <= max_h:
		var is_major := absf(fposmod(absf(lvl), major_iv)) < 0.01 or absf(fposmod(absf(lvl), major_iv) - major_iv) < 0.01
		var target := major_segs if is_major else minor_segs
		var seg_count := 0
		for iz in range(n - 1):
			var z0 := -half_extent + float(iz) * step_m
			var z1 := z0 + step_m
			for ix in range(n - 1):
				var x0 := -half_extent + float(ix) * step_m
				var x1 := x0 + step_m
				var h00 := heights[iz * n + ix]
				var h10 := heights[iz * n + ix + 1]
				var h11 := heights[(iz + 1) * n + ix + 1]
				var h01 := heights[(iz + 1) * n + ix]
				var mask := (1 if h00 >= lvl else 0) | (2 if h10 >= lvl else 0) | (4 if h11 >= lvl else 0) | (8 if h01 >= lvl else 0)
				if mask == 0 or mask == 15:
					continue
				var pts := _marching_cell(x0, z0, x1, z1, h00, h10, h11, h01, lvl, mask)
				for p_idx in range(0, pts.size(), 2):
					target.append(pts[p_idx])
					target.append(pts[p_idx + 1])
					if is_major:
						if seg_count % 22 == 6 and major_labels.size() < 40:
							major_labels.append({"pos": (pts[p_idx] + pts[p_idx + 1]) * 0.5, "elev": lvl})
						seg_count += 1
		lvl += minor_iv

	var gen_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	return {
		"grid_n": n,
		"step_m": step_m,
		"half_extent": half_extent,
		"minor_iv": minor_iv,
		"major_iv": major_iv,
		"min_elev": min_h,
		"max_elev": max_h,
		"gen_ms": gen_ms,
		"hypso_tex": hypso_tex,
		"minor_segs": minor_segs,
		"major_segs": major_segs,
		"major_labels": major_labels,
	}


static func _interp_edge(ax: float, az: float, bx: float, bz: float, ha: float, hb: float, lvl: float) -> Vector2:
	var denom := hb - ha
	var t := clampf((lvl - ha) / denom, 0.0, 1.0) if absf(denom) > 0.0001 else 0.5
	return Vector2(lerpf(ax, bx, t), lerpf(az, bz, t))


static func _marching_cell(x0: float, z0: float, x1: float, z1: float, h00: float, h10: float, h11: float, h01: float, lvl: float, mask: int) -> Array[Vector2]:
	var e0 := _interp_edge(x0, z0, x1, z0, h00, h10, lvl) # top
	var e1 := _interp_edge(x1, z0, x1, z1, h10, h11, lvl) # right
	var e2 := _interp_edge(x1, z1, x0, z1, h11, h01, lvl) # bottom
	var e3 := _interp_edge(x0, z1, x0, z0, h01, h00, lvl) # left
	match mask:
		1, 14: return [e3, e0]
		2, 13: return [e0, e1]
		3, 12: return [e3, e1]
		4, 11: return [e1, e2]
		5: return [e3, e0, e1, e2]
		6, 9: return [e0, e2]
		7, 8: return [e3, e2]
		10: return [e0, e1, e3, e2]
		_: return []
