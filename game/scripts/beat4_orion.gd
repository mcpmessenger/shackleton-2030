# Beat 4 — Orion Ride (player's own launch & HLS reveal per ORION-EXPERIENCE.md).
# Cramped ~9 m^3 Orion capsule, NASA UI dialect (cyan/amber/green), Mission Control voice ONLY.
# Ship's Computer NEVER speaks in Beat 4 — she lives on the HLS.
class_name Beat4Orion
extends Node3D

signal beat_completed(beat_id: String)
signal next_requested()
signal menu_requested()

var panel: BeatPanel
var audio: MissionAudio
var camera_anchor := Vector3(0.0, 1.28, 0.48)
var camera_look_at := Vector3(0.0, 1.28, -2.5)

var _capsule: Node3D
var _binder: MeshInstance3D
var _hls_target: Node3D
var _hls_rcs: RcsThrusterFx
var _earth: MeshInstance3D
var _env: Environment
var _flash_light: OmniLight3D
var _t: float = 0.0
var _completed := false
var _last_phase := ""
var _reveal_80_logged := false
var _reveal_18_logged := false
var _approach_rcs_logged := false
var _brake_rcs_logged := false
var _capture_rcs_logged := false
var _panel_timer: float = 0.0


func build() -> void:
	name = "Beat4_Orion"
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.24, 0.44, 0.78)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.32, 0.42, 0.56)
	_env.ambient_light_energy = 0.55
	VisualGrade.apply(_env) # 0.2.1: one ACES grade everywhere
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18.0, 32.0, 0.0)
	sun.light_energy = 1.75
	sun.shadow_enabled = false
	add_child(sun)

	add_child(SpacecraftModels.build_starfield(320, 1400.0, 2000.0, 203024))

	_earth = SpacecraftModels.build_earth_sphere(520.0, Vector3(0.45, 0.25, 0.85))
	_earth.position = Vector3(-280.0, -560.0, -680.0)
	_earth.visible = false
	add_child(_earth)

	# 52.1 m pure WHITE Starship HLS revealed through Orion's forward window (money shot!)
	_hls_target = SpacecraftModels.build_hls_starship(false, false)
	_hls_target.visible = false
	_hls_target.position = Vector3(2.0, -24.0, -165.0)
	_hls_target.rotation_degrees = Vector3(0.0, 22.0, -8.0)
	add_child(_hls_target)
	_hls_rcs = RcsThrusterFx.attach_to(_hls_target, "hls", 4.6, [18.0, 34.0])

	_build_orion_capsule()

	panel = BeatPanel.new()
	panel.name = "OrionMainDisplay"
	add_child(panel)
	panel.build(960, 440, Vector2(1.24, 0.57), "nasa", "beat4_panel")
	panel.position = Vector3(0.0, 0.84, -0.82)
	panel.rotation_degrees = Vector3(-14.0, 0.0, 0.0)
	panel.button_pressed.connect(_on_btn)

	audio = MissionAudio.new()
	add_child(audio)
	audio.caption_changed.connect(func(txt: String): panel.set_caption(txt))

	print("[FARFIELD] beat=beat4 body=earth real_r_km=6371.0 scene_r_m=520.0 dist_m=895.0 scale=1:12252")
	_set_phase("LIFTOFF")


func _add_part(parent: Node3D, sz: Vector3, pos: Vector3, col: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.72
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_orion_capsule() -> void:
	_capsule = Node3D.new()
	_capsule.name = "OrionCapsuleInterior"
	add_child(_capsule)

	var wall_col := Color(0.18, 0.21, 0.26)
	var trim_col := Color(0.09, 0.11, 0.14)
	var seat_col := Color(0.12, 0.14, 0.18)

	# Cramped ~9 m^3 cockpit envelope (~2.6 m wide x 2.15 m tall x 2.3 m deep)
	_add_part(_capsule, Vector3(2.8, 0.14, 2.5), Vector3(0.0, 0.0, 0.0), wall_col)   # floor
	_add_part(_capsule, Vector3(2.8, 0.14, 2.5), Vector3(0.0, 2.25, 0.0), wall_col)  # ceiling
	_add_part(_capsule, Vector3(0.14, 2.3, 2.5), Vector3(-1.35, 1.12, 0.0), wall_col) # left wall
	_add_part(_capsule, Vector3(0.14, 2.3, 2.5), Vector3(1.35, 1.12, 0.0), wall_col)  # right wall
	_add_part(_capsule, Vector3(2.8, 2.3, 0.14), Vector3(0.0, 1.12, 1.25), wall_col)  # aft bulkhead

	# Forward bulkhead framing a wide cockpit observation window (y = 1.14..1.98, x = -0.78..+0.78)
	_add_part(_capsule, Vector3(2.8, 1.14, 0.14), Vector3(0.0, 0.57, -1.05), wall_col)
	_add_part(_capsule, Vector3(2.8, 0.32, 0.14), Vector3(0.0, 2.12, -1.05), wall_col)
	_add_part(_capsule, Vector3(0.58, 0.90, 0.14), Vector3(-1.07, 1.56, -1.05), wall_col)
	_add_part(_capsule, Vector3(0.58, 0.90, 0.14), Vector3(1.07, 1.56, -1.05), wall_col)
	# Crisp dark window gasket frame
	_add_part(_capsule, Vector3(1.62, 0.06, 0.18), Vector3(0.0, 1.14, -1.04), trim_col)
	_add_part(_capsule, Vector3(1.62, 0.06, 0.18), Vector3(0.0, 1.98, -1.04), trim_col)
	_add_part(_capsule, Vector3(0.06, 0.90, 0.18), Vector3(-0.78, 1.56, -1.04), trim_col)
	_add_part(_capsule, Vector3(0.06, 0.90, 0.18), Vector3(0.78, 1.56, -1.04), trim_col)

	# 4 cramped crew seat silhouettes flanking the viewer
	for sx in [-0.72, 0.72]:
		_add_part(_capsule, Vector3(0.48, 0.72, 0.14), Vector3(sx, 0.85, 0.52), seat_col)
		_add_part(_capsule, Vector3(0.48, 0.12, 0.44), Vector3(sx, 0.46, 0.30), seat_col)

	# 2 flanking NASA-style status indicator bezels (visual contrast with HLS SpaceX UI)
	for side_x in [-0.92, 0.92]:
		_add_part(_capsule, Vector3(0.38, 0.28, 0.04), Vector3(side_x, 0.95, -0.78), trim_col, Vector3(-12.0, -signf(side_x) * 28.0, 0.0))
		_add_part(_capsule, Vector3(0.32, 0.22, 0.045), Vector3(side_x, 0.95, -0.778), Color(0.05, 0.13, 0.18), Vector3(-12.0, -signf(side_x) * 28.0, 0.0))

	# Floating checklist binder (strapped until MECO at t=10s, then drifts up into zero-g!)
	_binder = _add_part(_capsule, Vector3(0.18, 0.24, 0.03), Vector3(-0.62, 1.08, -0.42), Color(0.84, 0.87, 0.91), Vector3(-8.0, 18.0, 10.0))

	_flash_light = OmniLight3D.new()
	_flash_light.position = Vector3(0.0, 1.85, 0.1)
	_flash_light.light_color = Color(0.82, 0.90, 1.0)
	_flash_light.light_energy = 1.2
	_flash_light.omni_range = 6.0
	_flash_light.shadow_enabled = false
	_capsule.add_child(_flash_light)


func _on_btn(id: String) -> void:
	if id == "next":
		next_requested.emit()
	elif id == "menu":
		menu_requested.emit()


func _set_phase(p: String) -> void:
	if p == _last_phase:
		return
	_last_phase = p
	if p == "LIFTOFF":
		audio.play_callout("b4_liftoff", "res://audio/wave2/mc_b4_liftoff.wav", "Core stage nominal. Booster ignition — liftoff.", "BEAT4")
	elif p == "SRB_SEP":
		print("[BEAT4] SRB_SEP met=02:12")
		audio.play_callout("b4_srb_sep", "res://audio/wave2/mc_b4_srb_sep.wav", "Two minutes twelve. Solid rocket booster separation confirmed.", "BEAT4")
	elif p == "MECO":
		print("[BEAT4] MECO met=08:00")
		audio.play_callout("b4_meco", "res://audio/wave2/mc_b4_meco.wav", "MECO. Welcome to Earth orbit. Preparing for HLS rendezvous.", "BEAT4")
	elif p == "HLS_REVEAL":
		audio.play_callout("b4_sight", "res://audio/wave2/mc_b4_hls_sight.wav", "Target acquired through the forward window. Closing on the lander.", "BEAT4")
	elif p == "CAPTURE":
		if not _capture_rcs_logged and _hls_rcs:
			_capture_rcs_logged = true
			_hls_rcs.fire("plus_z", "capture")
			audio.play_rcs_puff()
		print("[BEAT4] DOCKING_CAPTURE soft=true hard=true leak_check=nominal")
		audio.play_callout("b4_capture", "res://audio/wave2/mc_b4_capture.wav", "Hard capture confirmed. Orion and HLS mated in Earth orbit.", "BEAT4")


func _process(delta: float) -> void:
	_t += delta
	_panel_timer += delta
	var phase := "LIFTOFF"
	var met_str := "00:00"
	var range_m := 165.0
	var closure := 0.0
	var badge := "ASCENT"

	if _t < 5.0:
		var u := _t / 5.0
		_capsule.position = Vector3(sin(_t * 36.0) * 0.008, cos(_t * 42.0) * 0.009, 0.0)
		_env.background_color = Color(0.24, 0.44, 0.78).lerp(Color(0.05, 0.12, 0.28), u)
		audio.set_rumble(0.90)
		met_str = "00:%02d" % int(u * 58.0)
		phase = "LIFTOFF"
		badge = "SLS ASCENT"
	elif _t < 10.0:
		var u := (_t - 5.0) / 5.0
		_capsule.position = Vector3(sin(_t * 28.0) * 0.003, cos(_t * 31.0) * 0.003, 0.0)
		_flash_light.light_energy = 2.6 if (_t - 5.0) < 0.35 else 1.15
		_env.background_color = Color(0.05, 0.12, 0.28).lerp(Color(0.002, 0.004, 0.008), u)
		audio.set_rumble(0.45)
		met_str = "02:12" if u < 0.2 else "05:%02d" % int(u * 50.0)
		phase = "SRB_SEP"
		badge = "SRB SEP 02:12"
	elif _t < 14.0:
		var u := (_t - 10.0) / 4.0
		_capsule.position = Vector3.ZERO
		_earth.visible = true
		_binder.position = Vector3(-0.62 + u * 0.24, 1.08 + u * 0.52, -0.42 + u * 0.12)
		_binder.rotation_degrees = Vector3(-8.0 + u * 35.0, 18.0 + u * 24.0, 10.0 - u * 18.0)
		audio.set_rumble(0.0)
		met_str = "08:00"
		phase = "MECO"
		badge = "ZERO-G · MECO"
	elif _t < 24.0:
		var u := (_t - 14.0) / 10.0
		_earth.visible = true
		_hls_target.visible = true
		if not _approach_rcs_logged and _hls_rcs:
			_approach_rcs_logged = true
			_hls_rcs.fire("minus_z", "start")
			audio.play_rcs_puff()
		if u >= 0.85 and not _brake_rcs_logged and _hls_rcs:
			_brake_rcs_logged = true
			_hls_rcs.fire("plus_z", "stop")
			audio.play_rcs_puff()
		range_m = lerpf(165.0, 16.0, u)
		closure = 14.9 if u < 0.85 else 1.8
		# White 52.1 m HLS grows right through Orion's forward window until larger than the frame!
		_hls_target.position = Vector3(lerpf(12.0, 0.0, u), lerpf(-22.0, -35.0, u), -range_m)
		_hls_target.rotation_degrees = Vector3(0.0, lerpf(28.0, 10.0, u), lerpf(-12.0, 0.0, u))
		if range_m <= 80.0 and not _reveal_80_logged:
			_reveal_80_logged = true
			print("[BEAT4] HLS_WINDOW_REVEAL range_m=%.1f" % range_m)
		if range_m <= 18.0 and not _reveal_18_logged:
			_reveal_18_logged = true
			print("[BEAT4] HLS_WINDOW_REVEAL range_m=%.1f" % range_m)
		met_str = "01:14:%02d" % int(u * 55.0)
		phase = "HLS_REVEAL"
		badge = "PROX OPS"
	else:
		_hls_target.visible = true
		_hls_target.position = Vector3(0.0, -49.0, -6.2)
		_hls_target.rotation_degrees = Vector3(0.0, 0.0, 0.0)
		range_m = 0.0
		closure = 0.0
		met_str = "01:28:10"
		phase = "CAPTURE"
		badge = "HARD CAPTURE"
		if not _completed:
			_completed = true
			print("[BEAT4] COMPLETE leak_check=nominal hls_computer_spoke=false")
			beat_completed.emit("beat4")

	_set_phase(phase)
	if _panel_timer >= 0.25:
		_panel_timer = 0.0
		panel.set_content({
			"dialect": "nasa",
			"title": "ORION CM  ·  FD-1 DOCKING & RENDEZVOUS",
			"subtitle": "NASA NDS FORWARD  ·  9 M³ CAPSULE  ·  MC VOICE LOOP ONLY",
			"badge": badge,
			"metrics": [
				{"label": "MET", "value": "T+" + met_str},
				{"label": "RANGE TO HLS", "value": "%.1f M" % range_m},
				{"label": "CLOSURE", "value": "%.1f M/S" % closure},
				{"label": "LEAK CHECK", "value": "NOMINAL" if _completed else "PENDING"},
			],
			"bars": [
				{"label": "RENDEZVOUS / DOCK PROGRESS", "pct": clampf(_t / 28.0 * 100.0, 0.0, 100.0), "text": badge, "color_tag": "ok" if _completed else "accent"},
			],
			"buttons": [
				{"id": "next", "label": "NEXT: BEAT 5 (TLI + TRANSFER)", "rect": Rect2(24, 212, 444, 52), "accent": _completed},
				{"id": "menu", "label": "MISSION SELECT", "rect": Rect2(492, 212, 444, 52)},
			],
			"status_line": "ORION SYSTEMS (NASA DIALECT) · NO SHIP COMPUTER",
		})
