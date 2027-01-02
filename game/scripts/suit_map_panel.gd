class_name VisorMapPanel
extends PanelContainer

## Fullscreen monochrome translucent VisorKit Suit Map (Heading-Up, Glowing Traces, Distances, Selection).

signal back_pressed

const RANGE_LOCAL := "local"
const RANGE_WIDE := "wide"
const RANGE_CRATER := "wide"
const RANGE_ORBITAL := "orbital"
const LOCAL_RADIUS_M := 250.0
const WIDE_RADIUS_M := 2000.0
const CRATER_RADIUS_M := 2000.0
const LOCAL_FIT_M := 530.0
const WIDE_FIT_M := 4240.0
const ORBITAL_FIT_M := 8600.0
const CRATER_FIT_M := 4240.0
const GLASS_FILL_ALPHA := 0.55

static var _persisted_range_mode: String = RANGE_LOCAL
static var _persisted_selected_key: String = ""

var _title: Label
var _link_lbl: Label
var _nav_lbl: Label
var _coord_lbl: Label
var _vb: VBoxContainer
var _header_box: HBoxContainer
var _footer_box: HBoxContainer
var _canvas: _MapCanvas
var _back_btn: PanelContainer
var _range_btn: PanelContainer
var _range_lbl: Label
var _legend_lbl: Label
var _panel_style: StyleBoxFlat
var _compact_mode: bool = false


class _MapCanvas extends Control:
	var map_data: Dictionary = {}
	var range_mode: String = "local"
	var display_yaw: float = 0.0
	var target_yaw: float = 0.0
	var selected_key: String = ""
	var last_label_rects: Dictionary = {}
	var last_zone_draws: Array = []
	var last_marker_screen_pos: Dictionary = {}
	var last_marker_distances: Dictionary = {}
	var last_marker_world_pos: Dictionary = {}
	var last_marker_labels: Dictionary = {}
	var last_north_tick_pos: Vector2 = Vector2.ZERO
	var last_px_per_m: float = 1.0
	var last_selected_info: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(1512, 490)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = MOUSE_FILTER_IGNORE
		clip_contents = true

	func _world_to_map(wx: float, wz: float, p_pos: Vector3, yaw: float, center_px: Vector2, px_per_m: float) -> Vector2:
		# Heading-up, player-centred: North = -Z, East = +X.
		var fwd_xz := Vector2(-sin(yaw), -cos(yaw))
		var right_xz := Vector2(cos(yaw), -sin(yaw))
		var delta := Vector2(wx - p_pos.x, wz - p_pos.z)
		return Vector2(
			center_px.x + delta.dot(right_xz) * px_per_m,
			center_px.y - delta.dot(fwd_xz) * px_per_m
		)

	func map_px_to_world(local_px: Vector2) -> Vector2:
		var center_px := size * 0.5
		var fit_m := LOCAL_FIT_M if range_mode == "local" else (WIDE_FIT_M if range_mode == "wide" else ORBITAL_FIT_M)
		var px_per_m := minf(size.x, size.y) / fit_m
		var p_pos: Vector3 = map_data.get("player_pos", Vector3.ZERO)
		var is_orbital := (range_mode == "orbital")
		var origin_pos := Vector3.ZERO if is_orbital else p_pos
		var yaw := 0.0 if is_orbital else display_yaw
		var fwd_xz := Vector2(-sin(yaw), -cos(yaw))
		var right_xz := Vector2(cos(yaw), -sin(yaw))
		var dx_px := (local_px.x - center_px.x) / maxf(px_per_m, 0.0001)
		var dy_px := (center_px.y - local_px.y) / maxf(px_per_m, 0.0001)
		return Vector2(origin_pos.x, origin_pos.z) + right_xz * dx_px + fwd_xz * dy_px

	const UNDERLAY_COL := Color(0.0, 0.0, 0.0, 0.38)
	const UNDERLAY_PAD_W := 2.0

	func _trace_line(a: Vector2, b: Vector2, halo_w: float, halo_col: Color, core_w: float, core_col: Color) -> void:
		draw_line(a, b, UNDERLAY_COL, halo_w + UNDERLAY_PAD_W, true)
		draw_line(a, b, halo_col, halo_w, true)
		draw_line(a, b, core_col, core_w, true)

	func _trace_polyline(pts: PackedVector2Array, halo_w: float, halo_col: Color, core_w: float, core_col: Color) -> void:
		draw_polyline(pts, UNDERLAY_COL, halo_w + UNDERLAY_PAD_W, true)
		draw_polyline(pts, halo_col, halo_w, true)
		draw_polyline(pts, core_col, core_w, true)

	func _trace_multiline(segs: PackedVector2Array, halo_w: float, halo_col: Color, core_w: float, core_col: Color) -> void:
		draw_multiline(segs, UNDERLAY_COL, halo_w + UNDERLAY_PAD_W, false)
		draw_multiline(segs, halo_col, halo_w, false)
		draw_multiline(segs, core_col, core_w, false)

	func _trace_arc(c: Vector2, r: float, halo_w: float, halo_col: Color, core_w: float, core_col: Color, pts_n: int = 64) -> void:
		draw_arc(c, r, 0.0, TAU, pts_n, UNDERLAY_COL, halo_w + UNDERLAY_PAD_W, true)
		draw_arc(c, r, 0.0, TAU, pts_n, halo_col, halo_w, true)
		draw_arc(c, r, 0.0, TAU, pts_n, core_col, core_w, true)

	func _draw_outlined_string(font: Font, pos: Vector2, txt: String, fsize: int, col: Color) -> void:
		var out_col := Color(0.0, 0.0, 0.0, 0.85)
		draw_string(font, pos + Vector2(-1.0, 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, out_col)
		draw_string(font, pos + Vector2(1.0, 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, out_col)
		draw_string(font, pos + Vector2(0.0, -1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, out_col)
		draw_string(font, pos + Vector2(0.0, 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, out_col)
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)

	func _draw() -> void:
		var border := Color(0.55, 0.58, 0.64, 0.70)
		var ink := Color(0.96, 0.97, 1.0, 0.94)
		var muted := Color(0.72, 0.75, 0.80, 0.88)

		# Halo/Core constants (monochrome white)
		var minor_halo := Color(0.92, 0.94, 0.98, 0.08)
		var minor_core := Color(0.75, 0.78, 0.82, 0.48)
		var major_halo := Color(0.95, 0.97, 1.0, 0.16)
		var major_core := Color(0.96, 0.97, 1.0, 0.90)
		var ring_halo := Color(0.92, 0.95, 1.0, 0.11)
		var ring_core := Color(0.65, 0.68, 0.74, 0.65)
		var hi_halo := Color(0.96, 0.98, 1.0, 0.24)
		var hi_core := Color(1.0, 1.0, 1.0, 0.98)

		# Translucent canvas backing so world stays visible through overlay
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.040, 0.048, 0.16), true)
		draw_rect(Rect2(Vector2.ZERO, size), border, false, 1.5)

		var font := ThemeDB.fallback_font
		var center_px := size * 0.5
		var is_local := (range_mode == "local")
		var is_orbital := (range_mode == "orbital")
		var fit_m := LOCAL_FIT_M if is_local else (WIDE_FIT_M if range_mode == "wide" else ORBITAL_FIT_M)
		var px_per_m := minf(size.x, size.y) / fit_m
		last_px_per_m = px_per_m
		last_label_rects.clear()
		last_zone_draws.clear()
		last_marker_screen_pos.clear()
		last_marker_distances.clear()
		last_marker_world_pos.clear()
		last_marker_labels.clear()
		last_selected_info.clear()

		var p_pos: Vector3 = map_data.get("player_pos", Vector3.ZERO)
		var map_origin := Vector3.ZERO if is_orbital else p_pos
		var yaw := 0.0 if is_orbital else display_yaw

		# 1. Subtle translucent hypsometric bands (higher = lighter)
		var topo_all: Dictionary = map_data.get("topo", {})
		var topo_key := "local" if is_local else ("wide" if range_mode == "wide" else "orbital")
		var topo: Dictionary = topo_all.get(topo_key, {})
		if topo.has("hypso_tex") and topo["hypso_tex"] is Texture2D:
			var tex: Texture2D = topo["hypso_tex"]
			var half_ext := float(topo.get("half_extent", 420.0))
			var right_xz := Vector2(cos(yaw), -sin(yaw))
			var rot_ang := atan2(right_xz.y, right_xz.x)
			var origin_off := _world_to_map(-half_ext, -half_ext, map_origin, yaw, center_px, px_per_m)
			draw_set_transform(origin_off, rot_ang, Vector2(px_per_m, px_per_m))
			draw_texture_rect(tex, Rect2(0.0, 0.0, half_ext * 2.0, half_ext * 2.0), false, Color(1.0, 1.0, 1.0, 0.28))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# 2. Shadowed crater floor under contours
		var rim_r := float(map_data.get("rim_radius", 330.0))
		var shadow_x := float(map_data.get("shadow_x", 220.0))
		var sh_pts := PackedVector2Array()
		for i in range(25):
			var a := lerpf(-PI * 0.45, PI * 0.45, float(i) / 24.0)
			var rx := maxf(shadow_x, cos(a) * rim_r)
			var rz := sin(a) * rim_r
			sh_pts.append(_world_to_map(rx, rz, map_origin, yaw, center_px, px_per_m))
		if sh_pts.size() >= 3:
			draw_colored_polygon(sh_pts, Color(0.02, 0.022, 0.026, 0.24))

		# 3. Topographic contours (glowing sensor traces; minor gets half-strength halo)
		if topo.has("minor_segs"):
			var minor_world: PackedVector2Array = topo["minor_segs"]
			if minor_world.size() >= 2:
				var minor_scr := PackedVector2Array()
				minor_scr.resize(minor_world.size())
				for i in range(minor_world.size()):
					var wpt := minor_world[i]
					minor_scr[i] = _world_to_map(wpt.x, wpt.y, map_origin, yaw, center_px, px_per_m)
				_trace_multiline(minor_scr, 4.0, minor_halo, 1.0, minor_core)
		if topo.has("major_segs"):
			var major_world: PackedVector2Array = topo["major_segs"]
			if major_world.size() >= 2:
				var major_scr := PackedVector2Array()
				major_scr.resize(major_world.size())
				for i in range(major_world.size()):
					var wpt := major_world[i]
					major_scr[i] = _world_to_map(wpt.x, wpt.y, map_origin, yaw, center_px, px_per_m)
				_trace_multiline(major_scr, 5.5, major_halo, 1.6, major_core)

		# Major contour elevation labels (crisp, >= 26 px)
		var c_bounds := Rect2(8.0, 28.0, maxf(40.0, size.x - 16.0), maxf(40.0, size.y - 36.0))
		for lbl_item in topo.get("major_labels", []):
			var wp: Vector2 = lbl_item["pos"]
			var sp := _world_to_map(wp.x, wp.y, map_origin, yaw, center_px, px_per_m)
			if c_bounds.has_point(sp):
				var el_txt := "%dM" % roundi(float(lbl_item["elev"]))
				_draw_outlined_string(font, sp + Vector2(3.0, -3.0), el_txt, 26, Color(0.86, 0.89, 0.94, 0.92))

		# 4. Crater rim ring (glowing trace)
		var rim_pts: Array = map_data.get("rim_points", [])
		if rim_pts.size() >= 3:
			var poly := PackedVector2Array()
			for pt in rim_pts:
				var v := pt as Vector2
				poly.append(_world_to_map(v.x, v.y, map_origin, yaw, center_px, px_per_m))
			poly.append(poly[0])
			_trace_polyline(poly, 5.5, major_halo, 1.8, Color(0.75, 0.78, 0.84, 0.85))
		else:
			var rim_c := _world_to_map(0.0, 0.0, map_origin, yaw, center_px, px_per_m)
			_trace_arc(rim_c, rim_r * px_per_m, 5.5, major_halo, 1.8, Color(0.75, 0.78, 0.84, 0.85), 64)

		# 5. Latest scan sweep ring (120 M, LOCAL only)
		var sweep: Dictionary = map_data.get("sweep", {})
		if is_local and bool(sweep.get("fresh", false)):
			var swp_pos: Vector3 = sweep.get("pos", Vector3.ZERO)
			var swp_r := float(sweep.get("radius", 120.0)) * px_per_m
			var swp_c := _world_to_map(swp_pos.x, swp_pos.z, map_origin, yaw, center_px, px_per_m)
			_trace_arc(swp_c, swp_r, 5.5, Color(0.92, 0.95, 1.0, 0.12), 1.4, Color(0.88, 0.90, 0.95, 0.45), 64)

		# 6. Ice zones: true radius + glowing trace + "ICE — <DIST> M" label
		var placed_rects: Array[Rect2] = []
		placed_rects.append(Rect2(center_px.x - 18.0, center_px.y - 18.0, 36.0, 36.0))
		var bounds := Rect2(8.0, 28.0, maxf(80.0, size.x - 16.0), maxf(80.0, size.y - 36.0))
		for z in map_data.get("zones", []):
			var zp: Vector2 = z.get("pos", Vector2.ZERO)
			var data_r := float(z.get("radius", 24.0))
			var zr := data_r * px_per_m
			var zc := _world_to_map(zp.x, zp.y, map_origin, yaw, center_px, px_per_m)
			var z_dist := Vector2(zp.x - p_pos.x, zp.y - p_pos.z).length()
			var st := str(z.get("status", "unscanned"))
			var is_known := true if not is_local else bool(z.get("known", false))
			last_zone_draws.append({
				"pos": zc,
				"radius_px": zr,
				"data_radius_m": data_r,
				"px_per_m": px_per_m,
				"status": st,
				"known": is_known,
				"dist_m": z_dist,
			})
			if is_known and st == "confirmed":
				draw_circle(zc, zr, Color(ink.r, ink.g, ink.b, 0.30))
				_trace_arc(zc, zr, 5.5, major_halo, 2.0, ink, 32)
			elif is_known and st == "empty":
				_trace_arc(zc, zr, 4.0, minor_halo, 1.2, Color(0.45, 0.48, 0.54, 0.65), 28)
			else:
				draw_circle(zc, zr, Color(0.75, 0.78, 0.84, 0.08))
				_trace_arc(zc, zr, 5.0, major_halo, 1.5, Color(0.82, 0.85, 0.90, 0.80), 32)
				var step_px := maxf(5.5, zr * 0.25)
				var d := -zr + step_px * 0.5
				var diag := Vector2(0.70710678, -0.70710678)
				var perp := Vector2(0.70710678, 0.70710678)
				while d < zr:
					var half_len := sqrt(maxf(0.0, zr * zr - d * d))
					if half_len > 1.0:
						var mid := zc + perp * d
						draw_line(mid - diag * half_len, mid + diag * half_len, Color(0.78, 0.80, 0.86, 0.55), 1.1, true)
					d += step_px
			if bounds.has_point(zc):
				var z_lbl := "ICE — %d M" % roundi(z_dist)
				var z_tsz := font.get_string_size(z_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
				var z_rect := _place_label_rect(zc, zr + 4.0, maxf(z_tsz.x, float(z_lbl.length()) * 14.5), 28.0, placed_rects, bounds)
				placed_rects.append(z_rect)
				_draw_outlined_string(font, Vector2(z_rect.position.x, z_rect.position.y + 22.0), z_lbl, 26, muted)

		# 7. Range rings centred on origin (PLAYER in LOCAL/WIDE, terrain center in ORBITAL)
		var rings: Array = [50.0, 100.0, 250.0] if is_local else ([500.0, 1000.0, 2000.0] if range_mode == "wide" else [1000.0, 2000.0, 4000.0])
		for ring_m in rings:
			var r_px := float(ring_m) * px_per_m
			_trace_arc(center_px, r_px, 4.5, ring_halo, 1.2, ring_core, 64)
			var r_lbl := "%dKM" % (int(ring_m) / 1000) if float(ring_m) >= 1000.0 else "%dM" % int(ring_m)
			_draw_outlined_string(font, center_px + Vector2(6.0, -r_px + 26.0), r_lbl, 26, muted)

		# 8. Asset markers (+50% glowing glyphs, distance labels, selection support)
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
				is_live = true if not is_local else bool(ad.get("live", true))
				age_s = float(ad.get("age_s", 0.0))
			elif map_data.has(k):
				wp = map_data[k]
			else:
				continue

			var dist_m := Vector2(wp.x - p_pos.x, wp.z - p_pos.z).length()
			var mp := _world_to_map(wp.x, wp.z, map_origin, yaw, center_px, px_per_m)
			var base_lbl := str(m_key["lbl"])
			last_marker_screen_pos[k] = mp
			last_marker_distances[base_lbl] = dist_m
			last_marker_world_pos[k] = wp
			last_marker_labels[k] = base_lbl

			var s := float(m_key["sz"])
			var lbl_txt := "%s — %d M" % [base_lbl, roundi(dist_m)]
			if is_live:
				var sq := PackedVector2Array([
					mp + Vector2(-s * 0.5, -s * 0.5),
					mp + Vector2(s * 0.5, -s * 0.5),
					mp + Vector2(s * 0.5, s * 0.5),
					mp + Vector2(-s * 0.5, s * 0.5),
					mp + Vector2(-s * 0.5, -s * 0.5),
				])
				draw_rect(Rect2(mp.x - s * 0.5, mp.y - s * 0.5, s, s), ink, true)
				_trace_polyline(sq, 5.5, hi_halo, 1.6, hi_core)
			else:
				var hs := s * 0.72
				var diam := PackedVector2Array([
					mp + Vector2(0.0, -hs),
					mp + Vector2(hs, 0.0),
					mp + Vector2(0.0, hs),
					mp + Vector2(-hs, 0.0),
					mp + Vector2(0.0, -hs),
				])
				_trace_polyline(diam, 5.0, major_halo, 1.8, muted)
				var age_m := maxi(0, int(age_s / 60.0))
				lbl_txt = "%s — %d M · LK %dM" % [base_lbl, roundi(dist_m), age_m]
			placed_rects.append(Rect2(mp.x - s * 0.5 - 3.0, mp.y - s * 0.5 - 3.0, s + 6.0, s + 6.0))
			markers.append({"k": k, "mp": mp, "lbl": lbl_txt, "base_lbl": base_lbl, "sz": s, "live": is_live, "dist_m": dist_m, "wp": wp})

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
				_trace_line(mp, anchor, 4.0, minor_halo, 1.2, muted)
			_draw_outlined_string(font, baseline, lbl, 26, ink if is_live else muted)

		# 8b. Selected marker glowing range line + midpoint distance
		var player_scr := _world_to_map(p_pos.x, p_pos.z, map_origin, yaw, center_px, px_per_m) if is_orbital else center_px
		if not selected_key.is_empty() and last_marker_screen_pos.has(selected_key):
			var sel_mp: Vector2 = last_marker_screen_pos[selected_key]
			var sel_wp: Vector3 = last_marker_world_pos[selected_key]
			var sel_lbl: String = last_marker_labels[selected_key]
			var sel_dist := Vector2(sel_wp.x - p_pos.x, sel_wp.z - p_pos.z).length()
			var brg := int(roundi(fposmod(rad_to_deg(atan2(sel_wp.x - p_pos.x, -(sel_wp.z - p_pos.z))), 360.0))) % 360
			_trace_line(player_scr, sel_mp, 7.0, hi_halo, 2.2, hi_core)
			_trace_arc(sel_mp, 16.0, 5.5, hi_halo, 1.8, hi_core, 24)
			var mid_pt := (player_scr + sel_mp) * 0.5 + Vector2(8.0, -6.0)
			mid_pt.x = clampf(mid_pt.x, 12.0, size.x - 110.0)
			mid_pt.y = clampf(mid_pt.y, 32.0, size.y - 12.0)
			_draw_outlined_string(font, mid_pt, "%d M" % roundi(sel_dist), 26, hi_core)
			last_selected_info = {
				"key": selected_key,
				"label": sel_lbl,
				"dist_m": sel_dist,
				"bearing_deg": brg,
			}

		# 8c. Active NAV destination (pulsing marker + glowing range line)
		var nav: Dictionary = map_data.get("nav", {})
		if bool(nav.get("has_dest", false)):
			var nav_wp: Vector3 = nav.get("pos", Vector3.ZERO)
			var nav_mp := _world_to_map(nav_wp.x, nav_wp.z, map_origin, yaw, center_px, px_per_m)
			var nav_dist := Vector2(nav_wp.x - p_pos.x, nav_wp.z - p_pos.z).length()
			var nav_lbl := str(nav.get("label", "DEST"))
			var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.007)
			var nav_r := 11.0 + pulse * 6.0
			_trace_line(player_scr, nav_mp, 7.0, hi_halo, 2.2, hi_core)
			_trace_arc(nav_mp, nav_r, 5.5, hi_halo, 2.0, Color(1.0, 1.0, 1.0, 0.70 + 0.30 * pulse), 28)
			_trace_line(nav_mp + Vector2(-9.0, 0.0), nav_mp + Vector2(9.0, 0.0), 4.0, hi_halo, 1.6, hi_core)
			_trace_line(nav_mp + Vector2(0.0, -9.0), nav_mp + Vector2(0.0, 9.0), 4.0, hi_halo, 1.6, hi_core)
			var n_mid := (player_scr + nav_mp) * 0.5 + Vector2(10.0, 18.0)
			n_mid.x = clampf(n_mid.x, 12.0, maxf(24.0, size.x - 160.0))
			n_mid.y = clampf(n_mid.y, 32.0, maxf(44.0, size.y - 12.0))
			_draw_outlined_string(font, n_mid, "NAV %s · %d M" % [nav_lbl, roundi(nav_dist)], 24, hi_core)

		# 9. Player arrow (fixed at centre pointing UP in LOCAL/WIDE; at world pos rotated by heading in ORBITAL)
		var p_ang := -display_yaw if is_orbital else 0.0
		var p_fwd := Vector2(-sin(p_ang), -cos(p_ang))
		var p_rgt := Vector2(cos(p_ang), -sin(p_ang))
		var arrow := PackedVector2Array([
			player_scr + p_fwd * 16.5,
			player_scr - p_fwd * 10.5 + p_rgt * 9.75,
			player_scr - p_fwd * 6.0,
			player_scr - p_fwd * 10.5 - p_rgt * 9.75,
			player_scr + p_fwd * 16.5,
		])
		draw_colored_polygon(arrow, ink)
		_trace_polyline(arrow, 6.5, hi_halo, 2.0, hi_core)

		# 10. Rim North tick + "N" (glowing tick, crisp text)
		var ndir := Vector2(sin(yaw), -cos(yaw)).normalized()
		var hw := maxf(20.0, size.x * 0.5 - 6.0)
		var hh := maxf(20.0, size.y * 0.5 - 6.0)
		var t_edge := minf(hw / maxf(absf(ndir.x), 0.0001), hh / maxf(absf(ndir.y), 0.0001))
		var rim_pt := center_px + ndir * t_edge
		last_north_tick_pos = rim_pt
		_trace_line(rim_pt, rim_pt - ndir * 16.0, 6.5, hi_halo, 3.0, hi_core)
		var n_pos := rim_pt - ndir * 30.0 + Vector2(-9.0, 9.0)
		n_pos.x = clampf(n_pos.x, 8.0, size.x - 28.0)
		n_pos.y = clampf(n_pos.y, 28.0, size.y - 8.0)
		_draw_outlined_string(font, n_pos, "N", 26, ink)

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
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.035, 0.040, 0.048, GLASS_FILL_ALPHA)
	_panel_style.border_color = Color(0.75, 0.78, 0.84, 0.70)
	_panel_style.set_border_width_all(2)
	_panel_style.set_corner_radius_all(12)
	_panel_style.content_margin_left = 20
	_panel_style.content_margin_right = 20
	_panel_style.content_margin_top = 16
	_panel_style.content_margin_bottom = 16
	add_theme_stylebox_override("panel", _panel_style)
	custom_minimum_size = Vector2(1552, 640)

	_vb = VBoxContainer.new()
	_vb.add_theme_constant_override("separation", 10)
	add_child(_vb)
	var vb := _vb

	var header := HBoxContainer.new()
	_header_box = header
	header.add_theme_constant_override("separation", 18)
	_title = VisorTheme.label("SUIT MAP · HEADING UP", 28, VisorTheme.INK, true)
	header.add_child(_title)
	_link_lbl = VisorTheme.label("LUNARLINK · NO PASS", 26, VisorTheme.MUTED, true)
	_link_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_link_lbl)
	_nav_lbl = VisorTheme.label("", 26, VisorTheme.INK, true)
	_nav_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_nav_lbl.visible = false
	header.add_child(_nav_lbl)
	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)
	_coord_lbl = VisorTheme.label("X: +0.0 M  Z: +0.0 M  HDG 000°", 26, VisorTheme.INK, true)
	_coord_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_coord_lbl)
	vb.add_child(header)

	_canvas = _MapCanvas.new()
	vb.add_child(_canvas)

	var footer := HBoxContainer.new()
	_footer_box = footer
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
	_legend_lbl = VisorTheme.label("LOCAL 250M · 2/10M TOPO · SWEEP 120M", 26, VisorTheme.MUTED, true)
	_legend_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_legend_lbl)
	vb.add_child(footer)
	visible = false


func open_map(data: Dictionary) -> void:
	_canvas.display_yaw = float(data.get("player_yaw", 0.0))
	_canvas.selected_key = _persisted_selected_key
	set_range_mode(_persisted_range_mode)
	update_map(data)
	visible = true


func set_range_mode(mode_name: String) -> void:
	var m := RANGE_LOCAL
	if mode_name == RANGE_WIDE or mode_name == "crater":
		m = RANGE_WIDE
	elif mode_name == RANGE_ORBITAL:
		m = RANGE_ORBITAL
	_persisted_range_mode = m
	_canvas.range_mode = m
	if _range_lbl != null:
		_range_lbl.text = "RANGE: LOCAL 250M" if m == RANGE_LOCAL else ("RANGE: WIDE 2KM" if m == RANGE_WIDE else "RANGE: ORBITAL")
	if _legend_lbl != null:
		if m == RANGE_LOCAL:
			_legend_lbl.text = "LOCAL 250M · 2/10M TOPO · SWEEP"
		elif m == RANGE_WIDE:
			_legend_lbl.text = "WIDE 2KM · 25/100M TOPO · ORBITAL SURVEY (LRO)"
		else:
			_legend_lbl.text = "ORBITAL · FULL TERRAIN · ORBITAL SURVEY (LRO)"
	_refresh_header_readout()
	_canvas.queue_redraw()


func toggle_range() -> void:
	if _canvas.range_mode == RANGE_LOCAL:
		set_range_mode(RANGE_WIDE)
	elif _canvas.range_mode == RANGE_WIDE:
		set_range_mode(RANGE_ORBITAL)
	else:
		set_range_mode(RANGE_LOCAL)


func select_marker(key: String) -> void:
	_persisted_selected_key = key
	_canvas.selected_key = key
	_refresh_header_readout()
	_canvas.queue_redraw()


func clear_selection() -> void:
	if _canvas.selected_key.is_empty():
		return
	_persisted_selected_key = ""
	_canvas.selected_key = ""
	_refresh_header_readout()
	_canvas.queue_redraw()


func get_marker_at_px(px: Vector2) -> String:
	var local_px := px - _canvas.global_position
	var best_k := ""
	var best_d := 26.0
	for k: String in _canvas.last_marker_screen_pos.keys():
		var mp: Vector2 = _canvas.last_marker_screen_pos[k]
		var d := local_px.distance_to(mp)
		if d <= best_d:
			best_d = d
			best_k = k
	if not best_k.is_empty():
		return best_k
	for k: String in _canvas.last_marker_labels.keys():
		var lbl: String = _canvas.last_marker_labels[k]
		if _canvas.last_label_rects.has(lbl):
			var r: Rect2 = _canvas.last_label_rects[lbl]
			if r.grow(6.0).has_point(local_px):
				return k
	return ""


func map_px_to_world(px: Vector2) -> Vector2:
	return _canvas.map_px_to_world(px - _canvas.global_position)


func get_canvas_global_rect() -> Rect2:
	return _canvas.get_global_rect()


func get_marker_count() -> int:
	return _canvas.last_marker_screen_pos.size()


func set_compact_mode(compact: bool, target_size: Vector2 = Vector2(640, 400)) -> void:
	_compact_mode = compact
	if _header_box:
		_header_box.visible = not compact
	if _footer_box:
		_footer_box.visible = not compact
	if _panel_style:
		_panel_style.bg_color = Color(0.02, 0.025, 0.032, 0.96 if compact else GLASS_FILL_ALPHA)
		_panel_style.set_border_width_all(0 if compact else 2)
		_panel_style.set_corner_radius_all(0 if compact else 12)
		_panel_style.content_margin_left = 0 if compact else 20
		_panel_style.content_margin_right = 0 if compact else 20
		_panel_style.content_margin_top = 0 if compact else 16
		_panel_style.content_margin_bottom = 0 if compact else 16
	if _vb:
		_vb.add_theme_constant_override("separation", 0 if compact else 10)
	custom_minimum_size = target_size
	size = target_size
	_canvas.custom_minimum_size = target_size if compact else Vector2(1512, 490)
	if compact:
		_canvas.size = target_size
		if _vb:
			_vb.size = target_size
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		call_deferred("set_size", target_size)
		_canvas.call_deferred("set_size", target_size)


func get_marker_viewport_px(key: String) -> Vector2:
	if _canvas.last_marker_screen_pos.has(key):
		return _canvas.global_position + (_canvas.last_marker_screen_pos[key] as Vector2)
	return Vector2(-1.0, -1.0)


func get_fill_alpha() -> float:
	return _panel_style.bg_color.a if _panel_style != null else 1.0


func get_trace_style() -> Dictionary:
	return {
		"underlay_active": true,
		"underlay_alpha": _MapCanvas.UNDERLAY_COL.a,
		"underlay_pad_px": _MapCanvas.UNDERLAY_PAD_W,
		"label_outline_px": 1,
		"major_halo_w": 5.5,
		"minor_halo_w": 4.0,
		"fill_alpha": get_fill_alpha(),
	}


func get_range_mode() -> String:
	return _canvas.range_mode


func get_label_rects() -> Dictionary:
	return _canvas.last_label_rects.duplicate()


func get_zone_draw_info() -> Array:
	return _canvas.last_zone_draws.duplicate()


func get_marker_screen_pos(key: String) -> Vector2:
	return _canvas.last_marker_screen_pos.get(key, Vector2(-1.0, -1.0))


func get_marker_distances() -> Dictionary:
	return _canvas.last_marker_distances.duplicate()


func get_selected_info() -> Dictionary:
	var info := _canvas.last_selected_info.duplicate()
	info["header_text"] = _coord_lbl.text if _coord_lbl != null else ""
	return info


func get_north_tick_pos() -> Vector2:
	return _canvas.last_north_tick_pos


func get_canvas_center() -> Vector2:
	return _canvas.size * 0.5


func get_contour_samples() -> Array:
	var topo_all: Dictionary = _canvas.map_data.get("topo", {})
	var k := "local" if _canvas.range_mode == RANGE_LOCAL else ("wide" if _canvas.range_mode == RANGE_WIDE else "orbital")
	var topo: Dictionary = topo_all.get(k, {})
	return topo.get("major_labels", [])


func tick_rotation(dt: float) -> void:
	if not visible:
		return
	var diff := absf(angle_difference(_canvas.display_yaw, _canvas.target_yaw))
	var nav: Dictionary = _canvas.map_data.get("nav", {})
	var has_nav := bool(nav.get("has_dest", false))
	if diff > 0.0005 or has_nav:
		_canvas.display_yaw = lerp_angle(_canvas.display_yaw, _canvas.target_yaw, minf(1.0, dt * 10.0))
		_canvas.queue_redraw()


func _refresh_header_readout() -> void:
	var p: Vector3 = _canvas.map_data.get("player_pos", Vector3.ZERO)
	var yaw := float(_canvas.map_data.get("player_yaw", 0.0))
	var nav: Dictionary = _canvas.map_data.get("nav", {})
	var nav_txt := str(nav.get("status", ""))
	if _nav_lbl != null:
		_nav_lbl.text = nav_txt
		_nav_lbl.visible = not nav_txt.is_empty()
	if not _canvas.selected_key.is_empty() and _canvas.last_marker_world_pos.has(_canvas.selected_key):
		var wp: Vector3 = _canvas.last_marker_world_pos[_canvas.selected_key]
		var lbl: String = _canvas.last_marker_labels.get(_canvas.selected_key, _canvas.selected_key)
		var dist_m := Vector2(wp.x - p.x, wp.z - p.z).length()
		var brg := int(roundi(fposmod(rad_to_deg(atan2(wp.x - p.x, -(wp.z - p.z))), 360.0))) % 360
		_coord_lbl.text = "%s · %d M · BRG %03d°" % [lbl, roundi(dist_m), brg]
	else:
		var hdg := int(roundi(fposmod(-rad_to_deg(yaw), 360.0))) % 360
		var rng_tag := "LOCAL 250M · SWEEP" if _canvas.range_mode == RANGE_LOCAL else ("WIDE 2KM · ORBITAL SURVEY" if _canvas.range_mode == RANGE_WIDE else "ORBITAL · ORBITAL SURVEY")
		_coord_lbl.text = "%s  |  X: %+.0f  Z: %+.0f  HDG %03d°" % [rng_tag, p.x, p.z, hdg]


func update_map(data: Dictionary) -> void:
	if _canvas.range_mode != _persisted_range_mode:
		set_range_mode(_persisted_range_mode)
	var yaw := float(data.get("player_yaw", 0.0))
	_canvas.target_yaw = yaw
	_canvas.map_data = data
	if _link_lbl != null:
		_link_lbl.text = str(data.get("lunarlink_text", "LUNARLINK · NO PASS"))
	_refresh_header_readout()
	_canvas.queue_redraw()


func close_map() -> void:
	visible = false


static func precompute_topo(terrain_sampler: Callable) -> Dictionary:
	return {
		"local": _build_topo_range(terrain_sampler, 420.0, 12.0, 2.0, 10.0),
		"wide": _build_topo_range(terrain_sampler, 2200.0, 55.0, 25.0, 100.0),
		"orbital": _build_topo_range(terrain_sampler, 4200.0, 100.0, 50.0, 200.0),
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
	var e0 := _interp_edge(x0, z0, x1, z0, h00, h10, lvl)
	var e1 := _interp_edge(x1, z0, x1, z1, h10, h11, lvl)
	var e2 := _interp_edge(x1, z1, x0, z1, h11, h01, lvl)
	var e3 := _interp_edge(x0, z1, x0, z0, h01, h00, lvl)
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
