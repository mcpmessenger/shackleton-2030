# Beat 5 — TLI Burn, Coast, LOI, and Tunnel Transfer into the untouched Wave 1 HLS Cabin.
# Far-field scaled Earth shrinks & Moon grows (logged per PRD SF-13).
class_name Beat5TliTransfer
extends Node3D

signal beat_completed(beat_id: String)
signal handoff_to_cabin()
signal menu_requested()

enum Stage { TLI_READY, TLI_BURN, COAST_LOI, LOI_ARRIVAL }

var panel: BeatPanel
var audio: MissionAudio
var camera_anchor := Vector3(0.0, 12.0, 66.0)
var camera_look_at := Vector3(0.0, 12.0, 0.0)

var _stage: int = Stage.TLI_READY
var _stack: Node3D
var _hls: Node3D
var _orion: Node3D
var _hls_rcs: RcsThrusterFx
var _orion_rcs: RcsThrusterFx
var _earth: MeshInstance3D
var _moon: MeshInstance3D
var _tunnel: Node3D
var _hatch_glow: MeshInstance3D
var _t: float = 0.0
var _tli_rcs_logged := false
var _coast_rcs_logged := false
var _loi_logged := false
var _handoff_done := false
var _panel_timer: float = 0.0
var _hud_layer: CanvasLayer = null
var _chip_rail: VisorChipRail = null
var _chip_status: Label = null
var _lamp_on := false
var _radio_on := false
var _map_open := false
var _scan_active := false


func build() -> void:
	name = "Beat5_TLI_Transfer"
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
	sun.rotation_degrees = Vector3(-16.0, 44.0, 0.0)
	sun.light_energy = 1.7
	sun.shadow_enabled = false
	add_child(sun)

	add_child(SpacecraftModels.build_starfield(320, 1600.0, 2100.0, 203025))

	_earth = SpacecraftModels.build_earth_sphere(360.0, Vector3(0.55, 0.25, 0.80))
	_earth.position = Vector3(-260.0, -40.0, -820.0)
	add_child(_earth)

	_moon = SpacecraftModels.build_moon_sphere(24.0, Vector3(-0.70, 0.22, 0.68))
	_moon.position = Vector3(210.0, 15.0, -880.0)
	add_child(_moon)

	# Combined docked stack: white HLS + Orion nose-to-nose along X axis
	_stack = Node3D.new()
	_stack.position = Vector3(-6.0, 12.0, 28.0)
	_stack.rotation_degrees = Vector3(0.0, 0.0, -90.0) # HLS nose points +X toward Orion
	add_child(_stack)

	_hls = SpacecraftModels.build_hls_starship(false, true)
	_hls.position = Vector3(0.0, -26.0, 0.0)
	_stack.add_child(_hls)
	_hls_rcs = RcsThrusterFx.attach_to(_hls, "hls", 4.6, [18.0, 34.0])

	_orion = SpacecraftModels.build_orion_exterior()
	_orion.rotation_degrees = Vector3(180.0, 0.0, 0.0) # Orion docking ring mates HLS nose
	_orion.position = Vector3(0.0, 32.3, 0.0)
	_stack.add_child(_orion)
	_orion_rcs = RcsThrusterFx.attach_to(_orion, "orion", 2.4, [2.0])

	_build_tunnel()

	panel = BeatPanel.new()
	add_child(panel)
	panel.build(960, 400, Vector2(2.45, 1.02), "spacex", "beat5_panel")
	panel.position = Vector3(0.0, 10.75, 62.6)
	panel.button_pressed.connect(_on_btn)

	audio = MissionAudio.new()
	add_child(audio)
	audio.caption_changed.connect(func(txt: String): panel.set_caption(txt))
	audio.play_callout("b5_ready", "res://audio/wave2/mc_b5_tli.wav", "Docked stack aligned in Earth orbit. Ignite HLS Raptors for TLI when ready.")

	_build_hud_rail()
	_refresh_panel(0.0, 400.0, "TLI READY")

	print("[FARFIELD] beat=beat5 body=earth real_r_km=6371.0 scene_r_m=360.0 dist_m=860.0 scale=1:17697")
	print("[FARFIELD] beat=beat5 body=moon real_r_km=1737.4 scene_r_m=24.0 dist_m=905.0 scale=1:72392")


func _build_tunnel() -> void:
	_tunnel = Node3D.new()
	_tunnel.name = "DockingTunnelTransfer"
	_tunnel.visible = false
	_tunnel.position = Vector3(0.0, 12.0, 60.0)
	add_child(_tunnel)

	var mat_w := StandardMaterial3D.new()
	mat_w.albedo_color = Color(0.84, 0.87, 0.91)
	mat_w.roughness = 0.52
	var mat_dark := StandardMaterial3D.new()
	mat_dark.albedo_color = Color(0.11, 0.14, 0.18)
	var mat_acc := StandardMaterial3D.new()
	mat_acc.albedo_color = Color(0.30, 0.54, 0.77)
	mat_acc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Short cylindrical transfer tunnel with inside rings + 12 capture lugs + glowing HLS cabin doorway
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.86
	cyl.bottom_radius = 0.86
	cyl.height = 10.0
	cyl.radial_segments = 24
	var cm := MeshInstance3D.new()
	cm.mesh = cyl
	cm.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var mat_in := mat_w.duplicate() as StandardMaterial3D
	mat_in.cull_mode = BaseMaterial3D.CULL_FRONT
	cm.material_override = mat_in
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tunnel.add_child(cm)

	# Seal ring + 12 radial lugs
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.68
	rm.outer_radius = 0.76
	ring.mesh = rm
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring.position = Vector3(0.0, 0.0, -3.2)
	ring.material_override = mat_acc
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tunnel.add_child(ring)

	for i in range(12):
		var a := float(i) * TAU / 12.0
		var lug := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.10, 0.07, 0.22)
		lug.mesh = bm
		lug.position = Vector3(cos(a) * 0.78, sin(a) * 0.78, -3.1)
		lug.rotation_degrees = Vector3(0.0, 0.0, rad_to_deg(a))
		lug.material_override = mat_dark
		lug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tunnel.add_child(lug)

	# Bright white opening ahead revealing the vast HLS cabin
	_hatch_glow = MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 0.90
	gm.height = 1.80
	_hatch_glow.mesh = gm
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.albedo_color = Color(0.95, 0.97, 1.0)
	_hatch_glow.material_override = gmat
	_hatch_glow.position = Vector3(0.0, 0.0, -5.2)
	_hatch_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tunnel.add_child(_hatch_glow)


func _build_hud_rail() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "Beat5HudLayer"
	_hud_layer.layer = 12
	add_child(_hud_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)

	_chip_status = Label.new()
	_chip_status.text = ""
	_chip_status.position = Vector2(40, 730)
	_chip_status.size = Vector2(1520, 32)
	_chip_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chip_status.add_theme_font_size_override("font_size", 18)
	_chip_status.add_theme_color_override("font_color", Color(0.86, 0.88, 0.90))
	_chip_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_chip_status)

	var center := CenterContainer.new()
	center.position = Vector2(0, 768)
	center.size = Vector2(1600, 120)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_chip_rail = VisorChipRail.new()
	_chip_rail.name = "Beat5ChipRail"
	_chip_rail.chip_pressed.connect(_on_chip_pressed)
	center.add_child(_chip_rail)
	_refresh_chip_rail()


func _refresh_chip_rail() -> void:
	if _chip_rail == null:
		return
	var defs: Array = [
		{"id": "scan", "icon": "radar", "label": "SCAN", "state": "active" if _scan_active else "idle"},
		{"id": "lamp", "icon": "lamp", "label": "LAMP", "state": "active" if _lamp_on else "idle"},
		{"id": "radio", "icon": "radio", "label": "RADIO", "state": "active" if _radio_on else "idle"},
		{"id": "map", "icon": "map", "label": "MAP", "state": "active" if _map_open else "idle"},
	]
	match _stage:
		Stage.TLI_READY:
			defs.append({"id": "tli_burn", "icon": "hop", "label": "TLI BURN", "state": "primary"})
		Stage.LOI_ARRIVAL:
			defs.append({"id": "next", "icon": "rise", "label": "ENTER CABIN", "state": "primary"})
		_:
			defs.append({"id": "next", "icon": "rise", "label": "ENTER CABIN", "state": "idle"})
	defs.append({"id": "menu", "icon": "grid", "label": "MENU", "state": "idle"})
	_chip_rail.set_chips(defs)


func _on_chip_pressed(id: String) -> void:
	match id:
		"tli_burn":
			_start_tli_burn()
		"next":
			_trigger_handoff()
		"menu":
			menu_requested.emit()
		"scan":
			_scan_active = not _scan_active
			if _chip_status:
				_chip_status.text = "ORBITAL SCAN: EARTH + MOON TRAJECTORY LOCKED" if _scan_active else ""
			_refresh_chip_rail()
		"lamp":
			_lamp_on = not _lamp_on
			if _chip_status:
				_chip_status.text = "CABIN FLOOD LAMP: ON" if _lamp_on else "CABIN FLOOD LAMP: OFF"
			_refresh_chip_rail()
		"radio":
			_radio_on = not _radio_on
			if _chip_status:
				_chip_status.text = "COMMS RADIO: DEEP SPACE NETWORK NOMINAL" if _radio_on else ""
			_refresh_chip_rail()
		"map":
			_map_open = not _map_open
			if _chip_status:
				_chip_status.text = "TRAJECTORY MAP: EARTH 400 KM -> SHACKLETON LLO" if _map_open else ""
			_refresh_chip_rail()


func _start_tli_burn() -> void:
	if _stage != Stage.TLI_READY:
		return
	_stage = Stage.TLI_BURN
	_t = 0.0
	print("[BEAT5] TLI_IGNITION_BY_PLAYER")
	audio.play_callout("b5_tli", "res://audio/wave2/mc_b5_tli.wav", "HLS Raptors lit. Translunar injection burn underway.")
	_refresh_chip_rail()


func _on_btn(id: String) -> void:
	if id == "tli_burn":
		_start_tli_burn()
	elif id == "next":
		_trigger_handoff()
	elif id == "menu":
		menu_requested.emit()


func _trigger_handoff() -> void:
	if _handoff_done:
		return
	_handoff_done = true
	print("[BEAT5] COMPLETE -> HANDOFF_TO_WAVE1_CABIN")
	beat_completed.emit("beat5")
	handoff_to_cabin.emit()


func _process(delta: float) -> void:
	_panel_timer += delta
	var h_plume := _hls.get_node_or_null("EnginePlume") as MeshInstance3D
	var phase := "TLI READY"
	var day_num := 0.0
	var alt_km := 400.0

	if _stage == Stage.TLI_READY:
		if h_plume:
			h_plume.visible = false
		audio.set_rumble(0.0)
		phase = "TLI READY"
	elif _stage == Stage.TLI_BURN:
		_t += delta
		if not _tli_rcs_logged:
			_tli_rcs_logged = true
			_hls_rcs.fire("plus_z", "start")
			_orion_rcs.fire("minus_z", "start")
			audio.play_rcs_puff()
		var u := clampf(_t / 9.0, 0.0, 1.0)
		if h_plume:
			h_plume.visible = true
			h_plume.scale = Vector3(1.15, 1.0 + 0.2 * sin(_t * 22.0), 1.15)
		var es := lerpf(1.0, 0.24, u)
		_earth.scale = Vector3(es, es, es)
		var ms := lerpf(1.0, 5.5, u)
		_moon.scale = Vector3(ms, ms, ms)
		alt_km = lerpf(400.0, 145000.0, u)
		day_num = lerpf(0.0, 0.5, u)
		audio.set_rumble(0.75)
		phase = "TLI BURN"
		if _t >= 9.0:
			_stage = Stage.COAST_LOI
			_refresh_chip_rail()
	elif _stage == Stage.COAST_LOI:
		_t += delta
		if not _coast_rcs_logged:
			_coast_rcs_logged = true
			_hls_rcs.fire("minus_z", "stop")
			_orion_rcs.fire("plus_z", "stop")
			audio.play_rcs_puff()
		var u := clampf((_t - 9.0) / 8.0, 0.0, 1.0)
		if h_plume:
			h_plume.visible = (u > 0.72)
		var es := lerpf(0.24, 0.12, u)
		_earth.scale = Vector3(es, es, es)
		var ms := lerpf(5.5, 17.5, u)
		_moon.scale = Vector3(ms, ms, ms)
		day_num = lerpf(0.5, 4.0, u)
		alt_km = lerpf(145000.0, 100.0, u)
		audio.set_rumble(0.60 if u > 0.72 else 0.0)
		phase = "COAST -> LOI"
		if u > 0.78 and not _loi_logged:
			_loi_logged = true
			_hls_rcs.fire("plus_z", "undock")
			_orion_rcs.fire("minus_z", "undock")
			audio.play_rcs_puff()
			print("[FARFIELD] beat=beat5 body=earth real_r_km=6371.0 scene_r_m=43.2 dist_m=860.0 scale=1:147477")
			print("[FARFIELD] beat=beat5 body=moon real_r_km=1737.4 scene_r_m=420.0 dist_m=905.0 scale=1:4137")
			print("[BEAT5] LOI_COMPLETE alt_km=100.0")
			audio.play_callout("b5_loi", "res://audio/wave2/mc_b5_loi.wav", "Lunar orbit insertion complete. Altitude 100 kilometers. Cleared for crew transfer.")
		if _t >= 17.0:
			_stage = Stage.LOI_ARRIVAL
			if h_plume:
				h_plume.visible = false
			audio.set_rumble(0.0)
			if _tunnel:
				_tunnel.visible = true
			_refresh_chip_rail()
	else:
		if h_plume:
			h_plume.visible = false
		audio.set_rumble(0.0)
		day_num = 4.0
		alt_km = 100.0
		phase = "LOI COMPLETE"

	if _panel_timer >= 0.25 and panel.visible:
		_panel_timer = 0.0
		_refresh_panel(day_num, alt_km, phase)


func _refresh_panel(day_num: float, alt_km: float, phase: String) -> void:
	if panel == null:
		return
	var primary_btn: Dictionary
	if _stage == Stage.TLI_READY:
		primary_btn = {"id": "tli_burn", "label": "IGNITE TLI BURN", "rect": Rect2(24, 214, 444, 46), "accent": true}
	else:
		primary_btn = {"id": "next", "label": "BOARD HLS CABIN NOW", "rect": Rect2(24, 214, 444, 46), "accent": _loi_logged}
	var prog := 0.0 if _stage == Stage.TLI_READY else (100.0 if _stage == Stage.LOI_ARRIVAL else clampf(_t / 17.0 * 100.0, 0.0, 100.0))
	panel.set_content({
		"dialect": "spacex",
		"title": "BEAT 5  ·  TLI, COAST & TUNNEL TRANSFER",
		"subtitle": "DOCKED ORION + HLS STACK  ·  EARTH -> LOW LUNAR ORBIT",
		"badge": phase,
		"metrics": [
			{"label": "COAST DAY", "value": "DAY %.1f" % day_num},
			{"label": "MOON DIST", "value": "%.0f KM" % alt_km},
			{"label": "PHASE", "value": phase},
			{"label": "NEXT", "value": "HLS CABIN"},
		],
		"bars": [
			{"label": "TRANSLUNAR PROGRESS", "pct": prog, "text": "%.0f%%" % prog},
		],
		"buttons": [
			primary_btn,
			{"id": "menu", "label": "MISSION SELECT", "rect": Rect2(492, 214, 444, 46)},
		],
		"status_line": "PLAYER-OPERATED TLI · DOCKING TUNNEL TO WAVE 1 CABIN",
	})
