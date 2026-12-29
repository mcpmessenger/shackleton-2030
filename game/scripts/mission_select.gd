# Wave 2 Mission Select room: lists Beats 1-5 individually, Full Mission Run, and HLS Cabin.
class_name MissionSelectScene
extends Node3D

signal beat_selected(mode_id: String, full_run: bool)

var panel: BeatPanel
var camera_anchor := Vector3(0.0, 1.72, 0.0)
var camera_look_at := Vector3(0.0, 1.72, -2.5)
var _display_hls: Node3D
var _computer_status := "LOCAL MODE"
var _parked_notice_id := ""


func build(computer_status_label: String = "LOCAL MODE") -> void:
	_computer_status = computer_status_label
	name = "MissionSelect"

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.012, 0.022)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.50, 0.58)
	env.ambient_light_energy = 0.65
	VisualGrade.apply(env) # 0.2.1: one ACES grade everywhere
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28.0, 35.0, 0.0)
	sun.light_energy = 1.65
	sun.shadow_enabled = false
	add_child(sun)

	add_child(SpacecraftModels.build_starfield(300, 1600.0, 2100.0, 203011))

	# Minimalist dark floor disk with subtle blue ring accent
	var floor_m := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 4.6
	fc.bottom_radius = 4.6
	fc.height = 0.06
	fc.radial_segments = 32
	floor_m.mesh = fc
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.04, 0.055, 0.08)
	fmat.roughness = 0.80
	floor_m.material_override = fmat
	floor_m.position = Vector3(0.0, -0.03, -1.6)
	floor_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_m)

	# Rotating 1:22 scale white Starship HLS showcase model to the right of the selector panel
	_display_hls = SpacecraftModels.build_hls_starship(true, false)
	_display_hls.scale = Vector3(0.042, 0.042, 0.042)
	_display_hls.position = Vector3(1.58, 0.35, -2.55)
	add_child(_display_hls)

	# Main interactive Mission Select glassmorphic HUD panel (~1.4x bigger for instant legibility)
	panel = BeatPanel.new()
	panel.name = "MissionSelectPanel"
	add_child(panel)
	panel.build(960, 600, Vector2(2.65, 1.66), "spacex", "mission_select_panel")
	panel.position = Vector3(-0.34, 1.72, -2.55)
	panel.rotation_degrees = Vector3(0.0, 8.0, 0.0)
	panel.button_pressed.connect(_on_button)

	_refresh_panel()


func set_computer_status(status_label: String) -> void:
	_computer_status = status_label
	_refresh_panel()


func show_parked_notice(mode_id: String) -> void:
	_parked_notice_id = mode_id
	_refresh_panel()


func _refresh_panel() -> void:
	if not panel:
		return
	var btns := [
		{"id": "new_game", "label": "0  ·  NEW GAME  ·  HLS SHACKLETON  (CABIN → DESCENT → SURFACE)", "sub": "Start in the HLS cabin on the active Shackleton Rim spine", "rect": Rect2(26, 84, 908, 72), "accent": true},
		{"id": "mission_control", "label": "1  ·  MISSION CONTROL  (PROLOGUE / PARKED)", "sub": "Tracking board, launch coverage feeds & flight director telemetry", "rect": Rect2(26, 174, 446, 88)},
		{"id": "cabin", "label": "6  ·  HLS CABIN  (DIRECT)", "sub": "OPT-SHK-01 boot sequence, zero-g float & Ship Computer §A6B", "rect": Rect2(488, 174, 446, 88), "accent": true},
		{"id": "beat4", "label": "4  ·  ORION RIDE  (PROLOGUE / PARKED)", "sub": "SLS launch → SRB sep → HLS reveal in window → docking", "rect": Rect2(26, 280, 446, 88)},
		{"id": "beat5", "label": "5  ·  TLI, COAST & TRANSFER  (PROLOGUE / PARKED)", "sub": "Docked burn, Earth shrinks / Moon grows, tunnel → HLS cabin", "rect": Rect2(488, 280, 446, 88)},
		{"id": "descent", "label": "7  ·  POWERED DESCENT  (1,000 M → SHACKLETON RIM)", "sub": "Raptor profile → 100 m methox ring handover → dust sheet → landing", "rect": Rect2(26, 386, 446, 80), "accent": true},
		{"id": "surface", "label": "8  ·  SURFACE / EVA  (AIRLOCK → ROVER)", "sub": "Walkable airlock cycle, 35 m elevator, EVA-1 & LTV rover", "rect": Rect2(488, 386, 446, 80), "accent": true},
	]
	for b in btns:
		if str(b.get("id", "")) == _parked_notice_id:
			b["sub"] = "PARKED — NOT IN THIS BUILD"
			b["accent"] = true
	var depot_s := "DEPOT (SESSION) — SHIPMENT %d · WATER %.1f L · PROPELLANT %.1f KG" % [LoopState.session_depot_shipments, LoopState.session_depot_water_L, LoopState.session_depot_h2_kg]
	var cap_s := "PARKED — NOT IN THIS BUILD  ·  SELECT 0 NEW GAME OR 6–8 DIRECT" if not _parked_notice_id.is_empty() else "SELECT WITH RAY + TRIGGER / LMB / GAMEPAD A  ·  OR KEYS 0, 1, 4–8"
	panel.set_content({
		"dialect": "spacex",
		"title": "SHACKLETON 2030  ·  MISSION SELECT",
		"subtitle": "ACTIVE SPINE: HLS CABIN → DESCENT → SURFACE",
		"badge": _computer_status,
		"status_line": depot_s,
		"credit": "EARTH: NASA GIBS (RECENT)  ·  MOON: NASA LOLA",
		"caption": cap_s,
		"buttons": btns,
	})


func _process(delta: float) -> void:
	if _display_hls:
		_display_hls.rotation.y += delta * 0.25


func _on_button(btn_id: String) -> void:
	if btn_id == "new_game" or btn_id == "full":
		beat_selected.emit("cabin", true)
	else:
		beat_selected.emit(btn_id, false)
