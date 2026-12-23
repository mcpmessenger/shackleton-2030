# Reusable dual-dialect 3D SubViewport panel for Wave 2 beats & Mission Select:
# - "spacex" dialect: near-black #06090f, thin lines, single muted blue #4e89c4 (HLS / Beats 1-3, 5).
# - "nasa" dialect: deep slate #08121e, framed blocks, cyan/amber/green flight-director cues (Beat 4 Orion).
class_name BeatPanel
extends Node3D

signal button_pressed(btn_id: String)

var vp_w: int = 960
var vp_h: int = 440
var panel_size: Vector2 = Vector2(1.50, 0.68)

var _viewport: SubViewport
var _canvas: _PanelCanvas
var _quad: MeshInstance3D
var _dirty_frames := 3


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
	var font: Font

	func _init(w: int, h: int) -> void:
		font = ThemeDB.fallback_font
		size = Vector2(w, h)
		custom_minimum_size = size

	func _t(pos: Vector2, txt: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
		draw_string(font, pos, txt, align, width, px, col)

	func find_button(uv: Vector2) -> String:
		var px := Vector2(uv.x * size.x, uv.y * size.y)
		for b in buttons:
			var r: Rect2 = b["rect"]
			if r.has_point(px):
				return str(b["id"])
		return ""

	func _draw() -> void:
		var is_nasa := dialect == "nasa"
		var bg := Color(0.032, 0.068, 0.118) if is_nasa else Color(0.024, 0.035, 0.058)
		var border := Color(0.24, 0.44, 0.56) if is_nasa else Color(0.16, 0.22, 0.29)
		var accent := Color(0.34, 0.83, 0.90) if is_nasa else Color(0.306, 0.537, 0.769)
		var ok_col := Color(0.30, 0.77, 0.49) if is_nasa else accent
		var warn_col := Color(0.88, 0.66, 0.29) if is_nasa else accent
		var txt_main := Color(0.92, 0.95, 0.99)
		var txt_dim := Color(0.55, 0.65, 0.73) if is_nasa else Color(0.52, 0.59, 0.67)

		draw_rect(Rect2(0, 0, size.x, size.y), bg, true)
		draw_rect(Rect2(2, 2, size.x - 4, size.y - 4), border, false, 2.0 if is_nasa else 1.5)

		# Header
		draw_rect(Rect2(18, 16, 6 if is_nasa else 4, 34), accent, true)
		_t(Vector2(34, 36), title, 22, txt_main)
		if not subtitle.is_empty():
			_t(Vector2(34, 53), subtitle, 12, accent if is_nasa else txt_dim)
		if not badge.is_empty():
			var bcol := warn_col if badge.find("STUDY") >= 0 else ok_col
			draw_rect(Rect2(size.x - 270, 16, 252, 32), Color(bcol.r, bcol.g, bcol.b, 0.14), true)
			draw_rect(Rect2(size.x - 270, 16, 252, 32), bcol, false, 1.5)
			_t(Vector2(size.x - 270, 37), badge, 12, bcol, HORIZONTAL_ALIGNMENT_CENTER, 252.0)
		draw_line(Vector2(18, 62), Vector2(size.x - 18, 62), border, 1.5 if is_nasa else 1.0)

		# Optional metrics row
		var y_cur := 88.0
		if not metrics.is_empty():
			var col_w := (size.x - 44.0) / float(maxi(metrics.size(), 1))
			for i in range(metrics.size()):
				var m: Dictionary = metrics[i]
				var mx := 22.0 + float(i) * col_w
				if is_nasa:
					draw_rect(Rect2(mx, 72, col_w - 10.0, 48), Color(0.05, 0.10, 0.17), true)
					draw_rect(Rect2(mx, 72, col_w - 10.0, 48), border, false, 1.0)
				_t(Vector2(mx + 8, 89), str(m.get("label", "")), 11, txt_dim)
				_t(Vector2(mx + 8, 111), str(m.get("value", "")), 18, txt_main)
			y_cur = 136.0

		# Optional bars
		if not bars.is_empty():
			var bw := size.x - 48.0
			for b in bars:
				var pct := clampf(float(b.get("pct", 0.0)), 0.0, 100.0)
				var tag := str(b.get("color_tag", "accent"))
				var bc := ok_col if tag == "ok" else (warn_col if tag == "warn" else accent)
				_t(Vector2(24, y_cur + 12), str(b.get("label", "")), 13, txt_dim)
				_t(Vector2(24, y_cur + 12), str(b.get("text", "%.1f%%" % pct)), 13, txt_main, HORIZONTAL_ALIGNMENT_RIGHT, bw)
				draw_rect(Rect2(24, y_cur + 18, bw, 14), Color(0.08, 0.12, 0.18), true)
				draw_rect(Rect2(24, y_cur + 18, bw * (pct / 100.0), 14), bc, true)
				draw_rect(Rect2(24, y_cur + 18, bw, 14), border, false, 1.0)
				y_cur += 42.0

		# Interactive buttons
		for b in buttons:
			var r: Rect2 = b["rect"]
			var is_hov := str(b["id"]) == hover_id
			var is_acc := bool(b.get("accent", false))
			var fill := Color(accent.r, accent.g, accent.b, 0.24 if is_hov else (0.14 if is_acc else 0.06))
			draw_rect(r, fill, true)
			draw_rect(r, accent if (is_hov or is_acc) else border, false, 2.0 if (is_hov or is_acc) else 1.2)
			var b_label := str(b.get("label", ""))
			var b_sub := str(b.get("sub", ""))
			if b_sub.is_empty():
				_t(Vector2(r.position.x + 16, r.position.y + r.size.y * 0.5 + 6), b_label, 16, txt_main)
			else:
				_t(Vector2(r.position.x + 16, r.position.y + 22), b_label, 15, txt_main)
				_t(Vector2(r.position.x + 16, r.position.y + 39), b_sub, 11, accent if is_acc else txt_dim)

		# Caption band at bottom (if space remains)
		if not caption.is_empty():
			var cap_h := 72.0
			var cy := size.y - cap_h - 24.0
			draw_rect(Rect2(18, cy, size.x - 36, cap_h), Color(accent.r, accent.g, accent.b, 0.10), true)
			draw_rect(Rect2(18, cy, size.x - 36, cap_h), accent, false, 1.5)
			var spk := "MISSION CONTROL  ·  VOICE LOOP" if is_nasa else "MISSION AUDIO  ·  TRANSCRIPT"
			_t(Vector2(32, cy + 20), spk, 11, accent)
			_t(Vector2(32, cy + 48), caption, 17, txt_main, HORIZONTAL_ALIGNMENT_LEFT, size.x - 64)

		if not status_line.is_empty():
			_t(Vector2(22, size.y - 8), status_line, 11, txt_dim)
		if not credit.is_empty():
			_t(Vector2(22, size.y - 8), credit, 10, txt_dim, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 44)


func build(p_w: int, p_h: int, p_size: Vector2, dialect: String = "spacex") -> void:
	vp_w = p_w
	vp_h = p_h
	panel_size = p_size

	_viewport = SubViewport.new()
	_viewport.size = Vector2i(vp_w, vp_h)
	_viewport.transparent_bg = false
	_viewport.disable_3d = true
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_canvas = _PanelCanvas.new(vp_w, vp_h)
	_canvas.dialect = dialect
	_viewport.add_child(_canvas)

	var bezel := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(panel_size.x + 0.04, panel_size.y + 0.04, 0.025)
	bezel.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.08, 0.11, 0.15)
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bezel.material_override = bmat
	bezel.position = Vector3(0.0, 0.0, -0.015)
	bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bezel)

	var qm := QuadMesh.new()
	qm.size = panel_size
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_texture = _viewport.get_texture()
	smat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_quad = MeshInstance3D.new()
	_quad.mesh = qm
	_quad.material_override = smat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)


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


func redraw() -> void:
	if _canvas and _viewport:
		_canvas.queue_redraw()
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func raycast_uv(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 8.0) -> Dictionary:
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


func update_hover(uv: Vector2) -> void:
	if not _canvas:
		return
	var nid := _canvas.find_button(uv)
	if nid != _canvas.hover_id:
		_canvas.hover_id = nid
		redraw()


func clear_hover() -> void:
	if _canvas and not _canvas.hover_id.is_empty():
		_canvas.hover_id = ""
		redraw()


func handle_tap(uv: Vector2) -> String:
	if not _canvas:
		return ""
	var bid := _canvas.find_button(uv)
	if not bid.is_empty():
		button_pressed.emit(bid)
	return bid
