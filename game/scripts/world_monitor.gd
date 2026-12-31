class_name WorldMonitor
extends Node3D

## In-world SubViewport monitor/screen with monochrome VisorKit glass styling (no blue).
## Redraws only when its state hash changes (UPDATE_ONCE). Clicking opens fullscreen.

const VP_W := 768
const VP_H := 384

var term_id: String = ""
var screen_size: Vector2 = Vector2(0.76, 0.38)
var _vp: SubViewport
var _canvas: _MonitorCanvas
var _last_sig: String = ""


class _MonitorCanvas extends Control:
	var cfg: Dictionary = {}
	var is_main_console: bool = false

	func _init() -> void:
		size = Vector2(VP_W, VP_H)
		custom_minimum_size = Vector2(VP_W, VP_H)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bg := Color(0.055, 0.059, 0.067, 1.0)
		var card := Color(0.105, 0.112, 0.125, 1.0)
		var card_pri := Color(0.88, 0.90, 0.93, 1.0)
		var border := Color(0.28, 0.30, 0.34, 1.0)
		var ink := Color(0.93, 0.94, 0.96, 1.0)
		var muted := Color(0.62, 0.65, 0.70, 1.0)
		var dark_ink := Color(0.07, 0.075, 0.085, 1.0)
		var amber := Color(0.96, 0.65, 0.14, 1.0)

		draw_rect(Rect2(0, 0, VP_W, VP_H), bg, true)
		draw_rect(Rect2(2, 2, VP_W - 4, VP_H - 4), border, false, 2.5)

		var font := ThemeDB.fallback_font
		var title := str(cfg.get("title", "TERMINAL")).to_upper()
		var sub := str(cfg.get("sub", "")).to_upper()
		var st_txt := str(cfg.get("status_text", "ONLINE")).to_upper()
		var st_sub := str(cfg.get("status_sub", "")).to_upper()
		var st_state := str(cfg.get("status_state", "nominal"))

		# Header
		draw_rect(Rect2(14, 14, VP_W - 28, 72), card, true)
		draw_rect(Rect2(14, 14, VP_W - 28, 72), border, false, 1.5)
		draw_string(font, Vector2(28, 46), title, HORIZONTAL_ALIGNMENT_LEFT, 420, 26, ink)
		draw_string(font, Vector2(28, 72), sub, HORIZONTAL_ALIGNMENT_LEFT, 420, 16, muted)

		var dot_col := amber if st_state == "caution" else ink
		draw_circle(Vector2(VP_W - 238, 38), 6.0, dot_col)
		draw_string(font, Vector2(VP_W - 224, 46), st_txt, HORIZONTAL_ALIGNMENT_LEFT, 196, 20, dot_col)
		draw_string(font, Vector2(VP_W - 280, 72), st_sub, HORIZONTAL_ALIGNMENT_RIGHT, 252, 16, muted)

		# Body: readout cards or console tiles (up to 4-6 items in a clean 2-col or 3-col grid)
		var items: Array = cfg.get("readouts", cfg.get("tiles", []))
		var count := mini(items.size(), 6)
		var cols := 3 if count > 4 else 2
		var rows := int(ceil(float(maxi(count, 1)) / float(cols)))
		var gx0 := 14.0
		var gy0 := 98.0
		var gw := float(VP_W) - 28.0
		var gh := float(VP_H) - 150.0
		var gap := 10.0
		var cw := (gw - gap * float(cols - 1)) / float(cols)
		var ch := (gh - gap * float(rows - 1)) / float(rows)

		for i in range(count):
			var item: Dictionary = items[i]
			var r := i / cols
			var c := i % cols
			var rect := Rect2(gx0 + float(c) * (cw + gap), gy0 + float(r) * (ch + gap), cw, ch)
			var is_pri := is_main_console and str(item.get("state", "idle")) == "primary"
			draw_rect(rect, card_pri if is_pri else card, true)
			draw_rect(rect, card_pri if is_pri else border, false, 1.5)
			var lbl := str(item.get("label", "")).to_upper()
			var val := str(item.get("sub", "")).to_upper()
			var fg := dark_ink if is_pri else ink
			var fg_sub := Color(0.22, 0.24, 0.28, 1.0) if is_pri else muted
			draw_string(font, Vector2(rect.position.x + 14, rect.position.y + 34), lbl, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 28, 19, fg)
			if not val.is_empty():
				draw_string(font, Vector2(rect.position.x + 14, rect.position.y + rect.size.y - 16), val, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 28, 22, fg_sub if not is_pri else dark_ink)

		# Footer
		var note := str(cfg.get("note", "")).to_upper()
		var hint := "CLICK TO OPERATE" if is_main_console else "CLICK TO EXPAND"
		draw_string(font, Vector2(18, VP_H - 18), note, HORIZONTAL_ALIGNMENT_LEFT, 480, 16, muted)
		draw_string(font, Vector2(VP_W - 240, VP_H - 18), hint, HORIZONTAL_ALIGNMENT_RIGHT, 222, 15, muted)


func build(p_term_id: String, sz: Vector2, title: String, sub: String) -> void:
	term_id = p_term_id
	screen_size = sz

	_vp = SubViewport.new()
	_vp.name = "MonitorViewport"
	_vp.size = Vector2i(VP_W, VP_H)
	_vp.transparent_bg = false
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)

	_canvas = _MonitorCanvas.new()
	_canvas.is_main_console = (p_term_id == "processor")
	_canvas.cfg = {"title": title, "sub": sub, "status_text": "ONLINE", "status_state": "nominal", "tiles": []}
	_vp.add_child(_canvas)
	_canvas.queue_redraw()

	var m_frame := StandardMaterial3D.new()
	m_frame.albedo_color = Color(0.085, 0.090, 0.098)
	m_frame.metallic = 0.45
	m_frame.roughness = 0.50

	var m_scr := StandardMaterial3D.new()
	m_scr.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_scr.albedo_texture = _vp.get_texture()

	var fm := MeshInstance3D.new()
	var fbm := BoxMesh.new()
	fbm.size = Vector3(sz.x + 0.06, sz.y + 0.06, 0.04)
	fm.mesh = fbm
	fm.material_override = m_frame
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fm)

	var sm := MeshInstance3D.new()
	var sqm := QuadMesh.new()
	sqm.size = sz
	sm.mesh = sqm
	sm.material_override = m_scr
	sm.position = Vector3(0.0, 0.0, 0.022)
	sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sm)


func refresh(cfg: Dictionary) -> void:
	if _canvas == null or _vp == null:
		return
	var sig := str(cfg)
	if sig == _last_sig:
		return
	_last_sig = sig
	_canvas.cfg = cfg
	_canvas.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
