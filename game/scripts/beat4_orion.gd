# Beat 4 — Orion Ride (real Orion capsule package + SLS ascent + SRB sep video + HLS reveal & docking).
# Mission Control voice loop ONLY — Ship's Computer NEVER speaks in Beat 4 (ORION-EXPERIENCE.md).
class_name Beat4Orion
extends Node3D

signal beat_completed(beat_id: String)
signal next_requested()
signal menu_requested()

const ORION_SEAT_Z_OFFSET := -0.10   # Shifts seated_orion forward 10 cm so PLSS clears couch back

var capsule: Node3D
var panel: BeatPanel
var audio: MissionAudio
var camera_anchor := Vector3(0.34, 1.16, -0.04)   # SeatPlayer eye anchor
var camera_look_at := Vector3(0.0, 1.12, -2.0)

var _crew: Array[Dictionary] = []   # [{node, seat_id}]
var _look_timer: float = 0.0

var _hls_target: Node3D
var _hls_rcs: RcsThrusterFx
var _earth: MeshInstance3D
var _env: Environment
var _t: float = 0.0
var _completed := false
var _last_phase := ""
var _last_capsule_state := ""
var _reveal_80_logged := false
var _reveal_18_logged := false
var _approach_rcs_logged := false
var _brake_rcs_logged := false
var _capture_rcs_logged := false
var _clip_sep_played := false
var _att_logged := false
var _panel_timer: float = 0.0
var _pitch_min := 999.0
var _pitch_max := -999.0
var _roll_min := 999.0
var _roll_max := -999.0


func build() -> void:
	name = "Beat4_Orion"
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.24, 0.44, 0.78)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.58, 0.64, 0.72)
	_env.ambient_light_energy = 0.74
	VisualGrade.apply(_env)
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18.0, 32.0, 0.0)
	sun.light_energy = 1.65
	sun.shadow_enabled = false
	add_child(sun)

	add_child(SpacecraftModels.build_starfield(320, 1400.0, 2000.0, 203024))

	_earth = SpacecraftModels.build_earth_sphere(520.0, Vector3(0.45, 0.25, 0.85))
	_earth.position = Vector3(-280.0, -560.0, -680.0)
	_earth.visible = false
	add_child(_earth)

	# Instance the real Orion capsule interior package (unscaled at origin, forward = -Z)
	var cap_scene := preload("res://orion_capsule/orion_capsule.tscn")
	capsule = cap_scene.instantiate() as Node3D
	capsule.set("ascent_shadows", false)
	capsule.set("build_wall_collision", false)
	capsule.set("display_resolution", Vector2i(480, 360))
	add_child(capsule)

	var sp := capsule.get_node_or_null("SeatPlayer") as Node3D
	if sp:
		camera_anchor = sp.global_position
		camera_look_at = sp.global_position + Vector3(-0.08, -0.02, -1.5)

	# Compatibility renderer optimization (without editing capsule files): keep 1 key light (CabinFore)
	# and turn off the 4 extra additive light passes over the 103k-tri capsule shell.
	var lights_node := capsule.get_node_or_null("Lights")
	if lights_node:
		for lname in ["CabinAft", "PanelGlow", "ForwardBay", "SunShaft"]:
			var ln := lights_node.get_node_or_null(lname) as Light3D
			if ln:
				ln.visible = false

	if ResourceLoader.exists("res://media/pad.ogv") or FileAccess.file_exists("res://media/pad.ogv"):
		capsule.call("register_camera_clip", "pad", "res://media/pad.ogv")
		print("[BEAT4] CLIP_REGISTERED id=pad path=res://media/pad.ogv")
	else:
		print("[BEAT4] CLIP_MISSING id=pad path=res://media/pad.ogv")

	if ResourceLoader.exists("res://media/booster_sep.ogv") or FileAccess.file_exists("res://media/booster_sep.ogv"):
		capsule.call("register_camera_clip", "booster_sep", "res://media/booster_sep.ogv")
		print("[BEAT4] CLIP_REGISTERED id=booster_sep path=res://media/booster_sep.ogv")
	else:
		print("[BEAT4] CLIP_MISSING id=booster_sep path=res://media/booster_sep.ogv")

	if ResourceLoader.exists("res://media/docking.ogv") or FileAccess.file_exists("res://media/docking.ogv"):
		capsule.call("register_camera_clip", "docking", "res://media/docking.ogv")
		print("[BEAT4] CLIP_REGISTERED id=docking path=res://media/docking.ogv")

	capsule.connect("button_pressed", func(id: String):
		print("[ORION] button_pressed id=%s" % id)
	)
	capsule.call("set_flight_state", "pad")
	_last_capsule_state = "pad"

	_spawn_orion_crew()

	# 52.1 m pure WHITE Starship HLS (docking nose at +Y -> rotated +90 X so nose points +Z toward Orion z = -2.30)
	_hls_target = SpacecraftModels.build_hls_starship(false, false)
	_hls_target.visible = false
	_hls_target.position = Vector3(4.0, 1.50, -134.0)
	_hls_target.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(_hls_target)
	_hls_rcs = RcsThrusterFx.attach_to(_hls_target, "hls", 4.6, [18.0, 34.0])

	# Compact NASA-dialect glass HUD status/next panel mounted on right side bulkhead, clear of capsule controls
	panel = BeatPanel.new()
	panel.name = "OrionMainDisplay"
	add_child(panel)
	panel.build(960, 360, Vector2(0.54, 0.20), "nasa", "beat4_panel")
	panel.position = Vector3(1.28, 1.48, -0.35)
	panel.rotation_degrees = Vector3(-8.0, -58.0, 0.0)
	panel.button_pressed.connect(_on_btn)

	audio = MissionAudio.new()
	add_child(audio)
	audio.caption_changed.connect(func(txt: String): panel.set_caption(txt))

	print("[FARFIELD] beat=beat4 body=earth real_r_km=6371.0 scene_r_m=520.0 dist_m=895.0 scale=1:12252")
	_set_phase("LIFTOFF")


func _spawn_orion_crew() -> void:
	var astro_scene := preload("res://crew/astronaut.tscn")
	var specs := [
		{"id": "commander", "x": -1.02, "accent": Color(0.74, 0.22, 0.22), "idle": false},
		{"id": "pilot", "x": -0.34, "accent": Color(0.24, 0.45, 0.74), "idle": true},
		{"id": "specialist", "x": 1.02, "accent": Color(0.76, 0.58, 0.20), "idle": false},
	]
	for sp in specs:
		var a := astro_scene.instantiate() as Node3D
		a.name = "Crew_" + str(sp["id"])
		a.set("initial_pose", "seated_orion")
		a.set("idle_enabled", bool(sp["idle"]))
		a.position = Vector3(float(sp["x"]), 0.0, ORION_SEAT_Z_OFFSET)
		capsule.add_child(a)
		a.call("set_accent", sp["accent"])
		a.call("set_pose", "seated_orion")
		_disable_crew_shadows(a)
		_crew.append({"node": a, "id": str(sp["id"])})
	print("[CREW] ORION_SEATED count=%d z_offset=%.2f empty_seat=SeatPlayer" % [_crew.size(), ORION_SEAT_Z_OFFSET])


static func _disable_crew_shadows(astro: Node3D) -> void:
	var sk := astro.get_node_or_null("Skeleton")
	if sk:
		for mname in ["Body", "Harness"]:
			var mi := sk.get_node_or_null(mname) as MeshInstance3D
			if mi:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _on_btn(id: String) -> void:
	if id == "next":
		next_requested.emit()
	elif id == "menu":
		menu_requested.emit()


func _set_cap_state(st: String) -> void:
	if st == _last_capsule_state:
		return
	_last_capsule_state = st
	capsule.call("set_flight_state", st)
	print("[BEAT4] CAPSULE_STATE state=%s" % st)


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
	_look_timer += delta
	var phase := "LIFTOFF"
	var met_str := "00:00"
	var range_m := 80.0
	var closure := 0.0
	var badge := "ASCENT"

	# Update crew head look targets: clear during ascent & HARD DOCK; track player during coast & approach
	if _look_timer >= 0.15:
		_look_timer = 0.0
		var track_player := (_t >= 10.0 and _t < 24.0)
		var player_eye := capsule.to_global(Vector3(0.34, 1.16, -0.04))
		for c in _crew:
			var a: Node3D = c["node"]
			if track_player:
				a.call("set_look_target", player_eye)
			else:
				a.call("clear_look_target")

	if _t < 5.0:
		var u := _t / 5.0
		_set_cap_state("ascent")
		var pitch := lerpf(90.0, 56.0, u)
		var roll := lerpf(0.0, 14.0, u)
		var yaw := lerpf(90.0, 92.0, u)
		capsule.call("set_attitude", pitch, roll, yaw)
		_pitch_min = minf(_pitch_min, pitch); _pitch_max = maxf(_pitch_max, pitch)
		_roll_min = minf(_roll_min, roll); _roll_max = maxf(_roll_max, roll)
		_env.background_color = Color(0.24, 0.44, 0.78).lerp(Color(0.05, 0.12, 0.28), u)
		audio.set_rumble(0.90)
		met_str = "00:%02d" % int(u * 58.0)
		phase = "LIFTOFF"
		badge = "SLS ASCENT"
	elif _t < 10.0:
		var u := (_t - 5.0) / 5.0
		_set_cap_state("ascent")
		var pitch := lerpf(56.0, 22.0, u)
		var roll := lerpf(14.0, 2.0, u)
		capsule.call("set_attitude", pitch, roll, 92.0)
		_pitch_min = minf(_pitch_min, pitch); _pitch_max = maxf(_pitch_max, pitch)
		_roll_min = minf(_roll_min, roll); _roll_max = maxf(_roll_max, roll)
		if not _clip_sep_played:
			_clip_sep_played = true
			capsule.call("play_camera_feed", "booster_sep")
		_env.background_color = Color(0.05, 0.12, 0.28).lerp(Color(0.002, 0.004, 0.008), u)
		audio.set_rumble(0.45)
		met_str = "02:12" if u < 0.2 else "05:%02d" % int(u * 50.0)
		phase = "SRB_SEP"
		badge = "SRB SEP 02:12"
	elif _t < 14.0:
		if not _att_logged:
			_att_logged = true
			print("[BEAT4] ATTITUDE_RANGE pitch=%.1f..%.1f roll=%.1f..%.1f" % [_pitch_min, _pitch_max, _roll_min, _roll_max])
		_set_cap_state("coast")
		capsule.call("set_attitude", 18.0, 0.0, 90.0)
		_earth.visible = true
		audio.set_rumble(0.0)
		met_str = "08:00"
		phase = "MECO"
		badge = "ZERO-G · MECO"
	elif _t < 24.0:
		var u := (_t - 14.0) / 10.0
		_set_cap_state("docked")
		capsule.call("set_attitude", 0.0, 0.0, 90.0)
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
		range_m = lerpf(80.0, 4.0, u)
		closure = 7.6 if u < 0.85 else 1.2
		# Approach along WindowReveal -Z / docking axis until HLS nose collar reaches Orion z = -2.30
		var ax := lerpf(1.4, 0.0, u)
		var ay := lerpf(-1.0, 0.0, u)
		var ar := lerpf(0.8, 0.0, u)
		capsule.call("set_dock_telemetry", range_m, closure, ax, ay, ar)
		# With rotation (+90,0,0), HLS base at y=0..52.1 points its nose (+Y) toward +Z; place base at z = -(54.4 + range_m)
		# so the nose collar (at local +52.1) reaches world z = -2.30 at range_m = 0!
		_hls_target.position = Vector3(ax * 1.5, 1.50 + ay * 1.2, -(54.4 + range_m))
		_hls_target.rotation_degrees = Vector3(90.0, 0.0, ar)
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
		_set_cap_state("docked")
		_hls_target.visible = true
		_hls_target.position = Vector3(0.0, 1.50, -54.4)   # Nose collar mated at z = -2.30!
		_hls_target.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		capsule.call("set_dock_telemetry", 0.0, 0.0, 0.0, 0.0, 0.0)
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
			"title": "ORION CM  ·  FD-1",
			"subtitle": "CAPSULE INTEGRATED · MC LOOP ONLY",
			"badge": badge,
			"metrics": [
				{"label": "MET", "value": "T+" + met_str},
				{"label": "RANGE", "value": "%.1f M" % range_m},
				{"label": "CLOSURE", "value": "%.1f M/S" % closure},
				{"label": "LEAK CHECK", "value": "NOMINAL" if _completed else "PENDING"},
			],
			"buttons": [
				{"id": "next", "label": "NEXT: BEAT 5 (TLI + TRANSFER)", "rect": Rect2(24, 152, 444, 52), "accent": _completed},
				{"id": "menu", "label": "MISSION SELECT", "rect": Rect2(492, 152, 444, 52)},
			],
			"status_line": "ORION CAPSULE · NO SHIP COMPUTER",
		})
