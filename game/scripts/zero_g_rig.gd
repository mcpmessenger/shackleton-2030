# Zero-g VR + human emulator/desktop locomotion rig for Shackleton 2030 (Wave 1 polish).
# - OpenXR path untouched (thumbstick drift, dual-hand grab-push, brake, snap-turn).
# - Desktop/emulator human path (always active even in OpenXR emulator mode):
#   * WASD drift in look frame (same 1.75 m/s^2 accel, 2.25 m/s max as thumbstick)
#   * Q/E down/up, Space brake, Escape releases pointer lock
#   * Mouse look (pointer-lock when unlocked on desktop); hold LMB = left grip,
#     hold RMB = right grip, wired into the EXACT same grab-push physics path!
#   * Xbox gamepad: left stick drift, right stick look (or pull while gripping),
#     LT/RT left/right grip, A brake, LB/RB down/up, R-stick click snap-turn.
# - Zero head-bob, zero forced rotation, soft cabin-bound collision (zero clipping).
# - Opt-in user://verify_input.json driver for automated verification (disabled when absent).
class_name ZeroGRig
extends Node3D

signal rail_grabbed(id: String, kind: String)
signal rail_released(id: String, speed: float)
signal player_input_activity()

const SPAWN_ORIGIN := Vector3(0.0, 0.15, 1.85)
const SPAWN_HEAD_WORLD := Vector3(0.0, 1.80, 1.85)
const STICK_DEADZONE := 0.12
const GAMEPAD_DEADZONE := 0.15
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
const FREE_BOUNCE_RETAIN := 0.70      # ~70% velocity retained on wall bounce while free
const MIN_BOUNCE_NORMAL := 0.08       # gentle inward pop so glancing hits never skim/wedge
const AMBIENT_MIN_SPEED := 0.05       # m/s threshold for free-float stall timer
const AMBIENT_STALL_SEC := 2.0        # seconds below threshold before imparting ambient drift
const AMBIENT_SPEED_MIN := 0.18       # m/s (within 0.15-0.30 m/s spec)
const AMBIENT_SPEED_MAX := 0.27       # m/s (within 0.15-0.30 m/s spec)

const MOUSE_LOOK_SENS := 0.0026
const MOUSE_PULL_SENS := 0.0022
const GAMEPAD_LOOK_SENS := 1.95       # rad/s
const GAMEPAD_PULL_SPEED := 1.45      # m/s hand pull speed while LT/RT held
const VIRTUAL_REACH_DIST := 0.65      # ahead of camera look ray for mouse/gamepad grab
const VIRTUAL_RAIL_REACH := 0.58      # generous grab volume along look ray
const VIRTUAL_SURF_REACH := 0.40
const VEL_SAMPLE_WINDOW_SEC := 0.14   # retains push velocity across natural pre-release pause

var origin: XROrigin3D
var camera: XRCamera3D
var left_ctrl: XRController3D
var right_ctrl: XRController3D

var registry: HandrailRegistry
var seat_keepouts: Array[Dictionary] = []

var velocity: Vector3 = Vector3.ZERO
var frictionless_drift := false
var is_seated := false                # seated = anchored (no ambient drift, no bounce)
var active_rail_label := "NO RAIL"

var _left_visual: MeshInstance3D
var _right_visual: MeshInstance3D
var _left_ring_mat: StandardMaterial3D
var _right_ring_mat: StandardMaterial3D
var _mat_glove: StandardMaterial3D

var _hands := {}
var _snap_cooldown: float = 0.0
var _desktop_mode := false
var _xr_active := false
var _xr_session_ready := false
var _xr_recentered := false
var _xr_recenter_frames: int = 0
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _human_look_used := false
var _pending_mouse_delta := Vector2.ZERO
var _mouse_lmb := false
var _mouse_rmb := false
var _key_tap_timers: Dictionary = {}   # brief pulse so Android keyevent injects register cleanly
var _virtual_left_offset := Vector3.ZERO
var _virtual_right_offset := Vector3.ZERO
var _wall_hit_log_cooldown: float = 0.0
var _ambient_stall_timer: float = 0.0
var _ambient_kick_count: int = 0
var _reset_cooldown: float = 0.0
var _clock: float = 0.0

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
	camera.far = 2800.0 # covers real NASA LOLA terrain + horizon skirt + Earth + stars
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
			"vel_samples": [] as Array[Dictionary],
		}

	_load_verify_script_if_present()


func set_desktop_fallback(enabled: bool) -> void:
	_desktop_mode = enabled
	_xr_active = not enabled


func on_xr_session_begun() -> void:
	_xr_session_ready = true
	_xr_recentered = false
	_xr_recenter_frames = 0


func recenter_to_spawn() -> void:
	var hmd_fwd := -camera.basis.z
	var hmd_yaw := 0.0
	if Vector2(hmd_fwd.x, hmd_fwd.z).length_squared() > 0.001:
		hmd_yaw = atan2(-hmd_fwd.x, -hmd_fwd.z)
	origin.rotation = Vector3(0.0, -hmd_yaw, 0.0)
	origin.position = SPAWN_HEAD_WORLD - (origin.basis * camera.position)
	_look_yaw = 0.0
	_look_pitch = 0.0
	velocity = Vector3.ZERO
	frictionless_drift = false
	print("[FLOAT] Recentered spawn (hmd_local=(%.2f,%.2f,%.2f) hmd_yaw=%.1f deg) -> head=(%.2f,%.2f,%.2f)" % [
		camera.position.x, camera.position.y, camera.position.z,
		rad_to_deg(hmd_yaw),
		camera.global_position.x, camera.global_position.y, camera.global_position.z,
	])


func reset_to_spawn(reason: String = "manual") -> void:
	for side in ["left", "right"]:
		var h: Dictionary = _hands[side]
		h["grabbing"] = false
		h["grab_id"] = ""
		h["grab_kind"] = ""
		h["grab_label"] = ""
		h["prev_local"] = Vector3.ZERO
		h["vel_samples"].clear()
	_virtual_left_offset = Vector3.ZERO
	_virtual_right_offset = Vector3.ZERO
	_mouse_lmb = false
	_mouse_rmb = false
	active_rail_label = "NO RAIL"
	if registry:
		registry.set_hovered_rails([])
	is_seated = false
	velocity = Vector3.ZERO
	frictionless_drift = false
	_ambient_stall_timer = 0.0
	_reset_cooldown = 0.45
	_key_tap_timers[KEY_R] = 0.0

	if _desktop_mode:
		origin.position = SPAWN_ORIGIN
		origin.rotation = Vector3.ZERO
		camera.rotation = Vector3.ZERO
		_look_yaw = 0.0
		_look_pitch = 0.0
	else:
		var hmd_fwd := -camera.basis.z
		var hmd_yaw := 0.0
		if Vector2(hmd_fwd.x, hmd_fwd.z).length_squared() > 0.001:
			hmd_yaw = atan2(-hmd_fwd.x, -hmd_fwd.z)
		origin.rotation = Vector3(0.0, -hmd_yaw, 0.0)
		origin.position = SPAWN_HEAD_WORLD - (origin.basis * camera.position)
		_look_yaw = 0.0
		_look_pitch = 0.0
	print("[FLOAT] RESET_TO_SPAWN reason=%s head=(%.2f,%.2f,%.2f)" % [
		reason, camera.global_position.x, camera.global_position.y, camera.global_position.z,
	])


func get_status_summary() -> Dictionary:
	var mode_txt := "STATIONARY"
	if is_seated:
		mode_txt = "SEATED"
	elif _hands["left"]["grabbing"] or _hands["right"]["grabbing"]:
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

	var glove := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.068, 0.048, 0.135)
	glove.mesh = gm
	glove.material_override = _mat_glove
	c.add_child(glove)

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
		print("[VERIFY] Loaded %d synthetic input segments from %s" % [_verify_events.size(), VERIFY_PATH])


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_lmb = mb.pressed
			if mb.pressed and _desktop_mode and OS.get_name() != "Android" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_rmb = mb.pressed
			if mb.pressed and _desktop_mode and OS.get_name() != "Android" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		# Accept relative motion when pointer-locked on desktop, or while moving/dragging in emulator window.
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _mouse_lmb or _mouse_rmb or OS.get_name() == "Android":
			_pending_mouse_delta += mm.relative
	elif event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo:
			if ek.keycode == KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			elif ek.keycode in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_SPACE, KEY_R]:
				# Short 0.20s pulse guarantees Android `input keyevent` produces visible thrust/brake/reset.
				_key_tap_timers[ek.keycode] = 0.20
			elif _desktop_mode:
				if ek.keycode == KEY_1:
					origin.position = SPAWN_ORIGIN
					origin.rotation = Vector3.ZERO
					camera.rotation = Vector3.ZERO
					_look_yaw = 0.0
					_look_pitch = 0.0
					velocity = Vector3.ZERO
					frictionless_drift = false
				elif ek.keycode == KEY_2:
					origin.position = Vector3(0.0, 0.25, -4.35)
					origin.rotation = Vector3.ZERO
					camera.rotation = Vector3(-0.04, 0.0, 0.0)
					_look_yaw = 0.0
					_look_pitch = -0.04
					velocity = Vector3.ZERO
					frictionless_drift = false
				elif ek.keycode == KEY_3:
					origin.position = Vector3(0.0, 0.15, 0.45)
					origin.rotation = Vector3(0.0, PI, 0.0)
					camera.rotation = Vector3.ZERO
					_look_yaw = PI
					_look_pitch = 0.0
					velocity = Vector3.ZERO
					frictionless_drift = false


func _is_key_down(kc: Key) -> bool:
	return Input.is_key_pressed(kc) or Input.is_physical_key_pressed(kc) or float(_key_tap_timers.get(kc, 0.0)) > 0.0


func _get_virtual_hand_world(side: String) -> Vector3:
	var lateral := -0.18 if side == "left" else 0.18
	var base_world := (
		camera.global_position
		+ (-camera.global_basis.z) * VIRTUAL_REACH_DIST
		+ camera.global_basis.x * lateral
		- camera.global_basis.y * 0.08
	)
	var offset := _virtual_left_offset if side == "left" else _virtual_right_offset
	return base_world + origin.global_basis * offset


func _apply_human_look(yaw_delta: float, pitch_delta: float) -> void:
	if absf(yaw_delta) < 0.00001 and absf(pitch_delta) < 0.00001:
		return
	_human_look_used = true
	if absf(yaw_delta) > 0.001 or absf(pitch_delta) > 0.001:
		player_input_activity.emit()
	if _desktop_mode:
		_look_yaw += yaw_delta
		_look_pitch = clampf(_look_pitch + pitch_delta, deg_to_rad(-75.0), deg_to_rad(75.0))
		origin.rotation.y = _look_yaw
		camera.rotation.x = _look_pitch
	else:
		# In OpenXR emulator mode, rotate the rig origin around camera XZ so HMD head pose isn't fought.
		if absf(yaw_delta) > 0.00001:
			var pivot := camera.global_position
			var off := origin.global_position - pivot
			origin.rotate_y(yaw_delta)
			origin.global_position = pivot + off.rotated(Vector3.UP, yaw_delta)
		if absf(pitch_delta) > 0.00001:
			_look_pitch = clampf(_look_pitch + pitch_delta, deg_to_rad(-55.0), deg_to_rad(55.0))
			# Keep head pitch offset subtle via origin tilt only if explicitly requested in desktop preview.


func _physics_process(delta: float) -> void:
	_clock += delta
	_snap_cooldown = maxf(0.0, _snap_cooldown - delta)
	_wall_hit_log_cooldown = maxf(0.0, _wall_hit_log_cooldown - delta)
	_reset_cooldown = maxf(0.0, _reset_cooldown - delta)

	for kc in _key_tap_timers.keys():
		_key_tap_timers[kc] = maxf(0.0, float(_key_tap_timers[kc]) - delta)

	if _xr_active and not _xr_recentered:
		if _xr_session_ready or _clock >= 0.6:
			_xr_recenter_frames += 1
			if _xr_recenter_frames >= 6:
				recenter_to_spawn()
				_xr_recentered = true

	var inp := _read_inputs(delta)
	_step_locomotion(delta, inp)


func _read_inputs(delta: float) -> Dictionary:
	var stick_move := Vector2.ZERO
	var vert_thrust := 0.0
	var brake := false
	var reset_req := false
	var snap_dir := 0
	var l_grip := false
	var r_grip := false
	var use_virtual_left := false
	var use_virtual_right := false
	var mouse_delta := _pending_mouse_delta
	_pending_mouse_delta = Vector2.ZERO
	var pad_look := Vector2.ZERO

	if _verify_active:
		if _xr_active and not _xr_recentered:
			return {
				"stick": Vector2.ZERO,
				"vert": 0.0,
				"brake": false,
				"reset": false,
				"snap": 0,
				"left_grip": false,
				"right_grip": false,
				"left_pos": origin.to_global(_verify_left_pos),
				"right_pos": origin.to_global(_verify_right_pos),
				"left_local": _verify_left_pos,
				"right_local": _verify_right_pos,
				"left_virtual": false,
				"right_virtual": false,
			}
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
			if seg.has("gamepad_stick"):
				var gsv: Array = seg["gamepad_stick"]
				stick_move += Vector2(float(gsv[0]), float(gsv[1]))
			vert_thrust = float(seg.get("vert", 0.0))
			brake = bool(seg.get("brake", false)) or bool(seg.get("gamepad_a", false))
			reset_req = bool(seg.get("reset", false))
			snap_dir = int(seg.get("snap", 0))
			l_grip = bool(seg.get("left_grip", false)) or bool(seg.get("lmb", false)) or bool(seg.get("gamepad_lt", false))
			r_grip = bool(seg.get("right_grip", false)) or bool(seg.get("rmb", false)) or bool(seg.get("gamepad_rt", false))
			if seg.has("mouse_grab_delta"):
				var mgd: Array = seg["mouse_grab_delta"]
				mouse_delta = Vector2(float(mgd[0]), float(mgd[1]))
			if seg.has("lmb") or seg.has("gamepad_lt"):
				use_virtual_left = true
			if seg.has("rmb") or seg.has("gamepad_rt"):
				use_virtual_right = true
			if seg.has("look_yaw_set_deg"):
				var target_rad := deg_to_rad(float(seg["look_yaw_set_deg"]))
				var delta_yaw := target_rad - _look_yaw
				_look_yaw = target_rad
				var pivot := camera.global_position
				var off := origin.global_position - pivot
				origin.rotate_y(delta_yaw)
				origin.global_position = pivot + off.rotated(Vector3.UP, delta_yaw)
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

		if use_virtual_left:
			if _hands["left"]["grabbing"] and l_grip:
				var d_cam_l := (camera.basis.x * mouse_delta.x + camera.basis.z * mouse_delta.y) * MOUSE_PULL_SENS
				_virtual_left_offset += d_cam_l
			else:
				_virtual_left_offset = Vector3.ZERO
			_verify_left_pos = origin.to_local(_get_virtual_hand_world("left"))
		if use_virtual_right:
			if _hands["right"]["grabbing"] and r_grip:
				var d_cam_r := (camera.basis.x * mouse_delta.x + camera.basis.z * mouse_delta.y) * MOUSE_PULL_SENS
				_virtual_right_offset += d_cam_r
			else:
				_virtual_right_offset = Vector3.ZERO
			_verify_right_pos = origin.to_local(_get_virtual_hand_world("right"))

		# Hide floating virtual glove proxy when not actively gripping a rail
		left_ctrl.position = _verify_left_pos
		left_ctrl.visible = _hands["left"]["grabbing"]
		right_ctrl.position = _verify_right_pos
		right_ctrl.visible = _hands["right"]["grabbing"]
		return {
			"stick": stick_move.limit_length(1.0),
			"vert": clampf(vert_thrust, -1.0, 1.0),
			"brake": brake,
			"reset": reset_req,
			"snap": snap_dir,
			"left_grip": l_grip,
			"right_grip": r_grip,
			"left_pos": origin.to_global(_verify_left_pos),
			"right_pos": origin.to_global(_verify_right_pos),
			"left_local": _virtual_left_offset if use_virtual_left else _verify_left_pos,
			"right_local": _virtual_right_offset if use_virtual_right else _verify_right_pos,
			"left_virtual": use_virtual_left,
			"right_virtual": use_virtual_right,
		}

	# --- 1. OpenXR controller input (untouched!) ---
	var l_xr_active := left_ctrl.get_is_active()
	var r_xr_active := right_ctrl.get_is_active()
	var l_stick := left_ctrl.get_vector2(&"primary") if l_xr_active else Vector2.ZERO
	var r_stick := right_ctrl.get_vector2(&"primary") if r_xr_active else Vector2.ZERO
	if l_stick.length() > STICK_DEADZONE:
		stick_move += l_stick
	if r_stick.length() > STICK_DEADZONE:
		if not l_xr_active:
			stick_move += r_stick
		else:
			vert_thrust += r_stick.y

	var l_xr_grip := l_xr_active and (left_ctrl.get_float(&"grip") > 0.45 or left_ctrl.is_button_pressed(&"grip_click"))
	var r_xr_grip := r_xr_active and (right_ctrl.get_float(&"grip") > 0.45 or right_ctrl.is_button_pressed(&"grip_click"))
	l_grip = l_xr_grip
	r_grip = r_xr_grip

	brake = (
		(l_xr_active and (left_ctrl.is_button_pressed(&"ax_button") or left_ctrl.is_button_pressed(&"by_button")))
		or (r_xr_active and (right_ctrl.is_button_pressed(&"ax_button") or right_ctrl.is_button_pressed(&"by_button")))
	)
	if (l_xr_active and left_ctrl.is_button_pressed(&"menu_button")) or (r_xr_active and right_ctrl.is_button_pressed(&"menu_button")):
		reset_req = true

	if _snap_cooldown <= 0.0:
		if l_xr_active and left_ctrl.is_button_pressed(&"primary_click"):
			snap_dir = -1
		elif r_xr_active and right_ctrl.is_button_pressed(&"primary_click"):
			snap_dir = -1 if r_stick.x < -0.3 else 1

	# --- 2. Human Keyboard / Mouse input (active on BOTH desktop and emulator!) ---
	if _is_key_down(KEY_W):
		stick_move.y += 1.0
	if _is_key_down(KEY_S):
		stick_move.y -= 1.0
	if _is_key_down(KEY_D):
		stick_move.x += 1.0
	if _is_key_down(KEY_A):
		stick_move.x -= 1.0
	if _is_key_down(KEY_E):
		vert_thrust += 1.0
	if _is_key_down(KEY_Q):
		vert_thrust -= 1.0
	if _is_key_down(KEY_SPACE):
		brake = true
	if _is_key_down(KEY_R):
		reset_req = true
	if _snap_cooldown <= 0.0:
		if Input.is_key_pressed(KEY_LEFT):
			snap_dir = -1
		elif Input.is_key_pressed(KEY_RIGHT):
			snap_dir = 1

	var human_l_grip := _mouse_lmb
	var human_r_grip := _mouse_rmb

	# --- 3. Xbox Gamepad input (all connected joypads) ---
	for joy_id in Input.get_connected_joypads():
		var j_lx := Input.get_joy_axis(joy_id, JOY_AXIS_LEFT_X)
		var j_ly := -Input.get_joy_axis(joy_id, JOY_AXIS_LEFT_Y)
		var j_lvec := Vector2(j_lx, j_ly)
		if j_lvec.length() > GAMEPAD_DEADZONE:
			stick_move += j_lvec

		var j_rx := Input.get_joy_axis(joy_id, JOY_AXIS_RIGHT_X)
		var j_ry := Input.get_joy_axis(joy_id, JOY_AXIS_RIGHT_Y)
		var j_rvec := Vector2(j_rx, j_ry)
		if j_rvec.length() > GAMEPAD_DEADZONE:
			pad_look += j_rvec

		if Input.get_joy_axis(joy_id, JOY_AXIS_TRIGGER_LEFT) > 0.45:
			human_l_grip = true
		if Input.get_joy_axis(joy_id, JOY_AXIS_TRIGGER_RIGHT) > 0.45:
			human_r_grip = true
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_A):
			brake = true
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_START):
			reset_req = true
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_RIGHT_SHOULDER):
			vert_thrust += 1.0
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_LEFT_SHOULDER):
			vert_thrust -= 1.0
		if _snap_cooldown <= 0.0 and Input.is_joy_button_pressed(joy_id, JOY_BUTTON_RIGHT_STICK):
			snap_dir = -1 if j_rx < -0.3 else 1

	# Decide whether left/right hand uses physical OpenXR pose or virtual look-ray hand.
	if human_l_grip or not l_xr_active:
		use_virtual_left = true
		l_grip = l_grip or human_l_grip
	if human_r_grip or not r_xr_active:
		use_virtual_right = true
		r_grip = r_grip or human_r_grip

	# While holding LMB/RMB/LT/RT on a rail, mouse / right-stick drives the gripped hand pull!
	var any_virtual_grabbing: bool = (
		(use_virtual_left and bool(_hands["left"]["grabbing"]) and l_grip)
		or (use_virtual_right and bool(_hands["right"]["grabbing"]) and r_grip)
	)
	if any_virtual_grabbing:
		var pull_local := Vector3.ZERO
		if mouse_delta.length_squared() > 0.0:
			pull_local += (camera.basis.x * mouse_delta.x + camera.basis.z * mouse_delta.y) * MOUSE_PULL_SENS
		if pad_look.length() > 0.0:
			pull_local += (camera.basis.x * pad_look.x + camera.basis.z * pad_look.y) * GAMEPAD_PULL_SPEED * delta
		if use_virtual_left and _hands["left"]["grabbing"] and l_grip:
			_virtual_left_offset = _virtual_left_offset + pull_local
		if use_virtual_right and _hands["right"]["grabbing"] and r_grip:
			_virtual_right_offset = _virtual_right_offset + pull_local
	else:
		_virtual_left_offset = Vector3.ZERO
		_virtual_right_offset = Vector3.ZERO
		# Look rotation when NOT gripping a rail
		var yaw_d := -mouse_delta.x * MOUSE_LOOK_SENS - pad_look.x * GAMEPAD_LOOK_SENS * delta
		var pitch_d := -mouse_delta.y * MOUSE_LOOK_SENS - pad_look.y * GAMEPAD_LOOK_SENS * delta
		_apply_human_look(yaw_d, pitch_d)

	var l_pos := _get_virtual_hand_world("left") if use_virtual_left else left_ctrl.global_position
	var r_pos := _get_virtual_hand_world("right") if use_virtual_right else right_ctrl.global_position
	var l_loc := (
		_virtual_left_offset if (use_virtual_left and _hands["left"]["grabbing"])
		else (origin.to_local(l_pos) if use_virtual_left else left_ctrl.position)
	)
	var r_loc := (
		_virtual_right_offset if (use_virtual_right and _hands["right"]["grabbing"])
		else (origin.to_local(r_pos) if use_virtual_right else right_ctrl.position)
	)

	# Virtual glove visuals: completely hidden when idle (human play uses the clean crosshair-less window view
	# and rail blue hover glow), visible only when actively gripping or driven by physical OpenXR tracking!
	if use_virtual_left and not l_xr_active:
		left_ctrl.position = origin.to_local(l_pos)
		left_ctrl.visible = _hands["left"]["grabbing"]
	else:
		left_ctrl.visible = true
	if use_virtual_right and not r_xr_active:
		right_ctrl.position = origin.to_local(r_pos)
		right_ctrl.visible = _hands["right"]["grabbing"]
	else:
		right_ctrl.visible = true

	# Reset virtual grab offset to zero on initial grab frame so prev_local matches the first pull step!
	var l_hand_arg := l_loc
	var r_hand_arg := r_loc
	if use_virtual_left and not _hands["left"]["grabbing"]:
		_virtual_left_offset = Vector3.ZERO
		l_hand_arg = Vector3.ZERO
	if use_virtual_right and not _hands["right"]["grabbing"]:
		_virtual_right_offset = Vector3.ZERO
		r_hand_arg = Vector3.ZERO

	return {
		"stick": stick_move.limit_length(1.0),
		"vert": clampf(vert_thrust, -1.0, 1.0),
		"brake": brake,
		"reset": reset_req,
		"snap": snap_dir,
		"left_grip": l_grip,
		"right_grip": r_grip,
		"left_pos": l_pos,
		"right_pos": r_pos,
		"left_local": l_hand_arg,
		"right_local": r_hand_arg,
		"left_virtual": use_virtual_left,
		"right_virtual": use_virtual_right,
	}


func _step_locomotion(delta: float, inp: Dictionary) -> void:
	if bool(inp.get("reset", false)) and _reset_cooldown <= 0.0:
		player_input_activity.emit()
		reset_to_spawn("input")
		return

	var stick: Vector2 = inp["stick"]
	var vert: float = inp["vert"]
	var brake: bool = inp["brake"]
	var snap_dir: int = inp["snap"]
	var l_virt: bool = bool(inp.get("left_virtual", false))
	var r_virt: bool = bool(inp.get("right_virtual", false))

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
		_look_yaw += yaw_rad
		print("[FLOAT] snap_turn %+d deg" % int(-SNAP_TURN_DEG * snap_dir))

	# 2. Hand hover queries + handrail emissive highlight
	var hovered_ids: Array[String] = []
	var l_query := (
		registry.query_nearest_grab(inp["left_pos"], VIRTUAL_RAIL_REACH if l_virt else 0.34, VIRTUAL_SURF_REACH if l_virt else 0.24)
		if registry else {"hit": false}
	)
	var r_query := (
		registry.query_nearest_grab(inp["right_pos"], VIRTUAL_RAIL_REACH if r_virt else 0.34, VIRTUAL_SURF_REACH if r_virt else 0.24)
		if registry else {"hit": false}
	)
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
				var v_inst := d_world / delta
				samples.append({"t": _clock, "v": v_inst})
				while samples.size() > 0 and (_clock - float(samples[0]["t"])) > VEL_SAMPLE_WINDOW_SEC:
					samples.pop_front()
		elif not grip_down and h["grabbing"]:
			var samples: Array = h["vel_samples"]
			var avg := Vector3.ZERO
			var best_v := Vector3.ZERO
			var nonzero_count := 0
			for s_item in samples:
				if (_clock - float(s_item["t"])) <= VEL_SAMPLE_WINDOW_SEC:
					var sv: Vector3 = s_item["v"]
					if sv.length() > 0.05:
						avg += sv
						nonzero_count += 1
						if sv.length() > best_v.length():
							best_v = sv
			if nonzero_count > 0:
				avg /= float(nonzero_count)
				# Blend recent average with peak flick inside the 140 ms window for crisp push-off feel.
				release_vel += avg.lerp(best_v, 0.35)
			released_any = true
			released_id = h["grab_id"]
			h["grabbing"] = false
			h["grab_id"] = ""
			h["grab_kind"] = ""
			h["grab_label"] = ""
			h["vel_samples"].clear()
			if side == "left":
				_virtual_left_offset = Vector3.ZERO
			else:
				_virtual_right_offset = Vector3.ZERO

	var is_grabbing: bool = _hands["left"]["grabbing"] or _hands["right"]["grabbing"]
	var is_anchored: bool = is_grabbing or is_seated
	if is_anchored:
		if is_grabbing:
			origin.position += pull_delta
		velocity = Vector3.ZERO
		frictionless_drift = false
		_ambient_stall_timer = 0.0
	elif released_any and was_grabbing:
		var push_v := (release_vel * PUSH_GAIN).limit_length(PUSH_MAX_SPEED)
		if push_v.length() > 0.08:
			velocity = push_v
			frictionless_drift = true
		print("[FLOAT] RELEASE id=%s push_speed=%.2f drift=%s" % [released_id, velocity.length(), str(frictionless_drift)])
		rail_released.emit(released_id, velocity.length())
		active_rail_label = "NO RAIL"

	if not is_grabbing:
		if bool(r_query.get("hit", false)):
			active_rail_label = str(r_query["label"]).to_upper()
		elif bool(l_query.get("hit", false)):
			active_rail_label = str(l_query["label"]).to_upper()
		else:
			active_rail_label = "NO RAIL"

	# 4. Drift thrust in look frame + ambient free-float drift (when neither seated nor grabbing a rail)
	if not is_anchored:
		if brake:
			velocity = velocity.move_toward(Vector3.ZERO, BRAKE_DECEL * delta)
			_ambient_stall_timer = 0.0
			if velocity.length() < 0.02:
				velocity = Vector3.ZERO
				frictionless_drift = false
		elif stick.length() > STICK_DEADZONE or absf(vert) > STICK_DEADZONE:
			frictionless_drift = false
			_ambient_stall_timer = 0.0
			var fwd := -camera.global_basis.z
			var right := camera.global_basis.x
			var thrust_dir := fwd * stick.y + right * stick.x + Vector3.UP * vert
			if thrust_dir.length() > 1.0:
				thrust_dir = thrust_dir.normalized()
			velocity = (velocity + thrust_dir * STICK_ACCEL * delta).limit_length(STICK_MAX_SPEED)
		else:
			if not frictionless_drift:
				velocity = velocity * exp(-STICK_DAMPING * delta)
				if velocity.length() < 0.01:
					velocity = Vector3.ZERO
			if velocity.length() < AMBIENT_MIN_SPEED:
				_ambient_stall_timer += delta
				if _ambient_stall_timer >= AMBIENT_STALL_SEC:
					_ambient_stall_timer = 0.0
					velocity = _compute_ambient_drift_velocity()
					frictionless_drift = true
			else:
				_ambient_stall_timer = 0.0

		origin.position += velocity * delta

	# 5. Soft collision / bounce with cabin bounds + crew seats (no clipping, no wedging)
	_enforce_cabin_bounds(is_anchored)


func _compute_ambient_drift_velocity() -> Vector3:
	_ambient_kick_count += 1
	var head := camera.global_position
	var max_r := (registry.cabin_radius if registry else HandrailRegistry.DEFAULT_CABIN_RADIUS) - WALL_CLEARANCE
	var max_y := (registry.cabin_height if registry else HandrailRegistry.DEFAULT_CABIN_HEIGHT) - CEIL_HEAD_MARGIN

	var fwd_flat := Vector3(-camera.global_basis.z.x, 0.0, -camera.global_basis.z.z)
	if fwd_flat.length_squared() < 0.001:
		fwd_flat = Vector3(0.0, 0.0, -1.0)
	else:
		fwd_flat = fwd_flat.normalized()

	var yaw_var := sin(_clock * 0.23 + float(_ambient_kick_count) * 1.618) * deg_to_rad(32.0)
	var horiz := fwd_flat.rotated(Vector3.UP, yaw_var)
	var vy := sin(_clock * 0.17 + float(_ambient_kick_count) * 2.1) * 0.14 + clampf((1.80 - head.y) * 0.15, -0.16, 0.16)
	var dir := Vector3(horiz.x, vy, horiz.z).normalized()

	# Anti-wedge boundary guard so ambient kicks always pull cleanly into open cabin volume
	var hvec := Vector2(head.x, head.z)
	var r := hvec.length()
	if r > max_r - 0.45 and r > 0.001:
		var inward := Vector3(-hvec.x / r, 0.0, -hvec.y / r)
		var dot_in := dir.dot(inward)
		if dot_in < 0.45:
			dir = (dir + inward * (0.45 - dot_in)).normalized()
	if head.y < FLOOR_HEAD_MIN + 0.25 and dir.y < 0.15:
		dir.y = 0.15
		dir = dir.normalized()
	elif head.y > max_y - 0.25 and dir.y > -0.15:
		dir.y = -0.15
		dir = dir.normalized()

	var spd := lerpf(AMBIENT_SPEED_MIN, AMBIENT_SPEED_MAX, 0.5 + 0.5 * sin(_clock * 0.31 + float(_ambient_kick_count) * 1.1))
	print("[FLOAT] AMBIENT_DRIFT kick=%d speed=%.2f dir=(%.2f,%.2f,%.2f)" % [_ambient_kick_count, spd, dir.x, dir.y, dir.z])
	return dir * spd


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


func _bounce_velocity(normal: Vector3, is_anchored: bool) -> void:
	if is_anchored:
		velocity = Vector3.ZERO
		return
	var speed_in := velocity.length()
	if speed_in >= 0.02:
		var vn := velocity.dot(normal)
		if vn < 0.0:
			velocity = (velocity - normal * (2.0 * vn)) * FREE_BOUNCE_RETAIN
		else:
			velocity = velocity * FREE_BOUNCE_RETAIN
		var min_inward := minf(maxf(speed_in * 0.35, MIN_BOUNCE_NORMAL), 0.14)
		var v_in := velocity.dot(normal)
		if v_in < min_inward:
			velocity += normal * (min_inward - v_in)


func _enforce_cabin_bounds(is_anchored: bool = false) -> void:
	var head := camera.global_position
	var max_r := (registry.cabin_radius if registry else HandrailRegistry.DEFAULT_CABIN_RADIUS) - WALL_CLEARANCE
	var max_y := (registry.cabin_height if registry else HandrailRegistry.DEFAULT_CABIN_HEIGHT) - CEIL_HEAD_MARGIN
	var correction := Vector3.ZERO
	var hit_label := ""
	var speed_in_before := velocity.length()
	var pad := 0.0 if is_anchored else 0.015

	var hvec := Vector2(head.x, head.z)
	var r := hvec.length()
	if r > max_r:
		var n2 := hvec / r
		var push_r := (r - max_r) + pad
		correction.x -= n2.x * push_r
		correction.z -= n2.y * push_r
		var inward := Vector3(-n2.x, 0.0, -n2.y)
		_bounce_velocity(inward, is_anchored)
		hit_label = "wall"

	if head.y < FLOOR_HEAD_MIN:
		correction.y += (FLOOR_HEAD_MIN - head.y) + pad
		_bounce_velocity(Vector3.UP, is_anchored)
		hit_label = "floor"
	elif head.y > max_y:
		correction.y -= (head.y - max_y) + pad
		_bounce_velocity(Vector3.DOWN, is_anchored)
		hit_label = "ceiling"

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
				var push_s := (sr - d) + pad
				correction.x += nx * push_s
				correction.z += nz * push_s
				_bounce_velocity(Vector3(nx, 0.0, nz), is_anchored)
				hit_label = "seat"

	if correction.length_squared() > 0.0:
		origin.position += correction
		if not hit_label.is_empty() and _wall_hit_log_cooldown <= 0.0:
			_wall_hit_log_cooldown = 0.5
			var post_head := camera.global_position
			print("[FLOAT] SOFT_BOUNCE hit=%s speed_in=%.2f speed_out=%.2f head=(%.2f,%.2f,%.2f) r=%.2f max_r=%.2f" % [
				hit_label, speed_in_before, velocity.length(), post_head.x, post_head.y, post_head.z,
				Vector2(post_head.x, post_head.z).length(), max_r
			])
