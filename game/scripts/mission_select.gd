# Wave 2 Mission Select room: lists Beats 1-5 individually, Full Mission Run, and HLS Cabin.
class_name MissionSelectScene
extends Node3D

signal beat_selected(mode_id: String, full_run: bool)

var panel: BeatPanel
var camera_anchor := Vector3(0.0, 1.72, 0.0)
var camera_look_at := Vector3(0.0, 1.72, -2.5)
var _display_hls: Node3D
var _computer_status := "LOCAL MODE"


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


func _refresh_panel() -> void:
	if not panel:
		return
	var btns := [
		{"id": "full", "label": "0  ·  FULL MISSION RUN  (BEATS 1 → 5 → CABIN)", "sub": "Observer launch & top-offs, Orion ride, TLI coast, HLS cabin arrival", "rect": Rect2(26, 80, 908, 60), "accent": true},
		{"id": "beat1", "label": "1  ·  BEAT 1 — HLS LAUNCH  (OBSERVER)", "sub": "Liftoff → Max-Q → MECO → hot staging → stage sep → SECO", "rect": Rect2(26, 152, 446, 72)},
		{"id": "beat2", "label": "2  ·  BEAT 2 — LEO TOP-OFF  (OBSERVER)", "sub": "Depot rendezvous, belly-to-belly capture, live transfer gauges", "rect": Rect2(488, 152, 446, 72)},
		{"id": "beat3", "label": "3  ·  BEAT 3 — HEO TOP-OFF  (STUDY PROFILE)", "sub": "Adopted study profile (MIT THERMOS) — not NASA baseline", "rect": Rect2(26, 236, 446, 72)},
		{"id": "beat4", "label": "4  ·  BEAT 4 — ORION RIDE  (PLAYER LAUNCH)", "sub": "SLS launch → SRB sep → HLS reveal in window → docking", "rect": Rect2(488, 236, 446, 72)},
		{"id": "beat5", "label": "5  ·  BEAT 5 — TLI, COAST & TRANSFER", "sub": "Docked burn, Earth shrinks / Moon grows, tunnel → HLS cabin", "rect": Rect2(26, 320, 446, 72)},
		{"id": "cabin", "label": "6  ·  HLS CABIN + SHIP COMPUTER  (WAVE 1)", "sub": "Zero-g float, touchscreen displays, live §A6B voice/text Q&A", "rect": Rect2(488, 320, 446, 72)},
	]
	panel.set_content({
		"dialect": "spacex",
		"title": "SHACKLETON 2030  ·  MISSION SELECT",
		"subtitle": "WAVE 2  ·  ORBITAL BEATS + LIVE SHIP COMPUTER (§A6B)",
		"badge": _computer_status,
		"status_line": "SELECT WITH RAY + TRIGGER / LMB / GAMEPAD A  ·  OR KEYS 0–6",
		"credit": "EARTH: NASA GIBS (RECENT)  ·  MOON: NASA LOLA",
		"caption": "Choose any mission beat directly or fly the full sequence from launch to the HLS cabin.",
		"buttons": btns,
	})


func _process(delta: float) -> void:
	if _display_hls:
		_display_hls.rotation.y += delta * 0.25


func _on_button(btn_id: String) -> void:
	if btn_id == "full":
		beat_selected.emit("beat1", true)
	else:
		beat_selected.emit(btn_id, false)
