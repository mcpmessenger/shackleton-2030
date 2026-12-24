# Universal dual-dialect Glassmorphic HUD Panel for Mission Select, Beats 1-5, and Cabin Comms.
# - Translucent dark glass, thin light edge, subtle diagonal sheen, muted-blue accent (#4e89c4).
# - Implements the same universal monitor interface as CrewDisplay (hover, tap-to-fullscreen, [X CLOSE]).
class_name BeatPanel
extends Node3D

signal button_pressed(btn_id: String)

const INWORLD_REDRAW_MIN_MS := 200

var display_id: String = "beat_panel"
var vp_w: int = 960
var vp_h: int = 440
var panel_size: Vector2 = Vector2(1.90, 0.88)

var _viewport: SubViewport
var _canvas: _PanelCanvas
var _quad: MeshInstance3D
var _dirty_frames := 1
var _inworld_half_res := false
var _last_inworld_redraw_ms: int = 0


class _PanelCanvas extends Control:
	var dialect := "spacex"
	var title := "SHACKLETON 2030"
	var subtitle := ""
	var badge := ""
	var status_line := ""
	var caption := ""
	var credit := "EARTH IMAGERY: NASA GIBS (RECENT)"
	var metrics: Array = []   # [{label, value}]
	var bars: Array = []      # [{label, pct, text, color_tag}]
	var buttons: Array = []   # [{id, label, rect: Rect2, accent: bool}]
	var hover_id := ""
	var hover_px := Vector2(-1.0, -1.0)
	var is_fullscreen := false
	var font: Font

	func _init(w: int, h: int) -> void:
		font = ThemeDB.fallback_font
		size = Vector2(w, h)
		custom_minimum_size = size

	func _t(pos: Vector2, txt: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
		draw_string(font, pos, txt, align, width, px, col)

	func _fs_btn_rect() -> Rect2:
		return Rect2(size.x - 134, 14, 116, 38)

	func find_button(uv: Vector2) -> String:
		var px := Vector2(clampf(uv.x, 0.0, 1.0) * size.x, clampf(uv.y, 0.0, 1.0) * size.y)
		if _fs_btn_rect().has_point(px):
			return "fullscreen_toggle"
		for b in buttons:
			var r: Rect2 = b["rect"]
			if r.has_point(px):
				return str(b["id"])
		return ""

	func _draw() -> void:
		var is_nasa := dialect == "nasa"
		var bg := Color(0.026, 0.056, 0.104, 0.80) if is_nasa else Color(0.018, 0.032, 0.058, 0.78)
		var border := Color(0.45, 0.70, 0.84, 0.48) if is_nasa else Color(0.62, 0.74, 0.88, 0.42)
		var line_dim := Color(0.24, 0.44, 0.56, 0.70) if is_nasa else Color(0.22, 0.30, 0.40, 0.70)
		var accent := Color(0.34, 0.83, 0.90) if is_nasa else Color(0.306, 0.537, 0.769)
		var ok_col := Color(0.30, 0.77, 0.49) if is_nasa else accent
		var warn_col := Color(0.88, 0.66, 0.29) if is_nasa else accent
		var txt_main := Color(0.95, 0.97, 1.0)
		var txt_dim := Color(0.64, 0.74, 0.82) if is_nasa else Color(0.62, 0.70, 0.78)

		# Translucent dark glass base + subtle diagonal glass sheen (full-rate/overlay) + thin light edge
		draw_rect(Rect2(0, 0, size.x, size.y), bg, true)
		if is_fullscreen or size.y > 500.0:
			var sheen := PackedVector2Array([
				Vector2(0, 0), Vector2(size.x * 0.52, 0),
				Vector2(size.x * 0.22, size.y), Vector2(0, size.y)
			])
			draw_colored_polygon(sheen, Color(0.75, 0.86, 1.0, 0.055))
			draw_rect(Rect2(0, 0, size.x, 26), Color(0.80, 0.90, 1.0, 0.045), true)
		draw_rect(Rect2(1.5, 1.5, size.x - 3, size.y - 3), accent if is_fullscreen else border, false, 2.5 if is_fullscreen else 1.5)

		# Header
		draw_rect(Rect2(18, 14, 6 if is_nasa else 4, 38), accent, true)
		_t(Vector2(34, 38), title, 25, txt_main)
		if not subtitle.is_empty():
			_t(Vector2(34, 56), subtitle, 14, accent if is_nasa else txt_dim)

		if not badge.is_empty():
			var bcol := warn_col if badge.find("STUDY") >= 0 else ok_col
			var bx := size.x - 376
			draw_rect(Rect2(bx, 16, 230, 34), Color(bcol.r, bcol.g, bcol.b, 0.16), true)
			draw_rect(Rect2(bx, 16, 230, 34), bcol, false, 1.5)
			_t(Vector2(bx, 39), badge, 14, bcol, HORIZONTAL_ALIGNMENT_CENTER, 230.0)

		# Fullscreen toggle button (consistent with CrewDisplay)
		var fs_r := _fs_btn_rect()
		var fs_hov := hover_id == "fullscreen_toggle"
		draw_rect(fs_r, Color(accent.r, accent.g, accent.b, 0.26 if (fs_hov or is_fullscreen) else 0.12), true)
		draw_rect(fs_r, accent if (fs_hov or is_fullscreen) else border, false, 1.5)
		_t(Vector2(fs_r.position.x, fs_r.position.y + 25), "[ X CLOSE ]" if is_fullscreen else "[ EXPAND ]", 14, txt_main, HORIZONTAL_ALIGNMENT_CENTER, fs_r.size.x)

		draw_line(Vector2(18, 64), Vector2(size.x - 18, 64), line_dim, 1.2)

		# Optional metrics row
		var y_cur := 88.0
		if not metrics.is_empty():
			var col_w := (size.x - 44.0) / float(maxi(metrics.size(), 1))
			for i in range(metrics.size()):
				var m: Dictionary = metrics[i]
				var mx := 22.0 + float(i) * col_w
				draw_rect(Rect2(mx, 72, col_w - 10.0, 52), Color(0.05, 0.09, 0.15, 0.55), true)
				draw_rect(Rect2(mx, 72, col_w - 10.0, 52), line_dim, false, 1.0)
				_t(Vector2(mx + 10, 91), str(m.get("label", "")), 13, txt_dim)
				_t(Vector2(mx + 10, 116), str(m.get("value", "")), 21, txt_main)
			y_cur = 138.0

		# Optional bars
		if not bars.is_empty():
			var bw := size.x - 48.0
			for b in bars:
				var pct := clampf(float(b.get("pct", 0.0)), 0.0, 100.0)
				var tag := str(b.get("color_tag", "accent"))
				var bc := ok_col if tag == "ok" else (warn_col if tag == "warn" else accent)
				_t(Vector2(24, y_cur + 13), str(b.get("label", "")), 15, txt_dim)
				_t(Vector2(24, y_cur + 13), str(b.get("text", "%.1f%%" % pct)), 15, txt_main, HORIZONTAL_ALIGNMENT_RIGHT, bw)
				draw_rect(Rect2(24, y_cur + 20, bw, 15), Color(0.08, 0.12, 0.18, 0.72), true)
				draw_rect(Rect2(24, y_cur + 20, bw * (pct / 100.0), 15), bc, true)
				draw_rect(Rect2(24, y_cur + 20, bw, 15), line_dim, false, 1.0)
				y_cur += 44.0

		# Interactive buttons
		for b in buttons:
			var r: Rect2 = b["rect"]
			var is_hov := str(b["id"]) == hover_id
			var is_acc := bool(b.get("accent", false))
			var fill := Color(accent.r, accent.g, accent.b, 0.28 if is_hov else (0.18 if is_acc else 0.09))
			draw_rect(r, fill, true)
			draw_rect(r, accent if (is_hov or is_acc) else border, false, 2.0 if (is_hov or is_acc) else 1.2)
			var b_label := str(b.get("label", ""))
			var b_sub := str(b.get("sub", ""))
			if b_sub.is_empty():
				_t(Vector2(r.position.x + 16, r.position.y + r.size.y * 0.5 + 7), b_label, 18, txt_main)
			else:
				_t(Vector2(r.position.x + 16, r.position.y + 24), b_label, 17, txt_main)
				_t(Vector2(r.position.x + 16, r.position.y + 44), b_sub, 13, accent if is_acc else txt_dim)

		# Caption band at bottom
		if not caption.is_empty():
			var cap_h := 76.0
			var cy := size.y - cap_h - 26.0
			draw_rect(Rect2(18, cy, size.x - 36, cap_h), Color(accent.r, accent.g, accent.b, 0.12), true)
			draw_rect(Rect2(18, cy, size.x - 36, cap_h), accent, false, 1.5)
			var spk := "MISSION CONTROL  ·  VOICE LOOP" if is_nasa else "MISSION AUDIO  ·  TRANSCRIPT"
			_t(Vector2(32, cy + 22), spk, 13, accent)
			_t(Vector2(32, cy + 52), caption, 19, txt_main, HORIZONTAL_ALIGNMENT_LEFT, size.x - 64)

		if not status_line.is_empty():
			_t(Vector2(22, size.y - 8), status_line, 12, txt_dim)
		if not credit.is_empty():
			_t(Vector2(22, size.y - 8), credit, 11, txt_dim, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 44)

		# Aim hover reticle ring
		if hover_px.x >= 0.0 and hover_px.y >= 0.0:
			draw_arc(hover_px, 8.0, 0.0, TAU, 16, accent, 1.8, true)
			draw_circle(hover_px, 2.2, txt_main)


func build(p_w: int, p_h: int, p_size: Vector2, dialect: String = "spacex", p_id: String = "", use_alpha: bool = true) -> void:
	vp_w = p_w
	vp_h = p_h
	panel_size = p_size
	if not p_id.is_empty():
		display_id = p_id

	_inworld_half_res = (display_id == "comms_panel")
	_viewport = SubViewport.new()
	if _inworld_half_res:
		_viewport.size = Vector2i(int(vp_w * 0.5), int(vp_h * 0.5))
		_viewport.size_2d_override = Vector2i(vp_w, vp_h)
		_viewport.size_2d_override_stretch = true
	else:
		_viewport.size = Vector2i(vp_w, vp_h)
	_viewport.transparent_bg = use_alpha
	_viewport.disable_3d = true
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)

	_canvas = _PanelCanvas.new(vp_w, vp_h)
	_canvas.dialect = dialect
	_viewport.add_child(_canvas)

	var qm := QuadMesh.new()
	qm.size = panel_size
	var smat := StandardMaterial3D.new()
	if use_alpha:
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_texture = _viewport.get_texture()
	smat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_quad = MeshInstance3D.new()
	_quad.mesh = qm
	_quad.material_override = smat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)


func get_screen_size() -> Vector2:
	return panel_size


func get_viewport_texture() -> ViewportTexture:
	return _viewport.get_texture()


func set_fullscreen(enabled: bool) -> void:
	if not _canvas or _canvas.is_fullscreen == enabled:
		return
	_canvas.is_fullscreen = enabled
	if _inworld_half_res and _viewport:
		if enabled:
			_viewport.size = Vector2i(vp_w, vp_h)
			_viewport.size_2d_override = Vector2i.ZERO
			_viewport.size_2d_override_stretch = false
		else:
			_viewport.size = Vector2i(int(vp_w * 0.5), int(vp_h * 0.5))
			_viewport.size_2d_override = Vector2i(vp_w, vp_h)
			_viewport.size_2d_override_stretch = true
	redraw(true)


func _process(_delta: float) -> void:
	if _dirty_frames > 0:
		_dirty_frames -= 1
		redraw()


func set_content(data: Dictionary) -> void:
	if not _canvas:
		return
	if data.has("dialect"): _canvas.dialect = str(data["dialect"])
	if data.has("title"): _canvas.title = str(data["title"])
	if data.has("subtitle"): _canvas.subtitle = str(data["subtitle"])
	if data.has("badge"): _canvas.badge = str(data["badge"])
	if data.has("status_line"): _canvas.status_line = str(data["status_line"])
	if data.has("caption"): _canvas.caption = str(data["caption"])
	if data.has("credit"): _canvas.credit = str(data["credit"])
	if data.has("metrics"): _canvas.metrics = data["metrics"]
	if data.has("bars"): _canvas.bars = data["bars"]
	if data.has("buttons"): _canvas.buttons = data["buttons"]
	redraw()


func set_caption(txt: String) -> void:
	if _canvas and _canvas.caption != txt:
		_canvas.caption = txt
		redraw()


func redraw(force: bool = true) -> void:
	if _canvas and _viewport:
		if not force and not _canvas.is_fullscreen:
			var now_ms := Time.get_ticks_msec()
			if now_ms - _last_inworld_redraw_ms < INWORLD_REDRAW_MIN_MS:
				return
			_last_inworld_redraw_ms = now_ms
		_canvas.queue_redraw()
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func raycast_uv(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 12.0) -> Dictionary:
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
	var next_px := Vector2(clampf(uv.x, 0.0, 1.0) * vp_w, clampf(uv.y, 0.0, 1.0) * vp_h)
	var nid := _canvas.find_button(uv)
	var moved := _canvas.hover_px.x < 0.0 or next_px.distance_to(_canvas.hover_px) >= 6.0
	if nid != _canvas.hover_id or moved:
		_canvas.hover_id = nid
		_canvas.hover_px = next_px
		redraw(_canvas.is_fullscreen)


func update_hover(uv: Vector2) -> void:
	set_hover_uv(uv)


func clear_hover() -> void:
	if _canvas and (not _canvas.hover_id.is_empty() or _canvas.hover_px.x >= 0.0):
		_canvas.hover_id = ""
		_canvas.hover_px = Vector2(-1.0, -1.0)
		redraw()


func handle_tap(uv: Vector2, is_fs: bool = true) -> Dictionary:
	if not _canvas:
		return {"action": "noop", "ctrl": "", "state": ""}
	var bid := _canvas.find_button(uv)
	if bid == "fullscreen_toggle":
		return {"action": "close" if is_fs else "open", "ctrl": bid, "state": "CLOSE" if is_fs else "OPEN"}
	if not is_fs:
		return {"action": "open", "ctrl": bid, "state": "OPEN"}
	if not bid.is_empty():
		print("[DISPLAY] TAP id=%s ctrl=%s state=PRESSED fs=true" % [display_id, bid])
		button_pressed.emit(bid)
		return {"action": "control", "ctrl": bid, "state": "PRESSED"}
	return {"action": "noop", "ctrl": "", "state": ""}
