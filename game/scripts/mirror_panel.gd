class_name MirrorPanel
extends Node3D

## Live SubViewport mirror panel (<= 640x640, 0 render cost when idle).
## Inactive panels show a dark glossy metal plate with environment sheen.
## Active panel renders from a mirrored Camera3D (cull_mask includes LAYER_HEAD=2).

var panel_id: String = ""
var is_active: bool = false
var zone_min: Vector3 = Vector3.ZERO
var zone_max: Vector3 = Vector3.ZERO
var use_cyl_zone: bool = false
var zone_cyl_center: Vector2 = Vector2.ZERO
var zone_cyl_radius: float = 0.0
var panel_size: Vector2 = Vector2(0.84, 1.04)
var tri_count: int = 0

var _viewport: SubViewport
var _cam: Camera3D
var _glass: MeshInstance3D
var _idle_mat: StandardMaterial3D
var _active_mat: ShaderMaterial
var _refresh_accum: float = 0.0


func build(id: String, sz: Vector2, z_min: Vector3, z_max: Vector3, vp_res: int = 384, cam_far: float = 5000.0, cam_cull_mask: int = 7) -> void:
	panel_id = id
	panel_size = sz
	zone_min = z_min
	zone_max = z_max
	name = "MirrorPanel_" + id
	tri_count = 0

	var res := clampi(vp_res, 128, 640)
	_viewport = SubViewport.new()
	_viewport.name = "MirrorViewport_" + id
	_viewport.size = Vector2i(res, res)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.positional_shadow_atlas_size = 0
	add_child(_viewport)

	_cam = Camera3D.new()
	_cam.name = "MirrorCam_" + id
	_cam.near = 0.08
	_cam.far = cam_far
	_cam.fov = 52.0
	_cam.cull_mask = cam_cull_mask
	_viewport.add_child(_cam)

	_idle_mat = StandardMaterial3D.new()
	_idle_mat.albedo_color = Color(0.045, 0.055, 0.072)
	_idle_mat.metallic = 0.94
	_idle_mat.roughness = 0.07
	_idle_mat.clearcoat = 1.0
	_idle_mat.clearcoat_roughness = 0.05

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D mirror_tex : source_color, filter_linear;
void fragment() {
	vec2 m_uv = vec2(1.0 - UV.x, UV.y);
	vec3 col = texture(mirror_tex, m_uv).rgb;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(col, vec3(0.18, 0.22, 0.28), fres * 0.22);
	ROUGHNESS = 0.04;
	METALLIC = 0.15;
}
"""
	_active_mat = ShaderMaterial.new()
	_active_mat.shader = sh
	_active_mat.set_shader_parameter("mirror_tex", _viewport.get_texture())

	var qm := QuadMesh.new()
	qm.size = sz
	_glass = MeshInstance3D.new()
	_glass.name = "MirrorGlass_" + id
	_glass.mesh = qm
	_glass.material_override = _idle_mat
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glass)
	tri_count += 2

	# Slim anodized frame bezel (4 BoxMeshes = 48 tris)
	var bezel_mat := StandardMaterial3D.new()
	bezel_mat.albedo_color = Color(0.10, 0.12, 0.15)
	bezel_mat.metallic = 0.85
	bezel_mat.roughness = 0.32
	var bw := 0.028
	var bd := 0.032
	var bars := [
		[Vector3(sz.x + bw * 2.0, bw, bd), Vector3(0.0, sz.y * 0.5 + bw * 0.5, -0.008)],
		[Vector3(sz.x + bw * 2.0, bw, bd), Vector3(0.0, -sz.y * 0.5 - bw * 0.5, -0.008)],
		[Vector3(bw, sz.y, bd), Vector3(-sz.x * 0.5 - bw * 0.5, 0.0, -0.008)],
		[Vector3(bw, sz.y, bd), Vector3(sz.x * 0.5 + bw * 0.5, 0.0, -0.008)],
	]
	for b in bars:
		var bm := BoxMesh.new()
		bm.size = b[0]
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.position = b[1]
		mi.material_override = bezel_mat
		add_child(mi)
		tri_count += 12


func set_cyl_zone(center_xz: Vector2, radius: float) -> void:
	use_cyl_zone = true
	zone_cyl_center = center_xz
	zone_cyl_radius = radius


func is_player_in_zone(pos: Vector3) -> bool:
	var in_box := (
		pos.x >= zone_min.x and pos.x <= zone_max.x and
		pos.y >= zone_min.y and pos.y <= zone_max.y and
		pos.z >= zone_min.z and pos.z <= zone_max.z
	)
	if not in_box:
		return false
	if use_cyl_zone:
		return Vector2(pos.x - zone_cyl_center.x, pos.z - zone_cyl_center.y).length() <= zone_cyl_radius
	return true


func set_active(active: bool) -> void:
	if is_active == active:
		return
	is_active = active
	if active:
		_refresh_accum = 0.0
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_glass.material_override = _active_mat
		print("[MIRROR] ACTIVE panel=%s res=%dx%d" % [panel_id, _viewport.size.x, _viewport.size.y])
	else:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_glass.material_override = _idle_mat
		print("[MIRROR] IDLE panel=%s" % [panel_id])


func get_update_mode() -> int:
	return _viewport.render_target_update_mode


func update_mirror(player_cam: Camera3D, dt: float = 0.016) -> void:
	if not is_active or player_cam == null:
		return
	_refresh_accum += dt
	if _refresh_accum >= 0.045:
		_refresh_accum = 0.0
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var m_pos := _glass.global_position
	var n := _glass.global_transform.basis.z.normalized()
	var p := player_cam.global_position
	var d := (p - m_pos).dot(n)
	if d <= 0.05:
		return
	var p_mirrored := p - 2.0 * d * n
	var up_ref := _glass.global_transform.basis.y.normalized()
	_cam.near = maxf(0.08, d + 0.04)
	_cam.global_position = p_mirrored
	_cam.look_at(m_pos, up_ref)
	var dist := maxf((m_pos - p_mirrored).length(), 0.35)
	_cam.fov = clampf(rad_to_deg(2.0 * atan((panel_size.y * 0.56) / dist)), 34.0, 74.0)
