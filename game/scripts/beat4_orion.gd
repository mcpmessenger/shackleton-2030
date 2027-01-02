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

# Player-operated prologue state (v0.32.0 Item 2)
var _stage := "ORION_BELTED"   # ORION_BELTED -> ASCENT -> ORBIT_READY -> DOCKING -> DOCKED_TANKER -> TRANSFERRING -> REFUEL_COMPLETE -> UNDOCKED
var _stage_t := 0.0
var _is_belted := true
var _lamp_on := true
var _fuel_pct := 0.0
var _hud_layer: CanvasLayer = null
var _chip_rail: VisorChipRail = null
var _hud_status_lbl: Label = null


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
	_build_hud_rail()
	_set_phase("ORION_BELTED")


func _build_hud_rail() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 12
	add_child(_hud_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)
	_hud_status_lbl = VisorTheme.label("ORION CM · BELTED · CLICK LAUNCH TO IGNITE", 20, VisorTheme.INK, true)
	_hud_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_status_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hud_status_lbl.offset_top = -126
	_hud_status_lbl.offset_bottom = -96
	root.add_child(_hud_status_lbl)
	_chip_rail = VisorChipRail.new()
	_chip_rail.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_chip_rail.offset_left = -360
	_chip_rail.offset_right = 360
	_chip_rail.offset_top = -90
	_chip_rail.offset_bottom = -22
	_chip_rail.chip_pressed.connect(_on_chip_pressed)
	root.add_child(_chip_rail)
	_refresh_chip_rail()


func _refresh_chip_rail() -> void:
	if _chip_rail == null:
		return
	var chips: Array = []
	if _is_belted:
		chips.append({"id": "unbuckle", "icon": "exit", "label": "UNBUCKLE", "state": "primary"})
	else:
		chips.append({"id": "buckle", "icon": "exit", "label": "BUCKLE", "state": "idle"})
	if _stage == "ORION_BELTED":
		chips.append({"id": "launch", "icon": "hop", "label": "LAUNCH", "state": "primary"})
	elif _stage == "ORBIT_READY":
		chips.append({"id": "dock", "icon": "radar", "label": "DOCK", "state": "primary"})
	elif _stage == "DOCKED_TANKER":
		chips.append({"id": "transfer_fuel", "icon": "drop", "label": "TRANSFER", "state": "primary"})
	elif _stage == "REFUEL_COMPLETE":
		chips.append({"id": "undock", "icon": "exit", "label": "UNDOCK", "state": "primary"})
	elif _stage == "UNDOCKED":
		chips.append({"id": "next", "label": "TLI", "icon": "hop", "state": "primary"})
	# Standard 5 vc100 chips (max 7 total)
	if chips.size() <= 2:
		chips.append({"id": "scan", "icon": "radar", "label": "SCAN", "state": "idle"})
		chips.append({"id": "lamp", "icon": "lamp", "label": "LAMP", "state": "active" if _lamp_on else "idle"})
		chips.append({"id": "radio", "icon": "mic", "label": "RADIO", "state": "idle"})
		chips.append({"id": "map", "icon": "radar", "label": "MAP", "state": "idle"})
		chips.append({"id": "menu", "icon": "grid", "label": "MENU", "state": "idle"})
	_chip_rail.set_chips(chips)


func _on_chip_pressed(cid: String) -> void:
	if cid == "unbuckle":
		_is_belted = false
		if _hud_status_lbl: _hud_status_lbl.text = "UNBUCKLED IN ORION CM · CLICK BUCKLE OR LAUNCH"
		_refresh_chip_rail()
	elif cid == "buckle":
		_is_belted = true
		if _hud_status_lbl: _hud_status_lbl.text = "BELTED IN ORION CM · READY FOR LAUNCH"
		_refresh_chip_rail()
	elif cid == "lamp":
		_lamp_on = not _lamp_on
		var fl := capsule.get_node_or_null("Lights/CabinFore") as Light3D
		if fl: fl.visible = _lamp_on
		_refresh_chip_rail()
	elif cid == "scan":
		if _hud_status_lbl: _hud_status_lbl.text = "ORION TELEMETRY NOMINAL · STAGE: %s · FUEL: %.0f%%" % [_stage, _fuel_pct]
	elif cid == "radio":
		if audio: audio.play_callout("b4_radio", "res://audio/wave2/mc_b4_meco.wav", "Houston: Orion flight loop nominal.", "BEAT4")
	elif cid == "map":
		if _hud_status_lbl: _hud_status_lbl.text = "ORBITAL TRACK: LEO → TANKER RENDEZVOUS (FUEL %.0f%%)" % _fuel_pct
	elif cid == "menu" or cid == "__menu":
		menu_requested.emit()
	else:
		_on_btn(cid)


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
	if id == "launch" and _stage == "ORION_BELTED":
		_is_belted = true
		_stage = "ASCENT"
		_stage_t = 0.0
		_set_phase("LIFTOFF")
		_refresh_chip_rail()
		print("[BEAT4] PLAYER_LAUNCH")
	elif id == "dock" and _stage == "ORBIT_READY":
		_stage = "DOCKING"
		_stage_t = 0.0
		_set_phase("HLS_REVEAL")
		_refresh_chip_rail()
		print("[BEAT4] PLAYER_DOCK_START")
	elif id == "transfer_fuel" and _stage == "DOCKED_TANKER":
		_stage = "TRANSFERRING"
		_stage_t = 0.0
		_refresh_chip_rail()
		print("[BEAT4] PLAYER_FUEL_TRANSFER_START")
	elif id == "undock" and _stage == "REFUEL_COMPLETE":
		_stage = "UNDOCKED"
		_stage_t = 0.0
		if _hls_target:
			_hls_target.position = Vector3(0.0, 1.50, -72.0)
		_refresh_chip_rail()
		print("[BEAT4] PLAYER_UNDOCK fuel=%.0f%%" % _fuel_pct)
		if _hud_status_lbl: _hud_status_lbl.text = "TANKER UNDOCKED · FUEL 100% · PROCEED TO TLI"
	elif id == "next":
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
	_stage_t += delta
	_panel_timer += delta
	_look_timer += delta
	var phase := _stage
	var met_str := "00:00"
	var range_m := 80.0
	var closure := 0.0
	var badge := _stage

	if _look_timer >= 0.15:
		_look_timer = 0.0
		var track_player := (_stage in ["ORBIT_READY", "DOCKING"])
		var player_eye := capsule.to_global(Vector3(0.34, 1.16, -0.04))
		for c in _crew:
			var a: Node3D = c["node"]
			if track_player:
				a.call("set_look_target", player_eye)
			else:
				a.call("clear_look_target")

	if _stage == "ORION_BELTED":
		_set_cap_state("pad")
		capsule.call("set_attitude", 90.0, 0.0, 90.0)
		_env.background_color = Color(0.24, 0.44, 0.78)
		audio.set_rumble(0.0)
		badge = "PAD · BELTED" if _is_belted else "PAD · UNBUCKLED"
	elif _stage == "ASCENT":
		var u := clampf(_stage_t / 4.0, 0.0, 1.0)
		_set_cap_state("ascent")
		capsule.call("set_attitude", lerpf(90.0, 18.0, u), lerpf(0.0, 10.0, sin(u * PI)), 90.0)
		_env.background_color = Color(0.24, 0.44, 0.78).lerp(Color(0.002, 0.004, 0.008), u)
		audio.set_rumble(0.85 * (1.0 - u))
		met_str = "00:%02d" % int(u * 58.0)
		badge = "SLS ASCENT"
		if u >= 0.5 and _last_phase != "SRB_SEP":
			_set_phase("SRB_SEP")
		if u >= 1.0:
			_stage = "ORBIT_READY"
			_stage_t = 0.0
			_set_phase("MECO")
			_hls_target.visible = true
			_hls_target.position = Vector3(2.1, 1.50, -134.4)
			_refresh_chip_rail()
			if _hud_status_lbl: _hud_status_lbl.text = "IN ORBIT · TANKER STARSHIP AT 80M · CLICK DOCK"
	elif _stage == "ORBIT_READY":
		_set_cap_state("coast")
		capsule.call("set_attitude", 0.0, 0.0, 90.0)
		_earth.visible = true
		_hls_target.visible = true
		range_m = 80.0
		badge = "TANKER RENDEZVOUS"
	elif _stage == "DOCKING":
		var u := clampf(_stage_t / 3.5, 0.0, 1.0)
		_set_cap_state("docked")
		_earth.visible = true
		_hls_target.visible = true
		range_m = lerpf(80.0, 0.0, u)
		closure = 2.4
		_hls_target.position = Vector3(lerpf(2.1, 0.0, u), 1.50, -(54.4 + range_m))
		capsule.call("set_dock_telemetry", range_m, closure, 0.0, 0.0, 0.0)
		badge = "DOCKING"
		if u >= 1.0:
			_stage = "DOCKED_TANKER"
			_stage_t = 0.0
			_set_phase("CAPTURE")
			_refresh_chip_rail()
			if _hud_status_lbl: _hud_status_lbl.text = "TANKER MATED · CLICK TRANSFER TO REFUEL"
	elif _stage == "DOCKED_TANKER":
		range_m = 0.0
		badge = "DOCKED · READY"
	elif _stage == "TRANSFERRING":
		var u := clampf(_stage_t / 3.0, 0.0, 1.0)
		_fuel_pct = u * 100.0
		range_m = 0.0
		badge = "REFUELING %.0f%%" % _fuel_pct
		if u >= 1.0:
			_fuel_pct = 100.0
			_stage = "REFUEL_COMPLETE"
			_completed = true
			_refresh_chip_rail()
			if audio: audio.play_callout("b4_refuel_done", "res://audio/wave2/mc_b4_capture.wav", "Propellant transfer 100%. Cleared to undock.", "BEAT4")
			if _hud_status_lbl: _hud_status_lbl.text = "FUEL 100% · CLICK UNDOCK TO SEPARATE"
	elif _stage == "REFUEL_COMPLETE":
		range_m = 0.0
		badge = "FUEL 100%"
	elif _stage == "UNDOCKED":
		range_m = 18.0
		badge = "UNDOCKED · TLI READY"

	if _panel_timer >= 0.20:
		_panel_timer = 0.0
		var btns := []
		if _stage == "ORION_BELTED":
			btns.append({"id": "launch", "label": "IGNITE SLS & LAUNCH", "rect": Rect2(24, 152, 444, 52), "accent": true})
		elif _stage == "ORBIT_READY":
			btns.append({"id": "dock", "label": "DOCK WITH HLS TANKER", "rect": Rect2(24, 152, 444, 52), "accent": true})
		elif _stage == "DOCKED_TANKER":
			btns.append({"id": "transfer_fuel", "label": "TRANSFER PROPELLANT (0%)", "rect": Rect2(24, 152, 444, 52), "accent": true})
		elif _stage == "REFUEL_COMPLETE":
			btns.append({"id": "undock", "label": "UNDOCK TANKER", "rect": Rect2(24, 152, 444, 52), "accent": true})
		elif _stage == "UNDOCKED":
			btns.append({"id": "next", "label": "PROCEED: TLI BURN", "rect": Rect2(24, 152, 444, 52), "accent": true})
		btns.append({"id": "menu", "label": "MISSION SELECT", "rect": Rect2(492, 152, 444, 52)})
		panel.set_content({
			"dialect": "nasa",
			"title": "ORION CM · PROLOGUE",
			"subtitle": "LAUNCH → TANKER REFUEL → UNDOCK",
			"badge": badge,
			"metrics": [
				{"label": "MET", "value": "T+" + met_str},
				{"label": "TANKER RNG", "value": "%.1f M" % range_m},
				{"label": "BELT", "value": "LOCKED" if _is_belted else "FREE"},
				{"label": "FUEL GAUGE", "value": "%.0f%%" % _fuel_pct},
			],
			"bars": [
				{"label": "TANKER PROPELLANT TRANSFER", "pct": _fuel_pct, "text": "%.0f%%" % _fuel_pct},
			],
			"buttons": btns,
			"status_line": "PLAYER-OPERATED · ORION → TANKER → TLI",
		})
