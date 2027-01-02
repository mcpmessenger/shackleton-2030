# Shackleton 2030 — Wave 3B: The Surface (0.5.0).
# Implements SURFACE-ACT.md §2-§3 on top of 0.4.1 (cc824d6):
# - Part 0: LTV Rover (res://ltv_rover/ verbatim) + crew_v3 fit + Cargo HLS on sunlit rim.
# - Part 1: 35 m exterior elevator ride (DOWN / UP at 0.70 m/s, handrail, crewmate alongside).
# - Part 2: 1/6-g surface walking (1.2 m/s) on baked Site04 DEM, SpaceX Suit HUD (O2/Power/Dust/Frost).
# - Part 3: EVA-1 near-field (legs, ring, dustline, 2 samples, flag & plaque at pole point).
# - Part 4: EVA-3 shadow run (permanent shadow boundary, headlamp cone, Orion overhead + crew radio, ice sample, return).
# - Part 5: Rover driving (3.0 m/s cap, DEM terrain-following, headlights, live console) + EVA-2 rim traverse (3 stops + deploy).
class_name SurfaceScene
extends Node3D

signal menu_requested()

# --- Locked 2030-06-24T12:00Z Ephemeris (from Wave 3A Part 0) ---
const LOCK_DATE := "2030-06-24T12:00Z"
const LOCK_LZ_GRID_R := 40
const LOCK_LZ_GRID_C := 38
const LOCK_SUN_EL_DEG := 0.60
const LOCK_EARTH_EL_DEG := 5.25
const TERRAIN_YAW_DEG := 5.26

const DEM_BIN_PATH := "res://data/shackleton_dem.bin"
const DEM_NORM_PATH := "res://textures/shackleton_lola_normals.png"
const EARTH_TEX_PATH := "res://textures/earth_viirs_recent.jpg"
const ROVER_SCENE_PATH := "res://ltv_rover/ltv_rover.tscn"
const CREW_SCENE_PATH := "res://crew/astronaut.tscn"
const HATCH_WALL_SCENE := preload("res://hatch_transit/hatch_wall.tscn")
const HATCH_FLOOR_SCENE := preload("res://hatch_transit/hatch_floor.tscn")
const HATCH_TRANSIT_SCRIPT := preload("res://hatch_transit/hatch_transit.gd")
const HATCH_PLAYER_PROXY_SCRIPT := preload("res://scripts/hatch_player_proxy.gd")
const HLS_EXTERIOR_SCENE := preload("res://hls_exterior/hls_exterior.tscn")
const MOON_RADIUS_M := 1737400.0

# --- Rover Crew-Fit Offset (verified against crew_v3 seated_hls & ltv_rover seats) ---
# seated_hls: thighs on y=0.55 pan, PLSS back z=+0.44; ltv_rover pan y=0.88, lumbar face z=+0.24 behind anchor.
# Offset shifts figure up +0.33 m (pan->0.88 m) and forward -0.24 m (PLSS clears lumbar by 4 cm).
const ROVER_CREW_FIT_OFFSET := Vector3(0.0, -0.67, -0.24)  # relative to SeatDriver/SeatPassenger anchor (y=1.00 -> fig y=0.33)
const ROVER_TRIS := 23502

# --- Tuning Constants (disclosed in WAVE3B-REPORT.md) ---
const ELEVATOR_TOP_Y := 35.0
const DECK1_Y := 38.0
const FLOAT_CABIN_Y := 40.80
const FLOAT_SEAT_PORT_POS := Vector3(-1.72, FLOAT_CABIN_Y, 1.29)
const FLOAT_HATCH_POS := Vector3(0.0, FLOAT_CABIN_Y, 1.10)
const ELEVATOR_BOTTOM_Y := 0.35
const ELEVATOR_Z := 5.4
const AIRLOCK_X := 0.0
const AIRLOCK_INNER_Z := 2.65
const AIRLOCK_OUTER_Z := 4.52
const AIRLOCK_CYCLE_DUR := 2.0
const CABIN_DECK_SPAWN := Vector3(0.0, DECK1_Y, -0.45)
const CABIN_BAY_POS := Vector3(0.0, ELEVATOR_TOP_Y, 1.75)
const AIRLOCK_DECK_POS := Vector3(0.0, ELEVATOR_TOP_Y, 3.85)
const SHAFT_X_HALF := 0.52
const SHAFT_Z_MIN := 0.90
const SHAFT_Z_MAX := 2.10
const BOT_CALL_POS := Vector3(-1.35, 0.0, 7.40)
const ELEVATOR_SPEED := 0.70            # m/s stately 35 m ride (~49.5 s)
const WALK_SPEED := 1.20                # m/s suited EVA pace
const ROVER_MAX_SPEED := 3.00           # m/s jogging-pace cap per SURFACE-ACT
const ROVER_ACCEL := 2.40               # m/s^2
const ROVER_TURN_RATE := 1.15           # rad/s
const POWER_REFILL_PER_SEC := 4.5       # %/s near ship
const POWER_DRAIN_PER_SEC := 0.022      # %/s (~75.8 min lamp off, ~59.5 min 50/50 mixed)
const POWER_HEADLIGHT_EXTRA := 0.012    # %/s (~49.0 min lamp on)
const SHIP_REFILL_RADIUS := 16.0        # m around HLS
const SOFT_BOUND_RADIUS := 380.0        # m playable rim soft perimeter (encloses depot at 347 m)
const SHADOW_ENTER_X := 220.0           # m east toward crater floor -> permanent shadow
const PROSPECT_FIELD_SEED := 20300624
const PROSPECT_HOTSPOTS := [
	{"pos": Vector2(268.0, 18.0), "peak": 88.0, "sigma": 24.0},   # Teaching hot spot (ice_sample)
	{"pos": Vector2(305.0, -34.0), "peak": 94.0, "sigma": 22.0},  # Deep east rich pocket
	{"pos": Vector2(288.0, 58.0), "peak": 78.0, "sigma": 20.0},   # South-east pocket
	{"pos": Vector2(252.0, -68.0), "peak": 72.0, "sigma": 19.0},  # North-east pocket
]
const LOOK_SENS := 0.0028
const XR_STICK_DEADZONE := 0.15
const XR_TURN_RATE := 1.5707963         # ~90 deg/s smooth yaw on right stick
const XR_PITCH_RATE := 1.1344640        # ~65 deg/s smooth pitch on right stick
const INPUT_LOG_SEC := 2.0

enum Mode { ELEVATOR, WALKING, DRIVING }
enum FlightStage { LANDED, ORBIT_HOLD, DESCEND_RAIL, DESCEND_QUIET, DESCEND_AUTOLAND }

var camera_anchor := Vector3(0.0, ELEVATOR_TOP_Y + 1.65, 3.85)
var camera_look_at := Vector3(0.0, ELEVATOR_TOP_Y + 1.65, 8.0)
var panel: VisorHudPanel
var _visor_state: VisorState = null
var _active_terminal_id: String = ""
var _door_plates: Dictionary = {}
var _world_monitors: Array[Dictionary] = []
var _terminal_click_targets: Array[Dictionary] = []
var extra_monitors: Array = []

# Terrain & environment
var _dem_n := 0
var _dem_tile_m := 16000.0
var _dem_elevs := PackedFloat32Array()
var _lz_raw_x := 0.0
var _lz_raw_y := 0.0
var _lz_raw_z := 0.0
var _terrain_yaw_rad := deg_to_rad(TERRAIN_YAW_DEG)
var _terrain_mat: ShaderMaterial
var _skirt_mat: ShaderMaterial
var _sun_light: DirectionalLight3D
var _env: Environment
var _earth_mesh: MeshInstance3D

# Vehicles & crew
var _hls_main: Node3D
var hls_leg_extensions: Array = [0.0, 0.0, 0.0, 0.0]
var hls_leg_errors_m: Array = [0.0, 0.0, 0.0, 0.0]
var _hls_cargo: Node3D
var _ship_root: Node3D = null
var _float_cabin: CabinBuilder = null
var _float_hatch_asm: Node3D = null
var _float_hatch_ctrl: Node3D = null
var _float_hatch_pivot: Node3D = null
var _descent_audio: DescentAudio = null
var audio_raptor_active: bool = false
var audio_settle_active: bool = false
var audio_elev_active: bool = false
var audio_rover_active: bool = false
var audio_own_step_gated: bool = false
var audio_companion_step_active: bool = false
var _start_in_float_cabin := false
var _flight_stage: int = FlightStage.LANDED
var _ship_alt_m := 0.0
var _flight_t := 0.0
var _is_belted := false
var _wake_active := false
var _wake_elapsed := 0.0
var _wake_ready_for_click := false
var _wake_done := false
var _boot_log_stage := 0
var _wake_black_quad: MeshInstance3D = null
var _wake_black_mat: StandardMaterial3D = null
var _wake_text_lbl: Label3D = null
var _hull_dust_band: MeshInstance3D
var _hull_dust_mat: StandardMaterial3D
var _elevator_group: Node3D
var _last_deck_elev_state := ""
var _registry := ActionRegistry.new()
var _voice := VoiceLayer.new()
var _player_deck := 1
var _shaft_cooldown := 0.0
var _objectives: ObjectiveSystem = null
var _guide_light: Node3D = null
var _deck1_tab := "map"
var _look := SharedLook.new()
var _interact := SharedInteract.new()
var _carry := SharedCarry.new()
var _glide_monitor: Node = null
var _player_proxy: Node3D = null
var _hatch_carrying := false
var _player_vel_y := 0.0
var _floor_hatch_asm: Node3D = null
var _floor_hatch_ctrl: Node3D = null
var _inner_hatch_asm: Node3D = null
var _inner_hatch_ctrl: Node3D = null
var _outer_hatch_asm: Node3D = null
var _outer_hatch_ctrl: Node3D = null
var _locked_hatch_id := ""
var _unlocked_hatches: Dictionary = {}
var _hatch_needs_exit: Dictionary = {}
var _airlock_inner_entered := false
var _world_tap_frame := -1
var _refusal_hint := ""
var _refusal_timer := 0.0
var _carrying_canister := false
var _load_kg := 0.0
var _carry_label := ""
var _loose_containers: Array[Dictionary] = []
var _held_loose_node: Node3D = null
var _kowalski_voice_player: AudioStreamPlayer = null
var _last_kowalski_step_spoken := -1
var _last_kowalski_comm_idx := -1
var _kowalski_voice_rng := RandomNumberGenerator.new()
var _comp_deck := 0
var _comp_transit_state := ""
var _comp_transit_t := 0.0
var _comp_transit_from := Vector3.ZERO
var _comp_transit_to := Vector3.ZERO
var _comp_transit_target_deck := 0
var _comp_transit_dir := 0
var _extracting := false
var _extract_timer := 0.0
var _extract_marker_idx := -1
var _carry_canister: Node3D = null
var _carry_band_mat: StandardMaterial3D = null
var _carry_kind := "regolith"
var _carry_ice_kg := 0.0
var _loop := LoopState.new()
var _rover_deck_canisters: Array[Node3D] = []
var _freight_stack_node: Node3D = null
var _freight_canisters: Array[Node3D] = []
var _hopper_node: Node3D = null
var _hopper_fill_mesh: MeshInstance3D = null
var _processor_node: Node3D = null
var _proc_run_light_mat: StandardMaterial3D = null
var _proc_gauge_water: MeshInstance3D = null
var _proc_gauge_o2: MeshInstance3D = null
var _proc_gauge_h2: MeshInstance3D = null
var _depot_cradle_pos := Vector3.ZERO
var _depot_hatch_pos := Vector3.ZERO
var _circuit_closed_once := false
var _scoop_rig: Node3D = null
var _airlock_cycle_mat: StandardMaterial3D
var _top_call_btn_mat: StandardMaterial3D
var _bot_call_btn_mat: StandardMaterial3D
var _bot_call_world := Vector3.ZERO
var _rover: LTVRover
var _companion: Node3D
var _comp_prev_pos := Vector3.ZERO
var _comp_prev_valid := false
var hud_fit_scale: float = 1.0
var _fit_driver_dummy: Node3D
var _orion_pass: MeshInstance3D
var _orion_pass_t := 0.0

# Player rig (camera-coupled head, headlamp, frost visor, suit HUD)
var _head_rig: Node3D
var _headlamp: SpotLight3D
var _frost_quad: MeshInstance3D
var _frost_mat: ShaderMaterial
var _audio: SurfaceAudio

# Interactive waypoints & markers
var _stops: Array[Dictionary] = []
var _completed_stops: Dictionary = {}
var _flag_group: Node3D
var _deploy_pkg: Node3D
var _deploy_mast_pivot: Node3D = null
var _deploy_anim_stage := ""
var _deploy_anim_t := 0.0
var _deploy_base_pos := Vector3.ZERO
var _shadow_beacons: Array[MeshInstance3D] = []

# Live state
var mode: int = Mode.ELEVATOR
var elev_y: float = ELEVATOR_TOP_Y
var elev_dir: int = 0          # -1 down, +1 up, 0 stopped
var elev_ride_timer: float = 0.0
var elev_speed_mult: float = 1.0
var player_pos := Vector3(0.0, ELEVATOR_TOP_Y, 5.5)
var player_vel := Vector3.ZERO
var walk_bob_phase: float = 0.0
var step_audio_timer: float = 0.0
var look_yaw := 0.0
var look_pitch := -0.05
var _cam_origin: XROrigin3D = null
var _cam_node: XRCamera3D = null
var _hud_drive_held := ""

var rover_pos := Vector3(-22.0, 0.0, -28.0)
var rover_yaw := 0.25          # facing ~NNW along the sunlit rim toward Cargo HLS
var rover_speed := 0.0
var rover_steer := 0.0
var rover_headlights := false

var power_pct := 100.0
const FLEET_RECHARGE_PER_MIN := 12.0    # %/min (0.20 %/s) for parked spare rovers & Optimus units
var _plugged_in := false
var _power_depleted := false
var _reactor_charge_pad_pos := Vector3.ZERO
var _depot_battery_rack_pos := Vector3.ZERO
var _charge_cable: MeshInstance3D = null
var _battery_swap_timer := 0.0
var _swap_unit_mesh: MeshInstance3D = null
var _rover_charge_pct := 100.0
var _active_rover_id := "LTV-01"
var _active_unit_id := "OPT-01"
var _fleet_rovers: Array[Dictionary] = []
var _fleet_units: Array[Dictionary] = []
var _body_swap_timer := 0.0
var dust_pct := 8.0
var in_shadow := false
var headlights_on := false
var _bound_warned := false
var _boarded_ship: Node3D = null
var _extractor_node: Node3D = null
var _depot_node: Node3D = null
var _floodlight_nodes: Array[Node3D] = []
var _canister_group_nodes: Array[Node3D] = []
var _surface_started := false
var _on_airlock_deck := true
var _was_on_platform := false
var _in_cabin_bay := true
var _inner_door_open := true
var _outer_door_open := false
var _airlock_cycling := false
var _airlock_cycle_timer := 0.0
var _airlock_cycle_dir := ""
var _elev_call_target := ""
var _orion_radio_fired := false
var _rover_boarded_once := false
var _rover_drive_logged := false
var _current_caption := ""
var _hud_timer := 0.0
var _total_t := 0.0
var _input_log_timer := 0.0
var _stick_log_timer := 0.0
var _xr_left: XRController3D = null
var _xr_right: XRController3D = null
const OPTIMUS_PLAYER_SCRIPT = preload("res://optimus_player/optimus_player.gd")
# MirrorPanels removed in 0.16.0 (replaced by screen-space VisorSheen)
const HLS_SHELL_KIT = preload("res://scripts/hls_shell_kit.gd")
const REACTOR_YARD_SCENE = preload("res://reactor_yard/reactor_yard.tscn")
const VIPER_ROVER_SCENE = preload("res://viper_rover/viper_rover.tscn")
const DECK_DISC_RADIUS := 4.22
const AIRLOCK_CYL_RADIUS := 1.30
const AIRLOCK_CYL_HEIGHT := 2.45
const AIRLOCK_CYL_CENTER_Z := 3.585
var _robot: Node3D = null
var _visor_sheen: MeshInstance3D = null
var _reactor_yard: Node3D = null
var _viper_rover: Node3D = null
var _hopper_drone: HopperDrone = null
var _hopper_armed := false
var _hopper_flying_to_target := false
var _hopper_target := Vector3.ZERO
var _hopper_ping_count := 0
var _hopper_last_ice := 0.0
var _sensor_ghosts: Array[Dictionary] = []
var _sensor_ping_timer := 0.0
var _scan_nav_targets: Dictionary = {}
var _zone_scan_status: Dictionary = {}
var _map_refresh_timer := 0.0
var _topo_cache: Dictionary = {}
var _map_sweep_pos := Vector3.ZERO
var _map_sweep_radius := 120.0
var _map_sweep_time_s := 0.0
var _map_asset_memory: Dictionary = {}
const MAP_SWEEP_TTL_S := 300.0
var _lunarlink_sky: LunarlinkSky = null
var _radio: LunarlinkRadio = null
var _radio_started_once := false
var _player_visor_probe: ReflectionProbe = null
var _visor_probe_timer := 0.0
var _visor_probe_nudge := 1.0
var _visor_probe_refreshes := 0
var _surface_crew_idx := 0
const SURFACE_CREW_LINES := [
	"Haul the canisters from the prospect field up the elevator to the Deck 2 hopper — ISRU splits H2O, O2, and H2.",
	"Reactor's tied right into the processor bus. Keep an eye on the junction readout when a batch kicks off.",
	"Regolith dust clings to everything out here. Watch your suit seals at the airlock.",
]
var _inner_hatch_pivot: Node3D = null
var _outer_hatch_pivot: Node3D = null
var _floor_hatch_pivot: Node3D = null
var _part5_gross_added: int = 0
var _part5_gross_removed: int = 0
var _prev_xr_interact := false
var _prev_xr_menu := false
var _prev_xr_scan := false
var _prev_xr_mark := false
var _last_stick_raw := Vector2.ZERO
var _last_key_raw := Vector2.ZERO

# Prospecting scanner & survey markers (Daily 2)
var scanner_active := false
var _scan_conc := 0.0
var _scan_prev_conc := 0.0
var _scan_trend := "STEADY"
var _scan_trend_timer := 0.0
var _scan_log_timer := 2.0
var _last_scan_pos := Vector3.ZERO
var _survey_markers: Array[Dictionary] = []
var _tutorial_scan_on := false
var _tutorial_rich_found := false
var _rover_console_timer := 0.0
var _console_timer := 0.0

# Input & verification script
var _mouse_dragging := false
var _last_mouse_pos := Vector2.ZERO
var _verify_cfg: Dictionary = {}
var _script_events: Array = []
var _script_fired: Dictionary = {}
var _script_walk := Vector2.ZERO
var _script_drive := Vector2.ZERO
var _xr_stick_test := Vector2.ZERO
var _script_cam_override := false
var _script_cam_pos := Vector3.ZERO
var _script_cam_look := Vector3.ZERO
var _click_move_active := false
var _click_move_target := Vector3.ZERO
var _click_move_beacon: Node3D = null
var _nav_beacon: Node3D = null
var _elev_arrived_end := ""
var _nav_has_dest := false
var _nav_active := false
var _nav_marker_key := ""
var _nav_target := Vector3.ZERO
var _nav_label := "DEST"
var _nav_status := ""
var _nav_status_timer: float = 0.0
var _nav_best_dist: float = INF
var _nav_stuck_timer: float = 0.0
var _rover_tv_vp: SubViewport = null
var _rover_tv_map: VisorMapPanel = null
var _rover_tv_timer: float = 0.0


func set_xr_controllers(left_ctrl: XRController3D, right_ctrl: XRController3D) -> void:
	_xr_left = left_ctrl
	_xr_right = right_ctrl


func set_objective_system(obj: ObjectiveSystem) -> void:
	_objectives = obj


func set_start_in_float_cabin(v: bool) -> void:
	_start_in_float_cabin = v


func build(verify_cfg: Dictionary = {}) -> void:
	name = "SurfaceScene"
	_verify_cfg = verify_cfg

	_audio = SurfaceAudio.new()
	_audio.name = "SurfaceAudio"
	add_child(_audio)

	_ship_root = Node3D.new()
	_ship_root.name = "HlsShipRoot"
	if _start_in_float_cabin:
		_flight_stage = FlightStage.ORBIT_HOLD
		_ship_alt_m = 1000.0
		_ship_root.position = Vector3(0.0, _ship_alt_m, 0.0)
		_descent_audio = DescentAudio.new()
		_descent_audio.name = "DescentAudio"
		add_child(_descent_audio)
	else:
		_flight_stage = FlightStage.LANDED
		_ship_alt_m = 0.0
		_ship_root.position = Vector3.ZERO
	add_child(_ship_root)

	_build_environment()
	_build_starfield()
	_lunarlink_sky = LunarlinkSky.new()
	_lunarlink_sky.name = "LunarlinkSky"
	add_child(_lunarlink_sky)
	_radio = LunarlinkRadio.new()
	_radio.name = "LunarlinkRadio"
	add_child(_radio)
	_radio.state_changed.connect(_sync_radio_panel)
	_player_visor_probe = ReflectionProbe.new()
	_player_visor_probe.name = "PlayerVisorProbe"
	_player_visor_probe.size = Vector3(60.0, 40.0, 60.0)
	_player_visor_probe.max_distance = 120.0
	_player_visor_probe.blend_distance = 0.0
	_player_visor_probe.cull_mask = 0xFFFFF & ~((1 << 19) | (1 << 3))
	_player_visor_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	_player_visor_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(_player_visor_probe)
	_load_and_build_terrain()
	_build_earth_viirs()
	_build_landed_ships()
	_build_reactor_and_viper()
	_build_surface_props_and_rocks()
	_build_elevator()
	_build_rover_and_crew()
	_build_player_rig()
	_log_part5_geometry_audit()
	_build_eva_stops_and_routes()
	_build_orion_pass()
	_refresh_door_plates()
	_refresh_consoles_now()
	_build_hopper_and_sensors()
	_ensure_topo_cache()
	_update_map_asset_memory()
	_loop.init_reserves(PROSPECT_FIELD_SEED, PROSPECT_HOTSPOTS.size())
	print("[PROSPECT] FIELD seed=%d hotspots=%d" % [PROSPECT_FIELD_SEED, PROSPECT_HOTSPOTS.size()])

	var ss: Variant = _verify_cfg.get("surface_script", null)
	if ss is Array:
		_script_events = ss

	respawn_at_airlock("spawn", false)
	if _start_in_float_cabin:
		_player_deck = 0
		_shaft_cooldown = 0.0
		_is_belted = true
		player_pos = FLOAT_SEAT_PORT_POS
		_look.set_angles(deg_to_rad(-24.0), deg_to_rad(-12.0))
		look_yaw = _look.yaw
		look_pitch = _look.pitch
		if _float_cabin:
			_float_cabin.set_seatbelt_visible(true, "seat_port")
			_float_cabin.set_shader_y_offset(_ship_alt_m + FLOAT_CABIN_Y)
		if _companion:
			if _companion.get_parent() != _ship_root:
				_companion.get_parent().remove_child(_companion)
				_ship_root.add_child(_companion)
			_companion.position = Vector3(0.95, FLOAT_CABIN_Y + 0.12, -1.65)
			_companion.call("set_pose", "float")
		_comp_deck = 0
		_wake_active = true
		_wake_elapsed = 0.0
		_wake_ready_for_click = false
		_wake_done = false
		_boot_log_stage = 0
	else:
		# Surface mode starts on Deck 1 (Cabin Deck, y=38.0 m) facing the lit floor hatch
		_player_deck = 1
		_comp_deck = 1
		_shaft_cooldown = 0.0
		_is_belted = false
		player_pos = CABIN_DECK_SPAWN
		_look.set_angles(PI, -0.18)
		look_yaw = _look.yaw
		look_pitch = _look.pitch
		if _companion:
			if _companion.get_parent() != _ship_root:
				_companion.get_parent().remove_child(_companion)
				_ship_root.add_child(_companion)
			_companion.position = Vector3(1.25, DECK1_Y, 0.45)
	_kowalski_voice_rng.seed = 20300626
	_update_head_rig()
	_update_robot_unit(0.0)
	_voice.probe_recognizer()
	_register_actions()
	_register_interact_points()
	if _objectives == null:
		_objectives = ObjectiveSystem.new()
		_objectives.register_step("load_rover", "Load the rover at a dig site", "rover_load", "haul_loaded_rover")
		_objectives.register_step("freight_deposit", "Freight a load up and deposit it in the hopper", "hopper_bin", "haul_deposited")
		_objectives.register_step("process_load", "Process a load at the HLS processor", "deck2_processor", "process_done")
		_objectives.register_step("depot_shipment", "Bank your first shipment at the depot", "depot_target", "depot_shipment")
		_objectives.start_thread(0 if _start_in_float_cabin else 2)
	else:
		_objectives.register_step("load_rover", "Load the rover at a dig site", "rover_load", "haul_loaded_rover")
		_objectives.register_step("freight_deposit", "Freight a load up and deposit it in the hopper", "hopper_bin", "haul_deposited")
		_objectives.register_step("process_load", "Process a load at the HLS processor", "deck2_processor", "process_done")
		_objectives.register_step("depot_shipment", "Bank your first shipment at the depot", "depot_target", "depot_shipment")
	_guide_light = null
	_update_guide_light()

	_click_move_beacon = _build_monochrome_ring()
	_click_move_beacon.name = "ClickMoveRing"
	_click_move_beacon.visible = false
	add_child(_click_move_beacon)
	_nav_beacon = _build_monochrome_ring()
	_nav_beacon.name = "NavDestRing"
	_nav_beacon.visible = false
	add_child(_nav_beacon)
	if _start_in_float_cabin:
		print("[UX] MAP_OPEN loc=float_cabin")
		print("[UNIT] WAKE unit=OPT-SHK-01 station=SHACKLETON_RIM posting=permanent")
	else:
		print("[UX] MAP_OPEN loc=cabin_deck")
		_say("cabin_deck_wake", "Unit OPT-SHK-01 awake in Deck 1 berths. Follow the lit floor hatch down to Deck 2 airlock.")
	_refresh_hud(true)


func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.0015, 0.002, 0.0045)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.68, 0.74, 0.85)
	_env.ambient_light_energy = 0.42
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	VisualGrade.apply(_env)
	var we := WorldEnvironment.new()
	we.name = "SurfaceEnvironment"
	we.environment = _env
	add_child(we)

	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "PolarGrazingSun"
	_sun_light.transform = Transform3D(Basis.looking_at(Vector3(0.82, -0.06, 0.57).normalized(), Vector3.UP), Vector3.ZERO)
	_sun_light.light_color = Color(1.0, 0.97, 0.93)
	_sun_light.light_energy = 1.45
	_sun_light.shadow_enabled = true
	_sun_light.shadow_blur = 1.6
	_sun_light.shadow_bias = 0.08
	_sun_light.directional_shadow_blend_splits = true
	_sun_light.directional_shadow_max_distance = 220.0
	add_child(_sun_light)


func _build_starfield() -> void:
	var star_count := 300
	var dot := BoxMesh.new()
	dot.size = Vector3(5.2, 5.2, 5.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	dot.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = dot
	mm.instance_count = star_count
	var rng := RandomNumberGenerator.new()
	rng.seed = 203035
	for i in range(star_count):
		var yaw := rng.randf_range(-PI, PI)
		var pitch := rng.randf_range(0.02, 1.30)
		var dist := rng.randf_range(5000.0, 6600.0)
		var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		var s := rng.randf_range(0.55, 1.45)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), dir * dist))
		var b := rng.randf_range(0.48, 1.0)
		mm.set_instance_color(i, Color(b * 0.95, b * 0.97, b))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Starfield"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = 4
	add_child(mmi)


func _load_and_build_terrain() -> void:
	var f := FileAccess.open(DEM_BIN_PATH, FileAccess.READ)
	if f == null:
		push_error("[SURFACE] Missing DEM: " + DEM_BIN_PATH)
		return
	var magic := f.get_buffer(4).get_string_from_ascii()
	if magic != "SHK1":
		push_error("[SURFACE] Invalid DEM magic: " + magic)
		return
	_dem_n = f.get_32()
	_dem_tile_m = f.get_float()
	var _min_e := f.get_float()
	var _max_e := f.get_float()
	var count := _dem_n * _dem_n
	_dem_elevs.resize(count)
	for i in range(count):
		_dem_elevs[i] = f.get_float()
	f.close()

	var step := _dem_tile_m / float(_dem_n - 1)
	var half_s := _dem_tile_m * 0.5
	_lz_raw_x = -half_s + float(LOCK_LZ_GRID_C) * step
	_lz_raw_z = -half_s + float(LOCK_LZ_GRID_R) * step
	_lz_raw_y = _dem_elevs[LOCK_LZ_GRID_R * _dem_n + LOCK_LZ_GRID_C]

	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	verts.resize(count)
	uvs.resize(count)
	normals.resize(count)

	for r in range(_dem_n):
		var v := float(r) / float(_dem_n - 1)
		var pz := -half_s + float(r) * step - _lz_raw_z
		for c in range(_dem_n):
			var u := float(c) / float(_dem_n - 1)
			var px := -half_s + float(c) * step - _lz_raw_x
			var idx := r * _dem_n + c
			verts[idx] = Vector3(px, _dem_elevs[idx] - _lz_raw_y, pz)
			uvs[idx] = Vector2(u, v)
			normals[idx] = Vector3.UP

	var quads := (_dem_n - 1) * (_dem_n - 1)
	indices.resize(quads * 6)
	var k := 0
	for r in range(_dem_n - 1):
		for c in range(_dem_n - 1):
			var i0 := r * _dem_n + c
			var i1 := i0 + 1
			var i2 := i0 + _dem_n
			var i3 := i2 + 1
			indices[k] = i0; indices[k + 1] = i1; indices[k + 2] = i2
			indices[k + 3] = i1; indices[k + 4] = i3; indices[k + 5] = i2
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var norm_tex := ResourceLoader.load(DEM_NORM_PATH) as Texture2D
	var baked_sun := Vector3(cos(deg_to_rad(215.0)) * cos(deg_to_rad(3.2)), sin(deg_to_rad(3.2)), sin(deg_to_rad(215.0)) * cos(deg_to_rad(3.2))).normalized()

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D lola_map : filter_linear, repeat_disable;
uniform vec3 sun_dir_local = vec3(-0.82, 0.06, -0.57);
uniform float is_skirt = 0.0;
uniform vec3 lamp_pos = vec3(0.0, 2.0, 0.0);
uniform vec3 lamp_dir = vec3(0.0, 0.0, -1.0);
uniform float lamp_on = 0.0;
uniform float shadow_x_start = 215.0;
uniform sampler2D regolith_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D regolith_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float has_regolith_tex = 0.0;

varying vec2 v_uv;
varying vec3 v_world_pos;

float hash2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_uv = UV;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_s = clamp(v_uv, vec2(0.002), vec2(0.998));
	vec4 m = texture(lola_map, uv_s);
	float nx = m.r * 2.0 - 1.0;
	float nz = m.g * 2.0 - 1.0;
	float ny = sqrt(max(1.0 - nx * nx - nz * nz, 0.0));
	vec3 n = normalize(vec3(nx, ny, nz));
	float shadow_vis = m.b;
	float norm_elev = m.a;

	float g_mid = noise2(v_world_pos.xz * 0.14);
	float g_fine = noise2(v_world_pos.xz * 1.35);
	float grain = (g_mid - 0.5) * 0.14 + (g_fine - 0.5) * 0.11;

	vec3 l = normalize(sun_dir_local);
	vec3 n_detail = vec3(0.0);
	float tex_alb = 1.0;
	if (has_regolith_tex > 0.5) {
		vec2 uv_a = v_world_pos.xz * 0.085;
		vec2 uv_b = v_world_pos.xz * 0.017;
		vec3 ra = mix(texture(regolith_albedo, uv_a).rgb, texture(regolith_albedo, uv_b).rgb, 0.42);
		tex_alb = dot(ra, vec3(0.3333)) * 1.18;
		vec3 rn = texture(regolith_normal, uv_a).xyz * 2.0 - 1.0;
		n_detail = vec3(rn.x, 0.0, rn.y) * 0.42;
	}
	vec3 n_hi = normalize(vec3(n.x * 2.3, n.y, n.z * 2.3) + n_detail);
	float relief = max(dot(n_hi, l), 0.0) / (max(l.y, 0.04) + 0.28);
	float lommel = pow(clamp(relief, 0.0, 2.2), 0.85);
	float base_albedo = clamp((mix(0.28, 0.80, norm_elev) + grain) * tex_alb, 0.10, 0.92);

	// Permanent shadow boundary along +X into Shackleton crater
	float psr = 1.0 - smoothstep(shadow_x_start - 22.0, shadow_x_start + 16.0, v_world_pos.x);
	float lit = (lommel * mix(0.025, 1.12, shadow_vis * shadow_vis) * psr) + 0.004;

	// Real-time helmet / rover headlamp spotlight cone on the regolith
	float lamp_lit = 0.0;
	if (lamp_on > 0.5) {
		vec3 to_p = v_world_pos - lamp_pos;
		float d = length(to_p);
		vec3 dir = to_p / max(d, 0.01);
		float cone = smoothstep(0.76, 0.95, dot(dir, normalize(lamp_dir)));
		float att = clamp(1.0 - d / 58.0, 0.0, 1.0);
		lamp_lit = cone * att * att * 1.35 * (0.75 + 0.25 * g_fine);
	}

	if (is_skirt > 0.5) {
		float dist_fade = clamp(length(v_world_pos.xz) / 14500.0, 0.0, 1.0);
		lit = mix(0.20, 0.04, dist_fade) * psr;
	}
	ALBEDO = vec3(0.95, 0.96, 1.0) * base_albedo * (lit + lamp_lit);
}
"""
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = shader
	_terrain_mat.set_shader_parameter("lola_map", norm_tex)
	_terrain_mat.set_shader_parameter("sun_dir_local", baked_sun)
	_terrain_mat.set_shader_parameter("is_skirt", 0.0)
	_terrain_mat.set_shader_parameter("shadow_x_start", SHADOW_ENTER_X)
	var reg_alb := ResourceLoader.load("res://assets/textures/regolith_albedo.png") as Texture2D
	var reg_nrm := ResourceLoader.load("res://assets/textures/regolith_normal.png") as Texture2D
	if reg_alb != null and reg_nrm != null:
		_terrain_mat.set_shader_parameter("regolith_albedo", reg_alb)
		_terrain_mat.set_shader_parameter("regolith_normal", reg_nrm)
		_terrain_mat.set_shader_parameter("has_regolith_tex", 1.0)

	var tm := MeshInstance3D.new()
	tm.name = "ShackletonSurfaceDEM"
	tm.mesh = arr_mesh
	tm.material_override = _terrain_mat
	tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tm.layers = 4
	tm.rotation = Vector3(0.0, _terrain_yaw_rad, 0.0)
	add_child(tm)

	# Skirt
	_skirt_mat = ShaderMaterial.new()
	_skirt_mat.shader = shader
	_skirt_mat.set_shader_parameter("lola_map", norm_tex)
	_skirt_mat.set_shader_parameter("sun_dir_local", baked_sun)
	_skirt_mat.set_shader_parameter("is_skirt", 1.0)
	var segs := 48
	var r_in := 6200.0
	var r_out := 15500.0
	var sv := PackedVector3Array(); var suv := PackedVector2Array(); var sn := PackedVector3Array(); var si := PackedInt32Array()
	for i in range(segs + 1):
		var a := float(i) / float(segs) * TAU
		sv.append(Vector3(cos(a) * r_in, -480.0 - (r_in * r_in) / (2.0 * MOON_RADIUS_M), sin(a) * r_in))
		sv.append(Vector3(cos(a) * r_out, -540.0 - (r_out * r_out) / (2.0 * MOON_RADIUS_M), sin(a) * r_out))
		suv.append(Vector2(cos(a) * 0.45 + 0.5, sin(a) * 0.45 + 0.5))
		suv.append(Vector2(cos(a) * 0.49 + 0.5, sin(a) * 0.49 + 0.5))
		sn.append(Vector3.UP); sn.append(Vector3.UP)
	for i in range(segs):
		var b := i * 2
		si.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	var sa := []; sa.resize(Mesh.ARRAY_MAX)
	sa[Mesh.ARRAY_VERTEX] = sv; sa[Mesh.ARRAY_TEX_UV] = suv; sa[Mesh.ARRAY_NORMAL] = sn; sa[Mesh.ARRAY_INDEX] = si
	var sm := ArrayMesh.new()
	sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa)
	var sk := MeshInstance3D.new()
	sk.name = "PolarHorizonSkirt"
	sk.mesh = sm
	sk.material_override = _skirt_mat
	sk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sk.layers = 4
	add_child(sk)


func sample_terrain_y(world_x: float, world_z: float) -> float:
	if _dem_n < 2 or _dem_elevs.is_empty():
		return 0.0
	var c := cos(-_terrain_yaw_rad)
	var s := sin(-_terrain_yaw_rad)
	var lx := world_x * c + world_z * s + _lz_raw_x
	var lz := -world_x * s + world_z * c + _lz_raw_z
	var half_s := _dem_tile_m * 0.5
	var u := clampf((lx + half_s) / _dem_tile_m, 0.0, 1.0) * float(_dem_n - 1)
	var v := clampf((lz + half_s) / _dem_tile_m, 0.0, 1.0) * float(_dem_n - 1)
	var c0 := mini(_dem_n - 2, int(floor(u)))
	var r0 := mini(_dem_n - 2, int(floor(v)))
	var fu := u - float(c0)
	var fv := v - float(r0)
	var h00 := _dem_elevs[r0 * _dem_n + c0]
	var h10 := _dem_elevs[r0 * _dem_n + c0 + 1]
	var h01 := _dem_elevs[(r0 + 1) * _dem_n + c0]
	var h11 := _dem_elevs[(r0 + 1) * _dem_n + c0 + 1]
	# Exact triangle plane matching ShackletonSurfaceDEM split: (i0, i1, i2) and (i1, i3, i2)
	var h := (h00 + fu * (h10 - h00) + fv * (h01 - h00)) if (fu + fv <= 1.0) else (h11 + (1.0 - fu) * (h01 - h11) + (1.0 - fv) * (h10 - h11))
	return h - _lz_raw_y


func sample_ice_concentration(world_pos: Vector3) -> float:
	# Deterministic ice-concentration field (0..100%) over permanent shadow; lit rim reads ~0%
	var shadow_env := clampf((world_pos.x - (SHADOW_ENTER_X - 18.0)) / 24.0, 0.0, 1.0)
	if shadow_env <= 0.001:
		return 0.0
	var p2 := Vector2(world_pos.x, world_pos.z)
	var base := 11.0 + 7.5 * sin(world_pos.x * 0.047 + 0.31) * cos(world_pos.z * 0.053 - 0.72)
	var peak_sum := 0.0
	for hs in PROSPECT_HOTSPOTS:
		var d2 := p2.distance_squared_to(hs["pos"] as Vector2)
		var sig := float(hs["sigma"])
		peak_sum = maxf(peak_sum, float(hs["peak"]) * exp(-d2 / (2.0 * sig * sig)))
	return clampf((base * 0.35 + peak_sum) * shadow_env, 0.0, 98.0)


func _update_rover_console() -> void:
	_refresh_door_plates()


func toggle_scanner() -> void:
	_trigger_sensor_ping()
	if _on_airlock_deck:
		return
	scanner_active = not scanner_active
	var cur_p := (rover_pos + Vector3(-sin(rover_yaw), 0.0, -cos(rover_yaw)) * 1.8) if mode == Mode.DRIVING else player_pos
	_scan_conc = sample_ice_concentration(cur_p)
	_mark_zone_scanned(cur_p, _scan_conc)
	_scan_prev_conc = _scan_conc
	_scan_trend = "STEADY"
	_scan_log_timer = 2.0
	_last_scan_pos = cur_p
	print("[PROSPECT] SCANNER active=%s conc=%.1f" % [str(scanner_active), _scan_conc])
	if scanner_active and in_shadow and not _tutorial_scan_on:
		_tutorial_scan_on = true
		_say("prospect_scan_on", "Scanner online. Track rising concentration toward rich ground.")
	else:
		_say("scanner_toggle", "Prospecting scanner %s." % ("ACTIVE" if scanner_active else "STANDBY"))
	_update_rover_console()
	_refresh_hud(true)


func drop_survey_marker() -> void:
	if _on_airlock_deck:
		return
	var cur_p := (rover_pos + Vector3(-sin(rover_yaw), 0.0, -cos(rover_yaw)) * 1.8) if mode == Mode.DRIVING else player_pos
	var conc := sample_ice_concentration(cur_p)
	var gy := sample_terrain_y(cur_p.x, cur_p.z)
	var marker_pos := Vector3(cur_p.x, gy, cur_p.z)

	var mg := Node3D.new()
	mg.name = "SurveyMarker_%d" % _survey_markers.size()
	mg.position = marker_pos
	add_child(mg)

	var m_pole := StandardMaterial3D.new()
	m_pole.albedo_color = Color(0.75, 0.78, 0.82); m_pole.metallic = 0.6
	var m_flag := StandardMaterial3D.new()
	m_flag.albedo_color = Color(0.14, 0.86, 0.96) if conc >= 60.0 else Color(0.95, 0.68, 0.16)
	m_flag.emission_enabled = true
	m_flag.emission = m_flag.albedo_color
	m_flag.emission_energy_multiplier = 1.4

	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new(); pm.top_radius = 0.018; pm.bottom_radius = 0.022; pm.height = 0.85
	pm.radial_segments = 6; pm.rings = 1
	pole.mesh = pm; pole.material_override = m_pole; pole.position = Vector3(0.0, 0.425, 0.0)
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mg.add_child(pole)

	var flag := MeshInstance3D.new()
	var fm := BoxMesh.new(); fm.size = Vector3(0.24, 0.14, 0.02)
	flag.mesh = fm; flag.material_override = m_flag; flag.position = Vector3(0.12, 0.76, 0.0)
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mg.add_child(flag)

	var hs_id := _nearest_hotspot_idx(marker_pos)
	_loop.ensure_reserve_logged(hs_id)
	var is_dep := _loop.is_site_depleted(hs_id)
	if is_dep:
		m_flag.albedo_color = Color(0.45, 0.35, 0.35)
		m_flag.emission = Color(0.35, 0.16, 0.16)
		m_flag.emission_energy_multiplier = 0.5

	var pit := MeshInstance3D.new()
	var pit_m := CylinderMesh.new()
	pit_m.top_radius = 0.45; pit_m.bottom_radius = 0.30; pit_m.height = 0.08
	pit_m.radial_segments = 8; pit_m.rings = 1
	pit.mesh = pit_m
	var m_pit := StandardMaterial3D.new()
	m_pit.albedo_color = Color(0.06, 0.07, 0.09)
	m_pit.roughness = 0.95
	pit.material_override = m_pit
	pit.position = Vector3(0.0, -0.02, 0.0)
	pit.visible = false
	pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mg.add_child(pit)

	_survey_markers.append({"pos": marker_pos, "conc": conc, "hotspot": hs_id, "extracted": false, "node": mg, "flag_mat": m_flag, "pit_mesh": pit})
	print("[PROSPECT] MARKER conc=%.1f pos=(%.1f,%.1f) count=%d" % [conc, marker_pos.x, marker_pos.z, _survey_markers.size()])
	if conc >= 60.0 and not is_dep and _objectives and _objectives.notify_event("prospect_marker_rich"):
		_update_guide_light()
	_voice.probe_recognizer()
	_register_actions()
	_register_interact_points()
	_say("marker_drop", "Survey marker #%d planted (%.1f%% ice concentration)." % [_survey_markers.size(), conc])
	_update_rover_console()
	_refresh_hud(true)


func _update_rover_console_unused() -> void:
	pass


func _tick_prospecting(dt: float) -> void:
	var cur_p := (rover_pos + Vector3(-sin(rover_yaw), 0.0, -cos(rover_yaw)) * 1.8) if mode == Mode.DRIVING else player_pos
	_scan_conc = sample_ice_concentration(cur_p)
	_scan_trend_timer += dt
	if _scan_trend_timer >= 0.45:
		var delta_c := _scan_conc - _scan_prev_conc
		if delta_c > 0.35:
			_scan_trend = "RISING"
		elif delta_c < -0.35:
			_scan_trend = "FALLING"
		else:
			_scan_trend = "STEADY"
		_scan_prev_conc = _scan_conc
		_scan_trend_timer = 0.0

	if scanner_active and not _on_airlock_deck:
		_scan_log_timer += dt
		if _scan_log_timer >= 2.0 and cur_p.distance_to(_last_scan_pos) >= 0.25:
			_scan_log_timer = 0.0
			_last_scan_pos = cur_p
			print("[PROSPECT] SCAN conc=%.1f trend=%s pos=(%.1f,%.1f)" % [_scan_conc, _scan_trend, cur_p.x, cur_p.z])
			var hs_near := _nearest_hotspot_idx(cur_p)
			if cur_p.distance_to(Vector3(PROSPECT_HOTSPOTS[hs_near - 1]["pos"].x, cur_p.y, PROSPECT_HOTSPOTS[hs_near - 1]["pos"].y)) <= 35.0:
				_loop.ensure_reserve_logged(hs_near)
			if in_shadow and _objectives and _objectives.notify_event("prospect_scan_shadow"):
				_update_guide_light()
				_refresh_hud(true)
		var hs_scan := _nearest_hotspot_idx(cur_p)
		if in_shadow and _scan_conc >= 60.0 and not _loop.is_site_depleted(hs_scan) and not _tutorial_rich_found:
			_tutorial_rich_found = true
			_say("prospect_rich", "Rich concentration detected. Drop a survey marker and seal the ice sample.")


func _build_earth_viirs() -> void:
	var earth_tex := ResourceLoader.load(EARTH_TEX_PATH) as Texture2D
	if earth_tex == null:
		return
	var dist := 4200.0
	var el_rad := deg_to_rad(LOCK_EARTH_EL_DEG)
	var sphere := SphereMesh.new()
	sphere.radius = 79.0
	sphere.height = 158.0
	sphere.radial_segments = 40
	sphere.rings = 20
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D earth_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(-0.68, 0.10, 0.73);
varying vec3 v_wn;
varying vec3 v_wp;
void vertex() {
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(v_wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_wp);
	float ndl = dot(n, normalize(sun_dir));
	float day = smoothstep(-0.22, 0.24, ndl);
	float lit = day * (0.48 + 1.38 * max(ndl, 0.0));
	float fres = pow(1.0 - max(dot(n, v), 0.0), 2.8);
	vec3 atmo = vec3(0.32, 0.58, 0.90) * fres * (0.18 + 0.82 * day) * 0.95;
	ALBEDO = texture(earth_tex, UV).rgb * lit + atmo;
}
"""
	var e_sun := Vector3(-0.68, 0.10, 0.73).normalized()
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("earth_tex", earth_tex)
	mat.set_shader_parameter("sun_dir", e_sun)
	_earth_mesh = MeshInstance3D.new()
	_earth_mesh.name = "EarthViirsLocked"
	_earth_mesh.mesh = sphere
	_earth_mesh.material_override = mat
	_earth_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_earth_mesh.layers = 4
	_earth_mesh.position = Vector3(-40.0, sin(el_rad) * dist + 15.0, -cos(el_rad) * dist)
	_earth_mesh.rotation_degrees = Vector3(0.0, 198.0, 180.0)
	add_child(_earth_mesh)
	var atmo_shell := VisualGrade.make_atmosphere_shell(sphere.radius * 1.035, e_sun, 1.25)
	atmo_shell.layers = 4
	_earth_mesh.add_child(atmo_shell)


func _build_reactor_and_viper() -> void:
	_reactor_yard = REACTOR_YARD_SCENE.instantiate() as Node3D
	_reactor_yard.name = "ReactorYard"
	_reactor_yard.position = Vector3(-82.0, sample_terrain_y(-82.0, -195.0), -195.0)
	_reactor_yard.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(_reactor_yard)
	_reactor_yard.call("set_power_output_kw", 0.0)
	_reactor_yard.call("set_night_mode", false)
	_set_layer_recursive(_reactor_yard, 4)

	# Reactor charge pad + cable (Section H)
	_reactor_charge_pad_pos = Vector3(-78.5, sample_terrain_y(-78.5, -195.0), -195.0)
	var rpad := MeshInstance3D.new()
	var rpm := CylinderMesh.new(); rpm.top_radius = 0.55; rpm.bottom_radius = 0.65; rpm.height = 0.12
	var m_rpad := StandardMaterial3D.new(); m_rpad.albedo_color = Color(0.28, 0.30, 0.34); m_rpad.metallic = 0.6; m_rpad.roughness = 0.38
	rpad.mesh = rpm; rpad.material_override = m_rpad; rpad.position = _reactor_charge_pad_pos + Vector3(0.0, 0.06, 0.0)
	add_child(rpad)
	var rpost := MeshInstance3D.new()
	var rpm2 := CylinderMesh.new(); rpm2.top_radius = 0.08; rpm2.bottom_radius = 0.10; rpm2.height = 1.35
	rpost.mesh = rpm2; rpost.material_override = m_rpad; rpost.position = _reactor_charge_pad_pos + Vector3(-0.45, 0.675, 0.0)
	add_child(rpost)
	_charge_cable = MeshInstance3D.new()
	var ccm := CylinderMesh.new(); ccm.top_radius = 0.022; ccm.bottom_radius = 0.022; ccm.height = 1.0
	var m_cab := StandardMaterial3D.new(); m_cab.albedo_color = Color(0.14, 0.15, 0.18); m_cab.roughness = 0.6
	_charge_cable.mesh = ccm; _charge_cable.material_override = m_cab; _charge_cable.visible = false
	add_child(_charge_cable)

	# Item 1: 4 Spare LTV Rovers + 5 Spare Optimus Units at the Reactor Yard
	_build_reactor_swap_fleet(m_rpad, m_cab)

	_viper_rover = VIPER_ROVER_SCENE.instantiate() as Node3D
	_viper_rover.name = "ViperRover"
	var vp := Vector3(198.0, sample_terrain_y(198.0, 18.0), 18.0)
	_viper_rover.position = vp
	add_child(_viper_rover)
	_viper_rover.look_at(Vector3(268.0, sample_terrain_y(268.0, 18.0), 18.0), Vector3.UP)
	_viper_rover.call("set_headlights", true)
	_set_layer_recursive(_viper_rover, 4)


func _build_reactor_swap_fleet(m_pad: StandardMaterial3D, m_cab: StandardMaterial3D) -> void:
	_fleet_rovers.clear()
	_fleet_units.clear()
	var m_ring := StandardMaterial3D.new()
	m_ring.albedo_color = Color(0.84, 0.87, 0.91)
	m_ring.emission_enabled = true
	m_ring.emission = Color(0.75, 0.78, 0.82)
	m_ring.emission_energy_multiplier = 0.65
	var rover_scene := preload(ROVER_SCENE_PATH)

	# 4 spare LTV rovers parked in a row on charging pads
	for i in range(4):
		var px := -76.0 + float(i) * 4.2
		var pz := -204.5
		var py := sample_terrain_y(px, pz)
		var pad_p := Vector3(px, py, pz)
		var pad_m := MeshInstance3D.new()
		var pm := CylinderMesh.new(); pm.top_radius = 1.45; pm.bottom_radius = 1.55; pm.height = 0.10
		pad_m.mesh = pm; pad_m.material_override = m_pad; pad_m.position = pad_p + Vector3(0.0, 0.05, 0.0)
		add_child(pad_m)
		var ring_m := MeshInstance3D.new()
		var tm := TorusMesh.new(); tm.inner_radius = 1.32; tm.outer_radius = 1.44; tm.rings = 20; tm.ring_segments = 6
		ring_m.mesh = tm; ring_m.material_override = m_ring; ring_m.position = pad_p + Vector3(0.0, 0.11, 0.0); ring_m.scale = Vector3(1.0, 0.18, 1.0)
		add_child(ring_m)
		var lbl3 := Label3D.new()
		var rid := "LTV-%02d" % (i + 2)
		lbl3.text = "%s  100%%" % rid
		lbl3.font_size = 36
		lbl3.modulate = Color(0.92, 0.94, 0.98)
		lbl3.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl3.position = pad_p + Vector3(0.0, 1.85, 0.0)
		add_child(lbl3)
		var cab := MeshInstance3D.new()
		var ccm := CylinderMesh.new(); ccm.top_radius = 0.02; ccm.bottom_radius = 0.02; ccm.height = 1.4
		cab.mesh = ccm; cab.material_override = m_cab; cab.position = pad_p + Vector3(0.0, 0.45, 0.9); cab.rotation_degrees = Vector3(65.0, 0.0, 0.0)
		add_child(cab)
		var rv := rover_scene.instantiate() as LTVRover
		rv.name = "FleetRover_%d" % (i + 2)
		rv.position = pad_p
		rv.rotation = Vector3(0.0, 0.0, 0.0)
		add_child(rv)
		rv.set_headlights(false)
		_fleet_rovers.append({"id": rid, "node": rv, "pad_pos": pad_p, "charge_pct": 100.0, "charging": true, "label3d": lbl3, "cable": cab})

	# 5 spare Optimus units standing in a row on wireless charging pads
	for j in range(5):
		var ux := -76.0 + float(j) * 2.1
		var uz := -188.5
		var uy := sample_terrain_y(ux, uz)
		var upad := Vector3(ux, uy, uz)
		var upm := MeshInstance3D.new()
		var um := CylinderMesh.new(); um.top_radius = 0.58; um.bottom_radius = 0.65; um.height = 0.08
		upm.mesh = um; upm.material_override = m_pad; upm.position = upad + Vector3(0.0, 0.04, 0.0)
		add_child(upm)
		var uring := MeshInstance3D.new()
		var utm := TorusMesh.new(); utm.inner_radius = 0.50; utm.outer_radius = 0.58; utm.rings = 18; utm.ring_segments = 6
		uring.mesh = utm; uring.material_override = m_ring; uring.position = upad + Vector3(0.0, 0.09, 0.0); uring.scale = Vector3(1.0, 0.18, 1.0)
		add_child(uring)
		var ulbl := Label3D.new()
		var uid := "OPT-%02d" % (j + 2)
		ulbl.text = "%s  100%%" % uid
		ulbl.font_size = 32
		ulbl.modulate = Color(0.92, 0.94, 0.98)
		ulbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ulbl.position = upad + Vector3(0.0, 2.15, 0.0)
		add_child(ulbl)
		var opt := OPTIMUS_PLAYER_SCRIPT.new()
		opt.name = "FleetOptimus_%d" % (j + 2)
		opt.position = upad
		opt.rotation = Vector3(0.0, 0.0, 0.0)
		add_child(opt)
		opt.set_first_person(false)
		opt.set_seated(false)
		opt.set_move_speed(0.0)
		_fleet_units.append({"id": uid, "node": opt, "pad_pos": upad, "charge_pct": 100.0, "charging": true, "label3d": ulbl})


func _swap_to_rover(idx: int) -> void:
	if idx < 0 or idx >= _fleet_rovers.size() or not _rover:
		return
	var entry: Dictionary = _fleet_rovers[idx]
	var spare_rv := entry.get("node") as LTVRover
	if spare_rv == null or not is_instance_valid(spare_rv):
		return
	if player_pos.distance_to(spare_rv.global_position) > 5.0:
		_show_refusal_hint("STEP CLOSER TO %s" % str(entry["id"]))
		return
	if mode == Mode.DRIVING:
		exit_rover()
	# Swap active _rover with spare_rv: old rover stays at its position and begins recharging
	var old_rv := _rover
	var old_id := _active_rover_id
	var old_charge := _rover_charge_pct
	var old_pos := rover_pos
	var old_yaw := rover_yaw
	var new_id := str(entry["id"])
	var new_charge := float(entry["charge_pct"])
	var new_pos := spare_rv.position
	var new_yaw := spare_rv.rotation.y

	_rover = spare_rv
	_active_rover_id = new_id
	_rover_charge_pct = new_charge
	rover_pos = new_pos
	rover_yaw = new_yaw
	if _rover_tv_vp:
		_rover.set_display_texture(_rover_tv_vp.get_texture())

	entry["id"] = old_id
	entry["node"] = old_rv
	entry["charge_pct"] = old_charge
	entry["charging"] = true
	old_rv.position = old_pos
	old_rv.rotation = Vector3(0.0, old_yaw, 0.0)
	old_rv.set_headlights(false)
	var lbl3 := entry.get("label3d") as Label3D
	if lbl3:
		lbl3.position = old_pos + Vector3(0.0, 1.85, 0.0)
		lbl3.text = "%s  %d%%" % [old_id, roundi(old_charge)]
	var cab := entry.get("cable") as MeshInstance3D
	if cab:
		cab.visible = true
	_fleet_rovers[idx] = entry
	for gi in range(_sensor_ghosts.size()):
		if _sensor_ghosts[gi].get("node") == old_rv:
			_sensor_ghosts[gi]["label"] = new_id
			_sensor_ghosts[gi]["node"] = spare_rv
		elif _sensor_ghosts[gi].get("node") == spare_rv:
			_sensor_ghosts[gi]["label"] = old_id
			_sensor_ghosts[gi]["node"] = old_rv
	board_rover()
	print("[FLEET] ROVER_SWAP in=%s (%.1f%%) out=%s (%.1f%% charging)" % [new_id, new_charge, old_id, old_charge])


func _swap_to_optimus(idx: int) -> void:
	if idx < 0 or idx >= _fleet_units.size():
		return
	var entry: Dictionary = _fleet_units[idx]
	var spare_opt := entry.get("node") as Node3D
	if spare_opt == null or not is_instance_valid(spare_opt):
		return
	var upad: Vector3 = entry["pad_pos"]
	if player_pos.distance_to(upad) > 4.5:
		_show_refusal_hint("STEP CLOSER TO %s" % str(entry["id"]))
		return
	if mode == Mode.DRIVING:
		exit_rover()
	# Transfer into spare Optimus body; old body stays on the free pad and begins recharging
	var old_id := _active_unit_id
	var old_charge := power_pct
	var new_id := str(entry["id"])
	var new_charge := float(entry["charge_pct"])

	_active_unit_id = new_id
	power_pct = new_charge
	_power_depleted = (power_pct <= 0.0)
	_plugged_in = false
	if _charge_cable:
		_charge_cable.visible = false
	player_pos = upad + Vector3(0.0, 0.0, 1.1)
	player_pos.y = sample_terrain_y(player_pos.x, player_pos.z)
	_body_swap_timer = 0.55

	entry["id"] = old_id
	entry["charge_pct"] = old_charge
	entry["charging"] = true
	var ulbl := entry.get("label3d") as Label3D
	if ulbl:
		ulbl.text = "%s  %d%%" % [old_id, roundi(old_charge)]
	_fleet_units[idx] = entry
	if _audio:
		_audio.play_chime()
	_say("unit_swap", "Transferred to %s (%.0f%%). %s recharging on pad." % [new_id, new_charge, old_id])
	print("[FLEET] UNIT_SWAP in=%s (%.1f%%) out=%s (%.1f%% charging)" % [new_id, new_charge, old_id, old_charge])
	_refresh_hud(true)


func _tick_swap_fleet(dt: float) -> void:
	if _body_swap_timer > 0.0:
		_body_swap_timer = maxf(0.0, _body_swap_timer - dt)
	var rate_per_s := FLEET_RECHARGE_PER_MIN / 60.0
	for i in range(_fleet_rovers.size()):
		var e: Dictionary = _fleet_rovers[i]
		if bool(e.get("charging", true)) and float(e["charge_pct"]) < 100.0:
			e["charge_pct"] = minf(100.0, float(e["charge_pct"]) + rate_per_s * dt)
			_fleet_rovers[i] = e
		var lbl3 := e.get("label3d") as Label3D
		if lbl3:
			lbl3.text = "%s  %d%%" % [str(e["id"]), roundi(float(e["charge_pct"]))]
	for j in range(_fleet_units.size()):
		var u: Dictionary = _fleet_units[j]
		if bool(u.get("charging", true)) and float(u["charge_pct"]) < 100.0:
			u["charge_pct"] = minf(100.0, float(u["charge_pct"]) + rate_per_s * dt)
			_fleet_units[j] = u
		var ulbl := u.get("label3d") as Label3D
		if ulbl:
			ulbl.text = "%s  %d%%" % [str(u["id"]), roundi(float(u["charge_pct"]))]


func _spawn_glb_prop(parent: Node3D, res_path: String, pos: Vector3, yaw_deg: float = 0.0, scl: Vector3 = Vector3.ONE, layer_mask: int = 4, cast_shadows: bool = false) -> Node3D:
	var ps := ResourceLoader.load(res_path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = pos
	inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	inst.scale = scl
	parent.add_child(inst)
	if layer_mask > 0:
		_set_layer_recursive(inst, layer_mask)
	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			(cur as MeshInstance3D).cast_shadow = shadow_mode
		for c in cur.get_children():
			stack.append(c)
	return inst


func _extract_glb_mesh(res_path: String) -> Mesh:
	var ps := ResourceLoader.load(res_path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			found = (cur as MeshInstance3D).mesh
			break
		for c in cur.get_children():
			stack.append(c)
	inst.queue_free()
	return found


func _spawn_kit_prop(parent: Node3D, kit_path: String, mesh_name: String, pos: Vector3, yaw_deg: float = 0.0, scl: Vector3 = Vector3.ONE, layer_mask: int = 4, cast_shadows: bool = false) -> Node3D:
	var ps := ResourceLoader.load(kit_path) as PackedScene
	if ps == null:
		return null
	var kit := ps.instantiate() as Node3D
	if kit == null:
		return null
	var target := kit.find_child(mesh_name, true, false) as Node3D
	if target == null:
		kit.queue_free()
		return null
	var dup := target.duplicate() as Node3D
	kit.queue_free()
	if dup == null:
		return null
	dup.position = pos
	dup.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	dup.scale = scl
	parent.add_child(dup)
	if layer_mask > 0:
		_set_layer_recursive(dup, layer_mask)
	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stack: Array[Node] = [dup]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			(cur as MeshInstance3D).cast_shadow = shadow_mode
		for c in cur.get_children():
			stack.append(c)
	return dup


func _configure_fx_additive(node: Node3D, is_billboard: bool = false) -> void:
	if node == null:
		return
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.mesh:
				for si in range(mi.mesh.get_surface_count()):
					var src_mat := mi.get_active_material(si)
					if src_mat is StandardMaterial3D:
						var m := (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
						m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
						m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						m.cull_mode = BaseMaterial3D.CULL_DISABLED
						if is_billboard:
							m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
							m.billboard_keep_scale = true
						mi.set_surface_override_material(si, m)
		for c in cur.get_children():
			stack.append(c)


func _attach_floodlight_cones(tower: Node3D) -> void:
	if tower == null:
		return
	for lx in [-0.40, 0.40]:
		var pivot := Node3D.new()
		pivot.name = "LampConePivot"
		pivot.position = Vector3(lx, 4.84, 0.19)
		# Aim +Z and 25 deg down: light_cone narrow end is at y=5.0, flaring to y=0
		pivot.rotation_degrees = Vector3(-65.0, 0.0, 0.0)
		tower.add_child(pivot)
		var cone := _spawn_kit_prop(pivot, "res://assets/ground_fx/fx_kit.glb", "light_cone", Vector3(0.0, -5.0, 0.0), 0.0, Vector3.ONE, 4, false)
		_configure_fx_additive(cone, false)


func _is_rock_clear_zone(x: float, z: float) -> bool:
	# Keep walking/driving corridor (lander -> rover -> prospect site) clear
	if x >= -25.0 and x <= 325.0 and absf(z) < 42.0:
		return false
	# Lander LZ pad
	if Vector2(x, z).length() < 22.0:
		return false
	# Reactor yard (-82, -195)
	if Vector2(x + 82.0, z + 195.0).length() < 26.0:
		return false
	# Cargo depot (-265, -240)
	if Vector2(x + 265.0, z + 240.0).length() < 26.0:
		return false
	return true


func _build_surface_props_and_rocks() -> void:
	var props_root := Node3D.new()
	props_root.name = "SurfacePropKit"
	add_child(props_root)

	# Lander LZ staging props (Pass 1 props_kit.glb + fx_kit.glb floodlight cones)
	var kit_path := "res://assets/ground_fx/props_kit.glb"
	var fx_path := "res://assets/ground_fx/fx_kit.glb"
	var lz_kit := [
		{"mesh": "crate_stack", "x": 8.5, "z": -5.5, "yaw": 28.0, "scl": Vector3.ONE, "sh": true},
		{"mesh": "canister_o2", "x": -8.2, "z": -4.8, "yaw": -42.0, "scl": Vector3.ONE, "sh": true},
		{"mesh": "canister_h2", "x": -7.5, "z": -4.6, "yaw": -25.0, "scl": Vector3.ONE, "sh": true},
		{"mesh": "cable_spool", "x": 5.8, "z": 6.4, "yaw": 65.0, "scl": Vector3.ONE, "sh": false},
		{"mesh": "floodlight_tower", "x": 11.2, "z": 3.5, "yaw": -125.0, "scl": Vector3.ONE, "sh": true, "cones": true},
	]
	# Prospect / mining work site: Pass 1 extractor_rig.glb + drill dust FX + props
	var ext_pos := Vector3(274.0, sample_terrain_y(274.0, 25.0) - 0.03, 25.0)
	_extractor_node = _spawn_glb_prop(props_root, "res://assets/ground_fx/extractor_rig.glb", ext_pos, -135.0, Vector3.ONE, 4, true)
	if _extractor_node:
		var ds := _spawn_kit_prop(_extractor_node, fx_path, "dust_sheet", Vector3(0.0, 0.03, 0.35), 0.0, Vector3(0.65, 1.0, 0.65), 4, false)
		_configure_fx_additive(ds, false)
		var dp := _spawn_kit_prop(_extractor_node, fx_path, "dust_puff", Vector3(0.0, 0.15, 0.35), 0.0, Vector3(0.85, 0.85, 0.85), 4, false)
		_configure_fx_additive(dp, true)
	lz_kit.append_array([
		{"mesh": "cable_spool", "x": 270.0, "z": 28.5, "yaw": 18.0, "scl": Vector3.ONE, "sh": false},
		{"mesh": "floodlight_tower", "x": 278.0, "z": 21.0, "yaw": 140.0, "scl": Vector3.ONE, "sh": true, "cones": true},
	])
	# Reactor yard support props (around (-82, -195))
	lz_kit.append_array([
		{"mesh": "canister_o2", "x": -71.0, "z": -188.0, "yaw": 20.0, "scl": Vector3.ONE, "sh": true, "can_group": true},
		{"mesh": "canister_h2", "x": -70.3, "z": -187.8, "yaw": 10.0, "scl": Vector3.ONE, "sh": true},
		{"mesh": "crate_stack", "x": -73.5, "z": -201.0, "yaw": -15.0, "scl": Vector3.ONE, "sh": true},
		{"mesh": "floodlight_tower", "x": -91.0, "z": -186.0, "yaw": 48.0, "scl": Vector3.ONE, "sh": true, "cones": true},
	])
	# Cargo depot beside cargo Starship (-265, -240): processor_depot.glb + canisters
	var dep_pos := Vector3(-254.0, sample_terrain_y(-254.0, -236.0) - 0.03, -236.0)
	_depot_node = _spawn_glb_prop(props_root, "res://assets/ground_fx/processor_depot.glb", dep_pos, -110.0, Vector3.ONE, 4, true)
	_depot_cradle_pos = dep_pos + Vector3(0.0, 0.85, 0.0)
	# Depot battery swap rack (Section H)
	_depot_battery_rack_pos = Vector3(-251.5, sample_terrain_y(-251.5, -238.5), -238.5)
	var brack := Node3D.new()
	brack.name = "DepotBatteryRack"
	brack.position = _depot_battery_rack_pos
	add_child(brack)
	var m_rack := StandardMaterial3D.new(); m_rack.albedo_color = Color(0.26, 0.28, 0.32); m_rack.metallic = 0.7; m_rack.roughness = 0.35
	var m_cell := StandardMaterial3D.new(); m_cell.albedo_color = Color(0.76, 0.78, 0.82); m_cell.metallic = 0.5; m_cell.roughness = 0.3
	var rframe := MeshInstance3D.new(); var rfm := BoxMesh.new(); rfm.size = Vector3(1.1, 1.25, 0.42)
	rframe.mesh = rfm; rframe.material_override = m_rack; rframe.position = Vector3(0.0, 0.625, 0.0)
	brack.add_child(rframe)
	for ci in range(3):
		var cell := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(0.24, 0.34, 0.28)
		cell.mesh = cm; cell.material_override = m_cell; cell.position = Vector3(-0.32 + float(ci) * 0.32, 0.72, 0.14)
		brack.add_child(cell)
	_swap_unit_mesh = MeshInstance3D.new()
	var swm := BoxMesh.new(); swm.size = Vector3(0.24, 0.34, 0.24)
	_swap_unit_mesh.mesh = swm; _swap_unit_mesh.material_override = m_cell; _swap_unit_mesh.visible = false
	add_child(_swap_unit_mesh)
	lz_kit.append_array([
		{"mesh": "canister_water", "x": -251.0, "z": -232.0, "yaw": 15.0, "scl": Vector3.ONE, "sh": true, "can_group": true},
		{"mesh": "canister_o2", "x": -250.3, "z": -231.8, "yaw": 5.0, "scl": Vector3.ONE, "sh": true},
		{"mesh": "canister_h2", "x": -249.6, "z": -231.6, "yaw": -10.0, "scl": Vector3.ONE, "sh": true},
	])
	for p in lz_kit:
		var px: float = p["x"]
		var pz: float = p["z"]
		var py: float = sample_terrain_y(px, pz) - 0.03
		var inst := _spawn_kit_prop(props_root, kit_path, p["mesh"], Vector3(px, py, pz), p["yaw"], p["scl"], 4, p["sh"])
		if inst and p.get("cones", false):
			_attach_floodlight_cones(inst)
			_floodlight_nodes.append(inst)
		if inst and (p.get("can_group", false) or p["mesh"] == "canister_o2" and absf(px + 8.2) < 0.2):
			_canister_group_nodes.append(inst)
		if inst and p["mesh"] in ["canister_water", "canister_o2", "canister_h2", "crate_stack"]:
			var lc_kind := "o2" if p["mesh"] == "canister_o2" else ("propellant" if p["mesh"] == "canister_h2" else ("water" if p["mesh"] == "canister_water" else "crate"))
			var lc_lbl := "O2 CANISTER" if p["mesh"] == "canister_o2" else ("H2 CANISTER" if p["mesh"] == "canister_h2" else ("WATER CANISTER" if p["mesh"] == "canister_water" else "SUPPLY CRATE"))
			var lc_kg := 35.0 if p["mesh"] == "crate_stack" else 25.0
			_loose_containers.append({"node": inst, "kind": lc_kind, "label": lc_lbl, "kg": lc_kg})

	# Lunar rocks (4 Blender-modeled variants instanced via MultiMeshInstance3D, denser near rim)
	var rock_paths := [
		"res://assets/props/rock_01.glb",
		"res://assets/props/rock_02.glb",
		"res://assets/props/rock_03.glb",
		"res://assets/props/rock_04.glb",
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20300625
	var rocks_per_variant := 70
	for v_idx in range(rock_paths.size()):
		var mesh := _extract_glb_mesh(rock_paths[v_idx])
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = rocks_per_variant
		var placed := 0
		var attempts := 0
		while placed < rocks_per_variant and attempts < 800:
			attempts += 1
			var ang := rng.randf_range(0.0, TAU)
			# Bias distribution toward rim (sqrt/pow < 1 pushes samples outward)
			var u := pow(rng.randf(), 0.55)
			var rad := lerpf(28.0, 420.0, u)
			var rx := cos(ang) * rad
			var rz := sin(ang) * rad
			if not _is_rock_clear_zone(rx, rz):
				continue
			var ry := sample_terrain_y(rx, rz) - 0.06
			var s := rng.randf_range(0.45, 2.15) * (1.25 if rad > 190.0 else 0.90)
			var basis := Basis.from_euler(Vector3(rng.randf_range(-0.18, 0.18), rng.randf_range(0.0, TAU), rng.randf_range(-0.18, 0.18)))
			basis = basis.scaled(Vector3(s, s * rng.randf_range(0.68, 1.15), s))
			mm.set_instance_transform(placed, Transform3D(basis, Vector3(rx, ry, rz)))
			placed += 1
		mm.visible_instance_count = placed
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "LunarRocks_V%d" % (v_idx + 1)
		mmi.multimesh = mm
		mmi.layers = 4
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		props_root.add_child(mmi)


func _build_landed_ships() -> void:
	# Main crewed Starship HLS at LZ (0, 0, 0) from hls_exterior package
	_hls_main = HLS_EXTERIOR_SCENE.instantiate()
	_hls_main.name = "LandedHLS_Main"
	_hls_main.position = Vector3(0.0, sample_terrain_y(0.0, 0.0), 0.0)
	_ship_root.add_child(_hls_main)
	var pkg_lights := _hls_main.get_node_or_null("Lights") as Node3D
	if pkg_lights:
		pkg_lights.visible = false
	_style_hls_interior_viewport()

	# Dust accumulation band on lower hull (darkens across EVA session)
	_hull_dust_mat = StandardMaterial3D.new()
	_hull_dust_mat.albedo_color = Color(0.38, 0.39, 0.41, 0.0)
	_hull_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var cyl := CylinderMesh.new()
	cyl.top_radius = 4.56; cyl.bottom_radius = 4.58; cyl.height = 5.2; cyl.radial_segments = 24
	_hull_dust_band = MeshInstance3D.new()
	_hull_dust_band.name = "LowerHullDustBand"
	_hull_dust_band.mesh = cyl
	_hull_dust_band.material_override = _hull_dust_mat
	_hull_dust_band.position = Vector3(0.0, 4.2, 0.0)
	_hull_dust_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hls_main.add_child(_hull_dust_band)
	_set_layer_recursive(_hls_main, 4)
	_fit_ship_legs_to_terrain(_hls_main)
	_boarded_ship = _hls_main

	# Remote Cargo Starship HLS on the sunlit rim (-35, y, -195) — same current HLS exterior model, no aft bay
	_hls_cargo = HLS_EXTERIOR_SCENE.instantiate()
	_hls_cargo.name = "CargoHLS_Remote"
	_hls_cargo.position = Vector3(-35.0, sample_terrain_y(-35.0, -195.0), -195.0)
	_hls_cargo.rotation_degrees = Vector3(0.0, 32.0, 0.0)
	add_child(_hls_cargo)
	var cargo_lights := _hls_cargo.get_node_or_null("Lights") as Node3D
	if cargo_lights:
		cargo_lights.visible = false
	_set_layer_recursive(_hls_cargo, 4)
	_fit_ship_legs_to_terrain(_hls_cargo)
	_depot_hatch_pos = _cargo_hatch_world_pos()


func _build_elevator() -> void:
	# Walkable HLS Cabin Bay (z=0.85..2.65) -> Inner Hatch (z=2.65) -> Airlock Room (z=2.70..4.52) -> Outer Door (z=4.52) -> Deck/Elevator (z=5.4)
	var airlock_deck := Node3D.new()
	airlock_deck.name = "HlsAirlockDeck"
	airlock_deck.position = Vector3(0.0, ELEVATOR_TOP_Y, 0.0)
	_ship_root.add_child(airlock_deck)

	var m_deck := VisualGrade.make_floor_tread_material(Color(0.56, 0.60, 0.66))
	var m_rail := StandardMaterial3D.new()
	m_rail.albedo_color = Color(0.58, 0.68, 0.78); m_rail.metallic = 0.65; m_rail.roughness = 0.28
	var m_wall := VisualGrade.make_interior_wall_material(Color(0.95, 0.92, 0.88))
	var m_hatch := StandardMaterial3D.new()
	m_hatch.albedo_color = Color(0.16, 0.20, 0.26); m_hatch.metallic = 0.5; m_hatch.roughness = 0.38
	var m_freight := StandardMaterial3D.new()
	m_freight.albedo_color = Color(0.76, 0.56, 0.14); m_freight.metallic = 0.45; m_freight.roughness = 0.42

	_airlock_cycle_mat = StandardMaterial3D.new()
	_airlock_cycle_mat.albedo_color = Color(0.12, 0.55, 0.78)
	_airlock_cycle_mat.emission_enabled = true
	_airlock_cycle_mat.emission = Color(0.18, 0.72, 0.96)
	_airlock_cycle_mat.emission_energy_multiplier = 1.6

	_top_call_btn_mat = StandardMaterial3D.new()
	_top_call_btn_mat.albedo_color = Color(0.16, 0.22, 0.28)
	_top_call_btn_mat.emission_enabled = true
	_top_call_btn_mat.emission = Color(0.10, 0.25, 0.35)
	_top_call_btn_mat.emission_energy_multiplier = 0.8

	_bot_call_btn_mat = StandardMaterial3D.new()
	_bot_call_btn_mat.albedo_color = Color(0.16, 0.22, 0.28)
	_bot_call_btn_mat.emission_enabled = true
	_bot_call_btn_mat.emission = Color(0.10, 0.25, 0.35)
	_bot_call_btn_mat.emission_energy_multiplier = 0.8

	var m_frame := StandardMaterial3D.new()
	m_frame.albedo_color = Color(0.76, 0.78, 0.82)
	m_frame.emission_enabled = true
	m_frame.emission = Color(0.76, 0.78, 0.82)
	m_frame.emission_energy_multiplier = 1.4

	var m_guide := StandardMaterial3D.new()
	m_guide.albedo_color = Color(0.78, 0.80, 0.84)
	m_guide.emission_enabled = true
	m_guide.emission = Color(0.78, 0.80, 0.84)
	m_guide.emission_energy_multiplier = 1.2

	# Part 5.2 & 5.3: Round Deck 2 disc (r=4.22m at y=35) + Cylindrical Airlock (r=1.30m, h=2.45m, V=13.01 m3) + Exterior Apron
	_part5_gross_removed += 13 * 12 # removed 13 rectangular floor/wall/brow BoxMeshes
	var d2_disc := HLS_SHELL_KIT.make_round_disc(DECK_DISC_RADIUS, 0.14, 36, m_deck)
	d2_disc["mesh"].name = "Deck2RoundDisc"
	d2_disc["mesh"].position = Vector3(0.0, -0.07, 0.0)
	airlock_deck.add_child(d2_disc["mesh"])
	_part5_gross_added += int(d2_disc["tris"])

	var d2_hull_wall := HLS_SHELL_KIT.make_arc_wall(DECK_DISC_RADIUS, 2.93, 0.14, 36.0, 324.0, 32, m_wall)
	d2_hull_wall["mesh"].name = "Deck2HullArcWall"
	airlock_deck.add_child(d2_hull_wall["mesh"])
	_part5_gross_added += int(d2_hull_wall["tris"])

	# Centered functional airlock pressure vessel at (0, 0, 3.585), port/starboard arcs leaving z=2.65 & z=4.52 open
	var airlock_port := HLS_SHELL_KIT.make_arc_wall(AIRLOCK_CYL_RADIUS, AIRLOCK_CYL_HEIGHT, 0.10, 218.0, 322.0, 12, m_wall)
	airlock_port["mesh"].name = "AirlockCylinderPort"
	airlock_port["mesh"].position = Vector3(0.0, 0.0, AIRLOCK_CYL_CENTER_Z)
	airlock_deck.add_child(airlock_port["mesh"])
	_part5_gross_added += int(airlock_port["tris"])

	var airlock_stbd := HLS_SHELL_KIT.make_arc_wall(AIRLOCK_CYL_RADIUS, AIRLOCK_CYL_HEIGHT, 0.10, 38.0, 142.0, 12, m_wall)
	airlock_stbd["mesh"].name = "AirlockCylinderStbd"
	airlock_stbd["mesh"].position = Vector3(0.0, 0.0, AIRLOCK_CYL_CENTER_Z)
	airlock_deck.add_child(airlock_stbd["mesh"])
	_part5_gross_added += int(airlock_stbd["tris"])

	# B4: Trimmed cap disc (r=1.05) so it never protrudes outside the r=4.50 hull
	var airlock_cap := HLS_SHELL_KIT.make_round_disc(1.05, 0.10, 24, m_wall)
	airlock_cap["mesh"].name = "AirlockCylinderCap"
	airlock_cap["mesh"].position = Vector3(0.0, AIRLOCK_CYL_HEIGHT + 0.05, AIRLOCK_CYL_CENTER_Z)
	airlock_deck.add_child(airlock_cap["mesh"])
	_part5_gross_added += int(airlock_cap["tris"])

	# AIRLOCK 2: dressed & sealed closed hatch on the port Deck 2 bulkhead (no chamber, no cycle)
	var al2_hatch := HLS_SHELL_KIT.make_rounded_rect_hatch(1.20, 1.88, 0.22, 0.12, m_hatch, m_rail)
	al2_hatch["root"].position = Vector3(-1.85, 1.05, 3.38)
	al2_hatch["root"].rotation_degrees = Vector3(0.0, 170.0, 0.0)
	airlock_deck.add_child(al2_hatch["root"])
	_part5_gross_added += int(al2_hatch["tris"])
	var al2_plate := DoorPlate.new()
	al2_plate.name = "Airlock2DoorPlate"
	al2_plate.position = Vector3(0.60, 0.35, 0.044)
	al2_plate.build("AIRLOCK 2", "SEALED", Vector2(0.46, 0.14), false)
	(al2_hatch["door_pivot"] as Node3D).add_child(al2_plate)

	# B1: Seal flanking slots between centred airlock shoulders (+/-1.30, 3.585) and arc-wall ends (36/324 deg at +/-2.48, 3.41)
	for bspec in [
		{"sz": Vector3(1.55, 2.93, 0.16), "pos": Vector3(1.85, 1.465, 3.48), "rot": Vector3(0.0, -10.0, 0.0)},
		{"sz": Vector3(1.55, 2.93, 0.16), "pos": Vector3(-1.85, 1.465, 3.48), "rot": Vector3(0.0, 10.0, 0.0)},
		{"sz": Vector3(0.75, 2.93, 0.14), "pos": Vector3(0.95, 1.465, AIRLOCK_INNER_Z), "rot": Vector3.ZERO},
		{"sz": Vector3(0.75, 2.93, 0.14), "pos": Vector3(-0.95, 1.465, AIRLOCK_INNER_Z), "rot": Vector3.ZERO},
		{"sz": Vector3(0.75, 2.93, 0.14), "pos": Vector3(0.95, 1.465, AIRLOCK_OUTER_Z), "rot": Vector3.ZERO},
		{"sz": Vector3(0.75, 2.93, 0.14), "pos": Vector3(-0.95, 1.465, AIRLOCK_OUTER_Z), "rot": Vector3.ZERO},
		{"sz": Vector3(2.80, 0.96, 0.16), "pos": Vector3(0.0, 2.45, AIRLOCK_INNER_Z), "rot": Vector3.ZERO},
		{"sz": Vector3(2.80, 0.96, 0.16), "pos": Vector3(0.0, 2.45, AIRLOCK_OUTER_Z), "rot": Vector3.ZERO},
		{"sz": Vector3(2.60, 0.50, 1.90), "pos": Vector3(0.0, 2.69, AIRLOCK_CYL_CENTER_Z), "rot": Vector3.ZERO},
	]:
		var bmi := MeshInstance3D.new()
		var bbm := BoxMesh.new(); bbm.size = bspec["sz"]
		bmi.mesh = bbm; bmi.material_override = m_wall; bmi.position = bspec["pos"]; bmi.rotation_degrees = bspec["rot"]
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		airlock_deck.add_child(bmi)

	# Part 4: Shallow dome tank bulkhead at ~y 34.5 under Deck 2 (terminates any downward sight lines on tankage)
	var m_tank := StandardMaterial3D.new()
	m_tank.albedo_color = Color(0.24, 0.27, 0.32)
	m_tank.metallic = 0.55
	m_tank.roughness = 0.48
	var tank_dome := MeshInstance3D.new()
	tank_dome.name = "TankDomeBulkhead"
	var tsm := SphereMesh.new()
	tsm.radius = 4.35; tsm.height = 0.90; tsm.radial_segments = 24; tsm.rings = 8
	tank_dome.mesh = tsm; tank_dome.material_override = m_tank
	tank_dome.position = Vector3(0.0, -0.52, 0.0)
	tank_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	airlock_deck.add_child(tank_dome)

	for spec in [
		# Exterior apron leading out to the rectangular elevator basket
		{"sz": Vector3(2.8, 0.14, 0.90), "pos": Vector3(0.0, -0.07, 4.50), "mat": m_deck},
		# Deck 2 starboard stowage racks (on round disc clear of airlock cylinder)
		{"sz": Vector3(0.46, 0.05, 1.10), "pos": Vector3(2.85, 0.85, 0.35), "mat": m_deck},
		{"sz": Vector3(0.46, 0.05, 1.10), "pos": Vector3(2.85, 1.65, 0.35), "mat": m_deck},
		{"sz": Vector3(0.06, 1.90, 0.06), "pos": Vector3(2.64, 0.95, -0.17), "mat": m_rail},
		{"sz": Vector3(0.06, 1.90, 0.06), "pos": Vector3(2.64, 0.95, 0.87), "mat": m_rail},
		{"sz": Vector3(0.32, 0.36, 0.38), "pos": Vector3(2.85, 1.06, 0.10), "mat": m_freight},
		{"sz": Vector3(0.32, 0.36, 0.38), "pos": Vector3(2.85, 1.06, 0.60), "mat": m_hatch},
		# Airlock cycle status beacon on port cylinder interior wall
		{"sz": Vector3(0.08, 0.24, 0.36), "pos": Vector3(-1.20, 1.55, AIRLOCK_CYL_CENTER_Z), "mat": _airlock_cycle_mat},
		# Top call button housing & glowing cap on outer port stanchion (z=4.70)
		{"sz": Vector3(0.14, 0.28, 0.16), "pos": Vector3(-1.18, 1.12, 4.70), "mat": m_hatch},
		{"sz": Vector3(0.10, 0.12, 0.12), "pos": Vector3(-1.10, 1.14, 4.70), "mat": _top_call_btn_mat},
		# Cabin-bay deck guide lights from spawn (z=1.75) toward inner door (z=2.55)
		{"sz": Vector3(0.04, 0.012, 0.80), "pos": Vector3(-0.52, 0.006, 2.15), "mat": m_guide},
		{"sz": Vector3(0.04, 0.012, 0.80), "pos": Vector3(0.52, 0.006, 2.15), "mat": m_guide},
		# Airlock hatch frame treatment: threshold plate & flanking grab rails
		{"sz": Vector3(1.48, 0.018, 0.36), "pos": Vector3(AIRLOCK_X, 0.009, 2.12), "mat": m_deck},
		{"sz": Vector3(0.036, 1.45, 0.036), "pos": Vector3(-0.72, 1.10, 2.16), "mat": m_rail},
		{"sz": Vector3(0.036, 1.45, 0.036), "pos": Vector3(0.72, 1.10, 2.16), "mat": m_rail},
		# Suit hooks & EVA umbilical ports flanking airlock approach
		{"sz": Vector3(0.045, 1.55, 0.045), "pos": Vector3(-1.12, 0.95, 1.82), "mat": m_rail},
		{"sz": Vector3(0.045, 1.55, 0.045), "pos": Vector3(1.12, 0.95, 1.82), "mat": m_rail},
		{"sz": Vector3(0.18, 0.04, 0.04), "pos": Vector3(-1.02, 1.58, 1.82), "mat": m_rail},
		{"sz": Vector3(0.18, 0.04, 0.04), "pos": Vector3(1.02, 1.58, 1.82), "mat": m_rail},
		{"sz": Vector3(0.16, 0.28, 0.06), "pos": Vector3(-1.12, 1.18, 1.98), "mat": m_hatch},
		{"sz": Vector3(0.16, 0.28, 0.06), "pos": Vector3(1.12, 1.18, 1.98), "mat": m_hatch},
		{"sz": Vector3(0.08, 0.08, 0.08), "pos": Vector3(-1.10, 1.18, 1.98), "mat": m_deck},
		{"sz": Vector3(0.08, 0.08, 0.08), "pos": Vector3(1.10, 1.18, 1.98), "mat": m_deck},
		# Status panel by the inner hatch
		{"sz": Vector3(0.30, 0.42, 0.05), "pos": Vector3(0.92, 1.42, 2.18), "mat": m_hatch},
		{"sz": Vector3(0.22, 0.035, 0.06), "pos": Vector3(0.92, 1.54, 2.18), "mat": m_guide},
	]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = spec["sz"]
		mi.mesh = bm; mi.material_override = spec["mat"]; mi.position = spec["pos"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		airlock_deck.add_child(mi)

	# Deck 2, shaft, and airlock chamber navigation lights (shadowless, non-overlapping ranges)
	for lspec in [
		{"pos": Vector3(0.0, 2.2, 0.45), "energy": 1.60, "range": 5.2, "col": Color(0.96, 0.92, 0.86)},
		{"pos": Vector3(AIRLOCK_X, 2.1, AIRLOCK_CYL_CENTER_Z), "energy": 1.45, "range": 3.2, "col": Color(0.94, 0.93, 0.90)},
	]:
		var dl := OmniLight3D.new()
		dl.position = lspec["pos"]
		dl.light_color = lspec["col"]
		dl.light_energy = lspec["energy"]
		dl.omni_range = lspec["range"]
		dl.shadow_enabled = false
		airlock_deck.add_child(dl)

	# Hatch Transit wall assemblies at starboard inner (z=2.30) and outer (z=4.00) airlock bulkheads
	_inner_hatch_asm = HATCH_WALL_SCENE.instantiate()
	_inner_hatch_asm.name = "AirlockInnerHatch"
	_inner_hatch_asm.position = Vector3(AIRLOCK_X, 0.0, AIRLOCK_INNER_Z)
	_inner_hatch_asm.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	airlock_deck.add_child(_inner_hatch_asm)
	_inner_hatch_ctrl = Node3D.new()
	_inner_hatch_ctrl.name = "Transit"
	_inner_hatch_ctrl.set_script(HATCH_TRANSIT_SCRIPT)
	_inner_hatch_ctrl.set("from_id", "airlock_deck")
	_inner_hatch_ctrl.set("to_id", "airlock")
	_inner_hatch_ctrl.set("destination_text", "AIRLOCK")
	_inner_hatch_ctrl.set("return_destination_text", "DECK 2 AIRLOCK")
	var inner_pts: Array[Vector3] = [Vector3(0.0, 0.0, 0.75), Vector3(0.0, -0.20, 0.0), Vector3(0.0, 0.0, -1.00)]
	_inner_hatch_ctrl.set("path_points", inner_pts)
	_inner_hatch_ctrl.set("glide_speed", 1.8)
	_inner_hatch_ctrl.set("hold_seconds", 2.0)
	_inner_hatch_ctrl.set("bidirectional", true)
	_inner_hatch_ctrl.set("zone_center", Vector3(0.0, 0.8, 0.0))
	_inner_hatch_ctrl.set("zone_size", Vector3(2.2, 2.2, 2.60))
	_inner_hatch_ctrl.set("interact_action", "")
	_inner_hatch_asm.add_child(_inner_hatch_ctrl)
	_connect_hatch_signals("airlock_inner", _inner_hatch_ctrl)
	_hide_meshes_recursive(_inner_hatch_asm)
	var ih := HLS_SHELL_KIT.make_rounded_rect_hatch(1.20, 1.88, 0.22, 0.12, m_hatch, m_rail)
	ih["root"].position = Vector3(0.0, 1.05, 0.0)
	_inner_hatch_asm.add_child(ih["root"])
	_inner_hatch_pivot = ih["door_pivot"]
	_part5_gross_added += int(ih["tris"])
	_mount_door_plate("inner_hatch", _inner_hatch_pivot, "INNER HATCH", "CLOSED", Vector3(0.60, 0.35, 0.0), 0.050, true)

	_outer_hatch_asm = HATCH_WALL_SCENE.instantiate()
	_outer_hatch_asm.name = "AirlockOuterHatch"
	_outer_hatch_asm.position = Vector3(AIRLOCK_X, 0.0, AIRLOCK_OUTER_Z)
	_outer_hatch_asm.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	airlock_deck.add_child(_outer_hatch_asm)
	_outer_hatch_ctrl = Node3D.new()
	_outer_hatch_ctrl.name = "Transit"
	_outer_hatch_ctrl.set_script(HATCH_TRANSIT_SCRIPT)
	_outer_hatch_ctrl.set("from_id", "airlock")
	_outer_hatch_ctrl.set("to_id", "elevator_deck")
	_outer_hatch_ctrl.set("destination_text", "ELEVATOR DECK")
	_outer_hatch_ctrl.set("return_destination_text", "AIRLOCK")
	var outer_pts: Array[Vector3] = [Vector3(0.0, 0.0, 0.87), Vector3(0.0, -0.20, 0.0), Vector3(0.0, 0.0, -0.75)]
	_outer_hatch_ctrl.set("path_points", outer_pts)
	_outer_hatch_ctrl.set("glide_speed", 1.2)
	_outer_hatch_ctrl.set("hold_seconds", 0.0)
	_outer_hatch_ctrl.set("bidirectional", true)
	_outer_hatch_ctrl.set("zone_center", Vector3(0.0, 0.8, 0.0))
	_outer_hatch_ctrl.set("zone_size", Vector3(2.2, 2.2, 2.60))
	_outer_hatch_ctrl.set("interact_action", "")
	_outer_hatch_asm.add_child(_outer_hatch_ctrl)
	_connect_hatch_signals("airlock_outer", _outer_hatch_ctrl)
	_hide_meshes_recursive(_outer_hatch_asm)
	var oh := HLS_SHELL_KIT.make_rounded_rect_hatch(1.20, 1.88, 0.22, 0.12, m_hatch, m_rail)
	oh["root"].position = Vector3(0.0, 1.05, 0.0)
	_outer_hatch_asm.add_child(oh["root"])
	_outer_hatch_pivot = oh["door_pivot"]
	_part5_gross_added += int(oh["tris"])
	_mount_door_plate("outer_hatch", _outer_hatch_pivot, "OUTER HATCH", "CLOSED", Vector3(0.60, 0.35, 0.0), 0.050, true)

	# In-world screens (monochrome VisorKit glass SubViewports, click for fullscreen)
	_add_terminal_bezel(airlock_deck, "CabinBayDeckMonitor", "processor", Vector3(-1.20, 1.38, 2.22), Vector2(0.76, 0.38), 180.0)
	_add_terminal_bezel(airlock_deck, "AirlockChamberConsole", "airlock", Vector3(-1.16, 1.35, 3.12), Vector2(0.72, 0.36), 68.0)

	_build_deck2_hopper_and_processor(airlock_deck)

	# --- Deck 1 (Cabin Deck, y = 38.0 m) + Transfer Shaft (y = 35.0..38.0 m) ---
	var cabin_deck := Node3D.new()
	cabin_deck.name = "HlsCabinDeck"
	cabin_deck.position = Vector3(0.0, DECK1_Y, 0.0)
	_ship_root.add_child(cabin_deck)

	# Part 5.1: Round Deck 1 disc (r=4.22m at y=38 with shaft opening cut) + curved hull-arc walls + round ceiling
	_part5_gross_removed += 9 * 12 # removed 9 rectangular floor/wall/ceiling BoxMeshes
	var d1_disc := HLS_SHELL_KIT.make_round_disc_with_hole(DECK_DISC_RADIUS, 0.14, 36, SHAFT_X_HALF, SHAFT_Z_MIN, SHAFT_Z_MAX, m_deck)
	d1_disc["mesh"].name = "Deck1RoundDisc"
	cabin_deck.add_child(d1_disc["mesh"])
	_part5_gross_added += int(d1_disc["tris"])

	var d1_wall := HLS_SHELL_KIT.make_arc_wall(DECK_DISC_RADIUS, 2.40, 0.14, 0.0, 360.0, 36, m_wall)
	d1_wall["mesh"].name = "Deck1HullArcWall"
	cabin_deck.add_child(d1_wall["mesh"])
	_part5_gross_added += int(d1_wall["tris"])

	var d1_ceil := HLS_SHELL_KIT.make_round_disc_with_hole(DECK_DISC_RADIUS, 0.14, 36, 0.56, 0.54, 1.66, m_wall)
	d1_ceil["mesh"].name = "Deck1RoundCeiling"
	d1_ceil["mesh"].position = Vector3(0.0, 2.40, 0.0)
	cabin_deck.add_child(d1_ceil["mesh"])
	_part5_gross_added += int(d1_ceil["tris"])

	# Matching rounded-corner ceiling hatch collar on Deck 1 ceiling (y=40.40, z=1.10)
	var d1_top_flange := HLS_SHELL_KIT.make_rounded_rect_hatch(1.08, 1.08, 0.20, 0.08, m_hatch, m_rail)
	d1_top_flange["root"].rotation_degrees = Vector3(90.0, 0.0, 0.0)
	d1_top_flange["root"].position = Vector3(0.0, 2.38, 1.10)
	(d1_top_flange["door_pivot"] as Node).queue_free()
	cabin_deck.add_child(d1_top_flange["root"])

	for cspec in [
		# Overhead warm-white light strip directly over the floor hatch
		{"sz": Vector3(1.10, 0.04, 0.16), "pos": Vector3(0.0, 2.31, 1.50), "mat": m_guide},
		# Port crew bunks (2 tiers, along port hull curve) with restraints, grab rails & berth lights
		{"sz": Vector3(0.74, 0.08, 1.75), "pos": Vector3(-2.65, 0.48, 0.35), "mat": m_deck},
		{"sz": Vector3(0.74, 0.08, 1.75), "pos": Vector3(-2.65, 1.38, 0.35), "mat": m_deck},
		{"sz": Vector3(0.68, 0.10, 1.68), "pos": Vector3(-2.65, 0.57, 0.35), "mat": m_wall},
		{"sz": Vector3(0.68, 0.10, 1.68), "pos": Vector3(-2.65, 1.47, 0.35), "mat": m_wall},
		{"sz": Vector3(0.05, 1.85, 0.05), "pos": Vector3(-2.29, 0.925, -0.48), "mat": m_rail},
		{"sz": Vector3(0.05, 1.85, 0.05), "pos": Vector3(-2.29, 0.925, 1.18), "mat": m_rail},
		# Bunk headboard/footboard bulkheads + restraint straps + edge grab rails
		{"sz": Vector3(0.72, 1.72, 0.05), "pos": Vector3(-2.65, 0.96, -0.52), "mat": m_hatch},
		{"sz": Vector3(0.72, 1.72, 0.05), "pos": Vector3(-2.65, 0.96, 1.22), "mat": m_hatch},
		{"sz": Vector3(0.66, 0.03, 0.10), "pos": Vector3(-2.65, 0.635, -0.05), "mat": m_hatch},
		{"sz": Vector3(0.66, 0.03, 0.10), "pos": Vector3(-2.65, 0.635, 0.72), "mat": m_hatch},
		{"sz": Vector3(0.66, 0.03, 0.10), "pos": Vector3(-2.65, 1.535, -0.05), "mat": m_hatch},
		{"sz": Vector3(0.66, 0.03, 0.10), "pos": Vector3(-2.65, 1.535, 0.72), "mat": m_hatch},
		{"sz": Vector3(0.032, 0.032, 1.58), "pos": Vector3(-2.27, 0.66, 0.35), "mat": m_rail},
		{"sz": Vector3(0.032, 0.032, 1.58), "pos": Vector3(-2.27, 1.56, 0.35), "mat": m_rail},
		# Recessed warm-white reading light strips per berth
		{"sz": Vector3(0.06, 0.04, 0.34), "pos": Vector3(-2.96, 0.92, -0.20), "mat": m_guide},
		{"sz": Vector3(0.06, 0.04, 0.34), "pos": Vector3(-2.96, 1.82, -0.20), "mat": m_guide},
		# Personal crew lockers adjacent to port berths (2 tiers, matching float-deck finish)
		{"sz": Vector3(0.42, 0.76, 0.72), "pos": Vector3(-2.72, 0.42, -1.08), "mat": m_wall},
		{"sz": Vector3(0.42, 0.76, 0.72), "pos": Vector3(-2.72, 1.24, -1.08), "mat": m_wall},
		{"sz": Vector3(0.03, 0.025, 0.68), "pos": Vector3(-2.50, 0.78, -1.08), "mat": m_hatch},
		{"sz": Vector3(0.03, 0.025, 0.68), "pos": Vector3(-2.50, 1.60, -1.08), "mat": m_hatch},
		{"sz": Vector3(0.04, 0.03, 0.18), "pos": Vector3(-2.49, 0.46, -1.08), "mat": m_rail},
		{"sz": Vector3(0.04, 0.03, 0.18), "pos": Vector3(-2.49, 1.28, -1.08), "mat": m_rail},
		# Starboard desk / workstation console (along starboard hull curve)
		{"sz": Vector3(0.56, 0.06, 1.35), "pos": Vector3(2.74, 0.78, 0.25), "mat": m_deck},
		{"sz": Vector3(0.42, 0.26, 0.52), "pos": Vector3(2.76, 0.94, 0.25), "mat": m_hatch},
		{"sz": Vector3(0.06, 0.78, 0.06), "pos": Vector3(2.50, 0.39, -0.35), "mat": m_rail},
		{"sz": Vector3(0.06, 0.78, 0.06), "pos": Vector3(2.50, 0.39, 0.85), "mat": m_rail},
		# Shaft collar walls bridging y=37.48..38.0
		{"sz": Vector3(1.16, 0.52, 0.08), "pos": Vector3(0.0, -0.26, 0.85), "mat": m_hatch},
		{"sz": Vector3(1.16, 0.52, 0.08), "pos": Vector3(0.0, -0.26, 2.15), "mat": m_hatch},
		{"sz": Vector3(0.08, 0.52, 1.30), "pos": Vector3(-0.58, -0.26, 1.50), "mat": m_hatch},
		{"sz": Vector3(0.08, 0.52, 1.30), "pos": Vector3(0.58, -0.26, 1.50), "mat": m_hatch},
	]:
		var cmi := MeshInstance3D.new()
		var cbm := BoxMesh.new(); cbm.size = cspec["sz"]
		cmi.mesh = cbm; cmi.material_override = cspec["mat"]; cmi.position = cspec["pos"]
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cabin_deck.add_child(cmi)

	# Hatch light + individual warm-white berth lights on Deck 1
	var hatch_light := OmniLight3D.new()
	hatch_light.position = Vector3(0.0, 2.10, 1.50)
	hatch_light.light_color = Color(0.96, 0.92, 0.86)
	hatch_light.light_energy = 1.45
	hatch_light.omni_range = 5.5
	hatch_light.shadow_enabled = false
	cabin_deck.add_child(hatch_light)
	for by in [0.90, 1.80]:
		var bl := OmniLight3D.new()
		bl.position = Vector3(-2.62, by, -0.18)
		bl.light_color = Color(0.96, 0.92, 0.86)
		bl.light_energy = 0.45
		bl.omni_range = 1.8
		bl.shadow_enabled = false
		cabin_deck.add_child(bl)

	# Hatch Transit floor assembly on Deck 1 -> Deck 2
	_floor_hatch_asm = HATCH_FLOOR_SCENE.instantiate()
	_floor_hatch_asm.name = "FloorHatch"
	_floor_hatch_asm.position = Vector3(0.0, 0.0, 1.50)
	cabin_deck.add_child(_floor_hatch_asm)
	_floor_hatch_ctrl = Node3D.new()
	_floor_hatch_ctrl.name = "Transit"
	_floor_hatch_ctrl.set_script(HATCH_TRANSIT_SCRIPT)
	_floor_hatch_ctrl.set("from_id", "cabin_deck")
	_floor_hatch_ctrl.set("to_id", "airlock_deck")
	_floor_hatch_ctrl.set("destination_text", "DECK 2 AIRLOCK")
	_floor_hatch_ctrl.set("return_destination_text", "DECK 1 BERTHS")
	var floor_pts: Array[Vector3] = [
		Vector3(0.0, 0.0, -0.85),
		Vector3(0.0, 0.08, 0.0),
		Vector3(0.0, -3.0, 0.0),
		Vector3(0.0, -3.0, 0.75),
	]
	_floor_hatch_ctrl.set("path_points", floor_pts)
	_floor_hatch_ctrl.set("glide_speed", 2.2)
	_floor_hatch_ctrl.set("hold_seconds", 0.0)
	_floor_hatch_ctrl.set("bidirectional", true)
	_floor_hatch_ctrl.set("zone_center", Vector3(0.0, -1.3, -0.60))
	_floor_hatch_ctrl.set("zone_size", Vector3(3.0, 4.2, 3.6))
	_floor_hatch_ctrl.set("interact_action", "")
	_floor_hatch_asm.add_child(_floor_hatch_ctrl)
	_connect_hatch_signals("deck1_floor", _floor_hatch_ctrl)
	_hide_meshes_recursive(_floor_hatch_asm)
	var fh := HLS_SHELL_KIT.make_rounded_rect_hatch(1.08, 1.24, 0.20, 0.10, m_hatch, m_rail)
	fh["root"].rotation_degrees = Vector3(90.0, 0.0, 0.0)
	fh["root"].position = Vector3(0.0, 0.02, 0.0)
	_floor_hatch_asm.add_child(fh["root"])
	_floor_hatch_pivot = fh["door_pivot"]
	_part5_gross_added += int(fh["tris"])
	_mount_door_plate("deck1_floor", _floor_hatch_pivot, "DECK 2 AIRLOCK", "CLOSED", Vector3(0.54, 0.0, 0.0), 0.038, false, Vector3(180.0, 0.0, 0.0))
	# Matching rounded-corner rectangle flange on the Deck 2 ceiling face of the shaft (y=37.48)
	var fh_bot := HLS_SHELL_KIT.make_rounded_rect_hatch(1.08, 1.24, 0.20, 0.10, m_hatch, m_rail)
	fh_bot["root"].rotation_degrees = Vector3(90.0, 0.0, 0.0)
	fh_bot["root"].position = Vector3(0.0, -0.52, 0.0)
	(fh_bot["door_pivot"] as Node).queue_free()
	_floor_hatch_asm.add_child(fh_bot["root"])
	_part5_gross_added += int(fh_bot["tris"])

	# Ladder rungs inside the shaft (y = 35.4..37.9, aft shaft wall z = 0.94)
	var shaft_ladder := Node3D.new()
	shaft_ladder.name = "HlsShaftLadder"
	_ship_root.add_child(shaft_ladder)
	for rx in [-0.24, 0.24]:
		var srail := MeshInstance3D.new()
		var srm := CylinderMesh.new(); srm.top_radius = 0.02; srm.bottom_radius = 0.02; srm.height = 3.1
		srm.radial_segments = 6; srm.rings = 1
		srail.mesh = srm; srail.material_override = m_rail
		srail.position = Vector3(rx, ELEVATOR_TOP_Y + 1.55, 0.96)
		srail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft_ladder.add_child(srail)
	for ry_i in range(7):
		var rung := MeshInstance3D.new()
		var rgm := CylinderMesh.new(); rgm.top_radius = 0.018; rgm.bottom_radius = 0.018; rgm.height = 0.48
		rgm.radial_segments = 6; rgm.rings = 1
		rung.mesh = rgm; rung.material_override = m_frame
		rung.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		rung.position = Vector3(0.0, ELEVATOR_TOP_Y + 0.40 + float(ry_i) * 0.42, 0.96)
		rung.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft_ladder.add_child(rung)

	_add_terminal_bezel(cabin_deck, "CabinDeckComputerPanel", "ship_status", Vector3(2.92, 1.38, 0.25), Vector2(0.76, 0.38), -90.0)

	# --- Top Floor: Float Cabin (y = 40.80 m) + Floor Hatch -> Deck 1 berths ---
	var float_hr := HandrailRegistry.new()
	float_hr.name = "FloatCabinHandrails"
	_ship_root.add_child(float_hr)
	_float_cabin = CabinBuilder.new()
	_float_cabin.name = "FloatCabin"
	_float_cabin.use_exterior_viewport_wall = true
	_float_cabin.shaft_collar_height = 0.42
	_float_cabin.floor_hatch_label_text = "DECK 1 BERTHS"
	_float_cabin.position = Vector3(0.0, FLOAT_CABIN_Y, 0.0)
	_ship_root.add_child(_float_cabin)
	_float_cabin.build(float_hr)
	_float_cabin.set_shader_y_offset(_ship_alt_m + FLOAT_CABIN_Y)
	_disable_shadows_all(_float_cabin)
	_float_hatch_pivot = _float_cabin.get_floor_hatch_pivot()
	_mount_door_plate("float_floor", _float_hatch_pivot, "DECK 1 BERTHS", "CLOSED", Vector3(0.54, 0.0, 0.0), 0.038, false, Vector3(180.0, 0.0, 0.0))

	_add_terminal_bezel(_ship_root, "FloatCabinConsole", "ship_status", Vector3(-2.25, FLOAT_CABIN_Y + 1.38, -1.55), Vector2(1.24, 0.62), 28.0)

	_float_hatch_asm = HATCH_FLOOR_SCENE.instantiate()
	_float_hatch_asm.name = "FloatFloorHatchTransit"
	_float_hatch_asm.position = Vector3(0.0, FLOAT_CABIN_Y, 1.10)
	_ship_root.add_child(_float_hatch_asm)
	_float_hatch_ctrl = Node3D.new()
	_float_hatch_ctrl.name = "Transit"
	_float_hatch_ctrl.set_script(HATCH_TRANSIT_SCRIPT)
	_float_hatch_ctrl.set("from_id", "float_cabin")
	_float_hatch_ctrl.set("to_id", "cabin_deck")
	_float_hatch_ctrl.set("destination_text", "DECK 1 BERTHS")
	_float_hatch_ctrl.set("return_destination_text", "FLOAT CABIN")
	var float_pts: Array[Vector3] = [
		Vector3(0.0, 0.0, -0.85),
		Vector3(0.0, 0.08, 0.0),
		Vector3(0.0, -2.80, 0.0),
		Vector3(0.0, -2.80, -0.75),
	]
	_float_hatch_ctrl.set("path_points", float_pts)
	_float_hatch_ctrl.set("glide_speed", 2.2)
	_float_hatch_ctrl.set("hold_seconds", 0.0)
	_float_hatch_ctrl.set("bidirectional", true)
	_float_hatch_ctrl.set("zone_center", Vector3(0.0, -0.5, -0.55))
	_float_hatch_ctrl.set("zone_size", Vector3(3.2, 5.8, 3.6))
	_float_hatch_ctrl.set("interact_action", "")
	_float_hatch_asm.add_child(_float_hatch_ctrl)
	_connect_hatch_signals("float_floor", _float_hatch_ctrl)
	_hide_meshes_recursive(_float_hatch_asm)

	# Freight Path Structure Only: Unloading Hopper on starboard airlock deck (clear of walk lane)
	var hopper := Node3D.new()
	hopper.name = "FreightHopper"
	hopper.position = Vector3(2.10, 0.0, 2.05)
	airlock_deck.add_child(hopper)
	var hopper_cone := MeshInstance3D.new()
	var hcm := CylinderMesh.new()
	hcm.top_radius = 0.34; hcm.bottom_radius = 0.14; hcm.height = 0.62
	hcm.radial_segments = 8; hcm.rings = 1
	hopper_cone.mesh = hcm; hopper_cone.material_override = m_freight
	hopper_cone.position = Vector3(0.0, 0.72, 0.0)
	hopper_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hopper.add_child(hopper_cone)
	for lx in [-0.18, 0.18]:
		for lz in [-0.18, 0.18]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new(); lm.size = Vector3(0.05, 0.44, 0.05)
			leg.mesh = lm; leg.material_override = m_deck
			leg.position = Vector3(lx, 0.22, lz)
			leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hopper.add_child(leg)

	# Bottom Surface Call Pedestal (at z=7.40, x=-1.35)
	_bot_call_world = Vector3(BOT_CALL_POS.x, sample_terrain_y(BOT_CALL_POS.x, BOT_CALL_POS.z), BOT_CALL_POS.z)
	var bot_ped := Node3D.new()
	bot_ped.name = "ElevatorBottomCallPedestal"
	bot_ped.position = _bot_call_world
	add_child(bot_ped)
	for bspec in [
		{"sz": Vector3(0.14, 1.15, 0.14), "pos": Vector3(0.0, 0.575, 0.0), "mat": m_deck},
		{"sz": Vector3(0.24, 0.18, 0.22), "pos": Vector3(0.0, 1.18, 0.0), "mat": m_hatch},
		{"sz": Vector3(0.12, 0.08, 0.12), "pos": Vector3(0.0, 1.28, 0.02), "mat": _bot_call_btn_mat},
	]:
		var bmi := MeshInstance3D.new()
		var bbm := BoxMesh.new(); bbm.size = bspec["sz"]
		bmi.mesh = bbm; bmi.material_override = bspec["mat"]; bmi.position = bspec["pos"]
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bot_ped.add_child(bmi)

	_elevator_group = Node3D.new()
	_elevator_group.name = "HlsElevatorPlatform"
	_elevator_group.position = Vector3(0.0, ELEVATOR_TOP_Y, ELEVATOR_Z)
	add_child(_elevator_group)

	# Platform floor (2.4 m x 1.8 m)
	var floor_m := MeshInstance3D.new()
	var fb := BoxMesh.new(); fb.size = Vector3(2.4, 0.12, 1.8)
	floor_m.mesh = fb; floor_m.material_override = m_deck
	floor_m.position = Vector3(0.0, -0.06, 0.0)
	floor_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_elevator_group.add_child(floor_m)
	_build_freight_stack()

	# Freight Path Structure Only: Regolith Load Slot frame on starboard side of elevator platform
	var load_slot := Node3D.new()
	load_slot.name = "FreightLoadSlot"
	load_slot.position = Vector3(0.68, 0.02, 0.0)
	_elevator_group.add_child(load_slot)
	for fspec in [
		{"sz": Vector3(0.64, 0.03, 0.05), "pos": Vector3(0.0, 0.0, -0.34)},
		{"sz": Vector3(0.64, 0.03, 0.05), "pos": Vector3(0.0, 0.0, 0.34)},
		{"sz": Vector3(0.05, 0.03, 0.72), "pos": Vector3(0.32, 0.0, 0.0)},
	]:
		var fmi := MeshInstance3D.new()
		var fbm := BoxMesh.new(); fbm.size = fspec["sz"]
		fmi.mesh = fbm; fmi.material_override = m_freight; fmi.position = fspec["pos"]
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		load_slot.add_child(fmi)

	# Side handrails along X = +/-1.12 m, leaving BOTH -Z (airlock) and +Z (surface) wide open (1.4 m central gap)!
	for px in [-1.12, 1.12]:
		for pz in [-0.82, 0.82]:
			var post := MeshInstance3D.new()
			var pm := CylinderMesh.new(); pm.top_radius = 0.025; pm.bottom_radius = 0.025; pm.height = 1.05
			post.mesh = pm; post.material_override = m_rail
			post.position = Vector3(px, 0.52, pz)
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_elevator_group.add_child(post)
		var side_bar := MeshInstance3D.new()
		var sbm := CylinderMesh.new(); sbm.top_radius = 0.022; sbm.bottom_radius = 0.022; sbm.height = 1.66
		side_bar.mesh = sbm; side_bar.material_override = m_rail
		side_bar.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		side_bar.position = Vector3(px, 1.02, 0.0)
		side_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_elevator_group.add_child(side_bar)

	# Short corner return stub rails framing the 1.4 m central walk-through gap at both ends
	for pz in [-0.82, 0.82]:
		for sx in [-0.91, 0.91]:
			var stub := MeshInstance3D.new()
			var stm := CylinderMesh.new(); stm.top_radius = 0.020; stm.bottom_radius = 0.020; stm.height = 0.42
			stub.mesh = stm; stub.material_override = m_rail
			stub.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			stub.position = Vector3(sx, 1.02, pz)
			stub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_elevator_group.add_child(stub)

	_add_terminal_bezel(_elevator_group, "ElevatorControlPanel", "elevator", Vector3(-0.98, 1.18, 0.15), Vector2(0.72, 0.36), 68.0)


func _build_rover_and_crew() -> void:
	var rover_scene := preload(ROVER_SCENE_PATH)
	_rover = rover_scene.instantiate() as LTVRover
	_rover.name = "LTVRover_Rim"
	rover_pos = Vector3(-22.0, sample_terrain_y(-22.0, -28.0), -28.0)
	_rover.position = rover_pos
	_rover.rotation = Vector3(0.0, rover_yaw, 0.0)
	add_child(_rover)
	_rover.set_headlights(false)

	# Companion astronaut (crew_v3) rides elevator alongside player, walks EVA, takes SeatPassenger in rover
	var astro_scene := preload(CREW_SCENE_PATH)
	_companion = astro_scene.instantiate() as Node3D
	_companion.name = "HlsCrewmate"
	_companion.set("initial_pose", "stand")
	add_child(_companion)
	_companion.call("set_accent", Color(0.24, 0.45, 0.74))
	_companion.call("set_pose", "stand")
	Beat4Orion._disable_crew_shadows(_companion)

	# Dormant fit-check driver figure (only visible during crew_fit_test verification)
	_fit_driver_dummy = astro_scene.instantiate() as Node3D
	_fit_driver_dummy.name = "FitCheckDriver"
	_fit_driver_dummy.set("initial_pose", "seated_hls")
	_fit_driver_dummy.set("visor_reflections", false)
	_fit_driver_dummy.visible = false
	_rover.add_child(_fit_driver_dummy)
	_fit_driver_dummy.call("set_accent", Color(0.82, 0.38, 0.22))
	_fit_driver_dummy.call("set_pose", "seated_hls")
	_fit_driver_dummy.position = (_rover.get_node("SeatDriver") as Node3D).position + ROVER_CREW_FIT_OFFSET
	Beat4Orion._disable_crew_shadows(_fit_driver_dummy)

	print("[ROVER] INTEGRATED tris=%d fit_offset=(%.2f,%.2f,%.2f)" % [
		ROVER_TRIS, ROVER_CREW_FIT_OFFSET.x, ROVER_CREW_FIT_OFFSET.y, ROVER_CREW_FIT_OFFSET.z
	])
	_build_rover_deck_canisters()
	_build_rover_tv()


func _build_rover_tv() -> void:
	if _rover == null or _rover_tv_vp != null:
		return
	_rover_tv_vp = SubViewport.new()
	_rover_tv_vp.name = "RoverTvViewport"
	_rover_tv_vp.size = Vector2i(640, 400)
	_rover_tv_vp.transparent_bg = false
	_rover_tv_vp.disable_3d = true
	_rover_tv_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_rover_tv_vp)
	_rover_tv_map = VisorMapPanel.new()
	_rover_tv_map.name = "RoverTvMap"
	_rover_tv_map.set_compact_mode(true, Vector2(640, 400))
	_rover_tv_vp.add_child(_rover_tv_map)
	_rover_tv_timer = 1.0
	_rover.set_display_texture(_rover_tv_vp.get_texture())


func _make_canister_mesh(can_name: String, band_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = can_name
	var m_can := StandardMaterial3D.new()
	m_can.albedo_color = Color(0.28, 0.34, 0.42); m_can.metallic = 0.7; m_can.roughness = 0.32
	var m_band := StandardMaterial3D.new()
	m_band.albedo_color = band_color; m_band.emission_enabled = true; m_band.emission = band_color; m_band.emission_energy_multiplier = 1.4
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 0.085; cm.bottom_radius = 0.085; cm.height = 0.28; cm.radial_segments = 12; cm.rings = 1
	body.mesh = cm; body.material_override = m_can; body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	var band := MeshInstance3D.new()
	var cbm := CylinderMesh.new(); cbm.top_radius = 0.088; cbm.bottom_radius = 0.088; cbm.height = 0.05; cbm.radial_segments = 12; cbm.rings = 1
	band.mesh = cbm; band.material_override = m_band; band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	band.set_meta("band_mat", m_band)
	root.set_meta("band_mat", m_band)
	root.add_child(band)
	return root


func _kind_color(kind: String) -> Color:
	if kind == "water":
		return Color(0.18, 0.56, 1.0)
	if kind == "propellant":
		return Color(0.98, 0.65, 0.14)
	return Color(0.22, 0.86, 1.0)


func _build_rover_deck_canisters() -> void:
	if not _rover:
		return
	var slots := [Vector3(-0.24, 0.74, -1.05), Vector3(0.24, 0.74, -1.05), Vector3(-0.24, 0.74, -1.32), Vector3(0.24, 0.74, -1.32)]
	for i in range(slots.size()):
		var c := _make_canister_mesh("RoverDeckCanister_%d" % i, _kind_color("regolith"))
		c.position = slots[i]
		c.visible = false
		_rover.add_child(c)
		_rover_deck_canisters.append(c)


func _build_freight_stack() -> void:
	if not _elevator_group:
		return
	_freight_stack_node = Node3D.new()
	_freight_stack_node.name = "ElevatorFreightStack"
	_freight_stack_node.position = Vector3(0.62, 0.16, -0.35)
	_freight_stack_node.visible = false
	_elevator_group.add_child(_freight_stack_node)
	var slots := [Vector3(-0.11, 0.0, -0.11), Vector3(0.11, 0.0, -0.11), Vector3(-0.11, 0.0, 0.11), Vector3(0.11, 0.0, 0.11)]
	for i in range(slots.size()):
		var c := _make_canister_mesh("FreightCan_%d" % i, _kind_color("regolith"))
		c.position = slots[i]
		_freight_stack_node.add_child(c)
		_freight_canisters.append(c)
	var strap := MeshInstance3D.new()
	var sb := BoxMesh.new(); sb.size = Vector3(0.42, 0.05, 0.42)
	var sm := StandardMaterial3D.new(); sm.albedo_color = Color(0.95, 0.72, 0.18)
	strap.mesh = sb; strap.material_override = sm; strap.position = Vector3(0.0, 0.06, 0.0)
	strap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_freight_stack_node.add_child(strap)


func _build_deck2_hopper_and_processor(airlock_deck: Node3D) -> void:
	var m_bin := StandardMaterial3D.new(); m_bin.albedo_color = Color(0.18, 0.22, 0.28); m_bin.metallic = 0.6; m_bin.roughness = 0.42
	var m_fill := StandardMaterial3D.new(); m_fill.albedo_color = Color(0.24, 0.78, 0.94); m_fill.emission_enabled = true; m_fill.emission = Color(0.14, 0.56, 0.76); m_fill.emission_energy_multiplier = 0.8

	_hopper_node = Node3D.new()
	_hopper_node.name = "Deck2Hopper"
	_hopper_node.position = Vector3(2.10, 0.0, 2.05)
	airlock_deck.add_child(_hopper_node)
	for bspec in [
		{"sz": Vector3(0.70, 0.06, 0.70), "pos": Vector3(0.0, 0.03, 0.0), "mat": m_bin},
		{"sz": Vector3(0.70, 0.80, 0.06), "pos": Vector3(0.0, 0.40, 0.32), "mat": m_bin},
		{"sz": Vector3(0.70, 0.80, 0.06), "pos": Vector3(0.0, 0.40, -0.32), "mat": m_bin},
		{"sz": Vector3(0.06, 0.80, 0.64), "pos": Vector3(0.32, 0.40, 0.0), "mat": m_bin},
		{"sz": Vector3(0.06, 0.80, 0.64), "pos": Vector3(-0.32, 0.40, 0.0), "mat": m_bin},
	]:
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = bspec["sz"]
		mi.mesh = bm; mi.material_override = bspec["mat"]; mi.position = bspec["pos"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hopper_node.add_child(mi)
	_hopper_fill_mesh = MeshInstance3D.new()
	var fm := BoxMesh.new(); fm.size = Vector3(0.56, 0.68, 0.56)
	_hopper_fill_mesh.mesh = fm; _hopper_fill_mesh.material_override = m_fill
	_hopper_fill_mesh.position = Vector3(0.0, 0.06, 0.0)
	_hopper_fill_mesh.scale = Vector3(1.0, 0.01, 1.0)
	_hopper_fill_mesh.visible = false
	_hopper_fill_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hopper_node.add_child(_hopper_fill_mesh)

	# ISRU Processor beside hopper on Deck 2
	_processor_node = Node3D.new()
	_processor_node.name = "Deck2Processor"
	_processor_node.position = Vector3(2.10, 0.0, 0.90)
	airlock_deck.add_child(_processor_node)
	var pbody := MeshInstance3D.new(); var pbm := BoxMesh.new(); pbm.size = Vector3(0.68, 1.45, 0.85)
	pbody.mesh = pbm; pbody.material_override = m_bin; pbody.position = Vector3(0.0, 0.725, 0.0)
	pbody.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_processor_node.add_child(pbody)
	var throat := MeshInstance3D.new(); var tm := BoxMesh.new(); tm.size = Vector3(0.28, 0.24, 0.55)
	throat.mesh = tm; throat.material_override = m_bin; throat.position = Vector3(0.0, 0.65, 0.62)
	throat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_processor_node.add_child(throat)
	_spawn_glb_prop(airlock_deck, "res://assets/props/supply_crates.glb", Vector3(-2.35, 0.0, 0.35), 25.0, Vector3(0.45, 0.45, 0.45), 1)

	_proc_run_light_mat = StandardMaterial3D.new()
	_proc_run_light_mat.albedo_color = Color(0.18, 0.24, 0.28); _proc_run_light_mat.emission_enabled = true; _proc_run_light_mat.emission = Color(0.12, 0.20, 0.26)
	var rlight := MeshInstance3D.new(); var rlm := BoxMesh.new(); rlm.size = Vector3(0.06, 0.14, 0.50)
	rlight.mesh = rlm; rlight.material_override = _proc_run_light_mat; rlight.position = Vector3(-0.35, 1.30, 0.0)
	rlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_processor_node.add_child(rlight)

	var m_bg := StandardMaterial3D.new(); m_bg.albedo_color = Color(0.04, 0.06, 0.09)
	var gauge_specs := [
		{"z": 0.22, "col": Color(0.18, 0.56, 1.0)},
		{"z": 0.0, "col": Color(0.22, 0.90, 0.96)},
		{"z": -0.22, "col": Color(0.98, 0.65, 0.14)},
	]
	for gi in range(3):
		var bg := MeshInstance3D.new(); var bgm := BoxMesh.new(); bgm.size = Vector3(0.03, 0.72, 0.12)
		bg.mesh = bgm; bg.material_override = m_bg; bg.position = Vector3(-0.35, 0.76, float(gauge_specs[gi]["z"]))
		bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_processor_node.add_child(bg)
		var bar := MeshInstance3D.new(); var barm := BoxMesh.new(); barm.size = Vector3(0.04, 0.68, 0.08)
		var m_bar := StandardMaterial3D.new(); m_bar.albedo_color = gauge_specs[gi]["col"]; m_bar.emission_enabled = true; m_bar.emission = gauge_specs[gi]["col"]; m_bar.emission_energy_multiplier = 1.2
		bar.mesh = barm; bar.material_override = m_bar; bar.position = Vector3(-0.36, 0.42, float(gauge_specs[gi]["z"]))
		bar.scale = Vector3(1.0, 0.02, 1.0)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_processor_node.add_child(bar)
		if gi == 0: _proc_gauge_water = bar
		elif gi == 1: _proc_gauge_o2 = bar
		else: _proc_gauge_h2 = bar


func _cargo_hatch_world_pos() -> Vector3:
	if _hls_cargo:
		return _hls_cargo.to_global(Vector3(0.0, 1.5, 4.4))
	return Vector3(-35.0, 1.5, -190.6)


func _board_starship(ship: Node3D) -> void:
	_boarded_ship = ship if ship != null else _hls_main
	_cancel_click_move("board_starship")
	_carry.cancel("board_starship")
	mode = Mode.WALKING
	elev_dir = 0
	elev_y = ELEVATOR_TOP_Y
	_on_airlock_deck = true
	_player_deck = 2
	_is_belted = false
	_inner_door_open = true
	_outer_door_open = false
	player_pos = Vector3(AIRLOCK_X, ELEVATOR_TOP_Y, AIRLOCK_OUTER_Z - 0.60)
	player_vel = Vector3.ZERO
	_refresh_door_plates()
	_register_interact_points()
	_refresh_hud(true)
	print("[SHIP] BOARDED name=%s" % (_boarded_ship.name if _boarded_ship else "LandedHLS_Main"))


func _refresh_loop_visuals() -> void:
	for i in range(_rover_deck_canisters.size()):
		var c := _rover_deck_canisters[i]
		if i < _loop.rover_cargo.size():
			c.visible = true
			var bmat := c.get_meta("band_mat", null) as StandardMaterial3D
			if bmat:
				var col := _kind_color(str(_loop.rover_cargo[i]["kind"]))
				bmat.albedo_color = col; bmat.emission = col
		else:
			c.visible = false
	if _freight_stack_node:
		_freight_stack_node.visible = not _loop.freight_cargo.is_empty()
		for i in range(_freight_canisters.size()):
			_freight_canisters[i].visible = (i < _loop.freight_cargo.size())
	if _hopper_fill_mesh:
		var hf := clampf(_loop.stockpile_kg / 200.0, 0.0, 1.0)
		_hopper_fill_mesh.visible = (_loop.stockpile_kg > 0.05)
		_hopper_fill_mesh.scale = Vector3(1.0, maxf(0.03, hf), 1.0)
		_hopper_fill_mesh.position.y = 0.06 + (0.68 * maxf(0.03, hf)) * 0.5
	if _proc_gauge_water:
		var wf := clampf(_loop.tank_water_L / LoopState.TANK_WATER_CAP_L, 0.02, 1.0)
		_proc_gauge_water.scale = Vector3(1.0, wf, 1.0)
		_proc_gauge_water.position.y = 0.42 + 0.68 * wf * 0.5
	if _proc_gauge_o2:
		var of := clampf(_loop.tank_o2_kg / LoopState.TANK_O2_CAP_KG, 0.02, 1.0)
		_proc_gauge_o2.scale = Vector3(1.0, of, 1.0)
		_proc_gauge_o2.position.y = 0.42 + 0.68 * of * 0.5
	if _proc_gauge_h2:
		var h2f := clampf(_loop.tank_h2_kg / LoopState.TANK_H2_CAP_KG, 0.02, 1.0)
		_proc_gauge_h2.scale = Vector3(1.0, h2f, 1.0)
		_proc_gauge_h2.position.y = 0.42 + 0.68 * h2f * 0.5
	_refresh_door_plates()


func _build_player_rig() -> void:
	_head_rig = Node3D.new()
	_head_rig.name = "EvaHeadRig"
	add_child(_head_rig)

	_robot = OPTIMUS_PLAYER_SCRIPT.new()
	_robot.name = "SurfaceOptimusPlayer"
	add_child(_robot)
	_robot.set_first_person(true)

	_player_proxy = HATCH_PLAYER_PROXY_SCRIPT.new()
	_player_proxy.name = "HatchPlayerProxy"
	_player_proxy.setup(self)
	add_child(_player_proxy)
	_player_proxy.global_position = player_pos

	_headlamp = SpotLight3D.new()
	_headlamp.name = "UnitHeadlamp"
	_headlamp.light_color = Color(0.94, 0.97, 1.0)
	_headlamp.light_energy = 4.5
	_headlamp.spot_range = 52.0
	_headlamp.spot_angle = 36.0
	_headlamp.shadow_enabled = false
	_headlamp.visible = false
	_head_rig.add_child(_headlamp)

	# Frost visor overlay (appears when O2 hits 0% — no death state)
	var fq := QuadMesh.new()
	fq.size = Vector2(1.4, 1.0)
	var fsh := Shader.new()
	fsh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, shadows_disabled;
uniform float frost_amt = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = smoothstep(0.42, 1.05, length(p));
	ALBEDO = vec3(0.78, 0.88, 0.98);
	ALPHA = clamp(edge * frost_amt * 0.72, 0.0, 0.78);
}
"""
	_frost_mat = ShaderMaterial.new()
	_frost_mat.shader = fsh
	_frost_mat.set_shader_parameter("frost_amt", 0.0)
	_frost_quad = MeshInstance3D.new()
	_frost_quad.name = "VisorFrost"
	_frost_quad.mesh = fq
	_frost_quad.material_override = _frost_mat
	_frost_quad.position = Vector3(0.0, 0.0, -0.45)
	_frost_quad.visible = false
	_head_rig.add_child(_frost_quad)
	_visor_sheen = preload("res://scripts/visor_sheen.gd").attach(_head_rig, 1)

	# Visor-space wake-up overlay (black screen + fast terminal boot + pinned top-left directive)
	var bq := QuadMesh.new()
	bq.size = Vector2(1.40, 1.40)
	_wake_black_mat = StandardMaterial3D.new()
	_wake_black_mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	_wake_black_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wake_black_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wake_black_mat.no_depth_test = true
	_wake_black_mat.render_priority = 45
	_wake_black_quad = MeshInstance3D.new()
	_wake_black_quad.name = "WakeBlackQuad"
	_wake_black_quad.mesh = bq
	_wake_black_quad.material_override = _wake_black_mat
	_wake_black_quad.position = Vector3(0.0, 0.0, -0.25)
	_wake_black_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wake_black_quad.visible = false
	_head_rig.add_child(_wake_black_quad)

	_wake_text_lbl = Label3D.new()
	_wake_text_lbl.name = "WakeBootText"
	_wake_text_lbl.double_sided = false
	_wake_text_lbl.pixel_size = 0.00050
	_wake_text_lbl.font_size = 18
	_wake_text_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_wake_text_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_wake_text_lbl.modulate = Color(0.62, 0.96, 1.0, 0.98)
	_wake_text_lbl.outline_modulate = Color(0.01, 0.03, 0.06, 0.95)
	_wake_text_lbl.outline_size = 5
	_wake_text_lbl.no_depth_test = true
	_wake_text_lbl.render_priority = 50
	_wake_text_lbl.position = Vector3(-0.21, 0.22, -0.78)
	_wake_text_lbl.visible = false
	_head_rig.add_child(_wake_text_lbl)

	# VisorKit HUD (1600x900 SubViewport mounted on head rig)
	panel = VisorHudPanel.new()
	panel.name = "UnitHudPanel"
	_head_rig.add_child(panel)
	panel.build()
	panel.position = Vector3(0.0, 0.0, -0.94)
	_set_layer_recursive(panel, 8)
	_visor_state = panel.state
	_visor_state.action_requested.connect(_on_hud_button)

	# Extraction regolith canister (carried via SharedCarry in unit's lower-right rig)
	_carry_canister = Node3D.new()
	_carry_canister.name = "RegolithCanister"
	_carry_canister.position = Vector3(0.28, -0.34, -0.58)
	_carry_canister.rotation_degrees = Vector3(12.0, -18.0, 6.0)
	_carry_canister.visible = false
	_head_rig.add_child(_carry_canister)
	var m_can := StandardMaterial3D.new()
	m_can.albedo_color = Color(0.28, 0.34, 0.42); m_can.metallic = 0.7; m_can.roughness = 0.32
	var m_ice_band := StandardMaterial3D.new()
	m_ice_band.albedo_color = Color(0.22, 0.86, 1.0); m_ice_band.emission_enabled = true; m_ice_band.emission = Color(0.18, 0.78, 0.96); m_ice_band.emission_energy_multiplier = 1.4
	var can_body := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 0.085; cm.bottom_radius = 0.085; cm.height = 0.28; cm.radial_segments = 12; cm.rings = 1
	can_body.mesh = cm; can_body.material_override = m_can; can_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_carry_canister.add_child(can_body)
	var can_band := MeshInstance3D.new()
	var cbm := CylinderMesh.new(); cbm.top_radius = 0.088; cbm.bottom_radius = 0.088; cbm.height = 0.05; cbm.radial_segments = 12; cbm.rings = 1
	can_band.mesh = cbm; can_band.material_override = m_ice_band; can_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_carry_band_mat = m_ice_band
	_carry_canister.add_child(can_band)

	# In-place scoop/drill rig used during the real-time extraction beat
	_scoop_rig = Node3D.new()
	_scoop_rig.name = "ExtractionScoopRig"
	_scoop_rig.visible = false
	add_child(_scoop_rig)
	var drill := MeshInstance3D.new()
	var dm := CylinderMesh.new(); dm.top_radius = 0.045; dm.bottom_radius = 0.015; dm.height = 0.72; dm.radial_segments = 8; dm.rings = 1
	drill.mesh = dm; drill.material_override = m_can; drill.position = Vector3(0.0, 0.36, 0.0); drill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scoop_rig.add_child(drill)

	extra_monitors = []


func _build_eva_stops_and_routes() -> void:
	_stops.clear()
	var m_acc := StandardMaterial3D.new()
	m_acc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_acc.albedo_color = Color(0.306, 0.537, 0.769, 0.88)
	m_acc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var m_ice := StandardMaterial3D.new()
	m_ice.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_ice.albedo_color = Color(0.68, 0.90, 1.0)

	var defs := [
		# EVA-1: Near field
		{"id": "legs", "kind": "stop", "pos": Vector3(5.6, 0.0, 4.8), "title": "INSPECT LANDING LEG", "line": "Gear struts compressed 45 cm on the ridge. Pads seated cleanly."},
		{"id": "ring", "kind": "stop", "pos": Vector3(-7.2, 0.0, 2.0), "title": "INSPECT METHOX RING", "line": "Mid-body methox thrusters — three-pack clusters clear of regolith blast."},
		{"id": "dustline", "kind": "stop", "pos": Vector3(8.5, 0.0, -5.5), "title": "INSPECT DUST LINE", "line": "Radial ballistic streaks scoured outward from the ring plume. Lower hull shows fine fines."},
		{"id": "nf_sample_1", "kind": "sample", "pos": Vector3(11.0, 0.0, -14.0), "title": "REGOLITH SAMPLE A", "line": "Sample A bagged: highland anorthosite breccia from the rim crest."},
		{"id": "nf_sample_2", "kind": "sample", "pos": Vector3(-11.0, 0.0, -16.0), "title": "REGOLITH SAMPLE B", "line": "Sample B bagged: fine lunar glass and impact ejecta."},
		{"id": "flag", "kind": "flag", "pos": Vector3(12.0, 0.0, -26.0), "title": "PLACE FLAG & PLAQUE", "line": "Shackleton Rim pole marker set. Earth sits right above the ridge."},
		# EVA-3: Shadow run (east into permanent shadow)
		{"id": "ice_sample", "kind": "ice", "pos": Vector3(268.0, 0.0, 18.0), "title": "COLLECT VOLATILES ICE SAMPLE", "line": "Water-ice bearing regolith sealed in cryo tube. Heading back up the ridge."},
		# EVA-2: Rover traverse (lit rim toward Cargo HLS)
		{"id": "eva2_comms", "kind": "traverse", "pos": Vector3(-25.0, 0.0, -75.0), "title": "EVA-2 COMMS STOP", "line": "Direct-to-Earth line of sight verified. S-band link solid."},
		{"id": "eva2_geology", "kind": "traverse", "pos": Vector3(-30.0, 0.0, -125.0), "title": "EVA-2 GEOLOGY STOP", "line": "Rim outcrop logged. Heading north toward the Earth-view point."},
		{"id": "eva2_earth", "kind": "traverse", "pos": Vector3(-32.0, 0.0, -165.0), "title": "EVA-2 EARTH-VIEW POINT", "line": "Earth clear over the horizon. Cargo lander stands ahead."},
		{"id": "eva2_deploy", "kind": "deploy", "pos": Vector3(-28.0, 0.0, -182.0), "title": "DEPLOY INSTRUMENT PACKAGE", "line": "Seismic and volatile package deployed on the rim. EVA-2 traverse complete."},
	]

	for d in defs:
		var p: Vector3 = d["pos"]
		p.y = sample_terrain_y(p.x, p.z)
		d["pos"] = p
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.1; tm.outer_radius = 1.35; tm.rings = 24; tm.ring_segments = 6
		ring.mesh = tm
		ring.material_override = m_ice if d["kind"] == "ice" else m_acc
		ring.position = p + Vector3(0.0, 0.18, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		d["marker"] = ring

		if d["kind"] == "ice":
			var core := MeshInstance3D.new()
			var bm := BoxMesh.new(); bm.size = Vector3(0.55, 0.35, 0.55)
			core.mesh = bm; core.material_override = m_ice
			core.position = p + Vector3(0.0, 0.25, 0.0)
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(core)
			d["core"] = core

		_stops.append(d)

	# Route guide beacons down the shadow run (lit rim -> permanent shadow)
	var m_bcn := StandardMaterial3D.new()
	m_bcn.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_bcn.albedo_color = Color(0.85, 0.62, 0.24)
	for bx: float in [36.0, 82.0, 130.0, 178.0, 224.0]:
		var bz: float = bx * 0.068
		var by := sample_terrain_y(bx, bz)
		var post := MeshInstance3D.new()
		var pm := CylinderMesh.new(); pm.top_radius = 0.06; pm.bottom_radius = 0.08; pm.height = 1.3
		post.mesh = pm; post.material_override = m_bcn
		post.position = Vector3(bx, by + 0.65, bz)
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(post)
		_shadow_beacons.append(post)

	# NASA Flag + LZ Plaque planted together at the LZ near the player's ship
	_flag_group = Node3D.new()
	_flag_group.name = "PoleFlagPlaque"
	var fp := Vector3(9.5, sample_terrain_y(9.5, -9.5), -9.5)
	_flag_group.position = fp
	_flag_group.visible = true
	add_child(_flag_group)
	_spawn_glb_prop(_flag_group, "res://assets/props/nasa_flag.glb", Vector3.ZERO, -28.0, Vector3.ONE, 4, true)
	var plaque_local := Vector3(-2.1, sample_terrain_y(7.4, -7.5) - fp.y, 2.0)
	_spawn_glb_prop(_flag_group, "res://assets/props/lz_plaque.glb", plaque_local, 22.0, Vector3.ONE, 4, true)

	# Hidden Deployed Instrument Package (real Ground & FX model, revealed via carry -> setdown -> setup)
	_deploy_pkg = Node3D.new()
	_deploy_pkg.name = "InstrumentPackage"
	var dp := Vector3(-28.0, sample_terrain_y(-28.0, -182.0), -182.0)
	_deploy_base_pos = dp
	_deploy_pkg.position = dp
	_deploy_pkg.visible = false
	add_child(_deploy_pkg)
	var eq_rig := _spawn_glb_prop(_deploy_pkg, "res://assets/ground_fx/extractor_rig.glb", Vector3.ZERO, 22.0, Vector3(0.34, 0.34, 0.34), 4, true)
	if eq_rig == null:
		eq_rig = _spawn_kit_prop(_deploy_pkg, "res://assets/ground_fx/props_kit.glb", "crate_stack", Vector3.ZERO, 22.0, Vector3(0.75, 0.75, 0.75), 4, true)
	_deploy_mast_pivot = Node3D.new()
	_deploy_mast_pivot.name = "DeployMastPivot"
	_deploy_mast_pivot.position = Vector3(0.0, 0.85, 0.0)
	_deploy_mast_pivot.rotation_degrees = Vector3(-85.0, 0.0, 0.0)
	_deploy_pkg.add_child(_deploy_mast_pivot)
	var mast_bar := MeshInstance3D.new()
	var mbm := CylinderMesh.new(); mbm.top_radius = 0.025; mbm.bottom_radius = 0.03; mbm.height = 0.75
	var m_mono := StandardMaterial3D.new(); m_mono.albedo_color = Color(0.72, 0.74, 0.78); m_mono.metallic = 0.65; m_mono.roughness = 0.35
	mast_bar.mesh = mbm; mast_bar.material_override = m_mono; mast_bar.position = Vector3(0.0, 0.375, 0.0)
	_deploy_mast_pivot.add_child(mast_bar)
	var sensor_panel := MeshInstance3D.new()
	var spm := BoxMesh.new(); spm.size = Vector3(0.55, 0.03, 0.35)
	var m_panel := StandardMaterial3D.new(); m_panel.albedo_color = Color(0.20, 0.22, 0.26); m_panel.metallic = 0.4; m_panel.roughness = 0.4
	sensor_panel.mesh = spm; sensor_panel.material_override = m_panel; sensor_panel.position = Vector3(0.0, 0.74, 0.0)
	_deploy_mast_pivot.add_child(sensor_panel)


func _build_orion_pass() -> void:
	# Overhead passing Orion point of light during Shadow Run
	_orion_pass = MeshInstance3D.new()
	_orion_pass.name = "OrionPassOverhead"
	var sm := SphereMesh.new(); sm.radius = 6.0; sm.height = 12.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.85, 0.94, 1.0)
	_orion_pass.mesh = sm
	_orion_pass.material_override = mat
	_orion_pass.position = Vector3(-400.0, 950.0, -250.0)
	_orion_pass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orion_pass.visible = false
	add_child(_orion_pass)


func _ensure_kowalski_voice_player() -> AudioStreamPlayer:
	if _kowalski_voice_player == null:
		_kowalski_voice_player = AudioStreamPlayer.new()
		_kowalski_voice_player.name = "KowalskiVoicePlayer"
		_kowalski_voice_player.bus = &"Master"
		_kowalski_voice_player.volume_db = -2.0
		add_child(_kowalski_voice_player)
	return _kowalski_voice_player


func _play_kowalski_wav(rel_name: String) -> void:
	var path := "res://assets/audio/kowalski/%s.wav" % rel_name
	var strm := ResourceLoader.load(path) as AudioStream
	if strm == null:
		return
	var p := _ensure_kowalski_voice_player()
	p.stream = strm
	p.play()
	if _radio:
		_radio.set_ducked(true)
	print("[KOWALSKI] VOICE_PLAY wav=%s radio_ducked=%s" % [rel_name, str(_radio.is_ducked() if _radio else false)])


func _play_kowalski_step_line(step_idx: int) -> void:
	var s_num := clampi(step_idx + 1, 1, 12)
	var variant := "a" if _kowalski_voice_rng.randi_range(0, 1) == 0 else "b"
	_play_kowalski_wav("step_%02d_%s" % [s_num, variant])


func _play_kowalski_comm_line() -> void:
	var idx := _kowalski_voice_rng.randi_range(0, 5)
	if idx == _last_kowalski_comm_idx:
		idx = (idx + 1 + _kowalski_voice_rng.randi_range(0, 4)) % 6
	_last_kowalski_comm_idx = idx
	_play_kowalski_wav("comm_%02d" % (idx + 1))


func _tick_kowalski_voice() -> void:
	if _objectives and _objectives.current_idx != _last_kowalski_step_spoken:
		var is_initial := (_last_kowalski_step_spoken == -1)
		_last_kowalski_step_spoken = _objectives.current_idx
		if not is_initial or not _wake_active:
			_play_kowalski_step_line(_last_kowalski_step_spoken)
	var speaking := (_kowalski_voice_player != null and _kowalski_voice_player.playing)
	if _radio and _radio.is_ducked() != speaking:
		_radio.set_ducked(speaking)


func _say(key: String, txt: String) -> void:
	_current_caption = txt
	_audio.play_chime()
	if _kowalski_voice_player == null or not _kowalski_voice_player.playing:
		if key.begins_with("crew") or key.begins_with("comm") or key.begins_with("airlock") or key.begins_with("deck") or key.begins_with("haul"):
			_play_kowalski_comm_line()
	print("[EVA] CALLOUT key=%s text=\"%s\"" % [key, txt])
	_refresh_hud(true)


func _on_hud_button(btn_id: String) -> void:
	if btn_id == "elev_down":
		start_elevator(-1)
	elif btn_id == "elev_up":
		start_elevator(1)
	elif btn_id == "step_off":
		_step_off_elevator()
	elif btn_id == "interact" or btn_id == "ctx_interact":
		_interact.trigger_active(player_pos, "chip")
	elif btn_id == "headlights" or btn_id == "headlamp":
		toggle_headlights()
	elif btn_id == "toggle_scanner":
		toggle_scanner()
	elif btn_id.begins_with("__scan_nav:"):
		_navigate_to_scan_target(btn_id.trim_prefix("__scan_nav:"))
	elif btn_id == "open_map":
		if _active_terminal_id == "map":
			close_visor_terminal()
		else:
			_registry.execute("open_map")
	elif btn_id == "open_radio":
		_registry.execute("open_radio")
	elif btn_id == "__radio_close":
		if panel and panel.radio_panel:
			panel.radio_panel.visible = false
		_refresh_hud(true)
	elif btn_id == "__radio_toggle":
		if _radio:
			_radio.toggle_play_stop()
	elif btn_id == "__radio_vol_down":
		if _radio:
			_radio.adjust_volume(-0.15)
	elif btn_id == "__radio_vol_up":
		if _radio:
			_radio.adjust_volume(0.15)
	elif btn_id.begins_with("__radio_ch:"):
		if _radio:
			_radio.select_and_play(btn_id.substr(11))
	elif btn_id == "drop_marker":
		drop_survey_marker()
	elif btn_id == "exit_rover":
		exit_rover()
	elif btn_id == "rover_fwd" or btn_id == "rover_rev" or btn_id == "rover_left" or btn_id == "rover_right":
		pass  # hold-to-drive handled continuously while pressed in _gather_move_input()
	elif btn_id == "drift_rise" or btn_id == "drift_sink":
		pass  # hold-to-drift handled continuously while pressed in _tick_walking()
	elif btn_id == "hop":
		_registry.execute("hop")
	elif btn_id == "jetpack":
		_registry.execute("jet_thrust")
	elif btn_id == "reset_airlock":
		_registry.execute("respawn_airlock")
	elif btn_id == "menu" or btn_id == "__menu":
		_registry.execute("menu")
	elif btn_id == "unbuckle_seatbelt":
		_registry.execute("unbuckle_seatbelt")
	elif btn_id == "voice_ptt":
		_voice.begin_ptt()
	elif btn_id == "__back":
		close_visor_terminal()
	elif btn_id == "unlock_open":
		_on_locked_panel_button("unlock_open")
	elif btn_id == "term_cycle_airlock":
		_try_activate_hatch("airlock_inner" if player_pos.z < AIRLOCK_INNER_Z else "airlock_outer")
	elif btn_id == "term_inner_hatch":
		_try_activate_hatch("airlock_inner")
	elif btn_id == "term_outer_hatch":
		_try_activate_hatch("airlock_outer")
	elif btn_id == "term_elev_down":
		start_elevator(-1)
	elif btn_id == "term_elev_up":
		start_elevator(1)
	elif btn_id == "term_freight_up":
		_registry.execute("freight_up")
	elif btn_id == "term_process_batch":
		_registry.execute("process_batch")
	elif btn_id == "term_deposit_hopper":
		_registry.execute("deposit_hopper")
	elif btn_id == "term_fill_water":
		_registry.execute("fill_water")
	elif btn_id == "term_fill_propellant":
		_registry.execute("fill_propellant")
	elif btn_id == "term_begin_descent":
		begin_cabin_descent()
	elif btn_id == "term_deposit_depot":
		_registry.execute("deposit_depot")
	elif btn_id == "term_crew_comms":
		_voice.begin_ptt()
	elif btn_id == "term_respawn_airlock":
		_registry.execute("respawn_airlock")
	if not _active_terminal_id.is_empty() and _active_terminal_id != "map" and btn_id != "__back" and btn_id != "unlock_open":
		open_visor_terminal(_active_terminal_id)
		var v_res := _voice.end_ptt(_registry)
		if not bool(v_res.get("ok", false)):
			_show_refusal_hint(str(v_res.get("reason", "VOICE UNAVAILABLE")))
		_refresh_hud(true)


func _execute_phase_step() -> void:
	if not OS.is_debug_build():
		print("[TEST] BLOCKED reason=release_build")
		return
	if not _objectives or _objectives.thread_complete:
		_interact.trigger_active(player_pos, "chip")
		return
	var idx := _objectives.current_idx
	if idx == 1:
		_on_airlock_deck = true
		_player_deck = 2
		player_pos = Vector3(0.0, ELEVATOR_TOP_Y, 2.04)
		_objectives.notify_event("deck_transit_airlock")
		_update_guide_light()
		print("[DECK] TRANSIT from=cabin to=airlock pos=(0.00,35.00,2.04)")
		_say("deck2_arrive", "Deck 2 airlock. Follow the lit frame forward to the airlock.")
	elif idx == 2:
		_on_airlock_deck = true
		_player_deck = 2
		_inner_door_open = false
		_outer_door_open = true
		_airlock_cycling = false
		player_pos = Vector3(0.0, ELEVATOR_TOP_Y, 4.45)
		print("[AIRLOCK] CYCLE_DONE dir=out dur=2.00s")
		_objectives.notify_event("airlock_cycle_out_done")
		_update_guide_light()
		_say("airlock_out_open", "Equalized to lunar vacuum. Outer door open.")
	elif idx == 3:
		_on_airlock_deck = false
		_player_deck = 0
		elev_y = ELEVATOR_BOTTOM_Y
		elev_dir = 0
		if _elevator_group:
			_elevator_group.position = Vector3(0.0, ELEVATOR_BOTTOM_Y, ELEVATOR_Z)
		player_pos = Vector3(0.0, sample_terrain_y(0.0, 6.35), 6.35)
		print("[EVA] ELEVATOR_EXIT end=bottom pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
		_objectives.notify_event("elevator_bottom_exit")
		_update_guide_light()
		_say("surface_start", "Treads on Shackleton rim. Scan permanent shadow for ice.")
	elif idx == 4:
		_on_airlock_deck = false
		scanner_active = true
		player_pos = Vector3(221.0, sample_terrain_y(221.0, 14.0), 14.0)
		in_shadow = true
		print("[PROSPECT] SCAN conc=%.1f trend=RISING pos=(221.0,14.0)" % sample_ice_concentration(player_pos))
		_objectives.notify_event("prospect_scan_shadow")
		_update_guide_light()
	elif idx == 5:
		_on_airlock_deck = false
		player_pos = Vector3(268.0, sample_terrain_y(268.0, 18.0), 18.0)
		drop_survey_marker()
	_refresh_hud(true)


func _on_terminal_button(btn_id: String) -> void:
	var p_num := (_objectives.current_idx + 1) if _objectives else 2
	if btn_id == "phase_action":
		print("[TRANSIT] CHIP_CLICK action=terminal_phase_%d" % p_num)
		_execute_phase_step()
	elif btn_id == "test_complete":
		print("[TEST] PHASE_COMPLETE phase=%d" % p_num)
		_execute_phase_step()
	elif btn_id == "test_advance":
		print("[TEST] PHASE_ADVANCE from=%d to=%d" % [p_num, p_num + 1])
		_execute_phase_step()


func _is_on_platform_footprint(pos: Vector3) -> bool:
	return absf(pos.x) <= 1.22 and absf(pos.z - ELEVATOR_Z) <= 0.95


func _is_on_airlock_deck_footprint(pos: Vector3) -> bool:
	return absf(pos.x) <= 1.28 and pos.z >= 0.85 and pos.z <= 4.90


func respawn_at_airlock(reason: String = "manual", announce: bool = true) -> void:
	if mode == Mode.DRIVING and _rover:
		rover_speed = 0.0
		_rover.set_speed_mps(0.0)
	_audio.stop_all()
	mode = Mode.WALKING
	elev_y = ELEVATOR_TOP_Y
	elev_dir = 0
	_elev_call_target = ""
	if _elevator_group:
		_elevator_group.position = Vector3(0.0, ELEVATOR_TOP_Y, ELEVATOR_Z)
	_on_airlock_deck = true
	_player_deck = 2
	_shaft_cooldown = 0.0
	_in_cabin_bay = true
	_was_on_platform = false
	_inner_door_open = true
	_outer_door_open = false
	_airlock_cycling = false
	_airlock_cycle_timer = 0.0
	_airlock_cycle_dir = ""
	_hatch_carrying = false
	_player_vel_y = 0.0
	_unlocked_hatches.clear()
	_hatch_needs_exit.clear()
	_airlock_inner_entered = false
	_extracting = false
	_is_belted = false
	_carrying_canister = false
	_load_kg = 0.0
	_refusal_hint = ""
	_refusal_timer = 0.0
	if _carry_canister:
		_carry_canister.visible = false
	if _scoop_rig:
		_scoop_rig.visible = false
	_close_locked_panel()
	for hctrl in [_floor_hatch_ctrl, _inner_hatch_ctrl, _outer_hatch_ctrl]:
		if hctrl and hctrl.has_method("cancel"):
			hctrl.call("cancel")
	player_pos = CABIN_BAY_POS
	if _player_proxy:
		_player_proxy.global_position = player_pos
	_look.set_angles(PI, -0.05)
	look_yaw = _look.yaw
	look_pitch = _look.pitch
	if reason == "power_depleted" or _power_depleted:
		power_pct = 50.0
		_power_depleted = false
	else:
		power_pct = 100.0
	_plugged_in = false
	if _charge_cable:
		_charge_cable.visible = false
	jetpack_propellant = 100.0
	_airborne = false
	_hop_vel_y = 0.0
	_jetpack_recovery_timer = 0.0
	_jetpack_thrusting = false
	in_shadow = false
	headlights_on = false
	_bound_warned = false
	if _headlamp:
		_headlamp.visible = false
	if _frost_quad:
		_frost_quad.visible = false
	if _companion and not _script_cam_override:
		if _companion.get_parent() != self:
			_companion.get_parent().remove_child(_companion)
			add_child(_companion)
		_companion.position = Vector3(0.62, ELEVATOR_TOP_Y, 1.85)
		_companion.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		_companion.call("set_pose", "stand")
	print("[EVA] RESPAWN anchor=airlock reason=%s pos=(%.2f,%.2f,%.2f)" % [
		reason, player_pos.x, player_pos.y, player_pos.z
	])
	if announce:
		_say("respawn_airlock", "Returned to HLS cabin bay. Coolant loop and power cell restored.")
	_update_head_rig()
	_update_robot_unit(0.0)
	if reason != "spawn":
		var banner := "SUIT RESET TO AIRLOCK — %s" % reason.to_upper()
		if reason == "jetpack_crash":
			banner = "CRASH LANDING — SUIT RESET TO AIRLOCK"
		elif reason == "out_of_bounds":
			banner = "OUT OF BOUNDS — SUIT RESET TO AIRLOCK"
		elif reason == "fall_recovery":
			banner = "FALL RECOVERY — SUIT RESET TO AIRLOCK"
		_show_refusal_hint(banner, 4.0)
	else:
		_refresh_hud(true)


var _elev_step_until_ms: int = 0
var _drift_log_timer: float = 0.0

const HOP_V0 := 2.0
const LUNAR_GRAVITY := 1.62
const JETPACK_ACCEL := 4.9
const JETPACK_MAX_V := 7.0
const JETPACK_CEIL_M := 40.0
const JETPACK_BURN_RATE := 3.0
const JETPACK_REFILL_RATE := 20.0
const JETPACK_REFILL_RADIUS := 6.0
const JETPACK_TILT_DEG := 20.0
const JETPACK_SOFT_LAND_MAX := 2.5
const JETPACK_HARD_LAND_MAX := 5.0
const JETPACK_HARD_RECOVER_S := 0.8
var _airborne: bool = false
var _hop_vel_y: float = 0.0
var jetpack_propellant: float = 100.0
var _jetpack_recovery_timer: float = 0.0
var _jetpack_thrusting: bool = false
var _jetpack_plume_timer: float = 0.0
var _xr_rstick_prev: bool = false
var _xr_drift_vert: float = 0.0


func is_zero_g_drift() -> bool:
	return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 0 and not _is_belted


func can_hop() -> bool:
	return mode == Mode.WALKING and _flight_stage == FlightStage.LANDED and not _on_airlock_deck and not _is_belted and not _airborne and not _wake_active


func can_jetpack() -> bool:
	return mode == Mode.WALKING and _flight_stage == FlightStage.LANDED and not _on_airlock_deck and not _is_belted and not _wake_active and jetpack_propellant > 0.0


func trigger_hop() -> bool:
	if not can_hop():
		return false
	var sc := maxf(_loop.get_rover_speed_scale(), 0.70)
	_hop_vel_y = HOP_V0 * sc
	_airborne = true
	_spawn_hop_dust(player_pos)
	print("[HOP] TAKEOFF v0=%.2f sc=%.2f pos=(%.2f,%.2f,%.2f)" % [_hop_vel_y, sc, player_pos.x, player_pos.y, player_pos.z])
	_refresh_hud(true)
	return true


func _spawn_hop_dust(pos: Vector3) -> void:
	if not is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 14
	p.lifetime = 0.70
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 65.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0.0, -LUNAR_GRAVITY, 0.0)
	var m := BoxMesh.new()
	m.size = Vector3(0.06, 0.06, 0.06)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.56, 0.58, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mat
	p.mesh = m
	p.position = pos + Vector3(0.0, 0.05, 0.0)
	p.emitting = true
	add_child(p)
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func call_elevator(end_name: String) -> void:
	if Time.get_ticks_msec() < _elev_step_until_ms:
		return
	if end_name == "top":
		if elev_y >= ELEVATOR_TOP_Y - 0.8:
			return
		print("[ELEV] BUTTON_PRESS action=call_top elev_y=%.1f" % elev_y)
		elev_dir = 1
		_elev_call_target = "top"
		_audio.set_elevator(true, _is_on_platform_footprint(player_pos) and absf(player_pos.y - elev_y) < 1.2)
		print("[EVA] ELEVATOR_CALL end=top elev_y=%.1f" % elev_y)
		_say("elev_call_top", "Elevator summoned to upper airlock deck.")
	elif end_name == "bottom":
		if elev_y <= ELEVATOR_BOTTOM_Y + 0.8:
			return
		print("[ELEV] BUTTON_PRESS action=call_bottom elev_y=%.1f" % elev_y)
		elev_dir = -1
		_elev_call_target = "bottom"
		_audio.set_elevator(true, _is_on_platform_footprint(player_pos) and absf(player_pos.y - elev_y) < 1.2)
		print("[EVA] ELEVATOR_CALL end=bottom elev_y=%.1f" % elev_y)
		_say("elev_call_bot", "Elevator summoned to Shackleton rim surface.")


func start_airlock_cycle(dir_name: String = "") -> void:
	if _airlock_cycling:
		return
	var dir := dir_name
	if dir.is_empty():
		dir = "out" if (_inner_door_open and not _outer_door_open) else "in"
	_airlock_cycle_dir = dir
	_airlock_cycling = true
	_airlock_cycle_timer = 0.0
	if dir == "out":
		_inner_door_open = false
		_outer_door_open = false
		_say("airlock_cycle_out", "Inner hatch sealed. Equalizing airlock to lunar vacuum.")
	else:
		_outer_door_open = false
		_inner_door_open = false
		_say("airlock_cycle_in", "Outer door sealed. Repressurizing airlock to cabin nominal.")
	print("[AIRLOCK] CYCLE_START dir=%s dur=%.1fs" % [dir, AIRLOCK_CYCLE_DUR])
	_refresh_hud(true)


func _at_elev_bottom_arrival() -> bool:
	return _elev_arrived_end == "bottom" and mode == Mode.WALKING and not _on_airlock_deck and elev_dir == 0 and elev_y <= ELEVATOR_BOTTOM_Y + 0.6 and _is_on_platform_footprint(player_pos)


func _at_elev_top_arrival() -> bool:
	return _elev_arrived_end == "top" and mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and elev_dir == 0 and elev_y >= ELEVATOR_TOP_Y - 0.6 and _is_on_platform_footprint(player_pos)


func _cancel_click_move(reason: String = "") -> void:
	if _click_move_active:
		_click_move_active = false
		if not reason.is_empty():
			print("[EVA] CLICKMOVE CANCEL reason=%s" % reason)
	if _click_move_beacon:
		_click_move_beacon.visible = false


func _complete_bottom_exit() -> void:
	_elev_arrived_end = ""
	_was_on_platform = false
	print("[EVA] ELEVATOR_EXIT end=bottom pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
	if not _surface_started:
		_surface_started = true
		print("[EVA] SURFACE_START pos=(%.1f,%.1f,%.1f)" % [player_pos.x, player_pos.y, player_pos.z])
	if _objectives and _objectives.notify_event("elevator_bottom_exit"):
		_update_guide_light()
	_say("surface_start", "Treads on Shackleton rim. Inspect the hull stops, or board the LTV rover.")
	_refresh_hud(true)


func _complete_top_exit() -> void:
	_elev_arrived_end = ""
	_was_on_platform = false
	print("[EVA] ELEVATOR_EXIT end=top pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
	_refresh_hud(true)


func start_elevator(dir: int) -> void:
	if dir == 0 or Time.get_ticks_msec() < _elev_step_until_ms:
		return
	_elev_arrived_end = ""
	_cancel_click_move("elevator_start")
	if mode != Mode.ELEVATOR:
		# Button-only actuation: player must be standing on the platform
		var at_top := (elev_y >= ELEVATOR_TOP_Y - 0.8 and _on_airlock_deck and _is_on_platform_footprint(player_pos))
		var at_bot := (elev_y <= ELEVATOR_BOTTOM_Y + 0.8 and not _on_airlock_deck and _is_on_platform_footprint(player_pos))
		if dir < 0 and not at_top:
			return
		if dir > 0 and not at_bot:
			return
		mode = Mode.ELEVATOR
		elev_y = ELEVATOR_TOP_Y if dir < 0 else ELEVATOR_BOTTOM_Y
		_on_airlock_deck = false
	print("[ELEV] BUTTON_PRESS action=elev_%s elev_y=%.1f" % ["down" if dir < 0 else "up", elev_y])
	elev_dir = dir
	elev_ride_timer = 0.0
	_audio.set_elevator(true)
	_say("elev_%s" % ("down" if dir < 0 else "up"),
		"Elevator descending. Thirty-five meters to the Shackleton rim." if dir < 0 else "Elevator ascending back to the HLS airlock.")


func _step_off_elevator() -> void:
	if elev_y > ELEVATOR_BOTTOM_Y + 0.6:
		return
	_elev_step_until_ms = Time.get_ticks_msec() + 800
	_world_tap_frame = Engine.get_process_frames()
	_cancel_click_move("step_off")
	_carry.cancel("step_off")
	mode = Mode.WALKING
	elev_dir = 0
	_on_airlock_deck = false
	_audio.set_elevator(false)
	if _boarded_ship == _hls_cargo and _hls_cargo != null:
		var ext_pt := _hls_cargo.to_global(Vector3(0.0, 0.0, 5.8))
		ext_pt.y = sample_terrain_y(ext_pt.x, ext_pt.z)
		player_pos = ext_pt
		_boarded_ship = _hls_main
	var ground_p := Vector3(0.0, sample_terrain_y(0.0, 7.6), 7.6)
	player_pos = ground_p
	if _look:
		_look.set_angles(PI, -0.05)
		look_yaw = _look.yaw
		look_pitch = _look.pitch
	_refresh_door_plates()
	_complete_bottom_exit()


func _step_off_elevator_top() -> void:
	if elev_y < ELEVATOR_TOP_Y - 0.6:
		return
	_elev_step_until_ms = Time.get_ticks_msec() + 800
	_world_tap_frame = Engine.get_process_frames()
	_cancel_click_move("step_off_top")
	_carry.cancel("step_off_top")
	mode = Mode.WALKING
	elev_dir = 0
	_on_airlock_deck = true
	_player_deck = 2
	_audio.set_elevator(false)
	player_pos = Vector3(0.0, ELEVATOR_TOP_Y, 4.72)
	if _look:
		_look.set_angles(0.0, -0.05)
		look_yaw = _look.yaw
		look_pitch = _look.pitch
	_refresh_door_plates()
	_complete_top_exit()


func toggle_headlights() -> void:
	headlights_on = not headlights_on
	if _rover and mode == Mode.DRIVING:
		rover_headlights = headlights_on
		_rover.set_headlights(rover_headlights)
	if _headlamp:
		_headlamp.visible = headlights_on and mode != Mode.DRIVING
	_refresh_hud(true)


var _rover_exit_until_ms: int = 0
var _rover_exit_latch: bool = false


func board_rover() -> void:
	if mode == Mode.DRIVING or not _rover:
		return
	if Time.get_ticks_msec() < _rover_exit_until_ms:
		return
	_rover_exit_latch = false
	_cancel_click_move("board_rover")
	mode = Mode.DRIVING
	rover_speed = 0.0
	rover_steer = 0.0
	if not _rover_boarded_once:
		_rover_boarded_once = true
		print("[ROVER] BOARD anchor=DeckBoard")
		print("[ROVER] SEATED driver=player passenger=HlsCrewmate fit_offset=(%.2f,%.2f,%.2f)" % [
			ROVER_CREW_FIT_OFFSET.x, ROVER_CREW_FIT_OFFSET.y, ROVER_CREW_FIT_OFFSET.z
		])
	_sync_companion_in_rover()
	print("[HAUL] DRIVE load=%.1f speed_scale=%.2f" % [_loop.get_rover_cargo_kg(), _loop.get_rover_speed_scale()])
	_say("rover_board", "Unit coupled to LTV driver station. WASD/stick drives, L toggles headlights.")
	_refresh_hud(true)


func exit_rover() -> void:
	if mode != Mode.DRIVING or not _rover:
		return
	_rover_exit_until_ms = Time.get_ticks_msec() + 1500
	_rover_exit_latch = true
	_world_tap_frame = Engine.get_process_frames()
	mode = Mode.WALKING
	rover_speed = 0.0
	_rover.set_speed_mps(0.0)
	_audio.set_rover_speed(0.0)
	var side := _rover.global_transform.basis.x * 2.1
	player_pos = rover_pos + side
	player_pos.y = sample_terrain_y(player_pos.x, player_pos.z)
	if _companion.get_parent() == _rover:
		_rover.remove_child(_companion)
		add_child(_companion)
		_companion.call("set_pose", "stand")
	_say("rover_exit", "Unit decoupled from the LTV.")
	_register_interact_points()
	_refresh_hud(true)


func _register_actions() -> void:
	_registry.clear()
	_registry.register_action("deck1_hatch_down", "CLIMB DOWN — DECK 2 AIRLOCK",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 1 and _can_activate_hatch("deck1_floor"),
		func() -> String: return "STEP CLOSER — DECK 2 AIRLOCK",
		func() -> void: _try_activate_hatch("deck1_floor")
	)
	_registry.register_action("deck2_hatch_up", "CLIMB UP — DECK 1 BERTHS",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z <= 2.35 and _can_activate_hatch("deck1_floor"),
		func() -> String: return "STEP CLOSER — DECK 1 BERTHS",
		func() -> void: _try_activate_hatch("deck1_floor")
	)
	_registry.register_action("airlock_inner_in", "ENTER AIRLOCK",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z < AIRLOCK_INNER_Z and _can_activate_hatch("airlock_inner"),
		func() -> String: return "STEP CLOSER — AIRLOCK",
		func() -> void: _try_activate_hatch("airlock_inner")
	)
	_registry.register_action("airlock_inner_out", "EXIT TO DECK 2 AIRLOCK",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z >= AIRLOCK_INNER_Z and _can_activate_hatch("airlock_inner"),
		func() -> String: return "STEP CLOSER — DECK 2 AIRLOCK",
		func() -> void: _try_activate_hatch("airlock_inner")
	)
	_registry.register_action("airlock_outer_out", "EXIT TO ELEVATOR DECK",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z <= AIRLOCK_OUTER_Z and _can_activate_hatch("airlock_outer"),
		func() -> String: return "STEP CLOSER — ELEVATOR DECK",
		func() -> void: _try_activate_hatch("airlock_outer")
	)
	_registry.register_action("airlock_outer_in", "ENTER AIRLOCK",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z > AIRLOCK_OUTER_Z and _can_activate_hatch("airlock_outer"),
		func() -> String: return "STEP CLOSER — AIRLOCK",
		func() -> void: _try_activate_hatch("airlock_outer")
	)
	_registry.register_action("airlock_cycle", "CYCLE AIRLOCK", _avail_airlock_cycle, func() -> String: return "STEP INTO AIRLOCK ZONE", _run_airlock_cycle)
	_registry.register_action("open_inner_door", "INNER HATCH",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and _can_activate_hatch("airlock_inner"),
		func() -> String: return "STEP CLOSER — INNER HATCH",
		func() -> void: _try_activate_hatch("airlock_inner")
	)
	_registry.register_action("open_outer_door", "OUTER HATCH",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and _can_activate_hatch("airlock_outer"),
		func() -> String: return "STEP CLOSER — OUTER HATCH",
		func() -> void: _try_activate_hatch("airlock_outer")
	)
	_registry.register_action("call_top", "CALL ELEVATOR — TOP",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and elev_y < ELEVATOR_TOP_Y - 0.8 and elev_dir <= 0 and player_pos.z >= 4.30,
		func() -> String: return "ELEVATOR AT DECK OR OUT OF ZONE",
		func() -> void: call_elevator("top")
	)
	_registry.register_action("call_bottom", "CALL ELEVATOR — SURFACE",
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and elev_y > ELEVATOR_BOTTOM_Y + 0.8 and elev_dir >= 0 and player_pos.distance_to(_bot_call_world) <= 3.2,
		func() -> String: return "ELEVATOR AT SURFACE OR OUT OF ZONE",
		func() -> void: call_elevator("bottom")
	)
	_registry.register_action("call_elevator", "CALL ELEVATOR",
		func() -> bool: return _registry.is_available("call_top") or _registry.is_available("call_bottom"),
		func() -> String: return "ELEVATOR READY OR OUT OF ZONE",
		func() -> void:
			if _on_airlock_deck: call_elevator("top")
			else: call_elevator("bottom")
	)
	_registry.register_action("step_off_elevator", "STEP OFF",
		func() -> bool: return _at_elev_bottom_arrival() or _at_elev_top_arrival(),
		func() -> String: return "NOT AT ELEVATOR END",
		func() -> void:
			if _at_elev_bottom_arrival(): _step_off_elevator()
			elif _at_elev_top_arrival(): _step_off_elevator_top()
	)
	_registry.register_action("stop_move", "STOP",
		func() -> bool: return _click_move_active,
		func() -> String: return "STATIONARY",
		func() -> void: _cancel_click_move("action")
	)
	_registry.register_action("elev_down", "DESCEND TO SURFACE" if _flight_stage == FlightStage.ORBIT_HOLD else "RIDE DOWN — SURFACE",
		func() -> bool:
			if _player_deck == 0 and _flight_stage == FlightStage.ORBIT_HOLD:
				return not _wake_active
			return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and elev_dir == 0 and elev_y >= ELEVATOR_TOP_Y - 0.8 and _is_on_platform_footprint(player_pos),
		func() -> String:
			if _player_deck == 0 and _flight_stage != FlightStage.ORBIT_HOLD:
				return "ALREADY LANDED"
			return "STEP ONTO ELEVATOR PLATFORM",
		func() -> void:
			if _player_deck == 0 and _flight_stage == FlightStage.ORBIT_HOLD:
				begin_cabin_descent()
			else:
				start_elevator(-1)
	)
	_registry.register_action("unbuckle_seatbelt", "UNBUCKLE SEATBELT",
		func() -> bool:
			return _player_deck == 0 and _is_belted and not _wake_active and (_flight_stage == FlightStage.ORBIT_HOLD or _flight_stage == FlightStage.LANDED),
		func() -> String:
			return "DESCENT IN PROGRESS — STAY BELTED" if _flight_stage in [FlightStage.DESCEND_RAIL, FlightStage.DESCEND_QUIET, FlightStage.DESCEND_AUTOLAND] else "SEATBELT RELEASED",
		func() -> void:
			unbuckle_cabin_seat()
	)
	_registry.register_action("drift_rise", "RISE",
		func() -> bool: return is_zero_g_drift(),
		func() -> String: return "NOT IN ZERO-G DRIFT",
		func() -> void: pass
	)
	_registry.register_action("drift_sink", "SINK",
		func() -> bool: return is_zero_g_drift(),
		func() -> String: return "NOT IN ZERO-G DRIFT",
		func() -> void: pass
	)
	_registry.register_action("hop", "HOP",
		func() -> bool: return can_hop(),
		func() -> String: return "CANNOT HOP HERE",
		func() -> void: trigger_hop()
	)
	_registry.register_action("jet_thrust", "JETPACK",
		func() -> bool: return can_jetpack(),
		func() -> String: return "OUT OF PROPELLANT" if jetpack_propellant <= 0.0 else "SURFACE ONLY",
		func() -> void: pass
	)
	_registry.register_action("elev_up", "RIDE UP — AIRLOCK DECK",
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and elev_dir == 0 and elev_y <= ELEVATOR_BOTTOM_Y + 0.8 and _is_on_platform_footprint(player_pos),
		func() -> String: return "STEP ONTO ELEVATOR PLATFORM",
		func() -> void: start_elevator(1)
	)
	# S-01: Rover boarding availability derives from live rover_pos
	_registry.register_action("board_rover", "BOARD LTV ROVER",
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and _rover != null and player_pos.distance_to(rover_pos) <= 4.2,
		func() -> String: return "STEP CLOSER — LTV ROVER",
		func() -> void: board_rover()
	)
	_registry.register_action("exit_rover", "STEP DOWN",
		func() -> bool: return mode == Mode.DRIVING,
		func() -> String: return "NOT IN ROVER",
		func() -> void: exit_rover()
	)
	_registry.register_action("toggle_scanner", "SCAN",
		func() -> bool: return true,
		func() -> String: return "",
		func() -> void: toggle_scanner()
	)
	_registry.register_action("open_map", "MAP",
		func() -> bool: return true,
		func() -> String: return "",
		func() -> void: open_visor_terminal("map")
	)
	_registry.register_action("open_radio", "RADIO",
		func() -> bool: return true,
		func() -> String: return "",
		func() -> void: _toggle_radio_panel()
	)
	_registry.register_action("drop_marker", "DROP MARKER",
		func() -> bool: return not _on_airlock_deck,
		func() -> String: return "SURFACE ONLY",
		func() -> void: drop_survey_marker()
	)
	_registry.register_action("extract_regolith", "EXTRACT REGOLITH", _avail_extract, func() -> String: return "STEP TO MARKED HOTSPOT", _run_extract)
	_registry.register_action("load_rover", "LOAD ROVER",
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and _carrying_canister and _rover != null and player_pos.distance_to(rover_pos) <= 4.5 and (_loop.get_rover_cargo_kg() + _load_kg <= LoopState.CARGO_CAPACITY_KG + 0.05),
		func() -> String:
			if not _carrying_canister: return "NO CANISTER IN HANDS"
			if _rover and player_pos.distance_to(rover_pos) > 4.5: return "STEP CLOSER — LTV ROVER"
			return "ROVER HOLD FULL (200 KG)",
		_run_load_rover
	)
	_registry.register_action("unload_rover", "UNLOAD ROVER",
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and not _carrying_canister and _rover != null and player_pos.distance_to(rover_pos) <= 4.5 and not _loop.rover_cargo.is_empty(),
		func() -> String:
			if _carrying_canister: return "HANDS FULL — UNLOAD FIRST"
			if _rover and player_pos.distance_to(rover_pos) > 4.5: return "STEP CLOSER — LTV ROVER"
			return "ROVER HOLD EMPTY",
		_run_unload_rover
	)
	_registry.register_action("freight_up", "FREIGHT UP",
		func() -> bool:
			var eb := Vector3(0.0, sample_terrain_y(0.0, ELEVATOR_Z), ELEVATOR_Z)
			return mode == Mode.WALKING and not _on_airlock_deck and elev_y <= ELEVATOR_BOTTOM_Y + 0.8 and player_pos.distance_to(eb) <= 6.0 and rover_pos.distance_to(eb) <= 14.0 and _loop.get_rover_regolith_count() > 0,
		func() -> String: return "PARK LOADED ROVER AT ELEVATOR",
		_run_freight_up
	)
	_registry.register_action("deposit_hopper", "DEPOSIT — HOPPER",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and _loop.get_freight_kg() > 0.05,
		func() -> String: return "NO FREIGHT ON ELEVATOR",
		_run_deposit_hopper
	)
	_registry.register_action("process_batch", "PROCESS",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and not _loop.processing and _loop.stockpile_kg > 0.05,
		func() -> String: return "PROCESSING IN PROGRESS" if _loop.processing else "STOCKPILE EMPTY",
		_run_process_batch
	)
	_registry.register_action("fill_water", "FILL CANISTER — WATER",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and not _carrying_canister and _loop.tank_water_L > 0.05,
		func() -> String: return "HANDS FULL" if _carrying_canister else "WATER TANK EMPTY",
		func() -> void: _run_fill_product("water")
	)
	_registry.register_action("fill_propellant", "FILL CANISTER — PROPELLANT",
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and not _carrying_canister and _loop.tank_h2_kg > 0.05,
		func() -> String: return "HANDS FULL" if _carrying_canister else "H2 TANK EMPTY",
		func() -> void: _run_fill_product("propellant")
	)
	_registry.register_action("board_cargo_ship", "BOARD CARGO STARSHIP",
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and player_pos.distance_to(_cargo_hatch_world_pos()) <= 6.5,
		func() -> String: return "STEP TO CARGO HATCH",
		func() -> void: _board_starship(_hls_cargo)
	)
	_registry.register_action("deposit_depot", "DEPOSIT — DEPOT",
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and _carrying_canister and player_pos.distance_to(_depot_cradle_pos) <= 3.2,
		func() -> String: return "STEP TO DEPOSIT CRADLE" if _carrying_canister else "NO CANISTER IN HANDS",
		_run_deposit_depot
	)
	_registry.register_action("headlights", "HEADLAMP",
		func() -> bool: return true,
		func() -> String: return "",
		func() -> void: toggle_headlights()
	)
	_registry.register_action("status_callout", "STATUS",
		func() -> bool: return true,
		func() -> String: return "",
		func() -> void:
			_say("unit_status", "Unit status: Power %.0f%%, Dust %.0f%%, Load %.1f kg." % [power_pct, dust_pct, _load_kg])
	)
	_registry.register_action("objectives_callout", "OBJECTIVES",
		func() -> bool: return true,
		func() -> String: return "",
		func() -> void:
			var obj_s := _objectives.get_hud_line(not _on_airlock_deck) if _objectives else "Prospect the shadow"
			_say("obj_status", obj_s)
	)
	_registry.register_action("menu", "MENU",
		func() -> bool: return true,
		func() -> String: return "",
		func() -> void: menu_requested.emit()
	)
	_registry.register_action("respawn_airlock", "AIRLOCK RESPAWN",
		func() -> bool: return true,
		func() -> String: return "",
		func() -> void: respawn_at_airlock("registry")
	)
	# S-02: Dev phase-step actions registered ONLY when OS.is_debug_build() is true
	_registry.register_action("test_complete_phase", "TEST: COMPLETE PHASE", func() -> bool: return OS.is_debug_build(), func() -> String: return "DEV ONLY", _run_test_complete, true)
	_registry.register_action("test_advance_phase", "TEST: ADVANCE PHASE", func() -> bool: return OS.is_debug_build(), func() -> String: return "DEV ONLY", _run_test_advance, true)


func _run_test_complete() -> void:
	if not OS.is_debug_build():
		print("[TEST] BLOCKED")
		return
	var p_num := (_objectives.current_idx + 1) if _objectives else 2
	print("[TEST] PHASE_COMPLETE phase=%d" % p_num)
	_execute_phase_step()


func _run_test_advance() -> void:
	if not OS.is_debug_build():
		print("[TEST] BLOCKED")
		return
	var p_num := (_objectives.current_idx + 1) if _objectives else 2
	print("[TEST] PHASE_ADVANCE from=%d to=%d" % [p_num, p_num + 1])
	_execute_phase_step()


func _pickup_loose_container(idx: int) -> void:
	if _carrying_canister or idx < 0 or idx >= _loose_containers.size():
		return
	var lc: Dictionary = _loose_containers[idx]
	var ln := lc.get("node") as Node3D
	if ln == null or not is_instance_valid(ln) or not ln.visible:
		return
	if player_pos.distance_to(ln.global_position) > 4.5:
		_show_refusal_hint("STEP CLOSER TO PICK UP")
		return
	_carrying_canister = true
	_carry_kind = str(lc["kind"])
	_carry_label = str(lc["label"])
	_load_kg = float(lc["kg"])
	_carry_ice_kg = 0.0
	_held_loose_node = ln
	ln.visible = false
	if _carry_band_mat:
		var col := _kind_color(_carry_kind)
		_carry_band_mat.albedo_color = col
		_carry_band_mat.emission = col
	if _carry_canister:
		_carry_canister.visible = true
	if _robot:
		_robot.set_carry_pose(true)
		_robot.play_pickup_anim(0.55)
	if _audio:
		_audio.play_action()
	print("[CARGO] PICKUP_LOOSE kind=%s label=\"%s\" kg=%.1f" % [_carry_kind, _carry_label, _load_kg])
	_register_interact_points()
	_refresh_hud(true)


func _setdown_loose_container(drop_pos: Vector3) -> void:
	if not _carrying_canister or _held_loose_node == null or not is_instance_valid(_held_loose_node):
		return
	var p := drop_pos
	p.y = sample_terrain_y(p.x, p.z) - 0.03
	_held_loose_node.global_position = p
	_held_loose_node.visible = true
	print("[CARGO] SETDOWN_LOOSE kind=%s kg=%.1f pos=(%.2f,%.2f,%.2f)" % [_carry_kind, _load_kg, p.x, p.y, p.z])
	_held_loose_node = null
	_carrying_canister = false
	_load_kg = 0.0
	_carry_label = ""
	if _carry_canister:
		_carry_canister.visible = false
	if _robot:
		_robot.play_setdown_anim(0.45)
		_robot.set_carry_pose(false)
	if _audio:
		_audio.play_action()
	_register_interact_points()
	_refresh_hud(true)


func _run_load_rover() -> void:
	if not _carrying_canister or not _rover:
		_show_refusal_hint("NO CANISTER IN HANDS")
		return
	if player_pos.distance_to(rover_pos) > 4.5:
		_show_refusal_hint("STEP CLOSER — LTV ROVER")
		return
	if _loop.get_rover_cargo_kg() + _load_kg > LoopState.CARGO_CAPACITY_KG + 0.05:
		print("[HAUL] REFUSED reason=full")
		_show_refusal_hint("ROVER HOLD FULL (200 KG)")
		return
	_loop.rover_cargo.append({"kind": _carry_kind, "kg": _load_kg, "ice_kg": _carry_ice_kg})
	print("[HAUL] LOAD_ROVER kg=%.1f ice=%.1f total=%.1f canisters=%d" % [_load_kg, _carry_ice_kg, _loop.get_rover_cargo_kg(), _loop.rover_cargo.size()])
	print("[HAUL] DRIVE load=%.1f speed_scale=%.2f" % [_loop.get_rover_cargo_kg(), _loop.get_rover_speed_scale()])
	_carrying_canister = false
	_load_kg = 0.0
	_carry_ice_kg = 0.0
	_carry_label = ""
	_held_loose_node = null
	if _carry_canister:
		_carry_canister.visible = false
	if _robot:
		_robot.set_carry_pose(false)
	_refresh_loop_visuals()
	if _objectives and _objectives.notify_event("haul_loaded_rover"):
		_update_guide_light()
	_say("haul_load", "Loaded onto rover deck. Cargo: %.1f / 200 kg." % _loop.get_rover_cargo_kg())
	_register_interact_points()
	_refresh_hud(true)


func _run_unload_rover() -> void:
	if _carrying_canister:
		print("[HAUL] REFUSED reason=hands_full")
		_show_refusal_hint("HANDS FULL — UNLOAD FIRST")
		return
	if not _rover or player_pos.distance_to(rover_pos) > 4.5:
		_show_refusal_hint("STEP CLOSER — LTV ROVER")
		return
	if _loop.rover_cargo.is_empty():
		_show_refusal_hint("ROVER HOLD EMPTY")
		return
	var item: Dictionary = _loop.rover_cargo.pop_back()
	_carry_kind = str(item["kind"])
	_load_kg = float(item["kg"])
	_carry_ice_kg = float(item["ice_kg"])
	_carrying_canister = true
	if _carry_band_mat:
		var col := _kind_color(_carry_kind)
		_carry_band_mat.albedo_color = col; _carry_band_mat.emission = col
	if _carry_canister:
		_carry_canister.visible = true
	print("[HAUL] UNLOAD_ROVER kind=%s kg=%.1f total=%.1f canisters=%d" % [_carry_kind, _load_kg, _loop.get_rover_cargo_kg(), _loop.rover_cargo.size()])
	print("[HAUL] DRIVE load=%.1f speed_scale=%.2f" % [_loop.get_rover_cargo_kg(), _loop.get_rover_speed_scale()])
	_refresh_loop_visuals()
	_register_interact_points()
	_refresh_hud(true)


func _run_freight_up() -> void:
	var eb := Vector3(0.0, sample_terrain_y(0.0, ELEVATOR_Z), ELEVATOR_Z)
	if player_pos.distance_to(eb) > 6.0 or rover_pos.distance_to(eb) > 14.0:
		_show_refusal_hint("PARK ROVER AT ELEVATOR")
		return
	var moved: Array[Dictionary] = []
	var kept: Array[Dictionary] = []
	for it in _loop.rover_cargo:
		if str(it["kind"]) == "regolith":
			moved.append(it)
		else:
			kept.append(it)
	if moved.is_empty():
		_show_refusal_hint("NO REGOLITH ON ROVER")
		return
	_loop.rover_cargo = kept
	for m in moved:
		_loop.freight_cargo.append(m)
	print("[HAUL] FREIGHT_LOAD kg=%.1f ice=%.1f canisters=%d" % [_loop.get_freight_kg(), _loop.get_freight_ice_kg(), _loop.freight_cargo.size()])
	print("[HAUL] DRIVE load=%.1f speed_scale=%.2f" % [_loop.get_rover_cargo_kg(), _loop.get_rover_speed_scale()])
	_refresh_loop_visuals()
	_say("freight_load", "Freight lashed to elevator platform: %.1f kg." % _loop.get_freight_kg())
	_register_interact_points()
	_refresh_hud(true)


func _run_deposit_hopper() -> void:
	var fkg := _loop.get_freight_kg()
	var fice := _loop.get_freight_ice_kg()
	if fkg <= 0.05:
		_show_refusal_hint("NO FREIGHT ON ELEVATOR")
		return
	_loop.stockpile_kg = snappedf(_loop.stockpile_kg + fkg, 0.1)
	_loop.stockpile_ice_kg = snappedf(_loop.stockpile_ice_kg + fice, 0.1)
	_loop.freight_cargo.clear()
	print("[HAUL] DEPOSIT kg=%.1f ice=%.1f stockpile=%.1f" % [fkg, fice, _loop.stockpile_kg])
	_refresh_loop_visuals()
	if _objectives and _objectives.notify_event("haul_deposited"):
		_update_guide_light()
	_say("hopper_deposit", "Deposited %.1f kg into Deck 2 hopper. Stockpile: %.1f kg." % [fkg, _loop.stockpile_kg])
	_register_interact_points()
	_refresh_hud(true)


func _run_process_batch() -> void:
	var res := _loop.start_process_batch()
	if not bool(res.get("ok", false)):
		var rsn := str(res.get("reason", "empty"))
		print("[PROCESS] REFUSED reason=%s" % rsn)
		if rsn == "running":
			_show_refusal_hint("PROCESSING IN PROGRESS")
		elif rsn == "tank_full":
			_show_refusal_hint("TANKS FULL (%s)" % str(res.get("tank", "")).to_upper())
		else:
			_show_refusal_hint("STOCKPILE EMPTY")
		return
	_refresh_loop_visuals()
	_say("proc_start", "ISRU processor running: %.1f kg batch." % float(res["raw"]))
	_refresh_hud(true)


func _run_fill_product(prod: String) -> void:
	if _carrying_canister:
		print("[DEPOT] REFUSED reason=hands_full")
		_show_refusal_hint("HANDS FULL — UNLOAD FIRST")
		return
	var amt := 0.0
	var tank_after := 0.0
	if prod == "water":
		if _loop.tank_water_L <= 0.05:
			print("[DEPOT] REFUSED reason=tank_empty")
			_show_refusal_hint("WATER TANK EMPTY")
			return
		amt = snappedf(minf(LoopState.WATER_CANISTER_L, _loop.tank_water_L), 0.1)
		_loop.tank_water_L = maxf(0.0, snappedf(_loop.tank_water_L - amt, 0.1))
		tank_after = _loop.tank_water_L
	else:
		if _loop.tank_h2_kg <= 0.05:
			print("[DEPOT] REFUSED reason=tank_empty")
			_show_refusal_hint("H2 TANK EMPTY")
			return
		amt = snappedf(minf(LoopState.PROPELLANT_CANISTER_KG, _loop.tank_h2_kg), 0.1)
		_loop.tank_h2_kg = maxf(0.0, snappedf(_loop.tank_h2_kg - amt, 0.1))
		tank_after = _loop.tank_h2_kg
	_carry_kind = prod
	_load_kg = amt
	_carry_ice_kg = 0.0
	_carrying_canister = true
	if _carry_band_mat:
		var col := _kind_color(prod)
		_carry_band_mat.albedo_color = col; _carry_band_mat.emission = col
	if _carry_canister:
		_carry_canister.visible = true
	print("[DEPOT] FILL product=%s amount=%.1f tank_after=%.1f" % [prod, amt, tank_after])
	_refresh_loop_visuals()
	_say("depot_fill", "Filled %s canister: %.1f %s." % [prod, amt, "L" if prod == "water" else "kg"])
	_register_interact_points()
	_refresh_hud(true)


func _run_deposit_depot() -> void:
	if not _carrying_canister:
		_show_refusal_hint("NO CANISTER IN HANDS")
		return
	if player_pos.distance_to(_depot_cradle_pos) > 3.2:
		_show_refusal_hint("STEP TO DEPOSIT CRADLE")
		return
	if _carry_kind == "regolith":
		print("[DEPOT] REFUSED reason=wrong_cargo")
		_show_refusal_hint("RAW REGOLITH DOES NOT SHIP")
		return
	if _carry_kind == "water":
		_loop.depot_water_L = snappedf(_loop.depot_water_L + _load_kg, 0.1)
	else:
		_loop.depot_h2_kg = snappedf(_loop.depot_h2_kg + _load_kg, 0.1)
	_loop.depot_shipments += 1
	LoopState.session_depot_shipments = _loop.depot_shipments
	LoopState.session_depot_water_L = _loop.depot_water_L
	LoopState.session_depot_h2_kg = _loop.depot_h2_kg
	print("[DEPOT] SHIPMENT n=%d product=%s amount=%.1f depot_water=%.1f depot_h2=%.1f" % [_loop.depot_shipments, _carry_kind, _load_kg, _loop.depot_water_L, _loop.depot_h2_kg])
	_carrying_canister = false
	_load_kg = 0.0
	_carry_ice_kg = 0.0
	_carry_label = ""
	_held_loose_node = null
	if _carry_canister:
		_carry_canister.visible = false
	if _robot:
		_robot.set_carry_pose(false)
	_refresh_loop_visuals()
	if _objectives and _objectives.notify_event("depot_shipment"):
		_update_guide_light()
	if not _circuit_closed_once:
		_circuit_closed_once = true
		_say("loop_closed", "Full loop closed: prospect, extract, haul, process, deliver. Loop remains open.")
	else:
		_say("depot_banked", "Shipment #%d banked at Cargo Depot." % _loop.depot_shipments)
	_register_interact_points()
	_refresh_hud(true)


func _avail_airlock_cycle() -> bool:
	if mode != Mode.WALKING or not _on_airlock_deck or _player_deck != 2:
		return false
	if player_pos.z < AIRLOCK_INNER_Z:
		return _can_activate_hatch("airlock_inner")
	elif player_pos.z <= AIRLOCK_OUTER_Z:
		return _can_activate_hatch("airlock_outer") or _can_activate_hatch("airlock_inner")
	return _can_activate_hatch("airlock_outer")


func _run_airlock_cycle() -> void:
	if player_pos.z < AIRLOCK_INNER_Z:
		_try_activate_hatch("airlock_inner")
	elif _can_activate_hatch("airlock_outer"):
		_try_activate_hatch("airlock_outer")
	else:
		_try_activate_hatch("airlock_inner")


func _avail_extract() -> bool:
	if mode != Mode.WALKING or _on_airlock_deck or _extracting or _carrying_canister:
		return false
	for md in _survey_markers:
		if not bool(md.get("extracted", false)) and player_pos.distance_to(md["pos"] as Vector3) <= 4.5:
			return true
	return false


func _run_extract() -> void:
	for i in range(_survey_markers.size()):
		var md: Dictionary = _survey_markers[i]
		if not bool(md.get("extracted", false)) and player_pos.distance_to(md["pos"] as Vector3) <= 4.5:
			_start_extraction(i)
			return


func _on_console_action(action_id: String) -> void:
	var res := _registry.execute(action_id)
	if not bool(res.get("ok", false)):
		_show_refusal_hint(str(res.get("reason", "UNAVAILABLE")))
	_refresh_consoles_now()


func _build_console_state() -> Dictionary:
	var hs_pts: Array = []
	for hs in PROSPECT_HOTSPOTS:
		hs_pts.append(hs["pos"])
	var m_pts: Array = []
	for md in _survey_markers:
		m_pts.append(md["pos"])
	var mode_names := ["ELEVATOR", "EVA WALK", "LTV DRIVE"]
	var mode_lbl: String = ("FLOAT CABIN" if _player_deck == 0 else ("DECK 1 BERTHS" if _player_deck == 1 else "DECK 2 AIRLOCK")) if (mode == Mode.WALKING and _on_airlock_deck) else mode_names[mode]
	if _player_deck == 0 and _is_belted:
		mode_lbl = "FLOAT CABIN · BELTED"
	var p_zone := "elevator" if mode == Mode.ELEVATOR else (("float_cabin" if _player_deck == 0 else ("deck1_berths" if _player_deck == 1 else "deck2_airlock")) if _on_airlock_deck else "surface")
	var anc := _objectives.get_current_anchor() if _objectives else ""
	var o_zone := "float_cabin" if anc in ["float_console", "float_floor_hatch"] else ("deck1_berths" if anc == "deck1_floor_hatch" else ("deck2_airlock" if anc in ["airlock_inner_door", "airlock_outer_door"] else ("elevator" if anc == "elevator" else "surface")))
	var status_lvl := "nominal"
	if power_pct < 25.0 or dust_pct > 85.0:
		status_lvl = "warning"
	elif power_pct < 40.0 or dust_pct > 60.0:
		status_lvl = "caution"
	var p_state := "PRESSURIZED 101.3 KPA"
	if _airlock_cycling:
		p_state = "CYCLING (%s)" % _airlock_cycle_dir.to_upper()
	elif _outer_door_open and not _inner_door_open:
		p_state = "EQUALIZED (VACUUM)"
	return {
		"clock": "T+00:%02d:%02d" % [int(_total_t) / 60, int(_total_t) % 60],
		"status_level": status_lvl,
		"power_pct": power_pct,
		"dust_pct": dust_pct,
		"headlights": headlights_on,
		"mode_label": mode_lbl,
		"in_cabin": (_player_deck == 0 and _flight_stage == FlightStage.ORBIT_HOLD),
		"player_zone": p_zone,
		"objective_zone": o_zone,
		"inner_door_open": _inner_door_open,
		"outer_door_open": _outer_door_open,
		"airlock_pressure": p_state,
		"elev_y": elev_y,
		"elev_dir": elev_dir,
		"at_elev_bottom": _at_elev_bottom_arrival(),
		"at_elev_top": _at_elev_top_arrival(),
		"player_pos": player_pos,
		"rover_pos": rover_pos,
		"hotspots": hs_pts,
		"markers": m_pts,
		"scanner_active": scanner_active,
		"scan_conc": _scan_conc,
		"scan_trend": _scan_trend,
		"marker_count": _survey_markers.size(),
		"load_kg": _load_kg,
		"carrying": _carrying_canister,
		"extracting": _extracting,
		"site_remaining_kg": _loop.get_site_remaining(_nearest_hotspot_idx(rover_pos if mode == Mode.DRIVING else player_pos)) if (not _on_airlock_deck and _nearest_hotspot_idx(rover_pos if mode == Mode.DRIVING else player_pos) > 0) else -1.0,
		"rover_cargo_kg": _loop.get_rover_cargo_kg(),
		"rover_ice_kg": _loop.get_rover_ice_kg(),
		"rover_reg_cnt": _loop.get_rover_regolith_count(),
		"rover_prod_cnt": _loop.get_rover_product_count(),
		"stockpile_kg": _loop.stockpile_kg,
		"stockpile_ice_kg": _loop.stockpile_ice_kg,
		"processing": _loop.processing,
		"reactor_online": _loop.processing,
		"proc_elapsed": _loop.process_timer,
		"tank_water_L": _loop.tank_water_L,
		"tank_o2_kg": _loop.tank_o2_kg,
		"tank_h2_kg": _loop.tank_h2_kg,
		"depot_shipments": _loop.depot_shipments,
		"depot_water_L": _loop.depot_water_L,
		"depot_h2_kg": _loop.depot_h2_kg,
		"objective": _objectives.get_hud_line(not _on_airlock_deck) if _objectives else "",
		"voice_status": ("VOICE UNAVAILABLE — USE PALETTE" if not _voice.recognizer_available else ("LISTENING..." if _voice.listening else "PTT READY")),
		"refusal": _refusal_hint,
		"footer_note": _refusal_hint if not _refusal_hint.is_empty() else (_objectives.get_hud_line(not _on_airlock_deck) if _objectives else ""),
	}


func _get_active_consoles() -> Array:
	return []


func _refresh_consoles_now() -> void:
	_refresh_door_plates()
	for wm_entry in _world_monitors:
		var wm := wm_entry.get("mon") as WorldMonitor
		var tid := str(wm_entry.get("id", ""))
		if wm and is_instance_valid(wm):
			wm.refresh(_build_terminal_cfg(tid))
	if not _active_terminal_id.is_empty() and _active_terminal_id != "map" and _visor_state:
		_visor_state.open_panel(_build_terminal_cfg(_active_terminal_id))


func _add_terminal_bezel(parent_n: Node3D, node_name: String, term_id: String, pos: Vector3, sz: Vector2, yaw_deg: float = 0.0) -> void:
	var wm := WorldMonitor.new()
	wm.name = node_name
	wm.position = pos
	wm.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	wm.build(term_id, sz, term_id.to_upper(), "HLS SHACKLETON")
	parent_n.add_child(wm)
	_world_monitors.append({"id": term_id, "mon": wm})
	_terminal_click_targets.append({"id": term_id, "node": wm, "radius": maxf(sz.x, sz.y) * 0.65})
	wm.refresh(_build_terminal_cfg(term_id))


func _build_hopper_and_sensors() -> void:
	var h_scene: PackedScene = preload("res://hopper_drone/hopper_drone.tscn")
	_hopper_drone = h_scene.instantiate() as HopperDrone
	_hopper_drone.name = "HopperDrone"
	add_child(_hopper_drone)
	_hopper_drone.set_terrain_sampler(func(p: Vector3) -> float: return sample_terrain_y(p.x, p.z))
	_hopper_drone.set_ice_sampler(func(p: Vector3) -> float: return sample_ice_concentration(p) / 100.0)
	_hopper_drone.set_refill_points([_depot_hatch_pos, player_pos])
	_hopper_drone.prospect_ping.connect(_on_hopper_prospect_ping)
	_hopper_drone.landed.connect(func(_h: float) -> void:
		if _hopper_flying_to_target:
			_hopper_flying_to_target = false
			_hopper_drone.cut_engine()
			_hopper_drone.set_input(Vector2.ZERO, 0.0, 0.0)
			print("[HOPPER] LANDED_AT_TARGET pos=(%.1f,%.1f)" % [_hopper_drone.global_position.x, _hopper_drone.global_position.z])
	)
	_hopper_drone.deploy(Vector3(-32.0, 0.0, -189.0))

	_sensor_ghosts.clear()
	if _rover:
		_sensor_ghosts.append(SensorOutline.build_ghost_for(_rover, "VIPER ROVER", 2.2))
	if _hopper_drone:
		_sensor_ghosts.append(SensorOutline.build_ghost_for(_hopper_drone, "MNH-1 HOPPER", 1.2))
	if _reactor_yard:
		_sensor_ghosts.append(SensorOutline.build_ghost_for(_reactor_yard, "KILOPOWER REACTOR", 7.0))
	if _hls_cargo:
		_sensor_ghosts.append(SensorOutline.build_ghost_for(_hls_cargo, "CARGO STARSHIP", 6.5))
	if _hls_main:
		_sensor_ghosts.append(SensorOutline.build_ghost_for(_hls_main, "HLS SHACKLETON", 6.5))
	if _extractor_node:
		_sensor_ghosts.append(SensorOutline.build_ghost_for(_extractor_node, "EXTRACTOR RIG", 3.5))
	if _depot_node:
		_sensor_ghosts.append(SensorOutline.build_ghost_for(_depot_node, "PROCESSOR DEPOT", 4.0))
	for fl in _floodlight_nodes:
		if is_instance_valid(fl):
			_sensor_ghosts.append(SensorOutline.build_ghost_for(fl, "FLOODLIGHT TOWER", 2.8))
	for cg in _canister_group_nodes:
		if is_instance_valid(cg):
			_sensor_ghosts.append(SensorOutline.build_ghost_for(cg, "CANISTER GROUP", 1.6))
	for i in range(_fleet_rovers.size()):
		var rv := _fleet_rovers[i].get("node") as Node3D
		if rv != null and is_instance_valid(rv):
			var g := SensorOutline.build_ghost_for(rv, str(_fleet_rovers[i]["id"]), 2.2)
			g["fleet_rover_idx"] = i
			_sensor_ghosts.append(g)
	for j in range(_fleet_units.size()):
		var uo := _fleet_units[j].get("node") as Node3D
		if uo != null and is_instance_valid(uo):
			var gu := SensorOutline.build_ghost_for(uo, str(_fleet_units[j]["id"]), 1.2)
			gu["fleet_unit_idx"] = j
			_sensor_ghosts.append(gu)


func _trigger_sensor_ping() -> void:
	_sensor_ping_timer = 12.0
	for g in _sensor_ghosts:
		SensorOutline.set_ghost_alpha(g, 1.0)
	_map_sweep_pos = player_pos
	_map_sweep_time_s = _total_t
	_update_map_asset_memory()
	_tick_sensor_outlines(0.0)
	print("[SENSOR] PING assets=%d duration=12.0s sweep=(%.1f,%.1f)" % [_sensor_ghosts.size(), _map_sweep_pos.x, _map_sweep_pos.z])


func _navigate_to_scan_target(nid: String) -> void:
	if nid.is_empty() or not _scan_nav_targets.has(nid):
		return
	var td: Dictionary = _scan_nav_targets[nid]
	var tgt_node := td.get("node") as Node3D
	if tgt_node == _rover and mode == Mode.DRIVING:
		return  # Driving own rover: no-op
	var tgt_pos := tgt_node.global_position if (tgt_node != null and is_instance_valid(tgt_node)) else (td.get("pos", Vector3.ZERO) as Vector3)
	var lbl := str(td.get("label", "ASSET"))
	set_nav_world(tgt_pos, lbl, nid)
	print("[SENSOR] SCAN_NAV target=%s pos=(%.1f,%.1f) mode=%d" % [lbl, tgt_pos.x, tgt_pos.z, mode])


func _tick_sensor_outlines(dt: float) -> void:
	if _sensor_ping_timer <= 0.0:
		if panel != null and panel.has_method("set_scan_labels"):
			panel.set_scan_labels([], 0.0)
		return
	_sensor_ping_timer = maxf(0.0, _sensor_ping_timer - dt)
	var a := clampf(_sensor_ping_timer / 2.5, 0.0, 1.0) if _sensor_ping_timer < 2.5 else 1.0
	for g in _sensor_ghosts:
		SensorOutline.set_ghost_alpha(g, a)
	if panel != null and panel.has_method("set_scan_labels"):
		var cam := get_viewport().get_camera_3d()
		var vp := get_viewport()
		var items: Array = []
		_scan_nav_targets.clear()
		if cam != null and vp != null:
			var vp_sz := vp.get_visible_rect().size
			var ref_pos := player_pos
			for g_i in range(_sensor_ghosts.size()):
				var g: Dictionary = _sensor_ghosts[g_i]
				var gn := g.get("node") as Node3D
				if gn == null or not is_instance_valid(gn):
					continue
				var wp := gn.global_position + Vector3(0.0, 1.6, 0.0)
				if cam.is_position_behind(wp):
					continue
				var d_m := ref_pos.distance_to(wp)
				if d_m > 420.0:
					continue
				var sp := cam.unproject_position(wp)
				if sp.x >= 0.0 and sp.x <= vp_sz.x and sp.y >= 0.0 and sp.y <= vp_sz.y:
					var lbl_str := str(g.get("label", ""))
					if g.has("fleet_rover_idx"):
						var r_i := int(g["fleet_rover_idx"])
						if r_i >= 0 and r_i < _fleet_rovers.size():
							lbl_str = "%s · %d%%" % [str(_fleet_rovers[r_i]["id"]), roundi(float(_fleet_rovers[r_i]["charge_pct"]))]
					elif g.has("fleet_unit_idx"):
						var u_i := int(g["fleet_unit_idx"])
						if u_i >= 0 and u_i < _fleet_units.size():
							lbl_str = "%s · %d%%" % [str(_fleet_units[u_i]["id"]), roundi(float(_fleet_units[u_i]["charge_pct"]))]
					var nid := "scan_%d" % g_i
					_scan_nav_targets[nid] = {"node": gn, "pos": gn.global_position, "label": lbl_str}
					items.append({
						"text": "%s · %d M" % [lbl_str, roundi(d_m)],
						"pos": Vector2((sp.x / maxf(vp_sz.x, 1.0)) * 1600.0, (sp.y / maxf(vp_sz.y, 1.0)) * 900.0),
						"nav_id": nid,
					})
			if _lunarlink_sky != null:
				for sat in _lunarlink_sky.get_visible_satellites():
					var sp_w: Vector3 = sat["pos"]
					if cam.is_position_behind(sp_w):
						continue
					var sp := cam.unproject_position(sp_w)
					if sp.x >= 0.0 and sp.x <= vp_sz.x and sp.y >= 0.0 and sp.y <= vp_sz.y:
						items.append({
							"text": "%s · %d M" % [str(sat["name"]), roundi(ref_pos.distance_to(sp_w))],
							"pos": Vector2((sp.x / maxf(vp_sz.x, 1.0)) * 1600.0, (sp.y / maxf(vp_sz.y, 1.0)) * 900.0),
						})
		panel.set_scan_labels(items, a)


func _on_hopper_prospect_ping(world_pos: Vector3, ice: float) -> void:
	_hopper_ping_count += 1
	_hopper_last_ice = ice
	_mark_zone_scanned(world_pos, ice * 100.0)


func _mark_zone_scanned(world_pos: Vector3, conc_pct: float) -> void:
	var p2 := Vector2(world_pos.x, world_pos.z)
	for i in range(PROSPECT_HOTSPOTS.size()):
		var hp: Vector2 = PROSPECT_HOTSPOTS[i]["pos"]
		if p2.distance_to(hp) <= 36.0:
			_zone_scan_status[i] = "confirmed" if conc_pct >= 60.0 else "empty"


func _tick_hopper(_dt: float) -> void:
	if not _hopper_drone:
		return
	if not _hopper_drone.is_airborne():
		_hopper_drone.set_refill_points([_depot_hatch_pos, player_pos])
	if not _hopper_flying_to_target:
		if not _hopper_drone.is_airborne():
			_hopper_drone.set_input(Vector2.ZERO, 0.0, 0.0)
		return
	if _hopper_drone.is_crashed() or _hopper_drone.get_propellant() <= 0.1:
		_hopper_flying_to_target = false
		_hopper_drone.set_input(Vector2.ZERO, 0.0, 0.0)
		return
	var cur := _hopper_drone.global_position
	var delta_xz := Vector2(_hopper_target.x - cur.x, _hopper_target.z - cur.z)
	var dist_xz := delta_xz.length()
	var agl := _hopper_drone.get_altitude()
	var vel := _hopper_drone.get_velocity()
	var vel_xz := Vector2(vel.x, vel.z)
	var desired_v := Vector2.ZERO
	if dist_xz > 0.4:
		var dir_xz := delta_xz / dist_xz
		var max_spd := minf(7.5, sqrt(2.0 * 1.6 * maxf(0.0, dist_xz - 0.4)))
		desired_v = dir_xz * max_spd
	var move_world := Vector2(
		clampf((desired_v.x - vel_xz.x) * 0.85, -1.0, 1.0),
		clampf((desired_v.y - vel_xz.y) * 0.85, -1.0, 1.0)
	)
	var vert := 0.0
	if dist_xz < 1.8 and vel_xz.length() < 0.65:
		vert = -0.45 if agl > 2.5 else -0.25
	else:
		var target_agl := clampf(dist_xz * 0.25 + 4.5, 4.5, 25.0)
		vert = clampf((target_agl - agl) * 0.45, -0.35, 1.0)
	# Convert world XZ wish to drone-local (x=right, y=back)
	var basis_inv := _hopper_drone.global_basis.inverse()
	var wish3 := basis_inv * Vector3(move_world.x, 0.0, move_world.y)
	_hopper_drone.set_input(Vector2(clampf(wish3.x, -1.0, 1.0), clampf(wish3.z, -1.0, 1.0)), vert, 0.0)


func _raycast_terrain(ray_orig: Vector3, ray_dir: Vector3, max_dist: float) -> Dictionary:
	var dir := ray_dir.normalized()
	var prev_t := 0.5
	var prev_d := (ray_orig.y + dir.y * prev_t) - sample_terrain_y(ray_orig.x + dir.x * prev_t, ray_orig.z + dir.z * prev_t)
	var t := 2.0
	while t <= max_dist:
		var p := ray_orig + dir * t
		var d := p.y - sample_terrain_y(p.x, p.z)
		if prev_d > 0.0 and d <= 0.0:
			var lo := prev_t
			var hi := t
			for _i in range(6):
				var mid := (lo + hi) * 0.5
				var mp := ray_orig + dir * mid
				if mp.y - sample_terrain_y(mp.x, mp.z) > 0.0:
					lo = mid
				else:
					hi = mid
			var hit := ray_orig + dir * ((lo + hi) * 0.5)
			hit.y = sample_terrain_y(hit.x, hit.z)
			return {"hit": true, "pos": hit}
		prev_t = t
		prev_d = d
		t += 2.0
	return {"hit": false}


func _live_asset_positions() -> Dictionary:
	return {
		"ship_pos": _hls_main.global_position if _hls_main else Vector3.ZERO,
		"depot_pos": _hls_cargo.global_position if _hls_cargo else Vector3(-35.0, 0.0, -195.0),
		"reactor_pos": _reactor_yard.global_position if _reactor_yard else Vector3.ZERO,
		"rover_pos": rover_pos,
		"hopper_pos": _hopper_drone.global_position if _hopper_drone else Vector3.ZERO,
	}


func _update_map_asset_memory() -> void:
	var live := _live_asset_positions()
	var sweep_fresh := (_total_t - _map_sweep_time_s) <= MAP_SWEEP_TTL_S
	for k: String in live.keys():
		var lp: Vector3 = live[k]
		if not _map_asset_memory.has(k):
			_map_asset_memory[k] = {"pos": lp, "seen_s": _total_t}
		elif sweep_fresh and Vector2(lp.x - _map_sweep_pos.x, lp.z - _map_sweep_pos.z).length() <= _map_sweep_radius:
			_map_asset_memory[k] = {"pos": lp, "seen_s": _total_t}


func _ensure_topo_cache() -> void:
	if not _topo_cache.is_empty():
		return
	_topo_cache = VisorMapPanel.precompute_topo(Callable(self, "sample_terrain_y"))
	var loc: Dictionary = _topo_cache.get("local", {})
	var cra: Dictionary = _topo_cache.get("crater", {})
	print("[MAP] TOPO_CACHE local=%dx%d@%.0fm (%.1fms) crater=%dx%d@%.0fm (%.1fms)" % [
		int(loc.get("grid_n", 0)), int(loc.get("grid_n", 0)), float(loc.get("step_m", 0.0)), float(loc.get("gen_ms", 0.0)),
		int(cra.get("grid_n", 0)), int(cra.get("grid_n", 0)), float(cra.get("step_m", 0.0)), float(cra.get("gen_ms", 0.0)),
	])


func _toggle_radio_panel() -> void:
	if panel == null or panel.radio_panel == null:
		return
	var will_open := not panel.radio_panel.visible
	panel.radio_panel.visible = will_open
	if will_open and _radio != null and not _radio_started_once:
		_radio_started_once = true
		_radio.select_and_play("COUNTRY")
	_sync_radio_panel()
	_refresh_hud(true)


func _sync_radio_panel() -> void:
	if panel and panel.radio_panel and _radio:
		panel.radio_panel.sync_state(_radio.get_state())


func get_lunarlink_text() -> String:
	return _lunarlink_sky.get_link_text() if _lunarlink_sky else "LUNARLINK · NO PASS"


func get_lunarlink_sky_state() -> Dictionary:
	return _lunarlink_sky.get_sky_state() if _lunarlink_sky else {}


func set_lunarlink_sky_clock(t_s: float) -> void:
	if _lunarlink_sky:
		_lunarlink_sky.set_sky_clock(t_s)


func _build_suit_map_data(origin_pos: Vector3 = player_pos, origin_yaw: float = look_yaw) -> Dictionary:
	_ensure_topo_cache()
	_update_map_asset_memory()
	var sweep_fresh := (_total_t - _map_sweep_time_s) <= MAP_SWEEP_TTL_S
	var sw2 := Vector2(_map_sweep_pos.x, _map_sweep_pos.z)
	var zones: Array[Dictionary] = []
	for i in range(PROSPECT_HOTSPOTS.size()):
		var hs: Dictionary = PROSPECT_HOTSPOTS[i]
		var hp: Vector2 = hs["pos"]
		var z_known := sweep_fresh and hp.distance_to(sw2) <= _map_sweep_radius
		zones.append({
			"pos": hp,
			"radius": float(hs["sigma"]),
			"status": str(_zone_scan_status.get(i, "unscanned")) if z_known else "unscanned",
			"known": z_known,
		})
	var live := _live_asset_positions()
	var assets: Dictionary = {}
	for k: String in live.keys():
		var lp: Vector3 = live[k]
		var in_sweep := sweep_fresh and Vector2(lp.x - _map_sweep_pos.x, lp.z - _map_sweep_pos.z).length() <= _map_sweep_radius
		var mem: Dictionary = _map_asset_memory.get(k, {"pos": lp, "seen_s": _total_t})
		assets[k] = {
			"pos": lp if in_sweep else mem.get("pos", lp),
			"live": in_sweep,
			"age_s": 0.0 if in_sweep else maxf(0.0, _total_t - float(mem.get("seen_s", 0.0))),
		}
	var d := {
		"player_pos": origin_pos,
		"player_yaw": origin_yaw,
		"rim_radius": SOFT_BOUND_RADIUS,
		"shadow_x": SHADOW_ENTER_X,
		"zones": zones,
		"assets": assets,
		"sweep": {"pos": _map_sweep_pos, "radius": _map_sweep_radius, "fresh": sweep_fresh},
		"topo": _topo_cache,
		"lunarlink_text": get_lunarlink_text(),
		"nav": _get_nav_map_payload(origin_pos),
		"ship_pos": assets["ship_pos"]["pos"],
		"depot_pos": assets["depot_pos"]["pos"],
		"reactor_pos": assets["reactor_pos"]["pos"],
		"rover_pos": assets["rover_pos"]["pos"],
		"hopper_pos": assets["hopper_pos"]["pos"],
	}
	return d


func open_visor_terminal(term_id: String) -> void:
	_active_terminal_id = term_id
	if term_id == "map":
		if _visor_state:
			_visor_state.close_panel()
		if panel and panel.map_panel:
			panel.map_panel.open_map(_build_suit_map_data())
		return
	if panel and panel.map_panel:
		panel.map_panel.close_map()
	if _visor_state:
		_visor_state.open_panel(_build_terminal_cfg(term_id))
	if panel and panel.has_method("set_terminal_open"):
		panel.set_terminal_open(true)


func close_visor_terminal() -> void:
	_active_terminal_id = ""
	_locked_hatch_id = ""
	if panel and panel.map_panel:
		panel.map_panel.close_map()
	if _visor_state:
		_visor_state.close_panel()
	if panel and panel.has_method("set_terminal_open"):
		panel.set_terminal_open(false)


func _build_terminal_cfg(term_id: String) -> Dictionary:
	if term_id == "airlock":
		var st_txt := "CYCLING" if _airlock_cycling else ("EQUALIZED" if _outer_door_open else "SEALED")
		var st_sub := "0.0 kPa VACUUM" if _outer_door_open else "101.3 kPa"
		var st_state := "caution" if _airlock_cycling else "nominal"
		var act_step := 1 if _airlock_cycling else (2 if _outer_door_open else 0)
		return {
			"title": "AIRLOCK 1",
			"sub": "DECK 2 · CENTRED LOCK",
			"status_text": st_txt,
			"status_sub": st_sub,
			"status_state": st_state,
			"steps": ["1 · SEAL", "2 · EQUALIZE", "3 · OPEN"],
			"active_step": act_step,
			"tiles": [
				{"id": "term_cycle_airlock", "icon": "cycle", "label": "CYCLE AIRLOCK", "sub": "", "state": "primary"},
				{"id": "term_inner_hatch", "icon": "door", "label": "INNER HATCH", "sub": "OPEN" if _inner_door_open else "CLOSED", "state": "idle"},
				{"id": "term_outer_hatch", "icon": "door", "label": "OUTER HATCH", "sub": "OPEN" if _outer_door_open else "CLOSED", "state": "idle"},
				{"id": "term_crew_comms", "icon": "person", "label": "CREW COMMS", "sub": "", "state": "idle"},
			],
			"back": true,
			"note": "AIRLOCK 2 · SEALED",
		}
	elif term_id == "elevator":
		var at_top := elev_y >= ELEVATOR_TOP_Y - 0.8
		var moving := elev_dir != 0
		return {
			"title": "HLS ELEVATOR",
			"sub": "EXTERIOR RAIL · +Z",
			"status_text": "MOVING" if moving else ("TOP STOP" if at_top else "SURFACE"),
			"status_sub": "%.1f M" % elev_y,
			"status_state": "caution" if moving else "nominal",
			"tiles": [
				{"id": "term_elev_down", "icon": "drop", "label": "RIDE DOWN", "sub": "SURFACE", "state": "primary" if at_top else "idle"},
				{"id": "term_elev_up", "icon": "hop", "label": "RIDE UP", "sub": "DECK 2", "state": "primary" if not at_top else "idle"},
				{"id": "term_respawn_airlock", "icon": "door", "label": "AIRLOCK", "sub": "RESPAWN", "state": "idle"},
				{"id": "term_crew_comms", "icon": "person", "label": "CREW COMMS", "sub": "", "state": "idle"},
			],
			"back": true,
			"note": "CAPACITY: CREW + FREIGHT",
		}
	elif term_id == "processor":
		return {
			"title": "ISRU PROCESSOR",
			"sub": "DECK 2 · HOPPER & TANKS",
			"status_text": "PROCESSING" if _loop.processing else "STANDBY",
			"status_sub": "STOCK %.1f KG" % _loop.stockpile_kg,
			"status_state": "caution" if _loop.processing else "nominal",
			"tiles": [
				{"id": "term_process_batch", "icon": "gear", "label": "PROCESS", "sub": "%.1f KG" % _loop.stockpile_kg, "state": "primary"},
				{"id": "term_freight_up", "icon": "hop", "label": "FREIGHT UP", "sub": "%.1f KG" % _loop.get_freight_kg(), "state": "idle"},
				{"id": "term_deposit_hopper", "icon": "drop", "label": "DEPOSIT", "sub": "HOPPER", "state": "idle"},
				{"id": "term_fill_water", "icon": "drop", "label": "FILL H2O", "sub": "%.1f L" % _loop.tank_water_L, "state": "idle"},
				{"id": "term_fill_propellant", "icon": "bolt", "label": "FILL H2", "sub": "%.1f KG" % _loop.tank_h2_kg, "state": "idle"},
			],
			"back": true,
			"note": "O2 %.1f KG · RESIDUE %.1f KG" % [_loop.tank_o2_kg, _loop.residue_kg],
		}
	elif term_id == "depot":
		return {
			"title": "CARGO DEPOT",
			"sub": "SHACKLETON RIM · LOGISTICS",
			"status_text": "SHIPMENT %d" % _loop.depot_shipments,
			"status_sub": "H2O %.1fL · H2 %.1fKG" % [_loop.depot_water_L, _loop.depot_h2_kg],
			"status_state": "nominal",
			"tiles": [
				{"id": "term_deposit_depot", "icon": "drop", "label": "BANK LOAD", "sub": "DEPOT", "state": "primary"},
				{"id": "term_crew_comms", "icon": "person", "label": "CREW COMMS", "sub": "", "state": "idle"},
			],
			"back": true,
			"note": "SESSION LEDGER",
		}
	elif term_id == "locked":
		var obj_txt := _objectives.get_hud_line(true) if _objectives else "OBJECTIVE"
		return {
			"title": "HATCH LOCKED",
			"sub": "INTERLOCK · %s" % _locked_hatch_id.to_upper(),
			"status_text": "LOCKED",
			"status_sub": "OVERRIDE READY",
			"status_state": "caution",
			"tiles": [
				{"id": "unlock_open", "icon": "door", "label": "UNLOCK & OPEN", "sub": "", "state": "primary"},
				{"id": "term_crew_comms", "icon": "person", "label": "CREW COMMS", "sub": "", "state": "idle"},
			],
			"back": true,
			"note": obj_txt,
		}
	# ship_status
	var in_orbit := _flight_stage == FlightStage.ORBIT_HOLD
	return {
		"title": "HLS STATUS",
		"sub": "SHACKLETON RIM · OPS",
		"status_text": "ORBIT HOLD" if in_orbit else "LANDED",
		"status_sub": "ALT %.0f M" % _ship_alt_m,
		"status_state": "nominal",
		"tiles": [
			{"id": "term_begin_descent", "icon": "bolt", "label": "BEGIN DESCENT" if in_orbit else "LANDED", "sub": "", "state": "primary" if in_orbit else "disabled"},
			{"id": "term_respawn_airlock", "icon": "door", "label": "AIRLOCK", "sub": "RESPAWN", "state": "idle"},
			{"id": "term_crew_comms", "icon": "person", "label": "CREW COMMS", "sub": "", "state": "idle"},
		],
		"back": true,
		"note": "PWR %.0f%%" % power_pct,
	}


func _mount_door_plate(plate_id: String, pivot_n: Node3D, door_name: String, init_status: String, pos: Vector3, z_off: float, double_sided: bool = false, rot_deg: Vector3 = Vector3.ZERO) -> void:
	if pivot_n == null:
		return
	var arr: Array = []
	var dp := DoorPlate.new()
	dp.name = "DoorPlate_" + plate_id
	dp.position = pos + Vector3(0.0, 0.0, z_off if rot_deg.x == 0.0 else -z_off)
	dp.rotation_degrees = rot_deg
	dp.build(door_name, init_status, Vector2(0.46, 0.14), false)
	pivot_n.add_child(dp)
	arr.append(dp)
	if double_sided:
		var dpb := DoorPlate.new()
		dpb.name = "DoorPlate_" + plate_id + "_Back"
		dpb.position = pos + Vector3(0.0, 0.0, -z_off)
		dpb.rotation_degrees = Vector3(rot_deg.x, rot_deg.y + 180.0, rot_deg.z)
		dpb.build(door_name, init_status, Vector2(0.46, 0.14), false)
		pivot_n.add_child(dpb)
		arr.append(dpb)
	_door_plates[plate_id] = arr


func _refresh_door_plates() -> void:
	var statuses := {
		"inner_hatch": "OPEN" if _inner_door_open else "CLOSED",
		"outer_hatch": "OPEN" if _outer_door_open else "CLOSED",
	}
	if _float_hatch_ctrl:
		var ff_st := int(_float_hatch_ctrl.get("state"))
		statuses["float_floor"] = "OPEN" if ff_st in [2, 3, 4, 5] else "CLOSED"
	if _floor_hatch_ctrl:
		var f_st := int(_floor_hatch_ctrl.get("state"))
		statuses["deck1_floor"] = "OPEN" if f_st in [2, 3, 4, 5] else "CLOSED"
	for pid in statuses.keys():
		if _door_plates.has(pid):
			for dp in (_door_plates[pid] as Array):
				(dp as DoorPlate).set_status(str(statuses[pid]))


func _sync_companion_in_rover() -> void:
	# Kowalski holds position on foot while player drives the rover; never teleports into seat.
	if _companion:
		_companion.call("set_locomotion", 0.0)
		_companion.call("set_body_pitch", 0.0)


func _register_interact_points() -> void:
	_interact.clear_points()
	_interact.register_point(
		"reactor_charge", "PLUG IN — REACTOR CHARGE", _reactor_charge_pad_pos, 3.2,
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and player_pos.distance_to(_reactor_charge_pad_pos) <= 3.2,
		func() -> void: _toggle_reactor_charge()
	)
	_interact.register_point(
		"depot_battery_swap", "SWAP BATTERY UNIT", _depot_battery_rack_pos, 3.2,
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and player_pos.distance_to(_depot_battery_rack_pos) <= 3.2,
		func() -> void: _start_battery_swap()
	)
	_interact.register_point(
		"float_hatch_down", "CLIMB DOWN — DECK 1 BERTHS", Vector3(0.0, FLOAT_CABIN_Y, 1.10), 2.4,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 0 and not _is_belted and _flight_stage == FlightStage.LANDED and _can_activate_hatch("float_floor"),
		func() -> void:
			_try_activate_hatch("float_floor")
	)
	_interact.register_point(
		"deck1_hatch_up", "CLIMB UP — FLOAT CABIN", Vector3(0.0, DECK1_Y, 1.10), 2.4,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 1 and _can_activate_hatch("float_floor"),
		func() -> void:
			_try_activate_hatch("float_floor")
	)
	_interact.register_point(
		"deck1_hatch_down", "CLIMB DOWN — DECK 2 AIRLOCK", Vector3(0.0, DECK1_Y, 0.85), 2.2,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 1 and _can_activate_hatch("deck1_floor"),
		func() -> void:
			_try_activate_hatch("deck1_floor")
	)
	_interact.register_point(
		"deck2_hatch_up", "CLIMB UP — DECK 1 BERTHS", Vector3(0.0, ELEVATOR_TOP_Y, 1.50), 2.2,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z <= 2.35 and _can_activate_hatch("deck1_floor"),
		func() -> void:
			_try_activate_hatch("deck1_floor")
	)
	_interact.register_point(
		"airlock_inner_in", "ENTER AIRLOCK", Vector3(AIRLOCK_X, ELEVATOR_TOP_Y, AIRLOCK_INNER_Z - 0.45), 2.0,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z < AIRLOCK_INNER_Z and _can_activate_hatch("airlock_inner"),
		func() -> void:
			_try_activate_hatch("airlock_inner")
	)
	_interact.register_point(
		"airlock_inner_out", "EXIT TO DECK 2 AIRLOCK", Vector3(AIRLOCK_X, ELEVATOR_TOP_Y, AIRLOCK_INNER_Z + 0.45), 2.0,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z >= AIRLOCK_INNER_Z and _can_activate_hatch("airlock_inner"),
		func() -> void:
			_try_activate_hatch("airlock_inner")
	)
	_interact.register_point(
		"airlock_outer_out", "EXIT TO ELEVATOR DECK", Vector3(AIRLOCK_X, ELEVATOR_TOP_Y, AIRLOCK_OUTER_Z - 0.45), 2.0,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z <= AIRLOCK_OUTER_Z and _can_activate_hatch("airlock_outer"),
		func() -> void:
			_try_activate_hatch("airlock_outer")
	)
	_interact.register_point(
		"airlock_outer_in", "ENTER AIRLOCK", Vector3(AIRLOCK_X, ELEVATOR_TOP_Y, AIRLOCK_OUTER_Z + 0.65), 2.0,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and player_pos.z > AIRLOCK_OUTER_Z and _can_activate_hatch("airlock_outer"),
		func() -> void:
			_try_activate_hatch("airlock_outer")
	)
	_interact.register_point(
		"step_off_bottom", "STEP OFF — SURFACE", Vector3(0.0, sample_terrain_y(0.0, ELEVATOR_Z), ELEVATOR_Z), 2.8,
		func() -> bool: return _at_elev_bottom_arrival(),
		func() -> void:
			_step_off_elevator()
	)
	_interact.register_point(
		"step_off_top", "STEP OFF — AIRLOCK DECK", Vector3(0.0, ELEVATOR_TOP_Y, ELEVATOR_Z), 2.8,
		func() -> bool: return _at_elev_top_arrival(),
		func() -> void:
			_step_off_elevator_top()
	)
	_interact.register_point(
		"elev_down", "RIDE DOWN — SURFACE", Vector3(0.0, ELEVATOR_TOP_Y, ELEVATOR_Z), 2.6,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and elev_dir == 0 and elev_y >= ELEVATOR_TOP_Y - 0.8 and not _at_elev_top_arrival() and _is_on_platform_footprint(player_pos),
		func() -> void:
			start_elevator(-1)
	)
	_interact.register_point(
		"call_top", "CALL ELEVATOR — TOP", Vector3(-1.10, ELEVATOR_TOP_Y, 4.70), 2.6,
		func() -> bool: return mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and elev_y < ELEVATOR_TOP_Y - 0.8 and elev_dir <= 0 and player_pos.z >= 4.30,
		func() -> void:
			call_elevator("top")
	)
	_interact.register_point(
		"freight_up", "FREIGHT UP", Vector3(0.0, sample_terrain_y(0.0, ELEVATOR_Z), ELEVATOR_Z), 4.5,
		func() -> bool: return _registry.is_available("freight_up"),
		func() -> void: _registry.execute("freight_up")
	)
	_interact.register_point(
		"elev_up", "RIDE UP — AIRLOCK DECK", Vector3(0.0, sample_terrain_y(0.0, ELEVATOR_Z), ELEVATOR_Z), 2.6,
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and elev_dir == 0 and elev_y <= ELEVATOR_BOTTOM_Y + 0.8 and not _at_elev_bottom_arrival() and _is_on_platform_footprint(player_pos),
		func() -> void:
			start_elevator(1)
	)
	_interact.register_point(
		"call_bottom", "CALL ELEVATOR — SURFACE", _bot_call_world, 2.8,
		func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and elev_y > ELEVATOR_BOTTOM_Y + 0.8 and elev_dir >= 0,
		func() -> void:
			call_elevator("bottom")
	)
	for m_i in range(_survey_markers.size()):
		var m_dict: Dictionary = _survey_markers[m_i]
		var m_idx := m_i
		_interact.register_point(
			"extract_marker_%d" % m_idx, "EXTRACT REGOLITH", m_dict["pos"] as Vector3, 4.5,
			func() -> bool: return mode == Mode.WALKING and not _on_airlock_deck and not _extracting and not _carrying_canister and not _loop.is_site_depleted(int(_survey_markers[m_idx].get("hotspot", 1))),
			func() -> void:
				_start_extraction(m_idx)
		)
	if _rover:
		_interact.register_point(
			"load_rover", "LOAD ROVER", rover_pos, 4.5,
			func() -> bool: return _registry.is_available("load_rover"),
			func() -> void: _registry.execute("load_rover")
		)
		_interact.register_point(
			"unload_rover", "UNLOAD ROVER", _rover.to_global(Vector3(0.0, 0.0, 1.35)), 2.8,
			func() -> bool: return _registry.is_available("unload_rover"),
			func() -> void: _registry.execute("unload_rover")
		)
		_interact.register_point(
			"board_rover", "BOARD LTV ROVER", _rover.to_global(Vector3(-0.5, 0.0, 0.0)), 4.2,
			func() -> bool: return _registry.is_available("board_rover") and not _carrying_canister,
			func() -> void:
				_registry.execute("board_rover")
		)
	_interact.register_point(
		"deposit_hopper", "DEPOSIT — HOPPER", Vector3(2.10, ELEVATOR_TOP_Y, 2.05), 2.8,
		func() -> bool: return _registry.is_available("deposit_hopper"),
		func() -> void: _registry.execute("deposit_hopper")
	)
	_interact.register_point(
		"process_batch", "PROCESS", Vector3(2.10, ELEVATOR_TOP_Y, 0.90), 2.6,
		func() -> bool: return _registry.is_available("process_batch"),
		func() -> void: _registry.execute("process_batch")
	)
	_interact.register_point(
		"fill_water", "FILL CANISTER — WATER", Vector3(2.10, ELEVATOR_TOP_Y, 0.15), 2.4,
		func() -> bool: return _registry.is_available("fill_water"),
		func() -> void: _registry.execute("fill_water")
	)
	_interact.register_point(
		"fill_propellant", "FILL CANISTER — PROPELLANT", Vector3(2.10, ELEVATOR_TOP_Y, -0.55), 2.4,
		func() -> bool: return _registry.is_available("fill_propellant"),
		func() -> void: _registry.execute("fill_propellant")
	)
	_interact.register_point(
		"board_cargo_ship", "BOARD CARGO STARSHIP", _cargo_hatch_world_pos(), 6.5,
		func() -> bool: return _registry.is_available("board_cargo_ship"),
		func() -> void: _registry.execute("board_cargo_ship")
	)
	_interact.register_point(
		"deposit_depot", "DEPOSIT — DEPOT", _depot_cradle_pos, 3.2,
		func() -> bool: return _registry.is_available("deposit_depot"),
		func() -> void: _registry.execute("deposit_depot")
	)
	for s in _stops:
		var sid := str(s["id"])
		var s_dict: Dictionary = s
		_interact.register_point(
			"stop_" + sid, str(s["title"]), s["pos"] as Vector3, 8.5,
			func() -> bool: return not _completed_stops.has(sid) and not _on_airlock_deck,
			func() -> void:
				_complete_stop(s_dict)
		)
	_interact.register_display_anchor("float_cabin_console", Vector3(-1.35, FLOAT_CABIN_Y, -0.45), Vector3(-2.15, FLOAT_CABIN_Y + 1.48, -1.15), "float_cabin")
	_interact.register_display_anchor("cabin_deck_computer", Vector3(1.85, DECK1_Y, 0.25), Vector3(2.92, DECK1_Y + 1.38, 0.25), "deck1")
	_interact.register_display_anchor("cabin_deck_panel", Vector3(-0.32, ELEVATOR_TOP_Y, 2.22), Vector3(-1.20, ELEVATOR_TOP_Y + 1.38, 2.22), "deck2")
	_interact.register_display_anchor("airlock_chamber_console", Vector3(-0.32, ELEVATOR_TOP_Y, 3.60), Vector3(-1.22, ELEVATOR_TOP_Y + 1.35, 3.60), "deck2")


func handle_monitor_tap(mon: Node) -> bool:
	if not mon:
		return false
	var did := str(mon.get("display_id"))
	var anc := _interact.get_display_anchor(did)
	if anc.is_empty():
		return false
	var area := str(anc["area_id"])
	var same_area := (area == "deck1" and _on_airlock_deck and _player_deck == 1) or (area == "deck2" and _on_airlock_deck and _player_deck == 2)
	if same_area and player_pos.distance_to(anc["stand_pos"] as Vector3) > 0.95:
		_glide_monitor = mon
		_carry.start_glide(anc["stand_pos"] as Vector3, WALK_SPEED, did, anc["look_target"] as Vector3)
		return true
	return false


func _interact_nearest() -> void:
	if mode == Mode.ELEVATOR or _world_tap_frame == Engine.get_process_frames():
		return
	if _interact.trigger_active(player_pos, "key"):
		return
	# Fallback door open if equalized on outer/inner threshold
	if mode == Mode.WALKING and _on_airlock_deck and _player_deck == 2 and not _airlock_cycling:
		if player_pos.z < AIRLOCK_INNER_Z and not _inner_door_open and not _outer_door_open:
			_inner_door_open = true
			print("[AIRLOCK] INNER_DOOR_OPEN")
		elif player_pos.z > AIRLOCK_OUTER_Z and not _outer_door_open and not _inner_door_open:
			_outer_door_open = true
			print("[AIRLOCK] OUTER_DOOR_OPEN")


func _complete_stop(s: Dictionary) -> void:
	var sid := str(s["id"])
	var kind := str(s["kind"])
	if kind == "deploy" and mode == Mode.DRIVING:
		exit_rover()
	_completed_stops[sid] = true
	_audio.play_action()
	var mk := s.get("marker") as MeshInstance3D
	if mk:
		mk.visible = false
	if kind == "stop":
		print("[EVA] STOP id=%s" % sid)
	elif kind == "sample":
		dust_pct = minf(100.0, dust_pct + 14.0)
		print("[EVA] SAMPLE id=%s" % sid)
	elif kind == "flag":
		if _flag_group:
			_flag_group.visible = true
		print("[EVA] FLAG pos=(%.1f,%.1f,%.1f)" % [_flag_group.position.x, _flag_group.position.y, _flag_group.position.z])
	elif kind == "ice":
		dust_pct = minf(100.0, dust_pct + 12.0)
		if s.has("core") and s["core"] is MeshInstance3D:
			(s["core"] as MeshInstance3D).visible = false
		print("[EVA] ICE_SAMPLE id=%s" % sid)
	elif kind == "traverse":
		print("[EVA] TRAVERSE_STOP id=%s" % sid)
	elif kind == "deploy":
		_start_deploy_sequence()
		print("[EVA] DEPLOY id=%s" % sid)
	_say("stop_" + sid, str(s["line"]))


func _start_deploy_sequence() -> void:
	if not _deploy_pkg:
		return
	_deploy_anim_stage = "carrying"
	_deploy_anim_t = 0.0
	_deploy_pkg.visible = true
	_deploy_pkg.scale = Vector3(0.6, 0.6, 0.6)
	_deploy_pkg.position = _deploy_base_pos + Vector3(0.0, 0.85, 0.0)
	if _deploy_mast_pivot:
		_deploy_mast_pivot.rotation_degrees = Vector3(-85.0, 0.0, 0.0)
	if _robot:
		_robot.set_carry_pose(true)
	print("[DEPLOY] STAGE=carrying")


func _tick_deploy_seq(dt: float) -> void:
	if _deploy_anim_stage.is_empty() or _deploy_anim_stage == "done" or not _deploy_pkg:
		return
	_deploy_anim_t += dt
	if _deploy_anim_stage == "carrying":
		if _deploy_anim_t >= 0.55:
			_deploy_anim_stage = "setdown"
			_deploy_anim_t = 0.0
			if _robot:
				_robot.play_setdown_anim(0.55)
				_robot.set_carry_pose(false)
			print("[DEPLOY] STAGE=setdown")
	elif _deploy_anim_stage == "setdown":
		var u := clampf(_deploy_anim_t / 0.55, 0.0, 1.0)
		var sm := u * u * (3.0 - 2.0 * u)
		_deploy_pkg.position = _deploy_base_pos + Vector3(0.0, lerpf(0.85, 0.0, sm), 0.0)
		var sc := lerpf(0.6, 1.0, sm)
		_deploy_pkg.scale = Vector3(sc, sc, sc)
		if u >= 1.0:
			_deploy_anim_stage = "setup"
			_deploy_anim_t = 0.0
			if _audio:
				_audio.play_action()
			print("[DEPLOY] STAGE=setup")
	elif _deploy_anim_stage == "setup":
		var u := clampf(_deploy_anim_t / 1.10, 0.0, 1.0)
		var sm := u * u * (3.0 - 2.0 * u)
		_deploy_pkg.position = _deploy_base_pos + Vector3(0.0, lerpf(0.0, -0.04, sm), 0.0)
		if _deploy_mast_pivot:
			_deploy_mast_pivot.rotation_degrees = Vector3(lerpf(-85.0, 0.0, sm), 0.0, 0.0)
		if u >= 1.0:
			_deploy_anim_stage = "done"
			if _audio:
				_audio.play_chime()
			print("[DEPLOY] STAGE=done")


func _input(event: InputEvent) -> void:
	var prev_yaw := _look.yaw
	if _look.handle_mouse_event(event):
		look_yaw = _look.yaw
		look_pitch = _look.pitch
		if absf(look_yaw - prev_yaw) > 0.001:
			print("[SURF_DRAG_DIAG] ev=%s yaw_deg=%.1f->%.1f pitch_deg=%.1f" % [
				event.get_class(), rad_to_deg(prev_yaw), rad_to_deg(look_yaw), rad_to_deg(look_pitch)
			])
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			print("[SURF_DRAG_DIAG] lmb pressed=%s pos=(%.0f,%.0f) yaw_deg=%.1f" % [
				str(mb.pressed), mb.position.x, mb.position.y, rad_to_deg(look_yaw)
			])
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_F:
			_interact_nearest()
		elif kc == KEY_C:
			toggle_scanner()
		elif kc == KEY_B:
			drop_survey_marker()
		elif kc == KEY_L:
			toggle_headlights()
		elif kc == KEY_R:
			respawn_at_airlock("key_r")
		elif kc == KEY_M:
			if _registry: _registry.execute("menu")
		elif kc == KEY_SPACE:
			if can_hop() and _registry: _registry.execute("hop")
		elif kc == KEY_P and OS.is_debug_build():
			if _registry: _registry.execute("test_complete_phase")
		elif kc == KEY_ESCAPE and not _active_terminal_id.is_empty():
			close_visor_terminal()


func _process_script_events() -> void:
	for i in range(_script_events.size()):
		if _script_fired.has(i):
			continue
		var ev: Dictionary = _script_events[i]
		if _total_t >= float(ev.get("t", 9999.0)):
			_script_fired[i] = true
			if ev.has("elev_speed_mult"):
				elev_speed_mult = float(ev["elev_speed_mult"])
			if ev.has("teleport_walk"):
				var tp: Array = ev["teleport_walk"]
				mode = Mode.WALKING
				_on_airlock_deck = false
				player_pos = Vector3(float(tp[0]), sample_terrain_y(float(tp[0]), float(tp[1])), float(tp[1]))
			if ev.has("elev_dir"):
				start_elevator(int(ev["elev_dir"]))
			if ev.has("call_elevator"):
				call_elevator(str(ev["call_elevator"]))
			if ev.has("cycle_airlock"):
				start_airlock_cycle(str(ev["cycle_airlock"]))
			if bool(ev.get("step_off", false)):
				_step_off_elevator()
			if ev.has("walk"):
				var w: Array = ev["walk"]
				_script_walk = Vector2(float(w[0]), float(w[1]))
			if bool(ev.get("board_rover", false)):
				board_rover()
			if bool(ev.get("exit_rover", false)):
				exit_rover()
			if ev.has("drive"):
				var dv: Array = ev["drive"]
				_script_drive = Vector2(float(dv[0]), float(dv[1]))
			if ev.has("headlights"):
				headlights_on = bool(ev["headlights"])
				if _rover and mode == Mode.DRIVING:
					rover_headlights = headlights_on
					_rover.set_headlights(rover_headlights)
				if _headlamp:
					_headlamp.visible = headlights_on and mode != Mode.DRIVING
			if bool(ev.get("interact", false)):
				_interact_nearest()
			if ev.has("action"):
				_registry.execute(str(ev["action"]))
			if ev.has("hatch"):
				_try_activate_hatch(str(ev["hatch"]))
			if bool(ev.get("inject_tap", false)) and _head_rig:
				handle_world_tap(_head_rig.global_position, -_head_rig.global_basis.z.normalized())
			if ev.has("inject_drag"):
				var d_arr: Array = ev["inject_drag"]
				var p0 := Vector2(float(d_arr[0]), float(d_arr[1]))
				var p1 := Vector2(float(d_arr[2]), float(d_arr[3]))
				var mb_d := InputEventMouseButton.new()
				mb_d.button_index = MOUSE_BUTTON_LEFT; mb_d.pressed = true; mb_d.position = p0
				get_parent().call("_input", mb_d); _input(mb_d)
				var mm_d := InputEventMouseMotion.new()
				mm_d.position = p1; mm_d.relative = p1 - p0; mm_d.button_mask = MOUSE_BUTTON_MASK_LEFT
				get_parent().call("_input", mm_d); _input(mm_d)
				var mb_u := InputEventMouseButton.new()
				mb_u.button_index = MOUSE_BUTTON_LEFT; mb_u.pressed = false; mb_u.position = p1
				get_parent().call("_input", mb_u); _input(mb_u)
			if bool(ev.get("toggle_scanner", false)):
				toggle_scanner()
			if bool(ev.get("drop_marker", false)):
				drop_survey_marker()
			if ev.has("look_yaw"):
				_look.set_angles(deg_to_rad(float(ev["look_yaw"])), _look.pitch)
				look_yaw = _look.yaw
			if ev.has("look_pitch"):
				_look.set_angles(_look.yaw, deg_to_rad(float(ev["look_pitch"])))
				look_pitch = _look.pitch
			if bool(ev.get("crew_fit_test", false)):
				_fit_driver_dummy.visible = true
				_sync_companion_in_rover()
				_script_cam_override = true
				var f_pos := _rover.to_global(Vector3(0.0, 1.55, -2.55))
				_script_cam_pos = f_pos
				_script_cam_look = _rover.to_global(Vector3(0.0, 1.25, 0.05))
				print("[ROVER] CREW_FIT_CAMERA_READY")
			if bool(ev.get("clear_cam_override", false)):
				_fit_driver_dummy.visible = false
				_script_cam_override = false
			if bool(ev.get("respawn", false)):
				respawn_at_airlock(str(ev.get("reason", "script")))
			if bool(ev.get("trigger_oob", false)):
				mode = Mode.WALKING
				_on_airlock_deck = false
				player_pos = Vector3(0.0, sample_terrain_y(0.0, 0.0) - 10.0, 0.0)
			if ev.has("probe_tag"):
				var cur_p := (rover_pos + Vector3(-sin(rover_yaw), 0.0, -cos(rover_yaw)) * 1.8) if mode == Mode.DRIVING else player_pos
				var p_conc := sample_ice_concentration(cur_p)
				print("[EVA] PROBE tag=%s t=%.2f mode=%d pos=(%.1f,%.1f,%.1f) elev_y=%.1f pwr=%.1f conc=%.1f" % [
					str(ev["probe_tag"]), _total_t, mode, player_pos.x, player_pos.y, player_pos.z, elev_y, power_pct, p_conc
				])
				if mode == Mode.DRIVING:
					print("[PROSPECT] ROVER_SCAN ice=%.1f%%" % _scan_conc)


func _is_menu_open() -> bool:
	var p := get_parent()
	if p == null:
		return false
	var mo: Variant = p.get("menu_overlay")
	return mo != null and bool(mo.call("is_open"))


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_total_t += dt
	_hud_timer += dt
	_input_log_timer += dt
	_stick_log_timer += dt

	_process_script_events()

	if _wake_active:
		_tick_wakeup(dt)
		_update_head_rig()
		_update_robot_unit(dt)
		if _hud_timer >= 0.20:
			_hud_timer = 0.0
			_refresh_hud(false)
		return

	_tick_flight(dt)
	_tick_kowalski_voice()
	_tick_companion(dt)
	_tick_deploy_seq(dt)
	_sync_audio_flags()

	# Contract 1: One shared look resolver in every mode (float, descent, Deck 1, Deck 2, airlock, elevator, EVA walk, rover)
	var menu_open := _is_menu_open()
	if not menu_open:
		_look.tick_controllers(dt, _xr_right)
	look_yaw = _look.yaw
	look_pitch = _look.pitch

	if not menu_open and _stick_log_timer >= 0.5:
		var l_raw := _xr_left.get_vector2(&"primary") if _xr_left != null else Vector2.ZERO
		var r_raw := _xr_right.get_vector2(&"primary") if _xr_right != null else Vector2.ZERO
		if l_raw.length() > XR_STICK_DEADZONE or r_raw.length() > XR_STICK_DEADZONE:
			_stick_log_timer = 0.0
			print("[STICK] left=(%.2f,%.2f) right=(%.2f,%.2f) pos=(%.2f,%.2f,%.2f) deck=%d" % [
				l_raw.x, l_raw.y, r_raw.x, r_raw.y, player_pos.x, player_pos.y, player_pos.z, _player_deck
			])

	_xr_drift_vert = 0.0
	if _xr_right and _xr_right.get_is_active():
		if is_zero_g_drift():
			var r_vec := _xr_right.get_vector2(&"primary")
			if absf(r_vec.y) > XR_STICK_DEADZONE:
				_xr_drift_vert = clampf(r_vec.y, -1.0, 1.0)
		var rstick_click := _xr_right.is_button_pressed(&"primary_click")
		if rstick_click and not _xr_rstick_prev and not menu_open and can_hop():
			_registry.execute("hop")
		_xr_rstick_prev = rstick_click
		var xr_interact := _xr_right.is_button_pressed(&"ax_button") or _xr_right.is_button_pressed(&"trigger_click") or _xr_right.get_float(&"trigger") > 0.45
		if xr_interact and not _prev_xr_interact:
			_interact_nearest()
		_prev_xr_interact = xr_interact
	else:
		_prev_xr_interact = false

	var xr_menu := (_xr_left != null and _xr_left.get_is_active() and _xr_left.is_button_pressed(&"menu_button")) or (_xr_right != null and _xr_right.get_is_active() and _xr_right.is_button_pressed(&"menu_button"))
	if xr_menu and not _prev_xr_menu:
		_registry.execute("menu")
	_prev_xr_menu = xr_menu

	# XR scanner toggle (Left X or Right B) & survey marker drop (Left Y or Right grip)
	var xr_scan := (_xr_left != null and _xr_left.get_is_active() and _xr_left.is_button_pressed(&"ax_button")) or (_xr_right != null and _xr_right.get_is_active() and _xr_right.is_button_pressed(&"by_button"))
	if xr_scan and not _prev_xr_scan:
		toggle_scanner()
	_prev_xr_scan = xr_scan

	var xr_mark := (_xr_left != null and _xr_left.get_is_active() and _xr_left.is_button_pressed(&"by_button")) or (_xr_right != null and _xr_right.get_is_active() and (_xr_right.is_button_pressed(&"grip_click") or _xr_right.get_float(&"grip") > 0.55))
	if xr_mark and not _prev_xr_mark:
		drop_survey_marker()
	_prev_xr_mark = xr_mark

	for joy in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(joy, JOY_BUTTON_START):
			respawn_at_airlock("gamepad_start")

	_tick_airlock(dt)
	_tick_processor(dt)

	match mode:
		Mode.ELEVATOR:
			_tick_elevator(dt)
		Mode.WALKING:
			if elev_dir != 0:
				_tick_elevator(dt)
			_tick_walking(dt)
		Mode.DRIVING:
			if elev_dir != 0:
				_tick_elevator(dt)
			_tick_driving(dt)

	_tick_suit_and_shadow(dt)
	_tick_prospecting(dt)
	_tick_orion_overhead(dt)
	if _hls_main:
		_hls_main.visible = not (_on_airlock_deck and (_player_deck in [1, 2] and player_pos.z <= AIRLOCK_OUTER_Z))
	var in_float := _on_airlock_deck and _player_deck == 0
	var float_carrying := _hatch_carrying and _float_hatch_ctrl != null and int(_float_hatch_ctrl.get("state")) in [2, 3, 4, 5]
	var cd_node := _ship_root.get_node_or_null("HlsCabinDeck") as Node3D if _ship_root else null
	if cd_node:
		cd_node.visible = (not in_float) or float_carrying
	if _float_cabin:
		_float_cabin.visible = (_on_airlock_deck and _player_deck <= 1)
	var ad_node := _ship_root.get_node_or_null("HlsAirlockDeck") as Node3D if _ship_root else null
	if ad_node:
		ad_node.visible = not in_float
	if _hls_cargo:
		_hls_cargo.visible = not in_float
	if _reactor_yard:
		_reactor_yard.visible = not in_float
	if _viper_rover:
		_viper_rover.visible = not in_float
	if _guide_light and _guide_light.visible:
		_guide_light.scale.y = 1.0 + 0.08 * sin(_total_t * 4.0)
		if _head_rig:
			ObjectiveSystem.update_guide_fade(_guide_light, _head_rig.global_position, 1.5)
	if _click_move_beacon and _click_move_beacon.visible and _head_rig:
		ObjectiveSystem.update_guide_fade(_click_move_beacon, _head_rig.global_position, 1.5)
	if _nav_beacon and _nav_beacon.visible and _head_rig:
		ObjectiveSystem.update_guide_fade(_nav_beacon, _head_rig.global_position, 1.5)
	_tick_gamepad_look_and_buttons(dt)
	_update_robot_unit(dt)
	_update_head_rig()
	_tick_visor_probe(dt)
	_update_mirrors(dt)
	_tick_hopper(dt)
	_tick_sensor_outlines(dt)
	_tick_nav(dt)
	if _rover_tv_map != null:
		_rover_tv_map.tick_rotation(dt)
		_rover_tv_timer += dt
		if _rover_tv_timer >= 0.12:
			_rover_tv_timer = 0.0
			if not _rover_tv_map.visible:
				_rover_tv_map.open_map(_build_suit_map_data(rover_pos, rover_yaw))
			else:
				_rover_tv_map.update_map(_build_suit_map_data(rover_pos, rover_yaw))
	if _active_terminal_id == "map" and panel and panel.map_panel and panel.map_panel.visible:
		_map_refresh_timer += dt
		if _map_refresh_timer >= 0.25:
			_map_refresh_timer = 0.0
			panel.map_panel.update_map(_build_suit_map_data())
	if _visor_state != null and (_airborne or mode == Mode.ELEVATOR):
		var agl_live := get_player_agl_m()
		_visor_state.set_stat_text("alt", clampf((agl_live / 50.0) * 100.0, 0.0, 100.0), "%.1f M" % agl_live)
	if _viper_rover:
		_viper_rover.call("set_mast_pan", sin(_total_t * 0.65) * 60.0)

	if (mode == Mode.WALKING or mode == Mode.DRIVING) and _input_log_timer >= INPUT_LOG_SEC:
		_input_log_timer = 0.0
		print("[EVA] INPUT stick=(%.2f,%.2f) key=(%.2f,%.2f) pos=(%.2f,%.2f,%.2f) yaw=%.1f" % [
			_last_stick_raw.x, _last_stick_raw.y,
			_last_key_raw.x, _last_key_raw.y,
			player_pos.x, player_pos.y, player_pos.z,
			rad_to_deg(look_yaw),
		])

	if _hud_timer >= 0.20:
		_hud_timer = 0.0
		_refresh_hud(false)

	_console_timer += dt
	if _console_timer >= 0.35:
		_console_timer = 0.0
		_refresh_consoles_now()


func _build_mirror_panels() -> void:
	# Removed in 0.16.0 (no MirrorPanels or SubViewport mirror renders)
	pass


func _hide_meshes_recursive(n: Node) -> void:
	if n is MeshInstance3D or n is Label3D:
		(n as Node3D).visible = false
	for c in n.get_children():
		_hide_meshes_recursive(c)


func _log_part5_geometry_audit() -> void:
	var vol := PI * AIRLOCK_CYL_RADIUS * AIRLOCK_CYL_RADIUS * AIRLOCK_CYL_HEIGHT
	print("[GEOM] AIRLOCK_CYLINDER r=%.2f h=%.2f vol=%.2f m3" % [AIRLOCK_CYL_RADIUS, AIRLOCK_CYL_HEIGHT, vol])
	print("[GEOM] TRIS gross_added=%d gross_removed=%d net=%d" % [_part5_gross_added, _part5_gross_removed, _part5_gross_added - _part5_gross_removed])
	for dname in ["deck1", "deck2", "depot"]:
		var pass_cnt := 0
		for i in range(8):
			var a := float(i) * (TAU / 8.0)
			var p := Vector2(cos(a) * 3.5, sin(a) * 3.5)
			if p.length() <= DECK_DISC_RADIUS - 0.10:
				pass_cnt += 1
		print("[GEOM] FOOTPRINT_TEST deck=%s radius=3.50m pass=%d/8" % [dname, pass_cnt])


func _set_layer_recursive(n: Node, mask: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = mask
	for c in n.get_children():
		_set_layer_recursive(c, mask)


func _disable_shadows_all(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_disable_shadows_all(c)


func _update_mirrors(dt: float = 0.016) -> void:
	if _inner_hatch_pivot:
		_inner_hatch_pivot.rotation_degrees.y = lerpf(_inner_hatch_pivot.rotation_degrees.y, -92.0 if _inner_door_open else 0.0, clampf(dt * 8.0, 0.0, 1.0))
	if _outer_hatch_pivot:
		_outer_hatch_pivot.rotation_degrees.y = lerpf(_outer_hatch_pivot.rotation_degrees.y, -92.0 if _outer_door_open else 0.0, clampf(dt * 8.0, 0.0, 1.0))
	if _floor_hatch_pivot and _floor_hatch_ctrl:
		var fh_open := (_floor_hatch_asm != null and float(_floor_hatch_asm.call("get_open_amount")) > 0.50) or (_hatch_carrying and _player_deck >= 1)
		_floor_hatch_pivot.rotation_degrees.y = lerpf(_floor_hatch_pivot.rotation_degrees.y, -92.0 if fh_open else 0.0, clampf(dt * 8.0, 0.0, 1.0))
	if _float_hatch_pivot and _float_hatch_ctrl:
		var ffh_open := (_float_hatch_asm != null and float(_float_hatch_asm.call("get_open_amount")) > 0.50) or (_hatch_carrying and _player_deck <= 1)
		_float_hatch_pivot.rotation_degrees.y = lerpf(_float_hatch_pivot.rotation_degrees.y, -92.0 if ffh_open else 0.0, clampf(dt * 8.0, 0.0, 1.0))


func set_first_person_camera(cam: Camera3D) -> void:
	if _robot and cam:
		_robot.first_person_camera = cam
		_robot.set_first_person(true)


func get_companion_pos() -> Vector3:
	return _companion.global_position if _companion != null else Vector3.ZERO


func get_robot_yaw() -> float:
	return _robot.global_rotation.y if _robot != null else 0.0


func get_visor_probe_state() -> Dictionary:
	var crew_ref := 0
	var crew_scn := ""
	if _companion != null:
		crew_ref = int(_companion.get("probe_refresh_count"))
		var cp := _companion.get_node_or_null("VisorProbe") as Node
		if cp and cp.get_parent():
			crew_scn = str(get_name()) if cp.is_inside_tree() else ""
	return {
		"player_probe_refreshes": _visor_probe_refreshes,
		"player_probe_scene": str(get_name()) if (_player_visor_probe != null and _player_visor_probe.is_inside_tree()) else "",
		"crew_probe_refreshes": crew_ref,
		"crew_probe_scene": crew_scn,
	}


func _tick_visor_probe(dt: float) -> void:
	if _player_visor_probe == null or not _player_visor_probe.is_inside_tree():
		return
	_visor_probe_timer -= dt
	if _visor_probe_timer <= 0.0:
		_visor_probe_timer = 0.5 # 2 Hz
		_visor_probe_nudge = -_visor_probe_nudge
		var base_p := _head_rig.global_position if _head_rig != null else (player_pos + Vector3(0.0, 1.62, 0.0))
		_player_visor_probe.global_position = base_p + Vector3(0.0, 0.02 * _visor_probe_nudge, 0.0)
		_visor_probe_refreshes += 1


func _tick_gamepad_look_and_buttons(dt: float) -> void:
	if _wake_active or _is_menu_open():
		return
	var look_v := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.16)
	if look_v.length() > 0.01 and _look != null:
		_look.apply_delta(-look_v.x * dt * 2.2, -look_v.y * dt * 1.6)
		look_yaw = _look.yaw
		look_pitch = _look.pitch
	if Input.is_action_just_pressed("interact"):
		if _interact != null:
			_interact.trigger_active(player_pos, "gamepad")
	if Input.is_action_just_pressed("back"):
		if panel and panel.radio_panel and panel.radio_panel.visible:
			panel.radio_panel.visible = false
			_refresh_hud(true)
		elif not _active_terminal_id.is_empty():
			close_visor_terminal()
	if Input.is_action_just_pressed("menu"):
		if _registry:
			_registry.execute("menu")
	if mode == Mode.DRIVING and Input.is_action_just_pressed("exit_rover"):
		exit_rover()


func _update_robot_unit(dt: float) -> void:
	if _robot == null:
		return
	var ship_y := _ship_root.position.y if _ship_root else 0.0
	var rover_seated := (mode == Mode.DRIVING and _rover != null)
	var cabin_seated := (_player_deck == 0 and _is_belted)
	_robot.set_first_person(true)
	_robot.set_seated(rover_seated or cabin_seated)
	_robot.set_carry_pose(_carrying_canister and not rover_seated and not cabin_seated)
	if rover_seated:
		var sd := _rover.get_node_or_null("SeatDriver") as Node3D
		var sd_local := sd.position if sd else Vector3(-0.46, 1.0, -0.05)
		# OptimusPlayer v2 seated contract: seat top y=0.46, seat centre z=+0.43 behind origin.
		# Rover SeatDriver pan is y=0.88 (sd_local.y - 0.12), so origin y = sd_local.y - 0.58 (=0.42), z = sd_local.z - 0.43 (=-0.48).
		_robot.global_position = _rover.to_global(Vector3(sd_local.x, sd_local.y - 0.58, sd_local.z - 0.43))
		_robot.global_rotation = Vector3(0.0, rover_yaw, 0.0)
		_robot.set_move_speed(0.0)
		_robot.set_look_pitch(look_pitch)
	elif cabin_seated:
		var seat_world: Vector3 = _float_cabin.to_global(Vector3(FLOAT_SEAT_PORT_POS.x, 0.0, FLOAT_SEAT_PORT_POS.z)) if _float_cabin else (FLOAT_SEAT_PORT_POS + Vector3(0.0, ship_y, 0.0))
		_robot.global_position = seat_world
		_robot.global_rotation = Vector3(0.0, deg_to_rad(-22.0), 0.0)
		_robot.set_move_speed(0.0)
		_robot.set_look_pitch(look_pitch)
	else:
		var vel_xz := Vector2(player_vel.x, player_vel.z)
		var spd := 0.0 if (_player_deck == 0 and _flight_stage == FlightStage.ORBIT_HOLD) else vel_xz.length()
		var target_yaw := atan2(-vel_xz.x, -vel_xz.y) if spd > 0.12 else look_yaw
		var new_yaw := lerp_angle(_robot.global_rotation.y, target_yaw, clampf(dt * 14.0, 0.0, 1.0))
		_robot.global_position = player_pos + (Vector3(0.0, ship_y, 0.0) if _on_airlock_deck else Vector3.ZERO)
		_robot.global_rotation = Vector3(0.0, new_yaw, 0.0)
		_robot.set_move_speed(spd)
		_robot.set_look_pitch(look_pitch)


func _tick_airlock(dt: float) -> void:
	if _airlock_cycling:
		_airlock_cycle_timer += dt
		if _airlock_cycle_timer >= AIRLOCK_CYCLE_DUR:
			_airlock_cycling = false
			if _airlock_cycle_dir == "out":
				_outer_door_open = true
				_say("airlock_out_open", "Equalized to lunar vacuum. Outer door open.")
			else:
				_inner_door_open = true
				_say("airlock_in_open", "Cabin pressure nominal. Inner hatch open.")
			print("[AIRLOCK] CYCLE_DONE dir=%s dur=%.2fs" % [_airlock_cycle_dir, _airlock_cycle_timer])
			_release_look_lock("airlock_cycle_" + _airlock_cycle_dir)
			if _airlock_cycle_dir == "out" and _objectives and _objectives.notify_event("airlock_cycle_out_done"):
				_update_guide_light()
			_refresh_hud(true)

	# Sync door open flags from HatchTransit assemblies
	if _inner_hatch_asm and _inner_hatch_asm.has_method("get_open_amount"):
		_inner_door_open = float(_inner_hatch_asm.call("get_open_amount")) >= 0.80
	if _outer_hatch_asm and _outer_hatch_asm.has_method("get_open_amount"):
		_outer_door_open = float(_outer_hatch_asm.call("get_open_amount")) >= 0.80

	# Cycle beacon & call button glows
	if _airlock_cycle_mat:
		if _airlock_cycling:
			var pulse := 0.55 + 0.45 * sin(_total_t * 10.0)
			_airlock_cycle_mat.emission = Color(0.95, 0.58, 0.12) * pulse
		elif _outer_door_open:
			_airlock_cycle_mat.emission = Color(0.18, 0.86, 0.42)
		else:
			_airlock_cycle_mat.emission = Color(0.18, 0.72, 0.96)
	if _top_call_btn_mat:
		var top_ready := (elev_y < ELEVATOR_TOP_Y - 0.8)
		_top_call_btn_mat.emission = Color(0.20, 0.82, 0.98) if top_ready else Color(0.08, 0.18, 0.24)
	if _bot_call_btn_mat:
		var bot_ready := (elev_y > ELEVATOR_BOTTOM_Y + 0.8)
		_bot_call_btn_mat.emission = Color(0.20, 0.82, 0.98) if bot_ready else Color(0.08, 0.18, 0.24)


func _tick_processor(dt: float) -> void:
	if _reactor_yard:
		var want_on: bool = _loop.processing
		if bool(_reactor_yard.call("is_online")) != want_on:
			_reactor_yard.call("set_power_output_kw", 20.0 if want_on else 0.0)
			_reactor_yard.call("set_night_mode", want_on)
	if _proc_run_light_mat:
		if _loop.processing:
			var p := 0.55 + 0.45 * sin(_total_t * 8.0)
			_proc_run_light_mat.emission = Color(0.20, 0.92, 0.48) * p
		else:
			_proc_run_light_mat.emission = Color(0.12, 0.20, 0.26)
	if not _loop.processing:
		return
	_loop.process_timer += dt
	if _loop.process_timer >= LoopState.PROCESS_DURATION_SEC * 0.5 and not _loop.process_half_called:
		_loop.process_half_called = true
		_say("proc_half", "ISRU processor 50% complete. Meltwater and electrolysis nominal.")
	if _loop.process_timer >= LoopState.PROCESS_DURATION_SEC:
		var out := _loop.finish_process_batch()
		if _audio:
			_audio.play_chime()
		_refresh_loop_visuals()
		if _objectives and _objectives.notify_event("process_done"):
			_update_guide_light()
		_say("proc_done", "Processing complete: %.1f L water, %.1f kg O2, %.1f kg H2, %.1f kg residue." % [float(out["water"]), float(out["o2"]), float(out["h2"]), float(out["residue"])])
		_register_interact_points()
		_refresh_hud(true)


func _tick_elevator(dt: float) -> void:
	if elev_dir != 0:
		var elev_contact := (mode == Mode.ELEVATOR) or (_is_on_platform_footprint(player_pos) and absf(player_pos.y - elev_y) < 1.2)
		_audio.set_elevator(true, elev_contact)
		if mode == Mode.ELEVATOR:
			elev_ride_timer += dt * elev_speed_mult
		elev_y += float(elev_dir) * ELEVATOR_SPEED * elev_speed_mult * dt
		if elev_dir < 0 and elev_y <= ELEVATOR_BOTTOM_Y:
			elev_y = ELEVATOR_BOTTOM_Y
			elev_dir = 0
			_audio.set_elevator(false)
			if _elevator_group:
				_elevator_group.position = Vector3(0.0, elev_y, ELEVATOR_Z)
			if mode == Mode.ELEVATOR:
				mode = Mode.WALKING
				_on_airlock_deck = false
				_was_on_platform = true
				_elev_arrived_end = "bottom"
				player_pos = Vector3(0.0, ELEVATOR_BOTTOM_Y, ELEVATOR_Z)
				print("[EVA] ELEVATOR_DOWN dur=%.1fs" % elev_ride_timer)
				_say("elev_bottom", "Elevator at surface. Step off onto Shackleton rim.")
			else:
				_elev_call_target = ""
				print("[EVA] ELEVATOR_ARRIVED end=bottom")
				_say("elev_arrived_bot", "Elevator arrived at surface. Walk onto platform and press A / F to ascend.")
			_refresh_hud(true)
			return
		elif elev_dir > 0 and elev_y >= ELEVATOR_TOP_Y:
			elev_y = ELEVATOR_TOP_Y
			elev_dir = 0
			_audio.set_elevator(false)
			if _elevator_group:
				_elevator_group.position = Vector3(0.0, elev_y, ELEVATOR_Z)
			if mode == Mode.ELEVATOR:
				mode = Mode.WALKING
				_on_airlock_deck = true
				_player_deck = 2
				_was_on_platform = true
				_elev_arrived_end = "top"
				_outer_door_open = true
				_inner_door_open = false
				player_pos = Vector3(0.0, ELEVATOR_TOP_Y, ELEVATOR_Z)
				print("[EVA] ELEVATOR_UP dur=%.1fs" % elev_ride_timer)
				_say("elev_top", "Elevator at airlock deck. Step off to the deck.")
			else:
				_elev_call_target = ""
				print("[EVA] ELEVATOR_ARRIVED end=top")
				_say("elev_arrived_top", "Elevator arrived at upper airlock deck. Walk onto platform to descend.")
			_refresh_hud(true)
			return
	if mode == Mode.ELEVATOR:
		_sync_player_on_elevator()
	elif _elevator_group:
		_elevator_group.position = Vector3(0.0, elev_y, ELEVATOR_Z)


func _sync_player_on_elevator() -> void:
	if _elevator_group:
		_elevator_group.position = Vector3(0.0, elev_y, ELEVATOR_Z)
	player_pos = Vector3(-0.35, elev_y, ELEVATOR_Z)


func _tick_walking(dt: float) -> void:
	if _refusal_timer > 0.0:
		_refusal_timer = maxf(0.0, _refusal_timer - dt)
		if _refusal_timer <= 0.0:
			_refusal_hint = ""
			_refresh_hud(true)

	if _hatch_carrying or (not _active_terminal_id.is_empty() and _active_terminal_id != "map"):
		return

	if _extracting:
		if _carry.active:
			var ex_res := _carry.tick(dt, player_pos, Vector2.ZERO)
			player_pos = ex_res["pos"] as Vector3
		_extract_timer += dt
		if _scoop_rig and _scoop_rig.visible:
			_scoop_rig.rotation.y += dt * 7.5
		if _extract_timer >= 2.2:
			_extracting = false
			if _scoop_rig:
				_scoop_rig.visible = false
			var md: Dictionary = _survey_markers[_extract_marker_idx]
			var hs_n := int(md.get("hotspot", 1))
			var conc := float(md.get("conc", 0.0))
			var ext_res := _loop.extract_from_site(hs_n, _compute_extract_yield_kg(conc), conc)
			_load_kg = float(ext_res["extracted_kg"])
			_carry_ice_kg = float(ext_res["ice_kg"])
			_carry_kind = "regolith"
			var rem_kg := float(ext_res["remaining_kg"])
			if _carry_band_mat:
				_carry_band_mat.albedo_color = Color(0.22, 0.86, 1.0)
				_carry_band_mat.emission = Color(0.18, 0.78, 0.96)
			md["extracted"] = (rem_kg <= 0.001)
			var pit_n := md.get("pit_mesh", null) as MeshInstance3D
			if pit_n:
				var frac := clampf(1.0 - (rem_kg / maxf(_loop.get_site_initial(hs_n), 1.0)), 0.12, 1.0)
				pit_n.visible = true
				pit_n.scale = Vector3(0.6 + frac * 0.8, 0.5 + frac * 2.5, 0.6 + frac * 0.8)
				pit_n.position.y = -0.02 - frac * 0.08
			if rem_kg <= 0.001:
				var fmat := md.get("flag_mat", null) as StandardMaterial3D
				if fmat:
					fmat.albedo_color = Color(0.45, 0.35, 0.35)
					fmat.emission = Color(0.35, 0.16, 0.16)
					fmat.emission_energy_multiplier = 0.5
			_carrying_canister = true
			if _carry_canister:
				_carry_canister.visible = true
			if _audio:
				_audio.play_chime()
			print("[EXTRACT] LOADED kg=%.1f ice=%.1f" % [_load_kg, conc])
			print("[EXTRACT] DEPLETE site=%d extracted=%.1f remaining=%.1f" % [hs_n, _load_kg, rem_kg])
			_say("extract_loaded", "Canister loaded: %.1f kg icy regolith (%.1f%% ice). Site remaining: %.1f kg." % [_load_kg, conc, rem_kg])
			if _objectives and _objectives.notify_event("extract_loaded"):
				_update_guide_light()
			_register_interact_points()
			_refresh_hud(true)
		return

	var move_in := _gather_move_input() + _script_walk
	if _power_depleted:
		move_in = Vector2.ZERO
	if _player_deck == 0 and _is_belted:
		if move_in.length() > 0.15:
			_show_refusal_hint("SEATBELT FASTENED — UNBUCKLE TO MOVE")
		move_in = Vector2.ZERO
	if move_in.length() > 1.0:
		move_in = move_in.normalized()

	if _carry.active:
		var g_res := _carry.tick(dt, player_pos, move_in)
		player_pos = g_res["pos"] as Vector3
		if bool(g_res.get("done", false)):
			if _glide_monitor:
				_glide_monitor = null
			_refresh_hud(true)
		elif not bool(g_res.get("active", false)):
			_glide_monitor = null
		else:
			return

	if _rover_exit_latch and not _on_airlock_deck and _rover != null and player_pos.distance_to(rover_pos) > 2.8:
		_rover_exit_latch = false
	if _jetpack_recovery_timer > 0.0:
		_jetpack_recovery_timer = maxf(0.0, _jetpack_recovery_timer - dt)
		move_in = Vector2.ZERO
	var xr_jet := _xr_right != null and _xr_right.get_is_active() and (_xr_right.is_button_pressed(&"trigger_click") or _xr_right.get_float(&"trigger") > 0.55)
	var thrust_held := can_jetpack() and _jetpack_recovery_timer <= 0.0 and (_hud_drive_held == "jetpack" or Input.is_key_pressed(KEY_SPACE) or xr_jet)
	if thrust_held and not _airborne:
		_airborne = true
	if thrust_held != _jetpack_thrusting:
		_jetpack_thrusting = thrust_held
		if _audio:
			_audio.set_jetpack_active(thrust_held)
		_refresh_hud(true)
	if mode == Mode.WALKING and not _on_airlock_deck and _flight_stage == FlightStage.LANDED and not thrust_held and jetpack_propellant < 100.0:
		var near_airlock_ext := Vector2(player_pos.x, player_pos.z).distance_to(Vector2(0.0, AIRLOCK_OUTER_Z)) <= JETPACK_REFILL_RADIUS
		var near_rover := _rover != null and player_pos.distance_to(rover_pos) <= JETPACK_REFILL_RADIUS
		if near_airlock_ext or near_rover:
			jetpack_propellant = minf(100.0, jetpack_propellant + JETPACK_REFILL_RATE * dt)

	var fwd := Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))
	var right := Vector3(cos(look_yaw), 0.0, -sin(look_yaw))
	var wish := (right * move_in.x - fwd * move_in.y)
	var is_zero_g_drift := is_zero_g_drift()
	if _player_deck == 0 and not _is_belted:
		_drift_log_timer += dt
		if _drift_log_timer >= 1.0:
			_drift_log_timer = 0.0
			_log_drift_state()
	if is_zero_g_drift:
		var look_b := _look.get_basis(0.0) if _look else Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0))
		var fwd_3d := (-look_b.z).normalized()
		var right_3d := look_b.x.normalized()
		var vert_in := (1.0 if _hud_drive_held == "drift_rise" else 0.0) - (1.0 if _hud_drive_held == "drift_sink" else 0.0) + _xr_drift_vert
		var wish_3d := Vector3.ZERO
		if _click_move_active and _gather_move_input(true).length() <= 0.05 and absf(vert_in) <= 0.05:
			var to_t := _click_move_target - player_pos
			if to_t.length() <= 0.65:
				_click_move_active = false
				if _click_move_beacon:
					_click_move_beacon.visible = false
				print("[EVA] CLICKMOVE ARRIVE pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
			else:
				wish_3d = to_t.normalized()
		else:
			if absf(vert_in) > 0.05:
				_click_move_active = false
				if _click_move_beacon:
					_click_move_beacon.visible = false
			wish_3d = right_3d * move_in.x - fwd_3d * move_in.y + Vector3(0.0, vert_in, 0.0)
		if wish_3d.length() > 0.05:
			if wish_3d.length() > 1.0:
				wish_3d = wish_3d.normalized()
			wish_3d = wish_3d * (WALK_SPEED * 0.72)
			player_vel = player_vel.lerp(wish_3d, clampf(dt * 2.2, 0.0, 1.0))
		else:
			player_vel = player_vel.lerp(Vector3.ZERO, clampf(dt * 0.65, 0.0, 1.0))
		player_pos += player_vel * dt
		# Soft vertical bounds inside float cabin: floor + 0.35 m to ceiling - 0.45 m
		var y_min := FLOAT_CABIN_Y + 0.35
		var y_max := FLOAT_CABIN_Y + 4.20 - 0.45
		if player_pos.y < y_min:
			player_vel.y += (y_min - player_pos.y) * 8.0 * dt
			if player_vel.y < 0.0:
				player_vel.y = lerpf(player_vel.y, 0.0, clampf(dt * 6.0, 0.0, 1.0))
		elif player_pos.y > y_max:
			player_vel.y -= (player_pos.y - y_max) * 8.0 * dt
			if player_vel.y > 0.0:
				player_vel.y = lerpf(player_vel.y, 0.0, clampf(dt * 6.0, 0.0, 1.0))
		player_pos.y = clampf(player_pos.y, FLOAT_CABIN_Y + 0.10, FLOAT_CABIN_Y + 4.10)
		walk_bob_phase = 0.0
		if _audio:
			_audio.set_step_gated(false)
	elif _airborne:
		if thrust_held:
			var sc := maxf(_loop.get_rover_speed_scale(), 0.70)
			var raw_accel := JETPACK_ACCEL * sc
			var ground_here := sample_terrain_y(player_pos.x, player_pos.z)
			var agl := maxf(0.0, player_pos.y - ground_here)
			var ceil_t := clampf((agl - 34.0) / (JETPACK_CEIL_M - 34.0), 0.0, 1.0)
			var tilt_rad := deg_to_rad(JETPACK_TILT_DEG)
			var vert_base := raw_accel * cos(tilt_rad) if wish.length() > 0.05 else raw_accel
			var vert_accel := lerpf(vert_base, LUNAR_GRAVITY, ceil_t)
			if agl > JETPACK_CEIL_M:
				vert_accel = minf(vert_accel, LUNAR_GRAVITY * 0.5)
			if wish.length() > 0.05:
				var tilt_dir := wish.normalized()
				var horiz_accel := raw_accel * sin(tilt_rad)
				player_vel.x = clampf(player_vel.x + tilt_dir.x * horiz_accel * dt, -WALK_SPEED * 2.2, WALK_SPEED * 2.2)
				player_vel.z = clampf(player_vel.z + tilt_dir.z * horiz_accel * dt, -WALK_SPEED * 2.2, WALK_SPEED * 2.2)
			_hop_vel_y += vert_accel * dt
			jetpack_propellant = maxf(0.0, jetpack_propellant - JETPACK_BURN_RATE * dt)
			if jetpack_propellant <= 0.0:
				_refresh_hud(true)
			if agl <= 5.0:
				_jetpack_plume_timer += dt
				if _jetpack_plume_timer >= 0.12:
					_jetpack_plume_timer = 0.0
					_spawn_hop_dust(Vector3(player_pos.x, ground_here, player_pos.z))
		else:
			_jetpack_plume_timer = 0.0
			if wish.length() > 0.05:
				if wish.length() > 1.0:
					wish = wish.normalized()
				wish = wish * WALK_SPEED
				player_vel.x = lerpf(player_vel.x, wish.x, clampf(dt * 2.5, 0.0, 1.0))
				player_vel.z = lerpf(player_vel.z, wish.z, clampf(dt * 2.5, 0.0, 1.0))
		player_pos.x += player_vel.x * dt
		player_pos.z += player_vel.z * dt
		_hop_vel_y = clampf(_hop_vel_y - LUNAR_GRAVITY * dt, -JETPACK_MAX_V, JETPACK_MAX_V)
		player_pos.y += _hop_vel_y * dt
		walk_bob_phase = 0.0
		if _audio:
			_audio.set_step_gated(false)
	elif wish.length() > 0.05:
		if wish.length() > 1.0:
			wish = wish.normalized()
		var cargo_mass := _loop.get_rover_cargo_kg() if _nav_active else (_load_kg if _carrying_canister else 0.0)
		var walk_sc := maxf(0.70, 1.0 - 0.30 * clampf(cargo_mass / 200.0, 0.0, 1.0)) if (_nav_active or _carrying_canister) else 1.0
		wish = wish * (WALK_SPEED * walk_sc)
		player_vel.x = wish.x
		player_vel.z = wish.z
		player_pos.x += wish.x * dt
		player_pos.z += wish.z * dt
		walk_bob_phase += dt * 4.8
		step_audio_timer += dt
		if step_audio_timer >= 0.68:
			step_audio_timer = 0.0
			if _audio:
				_audio.play_step(true)
		if _audio:
			_audio.set_step_gated(true)
		dust_pct = minf(100.0, dust_pct + dt * 0.45)
	else:
		player_vel.x = 0.0
		player_vel.z = 0.0
		if _audio:
			_audio.set_step_gated(false)
		walk_bob_phase = move_toward(walk_bob_phase, 0.0, dt * 4.0)

	# Upper-deck / elevator continuity at y = 35.0 m (airlock deck <-> elevator platform)
	var on_plat := _is_on_platform_footprint(player_pos)
	var on_airlock := _is_on_airlock_deck_footprint(player_pos)
	if _on_airlock_deck or (elev_y >= ELEVATOR_TOP_Y - 0.8 and on_plat and player_pos.y >= ELEVATOR_TOP_Y - 4.0):
		if _shaft_cooldown > 0.0:
			_shaft_cooldown = maxf(0.0, _shaft_cooldown - dt)
		if player_pos.y < ELEVATOR_TOP_Y - 0.8:
			respawn_at_airlock("fall_recovery")
			return
		var in_shaft := (absf(player_pos.x) <= SHAFT_X_HALF and player_pos.z >= SHAFT_Z_MIN and player_pos.z <= SHAFT_Z_MAX)

		if _player_deck == 0:
			_player_vel_y = 0.0
			if _is_belted:
				player_pos = FLOAT_SEAT_PORT_POS
				player_vel = Vector3.ZERO
			else:
				var fc_r := Vector2(player_pos.x, player_pos.z)
				if fc_r.length() > 3.55:
					fc_r = fc_r.normalized() * 3.55
					player_pos.x = fc_r.x; player_pos.z = fc_r.y
				if not is_zero_g_drift:
					player_pos.y = FLOAT_CABIN_Y
			return

		# Deck 1 <-> Shaft <-> Deck 2 physical traversal (HatchTransit owns passage; open/cancelled shaft falls at 3.5 m/s^2 without firing objective)
		var floor_open := _floor_hatch_asm != null and float(_floor_hatch_asm.call("get_open_amount")) > 0.50
		if _player_deck == 1:
			if (in_shaft and floor_open) or player_pos.y < DECK1_Y - 0.12:
				player_pos.x = clampf(player_pos.x, -SHAFT_X_HALF + 0.06, SHAFT_X_HALF - 0.06)
				player_pos.z = clampf(player_pos.z, SHAFT_Z_MIN + 0.06, SHAFT_Z_MAX - 0.06)
				_player_vel_y += 3.5 * dt
				player_pos.y -= _player_vel_y * dt
				if player_pos.y <= ELEVATOR_TOP_Y:
					player_pos.y = ELEVATOR_TOP_Y
					_player_deck = 2
					_player_vel_y = 0.0
					_shaft_cooldown = 0.85
					if _look:
						_look.set_angles(PI, -0.05)
						look_yaw = _look.yaw
						look_pitch = _look.pitch
					_refresh_door_plates()
					print("[DECK] FALL_LANDED to=airlock pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
					_refresh_hud(true)
			else:
				_player_vel_y = 0.0
				var d1_r := Vector2(player_pos.x, player_pos.z)
				if d1_r.length() > DECK_DISC_RADIUS - 0.14:
					d1_r = d1_r.normalized() * (DECK_DISC_RADIUS - 0.14)
					player_pos.x = d1_r.x; player_pos.z = d1_r.y
				player_pos.y = DECK1_Y
			return

		# Keep player safely inside Round Deck 2 Disc -> Cylindrical Airlock -> Outer Apron -> Top Elevator
		var min_z := -DECK_DISC_RADIUS + 0.16
		var max_z := ELEVATOR_Z + 0.78 if (elev_y >= ELEVATOR_TOP_Y - 0.8 and (_outer_door_open or player_pos.z > AIRLOCK_OUTER_Z + 0.15)) else 4.78
		if player_pos.z >= AIRLOCK_INNER_Z and not _inner_door_open:
			min_z = AIRLOCK_INNER_Z + 0.14
		if player_pos.z <= AIRLOCK_OUTER_Z and not _outer_door_open:
			max_z = AIRLOCK_OUTER_Z - 0.14
		elif player_pos.z > AIRLOCK_OUTER_Z and not _outer_door_open:
			min_z = AIRLOCK_OUTER_Z + 0.14
		player_pos.z = clampf(player_pos.z, min_z, max_z)
		if player_pos.z < AIRLOCK_INNER_Z:
			var d2_r := Vector2(player_pos.x, player_pos.z)
			if d2_r.length() > DECK_DISC_RADIUS - 0.14:
				d2_r = d2_r.normalized() * (DECK_DISC_RADIUS - 0.14)
				player_pos.x = d2_r.x; player_pos.z = d2_r.y
		elif player_pos.z <= AIRLOCK_OUTER_Z:
			var cyl_off := Vector2(player_pos.x, player_pos.z - AIRLOCK_CYL_CENTER_Z)
			if cyl_off.length() > AIRLOCK_CYL_RADIUS - 0.16:
				cyl_off = cyl_off.normalized() * (AIRLOCK_CYL_RADIUS - 0.16)
				player_pos.x = cyl_off.x; player_pos.z = AIRLOCK_CYL_CENTER_Z + cyl_off.y
		else:
			player_pos.x = clampf(player_pos.x, -0.95, 0.95)
		if not in_shaft:
			player_pos.y = ELEVATOR_TOP_Y
		_on_airlock_deck = true
		var now_bay := (player_pos.z < AIRLOCK_INNER_Z)
		if now_bay and not _in_cabin_bay:
			print("[EVA] CABIN_ENTERED pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
		elif not now_bay and _in_cabin_bay:
			print("[EVA] AIRLOCK_ENTERED pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
		_in_cabin_bay = now_bay
		var now_plat := _is_on_platform_footprint(player_pos)
		if now_plat and not _was_on_platform:
			print("[EVA] ELEVATOR_BOARD end=top pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
			_was_on_platform = true
		elif not now_plat and _was_on_platform:
			_complete_top_exit()
		else:
			_was_on_platform = now_plat
		return

	# Surface level: soft playable perimeter & out-of-bounds rescue
	var dist_lz := Vector2(player_pos.x, player_pos.z).length()
	if dist_lz > SOFT_BOUND_RADIUS + 40.0:
		respawn_at_airlock("out_of_bounds")
		return
	if dist_lz > SOFT_BOUND_RADIUS:
		if not _bound_warned:
			_bound_warned = true
			_say("soft_bound", "Approaching local nav range limit. Turning back toward the HLS.")
		var n := Vector2(player_pos.x, player_pos.z).normalized() * SOFT_BOUND_RADIUS
		player_pos.x = n.x; player_pos.z = n.y
	elif dist_lz < SOFT_BOUND_RADIUS - 20.0:
		_bound_warned = false

	# Main HLS hull cylinder collision on the surface (blocks clipping through hull)
	if not _on_airlock_deck and not _airborne and not _is_on_platform_footprint(player_pos):
		var ship_d := Vector2(player_pos.x, player_pos.z).length()
		if ship_d < 4.65:
			var push_n := Vector2(0.0, 1.0) if ship_d < 0.01 else Vector2(player_pos.x, player_pos.z) / ship_d
			player_pos.x = push_n.x * 4.65
			player_pos.z = push_n.y * 4.65

	var ground_y := sample_terrain_y(player_pos.x, player_pos.z)
	if _hls_cargo and not _on_airlock_deck:
		var cl := _hls_cargo.to_local(player_pos)
		var cargo_d := Vector2(cl.x, cl.z).length()
		if cargo_d < 4.65:
			var push_c := Vector2(0.0, 1.0) if cargo_d < 0.01 else Vector2(cl.x, cl.z) / cargo_d
			var pushed := _hls_cargo.to_global(Vector3(push_c.x * 4.65, 0.0, push_c.y * 4.65))
			player_pos.x = pushed.x; player_pos.z = pushed.z
	if not _airborne and player_pos.y < ground_y - 4.0:
		respawn_at_airlock("fall_recovery")
		return

	# Smoothly blend deck height when walking on/off bottom elevator platform
	if on_plat and elev_y <= ELEVATOR_BOTTOM_Y + 0.8:
		player_pos.y = maxf(ground_y, elev_y)
		if not _was_on_platform:
			print("[EVA] ELEVATOR_BOARD end=bottom pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
		_was_on_platform = true
	else:
		if _airborne:
			if player_pos.y <= ground_y and _hop_vel_y > 0.0:
				player_pos.y = ground_y
			elif player_pos.y <= ground_y and _hop_vel_y <= 0.0:
				var impact_v := absf(_hop_vel_y)
				player_pos.y = ground_y
				_hop_vel_y = 0.0
				_airborne = false
				if impact_v > JETPACK_HARD_LAND_MAX:
					print("[JETPACK] CRASH impact_v=%.2f" % impact_v)
					respawn_at_airlock("jetpack_crash")
					return
				elif impact_v > JETPACK_SOFT_LAND_MAX:
					_jetpack_recovery_timer = JETPACK_HARD_RECOVER_S
					print("[JETPACK] HARD_LAND impact_v=%.2f recover=%.1fs" % [impact_v, _jetpack_recovery_timer])
				_spawn_hop_dust(player_pos)
				if _audio:
					_audio.play_step(true)
				print("[HOP] LAND pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
				_refresh_hud(true)
		else:
			player_pos.y = ground_y
		if _was_on_platform:
			_complete_bottom_exit()
		else:
			_was_on_platform = false
			if not _surface_started:
				_surface_started = true
				print("[EVA] SURFACE_START pos=(%.1f,%.1f,%.1f)" % [player_pos.x, player_pos.y, player_pos.z])


func _tick_driving(dt: float) -> void:
	if not _active_terminal_id.is_empty() and _active_terminal_id != "map":
		return
	var drv := Vector2.ZERO if _power_depleted else (_gather_move_input() + _script_drive)
	var throt := clampf(-drv.y, -1.0, 1.0)
	var steer := clampf(drv.x, -1.0, 1.0)

	var sc := _loop.get_rover_speed_scale()
	var max_spd := ROVER_MAX_SPEED * sc
	var acc := ROVER_ACCEL * sc
	if absf(throt) > 0.05:
		rover_speed = move_toward(rover_speed, throt * max_spd, acc * dt)
		if not _rover_drive_logged:
			_rover_drive_logged = true
			print("[ROVER] DRIVE_START speed_cap=%.2f" % max_spd)
	else:
		rover_speed = move_toward(rover_speed, 0.0, acc * 1.4 * dt)

	if absf(rover_speed) > 0.10:
		rover_yaw = wrapf(rover_yaw - steer * ROVER_TURN_RATE * signf(rover_speed) * dt, -PI, PI)

	var fwd := Vector3(-sin(rover_yaw), 0.0, -cos(rover_yaw))
	var next_rp := rover_pos + fwd * rover_speed * dt
	# HLS hull cylinder push-out + steep crater wall guard
	var ship_d := Vector2(next_rp.x, next_rp.z).length()
	if ship_d < 5.4:
		var push_n := Vector2(0.0, 1.0) if ship_d < 0.01 else Vector2(next_rp.x, next_rp.z) / ship_d
		next_rp.x = push_n.x * 5.4
		next_rp.z = push_n.y * 5.4
		rover_speed = minf(rover_speed, 0.2)
	var next_y := sample_terrain_y(next_rp.x, next_rp.z)
	if absf(next_y - rover_pos.y) > maxf(0.65 * absf(rover_speed) * dt + 0.12, 0.35):
		rover_speed = 0.0
	else:
		rover_pos = next_rp
		rover_pos.y = next_y

	# Align rover pitch/roll gently to local DEM slope
	var h_f := sample_terrain_y(rover_pos.x + fwd.x * 1.5, rover_pos.z + fwd.z * 1.5)
	var h_b := sample_terrain_y(rover_pos.x - fwd.x * 1.5, rover_pos.z - fwd.z * 1.5)
	var pitch_r := atan2(h_f - h_b, 3.0)

	_rover.position = rover_pos
	_rover.rotation = Vector3(pitch_r, rover_yaw, 0.0)
	_rover.set_drive(throt, steer)
	_rover.set_speed_mps(rover_speed)
	_audio.set_rover_speed(absf(rover_speed) / ROVER_MAX_SPEED, mode == Mode.DRIVING)

	player_pos = _rover.to_global((_rover.get_node("SeatDriver") as Node3D).position + Vector3(0.0, 0.0, -0.10))


func set_hud_hold(btn_id: String) -> void:
	_hud_drive_held = btn_id


func get_merged_move_input() -> Vector2:
	return _gather_move_input(true)


func _gather_move_input(manual_only: bool = false) -> Vector2:
	if _wake_active or _is_menu_open():
		_hud_drive_held = ""
		_last_stick_raw = Vector2.ZERO
		_last_key_raw = Vector2.ZERO
		return Vector2.ZERO
	var key_v := Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.16)
	if _hud_drive_held == "rover_left": key_v.x -= 1.0
	if _hud_drive_held == "rover_right": key_v.x += 1.0
	if _hud_drive_held == "rover_fwd": key_v.y -= 1.0
	if _hud_drive_held == "rover_rev": key_v.y += 1.0
	if key_v.length() > 1.0:
		key_v = key_v.normalized()

	var stick_raw := _xr_stick_test
	var stick_v := Vector2.ZERO
	if _xr_left != null:
		var xr_l := _xr_left.get_vector2(&"primary")
		if xr_l.length() > stick_raw.length():
			stick_raw = xr_l
	if stick_raw.length() > XR_STICK_DEADZONE:
		stick_v = Vector2(stick_raw.x, -stick_raw.y)
		if stick_v.length() > 1.0:
			stick_v = stick_v.normalized()

	_last_stick_raw = stick_raw
	_last_key_raw = key_v
	var manual_v := key_v + stick_v
	if manual_v.length() > 1.0:
		manual_v = manual_v.normalized()
	if manual_v.length() > 0.05:
		_cancel_click_move("manual_input")
		if _nav_has_dest:
			_cancel_nav("manual_input")
		return manual_v
	if manual_only:
		return manual_v
	if _click_move_active and mode == Mode.WALKING and not _hatch_carrying and not _extracting:
		var delta_xz := Vector2(_click_move_target.x - player_pos.x, _click_move_target.z - player_pos.z)
		if delta_xz.length() <= 1.0:
			_click_move_active = false
			if _click_move_beacon:
				_click_move_beacon.visible = false
			print("[EVA] CLICKMOVE ARRIVE pos=(%.2f,%.2f)" % [player_pos.x, player_pos.z])
			return Vector2.ZERO
		var dir_xz := delta_xz.normalized()
		var target_yaw := atan2(-dir_xz.x, -dir_xz.y)
		if _look and not _look.is_dragging():
			var yaw_diff := wrapf(target_yaw - look_yaw, -PI, PI)
			_look.set_angles(look_yaw + clampf(yaw_diff, -0.12, 0.12), _look.pitch)
			look_yaw = _look.yaw
		var fwd_xz := Vector2(-sin(look_yaw), -cos(look_yaw))
		var right_xz := Vector2(cos(look_yaw), -sin(look_yaw))
		var synth := Vector2(dir_xz.dot(right_xz), -dir_xz.dot(fwd_xz))
		if synth.length() > 1.0:
			synth = synth.normalized()
		_last_stick_raw = Vector2(synth.x, -synth.y)
		return synth
	if _nav_active and mode == Mode.WALKING and not _on_airlock_deck and not _hatch_carrying and not _extracting:
		var n_delta := Vector2(_nav_target.x - player_pos.x, _nav_target.z - player_pos.z)
		if n_delta.length() <= 3.0:
			return Vector2.ZERO
		var ndir := n_delta.normalized()
		var n_yaw := atan2(-ndir.x, -ndir.y)
		if _look and not _look.is_dragging():
			var ny_diff := wrapf(n_yaw - look_yaw, -PI, PI)
			_look.set_angles(look_yaw + clampf(ny_diff, -0.12, 0.12), _look.pitch)
			look_yaw = _look.yaw
		var nfwd := Vector2(-sin(look_yaw), -cos(look_yaw))
		var nright := Vector2(cos(look_yaw), -sin(look_yaw))
		var nsynth := Vector2(ndir.dot(nright), -ndir.dot(nfwd))
		if nsynth.length() > 1.0:
			nsynth = nsynth.normalized()
		_last_stick_raw = Vector2(nsynth.x, -nsynth.y)
		return nsynth
	if _nav_active and mode == Mode.DRIVING:
		var r_delta := Vector2(_nav_target.x - rover_pos.x, _nav_target.z - rover_pos.z)
		if r_delta.length() <= 3.0:
			return Vector2.ZERO
		var rdir := r_delta.normalized()
		var rfwd := Vector2(-sin(rover_yaw), -cos(rover_yaw))
		var rright := Vector2(cos(rover_yaw), -sin(rover_yaw))
		var ang_err := atan2(rdir.dot(rright), rdir.dot(rfwd))
		var ship_d := Vector2(rover_pos.x, rover_pos.z).length()
		if ship_d < 6.4:
			var out_n := Vector2(rover_pos.x, rover_pos.z).normalized()
			if rdir.dot(out_n) < 0.1:
				var tang := Vector2(-out_n.y, out_n.x)
				if tang.dot(rdir) < 0.0:
					tang = -tang
				ang_err = atan2(tang.dot(rright), tang.dot(rfwd))
		var steer_cmd := clampf(ang_err * 1.8, -1.0, 1.0)
		var throt_cmd := 0.55 if absf(ang_err) > 1.7 else 1.0
		var r_synth := Vector2(steer_cmd, -throt_cmd)
		_last_stick_raw = Vector2(r_synth.x, -r_synth.y)
		return r_synth
	return Vector2.ZERO


func _toggle_reactor_charge() -> void:
	if _on_airlock_deck or mode != Mode.WALKING or player_pos.distance_to(_reactor_charge_pad_pos) > 3.5:
		_show_refusal_hint("STEP TO REACTOR CHARGE PAD")
		return
	_plugged_in = not _plugged_in
	if _charge_cable:
		_charge_cable.visible = _plugged_in
	if _audio:
		_audio.play_action()
	print("[POWER] REACTOR_PLUG plugged=%s power=%.1f" % [str(_plugged_in), power_pct])
	_refresh_hud(true)


func _start_battery_swap() -> void:
	if _on_airlock_deck or mode != Mode.WALKING or player_pos.distance_to(_depot_battery_rack_pos) > 3.5:
		_show_refusal_hint("STEP TO BATTERY RACK")
		return
	if _battery_swap_timer > 0.0:
		return
	_battery_swap_timer = 1.10
	if _robot:
		_robot.play_pickup_anim(0.55)
	if _swap_unit_mesh:
		_swap_unit_mesh.visible = true
		_swap_unit_mesh.position = player_pos + Vector3(0.0, 1.05, 0.0)
	if _audio:
		_audio.play_action()
	print("[POWER] BATTERY_SWAP_START power=%.1f" % power_pct)
	_refresh_hud(true)


func _tick_suit_and_shadow(dt: float) -> void:
	var near_ship := (player_pos.distance_to(Vector3(0.0, player_pos.y, 0.0)) <= SHIP_REFILL_RADIUS)
	if _hls_cargo != null:
		near_ship = near_ship or (player_pos.distance_to(Vector3(_hls_cargo.position.x, player_pos.y, _hls_cargo.position.z)) <= SHIP_REFILL_RADIUS)
	if _plugged_in:
		if _on_airlock_deck or mode != Mode.WALKING or player_pos.distance_to(_reactor_charge_pad_pos) > 3.5:
			_plugged_in = false
			if _charge_cable:
				_charge_cable.visible = false
			print("[POWER] REACTOR_UNPLUG reason=moved_away")
		else:
			power_pct = minf(100.0, power_pct + 4.0 * dt)
			_power_depleted = false
			if _charge_cable:
				var p_a := _reactor_charge_pad_pos + Vector3(-0.45, 1.05, 0.0)
				var p_b := player_pos + Vector3(0.0, 1.05, 0.0)
				_charge_cable.visible = true
				_charge_cable.position = (p_a + p_b) * 0.5
				var diff := p_b - p_a
				var dist_c := maxf(diff.length(), 0.05)
				_charge_cable.scale = Vector3(1.0, dist_c, 1.0)
				_charge_cable.look_at_from_position(_charge_cable.position, p_b, Vector3.UP)
				_charge_cable.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	if _battery_swap_timer > 0.0:
		_battery_swap_timer = maxf(0.0, _battery_swap_timer - dt)
		var u := 1.0 - (_battery_swap_timer / 1.10)
		if _swap_unit_mesh:
			var back_p := player_pos + Vector3(0.0, 1.10, 0.0)
			var rack_p := _depot_battery_rack_pos + Vector3(0.0, 0.90, 0.0)
			var arc_t := 1.0 - absf(u * 2.0 - 1.0)
			_swap_unit_mesh.position = back_p.lerp(rack_p, arc_t) + Vector3(0.0, sin(u * PI) * 0.45, 0.0)
		if _battery_swap_timer <= 0.0:
			if _swap_unit_mesh:
				_swap_unit_mesh.visible = false
			if _robot:
				_robot.play_setdown_anim(0.45)
			power_pct = 100.0
			_power_depleted = false
			if _audio:
				_audio.play_chime()
			print("[POWER] BATTERY_SWAP_DONE power=100.0")
			_refresh_hud(true)
	if near_ship:
		power_pct = minf(100.0, power_pct + POWER_REFILL_PER_SEC * dt)
		_power_depleted = false
	elif not _plugged_in and mode != Mode.ELEVATOR:
		var p_drain := POWER_DRAIN_PER_SEC + (POWER_HEADLIGHT_EXTRA if headlights_on else 0.0)
		power_pct = maxf(0.0, power_pct - p_drain * dt)
		if power_pct <= 0.0 and not _on_airlock_deck and not _power_depleted:
			_power_depleted = true
			_plugged_in = false
			print("[POWER] DEPLETED_STANDBY")
			_refresh_hud(true)
	if mode == Mode.DRIVING and absf(rover_speed) > 0.05:
		_rover_charge_pct = maxf(0.0, _rover_charge_pct - 0.025 * dt)
	_tick_swap_fleet(dt)

	if _frost_quad:
		_frost_quad.visible = false

	if _hull_dust_mat:
		_hull_dust_mat.albedo_color = Color(0.38, 0.39, 0.41, clampf(dust_pct / 100.0 * 0.55, 0.0, 0.55))

	# Shadow boundary detection (EVA-3)
	var now_shadow := (player_pos.x >= SHADOW_ENTER_X)
	if now_shadow and not in_shadow:
		in_shadow = true
		if not headlights_on:
			headlights_on = true
			if _headlamp:
				_headlamp.visible = true
		print("[EVA] SHADOW_ENTER pos=(%.1f,%.1f,%.1f)" % [player_pos.x, player_pos.y, player_pos.z])
		_say("shadow_enter", "Permanent shadow boundary crossed. Unit headlamp active. Engage scanner to prospect for ice.")
	elif not now_shadow and in_shadow:
		in_shadow = false
		print("[EVA] SHADOW_EXIT pos=(%.1f,%.1f,%.1f)" % [player_pos.x, player_pos.y, player_pos.z])
		_say("shadow_exit", "Back in polar sunlight on the Shackleton rim.")

	# Smoothly dim sunlight & ambient when inside permanent shadow
	var sh_blend := clampf((player_pos.x - (SHADOW_ENTER_X - 25.0)) / 30.0, 0.0, 1.0)
	if _sun_light:
		_sun_light.light_energy = lerpf(1.45, 0.04, sh_blend)
	if _env:
		_env.ambient_light_energy = lerpf(0.42, 0.05, sh_blend)


func _tick_orion_overhead(dt: float) -> void:
	if not _orion_pass:
		return
	if in_shadow or _orion_radio_fired:
		_orion_pass.visible = true
		_orion_pass_t += dt * 0.04
		var u := fmod(_orion_pass_t, 1.0)
		_orion_pass.position = Vector3(lerpf(-600.0, 900.0, u), 950.0, lerpf(-450.0, 200.0, u))
		if in_shadow and not _orion_radio_fired:
			_orion_radio_fired = true
			_say("orion_overhead", "Orion overhead in LLO — automated relay copies beacon from the dark floor.")


func _update_head_rig() -> void:
	if not _head_rig:
		return
	if _script_cam_override:
		_head_rig.position = _script_cam_pos
		_head_rig.look_at(_script_cam_look, Vector3.UP)
		camera_anchor = _script_cam_pos
		camera_look_at = _script_cam_look
		return

	var eye_pos := _robot.to_global(_robot.get_eye_position(look_pitch)) if _robot != null else (player_pos + Vector3(0.0, 0.75 if mode == Mode.DRIVING else 1.65, 0.0))
	var yaw_tot := rover_yaw if mode == Mode.DRIVING else 0.0
	var b := _look.get_basis(yaw_tot)
	_head_rig.global_transform = Transform3D(b, eye_pos)
	camera_anchor = eye_pos
	camera_look_at = eye_pos + (-b.z * 30.0)
	if _cam_origin and _cam_node:
		sync_camera_origin(_cam_origin, _cam_node)

	# Aim headlamp & terrain shader cone from actual camera global transform (XR headset pose or desktop fallback)
	var lamp_xform: Transform3D = _cam_node.global_transform if (_cam_node != null and _cam_node.is_inside_tree()) else _head_rig.global_transform
	if _headlamp:
		_headlamp.global_transform = lamp_xform
	if panel:
		var fit_s := 1.0
		var fit_cam: Camera3D = _cam_node if (_cam_node != null and _cam_node.is_inside_tree()) else get_viewport().get_camera_3d()
		if fit_cam != null and fit_cam.get_viewport() != null:
			var vp_sz := fit_cam.get_viewport().get_visible_rect().size
			var aspect := vp_sz.x / maxf(vp_sz.y, 1.0)
			var d := 0.94
			var vis_h := 2.0 * d * tan(deg_to_rad(fit_cam.fov) * 0.5)
			var vis_w := vis_h * aspect
			fit_s = minf(1.0, minf(0.94 * vis_w / maxf(panel.panel_size.x, 0.01), 0.94 * vis_h / maxf(panel.panel_size.y, 0.01)))
		hud_fit_scale = fit_s
		panel.global_transform = lamp_xform * Transform3D(Basis.IDENTITY.scaled(Vector3(fit_s, fit_s, 1.0)), Vector3(0.0, 0.0, -0.94))
	var lamp_active := 1.0 if (headlights_on or in_shadow) else 0.0
	if _terrain_mat:
		_terrain_mat.set_shader_parameter("lamp_on", lamp_active)
		_terrain_mat.set_shader_parameter("lamp_pos", lamp_xform.origin)
		_terrain_mat.set_shader_parameter("lamp_dir", -lamp_xform.basis.z)


func _update_guide_light() -> void:
	if _guide_light:
		_guide_light.visible = false


func get_interact_highlight_count() -> int:
	var count := 0
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == "DiegeticGuideLight" and n is Node3D and (n as Node3D).visible:
			count += 1
		for ch in n.get_children():
			stack.append(ch)
	return count


func get_rover_tv_map_state() -> Dictionary:
	var has_tex := (_rover != null and _rover.display_material != null and _rover.display_material.albedo_texture != null)
	var mc := _rover_tv_map.get_marker_count() if _rover_tv_map != null else 0
	var rm := _rover_tv_map.get_range_mode() if _rover_tv_map != null else ""
	return {
		"has_texture": has_tex,
		"marker_count": mc,
		"range_mode": rm,
		"nav": _get_nav_map_payload(rover_pos),
	}


func _build_monochrome_ring() -> Node3D:
	var root := Node3D.new()
	var halo_mat := StandardMaterial3D.new()
	halo_mat.albedo_color = Color(0.85, 0.88, 0.92, 0.28)
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.emission_enabled = true
	halo_mat.emission = Color(0.88, 0.90, 0.95)
	halo_mat.emission_energy_multiplier = 0.8
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var halo := MeshInstance3D.new()
	var hm := TorusMesh.new()
	hm.inner_radius = 0.42
	hm.outer_radius = 0.62
	hm.rings = 24
	hm.ring_segments = 8
	halo.mesh = hm
	halo.scale = Vector3(1.0, 0.15, 1.0)
	halo.material_override = halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)

	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.96, 0.98, 1.0, 0.94)
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 1.0, 1.0)
	core_mat.emission_energy_multiplier = 1.4
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var core := MeshInstance3D.new()
	var cm := TorusMesh.new()
	cm.inner_radius = 0.48
	cm.outer_radius = 0.56
	cm.rings = 24
	cm.ring_segments = 8
	core.mesh = cm
	core.scale = Vector3(1.0, 0.15, 1.0)
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	return root


func _get_nav_map_payload(origin_pos: Vector3 = player_pos) -> Dictionary:
	if not _nav_has_dest:
		return {"has_dest": false, "status": _nav_status}
	var d := Vector2(_nav_target.x - origin_pos.x, _nav_target.z - origin_pos.z).length()
	var st := _nav_status
	if _nav_active:
		if mode == Mode.DRIVING or (mode == Mode.WALKING and not _on_airlock_deck):
			st = "NAV · %s · %d M" % [_nav_label, roundi(d)]
		else:
			st = "NAV · %s · %d M (ON FOOT)" % [_nav_label, roundi(d)]
	return {
		"has_dest": true,
		"active": _nav_active,
		"pos": _nav_target,
		"label": _nav_label,
		"marker_key": _nav_marker_key,
		"dist_m": d,
		"status": st,
	}


func set_nav_from_map(marker_key: String, px: Vector2) -> void:
	if not marker_key.is_empty():
		var live := _live_asset_positions()
		if live.has(marker_key):
			var lbl_map := {
				"ship_pos": "SHIP",
				"depot_pos": "DEPOT",
				"reactor_pos": "REACTOR",
				"rover_pos": "ROVER",
				"hopper_pos": "HOPPER",
			}
			set_nav_world(live[marker_key], str(lbl_map.get(marker_key, "ASSET")), marker_key)
			return
	if panel and panel.map_panel:
		if panel.map_panel.get_range_mode() != VisorMapPanel.RANGE_LOCAL:
			_show_refusal_hint("NAV SETPOINTS LOCAL RANGE ONLY")
			return
		var wp2: Vector2 = panel.map_panel.map_px_to_world(px)
		var wy := sample_terrain_y(wp2.x, wp2.y)
		set_nav_world(Vector3(wp2.x, wy, wp2.y), "WAYPOINT", "")


func set_nav_world(pos: Vector3, label: String = "DEST", marker_key: String = "") -> void:
	_cancel_click_move("nav_set")
	_nav_has_dest = true
	_nav_active = true
	_nav_marker_key = marker_key
	_nav_target = Vector3(pos.x, sample_terrain_y(pos.x, pos.z), pos.z)
	_nav_label = label
	var ref_p := rover_pos if mode == Mode.DRIVING else player_pos
	var dist_m := Vector2(_nav_target.x - ref_p.x, _nav_target.z - ref_p.z).length()
	_nav_best_dist = dist_m
	_nav_stuck_timer = 0.0
	_nav_status_timer = 0.0
	if _nav_beacon:
		_nav_beacon.visible = false
	_nav_status = "NAV · %s · %d M" % [_nav_label, roundi(dist_m)] if (mode == Mode.DRIVING or (mode == Mode.WALKING and not _on_airlock_deck)) else "NAV · %s · %d M (ON FOOT)" % [_nav_label, roundi(dist_m)]
	if _nav_beacon:
		_nav_beacon.position = _nav_target + Vector3(0.0, 0.05, 0.0)
		_nav_beacon.visible = true
	if panel and panel.map_panel and panel.map_panel.visible:
		panel.map_panel.update_map(_build_suit_map_data())
	if panel and panel.has_method("set_nav_readout"):
		panel.set_nav_readout(_nav_status)
	print("[NAV] SET label=%s target=(%.1f,%.1f) dist=%.1f" % [_nav_label, _nav_target.x, _nav_target.z, dist_m])


func _cancel_nav(reason: String) -> void:
	if not _nav_has_dest and not _nav_active:
		return
	_nav_has_dest = false
	_nav_active = false
	_nav_marker_key = ""
	_nav_stuck_timer = 0.0
	_nav_status = ""
	_nav_status_timer = 0.0
	if _nav_beacon:
		_nav_beacon.visible = false
	if panel and panel.has_method("set_nav_readout"):
		panel.set_nav_readout("")
	if panel and panel.map_panel and panel.map_panel.visible:
		panel.map_panel.update_map(_build_suit_map_data())
	print("[NAV] CANCELLED reason=%s" % reason)


func _tick_nav(dt: float) -> void:
	if _nav_status_timer > 0.0:
		_nav_status_timer -= dt
		if _nav_status_timer <= 0.0:
			_nav_status = ""
			if panel and panel.has_method("set_nav_readout"):
				panel.set_nav_readout("")
	if not _nav_has_dest:
		return
	if not _nav_marker_key.is_empty():
		var live := _live_asset_positions()
		if live.has(_nav_marker_key):
			_nav_target = live[_nav_marker_key]
			if _nav_beacon:
				_nav_beacon.position = _nav_target + Vector3(0.0, 0.05, 0.0)
	var ref_pos := rover_pos if mode == Mode.DRIVING else player_pos
	var cur_dist := Vector2(_nav_target.x - ref_pos.x, _nav_target.z - ref_pos.z).length()
	if _nav_active and (mode == Mode.DRIVING or (mode == Mode.WALKING and not _on_airlock_deck and not _hatch_carrying and not _extracting)):
		if cur_dist <= 3.0:
			_nav_active = false
			_nav_has_dest = false
			_nav_status = "NAV · ARRIVED"
			_nav_status_timer = 4.0
			if _nav_beacon:
				_nav_beacon.visible = false
			print("[NAV] ARRIVED pos=(%.1f,%.1f)" % [ref_pos.x, ref_pos.z])
		else:
			_nav_status = "NAV · %s · %d M" % [_nav_label, roundi(cur_dist)]
			if cur_dist < _nav_best_dist - 0.35:
				_nav_best_dist = cur_dist
				_nav_stuck_timer = 0.0
			else:
				_nav_stuck_timer += dt
				if _nav_stuck_timer >= 5.0:
					_nav_active = false
					_nav_has_dest = false
					_nav_status = "NAV · BLOCKED"
					_nav_status_timer = 5.0
					if _nav_beacon:
						_nav_beacon.visible = false
					print("[NAV] BLOCKED pos=(%.1f,%.1f) dist=%.1f" % [ref_pos.x, ref_pos.z, cur_dist])
	else:
		_nav_status = "NAV · %s · %d M (ON FOOT)" % [_nav_label, roundi(cur_dist)]
	if panel and panel.has_method("set_nav_readout"):
		panel.set_nav_readout(_nav_status)


func get_nav_state() -> Dictionary:
	return _get_nav_map_payload(rover_pos if mode == Mode.DRIVING else player_pos)


func get_hud_ctrl_screen_pos(ctrl_id: String) -> Vector2:
	if panel == null:
		return Vector2(-1.0, -1.0)
	var uv: Vector2 = panel.get_chip_uv(ctrl_id)
	if uv.x < 0.0:
		return Vector2(-1.0, -1.0)
	var psize: Vector2 = panel.panel_size
	var wpt: Vector3 = panel.to_global(Vector3((uv.x - 0.5) * psize.x, (0.5 - uv.y) * psize.y, 0.0))
	var cam := get_viewport().get_camera_3d()
	return cam.unproject_position(wpt) if cam != null else Vector2(-1.0, -1.0)


func _removed_guide_light_tail() -> void:
	if not _guide_light or not _objectives:
		return
	var anc := _objectives.get_current_anchor()
	if anc == "float_console":
		_guide_light.visible = false
	elif anc == "float_floor_hatch":
		_guide_light.visible = (_flight_stage == FlightStage.LANDED)
		_guide_light.position = Vector3(0.0, FLOAT_CABIN_Y + 0.02, 1.10)
	elif anc == "deck1_floor_hatch":
		_guide_light.visible = true
		_guide_light.position = Vector3(0.0, DECK1_Y + 0.02, 1.50)
	elif anc == "airlock_inner_door":
		_guide_light.visible = true
		_guide_light.position = Vector3(AIRLOCK_X, ELEVATOR_TOP_Y + 0.02, AIRLOCK_INNER_Z)
	elif anc == "elevator_platform":
		_guide_light.visible = true
		_guide_light.position = Vector3(0.0, elev_y + 0.02, ELEVATOR_Z)
	elif anc == "shadow_entry_point":
		_guide_light.visible = true
		_guide_light.position = Vector3(SHADOW_ENTER_X, sample_terrain_y(SHADOW_ENTER_X, 14.0) + 0.05, 14.0)
	elif anc == "marked_hotspot":
		var best_p := Vector3(PROSPECT_HOTSPOTS[0]["pos"].x, sample_terrain_y(PROSPECT_HOTSPOTS[0]["pos"].x, PROSPECT_HOTSPOTS[0]["pos"].y), PROSPECT_HOTSPOTS[0]["pos"].y)
		var best_d := INF
		for md in _survey_markers:
			var hs_id := int(md.get("hotspot", 1))
			if not _loop.is_site_depleted(hs_id):
				var mp := md["pos"] as Vector3
				var d := player_pos.distance_to(mp)
				if d < best_d:
					best_d = d; best_p = mp
		_guide_light.visible = true
		_guide_light.position = best_p + Vector3(0.0, 0.05, 0.0)
	elif anc == "rover_load":
		_guide_light.visible = true
		_guide_light.position = rover_pos + Vector3(0.0, 0.85, 0.0)
	elif anc == "hopper_bin":
		_guide_light.visible = true
		if _on_airlock_deck:
			_guide_light.position = Vector3(2.10, ELEVATOR_TOP_Y + 0.85, 2.05)
		else:
			_guide_light.position = Vector3(0.0, sample_terrain_y(0.0, ELEVATOR_Z) + 0.25, ELEVATOR_Z)
	elif anc == "deck2_processor":
		_guide_light.visible = true
		_guide_light.position = Vector3(2.10, ELEVATOR_TOP_Y + 0.85, 0.90)
	elif anc == "depot_target":
		_guide_light.visible = true
		if _on_airlock_deck and not _carrying_canister:
			_guide_light.position = Vector3(1.12, ELEVATOR_TOP_Y + 0.85, 2.95)
		elif _carrying_canister:
			_guide_light.position = _depot_cradle_pos
		else:
			_guide_light.position = rover_pos + Vector3(0.0, 0.85, 0.0)
	else:
		_guide_light.visible = false


func _physics_process(_delta: float) -> void:
	if _player_proxy and not _hatch_carrying:
		_player_proxy.global_position = player_pos


func _connect_hatch_signals(hatch_name: String, ctrl: Node3D) -> void:
	if not ctrl:
		return
	ctrl.connect("transit_started", func(from_id: String, to_id: String) -> void:
		print("[HATCH] STARTED hatch=%s from=%s to=%s" % [hatch_name, from_id, to_id])
		_refresh_hud(true)
	)
	ctrl.connect("cue", func(cue_name: String) -> void:
		print("[HATCH] CUE hatch=%s cue=%s" % [hatch_name, cue_name])
		if _audio:
			if cue_name == "arrive":
				_audio.play_chime()
			else:
				_audio.play_action()
	)
	ctrl.connect("transit_completed", func(to_id: String) -> void:
		print("[HATCH] COMPLETED hatch=%s to=%s" % [hatch_name, to_id])
		_hatch_needs_exit[hatch_name] = true
		if hatch_name == "float_floor":
			if to_id == "cabin_deck":
				_player_deck = 1
				if _look:
					_look.set_angles(PI, -0.10)
					look_yaw = _look.yaw
					look_pitch = _look.pitch
				_refresh_door_plates()
				print("[DECK] TRANSIT from=float_cabin to=cabin_deck pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
				if _objectives and _objectives.notify_event("deck_transit_deck1"):
					_update_guide_light()
				_say("deck1_from_float", "Deck 1 berths. Take the floor hatch down to Deck 2 airlock.")
			elif to_id == "float_cabin":
				_player_deck = 0
				if _look:
					_look.set_angles(0.0, -0.04)
					look_yaw = _look.yaw
					look_pitch = _look.pitch
				_refresh_door_plates()
				print("[DECK] TRANSIT from=cabin_deck to=float_cabin pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
				_say("float_arrive", "Returned to the Float Cabin.")
		elif hatch_name == "deck1_floor":
			if to_id == "airlock_deck":
				_player_deck = 2
				if _look:
					_look.set_angles(PI, -0.05)
					look_yaw = _look.yaw
					look_pitch = _look.pitch
				_refresh_door_plates()
				print("[DECK] TRANSIT from=cabin to=airlock pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
				if _objectives and _objectives.notify_event("deck_transit_airlock"):
					_update_guide_light()
				_say("deck2_arrive", "Deck 2 airlock. Follow the lit frame forward to the airlock.")
			elif to_id == "cabin_deck":
				_player_deck = 1
				print("[DECK] TRANSIT from=airlock to=cabin pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
				_say("deck1_arrive", "Returned to Deck 1 berths.")
		elif hatch_name == "airlock_inner":
			if to_id == "airlock":
				_airlock_inner_entered = true
				_release_look_lock("airlock_inner_deposit")
				_say("airlock_entered", "Airlock inner hatch sealed. Proceed to outer hatch.")
			else:
				_release_look_lock("airlock_inner_exit")
				_say("airlock_in_open", "Cabin bay entered. Inner hatch sealed.")
			if _unlocked_hatches.get("airlock_inner", false) and _objectives:
				_unlocked_hatches.erase("airlock_inner")
				_reconcile_objectives_to(3)
		elif hatch_name == "airlock_outer":
			if to_id == "elevator_deck":
				_release_look_lock("airlock_outer_exit")
				if _objectives and _objectives.notify_event("airlock_cycle_out_done"):
					_update_guide_light()
				_say("airlock_out_open", "Equalized to lunar vacuum. Outer hatch sealed. Proceed to elevator.")
			else:
				_release_look_lock("airlock_outer_deposit")
				_say("airlock_reenter", "Returned to airlock. Outer hatch sealed.")
			if _unlocked_hatches.get("airlock_outer", false) and _objectives:
				_unlocked_hatches.erase("airlock_outer")
				_reconcile_objectives_to(4)
		if hatch_name == "deck1_floor" and _unlocked_hatches.get("deck1_floor", false) and _objectives:
			_unlocked_hatches.erase("deck1_floor")
			_reconcile_objectives_to(3)
		_refresh_hud(true)
	)


func _reconcile_objectives_to(target_idx: int) -> void:
	if not _objectives:
		return
	while not _objectives.thread_complete and _objectives.current_idx < target_idx and _objectives.current_idx < _objectives.steps.size():
		var ev_id := str(_objectives.steps[_objectives.current_idx]["event"])
		if not _objectives.notify_event(ev_id):
			break
	_update_guide_light()


func _is_hatch_locked(hatch_id: String) -> bool:
	if hatch_id == "float_floor":
		return _flight_stage != FlightStage.LANDED or _is_belted
	if _unlocked_hatches.get(hatch_id, false):
		return false
	if not _objectives or _objectives.thread_complete:
		return false
	var step := _objectives.current_idx
	if hatch_id == "deck1_floor":
		return false
	elif hatch_id == "airlock_inner":
		return step < 3
	elif hatch_id == "airlock_outer":
		if player_pos.z <= AIRLOCK_OUTER_Z and (elev_y < ELEVATOR_TOP_Y - 0.8 or elev_dir != 0):
			return true
		if step < 3:
			return true
		if step == 3 and not _airlock_inner_entered and player_pos.z < AIRLOCK_INNER_Z:
			return true
		return false
	return false


func _hatch_ctrl_for(hatch_id: String) -> Node3D:
	if hatch_id == "float_floor":
		return _float_hatch_ctrl
	elif hatch_id == "deck1_floor":
		return _floor_hatch_ctrl
	elif hatch_id == "airlock_inner":
		return _inner_hatch_ctrl
	elif hatch_id == "airlock_outer":
		return _outer_hatch_ctrl
	return null


func _can_activate_hatch(hatch_id: String) -> bool:
	var ctrl := _hatch_ctrl_for(hatch_id)
	if not ctrl:
		return false
	var st := int(ctrl.get("state"))
	if _hatch_needs_exit.get(hatch_id, false):
		_hatch_needs_exit.erase(hatch_id)
		print("[HATCH] REARMED hatch=%s" % hatch_id)
	return bool(ctrl.call("can_activate"))


func _hatch_dest_label(hatch_id: String) -> String:
	if hatch_id == "float_floor":
		return "DECK 1 BERTHS" if _player_deck == 0 else "FLOAT CABIN"
	elif hatch_id == "deck1_floor":
		return "DECK 2 AIRLOCK" if _player_deck == 1 else "DECK 1 BERTHS"
	elif hatch_id == "airlock_inner":
		return "AIRLOCK" if player_pos.z < AIRLOCK_INNER_Z else "DECK 2 AIRLOCK"
	elif hatch_id == "airlock_outer":
		return "ELEVATOR DECK" if player_pos.z <= AIRLOCK_OUTER_Z else "AIRLOCK"
	return "HATCH"


func _show_refusal_hint(msg: String, duration_s: float = 2.6) -> void:
	_refusal_hint = msg
	_refusal_timer = duration_s
	_refresh_hud(true)


func _nearest_hotspot_idx(pos: Vector3) -> int:
	var best_i := 0
	var best_d := INF
	var p2 := Vector2(pos.x, pos.z)
	for i in range(PROSPECT_HOTSPOTS.size()):
		var d := p2.distance_to(PROSPECT_HOTSPOTS[i]["pos"] as Vector2)
		if d < best_d:
			best_d = d
			best_i = i
	return best_i + 1


func _compute_extract_yield_kg(ice_pct: float) -> float:
	return snappedf(12.0 + ice_pct * 0.45, 0.1)


func _start_extraction(marker_idx: int) -> void:
	if marker_idx < 0 or marker_idx >= _survey_markers.size():
		return
	if _extracting:
		print("[EXTRACT] REFUSED hotspot=%d reason=busy" % int(_survey_markers[marker_idx].get("hotspot", 1)))
		_show_refusal_hint("EXTRACTION IN PROGRESS")
		return
	if _carrying_canister:
		print("[EXTRACT] REFUSED hotspot=%d reason=busy" % int(_survey_markers[marker_idx].get("hotspot", 1)))
		_show_refusal_hint("CARRY RIG LOADED (%.1f KG)" % _load_kg)
		return
	var md: Dictionary = _survey_markers[marker_idx]
	var mpos := md["pos"] as Vector3
	var hs_n := int(md.get("hotspot", 1))
	_loop.ensure_reserve_logged(hs_n)
	if _loop.is_site_depleted(hs_n):
		print("[EXTRACT] REFUSED hotspot=%d reason=depleted" % hs_n)
		_show_refusal_hint("SITE DEPLETED")
		return
	if player_pos.distance_to(mpos) > 4.5:
		print("[EXTRACT] REFUSED hotspot=%d reason=zone" % hs_n)
		_show_refusal_hint("STEP CLOSER — MARKED HOTSPOT")
		return
	_extracting = true
	_extract_timer = 0.0
	_extract_marker_idx = marker_idx
	if _scoop_rig:
		_scoop_rig.position = mpos
		_scoop_rig.visible = true
	_carry.start_glide(mpos + Vector3(0.0, 0.0, 0.85), WALK_SPEED, "extract_hotspot_%d" % hs_n, mpos)
	if _audio:
		_audio.play_action()
	print("[EXTRACT] START hotspot=%d" % hs_n)
	_say("extract_start", "Extracting icy regolith core at hotspot #%d." % hs_n)
	_refresh_hud(true)


func _try_activate_hatch(hatch_id: String) -> void:
	var ctrl := _hatch_ctrl_for(hatch_id)
	if not ctrl:
		return
	var in_z := bool(ctrl.call("_player_in_zone")) if ctrl.has_method("_player_in_zone") else false
	var open_amt := float(_floor_hatch_asm.call("get_open_amount")) if (_floor_hatch_asm and _floor_hatch_asm.has_method("get_open_amount")) else -1.0
	print("[HATCH_DIAG] id=%s deck=%d pos=%s proxy=%s in_zone=%s state=%s can_act=%s locked=%s locked_id=%s open_amt=%.2f" % [
		hatch_id, _player_deck, str(player_pos),
		str(_player_proxy.global_position) if _player_proxy else "null",
		str(in_z), str(ctrl.get("state")), str(ctrl.call("can_activate")),
		str(_is_hatch_locked(hatch_id)), _locked_hatch_id, open_amt
	])
	for other in [_float_hatch_ctrl, _floor_hatch_ctrl, _inner_hatch_ctrl, _outer_hatch_ctrl]:
		if other and int(other.get("state")) in [2, 3, 4, 5]:
			print("[HATCH] REFUSED hatch=%s reason=busy" % hatch_id)
			_show_refusal_hint("PASSAGE IN PROGRESS")
			return
	if not _can_activate_hatch(hatch_id):
		if hatch_id == "airlock_outer" and player_pos.z >= 3.6 and player_pos.z <= AIRLOCK_OUTER_Z and not _is_hatch_locked(hatch_id):
			_carry.start_glide(Vector3(0.0, ELEVATOR_TOP_Y, 3.60), WALK_SPEED, "airlock_outer_align", Vector3(0.0, ELEVATOR_TOP_Y, AIRLOCK_OUTER_Z))
			return
		var asm := _float_hatch_asm if hatch_id == "float_floor" else (_floor_hatch_asm if hatch_id == "deck1_floor" else (_inner_hatch_asm if hatch_id == "airlock_inner" else _outer_hatch_asm))
		if asm and asm.has_method("set_light_state"):
			asm.call("set_light_state", "cycle")
		print("[HATCH] REFUSED hatch=%s reason=zone" % hatch_id)
		_show_refusal_hint("STEP CLOSER — %s" % _hatch_dest_label(hatch_id))
		return
	if hatch_id == "airlock_outer" and player_pos.z <= AIRLOCK_OUTER_Z and (elev_y < ELEVATOR_TOP_Y - 0.8 or elev_dir != 0):
		print("[HATCH] REFUSED hatch=airlock_outer reason=elevator_not_at_top elev_y=%.2f elev_dir=%d" % [elev_y, elev_dir])
		_show_refusal_hint("ELEVATOR NOT AT DECK — CALL CAR FIRST")
		return
	if _is_hatch_locked(hatch_id):
		_open_locked_panel(hatch_id)
		return
	ctrl.call("activate")


func _open_locked_panel(hatch_id: String) -> void:
	_locked_hatch_id = hatch_id
	open_visor_terminal("locked")
	print("[HATCH] LOCKED_PROMPT hatch=%s" % hatch_id)


func _close_locked_panel() -> void:
	close_visor_terminal()


func _on_locked_panel_button(btn_id: String) -> void:
	if btn_id == "close":
		_close_locked_panel()
	elif btn_id == "unlock_open":
		var hid := _locked_hatch_id
		_close_locked_panel()
		if hid.is_empty():
			return
		var step_num := (_objectives.current_idx + 1) if _objectives else 0
		_unlocked_hatches[hid] = true
		print("[UNLOCK] hatch=%s step=%d" % [hid, step_num])
		var ctrl := _hatch_ctrl_for(hid)
		if ctrl:
			ctrl.call("activate")


func _ray_aabb_dist(ray_orig: Vector3, ray_dir: Vector3, xform: Transform3D, box: AABB, max_dist: float) -> float:
	var inv := xform.affine_inverse()
	var lo := inv * ray_orig
	var ld := (inv.basis * ray_dir).normalized()
	var hit: Variant = box.intersects_ray(lo, ld)
	if hit == null:
		return INF
	var world_hit := xform * (hit as Vector3)
	var d := ray_orig.distance_to(world_hit)
	return d if d <= max_dist else INF


func _ray_sphere_dist(ray_orig: Vector3, ray_dir: Vector3, center: Vector3, radius: float, max_dist: float) -> float:
	var d_dir := ray_dir.normalized()
	var oc := ray_orig - center
	var b := oc.dot(d_dir)
	var c := oc.dot(oc) - radius * radius
	var disc := b * b - c
	if disc < 0.0:
		return INF
	var t := -b - sqrt(disc)
	if t < 0.05:
		t = -b + sqrt(disc)
	if t >= 0.05 and t <= max_dist:
		return t
	return INF


func is_ray_on_float_hatch(ray_orig: Vector3, ray_dir: Vector3) -> bool:
	if mode != Mode.WALKING or not _on_airlock_deck or _player_deck != 0 or _is_belted or _float_hatch_asm == null:
		return false
	return _ray_aabb_dist(ray_orig, ray_dir, _float_hatch_asm.global_transform, AABB(Vector3(-0.85, -0.45, -0.85), Vector3(1.70, 0.90, 1.70)), 6.0) < 6.0


func handle_world_tap(ray_orig: Vector3, ray_dir: Vector3) -> bool:
	if _look and _look.is_lmb_drag():
		print("[TAP] dist=%.0f verdict=rejected_drag" % _look.get_lmb_travel_px())
		return false
	if _wake_active:
		if not _wake_ready_for_click:
			_skip_wakeup_to_ready()
		else:
			_complete_wakeup()
		return true
	if not _active_terminal_id.is_empty():
		if _active_terminal_id == "map":
			if panel and panel.map_panel:
				panel.map_panel.clear_selection()
		else:
			close_visor_terminal()
			return true
	if mode == Mode.DRIVING:
		var tr_drv := _raycast_terrain(ray_orig, ray_dir, 260.0)
		if bool(tr_drv.get("hit", false)):
			var thit_drv: Vector3 = tr_drv["pos"]
			if Vector2(thit_drv.x - rover_pos.x, thit_drv.z - rover_pos.z).length() > 3.0:
				set_nav_world(thit_drv, "DRIVE", "")
				return true
		return false
	if mode != Mode.WALKING:
		return false
	if _hopper_armed and not _on_airlock_deck and _hopper_drone != null:
		var tr := _raycast_terrain(ray_orig, ray_dir, 140.0)
		if bool(tr.get("hit", false)):
			var thit: Vector3 = tr["pos"]
			var hdist := Vector2(thit.x - _hopper_drone.global_position.x, thit.z - _hopper_drone.global_position.z).length()
			if hdist <= 120.0:
				var est_burn := clampf(hdist / 8.0, 3.0, 18.0) * 2.0 + 4.0
				_hopper_armed = false
				if _hopper_drone.get_propellant() < est_burn or _hopper_drone.get_propellant() <= 4.0:
					_show_refusal_hint("INSUFFICIENT PROPELLANT")
					_refresh_hud(true)
					return true
				_hopper_target = thit
				_hopper_flying_to_target = true
				_hopper_drone.ignite()
				print("[HOPPER] ARMED_HOP_LAUNCH target=(%.1f,%.1f) dist=%.1f" % [thit.x, thit.z, hdist])
				_refresh_hud(true)
				return true
		_hopper_armed = false
		_refresh_hud(true)
	var max_dist := 6.0
	var best_d := INF
	var best_kind := ""

	if _on_airlock_deck:
		if _player_deck == 0:
			if _is_belted and _float_hatch_asm:
				var dff_b := _ray_aabb_dist(ray_orig, ray_dir, _float_hatch_asm.global_transform, AABB(Vector3(-0.85, -0.45, -0.85), Vector3(1.70, 0.90, 1.70)), max_dist)
				if dff_b < best_d:
					best_d = dff_b; best_kind = "belt_blocked_hint"
			elif not _is_belted and _flight_stage in [FlightStage.ORBIT_HOLD, FlightStage.LANDED]:
				var ship_y0 := _ship_root.position.y if _ship_root else 0.0
				var dseat := _ray_sphere_dist(ray_orig, ray_dir, FLOAT_SEAT_PORT_POS + Vector3(0.0, ship_y0 + 0.65, 0.0), 0.65, 4.5)
				if dseat < best_d:
					best_d = dseat; best_kind = "sit_seat_port"
			if not _is_belted and _float_hatch_asm:
				var dff := _ray_aabb_dist(ray_orig, ray_dir, _float_hatch_asm.global_transform, AABB(Vector3(-0.85, -0.45, -0.85), Vector3(1.70, 0.90, 1.70)), max_dist)
				if dff < best_d:
					best_d = dff; best_kind = "float_floor"
		elif _player_deck == 1 and _float_hatch_asm and ray_dir.y > 0.12:
			var dff_up := _ray_aabb_dist(ray_orig, ray_dir, _float_hatch_asm.global_transform, AABB(Vector3(-0.70, -1.80, -0.70), Vector3(1.40, 2.20, 1.40)), max_dist)
			if dff_up < best_d:
				best_d = dff_up; best_kind = "float_floor"
		if _floor_hatch_asm and (_player_deck == 1 or (_player_deck == 2 and ray_dir.y > 0.12)):
			var f_box := AABB(Vector3(-0.90, -0.45, -0.90), Vector3(1.80, 0.90, 1.80)) if _player_deck == 1 else AABB(Vector3(-0.62, -0.95, -0.68), Vector3(1.24, 1.10, 1.36))
			var df := _ray_aabb_dist(ray_orig, ray_dir, _floor_hatch_asm.global_transform, f_box, max_dist)
			print("[HATCH_DIAG] tap orig=%s dir=%s fh_pos=%s df=%.2f" % [str(ray_orig), str(ray_dir), str(_floor_hatch_asm.global_position), df])
			if df < best_d:
				best_d = df; best_kind = "deck1_floor"
		if _inner_hatch_asm:
			var di := _ray_aabb_dist(ray_orig, ray_dir, _inner_hatch_asm.global_transform, AABB(Vector3(-0.80, 0.0, -0.25), Vector3(2.40, 1.90, 0.50)), max_dist)
			if di < max_dist and (di < best_d or (_player_deck == 2 and player_pos.z < AIRLOCK_INNER_Z and ray_dir.y < 0.25)):
				best_d = di; best_kind = "airlock_inner"
		if _outer_hatch_asm:
			var do_ := _ray_aabb_dist(ray_orig, ray_dir, _outer_hatch_asm.global_transform, AABB(Vector3(-0.80, 0.0, -0.25), Vector3(2.40, 1.90, 0.50)), max_dist)
			if do_ < best_d:
				best_d = do_; best_kind = "airlock_outer"
		var dt_btn := _ray_sphere_dist(ray_orig, ray_dir, Vector3(-1.14, ELEVATOR_TOP_Y + 1.14, 4.70), 0.38, max_dist)
		if dt_btn < best_d:
			best_d = dt_btn; best_kind = "call_top"
		if _elevator_group and elev_dir == 0 and elev_y >= ELEVATOR_TOP_Y - 0.8:
			var de_top := _ray_aabb_dist(ray_orig, ray_dir, _elevator_group.global_transform, AABB(Vector3(-1.35, -0.35, -1.35), Vector3(2.70, 0.55, 2.70)), 8.0)
			if de_top < best_d:
				best_d = de_top
				best_kind = "step_off_top" if _at_elev_top_arrival() else ("board_elev_top" if not _is_on_platform_footprint(player_pos) else "")
		if _hopper_node:
			var dh := _ray_sphere_dist(ray_orig, ray_dir, _hopper_node.global_position + Vector3(0.0, 0.45, 0.0), 0.75, max_dist)
			if dh < best_d:
				best_d = dh; best_kind = "deposit_hopper"
		if _processor_node:
			var dp := _ray_sphere_dist(ray_orig, ray_dir, _processor_node.global_position + Vector3(0.0, 0.75, 0.0), 0.85, max_dist)
			if dp < best_d:
				best_d = dp; best_kind = "process_batch"
	else:
		var db_btn := _ray_sphere_dist(ray_orig, ray_dir, _bot_call_world + Vector3(0.0, 1.10, 0.0), 0.65, max_dist)
		if db_btn < best_d:
			best_d = db_btn; best_kind = "call_bottom"
		for m_i in range(_survey_markers.size()):
			var mp := (_survey_markers[m_i]["pos"] as Vector3) + Vector3(0.0, 0.45, 0.0)
			var dm := _ray_sphere_dist(ray_orig, ray_dir, mp, 0.90, max_dist)
			if dm < best_d:
				best_d = dm; best_kind = "extract_%d" % m_i
		if _rover:
			var dr := _ray_sphere_dist(ray_orig, ray_dir, rover_pos + Vector3(0.0, 0.80, 0.0), 1.10, max_dist)
			if dr < best_d:
				if _carrying_canister:
					best_d = dr; best_kind = "load_rover"
				elif _rover_exit_latch:
					print("[ROVER] REBOARD_SUPPRESSED dist=%.2f" % player_pos.distance_to(rover_pos))
				else:
					best_d = dr; best_kind = "board_rover"
		if _hls_cargo:
			var dch := _ray_sphere_dist(ray_orig, ray_dir, _cargo_hatch_world_pos(), 2.1, 10.0)
			if dch < best_d:
				best_d = dch; best_kind = "board_ship:cargo"
			var ddc := _ray_sphere_dist(ray_orig, ray_dir, _depot_cradle_pos, 1.4, max_dist)
			if ddc < best_d:
				best_d = ddc; best_kind = "deposit_depot"
		var drp := _ray_sphere_dist(ray_orig, ray_dir, _reactor_charge_pad_pos + Vector3(0.0, 0.6, 0.0), 1.4, max_dist)
		if drp < best_d:
			best_d = drp; best_kind = "reactor_charge"
		var dbr := _ray_sphere_dist(ray_orig, ray_dir, _depot_battery_rack_pos + Vector3(0.0, 0.7, 0.0), 1.4, max_dist)
		if dbr < best_d:
			best_d = dbr; best_kind = "depot_battery_swap"
		for fr_i in range(_fleet_rovers.size()):
			var fr_n := _fleet_rovers[fr_i].get("node") as Node3D
			if fr_n != null and is_instance_valid(fr_n):
				var dfr := _ray_sphere_dist(ray_orig, ray_dir, fr_n.global_position + Vector3(0.0, 0.8, 0.0), 1.35, max_dist)
				if dfr < best_d:
					best_d = dfr; best_kind = "swap_rover:%d" % fr_i
		for fu_j in range(_fleet_units.size()):
			var fu_n := _fleet_units[fu_j].get("node") as Node3D
			if fu_n != null and is_instance_valid(fu_n):
				var dfu := _ray_sphere_dist(ray_orig, ray_dir, fu_n.global_position + Vector3(0.0, 0.95, 0.0), 0.75, max_dist)
				if dfu < best_d:
					best_d = dfu; best_kind = "swap_optimus:%d" % fu_j
		if _hls_main and not _at_elev_bottom_arrival() and not _is_on_platform_footprint(player_pos) and Time.get_ticks_msec() >= _elev_step_until_ms:
			var dmh := _ray_sphere_dist(ray_orig, ray_dir, _hls_main.to_global(Vector3(0.0, 1.8, 4.4)), 1.6, 10.0)
			if dmh < best_d:
				best_d = dmh; best_kind = "board_ship:main"
		if _elevator_group and elev_dir == 0 and elev_y <= ELEVATOR_BOTTOM_Y + 0.8:
			var de_bot := _ray_aabb_dist(ray_orig, ray_dir, _elevator_group.global_transform, AABB(Vector3(-1.35, -0.35, -1.35), Vector3(2.70, 0.55, 2.70)), 8.0)
			if de_bot < best_d:
				best_d = de_bot
				best_kind = "step_off_bottom" if _at_elev_bottom_arrival() else ("board_elev_bottom" if not _is_on_platform_footprint(player_pos) else "")

	for tc in _terminal_click_targets:
		var tn := tc["node"] as Node3D
		if tn and tn.is_visible_in_tree():
			var dtc := _ray_sphere_dist(ray_orig, ray_dir, tn.global_position, float(tc["radius"]), max_dist)
			if dtc < best_d:
				best_d = dtc; best_kind = "terminal:" + str(tc["id"])

	if not _on_airlock_deck and _hopper_drone != null:
		var dh := _ray_sphere_dist(ray_orig, ray_dir, _hopper_drone.global_position, 1.25, 25.0)
		if dh < best_d:
			best_d = dh; best_kind = "arm_hopper"

	if not _on_airlock_deck and not _carrying_canister:
		for lc_i in range(_loose_containers.size()):
			var lc: Dictionary = _loose_containers[lc_i]
			var ln := lc.get("node") as Node3D
			if ln != null and is_instance_valid(ln) and ln.visible:
				var dlc := _ray_sphere_dist(ray_orig, ray_dir, ln.global_position + Vector3(0.0, 0.35, 0.0), 0.75, 10.0)
				if dlc < best_d:
					best_d = dlc; best_kind = "pickup_loose:%d" % lc_i

	if _companion:
		var dcomp := _ray_sphere_dist(ray_orig, ray_dir, _companion.global_position + Vector3(0.0, 1.05, 0.0), 0.48, 10.0)
		if dcomp < best_d:
			best_d = dcomp; best_kind = "crew_talk"

	if best_kind.is_empty():
		if _carrying_canister and _held_loose_node != null and not _on_airlock_deck and mode == Mode.WALKING:
			var hit := _raycast_terrain(ray_orig, ray_dir, 6.0)
			if not hit.is_empty():
				_setdown_loose_container(hit["pos"] as Vector3)
				return true
		return _try_ground_click_move(ray_orig, ray_dir)
	_world_tap_frame = Engine.get_process_frames()
	print("[HATCH] ASSEMBLY_CLICK target=%s dist=%.2f" % [best_kind, best_d])
	if best_kind.begins_with("pickup_loose:"):
		_pickup_loose_container(int(best_kind.trim_prefix("pickup_loose:")))
	elif best_kind == "arm_hopper":
		_hopper_armed = true
		print("[HOPPER] ARMED prop=%.1f" % (_hopper_drone.get_propellant() if _hopper_drone else 0.0))
		_refresh_hud(true)
	elif best_kind.begins_with("terminal:"):
		open_visor_terminal(best_kind.trim_prefix("terminal:"))
	elif best_kind == "crew_talk":
		var cline: String = SURFACE_CREW_LINES[_surface_crew_idx % SURFACE_CREW_LINES.size()]
		_surface_crew_idx += 1
		var comm_s := "SPEC. KOWALSKI: " + cline
		print("[CREW] TALK speaker=SPEC_KOWALSKI idx=%d line=\"%s\"" % [_surface_crew_idx, cline])
		_say("crew_talk", comm_s)
		_say("crew_kowalski_%d" % _surface_crew_idx, comm_s)
	elif best_kind == "belt_blocked_hint":
		_show_refusal_hint("SEATBELT FASTENED — UNBUCKLE FIRST")
	elif best_kind == "sit_seat_port":
		sit_cabin_seat()
	elif best_kind == "float_floor":
		_try_activate_hatch("float_floor")
	elif best_kind == "step_off_bottom":
		_step_off_elevator()
	elif best_kind == "step_off_top":
		_step_off_elevator_top()
	elif best_kind == "board_elev_top":
		_carry.start_glide(Vector3(0.0, ELEVATOR_TOP_Y, ELEVATOR_Z), WALK_SPEED, "board_elevator_top", Vector3(0.0, ELEVATOR_TOP_Y + 1.4, ELEVATOR_Z + 0.9))
	elif best_kind == "board_elev_bottom":
		_carry.start_glide(Vector3(0.0, sample_terrain_y(0.0, ELEVATOR_Z), ELEVATOR_Z), WALK_SPEED, "board_elevator_bottom", Vector3(0.0, ELEVATOR_BOTTOM_Y + 1.4, ELEVATOR_Z + 0.9))
	elif best_kind == "elev_down":
		_registry.execute("elev_down")
	elif best_kind == "elev_up":
		_registry.execute("elev_up")
	elif best_kind == "deposit_hopper":
		_registry.execute("deposit_hopper")
	elif best_kind == "process_batch":
		_registry.execute("process_batch")
	elif best_kind == "load_rover":
		_registry.execute("load_rover")
	elif best_kind == "board_ship:cargo":
		_board_starship(_hls_cargo)
	elif best_kind == "board_ship:main":
		_board_starship(_hls_main)
	elif best_kind == "deposit_depot":
		_registry.execute("deposit_depot")
	elif best_kind == "reactor_charge":
		_toggle_reactor_charge()
	elif best_kind == "depot_battery_swap":
		_start_battery_swap()
	elif best_kind.begins_with("swap_rover:"):
		_swap_to_rover(int(best_kind.trim_prefix("swap_rover:")))
	elif best_kind.begins_with("swap_optimus:"):
		_swap_to_optimus(int(best_kind.trim_prefix("swap_optimus:")))
	elif best_kind == "call_top":
		if elev_y >= ELEVATOR_TOP_Y - 0.8 or elev_dir > 0:
			print("[ELEV] REFUSED ctrl=call_top reason=busy")
			_show_refusal_hint("ELEVATOR AT DECK OR IN MOTION")
		elif player_pos.distance_to(Vector3(-1.10, ELEVATOR_TOP_Y, 4.70)) > 2.8:
			print("[ELEV] REFUSED ctrl=call_top reason=zone")
			_show_refusal_hint("STEP CLOSER — CALL BUTTON")
		else:
			call_elevator("top")
	elif best_kind == "call_bottom":
		if elev_y <= ELEVATOR_BOTTOM_Y + 0.8 or elev_dir < 0:
			print("[ELEV] REFUSED ctrl=call_bottom reason=busy")
			_show_refusal_hint("ELEVATOR AT SURFACE OR IN MOTION")
		elif player_pos.distance_to(_bot_call_world) > 3.2:
			print("[ELEV] REFUSED ctrl=call_bottom reason=zone")
			_show_refusal_hint("STEP CLOSER — CALL BUTTON")
		else:
			call_elevator("bottom")
	elif best_kind.begins_with("extract_"):
		_start_extraction(int(best_kind.trim_prefix("extract_")))
	elif best_kind == "board_rover":
		var b_res := _registry.execute("board_rover")
		if not bool(b_res.get("ok", false)):
			_show_refusal_hint(str(b_res.get("reason", "STEP CLOSER — LTV ROVER")))
	else:
		_try_activate_hatch(best_kind)
	return true


func _try_ground_click_move(ray_orig: Vector3, ray_dir: Vector3) -> bool:
	if mode != Mode.WALKING or _hatch_carrying or _extracting or (not _active_terminal_id.is_empty() and _active_terminal_id != "map"):
		return false
	var d_len := ray_dir.length()
	if d_len < 0.0001:
		return false
	var dir := ray_dir / d_len
	var hit := Vector3.ZERO
	var found := false
	if _on_airlock_deck:
		if _player_deck == 0 and _is_belted:
			_show_refusal_hint("SEATBELT FASTENED — UNBUCKLE FIRST")
			return true
		var ship_y := _ship_root.position.y if _ship_root else 0.0
		var py := (FLOAT_CABIN_Y if _player_deck == 0 else (DECK1_Y if _player_deck == 1 else ELEVATOR_TOP_Y)) + ship_y
		var p := Vector3.ZERO
		if dir.y < -0.015:
			var t := (py - ray_orig.y) / dir.y
			if t >= 0.25 and t <= 16.0:
				p = ray_orig + dir * t
				found = true
		elif dir.y < 0.12 or _player_deck == 0:
			var h_dir := Vector2(dir.x, dir.z)
			if _player_deck == 0 and is_zero_g_drift():
				p = ray_orig + dir * 2.5
				found = true
			elif h_dir.length_squared() > 0.001:
				h_dir = h_dir.normalized()
				p = Vector3(player_pos.x + h_dir.x * 2.2, py, player_pos.z + h_dir.y * 2.2)
				found = true
		if found:
			if _player_deck == 0:
				var r_fc := Vector2(p.x, p.z)
				if r_fc.length() > 3.50:
					r_fc = r_fc.normalized() * 3.50
				var tgt_y := clampf(p.y - ship_y, FLOAT_CABIN_Y + 0.35, FLOAT_CABIN_Y + 4.20 - 0.45) if is_zero_g_drift() else FLOAT_CABIN_Y
				hit = Vector3(r_fc.x, tgt_y, r_fc.y)
			elif _player_deck == 1 or p.z < AIRLOCK_INNER_Z:
				var r_disc := Vector2(p.x, p.z)
				if r_disc.length() > DECK_DISC_RADIUS - 0.18:
					r_disc = r_disc.normalized() * (DECK_DISC_RADIUS - 0.18)
				hit = Vector3(r_disc.x, py - ship_y, r_disc.y)
			elif p.z <= 5.8:
				hit = Vector3(clampf(p.x, -1.15, 1.15), py - ship_y, p.z)
			else:
				found = false
	else:
		if dir.y >= -0.015:
			return false
		var prev_t := 0.8
		var prev_p := ray_orig + dir * prev_t
		var prev_diff := prev_p.y - sample_terrain_y(prev_p.x, prev_p.z)
		for step_i in range(1, 56):
			var t := 0.8 + float(step_i) * 0.8
			var p := ray_orig + dir * t
			var diff := p.y - sample_terrain_y(p.x, p.z)
			if diff <= 0.05 and prev_diff > 0.0:
				var lo := prev_t
				var hi := t
				for _b in range(5):
					var mid := (lo + hi) * 0.5
					var mp := ray_orig + dir * mid
					if mp.y - sample_terrain_y(mp.x, mp.z) <= 0.0:
						hi = mid
					else:
						lo = mid
				hit = ray_orig + dir * ((lo + hi) * 0.5)
				hit.y = sample_terrain_y(hit.x, hit.z)
				found = true
				break
			prev_t = t
			prev_diff = diff
	if not found:
		return false
	if _is_on_platform_footprint(player_pos) and _is_on_platform_footprint(hit):
		return false
	var dist_self := Vector2(hit.x - player_pos.x, hit.z - player_pos.z).length()
	if _click_move_active and dist_self <= 1.8:
		_cancel_click_move("tap_cancel")
		return true
	if dist_self <= 1.0:
		return false
	_cancel_nav("click_move")
	_click_move_target = hit
	_click_move_active = true
	if _click_move_beacon:
		_click_move_beacon.position = hit + Vector3(0.0, 0.05, 0.0)
		_click_move_beacon.visible = true
	print("[EVA] CLICKMOVE target=(%.2f,%.2f)" % [hit.x, hit.z])
	return true


func hatch_begin_carry() -> void:
	_cancel_click_move("hatch_carry")
	_hatch_carrying = true
	_player_vel_y = 0.0
	_carry.cancel()
	_glide_monitor = null
	_refresh_hud(true)


func hatch_carry_to(pos: Vector3) -> void:
	player_pos = pos
	_on_airlock_deck = true
	_player_deck = 0 if pos.y >= FLOAT_CABIN_Y - 1.2 else (1 if pos.y >= DECK1_Y - 1.5 else 2)
	_update_robot_unit(0.0)
	_update_head_rig()


func _release_look_lock(reason: String) -> void:
	_cancel_click_move("look_release_" + reason)
	_carry.cancel("look_release_" + reason)
	_hatch_carrying = false
	_script_cam_override = false
	if _look:
		_look.release_lock()
		look_yaw = _look.yaw
		look_pitch = _look.pitch
	print("[LOOK] RELEASED reason=%s yaw=%.1f pitch=%.1f" % [reason, rad_to_deg(look_yaw), rad_to_deg(look_pitch)])


func hatch_end_carry() -> void:
	_hatch_carrying = false
	_player_vel_y = 0.0
	player_vel = Vector3.ZERO
	_release_look_lock("hatch_deposit")
	_refresh_hud(true)


func hatch_get_move_input() -> Vector2:
	return _gather_move_input() + _script_walk


func sync_camera_origin(menu_origin: XROrigin3D, menu_cam: XRCamera3D) -> void:
	_cam_origin = menu_origin
	_cam_node = menu_cam
	if not _head_rig or not menu_origin or not menu_cam:
		return
	menu_origin.global_basis = _head_rig.global_basis
	menu_origin.global_position = _head_rig.global_position - (menu_origin.global_basis * menu_cam.position)


func get_player_agl_m() -> float:
	var ground_y := sample_terrain_y(player_pos.x, player_pos.z)
	var world_y := player_pos.y
	if _on_airlock_deck and _ship_root != null:
		world_y += _ship_root.position.y
	return maxf(0.0, world_y - ground_y)


func _icon_for_interact(cid: String) -> String:
	if cid.begins_with("airlock_") or cid.begins_with("float_") or cid.begins_with("deck"):
		return "door"
	if cid.begins_with("elev_") or cid.begins_with("board_elev") or cid.begins_with("step_off"):
		return "hop"
	if cid in ["deposit_hopper", "process_batch", "fill_water", "fill_propellant", "extract_regolith"]:
		return "gear"
	if cid in ["board_rover", "load_rover", "unload_rover"]:
		return "exit"
	return "grid"


func _refresh_hud(_force: bool) -> void:
	if panel and _visor_state:
		var mode_names := ["ELEVATOR", "EVA WALK", "LTV DRIVE"]
		var deck0_lbl := "BELTED" if _is_belted else ("ZERO-G — DRIFT" if _flight_stage == FlightStage.ORBIT_HOLD else "SURFACE — WALK")
		var mode_lbl: String = (deck0_lbl if _player_deck == 0 else ("DECK 1 BERTHS" if _player_deck == 1 else "DECK 2 AIRLOCK")) if (mode == Mode.WALKING and _on_airlock_deck) else mode_names[mode]
		var r_cargo := _loop.get_rover_cargo_kg()

		# 1. MissionCard (objectives system on foot / speed+cargo in driving mode)
		if mode == Mode.DRIVING:
			_visor_state.set_mission(
				"LTV ROVER · %s" % mode_lbl,
				"SPEED %.1f M/S · HDG %.0f°" % [absf(rover_speed), fposmod(rad_to_deg(rover_yaw), 360.0)],
				"CARGO %.1f / 200 KG" % r_cargo
			)
		else:
			var cur_idx := _objectives.current_idx if _objectives else 0
			var total_steps := _objectives.steps.size() if _objectives else 1
			var has_cur := _objectives != null and not _objectives.thread_complete and cur_idx < total_steps
			var cur_title := str(_objectives.steps[cur_idx].get("text", "Prospect the shadow")) if has_cur else "All objectives complete"
			var next_title := ""
			if _objectives and has_cur and cur_idx + 1 < total_steps:
				next_title = "Next: " + str(_objectives.steps[cur_idx + 1].get("text", ""))
			elif _objectives and not has_cur:
				next_title = "Return to HLS or continue EVA"
			if _carrying_canister:
				var clbl := _carry_label if not _carry_label.is_empty() else _carry_kind.to_upper()
				next_title = "CARRYING: %s (%.0f KG)" % [clbl, _load_kg]
			_visor_state.set_mission("OBJECTIVE · STEP %d OF %d" % [mini(cur_idx + 1, total_steps), maxi(total_steps, 1)], cur_title, next_title)

		# 2. Clock chip (top-right)
		var st_word := "NOMINAL"
		var st_state := "nominal"
		if _power_depleted or power_pct <= 0.0:
			st_word = "POWER DEPLETED"; st_state = "warning"
		elif power_pct <= 20.0:
			st_word = "LOW POWER"; st_state = "warning"
		elif dust_pct > 85.0:
			st_word = "DUST HIGH"; st_state = "warning"
		elif power_pct < 40.0 or dust_pct > 60.0:
			st_word = "CAUTION"; st_state = "caution"
		panel.set_clock(st_word, st_state, "T+ %02d:%02d" % [int(_total_t) / 60, int(_total_t) % 60])

		# 3. StatusStrip (ALT / POWER / DUST + 4th context slot)
		var agl_m := get_player_agl_m()
		_visor_state.set_stat_text("alt", clampf((agl_m / 50.0) * 100.0, 0.0, 100.0), "%.1f M" % agl_m)
		_visor_state.set_stat("power", power_pct)
		_visor_state.set_stat("dust", dust_pct)
		if mode == Mode.DRIVING:
			panel.set_stat_label("ctx4", "CARGO")
			_visor_state.set_stat("ctx4", clampf((r_cargo / 200.0) * 100.0, 0.0, 100.0))
		elif mode == Mode.WALKING and not _on_airlock_deck:
			panel.set_stat_label("ctx4", "PROP")
			_visor_state.set_stat("ctx4", jetpack_propellant)
		else:
			panel.set_stat_label("ctx4", "COOLANT")
			_visor_state.set_stat("ctx4", 100.0)

		# 4. PromptPill (single contextual prompt)
		var ctx := _interact.resolve_active(player_pos)
		if _power_depleted:
			_visor_state.show_prompt("warning", "POWER DEPLETED — RESPAWN TO STARSHIP")
		elif _hopper_armed:
			_visor_state.show_prompt("hop", "HOPPER ARMED — CLICK TERRAIN TO HOP")
		elif not _refusal_hint.is_empty() and _refusal_timer > 0.0:
			_visor_state.show_prompt("gear", _refusal_hint)
		elif not ctx.is_empty():
			var cid := str(ctx.get("id", ""))
			var lbl := str(ctx["label"])
			if cid == "deck1_hatch_down" and _is_hatch_locked("deck1_floor"):
				lbl = "LOCKED — DECK 2 AIRLOCK"
			elif cid == "deck2_hatch_up" and _is_hatch_locked("deck1_floor"):
				lbl = "LOCKED — DECK 1 BERTHS"
			elif cid == "airlock_inner_in" and _is_hatch_locked("airlock_inner"):
				lbl = "LOCKED — AIRLOCK"
			elif cid == "airlock_inner_out" and _is_hatch_locked("airlock_inner"):
				lbl = "LOCKED — DECK 2 AIRLOCK"
			elif cid == "airlock_outer_out" and (elev_y < ELEVATOR_TOP_Y - 0.8 or elev_dir != 0):
				lbl = "ELEVATOR NOT AT DECK — CALL CAR"
			elif cid == "airlock_outer_out" and _is_hatch_locked("airlock_outer"):
				lbl = "LOCKED — ELEVATOR DECK"
			elif cid == "airlock_outer_in" and _is_hatch_locked("airlock_outer"):
				lbl = "LOCKED — AIRLOCK"
			_visor_state.show_prompt(_icon_for_interact(cid), lbl)
		else:
			var ghost_hit := false
			if _sensor_ping_timer > 0.0 and _head_rig != null:
				var ro := _head_rig.global_position
				var rd := -_head_rig.global_basis.z.normalized()
				var g_best := INF
				var g_lbl := ""
				for g in _sensor_ghosts:
					var gn := g.get("node") as Node3D
					if gn != null and is_instance_valid(gn):
						var gd := _ray_sphere_dist(ro, rd, gn.global_position, float(g.get("radius", 3.5)), 500.0)
						if gd < g_best:
							g_best = gd
							g_lbl = str(g.get("label", ""))
				if g_best < INF and not g_lbl.is_empty():
					_visor_state.show_prompt("radar", "%s — %d M" % [g_lbl, roundi(g_best)])
					ghost_hit = true
			if not ghost_hit:
				if power_pct <= 20.0 and not _power_depleted and not _on_airlock_deck:
					_visor_state.show_prompt("warning", "LOW POWER — %.0f%%" % power_pct)
				else:
					_visor_state.clear_prompt()

		# 5. ChipRail (consistent standard set SCAN·LAMP·RADIO·MAP·MENU in all phases; max 7 chips)
		var std_scan := {"id": "toggle_scanner", "icon": "radar", "label": "SCAN", "state": "active" if scanner_active else "idle"}
		var std_lamp := {"id": "headlamp", "icon": "lamp", "label": "LAMP", "state": "active" if headlights_on else "idle"}
		var std_radio := {"id": "open_radio", "icon": "mic", "label": "RADIO", "state": "active" if (panel != null and panel.radio_panel != null and panel.radio_panel.visible) else "idle"}
		var std_map := {"id": "open_map", "icon": "radar", "label": "MAP", "state": "active" if _active_terminal_id == "map" else "idle"}
		var std_menu := {"id": "menu", "icon": "grid", "label": "MENU", "state": "idle"}
		var chips: Array = []
		if mode == Mode.ELEVATOR:
			chips = [
				{"id": "reset_airlock", "icon": "door", "label": "RESPAWN", "state": "idle"},
				std_scan, std_lamp, std_radio, std_map, std_menu,
			]
		elif mode == Mode.DRIVING:
			chips = [
				{"id": "exit_rover", "icon": "exit", "label": "EXIT ROVER", "state": "primary"},
				std_scan, std_lamp,
				{"id": "drop_marker", "icon": "drop", "label": "MARK", "state": "idle"},
				std_radio, std_map, std_menu,
			]
		elif is_zero_g_drift():
			chips = [
				{"id": "drift_rise", "icon": "hop", "label": "RISE", "state": "active" if _hud_drive_held == "drift_rise" else "idle"},
				{"id": "drift_sink", "icon": "drop", "label": "SINK", "state": "active" if _hud_drive_held == "drift_sink" else "idle"},
				std_scan, std_lamp, std_radio, std_map, std_menu,
			]
		elif _on_airlock_deck:
			chips = [
				std_scan, std_lamp, std_radio, std_map,
				{"id": "hop", "icon": "hop", "label": "HOP", "state": "disabled"},
				std_menu,
			]
		else:
			chips = [
				std_scan, std_lamp,
				{"id": "hop", "icon": "hop", "label": "HOP", "state": "idle" if can_hop() else "disabled"},
				{"id": "jetpack", "icon": "hop", "label": "JET", "state": "disabled" if not can_jetpack() else ("active" if _jetpack_thrusting else "idle")},
				std_radio, std_map, std_menu,
			]
		if _is_belted and _on_airlock_deck and _player_deck == 0:
			chips.push_front({"id": "unbuckle_seatbelt", "icon": "exit", "label": "UNBUCKLE", "state": "primary"})
		if _power_depleted:
			chips = [{"id": "reset_airlock", "icon": "door", "label": "RESPAWN", "state": "primary"}]
		_visor_state.set_chips(chips)

		if not _active_terminal_id.is_empty() and _active_terminal_id != "map":
			_visor_state.open_panel(_build_terminal_cfg(_active_terminal_id))

	_refresh_door_plates()
	var elev_state_str := "EN ROUTE" if elev_dir != 0 else ("TOP" if elev_y >= ELEVATOR_TOP_Y - 0.8 else "BOTTOM")
	if elev_state_str != _last_deck_elev_state:
		_last_deck_elev_state = elev_state_str
		print("[DECK] MONITOR state=%s elev_y=%.1f" % [elev_state_str, elev_y])

	_refresh_consoles_now()


const WAKE_BOOT_TEXT := (
	"OPT-SHK-01 // OPT-CLASS HUMANOID — COLD BOOT\n"
	+ "[POST] POWER BUS\n"
	+ "[POST] ACTUATOR ARRAY 41/41\n"
	+ "[POST] VISOR ARRAY CALIBRATING\n"
	+ "[POST] GYRO DRIFT 0.03° — COMPENSATED\n"
	+ "[POST] COMMS UPLINK LOCKED\n"
	+ "[POST] CARGO LEDGER SYNCED\n"
	+ "[OPTICS] ONLINE"
)

const WAKE_DIRECTIVE_TEXT := (
	"\n\nMISSION DIRECTIVE — SHACKLETON 2030\n"
	+ "01 DESCEND   — RIDE HLS SHACKLETON TO RIM LZ\n"
	+ "02 PROSPECT  — LOCATE WATER ICE IN PSR\n"
	+ "03 EXTRACT   — DRILL & FILL CANISTERS\n"
	+ "04 HAUL      — TRANSPORT TO LANDER HOPPER\n"
	+ "05 PROCESS   — REFINE H2O / LOX / CH4\n"
	+ "06 BANK      — DEPOSIT IN CARGO STARSHIP\n\n"
	+ "YOU ARE THE CREW.\n"
	+ "THE LEDGER IS THE SCORE."
)

const WAKE_READY_TEXT := "\n\nALL SYSTEMS NOMINAL\n▸ CLICK TO TAKE CONTROL"


func _tick_wakeup(dt: float) -> void:
	_wake_elapsed += dt
	var t := _wake_elapsed
	if _wake_black_quad and _wake_black_mat:
		if t < 2.6:
			_wake_black_quad.visible = true
			_wake_black_mat.albedo_color.a = 1.0
		elif t < 3.4:
			_wake_black_quad.visible = true
			_wake_black_mat.albedo_color.a = clampf(1.0 - (t - 2.6) / 0.8, 0.0, 1.0)
		else:
			_wake_black_quad.visible = false
	if _visor_sheen:
		_visor_sheen.visible = (t >= 2.6)
	if panel:
		panel.visible = false
	if _boot_log_stage == 0 and t >= 0.05:
		_boot_log_stage = 1
		print("[WAKE] COLD_BOOT unit=OPT-SHK-01")
	elif _boot_log_stage == 1 and t >= 2.6:
		_boot_log_stage = 2
		print("[WAKE] OPTICS_ONLINE fade_in=true")
	elif _boot_log_stage == 2 and t >= 6.6:
		_boot_log_stage = 3
		_wake_ready_for_click = true
		print("[WAKE] ALL_SYSTEMS_NOMINAL awaiting_click=true")
	if _wake_text_lbl:
		_wake_text_lbl.visible = true
		var full_s := WAKE_BOOT_TEXT + WAKE_DIRECTIVE_TEXT + WAKE_READY_TEXT
		if t < 2.6:
			var boot_chars := int(clampf(t / 2.4, 0.0, 1.0) * float(WAKE_BOOT_TEXT.length()))
			_wake_text_lbl.text = WAKE_BOOT_TEXT.substr(0, boot_chars)
		elif t < 6.6:
			var dir_chars := int(clampf((t - 3.0) / 3.4, 0.0, 1.0) * float(WAKE_DIRECTIVE_TEXT.length()))
			_wake_text_lbl.text = WAKE_BOOT_TEXT + WAKE_DIRECTIVE_TEXT.substr(0, dir_chars)
		else:
			_wake_text_lbl.text = full_s


func _skip_wakeup_to_ready() -> void:
	_wake_elapsed = 7.0
	_wake_ready_for_click = true
	_boot_log_stage = 3
	if _wake_black_quad:
		_wake_black_quad.visible = false
	if _visor_sheen:
		_visor_sheen.visible = true
	if panel:
		panel.visible = true
	if _wake_text_lbl:
		_wake_text_lbl.text = WAKE_BOOT_TEXT + WAKE_DIRECTIVE_TEXT + WAKE_READY_TEXT
		_wake_text_lbl.visible = true
	print("[WAKE] SKIPPED_TO_READY")


func _complete_wakeup() -> void:
	_wake_active = false
	_wake_done = true
	_wake_ready_for_click = false
	if _wake_black_quad:
		_wake_black_quad.visible = false
	if _wake_text_lbl:
		_wake_text_lbl.visible = false
	if _visor_sheen:
		_visor_sheen.visible = true
	if panel:
		panel.visible = true
	_refresh_hud(true)
	_refresh_door_plates()
	print("[WAKE] CONTROL_HANDOVER via=click")
	_refresh_hud(true)


func begin_cabin_descent() -> void:
	if _flight_stage != FlightStage.ORBIT_HOLD:
		return
	if not _is_belted:
		sit_cabin_seat()
	_flight_stage = FlightStage.DESCEND_RAIL
	_flight_t = 0.0
	if _objectives:
		_objectives.notify_event("descent_started")
		_update_guide_light()
	if _descent_audio:
		_descent_audio.set_raptor(1.0)
	print("[DESCENT] STARTED_IN_CABIN alt=%.1f seated=%s" % [_ship_alt_m, str(_is_belted)])
	_say("descent_begin", "Powered descent initiated. Remain buckled until touchdown.")
	_refresh_hud(true)


func unbuckle_cabin_seat() -> void:
	if _player_deck != 0 or not _is_belted:
		return
	if _flight_stage in [FlightStage.DESCEND_RAIL, FlightStage.DESCEND_QUIET, FlightStage.DESCEND_AUTOLAND]:
		_show_refusal_hint("DESCENT IN PROGRESS — STAY BELTED")
		return
	_is_belted = false
	if _float_cabin:
		_float_cabin.set_seatbelt_visible(false, "seat_port")
		_float_cabin.animate_unbuckle(1.0)
	var start_y := FLOAT_CABIN_Y + 0.35 if _flight_stage == FlightStage.ORBIT_HOLD else FLOAT_CABIN_Y
	player_pos = Vector3(-1.15, start_y, 1.10)
	player_vel = Vector3(0.0, 0.25, 0.0) if is_zero_g_drift() else Vector3.ZERO
	print("[SEAT] UNBUCKLED deck=float_cabin pos=(%.2f,%.2f,%.2f)" % [player_pos.x, player_pos.y, player_pos.z])
	_drift_log_timer = 0.0
	_log_drift_state()
	_update_guide_light()
	_refresh_hud(true)


func sit_cabin_seat() -> void:
	if _player_deck != 0:
		return
	_is_belted = true
	_cancel_click_move("sit_seat")
	player_vel = Vector3.ZERO
	player_pos = FLOAT_SEAT_PORT_POS
	if _float_cabin:
		_float_cabin.animate_unbuckle(0.0)
		_float_cabin.set_seatbelt_visible(true, "seat_port")
	print("[SEAT] BELTED seat=seat_port")
	_refresh_hud(true)


func _tick_flight(dt: float) -> void:
	if _flight_stage == FlightStage.LANDED or _flight_stage == FlightStage.ORBIT_HOLD:
		return
	_flight_t += dt
	if _flight_stage == FlightStage.DESCEND_RAIL:
		var u := clampf(_flight_t / 14.0, 0.0, 1.0)
		var ease_u := 1.0 - pow(1.0 - u, 1.85)
		_ship_alt_m = lerpf(1000.0, 100.0, ease_u)
		if _flight_t >= 14.0:
			_flight_stage = FlightStage.DESCEND_QUIET
			_flight_t = 0.0
			if _descent_audio:
				_descent_audio.fade_raptor_out(2.0)
			print("[DESCENT] HANDOVER_QUIET alt=%.1f" % _ship_alt_m)
	elif _flight_stage == FlightStage.DESCEND_QUIET:
		_ship_alt_m = maxf(0.0, _ship_alt_m - 5.0 * dt)
		if _flight_t >= 0.50:
			_flight_stage = FlightStage.DESCEND_AUTOLAND
			_flight_t = 0.0
			if _descent_audio:
				_descent_audio.start_settle_sequence()
			print("[DESCENT] AUTOLAND_SETTLE alt=%.1f" % _ship_alt_m)
	elif _flight_stage == FlightStage.DESCEND_AUTOLAND:
		var u2 := clampf(_flight_t / 11.5, 0.0, 1.0)
		var ease_u2 := 1.0 - pow(1.0 - u2, 2.2)
		_ship_alt_m = lerpf(97.5, 0.0, ease_u2)
		if u2 >= 1.0 or _ship_alt_m <= 0.01:
			_ship_alt_m = 0.0
			_flight_stage = FlightStage.LANDED
			if _ship_root:
				_ship_root.position.y = 0.0
			_fit_ship_legs_to_terrain(_hls_main)
			if _descent_audio:
				_descent_audio.stop_settle_sequence()
				_descent_audio.start_post_landing_silence()
			print("[DESCENT] LANDED_IN_CABIN pos=(%.2f,%.2f,%.2f) unbuckle_available=true" % [player_pos.x, player_pos.y, player_pos.z])
			_say("cabin_landed", "Touchdown at Shackleton Rim. Unbuckle and climb down the floor hatch to Deck 1 berths.")
			_update_guide_light()
			_refresh_hud(true)
	if _ship_root:
		_ship_root.position.y = _ship_alt_m
	if _float_cabin:
		_float_cabin.set_shader_y_offset(_ship_alt_m + FLOAT_CABIN_Y)


func set_viewport_size(w: int, h: int) -> void:
	if get_window():
		get_window().size = Vector2i(w, h)


func _tick_companion(dt: float) -> void:
	if not _companion or not is_instance_valid(_companion) or _script_cam_override:
		return
	var p_deck: int = _player_deck if _on_airlock_deck else 3

	# Ensure parent matches current companion deck without changing world position
	var desired_parent: Node = _ship_root if _comp_deck <= 2 else self
	if desired_parent and _companion.get_parent() != desired_parent:
		var gp := _companion.global_position
		_companion.get_parent().remove_child(_companion)
		desired_parent.add_child(_companion)
		_companion.global_position = gp

	# Hold position while player drives the rover
	if mode == Mode.DRIVING and _comp_deck == 3:
		_companion.call("set_pose", "stand")
		_companion.call("set_body_pitch", 0.0)
		_companion.call("set_locomotion", 0.0)
		_companion.call("set_look_target", rover_pos + Vector3(0.0, 1.4, 0.0))
		return

	# Active head-first hatch or airlock-elevator traversal
	if _comp_transit_state == "through_hatch":
		_comp_transit_t += dt
		var dur := 1.35
		var t := clampf(_comp_transit_t / dur, 0.0, 1.0)
		var sm := t * t * (3.0 - 2.0 * t)
		_companion.position = _comp_transit_from.lerp(_comp_transit_to, sm)
		_companion.call("set_pose", "stand")
		_companion.call("set_locomotion", 1.45)
		var pitch_amp := 1.35 if _comp_transit_dir < 0 else 0.85
		_companion.call("set_body_pitch", sin(t * PI) * pitch_amp)
		if t >= 1.0:
			_comp_deck = _comp_transit_target_deck
			_comp_transit_state = ""
			_companion.call("set_body_pitch", 0.0)
		return
	elif _comp_transit_state == "airlock_drop":
		_comp_transit_t += dt
		var dur_d := 2.40
		var t_d := clampf(_comp_transit_t / dur_d, 0.0, 1.0)
		var sm_d := t_d * t_d * (3.0 - 2.0 * t_d)
		_companion.position = _comp_transit_from.lerp(_comp_transit_to, sm_d)
		_companion.call("set_pose", "stand")
		_companion.call("set_locomotion", 1.6 if t_d < 0.35 or t_d > 0.75 else 0.8)
		_companion.call("set_body_pitch", sin(t_d * PI) * 0.65 if t_d < 0.45 else 0.0)
		if t_d >= 1.0:
			_comp_deck = _comp_transit_target_deck
			_comp_transit_state = ""
			_companion.call("set_body_pitch", 0.0)
		return

	# Need to change decks? Walk to the connecting hatch/airlock and traverse head-first
	if _comp_deck != p_deck:
		var next_deck := _comp_deck + (1 if p_deck > _comp_deck else -1)
		var wp := Vector3.ZERO
		var dest := Vector3.ZERO
		if _comp_deck == 0 and next_deck == 1:
			wp = FLOAT_HATCH_POS
			dest = Vector3(0.0, DECK1_Y, 1.10)
		elif _comp_deck == 1 and next_deck == 0:
			wp = Vector3(0.0, DECK1_Y, 1.10)
			dest = FLOAT_HATCH_POS
		elif _comp_deck == 1 and next_deck == 2:
			wp = Vector3(0.0, DECK1_Y, 1.50)
			dest = Vector3(0.0, ELEVATOR_TOP_Y, 1.50)
		elif _comp_deck == 2 and next_deck == 1:
			wp = Vector3(0.0, ELEVATOR_TOP_Y, 1.50)
			dest = Vector3(0.0, DECK1_Y, 1.50)
		elif _comp_deck == 2 and next_deck == 3:
			wp = Vector3(0.45, ELEVATOR_TOP_Y, ELEVATOR_Z - 0.15)
			dest = Vector3(0.55, sample_terrain_y(0.55, ELEVATOR_Z), ELEVATOR_Z)
		elif _comp_deck == 3 and next_deck == 2:
			wp = Vector3(0.55, sample_terrain_y(0.55, ELEVATOR_Z), ELEVATOR_Z)
			dest = Vector3(0.45, ELEVATOR_TOP_Y, ELEVATOR_Z - 0.15)
		var pos_cur := _companion.position
		var dxz := Vector2(wp.x - pos_cur.x, wp.z - pos_cur.z)
		var dist_wp := dxz.length()
		if dist_wp <= 0.35:
			_comp_transit_from = pos_cur
			_comp_transit_to = dest
			_comp_transit_target_deck = next_deck
			_comp_transit_dir = -1 if next_deck > _comp_deck else 1
			_comp_transit_t = 0.0
			_comp_transit_state = "airlock_drop" if ((_comp_deck == 2 and next_deck == 3) or (_comp_deck == 3 and next_deck == 2)) else "through_hatch"
			print("[KOWALSKI] HATCH_TRANSIT from_deck=%d to_deck=%d dir=%d head_first=true" % [_comp_deck, next_deck, _comp_transit_dir])
			return
		var dir_v := dxz / maxf(dist_wp, 0.001)
		var spd := 2.15
		_companion.position.x += dir_v.x * spd * dt
		_companion.position.z += dir_v.y * spd * dt
		if _comp_deck == 3:
			_companion.position.y = sample_terrain_y(_companion.position.x, _companion.position.z)
		_companion.rotation.y = lerp_angle(_companion.rotation.y, atan2(dir_v.x, dir_v.y), clampf(dt * 10.0, 0.0, 1.0))
		_companion.call("set_pose", "stand")
		_companion.call("set_body_pitch", 0.35 if (_comp_deck == 2 and pos_cur.z > 2.2) else 0.0)
		_companion.call("set_locomotion", spd)
		return

	# Same deck follow
	if _comp_deck == 0 and _flight_stage == FlightStage.ORBIT_HOLD:
		var ctgt0 := Vector3(0.95, FLOAT_CABIN_Y + 0.12, -1.65)
		_companion.position = _companion.position.lerp(ctgt0, clampf(dt * 2.5, 0.0, 1.0))
		_companion.call("set_pose", "float")
		_companion.call("set_body_pitch", 0.0)
		_companion.call("set_locomotion", 0.0)
		_companion.call("set_look_target", player_pos + Vector3(0.0, 1.65, 0.0))
		return

	_companion.call("set_pose", "stand")
	_companion.call("set_body_pitch", 0.0)
	var fwd := Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))
	var right := Vector3(cos(look_yaw), 0.0, -sin(look_yaw))
	var tgt := player_pos - fwd * 2.0 + right * 1.15
	if _comp_deck == 0:
		tgt.y = FLOAT_CABIN_Y
		var r0 := Vector2(tgt.x, tgt.z)
		if r0.length() > 3.1:
			r0 = r0.normalized() * 3.1
			tgt.x = r0.x; tgt.z = r0.y
	elif _comp_deck == 1:
		tgt.y = DECK1_Y
		var r1 := Vector2(tgt.x, tgt.z)
		if r1.length() > DECK_DISC_RADIUS - 0.35:
			r1 = r1.normalized() * (DECK_DISC_RADIUS - 0.35)
			tgt.x = r1.x; tgt.z = r1.y
	elif _comp_deck == 2:
		tgt.y = ELEVATOR_TOP_Y
		tgt.z = clampf(tgt.z, -DECK_DISC_RADIUS + 0.35, AIRLOCK_INNER_Z - 0.25 if not _inner_door_open else ELEVATOR_Z + 0.35)
		tgt.x = clampf(tgt.x, -1.2, 1.2)
	else:
		tgt.y = sample_terrain_y(tgt.x, tgt.z)

	var delta_xz := Vector2(tgt.x - _companion.position.x, tgt.z - _companion.position.z)
	var dist := delta_xz.length()
	if dist > 0.45:
		var spd := clampf(dist * 1.4, 1.35, 2.45)
		var step_d := minf(spd * dt, dist)
		var dir2 := delta_xz / dist
		_companion.position.x += dir2.x * step_d
		_companion.position.z += dir2.y * step_d
		_companion.position.y = tgt.y if _comp_deck <= 2 else sample_terrain_y(_companion.position.x, _companion.position.z)
		_companion.rotation.y = lerp_angle(_companion.rotation.y, atan2(dir2.x, dir2.y), clampf(dt * 10.0, 0.0, 1.0))
		_companion.call("set_locomotion", spd)
	else:
		_companion.call("set_locomotion", 0.0)
	_companion.call("set_look_target", player_pos + Vector3(0.0, 1.65, 0.0))


func _sync_audio_flags() -> void:
	if _descent_audio:
		_descent_audio.set_conduction_contact(_is_belted)
		audio_raptor_active = _descent_audio.raptor_active
		audio_settle_active = _descent_audio.settle_active
	if _audio:
		if mode != Mode.DRIVING:
			_audio.set_rover_speed(0.0, false)
		if elev_dir == 0:
			_audio.set_elevator(false, false)
		if mode != Mode.WALKING or _flight_stage == FlightStage.ORBIT_HOLD:
			_audio.set_step_gated(false)
		audio_elev_active = _audio.elev_audio_active
		audio_rover_active = _audio.rover_audio_active
		audio_own_step_gated = _audio.step_audio_gated
		audio_companion_step_active = _audio.companion_step_audio_active


func _fit_ship_legs_to_terrain(ship: Node3D) -> void:
	if not ship or not ship.has_method("set_leg_extension"):
		return
	var landed_origin := ship.position
	var exts := [0.0, 0.0, 0.0, 0.0]
	for i in range(4):
		var rest_local: Vector3 = ship.call("get_foot_rest_position", i)
		var rest_world: Vector3 = landed_origin + (ship.global_basis * rest_local)
		var drop1: float = rest_world.y - sample_terrain_y(rest_world.x, rest_world.z)
		var e1: float = clampf(drop1 / 0.8956, 0.0, 2.5)
		ship.call("set_leg_extension", i, e1)

		var cur_local: Vector3 = ship.call("get_foot_position", i)
		var cur_world: Vector3 = landed_origin + (ship.global_basis * cur_local)
		var drop2: float = rest_world.y - sample_terrain_y(cur_world.x, cur_world.z)
		var e2: float = clampf(drop2 / 0.8956, 0.0, 2.5)
		ship.call("set_leg_extension", i, e2)
		exts[i] = snappedf(e2, 0.0001)
	var errs := [0.0, 0.0, 0.0, 0.0]
	for i in range(4):
		var f_world: Vector3 = landed_origin + (ship.global_basis * (ship.call("get_foot_position", i) as Vector3))
		var terr_y: float = sample_terrain_y(f_world.x, f_world.z)
		errs[i] = snappedf(f_world.y - terr_y, 0.0001)
	if ship == _hls_main:
		hls_leg_extensions = exts
		hls_leg_errors_m = errs
	print("[HLS] LEG_FIT ship=%s ext=%s err_m=%s" % [ship.name, str(exts), str(errs)])


func _log_drift_state() -> void:
	print("[DRIFT] stage=%d deck=%d on_deck=%s belted=%s zero_g=%s" % [
		_flight_stage, _player_deck, str(_on_airlock_deck), str(_is_belted), str(is_zero_g_drift())
	])


func _style_hls_interior_viewport() -> void:
	if not _hls_main:
		return
	var vp_inner := _hls_main.find_child("ViewportInner", true, false) as MeshInstance3D
	if vp_inner:
		var m_wall := StandardMaterial3D.new()
		m_wall.albedo_color = Color(0.94, 0.915, 0.885)
		m_wall.roughness = 0.58
		m_wall.metallic = 0.04
		if ResourceLoader.exists("res://assets/textures/interior_wall_albedo.png"):
			m_wall.albedo_texture = load("res://assets/textures/interior_wall_albedo.png")
			m_wall.uv1_scale = Vector3(2.5, 1.5, 1.0)
		m_wall.emission_enabled = true
		m_wall.emission = Color(0.32, 0.31, 0.30)
		m_wall.emission_energy_multiplier = 0.70
		vp_inner.material_override = m_wall
	var win_frames := _hls_main.find_child("Windows", true, false) as MeshInstance3D
	if win_frames:
		var m_frame := StandardMaterial3D.new()
		m_frame.albedo_color = Color(0.48, 0.50, 0.54)
		m_frame.metallic = 0.35
		m_frame.roughness = 0.44
		m_frame.emission_enabled = true
		m_frame.emission = Color(0.16, 0.17, 0.18)
		m_frame.emission_energy_multiplier = 0.40
		win_frames.material_override = m_frame
	var win_panes := _hls_main.find_child("WindowPanes", true, false) as MeshInstance3D
	if win_panes:
		var m_pane := StandardMaterial3D.new()
		m_pane.cull_mode = BaseMaterial3D.CULL_DISABLED
		m_pane.albedo_color = Color(0.24, 0.26, 0.29)
		m_pane.metallic = 0.28
		m_pane.roughness = 0.16
		m_pane.emission_enabled = true
		m_pane.emission = Color(0.18, 0.20, 0.23)
		m_pane.emission_energy_multiplier = 0.45
		win_panes.material_override = m_pane
