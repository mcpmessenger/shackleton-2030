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

static var _suit_mat: StandardMaterial3D
static var _visor_mat: ShaderMaterial
static var _fabric_mat: StandardMaterial3D
static var _rubber_mat: StandardMaterial3D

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

func set_pose(name: String) -> void:
	if not POSES.has(name):
		push_warning("Astronaut: unknown pose '%s'" % name)
		return
	if name == get_pose():
		return
	_pose = name
	# Bones are only posed inside the tree: Godot 4.8 can leave a detached
	# skeleton's global poses stale. Otherwise _ready/_notification applies it.
	if is_inside_tree() and is_node_ready():
		_apply_pose(name)
	pose_changed.emit(name)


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
	_update_look(delta)
	if idle_enabled:
		_apply_idle()
	_apply_head()
	_update_anchors()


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
