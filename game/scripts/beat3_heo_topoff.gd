# Beat 3 — HEO Top-Off (Adopted Study Profile — MIT THERMOS, NOT NASA baseline ConOps).
# Shortened second fill at high elliptical apogee with smaller NASA GIBS Earth below.
class_name Beat3HeoTopoff
extends Node3D

signal beat_completed(beat_id: String)
signal next_requested()
signal menu_requested()

var panel: BeatPanel
var audio: MissionAudio
var camera_anchor := Vector3(0.0, 26.0, 100.0)
var camera_look_at := Vector3(0.0, 22.0, 0.0)

var _hls: Node3D
var _depot: Node3D
var _hls_rcs: RcsThrusterFx
var _depot_rcs: RcsThrusterFx
var _earth: MeshInstance3D
var _t: float = 0.0
var _completed := false
var _start_rcs_logged := false
var _cap_logged := false
var _undock_rcs_logged := false
var _stop_rcs_logged := false
var _panel_timer: float = 0.0

var hls_lox: float = 74.0
var hls_ch4: float = 76.0
var depot_lox: float = 52.0
var depot_ch4: float = 50.0


func build() -> void:
	name = "Beat3_HEO_Topoff"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.002, 0.003, 0.007)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.42, 0.54)
	env.ambient_light_energy = 0.40
	VisualGrade.apply(env) # 0.2.1: one ACES grade everywhere
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-16.0, 38.0, 0.0)
	sun.light_energy = 1.65
	sun.shadow_enabled = false
	add_child(sun)

	add_child(SpacecraftModels.build_starfield(320, 1600.0, 2100.0, 203023))

	# High elliptical orbit apogee: smaller Earth far below
	_earth = SpacecraftModels.build_earth_sphere(220.0, Vector3(0.55, 0.28, 0.78))
	_earth.position = Vector3(-42.0, -90.0, -1160.0)
	add_child(_earth)
	print("[FARFIELD] beat=beat3 body=earth real_r_km=6371.0 scene_r_m=220.0 dist_m=1180.0 scale=1:28959")

	_depot = SpacecraftModels.build_depot_starship()
	_depot.position = Vector3(-14.0, -5.0, 0.0)
	add_child(_depot)
	_depot_rcs = RcsThrusterFx.attach_to(_depot, "depot", 4.6, [12.0, 38.0])

	_hls = SpacecraftModels.build_hls_starship(false, false)
	_hls.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	_hls.position = Vector3(14.0, -5.0, 0.0)
	add_child(_hls)
	_hls_rcs = RcsThrusterFx.attach_to(_hls, "hls", 4.6, [12.0, 34.0])

	panel = BeatPanel.new()
	add_child(panel)
	panel.build(960, 476, Vector2(2.45, 1.21), "spacex", "beat3_panel")
	panel.position = Vector3(0.0, 24.30, 96.4)
	panel.rotation_degrees = Vector3(15.0, 0.0, 0.0)
	panel.button_pressed.connect(_on_btn)

	audio = MissionAudio.new()
	add_child(audio)
	audio.caption_changed.connect(func(txt: String): panel.set_caption(txt))
	audio.play_callout("b3_fill", "res://audio/wave2/mc_b3_heo_fill.wav", "Adopted study profile: high elliptical orbit final top-off. Docking confirmed, transfer active.")


func _on_btn(id: String) -> void:
	if id == "next":
		next_requested.emit()
	elif id == "menu":
		menu_requested.emit()


func _process(delta: float) -> void:
	_t += delta
	_panel_timer += delta
	_earth.rotation.y += delta * 0.004

	var phase := "APPROACH"
	var frost := _hls.get_node_or_null("FrostBand") as MeshInstance3D

	if _t < 6.0:
		if not _start_rcs_logged:
			_start_rcs_logged = true
			_depot_rcs.fire("minus_x", "start")
			_hls_rcs.fire("minus_x", "start")
			audio.play_rcs_puff()
		var u := smoothstep(0.0, 1.0, _t / 6.0)
		var hd := lerpf(14.0, 4.68, u)
		_depot.position.x = -hd
		_hls.position.x = hd
		phase = "FAST DOCK"
	elif _t < 14.0:
		var u := clampf((_t - 6.0) / 8.0, 0.0, 1.0)
		_depot.position.x = -4.68
		_hls.position.x = 4.68
		if not _cap_logged:
			_cap_logged = true
			_depot_rcs.fire("plus_x", "capture")
			_hls_rcs.fire("plus_x", "capture")
			audio.play_rcs_puff()
			print("[BEAT3] CAPTURE confirmed=true profile=adopted_study_profile")
		hls_lox = lerpf(74.0, 98.0, u)
		hls_ch4 = lerpf(76.0, 98.5, u)
		depot_lox = lerpf(52.0, 28.0, u)
		depot_ch4 = lerpf(50.0, 27.5, u)
		if frost:
			frost.visible = true
			frost.scale = Vector3(1.0, 0.9 + 0.3 * u, 1.0)
		phase = "HEO TRANSFER"
	elif _t < 20.0:
		if not _undock_rcs_logged:
			_undock_rcs_logged = true
			_depot_rcs.fire("plus_x", "undock")
			_hls_rcs.fire("plus_x", "undock")
			audio.play_rcs_puff()
		var u := smoothstep(0.0, 1.0, (_t - 14.0) / 6.0)
		var hd := lerpf(4.68, 20.0, u)
		_depot.position.x = -hd
		_hls.position.x = hd
		phase = "DEPARTURE"
		audio.play_callout("b3_ready", "res://audio/wave2/mc_b3_ready.wav", "Tanks topped. HLS ready for crew rendezvous.")
	else:
		if not _stop_rcs_logged:
			_stop_rcs_logged = true
			_depot_rcs.fire("minus_x", "stop")
			_hls_rcs.fire("minus_x", "stop")
			audio.play_rcs_puff()
		phase = "COMPLETE"
		if not _completed:
			_completed = true
			print("[BEAT3] COMPLETE hls_lox=%.1f hls_ch4=%.1f depot_lox=%.1f depot_ch4=%.1f" % [hls_lox, hls_ch4, depot_lox, depot_ch4])
			beat_completed.emit("beat3")

	if _panel_timer >= 0.25:
		_panel_timer = 0.0
		panel.set_content({
			"dialect": "spacex",
			"title": "BEAT 3  ·  HEO TOP-OFF",
			"subtitle": "ADOPTED STUDY PROFILE (MIT THERMOS) — NOT NASA BASELINE CONOPS",
			"badge": "ADOPTED STUDY PROFILE",
			"metrics": [
				{"label": "MET", "value": "T+00:%02d" % int(_t)},
				{"label": "PHASE", "value": phase},
				{"label": "HLS LOX", "value": "%.1f%%" % hls_lox},
				{"label": "DEPOT LOX", "value": "%.1f%%" % depot_lox},
			],
			"bars": [
				{"label": "HLS LOX (CLIMBING)", "pct": hls_lox, "text": "%.1f%%" % hls_lox, "color_tag": "accent"},
				{"label": "HLS CH4 (CLIMBING)", "pct": hls_ch4, "text": "%.1f%%" % hls_ch4, "color_tag": "accent"},
				{"label": "DEPOT LOX (FALLING)", "pct": depot_lox, "text": "%.1f%%" % depot_lox, "color_tag": "warn"},
				{"label": "DEPOT CH4 (FALLING)", "pct": depot_ch4, "text": "%.1f%%" % depot_ch4, "color_tag": "warn"},
			],
			"buttons": [
				{"id": "next", "label": "NEXT: BEAT 4 (ORION RIDE)", "rect": Rect2(24, 304, 444, 42), "accent": _completed},
				{"id": "menu", "label": "MISSION SELECT", "rect": Rect2(492, 304, 444, 42)},
			],
			"status_line": "FINAL FILL · ADOPTED STUDY PROFILE (NOT NASA BASELINE)",
		})
