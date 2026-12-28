extends Node3D
## Loads the robot, cycles every pose, and prints PASS/FAIL lines.
## Animation is stepped by hand so results are the same on every machine.

const Robot := preload("optimus_player.gd")
const DT := 1.0 / 60.0

var _bot: Node3D
var _cam: Camera3D
var _passes := 0
var _fails := 0


func _ready() -> void:
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.current = true
	_bot = Robot.new()
	add_child(_bot)
	_bot.set_process(false)
	_run()
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _step(seconds: float) -> void:
	for i in int(round(seconds / DT)):
		_bot.advance(DT)


func _node(node_name: String) -> Node3D:
	return _bot.find_child(node_name, true, false) as Node3D


func _local(node: Node3D, p := Vector3.ZERO) -> Vector3:
	return _bot.global_transform.affine_inverse() * (node.global_transform * p)


func _bounds(mesh_name: String) -> AABB:
	var inst := _node(mesh_name) as MeshInstance3D
	var box := AABB()
	var first := true
	for s in inst.mesh.get_surface_count():
		for v in inst.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			var p := _local(inst, v)
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p)
	return box


func _all_bounds() -> AABB:
	var box := AABB()
	var first := true
	for inst in _bot.find_children("*", "MeshInstance3D", true, false):
		var b := _bounds(inst.name)
		box = b if first else box.merge(b)
		first = false
	return box


## True if the chest or pelvis lies between the eye and the point.
func _torso_blocks(eye: Vector3, point: Vector3) -> bool:
	for mesh_name in ["TorsoMesh", "PelvisMesh"]:
		var inst := _node(mesh_name) as MeshInstance3D
		for s in inst.mesh.get_surface_count():
			var arrays := inst.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, ix.size(), 3):
				if Geometry3D.segment_intersects_triangle(eye, point, _local(inst, v[ix[t]]),
						_local(inst, v[ix[t + 1]]), _local(inst, v[ix[t + 2]])) != null:
					return true
	return false


func _head_visible_to(camera: Camera3D) -> bool:
	return (_node("HeadMesh") as MeshInstance3D).layers & camera.cull_mask != 0


func _run() -> void:
	_test_geometry()
	_test_first_person()
	_test_idle()
	_test_walk()
	_test_look()
	_test_seated()


func _test_geometry() -> void:
	print("-- geometry")
	var tris: int = _bot.get_triangle_count()
	_check(tris > 0 and tris <= 12000, "triangle count %d (budget 12000)" % tris)
	var box := _all_bounds()
	_check(absf(box.position.y) < 0.004, "feet on the floor (lowest point %.4f m)" % box.position.y)
	_check(absf(box.end.y - 1.73) < 0.006, "height %.3f m (target 1.73)" % box.end.y)
	var materials := {}
	var surfaces := 0
	var bad := false
	for inst in _bot.find_children("*", "MeshInstance3D", true, false):
		for s in inst.mesh.get_surface_count():
			materials[inst.mesh.surface_get_material(s)] = true
			surfaces += 1
			var v: PackedVector3Array = inst.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = inst.mesh.surface_get_arrays(s)[Mesh.ARRAY_NORMAL]
			for i in v.size():
				if not v[i].is_finite() or absf(n[i].length() - 1.0) > 0.01:
					bad = true
	_check(materials.size() == 4, "%d shared materials, %d surfaces (draw calls)" % [materials.size(), surfaces])
	_check(not bad, "all vertices finite, all normals unit length")
	_check(is_equal_approx(_bot.get_eye_height(), 1.62), "standing eye height %.3f m" % _bot.get_eye_height())


func _test_first_person() -> void:
	print("-- first person")
	var mirror := Camera3D.new()
	add_child(mirror)
	_bot.set_first_person(true)
	_check(not _head_visible_to(_cam), "head and faceplate hidden from the player camera")
	_check((_node("NeckMesh") as MeshInstance3D).layers & _cam.cull_mask == 0, "neck hidden from the player camera")
	_check(_head_visible_to(mirror), "a mirror camera still sees the head")
	var body_ok := true
	for mesh_name in ["TorsoMesh", "UpperArmMeshL", "ForearmMeshR", "HandMeshL", "ThighMeshR", "ShankMeshL", "FootMeshR"]:
		body_ok = body_ok and (_node(mesh_name) as MeshInstance3D).layers & _cam.cull_mask != 0
	_check(body_ok, "torso, arms, legs and feet visible to the player camera")
	var eye: Vector3 = _bot.get_eye_position(deg_to_rad(-60.0))
	var seen := 0
	for tag in ["L", "R"]:
		var toe := _local(_node("Ankle" + tag), Vector3(0, -0.035, -0.155))
		var knee := _local(_node("Knee" + tag), Vector3(0, 0.03, -0.055))
		seen += int(not _torso_blocks(eye, toe)) + int(not _torso_blocks(eye, knee))
	_check(seen == 4, "looking down 60 deg: both knees and both toes clear of the chest (%d/4)" % seen)
	_bot.set_first_person(false)
	_check(_head_visible_to(_cam), "third person restores the head and the camera cull mask")
	mirror.queue_free()


func _test_idle() -> void:
	print("-- idle")
	_bot.set_move_speed(0.0)
	_step(1.0)
	var lo := INF
	var hi := -INF
	var foot_move := 0.0
	var start := _local(_node("AnkleL"))
	for i in 600:
		_bot.advance(DT)
		var x := _node("Pelvis").position.x
		lo = minf(lo, x)
		hi = maxf(hi, x)
		foot_move = maxf(foot_move, _local(_node("AnkleL")).distance_to(start))
	_check(hi - lo > 0.01 and hi - lo < 0.05, "weight shift sways the hips %.1f mm" % ((hi - lo) * 1000.0))
	_check(foot_move < 0.002, "feet stay planted while idle")


func _test_walk() -> void:
	print("-- walk")
	for speed in [0.5, 1.4, 2.2, -0.8]:
		_bot.set_move_speed(speed)
		_step(3.0)
		var travel: float = _bot.position.z
		var min_y := INF
		var z_lo := INF
		var z_hi := -INF
		var slip := 0.0
		var opposed := 0.0
		var planted := false
		var anchor := 0.0
		for i in 240:
			_bot.advance(DT)
			travel -= speed * DT          # the game moves the root toward -Z
			var ankle := _local(_node("AnkleL"))
			z_lo = minf(z_lo, ankle.z)
			z_hi = maxf(z_hi, ankle.z)
			if i % 3 == 0:
				min_y = minf(min_y, minf(_bounds("FootMeshL").position.y, _bounds("FootMeshR").position.y))
			if ankle.y < 0.0802:          # left foot planted
				var world_z := ankle.z + travel
				if planted:
					slip = maxf(slip, absf(world_z - anchor))
				else:
					anchor = world_z
					planted = true
			else:
				planted = false
			var hand_z := _local(_node("WristL")).z
			opposed += ankle.z * (hand_z - _local(_node("ShoulderL")).z)
		_check(z_hi - z_lo > 0.12, "%.1f m/s: legs stride %.2f m" % [speed, z_hi - z_lo])
		_check(slip < 0.012, "%.1f m/s: planted foot slides %.1f mm" % [speed, slip * 1000.0])
		_check(min_y > -0.006, "%.1f m/s: soles stay above the floor (min %.1f mm)" % [speed, min_y * 1000.0])
		_check(opposed < 0.0, "%.1f m/s: arms counter-swing against the legs" % speed)
	_bot.set_move_speed(0.0)
	var before := _local(_node("AnkleL"))
	var jump := 0.0
	for i in 150:
		_bot.advance(DT)
		var now := _local(_node("AnkleL"))
		jump = maxf(jump, now.distance_to(before))
		before = now
	_check(jump < 0.05 and absf(before.z) < 0.005, "eases to idle without popping (largest frame step %.1f mm)" % (jump * 1000.0))


func _test_look() -> void:
	print("-- look pitch")
	var face := func() -> float:
		var d := _node("Head").global_basis * Vector3.FORWARD
		return asin(d.y)
	_bot.set_look_pitch(0.4)
	_step(1.0)
	_check(absf(face.call() - 0.4) < 0.03, "head follows +0.40 rad (got %.2f)" % face.call())
	_bot.set_look_pitch(-0.5)
	_step(1.0)
	_check(absf(face.call() + 0.5) < 0.03, "head follows -0.50 rad (got %.2f)" % face.call())
	_bot.set_look_pitch(-3.0)
	_step(1.0)
	_check(face.call() > -0.79, "neck limit holds looking down (%.2f rad)" % face.call())
	_bot.set_look_pitch(3.0)
	_step(1.0)
	_check(face.call() < 0.59, "neck limit holds looking up (%.2f rad)" % face.call())
	_bot.set_look_pitch(0.0)
	_step(1.0)


func _test_seated() -> void:
	print("-- seated")
	_bot.set_seated(true)
	var min_y := INF
	for i in 90:
		_bot.advance(DT)
		if i % 3 == 0:
			min_y = minf(min_y, minf(_bounds("FootMeshL").position.y, _bounds("FootMeshR").position.y))
	_step(1.0)
	_check(_bot.is_pose_settled(), "sit transition completes")
	_check(min_y > -0.004, "feet never sink while sitting down")
	var eye: float = _bot.get_eye_height()
	var head_top := _bounds("HeadMesh").end.y
	_check(absf(eye - Robot.SEATED_EYE_HEIGHT) < 0.001 and absf((head_top - eye) - 0.11) < 0.015,
			"seated eye height %.3f m (head top %.3f m)" % [eye, head_top])
	var thigh := minf(_bounds("ThighMeshL").position.y, _bounds("ThighMeshR").position.y)
	_check(absf(thigh - 0.46) < 0.012, "thighs rest on the 0.46 m seat (underside %.3f m)" % thigh)
	for tag in ["L", "R"]:
		var hip := _local(_node("Hip" + tag))
		var knee := _local(_node("Knee" + tag))
		var ankle := _local(_node("Ankle" + tag))
		var knee_angle := rad_to_deg((hip - knee).angle_to(ankle - knee))
		_check(knee_angle > 80.0 and knee_angle < 110.0, "%s knee bent to %.0f deg" % [tag, knee_angle])
		var sole := _bounds("FootMesh" + tag)
		_check(absf(sole.position.y) < 0.004 and sole.size.y < 0.11, "%s foot flat on the floor" % tag)
		var wrist := _local(_node("Wrist" + tag))
		var elbow := _local(_node("Elbow" + tag))
		var hand_low := _bounds("HandMesh" + tag).position.y
		var thigh_top := _bounds("ThighMesh" + tag).end.y
		_check(wrist.z < elbow.z - 0.18 and hand_low > thigh - 0.01 + 0.10 and hand_low < thigh_top + 0.06,
				"%s forearm rests forward (hand underside %.3f m, thigh top %.3f m)" % [tag, hand_low, thigh_top])
	_bot.set_first_person(true)
	_check(not _head_visible_to(_cam), "seated first person still hides the head")
	_bot.set_first_person(false)
	_bot.set_seated(false)
	_step(2.0)
	_check(_bot.is_pose_settled() and is_equal_approx(_bot.get_eye_height(), 1.62), "stands back up to 1.62 m")
	_check(absf(_bounds("HeadMesh").end.y - 1.73) < 0.012, "standing height restored")
