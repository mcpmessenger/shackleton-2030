class_name Astronaut
extends Node3D
## One suited crew figure. Forward is -Z, metres, origin at floor / seat anchor.

signal pose_changed(pose_name: String)

const SuitMesh := preload("suit_mesh.gd")
const B := SuitMesh.Bone

const POSES: Array[String] = ["seated_orion", "seated_hls", "float", "stand"]
const SEAT_PAN_Y := 0.55
const SEATED_HIP_Y := 0.63
const LOOK_YAW_MAX := deg_to_rad(60.0)
const LOOK_PITCH_MAX := deg_to_rad(25.0)
const LOOK_RATE := 5.0
const BREATH_PERIOD := 4.0

# Gait
const LUNAR_G := 1.62
const WALK_MIN := 0.05        # m/s; slower than this counts as standing
const MAX_SPEED := 2.5        # m/s; set_locomotion clamps to this
const BLEND_TIME := 0.28     # idle -> walk
const SETTLE_TIME := 0.35    # walk -> idle
const FOOT_X := 0.125         # stand ankle offset from the centre line
const CROUCH := 0.11          # hip drop that gives the soft lunar knee
const BOB := 0.022
const SWING_LIFT := 0.13
const TOE := Vector3(0, -0.10, -0.19)   # sole corners relative to the ankle
const HEEL := Vector3(0, -0.10, 0.10)

# Visor reflection: visual layers 11-20 are reserved for astronauts
const VISOR_LAYER_FIRST := 11
const VISOR_LAYER_COUNT := 10

@export var accent_color: Color = Color(0.62, 0.20, 0.17):
	set(value):
		accent_color = value
		if _accent_mat:
			_accent_mat.albedo_color = value
@export_enum("seated_orion", "seated_hls", "float", "stand") var initial_pose: String = "stand"
## Visor-centre height above the root in both seated poses.
@export var seated_eye_height: float = 1.16
## Height of the boot soles above the root in the seated poses.
@export var foot_plate_height: float = 0.09
@export var idle_enabled: bool = true
@export_group("Visor reflection")
@export var visor_reflections: bool = true:
	set(value):
		visor_reflections = value
		if _probe:
			_probe.visible = value
## Refresh requests per second for the visor probe. 0 = redraw all of it every
## frame (expensive; stays black on the Compatibility renderer).
@export_range(0.0, 60.0) var visor_update_hz: float = 2.0
## How far the visor can see.
@export var visor_range: float = 24.0

static var _suit_mat: StandardMaterial3D
static var _visor_mat: ShaderMaterial
static var _fabric_mat: StandardMaterial3D
static var _rubber_mat: StandardMaterial3D
static var _next_layer := 0

var _accent_mat: StandardMaterial3D
var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _harness: MeshInstance3D
var _pose := ""
var _chest_pos := Vector3.ZERO
var _chest_rot := Basis.IDENTITY
var _head_neutral := Basis.IDENTITY
var _has_target := false
var _target := Vector3.ZERO
var _look := Vector2.ZERO  # current yaw, pitch
var _time := 0.0
var _phase := 0.0

var _probe: ReflectionProbe
var _probe_wait := 0.0
var _probe_nudge := 1.0
var probe_refresh_count := 0

var _speed := 0.0            # commanded ground speed
var _suspended := false      # set_pose wins until locomotion resumes
var _walk := 0.0             # 0 = standing, 1 = walking
var _gait_v := 0.0           # speed that shapes the stride
var _cycle := 0.0            # gait cycles; left foot strikes at whole numbers
var _feet: Array[Dictionary] = []
var _last_yaw := 0.0
var _lean := 0.0
var _body_pitch := 0.0


func _ready() -> void:
	_build_nodes()
	_phase = randf() * 100.0
	if _pose == "":
		_pose = initial_pose if POSES.has(initial_pose) else "stand"
	_apply_pose(_pose)


func _notification(what: int) -> void:
	# Re-entering the tree (e.g. moved between vehicles): apply any pose set meanwhile.
	if what == NOTIFICATION_POST_ENTER_TREE and is_node_ready():
		_apply_pose(_pose)


# ------------------------------------------------------------ public interface

func set_body_pitch(rad: float) -> void:
	_body_pitch = clampf(rad, -1.45, 1.45)
	if _skeleton:
		_skeleton.rotation.x = _body_pitch


func set_pose(name: String) -> void:
	if not POSES.has(name):
		push_warning("Astronaut: unknown pose '%s'" % name)
		return
	# A manual pose overrides the gait until the next set_locomotion(speed > 0).
	var was_walking := _walk > 0.0
	_suspended = true
	_walk = 0.0
	_speed = 0.0
	if name == get_pose():
		if was_walking and is_inside_tree():
			_apply_pose(name)
		return
	_pose = name
	# Bones are only posed inside the tree: Godot 4.8 can leave a detached
	# skeleton's global poses stale. Otherwise _ready/_notification applies it.
	if is_inside_tree() and is_node_ready():
		_apply_pose(name)
	pose_changed.emit(name)


## Ground speed in m/s. Call whenever it changes (every frame is fine) and move
## the root forward (-Z) at that speed; _process animates the legs to match.
## A speed above zero from any other pose switches to "stand" first.
func set_locomotion(speed_mps: float) -> void:
	_speed = clampf(speed_mps, 0.0, MAX_SPEED)
	if _speed > WALK_MIN:
		_suspended = false


## Length of one full gait cycle (two steps) at a given speed.
static func stride_length(speed_mps: float) -> float:
	return minf(0.6 + 1.2 * speed_mps, 2.6)


## Fraction of the cycle each foot spends on the ground. Under 0.5 means flight.
static func stance_fraction(speed_mps: float) -> float:
	return lerpf(0.62, 0.30, smoothstep(0.2, 1.0, speed_mps))


func get_pose() -> String:
	return _pose if _pose != "" else initial_pose


func set_look_target(pos: Vector3) -> void:
	_target = pos
	_has_target = true


func clear_look_target() -> void:
	_has_target = false


func set_accent(color: Color) -> void:
	accent_color = color


# ------------------------------------------------------------ construction

func _build_nodes() -> void:
	if _skeleton:
		return
	var shared := SuitMesh.get_shared()
	if not _suit_mat:
		_suit_mat = StandardMaterial3D.new()
		_suit_mat.vertex_color_use_as_albedo = true
		_suit_mat.vertex_color_is_srgb = true
		_suit_mat.roughness = 0.82
		_visor_mat = ShaderMaterial.new()
		_visor_mat.shader = preload("visor.gdshader")
		_fabric_mat = _vertex_mat(0.97)
		_rubber_mat = _vertex_mat(0.62)
	_accent_mat = StandardMaterial3D.new()
	_accent_mat.albedo_color = accent_color
	_accent_mat.roughness = 0.75

	_skeleton = Skeleton3D.new()
	_skeleton.name = "Skeleton"
	add_child(_skeleton)
	for i in SuitMesh.BONE_NAMES.size():
		_skeleton.add_bone(SuitMesh.BONE_NAMES[i])
		if SuitMesh.PARENTS[i] >= 0:
			_skeleton.set_bone_parent(i, SuitMesh.PARENTS[i])
		var rest := Transform3D(Basis.IDENTITY, SuitMesh.rest_local(i))
		_skeleton.set_bone_rest(i, rest)
		_skeleton.set_bone_pose_position(i, rest.origin)

	_body = _add_mesh("Body", shared.body, shared.skin)
	_body.set_surface_override_material(SuitMesh.SUIT, _suit_mat)
	_body.set_surface_override_material(SuitMesh.VISOR, _visor_mat)
	_body.set_surface_override_material(SuitMesh.ACCENT, _accent_mat)
	_body.set_surface_override_material(SuitMesh.FABRIC, _fabric_mat)
	_body.set_surface_override_material(SuitMesh.RUBBER, _rubber_mat)
	_harness = _add_mesh("Harness", shared.harness, shared.skin)
	_harness.set_surface_override_material(0, _suit_mat)
	_build_probe()


## The visor mirrors this probe, which rides on the figure's head. Each figure
## takes its own visual layer, so its probe skips itself (not the other crew)
## and lights nothing else in the scene.
func _build_probe() -> void:
	var layer := 1 << (VISOR_LAYER_FIRST - 1 + _next_layer % VISOR_LAYER_COUNT)
	_next_layer += 1
	_body.layers = layer
	_harness.layers = layer
	_probe = ReflectionProbe.new()
	_probe.name = "VisorProbe"
	_probe.position = Vector3(0, 1.67, 0)
	_probe.size = Vector3(16.0, 16.0, 16.0)
	_probe.blend_distance = 0.0
	_probe.max_distance = visor_range
	_probe.cull_mask = 0xFFFFF & ~(layer | (1 << 7) | (1 << 3))
	_probe.reflection_mask = layer
	_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS if visor_update_hz <= 0.0 else ReflectionProbe.UPDATE_ONCE
	_probe.visible = visor_reflections
	add_child(_probe)


static func _vertex_mat(roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = roughness
	return m


func _add_mesh(node_name: String, mesh: Mesh, skin: Skin) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.skin = skin
	_skeleton.add_child(mi)
	mi.skeleton = NodePath("..")
	return mi


# ------------------------------------------------------------ posing

func _apply_pose(name: String) -> void:
	_pose = name
	_walk = 0.0
	_lean = 0.0
	var seated := name.begins_with("seated")
	var hips := Vector3(0, SuitMesh.HIP_Y, 0)
	var recline := 0.0          # degrees, positive leans the torso back (+Z)
	var compress := 0.0
	var wrist := Vector3.ZERO   # +x side, mirrored
	var elbow_pole := Vector3(0.5, -0.3, 1.0)
	var ankle := Vector3.ZERO
	var knee_pole := Vector3(0, 0, -1)
	var boot_pitch := 0.0       # negative points the toes down
	var hand_rot := Vector3.ZERO
	var fingers := Vector3.ZERO  # non-zero: palms down, fingers this way

	match name:
		"seated_orion", "seated_hls":
			var orion := name == "seated_orion"
			recline = 18.0 if orion else 8.0
			hips = Vector3(0, SEATED_HIP_Y, 0.06 if orion else 0.05)
			compress = SuitMesh.WAIST + SEATED_HIP_Y + SuitMesh.HEAD_Y * cos(deg_to_rad(recline)) - seated_eye_height
			wrist = Vector3(0.135, 0.765, -0.30) if orion else Vector3(0.15, 0.90, -0.40)
			elbow_pole = Vector3(0.12, -1.0, 0.5)
			ankle = Vector3(0.135, foot_plate_height + SuitMesh.ANKLE, -0.39)
			knee_pole = Vector3(0, 1, -0.4)
			fingers = Vector3(0, -0.45, -1) if orion else Vector3(0, -0.12, -1)
		"float":
			recline = -4.0
			wrist = Vector3(0.36, 0.95, -0.14)
			ankle = Vector3(0.135, 0.20, 0.11)
			boot_pitch = -38.0
			hand_rot = Vector3(14, 0, 0)
		"stand":
			wrist = Vector3(0.335, 0.895, -0.025)
			ankle = Vector3(0.125, SuitMesh.ANKLE, 0.0)

	_chest_pos = Vector3(0, SuitMesh.WAIST - compress, 0)
	_chest_rot = Basis(Vector3.RIGHT, deg_to_rad(recline))
	_head_neutral = _chest_rot.inverse()  # helmet stays level
	if name == "float":
		_head_neutral = _head_neutral * Basis(Vector3.RIGHT, deg_to_rad(-6.0))

	_skeleton.set_bone_pose_position(B.HIPS, hips)
	_skeleton.set_bone_pose_position(B.CHEST, _chest_pos)
	_set_rot(B.CHEST, _chest_rot)

	var chest_origin := hips + _chest_pos
	for s in [-1.0, 1.0]:
		var up: int = B.UPARM_L if s < 0 else B.UPARM_R
		var mirror := Vector3(s, 1, 1)
		var shoulder := chest_origin + _chest_rot * (SuitMesh.SHOULDER * mirror)
		var arm := _two_bone(shoulder, wrist * mirror, SuitMesh.UPARM, SuitMesh.FOREARM, elbow_pole * mirror)
		_set_rot(up, _chest_rot.inverse() * arm[0])
		_set_rot(up + 1, arm[0].inverse() * arm[1])
		if fingers == Vector3.ZERO:
			_set_rot(up + 2, _euler_deg(hand_rot))
		else:
			var y := -fingers.normalized()
			var x: Vector3 = (Vector3.UP - y * y.y).normalized() * s  # palm faces -s*x: down
			_set_rot(up + 2, arm[1].inverse() * Basis(x, y, x.cross(y)))

		var th: int = B.THIGH_L if s < 0 else B.THIGH_R
		var hip := hips + Vector3(SuitMesh.HIP_X * s, 0, 0)
		var leg := _two_bone(hip, ankle * mirror, SuitMesh.THIGH, SuitMesh.SHIN, knee_pole)
		_set_rot(th, leg[0])
		_set_rot(th + 1, leg[0].inverse() * leg[1])
		# boot orientation is set in figure space so soles stay true
		var foot := Basis(Vector3.RIGHT, deg_to_rad(boot_pitch))
		_set_rot(th + 2, leg[1].inverse() * foot)

	_harness.visible = seated
	_skeleton.transform = Transform3D.IDENTITY
	_apply_head()
	_apply_idle()
	_refresh_skeleton()
	_update_anchors()


## Godot 4.8 can keep stale global bone poses for a skeleton posed outside the
## tree, so recompute them explicitly after every pose change.
func _refresh_skeleton() -> void:
	_skeleton.force_update_all_bone_transforms()


func _euler_deg(deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))


func _set_rot(bone: int, basis: Basis) -> void:
	_skeleton.set_bone_pose_rotation(bone, basis.orthonormalized().get_rotation_quaternion())


## Figure-space bases for a two-segment limb (segments point along -Y).
func _two_bone(root: Vector3, target: Vector3, a: float, b: float, pole: Vector3) -> Array[Basis]:
	var to := target - root
	var dist := clampf(to.length(), absf(a - b) + 0.001, a + b - 0.00001)
	var dir := to.normalized()
	var bend := (pole - dir * pole.dot(dir)).normalized()
	var cos_a := clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0)
	var mid := root + dir * (a * cos_a) + bend * (a * sqrt(1.0 - cos_a * cos_a))
	var tip := root + dir * dist
	var normal := dir.cross(bend).normalized()  # hinge axis
	if normal.x < 0.0:
		normal = -normal
	return [_limb_basis((mid - root).normalized(), normal), _limb_basis((tip - mid).normalized(), normal)]


func _limb_basis(seg: Vector3, hinge: Vector3) -> Basis:
	var y := -seg
	var x := (hinge - y * hinge.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


# ------------------------------------------------------------ motion

func _process(delta: float) -> void:
	_time += delta
	_update_gait(delta)
	_update_look(delta)
	if idle_enabled or _walk > 0.0:
		_apply_idle()
	_apply_head()
	_update_anchors()
	_update_probe(delta)


func _update_probe(delta: float) -> void:
	var eye: Node3D = get_node_or_null("EyePoint")
	if not _probe or not visor_reflections or not eye or not is_visible_in_tree():
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp else null
	if cam != null:
		var dist := cam.global_position.distance_to(global_position)
		if dist > 18.0:
			return
		if dist > 2.5:
			var to_me := (global_position + Vector3(0.0, 1.4, 0.0) - cam.global_position).normalized()
			if (-cam.global_basis.z).dot(to_me) < 0.0:
				return
	var head := eye.position + Vector3(0, 0, SuitMesh.VISOR_R)
	if visor_update_hz <= 0.0:
		_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
		_probe.position = head
		return
	# Throttled: a once-mode probe redraws when its transform changes, so move it
	# (by a hair, if he is still) once per interval.
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe_wait -= delta
	if _probe_wait <= 0.0:
		_probe_wait = 1.0 / visor_update_hz
		_probe_nudge = -_probe_nudge
		_probe.position = head + Vector3(0, 0.02 * _probe_nudge, 0)
		probe_refresh_count += 1


# ------------------------------------------------------------ gait

func _yaw() -> float:
	if not is_inside_tree():
		return 0.0
	var f := -global_transform.basis.z
	return atan2(-f.x, -f.z)


func _start_gait() -> void:
	if _pose != "stand":
		_apply_pose("stand")
		pose_changed.emit("stand")
	_gait_v = _speed
	var duty := stance_fraction(_speed)
	_cycle = duty * 0.5   # left foot mid-stance under the hip, right mid-swing
	var back := duty * stride_length(_speed) * 0.5
	_feet = [
		{"x": -1.0, "p": Vector2(-FOOT_X, 0), "stance": true, "from": Vector2.ZERO, "err": Vector2.ZERO, "yaw": 0.0, "from_yaw": 0.0},
		{"x": 1.0, "p": Vector2(FOOT_X, 0), "stance": false, "from": Vector2(FOOT_X, back), "err": Vector2.ZERO, "yaw": 0.0, "from_yaw": 0.0}]
	_last_yaw = _yaw()
	_lean = 0.0


func _update_gait(delta: float) -> void:
	if delta <= 0.0 or not is_inside_tree():
		return
	var moving := _speed > WALK_MIN and not _suspended
	if _walk == 0.0:
		if not moving:
			return
		_start_gait()
	var was := _walk
	_walk = move_toward(_walk, 1.0 if moving else 0.0, delta / (BLEND_TIME if moving else SETTLE_TIME))
	if _walk == 0.0:
		_apply_pose("stand")
		return

	var yaw := _yaw()
	var turn := wrapf(yaw - _last_yaw, -PI, PI)
	_last_yaw = yaw
	if absf(turn) > 1.0:
		turn = 0.0   # teleported or snapped round: not a turn
	var v := _speed if moving else 0.0
	if moving:
		_gait_v = move_toward(_gait_v, v, 4.0 * delta)
		_cycle += v * delta / stride_length(_gait_v)
	var duty := stance_fraction(_gait_v)
	var length := stride_length(_gait_v)

	for i in 2:
		var foot: Dictionary = _feet[i]
		var f := fposmod(_cycle + 0.5 * i, 1.0)
		var home := Vector2(FOOT_X * foot.x, 0)
		var p: Vector2 = foot.p
		if not moving:
			# Settle back under the hips, arriving as the blend reaches zero.
			var k := minf(1.0, delta / maxf(was * SETTLE_TIME, delta))
			p = p.lerp(home, k)
			foot.yaw = lerpf(foot.yaw, 0.0, k)
			foot.err = Vector2.ZERO
		elif f < duty:
			# Planted: the point stays put on the ground while the body passes.
			foot.stance = true
			p = p.rotated(turn) + Vector2(0, v * delta)   # (x, z): inverse of the root's yaw
			foot.yaw -= turn
		else:
			var u := (f - duty) / (1.0 - duty)
			if foot.stance:
				foot.stance = false
				# where it was at the exact moment of toe-off, between frames
				foot.from = p + Vector2(0, v * delta - u * (1.0 - duty) * length)
				foot.from_yaw = foot.yaw
				foot.err = Vector2.ZERO
			# Smootherstep in ground coordinates: the boot leaves and lands with no
			# speed or acceleration relative to the ground, so it never scuffs.
			var move := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
			var z0: float = foot.from.y
			var z := z0 + (1.0 - duty) * length * u - (z0 + duty * length * 0.5 + (1.0 - duty) * length) * move
			var q := Vector2(lerpf(foot.from.x, home.x, move), z)
			if was < 1.0 and (p - q).length() > 0.05:
				foot.err = p - q   # resumed mid-settle: close the gap smoothly
			foot.err = foot.err * exp(-12.0 * delta)
			p = q + foot.err
			foot.yaw = lerpf(foot.from_yaw, 0.0, smoothstep(0.0, 1.0, u))
		foot.p = p

	# Yaw rate leans the torso into the turn.
	var want_lean := clampf(turn / delta * v * 0.09, -0.14, 0.14)
	_lean = lerpf(_lean, want_lean, 1.0 - exp(-6.0 * delta))
	_pose_gait(duty, length)


func _pose_gait(duty: float, length: float) -> void:
	var w := smoothstep(0.0, 1.0, _walk)
	# Ballistic flight under lunar gravity when neither foot is down.
	var half := fposmod(_cycle, 0.5)
	var hop := 0.0
	if duty < 0.5 and half > duty:
		var air := (0.5 - duty) * length / maxf(_gait_v, 0.3)
		var q := (half - duty) / (0.5 - duty)
		hop = minf(LUNAR_G * air * air / 8.0, 0.05) * 4.0 * q * (1.0 - q) * w
	var hip_y := SuitMesh.HIP_Y + (-CROUCH - BOB * cos(2.0 * TAU * (_cycle - duty * 0.5))) * w + hop

	var ankles: Array[Vector3] = []
	var boots: Array[Basis] = []
	for i in 2:
		var foot: Dictionary = _feet[i]
		var f := fposmod(_cycle + 0.5 * i, 1.0)
		var pitch := 0.0
		var lift := 0.0
		if f < duty:
			var u := f / duty
			pitch = 10.0 * (1.0 - smoothstep(0.0, 0.25, u)) - 18.0 * smoothstep(0.65, 1.0, u)
		else:
			var u := (f - duty) / (1.0 - duty)
			pitch = lerpf(-18.0, 10.0, smoothstep(0.0, 1.0, u))
			lift = SWING_LIFT * pow(sin(PI * u), 2.0) * smoothstep(0.1, 0.8, _gait_v)
		lift *= w
		if _speed <= WALK_MIN:   # settling: pick the foot up rather than drag it
			var away: float = (foot.p - Vector2(FOOT_X * foot.x, 0)).length()
			lift += 0.04 * sin(PI * _walk) * minf(away / 0.2, 1.0)
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(pitch * w))
		var pivot := TOE if pitch < 0.0 else HEEL
		var spin := Basis(Vector3.UP, foot.yaw)
		var ankle := Vector3(foot.p.x, SuitMesh.ANKLE + lift + hop, foot.p.y) + spin * (pivot - tilt * pivot)
		ankles.append(ankle)
		boots.append(spin * tilt)
		if f < duty:   # never ask a planted leg for more than its length
			var dx: float = ankle.x - SuitMesh.HIP_X * foot.x
			var reach := 0.886
			hip_y = minf(hip_y, ankle.y + sqrt(maxf(reach * reach - dx * dx - ankle.z * ankle.z, 0.3)))

	var hips := Vector3(0, hip_y, 0)
	var pace := clampf(_gait_v / 1.5, 0.0, 1.0)
	var recline := (-3.0 - 4.0 * pace + 1.2 * sin(2.0 * TAU * _cycle)) * w
	_chest_pos = Vector3(0, SuitMesh.WAIST, 0)
	_chest_rot = Basis(Vector3.RIGHT, deg_to_rad(recline)) * Basis(Vector3.BACK, _lean * w)
	_head_neutral = _chest_rot.inverse()
	_skeleton.transform = Transform3D.IDENTITY
	_skeleton.set_bone_pose_position(B.HIPS, hips)
	_skeleton.set_bone_pose_position(B.CHEST, _chest_pos)
	_set_rot(B.CHEST, _chest_rot)

	var chest_origin := hips + _chest_pos
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var mirror := Vector3(s, 1, 1)
		var up: int = B.UPARM_L if i == 0 else B.UPARM_R
		# Each hand follows the opposite foot.
		var other: float = _feet[1 - i].p.y
		var wrist := Vector3(0.335 * s, 0.895, -0.025) + Vector3(0.025 * s, 0.035, -0.05) * w
		wrist += Vector3(0, hip_y - SuitMesh.HIP_Y, other * 0.42 * w)
		var shoulder := chest_origin + _chest_rot * (SuitMesh.SHOULDER * mirror)
		var arm := _two_bone(shoulder, wrist, SuitMesh.UPARM, SuitMesh.FOREARM, Vector3(0.5, -0.3, 1.0) * mirror)
		_set_rot(up, _chest_rot.inverse() * arm[0])
		_set_rot(up + 1, arm[0].inverse() * arm[1])
		_set_rot(up + 2, Basis.IDENTITY)

		var th: int = B.THIGH_L if i == 0 else B.THIGH_R
		var hip := hips + Vector3(SuitMesh.HIP_X * s, 0, 0)
		var leg := _two_bone(hip, ankles[i], SuitMesh.THIGH, SuitMesh.SHIN, Vector3(0, 0, -1))
		_set_rot(th, leg[0])
		_set_rot(th + 1, leg[0].inverse() * leg[1])
		_set_rot(th + 2, leg[1].inverse() * boots[i])
	_refresh_skeleton()


func _update_look(delta: float) -> void:
	var want := Vector2.ZERO
	if _has_target and is_inside_tree():
		var chest := _skeleton.global_transform * _skeleton.get_bone_global_pose(B.CHEST)
		var centre := chest * Vector3(0, SuitMesh.HEAD_Y, 0)
		var frame := chest.basis.orthonormalized() * _head_neutral
		var d := frame.inverse() * (_target - centre)
		if d.length_squared() > 1e-6:
			var yaw := atan2(-d.x, -d.z)
			# Target almost directly behind: keep turning the same way, no flip-flop.
			if absf(yaw) > deg_to_rad(150.0) and absf(_look.x) > 0.05:
				yaw = absf(yaw) * signf(_look.x)
			want.x = clampf(yaw, -LOOK_YAW_MAX, LOOK_YAW_MAX)
			want.y = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -LOOK_PITCH_MAX, LOOK_PITCH_MAX)
	_look = _look.lerp(want, 1.0 - exp(-LOOK_RATE * delta))


func _apply_head() -> void:
	_set_rot(B.HEAD, _head_neutral * Basis(Vector3.UP, _look.x) * Basis(Vector3.RIGHT, _look.y))


func _apply_idle() -> void:
	if not idle_enabled:
		_skeleton.transform = Transform3D.IDENTITY
		_skeleton.set_bone_pose_position(B.CHEST, _chest_pos)
		_set_rot(B.CHEST, _chest_rot)
		return
	var t := _time + _phase
	var breath := sin(t * TAU / BREATH_PERIOD)
	_skeleton.set_bone_pose_position(B.CHEST, _chest_pos + Vector3(0, 0.004 * breath, 0))
	_set_rot(B.CHEST, _chest_rot * Basis(Vector3.BACK, deg_to_rad(0.35) * sin(t * TAU / 9.0)))
	if _pose == "float":
		var rot := Basis.from_euler(Vector3(
			deg_to_rad(1.6) * sin(t * TAU / 11.0),
			deg_to_rad(2.5) * sin(t * TAU / 17.0),
			deg_to_rad(1.2) * sin(t * TAU / 13.0)))
		var pivot := Vector3(0, 1.0, 0)
		var bob := Vector3(0, 0.022 * sin(t * TAU / 7.0), 0)
		_skeleton.transform = Transform3D(rot, pivot - rot * pivot + bob)


func _update_anchors() -> void:
	var eye: Node3D = get_node_or_null("EyePoint")
	var chest_point: Node3D = get_node_or_null("ChestPoint")
	var head := _skeleton.transform * _skeleton.get_bone_global_pose(B.HEAD)
	var chest := _skeleton.transform * _skeleton.get_bone_global_pose(B.CHEST)
	if eye:
		eye.transform = head * Transform3D(Basis.IDENTITY, Vector3(0, 0, -SuitMesh.VISOR_R))
	if chest_point:
		chest_point.transform = chest * Transform3D(Basis.IDENTITY, Vector3(0, 0.305, -0.215))
