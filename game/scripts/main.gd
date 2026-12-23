# Shackleton 2030 - Wave 1 Vertical Slice.
# Wires: ShipState, HandrailRegistry, CabinBuilder, ExteriorView, 3x CrewDisplay,
# ZeroGRig (OpenXR + fallback), and ShipComputer (data-driven scripted callouts).
extends Node3D

const SPAWN_CALLOUT_DELAY := 1.2
const WINDOW_TRIGGER_Z := -1.65
const WINDOW_TRIGGER_DIST := 2.40
const IDLE_TRIGGER_SEC := 60.0
const DISPLAY_REFRESH_SEC := 0.50
const PERF_LOG_SEC := 1.0
const SPAWN_CONTROLS_HINT := "WASD drift · hold LMB/RMB to grab rails · Space brake"

var xr_interface: XRInterface
var xr_active := false

var ship_state: ShipState
var handrail_registry: HandrailRegistry
var cabin: CabinBuilder
var exterior: ExteriorView
var rig: ZeroGRig
var computer: ShipComputer
var displays: Array[CrewDisplay] = []

var _elapsed: float = 0.0
var _idle_seconds: float = 0.0
var _display_timer: float = 0.0
var _perf_timer: float = 0.0
var _frames_in_window: int = 0
var _frame_total: int = 0
var _last_head_pos: Vector3 = Vector3.ZERO
var _controls_hint_cleared := false


func _ready() -> void:
	ship_state = ShipState.new()
	ship_state.name = "ShipState"
	add_child(ship_state)

	handrail_registry = HandrailRegistry.new()
	handrail_registry.name = "HandrailRegistry"
	add_child(handrail_registry)

	exterior = ExteriorView.new()
	exterior.name = "ExteriorView"
	add_child(exterior)
	exterior.build()

	cabin = CabinBuilder.new()
	cabin.name = "CabinBuilder"
	add_child(cabin)
	cabin.build(handrail_registry)

	_build_displays()

	var all_colliders: Array[Dictionary] = cabin.fixture_colliders.duplicate()
	for d in displays:
		all_colliders.append(d.get_wall_collider_dict())

	rig = ZeroGRig.new()
	rig.name = "ZeroGRig"
	add_child(rig)
	rig.build(handrail_registry, all_colliders)
	rig.set_displays(displays)
	rig.rail_grabbed.connect(_on_rail_grabbed)
	rig.player_input_activity.connect(_on_player_activity)

	computer = ShipComputer.new()
	computer.name = "ShipComputer"
	add_child(computer)
	computer.setup(ship_state, displays, rig.camera)

	_start_xr()
	rig.set_desktop_fallback(not (xr_active and get_viewport().use_xr))
	_last_head_pos = rig.camera.position

	# Initial immediate draw so crew displays are populated from frame 1 with controls hint
	for d in displays:
		d.set_controls_hint(SPAWN_CONTROLS_HINT)
	_refresh_displays()
	print("[W1] Shackleton 2030 ready | rails=%d displays=%d xr=%s" % [
		handrail_registry.get_rail_count(),
		displays.size(),
		"yes" if xr_active else "no",
	])


func _build_displays() -> void:
	# Three displays in the SpaceX UI language (near-black, thin white lines, one muted blue):
	# 1. Mid-port stanchion panel visible at spawn and nearest display on spawn
	# 2. Flanking port window panel
	# 3. Flanking starboard window panel (nearest when looking out at Earth/Moon on the right)
	var specs := [
		{
			"id": "disp_mid_port",
			"role": "CABIN OPS",
			"pos": Vector3(-1.12, 1.82, -0.55),
			"look_at": Vector3(0.0, 1.82, 1.85),
			"size": Vector2(0.96, 0.60),
		},
		{
			"id": "disp_win_stbd",
			"role": "GUIDANCE",
			"pos": Vector3(2.12, 1.82, -2.75),
			"look_at": Vector3(0.0, 1.82, -1.00),
			"size": Vector2(1.02, 0.64),
		},
		{
			"id": "disp_aft_hatch",
			"role": "SYSTEMS",
			"pos": Vector3(2.65, 1.85, 2.85),
			"look_at": Vector3(0.0, 1.85, 0.50),
			"size": Vector2(0.96, 0.60),
		},
	]
	for sp in specs:
		var d := CrewDisplay.new()
		add_child(d)
		d.build(sp["id"], sp["role"], sp["size"])
		d.global_position = sp["pos"]
		# Display screen faces local +Z; look_at aligns -Z toward target, so rotate 180 deg Y.
		d.look_at(sp["look_at"], Vector3.UP)
		d.rotate_object_local(Vector3.UP, PI)
		displays.append(d)


func _start_xr() -> void:
	xr_interface = XRServer.find_interface("OpenXR")
	if xr_interface and xr_interface.is_initialized():
		xr_active = true
	elif xr_interface and xr_interface.initialize():
		xr_active = true
	if xr_active:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
		print("[W1] OpenXR initialised; viewport.use_xr = true (stereo)")
		if xr_interface.has_signal("session_begun"):
			xr_interface.connect("session_begun", func():
				print("[W1] OpenXR session begun")
				if rig:
					rig.on_xr_session_begun()
			)
	else:
		print("[W1] OpenXR not available - desktop fallback (mono)")


func _on_rail_grabbed(_id: String, _kind: String) -> void:
	_idle_seconds = 0.0
	if not _controls_hint_cleared:
		_controls_hint_cleared = true
		for d in displays:
			d.set_controls_hint("")
		print("[W1] Controls hint cleared permanently after first grab")
	computer.trigger_event("on_first_grab")


func _on_player_activity() -> void:
	_idle_seconds = 0.0


func _refresh_displays() -> void:
	var tel := ship_state.get_telemetry_dict()
	var stat := rig.get_status_summary()
	for d in displays:
		d.update_state(tel, stat)


func _process(delta: float) -> void:
	_elapsed += delta
	_frame_total += 1
	_frames_in_window += 1
	_display_timer += delta
	_perf_timer += delta

	# Track local HMD motion so passive ambient drift does not reset the 60s idle timer
	var head_pos := rig.get_head_position()
	var local_head_pos := rig.camera.position
	if local_head_pos.distance_to(_last_head_pos) > 0.04:
		_idle_seconds = 0.0
		_last_head_pos = local_head_pos
	else:
		_idle_seconds += delta

	# Wave 1 scripted callout triggers (PRD §A6B + directive work item 4)
	if _elapsed >= SPAWN_CALLOUT_DELAY and not computer.has_fired("on_first_spawn"):
		computer.trigger_event("on_first_spawn")

	var dist_to_window := head_pos.distance_to(cabin.window_center_world)
	if (head_pos.z < WINDOW_TRIGGER_Z or dist_to_window < WINDOW_TRIGGER_DIST) and not computer.has_fired("on_first_window_approach"):
		computer.trigger_event("on_first_window_approach")

	if _idle_seconds >= IDLE_TRIGGER_SEC and not computer.has_fired("on_idle_60s"):
		computer.trigger_event("on_idle_60s")

	# Refresh crew displays at 4 Hz (keeps GLES3 GPU upload overhead negligible)
	if _display_timer >= DISPLAY_REFRESH_SEC:
		_display_timer = 0.0
		_refresh_displays()

	# 1 Hz structured telemetry & performance log for emulator verification
	if _perf_timer >= PERF_LOG_SEC:
		var measured_fps := float(_frames_in_window) / _perf_timer
		var ft_ms := 1000.0 / maxf(measured_fps, 0.1)
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		print("[W1] t=%.1f fps=%.1f eng_fps=%d ft=%.1fms draws=%d prims=%d pos=(%.2f,%.2f,%.2f) vel=%.2f drift=%s idle=%.1fs xr=%s" % [
			_elapsed,
			measured_fps,
			Engine.get_frames_per_second(),
			ft_ms,
			draws,
			prims,
			head_pos.x,
			head_pos.y,
			head_pos.z,
			rig.velocity.length(),
			str(rig.frictionless_drift),
			_idle_seconds,
			"stereo" if (xr_active and get_viewport().use_xr) else "mono",
		])
		_frames_in_window = 0
		_perf_timer = 0.0

	# Desktop dev aid: `-- --w1-shot=<abs path>` saves a screenshot at frame 60 and quits.
	if _frame_total == 60:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--w1-shot="):
				get_viewport().get_texture().get_image().save_png(a.trim_prefix("--w1-shot="))
				get_tree().quit()
