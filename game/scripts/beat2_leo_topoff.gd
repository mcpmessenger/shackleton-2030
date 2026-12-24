# Beat 2 — LEO Top-Off (Observer free vantage 58 m off port flank; disclosed in report).
# Belly-to-belly Depot + white HLS docking with live dual-ship LOX/CH4 transfer gauges.
# Hard fence: zero tanker counts stated on screen; Earth uses bundled NASA GIBS ("recent").
class_name Beat2LeoTopoff
extends Node3D

signal beat_completed(beat_id: String)
signal next_requested()
signal menu_requested()

var panel: BeatPanel
var audio: MissionAudio
var camera_anchor := Vector3(0.0, 26.0, 102.0)
var camera_look_at := Vector3(0.0, 22.0, 0.0)

var _hls: Node3D
var _depot: Node3D
var _hls_rcs: RcsThrusterFx
var _depot_rcs: RcsThrusterFx
var _earth: MeshInstance3D
var _t: float = 0.0
var _completed := false
var _start_rcs_logged := false
var _captured_logged := false
var _undock_rcs_logged := false
var _stop_rcs_logged := false
var _last_xfer_log: float = -1.0
var _panel_timer: float = 0.0

var hls_lox: float = 14.0
var hls_ch4: float = 16.0
var depot_lox: float = 92.0
var depot_ch4: float = 90.0


func build() -> void:
	name = "Beat2_LEO_Topoff"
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
	sun.rotation_degrees = Vector3(-18.0, 42.0, 0.0)
	sun.light_energy = 1.65
	sun.shadow_enabled = false
	add_child(sun)

	add_child(SpacecraftModels.build_starfield(320, 1600.0, 2100.0, 203022))

	_earth = SpacecraftModels.build_earth_sphere(950.0, Vector3(0.55, 0.28, 0.78))
	_earth.position = Vector3(0.0, -960.0, -520.0)
	add_child(_earth)
	print("[FARFIELD] beat=beat2 body=earth real_r_km=6371.0 scene_r_m=950.0 dist_m=1220.0 scale=1:6706")

	# Two unmarked distant background tanker silhouettes (zero tanker count claims on screen!)
	for cfg in [Vector3(-195.0, 48.0, -210.0), Vector3(235.0, 62.0, -280.0)]:
		var tk := SpacecraftModels.build_tanker_starship()
		tk.position = cfg
		tk.rotation_degrees = Vector3(12.0, 28.0, 74.0)
		add_child(tk)

	# Depot on left (-X) rotated so +X belly collar faces HLS; HLS on right (+X) rotated 180 Y so its +X belly meets Depot!
	# Both ships stand upright (nose +Y) side by side, so the observer sees the full white
	# hulls and the belly collars meeting on the docking seam in profile (not end-on).
	# Depot (left) keeps its +X belly collar facing HLS; HLS (right) is yawed 180 so its
	# +X belly collar faces -X toward the Depot. Collars sit at local y=17.2 on both.
	_depot = SpacecraftModels.build_depot_starship()
	_depot.position = Vector3(-18.0, -5.0, 0.0)
	add_child(_depot)
	_depot_rcs = RcsThrusterFx.attach_to(_depot, "depot", 4.6, [12.0, 38.0])

	_hls = SpacecraftModels.build_hls_starship(false, false)
	_hls.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	_hls.position = Vector3(18.0, -5.0, 0.0)
	add_child(_hls)
	_hls_rcs = RcsThrusterFx.attach_to(_hls, "hls", 4.6, [12.0, 34.0])

	panel = BeatPanel.new()
	add_child(panel)
	panel.build(960, 476, Vector2(2.45, 1.21), "spacex", "beat2_panel")
	panel.position = Vector3(0.0, 24.30, 98.4)
	panel.rotation_degrees = Vector3(15.0, 0.0, 0.0)
	panel.button_pressed.connect(_on_btn)

	audio = MissionAudio.new()
	add_child(audio)
	audio.caption_changed.connect(func(txt: String): panel.set_caption(txt))
	audio.play_callout("b2_approach", "res://audio/wave2/mc_b2_approach.wav", "LEO rendezvous. HLS closing belly-to-belly with the propellant depot.")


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
	var sep_m := 26.8
	var frost := _hls.get_node_or_null("FrostBand") as MeshInstance3D

	if _t < 8.0:
		if not _start_rcs_logged:
			_start_rcs_logged = true
			_depot_rcs.fire("minus_x", "start")
			_hls_rcs.fire("minus_x", "start")
			audio.play_rcs_puff()
		var u := smoothstep(0.0, 1.0, _t / 8.0)
		var half_d := lerpf(18.0, 4.68, u)
		_depot.position.x = -half_d
		_hls.position.x = half_d
		sep_m = maxf(0.0, (half_d - 4.68) * 2.0)
		phase = "APPROACH"
	elif _t < 11.0:
		_depot.position.x = -4.68
		_hls.position.x = 4.68
		sep_m = 0.0
		phase = "SOFT/HARD CAPTURE"
		if not _captured_logged:
			_captured_logged = true
			_depot_rcs.fire("plus_x", "capture")
			_hls_rcs.fire("plus_x", "capture")
			audio.play_rcs_puff()
			print("[BEAT2] CAPTURE soft=true hard=true belly_to_belly=true")
			audio.play_callout("b2_capture", "res://audio/wave2/mc_b2_capture.wav", "Belly-to-belly soft capture confirmed. Propellant transfer underway.")
	elif _t < 22.0:
		var u := clampf((_t - 11.0) / 11.0, 0.0, 1.0)
		_depot.position.x = -4.68
		_hls.position.x = 4.68
		sep_m = 0.0
		hls_lox = lerpf(14.0, 78.0, u)
		hls_ch4 = lerpf(16.0, 82.0, u)
		depot_lox = lerpf(92.0, 28.0, u)
		depot_ch4 = lerpf(90.0, 24.0, u)
		if frost:
			frost.visible = true
			frost.scale = Vector3(1.0, 0.3 + 0.9 * u, 1.0)
		phase = "TRANSFERRING"
		if _t - _last_xfer_log >= 2.5:
			_last_xfer_log = _t
			print("[BEAT2] TRANSFER hls_lox=%.1f hls_ch4=%.1f depot_lox=%.1f depot_ch4=%.1f" % [hls_lox, hls_ch4, depot_lox, depot_ch4])
	elif _t < 28.0:
		if not _undock_rcs_logged:
			_undock_rcs_logged = true
			_depot_rcs.fire("plus_x", "undock")
			_hls_rcs.fire("plus_x", "undock")
			audio.play_rcs_puff()
		var u := smoothstep(0.0, 1.0, (_t - 22.0) / 6.0)
		var half_d := lerpf(4.68, 22.0, u)
		_depot.position.x = -half_d
		_hls.position.x = half_d
		sep_m = (half_d - 4.68) * 2.0
		phase = "UNDOCK / DEPART"
		audio.play_callout("b2_undock", "res://audio/wave2/mc_b2_undock.wav", "Transfer complete. Depot undocking and departing.")
	else:
		if not _stop_rcs_logged:
			_stop_rcs_logged = true
			_depot_rcs.fire("minus_x", "stop")
			_hls_rcs.fire("minus_x", "stop")
			audio.play_rcs_puff()
		phase = "COMPLETE"
		sep_m = 34.6
		if not _completed:
			_completed = true
			print("[BEAT2] COMPLETE hls_lox=%.1f hls_ch4=%.1f depot_lox=%.1f depot_ch4=%.1f" % [hls_lox, hls_ch4, depot_lox, depot_ch4])
			beat_completed.emit("beat2")

	if _panel_timer >= 0.25:
		_panel_timer = 0.0
		panel.set_content({
			"dialect": "spacex",
			"title": "BEAT 2  ·  LEO TOP-OFF  (OBSERVER)",
			"subtitle": "BELLY-TO-BELLY PROPELLANT TRANSFER  ·  VANTAGE: FREE PORT FLANK",
			"badge": phase,
			"metrics": [
				{"label": "MET", "value": "T+00:%02d" % int(_t)},
				{"label": "SEPARATION", "value": "%.1f M" % sep_m},
				{"label": "HLS FILL", "value": "%.0f%%" % ((hls_lox + hls_ch4) * 0.5)},
				{"label": "DEPOT FILL", "value": "%.0f%%" % ((depot_lox + depot_ch4) * 0.5)},
			],
			"bars": [
				{"label": "HLS LOX (CLIMBING)", "pct": hls_lox, "text": "%.1f%%" % hls_lox, "color_tag": "accent"},
				{"label": "HLS CH4 (CLIMBING)", "pct": hls_ch4, "text": "%.1f%%" % hls_ch4, "color_tag": "accent"},
				{"label": "DEPOT LOX (FALLING)", "pct": depot_lox, "text": "%.1f%%" % depot_lox, "color_tag": "warn"},
				{"label": "DEPOT CH4 (FALLING)", "pct": depot_ch4, "text": "%.1f%%" % depot_ch4, "color_tag": "warn"},
			],
			"buttons": [
				{"id": "next", "label": "NEXT: BEAT 3 (HEO TOP-OFF)", "rect": Rect2(24, 304, 444, 42), "accent": _completed},
				{"id": "menu", "label": "MISSION SELECT", "rect": Rect2(492, 304, 444, 42)},
			],
			"status_line": "LOW EARTH ORBIT · ZERO TANKER COUNT CLAIMS",
		})
