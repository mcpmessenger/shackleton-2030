# Beat 1 — HLS Launch (Observer, pad-tower / mission-control vantage).
# Condensed scripted liturgy: Liftoff -> Max-Q -> MECO -> Hot staging -> Stage sep -> Booster boostback -> SECO.
# White HLS stacked atop brushed stainless Super Heavy booster (124.4 m, zero logos).
class_name Beat1Launch
extends Node3D

signal beat_completed(beat_id: String)
signal next_requested()
signal menu_requested()

var panel: BeatPanel
var audio: MissionAudio
var camera_anchor := Vector3(0.0, 26.0, 255.0)
var camera_look_at := Vector3(0.0, 62.0, 0.0)

var _stack: Node3D
var _hls: Node3D
var _booster: Node3D
var _earth: MeshInstance3D
var _ground: MeshInstance3D
var _tower: Node3D
var _env: Environment
var _t: float = 0.0
var _completed := false
var _last_stage := ""
var _panel_timer: float = 0.0


func build() -> void:
	name = "Beat1_Launch"
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.26, 0.44, 0.72)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.65, 0.72, 0.85)
	_env.ambient_light_energy = 0.75
	VisualGrade.apply(_env) # 0.2.1: one ACES grade everywhere
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32.0, 48.0, 0.0)
	sun.light_energy = 1.8
	sun.shadow_enabled = false
	add_child(sun)

	add_child(SpacecraftModels.build_starfield(300, 1700.0, 2200.0, 203021))

	# Coastal Starbase pad ground plane (logged choice per PRD SF-17)
	_ground = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400.0, 2400.0)
	_ground.mesh = pm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.24, 0.25, 0.23)
	gmat.roughness = 0.92
	_ground.material_override = gmat
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ground)

	# Pad launch mount & integration tower with chopstick catch arms
	_tower = Node3D.new()
	_tower.position = Vector3(-18.0, 0.0, -4.0)
	var t_mat := StandardMaterial3D.new()
	t_mat.albedo_color = Color(0.20, 0.22, 0.25)
	t_mat.metallic = 0.55
	t_mat.roughness = 0.55
	var core := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(11.0, 146.0, 11.0)
	core.mesh = bm
	core.material_override = t_mat
	core.position = Vector3(0.0, 73.0, 0.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tower.add_child(core)
	for az in [-4.5, 4.5]:
		var arm := MeshInstance3D.new()
		var ab := BoxMesh.new()
		ab.size = Vector3(24.0, 3.2, 1.4)
		arm.mesh = ab
		arm.material_override = t_mat
		arm.position = Vector3(13.0, 96.0, az)
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tower.add_child(arm)
	add_child(_tower)

	# Full 124.4 m stack: Super Heavy (0..72.3 m) + white HLS (72.3..124.4 m)
	_stack = Node3D.new()
	add_child(_stack)
	_booster = SpacecraftModels.build_super_heavy_booster()
	_stack.add_child(_booster)
	_hls = SpacecraftModels.build_hls_starship(false, true)
	_hls.position = Vector3(0.0, 72.3, 0.0)
	_stack.add_child(_hls)

	# Far-field Earth sphere revealed after ascent / stage separation
	_earth = SpacecraftModels.build_earth_sphere(620.0, Vector3(0.45, 0.30, 0.84))
	_earth.position = Vector3(0.0, -760.0, -140.0)
	_earth.visible = false
	add_child(_earth)

	# HUD glass panel anchored in front of observer vantage
	panel = BeatPanel.new()
	add_child(panel)
	panel.build(960, 360, Vector2(2.60, 0.98), "spacex", "beat1_panel")
	panel.position = Vector3(-0.35, 24.95, 252.2)
	panel.button_pressed.connect(_on_btn)

	audio = MissionAudio.new()
	add_child(audio)
	audio.caption_changed.connect(func(txt: String): panel.set_caption(txt))

	print("[FARFIELD] beat=beat1 body=earth real_r_km=6371.0 scene_r_m=620.0 dist_m=790.0 scale=1:10276")
	_update_stage("LIFTOFF", 0.0)


func _on_btn(id: String) -> void:
	if id == "next":
		next_requested.emit()
	elif id == "menu":
		menu_requested.emit()


func _update_stage(stage: String, alt_km: float) -> void:
	if stage != _last_stage:
		_last_stage = stage
		print("[BEAT1] STAGE=%s t=%.1f alt_km=%.1f" % [stage, _t, alt_km])
		if stage == "LIFTOFF":
			audio.play_callout("b1_liftoff", "res://audio/wave2/mc_b1_liftoff.wav", "Liftoff. White HLS stack clearing the tower.")
		elif stage == "MAX_Q":
			audio.play_callout("b1_maxq", "res://audio/wave2/mc_b1_maxq.wav", "Vehicle passing through Max-Q. Throttling down.")
		elif stage == "HOT_STAGE":
			audio.play_callout("b1_hotstage", "res://audio/wave2/mc_b1_hotstage.wav", "MECO. Hot staging — ship Raptors igniting through the interstage.")
		elif stage == "SECO":
			audio.play_callout("b1_seco", "res://audio/wave2/mc_b1_seco.wav", "SECO. HLS nominal in low Earth orbit.")


func _process(delta: float) -> void:
	_t += delta
	_panel_timer += delta
	var b_plume := _booster.get_node_or_null("BoosterPlume") as MeshInstance3D
	var h_plume := _hls.get_node_or_null("EnginePlume") as MeshInstance3D

	var alt_km := 0.0
	var vel_ms := 0.0
	var phase_label := "LIFTOFF"

	if _t < 10.0:
		var u := _t / 10.0
		_stack.position = Vector3(0.0, u * u * 185.0, 0.0)
		_stack.rotation_degrees = Vector3(0.0, 0.0, -u * 6.0)
		if b_plume: b_plume.visible = true
		if h_plume: h_plume.visible = false
		_env.background_color = Color(0.26, 0.44, 0.72).lerp(Color(0.04, 0.08, 0.18), u)
		alt_km = u * 14.0
		vel_ms = u * 420.0
		audio.set_rumble(0.85)
		phase_label = "LIFTOFF"
	elif _t < 14.0:
		var u := (_t - 10.0) / 4.0
		_stack.position = Vector3(u * 25.0, 185.0 + u * 85.0, -u * 20.0)
		_stack.rotation_degrees = Vector3(0.0, 0.0, -6.0 - u * 12.0)
		_env.background_color = Color(0.04, 0.08, 0.18).lerp(Color(0.005, 0.008, 0.018), u)
		alt_km = 14.0 + u * 26.0
		vel_ms = 420.0 + u * 680.0
		audio.set_rumble(0.55) # throttle bucket
		phase_label = "MAX_Q"
	elif _t < 18.0:
		var u := (_t - 14.0) / 4.0
		_ground.visible = false
		_tower.visible = false
		_earth.visible = true
		_env.background_color = Color(0.002, 0.003, 0.007)
		_stack.position = Vector3(0.0, 8.0, 165.0) # framed cleanly in front of observer in space
		_stack.rotation_degrees = Vector3(0.0, 15.0, -62.0)
		if b_plume: b_plume.visible = false
		if h_plume:
			h_plume.visible = true
			h_plume.scale = Vector3(1.1, 1.0 + 0.25 * sin(_t * 24.0), 1.1)
		_booster.position = Vector3(0.0, -u * 4.5, 0.0)
		alt_km = 40.0 + u * 35.0
		vel_ms = 1100.0 + u * 1100.0
		audio.set_rumble(0.75)
		phase_label = "HOT_STAGE"
	elif _t < 23.0:
		var u := (_t - 18.0) / 5.0
		_booster.position = Vector3(-u * 18.0, -4.5 - u * 95.0, 0.0)
		_booster.rotation_degrees = Vector3(0.0, 0.0, u * 65.0) # boostback flip
		_hls.position = Vector3(0.0, 72.3 + u * 22.0, 0.0)
		alt_km = 75.0 + u * 90.0
		vel_ms = 2200.0 + u * 3800.0
		audio.set_rumble(0.65)
		phase_label = "STAGE_SEP"
	else:
		var u := clampf((_t - 23.0) / 5.0, 0.0, 1.0)
		if h_plume: h_plume.visible = false
		_booster.visible = false
		_hls.position = Vector3(0.0, 94.3, 0.0)
		_stack.position = Vector3(0.0, 28.0, 180.0)
		_stack.rotation_degrees = Vector3(0.0, _t * 3.0, -78.0)
		_earth.rotation.y += delta * 0.006
		alt_km = 165.0 + u * 35.0
		vel_ms = 7680.0
		audio.set_rumble(0.0)
		phase_label = "SECO"
		if _t >= 28.0 and not _completed:
			_completed = true
			print("[BEAT1] COMPLETE alt_km=200.0")
			beat_completed.emit("beat1")

	_update_stage(phase_label, alt_km)
	if _panel_timer >= 0.25:
		_panel_timer = 0.0
		panel.set_content({
			"dialect": "spacex",
			"title": "BEAT 1  ·  HLS LAUNCH  (OBSERVER)",
			"subtitle": "WHITE HLS + SUPER HEAVY  ·  STARBASE LAUNCH SITE",
			"badge": "COMPLETE" if _completed else phase_label,
			"metrics": [
				{"label": "MET", "value": "T+00:%02d" % int(_t)},
				{"label": "STAGE", "value": phase_label},
				{"label": "ALTITUDE", "value": "%.1f KM" % alt_km},
				{"label": "VELOCITY", "value": "%.0f M/S" % vel_ms},
			],
			"bars": [
				{"label": "ASCENT PROGRESS", "pct": clampf(_t / 28.0 * 100.0, 0.0, 100.0), "text": "%.0f%%" % clampf(_t / 28.0 * 100.0, 0.0, 100.0)},
			],
			"buttons": [
				{"id": "next", "label": "NEXT: BEAT 2 (LEO TOP-OFF)", "rect": Rect2(24, 198, 444, 48), "accent": _completed},
				{"id": "menu", "label": "MISSION SELECT", "rect": Rect2(492, 198, 444, 48)},
			],
			"status_line": "OBSERVER SEQUENCE (D-1) · UNCREWED HLS",
		})
