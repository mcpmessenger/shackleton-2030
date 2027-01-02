# Wave 2 Mission Select room: VisorKit monochrome glass UI, sequential numbering,
# NEW GAME primary front door, live direct beats, and separated PARKED prologue section.
class_name MissionSelectScene
extends Node3D

signal beat_selected(mode_id: String, full_run: bool)

var panel: BeatPanel
var camera_anchor := Vector3(0.0, 1.72, 0.0)
var camera_look_at := Vector3(0.0, 1.72, -2.5)
var menu_fit_scale: float = 1.0
var _display_hls: Node3D
var _computer_status := "LOCAL MODE"
var _parked_notice_id := ""
var _vp_override: Vector2 = Vector2.ZERO


func build(computer_status_label: String = "LOCAL MODE") -> void:
	_computer_status = computer_status_label
	name = "MissionSelect"

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.013, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.50, 0.52)
	env.ambient_light_energy = 0.65
	VisualGrade.apply(env)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28.0, 35.0, 0.0)
	sun.light_energy = 1.65
	sun.shadow_enabled = false
	add_child(sun)

	add_child(SpacecraftModels.build_starfield(300, 1600.0, 2100.0, 203011))

	# Minimalist off-black floor disk
	var floor_m := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 4.6
	fc.bottom_radius = 4.6
	fc.height = 0.06
	fc.radial_segments = 32
	floor_m.mesh = fc
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.050, 0.053, 0.058)
	fmat.roughness = 0.80
	floor_m.material_override = fmat
	floor_m.position = Vector3(0.0, -0.03, -1.6)
	floor_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_m)

	# Rotating real HLS package model (res://hls_exterior/hls_exterior.tscn, 50.0 m native -> 0.04376 uniform scale = 2.188 m, matching 52.1 m outline)
	var hls_scene: PackedScene = preload("res://hls_exterior/hls_exterior.tscn")
	_display_hls = hls_scene.instantiate() as Node3D
	_display_hls.scale = Vector3(0.04376, 0.04376, 0.04376)
	_display_hls.position = Vector3(1.58, 0.0, -2.55)
	var hls_lights := _display_hls.get_node_or_null("Lights")
	if hls_lights:
		hls_lights.visible = false
	add_child(_display_hls)

	# Main interactive Mission Select VisorKit monochrome glass panel
	panel = BeatPanel.new()
	panel.name = "MissionSelectPanel"
	add_child(panel)
	panel.build(960, 620, Vector2(2.65, 1.71), "visorkit", "mission_select_panel")
	panel.position = Vector3(-0.34, 1.72, -2.55)
	panel.rotation_degrees = Vector3(0.0, 8.0, 0.0)
	panel.button_pressed.connect(_on_button)

	_refresh_panel()
	_fit_panel_to_view()


func set_computer_status(status_label: String) -> void:
	_computer_status = status_label
	_refresh_panel()


func set_viewport_size(w: int, h: int) -> void:
	_vp_override = Vector2(float(w), float(h))
	_fit_panel_to_view()


func show_parked_notice(mode_id: String) -> void:
	_parked_notice_id = mode_id
	_refresh_panel()


func _refresh_panel() -> void:
	if not panel:
		return
	var btns := [
		{"id": "beat4", "label": "1  ·  NEW GAME  ·  ORION → TANKER → TLI → SHACKLETON", "sub": "Full Mission: Orion Launch → Orbital Refueling → TLI → Descent → Surface", "rect": Rect2(26, 84, 908, 86), "primary": true},
		{"id": "cabin", "label": "2  ·  HLS CABIN", "sub": "Direct: Float Cabin wake & descent", "rect": Rect2(26, 186, 292, 86)},
		{"id": "descent", "label": "3  ·  POWERED DESCENT", "sub": "Direct: 1,000 m → Shackleton Rim", "rect": Rect2(334, 186, 292, 86)},
		{"id": "surface", "label": "4  ·  SURFACE / EVA", "sub": "Direct: airlock, elevator & rover", "rect": Rect2(642, 186, 292, 86)},
		{"id": "mission_control", "label": "5  ·  MISSION CONTROL", "sub": "Prologue · Parked", "rect": Rect2(26, 326, 292, 82), "disabled": true},
		{"id": "beat4_solo", "label": "6  ·  ORION RIDE + REFUEL", "sub": "Prologue: Capsule, Launch & Tanker", "rect": Rect2(334, 326, 292, 82)},
		{"id": "beat5", "label": "7  ·  TLI BURN & TRANSFER", "sub": "Prologue: TLI Burn → HLS Cabin", "rect": Rect2(642, 326, 292, 82)},
	]
	for b in btns:
		if str(b.get("id", "")) == _parked_notice_id:
			b["sub"] = "PARKED — NOT IN THIS BUILD"
			b["warn"] = true
	var depot_s := "DEPOT (SESSION) — SHIPMENT %d · WATER %.1f L · PROPELLANT %.1f KG" % [LoopState.session_depot_shipments, LoopState.session_depot_water_L, LoopState.session_depot_h2_kg]
	var cap_s := "PARKED — NOT IN THIS BUILD  ·  SELECT 1 NEW GAME OR 2–4 DIRECT" if not _parked_notice_id.is_empty() else "SELECT WITH RAY + TRIGGER OR CLICK  ·  DESKTOP KEYS: 1 NEW GAME, 2–4 DIRECT"
	var cap_t := "NOTICE" if not _parked_notice_id.is_empty() else "INPUT"
	panel.set_content({
		"dialect": "visorkit",
		"title": "SHACKLETON 2030  ·  MISSION SELECT",
		"subtitle": "ACTIVE SPINE: HLS CABIN → DESCENT → SURFACE",
		"badge": "",
		"hide_fs_btn": true,
		"section_label": "PARKED PROLOGUE — NOT IN THIS BUILD",
		"section_y": 294.0,
		"status_line": depot_s,
		"credit": "EARTH: NASA GIBS (RECENT)  ·  MOON: NASA LOLA",
		"caption_title": cap_t,
		"caption": cap_s,
		"buttons": btns,
	})


func _fit_panel_to_view() -> void:
	if not panel:
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp else null
	var vp_sz := _vp_override if _vp_override.x > 0.0 and _vp_override.y > 0.0 else (Vector2(vp.get_visible_rect().size) if vp else Vector2(1600.0, 900.0))
	if vp_sz.y <= 0.0:
		return
	var aspect := vp_sz.x / vp_sz.y
	var fov_deg := cam.fov if cam else 70.0
	var d := 2.55
	var vis_h := 2.0 * d * tan(deg_to_rad(fov_deg) * 0.5)
	var vis_w := vis_h * aspect
	var fit_s := minf(1.0, minf(0.92 * vis_w / panel.panel_size.x, 0.92 * vis_h / panel.panel_size.y))
	menu_fit_scale = fit_s
	panel.scale = Vector3(fit_s, fit_s, 1.0)
	if fit_s < 0.999 or aspect < 1.35:
		var sq_s := minf(fit_s, 0.88)
		menu_fit_scale = sq_s
		panel.scale = Vector3(sq_s, sq_s, 1.0)
		panel.position = Vector3(-0.18, 1.72, -2.55)
		panel.rotation_degrees = Vector3.ZERO
	else:
		panel.position = Vector3(-0.34, 1.72, -2.55)
		panel.rotation_degrees = Vector3(0.0, 8.0, 0.0)


func _process(delta: float) -> void:
	if _display_hls:
		_display_hls.rotation.y += delta * 0.25
	_fit_panel_to_view()


func _on_button(btn_id: String) -> void:
	if btn_id == "new_game" or btn_id == "full" or btn_id == "beat4":
		beat_selected.emit("beat4", true)
	elif btn_id == "beat4_solo":
		beat_selected.emit("beat4", false)
	elif btn_id == "cabin":
		beat_selected.emit("cabin", true)
	else:
		beat_selected.emit(btn_id, false)
