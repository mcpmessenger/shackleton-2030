# Zero-g VR locomotion rig for Shackleton 2030 (Wave 1).
# Supports PICO OpenXR controllers (thumbstick drift, dual-hand grab-push, brake, snap-turn),
# zero head-bob, zero forced rotation, soft cabin-bound collision (zero clipping),
# desktop fallback (--xr-mode off), and opt-in user://verify_input.json playback for
# physics verification in the PICO emulator (disabled unless file exists).
class_name ZeroGRig
extends Node3D

signal rail_grabbed(id: String, kind: String)
signal rail_released(id: String, speed: float)
signal player_input_activity()

const SPAWN_ORIGIN := Vector3(0.0, 0.15, 1.85)
const STICK_DEADZONE := 0.12
const STICK_ACCEL := 1.75             # m/s^2 gentle zero-g thrust
const STICK_MAX_SPEED := 2.25         # m/s
const STICK_DAMPING := 1.35           # 1/s comfort damping when not in free push-off drift
const PUSH_GAIN := 1.15               # gentle push-off multiplier
const PUSH_MAX_SPEED := 2.40          # m/s
const BRAKE_DECEL := 3.60             # m/s^2
const SNAP_TURN_DEG := 30.0
const WALL_CLEARANCE := 0.55          # keeps head <= 3.35 m inside 3.90 m hull
const FLOOR_HEAD_MIN := 0.48
const CEIL_HEAD_MARGIN := 0.35
const BOUND_RESTITUTION := 0.16

var origin: XROrigin3D
var camera: XRCamera3D
var left_ctrl: XRController3D
var right_ctrl: XRController3D

var registry: HandrailRegistry
var seat_keepouts: Array[Dictionary] = []

var velocity: Vector3 = Vector3.ZERO
var frictionless_drift := false
var active_rail_label := "NO RAIL"

var _left_visual: MeshInstance3D
var _right_visual: MeshInstance3D
var _left_ring_mat: StandardMaterial3D
var _right_ring_mat: StandardMaterial3D
var _mat_glove: StandardMaterial3D

var _hands := {}
var _snap_cooldown: float = 0.0
var _desktop_mode := false
var _desktop_yaw: float = 0.0
var _desktop_pitch: float = 0.0
var _mouse_looking := false
var _wall_hit_log_cooldown: float = 0.0

# Opt-in verification driver (only active if user://verify_input.json exists on device)
var _verify_active := false
var _verify_events: Array = []
var _verify_time: float = 0.0
var _verify_fired_marks: Dictionary = {}
var _verify_left_pos := Vector3(-0.24, 1.30, -0.38)
var _verify_right_pos := Vector3(0.24, 1.30, -0.38)


func build(handrail_registry: HandrailRegistry, keepouts: Array[Dictionary]) -> void:
	registry = handrail_registry
	seat_keepouts = keepouts

	origin = XROrigin3D.new()
	origin.name = "XROrigin3D"
	origin.position = SPAWN_ORIGIN
	add_child(origin)

	camera = XRCamera3D.new()
	camera.name = "XRCamera3D"
	camera.position = Vector3(0.0, 1.70, 0.0) # desktop eye height; OpenXR overrides in HMD
	camera.current = true
	camera.near = 0.04
	camera.far = 600.0
	origin.add_child(camera)

	_mat_glove = StandardMaterial3D.new()
	_mat_glove.albedo_color = Color(0.90, 0.92, 0.95)
	_mat_glove.roughness = 0.62
	_mat_glove.metallic = 0.05

	var lv := _make_hand("left_hand", Color(0.32, 0.56, 0.80))
	left_ctrl = lv["ctrl"]
	_left_visual = lv["mesh"]
	_left_ring_mat = lv["ring_mat"]

	var rv := _make_hand("right_hand", Color(0.32, 0.56, 0.80))
	right_ctrl = rv["ctrl"]
	_right_visual = rv["mesh"]
	_right_ring_mat = rv["ring_mat"]

	left_ctrl.position = _verify_left_pos
	right_ctrl.position = _verify_right_pos

	for side in ["left", "right"]:
		_hands[side] = {
			"grabbing": false,
			"grab_id": "",
			"grab_kind": "",
			"grab_label": "",
			"prev_local": Vector3.ZERO,
			"vel_samples": [] as Array[Vector3],
		}

	_load_verify_script_if_present()


func set_desktop_fallback(enabled: bool) -> void:
	_desktop_mode = enabled


func get_status_summary() -> Dictionary:
	var mode_txt := "STATIONARY"
	if _hands["left"]["grabbing"] or _hands["right"]["grabbing"]:
		mode_txt = "ANCHORED"
	elif frictionless_drift and velocity.length() > 0.03:
		mode_txt = "FREE DRIFT"
	elif velocity.length() > 0.03:
		mode_txt = "THRUST"
	return {
		"mode": mode_txt,
		"speed": velocity.length(),
		"rail": active_rail_label,
		"fps": Engine.get_frames_per_second(),
	}


func get_head_position() -> Vector3:
	return camera.global_position


func _make_hand(tracker: String, ring_color: Color) -> Dictionary:
	var c := XRController3D.new()
	c.name = tracker
	c.tracker = StringName(tracker)
	c.pose = &"aim"
	origin.add_child(c)

	# Minimalist white astronaut-glove proxy (no logos/markings)
	var glove := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.068, 0.048, 0.135)
	glove.mesh = gm
	glove.material_override = _mat_glove
	c.add_child(glove)

	# Wrist/cuff grip status ring (glows muted blue near grab target)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.28, 0.34, 0.42)
	ring_mat.roughness = 0.35
	ring_mat.metallic = 0.45
	ring_mat.emission_enabled = false
	ring_mat.emission = ring_color
	ring_mat.emission_energy_multiplier = 0.0

	var ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.044
	rm.bottom_radius = 0.044
	rm.height = 0.018
	rm.radial_segments = 16
	ring.mesh = rm
	ring.material_override = ring_mat
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring.position = Vector3(0.0, 0.0, 0.072)
	c.add_child(ring)

	c.button_pressed.connect(func(n): print("[FLOAT] %s pressed %s" % [tracker, n]))
	return {"ctrl": c, "mesh": glove, "ring_mat": ring_mat}


func _load_verify_script_if_present() -> void:
	const VERIFY_PATH := "user://verify_input.json"
	if not FileAccess.file_exists(VERIFY_PATH):
		return
	var raw := FileAccess.get_file_as_string(VERIFY_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has("segments"):
		_verify_events = parsed["segments"]
		_verify_active = true
		print("[VERIFY] Loaded %d synthetic OpenXR input segments from %s" % [_verify_events.size(), VERIFY_PATH])


func _input(event: InputEvent) -> void:
	if not _desktop_mode:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_mouse_looking = event.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _mouse_looking:
		_desktop_yaw -= event.relative.x * 0.0028
		_desktop_pitch = clampf(_desktop_pitch - event.relative.y * 0.0028, -1.35, 1.35)
		camera.rotation = Vector3(_desktop_pitch, _desktop_yaw, 0.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_1:
			origin.position = SPAWN_ORIGIN
			camera.rotation = Vector3.ZERO
			_desktop_yaw = 0.0
			_desktop_pitch = 0.0
			velocity = Vector3.ZERO
		elif event.keycode == KEY_2:
			origin.position = Vector3(0.0, 0.25, -1.55)
			camera.rotation = Vector3(-0.08, -0.08, 0.0)
			velocity = Vector3.ZERO
		elif event.keycode == KEY_3:
			origin.position = Vector3(0.0, 0.15, 0.45)
			camera.rotation = Vector3(0.0, PI, 0.0)
			velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	_snap_cooldown = maxf(0.0, _snap_cooldown - delta)
	_wall_hit_log_cooldown = maxf(0.0, _wall_hit_log_cooldown - delta)

	var inp := _read_inputs(delta)
	_step_locomotion(delta, inp)


func _read_inputs(delta: float) -> Dictionary:
	var stick_move := Vector2.ZERO
	var vert_thrust := 0.0
	var brake := false
	var snap_dir := 0
	var l_grip := false
	var r_grip := false

	if _verify_active:
		_verify_time += delta
		var seg := {}
		for s in _verify_events:
			if _verify_time >= float(s.get("t0", 0.0)) and _verify_time < float(s.get("t1", 0.0)):
				seg = s
				break
		if not seg.is_empty():
			if seg.has("mark"):
				var mk := str(seg["mark"])
				if not _verify_fired_marks.has(mk):
					_verify_fired_marks[mk] = true
					print("[VERIFY] MARK=%s t=%.2f pos=(%.2f,%.2f,%.2f) vel=(%.2f,%.2f,%.2f) speed=%.2f drift=%s" % [
						mk, _verify_time,
						camera.global_position.x, camera.global_position.y, camera.global_position.z,
						velocity.x, velocity.y, velocity.z, velocity.length(), str(frictionless_drift)
					])
			var sv: Array = seg.get("stick", [0.0, 0.0])
			stick_move = Vector2(float(sv[0]), float(sv[1]))
			vert_thrust = float(seg.get("vert", 0.0))
			brake = bool(seg.get("brake", false))
			snap_dir = int(seg.get("snap", 0))
			l_grip = bool(seg.get("left_grip", false))
			r_grip = bool(seg.get("right_grip", false))
			if seg.has("right_hand_local_vel"):
				var rv: Array = seg["right_hand_local_vel"]
				_verify_right_pos += Vector3(float(rv[0]), float(rv[1]), float(rv[2])) * delta
			elif seg.has("right_hand_world"):
				var rw: Array = seg["right_hand_world"]
				_verify_right_pos = origin.to_local(Vector3(float(rw[0]), float(rw[1]), float(rw[2])))
			elif seg.has("right_hand_local"):
				var rl: Array = seg["right_hand_local"]
				_verify_right_pos = Vector3(float(rl[0]), float(rl[1]), float(rl[2]))
			if seg.has("left_hand_local_vel"):
				var lv: Array = seg["left_hand_local_vel"]
				_verify_left_pos += Vector3(float(lv[0]), float(lv[1]), float(lv[2])) * delta
			elif seg.has("left_hand_world"):
				var lw: Array = seg["left_hand_world"]
				_verify_left_pos = origin.to_local(Vector3(float(lw[0]), float(lw[1]), float(lw[2])))
			elif seg.has("left_hand_local"):
				var ll: Array = seg["left_hand_local"]
				_verify_left_pos = Vector3(float(ll[0]), float(ll[1]), float(ll[2]))
		# Mirror persistent synthetic poses onto the visible glove proxies (XRServer overwrites XRController3D each frame).
		left_ctrl.position = _verify_left_pos
		right_ctrl.position = _verify_right_pos
		return {
			"stick": stick_move,
			"vert": vert_thrust,
			"brake": brake,
			"snap": snap_dir,
			"left_grip": l_grip,
			"right_grip": r_grip,
			"left_pos": origin.to_global(_verify_left_pos),
			"right_pos": origin.to_global(_verify_right_pos),
			"left_local": _verify_left_pos,
			"right_local": _verify_right_pos,
		}

	# Real OpenXR controller input
	var l_stick := left_ctrl.get_vector2(&"primary") if left_ctrl.get_is_active() else Vector2.ZERO
	var r_stick := right_ctrl.get_vector2(&"primary") if right_ctrl.get_is_active() else Vector2.ZERO
	if l_stick.length() > STICK_DEADZONE:
		stick_move += l_stick
	if r_stick.length() > STICK_DEADZONE:
		# Allow single right-stick emulator control for full drift if left hand isn't tracked
		if not left_ctrl.get_is_active():
			stick_move += r_stick
		else:
			vert_thrust += r_stick.y

	l_grip = left_ctrl.get_is_active() and (left_ctrl.get_float(&"grip") > 0.45 or left_ctrl.is_button_pressed(&"grip_click"))
	r_grip = right_ctrl.get_is_active() and (right_ctrl.get_float(&"grip") > 0.45 or right_ctrl.is_button_pressed(&"grip_click"))

	brake = (
		(left_ctrl.get_is_active() and (left_ctrl.is_button_pressed(&"ax_button") or left_ctrl.is_button_pressed(&"by_button")))
		or (right_ctrl.get_is_active() and (right_ctrl.is_button_pressed(&"ax_button") or right_ctrl.is_button_pressed(&"by_button")))
	)

	if _snap_cooldown <= 0.0:
		if left_ctrl.get_is_active() and left_ctrl.is_button_pressed(&"primary_click"):
			snap_dir = -1
		elif right_ctrl.get_is_active() and right_ctrl.is_button_pressed(&"primary_click"):
			snap_dir = -1 if r_stick.x < -0.3 else 1

	# Desktop keyboard fallback for local non-HMD previews
	if _desktop_mode:
		if Input.is_key_pressed(KEY_W):
			stick_move.y += 1.0
		if Input.is_key_pressed(KEY_S):
			stick_move.y -= 1.0
		if Input.is_key_pressed(KEY_D):
			stick_move.x += 1.0
		if Input.is_key_pressed(KEY_A):
			stick_move.x -= 1.0
		if Input.is_key_pressed(KEY_E):
			vert_thrust += 1.0
		if Input.is_key_pressed(KEY_Q):
			vert_thrust -= 1.0
		if Input.is_key_pressed(KEY_SPACE):
			brake = true
		if Input.is_key_pressed(KEY_G):
			r_grip = true
		if _snap_cooldown <= 0.0:
			if Input.is_key_pressed(KEY_LEFT):
				snap_dir = -1
			elif Input.is_key_pressed(KEY_RIGHT):
				snap_dir = 1

	return {
		"stick": stick_move.limit_length(1.0),
		"vert": clampf(vert_thrust, -1.0, 1.0),
		"brake": brake,
		"snap": snap_dir,
		"left_grip": l_grip,
		"right_grip": r_grip,
		"left_pos": left_ctrl.global_position,
		"right_pos": right_ctrl.global_position,
		"left_local": left_ctrl.position,
		"right_local": right_ctrl.position,
	}


func _step_locomotion(delta: float, inp: Dictionary) -> void:
	var stick: Vector2 = inp["stick"]
	var vert: float = inp["vert"]
	var brake: bool = inp["brake"]
	var snap_dir: int = inp["snap"]

	var has_activity := (
		stick.length() > STICK_DEADZONE
		or absf(vert) > STICK_DEADZONE
		or brake
		or snap_dir != 0
		or bool(inp["left_grip"])
		or bool(inp["right_grip"])
	)
	if has_activity:
		player_input_activity.emit()

	# 1. Snap turn around the head's world XZ position (comfort-safe, zero forced rotation)
	if snap_dir != 0 and _snap_cooldown <= 0.0:
		_snap_cooldown = 0.35
		var pivot := camera.global_position
		var yaw_rad := deg_to_rad(-SNAP_TURN_DEG * float(snap_dir))
		var offset := origin.global_position - pivot
		origin.rotate_y(yaw_rad)
		origin.global_position = pivot + offset.rotated(Vector3.UP, yaw_rad)
		print("[FLOAT] snap_turn %+d deg" % int(-SNAP_TURN_DEG * snap_dir))

	# 2. Hand hover queries + handrail emissive highlight
	var hovered_ids: Array[String] = []
	var l_query := registry.query_nearest_grab(inp["left_pos"]) if registry else {"hit": false}
	var r_query := registry.query_nearest_grab(inp["right_pos"]) if registry else {"hit": false}
	if bool(l_query.get("hit", false)) and str(l_query.get("kind", "")) == "rail":
		hovered_ids.append(str(l_query["id"]))
	if bool(r_query.get("hit", false)) and str(r_query.get("kind", "")) == "rail":
		hovered_ids.append(str(r_query["id"]))
	if registry:
		registry.set_hovered_rails(hovered_ids)

	_update_hand_ring(_left_ring_mat, bool(l_query.get("hit", false)), _hands["left"]["grabbing"])
	_update_hand_ring(_right_ring_mat, bool(r_query.get("hit", false)), _hands["right"]["grabbing"])

	# 3. Dual-hand grab-push physics (rails act as brakes; releasing imparts frictionless momentum)
	var was_grabbing: bool = _hands["left"]["grabbing"] or _hands["right"]["grabbing"]
	var pull_delta := Vector3.ZERO
	var release_vel := Vector3.ZERO
	var released_any := false
	var released_id := ""

	for pair in [
		["left", bool(inp["left_grip"]), l_query, inp["left_local"], left_ctrl],
		["right", bool(inp["right_grip"]), r_query, inp["right_local"], right_ctrl],
	]:
		var side: String = pair[0]
		var grip_down: bool = pair[1]
		var q: Dictionary = pair[2]
		var hand_local: Vector3 = pair[3]
		var ctrl: XRController3D = pair[4]
		var h: Dictionary = _hands[side]

		if grip_down and not h["grabbing"] and bool(q.get("hit", false)):
			h["grabbing"] = true
			h["grab_id"] = str(q["id"])
			h["grab_kind"] = str(q["kind"])
			h["grab_label"] = str(q["label"])
			h["prev_local"] = hand_local
			h["vel_samples"].clear()
			velocity = Vector3.ZERO
			frictionless_drift = false
			active_rail_label = str(q["label"]).to_upper()
			if ctrl.get_is_active():
				ctrl.trigger_haptic_pulse(&"haptic", 120.0, 0.55, 0.08, 0.0)
			print("[FLOAT] GRAB hand=%s kind=%s id=%s" % [side, h["grab_kind"], h["grab_id"]])
			rail_grabbed.emit(h["grab_id"], h["grab_kind"])
		elif grip_down and h["grabbing"]:
			var d_local: Vector3 = hand_local - h["prev_local"]
			h["prev_local"] = hand_local
			var d_world := -(origin.global_basis * d_local)
			pull_delta += d_world
			if delta > 0.0001:
				var samples: Array = h["vel_samples"]
				samples.append(d_world / delta)
				if samples.size() > 5:
					samples.pop_front()
		elif not grip_down and h["grabbing"]:
			var avg := Vector3.ZERO
			var samples: Array = h["vel_samples"]
			if samples.size() > 0:
				for sv in samples:
					avg += sv
				avg /= float(samples.size())
			released_any = true
			released_id = h["grab_id"]
			release_vel += avg
			h["grabbing"] = false
			h["grab_id"] = ""
			h["grab_kind"] = ""
			h["grab_label"] = ""
			h["vel_samples"].clear()

	var is_grabbing: bool = _hands["left"]["grabbing"] or _hands["right"]["grabbing"]
	if is_grabbing:
		origin.position += pull_delta
		velocity = Vector3.ZERO
		frictionless_drift = false
	elif released_any and was_grabbing:
		var push_v := (release_vel * PUSH_GAIN).limit_length(PUSH_MAX_SPEED)
		if push_v.length() > 0.08:
			velocity = push_v
			frictionless_drift = true
		print("[FLOAT] RELEASE id=%s push_speed=%.2f drift=%s" % [released_id, velocity.length(), str(frictionless_drift)])
		rail_released.emit(released_id, velocity.length())
		active_rail_label = "NO RAIL"

	# Update HUD rail readout when merely hovering
	if not is_grabbing:
		if bool(r_query.get("hit", false)):
			active_rail_label = str(r_query["label"]).to_upper()
		elif bool(l_query.get("hit", false)):
			active_rail_label = str(l_query["label"]).to_upper()
		else:
			active_rail_label = "NO RAIL"

	# 4. Thumbstick drift thrust (only when not anchored to a rail)
	if not is_grabbing:
		if brake:
			velocity = velocity.move_toward(Vector3.ZERO, BRAKE_DECEL * delta)
			if velocity.length() < 0.02:
				velocity = Vector3.ZERO
				frictionless_drift = false
		elif stick.length() > STICK_DEADZONE or absf(vert) > STICK_DEADZONE:
			frictionless_drift = false
			var fwd := -camera.global_basis.z
			var right := camera.global_basis.x
			var thrust_dir := fwd * stick.y + right * stick.x + Vector3.UP * vert
			if thrust_dir.length() > 1.0:
				thrust_dir = thrust_dir.normalized()
			velocity = (velocity + thrust_dir * STICK_ACCEL * delta).limit_length(STICK_MAX_SPEED)
		elif not frictionless_drift:
			# Gentle comfort damping for thumbstick-initiated drift; push-off drift remains frictionless.
			velocity = velocity * exp(-STICK_DAMPING * delta)
			if velocity.length() < 0.01:
				velocity = Vector3.ZERO

		origin.position += velocity * delta

	# 5. Soft collision with cabin bounds + crew seats (no clipping through walls)
	_enforce_cabin_bounds()


func _update_hand_ring(mat: StandardMaterial3D, hovered: bool, grabbing: bool) -> void:
	if grabbing:
		mat.albedo_color = Color(0.55, 0.80, 1.0)
		mat.emission_enabled = true
		mat.emission_energy_multiplier = 1.6
	elif hovered:
		mat.albedo_color = Color(0.36, 0.62, 0.88)
		mat.emission_enabled = true
		mat.emission_energy_multiplier = 0.85
	else:
		mat.albedo_color = Color(0.28, 0.34, 0.42)
		mat.emission_enabled = false
		mat.emission_energy_multiplier = 0.0


func _enforce_cabin_bounds() -> void:
	var head := camera.global_position
	var max_r := (registry.cabin_radius if registry else HandrailRegistry.DEFAULT_CABIN_RADIUS) - WALL_CLEARANCE
	var max_y := (registry.cabin_height if registry else HandrailRegistry.DEFAULT_CABIN_HEIGHT) - CEIL_HEAD_MARGIN
	var correction := Vector3.ZERO
	var hit_label := ""

	# Cylindrical cabin wall bound
	var hvec := Vector2(head.x, head.z)
	var r := hvec.length()
	if r > max_r:
		var n2 := hvec / r
		correction.x -= n2.x * (r - max_r)
		correction.z -= n2.y * (r - max_r)
		var inward := Vector3(-n2.x, 0.0, -n2.y)
		var vn := velocity.dot(inward)
		if vn < 0.0:
			velocity -= inward * vn * (1.0 + BOUND_RESTITUTION)
		hit_label = "wall"

	# Floor / ceiling bounds
	if head.y < FLOOR_HEAD_MIN:
		correction.y += FLOOR_HEAD_MIN - head.y
		if velocity.y < 0.0:
			velocity.y = -velocity.y * BOUND_RESTITUTION
		hit_label = "floor"
	elif head.y > max_y:
		correction.y -= head.y - max_y
		if velocity.y > 0.0:
			velocity.y = -velocity.y * BOUND_RESTITUTION
		hit_label = "ceiling"

	# Soft cylindrical keep-outs around the two crew seats
	var test_head := head + correction
	for ko in seat_keepouts:
		var sc: Vector3 = ko["center"]
		var sr: float = float(ko["radius"])
		var sy: float = float(ko["max_y"])
		if test_head.y < sy:
			var dx := test_head.x - sc.x
			var dz := test_head.z - sc.z
			var d := sqrt(dx * dx + dz * dz)
			if d < sr and d > 0.001:
				var nx := dx / d
				var nz := dz / d
				correction.x += nx * (sr - d)
				correction.z += nz * (sr - d)
				var n3 := Vector3(nx, 0.0, nz)
				var vn := velocity.dot(n3)
				if vn < 0.0:
					velocity -= n3 * vn * (1.0 + BOUND_RESTITUTION)
				hit_label = "seat"

	if correction.length_squared() > 0.0:
		origin.position += correction
		if not hit_label.is_empty() and _wall_hit_log_cooldown <= 0.0:
			_wall_hit_log_cooldown = 0.5
			var post_head := camera.global_position
			print("[FLOAT] SOFT_BOUND hit=%s head=(%.2f,%.2f,%.2f) r=%.2f max_r=%.2f" % [
				hit_label, post_head.x, post_head.y, post_head.z,
				Vector2(post_head.x, post_head.z).length(), max_r
			])
