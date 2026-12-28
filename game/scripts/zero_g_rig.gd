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
const STICK_ACCEL := 0.60             # m/s^2 slow ISS-pace zero-g thrust
const STICK_MAX_SPEED := 0.90         # m/s
const PUSH_GAIN := 0.35               # slow ISS-pace push-off multiplier
const PUSH_MAX_SPEED := 0.80          # m/s hard cap
const BRAKE_DECEL := 3.60             # m/s^2
const SNAP_TURN_DEG := 30.0
const WALL_CLEARANCE := 0.36          # keeps head <= 3.54 m inside 3.90 m hull
const PLAYER_FIXTURE_RADIUS := 0.32   # player collision sphere against interior fixtures
const FLOOR_HEAD_MIN := 0.48
const CEIL_HEAD_MARGIN := 0.35
const FREE_BOUNCE_RETAIN := 0.70      # true mirror bounce retaining 70% speed
const AMBIENT_MIN_SPEED := 0.05       # m/s standstill threshold for ambient push
const AMBIENT_STALL_SEC := 2.0        # seconds at standstill while free before ONE gentle push
const AMBIENT_PUSH_SPEED := 0.22      # m/s, exact facing direction

const FS_DIST := 0.80                 # fullscreen touchscreen distance from head
const FS_SIZE := Vector2(1.18, 0.7375)
const DISPLAY_RAY_MAX_DIST := 5.5

const MOUSE_LOOK_SENS := 0.0026
const MOUSE_PULL_SENS := 0.0022
const GAMEPAD_LOOK_SENS := 1.95       # rad/s
const GAMEPAD_PULL_SPEED := 1.45      # m/s hand pull speed while LT/RT held
const VIRTUAL_REACH_DIST := 0.65      # ahead of camera look ray for mouse/gamepad grab
const VIRTUAL_RAIL_REACH := 0.58      # generous grab volume along look ray
const VIRTUAL_SURF_REACH := 0.40
const CLICK_GRAB_MAX_DIST := 4.0      # LMB/RMB pointer raycast grab range (m)
const KEY_GRAB_REACH := 2.2           # F keyboard nearest-rail grab reach (m)
const XR_RAY_LEVER := 1.15            # virtual lever arm for VR clicker aim-ray pull/push
const VEL_SAMPLE_WINDOW_SEC := 0.14   # retains push velocity across natural pre-release pause

var origin: XROrigin3D
var camera: XRCamera3D
var left_ctrl: XRController3D
var right_ctrl: XRController3D

var registry: HandrailRegistry
var fixture_colliders: Array[Dictionary] = []
var displays: Array[Node] = []

var velocity: Vector3 = Vector3.ZERO
var frictionless_drift := false
var is_seated := false                # seated = anchored (no ambient drift, no bounce)
var is_belted := false                # seated start seatbelt lock (look free, translation blocked)
var active_rail_label := "NO RAIL"

signal movement_blocked_by_belt
signal buckle_clicked
signal crew_clicked(crew_id: String)
signal seat_belted(seat: Dictionary)
var external_sink_active := false

var _left_visual: MeshInstance3D
var _right_visual: MeshInstance3D
var _left_ring_mat: StandardMaterial3D
var _right_ring_mat: StandardMaterial3D
var _left_laser: MeshInstance3D
var _right_laser: MeshInstance3D
var _left_laser_mat: StandardMaterial3D
var _right_laser_mat: StandardMaterial3D
var _mat_glove: StandardMaterial3D

var _hands := {}
var _snap_cooldown: float = 0.0
var _desktop_mode := false
const OPTIMUS_PLAYER_SCRIPT = preload("res://optimus_player/optimus_player.gd")
var _robot: Node3D = null
var _xr_active := false
var _xr_session_ready := false
var _xr_recentered := false
var _xr_recenter_frames: int = 0
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _seat_yaw: float = 0.0
var _belted_yaw_off: float = 0.0
var _belted_pitch_off: float = -0.05
const BELTED_MAX_YAW_RAD := deg_to_rad(120.0)
const BELTED_MAX_PITCH_RAD := deg_to_rad(60.0)
var shared_look := SharedLook.new()
var shared_interact := SharedInteract.new()
var shared_carry := SharedCarry.new()
var _glide_display: Node = null
var _human_look_used := false
var _pending_mouse_delta := Vector2.ZERO
var _mouse_lmb := false
var _mouse_rmb := false
var _pointer_pos := Vector2.ZERO
var _has_pointer_pos := false
var _saw_mouse_event := false
var _touch_lmb := false
var _key_tap_timers: Dictionary = {}   # brief pulse so Android keyevent injects register cleanly
var _virtual_left_offset := Vector3.ZERO
var _virtual_right_offset := Vector3.ZERO
var _last_hit_log_times: Dictionary = {}
var _ambient_stall_timer: float = 0.0
var _ambient_kick_count: int = 0
var _ambient_drift_suppressed := false
var _reset_cooldown: float = 0.0
var _clock: float = 0.0

# Universal fullscreen glassmorphic display overlay (floats with head; never alters motion)
var _fs_overlay: GlassMonitorOverlay

var tunnel_bounds_enabled := false
var tunnel_orion_hatch_open := false
var tunnel_hls_hatch_open := false
var spawn_head_override: Variant = null
var _capsule_ref: Node3D = null
var _held_capsule_ctrl := ""
var seat_targets: Array[Dictionary] = []
var seated_id := ""
var _seat_eye_world := Vector3.ZERO
var _seat_robot_pos := Vector3.ZERO
var _seat_forward := Vector3.FORWARD
var _seat_glide_start := Vector3.ZERO
var _seat_glide_t: float = 1.0
var _belt_hint_cd := 0.0
var _buckle_world := Vector3.ZERO
var _buckle_radius := 0.28
var _tunnel_max_speed := 0.0
var _was_in_tunnel := false
var _tunnel_pose_timer := 0.0
var _last_tunnel_slide_dir := 0
var _outside_vehicle_timer := 0.0
var _outside_prompt_logged := false
var _active_probe_tag := ""
var _tunnel_inserting := false
var _tunnel_insert_side := ""
var _insert_stage := 0
var _insert_wp1 := Vector3.ZERO
var _insert_wp2 := Vector3.ZERO
var _insert_min_radial := 0.0
var _insert_max_hatch_radial := 0.0
var _tunnel_rail_latched := false
var _tunnel_travel_dir := -1
var _hud_banner_lbl: Label3D
var _visor_comm_lbl: Label3D
var _visor_comm_timer := 0.0
var _crew_targets: Array[Dictionary] = []
var _tunnel_hint_shown := false
var _hud_hint_timer := 0.0

var _prev_lmb_tap := false
var _prev_r_trig_tap := false
var _prev_l_trig_tap := false
var _prev_pad_a_tap := false
var _prev_esc_tap := false
var _display_consumed_lmb := false
var _display_consumed_r_trig := false
var _display_consumed_l_trig := false
var _display_consumed_pad_a := false
var _esc_tap_timer: float = 0.0

# Opt-in verification driver (only active if user://verify_input.json exists on device)
var _verify_active := false
var _verify_events: Array = []
var _verify_time: float = 0.0
var _verify_fired_marks: Dictionary = {}
var _verify_last_seg_idx: int = -1
var _verify_left_pos := Vector3(-0.24, 1.30, -0.38)
var _verify_right_pos := Vector3(0.24, 1.30, -0.38)


func build(handrail_registry: HandrailRegistry, colliders: Array[Dictionary]) -> void:
	registry = handrail_registry
	fixture_colliders = colliders

	origin = XROrigin3D.new()
	origin.name = "XROrigin3D"
	if spawn_head_override is Vector3:
		var sh: Vector3 = spawn_head_override
		origin.position = Vector3(sh.x, sh.y - 1.70, sh.z)
	else:
		origin.position = SPAWN_ORIGIN
	add_child(origin)

	camera = XRCamera3D.new()
	camera.name = "XRCamera3D"
	camera.position = Vector3(0.0, 1.70, 0.0) # desktop eye height; OpenXR overrides in HMD
	camera.current = true
	camera.near = 0.05
	camera.far = 5000.0 # covers real NASA LOLA terrain + horizon skirt + Earth + stars
	camera.cull_mask = 1048575 # OptimusPlayer moves head/neck to layer 20 and culls it from FP camera
	origin.add_child(camera)
	preload("res://scripts/visor_sheen.gd").attach(camera, 1)

	_robot = OPTIMUS_PLAYER_SCRIPT.new()
	_robot.name = "CabinOptimusPlayer"
	add_child(_robot)
	_robot.first_person_camera = camera
	_robot.set_first_person(true)

	_mat_glove = StandardMaterial3D.new()
	_mat_glove.albedo_color = Color(0.90, 0.92, 0.95)
	_mat_glove.roughness = 0.62
	_mat_glove.metallic = 0.05

	var lv := _make_hand("left_hand", Color(0.32, 0.56, 0.80))
	left_ctrl = lv["ctrl"]
	_left_visual = lv["mesh"]
	_left_ring_mat = lv["ring_mat"]
	_left_laser = lv["laser"]
	_left_laser_mat = lv["laser_mat"]

	var rv := _make_hand("right_hand", Color(0.32, 0.56, 0.80))
	right_ctrl = rv["ctrl"]
	_right_visual = rv["mesh"]
	_right_ring_mat = rv["ring_mat"]
	_right_laser = rv["laser"]
	_right_laser_mat = rv["laser_mat"]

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

	_build_fullscreen_overlay()
	_load_verify_script_if_present()


func set_displays(list: Array) -> void:
	displays.clear()
	for d in list:
		if d is Node:
			displays.append(d)


func set_tunnel_traverse(enabled: bool, orion_open: bool, hls_open: bool) -> void:
	tunnel_bounds_enabled = enabled
	tunnel_orion_hatch_open = orion_open
	tunnel_hls_hatch_open = hls_open


func set_axial_tunnel_state(enabled: bool, orion_open: bool, hls_open: bool) -> void:
	tunnel_bounds_enabled = enabled
	tunnel_orion_hatch_open = orion_open
	tunnel_hls_hatch_open = hls_open


func _in_tunnel_zone(y: float) -> bool:
	return tunnel_bounds_enabled and y >= 4.20 and y < 6.40 and Vector2(camera.global_position.x, camera.global_position.z).length() <= 0.48


func _is_inside_any_interior_zone(p: Vector3) -> bool:
	if p.y >= -0.05 and p.y <= 4.25 and Vector2(p.x, p.z).length() <= 3.95:
		return true
	if tunnel_bounds_enabled:
		if p.y >= 4.15 and p.y < 6.48 and Vector2(p.x, p.z).length() <= 0.48:
			return true
		if p.y >= 6.40 and p.y <= 9.80 and Vector2(p.x, p.z - 0.55).length() <= 2.15:
			return true
	return false


func _is_far_outside_vehicle(p: Vector3) -> bool:
	if p.y >= -0.70 and p.y <= 4.85 and Vector2(p.x, p.z).length() <= 4.60:
		return false
	if tunnel_bounds_enabled:
		if p.y >= 3.80 and p.y <= 6.90 and Vector2(p.x, p.z).length() <= 1.15:
			return false
		if p.y >= 6.00 and p.y <= 10.40 and Vector2(p.x, p.z - 0.55).length() <= 2.80:
			return false
	return true


func _get_orion_station(z_cap: float) -> Array:
	const ST := [
		[-2.00, 0.66, 0.66, 1.50, 2.0],
		[-1.45, 1.15, 0.95, 1.22, 2.4],
		[-0.85, 1.68, 1.22, 0.98, 2.8],
		[0.00, 1.90, 1.30, 0.92, 3.0],
		[0.90, 1.95, 1.32, 0.92, 3.0],
		[1.35, 1.75, 1.20, 0.92, 3.0],
	]
	var zc := clampf(z_cap, -2.00, 1.35)
	for i in range(ST.size() - 1):
		var a: Array = ST[i]
		var b: Array = ST[i + 1]
		if zc <= float(b[0]):
			var t := inverse_lerp(float(a[0]), float(b[0]), zc)
			return [
				lerpf(float(a[1]), float(b[1]), t),
				lerpf(float(a[2]), float(b[2]), t),
				lerpf(float(a[3]), float(b[3]), t),
				lerpf(float(a[4]), float(b[4]), t),
			]
	return [1.75, 1.20, 0.92, 3.0]


func is_on_tunnel_rail() -> bool:
	return (_hands["left"]["grabbing"] and _hands["left"]["grab_id"] == "tunnel_center_rail") or (_hands["right"]["grabbing"] and _hands["right"]["grab_id"] == "tunnel_center_rail")


func set_capsule_ref(cap: Node3D) -> void:
	_capsule_ref = cap


func set_seat_targets(list: Array[Dictionary]) -> void:
	seat_targets = list


func _build_fullscreen_overlay() -> void:
	_fs_overlay = GlassMonitorOverlay.new()
	add_child(_fs_overlay)
	_fs_overlay.build(camera)
	_hud_banner_lbl = Label3D.new()
	_hud_banner_lbl.name = "RigGlassHudPrompt"
	_hud_banner_lbl.double_sided = false
	_hud_banner_lbl.pixel_size = 0.0014
	_hud_banner_lbl.font_size = 24
	_hud_banner_lbl.modulate = Color(0.86, 0.94, 1.0, 0.96)
	_hud_banner_lbl.outline_modulate = Color(0.03, 0.06, 0.12, 0.92)
	_hud_banner_lbl.outline_size = 8
	_hud_banner_lbl.no_depth_test = true
	_hud_banner_lbl.render_priority = 40
	_hud_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud_banner_lbl.width = 520.0
	_hud_banner_lbl.position = Vector3(0.0, -0.22, -1.10)
	_hud_banner_lbl.visible = false
	camera.add_child(_hud_banner_lbl)

	_visor_comm_lbl = Label3D.new()
	_visor_comm_lbl.name = "RigVisorCommPrompt"
	_visor_comm_lbl.double_sided = false
	_visor_comm_lbl.pixel_size = 0.00125
	_visor_comm_lbl.font_size = 22
	_visor_comm_lbl.modulate = Color(0.55, 0.96, 1.0, 0.98)
	_visor_comm_lbl.outline_modulate = Color(0.03, 0.06, 0.12, 0.95)
	_visor_comm_lbl.outline_size = 8
	_visor_comm_lbl.no_depth_test = true
	_visor_comm_lbl.render_priority = 40
	_visor_comm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_visor_comm_lbl.width = 540.0
	_visor_comm_lbl.position = Vector3(0.0, 0.24, -1.10)
	_visor_comm_lbl.visible = false
	camera.add_child(_visor_comm_lbl)


func show_visor_comm(text: String, duration: float = 6.5) -> void:
	if _visor_comm_lbl:
		_visor_comm_lbl.text = text
		_visor_comm_lbl.visible = true
		_visor_comm_timer = duration


func set_crew_targets(targets: Array[Dictionary]) -> void:
	_crew_targets = targets


func show_tunnel_hint(text: String, duration: float = 5.0) -> void:
	if _hud_banner_lbl:
		_hud_banner_lbl.text = text
		_hud_banner_lbl.visible = true
		_hud_hint_timer = duration


func _start_tunnel_insert(side: String) -> void:
	for s_hand in ["left", "right"]:
		var hh: Dictionary = _hands[s_hand]
		hh["grabbing"] = false
		hh["grab_id"] = ""
		hh["grab_kind"] = ""
		hh["grab_label"] = ""
		hh["vel_samples"].clear()
	if _fs_overlay != null and _fs_overlay.is_open():
		_close_fullscreen_display("tunnel_insert")
	is_seated = false
	seated_id = ""
	_tunnel_rail_latched = false
	_tunnel_inserting = true
	_tunnel_insert_side = side
	_tunnel_travel_dir = -1 if side == "orion" else 1
	var hp := camera.global_position
	_insert_stage = 0
	_insert_wp1 = Vector3(0.0, maxf(hp.y, 6.62), 0.0) if side == "orion" else Vector3(0.0, clampf(hp.y, 3.55, 3.72), 0.0)
	_insert_wp2 = Vector3(0.0, 6.02, 0.0) if side == "orion" else Vector3(0.0, 4.48, 0.0)
	_insert_min_radial = Vector2(hp.x, hp.z).length()
	_insert_max_hatch_radial = 0.0
	velocity = Vector3.ZERO
	frictionless_drift = false
	_ambient_stall_timer = 0.0
	_ambient_drift_suppressed = true
	var cur_fwd := -camera.global_basis.z
	if Vector2(cur_fwd.x, cur_fwd.z).length_squared() > 0.0001:
		var cur_yaw := atan2(-cur_fwd.x, -cur_fwd.z)
		var d_yaw := wrapf(0.0 - cur_yaw, -PI, PI)
		var pivot := camera.global_position
		var off := origin.global_position - pivot
		origin.rotate_y(d_yaw)
		origin.global_position = pivot + off.rotated(Vector3.UP, d_yaw)
	if _desktop_mode:
		_look_yaw = 0.0
		_look_pitch = deg_to_rad(-28.0 if side == "orion" else 28.0)
		camera.rotation.x = _look_pitch
	print("[TUNNEL] INSERT side=%s from=(%.2f,%.2f,%.2f)" % [side, hp.x, hp.y, hp.z])


func _update_fullscreen_transform() -> void:
	if _fs_overlay:
		_fs_overlay.update_transform()


func _open_fullscreen_display(disp: Node, via: String) -> void:
	if _fs_overlay and disp:
		var vel_before := velocity.length()
		velocity = Vector3.ZERO
		frictionless_drift = false
		_ambient_stall_timer = 0.0
		_ambient_drift_suppressed = true
		print("[DISPLAY] GRAB_STOP display=%s vel_before=%.2f" % [str(disp.get("display_id")), vel_before])
		_fs_overlay.open(disp, via, 0.0, false)


func _close_fullscreen_display(reason: String) -> void:
	if _fs_overlay:
		_fs_overlay.close(reason, velocity.length(), frictionless_drift)


func set_desktop_fallback(enabled: bool) -> void:
	_desktop_mode = enabled
	_xr_active = not enabled


func on_xr_session_begun() -> void:
	_xr_session_ready = true
	_xr_recentered = false
	_xr_recenter_frames = 0


func recenter_to_spawn() -> void:
	if is_belted or is_seated:
		_seat_yaw = atan2(-_seat_forward.x, -_seat_forward.z)
		_belted_yaw_off = 0.0
		_belted_pitch_off = -0.05
		_look_yaw = _seat_yaw
		_look_pitch = _belted_pitch_off
		var belted_basis := Basis.from_euler(Vector3(0.0, _seat_yaw, 0.0)) * Basis(Vector3.RIGHT, _belted_pitch_off)
		if _desktop_mode:
			origin.rotation = Vector3(0.0, _seat_yaw, 0.0)
			camera.rotation = Vector3(_belted_pitch_off, 0.0, 0.0)
		else:
			origin.global_basis = belted_basis * camera.basis.inverse()
		origin.global_position = _seat_eye_world - (origin.global_basis * camera.position)
		velocity = Vector3.ZERO
		frictionless_drift = false
		return
	var hmd_fwd := -camera.basis.z
	var hmd_yaw := 0.0
	if Vector2(hmd_fwd.x, hmd_fwd.z).length_squared() > 0.001:
		hmd_yaw = atan2(-hmd_fwd.x, -hmd_fwd.z)
	origin.rotation = Vector3(0.0, -hmd_yaw, 0.0)
	var tgt_head: Vector3 = spawn_head_override if (spawn_head_override is Vector3) else SPAWN_HEAD_WORLD
	origin.position = tgt_head - (origin.basis * camera.position)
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
	is_seated = false
	seated_id = ""
	_seat_glide_t = 1.0
	_tunnel_inserting = false
	_tunnel_rail_latched = false
	_mouse_lmb = false
	_mouse_rmb = false
	_touch_lmb = false
	active_rail_label = "NO RAIL"
	if registry:
		registry.set_hovered_rails([])
	is_seated = false
	velocity = Vector3.ZERO
	frictionless_drift = false
	_ambient_stall_timer = 0.0
	_ambient_drift_suppressed = false
	_last_hit_log_times.clear()
	_display_consumed_lmb = false
	_display_consumed_r_trig = false
	_display_consumed_l_trig = false
	_display_consumed_pad_a = false
	if _fs_overlay != null and _fs_overlay.is_open():
		_close_fullscreen_display("reset")
	_reset_cooldown = 0.45
	_key_tap_timers[KEY_R] = 0.0
	_key_tap_timers[KEY_F] = 0.0

	var in_tunnel_now := _in_tunnel_zone(camera.global_position.y)
	if in_tunnel_now:
		var hy := camera.global_position.y
		var near_orion := hy >= 5.30
		var tgt_tunnel := Vector3(0.0, 6.05 if near_orion else 4.45, 0.0)
		origin.position += (tgt_tunnel - camera.global_position)
		_last_tunnel_slide_dir = 0
		print("[TUNNEL] RESET_NEAREST_END side=%s y=%.2f" % ["orion" if near_orion else "hls", camera.global_position.y])
		return

	if not _is_inside_any_interior_zone(camera.global_position):
		print("[RESCUE] RETURN_INSIDE from_zone=outside pos=(%.2f,%.2f,%.2f)" % [
			camera.global_position.x, camera.global_position.y, camera.global_position.z
		])
		_outside_vehicle_timer = 0.0
		_outside_prompt_logged = false
		if _hud_banner_lbl:
			_hud_banner_lbl.visible = false
		var tgt_cabin: Vector3 = SPAWN_HEAD_WORLD
		origin.position += (tgt_cabin - camera.global_position)
		return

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
		var tgt_head: Vector3 = spawn_head_override if (spawn_head_override is Vector3) else SPAWN_HEAD_WORLD
		origin.position = tgt_head - (origin.basis * camera.position)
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
	glove.visible = false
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
	ring.visible = false
	c.add_child(ring)

	var laser := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.004, 0.004, 1.0)
	laser.mesh = lm
	var laser_mat := StandardMaterial3D.new()
	laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	laser_mat.albedo_color = Color(0.24, 0.44, 0.68)
	laser.material_override = laser_mat
	laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	laser.visible = false
	c.add_child(laser)

	c.button_pressed.connect(func(n): print("[FLOAT] %s pressed %s" % [tracker, n]))
	return {"ctrl": c, "mesh": glove, "ring_mat": ring_mat, "laser": laser, "laser_mat": laser_mat}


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
		_saw_mouse_event = true
		_pointer_pos = mb.position
		_has_pointer_pos = true
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_lmb = mb.pressed
			print("[INPUT] mouse_lmb pressed=%s pos=(%.0f,%.0f)" % [str(mb.pressed), mb.position.x, mb.position.y])
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_rmb = mb.pressed
			print("[INPUT] mouse_rmb pressed=%s pos=(%.0f,%.0f)" % [str(mb.pressed), mb.position.x, mb.position.y])
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_saw_mouse_event = true
		_pointer_pos = mm.position
		_has_pointer_pos = true
		# Uncaptured hover only aims the click-to-grab raycast; accumulate pull/look delta only when captured or grabbing.
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _mouse_lmb or _mouse_rmb or _is_key_down(KEY_F):
			_pending_mouse_delta += mm.relative
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.index == 0:
			_pointer_pos = st.position
			_has_pointer_pos = true
			_touch_lmb = st.pressed
			print("[INPUT] screen_touch pressed=%s pos=(%.0f,%.0f)" % [str(st.pressed), st.position.x, st.position.y])
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == 0:
			_pointer_pos = sd.position
			_has_pointer_pos = true
			if _touch_lmb or is_belted:
				_pending_mouse_delta += sd.relative
	elif event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo:
			if ek.keycode == KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				_esc_tap_timer = 0.15
			elif ek.keycode == KEY_F:
				_key_tap_timers[KEY_F] = 0.25
				print("[INPUT] key_f pressed")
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


func _get_pointer_ray(override_norm: Variant = null) -> Dictionary:
	var ray_orig := camera.global_position
	var fwd := (-camera.global_basis.z).normalized()
	if override_norm is Vector2:
		var onv: Vector2 = override_norm
		var ndc_x := onv.x * 2.0 - 1.0
		var ndc_y := 1.0 - onv.y * 2.0
		var vp_sz := get_viewport().get_visible_rect().size
		var aspect := vp_sz.x / maxf(vp_sz.y, 1.0)
		var half_h := tan(deg_to_rad(camera.fov) * 0.5)
		var local_dir := Vector3(ndc_x * half_h * aspect, ndc_y * half_h, -1.0).normalized()
		return {"origin": ray_orig, "dir": (camera.global_basis * local_dir).normalized()}

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not _has_pointer_pos:
		return {"origin": ray_orig, "dir": fwd}

	var win_sz := Vector2(DisplayServer.window_get_size())
	var vp_rect := get_viewport().get_visible_rect().size
	var pos := _pointer_pos
	if win_sz.x > 1.0 and win_sz.y > 1.0 and vp_rect.x > 1.0 and vp_rect.y > 1.0:
		pos = Vector2(_pointer_pos.x / win_sz.x * vp_rect.x, _pointer_pos.y / win_sz.y * vp_rect.y)

	if _desktop_mode:
		var d_orig := camera.project_ray_origin(pos)
		var d_dir := camera.project_ray_normal(pos)
		if d_orig.is_finite() and d_dir.is_finite() and d_dir.length_squared() > 0.001:
			return {"origin": d_orig, "dir": d_dir.normalized()}

	# In OpenXR stereo, construct ray directly in camera.global_basis to avoid off-axis stereo frustum skew.
	var nx := (pos.x / maxf(vp_rect.x, 1.0)) * 2.0 - 1.0
	var ny := 1.0 - (pos.y / maxf(vp_rect.y, 1.0)) * 2.0
	var aspect_xr := vp_rect.x / maxf(vp_rect.y, 1.0)
	var half_h_xr := tan(deg_to_rad(camera.fov) * 0.5)
	var local_d := Vector3(nx * half_h_xr * aspect_xr, ny * half_h_xr, -1.0).normalized()
	return {"origin": ray_orig, "dir": (camera.global_basis * local_d).normalized()}


func _apply_human_look(yaw_delta: float, pitch_delta: float) -> void:
	if absf(yaw_delta) < 0.00001 and absf(pitch_delta) < 0.00001:
		return
	_human_look_used = true
	if absf(yaw_delta) > 0.001 or absf(pitch_delta) > 0.001:
		player_input_activity.emit()

	if is_belted:
		# Single belted look path: bypass shared_look.gd; rotate yaw +-120 deg & pitch +-60 deg from seat forward.
		_belted_yaw_off = clampf(_belted_yaw_off + yaw_delta, -BELTED_MAX_YAW_RAD, BELTED_MAX_YAW_RAD)
		_belted_pitch_off = clampf(_belted_pitch_off + pitch_delta, -BELTED_MAX_PITCH_RAD, BELTED_MAX_PITCH_RAD)
		var belted_basis := Basis.from_euler(Vector3(0.0, _seat_yaw + _belted_yaw_off, 0.0)) * Basis(Vector3.RIGHT, _belted_pitch_off)
		if _desktop_mode:
			origin.rotation = Vector3(0.0, _seat_yaw + _belted_yaw_off, 0.0)
			camera.rotation = Vector3(_belted_pitch_off, 0.0, 0.0)
		else:
			origin.global_basis = belted_basis * camera.basis.inverse()
			origin.global_position = _seat_eye_world - (origin.global_basis * camera.position)
		return

	if _desktop_mode:
		shared_look.set_angles(_look_yaw + yaw_delta, _look_pitch + pitch_delta)
		_look_yaw = shared_look.yaw
		_look_pitch = shared_look.pitch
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
			shared_look.set_angles(shared_look.yaw, _look_pitch + pitch_delta)
			_look_pitch = shared_look.pitch


func _physics_process(delta: float) -> void:
	_clock += delta
	_snap_cooldown = maxf(0.0, _snap_cooldown - delta)
	_reset_cooldown = maxf(0.0, _reset_cooldown - delta)
	_esc_tap_timer = maxf(0.0, _esc_tap_timer - delta)

	for kc in _key_tap_timers.keys():
		_key_tap_timers[kc] = maxf(0.0, float(_key_tap_timers[kc]) - delta)

	if _xr_active and not _xr_recentered:
		if _xr_session_ready or _clock >= 0.6:
			_xr_recenter_frames += 1
			if _xr_recenter_frames >= 6:
				recenter_to_spawn()
				_xr_recentered = true

	var inp := _read_inputs(delta)
	if not external_sink_active:
		_step_locomotion(delta, inp)
	_update_fullscreen_transform()
	_update_robot_unit(delta)


func _update_robot_unit(_delta: float) -> void:
	if _robot == null or camera == null:
		return
	var cam_fwd := -camera.global_transform.basis.z
	var fwd_xz := Vector3(cam_fwd.x, 0.0, cam_fwd.z)
	if fwd_xz.length_squared() < 0.0001:
		fwd_xz = Vector3.FORWARD
	else:
		fwd_xz = fwd_xz.normalized()
	var cam_yaw := atan2(-fwd_xz.x, -fwd_xz.z)
	var cam_pitch := asin(clampf(cam_fwd.y, -0.99, 0.99))
	_robot.set_first_person(true)
	if is_seated:
		_robot.global_position = _seat_robot_pos
		_robot.global_rotation = Vector3(0.0, _seat_yaw, 0.0)
		_robot.set_seated(true)
		_robot.set_move_speed(0.0)
		_robot.set_look_pitch(cam_pitch)
		if _desktop_mode or not _xr_active:
			var target_eye: Vector3 = _robot.to_global(_robot.get_eye_position(cam_pitch))
			origin.position += (target_eye - camera.global_position)
	else:
		var eye_h: float = _robot.get_eye_height()
		var body_pos := Vector3(camera.global_position.x, camera.global_position.y - eye_h, camera.global_position.z) - fwd_xz * 0.11
		_robot.global_position = body_pos
		_robot.global_rotation = Vector3(0.0, cam_yaw, 0.0)
		_robot.set_seated(false)
		_robot.set_move_speed(velocity.dot(fwd_xz))
		_robot.set_look_pitch(cam_pitch)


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
				"left_mode": "openxr",
				"right_mode": "openxr",
				"pointer_norm": null,
				"aim_fs_uv": null,
				"aim_world": null,
				"raw_lmb": false,
				"raw_r_trig": false,
				"raw_l_trig": false,
				"raw_pad_a": false,
				"raw_esc": false,
			}
		_verify_time += delta
		var v_left_mode := "openxr"
		var v_right_mode := "openxr"
		var v_ptr_norm: Variant = null
		var v_aim_fs_uv: Variant = null
		var v_aim_world: Variant = null
		var v_raw_lmb := false
		var v_raw_r_trig := false
		var v_raw_l_trig := false
		var v_raw_pad_a := false
		var v_raw_esc := false
		var seg := {}
		var seg_idx := -1
		for idx in range(_verify_events.size()):
			var s: Dictionary = _verify_events[idx]
			if _verify_time >= float(s.get("t0", 0.0)) and _verify_time < float(s.get("t1", 0.0)):
				seg = s
				seg_idx = idx
				break
		if seg_idx != _verify_last_seg_idx:
			if not _active_probe_tag.is_empty():
				var hp_end := camera.global_position
				print("[LEAK_PROBE] tag=%s phase=end pos=(%.2f,%.2f,%.2f) vel=(%.2f,%.2f,%.2f) inside=%s" % [
					_active_probe_tag, hp_end.x, hp_end.y, hp_end.z,
					velocity.x, velocity.y, velocity.z, str(_is_inside_any_interior_zone(hp_end))
				])
				_active_probe_tag = ""
			_verify_last_seg_idx = seg_idx
			if not seg.is_empty():
				if seg.has("teleport_head_world"):
					var thw: Array = seg["teleport_head_world"]
					var target_head := Vector3(float(thw[0]), float(thw[1]), float(thw[2]))
					origin.position += target_head - camera.global_position
					_last_hit_log_times.clear()
				if seg.has("set_vel"):
					var sv_arr: Array = seg["set_vel"]
					velocity = Vector3(float(sv_arr[0]), float(sv_arr[1]), float(sv_arr[2]))
					frictionless_drift = velocity.length() >= AMBIENT_MIN_SPEED
					_ambient_drift_suppressed = true
					_ambient_stall_timer = 0.0
				if seg.has("probe_tag"):
					_active_probe_tag = str(seg["probe_tag"])
					var hp_st := camera.global_position
					print("[LEAK_PROBE] tag=%s phase=start pos=(%.2f,%.2f,%.2f) vel=(%.2f,%.2f,%.2f) inside=%s" % [
						_active_probe_tag, hp_st.x, hp_st.y, hp_st.z,
						velocity.x, velocity.y, velocity.z, str(_is_inside_any_interior_zone(hp_st))
					])
				if seg.has("look_at_world"):
					var law: Array = seg["look_at_world"]
					var tgt := Vector3(float(law[0]), camera.global_position.y, float(law[2]))
					var to_t := tgt - camera.global_position
					if Vector2(to_t.x, to_t.z).length_squared() > 0.0001:
						var cur_fwd := -camera.global_basis.z
						var cur_yaw := atan2(-cur_fwd.x, -cur_fwd.z)
						var tgt_yaw := atan2(-to_t.x, -to_t.z)
						var d_yaw := wrapf(tgt_yaw - cur_yaw, -PI, PI)
						var pivot := camera.global_position
						var off := origin.global_position - pivot
						origin.rotate_y(d_yaw)
						origin.global_position = pivot + off.rotated(Vector3.UP, d_yaw)
						_look_yaw += d_yaw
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
			v_raw_pad_a = bool(seg.get("gamepad_a", false))
			v_raw_esc = bool(seg.get("esc", false))
			brake = bool(seg.get("brake", false)) or v_raw_pad_a
			reset_req = bool(seg.get("reset", false))
			snap_dir = int(seg.get("snap", 0))
			v_raw_lmb = bool(seg.get("lmb", false))
			l_grip = bool(seg.get("left_grip", false)) or v_raw_lmb or bool(seg.get("key_f", false)) or bool(seg.get("gamepad_lt", false))
			r_grip = bool(seg.get("right_grip", false)) or bool(seg.get("rmb", false)) or bool(seg.get("gamepad_rt", false))
			if seg.has("mouse_grab_delta"):
				var mgd: Array = seg["mouse_grab_delta"]
				mouse_delta = Vector2(float(mgd[0]), float(mgd[1]))
			if seg.has("pointer_norm"):
				var pn: Array = seg["pointer_norm"]
				v_ptr_norm = Vector2(float(pn[0]), float(pn[1]))
			if seg.has("aim_fs_uv"):
				var af: Array = seg["aim_fs_uv"]
				v_aim_fs_uv = Vector2(float(af[0]), float(af[1]))
			if seg.has("aim_world"):
				var aw: Array = seg["aim_world"]
				v_aim_world = Vector3(float(aw[0]), float(aw[1]), float(aw[2]))
			if seg.has("lmb"):
				use_virtual_left = true
				v_left_mode = "mouse_ray"
			elif seg.has("key_f"):
				use_virtual_left = true
				v_left_mode = "key_f"
			elif seg.has("gamepad_lt"):
				use_virtual_left = true
				v_left_mode = "gamepad"
			if seg.has("rmb"):
				use_virtual_right = true
				v_right_mode = "mouse_ray"
			elif seg.has("xr_trigger_right"):
				v_right_mode = "xr_trigger"
				v_raw_r_trig = bool(seg["xr_trigger_right"])
				r_grip = v_raw_r_trig
			elif seg.has("xr_trigger_left"):
				v_left_mode = "xr_trigger"
				v_raw_l_trig = bool(seg["xr_trigger_left"])
				l_grip = v_raw_l_trig
			elif seg.has("xr_by_right"):
				v_right_mode = "xr_by"
				r_grip = bool(seg["xr_by_right"])
			elif seg.has("gamepad_rt"):
				use_virtual_right = true
				v_right_mode = "gamepad"
			if seg.has("right_aim_yaw_deg"):
				right_ctrl.rotation_degrees = Vector3(0.0, float(seg["right_aim_yaw_deg"]), 0.0)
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

		if is_belted and mouse_delta.length_squared() > 0.0:
			_apply_human_look(-mouse_delta.x * MOUSE_LOOK_SENS, -mouse_delta.y * MOUSE_LOOK_SENS)

		# Hide floating virtual glove proxy when not actively gripping a rail
		left_ctrl.position = _verify_left_pos
		left_ctrl.visible = _hands["left"]["grabbing"]
		right_ctrl.position = _verify_right_pos
		right_ctrl.visible = _hands["right"]["grabbing"] or v_right_mode in ["xr_trigger", "xr_by"]
		var v_r_local: Vector3 = _virtual_right_offset if use_virtual_right else (_verify_right_pos + (-right_ctrl.basis.z) * XR_RAY_LEVER if v_right_mode in ["xr_trigger", "xr_by"] else _verify_right_pos)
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
			"right_local": v_r_local,
			"left_virtual": use_virtual_left,
			"right_virtual": use_virtual_right,
			"left_mode": v_left_mode,
			"right_mode": v_right_mode,
			"xr_laser_left": v_left_mode == "xr_trigger",
			"xr_laser_right": v_right_mode in ["xr_trigger", "xr_by"],
			"pointer_norm": v_ptr_norm,
			"aim_fs_uv": v_aim_fs_uv,
			"aim_world": v_aim_world,
			"raw_lmb": v_raw_lmb,
			"raw_r_trig": v_raw_r_trig,
			"raw_l_trig": v_raw_l_trig,
			"raw_pad_a": v_raw_pad_a,
			"raw_esc": v_raw_esc,
		}

	# --- 1. OpenXR controller input (grip untouched; trigger/click + by_button wired for VR clicker) ---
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
	var l_xr_trigger := l_xr_active and (left_ctrl.get_float(&"trigger") > 0.45 or left_ctrl.is_button_pressed(&"trigger_click"))
	var r_xr_trigger := r_xr_active and (right_ctrl.get_float(&"trigger") > 0.45 or right_ctrl.is_button_pressed(&"trigger_click"))
	var l_xr_by := l_xr_active and left_ctrl.is_button_pressed(&"by_button")
	var r_xr_by := r_xr_active and right_ctrl.is_button_pressed(&"by_button")
	l_grip = l_xr_grip
	r_grip = r_xr_grip

	brake = (
		(l_xr_active and left_ctrl.is_button_pressed(&"ax_button"))
		or (r_xr_active and right_ctrl.is_button_pressed(&"ax_button"))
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

	var mouse_l: bool = _mouse_lmb or (not _saw_mouse_event and _touch_lmb)
	var mouse_r: bool = _mouse_rmb
	var key_f: bool = _is_key_down(KEY_F)
	var pad_l: bool = false
	var pad_r: bool = false
	var pad_a: bool = false
	var esc_down: bool = Input.is_key_pressed(KEY_ESCAPE) or _esc_tap_timer > 0.0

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
			pad_l = true
		if Input.get_joy_axis(joy_id, JOY_AXIS_TRIGGER_RIGHT) > 0.45:
			pad_r = true
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_A):
			pad_a = true
			brake = true
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_B):
			esc_down = true
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_START):
			reset_req = true
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_RIGHT_SHOULDER):
			vert_thrust += 1.0
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_LEFT_SHOULDER):
			vert_thrust -= 1.0
		if _snap_cooldown <= 0.0 and Input.is_joy_button_pressed(joy_id, JOY_BUTTON_RIGHT_STICK):
			snap_dir = -1 if j_rx < -0.3 else 1

	# Decide grab mode per hand (OpenXR grip > VR trigger/by > mouse raycast > F key > gamepad).
	var left_mode := "openxr"
	var right_mode := "openxr"
	if l_xr_grip:
		left_mode = "openxr"
	elif l_xr_trigger:
		left_mode = "xr_trigger"
		l_grip = true
	elif l_xr_by:
		left_mode = "xr_by"
		l_grip = true
	elif mouse_l:
		left_mode = "mouse_ray"
		use_virtual_left = true
		l_grip = true
	elif key_f:
		left_mode = "key_f"
		use_virtual_left = true
		l_grip = true
	elif pad_l:
		left_mode = "gamepad"
		use_virtual_left = true
		l_grip = true
	elif not l_xr_active:
		left_mode = "mouse_ray"
		use_virtual_left = true

	if r_xr_grip:
		right_mode = "openxr"
	elif r_xr_trigger:
		right_mode = "xr_trigger"
		r_grip = true
	elif r_xr_by:
		right_mode = "xr_by"
		r_grip = true
	elif mouse_r:
		right_mode = "mouse_ray"
		use_virtual_right = true
		r_grip = true
	elif pad_r:
		right_mode = "gamepad"
		use_virtual_right = true
		r_grip = true
	elif not r_xr_active:
		right_mode = "mouse_ray"
		use_virtual_right = true

	# While holding LMB/RMB/F/LT/RT on a rail, mouse / right-stick drives the gripped hand pull!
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
	var l_xr_ray_loc := left_ctrl.position + (-left_ctrl.basis.z) * XR_RAY_LEVER
	var r_xr_ray_loc := right_ctrl.position + (-right_ctrl.basis.z) * XR_RAY_LEVER
	var l_loc := (
		_virtual_left_offset if (use_virtual_left and _hands["left"]["grabbing"])
		else (origin.to_local(l_pos) if use_virtual_left else (l_xr_ray_loc if left_mode in ["xr_trigger", "xr_by"] else left_ctrl.position))
	)
	var r_loc := (
		_virtual_right_offset if (use_virtual_right and _hands["right"]["grabbing"])
		else (origin.to_local(r_pos) if use_virtual_right else (r_xr_ray_loc if right_mode in ["xr_trigger", "xr_by"] else right_ctrl.position))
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
		"left_mode": left_mode,
		"right_mode": right_mode,
		"xr_laser_left": l_xr_active,
		"xr_laser_right": r_xr_active,
		"pointer_norm": null,
		"aim_fs_uv": null,
		"raw_lmb": mouse_l,
		"raw_r_trig": r_xr_trigger,
		"raw_l_trig": l_xr_trigger,
		"raw_pad_a": pad_a,
		"raw_esc": esc_down,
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

	# 2. Hand hover + pointer/controller aim raycast queries + handrail emissive highlight (hover AND held)
	var left_mode: String = str(inp.get("left_mode", "openxr"))
	var right_mode: String = str(inp.get("right_mode", "openxr"))
	var l_laser_on: bool = bool(inp.get("xr_laser_left", false))
	var r_laser_on: bool = bool(inp.get("xr_laser_right", false))
	var ray := _get_pointer_ray(inp.get("pointer_norm", null))
	var aim_world: Variant = inp.get("aim_world", null)
	if aim_world is Vector3:
		var aw_pt: Vector3 = aim_world
		ray = {"origin": camera.global_position, "dir": (aw_pt - camera.global_position).normalized()}
	var aim_fs_uv: Variant = inp.get("aim_fs_uv", null)
	if _fs_overlay != null and _fs_overlay.is_open() and aim_fs_uv is Vector2:
		var uv_t: Vector2 = aim_fs_uv
		var fs_sz := _fs_overlay.get_size()
		var lx := (uv_t.x - 0.5) * fs_sz.x
		var ly := (0.5 - uv_t.y) * fs_sz.y
		var target_pt := _fs_overlay.global_transform * Vector3(lx, ly, 0.0)
		ray = {"origin": camera.global_position, "dir": (target_pt - camera.global_position).normalized()}

	var cam_center_ray := {"origin": camera.global_position, "dir": (-camera.global_basis.z).normalized()}
	var ray_query: Dictionary = registry.raycast_rail(ray["origin"], ray["dir"], CLICK_GRAB_MAX_DIST) if registry else {"hit": false}
	var key_f_query: Dictionary = registry.query_nearest_rail(camera.global_position, KEY_GRAB_REACH) if registry else {"hit": false}
	var l_ctrl_ray: Dictionary = (
		registry.raycast_rail(left_ctrl.global_position, -left_ctrl.global_basis.z, CLICK_GRAB_MAX_DIST)
		if (registry and l_laser_on) else {"hit": false}
	)
	var r_ctrl_ray: Dictionary = (
		registry.raycast_rail(right_ctrl.global_position, -right_ctrl.global_basis.z, CLICK_GRAB_MAX_DIST)
		if (registry and r_laser_on) else {"hit": false}
	)
	var ptr_disp_hit := _raycast_displays(ray["origin"], ray["dir"], DISPLAY_RAY_MAX_DIST)
	var pad_disp_hit := _raycast_displays(cam_center_ray["origin"], cam_center_ray["dir"], DISPLAY_RAY_MAX_DIST)
	var l_disp_hit := _raycast_displays(left_ctrl.global_position, -left_ctrl.global_basis.z, DISPLAY_RAY_MAX_DIST) if l_laser_on else {"hit": false}
	var r_disp_hit := _raycast_displays(right_ctrl.global_position, -right_ctrl.global_basis.z, DISPLAY_RAY_MAX_DIST) if r_laser_on else {"hit": false}

	# Update touchscreen hover reticle (preferred ray: right XR > left XR > pointer)
	var hover_disp_hit: Dictionary = {"hit": false}
	if bool(r_disp_hit.get("hit", false)):
		hover_disp_hit = r_disp_hit
	elif bool(l_disp_hit.get("hit", false)):
		hover_disp_hit = l_disp_hit
	elif bool(ptr_disp_hit.get("hit", false)):
		hover_disp_hit = ptr_disp_hit
	var hover_disp: Node = hover_disp_hit.get("display", null) if bool(hover_disp_hit.get("hit", false)) else null
	for d in displays:
		if d == hover_disp:
			d.set_hover_uv(hover_disp_hit["uv"])
		else:
			d.clear_hover()

	# Route touchscreen taps BEFORE grab / brake (opening or closing NEVER alters motion state)
	var raw_lmb := bool(inp.get("raw_lmb", false))
	var raw_r_trig := bool(inp.get("raw_r_trig", false))
	var raw_l_trig := bool(inp.get("raw_l_trig", false))
	var raw_pad_a := bool(inp.get("raw_pad_a", false))
	var raw_esc := bool(inp.get("raw_esc", false))

	var lmb_edge := raw_lmb and not _prev_lmb_tap
	var r_trig_edge := raw_r_trig and not _prev_r_trig_tap
	var l_trig_edge := raw_l_trig and not _prev_l_trig_tap
	var pad_a_edge := raw_pad_a and not _prev_pad_a_tap
	var esc_edge := raw_esc and not _prev_esc_tap
	_prev_lmb_tap = raw_lmb
	_prev_r_trig_tap = raw_r_trig
	_prev_l_trig_tap = raw_l_trig
	_prev_pad_a_tap = raw_pad_a
	_prev_esc_tap = raw_esc

	if not raw_lmb:
		_display_consumed_lmb = false
		if not _held_capsule_ctrl.is_empty() and _capsule_ref and _capsule_ref.has_method("release_control"):
			_capsule_ref.call("release_control", _held_capsule_ctrl)
			_held_capsule_ctrl = ""
	if not raw_r_trig:
		_display_consumed_r_trig = false
	if not raw_l_trig:
		_display_consumed_l_trig = false
	if not raw_pad_a:
		_display_consumed_pad_a = false

	if esc_edge and _fs_overlay != null and _fs_overlay.is_open():
		_close_fullscreen_display("esc")

	for tap_spec in [
		["r_trig", r_trig_edge, r_disp_hit, r_ctrl_ray, "xr_ray", right_ctrl.global_position, -right_ctrl.global_basis.z],
		["l_trig", l_trig_edge, l_disp_hit, l_ctrl_ray, "xr_ray", left_ctrl.global_position, -left_ctrl.global_basis.z],
		["lmb", lmb_edge, ptr_disp_hit, ray_query, "mouse", ray["origin"], ray["dir"]],
		["pad_a", pad_a_edge, pad_disp_hit, {"hit": false}, "gamepad_a", cam_center_ray["origin"], cam_center_ray["dir"]],
	]:
		var tk: String = tap_spec[0]
		var is_edge: bool = tap_spec[1]
		var d_hit: Dictionary = tap_spec[2]
		var r_hit: Dictionary = tap_spec[3]
		var via: String = tap_spec[4]
		var c_orig: Vector3 = tap_spec[5]
		var c_dir: Vector3 = tap_spec[6]
		if not is_edge:
			continue
		if is_belted:
			print("[BELT_CLICK_DIAG] tk=%s via=%s ptr=(%.1f,%.1f) drag_delta=(%.1f,%.1f) d_hit=%s(%s) r_hit=%s" % [
				tk, via, _pointer_pos.x, _pointer_pos.y, _pending_mouse_delta.x, _pending_mouse_delta.y,
				str(bool(d_hit.get("hit", false))),
				str((d_hit.get("display") as Node).get("display_id")) if bool(d_hit.get("hit", false)) else "none",
				str(bool(r_hit.get("hit", false)))
			])
		var consumed := false
		if _fs_overlay != null and _fs_overlay.is_open():
			if bool(d_hit.get("hit", false)):
				var t_res: Dictionary = _fs_overlay.active_monitor.handle_tap(d_hit["uv"], true)
				if str(t_res.get("action", "")) == "close" or str(t_res.get("ctrl", "")).is_empty():
					_close_fullscreen_display(str(t_res.get("ctrl", "tap_toggle")))
				consumed = true
			else:
				_close_fullscreen_display("tap_outside")
				consumed = not is_belted
		elif _tunnel_rail_latched:
			_tunnel_rail_latched = false
			consumed = true
		elif bool(d_hit.get("hit", false)):
			var rail_blocking := bool(r_hit.get("hit", false)) and float(r_hit.get("dist", 999.0)) < float(d_hit.get("dist", 999.0))
			if not rail_blocking:
				var d_node: Node = d_hit["display"]
				var did := str(d_node.get("display_id"))
				var anc := shared_interact.get_display_anchor(did)
				if not is_belted and not anc.is_empty() and camera.global_position.distance_to(anc["stand_pos"] as Vector3) > 1.45:
					_glide_display = d_node
					shared_carry.start_glide(anc["stand_pos"] as Vector3, 1.55, did, anc["look_target"] as Vector3)
				else:
					if d_node is ConsoleKit:
						var cres: Dictionary = (d_node as ConsoleKit).handle_tap(d_hit["uv"], true)
						if is_belted:
							print("[BELT_CLICK_DIAG] stage=(a)_console id=%s uv=(%.3f,%.3f) ctrl=%s action=%s" % [
								did, (d_hit["uv"] as Vector2).x, (d_hit["uv"] as Vector2).y,
								str(cres.get("ctrl", "")), str(cres.get("action", ""))
							])
						if str(cres.get("ctrl", "")).is_empty() or str(cres.get("ctrl", "")) == "fullscreen_toggle":
							_open_fullscreen_display(d_node, via)
					else:
						_open_fullscreen_display(d_node, via)
						d_node.handle_tap(d_hit["uv"], false)
				consumed = true
		if not consumed and tunnel_bounds_enabled and not _in_tunnel_zone(camera.global_position.y) and not _tunnel_inserting and registry != null:
			var t_hit := registry.raycast_rail(c_orig, c_dir, 5.8, 0.22)
			if bool(t_hit.get("hit", false)) and str(t_hit.get("id", "")) == "tunnel_center_rail":
				var side := "orion" if camera.global_position.y >= 6.40 else "hls"
				var h_open := tunnel_orion_hatch_open if side == "orion" else tunnel_hls_hatch_open
				if not h_open:
					show_tunnel_hint("OPEN THE HATCH FIRST — PANEL IN THE TUNNEL, CONTROLS AT THE HATCH.", 5.0)
					print("[TUNNEL] INSERT_BLOCKED side=%s reason=hatch_closed" % side)
				else:
					_start_tunnel_insert(side)
				consumed = true
		if not consumed and _capsule_ref != null and _capsule_ref.has_method("raycast_control"):
			# Rail grab wins over capsule control press when both overlap on the same click ray
			if not bool(r_hit.get("hit", false)):
				var cid := str(_capsule_ref.call("raycast_control", c_orig, c_dir, 4.0))
				if not cid.is_empty():
					if not is_seated and cid in ["page_left", "page_center", "page_right", "feed_select"]:
						var u_name := "orion_center"
						if cid == "page_left": u_name = "orion_left"
						elif cid == "page_right": u_name = "orion_right"
						var vb := velocity.length()
						velocity = Vector3.ZERO
						frictionless_drift = false
						_ambient_stall_timer = 0.0
						_ambient_drift_suppressed = true
						print("[DISPLAY] GRAB_STOP display=%s vel_before=%.2f" % [u_name, vb])
					_capsule_ref.call("press_control", cid)
					_held_capsule_ctrl = cid
					consumed = true
		if not consumed and not _crew_targets.is_empty():
			for ct in _crew_targets:
				var c_node := ct.get("node", null) as Node3D
				if c_node == null or not is_instance_valid(c_node):
					continue
				var c_pos := c_node.global_position + (ct.get("offset", Vector3(0.0, 1.05, 0.0)) as Vector3)
				var c_rad := float(ct.get("radius", 0.65))
				var oc_c := c_orig - c_pos
				var b_c := oc_c.dot(c_dir)
				var d_c := b_c * b_c - (oc_c.dot(oc_c) - c_rad * c_rad)
				if d_c >= 0.0:
					var t_c := -b_c - sqrt(d_c)
					if t_c >= 0.15 and t_c <= 10.0:
						crew_clicked.emit(str(ct.get("id", "vance")))
						consumed = true
						break
		if not consumed and is_belted:
			var oc := c_orig - _buckle_world
			var b_ray := oc.dot(c_dir)
			var c_ray := oc.dot(oc) - _buckle_radius * _buckle_radius
			var disc := b_ray * b_ray - c_ray
			var t_b := (-b_ray - sqrt(disc)) if disc >= 0.0 else -1.0
			print("[BELT_CLICK_DIAG] stage=(c)_buckle disc=%.4f t_b=%.3f buckle_world=%s radius=%.2f" % [
				disc, t_b, str(_buckle_world), _buckle_radius
			])
			if disc >= 0.0:
				if t_b >= 0.05 and t_b <= 2.5:
					buckle_clicked.emit()
					consumed = true
		if not consumed and not seat_targets.is_empty():
			var s_hit := _raycast_seats(c_orig, c_dir, 4.5)
			if is_belted:
				print("[BELT_CLICK_DIAG] stage=(d)_seat hit=%s id=%s dist=%.3f occupied=%s" % [
					str(bool(s_hit.get("hit", false))), str(s_hit.get("id", "")),
					float(s_hit.get("dist", -1.0)), str(bool(s_hit.get("occupied", false)))
				])
			if bool(s_hit.get("hit", false)):
				if not bool(s_hit.get("occupied", false)):
					var sid := str(s_hit["id"])
					if is_seated and seated_id == sid:
						if is_belted:
							buckle_clicked.emit()
						else:
							_release_seat("toggle")
					elif not is_belted:
						occupy_seat_belted(s_hit)
						seat_belted.emit(s_hit)
				consumed = true
		if consumed:
			if tk == "lmb":
				_display_consumed_lmb = true
			elif tk == "r_trig":
				_display_consumed_r_trig = true
			elif tk == "l_trig":
				_display_consumed_l_trig = true
			elif tk == "pad_a":
				_display_consumed_pad_a = true

	if _tunnel_rail_latched and brake:
		_tunnel_rail_latched = false
	var eff_left_grip: bool = _tunnel_rail_latched or (bool(inp["left_grip"]) and not (_display_consumed_lmb and left_mode == "mouse_ray") and not (_display_consumed_l_trig and left_mode == "xr_trigger"))
	var eff_right_grip: bool = bool(inp["right_grip"]) and not (_display_consumed_r_trig and right_mode == "xr_trigger")
	if _display_consumed_pad_a:
		brake = false

	var tunnel_reach := 0.65 if _in_tunnel_zone(camera.global_position.y) else 0.34
	var l_prox: Dictionary = registry.query_nearest_grab(inp["left_pos"], tunnel_reach, 0.24) if registry else {"hit": false}
	var r_prox: Dictionary = registry.query_nearest_grab(inp["right_pos"], tunnel_reach, 0.24) if registry else {"hit": false}

	var l_query: Dictionary = l_prox
	if left_mode == "xr_trigger":
		l_query = l_ctrl_ray if bool(l_ctrl_ray.get("hit", false)) else (registry.query_nearest_rail(left_ctrl.global_position, 0.55) if registry else {"hit": false})
	elif left_mode == "xr_by":
		l_query = l_ctrl_ray if bool(l_ctrl_ray.get("hit", false)) else key_f_query
	elif left_mode == "mouse_ray":
		l_query = ray_query
	elif left_mode == "key_f":
		l_query = key_f_query
	elif left_mode == "gamepad":
		l_query = ray_query if bool(ray_query.get("hit", false)) else (registry.query_nearest_grab(inp["left_pos"], VIRTUAL_RAIL_REACH, VIRTUAL_SURF_REACH) if registry else {"hit": false})

	var r_query: Dictionary = r_prox
	if right_mode == "xr_trigger":
		r_query = r_ctrl_ray if bool(r_ctrl_ray.get("hit", false)) else (registry.query_nearest_rail(right_ctrl.global_position, 0.55) if registry else {"hit": false})
	elif right_mode == "xr_by":
		r_query = r_ctrl_ray if bool(r_ctrl_ray.get("hit", false)) else key_f_query
	elif right_mode == "mouse_ray":
		r_query = ray_query
	elif right_mode == "gamepad":
		r_query = ray_query if bool(ray_query.get("hit", false)) else (registry.query_nearest_grab(inp["right_pos"], VIRTUAL_RAIL_REACH, VIRTUAL_SURF_REACH) if registry else {"hit": false})

	var hovered_ids: Array[String] = []
	for side_key in ["left", "right"]:
		var hs: Dictionary = _hands[side_key]
		if bool(hs["grabbing"]) and str(hs["grab_kind"]) == "rail":
			var gid := str(hs["grab_id"])
			if not hovered_ids.has(gid):
				hovered_ids.append(gid)
	if bool(l_ctrl_ray.get("hit", false)):
		var lcid := str(l_ctrl_ray["id"])
		if not hovered_ids.has(lcid):
			hovered_ids.append(lcid)
	if bool(r_ctrl_ray.get("hit", false)):
		var rcid := str(r_ctrl_ray["id"])
		if not hovered_ids.has(rcid):
			hovered_ids.append(rcid)
	if bool(ray_query.get("hit", false)):
		var rid := str(ray_query["id"])
		if not hovered_ids.has(rid):
			hovered_ids.append(rid)
	if left_mode == "openxr" and bool(l_prox.get("hit", false)) and str(l_prox.get("kind", "")) == "rail":
		var lid := str(l_prox["id"])
		if not hovered_ids.has(lid):
			hovered_ids.append(lid)
	if right_mode == "openxr" and bool(r_prox.get("hit", false)) and str(r_prox.get("kind", "")) == "rail":
		var rpid := str(r_prox["id"])
		if not hovered_ids.has(rpid):
			hovered_ids.append(rpid)
	if registry:
		registry.set_hovered_rails(hovered_ids)

	_update_hand_ring(_left_ring_mat, bool(l_query.get("hit", false)), _hands["left"]["grabbing"])
	_update_hand_ring(_right_ring_mat, bool(r_query.get("hit", false)), _hands["right"]["grabbing"])
	var fs_is_open := _fs_overlay != null and _fs_overlay.is_open()
	_update_aim_laser(_left_laser, _left_laser_mat, l_laser_on, l_ctrl_ray, bool(_hands["left"]["grabbing"]), float(l_disp_hit.get("dist", -1.0)) if bool(l_disp_hit.get("hit", false)) else -1.0, fs_is_open)
	_update_aim_laser(_right_laser, _right_laser_mat, r_laser_on, r_ctrl_ray, bool(_hands["right"]["grabbing"]), float(r_disp_hit.get("dist", -1.0)) if bool(r_disp_hit.get("hit", false)) else -1.0, fs_is_open)

	# 3. Dual-hand grab-push physics (rails act as brakes; releasing imparts frictionless momentum)
	var was_grabbing: bool = _hands["left"]["grabbing"] or _hands["right"]["grabbing"]
	var pull_delta := Vector3.ZERO
	var release_vel := Vector3.ZERO
	var released_any := false
	var released_id := ""

	for pair in [
		["left", eff_left_grip, l_query, inp["left_local"], left_ctrl, left_mode],
		["right", eff_right_grip, r_query, inp["right_local"], right_ctrl, right_mode],
	]:
		var side: String = pair[0]
		var grip_down: bool = pair[1]
		var q: Dictionary = pair[2]
		var hand_local: Vector3 = pair[3]
		var ctrl: XRController3D = pair[4]
		var grab_via: String = pair[5]
		var h: Dictionary = _hands[side]

		if grip_down and not h["grabbing"] and bool(q.get("hit", false)):
			var pre_grab_speed := velocity.length()
			h["grabbing"] = true
			h["grab_id"] = str(q["id"])
			h["grab_kind"] = str(q["kind"])
			h["grab_label"] = str(q["label"])
			h["prev_local"] = hand_local
			h["vel_samples"].clear()
			velocity = Vector3.ZERO
			frictionless_drift = false
			_ambient_stall_timer = 0.0
			_ambient_drift_suppressed = true
			active_rail_label = str(q["label"]).to_upper()
			if ctrl.get_is_active():
				ctrl.trigger_haptic_pulse(&"haptic", 120.0, 0.55, 0.08, 0.0)
			print("[FLOAT] GRAB hand=%s kind=%s id=%s via=%s arrested_speed=%.2f vel=0.00" % [side, h["grab_kind"], h["grab_id"], grab_via, pre_grab_speed])
			if h["grab_id"] == "tunnel_center_rail":
				_last_tunnel_slide_dir = 0
				print("[TUNNEL] RAIL_GRAB hand=%s y=%.2f" % [side, camera.global_position.y])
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
	var is_holding_display: bool = _fs_overlay != null and _fs_overlay.is_open()
	var on_tunnel_rail := is_on_tunnel_rail()
	var is_anchored: bool = is_grabbing or is_seated or is_holding_display or _tunnel_inserting
	if _tunnel_inserting:
		var hp_i := camera.global_position
		var tgt_i := _insert_wp1 if _insert_stage == 0 else _insert_wp2
		var step_max := 0.42 * delta
		var to_tgt := tgt_i - hp_i
		if to_tgt.length() <= step_max + 0.005:
			origin.position += to_tgt
			if _insert_stage == 0:
				_insert_stage = 1
			else:
				_tunnel_inserting = false
				_tunnel_rail_latched = true
				_hands["left"]["grabbing"] = true
				_hands["left"]["grab_id"] = "tunnel_center_rail"
				_hands["left"]["grab_kind"] = "rail"
				_hands["left"]["grab_label"] = "Tunnel Pull Rail"
				_hands["left"]["vel_samples"].clear()
				active_rail_label = "TUNNEL PULL RAIL"
				var h_arr := camera.global_position
				var r_arr := Vector2(h_arr.x, h_arr.z).length()
				_insert_min_radial = minf(_insert_min_radial, r_arr)
				print("[TUNNEL] INSERT_ARRIVED side=%s y=%.2f min_radial=%.3f max_hatch_radial=%.3f" % [
					_tunnel_insert_side, h_arr.y, _insert_min_radial, _insert_max_hatch_radial
				])
				print("[TUNNEL] RAIL_GRAB hand=left y=%.2f" % h_arr.y)
				rail_grabbed.emit("tunnel_center_rail", "rail")
		else:
			origin.position += to_tgt.normalized() * step_max
		var h_cur := camera.global_position
		var r_cur := Vector2(h_cur.x, h_cur.z).length()
		_insert_min_radial = minf(_insert_min_radial, r_cur)
		var hatch_y_chk := 6.40 if _tunnel_insert_side == "orion" else 4.20
		if absf(h_cur.y - hatch_y_chk) <= 0.30:
			_insert_max_hatch_radial = maxf(_insert_max_hatch_radial, r_cur)
		velocity = Vector3.ZERO
		frictionless_drift = false
		_ambient_stall_timer = 0.0
	elif is_anchored:
		if on_tunnel_rail:
			# Continuous pull rail: no lateral movement; forward/back thrust slides along tunnel Y at 0.35 m/s
			var fwd_y := (-camera.global_basis.z).y
			var slide_axis := 0.0
			if absf(stick.y) > STICK_DEADZONE:
				if fwd_y > 0.22:
					slide_axis += stick.y
				elif fwd_y < -0.22:
					slide_axis -= stick.y
				else:
					slide_axis += stick.y * float(_tunnel_travel_dir)
			if absf(vert) > STICK_DEADZONE:
				slide_axis += vert
			if absf(slide_axis) > 0.01:
				var s_dir := 1 if slide_axis > 0.0 else -1
				if s_dir != _last_tunnel_slide_dir:
					_last_tunnel_slide_dir = s_dir
					print("[TUNNEL] RAIL_SLIDE dir=%+d y=%.2f" % [s_dir, camera.global_position.y])
				var min_y := 4.42 if not tunnel_hls_hatch_open else 4.05
				var max_y := 6.18 if not tunnel_orion_hatch_open else 6.48
				var next_y := clampf(camera.global_position.y + float(s_dir) * 0.35 * delta, min_y, max_y)
				origin.position.y += (next_y - camera.global_position.y)
				if _tunnel_rail_latched:
					if (s_dir < 0 and tunnel_hls_hatch_open and next_y <= 4.08) or (s_dir > 0 and tunnel_orion_hatch_open and next_y >= 6.45):
						_tunnel_rail_latched = false
			else:
				_last_tunnel_slide_dir = 0
		elif is_grabbing:
			origin.position += pull_delta
		velocity = Vector3.ZERO
		frictionless_drift = false
		_ambient_stall_timer = 0.0
	elif released_any and was_grabbing:
		if released_id == "tunnel_center_rail":
			velocity = Vector3.ZERO
			frictionless_drift = false
			_ambient_stall_timer = 0.0
			_last_tunnel_slide_dir = 0
			print("[TUNNEL] RAIL_RELEASE y=%.2f vel=0.00" % camera.global_position.y)
		else:
			var push_v := (release_vel * PUSH_GAIN).limit_length(PUSH_MAX_SPEED)
			if push_v.length() > 0.08:
				velocity = push_v
				frictionless_drift = true
			else:
				velocity = Vector3.ZERO
				frictionless_drift = false
		print("[FLOAT] RELEASE id=%s push_speed=%.2f v=(%.3f,%.3f,%.3f) drift=%s" % [
			released_id, velocity.length(), velocity.x, velocity.y, velocity.z, str(frictionless_drift)
		])
		rail_released.emit(released_id, velocity.length())
		active_rail_label = "NO RAIL"

	if not is_grabbing:
		if bool(r_ctrl_ray.get("hit", false)):
			active_rail_label = str(r_ctrl_ray["label"]).to_upper()
		elif bool(l_ctrl_ray.get("hit", false)):
			active_rail_label = str(l_ctrl_ray["label"]).to_upper()
		elif bool(ray_query.get("hit", false)):
			active_rail_label = str(ray_query["label"]).to_upper()
		elif bool(r_query.get("hit", false)):
			active_rail_label = str(r_query["label"]).to_upper()
		elif bool(l_query.get("hit", false)):
			active_rail_label = str(l_query["label"]).to_upper()
		else:
			active_rail_label = "NO RAIL"

	# 4. Display anchor glide OR Seated smooth glide / release OR Drift thrust in look frame
	if shared_carry.active:
		var g_res := shared_carry.tick(delta, camera.global_position, stick + Vector2(0.0, vert))
		if bool(g_res.get("active", false)):
			origin.position += ((g_res["pos"] as Vector3) - camera.global_position)
			velocity = Vector3.ZERO
			frictionless_drift = false
			_ambient_stall_timer = 0.0
			return
		elif bool(g_res.get("done", false)):
			origin.position += ((g_res["pos"] as Vector3) - camera.global_position)
			velocity = Vector3.ZERO
			if _glide_display != null:
				_open_fullscreen_display(_glide_display, "anchor")
				_glide_display = null
		else:
			_glide_display = null

	if _belt_hint_cd > 0.0:
		_belt_hint_cd = maxf(0.0, _belt_hint_cd - delta)
	if _visor_comm_timer > 0.0:
		_visor_comm_timer = maxf(0.0, _visor_comm_timer - delta)
		if _visor_comm_timer <= 0.0 and _visor_comm_lbl:
			_visor_comm_lbl.visible = false
	if is_seated:
		if is_belted:
			if _hud_banner_lbl:
				_hud_banner_lbl.text = "SEATBELT FASTENED — DRAG TO LOOK AROUND · CLICK THE RELEASE TO UNBUCKLE"
				_hud_banner_lbl.visible = true
			if stick.length() > STICK_DEADZONE or absf(vert) > STICK_DEADZONE:
				if _belt_hint_cd <= 0.0:
					_belt_hint_cd = 1.5
					movement_blocked_by_belt.emit()
			_seat_glide_t = 1.0
			origin.position += (_seat_eye_world - camera.global_position)
			velocity = Vector3.ZERO
			frictionless_drift = false
			_ambient_stall_timer = 0.0
		elif stick.length() > STICK_DEADZONE or absf(vert) > STICK_DEADZONE:
			_release_seat("thrust_input")
		else:
			_seat_glide_t = minf(_seat_glide_t + delta / 0.45, 1.0)
			var u_g := smoothstep(0.0, 1.0, _seat_glide_t)
			var desired_head := _seat_glide_start.lerp(_seat_eye_world, u_g)
			origin.position += (desired_head - camera.global_position)
			velocity = Vector3.ZERO
			frictionless_drift = false
			_ambient_stall_timer = 0.0
	if not is_anchored and not is_seated:
		if brake:
			velocity = velocity.move_toward(Vector3.ZERO, BRAKE_DECEL * delta)
			_ambient_stall_timer = 0.0
			_ambient_drift_suppressed = true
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
			# Pure ballistic float: zero drag, zero steering, zero random deflection.
			if _in_tunnel_zone(camera.global_position.y):
				# Never apply ambient drift inside the tunnel
				_ambient_stall_timer = 0.0
				frictionless_drift = velocity.length() >= 0.02
			elif velocity.length() >= AMBIENT_MIN_SPEED:
				frictionless_drift = true
				_ambient_stall_timer = 0.0
			elif not _ambient_drift_suppressed:
				_ambient_stall_timer += delta
				if _ambient_stall_timer >= AMBIENT_STALL_SEC:
					_ambient_stall_timer = 0.0
					velocity = _compute_ambient_drift_velocity()
					frictionless_drift = true
			else:
				_ambient_stall_timer = 0.0
				frictionless_drift = false

		if _in_tunnel_zone(camera.global_position.y):
			# Gentle radial centering spring toward tunnel axis (0, 0) + 0.45 m/s speed cap
			var h_tun := camera.global_position
			velocity.x = (velocity.x - h_tun.x * 1.8 * delta) * maxf(0.0, 1.0 - 2.5 * delta)
			velocity.z = (velocity.z - h_tun.z * 1.8 * delta) * maxf(0.0, 1.0 - 2.5 * delta)
			velocity = velocity.limit_length(0.45)

		origin.position += velocity * delta

	if _hud_hint_timer > 0.0:
		_hud_hint_timer -= delta
		if _hud_hint_timer <= 0.0:
			_hud_hint_timer = 0.0
			if _hud_banner_lbl and _outside_vehicle_timer < 5.0:
				_hud_banner_lbl.visible = false

	if not _is_inside_any_interior_zone(camera.global_position):
		_outside_vehicle_timer += delta
		if _outside_vehicle_timer >= 5.0 and _hud_banner_lbl:
			_hud_banner_lbl.text = "YOU ARE OUTSIDE THE VEHICLE — PRESS R TO RETURN INSIDE"
			_hud_banner_lbl.visible = true
			if not _outside_prompt_logged:
				_outside_prompt_logged = true
				print("[RESCUE] PROMPT_SHOWN outside_sec=%.2f" % _outside_vehicle_timer)
	else:
		if _outside_vehicle_timer >= 5.0 and _hud_banner_lbl and _hud_hint_timer <= 0.0:
			_hud_banner_lbl.visible = false
		_outside_vehicle_timer = 0.0
		_outside_prompt_logged = false

	var in_tunnel_after := _in_tunnel_zone(camera.global_position.y)
	if in_tunnel_after:
		_tunnel_max_speed = maxf(_tunnel_max_speed, velocity.length())
		_tunnel_pose_timer += delta
		if _tunnel_pose_timer >= 1.0:
			_tunnel_pose_timer = 0.0
			var rig_up := origin.global_basis.y
			var roll_deg := rad_to_deg(origin.rotation.z)
			print("[TUNNEL] POSE y=%.2f roll=%.3f up=(%.3f,%.3f,%.3f)" % [
				camera.global_position.y, roll_deg, rig_up.x, rig_up.y, rig_up.z
			])
	elif _was_in_tunnel:
		print("[TUNNEL] MAX_SPEED v=%.3f" % _tunnel_max_speed)
		_tunnel_max_speed = 0.0
		_tunnel_pose_timer = 0.0
	_was_in_tunnel = in_tunnel_after

	# 5. Soft collision / true geometric mirror bounce (no clipping, no random angles)
	if not is_seated and not _tunnel_inserting:
		_enforce_cabin_bounds(is_anchored)


func _raycast_seats(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 4.5) -> Dictionary:
	var d_len := ray_dir.length()
	if d_len < 0.0001:
		return {"hit": false}
	var dir := ray_dir / d_len
	var best := {"hit": false}
	var best_t := max_dist
	for s in seat_targets:
		var xf: Transform3D = s["transform"]
		var he: Vector3 = s["half_extents"]
		var inv := xf.affine_inverse()
		var lo := inv * ray_origin
		var ld := inv.basis * dir
		var t_min := 0.05
		var t_max := best_t
		var ok := true
		for axis in range(3):
			var o_a: float = lo[axis]
			var d_a: float = ld[axis]
			var h_a: float = he[axis]
			if absf(d_a) < 0.00001:
				if o_a < -h_a or o_a > h_a:
					ok = false
					break
			else:
				var inv_d := 1.0 / d_a
				var t1 := (-h_a - o_a) * inv_d
				var t2 := (h_a - o_a) * inv_d
				if t1 > t2:
					var tmp := t1; t1 = t2; t2 = tmp
				t_min = maxf(t_min, t1)
				t_max = minf(t_max, t2)
				if t_min > t_max:
					ok = false
					break
		if ok and t_min < best_t:
			best_t = t_min
			best = s.duplicate()
			best["hit"] = true
			best["dist"] = t_min
	return best


func set_buckle_target(pos: Vector3, radius: float = 0.28) -> void:
	_buckle_world = pos
	_buckle_radius = radius


func occupy_seat_belted(seat: Dictionary) -> void:
	for side in ["left", "right"]:
		var h: Dictionary = _hands[side]
		h["grabbing"] = false
		h["grab_id"] = ""
	is_seated = true
	is_belted = true
	seated_id = str(seat["id"])
	_seat_forward = seat["forward"]
	var fwd := _seat_forward
	_seat_yaw = atan2(-fwd.x, -fwd.z)
	var seat_base: Vector3 = seat["seat_base"] if seat.has("seat_base") else (Vector3(seat["eye_world"].x, 0.0, seat["eye_world"].z) - fwd * 0.14)
	_seat_robot_pos = seat_base + fwd * 0.43
	_belted_yaw_off = 0.0
	_belted_pitch_off = -0.05
	if _robot:
		_robot.global_position = _seat_robot_pos
		_robot.global_rotation = Vector3(0.0, _seat_yaw, 0.0)
		_robot.set_seated(true)
		_robot.advance(1.2)
		_robot.set_look_pitch(_belted_pitch_off)
		_seat_eye_world = _robot.to_global(_robot.get_eye_position(_belted_pitch_off))
	else:
		_seat_eye_world = seat["eye_world"]
	_seat_glide_start = _seat_eye_world
	_seat_glide_t = 1.0
	_look_yaw = _seat_yaw
	_look_pitch = _belted_pitch_off
	shared_look.set_angles(_look_yaw, _look_pitch)
	var belted_basis := Basis.from_euler(Vector3(0.0, _seat_yaw, 0.0)) * Basis(Vector3.RIGHT, _belted_pitch_off)
	if _desktop_mode:
		origin.rotation = Vector3(0.0, _seat_yaw, 0.0)
		camera.rotation = Vector3(_belted_pitch_off, 0.0, 0.0)
	else:
		origin.global_basis = belted_basis * camera.basis.inverse()
	origin.position += (_seat_eye_world - camera.global_position)
	velocity = Vector3.ZERO
	frictionless_drift = false
	_ambient_stall_timer = 0.0
	_ambient_drift_suppressed = true
	if _hud_banner_lbl:
		_hud_banner_lbl.text = "SEATBELT FASTENED — DRAG TO LOOK AROUND · CLICK THE RELEASE TO UNBUCKLE"
		_hud_banner_lbl.visible = true
	print("[START] SEATED_BELTED seat=%s eye=(%.2f,%.2f,%.2f)" % [
		seated_id, _seat_eye_world.x, _seat_eye_world.y, _seat_eye_world.z
	])


func unbuckle_and_release() -> void:
	if not is_belted and not is_seated:
		return
	if _fs_overlay != null and _fs_overlay.is_open():
		_close_fullscreen_display("unbuckle")
	is_belted = false
	if _hud_banner_lbl and _hud_hint_timer <= 0.0:
		_hud_banner_lbl.visible = false
	print("[START] UNBUCKLED")
	_release_seat("unbuckle")


func _occupy_seat(seat: Dictionary) -> void:
	for side in ["left", "right"]:
		var h: Dictionary = _hands[side]
		h["grabbing"] = false
		h["grab_id"] = ""
	is_seated = true
	seated_id = str(seat["id"])
	_seat_eye_world = seat["eye_world"]
	_seat_forward = seat["forward"]
	_seat_glide_start = camera.global_position
	_seat_glide_t = 0.0
	velocity = Vector3.ZERO
	frictionless_drift = false
	_ambient_stall_timer = 0.0
	print("[SEAT] OCCUPIED seat=%s eye=(%.2f,%.2f,%.2f)" % [
		seated_id, _seat_eye_world.x, _seat_eye_world.y, _seat_eye_world.z
	])


func _release_seat(reason: String) -> void:
	var old_id := seated_id
	is_seated = false
	seated_id = ""
	_seat_glide_t = 1.0
	_tunnel_inserting = false
	_tunnel_rail_latched = false
	velocity = _seat_forward * 0.25
	frictionless_drift = true
	_ambient_stall_timer = 0.0
	_ambient_drift_suppressed = true
	print("[SEAT] RELEASED seat=%s reason=%s vel=%.2f" % [old_id, reason, velocity.length()])


func _compute_ambient_drift_velocity() -> Vector3:
	_ambient_kick_count += 1
	var dir := (-camera.global_basis.z).normalized()
	if dir.length_squared() < 0.001:
		dir = Vector3(0.0, 0.0, -1.0)
	print("[FLOAT] AMBIENT_DRIFT kick=%d speed=%.2f dir=(%.3f,%.3f,%.3f)" % [
		_ambient_kick_count, AMBIENT_PUSH_SPEED, dir.x, dir.y, dir.z
	])
	return dir * AMBIENT_PUSH_SPEED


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


func _raycast_displays(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = DISPLAY_RAY_MAX_DIST) -> Dictionary:
	if _fs_overlay != null and _fs_overlay.is_open():
		return _fs_overlay.raycast_uv(ray_origin, ray_dir, max_dist)

	var d_len := ray_dir.length()
	if d_len < 0.0001:
		return {"hit": false}
	var dir := ray_dir / d_len

	var best := {"hit": false}
	var best_dist := max_dist
	for d in displays:
		var d3 := d as Node3D
		if d3 == null or not is_instance_valid(d3):
			continue
		if d3 is ConsoleKit:
			var ck_hit: Dictionary = (d3 as ConsoleKit).raycast_uv(ray_origin, dir, best_dist)
			if bool(ck_hit.get("hit", false)) and float(ck_hit.get("dist", 999.0)) < best_dist:
				best_dist = float(ck_hit["dist"])
				best = {
					"hit": true,
					"display": d,
					"is_fullscreen": false,
					"uv": ck_hit["uv"],
					"dist": best_dist,
				}
			continue
		var scr_sz: Vector2 = d3.get_screen_size() if d3.has_method("get_screen_size") else Vector2(1.06, 0.66)
		var inv_d: Transform3D = d3.global_transform.affine_inverse()
		var lo := inv_d * ray_origin
		var ld := inv_d.basis * dir
		if ld.z >= -0.0001:
			continue
		var t := (0.002 - lo.z) / ld.z
		if t > 0.05 and t <= best_dist:
			var p := lo + ld * t
			if absf(p.x) <= scr_sz.x * 0.5 and absf(p.y) <= scr_sz.y * 0.5:
				best_dist = t
				var u := (p.x / scr_sz.x) + 0.5
				var v := 0.5 - (p.y / scr_sz.y)
				best = {
					"hit": true,
					"display": d,
					"is_fullscreen": false,
					"uv": Vector2(clampf(u, 0.0, 1.0), clampf(v, 0.0, 1.0)),
					"dist": t,
				}
	return best


func _update_aim_laser(
	laser: MeshInstance3D,
	mat: StandardMaterial3D,
	active: bool,
	hit_query: Dictionary,
	grabbing: bool,
	disp_hit_dist: float = -1.0,
	fs_open: bool = false
) -> void:
	if not laser or not mat:
		return
	laser.visible = active
	if not active:
		return
	mat.no_depth_test = fs_open
	mat.render_priority = 12 if fs_open else 0
	var is_hit := bool(hit_query.get("hit", false))
	var rail_dist := float(hit_query.get("dist", 999.0)) if is_hit else 999.0
	if disp_hit_dist > 0.0 and (fs_open or disp_hit_dist < rail_dist):
		var dlen := clampf(disp_hit_dist, 0.10, DISPLAY_RAY_MAX_DIST)
		laser.scale = Vector3(1.0, 1.0, dlen)
		laser.position = Vector3(0.0, 0.0, -dlen * 0.5)
		mat.albedo_color = Color(0.45, 0.88, 1.0)
	elif grabbing or is_hit:
		var hit_len := clampf(float(hit_query.get("dist", 2.0)), 0.15, 4.0) if is_hit else 2.6
		laser.scale = Vector3(1.0, 1.0, hit_len)
		laser.position = Vector3(0.0, 0.0, -hit_len * 0.5)
		mat.albedo_color = Color(0.45, 0.88, 1.0)
	else:
		laser.scale = Vector3(1.0, 1.0, 2.6)
		laser.position = Vector3(0.0, 0.0, -1.3)
		mat.albedo_color = Color(0.22, 0.42, 0.66)


func _bounce_velocity(normal: Vector3, is_anchored: bool, retain: float = FREE_BOUNCE_RETAIN) -> void:
	if is_anchored:
		velocity = Vector3.ZERO
		return
	var vn := velocity.dot(normal)
	if vn < 0.0:
		velocity = (velocity - normal * (2.0 * vn)) * retain


func _resolve_box_collider(head: Vector3, col: Dictionary, pad: float) -> Dictionary:
	var xf: Transform3D = col["transform"]
	var he: Vector3 = col["half_extents"]
	var local_p := xf.affine_inverse() * head
	var clamped := Vector3(
		clampf(local_p.x, -he.x, he.x),
		clampf(local_p.y, -he.y, he.y),
		clampf(local_p.z, -he.z, he.z)
	)
	var diff := local_p - clamped
	var dist_sq := diff.length_squared()
	var r := PLAYER_FIXTURE_RADIUS
	if dist_sq >= r * r:
		return {"hit": false}

	var local_n := Vector3.ZERO
	var push_len := 0.0
	if dist_sq > 0.000001:
		var dist := sqrt(dist_sq)
		local_n = diff / dist
		push_len = (r - dist) + pad
	else:
		# Inside box: push out along minimum-penetration axis so player never ends up trapped inside.
		var pen_x := he.x - absf(local_p.x)
		var pen_y := he.y - absf(local_p.y)
		var pen_z := he.z - absf(local_p.z)
		if pen_x <= pen_y and pen_x <= pen_z:
			local_n = Vector3(-1.0 if local_p.x < 0.0 else 1.0, 0.0, 0.0)
			push_len = pen_x + r + pad
		elif pen_y <= pen_z:
			local_n = Vector3(0.0, -1.0 if local_p.y < 0.0 else 1.0, 0.0)
			push_len = pen_y + r + pad
		else:
			local_n = Vector3(0.0, 0.0, -1.0 if local_p.z < 0.0 else 1.0)
			push_len = pen_z + r + pad

	var world_n := (xf.basis * local_n).normalized()
	return {"hit": true, "normal": world_n, "push": world_n * push_len}


func _resolve_cyl_collider(head: Vector3, col: Dictionary, pad: float) -> Dictionary:
	var c: Vector3 = col["center"]
	var min_y: float = float(col.get("min_y", 0.0))
	var max_y: float = float(col.get("max_y", 4.2))
	var r_tot: float = float(col.get("radius", 0.03)) + PLAYER_FIXTURE_RADIUS
	if head.y < min_y - PLAYER_FIXTURE_RADIUS or head.y > max_y + PLAYER_FIXTURE_RADIUS:
		return {"hit": false}
	var dx := head.x - c.x
	var dz := head.z - c.z
	var d_sq := dx * dx + dz * dz
	if d_sq >= r_tot * r_tot:
		return {"hit": false}
	var d := sqrt(d_sq)
	var world_n := Vector3(dx / d, 0.0, dz / d) if d > 0.0001 else Vector3(1.0, 0.0, 0.0)
	var push_len := (r_tot - d) + pad
	return {"hit": true, "normal": world_n, "push": world_n * push_len}


func _log_bounce(hit_label: String, normal: Vector3, v_in: Vector3, post_head: Vector3) -> void:
	var last_t: float = float(_last_hit_log_times.get(hit_label, -10.0))
	if (_clock - last_t) < 0.35:
		return
	_last_hit_log_times[hit_label] = _clock
	var retain := velocity.length() / maxf(v_in.length(), 0.0001)
	print("[FLOAT] MIRROR_BOUNCE hit=%s n=(%.3f,%.3f,%.3f) v_in=(%.3f,%.3f,%.3f) v_out=(%.3f,%.3f,%.3f) retain=%.2f head=(%.2f,%.2f,%.2f)" % [
		hit_label, normal.x, normal.y, normal.z,
		v_in.x, v_in.y, v_in.z,
		velocity.x, velocity.y, velocity.z, retain,
		post_head.x, post_head.y, post_head.z,
	])


func _enforce_cabin_bounds(is_anchored: bool = false) -> void:
	if _is_far_outside_vehicle(camera.global_position):
		return
	var max_r := (registry.cabin_radius if registry else HandrailRegistry.DEFAULT_CABIN_RADIUS) - WALL_CLEARANCE
	var max_y := (registry.cabin_height if registry else HandrailRegistry.DEFAULT_CABIN_HEIGHT) - CEIL_HEAD_MARGIN
	var pad := 0.0 if is_anchored else 0.005

	if tunnel_bounds_enabled:
		var h0 := camera.global_position
		if h0.y >= 4.20:
			# Inside Orion capsule (y >= 6.40) or vertical NDS tunnel (4.20 <= y < 6.40)
			for _tp in range(2):
				var ht := camera.global_position
				if ht.y >= 6.40:
					# Orion forward hatch + annular mate-plane collar at y = 6.40..6.48:
					# Only the r <= 0.24 m bore is passable when open; off-axis pushes hit the solid nose bulkhead at y = 6.48.
					var off_h := Vector2(ht.x, ht.z)
					if (not tunnel_orion_hatch_open or off_h.length() > 0.28) and ht.y < 6.48:
						var v_in := velocity
						origin.position.y += (6.48 - ht.y) + pad
						if is_anchored: velocity = Vector3.ZERO
						elif v_in.y < 0.0: _bounce_velocity(Vector3.UP, false)
						ht = camera.global_position
						off_h = Vector2(ht.x, ht.z)
					if tunnel_orion_hatch_open and ht.y < 6.48 and off_h.length() > 0.24:
						var nh := off_h.normalized()
						var push_h := (off_h.length() - 0.24) + pad
						var inward_h := Vector3(-nh.x, 0.0, -nh.y)
						var v_in := velocity
						origin.position += inward_h * push_h
						if is_anchored: velocity = Vector3.ZERO
						elif v_in.dot(inward_h) < 0.0: _bounce_velocity(inward_h, false, 0.30)
						ht = camera.global_position
					if ht.y > 9.70:
						var v_in := velocity
						origin.position.y -= (ht.y - 9.70) + pad
						if is_anchored: velocity = Vector3.ZERO
						elif v_in.y > 0.0: _bounce_velocity(Vector3.DOWN, false)
						ht = camera.global_position
					if ht.y >= 6.48:
						# Exact STATIONS superellipse cross-section bound (0.05 m wall clearance; all 5 capsule rails sit at u <= 0.889)
						var st := _get_orion_station(ht.y - 8.40)
						var rx := maxf(float(st[0]) - 0.05, 0.30)
						var ry := maxf(float(st[1]) - 0.05, 0.30)
						var cz := 1.50 - float(st[2])
						var exp_n := float(st[3])
						var nx_e := ht.x / rx
						var nz_e := (ht.z - cz) / ry
						var u_se := pow(absf(nx_e), exp_n) + pow(absf(nz_e), exp_n)
						if u_se > 1.0:
							var k_se := pow(u_se, 1.0 / exp_n)
							var sc := (1.0 - (0.0 if is_anchored else 0.004)) / k_se
							var tgt_x := ht.x * sc
							var tgt_z := cz + (ht.z - cz) * sc
							var inward_c := Vector3(tgt_x - ht.x, 0.0, tgt_z - ht.z)
							if inward_c.length_squared() > 0.000001:
								var in_n := inward_c.normalized()
								var v_in := velocity
								origin.position += inward_c
								if is_anchored:
									velocity = Vector3.ZERO
								elif v_in.dot(in_n) < 0.0:
									_bounce_velocity(in_n, false)
				else:
					# Cylindrical NDS tunnel (4.20 <= y < 6.40): enforce both hatches + 0.44m cylinder radius
					if not tunnel_orion_hatch_open and ht.y > 6.18:
						var v_in := velocity
						origin.position.y -= (ht.y - 6.18) + pad
						if is_anchored: velocity = Vector3.ZERO
						elif v_in.y > 0.0: _bounce_velocity(Vector3.DOWN, false)
						ht = camera.global_position
					if not tunnel_hls_hatch_open and ht.y < 4.42:
						var v_in := velocity
						origin.position.y += (4.42 - ht.y) + pad
						if is_anchored: velocity = Vector3.ZERO
						elif v_in.y < 0.0: _bounce_velocity(Vector3.UP, false)
						ht = camera.global_position
					var off_t := Vector2(ht.x, ht.z)
					if off_t.length() > 0.24:
						var nt := off_t.normalized()
						var push_t := (off_t.length() - 0.24) + pad
						var inward_t := Vector3(-nt.x, 0.0, -nt.y)
						var v_in := velocity
						origin.position += inward_t * push_t
						if is_anchored: velocity = Vector3.ZERO
						elif v_in.dot(inward_t) < 0.0: _bounce_velocity(inward_t, false, 0.30)
			return
		# Inside HLS cabin (y < 4.20): only the r <= 0.28 m open hatch collar rises above max_y; everywhere else hits solid roof at max_y
		if tunnel_hls_hatch_open and h0.y > max_y and Vector2(h0.x, h0.z).length() <= 0.28:
			var off_m := Vector2(h0.x, h0.z)
			if off_m.length() > 0.24:
				var nm := off_m.normalized()
				var push_m := (off_m.length() - 0.24) + pad
				var inward_m := Vector3(-nm.x, 0.0, -nm.y)
				var v_in := velocity
				origin.position += inward_m * push_m
				if is_anchored: velocity = Vector3.ZERO
				elif v_in.dot(inward_m) < 0.0: _bounce_velocity(inward_m, false, 0.30)
			return

	for _pass in range(2):
		var head := camera.global_position
		var any_hit := false

		# 1. Solid interior fixtures first (displays, seats, lockers, poles)
		for col in fixture_colliders:
			var shape := str(col.get("shape", "box"))
			var res: Dictionary = (
				_resolve_cyl_collider(head, col, pad) if shape == "cylinder"
				else _resolve_box_collider(head, col, pad)
			)
			if bool(res.get("hit", false)):
				any_hit = true
				var n: Vector3 = res["normal"]
				var push: Vector3 = res["push"]
				var v_in := velocity
				origin.position += push
				head = camera.global_position
				if is_anchored:
					velocity = Vector3.ZERO
				elif v_in.dot(n) < 0.0:
					_bounce_velocity(n, false)
					if v_in.length() >= 0.02:
						_log_bounce(str(col.get("id", "fixture")), n, v_in, head)

		# 2. Cabin shell (cylindrical wall, deck floor, ceiling)
		var hvec := Vector2(head.x, head.z)
		var r := hvec.length()
		if r > max_r:
			any_hit = true
			var n2 := hvec / r
			var push_r := (r - max_r) + pad
			var inward := Vector3(-n2.x, 0.0, -n2.y)
			var v_in_w := velocity
			origin.position += Vector3(-n2.x * push_r, 0.0, -n2.y * push_r)
			head = camera.global_position
			if is_anchored:
				velocity = Vector3.ZERO
			elif v_in_w.dot(inward) < 0.0:
				_bounce_velocity(inward, false)
				if v_in_w.length() >= 0.02:
					_log_bounce("wall", inward, v_in_w, head)

		if head.y < FLOOR_HEAD_MIN:
			any_hit = true
			var v_in_f := velocity
			origin.position.y += (FLOOR_HEAD_MIN - head.y) + pad
			head = camera.global_position
			if is_anchored:
				velocity = Vector3.ZERO
			elif v_in_f.dot(Vector3.UP) < 0.0:
				_bounce_velocity(Vector3.UP, false)
				if v_in_f.length() >= 0.02:
					_log_bounce("floor", Vector3.UP, v_in_f, head)
		elif head.y > max_y:
			any_hit = true
			var v_in_c := velocity
			origin.position.y -= (head.y - max_y) + pad
			head = camera.global_position
			if is_anchored:
				velocity = Vector3.ZERO
			elif v_in_c.dot(Vector3.DOWN) < 0.0:
				_bounce_velocity(Vector3.DOWN, false)
				if v_in_c.length() >= 0.02:
					_log_bounce("ceiling", Vector3.DOWN, v_in_c, head)

		if not any_hit:
			break
