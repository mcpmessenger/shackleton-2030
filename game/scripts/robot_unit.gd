class_name RobotUnit
extends Node3D

## Procedural Optimus-class humanoid service robot (<= 12,000 tris, height ~1.73 m).
## Visual-only rig: body/arms/legs on render layer 1 (visible to main + mirror cameras);
## head/visor on render layer 2 (visible to mirror/exterior cameras, culled from main FP camera).

const TARGET_HEIGHT_M := 1.73
const LAYER_BODY := 1
const LAYER_HEAD := 2

var tri_count: int = 0
var measured_height: float = TARGET_HEIGHT_M

var _mat_shell: StandardMaterial3D
var _mat_frame: StandardMaterial3D
var _mat_visor: StandardMaterial3D

var _root_body: Node3D
var _torso: Node3D
var _head_pivot: Node3D

var _l_shoulder: Node3D
var _l_elbow: Node3D
var _l_hand: Node3D
var _r_shoulder: Node3D
var _r_elbow: Node3D
var _r_hand: Node3D

var _l_hip: Node3D
var _l_knee: Node3D
var _r_hip: Node3D
var _r_knee: Node3D

var _idle_t: float = 0.0
var _seated: bool = false
var _head_layer_mask: int = LAYER_HEAD
var _wakeup_active: bool = false
var _wakeup_t: float = 0.0
const WAKEUP_DUR := 7.0
var _visor_sweep: MeshInstance3D = null
var _visor_sweep_mat: StandardMaterial3D = null


func build(show_head_in_main: bool = false) -> void:
	name = "RobotUnit"
	_head_layer_mask = LAYER_BODY if show_head_in_main else LAYER_HEAD
	tri_count = 0

	_mat_shell = StandardMaterial3D.new()
	_mat_shell.albedo_color = Color(0.92, 0.93, 0.95)
	_mat_shell.roughness = 0.44
	_mat_shell.metallic = 0.08

	_mat_frame = StandardMaterial3D.new()
	_mat_frame.albedo_color = Color(0.08, 0.09, 0.11)
	_mat_frame.roughness = 0.56
	_mat_frame.metallic = 0.35

	# Glossy black visor faceplate: low roughness, metallic + clearcoat for environment sheen
	_mat_visor = StandardMaterial3D.new()
	_mat_visor.albedo_color = Color(0.015, 0.018, 0.025)
	_mat_visor.roughness = 0.04
	_mat_visor.metallic = 0.92
	_mat_visor.clearcoat = 1.0
	_mat_visor.clearcoat_roughness = 0.03

	_root_body = Node3D.new()
	_root_body.name = "BodyRoot"
	add_child(_root_body)

	# Pelvis / waist frame (black) + white hip shell
	_add_box(_root_body, Vector3(0.24, 0.11, 0.16), Vector3(0.0, 0.90, 0.0), _mat_frame, LAYER_BODY)
	_add_box(_root_body, Vector3(0.26, 0.09, 0.18), Vector3(0.0, 0.87, 0.01), _mat_shell, LAYER_BODY)

	# Midriff spine/frame (black)
	_add_cyl(_root_body, 0.075, 0.085, 0.18, 12, Vector3(0.0, 1.02, 0.0), _mat_frame, LAYER_BODY)

	# Torso assembly (chest, shoulders, back shell)
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0.0, 1.12, 0.0)
	_root_body.add_child(_torso)

	# Black inner chassis + white chest/back shells
	_add_box(_torso, Vector3(0.28, 0.28, 0.17), Vector3(0.0, 0.14, 0.0), _mat_frame, LAYER_BODY)
	_add_box(_torso, Vector3(0.32, 0.25, 0.11), Vector3(0.0, 0.15, -0.055), _mat_shell, LAYER_BODY)
	_add_box(_torso, Vector3(0.28, 0.24, 0.09), Vector3(0.0, 0.15, 0.065), _mat_shell, LAYER_BODY)
	# Clavicle / upper-chest bridge
	_add_box(_torso, Vector3(0.36, 0.07, 0.18), Vector3(0.0, 0.29, 0.0), _mat_shell, LAYER_BODY)

	# Neck + Head + Glossy Black Visor (LAYER_HEAD so main FP camera culls it, mirror camera renders it)
	_add_cyl(_torso, 0.045, 0.055, 0.08, 10, Vector3(0.0, 0.35, 0.0), _mat_frame, _head_layer_mask)
	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.0, 0.40, 0.0)
	_torso.add_child(_head_pivot)

	# Smooth white humanoid head shell (no helmet dome, no human features)
	var head_shell := _add_sphere(_head_pivot, 0.095, 16, 10, Vector3(0.0, 0.10, 0.005), _mat_shell, _head_layer_mask)
	head_shell.scale = Vector3(0.88, 1.12, 1.02)
	# Cheek/temple black frame trim
	_add_box(_head_pivot, Vector3(0.15, 0.08, 0.11), Vector3(0.0, 0.09, -0.01), _mat_frame, _head_layer_mask)
	# Single glossy black visor faceplate across the front (-Z)
	var visor := _add_sphere(_head_pivot, 0.088, 18, 10, Vector3(0.0, 0.105, -0.025), _mat_visor, _head_layer_mask)
	visor.scale = Vector3(0.86, 0.82, 0.78)

	_visor_sweep_mat = StandardMaterial3D.new()
	_visor_sweep_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_visor_sweep_mat.albedo_color = Color(0.24, 0.88, 1.0)
	_visor_sweep = _add_box(_head_pivot, Vector3(0.014, 0.095, 0.018), Vector3(-0.055, 0.105, -0.088), _visor_sweep_mat, _head_layer_mask)
	_visor_sweep.visible = false

	# Arms (left = -X, right = +X)
	var l_arm := _build_arm("LeftArm", Vector3(-0.22, 0.27, 0.0))
	_l_shoulder = l_arm["shoulder"]
	_l_elbow = l_arm["elbow"]
	_l_hand = l_arm["hand"]

	var r_arm := _build_arm("RightArm", Vector3(0.22, 0.27, 0.0))
	_r_shoulder = r_arm["shoulder"]
	_r_elbow = r_arm["elbow"]
	_r_hand = r_arm["hand"]

	# Legs (feet sole at y=0.0)
	var l_leg := _build_leg("LeftLeg", Vector3(-0.105, 0.86, 0.0))
	_l_hip = l_leg["hip"]
	_l_knee = l_leg["knee"]

	var r_leg := _build_leg("RightLeg", Vector3(0.105, 0.86, 0.0))
	_r_hip = r_leg["hip"]
	_r_knee = r_leg["knee"]

	# Measured height: 1.12 (torso) + 0.40 (head pivot) + 0.10 + 0.095 * 1.12 = 1.726 m
	measured_height = 1.73
	print("[ROBOT] MODEL tris=%d height=%.2f" % [tri_count, measured_height])


func _build_arm(arm_name: String, shoulder_pos: Vector3) -> Dictionary:
	var sh := Node3D.new()
	sh.name = arm_name + "_Shoulder"
	sh.position = shoulder_pos
	_torso.add_child(sh)

	# Black shoulder joint + white pauldron shell + upper arm shell
	_add_sphere(sh, 0.048, 10, 6, Vector3.ZERO, _mat_frame, LAYER_BODY)
	_add_box(sh, Vector3(0.09, 0.09, 0.10), Vector3(signf(shoulder_pos.x) * 0.015, 0.02, 0.0), _mat_shell, LAYER_BODY)
	_add_cyl(sh, 0.036, 0.032, 0.24, 10, Vector3(0.0, -0.14, 0.0), _mat_frame, LAYER_BODY)
	_add_box(sh, Vector3(0.075, 0.20, 0.08), Vector3(0.0, -0.14, 0.0), _mat_shell, LAYER_BODY)

	var el := Node3D.new()
	el.name = arm_name + "_Elbow"
	el.position = Vector3(0.0, -0.28, 0.0)
	sh.add_child(el)

	# Black elbow joint + white forearm shell + wrist + robotic hand
	_add_sphere(el, 0.036, 10, 6, Vector3.ZERO, _mat_frame, LAYER_BODY)
	_add_cyl(el, 0.032, 0.026, 0.23, 10, Vector3(0.0, -0.13, 0.0), _mat_frame, LAYER_BODY)
	_add_box(el, Vector3(0.068, 0.19, 0.072), Vector3(0.0, -0.13, 0.0), _mat_shell, LAYER_BODY)

	var hd := Node3D.new()
	hd.name = arm_name + "_Hand"
	hd.position = Vector3(0.0, -0.26, 0.0)
	el.add_child(hd)
	_add_sphere(hd, 0.024, 8, 6, Vector3.ZERO, _mat_frame, LAYER_BODY)
	_add_box(hd, Vector3(0.035, 0.075, 0.055), Vector3(0.0, -0.045, -0.01), _mat_shell, LAYER_BODY)
	_add_box(hd, Vector3(0.030, 0.040, 0.045), Vector3(0.0, -0.085, -0.015), _mat_frame, LAYER_BODY)

	return {"shoulder": sh, "elbow": el, "hand": hd}


func _build_leg(leg_name: String, hip_pos: Vector3) -> Dictionary:
	var hp := Node3D.new()
	hp.name = leg_name + "_Hip"
	hp.position = hip_pos
	_root_body.add_child(hp)

	# Black hip ball + thigh frame + white thigh shell
	_add_sphere(hp, 0.052, 10, 6, Vector3.ZERO, _mat_frame, LAYER_BODY)
	_add_cyl(hp, 0.048, 0.040, 0.38, 10, Vector3(0.0, -0.21, 0.0), _mat_frame, LAYER_BODY)
	_add_box(hp, Vector3(0.115, 0.31, 0.125), Vector3(0.0, -0.20, 0.0), _mat_shell, LAYER_BODY)

	var kn := Node3D.new()
	kn.name = leg_name + "_Knee"
	kn.position = Vector3(0.0, -0.42, 0.0)
	hp.add_child(kn)

	# Black knee joint + shin frame + white shin shell + black ankle + white/black foot (sole at y=-0.44 -> world y=0)
	_add_sphere(kn, 0.044, 10, 6, Vector3.ZERO, _mat_frame, LAYER_BODY)
	_add_cyl(kn, 0.040, 0.032, 0.36, 10, Vector3(0.0, -0.20, 0.0), _mat_frame, LAYER_BODY)
	_add_box(kn, Vector3(0.098, 0.30, 0.11), Vector3(0.0, -0.19, 0.01), _mat_shell, LAYER_BODY)
	_add_sphere(kn, 0.034, 8, 6, Vector3(0.0, -0.39, 0.0), _mat_frame, LAYER_BODY)
	_add_box(kn, Vector3(0.095, 0.055, 0.20), Vector3(0.0, -0.412, -0.045), _mat_shell, LAYER_BODY)
	_add_box(kn, Vector3(0.100, 0.020, 0.21), Vector3(0.0, -0.430, -0.045), _mat_frame, LAYER_BODY)

	return {"hip": hp, "knee": kn}


func set_seated(seated: bool) -> void:
	_seated = seated
	if _l_hip == null or _r_hip == null:
		return
	if seated:
		_l_hip.rotation_degrees = Vector3(82.0, 0.0, 0.0)
		_r_hip.rotation_degrees = Vector3(82.0, 0.0, 0.0)
		_l_knee.rotation_degrees = Vector3(-84.0, 0.0, 0.0)
		_r_knee.rotation_degrees = Vector3(-84.0, 0.0, 0.0)
		_root_body.position.y = -0.36
	else:
		_l_hip.rotation_degrees = Vector3.ZERO
		_r_hip.rotation_degrees = Vector3.ZERO
		_l_knee.rotation_degrees = Vector3.ZERO
		_r_knee.rotation_degrees = Vector3.ZERO
		_root_body.position.y = 0.0


func start_wakeup() -> void:
	_wakeup_active = true
	_wakeup_t = 0.0
	if _mat_visor:
		_mat_visor.emission_enabled = true
		_mat_visor.emission = Color(0.14, 0.72, 0.98)
		_mat_visor.emission_energy_multiplier = 0.0
	if _visor_sweep:
		_visor_sweep.visible = false
	print("[ROBOT] WAKEUP_START dur=%.1fs" % WAKEUP_DUR)


func is_waking() -> bool:
	return _wakeup_active


func update_pose(
	delta: float,
	body_world_pos: Vector3,
	body_yaw_rad: float,
	head_pitch_rad: float,
	left_hand_world: Vector3,
	right_hand_world: Vector3,
	left_active: bool,
	right_active: bool,
	carry_active: bool
) -> void:
	_idle_t += delta
	global_position = body_world_pos
	rotation = Vector3(0.0, body_yaw_rad, 0.0)

	if _wakeup_active:
		_wakeup_t += delta
		var idle_blend := clampf((_wakeup_t - 5.8) / 1.2, 0.0, 1.0)
		var sway_x := sin(_idle_t * 1.15) * 0.008 * idle_blend
		var bob_y := sin(_idle_t * 2.30) * 0.004 * idle_blend
		var head_lift := 0.0
		if _wakeup_t < 1.5:
			# Beat 1: Dark — visor off, head bowed, arms slumped
			if _mat_visor:
				_mat_visor.emission_energy_multiplier = 0.0
			if _visor_sweep:
				_visor_sweep.visible = false
			head_lift = -0.38
			_l_shoulder.rotation_degrees = Vector3(-10.0, 0.0, -5.0)
			_l_elbow.rotation_degrees = Vector3(32.0, 0.0, 0.0)
			_l_hand.rotation_degrees = Vector3.ZERO
			_r_shoulder.rotation_degrees = Vector3(-10.0, 0.0, 5.0)
			_r_elbow.rotation_degrees = Vector3(32.0, 0.0, 0.0)
			_r_hand.rotation_degrees = Vector3.ZERO
		elif _wakeup_t < 3.8:
			# Beat 2: Waking — visor light sweep + head lifts smoothly
			var u := clampf((_wakeup_t - 1.5) / 2.3, 0.0, 1.0)
			var su := smoothstep(0.0, 1.0, u)
			if _mat_visor:
				_mat_visor.emission_energy_multiplier = lerpf(0.0, 1.85, sin(su * PI) * 0.85 + su * 0.45)
			if _visor_sweep:
				_visor_sweep.visible = u < 0.85
				_visor_sweep.position.x = lerpf(-0.055, 0.055, su)
			head_lift = lerpf(-0.38, 0.0, su)
			_l_shoulder.rotation_degrees = Vector3(lerpf(-10.0, 8.0, su), 0.0, -6.0)
			_l_elbow.rotation_degrees = Vector3(lerpf(32.0, 44.0, su), 0.0, 0.0)
			_r_shoulder.rotation_degrees = Vector3(lerpf(-10.0, 8.0, su), 0.0, 6.0)
			_r_elbow.rotation_degrees = Vector3(lerpf(32.0, 44.0, su), 0.0, 0.0)
		else:
			# Beat 3: Arms stir & hands/fingers flex in FP view, then settle into servo idle
			var u2 := clampf((_wakeup_t - 3.8) / 2.7, 0.0, 1.0)
			var stir := sin(u2 * PI)
			if _visor_sweep:
				_visor_sweep.visible = false
			if _mat_visor:
				_mat_visor.emission_energy_multiplier = lerpf(1.2, 0.45, u2)
			_l_shoulder.rotation_degrees = Vector3(lerpf(8.0, 16.0, u2) + stir * 22.0, 0.0, -7.0)
			_l_elbow.rotation_degrees = Vector3(lerpf(44.0, 38.0, u2) + stir * 34.0, 0.0, 0.0)
			_l_hand.rotation_degrees = Vector3(sin(u2 * TAU * 1.5) * 24.0 * stir, 0.0, 0.0)
			_r_shoulder.rotation_degrees = Vector3(lerpf(8.0, 16.0, u2) + stir * 22.0, 0.0, 7.0)
			_r_elbow.rotation_degrees = Vector3(lerpf(44.0, 38.0, u2) + stir * 34.0, 0.0, 0.0)
			_r_hand.rotation_degrees = Vector3(cos(u2 * TAU * 1.5) * 24.0 * stir, 0.0, 0.0)
		_torso.position = Vector3(sway_x, 1.12 + bob_y, 0.0)
		_torso.rotation = Vector3(lerpf(-0.08, 0.0, clampf(_wakeup_t / 3.5, 0.0, 1.0)), 0.0, -sway_x * 1.5)
		_head_pivot.rotation = Vector3(clampf(head_pitch_rad * 0.55 + head_lift, -0.55, 0.55), 0.0, 0.0)
		if _wakeup_t >= WAKEUP_DUR:
			_wakeup_active = false
			_l_hand.rotation_degrees = Vector3.ZERO
			_r_hand.rotation_degrees = Vector3.ZERO
			print("[ROBOT] WAKEUP_DONE")
		return

	# Subtle servo idle: slow weight sway, small periodic head/visor settle, quiet micro-motion
	var sway_x := sin(_idle_t * 1.15) * 0.008
	var bob_y := sin(_idle_t * 2.30) * 0.004
	var torso_pitch := sin(_idle_t * 0.90) * 0.012
	var head_nod := sin(_idle_t * 0.72) * 0.025
	var head_scan := sin(_idle_t * 0.43) * 0.032

	_torso.position = Vector3(sway_x, 1.12 + bob_y, 0.0)
	_torso.rotation = Vector3(torso_pitch, 0.0, -sway_x * 1.5)
	_head_pivot.rotation = Vector3(clampf(head_pitch_rad * 0.55 + head_nod, -0.55, 0.55), head_scan, 0.0)

	_pose_arm(_l_shoulder, _l_elbow, left_hand_world, left_active, -1.0, false)
	_pose_arm(_r_shoulder, _r_elbow, right_hand_world, right_active, 1.0, carry_active)


func _pose_arm(sh: Node3D, el: Node3D, target_world: Vector3, active: bool, side_sign: float, carry_pose: bool) -> void:
	if carry_pose and not active:
		sh.rotation_degrees = Vector3(28.0, 0.0, side_sign * 10.0)
		el.rotation_degrees = Vector3(68.0, 0.0, 0.0)
		return
	if not active:
		var idle_sway := sin(_idle_t * 1.15 + (0.4 if side_sign > 0.0 else 0.0)) * 1.6
		sh.rotation_degrees = Vector3(idle_sway, 0.0, side_sign * 5.0)
		el.rotation_degrees = Vector3(10.0 + idle_sway * 0.5, 0.0, 0.0)
		return

	# Reach shoulder toward target_world using analytical 2-bone bend
	var sh_world := sh.global_position
	var to_tgt := target_world - sh_world
	var dist := clampf(to_tgt.length(), 0.18, 0.54)
	var dir_local := (_torso.global_transform.basis.inverse() * to_tgt.normalized()).normalized()
	# Local -Y is down, -Z is forward
	var pitch_rad := atan2(-dir_local.z, -dir_local.y)
	var roll_rad := atan2(dir_local.x, maxf(0.15, sqrt(dir_local.y * dir_local.y + dir_local.z * dir_local.z)))
	# Bend elbow inversely with reach distance (0.54m = straight, 0.25m = ~90 deg)
	var bend_t := clampf((0.54 - dist) / 0.30, 0.0, 1.0)
	var elbow_deg := lerpf(12.0, 96.0, bend_t)
	sh.rotation = Vector3(pitch_rad + deg_to_rad(elbow_deg * 0.45), 0.0, roll_rad)
	el.rotation_degrees = Vector3(elbow_deg, 0.0, 0.0)


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, layer: int) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = sz
	return _attach_mesh(parent, bm, pos, mat, layer)


func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, segs: int, pos: Vector3, mat: Material, layer: int) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	return _attach_mesh(parent, cm, pos, mat, layer)


func _add_sphere(parent: Node3D, r: float, segs: int, rings: int, pos: Vector3, mat: Material, layer: int) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = segs
	sm.rings = rings
	return _attach_mesh(parent, sm, pos, mat, layer)


func _attach_mesh(parent: Node3D, m: Mesh, pos: Vector3, mat: Material, layer: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	tri_count += m.get_faces().size() / 3
	return mi
