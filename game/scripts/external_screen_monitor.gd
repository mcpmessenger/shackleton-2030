# Integration-side monitor adapter wrapping package-owned SubViewport screens
# (Orion capsule's 3 MDUs and Mission Control's 3 boards) for GlassMonitorOverlay
# without modifying any files inside res://orion_capsule/ or res://mission_control/.
class_name ExternalScreenMonitor
extends Node3D

var display_id: String = "external_screen"
var screen_size: Vector2 = Vector2(1.24, 0.775)
var is_external_screen: bool = true
var _viewport: SubViewport = null
var _tap_cb: Callable = Callable()
var _is_fullscreen: bool = false


func setup(id: String, sz: Vector2, vp: SubViewport, tap_cb: Callable = Callable()) -> void:
	display_id = id
	screen_size = sz
	_viewport = vp
	_tap_cb = tap_cb
	name = "ExtMon_" + id


func get_screen_size() -> Vector2:
	return screen_size


func get_viewport_texture() -> Texture2D:
	return _viewport.get_texture() if _viewport != null else null


func set_fullscreen(active: bool) -> void:
	_is_fullscreen = active


func set_hover_uv(_uv: Vector2) -> void:
	pass


func clear_hover() -> void:
	pass


func raycast_uv(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 14.0) -> Dictionary:
	var d_len := ray_dir.length()
	if d_len < 0.0001:
		return {"hit": false}
	var dir := ray_dir / d_len
	var inv := global_transform.affine_inverse()
	var lo := inv * ray_origin
	var ld := inv.basis * dir
	if ld.z >= -0.0001:
		return {"hit": false}
	var t := (0.004 - lo.z) / ld.z
	if t > 0.05 and t <= max_dist:
		var p := lo + ld * t
		if absf(p.x) <= screen_size.x * 0.5 and absf(p.y) <= screen_size.y * 0.5:
			var u := clampf((p.x / screen_size.x) + 0.5, 0.0, 1.0)
			var v := clampf(0.5 - (p.y / screen_size.y), 0.0, 1.0)
			return {"hit": true, "dist": t, "uv": Vector2(u, v), "display": self}
	return {"hit": false}


func handle_tap(uv: Vector2, from_fullscreen: bool = false) -> Dictionary:
	if from_fullscreen and uv.x >= 0.80 and uv.y <= 0.14:
		print("[DISPLAY] TAP id=%s ctrl=fullscreen_toggle state=CLOSE fs=true" % display_id)
		return {"hit": true, "ctrl": "fullscreen_toggle", "action": "close"}
	if _tap_cb.is_valid():
		_tap_cb.call(uv, from_fullscreen)
	print("[DISPLAY] TAP id=%s ctrl=screen_tap state=PRESSED fs=%s" % [display_id, str(from_fullscreen)])
	return {"hit": true, "ctrl": "screen_tap", "action": "tap"}
