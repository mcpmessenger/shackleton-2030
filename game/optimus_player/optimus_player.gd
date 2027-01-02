class_name OptimusPlayer
extends Node3D
## Humanoid robot player character. All geometry is generated in code.
## Root origin is between the feet on the floor, forward is -Z, +X is the robot's right.
## See PACKAGE.md for the full interface.

const HEIGHT := 1.73
const STAND_EYE_HEIGHT := 1.62
const EYE_FORWARD := 0.11          ## camera sits this far toward -Z of the neck axis
const _EYE_ABOVE_NECK := 0.12
const SEAT_HEIGHT := 0.46

const _HIP_X := 0.095
const _HIP_Y := 0.920
const _THIGH := 0.430
const _SHANK := 0.410
const _ANKLE_Y := 0.080
const _SEAT_HIP_Y := 0.548
const _SEAT_HIP_Z := 0.4278        ## chair behind the feet: seated pelvis offset toward +Z
const SEATED_EYE_HEIGHT := STAND_EYE_HEIGHT - (_HIP_Y - _SEAT_HIP_Y)
const _SHOULDER_X := 0.212
const _SHOULDER_Y := 1.420
const _UPPER_ARM := 0.285
const _FOREARM := 0.265
const _WAIST_Y := 1.040
const _NECK_Y := 1.500
const _HEAD_Y := 1.545
const _NECK_MIN := -0.75           ## radians, looking down
const _NECK_MAX := 0.55            ## radians, looking up
const _SIT_TIME := 1.1

## Visual layer (1-20) the head and neck use while in first person.
@export_range(1, 20) var head_layer := 20
## Optional. If null, the current camera of this node's viewport is used.
var first_person_camera: Camera3D = null

var _first_person := false
var _culled_camera: Camera3D = null
var _culled_had_bit := true
var _speed_target := 0.0
var _speed := 0.0
var _walk := 0.0
var _phase := 0.0
var _time := 0.0
var _pitch_target := 0.0
var _pitch := 0.0
var _seated := false
var _sit := 0.0                    ## linear 0..1 progress
var _carrying := false
var _carry_blend := 0.0
var _pickup_timer := 0.0
var _pickup_dur := 0.45
var _built := false

var _mat_shell: StandardMaterial3D
var _mat_black: StandardMaterial3D
var _mat_face: StandardMaterial3D
var _mat_band: StandardMaterial3D

var _pelvis: Node3D
var _spine: Node3D
var _chest: Node3D
var _neck: Node3D
var _head: Node3D
var _hips: Array[Node3D] = []      ## index 0 = left, 1 = right (same for all pairs)
var _knees: Array[Node3D] = []
var _ankles: Array[Node3D] = []
var _shoulders: Array[Node3D] = []
var _elbows: Array[Node3D] = []
var _wrists: Array[Node3D] = []
var _head_meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	_build()
	advance(0.0)


func _process(delta: float) -> void:
	advance(delta)


func _exit_tree() -> void:
	_restore_camera()


# ---------------------------------------------------------------- interface

func set_first_person(enabled: bool) -> void:
	_first_person = enabled
	_build()
	var bit := 1 << (head_layer - 1)
	for mesh in _head_meshes:
		mesh.layers = bit if enabled else 1
	if enabled:
		_sync_camera()
	else:
		_restore_camera()


func set_move_speed(mps: float) -> void:
	_speed_target = clampf(mps, -2.0, 3.0)


func set_look_pitch(radians: float) -> void:
	_pitch_target = clampf(radians, _NECK_MIN, _NECK_MAX)


func set_seated(seated: bool) -> void:
	_seated = seated


func set_carry_pose(carrying: bool) -> void:
	_carrying = carrying


func play_pickup_anim(duration: float = 0.45) -> void:
	_pickup_dur = maxf(duration, 0.1)
	_pickup_timer = _pickup_dur


func play_setdown_anim(duration: float = 0.35) -> void:
	_pickup_dur = maxf(duration, 0.1)
	_pickup_timer = _pickup_dur


func get_eye_height() -> float:
	return lerpf(STAND_EYE_HEIGHT, SEATED_EYE_HEIGHT, _sit_eased())


## Recommended camera position in this node's local space. It follows sitting,
## and swings forward and down on the neck as the look pitch goes negative, the
## way real eyes do. That keeps the legs and feet visible past the chest.
func get_eye_position(look_pitch := 0.0) -> Vector3:
	var pivot := Vector3(0.0, get_eye_height() - _EYE_ABOVE_NECK, _SEAT_HIP_Z * _sit_eased())
	var arm := Vector3(0.0, _EYE_ABOVE_NECK, -EYE_FORWARD)
	return pivot + arm.rotated(Vector3.RIGHT, clampf(look_pitch, -1.1, _NECK_MAX))


func is_first_person() -> bool:
	return _first_person


func is_seated() -> bool:
	return _seated


## True once a sit or stand transition has finished.
func is_pose_settled() -> bool:
	return is_equal_approx(_sit, 1.0 if _seated else 0.0)


func get_triangle_count() -> int:
	_build()
	var total := 0
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh: ArrayMesh = (node as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			total += mesh.surface_get_array_index_len(s) / 3
	return total


## Advances the procedural animation. Called from _process; call it yourself
## only if you have turned processing off (tests, replays).
func advance(delta: float) -> void:
	_build()
	_time += delta
	_speed = lerpf(_speed, _speed_target, 1.0 - exp(-6.0 * delta))
	if absf(_speed - _speed_target) < 0.001:
		_speed = _speed_target
	_pitch = lerpf(_pitch, _pitch_target, 1.0 - exp(-12.0 * delta))
	_sit = move_toward(_sit, 1.0 if _seated else 0.0, delta / _SIT_TIME)
	_carry_blend = move_toward(_carry_blend, 1.0 if _carrying else 0.0, delta * 4.5)
	if _pickup_timer > 0.0:
		_pickup_timer = maxf(0.0, _pickup_timer - delta)
	_pose(delta)
	if _spine and _pickup_timer > 0.0:
		var u := 1.0 - (_pickup_timer / maxf(_pickup_dur, 0.01))
		_spine.rotation.x += sin(PI * clampf(u, 0.0, 1.0)) * 0.42
	if _first_person:
		_sync_camera()


# ---------------------------------------------------------------- camera

func _sync_camera() -> void:
	var cam := first_person_camera
	if cam == null and is_inside_tree():
		cam = get_viewport().get_camera_3d()
	if cam != _culled_camera:
		_restore_camera()
		if cam != null:
			_culled_camera = cam
			_culled_had_bit = cam.get_cull_mask_value(head_layer)
	if cam != null:
		cam.set_cull_mask_value(head_layer, false)


func _restore_camera() -> void:
	if is_instance_valid(_culled_camera):
		_culled_camera.set_cull_mask_value(head_layer, _culled_had_bit)
	_culled_camera = null


# ---------------------------------------------------------------- animation

func _sit_eased() -> float:
	return smoothstep(0.0, 1.0, _sit)


func _pose(delta: float) -> void:
	var sit := _sit_eased()
	var stand := 1.0 - sit
	var v := absf(_speed)
	_walk = clampf(v / 0.3, 0.0, 1.0) * stand

	var stride := clampf(0.45 + 0.35 * v, 0.45, 1.15)     # metres per full cycle
	var duty := clampf(0.60 - 0.04 * v, 0.50, 0.60)       # share of cycle on the ground
	_phase = fposmod(_phase + delta * _speed / stride, 1.0)
	# Distance a planted foot travels under the body (zero when standing still).
	var reach := stride * duty * clampf(v / 0.3, 0.0, 1.0)

	# Pelvis
	var idle := (1.0 - _walk) * stand
	var sway := sin(_time * TAU * 0.11) * 0.012 * idle + sin(_phase * TAU) * 0.014 * _walk
	var half := reach * 0.5
	var highest := _ANKLE_Y + sqrt(pow(_THIGH + _SHANK - 0.002, 2.0) - half * half)
	var walk_y := minf(_HIP_Y - 0.004, highest) - 0.020 * (0.5 + 0.5 * cos(_phase * TAU * 2.0))
	var stand_y := lerpf(_HIP_Y - 0.004, walk_y, _walk)
	var hip_y := lerpf(stand_y, _SEAT_HIP_Y, sit)
	var hip_z := _SEAT_HIP_Z * sit
	_pelvis.position = Vector3(sway * stand, hip_y, hip_z)

	# Torso: walking twist and lean, lean forward while getting up or down, breathing
	var transfer := sin(PI * _sit)
	var breathe := sin(_time * TAU * 0.23) * 0.006
	var lean := -0.05 * clampf(_speed / 1.4, -1.0, 1.5) * _walk - 0.55 * transfer + breathe
	var twist := sin(_phase * TAU + PI * 0.5) * 0.07 * _walk
	_spine.rotation = Vector3(lean, twist, -sway * 0.6 * idle)

	# Neck: split the pitch between two joints, keep the head level over a lean
	_neck.rotation = Vector3(_pitch * 0.4 - lean * 0.5, -twist * 0.5, 0.0)
	_head.rotation = Vector3(_pitch * 0.6 - lean * 0.5, -twist * 0.5, 0.0)

	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_pose_leg(i, side, duty, reach, sit)
		_pose_arm(i, side, sit, idle)


func _pose_leg(i: int, side: float, duty: float, reach: float, sit: float) -> void:
	var p := fposmod(_phase + (0.0 if i == 0 else 0.5), 1.0)
	var z := 0.0
	var lift := 0.0
	var foot_pitch := 0.0
	if p < duty:
		# Planted: moves back at exactly the travel speed, so it does not slide.
		z = -reach * 0.5 + reach * (p / duty)
	else:
		var u := (p - duty) / (1.0 - duty)
		var m := reach * (1.0 - duty) / duty              # matching end velocity
		var u2 := u * u
		var u3 := u2 * u
		z = (2.0 * u3 - 3.0 * u2 + 1.0) * (reach * 0.5) + (u3 - 2.0 * u2 + u) * m \
			+ (-2.0 * u3 + 3.0 * u2) * (-reach * 0.5) + (u3 - u2) * m
		lift = pow(sin(PI * u), 2.0) * 0.085
		foot_pitch = -sin(TAU * u) * sin(PI * u) * 0.30   # toe down, then toe up
	var target := Vector3(side * _HIP_X, _ANKLE_Y + lift * _walk, z * _walk)
	target.z = lerpf(target.z, 0.0, sit)

	var hip := _pelvis.position + Vector3(side * _HIP_X, 0.0, 0.0)
	var d := target - hip
	var roll := atan2(d.x, -d.y)
	var down := sqrt(d.x * d.x + d.y * d.y)
	var dist := clampf(sqrt(down * down + d.z * d.z), 0.1, _THIGH + _SHANK - 0.0001)
	var aim := atan2(-d.z, down)
	var at_hip := acos(clampf((_THIGH * _THIGH + dist * dist - _SHANK * _SHANK) / (2.0 * _THIGH * dist), -1.0, 1.0))
	var bend := PI - acos(clampf((_THIGH * _THIGH + _SHANK * _SHANK - dist * dist) / (2.0 * _THIGH * _SHANK), -1.0, 1.0))
	var thigh_pitch := aim + at_hip

	_hips[i].basis = Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, thigh_pitch)
	_knees[i].rotation = Vector3(-bend, 0.0, 0.0)
	# Cancel the whole chain so the sole stays flat, then add the swing pitch.
	var chain := _hips[i].basis * _knees[i].basis
	_ankles[i].basis = chain.inverse() * Basis(Vector3.RIGHT, foot_pitch * _walk)


func _pose_arm(i: int, side: float, sit: float, idle: float) -> void:
	var p := fposmod(_phase + (0.0 if i == 0 else 0.5), 1.0)
	var v := clampf(absf(_speed) / 1.4, 0.0, 1.4)
	var swing := -cos(p * TAU) * 0.36 * v * _walk          # opposite to the same-side leg
	var drift := sin(_time * TAU * 0.17 + side) * 0.018 * idle

	var shoulder := Vector3(0.04 + swing + drift, 0.0, side * 0.055)
	var elbow := Vector3(0.20 + maxf(swing, 0.0) * 0.6 + 0.18 * v * _walk, 0.0, 0.0)
	var wrist := Vector3.ZERO
	# Seated: upper arms slightly forward, forearms resting along the thighs.
	var seat_shoulder := Vector3(0.14, 0.0, side * 0.035)
	var seat_elbow := Vector3(1.00, side * 0.17, 0.0)
	var seat_wrist := Vector3(0.20, 0.0, 0.0)
	# Carry: two-gripper front-chest carry pose (plus bend reach during pickup/setdown)
	var reach_dip := 0.0
	if _pickup_timer > 0.0:
		var u := 1.0 - (_pickup_timer / maxf(_pickup_dur, 0.01))
		reach_dip = sin(PI * clampf(u, 0.0, 1.0)) * 0.45
	var carry_shoulder := Vector3(0.55 - reach_dip, 0.0, -side * 0.14)
	var carry_elbow := Vector3(1.15 - reach_dip * 0.6, -side * 0.22, 0.0)
	var carry_wrist := Vector3(0.18, 0.0, 0.0)

	var base_s := shoulder.lerp(carry_shoulder, _carry_blend)
	var base_e := elbow.lerp(carry_elbow, _carry_blend)
	var base_w := wrist.lerp(carry_wrist, _carry_blend)
	if _pickup_timer > 0.0 and _carry_blend < 0.5:
		var pu := sin(PI * clampf(1.0 - (_pickup_timer / maxf(_pickup_dur, 0.01)), 0.0, 1.0))
		base_s = base_s.lerp(carry_shoulder, pu)
		base_e = base_e.lerp(carry_elbow, pu)
	_shoulders[i].rotation = base_s.lerp(seat_shoulder, sit)
	_elbows[i].rotation = base_e.lerp(seat_elbow, sit)
	_wrists[i].rotation = base_w.lerp(seat_wrist, sit)


# ---------------------------------------------------------------- construction

func _material(color: Color, roughness: float, specular: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic_specular = specular
	return m


func _pivot(parent: Node3D, pivot_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = pivot_name
	n.position = pos
	parent.add_child(n)
	return n


func _build() -> void:
	if _built:
		return
	_built = true
	_mat_shell = _material(Color(0.86, 0.855, 0.83), 0.38, 0.5)
	_mat_black = _material(Color(0.045, 0.047, 0.054), 0.56, 0.45)
	_mat_face = _material(Color(0.006, 0.007, 0.009), 0.07, 0.75)
	_mat_face.rim_enabled = true
	_mat_face.rim = 0.35
	_mat_face.rim_tint = 0.3
	_mat_band = _material(Color(0.55, 0.76, 0.95), 0.35, 0.5)
	_mat_band.emission_enabled = true
	_mat_band.emission = Color(0.45, 0.70, 1.0)
	_mat_band.emission_energy_multiplier = 0.25

	_pelvis = _pivot(self, "Pelvis", Vector3(0, _HIP_Y, 0))
	_spine = _pivot(_pelvis, "Spine", Vector3(0, _WAIST_Y - _HIP_Y, 0))
	_chest = _pivot(_spine, "Chest", Vector3.ZERO)
	_neck = _pivot(_spine, "Neck", Vector3(0, _NECK_Y - _WAIST_Y, 0))
	_head = _pivot(_neck, "Head", Vector3(0, _HEAD_Y - _NECK_Y, 0))

	_build_pelvis()
	_build_torso()
	_build_head()
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var tag := "L" if i == 0 else "R"
		_build_leg(side, tag)
		_build_arm(side, tag)


func _build_pelvis() -> void:
	var b := {}
	# Black hip block
	_loft(b, _mat_black, [[-0.050, 0.045, 0.045], [-0.020, 0.085, 0.070], [0.040, 0.110, 0.078],
			[0.095, 0.098, 0.070], [0.125, 0.080, 0.060]], 20, 2.6)
	for side: float in [-1.0, 1.0]:
		_disc(b, _mat_black, Vector3(side * _HIP_X, 0.0, 0.0), 0.060, 0.070, 16)
		_disc(b, _mat_face, Vector3(side * 0.130, 0.004, 0.0), 0.034, 0.012, 16)
	_loft(b, _mat_face, [[0.106, 0.095, 0.070], [0.114, 0.093, 0.069]], 20, 2.6)
	_commit(b, _pelvis, "PelvisMesh")


func _build_torso() -> void:
	# Heights below are absolute; the mesh is shifted into the spine's frame.
	var down := Transform3D(Basis.IDENTITY, Vector3(0, -_WAIST_Y, 0))
	var b := {}
	# Flexible waist: stacked black ribs
	_loft(b, _mat_black, [[1.000, 0.072, 0.058], [1.030, 0.088, 0.066], [1.050, 0.078, 0.060],
			[1.072, 0.090, 0.068], [1.094, 0.080, 0.062], [1.116, 0.094, 0.070],
			[1.138, 0.084, 0.064], [1.175, 0.100, 0.070]], 18, 2.4, down)
	# Chest shell: y, half width, half depth, z offset
	var chest := [[1.140, 0.094, 0.066, 0.000], [1.165, 0.112, 0.081, -0.002],
			[1.220, 0.126, 0.086, -0.003], [1.290, 0.150, 0.093, -0.001],
			[1.350, 0.168, 0.094, 0.002], [1.405, 0.170, 0.086, 0.006],
			[1.445, 0.150, 0.078, 0.006], [1.470, 0.112, 0.064, 0.008],
			[1.484, 0.070, 0.050, 0.008]]
	_loft(b, _mat_shell, chest, 34, 2.8, down)
	# Panel lines. Angles: -90 deg is dead ahead, +90 deg is the back.
	for side: float in [-1.0, 1.0]:
		var front := func(deg: float) -> float: return -90.0 + side * deg
		# collarbone line running down into the sternum
		_seam(b, _mat_black, chest, 2.8, [[front.call(58.0), 1.452], [front.call(36.0), 1.425],
				[front.call(14.0), 1.392], [front.call(5.0), 1.350], [front.call(4.0), 1.250],
				[front.call(9.0), 1.185], [front.call(22.0), 1.150]], 0.0028, down)
		# lower edge of the chest plate, sweeping up toward the ribs
		_seam(b, _mat_black, chest, 2.8, [[front.call(4.5), 1.278], [front.call(30.0), 1.268],
				[front.call(55.0), 1.292], [front.call(80.0), 1.340], [front.call(100.0), 1.385]],
				0.0026, down)
		# side vents
		for k in 3:
			var y := 1.205 + 0.020 * k
			_seam(b, _mat_black, chest, 2.8, [[front.call(62.0), y], [front.call(76.0), y + 0.007],
					[front.call(92.0), y + 0.012]], 0.0042, down)
	# Collar
	_loft(b, _mat_black, [[1.476, 0.060, 0.050, 0.006], [1.496, 0.054, 0.046, 0.006],
			[1.503, 0.044, 0.038, 0.006]], 20, 2.0, down)
	# Back spine panel
	_loft(b, _mat_black, [[1.205, 0.016, 0.010, 0.078], [1.240, 0.028, 0.014, 0.082],
			[1.360, 0.032, 0.014, 0.086], [1.400, 0.020, 0.008, 0.082]], 12, 3.5, down)
	for side: float in [-1.0, 1.0]:
		var back := func(deg: float) -> float: return 90.0 - side * deg
		_seam(b, _mat_black, chest, 2.8, [[back.call(52.0), 1.452], [back.call(24.0), 1.405],
				[back.call(20.0), 1.280], [back.call(34.0), 1.175]], 0.0028, down)
	# Small gloss sensor badge on the sternum
	_loft(b, _mat_face, [[1.320, 0.005, 0.003, -0.0915], [1.326, 0.008, 0.004, -0.0915],
			[1.338, 0.008, 0.004, -0.0915], [1.344, 0.005, 0.003, -0.0915]], 10, 3.0, down)
	# Back vertebrae
	for k in 4:
		var y := 1.224 + 0.042 * k
		_loft(b, _mat_face, [[y, 0.022, 0.005, 0.102], [y + 0.022, 0.022, 0.005, 0.102]], 8, 4.0, down)
	# Shoulder actuators and waist pistons
	for side: float in [-1.0, 1.0]:
		_disc(b, _mat_black, Vector3(side * 0.172, _SHOULDER_Y - _WAIST_Y, 0.0), 0.048, 0.050, 16)
		var low := Vector3(side * 0.052, 1.030 - _WAIST_Y, -0.064)
		var high := Vector3(side * 0.068, 1.166 - _WAIST_Y, -0.068)
		var mid := low.lerp(high, 0.55)
		_bone(b, _mat_black, low, mid, 0.013, 0.013)
		_bone(b, _mat_face, mid, high, 0.0075, 0.0075)
	_commit(b, _chest, "TorsoMesh")


func _build_head() -> void:
	var n := {}
	var nd := Transform3D(Basis.IDENTITY, Vector3(0, -_NECK_Y, 0))
	_loft(n, _mat_black, [[1.480, 0.038, 0.038, 0.006], [1.500, 0.034, 0.034, 0.006],
			[1.545, 0.033, 0.033, 0.004], [1.570, 0.036, 0.036, 0.002]], 14, 2.0, nd)
	_head_meshes.append(_commit(n, _neck, "NeckMesh"))

	var b := {}
	var hd := Transform3D(Basis.IDENTITY, Vector3(0, -_HEAD_Y, 0))
	# Smooth head with no facial features. The front is the gloss faceplate, the
	# rear is a matte skull, split by a raised trim line. Top of head = 1.73 m.
	var skull := [[1.522, 0.026, 0.034, -0.018], [1.532, 0.045, 0.060, -0.014],
			[1.552, 0.060, 0.078, -0.010], [1.578, 0.070, 0.089, -0.006],
			[1.608, 0.077, 0.096, -0.003], [1.640, 0.079, 0.099, 0.000],
			[1.670, 0.076, 0.096, 0.002], [1.696, 0.066, 0.084, 0.004],
			[1.715, 0.050, 0.064, 0.005], [1.726, 0.030, 0.040, 0.005],
			[1.734, 0.010, 0.014, 0.005]]
	_loft(b, _mat_face, skull, 36, 2.3, hd, func(a: float, _y: float) -> Material:
			return _mat_black if sin(a) > 0.30 else _mat_face)
	for side: float in [-1.0, 1.0]:
		var edge := 90.0 - side * 73.0        # just ahead of the material split
		_seam(b, _mat_black, skull, 2.3, [[edge, 1.540], [edge, 1.578], [edge, 1.640],
				[edge, 1.696], [90.0 - side * 66.0, 1.718]], 0.0050, hd)
		_disc(b, _mat_black, Vector3(side * 0.077, 1.625 - _HEAD_Y, 0.014), 0.030, 0.014, 18)
		_disc(b, _mat_face, Vector3(side * 0.0845, 1.625 - _HEAD_Y, 0.014), 0.017, 0.005, 14)
	_head_meshes.append(_commit(b, _head, "HeadMesh"))


func _build_leg(side: float, tag: String) -> void:
	var hip := _pivot(_pelvis, "Hip" + tag, Vector3(side * _HIP_X, 0, 0))
	var knee := _pivot(hip, "Knee" + tag, Vector3(0, -_THIGH, 0))
	var ankle := _pivot(knee, "Ankle" + tag, Vector3(0, -_SHANK, 0))
	_hips.append(hip)
	_knees.append(knee)
	_ankles.append(ankle)

	var t := {}
	_ball(t, _mat_black, Vector3.ZERO, 0.054, 14, 6)
	_loft(t, _mat_shell, [[-0.375, 0.044, 0.046, 0.000], [-0.350, 0.051, 0.054, -0.002],
			[-0.260, 0.060, 0.065, -0.005], [-0.150, 0.070, 0.074, -0.004],
			[-0.070, 0.073, 0.075, 0.000], [-0.030, 0.064, 0.066, 0.000],
			[-0.012, 0.048, 0.050, 0.000]], 22, 2.4)
	_loft(t, _mat_black, [[-0.425, 0.036, 0.038], [-0.365, 0.041, 0.043]], 14, 2.0)
	var thigh := [[-0.375, 0.044, 0.046, 0.000], [-0.350, 0.051, 0.054, -0.002],
			[-0.260, 0.060, 0.065, -0.005], [-0.150, 0.070, 0.074, -0.004],
			[-0.070, 0.073, 0.075, 0.000], [-0.030, 0.064, 0.066, 0.000]]
	var outer := 0.0 if side > 0.0 else 180.0
	_seam(t, _mat_black, thigh, 2.4, [[outer, -0.060], [outer - side * 14.0, -0.150],
			[outer - side * 14.0, -0.270], [outer, -0.358]], 0.0038)
	_seam(t, _mat_black, thigh, 2.4, [[-90.0 - side * 38.0, -0.055], [-90.0 - side * 12.0, -0.105],
			[-90.0 + side * 34.0, -0.130]], 0.0026)
	_commit(t, hip, "ThighMesh" + tag)

	var s := {}
	_disc(s, _mat_black, Vector3.ZERO, 0.045, 0.096, 16)
	_loft(s, _mat_black, [[-0.035, 0.024, 0.014, -0.040], [-0.005, 0.030, 0.018, -0.042],
			[0.030, 0.022, 0.012, -0.038]], 10, 3.0)   # knee guard
	_loft(s, _mat_black, [[-0.385, 0.027, 0.030, 0.004], [-0.330, 0.031, 0.035, 0.006],
			[-0.210, 0.044, 0.052, 0.008], [-0.110, 0.051, 0.058, 0.006],
			[-0.050, 0.046, 0.050, 0.002], [-0.020, 0.034, 0.036, 0.000]], 18, 2.3)
	# Gloss motor caps on the knee, a shin blade and two calf actuator rods
	for cap: float in [-1.0, 1.0]:
		_disc(s, _mat_face, Vector3(cap * 0.049, 0.0, 0.0), 0.028, 0.008, 16)
		_bone(s, _mat_black, Vector3(cap * 0.024, -0.055, 0.048), Vector3(cap * 0.019, -0.210, 0.064), 0.010, 0.010)
		_bone(s, _mat_face, Vector3(cap * 0.019, -0.210, 0.064), Vector3(cap * 0.014, -0.372, 0.034), 0.0058, 0.0058)
	_loft(s, _mat_face, [[-0.340, 0.008, 0.004, -0.026], [-0.200, 0.019, 0.007, -0.042],
			[-0.095, 0.025, 0.008, -0.049], [-0.062, 0.016, 0.005, -0.045]], 12, 3.0)
	_commit(s, knee, "ShankMesh" + tag)

	var f := {}
	_disc(f, _mat_black, Vector3.ZERO, 0.030, 0.076, 14)
	# Flat sole at exactly ankle height below the pivot; toe toward -Z.
	_loft(f, _mat_black, [[-0.080, 0.050, 0.118, -0.048], [-0.068, 0.054, 0.124, -0.048],
			[-0.048, 0.050, 0.115, -0.044], [-0.030, 0.040, 0.072, -0.018],
			[-0.010, 0.028, 0.034, 0.000]], 20, 3.2)
	# Toe split line and ankle motor caps
	_loft(f, _mat_black, [[-0.073, 0.0545, 0.004, -0.118], [-0.050, 0.0525, 0.004, -0.118]], 16, 6.0)
	for cap: float in [-1.0, 1.0]:
		_disc(f, _mat_black, Vector3(cap * 0.039, 0.0, 0.0), 0.018, 0.006, 12)
	_commit(f, ankle, "FootMesh" + tag)


func _build_arm(side: float, tag: String) -> void:
	var shoulder := _pivot(_spine, "Shoulder" + tag, Vector3(side * _SHOULDER_X, _SHOULDER_Y - _WAIST_Y, 0))
	var elbow := _pivot(shoulder, "Elbow" + tag, Vector3(0, -_UPPER_ARM, 0))
	var wrist := _pivot(elbow, "Wrist" + tag, Vector3(0, -_FOREARM, 0))
	_shoulders.append(shoulder)
	_elbows.append(elbow)
	_wrists.append(wrist)

	var u := {}
	_ball(u, _mat_black, Vector3.ZERO, 0.043, 14, 6)
	# Shoulder cap and upper arm shell
	_loft(u, _mat_shell, [[-0.052, 0.044, 0.051], [-0.015, 0.051, 0.058], [0.020, 0.046, 0.052],
			[0.042, 0.030, 0.035], [0.050, 0.010, 0.012]], 20, 2.3,
			Transform3D(Basis.IDENTITY, Vector3(side * 0.006, 0, 0)))
	_loft(u, _mat_shell, [[-0.238, 0.031, 0.034], [-0.215, 0.037, 0.040], [-0.130, 0.042, 0.046],
			[-0.070, 0.043, 0.047], [-0.052, 0.036, 0.040]], 20, 2.4)
	_loft(u, _mat_black, [[-0.278, 0.025, 0.027], [-0.232, 0.028, 0.030]], 12, 2.0)
	_disc(u, _mat_black, Vector3(side * 0.055, -0.010, 0.0), 0.023, 0.008, 16)
	var arm := [[-0.215, 0.037, 0.040], [-0.130, 0.042, 0.046], [-0.070, 0.043, 0.047]]
	var out := 0.0 if side > 0.0 else 180.0
	_seam(u, _mat_black, arm, 2.4, [[out, -0.078], [out, -0.140], [out, -0.208]], 0.0055)
	_commit(u, shoulder, "UpperArmMesh" + tag)

	var f := {}
	_disc(f, _mat_black, Vector3.ZERO, 0.032, 0.066, 16)
	_loft(f, _mat_black, [[-0.250, 0.022, 0.026], [-0.215, 0.026, 0.031], [-0.120, 0.035, 0.040],
			[-0.060, 0.037, 0.041], [-0.022, 0.028, 0.030]], 18, 2.4)
	# Pale-blue forearm band
	_loft(f, _mat_band, [[-0.178, 0.0316, 0.0364], [-0.162, 0.0332, 0.0382]], 18, 2.4)
	for cap: float in [-1.0, 1.0]:
		_disc(f, _mat_face, Vector3(cap * 0.034, 0.0, 0.0), 0.019, 0.007, 14)
	# Gloss wrist collar
	_loft(f, _mat_face, [[-0.252, 0.0235, 0.0275], [-0.236, 0.0250, 0.0295]], 16, 2.4)
	_commit(f, elbow, "ForearmMesh" + tag)

	_build_hand(side, tag, wrist)


func _build_hand(side: float, tag: String, wrist: Node3D) -> void:
	# Palms face the thighs: thin along X, finger row along Z, thumb toward -Z.
	var h := {}
	_ball(h, _mat_black, Vector3.ZERO, 0.023, 10, 4)
	_loft(h, _mat_black, [[-0.092, 0.013, 0.038], [-0.070, 0.017, 0.042], [-0.030, 0.018, 0.034],
			[-0.010, 0.015, 0.022]], 12, 3.2)
	var inward := -side
	var lengths := [0.036, 0.042, 0.040, 0.032]
	for k in 4:
		var z := -0.030 + 0.020 * k
		var root := Vector3(0.0, -0.088, z)
		var mid: Vector3 = root + Vector3(inward * 0.007, -float(lengths[k]), 0.0)
		var tip: Vector3 = mid + Vector3(inward * 0.015, -float(lengths[k]) * 0.72, 0.0)
		_bone(h, _mat_black, root, mid, 0.0095, 0.0085)
		_bone(h, _mat_black, mid, tip, 0.0085, 0.0065)
		_disc(h, _mat_black, mid, 0.0098, 0.014, 6)
	var t0 := Vector3(inward * 0.008, -0.035, -0.030)
	var t1 := t0 + Vector3(inward * 0.008, -0.034, -0.022)
	var t2 := t1 + Vector3(inward * 0.008, -0.032, -0.004)
	_bone(h, _mat_black, t0, t1, 0.012, 0.0105)
	_bone(h, _mat_black, t1, t2, 0.010, 0.0075)
	# Plate on the back of the hand
	_loft(h, _mat_black, [[-0.080, 0.003, 0.026], [-0.060, 0.004, 0.031], [-0.032, 0.003, 0.022]], 10, 3.5,
			Transform3D(Basis.IDENTITY, Vector3(side * 0.0165, 0, 0)))
	_commit(h, wrist, "HandMesh" + tag)


# ---------------------------------------------------------------- mesh helpers
# A "builder" is a Dictionary: material -> [vertices, normals, indices].

func _surface(b: Dictionary, mat: Material) -> Array:
	if not b.has(mat):
		b[mat] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
	return b[mat]


## Skins a stack of superellipse cross-sections, ordered bottom to top.
## ring = [y, half_width_x, half_depth_z, z_offset (optional)]
func _loft(b: Dictionary, mat: Material, rings: Array, sides: int, power: float,
		xform := Transform3D.IDENTITY, pick := Callable()) -> void:
	var pts: Array[PackedVector3Array] = []
	var centres: Array[Vector3] = []
	for r in rings:
		var zo: float = r[3] if r.size() > 3 else 0.0
		var ring := PackedVector3Array()
		for j in sides:
			var a := TAU * j / sides
			var c := cos(a)
			var s := sin(a)
			ring.append(Vector3(signf(c) * pow(absf(c), 2.0 / power) * r[1], r[0],
					signf(s) * pow(absf(s), 2.0 / power) * r[2] + zo))
		pts.append(ring)
		centres.append(Vector3(0, r[0], zo))

	var surf := _surface(b, mat)
	var verts: PackedVector3Array = surf[0]
	var norms: PackedVector3Array = surf[1]
	var idx: PackedInt32Array = surf[2]
	var last := rings.size() - 1

	var base := verts.size()
	for i in rings.size():
		for j in sides:
			var around := pts[i][(j + 1) % sides] - pts[i][(j + sides - 1) % sides]
			var along := pts[mini(i + 1, last)][j] - pts[maxi(i - 1, 0)][j]
			var n := along.cross(around).normalized()
			if n.dot(pts[i][j] - centres[i]) < 0.0:
				n = -n
			verts.append(xform * pts[i][j])
			norms.append((xform.basis * n).normalized())
	for i in last:
		for j in sides:
			var a0 := base + i * sides + j
			var b0 := base + i * sides + (j + 1) % sides
			var c0 := a0 + sides
			var d0 := b0 + sides
			var quad := [a0, b0, c0, b0, d0, c0]
			var other: Material = mat
			if pick.is_valid():
				other = pick.call(TAU * (j + 0.5) / sides, pts[i][j].y)
			if other == mat:
				idx.append_array(PackedInt32Array(quad))
			else:
				# Same vertices and normals, copied into the other material.
				var o := _surface(b, other)
				var ov: PackedVector3Array = o[0]
				var on: PackedVector3Array = o[1]
				var oi: PackedInt32Array = o[2]
				for q in quad:
					oi.append(ov.size())
					ov.append(verts[q])
					on.append(norms[q])
				o[0] = ov
				o[1] = on
				o[2] = oi

	# Flat end caps
	for cap in [0, last]:
		var up := 1.0 if cap == last else -1.0
		var start := verts.size()
		for j in sides:
			verts.append(xform * pts[cap][j])
			norms.append((xform.basis * Vector3(0, up, 0)).normalized())
		for j in range(1, sides - 1):
			if cap == last:
				idx.append_array(PackedInt32Array([start, start + j, start + j + 1]))
			else:
				idx.append_array(PackedInt32Array([start, start + j + 1, start + j]))

	surf[0] = verts
	surf[1] = norms
	surf[2] = idx


## Point on the ideal surface described by a ring table, at angle a and height y.
func _shell_point(rings: Array, power: float, a: float, y: float) -> Vector3:
	var k := 0
	while k < rings.size() - 2 and y > rings[k + 1][0]:
		k += 1
	var lo: Array = rings[k]
	var hi: Array = rings[k + 1]
	var t := clampf((y - lo[0]) / (hi[0] - lo[0]), 0.0, 1.0)
	var rx := lerpf(lo[1], hi[1], t)
	var rz := lerpf(lo[2], hi[2], t)
	var zo := lerpf(lo[3] if lo.size() > 3 else 0.0, hi[3] if hi.size() > 3 else 0.0, t)
	var c := cos(a)
	var s := sin(a)
	return Vector3(signf(c) * pow(absf(c), 2.0 / power) * rx, y,
			signf(s) * pow(absf(s), 2.0 / power) * rz + zo)


## Thin ribbon lying just proud of a shell, used for panel lines and inlays.
## path = [[angle_degrees, y], ...]
func _seam(b: Dictionary, mat: Material, rings: Array, power: float, path: Array, width: float,
		xform := Transform3D.IDENTITY) -> void:
	# Subdivide so the ribbon follows the curve of the shell.
	var samples: Array[Vector2] = []
	for k in path.size() - 1:
		var from := Vector2(deg_to_rad(path[k][0]), path[k][1])
		var to := Vector2(deg_to_rad(path[k + 1][0]), path[k + 1][1])
		var steps := maxi(1, ceili(maxf(absf(to.x - from.x) / 0.17, absf(to.y - from.y) / 0.03)))
		for i in steps:
			samples.append(from.lerp(to, float(i) / steps))
	samples.append(Vector2(deg_to_rad(path[-1][0]), path[-1][1]))

	var centre := PackedVector3Array()
	var normals := PackedVector3Array()
	for q in samples:
		var p := _shell_point(rings, power, q.x, q.y)
		var du := _shell_point(rings, power, q.x + 0.02, q.y) - _shell_point(rings, power, q.x - 0.02, q.y)
		var dv := _shell_point(rings, power, q.x, q.y + 0.004) - _shell_point(rings, power, q.x, q.y - 0.004)
		var n := dv.cross(du).normalized()
		var radial := Vector3(cos(q.x), 0.0, sin(q.x))
		if n.dot(radial) < 0.0:
			n = -n
		centre.append(p + n * 0.0016)
		normals.append(n)

	var surf := _surface(b, mat)
	var verts: PackedVector3Array = surf[0]
	var norms: PackedVector3Array = surf[1]
	var idx: PackedInt32Array = surf[2]
	var base := verts.size()
	var last := centre.size() - 1
	for i in centre.size():
		var along := centre[mini(i + 1, last)] - centre[maxi(i - 1, 0)]
		var across := normals[i].cross(along).normalized() * width * 0.5
		for edge in [-1.0, 1.0]:
			verts.append(xform * (centre[i] + across * edge))
			norms.append((xform.basis * normals[i]).normalized())
	for i in last:
		var v0 := base + i * 2
		for tri in [[v0, v0 + 1, v0 + 2], [v0 + 1, v0 + 3, v0 + 2]]:
			# Godot front faces wind clockwise seen from outside.
			var face := (verts[tri[1]] - verts[tri[0]]).cross(verts[tri[2]] - verts[tri[0]])
			if face.dot(norms[tri[0]]) > 0.0:
				tri = [tri[0], tri[2], tri[1]]
			idx.append_array(PackedInt32Array(tri))
	surf[0] = verts
	surf[1] = norms
	surf[2] = idx


## Rounded actuator drum with its axis along X.
func _disc(b: Dictionary, mat: Material, centre: Vector3, radius: float, width: float, sides: int) -> void:
	var w := width * 0.5
	var xf := Transform3D(Basis(Vector3.BACK, PI * 0.5), centre)
	_loft(b, mat, [[-w, radius * 0.72, radius * 0.72], [-w * 0.78, radius, radius],
			[w * 0.78, radius, radius], [w, radius * 0.72, radius * 0.72]], sides, 2.0, xf)


func _ball(b: Dictionary, mat: Material, centre: Vector3, radius: float, sides: int, stacks: int) -> void:
	var rings: Array = []
	for i in stacks + 1:
		var a := lerpf(-1.35, 1.35, float(i) / stacks)
		rings.append([sin(a) * radius, cos(a) * radius, cos(a) * radius])
	_loft(b, mat, rings, sides, 2.0, Transform3D(Basis.IDENTITY, centre))


## Tapered finger segment from one point to another.
func _bone(b: Dictionary, mat: Material, from: Vector3, to: Vector3, r0: float, r1: float) -> void:
	var y := (to - from).normalized()
	var x := y.cross(Vector3.BACK).normalized()
	var z := x.cross(y)
	var length := from.distance_to(to)
	_loft(b, mat, [[-0.002, r0, r0], [length, r1, r1]], 6, 2.0, Transform3D(Basis(x, y, z), from))


func _commit(b: Dictionary, parent: Node3D, mesh_name: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for mat in b:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b[mat][0]
		arrays[Mesh.ARRAY_NORMAL] = b[mat][1]
		arrays[Mesh.ARRAY_INDEX] = b[mat][2]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var inst := MeshInstance3D.new()
	inst.name = mesh_name
	inst.mesh = mesh
	parent.add_child(inst)
	return inst
