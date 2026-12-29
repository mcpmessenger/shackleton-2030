# Shackleton 2030 — Wave 3A: Powered Descent & Landing (0.4.0).
# Implements SURFACE-ACT.md §1 strictly against FACTS.md propulsion rules:
# - Part 0: Locked 2030-06-24T12:00Z ephemeris verified against baked Site04 LOLA DEM horizon.
# - Part 1: 1,000 m -> ~100 m Raptor powered descent on rails + receding Orion visual.
# - Part 2: ~100 m handover (Raptor cutoff -> 0.5 s quiet -> mid-body methox ring lights), player flies.
# - Part 3: Below ~30 m flat ballistic regolith dust sheet (vacuum physics, no billowing cloud).
# - Part 4: Safe touchdown (<= 2.0 m/s, <= 8.0 deg, inside 120 m LZ), leg compression, silence + hull creaks.
# - Part 5: Honest crash state (tipping, emergency lighting, reset returns to 100 m handover).
class_name DescentScene
extends Node3D

signal menu_requested()
signal airlock_ready()

# --- Part 0: Locked 2030 Mission Date Constants (Site04 Shackleton Rim LZ) ---
# Verified by game/tools/compute_date_lock.py against game/data/shackleton_dem.bin
const LOCK_DATE := "2030-06-24T12:00Z"
const LOCK_LZ_GRID_R := 40
const LOCK_LZ_GRID_C := 38
const LOCK_LZ_LAT_DEG := -89.7935
const LOCK_LZ_LON_DEG := -154.80
const LOCK_LZ_ELEV_M := 1714.5
const LOCK_LZ_SLOPE_DEG := 4.46
const LOCK_SUN_AZ_DEG := 49.9
const LOCK_SUN_EL_DEG := 0.60
const LOCK_EARTH_AZ_DEG := 160.1
const LOCK_EARTH_EL_DEG := 5.25
const LOCK_EARTH_HORIZON_DEG := -5.79
const LOCK_EARTH_CLEARANCE_DEG := 11.04
const LOCK_EARTH_ILLUM := 0.67
const LOCK_EARTH_VISIBLE := true
const TERRAIN_YAW_DEG := 5.26  # Aligns selenographic earth_lon (+5.26 E) straight ahead along -Z

const DEM_BIN_PATH := "res://data/shackleton_dem.bin"
const DEM_NORM_PATH := "res://textures/shackleton_lola_normals.png"
const EARTH_TEX_PATH := "res://textures/earth_viirs_recent.jpg"
const MOON_RADIUS_M := 1737400.0

# --- Tuning Constants (disclosed in WAVE3A-REPORT.md) ---
const PROFILE_START_ALT_M := 1000.0
const HANDOVER_ALT_M := 100.0
const DUST_START_ALT_M := 30.0
const RAIL_DURATION_SEC := 14.0
const HANDOVER_QUIET_SEC := 0.50
const CABIN_EYE_HEIGHT_M := 32.0        # HLS cabin height above footpads (per FACTS ~35 m elevator)
const LUNAR_GRAVITY := 1.62             # m/s^2
const RING_HOVER_THROTTLE := 0.50       # hover thrust = LUNAR_GRAVITY
const RING_MAX_ACCEL := 4.20            # m/s^2 max upward ring thrust (at throttle=1.0)
const HANDOVER_INIT_VSPEED := -5.0      # m/s calm initial descent rate at handover
const HANDOVER_INIT_THROTTLE := 0.45    # gentle descent unless player flares
const LATERAL_ACCEL := 2.20             # m/s^2 max horizontal ring translation accel
const LATERAL_MAX_SPEED := 14.0         # m/s clamp
const STABILIZE_DAMP := 2.8             # 1/s lateral & tilt damping when Space/A held
const TILT_MAX_DEG := 12.5              # deg max body tilt under hard lateral thrust
const SAFE_VSPEED_MAX := 2.0            # m/s touchdown limit
const SAFE_TILT_MAX_DEG := 8.0          # deg touchdown limit
const LZ_RADIUS_M := 120.0              # m landing zone radius
const LEG_COMPRESS_M := 0.45            # m gear compression on touchdown
const THROTTLE_RATE := 0.52             # units/sec on Q/E or LT/RT
const LOOK_SENS := 0.0028               # rad/px mouse look
const AUTOLAND_ENABLED := true          # 0.4.1: ship flies itself from 1,000 m -> contact; player rides
const MANUAL_FLIGHT_ENABLED := false    # dormant manual controls (retired from shipped flow)

enum Phase { RAIL, HANDOVER_QUIET, MANUAL, LANDED, CRASHED }

var camera_anchor := Vector3(0.0, PROFILE_START_ALT_M + CABIN_EYE_HEIGHT_M, 0.0)
var camera_look_at := Vector3(0.0, PROFILE_START_ALT_M + CABIN_EYE_HEIGHT_M, -100.0)
var extra_monitors: Array = []
var panel: BeatPanel  # Left HUD panel (also exposed as BeatPanel for main.gd interaction)
var _panel_right: BeatPanel
var _visor_unbuckle_panel: BeatPanel = null
var _visor_hint_lbl: Label3D = null
var _visor_hint_timer: float = 0.0
var _objectives: ObjectiveSystem = null
var _look := SharedLook.new()
var _xr_right: XRController3D = null


func set_objective_system(obj: ObjectiveSystem) -> void:
	_objectives = obj


func set_xr_controllers(_left_ctrl: XRController3D, right_ctrl: XRController3D) -> void:
	_xr_right = right_ctrl

# Scene nodes
var _terrain_mesh: MeshInstance3D
var _skirt_mesh: MeshInstance3D
var _earth_mesh: MeshInstance3D
var _orion_node: Node3D
var _lz_ring_group: Node3D
var _dust_group: Node3D
var _dust_sheet_mat: ShaderMaterial
var _dust_streaks: MultiMeshInstance3D
var _dust_streak_data: Array = []
var _ship_rig: Node3D
const OPTIMUS_PLAYER_SCRIPT = preload("res://optimus_player/optimus_player.gd")
var _robot: Node3D = null
var _real_cabin: CabinBuilder = null
var _cabin_group: Node3D
var _cabin_fill_light: OmniLight3D
var _cabin_key_light: DirectionalLight3D
var _ring_glow_left: MeshInstance3D
var _ring_glow_right: MeshInstance3D
var _ring_glow_mat: StandardMaterial3D
var _emergency_mat: StandardMaterial3D
var _emergency_strip: MeshInstance3D
var _cabin_wall_mat: StandardMaterial3D
var _cabin_trim_mat: StandardMaterial3D
var _audio: DescentAudio
var _we: WorldEnvironment

# Loaded DEM data for exact bilinear altitude queries
var _dem_n := 0
var _dem_tile_m := 16000.0
var _dem_elevs := PackedFloat32Array()
var _lz_raw_x := 0.0
var _lz_raw_y := 0.0
var _lz_raw_z := 0.0
var _terrain_yaw_rad := deg_to_rad(TERRAIN_YAW_DEG)

# Live flight state
var phase: int = Phase.RAIL
var ship_pos := Vector3(0.0, PROFILE_START_ALT_M, 0.0) # footpad position relative to LZ ground (0,0,0)
var ship_vel := Vector3.ZERO
var throttle := HANDOVER_INIT_THROTTLE
var pitch_deg := 0.0
var roll_deg := 0.0
var yaw_deg := 0.0
var look_yaw := 0.0
var look_pitch := -0.09  # slight downward glance during descent so rim + black crater + sky fill view
var lox_pct := 62.4
var ch4_pct := 65.1
var alt_agl := PROFILE_START_ALT_M
var leg_compress := 0.0
var crash_tilt_target := Vector2.ZERO
var crash_progress := 0.0
var crash_reason := ""

# Timers & one-shot flags
var _phase_t := 0.0
var _total_t := 0.0
var _hud_timer := 0.0
var _quiet_timer := 0.0
var _dust_logged := false
var _handover_logged := false
var _callout_flags: Dictionary = {}
var _current_caption := ""
var _ring_glow_level := 0.0

# Input state (desktop + gamepad + verify script)
var _mouse_dragging := false
var _last_mouse_pos := Vector2.ZERO
var _script_events: Array = []
var _script_fired: Dictionary = {}
var _script_override_active := false
var _script_throttle := -1.0
var _script_move := Vector2.ZERO
var _script_stabilize := false
var _autopilot_hover := AUTOLAND_ENABLED
var _verify_cfg: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func build(verify_cfg: Dictionary = {}) -> void:
	name = "DescentScene"
	_verify_cfg = verify_cfg
	_rng.seed = 20300624

	_audio = DescentAudio.new()
	_audio.name = "DescentAudio"
	add_child(_audio)

	_build_environment()
	_build_starfield()
	_load_and_build_terrain()
	_build_earth_viirs()
	_build_lz_beacon()
	_build_dust_sheet()
	_build_orion_recede()
	_build_ship_cabin_and_hud()

	# Load optional scripted verification timeline
	var ds: Variant = _verify_cfg.get("descent_script", null)
	if ds is Array:
		_script_events = ds

	_log_datelock()
	_reset_to_rail_start()


func _log_datelock() -> void:
	print("[DATELOCK] date=%s sun_az=%.1f sun_el=%.2f earth_az=%.1f earth_el=%.2f earth_visible=%s" % [
		LOCK_DATE, LOCK_SUN_AZ_DEG, LOCK_SUN_EL_DEG,
		LOCK_EARTH_AZ_DEG, LOCK_EARTH_EL_DEG,
		"true" if LOCK_EARTH_VISIBLE else "false",
	])


func _reset_to_rail_start() -> void:
	phase = Phase.RAIL
	_phase_t = 0.0
	_total_t = 0.0
	_quiet_timer = 0.0
	_dust_logged = false
	_handover_logged = false
	_callout_flags.clear()
	_script_fired.clear()
	_script_override_active = false
	_script_throttle = -1.0
	_script_move = Vector2.ZERO
	_script_stabilize = false
	crash_reason = ""
	crash_progress = 0.0
	leg_compress = 0.0
	lox_pct = 62.4
	ch4_pct = 65.1
	pitch_deg = 0.0
	roll_deg = 0.0
	_look.set_angles(0.0, -0.09)
	throttle = HANDOVER_INIT_THROTTLE
	ship_pos = Vector3(0.0, PROFILE_START_ALT_M, 0.0)
	ship_vel = Vector3(0.0, -52.0, 0.0)
	alt_agl = PROFILE_START_ALT_M
	_set_emergency_lighting(false)
	_set_ring_glow(0.0)
	if _dust_group:
		_dust_group.visible = false
	if _orion_node:
		_orion_node.visible = true
	_audio.stop_all()
	_audio.set_raptor(0.92)
	_update_ship_transform()
	_say("profile_start", "Raptors at descent thrust. Shackleton rim ahead. Permanent station target below.")
	print("[DESCENT] PROFILE_START alt=%d" % int(PROFILE_START_ALT_M))
	_refresh_hud(true)


func reset_to_handover() -> void:
	# Part 5: reset always returns to the 100 m handover (never 1,000 m)
	phase = Phase.MANUAL
	_phase_t = 0.0
	_quiet_timer = 0.0
	_dust_logged = false
	_callout_flags.clear()
	_callout_flags["profile_start"] = true
	_callout_flags["handover"] = true
	_script_override_active = false
	_script_throttle = -1.0
	_script_move = Vector2.ZERO
	_script_stabilize = false
	crash_reason = ""
	crash_progress = 0.0
	leg_compress = 0.0
	lox_pct = 21.8
	ch4_pct = 24.0
	pitch_deg = 0.0
	roll_deg = 0.0
	_look.set_angles(0.0, -0.04)
	throttle = HANDOVER_INIT_THROTTLE
	ship_pos = Vector3(0.0, HANDOVER_ALT_M, 0.0)
	ship_vel = Vector3(0.0, HANDOVER_INIT_VSPEED, 0.0)
	alt_agl = ship_pos.y - sample_terrain_y(ship_pos.x, ship_pos.z)
	_set_emergency_lighting(false)
	_set_ring_glow(0.75)
	if _dust_group:
		_dust_group.visible = false
	if _orion_node:
		_orion_node.visible = false
	_audio.stop_all()
	_audio.set_ring(0.65)
	_update_ship_transform()
	_say("reset_handover", "Ring has the ship. Reset to 100 meters.")
	print("[DESCENT] RESET_HANDOVER alt=%.1f" % alt_agl)
	_refresh_hud(true)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0015, 0.002, 0.0045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.72, 0.84)
	env.ambient_light_energy = 0.44
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	VisualGrade.apply(env)
	_we = WorldEnvironment.new()
	_we.name = "DescentEnvironment"
	_we.environment = env
	add_child(_we)

	_cabin_key_light = DirectionalLight3D.new()
	_cabin_key_light.name = "PolarSunCabinKey"
	_cabin_key_light.transform = Transform3D(Basis.looking_at(Vector3(0.75, -0.32, 0.58).normalized(), Vector3.UP), Vector3.ZERO)
	_cabin_key_light.light_color = Color(1.0, 0.98, 0.95)
	_cabin_key_light.light_energy = 0.95
	_cabin_key_light.shadow_enabled = false
	add_child(_cabin_key_light)


func _build_starfield() -> void:
	var star_count := 320
	var dot := BoxMesh.new()
	dot.size = Vector3(5.5, 5.5, 5.5)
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
	rng.seed = 203030
	for i in range(star_count):
		var yaw := rng.randf_range(-1.8, 1.8)
		var pitch := rng.randf_range(-0.08, 1.25)
		var dist := rng.randf_range(5200.0, 6800.0)
		var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		var s := rng.randf_range(0.55, 1.50)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), dir * dist))
		var b := rng.randf_range(0.48, 1.0)
		mm.set_instance_color(i, Color(b * 0.94, b * 0.97, b))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Starfield"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _load_and_build_terrain() -> void:
	if not FileAccess.file_exists(DEM_BIN_PATH):
		push_error("[DESCENT] Missing baked NASA LOLA DEM: " + DEM_BIN_PATH)
		return
	var f := FileAccess.open(DEM_BIN_PATH, FileAccess.READ)
	if f == null:
		push_error("[DESCENT] Failed to open DEM: " + DEM_BIN_PATH)
		return
	var magic := f.get_buffer(4).get_string_from_ascii()
	if magic != "SHK1":
		push_error("[DESCENT] Invalid DEM magic: " + magic)
		return
	_dem_n = f.get_32()
	_dem_tile_m = f.get_float()
	var min_elev := f.get_float()
	var max_elev := f.get_float()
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

	# True 1:1 scale 16,000 m x 16,000 m Shackleton Site04 terrain mesh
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
			var py := _dem_elevs[idx] - _lz_raw_y
			verts[idx] = Vector3(px, py, pz)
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
			indices[k] = i0
			indices[k + 1] = i1
			indices[k + 2] = i2
			indices[k + 3] = i1
			indices[k + 4] = i3
			indices[k + 5] = i2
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
	# Locked grazing polar sunlight (sun_el=0.60 deg, raking from left/west across Shackleton rim into crater bowl)
	var sun_az_rad := deg_to_rad(255.0)
	var sun_el_rad := deg_to_rad(LOCK_SUN_EL_DEG + 1.8) # tiny shader boost for slope readability while keeping crater black
	var baked_sun_dir := Vector3(cos(deg_to_rad(215.0)) * cos(deg_to_rad(3.2)), sin(deg_to_rad(3.2)), sin(deg_to_rad(215.0)) * cos(deg_to_rad(3.2))).normalized()
	var locked_sun_dir := Vector3(sin(sun_az_rad) * cos(sun_el_rad), sin(sun_el_rad), -cos(sun_az_rad) * cos(sun_el_rad)).normalized()
	var shade_sun := locked_sun_dir.lerp(baked_sun_dir, 0.72).normalized()

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D lola_map : filter_linear, repeat_disable;
uniform vec3 sun_dir_local = vec3(-0.82, 0.06, -0.57);
uniform float is_skirt = 0.0;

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

	// Multi-scale regolith micro-grain for crisp motion & altitude cueing near touchdown
	float g_far = noise2(v_world_pos.xz * 0.018);
	float g_mid = noise2(v_world_pos.xz * 0.095);
	float g_near = noise2(v_world_pos.xz * 0.42);
	float grain = (g_far - 0.5) * 0.12 + (g_mid - 0.5) * 0.12 + (g_near - 0.5) * 0.08;

	vec3 l = normalize(sun_dir_local);
	vec3 n_hi = normalize(vec3(n.x * 2.4, n.y, n.z * 2.4));
	float ndl = max(dot(n_hi, l), 0.0);
	float relief = ndl / (max(l.y, 0.04) + 0.28);
	float lommel = pow(clamp(relief, 0.0, 2.3), 0.85);
	float base_albedo = clamp(mix(0.28, 0.82, norm_elev) + grain * 1.15, 0.10, 0.90);

	// Permanently shadowed crater bowl stays a stark black lake (low elevation < ~0.58)
	float bowl_dark = smoothstep(0.42, 0.72, norm_elev);
	float lit = lommel * mix(0.025, 1.16, shadow_vis * shadow_vis) * mix(0.18, 1.0, bowl_dark) + 0.008;
	if (is_skirt > 0.5) {
		float dist_fade = clamp(length(v_world_pos.xz) / 14500.0, 0.0, 1.0);
		lit = mix(0.22, 0.05, dist_fade) + grain * 0.06;
		base_albedo = mix(0.32, 0.16, dist_fade);
	}
	ALBEDO = vec3(0.95, 0.96, 1.0) * base_albedo * lit;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("lola_map", norm_tex)
	mat.set_shader_parameter("sun_dir_local", shade_sun)
	mat.set_shader_parameter("is_skirt", 0.0)

	_terrain_mesh = MeshInstance3D.new()
	_terrain_mesh.name = "ShackletonLola1to1"
	_terrain_mesh.mesh = arr_mesh
	_terrain_mesh.material_override = mat
	_terrain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_terrain_mesh.rotation = Vector3(0.0, _terrain_yaw_rad, 0.0)
	add_child(_terrain_mesh)

	_build_outer_horizon_skirt(norm_tex, shade_sun, shader)
	print("[DESCENT] Loaded 1:1 Site04 DEM %dx%d tile=%.0fm LZ_elev=%.1fm (range %.0f..%.0fm)" % [
		_dem_n, _dem_n, _dem_tile_m, _lz_raw_y, min_elev, max_elev
	])


func _build_outer_horizon_skirt(norm_tex: Texture2D, shade_sun: Vector3, shader: Shader) -> void:
	var segs := 64
	var r_inner := 6200.0
	var r_outer := 15500.0
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()

	for i in range(segs + 1):
		var a := float(i) / float(segs) * TAU
		var ca := cos(a)
		var sa := sin(a)
		var curv_in := (r_inner * r_inner) / (2.0 * MOON_RADIUS_M)
		var curv_out := (r_outer * r_outer) / (2.0 * MOON_RADIUS_M)
		verts.append(Vector3(ca * r_inner, -480.0 - curv_in, sa * r_inner))
		verts.append(Vector3(ca * r_outer, -540.0 - curv_out, sa * r_outer))
		uvs.append(Vector2(ca * 0.45 + 0.5, sa * 0.45 + 0.5))
		uvs.append(Vector2(ca * 0.49 + 0.5, sa * 0.49 + 0.5))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)

	for i in range(segs):
		var b := i * 2
		indices.append(b)
		indices.append(b + 1)
		indices.append(b + 2)
		indices.append(b + 1)
		indices.append(b + 3)
		indices.append(b + 2)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices

	var sm := ArrayMesh.new()
	sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var s_mat := ShaderMaterial.new()
	s_mat.shader = shader
	s_mat.set_shader_parameter("lola_map", norm_tex)
	s_mat.set_shader_parameter("sun_dir_local", shade_sun)
	s_mat.set_shader_parameter("is_skirt", 1.0)

	_skirt_mesh = MeshInstance3D.new()
	_skirt_mesh.name = "PolarHorizonSkirt"
	_skirt_mesh.mesh = sm
	_skirt_mesh.material_override = s_mat
	_skirt_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_skirt_mesh)


func sample_terrain_y(world_x: float, world_z: float) -> float:
	if _dem_n < 2 or _dem_elevs.is_empty():
		return 0.0
	# Inverse Y rotation by -_terrain_yaw_rad into DEM local coords relative to LZ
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
	var h := (h00 * (1.0 - fu) + h10 * fu) * (1.0 - fv) + (h01 * (1.0 - fu) + h11 * fu) * fv
	return h - _lz_raw_y


func _build_earth_viirs() -> void:
	var earth_tex := ResourceLoader.load(EARTH_TEX_PATH) as Texture2D
	if earth_tex == null:
		push_error("[DESCENT] Missing NASA GIBS Earth texture: " + EARTH_TEX_PATH)
		return

	# Place Earth at 4,200 m distance straight ahead (-Z) at locked elevation +5.25 deg,
	# angular diameter ~2.15 deg (real Earth seen from the Moon!) -> radius ~79 m
	var dist := 4200.0
	var el_rad := deg_to_rad(LOCK_EARTH_EL_DEG)
	var earth_pos := Vector3(-40.0, sin(el_rad) * dist + CABIN_EYE_HEIGHT_M, -cos(el_rad) * dist)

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

varying vec3 v_world_normal;
varying vec3 v_world_pos;

void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 l = normalize(sun_dir);
	vec3 tex_col = texture(earth_tex, UV).rgb;
	float ndl = dot(n, l);
	// Locked gibbous terminator (~67% lit matching 2030-06-24T12:00Z Sun-Earth separation 110 deg)
	float day = smoothstep(-0.22, 0.24, ndl);
	float lit = day * (0.48 + 1.38 * max(ndl, 0.0));
	float dusk = day * (1.0 - smoothstep(0.0, 0.28, ndl));
	float fres = pow(1.0 - max(dot(n, v), 0.0), 2.8);
	vec3 atmo = vec3(0.32, 0.58, 0.90) * fres * (0.18 + 0.82 * day) * 0.95;
	ALBEDO = tex_col * lit * (1.0 + vec3(0.10, 0.02, -0.05) * dusk) + atmo;
}
"""
	# Matches ~67% gibbous Earth illumination from the polar left/west sun azimuth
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
	_earth_mesh.position = earth_pos
	# Upside-down orientation (rotation Z = 180 deg) as seen from the lunar South Pole!
	_earth_mesh.rotation_degrees = Vector3(0.0, 198.0, 180.0)
	add_child(_earth_mesh)
	_earth_mesh.add_child(VisualGrade.make_atmosphere_shell(sphere.radius * 1.035, e_sun, 1.25))


func _build_lz_beacon() -> void:
	# Subtle muted-blue SpaceX radar landing-zone ring draped on the Shackleton ridge at (0,0,0)
	_lz_ring_group = Node3D.new()
	_lz_ring_group.name = "LandingZoneBeacon"
	add_child(_lz_ring_group)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.306, 0.537, 0.769, 0.72)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var outer := MeshInstance3D.new()
	var ot := TorusMesh.new()
	ot.inner_radius = LZ_RADIUS_M - 2.4
	ot.outer_radius = LZ_RADIUS_M + 2.4
	ot.rings = 48
	ot.ring_segments = 6
	outer.mesh = ot
	outer.material_override = ring_mat
	outer.position = Vector3(0.0, 2.2, 0.0)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lz_ring_group.add_child(outer)

	var inner := MeshInstance3D.new()
	var it := TorusMesh.new()
	it.inner_radius = 18.0
	it.outer_radius = 20.4
	it.rings = 32
	it.ring_segments = 6
	inner.mesh = it
	inner.material_override = ring_mat
	inner.position = Vector3(0.0, 0.8, 0.0)
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lz_ring_group.add_child(inner)


func _build_dust_sheet() -> void:
	# Part 3: Flat ballistic regolith dust sheets (vacuum physics — zero billowing cloud!)
	_dust_group = Node3D.new()
	_dust_group.name = "BallisticDustSheet"
	_dust_group.visible = false
	add_child(_dust_group)

	var sheet := CylinderMesh.new()
	sheet.top_radius = 280.0
	sheet.bottom_radius = 280.0
	sheet.height = 0.04
	sheet.radial_segments = 48
	sheet.rings = 1

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float intensity = 0.0;
uniform float time_val = 0.0;

varying vec2 v_local;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	v_local = VERTEX.xz;
}

void fragment() {
	float r = length(v_local);
	float rn = r / 280.0;
	float ang = atan(v_local.y, v_local.x);
	// High-speed radial ballistic streaks racing straight outward from beneath the ship
	float spokes_a = sin(ang * 44.0 + hash12(vec2(floor(ang * 12.0), 1.0)) * 6.28);
	float spokes_b = sin(ang * 88.0 - 0.8);
	float streak = smoothstep(0.10, 0.92, spokes_a * 0.62 + spokes_b * 0.38);
	float wave = fract(rn * 5.2 - time_val * 2.1);
	float radial_mask = smoothstep(0.03, 0.14, rn) * (1.0 - smoothstep(0.55, 0.98, rn));
	float alpha = intensity * radial_mask * (0.28 + 0.52 * streak) * (0.55 + 0.45 * smoothstep(0.0, 0.5, wave));
	ALBEDO = vec3(0.76, 0.77, 0.79);
	ALPHA = clamp(alpha, 0.0, 0.72);
}
"""
	_dust_sheet_mat = ShaderMaterial.new()
	_dust_sheet_mat.shader = sh
	_dust_sheet_mat.set_shader_parameter("intensity", 0.0)
	_dust_sheet_mat.set_shader_parameter("time_val", 0.0)

	var disc := MeshInstance3D.new()
	disc.name = "DustSheetDisc"
	disc.mesh = sheet
	disc.material_override = _dust_sheet_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.position = Vector3(0.0, 1.4, 0.0)
	_dust_group.add_child(disc)

	# 180 flat ballistic regolith streak slivers arcing radially outward in one MultiMesh draw call
	var streak_count := 180
	var sliver := BoxMesh.new()
	sliver.size = Vector3(0.65, 0.16, 12.0)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(0.86, 0.87, 0.89, 0.78)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sliver.material = smat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sliver
	mm.instance_count = streak_count

	_dust_streaks = MultiMeshInstance3D.new()
	_dust_streaks.name = "BallisticDustStreaks"
	_dust_streaks.multimesh = mm
	_dust_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust_group.add_child(_dust_streaks)

	_dust_streak_data.clear()
	for i in range(streak_count):
		_dust_streak_data.append({
			"angle": _rng.randf_range(0.0, TAU),
			"phase": _rng.randf(),
			"speed": _rng.randf_range(0.55, 1.25),
			"arc_h": _rng.randf_range(2.4, 8.5),
		})


func _build_orion_recede() -> void:
	# Part 1: Short scripted visual — Orion recedes upward/left after undock in LLO
	_orion_node = SpacecraftModels.build_orion_exterior()
	_orion_node.name = "RecedingOrion"
	_orion_node.scale = Vector3(0.85, 0.85, 0.85)
	_disable_shadows_recursive(_orion_node)
	add_child(_orion_node)


func _disable_shadows_recursive(n: Node) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_disable_shadows_recursive(c)


func _build_ship_cabin_and_hud() -> void:
	_ship_rig = Node3D.new()
	_ship_rig.name = "HlsDescentRig"
	add_child(_ship_rig)

	_cabin_group = Node3D.new()
	_cabin_group.name = "HlsDescentCabin"
	_cabin_group.position = Vector3(0.0, CABIN_EYE_HEIGHT_M, 0.0)
	_ship_rig.add_child(_cabin_group)

	# Item 2 (Dec 27 playtest fix): Ride descent inside the REAL main HLS cabin (CabinBuilder),
	# removing the duplicate DescentStationShell box-cupola geometry while keeping descent HUD & callouts.
	var descent_hr := HandrailRegistry.new()
	descent_hr.name = "DescentHandrailRegistry"
	_cabin_group.add_child(descent_hr)
	var real_cabin := CabinBuilder.new()
	real_cabin.name = "HlsCabinShell"
	real_cabin.position = Vector3(0.0, -1.85, 0.0)
	_cabin_group.add_child(real_cabin)
	real_cabin.build(descent_hr)
	_real_cabin = real_cabin
	real_cabin.set_seatbelt_visible(true, "seat_port")

	_robot = OPTIMUS_PLAYER_SCRIPT.new()
	_robot.name = "DescentOptimusPlayer"
	real_cabin.add_child(_robot)
	var seat_yaw_rad := deg_to_rad(-10.0)
	var seat_fwd := Basis.from_euler(Vector3(0.0, seat_yaw_rad, 0.0)) * Vector3.FORWARD
	_robot.position = Vector3(-1.82, 0.0, 1.05) + seat_fwd * 0.43
	_robot.rotation = Vector3(0.0, seat_yaw_rad, 0.0)
	_robot.set_seated(true)
	_robot.advance(1.2)
	_robot.set_first_person(true)
	print("[DESCENT] SEATED_HELD phase=RAIL seated=%s eye_h=%.3f" % [str(_robot.is_seated()), _robot.get_eye_height()])

	_emergency_mat = StandardMaterial3D.new()
	_emergency_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_emergency_mat.albedo_color = Color(0.95, 0.18, 0.08)
	_emergency_strip = _box(Vector3(5.6, 0.08, 0.08), Vector3(0.0, 1.05, -3.72), _emergency_mat)
	_emergency_strip.name = "EmergencyBulkheadStrip"
	_emergency_strip.visible = false

	# Mid-body methox ring glow strips outside window bay edges (subtle cue when ring ignites!)
	_ring_glow_mat = StandardMaterial3D.new()
	_ring_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_glow_mat.albedo_color = Color(0.45, 0.72, 1.0, 0.0)
	_ring_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_glow_left = _box(Vector3(0.45, 0.12, 0.85), Vector3(-3.35, -0.55, -4.45), _ring_glow_mat)
	_ring_glow_right = _box(Vector3(0.45, 0.12, 0.85), Vector3(3.35, -0.55, -4.45), _ring_glow_mat)

	# Subtle cabin fill light (switches to red/amber emergency mode on crash)
	_cabin_fill_light = OmniLight3D.new()
	_cabin_fill_light.position = Vector3(0.0, 0.95, -0.6)
	_cabin_fill_light.light_color = Color(0.90, 0.94, 1.0)
	_cabin_fill_light.light_energy = 0.65
	_cabin_fill_light.omni_range = 8.0
	_cabin_fill_light.shadow_enabled = false
	_cabin_group.add_child(_cabin_fill_light)

	# Left flank glassmorphic SpaceX HUD display (flight telemetry)
	panel = BeatPanel.new()
	panel.name = "DescentHudLeft"
	_cabin_group.add_child(panel)
	panel.build(780, 440, Vector2(0.96, 0.54), "spacex", "descent_hud_left")
	panel.position = Vector3(-1.12, -0.52, -2.18)
	panel.rotation_degrees = Vector3(-14.0, 22.0, 0.0)
	panel.button_pressed.connect(_on_hud_button)

	# Right flank glassmorphic SpaceX HUD display (computer calls + controls + landing/crash actions)
	_panel_right = BeatPanel.new()
	_panel_right.name = "DescentHudRight"
	_cabin_group.add_child(_panel_right)
	_panel_right.build(780, 440, Vector2(0.96, 0.54), "spacex", "descent_hud_right")
	_panel_right.position = Vector3(1.12, -0.52, -2.18)
	_panel_right.rotation_degrees = Vector3(-14.0, -22.0, 0.0)
	_panel_right.button_pressed.connect(_on_hud_button)

	# Visor-fixed UNBUCKLE HUD chip (follows menu_cam in sync_camera_origin)
	var visor_chip := BeatPanel.new()
	visor_chip.name = "DescentVisorUnbuckle"
	add_child(visor_chip)
	visor_chip.build(520, 180, Vector2(0.42, 0.14), "spacex", "descent_visor_unbuckle")
	visor_chip.button_pressed.connect(_on_hud_button)
	_visor_unbuckle_panel = visor_chip

	extra_monitors = [_panel_right, _visor_unbuckle_panel]


func _box(sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cabin_group.add_child(mi)
	return mi


func set_first_person_camera(cam: Camera3D) -> void:
	if _robot and cam:
		_robot.first_person_camera = cam
		_robot.set_first_person(true)


func _on_hud_button(btn_id: String) -> void:
	if btn_id == "reset_ride":
		_reset_to_rail_start()
	elif btn_id == "reset_handover":
		reset_to_handover()
	elif btn_id == "menu":
		menu_requested.emit()
	elif btn_id == "airlock":
		if phase == Phase.LANDED:
			print("[SEAT] UNBUCKLED deck=descent_cabin")
			print("[DESCENT] UNBUCKLED_AFTER_TOUCHDOWN seated_was=%s" % str(_robot.is_seated() if _robot else false))
			airlock_ready.emit()
		else:
			_show_visor_hint("SEATBELT FASTENED — WAIT FOR TOUCHDOWN", 2.2)


func _say(key: String, txt: String) -> void:
	if _callout_flags.has(key):
		return
	_callout_flags[key] = true
	_current_caption = txt
	_audio.play_chime()
	print("[DESCENT] CALLOUT key=%s text=\"%s\"" % [key, txt])
	_refresh_hud(true)


func _set_emergency_lighting(enabled: bool) -> void:
	if _cabin_fill_light:
		if enabled:
			_cabin_fill_light.light_color = Color(0.95, 0.18, 0.08)
			_cabin_fill_light.light_energy = 0.72
		else:
			_cabin_fill_light.light_color = Color(0.90, 0.94, 1.0)
			_cabin_fill_light.light_energy = 1.0
	if _cabin_key_light:
		_cabin_key_light.light_energy = 0.18 if enabled else 0.95
	if _emergency_strip:
		_emergency_strip.visible = enabled
	if _cabin_wall_mat:
		_cabin_wall_mat.albedo_color = Color(0.45, 0.09, 0.06) if enabled else Color(0.14, 0.16, 0.20)


func _set_ring_glow(level: float) -> void:
	_ring_glow_level = clampf(level, 0.0, 1.0)
	if _ring_glow_mat:
		_ring_glow_mat.albedo_color = Color(0.45, 0.72, 1.0, _ring_glow_level * 0.65)
	if _ring_glow_left:
		_ring_glow_left.visible = _ring_glow_level > 0.02
	if _ring_glow_right:
		_ring_glow_right.visible = _ring_glow_level > 0.02


func _input(event: InputEvent) -> void:
	if _look.handle_mouse_event(event):
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_R:
			if AUTOLAND_ENABLED:
				_reset_to_rail_start()
			elif phase != Phase.RAIL:
				reset_to_handover()


func _process_script_events() -> void:
	for i in range(_script_events.size()):
		if _script_fired.has(i):
			continue
		var ev: Dictionary = _script_events[i]
		if _total_t >= float(ev.get("t", 9999.0)):
			_script_fired[i] = true
			if ev.has("throttle"):
				_script_override_active = true
				_script_throttle = float(ev["throttle"])
			if ev.has("move_x") or ev.has("move_z"):
				_script_override_active = true
				_script_move = Vector2(float(ev.get("move_x", 0.0)), float(ev.get("move_z", 0.0)))
			if ev.has("stabilize"):
				_script_stabilize = bool(ev["stabilize"])
			if ev.has("autopilot_hover"):
				_autopilot_hover = bool(ev["autopilot_hover"])
			if ev.has("look_yaw"):
				_look.set_angles(deg_to_rad(float(ev["look_yaw"])), _look.pitch)
			if ev.has("look_pitch"):
				_look.set_angles(_look.yaw, deg_to_rad(float(ev["look_pitch"])))
			if bool(ev.get("reset", false)):
				reset_to_handover()
			if ev.has("probe_tag"):
				print("[DESCENT] PROBE tag=%s t=%.2f phase=%d alt=%.1f vs=%.2f tilt=%.2f dist=%.1f" % [
					str(ev["probe_tag"]), _total_t, phase, alt_agl, ship_vel.y, _tilt_deg(), Vector2(ship_pos.x, ship_pos.z).length()
				])


func _tilt_deg() -> float:
	return rad_to_deg(Vector2(deg_to_rad(pitch_deg), deg_to_rad(roll_deg)).length())


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_total_t += dt
	_phase_t += dt
	_hud_timer += dt

	_process_script_events()

	if _visor_hint_timer > 0.0:
		_visor_hint_timer = maxf(0.0, _visor_hint_timer - dt)
		if _visor_hint_timer <= 0.0 and _visor_hint_lbl:
			_visor_hint_lbl.visible = false

	_look.tick_controllers(dt, _xr_right)
	_look.yaw = clampf(_look.yaw, deg_to_rad(-120.0), deg_to_rad(120.0))
	_look.pitch = clampf(_look.pitch, deg_to_rad(-60.0), deg_to_rad(60.0))
	look_yaw = _look.yaw
	look_pitch = _look.pitch
	if _robot:
		_robot.set_seated(true)
		_robot.set_move_speed(0.0)
		_robot.set_look_pitch(look_pitch)

	for joy in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(joy, JOY_BUTTON_START):
			if AUTOLAND_ENABLED:
				_reset_to_rail_start()
			elif phase != Phase.RAIL:
				reset_to_handover()

	match phase:
		Phase.RAIL:
			_tick_rail(dt)
		Phase.HANDOVER_QUIET:
			_tick_handover_quiet(dt)
		Phase.MANUAL:
			_tick_manual(dt)
		Phase.LANDED:
			_tick_landed(dt)
		Phase.CRASHED:
			_tick_crashed(dt)

	_update_dust_sheet(dt)
	_update_ship_transform()

	if _hud_timer >= 0.20:
		_hud_timer = 0.0
		_refresh_hud(false)


func _tick_rail(dt: float) -> void:
	# Smooth deceleration profile on Raptors: 1,000 m -> 100 m over RAIL_DURATION_SEC
	var u := clampf(_phase_t / RAIL_DURATION_SEC, 0.0, 1.0)
	# Ease-out trajectory from alt 1000 -> 100
	var alt_target := lerpf(PROFILE_START_ALT_M, HANDOVER_ALT_M, 1.0 - pow(1.0 - u, 1.45))
	var prev_y := ship_pos.y
	ship_pos.y = alt_target
	ship_pos.x = lerpf(-38.0, 0.0, u)
	ship_pos.z = lerpf(62.0, 0.0, u)
	ship_vel.y = (ship_pos.y - prev_y) / maxf(dt, 0.001)
	alt_agl = ship_pos.y - sample_terrain_y(ship_pos.x, ship_pos.z)

	# Burn propellant realistically during Raptor descent
	lox_pct = maxf(21.8, lox_pct - dt * 2.8)
	ch4_pct = maxf(24.0, ch4_pct - dt * 2.85)
	_audio.set_raptor(lerpf(0.95, 0.65, u))

	# Receding Orion visual (first 8 seconds in upper-left black sky)
	if _orion_node:
		if _phase_t < 8.5:
			_orion_node.visible = true
			var ou := _phase_t / 8.5
			var dist := lerpf(55.0, 950.0, ou * ou)
			_orion_node.position = ship_pos + Vector3(-22.0 - ou * 240.0, CABIN_EYE_HEIGHT_M + 10.0 + ou * 150.0, -dist)
			_orion_node.rotation_degrees = Vector3(15.0 + ou * 24.0, 38.0, -12.0)
		else:
			_orion_node.visible = false

	if u >= 1.0 or alt_agl <= HANDOVER_ALT_M:
		phase = Phase.HANDOVER_QUIET
		_phase_t = 0.0
		_quiet_timer = 0.0
		ship_pos.y = HANDOVER_ALT_M + sample_terrain_y(ship_pos.x, ship_pos.z)
		alt_agl = HANDOVER_ALT_M
		ship_vel = Vector3(0.0, HANDOVER_INIT_VSPEED, 0.0)
		# Raptor shutdown -> comparative quiet!
		_audio.set_raptor(0.0)
		_audio.set_ring(0.0)
		if _orion_node:
			_orion_node.visible = false
		_say("raptor_cut", "Raptor cutoff.")


func _tick_handover_quiet(dt: float) -> void:
	_quiet_timer += dt
	# Ballistic lunar coast during the 0.5 s quiet beat between Raptor cutoff and ring ignition
	ship_vel.y -= LUNAR_GRAVITY * dt
	ship_pos += ship_vel * dt
	alt_agl = ship_pos.y - sample_terrain_y(ship_pos.x, ship_pos.z)
	if _quiet_timer >= HANDOVER_QUIET_SEC:
		phase = Phase.MANUAL
		_phase_t = 0.0
		throttle = HANDOVER_INIT_THROTTLE
		_audio.set_ring(0.68)
		_set_ring_glow(0.82)
		if not _handover_logged:
			_handover_logged = true
			print("[DESCENT] HANDOVER alt=%.1f" % alt_agl)
		_say("handover", "Ring has the ship.")


func _tick_manual(dt: float) -> void:
	var move_in := Vector2.ZERO
	var throt_delta := 0.0
	var stabilize := false

	# Desktop & gamepad manual flight controls (dormant in 0.4.1 autoland ride)
	if MANUAL_FLIGHT_ENABLED:
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move_in.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move_in.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move_in.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move_in.y += 1.0
		if Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_SHIFT): throt_delta += 1.0
		if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_CTRL): throt_delta -= 1.0
		if Input.is_key_pressed(KEY_SPACE): stabilize = true

		# Xbox gamepad (left stick = translate, LT/RT = throttle down/up, A = stabilize)
		for joy in Input.get_connected_joypads():
			var lx := Input.get_joy_axis(joy, JOY_AXIS_LEFT_X)
			var ly := Input.get_joy_axis(joy, JOY_AXIS_LEFT_Y)
			if Vector2(lx, ly).length() > 0.15:
				move_in += Vector2(lx, ly)
			var rt := Input.get_joy_axis(joy, JOY_AXIS_TRIGGER_RIGHT)
			var lt := Input.get_joy_axis(joy, JOY_AXIS_TRIGGER_LEFT)
			if rt > 0.08: throt_delta += rt
			if lt > 0.08: throt_delta -= lt
			if Input.is_joy_button_pressed(joy, JOY_BUTTON_A): stabilize = true

	# Verification script overrides
	if _script_override_active:
		if _script_throttle >= 0.0:
			throttle = clampf(_script_throttle, 0.0, 1.0)
			throt_delta = 0.0
		move_in = _script_move
		stabilize = _script_stabilize
	if _autopilot_hover:
		# Gentle automated flare pilot (for clean evidence capture runs)
		var target_vs := -4.2 if alt_agl > 35.0 else (-2.6 if alt_agl > 12.0 else -1.1)
		var err_vs := target_vs - ship_vel.y
		throttle = clampf(RING_HOVER_THROTTLE + err_vs * 0.25, 0.15, 0.96)
		move_in = Vector2(-ship_pos.x * 0.04 - ship_vel.x * 0.25, -ship_pos.z * 0.04 - ship_vel.z * 0.25)

	if move_in.length() > 1.0:
		move_in = move_in.normalized()

	throttle = clampf(throttle + throt_delta * THROTTLE_RATE * dt, 0.0, 1.0)

	# Compute ring thrust acceleration along vertical axis (lunar gravity = 1.62 m/s^2)
	var thrust_acc := 0.0
	if throttle <= RING_HOVER_THROTTLE:
		thrust_acc = (throttle / RING_HOVER_THROTTLE) * LUNAR_GRAVITY
	else:
		thrust_acc = lerpf(LUNAR_GRAVITY, RING_MAX_ACCEL, (throttle - RING_HOVER_THROTTLE) / (1.0 - RING_HOVER_THROTTLE))

	var net_ay := thrust_acc - LUNAR_GRAVITY
	ship_vel.y += net_ay * dt
	ship_vel.y = clampf(ship_vel.y, -28.0, 8.0)

	# Horizontal translation + realistic coupled tilt
	if stabilize:
		ship_vel.x = move_toward(ship_vel.x, 0.0, STABILIZE_DAMP * 2.5 * dt)
		ship_vel.z = move_toward(ship_vel.z, 0.0, STABILIZE_DAMP * 2.5 * dt)
		roll_deg = move_toward(roll_deg, 0.0, 16.0 * dt)
		pitch_deg = move_toward(pitch_deg, 0.0, 16.0 * dt)
	else:
		ship_vel.x = clampf(ship_vel.x + move_in.x * LATERAL_ACCEL * dt, -LATERAL_MAX_SPEED, LATERAL_MAX_SPEED)
		ship_vel.z = clampf(ship_vel.z + move_in.y * LATERAL_ACCEL * dt, -LATERAL_MAX_SPEED, LATERAL_MAX_SPEED)
		var tgt_roll := -move_in.x * TILT_MAX_DEG
		var tgt_pitch := move_in.y * TILT_MAX_DEG
		roll_deg = lerpf(roll_deg, tgt_roll, clampf(dt * 3.8, 0.0, 1.0))
		pitch_deg = lerpf(pitch_deg, tgt_pitch, clampf(dt * 3.8, 0.0, 1.0))

	ship_pos += ship_vel * dt

	# Propellant usage proportional to ring throttle
	var burn_rate := 0.08 + throttle * 0.22
	lox_pct = maxf(0.0, lox_pct - burn_rate * dt)
	ch4_pct = maxf(0.0, ch4_pct - burn_rate * dt)

	_audio.set_ring(0.28 + throttle * 0.72)
	_set_ring_glow(0.35 + throttle * 0.65)

	var ground_y := sample_terrain_y(ship_pos.x, ship_pos.z)
	alt_agl = ship_pos.y - ground_y

	# Part 3: Dust sheet trigger once below 30 m
	if not _dust_logged and alt_agl <= DUST_START_ALT_M:
		_dust_logged = true
		print("[DESCENT] DUST alt=%.1f" % alt_agl)

	# Part 2: Computer altitude calls
	if alt_agl <= 50.0:
		_say("alt_50", "Fifty meters. Rate nominal.")
	if alt_agl <= 20.0:
		_say("alt_20", "Twenty meters. Regolith sheet.")
	if alt_agl <= 10.0:
		_say("alt_10", "Ten meters.")
	if alt_agl <= 5.0:
		_say("alt_5", "Five meters. Stand by for contact.")

	# Part 4 / Part 5: Contact check
	if alt_agl <= 0.0:
		ship_pos.y = ground_y
		alt_agl = 0.0
		_evaluate_contact()


func _evaluate_contact() -> void:
	var vs := absf(ship_vel.y)
	var tilt := _tilt_deg()
	var dist := Vector2(ship_pos.x, ship_pos.z).length()
	_set_ring_glow(0.0)
	_audio.set_ring(0.0)

	var reason := ""
	if vs > SAFE_VSPEED_MAX:
		reason = "vspeed"
	elif tilt > SAFE_TILT_MAX_DEG:
		reason = "tilt"
	elif dist > LZ_RADIUS_M:
		reason = "zone"

	if reason.is_empty():
		phase = Phase.LANDED
		_phase_t = 0.0
		ship_vel = Vector3.ZERO
		pitch_deg = 0.0
		roll_deg = 0.0
		_audio.start_post_landing_silence()
		if _real_cabin and _real_cabin._buckle_node:
			_real_cabin._buckle_node.visible = true
		_say("contact", "Shackleton, the ship is down. Click UNBUCKLE to exit to Deck 1.")
		print("[DESCENT] SEATED_HELD phase=LANDED seated=%s eye_h=%.3f unbuckle_available=true" % [
			str(_robot.is_seated() if _robot else true), _robot.get_eye_height() if _robot else 1.248
		])
		print("[DESCENT] CONTACT vspeed=%.2f tilt=%.2f dist=%.1f" % [vs, tilt, dist])
	else:
		phase = Phase.CRASHED
		_phase_t = 0.0
		crash_reason = reason
		crash_progress = 0.0
		crash_tilt_target = Vector2(24.0 if reason == "vspeed" else 34.0, 28.0 if roll_deg >= 0.0 else -28.0)
		ship_vel = Vector3.ZERO
		_audio.play_crash_thud()
		_set_emergency_lighting(true)
		_current_caption = "IMPACT · REASON: %s  (VS %.1f M/S · TILT %.1f° · DIST %.0f M)" % [reason.to_upper(), vs, tilt, dist]
		print("[DESCENT] CRASH reason=%s vspeed=%.2f tilt=%.2f dist=%.1f" % [reason, vs, tilt, dist])
	_refresh_hud(true)


func _tick_landed(_dt: float) -> void:
	# Smooth leg compression + tiny settle bounce
	var u := clampf(_phase_t / 0.55, 0.0, 1.0)
	if u < 0.72:
		leg_compress = lerpf(0.0, LEG_COMPRESS_M * 1.12, u / 0.72)
	else:
		leg_compress = lerpf(LEG_COMPRESS_M * 1.12, LEG_COMPRESS_M, (u - 0.72) / 0.28)


func _tick_crashed(dt: float) -> void:
	crash_progress = clampf(crash_progress + dt * 1.15, 0.0, 1.0)
	var ease_p := 1.0 - pow(1.0 - crash_progress, 2.2)
	pitch_deg = lerpf(pitch_deg, crash_tilt_target.x, ease_p * 0.22 + dt * 1.5)
	roll_deg = lerpf(roll_deg, crash_tilt_target.y, ease_p * 0.22 + dt * 1.5)
	leg_compress = lerpf(0.0, 1.6, ease_p)


func _update_dust_sheet(_dt: float) -> void:
	if not _dust_group:
		return
	var active := (phase == Phase.MANUAL and alt_agl <= DUST_START_ALT_M)
	var settle_fade := 0.0
	if phase == Phase.LANDED and _phase_t < 2.2:
		active = true
		settle_fade = clampf(_phase_t / 2.2, 0.0, 1.0)
	_dust_group.visible = active
	if not active:
		return

	var ground_y := sample_terrain_y(ship_pos.x, ship_pos.z)
	_dust_group.position = Vector3(ship_pos.x, ground_y + 0.5, ship_pos.z)
	var prox := clampf(1.0 - (alt_agl / DUST_START_ALT_M), 0.0, 1.0)
	var intensity := clampf(prox * (0.55 + throttle * 0.55), 0.0, 1.0)
	if phase == Phase.LANDED:
		intensity = (1.0 - settle_fade) * 0.85

	_dust_sheet_mat.set_shader_parameter("intensity", intensity)
	_dust_sheet_mat.set_shader_parameter("time_val", _total_t)

	# Animate flat ballistic regolith slivers along low parabolic arcs (vacuum physics)
	var mm := _dust_streaks.multimesh
	var max_r := 260.0
	for i in range(_dust_streak_data.size()):
		var d: Dictionary = _dust_streak_data[i]
		var ph := fmod(float(d["phase"]) + _total_t * float(d["speed"]) * (0.55 + intensity * 0.75), 1.0)
		var ang := float(d["angle"])
		var r := lerpf(18.0, max_r, ph)
		var arc_y := sin(ph * PI) * float(d["arc_h"]) * (0.45 + intensity * 0.85) + 0.35
		var pos := Vector3(cos(ang) * r, arc_y, sin(ang) * r)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var b := Basis.looking_at(dir, Vector3.UP).scaled(Vector3(1.0, 1.0, 0.75 + ph * 1.45))
		mm.set_instance_transform(i, Transform3D(b, pos))


func _update_ship_transform() -> void:
	if not _ship_rig:
		return
	var rig_pos := Vector3(ship_pos.x, ship_pos.y - leg_compress, ship_pos.z)
	_ship_rig.position = rig_pos
	_ship_rig.rotation_degrees = Vector3(pitch_deg, yaw_deg, roll_deg)
	var cam_world := _cabin_group.global_position
	camera_anchor = cam_world
	camera_look_at = cam_world + Vector3(0.0, 0.0, -100.0)


func sync_camera_origin(menu_origin: XROrigin3D, menu_cam: XRCamera3D) -> void:
	if not _cabin_group or not menu_origin or not menu_cam:
		return
	var eye_world := _robot.to_global(_robot.get_eye_position(look_pitch)) if _robot else _cabin_group.global_position
	var body_basis := _robot.global_basis if _robot else _ship_rig.global_basis
	var head_rot := _look.get_basis()
	menu_origin.global_basis = body_basis * head_rot
	menu_origin.global_position = eye_world - (menu_origin.global_basis * menu_cam.position)
	if _visor_unbuckle_panel:
		_visor_unbuckle_panel.global_transform = menu_cam.global_transform * Transform3D(Basis.IDENTITY, Vector3(-0.26, -0.18, -0.78))
	if _visor_hint_lbl:
		_visor_hint_lbl.global_transform = menu_cam.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.14, -0.82))


func _show_visor_hint(msg: String, dur: float = 2.2) -> void:
	if _visor_hint_lbl == null:
		_visor_hint_lbl = Label3D.new()
		_visor_hint_lbl.name = "DescentVisorHint"
		_visor_hint_lbl.double_sided = false
		_visor_hint_lbl.pixel_size = 0.00105
		_visor_hint_lbl.font_size = 22
		_visor_hint_lbl.modulate = Color(1.0, 0.90, 0.45, 0.98)
		_visor_hint_lbl.outline_modulate = Color(0.04, 0.05, 0.09, 0.95)
		_visor_hint_lbl.outline_size = 7
		_visor_hint_lbl.no_depth_test = true
		_visor_hint_lbl.render_priority = 46
		add_child(_visor_hint_lbl)
	_visor_hint_lbl.text = msg
	_visor_hint_lbl.visible = true
	_visor_hint_timer = dur


func handle_world_tap(ray_orig: Vector3, ray_dir: Vector3) -> bool:
	var d_dir := ray_dir.normalized()
	if _real_cabin:
		var bpos := _real_cabin.get_buckle_world_pos("seat_port")
		var oc := ray_orig - bpos
		var b := oc.dot(d_dir)
		var c := oc.dot(oc) - 0.38 * 0.38
		if b * b - c >= 0.0 and -b >= 0.05 and -b <= 3.0:
			_on_hud_button("airlock")
			return true
	_show_visor_hint("SEATBELT FASTENED — UNBUCKLE FIRST", 2.2)
	return true


func _refresh_hud(_force: bool) -> void:
	if not panel or not _panel_right:
		return
	var is_crash := (phase == Phase.CRASHED)
	var is_landed := (phase == Phase.LANDED)
	var eng_str := "RAPTOR 6x"
	if phase == Phase.HANDOVER_QUIET: eng_str = "CUTOFF"
	elif phase == Phase.MANUAL: eng_str = "METHOX RING"
	elif is_landed: eng_str = "SHUTDOWN"
	elif is_crash: eng_str = "ABORT"

	var dist := Vector2(ship_pos.x, ship_pos.z).length()
	var lat := Vector2(ship_vel.x, ship_vel.z).length()
	var badge := "EMERGENCY" if is_crash else ("ON SURFACE" if is_landed else eng_str)

	panel.set_content({
		"dialect": "spacex",
		"title": "DESCENT" if not is_crash else "EMERGENCY",
		"subtitle": "SITE04 SHACKLETON · %s" % LOCK_DATE,
		"badge": badge,
		"metrics": [
			{"label": "RADAR ALT", "value": "%.1f M" % maxf(0.0, alt_agl)},
			{"label": "VERT SPEED", "value": "%+.1f M/S" % ship_vel.y},
			{"label": "LAT DRIFT", "value": "%.1f M/S" % lat},
		],
		"bars": [
			{"label": "RING THROTTLE", "pct": (throttle * 100.0) if phase == Phase.MANUAL else 0.0, "text": "%.0f%%" % ((throttle * 100.0) if phase == Phase.MANUAL else 0.0), "color_tag": "warn" if is_crash else "accent"},
			{"label": "LOX", "pct": lox_pct, "text": "%.1f%%" % lox_pct, "color_tag": "warn" if is_crash else "accent"},
			{"label": "CH4", "pct": ch4_pct, "text": "%.1f%%" % ch4_pct, "color_tag": "warn" if is_crash else "accent"},
		],
		"status_line": _objectives.get_hud_line(true) if _objectives else ("TILT %.1f° / 8.0°  ·  RANGE %.0f M / 120 M" % [_tilt_deg(), dist]),
		"credit": "NASA LOLA · NASA GIBS (RECENT)",
		"caption": "STATE: %s" % ("CRASH · " + crash_reason.to_upper() if is_crash else eng_str),
		"buttons": [],
	})

	var btns: Array = []
	if is_crash:
		btns = [
			{"id": "reset_handover", "label": "R · RESET TO 100 M HANDOVER", "rect": Rect2(26, 162, 728, 72), "accent": true},
			{"id": "menu", "label": "M · MISSION SELECT", "rect": Rect2(26, 248, 728, 56)},
		]
	elif is_landed:
		btns = [
			{"id": "airlock", "label": "UNBUCKLE · EXIT TO DECK 1 BERTHS", "rect": Rect2(26, 162, 728, 72), "accent": true},
			{"id": "reset_ride", "label": "R · RESTART DESCENT (1,000 M)", "rect": Rect2(26, 248, 356, 56)},
			{"id": "menu", "label": "M · MISSION SELECT", "rect": Rect2(398, 248, 356, 56)},
		]
	else:
		btns = [
			{"id": "reset_ride", "label": "R · RESTART 1,000 M", "rect": Rect2(26, 242, 356, 56)},
			{"id": "menu", "label": "M · MENU", "rect": Rect2(398, 242, 356, 56)},
		]

	_panel_right.set_content({
		"dialect": "spacex",
		"title": "OPT-SHK-01 · GUIDANCE" if not is_crash else "ABORT · IMPACT",
		"subtitle": "EARTH +%.2f° (UPSIDE-DOWN) · SUN +%.2f°" % [LOCK_EARTH_EL_DEG, LOCK_SUN_EL_DEG],
		"badge": "RING AUTOLAND" if phase == Phase.MANUAL else badge,
		"metrics": [
			{"label": "PHASE", "value": ["RAIL", "QUIET", "AUTOLAND", "DOWN", "CRASH"][phase]},
			{"label": "LZ RANGE", "value": "%.0f M" % dist},
			{"label": "TILT", "value": "%.1f°" % _tilt_deg()},
		],
		"status_line": "RMB DRAG / RIGHT STICK FREE LOOK · R RESTART 1,000 M · M MENU",
		"credit": "NO BELLYFLOP · HOT-GAS METHOX RING",
		"caption": _current_caption,
		"buttons": btns,
	})
	if _visor_unbuckle_panel:
		_visor_unbuckle_panel.set_content({
			"dialect": "spacex",
			"title": "RESTRAINT · %s" % ("LANDED" if is_landed else "BELTED"),
			"subtitle": "CLICK TO EXIT TO DECK 1" if is_landed else "DESCENT IN PROGRESS",
			"badge": "READY" if is_landed else "LOCKED",
			"metrics": [],
			"bars": [],
			"status_line": "",
			"credit": "",
			"caption": "",
			"buttons": [{"id": "airlock", "label": "UNBUCKLE", "rect": Rect2(20, 62, 480, 96), "accent": is_landed}],
		})
