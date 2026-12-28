# Universal fullscreen glassmorphic monitor overlay shared across every scene
# (Mission Select, Beats 1-5, and HLS Cabin displays + Comms panel).
# Matches Batch 2 behavior: head-locked at FS_DIST, orientation-locked at open,
# tap controls inside, close returns to exact prior spot with float state untouched.
class_name GlassMonitorOverlay
extends Node3D

const FS_DIST := 0.80
const BASE_FS_WIDTH := 1.24

var active_monitor: Node = null
var _bezel: MeshInstance3D
var _quad: MeshInstance3D
var _quad_mat: StandardMaterial3D
var _close_pill: Label3D
var _camera: Camera3D
var _fs_size := Vector2(1.24, 0.775)
var _fwd := Vector3.FORWARD
var _right := Vector3.RIGHT
var _up := Vector3.UP


func build(cam: Camera3D) -> void:
	name = "GlassMonitorOverlay"
	_camera = cam
	visible = false

	_bezel = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(_fs_size.x + 0.036, _fs_size.y + 0.036, 0.010)
	_bezel.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(0.08, 0.13, 0.20, 0.42)
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.no_depth_test = true
	bmat.render_priority = 9
	_bezel.material_override = bmat
	_bezel.position = Vector3(0.0, 0.0, -0.006)
	_bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bezel)

	_quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = _fs_size
	_quad.mesh = qm
	_quad_mat = StandardMaterial3D.new()
	_quad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_quad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_quad_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_quad_mat.no_depth_test = true
	_quad_mat.render_priority = 10
	_quad.material_override = _quad_mat
	_quad.position = Vector3.ZERO
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)

	_close_pill = Label3D.new()
	_close_pill.name = "ExternalClosePill"
	_close_pill.double_sided = false
	_close_pill.text = "[ X CLOSE ]"
	_close_pill.pixel_size = 0.00095
	_close_pill.font_size = 24
	_close_pill.modulate = Color(0.92, 0.97, 1.0, 0.95)
	_close_pill.outline_modulate = Color(0.03, 0.07, 0.14, 0.95)
	_close_pill.outline_size = 10
	_close_pill.no_depth_test = true
	_close_pill.render_priority = 12
	_close_pill.visible = false
	add_child(_close_pill)


func set_camera(cam: Camera3D) -> void:
	_camera = cam


func is_open() -> bool:
	return active_monitor != null and visible


func get_size() -> Vector2:
	return _fs_size


func open(mon: Node, via: String, speed: float = 0.0, drift: bool = false) -> void:
	if mon == null or _camera == null:
		return
	if active_monitor != null and active_monitor != mon:
		active_monitor.set_fullscreen(false)
		active_monitor.clear_hover()
	active_monitor = mon

	var scr_sz: Vector2 = mon.get_screen_size() if mon.has_method("get_screen_size") else Vector2(1.24, 0.775)
	var aspect := scr_sz.y / maxf(scr_sz.x, 0.01)
	if aspect > 0.85:
		_fs_size = Vector2(clampf(0.88 / aspect, 0.50, BASE_FS_WIDTH), 0.88)
	else:
		_fs_size = Vector2(BASE_FS_WIDTH, clampf(BASE_FS_WIDTH * aspect, 0.44, 0.88))
	(_quad.mesh as QuadMesh).size = _fs_size
	(_bezel.mesh as BoxMesh).size = Vector3(_fs_size.x + 0.036, _fs_size.y + 0.036, 0.010)
	if _close_pill:
		_close_pill.visible = mon is ExternalScreenMonitor
		_close_pill.position = Vector3(_fs_size.x * 0.40, _fs_size.y * 0.43, 0.003)

	_fwd = (-_camera.global_basis.z).normalized()
	_right = _camera.global_basis.x.normalized()
	_up = _right.cross(_fwd).normalized()
	if _up.length_squared() < 0.001:
		_up = Vector3.UP

	_quad_mat.albedo_texture = mon.get_viewport_texture()
	visible = true
	mon.set_fullscreen(true)
	update_transform()

	var mon_id := str(mon.get("display_id"))
	print("[DISPLAY] OPEN_FULLSCREEN id=%s via=%s vel=%.2f drift=%s" % [
		mon_id, via, speed, str(drift)
	])


func close(reason: String, speed: float = 0.0, drift: bool = false) -> void:
	if active_monitor == null:
		return
	var mon_id := str(active_monitor.get("display_id"))
	active_monitor.set_fullscreen(false)
	active_monitor.clear_hover()
	if _close_pill:
		_close_pill.visible = false
	visible = false
	print("[DISPLAY] CLOSE_FULLSCREEN id=%s reason=%s vel=%.2f drift=%s" % [
		mon_id, reason, speed, str(drift)
	])
	active_monitor = null


func update_transform() -> void:
	if active_monitor == null or _camera == null or not visible:
		return
	global_position = _camera.global_position + _fwd * FS_DIST
	global_basis = Basis(_right, _up, -_fwd)


func raycast_uv(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 6.0) -> Dictionary:
	if not is_open():
		return {"hit": false}
	var d_len := ray_dir.length()
	if d_len < 0.0001:
		return {"hit": false}
	var dir := ray_dir / d_len
	var inv_fs := global_transform.affine_inverse()
	var lo := inv_fs * ray_origin
	var ld := inv_fs.basis * dir
	if ld.z < -0.0001:
		var t := -lo.z / ld.z
		if t > 0.05 and t <= max_dist:
			var p := lo + ld * t
			if absf(p.x) <= _fs_size.x * 0.5 and absf(p.y) <= _fs_size.y * 0.5:
				return {
					"hit": true,
					"display": active_monitor,
					"is_fullscreen": true,
					"uv": Vector2(clampf((p.x / _fs_size.x) + 0.5, 0.0, 1.0), clampf(0.5 - (p.y / _fs_size.y), 0.0, 1.0)),
					"dist": t,
				}
	return {"hit": false, "is_fullscreen": true}
