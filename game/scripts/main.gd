# Shackleton 2030 — Wave 2 Mission Director.
# Persistent OpenXR runtime + Mission Select + Orbital Beats 1-5 + untouched Wave 1 HLS Cabin + §A6B ShipComputer.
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

# Persistent OpenXR origin used by Mission Select & Beats 1-5 (hidden while in Wave 1 Cabin)
var menu_origin: XROrigin3D
var menu_cam: XRCamera3D
var menu_left: XRController3D
var menu_right: XRController3D
var menu_laser: MeshInstance3D
var menu_overlay: GlassMonitorOverlay

var active_mode := "mission_select"
var full_run := false
var active_scene: Node3D
var _mode_elapsed: float = 0.0
var _menu_recentered := false
var _menu_recenter_frames := 0
var _prev_menu_click := false

# Wave 1 Cabin container & references (untouched Wave 1 scripts!)
var cabin_root: Node3D
var ship_state: ShipState
var handrail_registry: HandrailRegistry
var cabin: CabinBuilder
var exterior: ExteriorView
var rig: ZeroGRig
var computer: ShipComputer
var _cabin_console: ConsoleKit = null
var _cabin_consoles: Array[ConsoleKit] = []
var _cabin_registry: ActionRegistry = null
var _cabin_console_timer := 0.0
var _hatch_sink_active := false
var _hatch_sink_t := 0.0
var _lmb_pressed_on_hatch := false
var _hatch_prompt_shown := false
var _menu_visor_sheen: MeshInstance3D = null
var _tour_fps_enabled := false
var _tour_fps_label: Label3D = null
var _crew_line_idx := 0
const CABIN_CREW_LINES := [
	"Reactor yard's staged 47 meters west of the cargo depot — batch processing brings it up to 20 kW.",
	"Shackleton rim stays in grazing sun while the crater floor holds permanent ice. Unbuckle when you're ready for descent.",
	"Third shift telemetry looks nominal. VIPER's already scanning the rim edge out east.",
]
var orion_tunnel: OrionNdsTunnel
var hls_companion: Node3D
var displays: Array[CrewDisplay] = []

var _elapsed: float = 0.0
var _idle_seconds: float = 0.0
var _display_timer: float = 0.0
var _display_stagger_idx: int = 0
var _companion_look_timer: float = 0.0
var _perf_timer: float = 0.0
var _frames_in_window: int = 0
var _frame_total: int = 0
var _last_head_pos: Vector3 = Vector3.ZERO
var _controls_hint_cleared := false
var _unit_boot_elapsed := 0.0
var _unit_boot_stage := 0
var _unit_boot_done := false
var _seated_wakeup_active := false
var _has_unbuckled_once := false
var _belt_animating := false
var _belt_anim_t := 0.0
var _belt_hint_timer := 0.0
var _belt_hint_text := ""
var _lmb_down := false
var _lmb_dragged := false
var _lmb_press_pos := Vector2.ZERO
var _lmb_travel_px: float = 0.0
var _prev_lmb_down := false
var _lmb_hold_sec: float = 0.0
var _lmb_long_press_fired := false
var _rmb_down := false
var _rmb_dragged := false
var _rmb_press_pos := Vector2.ZERO
var _rmb_travel_px: float = 0.0
var _prev_rmb_down := false
var _ptr_pos := Vector2.ZERO
var _has_ptr := false
var _menu_yaw_override: float = 0.0
var _float_guide_light: Node3D = null
var objectives := ObjectiveSystem.new()
var _prev_hatch_xr := false

# Opt-in verification overrides from user://verify_input.json (disabled when absent)
var _verify_cfg: Dictionary = {}
var _verify_probes: Array = []
var _verify_fired_probes: Dictionary = {}
var _force_offline := false
var _relay_override := ""
var _verify_menu_opened := false
var _verify_menu_tapped := false
var _verify_menu_closed := false
var _verify_orion_hatch_opened := false
var _verify_hls_hatch_opened := false
var _held_beat4_ctrl := ""
var _verify_cap_fired: Dictionary = {}
var _verify_tr_fired: Dictionary = {}
var _verify_mp_fired: Dictionary = {}
var _look_window_active := false


func _ready() -> void:
	_load_verify_cfg()
	_build_menu_rig()
	_start_xr()

	var start_m := str(_verify_cfg.get("start_mode", "mission_select"))
	if start_m == "full" or start_m == "new_game":
		_enter_mode("cabin", true)
	else:
		_enter_mode(start_m, false, bool(_verify_cfg.get("from_beat5", false)))


func _load_verify_cfg() -> void:
	const VERIFY_PATH := "user://verify_input.json"
	if not FileAccess.file_exists(VERIFY_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VERIFY_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		_verify_cfg = parsed
		_tour_fps_enabled = bool(_verify_cfg.get("tour_fps", false))
		_force_offline = bool(_verify_cfg.get("force_offline", false))
		_relay_override = str(_verify_cfg.get("relay_base_url", ""))
		_verify_probes = _verify_cfg.get("computer_probes", [])
		print("[W2] Loaded verify config start_mode=%s offline=%s probes=%d" % [
			str(_verify_cfg.get("start_mode", "mission_select")),
			str(_force_offline),
			_verify_probes.size(),
		])


func _build_menu_rig() -> void:
	menu_origin = XROrigin3D.new()
	menu_origin.name = "MenuXROrigin"
	add_child(menu_origin)

	menu_cam = XRCamera3D.new()
	menu_cam.name = "MenuXRCamera"
	menu_cam.near = 0.08
	menu_cam.far = 5000.0
	menu_cam.cull_mask = 0xFFFFF & ~((1 << 1) | (1 << 19))  # show world + crew_v5 layers 11-19; hide FP head (layers 2, 20)
	menu_origin.add_child(menu_cam)

	menu_left = XRController3D.new()
	menu_left.name = "menu_left_hand"
	menu_left.tracker = &"left_hand"
	menu_left.pose = &"aim"
	menu_origin.add_child(menu_left)

	menu_right = XRController3D.new()
	menu_right.name = "menu_right_hand"
	menu_right.tracker = &"right_hand"
	menu_right.pose = &"aim"
	menu_origin.add_child(menu_right)

	menu_laser = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.008, 0.008, 3.2)
	menu_laser.mesh = lm
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color(0.85, 0.88, 0.92)
	menu_laser.material_override = lmat
	menu_laser.position = Vector3(0.0, 0.0, -1.6)
	menu_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	menu_laser.visible = false
	menu_right.add_child(menu_laser)

	menu_overlay = GlassMonitorOverlay.new()
	menu_origin.add_child(menu_overlay)
	menu_overlay.build(menu_cam)
	_menu_visor_sheen = preload("res://scripts/visor_sheen.gd").attach(menu_cam, 1)
	_menu_visor_sheen.visible = false
	_tour_fps_label = Label3D.new()
	_tour_fps_label.name = "TourDebugFpsLabel"
	_tour_fps_label.double_sided = false
	_tour_fps_label.text = "FPS: --"
	_tour_fps_label.pixel_size = 0.0008
	_tour_fps_label.font_size = 28
	_tour_fps_label.modulate = Color(0.55, 0.96, 1.0)
	_tour_fps_label.outline_size = 6
	_tour_fps_label.no_depth_test = true
	_tour_fps_label.render_priority = 20
	_tour_fps_label.position = Vector3(0.16, 0.14, -0.55)
	_tour_fps_label.visible = _tour_fps_enabled
	menu_cam.add_child(_tour_fps_label)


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
				_menu_recentered = false
				_menu_recenter_frames = 0
				if rig:
					rig.on_xr_session_begun()
			)
	else:
		print("[W1] OpenXR not available - desktop fallback (mono)")


func _clear_active() -> void:
	if active_scene and is_instance_valid(active_scene):
		active_scene.queue_free()
		active_scene = null
	if cabin_root and is_instance_valid(cabin_root):
		cabin_root.queue_free()
		cabin_root = null
	rig = null
	cabin = null
	exterior = null
	ship_state = null
	handrail_registry = null
	computer = null
	_cabin_console = null
	_cabin_consoles.clear()
	_cabin_registry = null
	_hatch_sink_active = false
	_hatch_sink_t = 0.0
	_lmb_pressed_on_hatch = false
	_hatch_prompt_shown = false
	orion_tunnel = null
	hls_companion = null
	displays.clear()
	if menu_overlay and menu_overlay.is_open():
		menu_overlay.close("mode_switch")


func _align_menu_camera(anchor: Vector3, look_tgt: Vector3) -> void:
	var tgt_dir := look_tgt - anchor
	var tgt_yaw := 0.0
	if Vector2(tgt_dir.x, tgt_dir.z).length_squared() > 0.001:
		tgt_yaw = atan2(-tgt_dir.x, -tgt_dir.z)
	var hmd_fwd := -menu_cam.basis.z
	var hmd_yaw := 0.0
	if Vector2(hmd_fwd.x, hmd_fwd.z).length_squared() > 0.001:
		hmd_yaw = atan2(-hmd_fwd.x, -hmd_fwd.z)
	menu_origin.rotation = Vector3(0.0, tgt_yaw - hmd_yaw, 0.0)
	menu_origin.position = anchor - (menu_origin.basis * menu_cam.position)
	_menu_yaw_override = tgt_yaw


func _enter_mode(mode: String, is_full_run: bool, from_beat5: bool = false) -> void:
	if mode == "mission_control" or mode == "beat4" or mode == "beat5":
		print("[GAME] BLOCKED parked=%s" % mode)
		if active_scene and active_scene.has_method("show_parked_notice"):
			active_scene.call("show_parked_notice", mode)
		return
	_clear_active()
	active_mode = mode
	full_run = is_full_run
	_mode_elapsed = 0.0
	_elapsed = 0.0
	_idle_seconds = 0.0
	_perf_timer = 0.0
	_frames_in_window = 0
	_controls_hint_cleared = false
	_unit_boot_elapsed = 0.0
	_unit_boot_stage = 0
	_unit_boot_done = false
	_seated_wakeup_active = false
	_has_unbuckled_once = false
	_belt_animating = false
	_belt_anim_t = 0.0
	_belt_hint_timer = 0.0
	_belt_hint_text = ""
	_verify_fired_probes.clear()
	_verify_menu_opened = false
	_verify_menu_tapped = false
	_verify_menu_closed = false
	_verify_orion_hatch_opened = false
	_verify_hls_hatch_opened = false
	_verify_cap_fired.clear()
	_verify_tr_fired.clear()
	_verify_mp_fired.clear()
	_look_window_active = false
	print("[W2] ENTER_MODE mode=%s full_run=%s" % [mode, str(full_run)])
	if mode == "cabin" and full_run:
		print("[GAME] START spine=hls_cabin")
	elif (mode == "mission_control" or mode == "beat4" or mode == "beat5") and not full_run:
		print("[GAME] START parked=%s" % mode)

	if mode == "cabin" and (not full_run or from_beat5):
		objectives.start_thread(0)
		menu_origin.visible = false
		_enter_cabin(from_beat5)
		return
	var start_in_float_cabin := (mode == "cabin" and full_run and not from_beat5)
	if start_in_float_cabin:
		active_mode = "surface"
		mode = "surface"
		objectives.start_thread(0)

	if not menu_origin.get_parent():
		add_child(menu_origin)
	menu_origin.visible = true
	menu_cam.current = true
	menu_cam.near = 0.05
	menu_cam.far = 18500.0 if (mode == "descent" or mode == "surface") else 3600.0
	if _menu_visor_sheen:
		_menu_visor_sheen.visible = (mode == "descent")
	_menu_recentered = false
	_menu_recenter_frames = 0

	if mode == "mission_select":
		var ms := MissionSelectScene.new()
		add_child(ms)
		ms.build("LOCAL MODE" if _force_offline else "OPENAI/GPT-4.1-MINI READY")
		ms.beat_selected.connect(func(mid: String, fr: bool): _enter_mode(mid, fr))
		active_scene = ms
		_align_menu_camera(ms.camera_anchor, ms.camera_look_at)
	elif mode == "beat1":
		var b1 := Beat1Launch.new()
		add_child(b1)
		b1.build()
		b1.next_requested.connect(func(): _enter_mode("beat2", full_run))
		b1.menu_requested.connect(func(): _enter_mode("mission_select", false))
		b1.beat_completed.connect(func(_id): if full_run: _enter_mode("beat2", true))
		active_scene = b1
		_align_menu_camera(b1.camera_anchor, b1.camera_look_at)
	elif mode == "beat2":
		var b2 := Beat2LeoTopoff.new()
		add_child(b2)
		b2.build()
		b2.next_requested.connect(func(): _enter_mode("beat3", full_run))
		b2.menu_requested.connect(func(): _enter_mode("mission_select", false))
		b2.beat_completed.connect(func(_id): if full_run: _enter_mode("beat3", true))
		active_scene = b2
		_align_menu_camera(b2.camera_anchor, b2.camera_look_at)
	elif mode == "beat3":
		var b3 := Beat3HeoTopoff.new()
		add_child(b3)
		b3.build()
		b3.next_requested.connect(func(): _enter_mode("beat4", full_run))
		b3.menu_requested.connect(func(): _enter_mode("mission_select", false))
		b3.beat_completed.connect(func(_id): if full_run: _enter_mode("beat4", true))
		active_scene = b3
		_align_menu_camera(b3.camera_anchor, b3.camera_look_at)
	elif mode == "mission_control":
		var mc := MissionControlScene.new()
		add_child(mc)
		mc.build()
		mc.proceed_to_orion.connect(func(): _enter_mode("beat4", true))
		mc.menu_requested.connect(func(): _enter_mode("mission_select", false))
		active_scene = mc
		_align_menu_camera(mc.camera_anchor, mc.camera_look_at)
	elif mode == "beat4":
		var b4 := Beat4Orion.new()
		add_child(b4)
		b4.build()
		b4.next_requested.connect(func(): _enter_mode("beat5", full_run))
		b4.menu_requested.connect(func(): _enter_mode("mission_select", false))
		b4.beat_completed.connect(func(_id): if full_run: _enter_mode("beat5", true))
		active_scene = b4
		_align_menu_camera(b4.camera_anchor, b4.camera_look_at)
	elif mode == "beat5":
		var b5 := Beat5TliTransfer.new()
		add_child(b5)
		b5.build()
		b5.handoff_to_cabin.connect(func(): _enter_mode("cabin", full_run, true))
		b5.menu_requested.connect(func(): _enter_mode("mission_select", false))
		active_scene = b5
		_align_menu_camera(b5.camera_anchor, b5.camera_look_at)
	elif mode == "descent":
		var ds := DescentScene.new()
		add_child(ds)
		ds.set_objective_system(objectives)
		ds.set_xr_controllers(menu_left, menu_right)
		ds.build(_verify_cfg)
		ds.set_first_person_camera(menu_cam)
		ds.menu_requested.connect(func(): _enter_mode("mission_select", false))
		ds.airlock_ready.connect(func():
			print("[DESCENT] AIRLOCK_READY wave=3b_front_door")
			_enter_mode("surface", full_run)
		)
		active_scene = ds
		ds.sync_camera_origin(menu_origin, menu_cam)
	elif mode == "surface":
		if not start_in_float_cabin and objectives.current_idx == 0 and not objectives.thread_complete:
			objectives.start_thread(2)
		var sf := SurfaceScene.new()
		if start_in_float_cabin:
			sf.set_start_in_float_cabin(true)
		add_child(sf)
		sf.set_objective_system(objectives)
		sf.set_xr_controllers(menu_left, menu_right)
		sf.build(_verify_cfg)
		sf.set_first_person_camera(menu_cam)
		sf.menu_requested.connect(func(): _enter_mode("mission_select", false))
		active_scene = sf
		sf.sync_camera_origin(menu_origin, menu_cam)


func _enter_cabin(from_beat5: bool) -> void:
	cabin_root = Node3D.new()
	cabin_root.name = "Wave1CabinRoot"
	add_child(cabin_root)

	ship_state = ShipState.new()
	ship_state.name = "ShipState"
	cabin_root.add_child(ship_state)

	handrail_registry = HandrailRegistry.new()
	handrail_registry.name = "HandrailRegistry"
	cabin_root.add_child(handrail_registry)

	exterior = ExteriorView.new()
	exterior.name = "ExteriorView"
	cabin_root.add_child(exterior)
	exterior.build()

	cabin = CabinBuilder.new()
	cabin.name = "CabinBuilder"
	cabin_root.add_child(cabin)
	cabin.build(handrail_registry)

	_build_displays()

	var all_colliders: Array[Dictionary] = cabin.fixture_colliders.duplicate()
	for d in displays:
		all_colliders.append(d.get_wall_collider_dict())

	rig = ZeroGRig.new()
	rig.name = "ZeroGRig"
	if _verify_cfg.has("spawn_head"):
		var sh: Array = _verify_cfg["spawn_head"]
		rig.spawn_head_override = Vector3(float(sh[0]), float(sh[1]), float(sh[2]))
	elif from_beat5:
		rig.spawn_head_override = Vector3(0.0, 8.85, 0.0)
	cabin_root.add_child(rig)
	rig.build(handrail_registry, all_colliders)
	# Keep an XR camera current throughout the handoff. Detach the hidden menu rig only
	# after ZeroGRig has installed its XRCamera3D, avoiding a camera-less XR render frame.
	if menu_origin and menu_origin.get_parent():
		menu_cam.current = false
		remove_child(menu_origin)

	if from_beat5:
		orion_tunnel = OrionNdsTunnel.new()
		cabin_root.add_child(orion_tunnel)
		orion_tunnel.build(rig, cabin, handrail_registry)
		rig.set_capsule_ref(orion_tunnel.capsule)

	rig.rail_grabbed.connect(_on_rail_grabbed)
	rig.player_input_activity.connect(_on_player_activity)
	rig.set_desktop_fallback(not (xr_active and get_viewport().use_xr))
	if xr_active:
		rig.on_xr_session_begun()
	_last_head_pos = rig.camera.position

	computer = ShipComputer.new()
	computer.name = "ShipComputer"
	cabin_root.add_child(computer)
	computer.force_offline = _force_offline
	if not _relay_override.is_empty():
		computer.relay_base_url = _relay_override
	computer.setup(ship_state, displays, rig.camera)
	computer.probe_connectivity()

	if not bool(_verify_cfg.get("no_comms_ui", false)):
		_cabin_registry = ActionRegistry.new()
		_cabin_registry.register_action("unbuckle_seatbelt", "UNBUCKLE SEATBELT", func() -> bool: return rig != null and rig.is_belted, func() -> String: return "SEATBELT ALREADY RELEASED", func() -> void:
			_execute_unbuckle()
		)
		_cabin_registry.register_action("status_callout", "STATUS", func() -> bool: return true, func() -> String: return "", func() -> void:
			if computer: computer.speak_line("cabin_status", "on_first_spawn", "Cabin nominal. %.1f kPa, power %.0f%%." % [ship_state.cabin_pressure_kpa, ship_state.batt1_pct], "CABIN NOMINAL")
		)
		_cabin_registry.register_action("objectives_callout", "OBJECTIVES", func() -> bool: return true, func() -> String: return "", func() -> void:
			if computer: computer.speak_line("cabin_obj", "on_first_spawn", objectives.get_hud_line(true), objectives.get_hud_line(true))
		)
		_cabin_registry.register_action("elev_down", "DESCEND TO SURFACE", func() -> bool: return true, func() -> String: return "", func() -> void: _begin_descent("computer"))
		_cabin_registry.register_action("menu", "MENU", func() -> bool: return true, func() -> String: return "", func() -> void: _enter_mode("mission_select", false))
		_cabin_registry.register_action("test_complete_phase", "TEST: COMPLETE PHASE", func() -> bool: return OS.is_debug_build(), func() -> String: return "DEV ONLY", func() -> void:
			if not OS.is_debug_build(): print("[TEST] BLOCKED"); return
			print("[TEST] PHASE_COMPLETE phase=1")
			_begin_descent("computer")
		, true)
		_cabin_registry.register_action("test_advance_phase", "TEST: ADVANCE PHASE", func() -> bool: return OS.is_debug_build(), func() -> String: return "DEV ONLY", func() -> void:
			if not OS.is_debug_build(): print("[TEST] BLOCKED"); return
			print("[TEST] PHASE_ADVANCE from=1 to=2")
			_begin_descent("computer")
		, true)

		_cabin_console = ConsoleKit.new()
		_cabin_console.name = "FloatCabinConsole"
		cabin_root.add_child(_cabin_console)
		# Item 3 (Dec 27 playtest fix): Single central main monitor on the hull arc,
		# clear of the panoramic window and readable from both CrewSeatPort and standing.
		_cabin_console.build(780, 390, Vector2(1.24, 0.62), "float_cabin_console", "SHACKLETON 2030 · MAIN CONSOLE", "COMMS", _cabin_registry, false)
		_cabin_console.position = Vector3(-3.25, 1.68, -1.35)
		_cabin_console.look_at(Vector3(-0.4, 1.68, 0.4), Vector3.UP)
		_cabin_console.rotate_object_local(Vector3.UP, PI)
		_cabin_console.action_requested.connect(func(aid: String) -> void:
			if _cabin_registry: _cabin_registry.execute(aid)
		)
		_cabin_consoles.append(_cabin_console)

	_float_guide_light = null

	var all_monitors: Array = []
	for d in displays:
		all_monitors.append(d)
	if _cabin_console:
		all_monitors.append(_cabin_console)
	if orion_tunnel and orion_tunnel.get_panel():
		all_monitors.append(orion_tunnel.get_panel())
	if orion_tunnel and orion_tunnel.get_tunnel_panel():
		all_monitors.append(orion_tunnel.get_tunnel_panel())
	if orion_tunnel and orion_tunnel.has_method("get_orion_monitors"):
		all_monitors.append_array(orion_tunnel.get_orion_monitors())
	rig.set_displays(all_monitors)
	if _cabin_console:
		rig.shared_interact.register_display_anchor("float_cabin_console", Vector3(-2.15, 1.68, -0.75), _cabin_console.global_position, "float_cabin")
	for d in displays:
		var d_pos := (d as Node3D).global_position
		var to_center := (Vector3(0.0, d_pos.y, 0.0) - d_pos).normalized()
		rig.shared_interact.register_display_anchor(str(d.get("display_id")), d_pos + to_center * 1.15, d_pos, "float_cabin")

	# Wire click-to-seat targets on the two HLS cabin crew seats + unoccupied Orion capsule seats
	var seat_list: Array[Dictionary] = []
	for col in cabin.fixture_colliders:
		var cid := str(col.get("id", ""))
		if cid == "seat_port" or cid == "seat_stbd":
			var xf: Transform3D = col["transform"]
			var fwd := -xf.basis.z.normalized()
			var eye_w := xf.origin + Vector3(0.0, 0.56, 0.0) + fwd * 0.14
			if cabin.seat_anchors.has(cid):
				var anc_m := cabin.seat_anchors[cid] as Marker3D
				if anc_m:
					eye_w = anc_m.global_position + Vector3(0.0, 0.80, 0.0) + fwd * 0.14
			seat_list.append({
				"id": cid,
				"occupied": false,
				"transform": xf,
				"half_extents": col["half_extents"],
				"seat_base": Vector3(xf.origin.x, 0.0, xf.origin.z),
				"eye_world": eye_w,
				"forward": fwd,
			})
			# Seat cockpit console within arm's reach (~0.70 m from seated eye), mirrored to main console
			if _cabin_registry:
				var s_con := ConsoleKit.new()
				s_con.name = "SeatConsole_" + cid
				cabin_root.add_child(s_con)
				s_con.build(780, 390, Vector2(0.56, 0.28), "seat_console_" + cid, "SHACKLETON 2030 · MAIN CONSOLE", "COMMS", _cabin_registry, false)
				s_con.position = eye_w + fwd * 0.68 + Vector3(0.0, -0.11, 0.0)
				s_con.look_at(eye_w, Vector3.UP)
				s_con.rotate_object_local(Vector3.UP, PI)
				s_con.action_requested.connect(func(aid: String) -> void:
					if _cabin_registry: _cabin_registry.execute(aid)
				)
				_cabin_consoles.append(s_con)
				all_monitors.append(s_con)
	# Sync page selection across ALL cabin consoles so every monitor says the same thing
	for mc in _cabin_consoles:
		mc.page_changed.connect(func(pg: String) -> void:
			for other in _cabin_consoles:
				if other != mc and other.get_page() != pg:
					other.set_page(pg)
		)
	rig.set_displays(all_monitors)
	if orion_tunnel and orion_tunnel.has_method("get_capsule_seat_targets"):
		seat_list.append_array(orion_tunnel.get_capsule_seat_targets())
	rig.set_seat_targets(seat_list)

	if full_run and not from_beat5:
		for s in seat_list:
			if str(s.get("id", "")) == "seat_port":
				_seated_wakeup_active = true
				objectives.set_briefing_active(true)
				rig.occupy_seat_belted(s)
				rig.set_buckle_target(cabin.get_buckle_world_pos("seat_port"), 0.34)
				cabin.set_seatbelt_visible(true, "seat_port")
				if rig._robot and rig._robot.has_method("start_wakeup"):
					rig._robot.call("start_wakeup")
				break
	rig.buckle_clicked.connect(func():
		if _cabin_registry and rig and rig.is_belted:
			_cabin_registry.execute("unbuckle_seatbelt")
	)
	rig.seat_belted.connect(_on_seat_belted)
	rig.movement_blocked_by_belt.connect(_on_belt_movement_blocked)

	# Spawn blue (Pilot) companion in HLS cabin in "float" pose, raised 12 cm above floor, clear of spawn/tunnel/displays
	var astro_scene := preload("res://crew/astronaut.tscn")
	hls_companion = astro_scene.instantiate() as Node3D
	hls_companion.name = "HlsCompanionPilot"
	hls_companion.set("initial_pose", "float")
	hls_companion.position = Vector3(0.75, 0.12, -1.75)
	hls_companion.rotation_degrees = Vector3(0.0, 24.0, 0.0)
	cabin_root.add_child(hls_companion)
	hls_companion.call("set_accent", Color(0.24, 0.45, 0.74))
	hls_companion.call("set_pose", "float")
	Beat4Orion._disable_crew_shadows(hls_companion)
	print("[CREW] HLS_COMPANION role=pilot pose=float pos=(%.2f,%.2f,%.2f)" % [
		hls_companion.position.x, hls_companion.position.y, hls_companion.position.z
	])
	if rig:
		rig.set_crew_targets([{"id": "vance", "node": hls_companion, "offset": Vector3(0.0, 1.05, 0.0), "radius": 0.68}])
		if not rig.crew_clicked.is_connected(_on_crew_clicked):
			rig.crew_clicked.connect(_on_crew_clicked)

	for d in displays:
		d.set_controls_hint(objectives.get_hud_line(true))
	_refresh_displays(true)

	if orion_tunnel:
		orion_tunnel.arrived_in_cabin.connect(func():
			if computer:
				computer.speak_line(
					"w2_b5_arrival",
					"on_beat5_arrival",
					"Transfer complete. Unit OPT-SHK-01 stationed at HLS Shackleton. Powered descent is next.",
					"TRANSFER COMPLETE · UNIT OPT-SHK-01 STATIONED · DESCENT IS NEXT",
					"res://audio/wave2/hls_b5_arrival.wav",
					6.8
				)
		)

	print("[UNIT] WAKE unit=OPT-SHK-01 station=SHACKLETON_RIM posting=permanent")
	print("[W1] Shackleton 2030 ready | rails=%d displays=%d xr=%s" % [
		handrail_registry.get_rail_count(),
		displays.size(),
		"yes" if xr_active else "no",
	])


func _build_displays() -> void:
	# Item 3 (Dec 27 playtest fix): Side informational CrewDisplays
	# (disp_mid_port, disp_win_stbd, disp_aft_hatch) removed so the cabin has
	# ONE main monitor (_cabin_console) and an unobstructed panoramic window.
	displays.clear()


func _on_rail_grabbed(_id: String, _kind: String) -> void:
	_idle_seconds = 0.0
	if not _controls_hint_cleared:
		_controls_hint_cleared = true
		for d in displays:
			d.set_controls_hint(objectives.get_hud_line(true))
		print("[W1] Controls hint cleared permanently after first grab")
	if computer:
		computer.trigger_event("on_first_grab")


func _on_player_activity() -> void:
	_idle_seconds = 0.0


func _refresh_displays(all_now: bool = false) -> void:
	if not ship_state or not rig or displays.is_empty():
		return
	var tel := ship_state.get_telemetry_dict()
	var stat := rig.get_status_summary()
	if all_now:
		for d in displays:
			d.update_state(tel, stat)
		return
	var fs_mon: Node = rig._fs_overlay.active_monitor if (rig._fs_overlay and rig._fs_overlay.is_open()) else null
	var d_idx := _display_stagger_idx % displays.size()
	_display_stagger_idx += 1
	for i in range(displays.size()):
		if i == d_idx or displays[i] == fs_mon:
			displays[i].update_state(tel, stat)


func _begin_descent(via: String) -> void:
	if active_mode != "cabin":
		return
	if rig and not rig.is_belted:
		for s in rig.seat_targets:
			if str(s.get("id", "")) == "seat_port":
				rig.occupy_seat_belted(s)
				if cabin:
					cabin.set_seatbelt_visible(true, "seat_port")
				break
	print("[DESCENT] SEATED_BEFORE_DESCENT via=%s seated=%s eye_h=%.3f" % [
		via, str(rig.is_belted if rig else true), rig._robot.get_eye_height() if (rig and rig._robot) else 1.248
	])
	print("[UX] DESCENT_VIA %s" % via)
	objectives.notify_event("descent_started")
	_enter_mode("descent", full_run)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _lmb_down:
					_lmb_down = true
					_lmb_dragged = false
					_lmb_travel_px = 0.0
					_lmb_press_pos = mb.position
					_lmb_hold_sec = 0.0
					_lmb_long_press_fired = false
			else:
				_lmb_down = false
				if _has_ptr:
					_lmb_travel_px += mb.position.distance_to(_ptr_pos)
				if not _lmb_dragged and maxf(_lmb_travel_px, mb.position.distance_to(_lmb_press_pos)) > SharedLook.DRAG_THRESHOLD_PX:
					_lmb_dragged = true
			_ptr_pos = mb.position
			_has_ptr = true
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if not _rmb_down:
					_rmb_down = true
					_rmb_dragged = false
					_rmb_travel_px = 0.0
					_rmb_press_pos = mb.position
			else:
				_rmb_down = false
				if _has_ptr:
					_rmb_travel_px += mb.position.distance_to(_ptr_pos)
				if not _rmb_dragged and maxf(_rmb_travel_px, mb.position.distance_to(_rmb_press_pos)) > SharedLook.DRAG_THRESHOLD_PX:
					_rmb_dragged = true
			_ptr_pos = mb.position
			_has_ptr = true
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _rmb_down or (mm.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
			if not _rmb_down:
				_rmb_down = true
				_rmb_dragged = false
				_rmb_travel_px = 0.0
				_rmb_press_pos = mm.position - mm.relative
			var step_r := maxf(mm.relative.length(), (mm.position - _ptr_pos).length() if _has_ptr else 0.0)
			_rmb_travel_px += step_r
			if not _rmb_dragged and maxf(_rmb_travel_px, mm.position.distance_to(_rmb_press_pos)) > SharedLook.DRAG_THRESHOLD_PX:
				_rmb_dragged = true
		if _lmb_down or (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if not _lmb_down:
				_lmb_down = true
				_lmb_dragged = false
				_lmb_travel_px = 0.0
				_lmb_press_pos = mm.position - mm.relative
			var step_d := maxf(mm.relative.length(), (mm.position - _ptr_pos).length() if _has_ptr else 0.0)
			_lmb_travel_px += step_d
			if not _lmb_dragged and maxf(_lmb_travel_px, mm.position.distance_to(_lmb_press_pos)) > SharedLook.DRAG_THRESHOLD_PX:
				_lmb_dragged = true
		_ptr_pos = mm.position
		_has_ptr = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.index != 0:
			return
		if st.pressed:
			if not _lmb_down:
				_lmb_down = true
				_lmb_dragged = false
				_lmb_travel_px = 0.0
				_lmb_press_pos = st.position
		else:
			_lmb_down = false
			if _has_ptr:
				_lmb_travel_px += st.position.distance_to(_ptr_pos)
			if not _lmb_dragged and maxf(_lmb_travel_px, st.position.distance_to(_lmb_press_pos)) > SharedLook.DRAG_THRESHOLD_PX:
				_lmb_dragged = true
		_ptr_pos = st.position
		_has_ptr = true
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index != 0:
			return
		if not _lmb_down:
			_lmb_down = true
			_lmb_dragged = false
			_lmb_travel_px = 0.0
			_lmb_press_pos = sd.position - sd.relative
		var step_sd := maxf(sd.relative.length(), (sd.position - _ptr_pos).length() if _has_ptr else 0.0)
		_lmb_travel_px += step_sd
		if not _lmb_dragged and maxf(_lmb_travel_px, sd.position.distance_to(_lmb_press_pos)) > SharedLook.DRAG_THRESHOLD_PX:
			_lmb_dragged = true
		_ptr_pos = sd.position
		_has_ptr = true
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_ESCAPE and active_mode != "cabin" and menu_overlay and menu_overlay.is_open():
			menu_overlay.close("esc")
		elif kc == KEY_M and active_mode != "mission_select":
			_enter_mode("mission_select", false)
		elif active_mode == "cabin" and kc == KEY_F and rig and rig.camera.global_position.distance_to(Vector3(0.0, 0.35, 1.10)) <= 2.4:
			_begin_descent("hatch")
		elif active_mode == "mission_select":
			if kc == KEY_1: _enter_mode("cabin", true)
			elif kc == KEY_2: _enter_mode("cabin", false)
			elif kc == KEY_3: _enter_mode("descent", false)
			elif kc == KEY_4: _enter_mode("surface", false)
			elif kc == KEY_5: _enter_mode("mission_control", false)
			elif kc == KEY_6: _enter_mode("beat4", false)
			elif kc == KEY_7: _enter_mode("beat5", false)


func _process_menu_interaction() -> void:
	var panel: Node3D = active_scene.get("panel") if active_scene else null
	if panel == null:
		return
	var r_active := menu_right.get_is_active()
	menu_laser.visible = r_active
	var ray_orig := menu_cam.global_position
	var ray_dir := -menu_cam.global_basis.z
	var xr_trig := r_active and (menu_right.is_button_pressed(&"trigger_click") or menu_right.get_float(&"trigger") > 0.45)
	if r_active and (xr_trig or not _has_ptr):
		ray_orig = menu_right.global_position
		ray_dir = -menu_right.global_basis.z
	elif _has_ptr:
		var vp_sz := get_viewport().get_visible_rect().size
		var win_sz := Vector2(DisplayServer.window_get_size())
		var pos := _ptr_pos
		if win_sz.x > 1.0 and win_sz.y > 1.0:
			pos = Vector2(_ptr_pos.x / win_sz.x * vp_sz.x, _ptr_pos.y / win_sz.y * vp_sz.y)
		var nx := (pos.x / maxf(vp_sz.x, 1.0)) * 2.0 - 1.0
		var ny := 1.0 - (pos.y / maxf(vp_sz.y, 1.0)) * 2.0
		var half_h := tan(deg_to_rad(menu_cam.fov) * 0.5)
		var local_d := Vector3(nx * half_h * (vp_sz.x / maxf(vp_sz.y, 1.0)), ny * half_h, -1.0).normalized()
		ray_dir = (menu_cam.global_basis * local_d).normalized()

	var non_mouse_pressed := xr_trig
	for joy in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(joy, JOY_BUTTON_A):
			non_mouse_pressed = true
	var look_obj: Variant = active_scene.get("_look") if active_scene else null
	var look_dragged := (look_obj is SharedLook) and (look_obj as SharedLook).is_lmb_drag()
	var look_travel := (look_obj as SharedLook).get_lmb_travel_px() if (look_obj is SharedLook) else 0.0
	var drag_px := maxf(_lmb_travel_px, maxf(_ptr_pos.distance_to(_lmb_press_pos), look_travel))
	var mouse_click_released := (not _lmb_down and _prev_lmb_down and not _lmb_dragged and not look_dragged and drag_px <= SharedLook.DRAG_THRESHOLD_PX)
	var lmb_just_pressed := (_lmb_down and not _prev_lmb_down)
	var lmb_just_released := (not _lmb_down and _prev_lmb_down)
	var rmb_click_released := (not _rmb_down and _prev_rmb_down and not _rmb_dragged)
	if _lmb_down and not _lmb_dragged and not look_dragged and not _lmb_long_press_fired:
		_lmb_hold_sec += get_process_delta_time()
	else:
		_lmb_hold_sec = 0.0
	var map_panel_open := false
	var hud_p_ref: Node3D = active_scene.get("panel") if active_scene else null
	if hud_p_ref != null and hud_p_ref.get("map_panel") != null and bool(hud_p_ref.get("map_panel").visible):
		map_panel_open = true
	var map_long_press := map_panel_open and _lmb_down and not _lmb_long_press_fired and _lmb_hold_sec >= 0.55
	if map_long_press or rmb_click_released:
		if map_panel_open and hud_p_ref.has_method("raycast_map_uv"):
			var mhit: Dictionary = hud_p_ref.call("raycast_map_uv", ray_orig, ray_dir, 14.0)
			if bool(mhit.get("hit", false)) and active_scene.has_method("set_nav_from_map"):
				active_scene.call("set_nav_from_map", str(mhit.get("marker", "")), mhit.get("px", Vector2.ZERO))
				if map_long_press:
					_lmb_long_press_fired = true
	_prev_rmb_down = _rmb_down
	if _lmb_long_press_fired and lmb_just_released:
		mouse_click_released = false
	var click_just_fired := (non_mouse_pressed and not _prev_menu_click) or mouse_click_released
	if lmb_just_released:
		print("[TAP] dist=%.0f verdict=%s" % [drag_px, "accept" if mouse_click_released else "rejected_drag"])
	elif non_mouse_pressed and not _prev_menu_click:
		print("[TAP] dist=0 verdict=accept")
	if lmb_just_pressed or lmb_just_released:
		print("[SURF_CLICK_DIAG] mode=%s press=%s rel=%s dragged=%s drag_px=%.1f click_fired=%s" % [
			active_mode, str(lmb_just_pressed), str(lmb_just_released), str(_lmb_dragged or look_dragged),
			drag_px, str(click_just_fired)
		])

	if active_scene and active_scene.get("_wake_active") == true:
		if click_just_fired and active_scene.has_method("handle_world_tap"):
			active_scene.call("handle_world_tap", ray_orig, ray_dir)
		_prev_menu_click = non_mouse_pressed
		_prev_lmb_down = _lmb_down
		return

	if menu_overlay and menu_overlay.is_open():
		menu_overlay.update_transform()

	var monitors: Array = [panel]
	if active_scene and active_scene.get("extra_monitors") is Array:
		monitors.append_array(active_scene.get("extra_monitors"))

	if menu_overlay and menu_overlay.is_open():
		var act_mon: Node = menu_overlay.active_monitor
		var fs_hit: Dictionary = menu_overlay.raycast_uv(ray_orig, ray_dir, 14.0)
		if bool(fs_hit.get("hit", false)):
			act_mon.set_hover_uv(fs_hit["uv"])
			if click_just_fired:
				var res: Dictionary = act_mon.handle_tap(fs_hit["uv"], true)
				if str(res.get("action", "")) == "close":
					menu_overlay.close(str(res.get("ctrl", "close_btn")))
		else:
			act_mon.clear_hover()
			if click_just_fired:
				menu_overlay.close("tap_outside")
	else:
		var best_hit := {"hit": false}
		var best_dist := 14.0
		var best_mon: Node = null
		var hud_panel_prio: Node3D = active_scene.get("panel") if active_scene else null
		var hatch_prio := false
		if active_scene and active_scene.has_method("is_ray_on_float_hatch"):
			var tp_open := hud_panel_prio != null and hud_panel_prio.get("tile_panel") != null and bool(hud_panel_prio.get("tile_panel").visible)
			if not tp_open:
				hatch_prio = bool(active_scene.call("is_ray_on_float_hatch", ray_orig, ray_dir))
		for m in monitors:
			if hatch_prio and m == hud_panel_prio:
				continue
			var mh: Dictionary = m.raycast_uv(ray_orig, ray_dir, best_dist)
			if bool(mh.get("hit", false)) and float(mh.get("dist", 999.0)) <= best_dist:
				best_dist = float(mh["dist"])
				best_hit = mh
				best_mon = m
		if click_just_fired:
			print("[SURF_CLICK_DIAG] best_mon=%s dist=%.2f capsule=%s" % [
				str(best_mon.get("display_id")) if best_mon else "none", best_dist,
				str(active_scene != null and active_scene.get("capsule") != null)
			])
		for m in monitors:
			if m == best_mon:
				m.set_hover_uv(best_hit["uv"])
			else:
				m.clear_hover()
		if best_mon != null:
			var hud_panel_hold: Node3D = active_scene.get("panel") if active_scene else null
			var hold_btn := ""
			if best_mon == hud_panel_hold and hud_panel_hold.has_method("get_button_at_uv"):
				hold_btn = str(hud_panel_hold.call("get_button_at_uv", best_hit["uv"]))
			var is_hold_drive := hold_btn in ["rover_fwd", "rover_rev", "rover_left", "rover_right", "drift_rise", "drift_sink", "jetpack"]
			if active_scene and active_scene.has_method("set_hud_hold"):
				active_scene.call("set_hud_hold", hold_btn if (is_hold_drive and (_lmb_down or non_mouse_pressed)) else "")
			if click_just_fired and is_hold_drive:
				_prev_menu_click = non_mouse_pressed
				_prev_lmb_down = _lmb_down
				return
			if click_just_fired and menu_overlay:
				var hud_panel: Node3D = active_scene.get("panel") if active_scene else null
				if best_mon == hud_panel or str(best_mon.get("display_id")) in ["hatch_locked_panel", "mission_select_panel"]:
					var hud_res: Dictionary = best_mon.handle_tap(best_hit["uv"], true)
					if not str(hud_res.get("ctrl", "")).is_empty() or str(best_mon.get("display_id")) in ["hatch_locked_panel", "mission_select_panel"] or best_mon == hud_panel:
						_prev_menu_click = non_mouse_pressed
						_prev_lmb_down = _lmb_down
						return
				if best_mon is ConsoleKit:
					var cres: Dictionary = best_mon.handle_tap(best_hit["uv"], true)
					if not str(cres.get("ctrl", "")).is_empty() and str(cres.get("ctrl", "")) != "fullscreen_toggle":
						_prev_menu_click = non_mouse_pressed
						_prev_lmb_down = _lmb_down
						return
				if active_scene and active_scene.has_method("handle_monitor_tap") and bool(active_scene.call("handle_monitor_tap", best_mon)):
					_prev_menu_click = non_mouse_pressed
					_prev_lmb_down = _lmb_down
					return
				best_mon.handle_tap(best_hit["uv"], false)
				print("[DISPLAY] GRAB_STOP display=%s vel_before=0.00" % str(best_mon.get("display_id")))
				menu_overlay.open(best_mon, "xr_ray" if r_active else "mouse")
		elif active_scene and active_scene.get("capsule") != null:
			var cap: Node3D = active_scene.get("capsule")
			if click_just_fired and cap.has_method("raycast_control"):
				var cid := str(cap.call("raycast_control", ray_orig, ray_dir, 4.0))
				if not cid.is_empty():
					cap.call("press_control", cid)
					_held_beat4_ctrl = cid
			elif not (non_mouse_pressed or _lmb_down) and not _held_beat4_ctrl.is_empty():
				cap.call("release_control", _held_beat4_ctrl)
				_held_beat4_ctrl = ""
		elif active_scene and active_scene.has_method("handle_world_tap") and click_just_fired:
			active_scene.call("handle_world_tap", ray_orig, ray_dir)
		if best_mon == null and active_scene and active_scene.has_method("set_hud_hold"):
			active_scene.call("set_hud_hold", "")
	_prev_menu_click = non_mouse_pressed
	_prev_lmb_down = _lmb_down

	# Opt-in automated capsule control probes via rig raycast_control -> press_control
	var cp: Variant = _verify_cfg.get("capsule_probes", null)
	if cp is Array and active_scene and active_scene.get("capsule") != null:
		var cap: Node3D = active_scene.get("capsule")
		for idx in range((cp as Array).size()):
			if _verify_cap_fired.has(idx):
				continue
			var item: Dictionary = (cp as Array)[idx]
			if _mode_elapsed >= float(item.get("t", 999.0)):
				_verify_cap_fired[idx] = true
				var target_id := str(item.get("id", ""))
				if cap.get("controls") is Dictionary and (cap.get("controls") as Dictionary).has(target_id):
					var ctrl_node: Node3D = (cap.get("controls") as Dictionary)[target_id]
					var aim_orig := menu_cam.global_position
					var aim_dir := (ctrl_node.global_position - aim_orig).normalized()
					var hit_id := str(cap.call("raycast_control", aim_orig, aim_dir, 4.0))
					if not hit_id.is_empty():
						cap.call("press_control", hit_id)
						cap.call("release_control", hit_id)
						print("[RIG_CAPSULE] raycast_hit=%s expected=%s" % [hit_id, target_id])
				elif target_id == "look_window":
					_look_window_active = true
					print("[BEAT4] LOOK_WINDOW_REVEAL pos=%s" % str((cap.get_node("WindowReveal") as Node3D).global_position))
				elif target_id == "fit_check":
					_align_menu_camera(Vector3(-0.38, 1.05, 0.55), Vector3(-1.02, 0.90, -0.05))
					print("[CREW] FIT_CHECK_CAMERA_READY")
	if _look_window_active and active_scene and active_scene.get("capsule") != null:
		var wr := (active_scene.get("capsule") as Node3D).get_node_or_null("WindowReveal") as Node3D
		if wr:
			menu_origin.global_basis = wr.global_basis * menu_cam.basis.inverse()
			menu_origin.global_position = wr.global_position - menu_origin.global_basis * menu_cam.position

	# Opt-in automated menu fullscreen probe (if verify_input.json requests it)
	var mp: Variant = _verify_cfg.get("menu_probe", null)
	if mp is Dictionary and menu_overlay:
		var mpd: Dictionary = mp
		if not _verify_menu_opened and _mode_elapsed >= float(mpd.get("open_t", 999.0)):
			_verify_menu_opened = true
			print("[DISPLAY] GRAB_STOP display=%s vel_before=0.00" % str(panel.get("display_id")))
			menu_overlay.open(panel, "verify_probe")
		if not _verify_menu_tapped and mpd.has("tap_uv") and _mode_elapsed >= float(mpd.get("tap_t", 999.0)):
			_verify_menu_tapped = true
			var tuv: Array = mpd["tap_uv"]
			panel.handle_tap(Vector2(float(tuv[0]), float(tuv[1])), true)
		if not _verify_menu_closed and _mode_elapsed >= float(mpd.get("close_t", 999.0)):
			_verify_menu_closed = true
			menu_overlay.close("verify_probe")

	var mps: Variant = _verify_cfg.get("menu_probes", null)
	if mps is Array and menu_overlay:
		var mpa: Array = mps
		for idx in range(mpa.size()):
			var item: Dictionary = mpa[idx]
			var tid := str(item.get("target_id", ""))
			var k_open := "%d_open" % idx
			var k_close := "%d_close" % idx
			if not _verify_mp_fired.has(k_open) and _mode_elapsed >= float(item.get("open_t", 999.0)):
				_verify_mp_fired[k_open] = true
				for m in monitors:
					if str(m.get("display_id")) == tid:
						var m3 := m as Node3D
						var a_orig := menu_cam.global_position
						var a_dir := (m3.global_position - a_orig).normalized()
						var rh: Dictionary = m.raycast_uv(a_orig, a_dir, 14.0)
						if bool(rh.get("hit", false)):
							m.handle_tap(rh["uv"], false)
							print("[DISPLAY] GRAB_STOP display=%s vel_before=0.00" % tid)
							menu_overlay.open(m, "mouse")
						break
			if not _verify_mp_fired.has(k_close) and _mode_elapsed >= float(item.get("close_t", 999.0)):
				_verify_mp_fired[k_close] = true
				if menu_overlay.is_open():
					var cres: Dictionary = menu_overlay.active_monitor.handle_tap(Vector2(0.90, 0.06), true)
					if str(cres.get("action", "")) == "close":
						menu_overlay.close(str(cres.get("ctrl", "fullscreen_toggle")))


func _process(delta: float) -> void:
	_elapsed += delta
	_mode_elapsed += delta
	_frame_total += 1
	_frames_in_window += 1
	_perf_timer += delta

	if active_mode != "cabin":
		if (active_mode == "descent" or active_mode == "surface") and active_scene and active_scene.has_method("sync_camera_origin"):
			active_scene.call("sync_camera_origin", menu_origin, menu_cam)
		elif xr_active and not _menu_recentered and active_scene:
			_menu_recenter_frames += 1
			if _menu_recenter_frames >= 6:
				_align_menu_camera(active_scene.camera_anchor, active_scene.camera_look_at)
				_menu_recentered = true
		_process_menu_interaction()
		_update_tour_fps_label()
		_apply_tour_aim()
		if _perf_timer >= PERF_LOG_SEC:
			var fps := float(_frames_in_window) / _perf_timer
			var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			print("[W2] beat=%s t=%.1f fps=%.1f eng_fps=%d ft=%.1fms draws=%d prims=%d xr=%s" % [
				active_mode, _mode_elapsed, fps, Engine.get_frames_per_second(), 1000.0 / maxf(fps, 0.1),
				draws, prims, "stereo" if (xr_active and get_viewport().use_xr) else "mono"
			])
			_frames_in_window = 0
			_perf_timer = 0.0
		return

	# --- Wave 1 HLS Cabin loop (identical behavior + §A6B Comms panel + verify probes) ---
	_process_cabin_hatch_click()
	if active_mode != "cabin" or rig == null:
		return
	_display_timer += delta
	_companion_look_timer += delta
	var head_pos := rig.get_head_position()
	if hls_companion and _companion_look_timer >= 0.20:
		_companion_look_timer = 0.0
		hls_companion.call("set_look_target", head_pos)
	var local_head_pos := rig.camera.position
	if local_head_pos.distance_to(_last_head_pos) > 0.04:
		_idle_seconds = 0.0
		_last_head_pos = local_head_pos
	else:
		_idle_seconds += delta

	if Input.is_key_pressed(KEY_ESCAPE) and menu_overlay and menu_overlay.is_open():
		menu_overlay.close("esc")

	# Opt-in automated Ship's Computer & Orion tunnel transfer probes
	var ts: Variant = _verify_cfg.get("transfer_script", null)
	if ts is Dictionary and orion_tunnel:
		var tsd: Dictionary = ts
		if not _verify_orion_hatch_opened and _mode_elapsed >= float(tsd.get("orion_hatch_t", 999.0)):
			_verify_orion_hatch_opened = true
			orion_tunnel.set_orion_hatch(true)
		if not _verify_hls_hatch_opened and _mode_elapsed >= float(tsd.get("hls_hatch_t", 999.0)):
			_verify_hls_hatch_opened = true
			orion_tunnel.set_hls_hatch(true)
	var ta: Variant = _verify_cfg.get("transfer_actions", null)
	if ta is Array and orion_tunnel:
		for idx in range((ta as Array).size()):
			if _verify_tr_fired.has(idx):
				continue
			var act: Dictionary = (ta as Array)[idx]
			if _mode_elapsed >= float(act.get("t", 999.0)):
				_verify_tr_fired[idx] = true
				if act.has("orion"):
					orion_tunnel.set_orion_hatch(bool(act["orion"]))
				if act.has("hls"):
					orion_tunnel.set_hls_hatch(bool(act["hls"]))

	# Opt-in automated Ship's Computer probes (only active when verify_input.json provides them)
	for i in range(_verify_probes.size()):
		if _verify_fired_probes.has(i):
			continue
		var pr: Dictionary = _verify_probes[i]
		if _mode_elapsed >= float(pr.get("t", 999.0)):
			_verify_fired_probes[i] = true
			computer.ask_question(str(pr.get("question", "")), str(pr.get("via", "probe")))

	if _belt_animating and cabin:
		_belt_anim_t = minf(_belt_anim_t + delta / 0.45, 1.0)
		cabin.animate_unbuckle(_belt_anim_t)
		if _belt_anim_t >= 1.0:
			_belt_animating = false
	if _belt_hint_timer > 0.0:
		_belt_hint_timer = maxf(0.0, _belt_hint_timer - delta)
		if _belt_hint_timer <= 0.0:
			_belt_hint_text = ""

	# Wake-up sequence (0..7s on NEW GAME seated start) + boot lines + directives
	var in_hls_cabin := (orion_tunnel == null or orion_tunnel.first_cabin_arrival)
	if in_hls_cabin and not _unit_boot_done:
		_unit_boot_elapsed += delta
		const WAKE_LINES := [
			"OPT-SHK-01 · STANDBY · POWER BUS INITIALIZING...",
			"POWER BUS 28.4 V NOMINAL · COOLANT LOOP 100% · THERMAL NOMINAL",
			"ACTUATORS CALIBRATED · 1/6-G + ZERO-G SERVO LIMITS LOADED · OPTICS ONLINE",
			"UNIT DIRECTIVES — SHACKLETON STATION\n1. EXTRACT WATER ICE from the permanently shadowed field.\n2. HAUL it to the lander. PROCESS it. BANK the product in the cargo Starship.\nThe ledger is the record. Begin.",
		]
		var next_stage := 1
		if _unit_boot_elapsed >= 4.0:
			next_stage = 4
		elif _unit_boot_elapsed >= 2.6:
			next_stage = 3
		elif _unit_boot_elapsed >= 1.5:
			next_stage = 2
		while _unit_boot_stage < next_stage:
			var msg: String = WAKE_LINES[_unit_boot_stage]
			var cap_hdr := "UNIT DIRECTIVES · SHACKLETON STATION" if _unit_boot_stage == 3 else "UNIT OPT-SHK-01 · BOOT"
			for d in displays:
				d.set_caption(cap_hdr, msg, true)
			print("[UNIT] BOOT_STEP idx=%d line=\"%s\"" % [_unit_boot_stage + 1, msg.replace("\n", " | ")])
			_unit_boot_stage += 1
		if _unit_boot_stage == 4 and _belt_hint_text.is_empty():
			if bool(_verify_cfg.get("tour_trigger_belt_hint", false)) and rig and rig.is_belted:
				_on_belt_movement_blocked()
				_belt_hint_timer = 10.0
			for d in displays:
				if d._canvas and d._canvas.caption_id != "UNIT DIRECTIVES · SHACKLETON STATION":
					d.set_caption("UNIT DIRECTIVES · SHACKLETON STATION", "1. EXTRACT WATER ICE from the permanently shadowed field. 2. HAUL it to the lander. PROCESS it. BANK the product in the cargo Starship. The ledger is the record. Begin.", true)
		if _unit_boot_elapsed >= 7.0:
			_unit_boot_done = true
			objectives.set_briefing_active(false)
			print("[UNIT] SYSTEMS_NOMINAL unit=OPT-SHK-01")
			print("[OBJECTIVE] MINING_LOOP_ADOPTED chain=\"prospect -> extract -> haul -> process -> bank\"")
	if _verify_probes.is_empty() and in_hls_cabin and _unit_boot_done and not (rig and rig.is_belted):
		if _elapsed >= SPAWN_CALLOUT_DELAY + 2.4 and not computer.has_fired("on_first_spawn"):
			computer.trigger_event("on_first_spawn")
		var dist_to_window := head_pos.distance_to(cabin.window_center_world)
		if (head_pos.z < WINDOW_TRIGGER_Z or dist_to_window < WINDOW_TRIGGER_DIST) and not computer.has_fired("on_first_window_approach"):
			computer.trigger_event("on_first_window_approach")
		if _idle_seconds >= IDLE_TRIGGER_SEC and not computer.has_fired("on_idle_60s"):
			computer.trigger_event("on_idle_60s")

	if _display_timer >= DISPLAY_REFRESH_SEC:
		_display_timer = 0.0
		_refresh_displays()
		if not _cabin_consoles.is_empty() and ship_state:
			_cabin_console_timer += delta
			if _cabin_console_timer >= 0.35:
				_cabin_console_timer = 0.0
				var foot_txt := objectives.get_hud_line(true) if objectives else ""
				if not _belt_hint_text.is_empty():
					foot_txt = _belt_hint_text
				elif not _unit_boot_done and _unit_boot_stage >= 4:
					foot_txt = "1. EXTRACT WATER ICE · 2. HAUL · PROCESS · BANK · The ledger is the record."
				var v_status := "CABIN %.1f kPa · O2 %.1f%% · BATT %.0f%% · LOX %.0f%% · CH4 %.0f%%" % [
					ship_state.cabin_pressure_kpa,
					ship_state.cabin_o2_pct,
					ship_state.batt1_pct,
					ship_state.lox_pct,
					ship_state.ch4_pct,
				]
				if not _belt_hint_text.is_empty():
					v_status = _belt_hint_text
				elif not _unit_boot_done and _unit_boot_stage >= 1:
					v_status = "OPT-SHK-01 ONLINE · SHACKLETON 2030 · UNBUCKLE & DESCEND"
				var con_state := {
					"clock": "T+00:%02d:%02d" % [int(_mode_elapsed) / 60, int(_mode_elapsed) % 60],
					"o2_pct": ship_state.cabin_pressure_kpa,
					"power_pct": ship_state.batt1_pct,
					"dust_pct": 0.0,
					"mode_label": "SEATED · BELTED" if (rig and rig.is_belted) else "FLOAT CABIN",
					"in_cabin": true,
					"player_zone": "float_cabin",
					"objective_zone": "float_cabin",
					"objective": objectives.get_hud_line(true) if objectives else "",
					"voice_status": v_status,
					"tank_water_L": 0.0,
					"tank_o2_kg": 0.0,
					"tank_h2_kg": 0.0,
					"depot_shipments": 0,
					"depot_water_L": 0.0,
					"depot_h2_kg": 0.0,
					"refusal": _belt_hint_text,
					"footer_note": foot_txt,
					"status_level": "caution" if (rig and rig.is_belted) else "nominal",
				}
				for mc in _cabin_consoles:
					if is_instance_valid(mc):
						mc.update_state_now(con_state)

	if _hatch_sink_active and rig and rig.origin:
		_hatch_sink_t += delta
		var tgt_xz := Vector2(0.0, 1.10)
		var head_xz := Vector2(rig.camera.global_position.x, rig.camera.global_position.z)
		var delta_xz := (tgt_xz - head_xz) * clampf(delta * 4.5, 0.0, 1.0)
		rig.origin.position += Vector3(delta_xz.x, -1.30 * delta, delta_xz.y)
		if _hatch_sink_t >= 0.95:
			_hatch_sink_active = false
			rig.external_sink_active = false
			_begin_descent("hatch")
	elif active_mode == "cabin" and rig and rig.camera and rig._hud_banner_lbl:
		if not rig.is_belted and rig._hud_hint_timer <= 0.0:
			var near_hatch := rig.camera.global_position.distance_to(Vector3(0.0, 0.35, 1.10)) <= 2.2
			if near_hatch:
				rig._hud_banner_lbl.text = "CLICK THE HATCH — BEGIN DESCENT"
				rig._hud_banner_lbl.visible = true
				_hatch_prompt_shown = true
			elif _hatch_prompt_shown:
				rig._hud_banner_lbl.visible = false
				_hatch_prompt_shown = false

	_update_tour_fps_label()
	_apply_tour_aim()
	if _perf_timer >= PERF_LOG_SEC:
		var measured_fps := float(_frames_in_window) / _perf_timer
		var ft_ms := 1000.0 / maxf(measured_fps, 0.1)
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		print("[W1] t=%.1f fps=%.1f eng_fps=%d ft=%.1fms draws=%d prims=%d pos=(%.2f,%.2f,%.2f) vel=%.2f drift=%s idle=%.1fs xr=%s" % [
			_elapsed, measured_fps, Engine.get_frames_per_second(), ft_ms, draws, prims,
			head_pos.x, head_pos.y, head_pos.z, rig.velocity.length(),
			str(rig.frictionless_drift), _idle_seconds,
			"stereo" if (xr_active and get_viewport().use_xr) else "mono",
		])
		_frames_in_window = 0
		_perf_timer = 0.0


func _update_tour_fps_label() -> void:
	if not _tour_fps_label:
		return
	if not _tour_fps_enabled:
		_tour_fps_label.visible = false
		return
	var target_cam: Node3D = rig.camera if (active_mode == "cabin" and rig and rig.camera) else menu_cam
	if target_cam and _tour_fps_label.get_parent() != target_cam:
		if _tour_fps_label.get_parent():
			_tour_fps_label.get_parent().remove_child(_tour_fps_label)
		target_cam.add_child(_tour_fps_label)
	_tour_fps_label.visible = true
	_tour_fps_label.text = "FPS: %d" % Engine.get_frames_per_second()


func _apply_tour_aim() -> void:
	if not _verify_cfg.has("tour_aim"):
		return
	var ta: Variant = _verify_cfg["tour_aim"]
	if typeof(ta) != TYPE_DICTIONARY or (ta as Dictionary).is_empty():
		return
	var d: Dictionary = ta
	var cam: XRCamera3D = rig.camera if (active_mode == "cabin" and rig and rig.camera) else menu_cam
	var orig: XROrigin3D = rig.origin if (active_mode == "cabin" and rig and rig.origin) else menu_origin
	if not cam or not orig:
		return
	var eye_pos: Vector3 = cam.global_position
	if d.has("pos"):
		var pa: Array = d["pos"]
		eye_pos = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
	elif d.has("surface_y_offset") and active_mode == "surface" and active_scene:
		var pp: Vector3 = active_scene.get("player_pos")
		eye_pos = Vector3(pp.x, pp.y + float(d["surface_y_offset"]), pp.z)
	var target_basis: Basis
	if d.has("look_at"):
		var la: Array = d["look_at"]
		var tgt := Vector3(float(la[0]), float(la[1]), float(la[2]))
		if d.has("look_at_surface_y") and active_mode == "surface" and active_scene:
			tgt.y = float(active_scene.call("sample_terrain_y", tgt.x, tgt.z)) + float(d["look_at_surface_y"])
		var dir := (tgt - eye_pos).normalized()
		if dir.length_squared() > 0.001:
			target_basis = Basis.looking_at(dir, Vector3.UP)
		else:
			target_basis = orig.global_basis
	elif d.has("yaw_deg") or d.has("pitch_deg"):
		var y_rad := deg_to_rad(float(d.get("yaw_deg", 0.0)))
		var p_rad := deg_to_rad(float(d.get("pitch_deg", 0.0)))
		target_basis = Basis.from_euler(Vector3(p_rad, y_rad, 0.0))
	else:
		return
	orig.global_basis = target_basis * cam.basis.inverse()
	orig.global_position = eye_pos - (orig.global_basis * cam.position)


func _on_crew_clicked(_crew_id: String) -> void:
	var line: String = CABIN_CREW_LINES[_crew_line_idx % CABIN_CREW_LINES.size()]
	_crew_line_idx += 1
	var comm_txt := "CDR. VANCE: " + line
	print("[CREW] TALK speaker=CDR_VANCE idx=%d line=\"%s\"" % [_crew_line_idx, line])
	if rig:
		rig.show_visor_comm(comm_txt, 6.5)
	if computer:
		computer.speak_line("crew_vance_%d" % _crew_line_idx, "", line, comm_txt)


func _process_cabin_hatch_click() -> void:
	if rig == null or rig.camera == null:
		return
	var r_active := rig.right_ctrl != null and rig.right_ctrl.get_is_active()
	var xr_trig := r_active and (rig.right_ctrl.is_button_pressed(&"trigger_click") or rig.right_ctrl.get_float(&"trigger") > 0.45)
	var ray: Dictionary = rig._get_pointer_ray()
	if r_active and (xr_trig or not _has_ptr):
		ray = {"origin": rig.right_ctrl.global_position, "dir": -rig.right_ctrl.global_basis.z}
	var ray_orig: Vector3 = ray["origin"]
	var ray_dir: Vector3 = ray["dir"]

	var lmb_just_pressed := (_lmb_down and not _prev_lmb_down)
	var lmb_just_released := (not _lmb_down and _prev_lmb_down)
	var xr_just_fired := (xr_trig and not _prev_menu_click)
	var drag_px := _ptr_pos.distance_to(_lmb_press_pos)
	var hits_hatch := _ray_hits_cabin_floor_hatch(ray_orig, ray_dir)
	var d_hit := rig._raycast_displays(ray_orig, ray_dir)
	var best_mon_id := str((d_hit.get("display") as Node).get("display_id")) if bool(d_hit.get("hit", false)) else "none"
	var hits_console_btn := false
	if bool(d_hit.get("hit", false)) and d_hit.get("display") is ConsoleKit:
		hits_console_btn = (d_hit["display"] as ConsoleKit).has_button_at_uv(d_hit["uv"])

	if lmb_just_pressed:
		_lmb_pressed_on_hatch = hits_hatch and not hits_console_btn
		print("[CABIN_CLICK_DIAG] PRESS best_mon=%s console_btn=%s drag_px=%.1f pressed_on_hatch=%s hits_hatch=%s belted=%s" % [
			best_mon_id, str(hits_console_btn), drag_px, str(_lmb_pressed_on_hatch), str(hits_hatch), str(rig.is_belted)
		])
	if lmb_just_released or xr_just_fired:
		var fs_open := rig._fs_overlay != null and rig._fs_overlay.is_open()
		var hatch_ready := not rig.is_belted and not _hatch_sink_active and not fs_open and not hits_console_btn and not _lmb_dragged and drag_px <= SharedLook.DRAG_THRESHOLD_PX and (_lmb_pressed_on_hatch or hits_hatch)
		print("[CABIN_CLICK_DIAG] RELEASE branch=%s best_mon=%s console_btn=%s lmb_rel=%s xr=%s drag_px=%.1f pressed_on_hatch=%s hits_hatch=%s belted=%s" % [
			"hatch" if hatch_ready else ("monitor" if hits_console_btn else "none"),
			best_mon_id, str(hits_console_btn), str(lmb_just_released), str(xr_just_fired),
			drag_px, str(_lmb_pressed_on_hatch), str(hits_hatch), str(rig.is_belted)
		])
		_lmb_pressed_on_hatch = false
		if hatch_ready:
			_start_cabin_hatch_descent()

	_prev_lmb_down = _lmb_down
	_prev_menu_click = xr_trig


func _ray_hits_cabin_floor_hatch(ray_orig: Vector3, ray_dir: Vector3) -> bool:
	var box := AABB(Vector3(-0.85, -0.30, 0.25), Vector3(1.70, 0.70, 1.70))
	var d_len := ray_dir.length()
	if d_len < 0.0001:
		return false
	var hit: Variant = box.intersects_ray(ray_orig, ray_dir / d_len)
	if hit == null:
		return false
	var d := ray_orig.distance_to(hit as Vector3)
	return d >= 0.15 and d <= 6.5


func _start_cabin_hatch_descent() -> void:
	if active_mode != "cabin" or _hatch_sink_active:
		return
	if cabin:
		cabin.open_floor_hatch()
	print("[UX] CABIN_FLOOR_HATCH_OPENED seating_for_descent")
	_begin_descent("hatch")


func _on_seat_belted(seat: Dictionary) -> void:
	var sid := str(seat.get("id", "seat_port"))
	_belt_animating = false
	_belt_anim_t = 0.0
	_belt_hint_text = ""
	_belt_hint_timer = 0.0
	if cabin:
		cabin.animate_unbuckle(0.0)
		cabin.set_seatbelt_visible(true, sid)
	if rig:
		rig.set_buckle_target(cabin.get_buckle_world_pos(sid), 0.34)
	for mc in _cabin_consoles:
		if is_instance_valid(mc):
			mc.redraw(true)
	print("[SEAT] BELTED seat=%s" % sid)


func _execute_unbuckle() -> void:
	if rig == null or not rig.is_belted:
		return
	_has_unbuckled_once = true
	_belt_animating = true
	_belt_anim_t = 0.0
	_belt_hint_text = ""
	_belt_hint_timer = 0.0
	rig.unbuckle_and_release()
	for d in displays:
		d.set_controls_hint(objectives.get_hud_line(true))
		d.set_caption("SEATBELT RELEASED", "Float control active — grab rails or drift to the floor hatch.", true)


func _on_belt_movement_blocked() -> void:
	_belt_hint_text = "SEATBELT FASTENED — UNBUCKLE TO MOVE"
	_belt_hint_timer = 2.4
	print("[START] MOVEMENT_LOCKED hint=\"SEATBELT FASTENED — UNBUCKLE TO MOVE\"")
	for d in displays:
		d.set_caption("SEATBELT FASTENED", _belt_hint_text, true)
