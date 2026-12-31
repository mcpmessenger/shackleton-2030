class_name DoorPlate
extends Node3D

## Physical door placard mounted flush on a hatch/door surface.
## Monochrome VisorKit palette (no blue), redrawn only on status change.

const VP_W := 460
const VP_H := 140

var _door_name: String = ""
var _status: String = ""
var _vp: SubViewport
var _canvas: _PlateCanvas


class _PlateCanvas extends Control:
	var door_name: String = ""
	var status: String = "CLOSED"

	func _init() -> void:
		size = Vector2(VP_W, VP_H)
		custom_minimum_size = Vector2(VP_W, VP_H)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bg := Color(0.075, 0.080, 0.088, 1.0)
		var border := Color(0.32, 0.34, 0.38, 1.0)
		var ink := Color(0.93, 0.94, 0.96, 1.0)
		var muted := Color(0.66, 0.68, 0.72, 1.0)
		var dark_ink := Color(0.08, 0.085, 0.09, 1.0)

		draw_rect(Rect2(0, 0, VP_W, VP_H), bg, true)
		draw_rect(Rect2(3, 3, VP_W - 6, VP_H - 6), border, false, 3.0)
		# Corner rivets
		for rpos in [Vector2(14, 14), Vector2(VP_W - 14, 14), Vector2(14, VP_H - 14), Vector2(VP_W - 14, VP_H - 14)]:
			draw_circle(rpos, 3.5, border)

		var font := ThemeDB.fallback_font
		# Door name (left)
		draw_string(font, Vector2(28, 82), door_name, HORIZONTAL_ALIGNMENT_LEFT, 270, 28, ink)

		# Status pill (right)
		var pill_rect := Rect2(304, 42, 130, 56)
		var is_open := (status == "OPEN")
		var pill_bg := ink if is_open else Color(0.14, 0.15, 0.17, 1.0)
		var pill_fg := dark_ink if is_open else muted
		var pill_bd := ink if is_open else Color(0.42, 0.44, 0.48, 1.0)
		draw_rect(pill_rect, pill_bg, true)
		draw_rect(pill_rect, pill_bd, false, 2.5)
		draw_string(font, Vector2(pill_rect.position.x, pill_rect.position.y + 38), status, HORIZONTAL_ALIGNMENT_CENTER, pill_rect.size.x, 22, pill_fg)


func build(p_door_name: String, p_status: String = "CLOSED", plate_size: Vector2 = Vector2(0.46, 0.14), double_sided: bool = false) -> void:
	_door_name = p_door_name.to_upper()
	_status = p_status.to_upper()

	_vp = SubViewport.new()
	_vp.name = "PlateViewport"
	_vp.size = Vector2i(VP_W, VP_H)
	_vp.transparent_bg = false
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)

	_canvas = _PlateCanvas.new()
	_canvas.door_name = _door_name
	_canvas.status = _status
	_vp.add_child(_canvas)
	_canvas.queue_redraw()

	var m_frame := StandardMaterial3D.new()
	m_frame.albedo_color = Color(0.09, 0.095, 0.105)
	m_frame.metallic = 0.45
	m_frame.roughness = 0.55

	var m_face := StandardMaterial3D.new()
	m_face.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_face.albedo_texture = _vp.get_texture()

	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(plate_size.x + 0.018, plate_size.y + 0.018, 0.012)
	var quad_mesh := QuadMesh.new()
	quad_mesh.size = plate_size

	var fm := MeshInstance3D.new()
	fm.mesh = frame_mesh
	fm.material_override = m_frame
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fm)

	var qf := MeshInstance3D.new()
	qf.mesh = quad_mesh
	qf.material_override = m_face
	qf.position = Vector3(0.0, 0.0, 0.007)
	qf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(qf)

	if double_sided:
		var qb := MeshInstance3D.new()
		qb.mesh = quad_mesh
		qb.material_override = m_face
		qb.position = Vector3(0.0, 0.0, -0.007)
		qb.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		qb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(qb)


func set_status(p_status: String) -> void:
	var up := p_status.to_upper()
	if up == _status or _canvas == null or _vp == null:
		return
	_status = up
	_canvas.status = up
	_canvas.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
